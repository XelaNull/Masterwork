-- A fair fight: a built-in Domesday plugin (the user, 2026-12-12: the other lord "has three or four times as many
-- [troops] as me". Read in their game that evening: Hildebolt held 3 of 7 regions, and his whole army, 594 men and
-- an hour later 900, was hired companies; the player had 7 silver.)
--
-- What the game does: a lord's army may be all hired companies (engine.hiredMercs: company id -> the company, with
-- its cost in silver a month; a company is some squads of squadType 2 that carry its companyID, and a squad's
-- ownerPawn is the lord who hired it). The game takes silver from a lord who hires, but far less than from the
-- player (about 166 silver for three companies, where one costs the player 250), and he hires whenever he has
-- some. Nothing ties what he keeps to what his lands earn or feed. In a fight every soldier is an ASMUnit with att,
-- def and block of his own (ManorLords.hpp), whatever his squad.
--
-- What this does (each lever with its own setting):
--   1. OUTNUMBERED. When a battle of the player's begins (the battle watch, domesday_watch.lua), the living men on
--      both sides are counted once: the player's rallied squads in the fight's region, and the squads they fight
--      plus every squad of the same foe standing in that region. From 3 enemies to the player's 2 on, every
--      soldier of the player's in the fight gets ODDS_STEP (15%) more attack, defence and block for each whole
--      multiple the enemy has more (2 to 1: +15%, 3 to 1: +30%), at most OUTNUMBERED_MAX. Fixed for the battle,
--      taken off when it ends, when the plugin stops and after a load.
--   2. BUY_OFF. One button on the game's region view, beside the game's own claim buttons and after the claims
--      plugin's "By the sword": "Buy off his hired men". On a region of another lord it pays that lord's strongest
--      company that does not hold back yet (its monthly price times PRICE_FACTOR, less for a company that thinks
--      well of the player; in silver, or in Influence when the treasury cannot cover it), and that company holds
--      back for BOUGHT_DAYS: in a battle of the player's its men fight with HOLD_BACK percent less attack, defence
--      and block. The button's tooltip is the whole account: the price, the lord's coin, his companies, what his
--      land feeds, the odds. No popup, no letter, no message.
--   3. HONEST_COIN. Each other lord has a purse kept by the mod, per save: INCOME_PER_REGION silver a month for
--      each region he holds. He pays what the PLAYER would pay: a company's price is its own cost in the game's
--      list of hired companies, or PRICE_PER_MAN for each living man where the game gives none. At first sight of
--      a lord (purse: START_MONTHS of income), when a new company of his appears, and at each month's start his
--      companies are paid from the purse, the strongest first. One the purse cannot pay is unpaid.
--      CLAMP_TREASURY: at every look his silver in the game is brought down to the purse when it is above it
--      (changeSilver(-n) on a lord: proven 2026-12-12 21:29), so that he hires only with coin he earned.
--   4. FEED_HIS_ARMY. A lord's land feeds MEN_FED_PER_REGION men under arms for each region he holds. His own
--      men eat first, then his companies, the strongest first; a company that does not fit is unfed.
--   An unpaid or unfed company holds back by UNPAID_HOLD_BACK percent, and (SEND_HOME_UNPAID, once the call is
--   proven: SEND_HOME_PROVEN) it is sent home through the game's own disbanding of one of its squads.
--
-- Bridge.soldierMod(unit, source, mods) -> true / false: the ONE applier for soldiers that are NOT retainers, set
-- while this plugin runs (nil when stopped). mods = { att = f, def = f, block = f } as fractions (0.15 = +15%,
-- -0.3 = -30%), nil takes the source off; false = refused (no soldier, or a retainer: he goes through
-- Bridge.setStatMod). Keyed by the unit's full name and the source ("outnumbered" and "holds_back" are this file's);
-- summed per stat, kept within -0.9 .. +1.0, written every 3 seconds ONLY while a battle of the player's is on and
-- put back when it ends; an entry stays until its source is taken off or the unit is gone. LIVE_WRITES false: no write.
--
-- How: one look every 3 seconds. With no battle on, nothing due and the region view closed it reads one Lua flag of
-- the watch, each other lord's silver (his pawn found again by its path: one number a lord), one path and one
-- visibility, as the claims plugin does. Soldiers are read only while a battle of the player's is on. The heavy
-- read (every person's squad number, once: the companies plugin's scanCompanySquads) is made at a battle's start,
-- at the plugin's start and after a load, at a month's start, when a lord's silver fell or the game's list of hired
-- companies shows one not yet seen (a hire; at most every HIRE_CHECK_S seconds, never during a battle), and when
-- the region view opens on another lord's region (kept for ROSTER_S seconds). Nothing is kept across looks but paths, ids and numbers.
--
-- Reads, all of kinds proven in play (named where they stand): PlayerSquadUIOrder, IsValidSquad, GetSquad and a
-- squad's fields (claims, domesday_watch, companies); every person's assignedSquadID and dead (companies);
-- engine.hiredMercs:ForEach for a company's id and cost (companies' readHired, WITHOUT its Name: that is a string
-- inside a container entry); regions' ownerPawn (companies, chronicle); a lord's silver, influence, lordsName
-- (claims, diplomacy); the region view and its button, by the claims plugin's recipe of 2026-12-12 21:01.
-- A company's name is never read from the game here: its key is taken from the companies plugin's own records
-- (plain Lua, Bridge.G.companies.data) and looked up in the game's text table as that plugin does (COMPANY_NAMES).
--
-- Writes of proven kinds: changeSilver on the player's and on a lord's pawn (diplomacy; negative on a lord proven
-- 2026-12-12 21:29), pawn.influence = n on the player's pawn (events), the button's widgets (claims),
-- Bridge.setStatMod for the player's RETAINERS (the core applies it; this file never writes a retainer's stats).
-- NEW FOR THE MOD, each behind its own step of fair_fight_step and all of them idle while LIVE_WRITES is false:
--   * att / def / block written on soldiers that are NOT retainers: the player's militia and hired men (applyOne,
--     step "bonus") and the men of another lord's company (step "malus"). The core's technique for retainers
--     (commands.lua applyBonus): remember what was written per man, tell from it whether the game has set the
--     value anew, never stack, put the game's value back when the reason ends.
--   * NEW KIND: disbanding one squad of another lord's unpaid or unfed company (gameSendHome: the step
--     "send_home"; from the look only while LIVE_WRITES, SEND_HOME_PROVEN and the setting SEND_HOME_UNPAID are
--     all true).
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups, letters, the player's log, FStrings inside list or
-- map entries, the region view's own functions, hireMercs or anything that makes soldiers.

-- ---------------------------------------------------------------- the switches at the top
local LIVE_WRITES = true        -- false: everything is read, kept and shown, the button works as a button, but no
                                -- soldier's stat is written, no lord's treasury is clamped, nothing leaves the player
                                -- and no company is sent home. The steps of fair_fight_step still do their one write.
local SEND_HOME_PROVEN = true   -- true once the step "send_home" has passed in the live game: only then (and with
                                -- LIVE_WRITES and the setting SEND_HOME_UNPAID) are companies sent home by the look
local SEND_HOME_VIA = "pawn"    -- the game call that sends a company home: "pawn" = lord:disbandSquad({ Value = id })
                                -- on the lord who hired it; "component" = SquadComponent:RequestDisbandSquad({ Value = id })
local COMPANY_NAMES = true      -- name a company on the tooltip (from the companies plugin's records and the game's texts)
local START_MONTHS = 2          -- a lord's purse at first sight: this many months of his income
local INCOME_LANDLESS = 0       -- silver a month for a lord who holds no region
local CATCH_UP = 3              -- months of accounting made up at most (a plugin that was off for a while)
local ODDS_FROM = 1.5           -- no help below this many enemies to one of the player's men
local ODDS_STEP = 0.15          -- help for each whole multiple above even: min(max, ODDS_STEP * (odds - 1))
local MOD_MIN, MOD_MAX = -0.9, 1.0   -- what all sources together may take off or add to a soldier's stat
local ROSTER_S = 20             -- the lords' armies are read again after this many seconds while the region view is open
local HIRE_CHECK_S = 30         -- after a sign of a hire the lords' armies are read again, at most this often
local HIRED_LOOK_TICKS = 20     -- every so many looks (a minute) the game's list of hired companies is compared with the one last seen
local HOME_CALLS = 6            -- disband calls tried on one company (one squad each) before it "would not leave"
local STATS = { "att", "def", "block" }
local DOMAIN = "fair_fight"
local UNIT, REGION, PAWN = "/Script/ManorLords.SMUnit", "/Script/ManorLords.Region", "/Script/ManorLords.PawnCPP"
local MAIN_UI = "MainUICPP_C"
local NAMES_TABLE = "DT_Translation_MercenaryCompanies.DT_Translation_MercenaryCompanies"
-- ESquadType: 1 militia, 2 mercenaries, 3 retinue, 4 bandits, 7 raiders (0 none, 5 wildlife, 6 merchants are no soldiers)
local ARMED = { [1] = true, [2] = true, [3] = true, [4] = true, [7] = true }
local FLEEING = 3               -- ESquadControl

Bridge.G.fair_fight = Bridge.G.fair_fight or {}
local S = Bridge.G.fair_fight
S.mods = S.mods or {}           -- soldier's full name -> { source -> { att, def, block } }: what Bridge.soldierMod was told
S.applied = S.applied or {}     -- soldier's full name -> { path, base = { att, def, block }, wrote = { ... } }: what this file wrote
S.retainers = S.retainers or {} -- retainer's full name -> true: he carries the core's stat source "outnumbered"
S.fight = S.fight or { on = false }   -- the battle now: plain values only
S.btn = S.btn or {}             -- the button: ovPath, path, open / region / confirm, shown, ready, pressed, clicks, last ...
S.acct = S.acct or {}           -- the month's accounting: check (due), last (what the last run did)
S.home = S.home or {}           -- sending companies home: queue, stuck, rested, sentRun, state
S.home.queue = S.home.queue or {}
S.home.stuck = S.home.stuck or {}
S.fails = S.fails or {}         -- part -> failures in a row
S.rested = S.rested or {}       -- part -> why it rests for this run
S.broken = S.broken or {}       -- "buy" -> why the payment failed in this run
-- S.lordSeen: the other lords as the last survey found them: { key, path, addr, silver, purse, over, clamps, clamped }

local API = nil

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
-- a percent setting as a fraction, kept within lo .. hi percent
local function pct(k, d, lo, hi)
    local v = tonumber(setting(k, d)) or d
    if v < lo then v = lo elseif v > hi then v = hi end
    return v / 100
end
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, DOMAIN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. tostring(text)
    if API then API.log(text) end
end
local function fail(where, e) S.error = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e) end
local function lookup(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local CLS = {}
local function isA(o, clsPath)
    local c = CLS[clsPath]
    if not valid(c) then c = lookup(clsPath); CLS[clsPath] = c end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function isPawn(p) return valid(p) and isA(p, PAWN) end
local function isRegion(r) return valid(r) and isA(r, REGION) end
local function addr(o) local ok, a = pcall(function() return o:GetAddress() end); return ok and tonumber(a) or nil end
local function hex(a)
    if not a then return "none" end
    local ok, s = pcall(string.format, "0x%X", a)
    return ok and s or tostring(a)
end
local function hexList(set)
    local out = {}
    for a in pairs(set or {}) do out[#out + 1] = hex(a) end
    table.sort(out)
    return out
end
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function round(v, places) local m = 10 ^ (places or 0); return math.floor(num(v) * m + 0.5) / m end
-- an object's path (what lookup finds it by again) and its class's name, from its full name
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

-- ---------------------------------------------------------------- reading the game (plain reads, proven kinds)
local function player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if isPawn(p) then return p end
    return nil
end
local function silverOf(p) local ok, v = pcall(function() return p.silver end); return ok and int(v) or 0 end
local function influenceOf(p) local ok, v = pcall(function() return p.influence end); return ok and int(v) or 0 end
local function squadComp()
    local ok, sc = pcall(FindFirstOf, "SquadComponent")
    if ok and valid(sc) then return sc end
    return nil
end
-- the day and the month as numbers (nil in the menu and on loading screens)
local function calendar()
    if not API then return nil end
    local ok, c = pcall(function() return API.view.calendar() end)
    if ok and type(c) == "table" and tonumber(c.daysTotal) and tonumber(c.month) then
        return { day = math.floor(tonumber(c.daysTotal)), idx = math.floor(num(c.year)) * 12 + math.floor(num(c.month)) }
    end
    return nil
end
-- the player's squads: plain numbers, as a list and as a set (the claims plugin's read of PlayerSquadUIOrder)
local function playerSquadIds(sc)
    local ids, set = {}, {}
    pcall(function()
        local order = sc.PlayerSquadUIOrder
        for i = 1, #order do
            local h, v = order[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 and not set[v] then ids[#ids + 1] = v; set[v] = true end
        end
    end)
    return ids, set
end
-- the squads a squad fights: its target and the squads engaged with it (domesday_watch's enemyIdsOf)
local function targetsOf(q)
    local ids = {}
    pcall(function() local v = tonumber(q.targetSquad.Value); if v and v > 0 then ids[#ids + 1] = v end end)
    pcall(function()
        local es = q.engagedSquads
        for i = 1, #es do
            local h, v = es[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 then ids[#ids + 1] = v end
        end
    end)
    return ids
end
-- the hired companies as the game holds them: company id -> silver a month (the companies plugin's readHired; the
-- company's Name, a string inside the map's entry, is NOT read). nil when the engine is not there.
local function readHired()
    local ok, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
    if not (ok and valid(eng)) then return nil, 0 end
    local map, n = {}, 0
    pcall(function()
        eng.hiredMercs:ForEach(function(k, v)
            pcall(function()
                local id = tonumber(k:get())
                local c = v:get()
                local cost = tonumber(c.cost) or 0
                if id then map[id] = math.floor(cost); n = n + 1 end
            end)
        end)
    end)
    return map, n
end
-- Every squad of soldiers in the land, as plain values: id -> { id, type, cid, owner (pawn's address), region
-- (address), rallied, engaged, men (living, in the squad's own list), tagged (living people who carry the squad's
-- number), mine, targets (the player's engaged squads only), paths (its men by path, only when its own list is
-- empty) }. The companies plugin's way (scanCompanySquads, scoutReport): every person once, then each squad once.
-- HEAVY (every person on the map): never per look.
local function scanSquads(sc, mineSet, mine)
    local members, squads = {}, {}
    local ok, all = pcall(FindAllOf, "VAMP_DefaultUnit_C")
    if not ok or type(all) ~= "table" then return squads, false end
    for _, u in ipairs(all) do
        if valid(u) then
            pcall(function()
                local v = tonumber(u.assignedSquadID.Value)
                if v and v > 0 and u.dead ~= true then
                    local m = members[v]
                    if not m then m = {}; members[v] = m end
                    m[#m + 1] = u                        -- (objects of this call only)
                end
            end)
        end
    end
    for id, m in pairs(members) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            local kind = math.floor(num(q.squadType))
            if not ARMED[kind] then return end
            local rec = { id = id, type = kind, tagged = #m, men = 0 }
            rec.cid = math.floor(tonumber(q.companyID) or -1)
            rec.rallied = q.rallied == true
            rec.engaged = q.isEngaged == true
            local p = q.ownerPawn
            if valid(p) then rec.owner = addr(p) end
            local r = q.currentRegion
            if isRegion(r) then rec.region = addr(r) end
            local arr = q.unitArr
            for j = 1, #arr do
                local x = arr[j]:get()
                if valid(x) and x.dead ~= true then rec.men = rec.men + 1 end
            end
            rec.mine = mineSet[id] == true or (mine ~= nil and rec.owner == mine)
            if rec.mine and rec.engaged then rec.targets = targetsOf(q) end
            if rec.men == 0 then
                -- the squad's own list is empty though people carry its number: they are remembered by path
                rec.paths = {}
                for _, x in ipairs(m) do
                    if #rec.paths >= 200 then break end
                    local path = valid(x) and pathOf(x) or nil
                    if path then rec.paths[#rec.paths + 1] = path end
                end
            end
            squads[id] = rec
        end)
    end
    return squads, true
end
-- the other lords in the map: every AI lord's pawn in the level (diplomacy's pawns())
local function otherLords(mine)
    local out = {}
    local ok, all = pcall(FindAllOf, "PawnCPP")
    if not ok or type(all) ~= "table" then return out end
    for _, p in ipairs(all) do
        if valid(p) and addr(p) ~= mine then
            pcall(function()
                if p.isAI ~= true then return end
                local full = p:GetFullName()
                if type(full) == "string" and full:find("PersistentLevel", 1, true) then out[#out + 1] = p end
            end)
        end
    end
    return out
end
local function lordPawn(mine, a)
    if not a then return nil end
    for _, p in ipairs(otherLords(mine)) do if addr(p) == a then return p end end
    return nil
end
-- a lord's name: the key of his purse in the plugin's store (the claims plugin's lordKey)
local function lordKey(lord)
    local ok, s = pcall(function() return lord.lordsName:ToString() end)
    if ok and type(s) == "string" and s ~= "" then return s end
    return "lord"
end
-- fn(unit) for every living man of a squad: the squad's own list, or, when that is empty, the men remembered by
-- path. Returns how many. A failing fn is counted and does not stop the others.
local function eachMan(sc, id, paths, fn)
    local n = 0
    local function call(u)
        n = n + 1
        local ok, e = pcall(fn, u)
        if not ok then S.unitErrors = (S.unitErrors or 0) + 1; S.unitError = tostring(e) end
    end
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local arr = sc:GetSquad({ Value = id }).unitArr
        for j = 1, #arr do
            local u = arr[j]:get()
            if valid(u) and u.dead ~= true then call(u) end
        end
    end)
    if n == 0 and type(paths) == "table" then
        for _, p in ipairs(paths) do
            local u = lookup(p)
            if u and isA(u, UNIT) then
                local dead = true
                pcall(function() dead = u.dead == true end)
                if not dead then call(u) end
            end
        end
    end
    return n
end
-- the core's retainers (the men whose stats the core itself sets every 3 seconds), as a set of full names
local function retinueSet()
    local set, known = {}, false
    if type(Bridge.retinueUnits) == "function" then
        local ok, list = pcall(Bridge.retinueUnits)
        if ok and type(list) == "table" then
            known = true
            for _, u in ipairs(list) do pcall(function() if valid(u) then set[u:GetFullName()] = true end end) end
        end
    end
    return set, known
end

-- ---------------------------------------------------------------- the plugin's records (per save and per map)
local function book()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local name = (Bridge.levelName and Bridge.levelName()) or "?"
    if type(d.levels[name]) ~= "table" then d.levels[name] = {} end
    local L = d.levels[name]
    if type(L.lords) ~= "table" then L.lords = {} end           -- lord's name -> { purse, since, earned, spent, clamped, gifts, regions, month }
    if type(L.companies) ~= "table" then L.companies = {} end   -- company id as text -> { lord, since, price }: the hires known
    if type(L.unpaid) ~= "table" then L.unpaid = {} end         -- company id as text -> { lord, since }
    if type(L.unfed) ~= "table" then L.unfed = {} end           -- company id as text -> { lord, since }
    if type(L.bought) ~= "table" then L.bought = {} end         -- company id as text -> { lord, till, on, paid, with }
    if type(L.log) ~= "table" then L.log = {} end               -- the last lines of what was done: { day, text }
    return L
end
local function logLine(L, day, text)
    L.log[#L.log + 1] = { day = day or 0, text = tostring(text) }
    while #L.log > 40 do table.remove(L.log, 1) end
end
local function incomeOf(regions)
    if regions > 0 then return math.max(0, math.floor(num(setting("INCOME_PER_REGION", 60)) * regions + 0.5)) end
    return INCOME_LANDLESS
end
-- what a company costs a month: what the PLAYER would pay, never what the game took from the lord. Its own cost in
-- the game's list of hired companies (the read the companies plugin shows hire prices from); where the game gives
-- none, PRICE_PER_MAN for each living man. Returns the price and whether it is the per-man one.
local function priceFor(cost, men)
    if cost and cost > 0 then return cost, false end
    return math.max(0, math.floor(num(setting("PRICE_PER_MAN", 3)) * num(men) + 0.5)), true
end
-- how a company of a lord's stands: { unpaid, unfed, out (either: it holds back, or is sent home), bought, hold
-- (the share its men hold back, 0 .. 0.9), daysLeft (bought) }
local function stateOf(L, cid, lord, day)
    local k = tostring(cid)
    local u, f, b = L.unpaid[k], L.unfed[k], L.bought[k]
    local st = {}
    st.unpaid = setting("HONEST_COIN", true) ~= false and type(u) == "table" and u.lord == lord
    st.unfed = setting("FEED_HIS_ARMY", true) ~= false and type(f) == "table" and f.lord == lord
    st.bought = type(b) == "table" and b.lord == lord and (day == nil or num(b.till) >= day)
    st.out = st.unpaid or st.unfed
    local hold = 0
    if st.out then hold = pct("UNPAID_HOLD_BACK", 75, 0, 90) end
    if st.bought then hold = math.max(hold, pct("HOLD_BACK", 75, 0, 90)) end   -- several reasons: the largest, not the sum
    if hold > -MOD_MIN then hold = -MOD_MIN end
    st.hold = hold
    if st.bought and day then st.daysLeft = math.floor(num(b.till)) - day end
    return st
end
local function stateWords(st)
    local w = {}
    if st.unpaid then w[#w + 1] = "unpaid" end
    if st.unfed then w[#w + 1] = "unfed" end
    if st.bought then w[#w + 1] = "bought" end
    if #w == 0 then return "paid" end
    return table.concat(w, ", ")
end

-- ---------------------------------------------------------------- a company's name and goodwill (no game string read)
-- From the companies plugin's own records (plain Lua tables it filled itself): the company's key and its goodwill
-- toward the player. nil, nil when that plugin has no record of this hire.
local function companyRecord(c)
    local name, goodwill = nil, nil
    pcall(function()
        local G = Bridge.G.companies
        local d = G and G.data
        local L = d and d.levels and d.levels[Bridge.levelName()]
        local sv = L and L.service and L.service[tostring(c.id)]
        if type(sv) ~= "table" or type(sv.name) ~= "string" or sv.name == "" then return end
        if c.cost and tonumber(sv.cost) and math.floor(tonumber(sv.cost)) ~= c.cost then return end   -- another hire's record
        name = sv.name
        local h = L.bands and L.bands[name]
        if type(h) == "table" then goodwill = tonumber(h.goodwill) end
    end)
    return name, goodwill
end
-- the company's name in the player's language, from the game's own text table (the companies plugin's gameWords:
-- a table found by name, FindRow, the row's text). Kept per language; nil when there is none.
local function companyTitle(key)
    if not COMPANY_NAMES or type(key) ~= "string" or key == "" then return nil end
    S.names = S.names or {}
    local D = Bridge.Domesday
    local lang = "en_US"
    if D and D.lang then local ok, l = pcall(D.lang); if ok and type(l) == "string" then lang = l end end
    local ck = lang .. "|" .. key
    local have = S.names[ck]
    if have ~= nil then return have or nil end
    if (S.namesTries or 0) >= 5 then return nil end
    local out, found = false, false
    pcall(function()
        local t = lookup(S.namesTable)
        if not t then
            S.namesTable = nil
            for _, x in ipairs(FindAllOf("DataTable") or {}) do
                if valid(x) then
                    local full = x:GetFullName()
                    if type(full) == "string" and full:find(NAMES_TABLE, 1, true) then
                        t = x
                        S.namesTable = full:match("^%S+%s+(.+)$")
                        break
                    end
                end
            end
        end
        if not t then return end
        found = true
        local r = t:FindRow(key)
        if not r then return end
        local s = nil
        if D and D.rowText then local ok, v = pcall(D.rowText, r); if ok and type(v) == "string" then s = v end end
        if not s then s = r.en_US:ToString() end
        if type(s) == "string" and s ~= "" then out = s end
    end)
    if found then S.names[ck] = out else S.namesTries = (S.namesTries or 0) + 1 end
    return out or nil
end

-- ---------------------------------------------------------------- the honest purse
-- One lord's accounting: at first sight his purse is START_MONTHS of income and nothing is earned; otherwise it
-- earns `months` of income. Each month his companies are paid their full price from it, the strongest first
-- (lord.companies is sorted so); one the purse cannot pay is unpaid. Nothing is written: returns what would be.
local function lordMonth(L, lord, months)
    local rec = L.lords[lord.key]
    local income = incomeOf(lord.regions)
    local first = type(rec) ~= "table"
    local purse = first and (START_MONTHS * income) or math.max(0, num(rec.purse))
    local e = { lord = lord.key, addr = lord.addr, regions = lord.regions, income = income, first = first, purseBefore = purse,
        earned = 0, spent = 0, paid = {}, unpaid = {}, silver = lord.silver }
    -- the order he pays in: the companies his land feeds first, then the unfed ones; the strongest first in each
    -- (so that the company he pays and the company he feeds are the same one)
    local order = {}
    for _, c in ipairs(lord.companies) do if not c.unfed then order[#order + 1] = c end end
    for _, c in ipairs(lord.companies) do if c.unfed then order[#order + 1] = c end end
    local state = {}
    for _ = 1, (first and 1 or math.max(1, months)) do
        if not first then purse = purse + income; e.earned = e.earned + income end
        for _, c in ipairs(order) do
            local price = c.price
            if price and price > 0 then
                if purse >= price then purse = purse - price; e.spent = e.spent + price; state[c.id] = "paid"
                else state[c.id] = "unpaid" end
            end
        end
    end
    for _, c in ipairs(lord.companies) do
        if state[c.id] == "paid" then e.paid[#e.paid + 1] = c.id
        elseif state[c.id] == "unpaid" then e.unpaid[#e.unpaid + 1] = c.id end
    end
    e.purseAfter = purse
    e.over = math.max(0, lord.silver - math.floor(purse))
    return e
end
local function lordCommit(L, e, idx)
    local rec = L.lords[e.lord]
    if type(rec) ~= "table" then rec = { since = idx, earned = 0, spent = 0, clamped = 0 }; L.lords[e.lord] = rec end
    rec.purse, rec.regions, rec.month = e.purseAfter, e.regions, idx
    rec.earned, rec.spent = num(rec.earned) + e.earned, num(rec.spent) + e.spent
    for _, id in ipairs(e.paid) do L.unpaid[tostring(id)] = nil end
    for _, id in ipairs(e.unpaid) do
        local k = tostring(id)
        local u = L.unpaid[k]
        if type(u) ~= "table" or u.lord ~= e.lord then L.unpaid[k] = { lord = e.lord, since = idx } end
    end
end

-- ---------------------------------------------------------------- the survey: every lord, his lands, men and companies
-- Plain values only: { at, mine, day, idx, playerMen, playerRegions, squads (count), squadList (scanSquads), hired
-- (id -> cost), hiredKnown, lords (pawn's address -> lord), order (the lords by name) }; a lord: { addr, path,
-- key, silver, regions, men, ownMen, feeds, unfed, companies = { { id, cost, price, perMan, men, squads = { ids },
-- unfed } ... strongest first } }.
local function buildSurvey(pl)
    local sc, mine = squadComp(), addr(pl)
    local cal = calendar()
    local sv = { at = os.clock(), mine = mine, day = cal and cal.day or nil, idx = cal and cal.idx or nil, lords = {}, order = {},
        playerMen = 0, playerRegions = 0, squads = 0, squadList = {} }
    local hired, nHired = readHired()
    sv.hiredKnown, sv.hired, sv.hiredCount = hired ~= nil, hired or {}, nHired or 0
    if sc then
        local _, set = playerSquadIds(sc)
        sv.squadList, sv.scanned = scanSquads(sc, set, mine)
    end
    -- the regions each pawn holds (ownerPawn: the companies and chronicle plugins' read)
    local regions = {}
    local okr, all = pcall(FindAllOf, "BP_Region_C")
    if okr and type(all) == "table" then
        for _, r in ipairs(all) do
            if valid(r) then
                pcall(function()
                    local own = r.ownerPawn
                    if valid(own) then local a = addr(own); if a then regions[a] = (regions[a] or 0) + 1 end end
                end)
            end
        end
    end
    sv.playerRegions = regions[mine] or 0
    -- the squads by their lord: men under arms, and the hired companies
    local byOwner = {}
    for id, q in pairs(sv.squadList) do
        sv.squads = sv.squads + 1
        local men = math.max(q.men, q.tagged)
        if q.mine then
            if q.type <= 3 then sv.playerMen = sv.playerMen + men end
        elseif q.owner and q.type <= 3 then
            local o = byOwner[q.owner]
            if not o then o = { men = 0, hiredMen = 0, companies = {} }; byOwner[q.owner] = o end
            o.men = o.men + men
            if q.type == 2 and q.cid >= 0 then
                local c = o.companies[q.cid]
                if not c then c = { id = q.cid, men = 0, squads = {}, cost = sv.hired[q.cid] }; o.companies[q.cid] = c end
                c.men = c.men + men
                c.squads[#c.squads + 1] = id
                o.hiredMen = o.hiredMen + men
            end
        end
    end
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    local perRegion = math.max(0, num(setting("MEN_FED_PER_REGION", 40)))
    local seen = {}
    for _, p in ipairs(otherLords(mine)) do
        local a = addr(p)
        local o = a and byOwner[a] or nil
        local held = a and regions[a] or 0
        if a and (held > 0 or (o and next(o.companies) ~= nil)) then
            local key = lordKey(p)
            if seen[key] then seen[key] = seen[key] + 1; key = key .. " #" .. seen[key] else seen[key] = 1 end
            local rec = { addr = a, path = pathOf(p), key = key, silver = silverOf(p), regions = held, men = o and o.men or 0,
                ownMen = o and math.max(0, o.men - o.hiredMen) or 0, feeds = math.floor(held * perRegion + 0.5), unfed = 0, companies = {} }
            if o then
                for _, c in pairs(o.companies) do
                    table.sort(c.squads)
                    c.price, c.perMan = priceFor(c.cost, c.men)
                    rec.companies[#rec.companies + 1] = c
                end
            end
            table.sort(rec.companies, function(x, y) if x.men ~= y.men then return x.men > y.men end return x.id < y.id end)
            -- what his land feeds: his own men first, then his companies, the strongest first; one that does not fit is unfed
            if feed then
                local left = rec.feeds - rec.ownMen
                for _, c in ipairs(rec.companies) do
                    if c.men <= left then left = left - c.men else c.unfed = true; rec.unfed = rec.unfed + 1 end
                end
            end
            sv.lords[a] = rec
            sv.order[#sv.order + 1] = rec
        end
    end
    table.sort(sv.order, function(x, y) return x.key < y.key end)
    return sv
end
-- The mod's records brought up to what a survey saw. Lords seen for the first time get their purse and pay their
-- companies from it at once. A company not known before is a new hire: its full price comes out of the purse at
-- once, or it is unpaid at once. Which companies go unfed is set anew. Companies that are gone are forgotten, and
-- buy-offs that have run out. Returns whether anything changed.
local function bookkeeping(L, sv)
    local changed = false
    local coin = setting("HONEST_COIN", true) ~= false
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    local live = {}
    for _, lord in ipairs(sv.order) do
        for _, c in ipairs(lord.companies) do live[tostring(c.id)] = lord.key end
    end
    if coin then
        for _, lord in ipairs(sv.order) do
            local rec = L.lords[lord.key]
            if type(rec) ~= "table" then
                local e = lordMonth(L, lord, 1)
                lordCommit(L, e, sv.idx)
                for _, c in ipairs(lord.companies) do L.companies[tostring(c.id)] = { lord = lord.key, since = sv.day or 0, price = c.price } end
                logLine(L, sv.day, "first sight of " .. lord.key .. ": " .. lord.regions .. " regions, purse " .. e.purseBefore .. ", paid " ..
                    #e.paid .. " companies, unpaid " .. #e.unpaid .. ", purse now " .. e.purseAfter)
                changed = true
            else
                for _, c in ipairs(lord.companies) do
                    local k = tostring(c.id)
                    local known = L.companies[k]
                    if type(known) ~= "table" or known.lord ~= lord.key then
                        L.companies[k] = { lord = lord.key, since = sv.day or 0, price = c.price }
                        L.bought[k] = nil                -- (an older company's with the same number)
                        if c.price > 0 and num(rec.purse) >= c.price then
                            rec.purse, rec.spent = num(rec.purse) - c.price, num(rec.spent) + c.price
                            L.unpaid[k] = nil
                            logLine(L, sv.day, lord.key .. " hired company " .. c.id .. " (" .. c.men .. " men): " .. c.price .. " from his purse, now " .. rec.purse)
                        elseif c.price > 0 then
                            L.unpaid[k] = { lord = lord.key, since = sv.idx }
                            logLine(L, sv.day, lord.key .. " hired company " .. c.id .. " (" .. c.men .. " men) for " .. c.price ..
                                " with " .. math.floor(num(rec.purse)) .. " in his purse: unpaid at once")
                        end
                        changed = true
                    end
                end
            end
        end
    end
    for _, lord in ipairs(sv.order) do
        for _, c in ipairs(lord.companies) do
            local k = tostring(c.id)
            local f = L.unfed[k]
            if feed and c.unfed then
                if type(f) ~= "table" or f.lord ~= lord.key then L.unfed[k] = { lord = lord.key, since = sv.idx }; changed = true end
            elseif f ~= nil then
                L.unfed[k] = nil
                changed = true
            end
        end
    end
    for _, name in ipairs({ "companies", "unpaid", "unfed", "bought" }) do
        for k, v in pairs(L[name]) do
            local gone = live[k] == nil and sv.hiredKnown and sv.hired[tonumber(k) or -1] == nil
            local over = name == "bought" and (type(v) ~= "table" or (sv.day ~= nil and num(v.till) < sv.day))
            if gone or over then L[name][k] = nil; changed = true end
        end
    end
    if changed then S.home.rebuild = true end
    return changed
end
-- each remembered lord's purse as a whole number, from the records (the look's clamp compares his silver with it)
local function syncPurses()
    if not API or not S.lordSeen then return end
    pcall(function()
        local L = book()
        local coin = setting("HONEST_COIN", true) ~= false
        for _, e in ipairs(S.lordSeen) do
            local rec = L.lords[e.key]
            e.purse = (coin and type(rec) == "table") and math.max(0, math.floor(num(rec.purse))) or nil
        end
    end)
end
-- the lords of a survey remembered for the look: path, name, silver (what this run clamped is kept)
local function seeLords(sv)
    local old = {}
    for _, e in ipairs(S.lordSeen or {}) do old[e.key] = e end
    local list = {}
    for _, lord in ipairs(sv.order) do
        local o = old[lord.key]
        list[#list + 1] = { key = lord.key, path = lord.path, addr = lord.addr, silver = lord.silver, over = 0,
            clamps = o and o.clamps or 0, clamped = o and o.clamped or 0 }
    end
    S.lordSeen = list
    S.hiredSeen = {}
    for id in pairs(sv.hired) do S.hiredSeen[id] = true end
    syncPurses()
end
-- the survey, read again when older than maxAge seconds (0: now), and the records brought up to it
local function takeSurvey(pl, maxAge)
    local sv = S.survey
    if sv and (maxAge or 0) > 0 and sv.mine == addr(pl) and os.clock() - sv.at <= maxAge then return sv end
    sv = buildSurvey(pl)
    S.survey = sv
    S.surveys = (S.surveys or 0) + 1
    if sv.idx and sv.scanned then
        local ok, e = pcall(function()
            local L = book()
            if bookkeeping(L, sv) then API.store.save() end
        end)
        if not ok then fail("bookkeeping", e) end
    end
    seeLords(sv)
    return sv
end

-- ---------------------------------------------------------------- the applier (soldiers that are NOT retainers)
-- is this man one of the core's (a retainer, whose stats the core sets itself)? By the core's own tables, which
-- hold every man it applies to, and by the retinue as last listed.
local function coreMan(key)
    local G = Bridge.G
    if (type(G.statMods) == "table" and G.statMods[key] ~= nil) or (type(G.bonus) == "table" and G.bonus[key] ~= nil) then return true end
    return S.retinueKeys ~= nil and S.retinueKeys[key] == true
end
-- a source's share for a man, by his full name: kept (true) or refused (false). mods nil takes the source off.
local function setMod(key, source, mods)
    local t = S.mods[key]
    if mods == nil then
        if t then
            t[source] = nil
            if next(t) == nil then S.mods[key] = nil end -- (what was written comes off at the next pass)
        end
        return true
    end
    if type(mods) ~= "table" then return false end
    local m = {}
    for _, f in ipairs(STATS) do
        local v = tonumber(mods[f])
        if v and v == v then m[f] = v end
    end
    if not t then t = {}; S.mods[key] = t end
    t[source] = m
    return true
end
local function modTotal(key, f)
    local total = 0
    for _, m in pairs(S.mods[key] or {}) do
        if type(m) == "table" and tonumber(m[f]) then total = total + m[f] end
    end
    if total > MOD_MAX then total = MOD_MAX elseif total < MOD_MIN then total = MOD_MIN end
    return total
end
-- Bridge.soldierMod (see the head of this file)
local function soldierMod(unit, source, mods)
    if type(source) ~= "string" or source == "" then return false end
    if not (valid(unit) and isA(unit, UNIT)) then return false end
    local ok, key = pcall(function() return unit:GetFullName() end)
    if not ok or type(key) ~= "string" then return false end
    if mods ~= nil then
        if coreMan(key) then return false end
        -- a retainer by his role (the core's own read in retinueUnits: role 4), whether or not the core lists him yet
        local retainer = false
        pcall(function() retainer = tonumber(unit.assignedUnitRole) == 4 or tonumber(unit.currentUnitRole) == 4 end)
        if retainer then return false end
    end
    return setMod(key, source, mods)
end
-- NEW FOR THE MOD on these soldiers (the player's militia and hired men, the men of another lord's company): the
-- three stats written on top of the game's own value, by the core's technique for retainers (commands.lua
-- applyBonus). Per man it is remembered what the game's value was (base) and what was written (wrote). At each
-- pass: a value that is still what was written is this file's own, and the base stands; any other value is the
-- game's (it set the stat anew), and becomes the base. So nothing ever stacks, whatever the game does between
-- passes. The share written is the sum of the man's sources (modTotal).
local function applyOne(u, key)
    local st = S.applied[key]
    if not st then
        if not isA(u, UNIT) then return false end        -- the class is checked when a man is first seen
        st = { path = key:match("^%S+%s+(.+)$"), base = {}, wrote = {} }
        S.applied[key] = st
    end
    for _, f in ipairs(STATS) do
        local cur = num(u[f])
        local w = st.wrote[f]
        local ours = w ~= nil and math.abs(cur - w) < 1e-4 * math.max(1, math.abs(w))
        if w ~= nil and not ours then S.resets = (S.resets or 0) + 1 end   -- the game set the stat anew in between
        local base = ours and st.base[f] or cur
        local want = base * (1 + modTotal(key, f))
        st.base[f], st.wrote[f] = base, want
        if math.abs(cur - want) > 1e-6 * math.max(1, math.abs(want)) then
            u[f] = want
            S.writes = (S.writes or 0) + 1
        end
    end
    return true
end
-- the game's own value back, where this file's value still stands (a value the game has set since is left alone)
local function restoreOne(u, st)
    for _, f in ipairs(STATS) do
        local w, base = st.wrote[f], st.base[f]
        if w ~= nil and base ~= nil then
            local cur = num(u[f])
            if math.abs(cur - w) < 1e-4 * math.max(1, math.abs(w)) and math.abs(cur - base) > 1e-6 * math.max(1, math.abs(base)) then
                u[f] = base
                S.writes = (S.writes or 0) + 1
            end
        end
    end
end
-- Everything off: each man this file wrote on is found again by his path and given the game's value back; this
-- plugin's own sources are taken off every man, and entries of men who are gone are dropped (other plugins'
-- sources on men still there stay for the next battle); the retainers lose the core's source "outnumbered"
-- (Bridge.setStatMod(unit, "outnumbered", nil)).
local function restoreAll()
    local back, gone = 0, 0
    for key, st in pairs(S.applied) do
        local u = lookup(st.path)
        if u and isA(u, UNIT) then
            local ok = pcall(function() if u.dead ~= true then restoreOne(u, st) end end)
            if ok then back = back + 1 else gone = gone + 1 end
        else
            gone = gone + 1
            S.mods[key] = nil
        end
        S.applied[key] = nil
    end
    for key, t in pairs(S.mods) do
        t.outnumbered, t.holds_back, t.step = nil, nil, nil
        if next(t) == nil then S.mods[key] = nil end
    end
    if next(S.retainers) ~= nil then
        if type(Bridge.retinueUnits) == "function" and type(Bridge.setStatMod) == "function" then
            local ok, list = pcall(Bridge.retinueUnits)
            if ok and type(list) == "table" then
                for _, u in ipairs(list) do
                    pcall(function() if valid(u) and S.retainers[u:GetFullName()] then Bridge.setStatMod(u, "outnumbered", nil) end end)
                end
            end
        end
        S.retainers = {}
    end
    return back, gone
end

-- ---------------------------------------------------------------- lever 1: the battle
-- the help for odds of enemy to own men: nothing below ODDS_FROM to 1, then ODDS_STEP for each multiple above even
local function oddsBonus(enemy, own)
    if own <= 0 or enemy <= 0 then return 0, 0 end
    local odds = enemy / own
    if odds < ODDS_FROM then return 0, odds end
    return math.min(pct("OUTNUMBERED_MAX", 40, 0, 100), ODDS_STEP * (odds - 1)), odds
end
-- Both sides of the player's fight, from one scan (plain values): the fight's regions are where the player's
-- engaged squads stand; the player's side is every rallied squad of the player's there (and every engaged one);
-- the enemy's is every squad the engaged ones fight, and every squad standing in those regions that belongs to
-- the same lord (or is of the same kind: bandits, raiders) as one of them. Should the engaged squads name no foe
-- at this moment, every squad of soldiers there that is not the player's counts.
local function fightCount(squads)
    local c = { regions = {}, mine = {}, own = 0, enemy = 0, ownSquads = 0, enemySquads = 0, engaged = 0 }
    local targets, hostile, anyTarget = {}, {}, false
    for _, q in pairs(squads) do
        if q.mine and q.engaged then
            c.engaged = c.engaged + 1
            if q.region then c.regions[q.region] = true end
            for _, t in ipairs(q.targets or {}) do targets[t] = true end
        end
    end
    for id in pairs(targets) do
        local q = squads[id]
        if q and not q.mine then anyTarget = true; hostile[q.owner or ("type " .. q.type)] = true end
    end
    for id, q in pairs(squads) do
        local here = q.region ~= nil and c.regions[q.region] == true
        if q.mine then
            if q.type <= 3 and q.men > 0 and (q.engaged or (q.rallied and here)) then
                c.mine[id] = q.type
                c.own, c.ownSquads = c.own + q.men, c.ownSquads + 1
            end
        elseif targets[id] or (here and (not anyTarget or hostile[q.owner or ("type " .. q.type)] == true)) then
            c.enemy, c.enemySquads = c.enemy + math.max(q.men, q.tagged), c.enemySquads + 1
        end
    end
    return c
end
-- is a battle of the player's on? The battle watch's own state (plain Lua, Bridge.G.watch.battle.on); nil when
-- the watch is not there
local function watchOn()
    local w = Bridge.G and Bridge.G.watch
    local b = type(w) == "table" and w.battle or nil
    if type(b) ~= "table" then return nil end
    return b.on == true
end
-- Seen live 2026-12-12 21:51: after an autosave made in a battle was loaded, the player's three militia squads stood
-- down (rallied false, unitArr empty) and one still read isEngaged = true, so the watch said "a battle is on"
-- for good. So the watch's word is checked: a battle is on only while a squad of the player's is engaged AND is
-- really in the field (rallied, or with men in its own list, as hired men have).
local function reallyFighting()
    local sc = squadComp()
    if not sc then return false end
    local any = false
    for _, id in ipairs((playerSquadIds(sc))) do
        if any then break end
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            if q.isEngaged ~= true then return end
            if q.rallied == true or #q.unitArr > 0 then any = true end
        end)
    end
    return any
end
local function battleOn()
    local on = watchOn()
    if on == nil then on = S.busBattle == true end       -- no watch state: the bus events battle.begun / battle.ended alone
    if on then on = reallyFighting() end
    return on
end
-- One pass over the fight's soldiers (at its start, then every 3 seconds while it lasts). The player's men in the
-- fight: retainers through the core (Bridge.setStatMod), every other man through the source "outnumbered". The
-- men of the companies that hold back: the source "holds_back". Then every man another plugin registered
-- (Bridge.soldierMod), and every man whose last source has gone. While LIVE_WRITES is false the men are counted
-- once and nothing is written.
local function fightPass(F)
    if F.idle and next(S.mods) == nil and next(S.applied) == nil then return end
    if not LIVE_WRITES and F.counted then return end
    local sc = squadComp()
    if not sc then return end
    F.passes = (F.passes or 0) + 1
    if not F.retinue or F.passes % 10 == 0 then
        F.retinue, F.retinueKnown = retinueSet()
        S.retinueKeys = F.retinue
    end
    local c = { own = 0, retainers = 0, heldBack = 0, others = 0, skipped = 0 }
    local touched = {}
    if F.bonus > 0 then
        -- the player's squads that have come into the fight since (the list grows, it never shrinks)
        for _, id in ipairs((playerSquadIds(sc))) do
            if not F.mine[id] then
                pcall(function()
                    if sc:IsValidSquad({ Value = id }) ~= true then return end
                    local q = sc:GetSquad({ Value = id })
                    if q.rallied ~= true then return end
                    local kind = math.floor(num(q.squadType))
                    if kind < 1 or kind > 3 then return end
                    local engaged = q.isEngaged == true
                    local r = q.currentRegion
                    local ra = isRegion(r) and addr(r) or nil
                    if engaged and ra then F.regions[ra] = true end
                    if engaged or (ra and F.regions[ra]) then F.mine[id] = kind end
                end)
            end
        end
        local mods = { att = F.bonus, def = F.bonus, block = F.bonus }
        for id, kind in pairs(F.mine) do
            eachMan(sc, id, nil, function(u)
                local key = u:GetFullName()
                if F.retinue[key] then
                    -- a retainer: only ever through the core's shared applier
                    if LIVE_WRITES and type(Bridge.setStatMod) == "function" then
                        Bridge.setStatMod(u, "outnumbered", mods)
                        S.retainers[key] = true
                    end
                    c.retainers = c.retainers + 1
                elseif kind == 3 or not F.retinueKnown or coreMan(key) then
                    c.skipped = c.skipped + 1            -- a retinue squad's man the core does not list: left alone
                else
                    if LIVE_WRITES then
                        setMod(key, "outnumbered", mods)
                        applyOne(u, key)
                        touched[key] = true
                    end
                    c.own = c.own + 1
                end
            end)
        end
    end
    for id, m in pairs(F.malus) do
        eachMan(sc, id, m.paths, function(u)
            local key = u:GetFullName()
            if F.retinue[key] or not F.retinueKnown or coreMan(key) then c.skipped = c.skipped + 1; return end
            if LIVE_WRITES then
                setMod(key, "holds_back", m.mods)
                applyOne(u, key)
                touched[key] = true
            end
            c.heldBack = c.heldBack + 1
        end)
    end
    if LIVE_WRITES then
        -- the men other plugins registered, found again by their paths; entries of men who are gone are dropped
        for key in pairs(S.mods) do
            if not touched[key] then
                local u = lookup(key:match("^%S+%s+(.+)$"))
                if u and isA(u, UNIT) then
                    local dead = true
                    pcall(function() dead = u.dead == true end)
                    if not dead and not coreMan(key) then
                        local ok = pcall(applyOne, u, key)
                        if ok then c.others = c.others + 1 end
                    end
                else
                    S.mods[key] = nil
                    S.applied[key] = nil
                end
            end
        end
        -- a man whose last source was taken off: the game's value back
        for key, st in pairs(S.applied) do
            if S.mods[key] == nil then
                local u = lookup(st.path)
                if u and isA(u, UNIT) then pcall(function() if u.dead ~= true then restoreOne(u, st) end end) end
                S.applied[key] = nil
            end
        end
    end
    F.counted = c
end
local function fightBegin()
    local F = { on = true, began = os.date("%H:%M:%S"), at = os.clock(), regions = {}, mine = {}, malus = {}, bonus = 0, odds = 0,
        own = 0, enemy = 0, passes = 0, idle = true, heldBackSquads = 0 }
    S.fight = F
    local pl, sc = player(), squadComp()
    if not (pl and sc) then F.problem = "the player's pawn or the squad component was not found"; return end
    local L = book()
    local wantBonus = setting("OUTNUMBERED", true) ~= false
    if not wantBonus and next(L.unpaid) == nil and next(L.unfed) == nil and next(L.bought) == nil then
        F.problem = "nothing of this plugin's to do: OUTNUMBERED is off and no company is unpaid, unfed or bought"
        fightPass(F)                                     -- (other plugins' sources, if any)
        return
    end
    local mine = addr(pl)
    local _, set = playerSquadIds(sc)
    local squads = scanSquads(sc, set, mine)
    local c = fightCount(squads)
    F.regions, F.mine, F.own, F.enemy, F.ownSquads, F.enemySquads = c.regions, c.mine, c.own, c.enemy, c.ownSquads, c.enemySquads
    if wantBonus then F.bonus, F.odds = oddsBonus(c.enemy, c.own) end
    -- the companies of other lords that hold back (unpaid, unfed or bought), wherever they stand
    local cal = calendar()
    local keys = {}
    for _, p in ipairs(otherLords(mine)) do local a = addr(p); if a then keys[a] = lordKey(p) end end
    local held = 0
    for id, q in pairs(squads) do
        if not q.mine and q.type == 2 and q.cid >= 0 and q.owner and keys[q.owner] then
            local hold = stateOf(L, q.cid, keys[q.owner], cal and cal.day or nil).hold
            if hold > 0 then
                F.malus[id] = { mods = { att = -hold, def = -hold, block = -hold }, paths = q.paths, company = q.cid }
                held = held + 1
            end
        end
    end
    F.heldBackSquads = held
    F.idle = F.bonus <= 0 and held == 0
    note("battle: your " .. F.own .. " men in " .. tostring(F.ownSquads) .. " squads against " .. F.enemy .. " in " .. tostring(F.enemySquads) ..
        "; odds " .. round(F.odds, 2) .. ", bonus " .. round(F.bonus * 100) .. "%; " .. held .. " squads of companies hold back" ..
        (LIVE_WRITES and "" or " (LIVE_WRITES is false: nothing is written)"))
    fightPass(F)
end
local function fightEnd(why)
    local F = S.fight
    local back, gone = restoreAll()
    S.lastFight = { began = F.began, ended = os.date("%H:%M:%S"), why = why, own = F.own, enemy = F.enemy, odds = round(F.odds, 2),
        bonusPct = round(num(F.bonus) * 100), heldBackSquads = F.heldBackSquads, passes = F.passes, soldiers = F.counted,
        restored = back, goneBeforeRestore = gone }
    S.fight = { on = false }
    if back + gone > 0 then note("battle over (" .. tostring(why) .. "): the game's values back on " .. back .. " men, " .. gone .. " were gone") end
end
local function battleTick()
    local on = battleOn()
    if on and not S.fight.on then fightBegin()
    elseif not on and S.fight.on then fightEnd("the battle is over")
    elseif S.fight.on then fightPass(S.fight) end
end

-- ---------------------------------------------------------------- lever 3: the purse's month, the clamp, the hires
-- A lord's silver in the game down to his purse: changeSilver(-n) on his pawn (diplomacy's call; with a negative
-- amount on a lord proven 2026-12-12 21:29). Only downward. go false: only says what it would do.
local function clampLord(p, purse, go)
    local have, to = silverOf(p), math.max(0, math.floor(num(purse)))
    local what = { silverBefore = have, purse = to, by = math.max(0, have - to), done = false }
    if what.by <= 0 then what.why = "his silver is not above his purse"; return what end
    what.call = "lord:changeSilver(" .. (-what.by) .. ")"
    if not go then return what end
    note("clamp: calling " .. what.call .. " (silver " .. have .. ", purse " .. to .. ")")
    local ok, e = pcall(function() p:changeSilver(-what.by) end)
    if not ok then what.error = tostring(e) end
    what.silverAfter = isPawn(p) and silverOf(p) or nil
    what.done = ok and what.silverAfter ~= nil and what.silverAfter < have
    return what
end
-- The month's accounting for every lord: his purse earns, and every company of his is paid its full price again.
-- commit false: nothing is written, the answer says what would be. forced: run from the step, not at a month's
-- turn (the month is not marked as done).
local function monthRun(idx, months, commit, forced)
    local pl = player()
    if not pl then return nil, "the player's pawn was not found" end
    local sv = takeSurvey(pl, 0)                         -- (lords and hires never seen are booked here first)
    if not sv.scanned then return nil, "the squads could not be read" end
    local L = book()
    local out = { at = os.date("%H:%M:%S"), month = idx, months = months, forced = forced == true, committed = commit == true, lords = {} }
    for _, lord in ipairs(sv.order) do
        local rec = L.lords[lord.key]
        -- (a lord first seen in this very month has paid from his starting purse: not charged again at its turn)
        local fresh = type(rec) == "table" and rec.month == idx and not forced
        if not fresh then
            local e = lordMonth(L, lord, months)
            if commit then lordCommit(L, e, idx) end
            out.lords[#out.lords + 1] = { lord = e.lord, regions = e.regions, income = e.income, purseBefore = e.purseBefore, purseAfter = e.purseAfter,
                paid = #e.paid, unpaid = #e.unpaid, unpaidCompanies = e.unpaid, silver = e.silver, silverAbovePurse = e.over }
        end
    end
    if commit then
        if not forced then
            L.lastMonth = idx
            L.left = { month = idx, by = {} }            -- "left this month" starts anew
        end
        for _, o in ipairs(out.lords) do
            logLine(L, sv.day, o.lord .. ": purse " .. o.purseBefore .. " -> " .. o.purseAfter .. " (" .. o.regions .. " regions, " .. o.income ..
                " a month), paid " .. o.paid .. ", unpaid " .. o.unpaid)
        end
        API.store.save()
        S.home.rebuild = true
        syncPurses()                                     -- (the look's clamp brings his silver down to the new purse)
    end
    return out
end
-- from the look, when a month may have turned (flagged by month.begin, day.jump, a load, the plugin's start)
local function monthCheck()
    local coin = setting("HONEST_COIN", true) ~= false
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    if not coin and not feed then S.acct.check = false; return end
    local cal = calendar()
    local pl = cal and player() or nil
    if not pl then return end                            -- the menu or a loading screen: asked again at the next look
    S.acct.check = false
    local L = book()
    local idx = cal.idx
    if coin and L.lastMonth == nil then
        -- the first look at this game: every lord is seen for the first time (takeSurvey gives each his purse and
        -- pays his companies from it); no month's income yet
        takeSurvey(pl, 0)
        L.lastMonth = idx
        API.store.save()
        S.acct.last = { at = os.date("%H:%M:%S"), month = idx, firstLook = true }
        note("honest coin: first look at this game's lords (month " .. idx .. ")")
    elseif coin and idx > num(L.lastMonth) then
        local months = math.min(CATCH_UP, idx - math.floor(num(L.lastMonth)))
        local out, why = monthRun(idx, months, true, false)
        if not out then S.acct.check = true; error(why or "the month's accounting could not run") end   -- (asked again at the next look)
        S.acct.last = out
        note("honest coin: the accounting for month " .. idx .. " (" .. months .. " month(s)) for " .. #out.lords .. " lords")
    elseif not S.lordSeen or S.fedMonth ~= idx then
        takeSurvey(pl, 0)                                -- after a start or a load, and once a month: the lords, their men, who goes unfed
    end
    S.fedMonth = idx
end
-- a buy-off the claims plugin made since the last look, from its own record of its last click (plain Lua,
-- Bridge.G.claims.lastResult): the silver its payment added to the claimant's treasury. nil when there is none.
local function claimsPayment()
    local r = nil
    pcall(function()
        local c = Bridge.G.claims and Bridge.G.claims.lastResult
        if type(c) ~= "table" or c == S.claimsSeen then return end
        S.claimsSeen = c
        local w = c.what
        if c.kind == "buy_off" and c.ok == true and type(w) == "table" and type(w.silver) == "table" and type(w.silver.lord) == "table" then
            local b, a = tonumber(w.silver.lord.before), tonumber(w.silver.lord.after)
            if b and a and a > b then r = { amount = a - b } end
        end
    end)
    return r
end
-- Every look: each other lord's silver (his pawn by its remembered path: one number a lord). Silver that reached
-- him from the player through the claims plugin is his: into the purse first. Silver above the purse is brought
-- down to it at once (CLAMP_TREASURY and LIVE_WRITES; at most one clamp a lord a look). A fall in his silver, or a
-- company in the game's list not seen before, is a sign that he hired: the lords' armies are read again (at most
-- every HIRE_CHECK_S seconds, never during a battle) and the new company is booked at its full price.
local function coinTick()
    local coin = setting("HONEST_COIN", true) ~= false
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    if not coin and not feed then return end
    local list = S.lordSeen
    if not list then return end
    if coin then
        local pay = claimsPayment()
        local clampOn = LIVE_WRITES and setting("CLAMP_TREASURY", true) ~= false and not S.rested.clamp
        for _, e in ipairs(list) do
            local p = lookup(e.path)
            if p and isA(p, PAWN) then
                local s, prev = silverOf(p), e.silver
                if prev ~= nil and s ~= prev then
                    if pay and not pay.used and s - prev == pay.amount then
                        pay.used = true
                        local L = book()
                        local rec = L.lords[e.key]
                        if type(rec) == "table" then
                            rec.purse, rec.gifts = num(rec.purse) + pay.amount, num(rec.gifts) + pay.amount
                            e.purse = math.max(0, math.floor(rec.purse))
                            local cal = calendar()
                            logLine(L, cal and cal.day or nil, e.key .. ": " .. pay.amount .. " silver from you (the claims plugin's buy-off) counted into his purse")
                            API.store.save()
                            note("honest coin: " .. pay.amount .. " silver you paid " .. e.key .. " is counted into his purse")
                        end
                    elseif s < prev then
                        S.hireCheck = true               -- (only a sign that he may have hired, never a measure of what it cost)
                    end
                end
                e.over = (e.purse ~= nil and s > e.purse) and (s - e.purse) or 0
                if e.over > 0 and clampOn then
                    local w = clampLord(p, e.purse, true)
                    if w.done then
                        e.clamps, e.clamped = e.clamps + 1, e.clamped + w.by
                        s = w.silverAfter
                        e.over = math.max(0, s - e.purse)
                        e.clampError, S.clampFails = nil, 0
                        local rec = book().lords[e.key]
                        if type(rec) == "table" then rec.clamped = num(rec.clamped) + w.by end   -- (on disk with the next save)
                    else
                        e.clampError = w.error or "his silver stood unchanged after changeSilver"
                        S.clampFails = (S.clampFails or 0) + 1
                        if S.clampFails >= 5 then
                            S.rested.clamp = e.clampError
                            note("clamp: rested for this run after 5 failures in a row (" .. tostring(e.clampError) .. ")")
                        end
                    end
                end
                e.silver = s
            else
                e.silver = nil                           -- his pawn is not found by its path: the lords are read again
                S.hireCheck = true
            end
        end
        if pay and not pay.used then
            note("honest coin: a buy-off by the claims plugin (" .. pay.amount .. " silver) could not be matched to a lord's treasury: it is in no purse")
        end
    end
    if (S.ticks or 0) % HIRED_LOOK_TICKS == 0 then
        local hired = readHired()
        if hired then
            for id in pairs(hired) do
                if not (S.hiredSeen and S.hiredSeen[id]) then S.hireCheck = true end
            end
        end
    end
    if S.hireCheck and not S.fight.on and not battleOn() and os.clock() - (S.hireAt or 0) >= HIRE_CHECK_S then
        local pl = player()
        if pl then
            S.hireCheck, S.hireAt = false, os.clock()
            takeSurvey(pl, 0)
        end
    end
end

-- ---------------------------------------------------------------- unpaid and unfed companies are sent home
-- NEW KIND (never run before; 2026-12-12). ONE game call that asks the game to disband ONE squad of another lord's
-- company ("If one of the unit is disbanded, the whole company gets disbanded": the game's own help text). Two
-- candidates in ManorLords.hpp, the handle passed as { Value = id } as IsValidSquad and GetSquad take it:
--   via "pawn":      APawnCPP:disbandSquad(FSquadHandle squadID), called on the pawn of the lord who hired the squad
--   via "component": USquadComponent:RequestDisbandSquad(FSquadHandle Squad)
-- Called from two places only: the step "send_home" and homeTick below. Returns ok (the call returned), what.
local function gameSendHome(sc, lord, squad, via, info)
    info = info or {}
    local what = { via = via, squad = squad, company = info.company, lord = info.lord, men = info.men }
    if via == "pawn" then
        if not isPawn(lord) then return false, { refused = "the pawn of the lord who hired the company was not found" } end
        what.call = "lord:disbandSquad({ Value = " .. squad .. " })"
    else
        if not valid(sc) then return false, { refused = "the squad component was not found" } end
        what.call = "SquadComponent:RequestDisbandSquad({ Value = " .. squad .. " })"
    end
    note("send home: calling " .. what.call .. " (company " .. tostring(what.company) .. ", squad " .. squad .. ", lord " ..
        tostring(what.lord) .. ", men " .. tostring(what.men) .. ")")
    local ok, e = pcall(function()
        if via == "pawn" then lord:disbandSquad({ Value = squad }) else sc:RequestDisbandSquad({ Value = squad }) end
    end)
    if not ok then what.error = tostring(e) end
    pcall(function() what.squadStillThere = sc:IsValidSquad({ Value = squad }) == true end)
    note("send home: " .. (ok and "the call returned" or ("the call failed: " .. tostring(e))) .. "; right after it the squad is " ..
        (what.squadStillThere and "still there" or "gone"))
    return ok, what
end
-- how a company's squads stand now (ids looked up afresh): the squads of this company that are still there and
-- still the lord's, whether one of them is engaged or fleeing, the living men in their lists
local function companyStanding(sc, cid, lordAddr, ids)
    local standing, busy, men = {}, false, 0
    for _, id in ipairs(ids or {}) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            if math.floor(tonumber(q.companyID) or -1) ~= cid or math.floor(num(q.squadType)) ~= 2 then return end
            local p = q.ownerPawn
            if not (valid(p) and addr(p) == lordAddr) then return end     -- never a squad that is not that lord's
            if q.isEngaged == true or math.floor(num(q.Control)) == FLEEING then busy = true end
            local arr = q.unitArr
            for j = 1, #arr do local x = arr[j]:get(); if valid(x) and x.dead ~= true then men = men + 1 end end
            standing[#standing + 1] = id
        end)
    end
    return standing, busy, men
end
-- is the automatic path on? Returns on, and its state in words (for fair_fight_status)
local function homeState()
    if not LIVE_WRITES then return false, "off: LIVE_WRITES is false" end
    if not SEND_HOME_PROVEN then return false, "off: SEND_HOME_PROVEN is false (the step send_home has not passed in the game yet)" end
    if setting("SEND_HOME_UNPAID", true) == false then return false, "off: the setting SEND_HOME_UNPAID" end
    if setting("HONEST_COIN", true) == false and setting("FEED_HIS_ARMY", true) == false then
        return false, "off: the settings HONEST_COIN and FEED_HIS_ARMY are both off"
    end
    if S.home.rested then return false, "rested for this run: " .. tostring(S.home.rested) end
    return true, "on"
end
-- a company has left after a call of this file's: counted for the run and for the month, and forgotten
local function homeGone(item)
    local H = S.home
    H.sentRun = (H.sentRun or 0) + 1
    local cal = calendar()
    local L = book()
    if cal then
        if type(L.left) ~= "table" or L.left.month ~= cal.idx or type(L.left.by) ~= "table" then L.left = { month = cal.idx, by = {} } end
        L.left.by[item.lord] = int(L.left.by[item.lord]) + 1
    end
    local k = tostring(item.id)
    L.unpaid[k], L.unfed[k], L.companies[k], L.bought[k] = nil, nil, nil, nil
    logLine(L, cal and cal.day or nil, item.lord .. ": company " .. item.id .. " (" .. tostring(item.men) .. " men, " .. tostring(item.why) ..
        ") left after " .. item.calls .. " call(s)")
    API.store.save()
    S.survey = nil
    note("send home: company " .. item.id .. " of " .. item.lord .. " (" .. tostring(item.why) .. ") has left")
end
-- From the look: at most ONE company a look, never while a battle of the player's is on, never a company with a
-- squad engaged or fleeing. One call on one squad; at the next look, if squads of the company still stand, its
-- next squad, at most HOME_CALLS calls; then the company "would not leave" for this run and holds back instead.
-- A call that throws rests the whole path for the run (the step "retry" clears it).
local function homeTick()
    local H = S.home
    local on, state = homeState()
    H.state = state
    if not on then return end
    if S.fight.on or battleOn() then H.state = "waiting for a battle of yours to end"; return end
    if H.rebuild then
        local L = book()
        H.queue = {}
        if next(L.unpaid) == nil and next(L.unfed) == nil then H.rebuild = false; H.state = "on: no company is unpaid or unfed"; return end
        local pl = player()
        local cal = calendar()
        if not (pl and cal) then return end
        H.rebuild = false
        local sv = takeSurvey(pl, ROSTER_S)
        H.rebuild = false                                -- (the survey's own bookkeeping may have asked again: this is that rebuild)
        for _, lord in ipairs(sv.order) do
            for _, c in ipairs(lord.companies) do
                local st = stateOf(L, c.id, lord.key, cal.day)
                if st.out and not H.stuck[c.id] then
                    local ids = {}
                    for i, id in ipairs(c.squads) do ids[i] = id end
                    H.queue[#H.queue + 1] = { id = c.id, lord = lord.key, lordAddr = lord.addr, squads = ids, men = c.men, calls = 0, tried = {},
                        why = (st.unpaid and st.unfed) and "unpaid and unfed" or st.unpaid and "unpaid" or "unfed" }
                end
            end
        end
    end
    local item = H.queue[1]
    if not item then H.state = "on: nothing to do"; return end
    H.state = "on: " .. #H.queue .. " companies to send home"
    local sc = squadComp()
    if not sc then return end
    local standing, busy, men = companyStanding(sc, item.id, item.lordAddr, item.squads)
    local hired = readHired()
    if #standing == 0 or (hired ~= nil and hired[item.id] == nil) then
        table.remove(H.queue, 1)
        if item.calls > 0 then homeGone(item) end        -- (gone with no call of ours: the game's own doing, not counted)
        return
    end
    if busy then                                         -- engaged or fleeing: not now; the next company gets its turn
        table.remove(H.queue, 1)
        H.queue[#H.queue + 1] = item
        return
    end
    local squad = nil
    for _, id in ipairs(standing) do if not item.tried[id] then squad = id; break end end
    if item.calls >= HOME_CALLS or not squad then
        H.stuck[item.id] = true
        table.remove(H.queue, 1)
        note("send home: company " .. item.id .. " of " .. item.lord .. " would not leave after " .. item.calls .. " call(s): it holds back instead")
        return
    end
    local pl = player()
    local lord = pl and lordPawn(addr(pl), item.lordAddr) or nil
    item.calls, item.tried[squad], item.men = item.calls + 1, true, men
    H.calls = (H.calls or 0) + 1
    local ok, what = gameSendHome(sc, lord, squad, SEND_HOME_VIA, { company = item.id, lord = item.lord, men = men })
    H.lastCall = { at = os.date("%H:%M:%S"), ok = ok == true, what = what }
    if what.error then
        H.rested = what.error
        note("send home: rested for this run (the call failed: " .. tostring(what.error) .. ")")
    elseif what.refused then
        H.stuck[item.id] = true
        table.remove(H.queue, 1)
    end
end

-- ---------------------------------------------------------------- lever 2: the account and the buy-off
-- a company's price to the player who buys it off: its monthly price times PRICE_FACTOR, less a tenth for each
-- point of its goodwill toward the player (at most half off). Returns the price in silver, the share taken off,
-- the company's key (or nil).
local function priceOf(c)
    local name, goodwill = companyRecord(c)
    local off = 0
    if goodwill and goodwill > 0 then off = math.min(0.5, 0.1 * goodwill) end
    local factor = math.max(0, num(setting("PRICE_FACTOR", 1.0)))
    return math.max(1, math.floor(num(c.price) * factor * (1 - off) + 0.5)), off, name
end
-- what the price is taken in: silver when the treasury covers it, else Influence at INFLUENCE_PER_SILVER when
-- that covers it. Returns "silver" / "influence" / nil, the amount taken, the price in Influence (nil: not offered)
local function payWith(price, silver, influence)
    local rate = math.max(0, num(setting("INFLUENCE_PER_SILVER", 3)))
    local inf = rate > 0 and math.ceil(price * rate) or nil
    if silver >= price then return "silver", price, inf end
    if inf and influence >= inf then return "influence", inf, inf end
    return nil, price, inf
end
-- Everything the button and its tooltip say about one lord, as plain values. maxAge: how old the survey may be.
local function account(pl, oa, maxAge)
    local sv = takeSurvey(pl, maxAge)
    local cal = calendar()
    local day = cal and cal.day or nil
    local acc = { silver = silverOf(pl), influence = influenceOf(pl), playerMen = sv.playerMen, day = day }
    local lord = oa and sv.lords[oa] or nil
    if not lord then acc.problem = "the region's lord is not among the lords read (pawn " .. hex(oa) .. ")"; return acc end
    local L = book()
    local coin = setting("HONEST_COIN", true) ~= false
    acc.lord, acc.lordAddr, acc.regions, acc.lordSilver, acc.men = lord.key, oa, lord.regions, lord.silver, lord.men
    acc.income, acc.feeds = incomeOf(lord.regions), lord.feeds
    local rec = L.lords[lord.key]
    acc.purse = (coin and type(rec) == "table") and math.floor(num(rec.purse)) or nil
    acc.companies, acc.cost, acc.unpaid, acc.unfed, acc.out, acc.bought, acc.payable, acc.stuck = #lord.companies, 0, 0, 0, 0, 0, 0, 0
    local left, offer, unpriced = acc.income, nil, 0
    for _, c in ipairs(lord.companies) do
        local price = c.price or 0
        acc.cost = acc.cost + price
        if left >= price then left = left - price; acc.payable = acc.payable + 1 end   -- what one month's earnings pay for, strongest first
        local st = stateOf(L, c.id, lord.key, day)
        if st.unpaid then acc.unpaid = acc.unpaid + 1 end
        if st.unfed then acc.unfed = acc.unfed + 1 end
        if st.out then
            acc.out = acc.out + 1
            if S.home.stuck[c.id] then acc.stuck = acc.stuck + 1 end
        end
        if st.bought then acc.bought = acc.bought + 1 end
        -- the offer: the strongest company that holds back for no reason yet (they are sorted strongest first)
        if not st.out and not st.bought then
            if price > 0 then offer = offer or c else unpriced = unpriced + 1 end
        end
    end
    acc.unpriced = unpriced
    acc.left = 0
    if cal and type(L.left) == "table" and L.left.month == cal.idx and type(L.left.by) == "table" then acc.left = int(L.left.by[lord.key]) end
    acc.sendHome = (homeState()) == true
    if offer then
        local price, off, name = priceOf(offer)
        local pay, amount, inf = payWith(price, acc.silver, acc.influence)
        acc.offer = { id = offer.id, men = offer.men, monthly = offer.price, price = price, off = off, title = companyTitle(name),
            pay = pay, amount = amount, influence = inf }
    end
    acc.bonus, acc.odds = 0, 0
    if setting("OUTNUMBERED", true) ~= false then acc.bonus, acc.odds = oddsBonus(lord.men, sv.playerMen) end
    acc.ready = acc.offer ~= nil and acc.offer.pay ~= nil and S.broken.buy == nil and day ~= nil
    return acc
end
-- The buy-off. go false: only what it would do. The price leaves the player (changeSilver(-n): diplomacy's call;
-- or pawn.influence = n: the events plugin's write); it goes to the company, not to the lord. Then the company is
-- bought for BOUGHT_DAYS in the plugin's records. Returns ok, what.
local function buy(pl, acc, go)
    local o = acc.offer
    if S.broken.buy then return false, { refused = "not tried again in this run (" .. tostring(S.broken.buy) .. ")" } end
    if not o then return false, { refused = "this lord has no hired company that does not hold back already (or its price is not known)" } end
    if not o.pay then return false, { refused = "neither your treasury nor your Influence covers the price (" .. o.price .. " silver)" } end
    if not acc.day then return false, { refused = "the calendar could not be read" } end
    local days = math.max(1, int(setting("BOUGHT_DAYS", 30)))
    local what = { lord = acc.lord, company = o.id, men = o.men, payWith = o.pay, amount = o.amount, priceInSilver = o.price, days = days }
    if not go then
        what.would = (o.pay == "silver") and ("player:changeSilver(" .. (-o.amount) .. ")") or ("player.influence = " .. math.max(0, acc.influence - o.amount))
        return true, what
    end
    if o.pay == "silver" then
        what.before = silverOf(pl)
        note("buy off: calling player:changeSilver(" .. (-o.amount) .. ") for company " .. o.id .. " of " .. tostring(acc.lord))
        local ok, e = pcall(function() pl:changeSilver(-o.amount) end)
        what.after = isPawn(pl) and silverOf(pl) or nil
        if not ok or what.after == nil or what.after >= what.before then
            what.error = ok and "the treasury stood unchanged after changeSilver" or tostring(e)
            S.broken.buy = what.error
            return false, what
        end
    else
        what.before = influenceOf(pl)
        local now = math.max(0, math.floor(what.before - o.amount))
        note("buy off: writing player.influence = " .. now .. " (was " .. what.before .. ") for company " .. o.id .. " of " .. tostring(acc.lord))
        local ok, e = pcall(function() pl.influence = now end)
        what.after = isPawn(pl) and influenceOf(pl) or nil
        if not ok or what.after == nil or what.after >= what.before then
            what.error = ok and "your Influence stood unchanged after the write" or tostring(e)
            S.broken.buy = what.error
            return false, what
        end
    end
    local L = book()
    L.bought[tostring(o.id)] = { lord = acc.lord, till = acc.day + days, on = acc.day, paid = o.amount, with = o.pay }
    logLine(L, acc.day, "bought off company " .. o.id .. " of " .. tostring(acc.lord) .. " (" .. o.men .. " men) for " .. o.amount .. " " .. o.pay ..
        ", until day " .. (acc.day + days))
    API.store.save()
    what.boughtTillDay = acc.day + days
    note("buy off: company " .. o.id .. " of " .. tostring(acc.lord) .. " is bought for " .. days .. " days (" .. o.amount .. " " .. o.pay .. ")")
    return true, what
end
-- The tooltip: the whole account, short lines; each only when it has something to say.
local function btnTip(acc)
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    if not LIVE_WRITES then add(T("Not switched on yet.")) end
    local boughtPct = 100 - int(pct("HOLD_BACK", 75, 0, 90) * 100)
    local outPct = 100 - int(pct("UNPAID_HOLD_BACK", 75, 0, 90) * 100)
    if S.broken.buy then
        add(T("The mod could not do this in the game. Nothing was taken from you."))
    else
        local o = acc.offer
        add(T("Pay the strongest hired company of this lord that does not hold back yet, so that it holds back in battle against you."))
        add(T("Its men then fight with {p}% of their attack, defence and block. Days it lasts: {d}.",
            { p = boughtPct, d = math.max(1, int(setting("BOUGHT_DAYS", 30))) }))
        if o then
            if o.title then add(T("Company: {name}. Men in it: {m}.", { name = o.title, m = o.men }))
            else add(T("Men in the company: {m}.", { m = o.men })) end
            if o.off > 0 then add(T("The company thinks well of you: {pct}% off its price.", { pct = int(o.off * 100) })) end
            if o.pay == "silver" then
                add(T("Cost: {price} silver from your treasury. You have: {n}.", { price = o.amount, n = acc.silver }))
            elseif o.pay == "influence" then
                add(T("Your treasury cannot cover the {s} silver, so the cost is {price} Influence. You have: {n}.",
                    { s = o.price, price = o.amount, n = acc.influence }))
            elseif o.influence then
                add(T("Cost: {s} silver, or {price} Influence. You have {a} silver and {b} Influence: a click does nothing.",
                    { s = o.price, price = o.influence, a = acc.silver, b = acc.influence }))
            else
                add(T("Cost: {price} silver from your treasury. You have only {n}: a click does nothing.", { price = o.price, n = acc.silver }))
            end
        elseif acc.companies == 0 then
            add(T("This lord has no hired company: a click does nothing."))
        elseif (acc.unpriced or 0) > 0 then
            add(T("The price of this lord's hired companies is not known: a click does nothing."))
        else
            add(T("Every hired company of this lord holds back already: a click does nothing."))
        end
    end
    if acc.purse then
        add(T("This lord's coin: {p} silver in hand, {n} silver earned a month (regions held: {k}).", { p = acc.purse, n = acc.income, k = acc.regions }))
    end
    if acc.companies > 0 then
        add(T("Hired companies: {c}, costing {m} silver a month: this lord pays what you would pay.", { c = acc.companies, m = acc.cost }))
        if acc.purse then
            add(T("Companies a month's earnings pay for: {a} of {c}.", { a = acc.payable, c = acc.companies }))
            if acc.unpaid > 0 then add(T("Unpaid now: {u}.", { u = acc.unpaid })) end
        end
        if acc.unfed > 0 then
            add(T("Regions held: {k}, feeding {f} men. Men under arms: {e}. Companies that go unfed: {x}.",
                { k = acc.regions, f = acc.feeds, e = acc.men, x = acc.unfed }))
        end
        if acc.out > 0 then
            if acc.sendHome and acc.stuck == 0 then
                add(T("Unpaid and unfed companies leave this lord's service."))
            else
                add(T("In battle against you the men of unpaid and unfed companies fight with {p}% of their attack, defence and block.", { p = outPct }))
            end
        end
        if acc.bought > 0 then
            add(T("Bought by you: {b}. In battle against you their men fight with {p}% of their attack, defence and block.", { b = acc.bought, p = boughtPct }))
        end
    end
    if acc.left > 0 then add(T("Companies that left this lord's service this month, unpaid or unfed: {n}.", { n = acc.left })) end
    if acc.bonus > 0 then
        add(T("Men under arms: this lord {e}, you {o}.", { e = acc.men, o = acc.playerMen }) .. " " ..
            T("Outnumbered like this, your men fight harder: +{x}% attack, defence and block.", { x = int(acc.bonus * 100) }))
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------- the button on the game's region view
-- The claims plugin's recipe for "By the sword", proven in the live game 2026-12-12 21:01, copied call for call:
-- the region view is MainUICPP_C.regionViewOverlay (regionViewOverlay_C), found again by its remembered path; the
-- button is the game's own text button menuButton_C, made by WidgetBlueprintLibrary:Create(pc, menuButton_C, pc)
-- and hung in claimOptions_HB with AddChildToHorizontalBox; its TextBlock is the label, the SizeBox inside its
-- Button_35 is let go to the label's width, Button_35 carries the tooltip and is asked IsPressed / IsHovered by
-- the platform's frame service. Not ready, it is dimmed (SetRenderOpacity), never disabled, so the tooltip shows.
-- This button is this plugin's own whether or not the claims plugin runs: it is remembered by its path; with the
-- path forgotten, only a menuButton_C that wears THIS label is taken for it (never "By the sword"); and it is the
-- only widget this file ever takes out of a box. Should another text button hang after it in the box (By the
-- sword, made later), ours is taken out and added again, so that it stands last (at most MAX_MOVES times a run).
local UI = {
    OVERLAY_FIELD = "regionViewOverlay", OVERLAY_CLASS = "regionViewOverlay_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    BUTTON = "/Game/UI/Common/menuButton.menuButton_C", BUTTON_CLASS = "menuButton_C",
    PLACE = "claimOptions_HB", PLACE_CLASS = "HorizontalBox",
    CONFIRM = "confirm_canvas",         -- the game's "are you sure" window on the view: ours is collapsed while it is up
    FONT = 15,                          -- the label's size (the claims plugin's)
    DIM = 0.45,                         -- the button's opacity while not ready
    WATCH_S = 0.5,                      -- the frame service asks this often whether the view opened, closed or shows another region
    CLICK_GAP_S = 0.6,                  -- two releases closer than this are one click
    MAX_FAILS = 3,                      -- making or hanging the button is given up for this run after so many failures
    MAX_MOVES = 3,
    VISIBLE = 0, COLLAPSED = 1,         -- ESlateVisibility
}
local function btnFail(where, e) S.btn.error = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e) end
local function mainUi()
    local m = lookup(S.mainPath)
    if m then return m end
    S.mainPath = nil
    local ok, f = pcall(FindFirstOf, MAIN_UI)
    if ok and valid(f) then
        S.mainPath = pathOf(f)
        return f
    end
    return nil
end
-- the region view, by its remembered path; else (main: the main screen if the caller has it, false: do not search)
-- as the main screen's field regionViewOverlay, its class checked by name
local function btnOverlay(main)
    local W = S.btn
    local ov = lookup(W.ovPath)
    if ov then return ov end
    W.ovPath = nil
    if main == false then return nil end
    main = main or mainUi()
    if not main then return nil end
    ov = part(main, UI.OVERLAY_FIELD)
    if not ov then return nil end
    local path, cls = pathOf(ov)
    if not (path and cls == UI.OVERLAY_CLASS) then return nil end
    W.ovPath = path
    return ov
end
local function viewUp(ov)
    local ok, v = pcall(function() return ov:IsVisible() end)
    return ok and v == true
end
local function viewRegion(ov)
    local r = part(ov, "selectedRegion")
    if r and isA(r, REGION) then return r end
    return nil
end
local function confirmUp(ov)
    if not UI.CONFIRM then return false end
    local c = part(ov, UI.CONFIRM)
    if not c then return false end
    local ok, v = pcall(function() return c:IsVisible() end)
    return ok and v == true
end
-- whose a region is: "yours", "lord" (another lord's, with his pawn's address) or "nobody"
local function ownerOf(region, pl)
    local who, oa, mine = "nobody", nil, addr(pl)
    pcall(function()
        local own = region.ownerPawn
        if valid(own) then oa = addr(own); who = (mine ~= nil and oa == mine) and "yours" or "lord" end
    end)
    return who, oa
end
local function btnHide()
    local W = S.btn
    W.shown, W.ready, W.pressed = false, false, nil
    local w = lookup(W.path)
    if not w then return end
    pcall(function() if w:GetVisibility() ~= UI.COLLAPSED then w:SetVisibility(UI.COLLAPSED) end end)
end
local function btnMake()
    local lib, cls = lookup(UI.LIB), lookup(UI.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    note("button: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc)")
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave nothing" .. (ok and "" or (": " .. tostring(w))) end
    pcall(function() w.FontSize = UI.FONT end)
    return w
end
-- one of ours already hanging in the box (its path was forgotten): a menuButton_C that wears OUR label
local function btnAdopt(box)
    local found = nil
    pcall(function()
        for i = 0, math.min(int(box:GetChildrenCount()), 40) - 1 do
            local c = box:GetChildAt(i)
            if valid(c) and select(2, pathOf(c)) == UI.BUTTON_CLASS then
                local words = c.TextBlock:GetText():ToString()
                if words == T("Buy off his hired men") or words == "Buy off his hired men" then found = c; return end
            end
        end
    end)
    return found
end
-- does another text button hang after ours in the box?
local function btnBehind(box, myPath)
    local mine, other = nil, nil
    pcall(function()
        for i = 0, math.min(int(box:GetChildrenCount()), 40) - 1 do
            local c = box:GetChildAt(i)
            if valid(c) then
                local path, cls = pathOf(c)
                if path == myPath then mine = i elseif cls == UI.BUTTON_CLASS then other = i end
            end
        end
    end)
    return mine ~= nil and other ~= nil and other > mine
end
-- Our button, hanging in its box as the last text button: the remembered one, else one found in the box by our
-- label, else, with make, a new one. Returns it, or nil and why.
local function btnHang(ov, make)
    local W = S.btn
    local box = part(ov, UI.PLACE)
    local boxPath, boxClass = nil, nil
    if box then boxPath, boxClass = pathOf(box) end
    if not (boxPath and boxClass == UI.PLACE_CLASS) then
        return nil, "the region view's " .. UI.PLACE .. " is not there as a " .. UI.PLACE_CLASS .. " (found: " .. tostring(boxClass) .. ")"
    end
    local w = lookup(W.path)
    if w and select(2, pathOf(w)) ~= UI.BUTTON_CLASS then w = nil end
    if not w then
        W.path = nil
        w = btnAdopt(box)
        local path = w and pathOf(w) or nil
        if path then W.path, W.tip = path, nil else w = nil end
    end
    if not w then
        if not make then return nil, "not made yet" end
        if (W.failures or 0) >= UI.MAX_FAILS then
            return nil, "not tried again in this run after " .. W.failures .. " failures (fair_fight_step { step = \"retry\", go = true } lets it try again)"
        end
        local why
        w, why = btnMake()
        local path = w and pathOf(w) or nil
        if not path then W.failures = (W.failures or 0) + 1; return nil, why or "the new button has no path" end
        W.path, W.tip, W.made, W.again = path, nil, (W.made or 0) + 1, true
        if not lookup(path) then note("button: the new button is not found again by its path: clicks on it cannot be seen") end
    end
    local parent = nil
    pcall(function() local p = w:GetParent(); if valid(p) then parent = p end end)
    if parent and pathOf(parent) ~= boxPath then
        note("button: ours hangs in another box: RemoveFromParent()")
        pcall(function() w:RemoveFromParent() end)
        parent = nil
    elseif parent and (W.moves or 0) < UI.MAX_MOVES and btnBehind(box, W.path) then
        note("button: another text button hangs after ours: ours is taken out and added again as the last")
        W.moves = (W.moves or 0) + 1
        pcall(function() w:RemoveFromParent() end)
        parent = nil
        pcall(function() local p = w:GetParent(); if valid(p) then parent = p end end)
    end
    if not parent then
        if (W.attached or 0) < 5 then note("button: " .. UI.PLACE .. ":AddChildToHorizontalBox(button)") end
        local ok, e = pcall(function()
            local slot = box:AddChildToHorizontalBox(w)
            if valid(slot) then
                pcall(function() slot:SetPadding({ Left = 8.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }); slot:SetVerticalAlignment(2) end)
            end
        end)
        local hangs = false
        pcall(function() hangs = valid(w:GetParent()) end)
        if not (ok and hangs) then
            W.failures = (W.failures or 0) + 1
            return nil, "AddChildToHorizontalBox" .. (ok and " left the button hanging nowhere" or (" failed: " .. tostring(e)))
        end
        W.attached = (W.attached or 0) + 1
    end
    return w
end
-- the button's label, size, tooltip and looks: each written only when it differs, each on its own
local function btnDress(w, acc)
    local W = S.btn
    local function try(what, fn) local ok, e = pcall(fn); if not ok then btnFail(what, e) end end
    local tb, b = part(w, "TextBlock"), part(w, "Button_35")
    if tb then
        try("label", function()
            local label = T("Buy off his hired men")
            if tb:GetText():ToString() ~= label then tb:SetText(FText(label)) end
        end)
        try("font", function()
            local f = tb.Font
            if int(f.Size) ~= UI.FONT then f.Size = UI.FONT; tb:SetFont(f) end
        end)
    end
    if b then
        try("width", function()
            local sb = b:GetChildAt(0)
            if valid(sb) and select(2, pathOf(sb)) == "SizeBox" and num(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
        end)
        try("tooltip", function()
            local text = btnTip(acc)
            if W.tip ~= text or W.tipOn ~= W.path then
                b:SetToolTipText(FText(text))
                W.tip, W.tipOn = text, W.path
            end
        end)
    end
    try("enabled", function() if w:GetIsEnabled() == false then w:SetIsEnabled(true); W.enabled = (W.enabled or 0) + 1 end end)
    try("dimmed", function()
        local want = acc.ready and 1 or UI.DIM
        if math.abs(num(w:GetRenderOpacity()) - want) > 0.01 then w:SetRenderOpacity(want) end
    end)
    try("shown", function() if w:GetVisibility() ~= UI.VISIBLE then w:SetVisibility(UI.VISIBLE) end end)
end
-- The look (every 3 seconds; at once from the frame's watch when the view or the region changed, and after a
-- click). Closed view: one path lookup and one visibility read, nothing else.
local function btnLook(main)
    local W = S.btn
    W.looks = (W.looks or 0) + 1
    if setting("BUY_OFF", true) == false or S.frameOn ~= true or S.rested.button then
        if W.shown then btnHide() end
        W.off, W.open, W.region, W.confirm = true, false, nil, false
        return
    end
    W.off = false
    local ov = btnOverlay(main)
    if not (ov and viewUp(ov)) then
        if W.shown then btnHide() end
        W.open, W.region, W.confirm, W.ready = false, nil, false, false
        return
    end
    local region = viewRegion(ov)
    local ra = region and addr(region) or nil
    local confirm = confirmUp(ov)
    W.open, W.region, W.confirm = true, ra, confirm
    local pl = (ra and not confirm) and player() or nil
    local who, oa = nil, nil
    if pl then who, oa = ownerOf(region, pl) end
    if who ~= "lord" then btnHide(); return end          -- no region, the confirm window, the player's own or nobody's
    local acc = account(pl, oa, ROSTER_S)
    if acc.problem then btnFail("account", acc.problem); btnHide(); return end
    local w, why = btnHang(ov, true)
    if not w then
        btnFail("button", why)
        W.shown, W.ready = false, false
        return
    end
    btnDress(w, acc)
    W.shown, W.ready, W.lord = true, acc.ready == true, acc.lord
end
-- the one way a click buys a company off: everything read afresh (the view, the region, the lords, the treasury)
local function btnPress()
    local ov = btnOverlay(false)
    if not (ov and viewUp(ov)) then return false, { refused = "the region view is not open" } end
    if confirmUp(ov) then return false, { refused = "the game's confirm window is up" } end
    local region, pl = viewRegion(ov), player()
    if not (region and pl) then return false, { refused = "no region is picked, or the player's pawn was not found" } end
    local who, oa = ownerOf(region, pl)
    if who ~= "lord" then return false, { refused = "the region does not belong to another lord" } end
    local acc = account(pl, oa, 0)
    if acc.problem then return false, { refused = acc.problem } end
    return buy(pl, acc, LIVE_WRITES)                     -- not switched on: only what it would have done
end
local function btnClick()
    local W = S.btn
    local now = os.clock()
    if now - (W.clickAt or 0) < UI.CLICK_GAP_S then return end
    W.clickAt = now
    W.clicks = (W.clicks or 0) + 1
    local ok, what = btnPress()
    W.last = { at = os.date("%H:%M:%S"), ok = ok == true, live = LIVE_WRITES, what = what }
    if what and what.refused then note("buy off: nothing done, " .. tostring(what.refused))
    elseif what and what.would then note("buy off: not switched on; a click would have done: " .. tostring(what.would)) end
    local okl, e = pcall(btnLook, false)
    if not okl then btnFail("look after the click", e) end
end
local function btnPoll(W)
    local w = lookup(W.path)
    local b = w and part(w, "Button_35") or nil
    if not b then W.pressed = nil; return end
    local down, over = b:IsPressed() == true, b:IsHovered() == true
    local was = W.pressed
    W.pressed = down or nil
    if was and not down and over then btnClick() end
end
local function btnWatch(W)
    local ov = lookup(W.ovPath)
    if not ov then return end
    local up = viewUp(ov)
    local ra, confirm = nil, false
    if up then
        local r = viewRegion(ov)
        ra = r and addr(r) or nil
        confirm = confirmUp(ov)
    end
    if W.again or up ~= (W.open == true) or ra ~= W.region or confirm ~= (W.confirm == true) then
        W.again = nil
        btnLook(false)
    end
end

-- ---------------------------------------------------------------- the look and the frame
-- a part of the work ran: a failure is kept; five in a row and that part rests for the run (retry lets it try again)
local function ran(what, ok, e)
    if ok then S.fails[what] = nil; return end
    fail(what, e)
    S.fails[what] = (S.fails[what] or 0) + 1
    if S.fails[what] >= 5 and not S.rested[what] then
        S.rested[what] = tostring(e)
        if what == "battle" then pcall(restoreAll); S.fight = { on = false } end
        if what == "button" then S.btn.pressed = nil; pcall(btnHide); S.btn.off = true end
        note(what .. ": rested for this run after 5 failures in a row (" .. tostring(e) .. ")")
    end
end
local function tick()
    local t0 = os.clock()
    S.ticks = (S.ticks or 0) + 1
    if S.acct.check and not S.rested.month then
        local ok, e = pcall(monthCheck)
        ran("month", ok, e)
    end
    if not S.rested.coin then
        local ok, e = pcall(coinTick)
        ran("coin", ok, e)
    end
    if not S.rested.battle then
        local ok, e = pcall(battleTick)
        ran("battle", ok, e)
    end
    if not S.rested.home then
        local ok, e = pcall(homeTick)
        ran("home", ok, e)
    end
    if not S.rested.button then
        local okm, main = pcall(mainUi)
        if not (okm and main) then main = nil end
        local ok, e = pcall(btnLook, main or false)
        ran("button", ok, e)
    end
    S.tickMs = (os.clock() - t0) * 1000
end
local function frame()
    local W = S.btn
    if not API or W.off ~= false or S.rested.button then return end
    if W.shown then
        local ok, e = pcall(btnPoll, W)
        if not ok then W.pressed = nil end
        ran("button", ok, e)
    end
    if UI.WATCH_S <= 0 then return end
    local now = os.clock()
    if now - (W.watchAt or 0) < UI.WATCH_S then return end
    W.watchAt = now
    local ok, e = pcall(btnWatch, W)
    ran("button", ok, e)
end

-- ---------------------------------------------------------------- commands
local function fightOut(F)
    if not F.on then return { on = false, last = S.lastFight or "none in this run" } end
    return { on = true, began = F.began, regions = hexList(F.regions), yourMen = F.own, yourSquads = count(F.mine), enemyMen = F.enemy,
        enemySquads = F.enemySquads, odds = round(F.odds, 2), bonusPct = round(num(F.bonus) * 100), heldBackSquads = F.heldBackSquads,
        idle = F.idle == true, passes = F.passes, soldiers = F.counted, problem = F.problem }
end
-- what the look knows of each lord's silver: the last read, his purse, what this run clamped
local function seenOut()
    local list = {}
    for i, e in ipairs(S.lordSeen or {}) do
        list[i] = { lord = e.key, silverNow = e.silver or "his pawn was not found at the last look", purse = e.purse or "none",
            silverAbovePurse = e.over or 0, clampsThisRun = e.clamps or 0, clampedThisRun = e.clamped or 0, clampError = e.clampError }
    end
    return list
end
local function lordsOut(sv, L, day)
    local seen = {}
    for _, e in ipairs(S.lordSeen or {}) do seen[e.key] = e end
    local list = {}
    for i, lord in ipairs(sv.order) do
        local rec = L.lords[lord.key]
        local s = seen[lord.key]
        local e = { lord = i, name = lord.key, pawn = hex(lord.addr), regions = lord.regions, silverNow = lord.silver,
            purse = type(rec) == "table" and math.floor(num(rec.purse)) or "none yet", income = incomeOf(lord.regions),
            clampsThisRun = s and s.clamps or 0, clampedThisRun = s and s.clamped or 0,
            clampedInAll = type(rec) == "table" and num(rec.clamped) or 0, yourSilverCountedIn = type(rec) == "table" and num(rec.gifts) or 0,
            menUnderArms = lord.men, ownMen = lord.ownMen, landFeedsMen = lord.feeds, companiesUnfed = lord.unfed, companies = {} }
        local left = e.income
        for _, c in ipairs(lord.companies) do
            local st = stateOf(L, c.id, lord.key, day)
            local key = companyRecord(c)
            local covered = left >= (c.price or 0)
            if covered then left = left - (c.price or 0) end
            e.companies[#e.companies + 1] = { company = c.id, men = c.men, squads = c.squads,
                gameCost = c.cost or "not in the game's list of hired companies", price = c.price, pricedPerMan = c.perMan or nil,
                state = stateWords(st), unpaid = st.unpaid, unfed = st.unfed, bought = st.bought,
                holdsBackPct = int(st.hold * 100), boughtDaysLeft = st.daysLeft, aMonthsEarningsPayIt = covered,
                wouldNotLeave = S.home.stuck[c.id] or nil, name = key }
        end
        list[i] = e
    end
    return list
end
local function buttonOut()
    local W = S.btn
    local w = lookup(W.path)
    if not w then return "not made" end
    local r = { path = W.path }
    pcall(function() r.isVisible = w:IsVisible() == true end)
    pcall(function() r.visibility = int(w:GetVisibility()) end)
    pcall(function() r.opacity = num(w:GetRenderOpacity()) end)
    pcall(function() local p = w:GetParent(); r.parent = valid(p) and pathOf(p) or "none" end)
    pcall(function() r.label = w.TextBlock:GetText():ToString() end)
    return r
end
-- fair_fight_step { step = "look" }: reads of the game only (the heavy read once). The mod's own records learn of
-- lords and hires it had not seen.
local function lookRead()
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cal = calendar()
    local sv = takeSurvey(pl, 0)
    local L = book()
    local W = S.btn
    local out = { ok = true, liveWrites = LIVE_WRITES, sendHomeProven = SEND_HOME_PROVEN, sendHomeVia = SEND_HOME_VIA,
        day = cal and cal.day, month = cal and cal.idx, lastMonthAccounted = L.lastMonth or "none yet",
        squadsOfSoldiersSeen = sv.squads, unitsRead = sv.scanned == true, hiredCompaniesInTheGame = sv.hiredKnown and sv.hiredCount or "not readable" }
    out.player = { silver = silverOf(pl), influence = influenceOf(pl), menUnderArms = sv.playerMen, regions = sv.playerRegions }
    local c = fightCount(sv.squadList)
    local bonus, odds = oddsBonus(c.enemy, c.own)
    local w = watchOn()
    out.battle = { watch = w == nil and "the battle watch is not running" or (w and "a battle is on" or "no battle"), fight = fightOut(S.fight),
        ifItBeganNow = { yourSquadsEngaged = c.engaged, regions = hexList(c.regions), yourMen = c.own, yourSquads = c.ownSquads,
            enemyMen = c.enemy, enemySquads = c.enemySquads, odds = round(odds, 2), bonusPct = round(bonus * 100) },
        soldiersWithSources = count(S.mods), underTheApplierNow = count(S.applied), retainersWithTheBonus = count(S.retainers) }
    out.lords = lordsOut(sv, L, cal and cal.day or nil)
    -- the region view and the button
    local v = { settingOn = setting("BUY_OFF", true) ~= false, frame = S.frame, place = UI.PLACE }
    local ov = btnOverlay(nil)
    if not ov then
        v.overlay = "not found (MainUICPP_C." .. UI.OVERLAY_FIELD .. ")"
    else
        v.overlay, v.viewUp, v.confirmWindowUp = W.ovPath, viewUp(ov), confirmUp(ov)
        local box = part(ov, UI.PLACE)
        if box then
            local b = { class = select(2, pathOf(box)) }
            pcall(function() b.children = int(box:GetChildrenCount()) end)
            pcall(function() b.isVisible = box:IsVisible() == true end)
            v.box = b
        else
            v.box = "not found"
        end
        local region = viewRegion(ov)
        v.region = hex(region and addr(region) or nil)
        if region then
            local who, oa = ownerOf(region, pl)
            v.owner = who == "yours" and "yours" or who == "lord" and ("another lord's (pawn " .. hex(oa) .. ")") or "nobody's"
            v.wouldShow = v.settingOn and v.viewUp and who == "lord" and not v.confirmWindowUp
            if who == "lord" then
                local acc = account(pl, oa, ROSTER_S)
                v.account = acc
                if not acc.problem then v.wouldBeReady = acc.ready == true; v.tooltip = btnTip(acc) end
            end
        end
    end
    v.button = buttonOut()
    v.lookState = { off = W.off, open = W.open, shown = W.shown, ready = W.ready, looks = W.looks }
    out.view = v
    return out
end
local function cmdStatus()
    local F, W, H = S.fight, S.btn, S.home
    local out = { ok = true, liveWrites = LIVE_WRITES, sendHomeProven = SEND_HOME_PROVEN, sendHomeVia = SEND_HOME_VIA,
        outnumbered = setting("OUTNUMBERED", true) ~= false, buyOff = setting("BUY_OFF", true) ~= false,
        honestCoin = setting("HONEST_COIN", true) ~= false, clampTreasury = setting("CLAMP_TREASURY", true) ~= false,
        feedHisArmy = setting("FEED_HIS_ARMY", true) ~= false, sendHomeUnpaid = setting("SEND_HOME_UNPAID", true) ~= false,
        soldierModPublished = Bridge.soldierMod ~= nil,
        frame = S.frame or "not started", tickMs = S.tickMs and round(S.tickMs, 2) or nil, heavyReads = S.surveys or 0,
        lastAction = S.last or "none", error = S.error or "none", rested = S.rested, broken = S.broken }
    local w = watchOn()
    out.battle = { watch = w == nil and "the battle watch is not running" or (w and "a battle is on" or "no battle"), fight = fightOut(F),
        soldiersWithSources = count(S.mods), underTheApplierNow = count(S.applied), retainersWithTheBonus = count(S.retainers),
        statWrites = S.writes or 0, statsTheGameSetAnew = S.resets or 0, soldierErrors = S.unitErrors or 0, lastSoldierError = S.unitError }
    out.lords = seenOut()
    out.hireCheckDue = S.hireCheck == true
    local stuck = {}
    for id in pairs(H.stuck) do stuck[#stuck + 1] = id end
    table.sort(stuck)
    local on, state = homeState()
    out.sendHome = { on = on, state = (on and H.state) or state, queued = #H.queue, callsThisRun = H.calls or 0,
        sentHome = { run = H.sentRun or 0, month = 0 }, wouldNotLeave = stuck, lastCall = H.lastCall or "none" }
    out.month = { due = S.acct.check == true, last = S.acct.last or "none in this run" }
    out.button = { on = W.off == false, made = lookup(W.path) ~= nil, viewOpen = W.open == true, region = hex(W.region), shown = W.shown == true,
        ready = W.ready == true, lord = W.lord, clicks = W.clicks or 0, last = W.last or "none", madeCount = W.made or 0,
        attached = W.attached or 0, moved = W.moves or 0, enabledByMod = W.enabled or 0, error = W.error or "none" }
    if API then
        pcall(function()
            local L = book()
            local cal = calendar()
            out.month.lastMonthAccounted = L.lastMonth or "none yet"
            out.month.now = cal and cal.idx or nil
            out.records = { lords = count(L.lords), companiesKnown = count(L.companies), unpaidCompanies = count(L.unpaid),
                unfedCompanies = count(L.unfed), boughtCompanies = count(L.bought) }
            if cal and type(L.left) == "table" and L.left.month == cal.idx and type(L.left.by) == "table" then
                local n = 0
                for _, k in pairs(L.left.by) do n = n + int(k) end
                out.sendHome.sentHome.month = n
            end
            local log = {}
            for i = math.max(1, #L.log - 9), #L.log do log[#log + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
            out.log = log
        end)
    end
    return out
end

local STEPS = {
    { "look", "reads of the game only (no go needed; the heavy read of every person once): the battle (the watch, the fight, both sides' men, odds and bonus as if it began now), every lord with regions or companies (silver now, purse, income, clamps, men, what his land feeds, each company's men, squads, price, paid / unpaid / unfed / bought), the region view, the button and its tooltip. The mod's own records learn of lords and hires not seen before" },
    { "button", "(go) make the button and hang it in claimOptions_HB on the region view, nothing else: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then AddChildToHorizontalBox(button)" },
    { "bonus", "(go) WRITE att, def, block on ONE living soldier of yours who is not a retainer (rally a militia or hired squad first): +15% (or { pct = n }), read back, then the game's values put back. Not while a battle is on" },
    { "malus", "(go) the same on ONE man of another lord's hired company: the HOLD_BACK percent off (or { pct = n }), read back, then put back" },
    { "clamp", "(go) GAME CALL lord:changeSilver(-n) for { lord = n } of the look's list: his silver down to his purse, once, only if it is above it" },
    { "buy", "(go) the buy-off as a click does it when switched on: the price leaves you (changeSilver, or the Influence write), the company is bought. For the lord of the region view's region, or { lord = n }" },
    { "month", "(go) run the month's accounting now, once more than the calendar would: every purse earns a month and pays its companies (only the mod's records change). Without go: what it would do" },
    { "send_home", "(go) NEW KIND, only with the player's word: ask the game to disband ONE squad of the unpaid or unfed company { company = id } (the id in the look's list) of another lord. { via = \"pawn\" } lord:disbandSquad({ Value = id }) or { via = \"component\" } SquadComponent:RequestDisbandSquad({ Value = id }); default: SEND_HOME_VIA" },
    { "retry", "(go) let every rested part, a failed payment and a failed making of the button try again in this run; companies that would not leave may be tried again (no game call)" },
}
-- the steps "bonus" and "malus": the source "step" on one man, applyOne, read back, restoreOne. All in one call.
local function stepStat(kind, args)
    if S.fight.on then return { ok = false, error = "not while a battle of yours is on: the applier is at work" } end
    local pl, sc = player(), squadComp()
    if not (pl and sc) then return { ok = false, error = "no game is running (the player's pawn or the squad component was not found)" } end
    local R, known = retinueSet()
    if not known then return { ok = false, error = "the core's list of retainers could not be read: no man can be told from a retainer" } end
    S.retinueKeys = R
    local frac
    if kind == "bonus" then frac = math.min(MOD_MAX, math.max(0.01, num(args.pct or 15) / 100))
    else frac = -math.min(-MOD_MIN, math.max(0.01, args.pct and num(args.pct) / 100 or pct("HOLD_BACK", 75, 0, 90))) end
    -- the squads to look for the man in
    local mine = addr(pl)
    local list = {}
    if kind == "bonus" then
        for _, id in ipairs((playerSquadIds(sc))) do
            pcall(function()
                if sc:IsValidSquad({ Value = id }) ~= true then return end
                local k = math.floor(num(sc:GetSquad({ Value = id }).squadType))
                if k == 1 or k == 2 then list[#list + 1] = { id = id } end
            end)
        end
    else
        local _, set = playerSquadIds(sc)
        for id, q in pairs((scanSquads(sc, set, mine))) do
            if not q.mine and q.type == 2 and q.cid >= 0 and q.owner then list[#list + 1] = { id = id, paths = q.paths, company = q.cid } end
        end
        table.sort(list, function(a, b) return a.id < b.id end)
    end
    local out = nil
    local function read3(u) local r = {}; for _, f in ipairs(STATS) do r[f] = num(u[f]) end; return r end
    local function same(a, b) for _, f in ipairs(STATS) do if math.abs(a[f] - b[f]) > 1e-4 * math.max(1, math.abs(b[f])) then return false end end return true end
    for _, s in ipairs(list) do
        if out then break end
        eachMan(sc, s.id, s.paths, function(u)
            if out then return end
            local key = u:GetFullName()
            if coreMan(key) or S.applied[key] or not isA(u, UNIT) then return end
            local r = { squad = s.id, company = s.company, pct = round(frac * 100, 1), unit = key }
            pcall(function() r.man = u.DisplayName:ToString() end)
            r.before = read3(u)
            out = r
            if args.go ~= true then r.ok = true; r.note = "add go = true to write, read back and put back"; return end
            note("step " .. kind .. ": writing att, def, block on " .. key .. " (" .. r.pct .. "%)")
            setMod(key, "step", { att = frac, def = frac, block = frac })
            local okw, ew = pcall(applyOne, u, key)
            local st = S.applied[key]
            r.written = st and { att = st.wrote.att, def = st.wrote.def, block = st.wrote.block } or nil
            r.readBack = read3(u)
            setMod(key, "step", nil)
            if st then pcall(restoreOne, u, st) end
            S.applied[key] = nil
            r.putBack = read3(u)
            r.writeError = (not okw) and tostring(ew) or nil
            r.ok = okw and r.written ~= nil and same(r.readBack, r.written) and same(r.putBack, r.before)
            note("step " .. kind .. ": " .. (r.ok and "written, read back and put back" or "the values read do not match: see the answer"))
        end)
    end
    if not out then
        return { ok = false, error = kind == "bonus" and "no living soldier of yours who is not a retainer was found in a rallied militia or hired squad"
            or "no living man of another lord's hired company was found" }
    end
    return out
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step == "look" then return lookRead() end
    if step == "retry" then
        if args.go ~= true then return { ok = true, would = "forget what failed in this run", rested = S.rested, broken = S.broken, sendHomeRested = S.home.rested } end
        S.rested, S.fails, S.broken = {}, {}, {}
        S.clampFails = 0
        S.home.rested, S.home.stuck, S.home.rebuild = nil, {}, true
        local W = S.btn
        W.failures, W.moves, W.tip, W.error = 0, 0, nil, nil
        S.error, S.namesTries = nil, 0
        return { ok = true }
    end
    if step == "button" then
        local W = S.btn
        local ov = btnOverlay(nil)
        if not ov then return { ok = false, error = "the region view was not found (MainUICPP_C." .. UI.OVERLAY_FIELD .. ")" } end
        if args.go ~= true then
            local have = lookup(W.path) ~= nil
            return { ok = true, viewUp = viewUp(ov), buttonMade = have,
                would = have and "no new button (one is made); AddChildToHorizontalBox only if it hangs nowhere"
                    or "WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then claimOptions_HB:AddChildToHorizontalBox(button)",
                note = "add go = true to do it" }
        end
        local before = W.made or 0
        local w, why = btnHang(ov, true)
        if not w then btnFail("button", why); return { ok = false, error = why, failures = W.failures } end
        W.again = nil
        return { ok = true, newlyMade = (W.made or 0) > before, made = W.made or 0, attached = W.attached or 0, viewUp = viewUp(ov), button = buttonOut() }
    end
    if step == "bonus" or step == "malus" then return stepStat(step, args) end
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cal = calendar()
    if not cal then return { ok = false, error = "the calendar could not be read" } end
    if step == "month" then
        if setting("HONEST_COIN", true) == false then return { ok = false, error = "the setting HONEST_COIN is off: no purse is kept" } end
        local out, why = monthRun(cal.idx, 1, args.go == true, true)
        if not out then return { ok = false, error = why } end
        out.ok = true
        if args.go ~= true then out.note = "the month was not run (no purse earned or paid); add go = true to run it" else S.acct.last = out end
        return out
    end
    local sv = takeSurvey(pl, 0)
    local L = book()
    if step == "clamp" then
        local lord = sv.order[math.max(1, int(args.lord or 1))]
        if not lord then return { ok = false, error = "no such lord: the look lists " .. #sv.order } end
        local rec = L.lords[lord.key]
        if type(rec) ~= "table" then return { ok = false, error = "this lord has no purse yet (is HONEST_COIN on?)" } end
        local p = lordPawn(addr(pl), lord.addr)
        if not p then return { ok = false, error = "the lord's pawn was not found" } end
        local w = clampLord(p, rec.purse, args.go == true)
        if w.done then
            rec.clamped = num(rec.clamped) + w.by
            logLine(L, cal.day, lord.key .. ": silver " .. w.silverBefore .. " brought down to his purse " .. w.purse .. " (by " .. w.by .. ", the step)")
            API.store.save()
            for _, e in ipairs(S.lordSeen or {}) do
                if e.key == lord.key then e.silver, e.clamps, e.clamped = w.silverAfter, e.clamps + 1, e.clamped + w.by end
            end
        end
        return { ok = w.error == nil, lord = lord.key, result = w, note = (args.go ~= true and w.by > 0) and "add go = true to call it" or nil }
    end
    if step == "buy" then
        local oa = nil
        if args.lord then
            local lord = sv.order[math.max(1, int(args.lord))]
            oa = lord and lord.addr or nil
        else
            local ov = btnOverlay(nil)
            local region = ov and viewUp(ov) and viewRegion(ov) or nil
            if region then local who, a = ownerOf(region, pl); if who == "lord" then oa = a end end
        end
        if not oa then return { ok = false, error = "no lord: open the region view on a region of another lord, or give { lord = n } of the look's list" } end
        local acc = account(pl, oa, ROSTER_S)
        if acc.problem then return { ok = false, error = acc.problem } end
        local ok, what = buy(pl, acc, args.go == true)
        return { ok = ok == true, result = what, note = (ok and args.go ~= true) and "add go = true to do it" or nil }
    end
    if step == "send_home" then
        local cid = tonumber(args.company)
        if not cid then return { ok = false, error = "give { company = id }: the id of an unpaid or unfed company in the look's list" } end
        cid = math.floor(cid)
        local via = (args.via == "pawn" or args.via == "component") and args.via or SEND_HOME_VIA
        local lord, comp = nil, nil
        for _, l in ipairs(sv.order) do
            for _, c in ipairs(l.companies) do if c.id == cid then lord, comp = l, c end end
        end
        if not comp then return { ok = false, error = "no other lord has a hired company with the id " .. cid } end
        local st = stateOf(L, cid, lord.key, cal.day)
        if not st.out then return { ok = false, error = "company " .. cid .. " of " .. lord.key .. " is neither unpaid nor unfed: only such a company is sent home" } end
        local sc = squadComp()
        if not sc then return { ok = false, error = "the squad component was not found" } end
        local standing, busy, men = companyStanding(sc, cid, lord.addr, comp.squads)
        if #standing == 0 then return { ok = false, error = "no squad of that company stands (as that lord's) now" } end
        local out = { lord = lord.key, company = cid, state = stateWords(st), squads = standing, men = men, engagedOrFleeing = busy, via = via,
            squad = standing[1], battleOn = S.fight.on == true or battleOn() == true }
        if busy or out.battleOn then
            out.ok, out.error = false, "not now: a squad of the company is engaged or fleeing, or a battle of yours is on"
            return out
        end
        if args.go ~= true then
            out.ok = true
            out.would = via == "pawn" and ("lord:disbandSquad({ Value = " .. standing[1] .. " })") or ("SquadComponent:RequestDisbandSquad({ Value = " .. standing[1] .. " })")
            out.note = "NEW KIND, never run: only with the player's word. Add go = true to call it"
            return out
        end
        local p = lordPawn(addr(pl), lord.addr)
        local ok, what = gameSendHome(sc, p, standing[1], via, { company = cid, lord = lord.key, men = men })
        out.ok, out.result = ok == true, what
        out.squadsStillThereRightAfter = (companyStanding(sc, cid, lord.addr, comp.squads))
        out.note = "run { step = \"look\" } after a few seconds: is the company still in the lord's list, with how many men? And look at the player's silver and log"
        S.survey = nil
        return out
    end
    return { ok = false, error = "no step " .. tostring(step) }
end
-- fair_fight.credit(lordName, silver): for a plugin that pays a lord silver (a gift in diplomacy): the silver is
-- counted into his honest purse, so that the clamp leaves it with him. Returns true when it was counted.
local function credit(lordName, amount)
    amount = math.floor(num(amount))
    if not API or type(lordName) ~= "string" or amount <= 0 or amount > 100000 then return false end
    local L = book()
    local rec = L.lords[lordName]
    if type(rec) ~= "table" then return false end
    rec.purse, rec.gifts = num(rec.purse) + amount, num(rec.gifts) + amount
    local cal = calendar()
    logLine(L, cal and cal.day or nil, lordName .. ": " .. amount .. " silver from you counted into his purse")
    API.store.save()
    syncPurses()
    return true
end

return {
    name = "fair_fight",
    title = "A fair fight",
    version = "0.1.0",
    api = "1",
    about = "Evens the odds against a lord whose army is hired. Outnumbered in battle, your men fight harder. Each other lord has a purse of coin he earned from his regions and pays his hired companies what you would pay; his land feeds only so many men. A company he cannot pay or feed holds back in battle against you, or leaves him. A Buy off his hired men button on the region panel of another lord's region pays one of his companies to hold back; its tooltip is the whole account.",
    author = "Domesday",

    settings = {
        OUTNUMBERED = { type = "bool", default = true, text = "When a battle of yours begins against more men than you have in it, every soldier of yours in it gets more attack, defence and block until it ends: nothing below 3 men to your 2, then 15% at 2 to 1, 30% at 3 to 1. Off: no such help." },
        OUTNUMBERED_MAX = { type = "number", default = 40, min = 0, max = 100, text = "The most that being outnumbered adds to your soldiers' attack, defence and block, in percent." },
        BUY_OFF = { type = "bool", default = true, text = "Show the Buy off his hired men button on the region panel on the map, on a region of another lord. It pays one of his hired companies to hold back in battle against you. Off: no such button; a company already bought stays bought until its days run out." },
        PRICE_FACTOR = { type = "number", default = 1.0, min = 0.25, max = 5, text = "The price of buying a company off: its own hire for a month, in silver, times this number." },
        INFLUENCE_PER_SILVER = { type = "number", default = 3, min = 0, max = 20, text = "When your treasury cannot cover that price, it is taken in Influence instead: this many Influence for each silver. 0: silver only." },
        BOUGHT_DAYS = { type = "number", default = 30, min = 5, max = 120, text = "Game days a bought company holds back." },
        HOLD_BACK = { type = "number", default = 75, min = 0, max = 90, text = "How much a bought company holds back in battle against you: this many percent off its men's attack, defence and block." },
        HONEST_COIN = { type = "bool", default = true, text = "Each other lord has a purse of coin he earned: every month he earns silver for each region he holds, and he pays his hired companies from it, the strongest first, what you would pay for them. A company he cannot pay is unpaid. Off: no purse is kept and no company counts as unpaid." },
        INCOME_PER_REGION = { type = "number", default = 60, min = 0, max = 300, text = "Silver another lord earns a month for each region he holds." },
        PRICE_PER_MAN = { type = "number", default = 3, min = 0, max = 20, text = "Where the game gives no price for a hired company of another lord, it costs him this much silver a month for each of its living men." },
        CLAMP_TREASURY = { type = "bool", default = true, text = "Another lord's silver in the game is brought down to the coin he earned whenever he has more than that, so that he hires only with coin he earned. Off: his silver is left alone." },
        FEED_HIS_ARMY = { type = "bool", default = true, text = "Another lord's land feeds only so many men under arms. His own men eat first, then his hired companies, the strongest first; a company that does not fit goes unfed. Off: no company counts as unfed." },
        MEN_FED_PER_REGION = { type = "number", default = 40, min = 0, max = 300, text = "Men under arms another lord's land feeds for each region he holds." },
        UNPAID_HOLD_BACK = { type = "number", default = 75, min = 0, max = 90, text = "How much an unpaid or unfed company holds back in battle against you while it stays: this many percent off its men's attack, defence and block." },
        SEND_HOME_UNPAID = { type = "bool", default = true, text = "A company another lord cannot pay from the coin he earned, or cannot feed from his land, leaves his service." },
    },

    start = function(api)
        API = api
        -- whatever an earlier run left on soldiers (a stop that could not finish) comes off first
        pcall(restoreAll)
        S.fight, S.busBattle = { on = false }, false
        S.fails, S.rested, S.broken, S.clampFails = {}, {}, {}, 0
        S.survey, S.lordSeen, S.hiredSeen, S.hireCheck, S.fedMonth = nil, nil, nil, false, nil
        S.acct.check = true
        pcall(function() S.claimsSeen = Bridge.G.claims and Bridge.G.claims.lastResult or nil end)
        local H = S.home
        H.queue, H.stuck, H.rested, H.rebuild, H.state = {}, {}, nil, true, nil
        -- the button: what is remembered of the game's widgets (ovPath, path) stays, so that a restart never makes a
        -- second button; what the last run saw and counted against it goes
        local W = S.btn
        W.off, W.open, W.region, W.confirm, W.shown, W.ready, W.pressed, W.again = nil, false, nil, false, false, false, nil, nil
        W.failures, W.moves, W.tip, W.error = 0, 0, nil, nil
        Bridge.soldierMod = soldierMod
        api.every(3, tick, "tick")
        -- the bus: only flags are set here; the look does the work
        api.on("battle.begun", function() S.busBattle = true end)
        api.on("battle.ended", function() S.busBattle = false end)
        api.on("month.begin", function() S.acct.check = true end)
        api.on("day.jump", function() S.acct.check = true end)
        api.on("game.loaded", function() S.acct.check = true; S.busBattle = false end)
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        api.provide("fair_fight.credit", credit)
        local Dm = Bridge.Domesday
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, frame); S.frame, S.frameOn = "watching", true
        else S.frame, S.frameOn = "no frame service: clicks on the button cannot be seen", false end
    end,

    -- switched off, a setting changed, or the file changed: every bonus and malus comes off the soldiers, the one
    -- applier is no longer offered, and the button goes out of sight (the next start's look shows it again)
    stop = function(api)
        pcall(restoreAll)
        Bridge.soldierMod = nil
        S.fight = { on = false }
        pcall(btnHide)
        S.btn.off = nil
        if API == api then API = nil end
    end,

    -- a save was loaded: the store holds that save's purses and buy-offs now. The old game's soldiers are gone
    -- (whatever of them is still found gets the game's values back); the lords are read afresh.
    reloaded = function(api)
        pcall(restoreAll)
        S.mods, S.applied, S.retainers, S.retinueKeys = {}, {}, {}, nil
        S.fight, S.busBattle = { on = false }, false
        S.survey, S.lordSeen, S.hiredSeen, S.hireCheck, S.fedMonth = nil, nil, nil, false, nil
        S.broken = {}
        S.acct.check = true
        pcall(function() S.claimsSeen = Bridge.G.claims and Bridge.G.claims.lastResult or nil end)
        local H = S.home
        H.queue, H.stuck, H.rebuild = {}, {}, true
        local W = S.btn
        W.region, W.pressed, W.tip, W.again, W.lord = nil, nil, nil, nil, nil
    end,
}
