-- Workshop expertise: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_workshop_expertise.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Workshop expertise: skill belongs to the people. Each person earns points in a trade by working at it; a
-- workplace is as good as the people who work there, and the game's own figures say so.
--
-- What the game already does (checked in the live game, v0.8.117):
--   * every building has an expertise number, 0 to 500, +5 per finished craft (ProficiencySettings), saved
--     by the game; five artisan ranks of 100 points each; nothing in the game uses it.
--     MADE EXACT 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
--     D_work_trade_weather.md section 1; untested in play): NO NATIVE CODE of the game uses it. Its only readers
--     are the two script getters, the rank update and a monthly callback; a blueprint may listen to its change
--     event (not readable from the program). Only a finished craft that was not botched adds to it (and a cheat).
--     IT NEVER DECAYS: the monthly callback subtracts the decay amount only when the number is at zero. The values
--     +5, 500 and five ranks of 100 are the game's settings as read live here; the code shows where they are
--     used, not the numbers.
--   * LABOR SPEED AND EFFICIENCY ARE THE GAME'S OWN LEVERS, AND GAMEPLAY READS THEM NATIVELY, NOT THROUGH THE
--     GETTERS THIS FILE HOOKS (the same reading). Labor Speed = 100 + the active modifiers (perks by building type
--     and the maintenance state), kept within 10 and 200; when a work animation starts the game sets the worker's
--     targetRepetitions once to max(1, round(the animation's strokes / (1 + sum x 0.01))) from the modifier list
--     itself, and speeds the animation up with it. Efficiency: every Nth craft gives 2 items (or 0), N from the
--     yield modifier list. The two script getters (GetTotalProductivityValueInPercents and
--     GetSummedYieldModifierValue) are called by the game's screens only: OUR HOOKS ON THEM ARE DISPLAY ONLY and
--     can be nothing else. Neither list has a free number per building: only perks, policies and maintenance feed
--     them, so cutting strokes and giving the odd extra item ourselves is the only way open from Lua.
--     What follows for this file: (a) the proof against "the game reads our raised figure and cuts twice"
--     (recordOwn, ownComparison, S.gameReadsFigure, DOUBLE_COUNT_RATIO) watches for something the code shows cannot
--     happen; it is left in place until the owner decides. (b) The stroke cut is written by polling, and the game
--     writes targetRepetitions once at an animation's start: a cut written during the animation works, some
--     animations are missed and some are cut late. (c) Our cut ends the work sooner without the faster animation
--     the game's own Labor Speed brings. (d) The game's bonus item comes on every Nth craft exactly; ours is a
--     chance. (e) The per-building "proficiency" figure of the game feeds nothing native and has no expertise in it.
--   * It cannot be written from Lua (no property on the live building). A cheat that adds to it was tried
--     once, could not be undone and left one malt house at 500. A building on the data file's "void" list
--     has its game number ignored (the list is empty in the current data; nothing adds to it any more).
--     No cheat-manager function is called anywhere in this file.
--   * Families: region.workerFamilies is an array; a family's id is its place in it (units carry it as
--     workerFamilyID, buildings as assignedFamilyIDs / occupantFamilyIDs). The save writes the same array in
--     order and the units' ids, so an id means the same family after a load (inferred from the save's layout).
--     A unit's UniqueID is NOT saved, so it is never used to recognise anybody.
--
-- What this module does:
--   1. Harder goods teach more: a craft's points are multiplied by the item's factor (CRAFT_FACTOR_*).
--      (An earlier version also raised ExpertiseOnCraft on the item rows; the item rows are left alone now.)
--   2. The ledger (data/workshop_expertise.lua, per map): PERSON -> trade -> points 0..500, kept inside the
--      person's family record (see "the ledger: people"). A trade is the kind of workplace ("j<job>") or a
--      plot's extension ("e<ext>j<artisan job>"). Our own slow scale, with hidden fractions: a person earns
--      POINTS_PER_WORKING_DAY per game day of the time he or she is found on a work task at the family's
--      workplace (by the game's own clock, so the pace is the same at every game speed), and
--      POINTS_PER_CRAFT (times the item's factor) for each craft finished there, to whoever was seen making
--      it (read from the workshop's production log at each look at the town). The game's own building number
--      gives no points any more; it is still read for one thing: a workplace whose number is above 0 has
--      finished crafts, so its benefit is fewer strokes and not walking pace (workplaceInfo). Moving to
--      another workplace of the same trade takes the skill along; other trades keep their own count.
--      (Before: per family, on a scale thirty times faster. Families' points were handed to their members and
--      divided by OLD_SCALE_DIVISOR once; see that constant for the backup and how to undo it.)
--   3. What a rank gives, per worker and from his or her own rank:
--      * workshops that craft: LABOR_POINTS_BY_RANK points of Labor Speed. Shown by adding them to the
--        game's own figure (a hook on the getter the panel reads) and applied by cutting the share
--        points / (figure + points) off that worker's strokes for a craft, so screen and effect agree;
--      * other workplaces: the worker walks WALK_BY_RANK faster on work tasks (unit.Speed, from the game's
--        own value each time, put back when he or she stops);
--      * household trades: inputs given back, the odd extra item for masters, more yard produce.
--      A building shows the average of its people: those seen working there within RECENT_WORK_DAYS, or,
--      when there are none (and for a home's yard), all living members of its families (peopleOf).
--   4. The panel: the rank on the line under the building's name; the game's own pop-ups for Labor Speed
--      and Efficiency get real rows ("Rank  Master  +14%") beside the game's modifiers; and the People tab
--      (the family line "<Rank> <Job>", the time in the trade beside each name, one summary row).

local CONFIG = {
    ENABLE_SPEED_BONUS = true,     -- false: never shorten a craft, and add nothing to the Labor Speed figure
    ENABLE_WALK_BONUS = true,      -- false: never change a worker's walking speed (and put back any we changed)
    ENABLE_WORKED_DAYS = true,     -- false: nobody earns anything (what was earned is kept)
    ENABLE_PEOPLE_TAB = true,      -- false: write nothing on the People tab of a building's panel
    ENABLE_FIGURES = true,         -- false: leave the game's Labor Speed and Efficiency figures alone (effects stay)
    ENABLE_ROWS = true,            -- false: add no rows to the game's two pop-ups

    -- arms and armour (item ids), which earn CRAFT_FACTOR_ARMS
    ARMS_ITEMS = { 133, 163, 164, 177, 178, 205, 206, 270, 271, 273, 274, 278, 285, 293, 312 },

    -- Our own slow scale. Fractions are kept in the ledger; every screen shows whole points (rounded down).
    -- A game year is 365 days. XP_RATE scales everything at once; the status command says what pace is
    -- measured in the town.
    XP_RATE = 1.0,                 -- one multiplier on everything anybody earns
    -- Work time accrues continuously, so the pace is the same at every game speed: whenever a person is
    -- looked at and found on a work task for the workplace, he or she earns this much per game day of the
    -- time since the last look (the game's own clock; a day is about 40 of its seconds). Someone who spends
    -- 40% of the day actually working earns 40% of it. Tuned so that a full-time hand gets about 0.15 a
    -- calendar day.
    -- Measured in the player's town over eleven summer days at 0.40: people were at work 37% of the time and
    -- earned 0.161 a calendar day on average (crafters 0.158 with their crafts, gatherers 0.177, storehouse
    -- and granary hands 0.274: they carry all day); over seventeen more days at 0.37 the average was 0.141,
    -- and later, with people at work 41% of the time, 0.166 at 0.38. The share of time at work moves with
    -- the season (35 to 41% seen); 0.37 keeps the average close to 0.15.
    POINTS_PER_WORKING_DAY = 0.37,
    POINTS_PER_YARD_DAY = 0.15,    -- per calendar day, to everybody living on a plot with a yard trade
    MAX_ACCRUAL_DAYS = 12,         -- most game time one look may pay for (at the top game speed a look spans up to
                                   -- about 7 days; a pause adds no game time, a load back in time pays nothing)
    -- Each family at work is looked at once in this many ticks (an eighth of them per tick). Reading what a
    -- person is doing is the dearest thing this module does (27 microseconds a person, measured), and looking
    -- less often costs nothing in fairness: each look pays for all the time since the one before.
    LOOK_EVERY_TICKS = 8,
    POINTS_PER_CRAFT = 0.25,       -- per finished craft, to the worker who made it, times the item's factor:
    CRAFT_FACTOR_PLAIN = 1.0,      --   ordinary goods
    CRAFT_FACTOR_MULTI_INPUT = 1.4, --  goods made from two or more inputs
    CRAFT_FACTOR_ARMS = 1.6,       --   arms and armour (ARMS_ITEMS)
    MAX_CRAFT_CREDIT = 5,          -- most craft points one workplace hands out in one scan (a safety stop, far above real work)
    RECENT_WORK_DAYS = 10,         -- a workplace's average is over those seen working there within this many days
    -- Our addition, not the game's: a son or daughter starting in a trade a parent of the same family knows
    -- begins with this share of the better parent's points, at most HEAD_START_MAX, once per trade.
    HEAD_START_SHARE = 0.20,
    HEAD_START_MAX = 100,
    FORGET_PERSON_REAL_DAYS = 60,  -- someone who is gone keeps his record this many days of real time

    MAX_DAYS_PER_STEP = 3,         -- never count more than this many days at once for a plot's years in business
    FORGET_FAMILY_DAYS = 365,      -- a family that has been gone this long is dropped from the ledger

    RANK_SIZE = 100,               -- points per rank (matches the game's ArtisanBrackets)
    EXPERTISE_CAP = 500,           -- most points a person can have in a trade
    -- Points of Labor Speed by rank, novice .. master, added to the game's own figure.
    LABOR_POINTS_BY_RANK = { 0, 3, 6, 10, 14 },
    MAX_STROKE_SHARE = 0.15,       -- ceiling on the share of a craft's strokes taken off, whatever the figure says
    MIN_STROKES = 3,               -- crafts with fewer strokes than this are left alone
    -- Proof against counting the rank twice (see recordOwn): on each map the Labor Speed figure is left as the
    -- game gives it until this many crafts have been watched in ranked workshops, then raised for good.
    -- 0: raise the figure at once, so the figure and its pop-up always agree (holding it back for a watching
    -- period made the pop-up show "+3%" beside an unchanged 100%). The proof against counting the rank twice
    -- still runs: a workplace's crafts while its families had no rank are the "not raised" side, its crafts
    -- after they rank up the "raised" side.
    CALIBRATION_CRAFTS = 0,
    DOUBLE_COUNT_RATIO = 0.95,     -- the game's own stroke counts with the figure raised / not raised: below this we stop cutting
    -- Walking pace gained by rank (0 novice .. 4 master) for workplaces that do not craft.
    WALK_BY_RANK = { [0] = 0.00, [1] = 0.03, [2] = 0.06, [3] = 0.09, [4] = 0.12 },
    MAX_WALK_BONUS = 0.12,

    -- Household trades (burgage plots with an artisan or backyard extension). Each benefit has its own switch.
    ENABLE_THRIFT = true,          -- craft trades: now and then one unit of an input is given back after a craft
    ENABLE_EXTRA_OUTPUT = true,    -- craft trades, master only: now and then one extra finished item
    ENABLE_YARD_BONUS = true,      -- gardens, orchards, animal yards, hives: a share more of what they produce
    THRIFT_BY_RANK = { [0] = 0.00, [1] = 0.04, [2] = 0.08, [3] = 0.12, [4] = 0.16 },  -- units of input returned per item made
    EXTRA_OUTPUT_MASTER = 0.05,    -- extra finished items per item made, at master only
    YARD_BY_RANK = { [0] = 0.00, [1] = 0.05, [2] = 0.10, [3] = 0.15, [4] = 0.20 },    -- extra produce per unit produced
    MAX_HOUSEHOLD_SHARE = 0.20,    -- ceiling on any of the three shares above
    MAX_GIFTS_PER_SCAN = 6,        -- never add more than this many units to one plot in one scan (was 2; what is owed
                                   -- beyond it waits for the next scans: rewards audit X6/X7, 2026-12-06)
    MAX_HOUSEHOLD_DEBT = 60,       -- most units of one kind still owed to a plot (a stop against a bad read, no more)
    MAX_NEW_PER_LOOK = 200,        -- most units of one item counted as newly made at one look, for the household shares
    MAX_PRODUCE_GAP_DAYS = 45,     -- production older than this since we last looked earns nothing (a load, a long pause)
                                   -- (at the top game speed a tick is about 0.9 game days and a look at the town comes
                                   -- every SCAN_EVERY_TICKS, about 18 days apart: well inside this. It was 10 once, and
                                   -- at that speed nothing was earned at all.)

    SCAN_EVERY_TICKS = 20,         -- a look at every building is begun once in this many ticks (a tick is 3 seconds),
                                   -- or at once when a family is given another workplace...
    SCAN_BUDGET_MS = 2.5,          -- ...and done a few buildings per tick: as many as fit into this much time
    FORGET_AFTER_TICKS = 200,      -- forget a worker we have not seen for this many ticks
    SAVE_EVERY_SECONDS = 120,      -- write the ledger at most this often (in pieces, a millisecond a tick)

    PANEL_ENABLED = true,          -- Off: this mod writes nothing on the building panel.
    PANEL_MAX_CHARS = 52,          -- longest header line we write (region name included); longer ones are abbreviated
}
if Bridge.applySettings then Bridge.applySettings("workshop_expertise", CONFIG) end   -- the player's own values from data/settings.lua

-- The one-time move of an older ledger onto this scale (I-15; settings once, fixed values now: changing them
-- could only spoil the next move). Points earned before this scale existed (5 a day, 5 a craft) are divided by
-- OLD_SCALE_DIVISOR, once, when a family's points are handed to its members; the data file is copied to
-- workshop_expertise.before_rescale.lua first. To undo: close the game, set OLD_SCALE_DIVISOR = 1 here, copy
-- that backup over workshop_expertise.lua, start the game (the old numbers are then handed over unchanged).
local OLD_SCALE_DIVISOR = 30
local POINTS_PER_DAY = 5             -- the old scale's day: turns a family's old points into days worked, once
local POINTS_PER_WORKED_DAY = 0.15   -- the earlier rule's day: turns old points into days worked, once

local TASK_CRAFTING = 25           -- ETaskType::Crafting
-- Tasks during which a worker of a ranked workplace walks faster (ETaskType). Work only: no eating, market,
-- church, idling, construction, and nothing military (a villager called up as militia loses it at once).
local WALK_TASKS = {}
for _, t in ipairs({ 3, 4, 5, 6, 7, 10, 11, 12, 18, 20, 22, 23, 25, 27, 28, 29, 31, 33, 40, 42, 46, 47, 48,
                     56, 57, 58, 60, 61, 62, 63, 65, 66, 67 }) do WALK_TASKS[t] = true end
-- The same five words on every screen (lower case for the status commands). The titles are what a player reads:
-- each is a key in the language files, shown through trText().
local RANK_NAMES = { [0] = "novice", [1] = "apprentice", [2] = "journeyman", [3] = "expert", [4] = "master" }
local RANK_TITLES = { [0] = "Novice", [1] = "Apprentice", [2] = "Journeyman", [3] = "Expert", [4] = "Master" }

-- a text in the player's language (plugins\workshop_expertise\lang\<lang>.lua); English when there is no
-- language layer or no translation
local function trText(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "workshop_expertise"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- "first month", "3 mo", "1 yr 4 mo", "12 yr": game time worked (a month is 30 days, a year 365), in the player's language
local function timeWords(days)
    days = math.floor(tonumber(days) or 0)
    if days < 30 then return trText("first month") end
    local years = math.floor(days / 365)
    if years < 1 then return trText("{n} mo", { n = math.min(11, math.floor(days / 30)) }) end
    local months = math.min(11, math.floor((days - years * 365) / 30))
    if years >= 10 or months == 0 then return trText("{y} yr", { y = years }) end
    return trText("{y} yr {m} mo", { y = years, m = months })
end
local FILE = Bridge.data .. "workshop_expertise.lua"

-- State lives in Bridge.G so that re-reading this file does not forget which crafts were already shortened.
Bridge.G.workshop_expertise = Bridge.G.workshop_expertise or {}
local S = Bridge.G.workshop_expertise
S.units = S.units or {}            -- worker UniqueID -> { wrote = strokes we left, k = strokes removed, lastRep, t }
S.walk = S.walk or {}              -- worker UniqueID -> { base = the game's speed, wrote = what we set, t }
S.craft = {}                       -- list of { path, key, trade, rkey }: staffed workshops that craft (plain values)
S.work = {}                        -- list of { rpath, fkey, id, key, trade, pace }: families at a working workplace
S.yards = {}                       -- list of { rkey, id, trade }: families living on a plot with a yard trade
S.uidP = S.uidP or {}              -- unit UniqueID -> { p = person record, f = family record, a = the unit's address }
S.uidWho = S.uidWho or {}          -- unit UniqueID -> { a, rec, key, name }: who that unit was at the last look
S.craftsBy = S.craftsBy or {}      -- workplace key -> { [person record] = { c = crafts seen starting, f = family record } }
S.famGT = S.famGT or {}            -- family key -> the game's clock when its members were last looked at
S.acct = S.acct or {}              -- workplace key -> { all, work, pts, craft, crafts }: what was earned there while we watched
S.scanAcc = nil                    -- a look at the town in progress (never carried over a reload of this file)
if S.flushCo then S.flushCo = nil; S.dirty = true end   -- nor a write of the data file in progress
S.famTitle = S.famTitle or {}      -- family id -> its rank word (in the player's language), put in front of the game's job line
S.timeWords = S.timeWords or {}    -- unit UniqueID -> that person's rank and time in the family's trade ("Journeyman · 1 yr 4 mo")
S.fig = S.fig or {}                -- building full name -> { labor = points, yield = share } added to the game's figures
S.prod = S.prod or {}              -- plot key -> { day, q = { item -> made that day }, trade }: where we last read its production log
S.places = S.places or {}          -- workplaces and plots seen at the last scan (plain values, for the status command)
S.tickNo = S.tickNo or 0
S.crafts = S.crafts or 0           -- crafts seen starting
S.shortened = S.shortened or 0     -- crafts that had at least one stroke removed
S.strokesSaved = S.strokesSaved or 0
S.strokesSeen = S.strokesSeen or 0
S.scanDue = true                   -- look at the buildings again whenever this file is (re)loaded (and check who is who)
S.inside = false                   -- true only while we ask the game for its own, unhooked figure

local armsSet = {}
for _, id in ipairs(CONFIG.ARMS_ITEMS) do armsSet[tostring(id)] = true end

-- Every game object is checked with this before any use: calling a method on an empty object crashes the game.
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

local function rankOf(points)
    local r = math.floor((tonumber(points) or 0) / CONFIG.RANK_SIZE)
    if r < 0 then r = 0 elseif r > 4 then r = 4 end
    return r
end

local function laborFor(rank)
    local v = tonumber(CONFIG.LABOR_POINTS_BY_RANK[rank + 1]) or 0
    if v < 0 then v = 0 elseif v > 30 then v = 30 end
    return v
end

local function walkFor(rank)
    local b = tonumber(CONFIG.WALK_BY_RANK[rank]) or 0
    if b < 0 then b = 0 elseif b > CONFIG.MAX_WALK_BONUS then b = CONFIG.MAX_WALK_BONUS end
    return b
end

local function shareFrom(tbl, rank)
    local v = tonumber(tbl[rank]) or 0
    if v < 0 then v = 0 elseif v > CONFIG.MAX_HOUSEHOLD_SHARE then v = CONFIG.MAX_HOUSEHOLD_SHARE end
    return v
end

local function pct(share) return math.floor(share * 100 + 0.5) end

-- ---- the data file ----------------------------------------------------------------------------
-- Writing the whole ledger as text takes several milliseconds, so the periodic write is done in pieces: the
-- text is built inside a coroutine (plain Lua only: no game call is ever made in there) that gives way
-- whenever its time for this tick is used up (serBudget seconds, nil: never give way).
local serBudget, serSince, serCount = nil, 0, 0
local function ser(v, ind)
    local t = type(v)
    if t == "number" then
        if v == math.floor(v) then return string.format("%d", v) end
        return string.format("%.4f", v)
    elseif t == "boolean" then return tostring(v)
    elseif t == "string" then return string.format("%q", v)
    elseif t == "table" then
        if serBudget then
            serCount = serCount + 1
            if serCount % 8 == 0 and os.clock() - serSince >= serBudget then
                coroutine.yield()
                serSince = os.clock()
            end
        end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do
            local ks = type(k) == "number" and ("[" .. k .. "]") or string.format("[%q]", tostring(k))
            parts[#parts + 1] = ind .. "  " .. ks .. " = " .. ser(v[k], ind .. "  ") .. ","
        end
        if #parts == 0 then return "{}" end
        return "{\n" .. table.concat(parts, "\n") .. "\n" .. ind .. "}"
    end
    return "nil"
end

-- The table a data file returns. nil when there is no file; nil and the file's text when there is one that
-- cannot be read as a table.
local function readTable(file, name)
    local text = Bridge.readFile(file)
    if not text then return nil end
    local chunk = load(text, "=" .. name, "t", {})
    if not chunk then return nil, text end
    local ok, t = pcall(chunk)
    if ok and type(t) == "table" then return t end
    return nil, text
end

-- Per map:
--   fam      region -> family id -> { p = { person key -> person record }, names, home, seen, pm, dm, old }
--            (the ledger; see "the ledger: people". t = the family's own points on the old scale, emptied into
--            old when they were handed to its members)
--   famLost  family records set aside because nobody claimed them, while they still held old-scale points (rec.t);
--            given back to a family with the same names, dropped after 60 days. Only an old file still adds any
--            (see resolveRegion); two saves' copies held some on 2026-12-01.
--   seed     workplace key -> { e, trade, done }: every workplace and plot seen; e = what it was worth before
--            skill belonged to people, handed once to the people of the first families assigned to it
--   plots    plot key -> { trade, days, acc (fractions of a unit owed), saved / extra / produce (units given) }
--   void     workplace key -> true: the game's own number for this building is wrong and is ignored (only
--            set by hand in the file now)
--   points   (old) workplace key -> points from worked days; nothing adds to it, a look at the town only
--            forgets demolished buildings in it
--   own      the game's own stroke counts with the Labor Speed figure raised and not raised (see recordOwn)
-- The map's name. Asking the game for it costs a search through every object (0.2 ms, measured), and it was
-- being asked for every building looked at; so it is remembered. The tick forgets it when the calendar
-- object of the map is no longer where it was (another map was loaded), and it is then asked for again.
local function levelNow()
    local l = S.levelNow
    if not l then
        l = tostring(Bridge.levelName() or "?")
        S.levelNow = l
    end
    return l
end

local function levelData()
    if not S.data then
        local t, unread = readTable(FILE, "workshop_expertise")
        if not t and type(unread) == "string" and #unread > 0 then
            -- There is a file, but it is not a ledger (cut short by a crash?). We start empty, as we always
            -- did, and the empty ledger will be written over it: so what was there is kept in a copy, and the
            -- status command says so. (Plain Lua, as this can run inside a hook.)
            Bridge.atomicWrite(Bridge.data .. "workshop_expertise.unreadable.lua", unread)
            S.readError = os.date("%Y-%m-%d %H:%M") .. ": the data file could not be read and was started afresh; "
                .. "what it held is kept in workshop_expertise.unreadable.lua"
        end
        S.data = t or {}
    end
    local level = levelNow()
    local D = S.data[level]
    if type(D) ~= "table" then D = {}; S.data[level] = D end
    for _, k in ipairs({ "points", "void", "plots", "fam", "famLost", "seed", "own" }) do
        if type(D[k]) ~= "table" then D[k] = {} end
    end
    -- own: the game's own stroke counts, "workplace#item" -> { count -> times }, while the Labor Speed figure
    -- of that workplace was not raised (off) and while it was (on); cal: crafts watched before raising it
    if type(D.own.off) ~= "table" then D.own.off = {} end
    if type(D.own.on) ~= "table" then D.own.on = {} end
    return D
end

local FILE_HEAD = "-- workshop expertise: per map, what each person has learned in each trade\nreturn "
local function flush(now)
    local t0 = os.clock()
    if now then                                                      -- at once and whole (rare: a hand-made change)
        S.flushCo = nil
        serBudget = nil
        Bridge.atomicWrite(FILE, FILE_HEAD .. ser(S.data or {}, "") .. "\n")
        S.dirty, S.lastSave = false, os.time()
        S.flushMs = (os.clock() - t0) * 1000
        return
    end
    if S.flushCo then                                                -- a write in progress: its next piece
        serBudget, serSince = 0.001, os.clock()
        local ok, text = coroutine.resume(S.flushCo)
        serBudget = nil
        if not ok then
            S.flushCo, S.flushError, S.dirty = nil, tostring(text), true
        elseif coroutine.status(S.flushCo) == "dead" then
            S.flushCo = nil
            if type(text) == "string" then Bridge.atomicWrite(FILE, FILE_HEAD .. text .. "\n") end
            S.lastSave = os.time()
        end
        S.flushPieceMax = math.max(S.flushPieceMax or 0, (os.clock() - t0) * 1000)
        if not S.flushCo then S.flushMs = S.flushPieceMax end   -- the dearest piece of this write
        return
    end
    if not S.dirty then return end
    if os.time() - (S.lastSave or 0) < CONFIG.SAVE_EVERY_SECONDS then return end
    S.dirty = false                                                  -- what changes from now on goes into the next write
    local data = S.data or {}
    S.flushCo = coroutine.create(function() return ser(data, "") end)
    S.flushPieceMax = 0
end

-- The game's two data tables read here, found by their paths (as the weather, companies, events and traders plugins
-- find them). Until 2026-12-13 every data table of the game was walked and its name compared.
local TABLES = { STATS = "/Game/NotStronghold/Data/buildingStats.buildingStats", ITEMS = "/Game/NotStronghold/Data/DT_Items.DT_Items" }
local function tableAt(path)
    local ok, t = pcall(StaticFindObject, path)
    if ok and valid(t) then return t end
    return nil
end

-- buildingStats rows that are workplaces (isWork), by building type -> the row's name. Plain values only.
local workRows
local function workName(bType)
    if not workRows then
        local rows, n = {}, 0
        local t = tableAt(TABLES.STATS)
        if t then
            t:ForEachRow(function(rowName, row)
                local id = tonumber(rowName)
                if id and row.isWork == true then rows[id] = row.DisplayName:ToString(); n = n + 1 end
            end)
        end
        if n == 0 then return nil end          -- table not there yet: ask again next time
        workRows = rows
    end
    return workRows[bType]
end

-- A plot's extension (0: none; seen live: 1 chicken coop, 2 goats or pigs, 3 blacksmith, 8 vegetable garden,
-- 9 joiner, 11 bowyer, 12 orchard, 14 hives, 16 another artisan) and its artisan job (0 for backyards).
local EXT_NAMES = { [1] = "chicken coop", [2] = "goats or pigs", [3] = "blacksmith", [8] = "vegetable garden",
                    [9] = "joiner", [11] = "bowyer", [12] = "orchard", [14] = "hives" }
local function plotTrade(b)
    local ext = b.Extensions
    local et = 0
    if #ext > 0 then et = tonumber(ext[1].Type) or 0 end
    return et, tonumber(b.artisanJob) or 0
end

-- ---- the ledger: families and what they know ---------------------------------------------------
local function regionKey(r)
    return r:GetFullName():match("[^.:]+$")
end

local function famRec(D, rkey, id, create)
    if rkey == nil or id == nil then return nil end
    local R = D.fam[rkey]
    if type(R) ~= "table" then
        if not create then return nil end
        R = {}; D.fam[rkey] = R
    end
    local rec = R[id]
    if type(rec) ~= "table" then
        if not create then return nil end
        rec = { t = {} }; R[id] = rec
    end
    if type(rec.t) ~= "table" then rec.t = {} end
    return rec
end

-- ---- the ledger: people ------------------------------------------------------------------------
-- Experience belongs to a person. People are kept inside their family's record (rec.p), so whatever keeps a
-- family's record with the family (above) keeps its people with it:
--   rec.p[key] = { n = name, r = family role (0 husband, 1 wife, 2 son, 3 daughter), t = { trade -> points },
--                  wk / wd = the workplace and the game day last seen working, yd = the day last credited for the
--                  home's yard, hs = { trade -> true } head start settled, gone = real time first found missing }
-- Who is who: the live unit carries no birth day (the save's DaysTotalWhenBorn is not readable, and unit.Age
-- reads 1 for everybody), so a person is the family (its slot is saved) plus the name (saved as CustomName);
-- a second member of the same name gets "#2". A rename, or a move to another family, is followed while the
-- game runs: the same unit object (UniqueID and address) seen under another name or family at the next look
-- keeps its record. A son or daughter who bears the name of a parent who is gone is a new person.
local function personPts(p, trade)
    return p and type(p.t) == "table" and tonumber(p.t[trade]) or 0
end

local function personAdd(p, rec, trade, points)
    points = points * (tonumber(CONFIG.XP_RATE) or 1)
    if not (points > 0) or type(p) ~= "table" then return end
    if type(p.t) ~= "table" then p.t = {} end
    local cur = tonumber(p.t[trade])
    if cur == nil then
        cur = 0
        if type(p.hs) ~= "table" then p.hs = {} end
        if not p.hs[trade] then
            p.hs[trade] = true                                   -- settled now, whatever it comes to: given once
            if (p.r == 2 or p.r == 3) and type(rec) == "table" and type(rec.p) == "table" then
                local best = 0
                for _, q in pairs(rec.p) do
                    if q ~= p and (q.r == 0 or q.r == 1) then best = math.max(best, personPts(q, trade)) end
                end
                local start = math.min(best * CONFIG.HEAD_START_SHARE, CONFIG.HEAD_START_MAX)
                if start > 0 then
                    cur = start
                    S.headStarts = (S.headStarts or 0) + 1
                    S.lastHeadStart = tostring(p.n) .. ": " .. string.format("%.1f", start) .. " in " .. trade
                end
            end
        end
    end
    local new = math.min(CONFIG.EXPERTISE_CAP, cur + points)
    if new ~= p.t[trade] then p.t[trade] = new; S.dirty = true end
    S.earned = (S.earned or 0) + points
end

local function personAtLeast(p, trade, points)
    if not (points > 0) or type(p) ~= "table" then return end
    if type(p.t) ~= "table" then p.t = {} end
    local new = math.min(CONFIG.EXPERTISE_CAP, points)
    if new > (tonumber(p.t[trade]) or 0) then p.t[trade] = new; S.dirty = true end
end

-- One family as it stands now. list: its members, each { name, role, uid, addr } (plain values).
-- Fills in each member's person record (m.p), and the two uid tables of this look.
local function censusFamily(rec, list, uidP, uidWho)
    if type(rec.p) ~= "table" then rec.p = {} end
    local P = rec.p
    -- the same unit object as at the last look, under another name or in another family: its record follows
    for _, m in ipairs(list) do
        local prev = S.uidWho[m.uid]
        if prev and prev.a == m.addr and type(prev.rec) == "table" and type(prev.rec.p) == "table"
           and (prev.rec ~= rec or prev.name ~= m.name) then
            local q = prev.rec.p[prev.key]
            if type(q) == "table" then
                prev.rec.p[prev.key] = nil
                m.carried = q
                S.personMoves = (S.personMoves or 0) + 1
                S.lastPersonMove = tostring(prev.name) .. " -> " .. tostring(m.name)
                S.dirty = true
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.role < b.role
    end)
    local used = {}
    for _, m in ipairs(list) do
        local key, k = m.name, 2
        while used[key] do key = m.name .. "#" .. k; k = k + 1 end
        used[key] = true
        m.key = key
    end
    for _, m in ipairs(list) do
        if m.carried then
            local there = P[m.key]
            if type(there) == "table" and there ~= m.carried then P[m.key .. "~" .. os.time()] = there end
            P[m.key] = m.carried
        end
    end
    for _, m in ipairs(list) do
        local p = P[m.key]
        if type(p) == "table" and not m.carried and p.gone and (p.r == 0 or p.r == 1) and (m.role == 2 or m.role == 3) then
            P[m.key .. "~" .. tostring(p.gone)] = p              -- a child named after a parent who is gone
            p = nil
        end
        if type(p) ~= "table" then p = { t = {} }; P[m.key] = p; S.dirty = true end
        if type(p.t) ~= "table" then p.t = {} end
        if p.n ~= m.name or p.r ~= m.role then p.n, p.r = m.name, m.role; S.dirty = true end
        if p.gone then p.gone = nil; S.dirty = true end
        m.p = p
        uidP[m.uid] = { p = p, f = rec, a = m.addr }
        uidWho[m.uid] = { a = m.addr, rec = rec, key = m.key, name = m.name }
    end
    -- those who are not here: kept for a while, then forgotten
    local now = os.time()
    for key, p in pairs(P) do
        if not used[key] then
            if type(p) ~= "table" or type(p.t) ~= "table" or next(p.t) == nil then P[key] = nil; S.dirty = true
            elseif not p.gone then p.gone = now; S.dirty = true
            elseif now - p.gone > CONFIG.FORGET_PERSON_REAL_DAYS * 86400 then P[key] = nil; S.dirty = true end
        end
    end
    -- once per family: every member inherits what the family had, brought down to the new scale
    if not rec.pm then
        if type(rec.t) == "table" and next(rec.t) ~= nil then
            local div = tonumber(OLD_SCALE_DIVISOR) or 1
            if div < 1 then div = 1 end
            for trade, pts in pairs(rec.t) do
                local v = (tonumber(pts) or 0) / div
                for _, m in ipairs(list) do
                    if v > (tonumber(m.p.t[trade]) or 0) then m.p.t[trade] = v end
                end
            end
            rec.old, rec.t = rec.t, {}                           -- kept for the record; never read again
            S.familiesConverted = (S.familiesConverted or 0) + 1
        end
        rec.pm = true
        S.dirty = true
    end
    -- once per family: how long each member has worked in each trade (p.dy, in game days; this is what the
    -- People tab shows beside a name). Nobody counted days per person before, so it is worked out from what
    -- the family had on the old scale at its 5 points a day (a family at the old cap of 500 gets 100 days,
    -- however long it really worked), plus the days earned since on the new scale.
    if not rec.dm then
        local div = math.max(1, tonumber(OLD_SCALE_DIVISOR) or 1)
        for _, m in ipairs(list) do
            local p = m.p
            if type(p.dy) ~= "table" then p.dy = {} end
            for trade, pts in pairs(p.t) do
                local old = type(rec.old) == "table" and tonumber(rec.old[trade]) or 0
                local days = old / POINTS_PER_DAY + math.max(0, pts - old / div) / POINTS_PER_WORKED_DAY
                days = math.floor(days + 0.5)
                if days > (tonumber(p.dy[trade]) or 0) then p.dy[trade] = days end
            end
        end
        rec.dm = true
        S.dirty = true
    end
end

-- Is the family now in a slot the one this record was kept for? Told by the first names of its members
-- and its home (both are in the save; ids are trusted unless these say otherwise).
local function sharedNames(a, b)
    local n, set = 0, {}
    for _, x in ipairs(a or {}) do set[x] = (set[x] or 0) + 1 end
    for _, x in ipairs(b or {}) do
        if (set[x] or 0) > 0 then set[x] = set[x] - 1; n = n + 1 end
    end
    return n
end

local function sameFamily(rec, c)
    if type(rec.names) ~= "table" or #rec.names == 0 then return true end      -- never looked at: trust the id
    local s = sharedNames(rec.names, c.names)
    if s >= 2 then return true end
    if s >= 1 and rec.home ~= nil and rec.home == c.home then return true end
    return false
end

-- Pure: R is one region's records (id -> record), cur the families living there now (id -> { names, home }),
-- n how many slots the region has. Returns the records as they should now be keyed, the records nobody
-- claimed, and whether anything had to be moved.
local function matchFamilies(R, cur, n, absDay)
    local lost, mismatch = {}, false
    for id = 0, n - 1 do
        local c, rec = cur[id], R[id]
        if rec and c and #c.names > 0 and not sameFamily(rec, c) then mismatch = true; break end
    end
    if not mismatch then
        for id, rec in pairs(R) do
            local c = cur[id]
            if c and #c.names > 0 then
                rec.names, rec.home, rec.seen = c.names, c.home, absDay
            elseif type(id) ~= "number" or id >= n or absDay - (tonumber(rec.seen) or absDay) > CONFIG.FORGET_FAMILY_DAYS then
                lost[#lost + 1] = rec; R[id] = nil
            end
        end
        return R, lost, false
    end
    -- somebody is not who the record says: every family keeps or finds its own record, by names and home
    local newR, taken = {}, {}
    for id = 0, n - 1 do
        local c, rec = cur[id], R[id]
        if rec and c and (#c.names == 0 or sameFamily(rec, c)) then newR[id] = rec; taken[id] = true end
    end
    for id = 0, n - 1 do
        local c = cur[id]
        if c and #c.names > 0 and not newR[id] then
            local best, bestScore
            for rid, rec in pairs(R) do
                if not taken[rid] and type(rec.names) == "table" and #rec.names > 0 then
                    local s = sharedNames(rec.names, c.names)
                    local sameHome = rec.home ~= nil and rec.home == c.home
                    if s >= 2 or (s >= 1 and sameHome) then
                        local score = s * 2 + (sameHome and 1 or 0)
                        if not bestScore or score > bestScore then best, bestScore = rid, score end
                    end
                end
            end
            if best ~= nil then newR[id] = R[best]; taken[best] = true end
        end
    end
    for rid, rec in pairs(R) do
        if not taken[rid] then lost[#lost + 1] = rec end
    end
    for id, rec in pairs(newR) do
        local c = cur[id]
        if c and #c.names > 0 then rec.names, rec.home, rec.seen = c.names, c.home, absDay end
    end
    return newR, lost, true
end

-- Read who lives in a region now and put the ledger in step with it: first the families, then their people.
-- uidP and uidWho are the tables of this look (unit UniqueID -> person), filled here.
local function resolveRegion(r, D, absDay, uidP, uidWho)
    local rkey = regionKey(r)
    local wf = r.workerFamilies
    local n = #wf
    local cur, living = {}, {}
    -- A person's family role (husband, wife, son, daughter) is dear to read (10 microseconds each, measured)
    -- and hardly ever changes: it is taken from the person's record, and read from the game only for somebody
    -- new, for a family with two members of one name, and for everybody on every tenth look.
    -- (S.censusNo counts the looks at the town, in scanBegin. It used to count the regions looked at, so that
    -- with two regions the tenth look never fell on the second one.)
    local allRoles = (S.censusNo or 0) % 10 == 1
    local R0 = type(D.fam[rkey]) == "table" and D.fam[rkey] or {}
    for i = 1, n do
        local f = wf[i]
        local members, names, list = f.familyMembers, {}, {}
        local rec0 = R0[i - 1]
        local P0 = type(rec0) == "table" and type(rec0.p) == "table" and rec0.p or nil
        local seen, twice = {}, false
        for j = 1, #members do
            local u = members[j]
            if valid(u) and not u.dead then
                local okn, nm = pcall(function() return u.DisplayName:ToString() end)
                if okn and type(nm) == "string" and nm ~= "" then
                    names[#names + 1] = nm
                    local uid = u.UniqueID
                    if type(uid) == "number" then
                        local known = (not allRoles) and P0 and P0[nm] or nil
                        local role = type(known) == "table" and not known.gone and tonumber(known.r) or nil
                        if role == nil then role = tonumber(u.assignedUnitRole) or -1 end
                        list[#list + 1] = { name = nm, role = role, uid = uid, addr = u:GetAddress(), at = j }
                        if seen[nm] then twice = true end
                        seen[nm] = true
                    end
                end
            end
        end
        if twice then                                            -- two of one name: tell them apart by their real roles
            for _, m in ipairs(list) do
                local u = members[m.at]
                if valid(u) then m.role = tonumber(u.assignedUnitRole) or -1 end
            end
        end
        living[i - 1] = list
        table.sort(names)
        local home, hk = f.familyHome, nil
        if valid(home) then
            local l = home:K2_GetActorLocation()
            hk = math.floor(l.X / 100 + 0.5) .. "," .. math.floor(l.Y / 100 + 0.5)
        end
        cur[i - 1] = { names = names, home = hk }
    end
    local R = D.fam[rkey]
    if type(R) ~= "table" then R = {}; D.fam[rkey] = R end
    local newR, lost, moved = matchFamilies(R, cur, n, absDay)
    D.fam[rkey] = newR
    -- Records nobody claimed. They used to be set aside (another game on the same map has other people in
    -- the same slots). NOTE: the test below is on the family's own old points (rec.t), which every family
    -- handed to its people long ago (censusFamily), so nothing is set aside any more: an unclaimed record is
    -- dropped here, at once, with its people. Since the records follow the save (the core puts the right
    -- copy of the file back on a load) that is no longer a loss between games; D.famLost only ever empties.
    for _, rec in ipairs(lost) do
        if type(rec.t) == "table" and next(rec.t) ~= nil then
            rec.lostAt, rec.region = os.time(), rkey
            D.famLost[#D.famLost + 1] = rec
        end
        S.dirty = true
    end
    if #D.famLost > 0 then
        for id = 0, n - 1 do
            local c = cur[id]
            if c and #c.names > 0 and not newR[id] then
                local best, bestScore
                for i, rec in ipairs(D.famLost) do
                    if rec.region == rkey and type(rec.names) == "table" then
                        local s = sharedNames(rec.names, c.names)
                        local sameHome = rec.home ~= nil and rec.home == c.home
                        if s >= 2 or (s >= 1 and sameHome) then
                            local score = s * 2 + (sameHome and 1 or 0)
                            if not bestScore or score > bestScore then best, bestScore = i, score end
                        end
                    end
                end
                if best then
                    local rec = table.remove(D.famLost, best)
                    rec.lostAt, rec.region = nil, nil
                    rec.names, rec.home, rec.seen = c.names, c.home, absDay
                    newR[id] = rec
                    S.familiesRestored = (S.familiesRestored or 0) + 1
                    S.dirty = true
                end
            end
        end
    end
    if moved then S.familyMoves = (S.familyMoves or 0) + 1; S.dirty = true end
    -- set-aside records are dropped after two months of real time, or when there are far too many
    local now = os.time()
    for i = #D.famLost, 1, -1 do
        local rec = D.famLost[i]
        if now - (tonumber(rec.lostAt) or now) > 60 * 86400 or i > 400 then table.remove(D.famLost, i); S.dirty = true end
    end
    -- the people of every family that has anybody
    local people = 0
    for id = 0, n - 1 do
        local list = living[id]
        if list and #list > 0 then
            local rec = newR[id]
            if type(rec) ~= "table" then
                rec = { t = {}, names = cur[id].names, home = cur[id].home, seen = absDay }
                newR[id] = rec
                S.dirty = true
            end
            if type(rec.t) ~= "table" then rec.t = {} end
            censusFamily(rec, list, uidP, uidWho)
            people = people + #list
        elseif type(newR[id]) == "table" and type(newR[id].p) == "table" then
            for _, p in pairs(newR[id].p) do                     -- nobody of this family is left
                if type(p) == "table" and not p.gone then p.gone = os.time(); S.dirty = true end
            end
        end
    end
    return rkey, n, people
end

-- The people of a building, from the ledger alone (no game objects): the living members of its families.
-- For a workplace, those seen working there within RECENT_WORK_DAYS if there are any (second result true);
-- otherwise, and for a home's yard, all of them.
local function peopleOf(D, rkey, ids, key, yard)
    local all, recent = {}, {}
    local today = tonumber(S.today) or 0
    for _, id in ipairs(ids) do
        local rec = famRec(D, rkey, id, false)
        if rec and type(rec.p) == "table" then
            for pk, p in pairs(rec.p) do
                if type(p) == "table" and not p.gone then
                    local e = { p = p, f = rec, fam = id, name = p.n or pk }
                    all[#all + 1] = e
                    if not yard and p.wk == key and math.abs(today - (tonumber(p.wd) or -1e9)) <= CONFIG.RECENT_WORK_DAYS then
                        recent[#recent + 1] = e
                    end
                end
            end
        end
    end
    local list = (#recent > 0) and recent or all
    table.sort(list, function(a, b)
        if a.fam ~= b.fam then return a.fam < b.fam end
        return a.name < b.name
    end)
    return list, #recent > 0
end

-- The families of a building: those assigned to a workplace or an artisan's plot, those living on a yard plot.
-- Returns the region's key and a list of family ids (the game's lists can repeat an id).
local function familiesOf(b, yard)
    local r = b.Region
    if not valid(r) then return nil, {} end
    local n = #r.workerFamilies
    local src = yard and b.occupantFamilyIDs or b.assignedFamilyIDs
    local ids, seen = {}, {}
    for i = 1, #src do
        local id = src[i]
        if type(id) == "number" and id >= 0 and id < n and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    return regionKey(r), ids
end

-- Everything known about one building, read live. nil for something that is not a building.
--   people   the persons its figures are averaged over (see peopleOf), nPeople how many, seenWorking whether
--            they are people seen at work there lately (true) or simply the members of its families
--   e        their average points in the building's trade (0 when nobody is there)
--   labor    points of Labor Speed (strokes), walk / yard / thrift / extra: shares; each the average over them
local function workplaceInfo(b)
    if not valid(b) then return nil end
    local ec = b.ExpertiseComponent
    if not valid(ec) then return nil end
    local raw = ec:GetExpertise()
    if type(raw) ~= "number" or raw ~= raw or raw < 0 then raw = 0 end
    local bType = tonumber(b.Data.bType) or -1
    local wname = workName(bType)
    local isWork = wname ~= nil
    local ext, artisan = 0, 0
    if not isWork then ext, artisan = plotTrade(b) end
    local household = ext > 0
    local info = { e = 0, rank = 0, rawGame = raw, isWork = isWork, household = household, ext = ext, artisan = artisan,
                   nFam = 0, ids = {}, people = {}, nPeople = 0, labor = 0, walk = 0, yard = 0, thrift = 0, extra = 0,
                   void = false, name = household and (EXT_NAMES[ext] or ("extension " .. ext)) or wname }
    if not isWork and not household then return info end       -- a house, a well...: no trade, nothing to show
    local loc = b:K2_GetActorLocation()
    local where = math.floor(loc.X / 100 + 0.5) .. "," .. math.floor(loc.Y / 100 + 0.5)
    local D = levelData()
    local crafts
    if household then
        info.key, info.trade = "plot@" .. where, "e" .. ext .. "j" .. artisan
        crafts = artisan > 0
    else
        local job = tonumber(b:getJobType()) or 0
        info.key, info.trade = job .. "@" .. where, "j" .. job
        info.void = D.void[info.key] == true
        crafts = raw > 0                         -- it has finished crafts: its work is strokes
    end
    local yard = household and artisan == 0
    local rkey, ids = familiesOf(b, yard)
    local people, seenWorking = peopleOf(D, rkey, ids, info.key, yard)
    local n, sum = #people, 0
    local sLabor, sWalk, sYard, sThrift, sExtra = 0, 0, 0, 0, 0
    -- A craft loses at most MAX_STROKE_SHARE of its strokes (shortenCrafts: share = pts / (base + pts), then held
    -- to that share), so points above base * share / (1 - share) speed nothing up. The figure and the pop-up rows
    -- show each person's points held to that, so they never promise more than the strokes really taken off
    -- (rewards audit X2, 2026-12-06). base: the game's own Labor Speed figure, asked with our hook quiet.
    local laborCap = 30
    if crafts and n > 0 then
        local s = tonumber(CONFIG.MAX_STROKE_SHARE) or 0
        if s <= 0 then
            laborCap = 0
        elseif s < 1 then
            local was = S.inside
            S.inside = true
            local okb, base = pcall(function() return b:GetTotalProductivityValueInPercents() end)
            S.inside = was
            if not okb or type(base) ~= "number" or base ~= base then base = 100 end
            if base < 1 then base = 1 end
            laborCap = base * s / (1 - s)
        end
    end
    for i = 1, n do
        local p = personPts(people[i].p, info.trade)
        local r = rankOf(p)
        people[i].pts = p
        sum = sum + p
        sLabor, sWalk = sLabor + math.min(laborFor(r), laborCap), sWalk + walkFor(r)
        sYard, sThrift = sYard + shareFrom(CONFIG.YARD_BY_RANK, r), sThrift + shareFrom(CONFIG.THRIFT_BY_RANK, r)
        if r >= 4 then sExtra = sExtra + shareFrom({ [4] = CONFIG.EXTRA_OUTPUT_MASTER }, 4) end
    end
    info.rkey, info.ids, info.nFam = rkey, ids, #ids
    info.people, info.nPeople, info.seenWorking, info.yardPlot = people, n, seenWorking, yard
    if crafts then
        if CONFIG.ENABLE_SPEED_BONUS then info.lever = "strokes" end
    elseif household then
        if CONFIG.ENABLE_YARD_BONUS then info.lever = "yard" end
    elseif CONFIG.ENABLE_WALK_BONUS then info.lever = "walk" end
    if n > 0 then
        info.e = math.min(CONFIG.EXPERTISE_CAP, sum / n)
        info.rank = rankOf(info.e)
        if info.lever == "strokes" then info.labor = math.floor(sLabor / n + 0.5) end
        if info.lever == "walk" then info.walk = sWalk / n end
        if info.lever == "yard" then info.yard = sYard / n end
        if crafts and household then
            if CONFIG.ENABLE_THRIFT then info.thrift = sThrift / n end
            if CONFIG.ENABLE_EXTRA_OUTPUT then info.extra = sExtra / n end
        end
    end
    return info
end

-- What we add to the game's two figures for this building (read by the hooks on the game's getters).
local function noteFigure(b, info, into)
    -- Walking pace goes into the Labor Speed figure as well: the game counts its own walking-speed perk
    -- (the ox handler's) in that total, and a pop-up row that says +3% beside an unchanged figure reads as a fault.
    local labor = 0
    if CONFIG.ENABLE_FIGURES then
        if info.lever == "strokes" then labor = info.labor
        elseif info.lever == "walk" then labor = math.floor((info.walk or 0) * 100 + 0.5) end
    end
    local yield = CONFIG.ENABLE_FIGURES and (info.yard + info.extra) or 0
    local name = b:GetFullName()
    if labor > 0 or yield > 0 then into[name] = { labor = labor, yield = yield } else into[name] = nil end
end

-- The one number everybody uses (stewardship does). nil for something that is not a building, else:
-- rank 0-4 and expertise 0-500 (the average of the building's people in its trade, see peopleOf), goal,
-- families, people, source (who was averaged), gameExpertise (the building's own number), workedPoints (the
-- same average), benefit ("strokes", "walk", "yard" or nil) and bonusPct.
function Bridge.workplaceRank(building)
    local ok, info = pcall(workplaceInfo, building)
    if not ok or not info then return nil end
    local goal = (info.rank + 1) * CONFIG.RANK_SIZE
    if goal > CONFIG.EXPERTISE_CAP then goal = CONFIG.EXPERTISE_CAP end
    local bonus = info.labor
    if info.lever == "walk" then bonus = pct(info.walk) elseif info.lever == "yard" then bonus = pct(info.yard) end
    return { rank = info.rank, rankName = RANK_NAMES[info.rank], expertise = info.e, goal = goal, families = info.nFam,
             people = info.nPeople, source = info.seenWorking and "people seen working there lately" or "members of the assigned families",
             gameExpertise = info.void and 0 or info.rawGame, workedPoints = info.e,
             benefit = info.lever, bonusPct = bonus, key = info.key, trade = info.trade }
end

-- A person's standing in a trade. unit: the live unit. Returns nil for something that is not a unit.
function Bridge.personRank(unit, trade)
    local ok, out = pcall(function()
        if not valid(unit) then return nil end
        local uid = unit.UniqueID
        local e = type(uid) == "number" and S.uidP[uid] or nil
        local p = e and e.a == unit:GetAddress() and e.p or nil
        local pts = personPts(p, trade)
        local rank = rankOf(pts)
        return { rank = rank, rankName = RANK_NAMES[rank], points = pts, shown = math.floor(pts),
                 goal = math.min(CONFIG.EXPERTISE_CAP, (rank + 1) * CONFIG.RANK_SIZE), known = p ~= nil,
                 name = p and p.n or nil }
    end)
    return ok and out or nil
end

-- A family's standing in a trade ("j17" for a job, "e3j16" for a plot's trade). region is the region's key
-- (the object's name); without it the first region that knows the family id is used.
function Bridge.familyRank(familyId, trade, region)
    local ok, out = pcall(function()
        local D = levelData()
        local id = tonumber(familyId)
        if id == nil then return nil end
        local rec
        if region then rec = famRec(D, tostring(region), id, false)
        else
            for rkey in pairs(D.fam) do rec = rec or famRec(D, rkey, id, false) end
        end
        -- the average of the family's living members
        local sum, n = 0, 0
        if rec and type(rec.p) == "table" then
            for _, q in pairs(rec.p) do
                if type(q) == "table" and not q.gone then sum = sum + personPts(q, trade); n = n + 1 end
            end
        end
        local p = n > 0 and sum / n or 0
        local rank = rankOf(p)
        return { rank = rank, rankName = RANK_NAMES[rank], points = p, members = n,
                 goal = math.min(CONFIG.EXPERTISE_CAP, (rank + 1) * CONFIG.RANK_SIZE), known = rec ~= nil }
    end)
    return ok and out or nil
end

-- ---- 2. the scan: who works where, what they earn ---------------------------------------------
local function pathOf(o)
    local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end)
    return ok and p or nil
end

local function find(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end

-- A number that changes when any family of the player's regions is given another workplace (or a family
-- comes or goes): which building object each family is assigned to. Cheap enough to ask every few ticks, so
-- that a reassignment brings the next look at the town forward instead of waiting for it.
local function rosterHash()
    local h = 7
    for _, rp in ipairs(S.regionPaths or {}) do
        local r = find(rp)
        if r then
            local wf = r.workerFamilies
            local n = #wf
            h = (h * 31 + n) % 2147483647
            for i = 1, n do
                local a = wf[i].assignedTo
                local addr = a:IsValid() and a:GetAddress() or 0
                h = (h * 31 + (addr % 1000003) + i) % 2147483647
            end
        end
    end
    return h
end

-- (Two leftovers were taken out here: the one-time import of stewardship's worked days into D.points, and the
-- function that worked out what a workplace was worth before skill belonged to people. Nothing read either:
-- a workplace first seen now gets a seed worth nothing, and seeds made by the older version are still handed
-- over in scanSlice.)

-- ---- household trades: thrift, the odd extra item, a better yard ------------------------------
-- Checked live: a plot's ProductionTrackerComponent logs what the household made, per item and day
-- (getGoodsProducedOver(n) = made today and on the n days before; today = DateCreated + ageOfBuildingInDays()),
-- for crafts (shields, iron parts...) as well as eggs, vegetables, fruit, hides, honey. And
-- building:addToInventory({Type, amt}) puts a unit into the plot's own stock without it being logged as
-- production (tried with one unit, which was taken out again), so what we give can never feed back.
-- For each unit the log shows as newly made, a fraction of a unit is owed (by rank); whole units are
-- handed over, fractions are kept in the record. Nothing is ever given for production we did not see happen.
-- The copy is read again on a new game day (and no more often than every RECIPE_REREAD_S of real time, for a game run
-- fast): another mod may change a recipe while a game runs (a brewing mod writes the item table at the start, others
-- when one of their settings changes; knowledge/mods/beverage-production-fix.md). Read once, the copy went stale.
local itemInputs, itemOutAmt      -- item id -> list of input item ids; item id -> units of it one craft gives
local itemsDay, itemsAt           -- the game day and the real time of that copy
local RECIPE_REREAD_S = 30
local function readRecipes()
    local map, outs, n = {}, {}, 0
    local t = tableAt(TABLES.ITEMS)
    if t then
        t:ForEachRow(function(rowName, row)
            local id = tonumber(rowName)
            if not id then return end
            n = n + 1
            local r, list = row.Resources, {}
            for i = 1, #r do
                local ty = tonumber(r[i].Type)
                if ty and ty > 0 then list[#list + 1] = ty end
            end
            if #list > 0 then map[id] = list end
            local o = row.craftingOutput
            for i = 1, #o do
                if tonumber(o[i].Type) == id and (tonumber(o[i].amt) or 0) > 1 then outs[id] = tonumber(o[i].amt) end
            end
        end)
    end
    return map, outs, n
end
local function inputsOf(item)
    local day, now = S.today, os.time()
    if not itemInputs or (day ~= nil and day ~= itemsDay and now - (itemsAt or 0) >= RECIPE_REREAD_S) then
        local ok, map, outs, n = pcall(readRecipes)
        if ok and n > 0 then
            itemInputs, itemOutAmt, itemsDay, itemsAt = map, outs, day, now
            S.recipeReads = (S.recipeReads or 0) + 1
        elseif not itemInputs then
            if not ok then error(map, 0) end   -- (the first read fails as it always did: the caller's guard reports it)
            return nil                         -- table not there yet: ask again next time
        else
            itemsAt = now                      -- the table could not be read just now: the copy stays, asked again later
        end
    end
    return itemInputs[item]
end
-- how many units of an item one craft gives (1 unless the recipe says more)
local function unitsPerCraft(item) return itemOutAmt and tonumber(itemOutAmt[item]) or 1 end

local function readProduced(ptc, days)
    local r = ptc:getGoodsProducedOver(days)
    if type(r) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(r) do
        if type(k) == "userdata" then k = k:get() end
        if type(v) == "userdata" then v = v:get() end
        if type(k) == "number" and type(v) == "number" then out[k] = v end
    end
    return out
end

-- Units newly made at a building since we last looked, per item. nil the first time, after a load back in
-- time or a long gap: nothing is ever counted that we did not see happen. Two answers: `fresh`, held to 20 an
-- item (the craft credit's count, as always), and `all`, held only to MAX_NEW_PER_LOOK an item against a bad read,
-- on which the household's shares are owed (rewards audit X6/X7, 2026-12-06: a harvest of more than 20 at one
-- look used to earn its share on 20 only).
local function newProduce(b, key, tag)
    local ptc = b.ProductionTrackerComponent
    if not valid(ptc) then return nil end
    local created, age = ptc.DateCreated, ptc:ageOfBuildingInDays()
    if type(created) ~= "number" or type(age) ~= "number" then return nil end
    local today = created + age
    local mem = S.prod[key]
    local now, fresh, all
    if mem and mem.trade == tag and today >= mem.day and today - mem.day <= CONFIG.MAX_PRODUCE_GAP_DAYS then
        local span = readProduced(ptc, today - mem.day)
        if span then
            if today == mem.day then now = span end
            fresh, all = {}, {}
            local most = tonumber(CONFIG.MAX_NEW_PER_LOOK) or 200
            for item, q in pairs(span) do
                local new = q - (tonumber(mem.q[item]) or 0)
                if new > 0 then fresh[item] = math.min(new, 20); all[item] = math.min(new, most) end
            end
        end
    end
    now = now or readProduced(ptc, 0)
    if now then S.prod[key] = { day = today, q = now, trade = tag } end
    return fresh, all
end

-- fresh: what newProduce returned for this plot
local function householdProduce(b, info, rec, fresh)
    if type(fresh) ~= "table" then return end
    if type(rec.acc) ~= "table" then rec.acc = {} end
    if type(rec.accItem) ~= "table" then rec.accItem = {} end
    local acc, gifts = rec.acc, 0
    local function pay(name, item, counter)
        while (tonumber(acc[name]) or 0) >= 1 and gifts < CONFIG.MAX_GIFTS_PER_SCAN do
            b:addToInventory({ Type = item, amt = 1 })
            acc[name] = acc[name] - 1
            gifts = gifts + 1
            rec[counter] = (tonumber(rec[counter]) or 0) + 1
            S.gifts = S.gifts or {}
            S.gifts[counter] = (S.gifts[counter] or 0) + 1
            S.lastGift = counter .. ": item " .. item .. " at " .. info.key
        end
    end
    local function owe(name, amount, item, counter)
        if amount <= 0 then return end
        acc[name] = (tonumber(acc[name]) or 0) + amount
        rec.accItem[name] = { item, counter }
        S.dirty = true
        pay(name, item, counter)
        -- what could not be handed over in this look is kept and handed over at the next looks (below), so the
        -- share shown is the share given (rewards audit X6/X7, 2026-12-06; it was cut to 3 here, and the rest was
        -- lost); held to MAX_HOUSEHOLD_DEBT units of one kind only as a stop against a bad read
        local most = tonumber(CONFIG.MAX_HOUSEHOLD_DEBT) or 60
        if acc[name] > most then acc[name] = most end
    end
    -- first what earlier looks still owe (a garden's harvest share must not wait a year for the next harvest)
    for name, what in pairs(rec.accItem) do
        if gifts >= CONFIG.MAX_GIFTS_PER_SCAN then break end
        if type(what) == "table" and tonumber(what[1]) and type(what[2]) == "string" then
            if (tonumber(acc[name]) or 0) >= 1 then S.dirty = true; pay(name, tonumber(what[1]), what[2]) end
        else
            rec.accItem[name] = nil
        end
    end
    for item, new in pairs(fresh) do
        S.unitsSeen = (S.unitsSeen or 0) + new
        if info.artisan > 0 then
            local inputs = inputsOf(item)
            if info.thrift > 0 and inputs then
                local pick = inputs[((tonumber(rec.saved) or 0) % #inputs) + 1]
                -- thrift is a share of an input saved PER CRAFT, so the units made are divided by the units one
                -- craft gives, as the craft credit does (creditCrafts). Until 2026-12-13 it was owed per unit made:
                -- a recipe that gives 2 a craft (or one doubled by another mod) paid the input back twice over.
                owe("thrift", new / unitsPerCraft(item) * info.thrift, pick, "saved")
            end
            if info.extra > 0 then owe("extra", new * info.extra, item, "extra") end
        elseif info.yard > 0 then
            owe("i" .. item, new * info.yard, item, "produce")
        end
    end
end

-- How much a finished craft of an item teaches, as a factor, and how many units one craft of it gives.
local function craftFactor(item)
    if armsSet[tostring(item)] then return CONFIG.CRAFT_FACTOR_ARMS end
    local inputs = inputsOf(item)
    if inputs and #inputs >= 2 then return CONFIG.CRAFT_FACTOR_MULTI_INPUT end
    return CONFIG.CRAFT_FACTOR_PLAIN
end

-- The crafts finished at a workshop since the last look (from its production log) are credited to the
-- workers who were seen starting crafts there in that time, in proportion; if nobody was caught at it
-- (crafts shorter than a tick), to those seen working there today.
local function creditCrafts(info, fresh, today)
    local by = S.craftsBy[info.key]
    if type(fresh) ~= "table" or next(fresh) == nil or not CONFIG.ENABLE_WORKED_DAYS then return end
    S.craftsBy[info.key] = nil                                       -- the starts seen so far are settled with this
    local points, crafts = 0, 0
    for item, units in pairs(fresh) do
        local factor = craftFactor(item)                             -- (this also loads the item table)
        local n = units / unitsPerCraft(item)
        crafts = crafts + n
        points = points + n * CONFIG.POINTS_PER_CRAFT * factor
    end
    if points <= 0 then return end
    if points > CONFIG.MAX_CRAFT_CREDIT then points = CONFIG.MAX_CRAFT_CREDIT end
    local total = 0
    if type(by) == "table" then
        for _, e in pairs(by) do total = total + e.c end
    end
    if total > 0 then
        for p, e in pairs(by) do personAdd(p, e.f, info.trade, points * e.c / total) end
        S.craftsToMaker = (S.craftsToMaker or 0) + crafts
    else
        -- nobody was caught starting a craft (at high game speed a craft is over between two looks): the
        -- workshop's people share it (those seen working there lately, else the members of its families)
        local here = info.people
        if #here == 0 then S.craftsNobody = (S.craftsNobody or 0) + crafts; return end
        for _, e in ipairs(here) do personAdd(e.p, e.f, info.trade, points / #here) end
        S.craftsShared = (S.craftsShared or 0) + crafts
    end
    S.craftsCredited = (S.craftsCredited or 0) + crafts
    S.craftPoints = (S.craftPoints or 0) + points
    local st = S.acct[info.key]                                      -- for the pace shown by the status command
    if not st then st = { all = 0, work = 0, pts = 0, craft = 0 }; S.acct[info.key] = st end
    st.craft = st.craft + points
    st.crafts = (st.crafts or 0) + crafts
end

-- The look at the town is spread over several ticks so that none of them carries all of it:
--   scanBegin   the calendar, and who is who (families and people)
--   scanSlice   a slice of the buildings (as many as fit into SCAN_BUDGET_MS), gathering into S.scanAcc
--   scanFinish  forget what is gone, hand the new lists to the tick
local function scanBegin()
    S.lastScan, S.scanDue = S.tickNo, false
    S.scanAcc = nil
    local buildings = FindAllOf("SMBuildingMaster")
    if not buildings or #buildings == 0 then                       -- main menu
        S.world = false
        S.levelNow = nil
        S.craft, S.work, S.yards, S.fig, S.uidP = {}, {}, {}, {}, {}
        return
    end
    S.world = true
    S.levelNow = nil                                               -- asked for afresh once per look
    local level = levelNow()
    local D = levelData()

    -- Before anything old is brought down to the new scale: one copy of the data file as it was.
    local meta = S.data._meta
    if type(meta) ~= "table" then meta = {}; S.data._meta = meta end
    if not meta.rescale then
        local backup = Bridge.data .. "workshop_expertise.before_rescale.lua"
        local text = Bridge.readFile(FILE)
        if text and not Bridge.readFile(backup) then Bridge.atomicWrite(backup, text) end
        meta.rescale = { divisor = OLD_SCALE_DIVISOR, at = os.date("%Y-%m-%d %H:%M"), backup = "workshop_expertise.before_rescale.lua",
                         backupWritten = Bridge.readFile(backup) ~= nil }
        S.dirty = true
    end

    local pc = FindFirstOf("PlayerController")
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)   -- (not the controller's: that is a villager in walk-about mode)
    if not valid(pawn) then pawn = nil end

    -- the calendar: today (the game's own count of days), and days gone by since the last scan
    local dayDelta = 0
    local tc = FindFirstOf("TemporalComponent")
    if valid(tc) then
        local abs = tonumber(tc.daysTotal)
        if type(abs) == "number" then
            if S.absDay and S.absLevel == level and abs > S.absDay then
                dayDelta = math.min(abs - S.absDay, CONFIG.MAX_DAYS_PER_STEP)
            end
            if S.absLevel ~= level or (S.absDay and abs < S.absDay) then
                S.craftsBy, S.famGT = {}, {}                         -- another map, or a load back in time
            end
            S.scanDays = (S.absDay and S.absLevel == level and abs > S.absDay and abs - S.absDay < 30) and (abs - S.absDay) or 0
            S.absDay, S.absLevel = abs, level
            S.today = abs
        end
    end
    local absDay = S.absDay or 0
    local today = S.today or absDay

    -- who is who: put the ledger in step with the families and people living here now
    local uidP, uidWho = {}, {}
    local regionPaths = {}
    S.censusNo = (S.censusNo or 0) + 1                             -- (resolveRegion reads everybody's role on every tenth)
    if pawn then
        local known, people = 0, 0
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            local ok, err = pcall(function()
                if not r:IsValid() or #r.workerFamilies == 0 then return end
                local own = r.ownerPawn
                if valid(own) and own == pawn then
                    local _, n, np = resolveRegion(r, D, absDay, uidP, uidWho)
                    known, people = known + (n or 0), people + (np or 0)
                    regionPaths[#regionPaths + 1] = pathOf(r)
                end
            end)
            if not ok then S.resolveError = tostring(err) end
        end
        S.familiesLiving, S.peopleLiving = known, people
    end
    S.uidP, S.uidWho = uidP, uidWho
    S.regionPaths = regionPaths
    S.rosterSeen = rosterHash()

    S.scanAcc = { level = level, dayDelta = dayDelta, absDay = absDay, today = today, next = 1, slices = 0,
                  paths = nil,                     -- the player's buildings, by path: listed by the first slice
                  ranks = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 },
                  craft = {}, work = {}, yards = {}, fig = {}, places = {}, alive = {}, alivePlots = {},
                  famTitle = {}, famTrade = {},    -- family id -> rank word; family record -> the trade of its job
                  seenKey = {}, staffed = 0, seeded = 0, watched = 0, pawnSeen = pawn ~= nil }
end

-- One slice of the buildings. Returns true when all of them have been looked at.
local function scanSlice()
    local A = S.scanAcc
    if levelNow() ~= A.level then                                    -- the world went away under us: start again
        S.scanAcc = nil
        S.scanDue = true
        return false
    end
    local D = levelData()
    if not A.paths then
        -- the first slice only lists the player's buildings (plain strings; each is looked up again later)
        local paths = {}
        local pc = FindFirstOf("PlayerController")
        local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)
        if valid(pawn) then
            for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
                if b:IsValid() and b.ownerPawn == pawn then
                    local okp, full = pcall(b.GetFullName, b)
                    local p = okp and type(full) == "string" and full:match("^%S+%s+(.+)$") or nil
                    if p then paths[#paths + 1] = p end
                end
            end
        end
        A.paths = paths
        A.slices = A.slices + 1
        return #paths == 0
    end
    local buildings = A.paths
    local dayDelta, absDay, today = A.dayDelta, A.absDay, A.today
    local ranks = A.ranks
    local craft, work, yards, fig, places = A.craft, A.work, A.yards, A.fig, A.places
    local alive, alivePlots = A.alive, A.alivePlots
    local staffed, seeded, watched = 0, 0, 0
    local famTitle, famTrade = A.famTitle, A.famTrade
    local oldDiv = math.max(1, tonumber(OLD_SCALE_DIVISOR) or 1)
    -- as many buildings as fit into this tick's share of time (SCAN_BUDGET_MS), at least one
    local n = #buildings
    local from, to = A.next, A.next - 1
    local budget = (tonumber(CONFIG.SCAN_BUDGET_MS) or 3.5) / 1000
    local tSlice = os.clock()
    for bi = from, n do
        if bi > from and os.clock() - tSlice >= budget then break end
        to = bi
        local b = find(buildings[bi])
        local okb, errb = pcall(function()
            if not b then return end                                 -- (gone since the look began)
            local info = workplaceInfo(b)
            if not info or not info.key then return end
            if A.seenKey[info.key] then return end                   -- (the list moved between slices: once is enough)
            A.seenKey[info.key] = true
            local household, trade, rkey = info.household, info.trade, info.rkey
            if household then alivePlots[info.key] = true else alive[info.key] = true end
            local built = b.Data.constructed == true
            local asleep = b.sleep == true
            local fresh = false                                    -- family points changed: read the building again

            -- a plot's own record: its trade (a new trade starts everything about the plot again), what it was given
            local rec
            if household then
                rec = D.plots[info.key]
                if type(rec) ~= "table" then
                    rec = { trade = trade, days = 0, since = absDay }
                    D.plots[info.key] = rec; S.dirty = true
                elseif rec.trade ~= trade then
                    rec = { trade = trade, days = 0, since = absDay }
                    D.plots[info.key] = rec; S.dirty = true
                    S.prod[info.key] = nil
                    S.tradeChanges = (S.tradeChanges or 0) + 1
                    if type(D.seed[info.key]) == "table" then D.seed[info.key].done = true end   -- the old trade's worth is not this one's
                end
            end

            -- A workplace that was unstaffed when skill went from buildings to people still holds what it was
            -- worth then (old scale): it goes, once, to the people of the first families assigned to it.
            -- Nothing new is ever taken from the game's building number: a workplace first seen now holds nothing.
            local sd = D.seed[info.key]
            if type(sd) ~= "table" then
                sd = { e = 0, trade = trade, done = true }
                D.seed[info.key] = sd; S.dirty = true
            end
            if not sd.done then
                if sd.trade ~= trade then
                    sd.done = true; S.dirty = true
                elseif info.nPeople > 0 then
                    for _, e in ipairs(info.people) do personAtLeast(e.p, trade, (tonumber(sd.e) or 0) / oldDiv) end
                    sd.done = true; S.dirty = true
                    seeded = seeded + 1
                    fresh = true
                end
            end

            -- People earn their days in the tick (peoplePass: seen on a work task) and, here, their crafts.
            local working = info.nFam > 0 and built and (household or not asleep)
            local made, madeAll
            if working then
                staffed = staffed + 1
                if household and dayDelta > 0 then rec.days = (tonumber(rec.days) or 0) + dayDelta; S.dirty = true end
                if household or info.lever == "strokes" then
                    local okn, res, resAll = pcall(newProduce, b, info.key, trade)
                    if okn then made, madeAll = res, resAll else S.produceError = tostring(res) end
                end
                if info.lever == "strokes" and made then
                    creditCrafts(info, made, today)
                    fresh = true
                end
            end
            if fresh then info = workplaceInfo(b) or info end

            if household and info.nFam > 0 and made then
                -- the household's shares are owed on all it made (madeAll), not on the craft-credit count (made,
                -- held to 20 an item a look): rewards audit X6/X7, 2026-12-06
                local okp, errp = pcall(householdProduce, b, info, rec, madeAll or made)
                if not okp then S.produceError = tostring(errp) end
            end

            -- what the people here give the place, and who is to be watched at work
            noteFigure(b, info, fig)
            if info.nPeople > 0 then ranks[info.rank] = ranks[info.rank] + 1 end
            if info.nFam > 0 and not info.yardPlot then
                -- each family's title for the People tab: the rank of its members' average in the trade of its job
                for _, id in ipairs(info.ids) do
                    local frec = famRec(D, rkey, id, false)
                    if frec and type(frec.p) == "table" then
                        local sum, cnt = 0, 0
                        for _, q in pairs(frec.p) do
                            if type(q) == "table" and not q.gone then sum = sum + personPts(q, trade); cnt = cnt + 1 end
                        end
                        if cnt > 0 then famTitle[id] = trText(RANK_TITLES[rankOf(sum / cnt)]); famTrade[frec] = trade end
                    end
                end
            end
            if info.nFam > 0 then
                if info.lever == "strokes" then
                    local p = pathOf(b)
                    local cut = false                                -- does anybody's rank here cut strokes?
                    for _, e in ipairs(info.people) do
                        if laborFor(rankOf(e.pts)) > 0 then cut = true end
                    end
                    if p then craft[#craft + 1] = { path = p, key = info.key, trade = trade, rkey = rkey, cut = cut } end
                end
                if info.yardPlot then
                    for _, id in ipairs(info.ids) do yards[#yards + 1] = { rkey = rkey, id = id, trade = trade } end
                elseif working then
                    local rpath = pathOf(b.Region)
                    for _, id in ipairs(info.ids) do
                        local pace = false                           -- does anybody of this family walk faster here?
                        local frec = famRec(D, rkey, id, false)
                        for _, q in pairs(frec and frec.p or {}) do
                            if type(q) == "table" and not q.gone then
                                watched = watched + 1
                                if info.lever == "walk" and walkFor(rankOf(personPts(q, trade))) > 0 then pace = true end
                            end
                        end
                        if rpath then
                            work[#work + 1] = { rpath = rpath, fkey = tostring(rkey) .. ":" .. id, id = id, key = info.key,
                                                trade = trade, walk = info.lever == "walk", pace = pace }
                        end
                    end
                end
            end
            if info.nPeople > 0 then
                local who = {}
                for i, e in ipairs(info.people) do who[i] = { name = e.name, fam = e.fam, points = e.pts } end
                places[#places + 1] = { key = info.key, name = info.name, trade = trade, plot = household, region = rkey,
                    rank = info.rank, e = info.e, people = who, seenWorking = info.seenWorking, families = info.nFam,
                    lever = info.lever, labor = info.labor,
                    walk = info.walk, yard = info.yard, thrift = info.thrift, extra = info.extra, asleep = asleep,
                    days = rec and (tonumber(rec.days) or 0) or nil, saved = rec and (tonumber(rec.saved) or 0) or nil,
                    extraItems = rec and (tonumber(rec.extra) or 0) or nil, produce = rec and (tonumber(rec.produce) or 0) or nil }
            end
        end)
        if not okb then S.scanError = tostring(errb) end
    end
    A.staffed, A.seeded, A.watched = A.staffed + staffed, A.seeded + seeded, A.watched + watched
    A.next, A.slices = to + 1, A.slices + 1
    return to >= n
end

-- The look is complete: forget what is gone, and hand the new lists to the tick.
local function scanFinish()
    local A = S.scanAcc
    S.scanAcc = nil
    local D = levelData()
    local pawn = A.pawnSeen
    local ranks = A.ranks
    local craft, work, yards, fig, places = A.craft, A.work, A.yards, A.fig, A.places
    local alive, alivePlots = A.alive, A.alivePlots
    local staffed, seeded, watched = A.staffed, A.seeded, A.watched
    local famTitle, famTrade = A.famTitle, A.famTrade
    local uidP = S.uidP
    -- forget records of workplaces that are gone (demolished), but only when we could tell whose buildings are whose
    -- (and only after it has been missing for several scans in a row, so one bad read loses nothing)
    -- and never when none of the known workplaces stands: that is another game on this map, not a demolition
    local sameGame = false
    for key in pairs(D.seed) do
        if alive[key] or alivePlots[key] then sameGame = true; break end
    end
    if pawn and sameGame then
        S.gone = S.gone or {}
        for _, name in ipairs({ "points", "seed", "plots" }) do
            for key in pairs(D[name]) do
                local here = alive[key] or alivePlots[key]
                local gk = name .. ":" .. key
                if here then S.gone[gk] = nil
                else
                    S.gone[gk] = (S.gone[gk] or 0) + 1
                    if S.gone[gk] >= 6 then
                        D[name][key] = nil; S.gone[gk] = nil; S.dirty = true
                        if name == "plots" then S.prod[key] = nil end
                    end
                end
            end
        end
    end
    S.ranks, S.craft, S.work, S.yards, S.fig, S.places = ranks, craft, work, yards, fig, places
    S.ranked, S.staffed, S.peopleWatched = #craft, staffed, watched
    S.seededTotal = (S.seededTotal or 0) + seeded
    -- for the People tab: each person's own rank in the trade of the family's job and how long he or she has
    -- worked in it ("Journeyman · 1 yr 4 mo"; the family's line carries the family's average)
    local times = {}
    for uid, e in pairs(uidP) do
        local tr = famTrade[e.f]
        if tr then
            times[uid] = trText(RANK_TITLES[rankOf(personPts(e.p, tr))]) .. " \xC2\xB7 " .. timeWords(type(e.p.dy) == "table" and e.p.dy[tr] or 0)
        end
    end
    if not (CONFIG.PANEL_ENABLED and CONFIG.ENABLE_PEOPLE_TAB) then famTitle, times = {}, {} end   -- switched off: nothing is shown
    S.famTitle, S.timeWords = famTitle, times
    -- the rank words that may stand in front of a family's job line, each with its space: in the player's language
    -- and in English (hotFamilyRow takes one off before it puts the family's present rank there)
    local pre, seen = {}, {}
    for r = 0, 4 do
        for _, word in ipairs({ trText(RANK_TITLES[r]), RANK_TITLES[r] }) do
            if type(word) == "string" and word ~= "" and not seen[word] then seen[word] = true; pre[#pre + 1] = word .. " " end
        end
    end
    S.rankPrefix = pre
    -- for the pace seen: workshop-days and person-days gone by while we watched
    local days = tonumber(S.scanDays) or 0
    S.shopDays = (S.shopDays or 0) + #craft * days
    S.watchDays = (S.watchDays or 0) + watched * days
end

-- ---- 3a. the game's own figures, and faster crafts --------------------------------------------
-- The panel reads Labor Speed from SMBuildingMaster:GetTotalProductivityValueInPercents and Efficiency from
-- :GetSummedYieldModifierValue (both native). DISPLAY ONLY (read from the game's code on 2026-12-13, untested in
-- play): the game's gameplay never calls these two getters, it reads the modifier lists natively; so what the hook
-- returns changes what is shown and nothing else. A post hook on a native function may return a value that
-- replaces the function's result. To learn the game's own value we call the getter again with S.inside set,
-- during which our hook answers nothing.
local function baseFigure(b, kind)
    S.inside = true
    local ok, v = pcall(function()
        if kind == "yield" then return b:GetSummedYieldModifierValue() end
        return b:GetTotalProductivityValueInPercents()
    end)
    S.inside = false
    if ok and type(v) == "number" and v == v then return v end
    return nil
end

-- Are the figures being raised now? (Not while the game's own stroke counts are still being watched on this
-- map, not when switched off by hand with Bridge.G.workshop_expertise.figureOff = true.)
local function figuresLive(D)
    if not CONFIG.ENABLE_FIGURES or S.figureOff then return false end
    if not (S.panel and S.panel.hooked and S.panel.hooked["fig:labor"]) then return false end
    return (tonumber(D.own.cal) or 0) >= CONFIG.CALIBRATION_CRAFTS
end

-- Called from the hooks: what the getter should answer instead, or nil to leave the game's answer.
local function onFigure(kind, b)
    if S.inside or not S.figLive then return nil end
    if not valid(b) then return nil end
    local f = S.fig[b:GetFullName()]
    if not f then return nil end
    local add = f[kind]
    if not add or add <= 0 then return nil end
    local base = baseFigure(b, kind)
    if not base then return nil end
    if kind == "labor" then return math.floor(base + add + 0.5) end
    return base + add
end

-- The game's own stroke count for a craft, remembered per workplace and item, separately for the time that
-- workplace's Labor Speed figure was being raised by our hook and the time it was not. If any gameplay code
-- read the raised figure, the game's own counts would drop while it is raised, and cutting strokes ourselves
-- as well would count the rank twice. ownComparison() puts the two side by side; when the counts do drop,
-- S.gameReadsFigure is set and we stop cutting (the game is then doing it).
-- ANSWERED BY THE GAME'S CODE (2026-12-13, untested in play): no gameplay code reads the hooked getter; the stroke
-- count comes from the modifier list through a native routine of its own. So the counts cannot drop for that
-- reason, and a ratio below DOUBLE_COUNT_RATIO would have another cause (other perks, maintenance, other goods).
-- The watch is left as it is until the owner decides about it.
local function recordOwn(D, key, item, n, raised, ranked)
    local own = D.own
    local book = raised and own.on or own.off
    local k = tostring(key) .. "#" .. tostring(item)
    local e = book[k]
    if type(e) ~= "table" then e = {}; book[k] = e end
    local nk = tostring(n)
    if (tonumber(e[nk]) or 0) < 500 then e[nk] = (tonumber(e[nk]) or 0) + 1 end
    if ranked and not raised then own.cal = (tonumber(own.cal) or 0) + 1 end
    S.dirty = true
end

local function ownComparison(D)
    local function mean(e)
        local s, c = 0, 0
        for nk, times in pairs(e) do
            local n = tonumber(nk)
            if n then s = s + n * times; c = c + times end
        end
        return c > 0 and s / c or 0, c
    end
    local function spell(e)
        local a = {}
        for nk, times in pairs(e) do a[#a + 1] = nk .. "x" .. times end
        table.sort(a)
        return table.concat(a, " ")
    end
    local out, num, den, compared = {}, 0, 0, 0
    for k, off in pairs(D.own.off) do
        local on = D.own.on[k]
        if type(on) == "table" and type(off) == "table" then
            local mo, co = mean(off)
            local mn, cn = mean(on)
            if co >= 3 and cn >= 3 and mo > 0 then
                local w = math.min(co, cn)
                num, den, compared = num + (mn / mo) * w, den + w, compared + 1
            end
            out[#out + 1] = { workplaceAndItem = k, notRaised = spell(off), raised = spell(on),
                              meanNotRaised = math.floor(mo * 100 + 0.5) / 100, meanRaised = math.floor(mn * 100 + 0.5) / 100,
                              craftsNotRaised = co, craftsRaised = cn }
        end
    end
    local ratio = den > 0 and (num / den) or nil
    return out, ratio, compared
end

local function shortenCrafts(b, c, D)
    local list = b.unitCache_craftingTasks
    local base, raised, ranked
    for i = 1, #list do
        local u = list[i]
        if u:IsValid() and not u.dead then
            local tasks = u.Tasks
            if #tasks > 0 and tonumber(tasks[1].Type) == TASK_CRAFTING then
                local uid, n, rep = u.UniqueID, u.targetRepetitions, u.repetitions
                if type(uid) == "number" and type(n) == "number" and type(rep) == "number" then
                    local st = S.units[uid]
                    if n < CONFIG.MIN_STROKES or rep >= n then
                        S.units[uid] = nil                       -- not hammering yet (walking, fetching) or just done
                    else
                        local isNew = (st == nil) or (n ~= st.wrote) or (st.k == 0 and rep < st.lastRep)
                        if isNew then
                            -- n is the game's own stroke count here: we never start from a number we wrote.
                            if ranked == nil then
                                local f = S.fig[b:GetFullName()]
                                ranked = f ~= nil and (f.labor or 0) > 0
                                raised = ranked and S.figLive == true
                            end
                            recordOwn(D, c.key, tonumber(tasks[1].resourceType) or -1, n, raised, ranked)
                            local k = 0
                            -- who this is (the same unit object as at the last look at the families)
                            local who = S.uidP[uid]
                            if who and who.a ~= u:GetAddress() then who = nil end
                            if who then                              -- a craft of his: remembered until the workshop's
                                local by = S.craftsBy[c.key]         -- log shows what was finished (creditCrafts)
                                if not by then by = {}; S.craftsBy[c.key] = by end
                                local e = by[who.p]
                                if not e then e = { c = 0, f = who.f }; by[who.p] = e end
                                e.c = e.c + 1
                            end
                            -- this worker's own rank in this trade decides
                            local pts = laborFor(rankOf(personPts(who and who.p, c.trade)))
                            if pts > 0 and CONFIG.ENABLE_SPEED_BONUS and not S.gameReadsFigure then
                                base = base or baseFigure(b, "labor") or 100
                                if base < 1 then base = 1 end
                                local share = pts / (base + pts)
                                if share > CONFIG.MAX_STROKE_SHARE then share = CONFIG.MAX_STROKE_SHARE end
                                local x = n * share
                                k = math.floor(x)
                                if math.random() < x - k then k = k + 1 end
                            end
                            local newN = n - k
                            if newN < rep + 1 then newN = rep + 1 end
                            if newN < 1 then newN = 1 end
                            k = n - newN
                            if k > 0 then
                                u.targetRepetitions = newN
                                S.shortened = S.shortened + 1
                                S.strokesSaved = S.strokesSaved + k
                            end
                            S.crafts = S.crafts + 1
                            S.strokesSeen = S.strokesSeen + n
                            S.units[uid] = { wrote = newN, k = k, own = n, lastRep = rep, t = S.tickNo }
                        else
                            st.lastRep, st.t = rep, S.tickNo
                        end
                    end
                end
            end
        end
    end
end

-- ---- 3b. quicker on their feet ------------------------------------------------------------------
-- Checked live on one granary worker: unit.Speed is what the unit walks at (15.625 for every villager,
-- 195 units a second on the ground; x1.5 gave 293) and the game left a changed value alone until it was
-- put back. unit.speedFactor does nothing. The game's own value is never lost: we remember it per worker,
-- only ever write (the game's value) x (1 + bonus), and put the game's value back when the worker is on
-- no work task, his family leaves the workplace, the workplace is paused, or the bonus is switched off.
-- (known: the caller has already seen that the unit is on a work task; reading a task's kind is dear)
local function applyWalk(u, bonus, known)
    if not u:IsValid() then return end
    local uid = u.UniqueID
    if type(uid) ~= "number" then return end
    local mem, now = S.walk, S.tickNo
    local m = mem[uid]
    if bonus and not known then
        local tasks = u.Tasks
        if u.dead or #tasks == 0 or not WALK_TASKS[tonumber(tasks[1].Type) or -1] then bonus = nil end
    end
    if not bonus and not m then return end
    local sp = u.Speed
    if type(sp) ~= "number" or sp ~= sp then return end
    local base
    if m and math.abs(sp - m.wrote) < 0.01 then
        base = m.base                                    -- still the value we wrote: the game's own is the one we kept
    else
        base = sp                                        -- the game's own value (first sight, or the game changed it)
        if not m and S.refSpeed then
            -- left over from before a restart of the game? (ours is exactly reference x a rank's bonus)
            for r = 1, 4 do
                if math.abs(sp / S.refSpeed - (1 + walkFor(r))) < 0.002 then base = S.refSpeed end
            end
        end
    end
    if base <= 1 or base > 100 then mem[uid] = nil; return end
    if not S.lowSpeed or base < S.lowSpeed then S.lowSpeed = base end
    local want = bonus and base * (1 + bonus) or base
    if math.abs(sp - want) > 0.001 then
        u.Speed = want
        S.walkWrites = (S.walkWrites or 0) + 1
    end
    if bonus then mem[uid] = { base = base, wrote = want, t = now } else mem[uid] = nil end
end
-- (the desk tests of tools\testkit run these rules on stand-ins)
if Bridge.TESTKIT then
    S.test = { inputsOf = inputsOf, unitsPerCraft = unitsPerCraft, householdProduce = householdProduce, creditCrafts = creditCrafts, applyWalk = applyWalk,
        workName = workName, CONFIG = CONFIG, TABLES = TABLES }
end

-- What a workplace's people earned while we watched, for the pace shown by the status command:
-- all = person-days looked at, work = person-days found working, pts = points from work time, craft = from crafts.
local function account(key)
    local st = S.acct[key]
    if not st then st = { all = 0, work = 0, pts = 0, craft = 0 }; S.acct[key] = st end
    return st
end

-- One member of a family at a working workplace, looked at now. dt: the game days since this family was last
-- looked at (capped). Found on a work task, he or she earns for that time: looking only now and then, this
-- comes to the share of the time really spent working, at any game speed. grace: for how many days after
-- being seen at work a calendar day in the trade still counts (1, or more when the game runs so fast that
-- looks are days apart). And if the person's own rank gives pace, he or she walks faster while at it.
local function personTick(u, w, today, dt, grace)
    if not u:IsValid() then return end
    local uid = u.UniqueID
    local who = S.uidP[uid]                                      -- (emptied by the tick when the calendar jumps: a load)
    local p = who and who.p or nil
    local tasks = u.Tasks
    local working = #tasks > 0 and WALK_TASKS[tonumber(tasks[1].Type) or -1] == true
    if p then
        local st = account(w.key)
        st.all = st.all + dt
        local seenBefore = (p.wk == w.key) and tonumber(p.wd) or nil     -- the day last seen working here
        if working then
            if dt > 0 and CONFIG.ENABLE_WORKED_DAYS then
                local pts = CONFIG.POINTS_PER_WORKING_DAY * dt
                personAdd(p, who.f, w.trade, pts)
                st.work, st.pts = st.work + dt, st.pts + pts
            end
            if p.wd ~= today or p.wk ~= w.key then
                if p.wk ~= w.key then p.dd = nil end                 -- another workplace: its days are counted afresh
                p.wd, p.wk = today, w.key
                S.dirty = true
            end
        end
        -- time in the trade is calendar time: a day counts when the person was seen working here that day
        -- or within `grace` days before it
        local dd = tonumber(p.dd)                                -- the last day counted
        local n = 0
        if working then
            if not dd or dd < today then
                n = 1
                if dd and seenBefore then n = n + math.max(0, math.min(today - 1, seenBefore + grace) - dd) end
            end
        elseif seenBefore and dd then
            n = math.max(0, math.min(today, seenBefore + grace) - dd)
        end
        if n > 0 then
            if n > grace + 1 then n = grace + 1 end
            if type(p.dy) ~= "table" then p.dy = {} end
            p.dy[w.trade] = (tonumber(p.dy[w.trade]) or 0) + n
            p.dd = working and today or math.min(today, seenBefore + grace)
            S.dirty = true
        end
    end
    if w.pace or S.walk[uid] then
        local bonus
        if w.walk and p and working and CONFIG.ENABLE_WALK_BONUS then
            local b = walkFor(rankOf(personPts(p, w.trade)))
            if b > 0 then bonus = b end
        end
        applyWalk(u, bonus, true)
    end
end

-- Everybody who lives on a plot with a yard trade earns each calendar day for it (the household's trade is
-- theirs by living with it; there is no work task to see them at).
local function yardDay(D, today)
    if not CONFIG.ENABLE_WORKED_DAYS then return end
    for _, y in ipairs(S.yards) do
        local rec = famRec(D, y.rkey, y.id, false)
        if rec and type(rec.p) == "table" then
            for _, p in pairs(rec.p) do
                if type(p) == "table" and not p.gone and p.yd ~= today then
                    local last = tonumber(p.yd)
                    if last and today > last then
                        local n = math.min(today - last, CONFIG.MAX_ACCRUAL_DAYS)
                        personAdd(p, rec, y.trade, CONFIG.POINTS_PER_YARD_DAY * n)
                        if type(p.dy) ~= "table" then p.dy = {} end
                        p.dy[y.trade] = (tonumber(p.dy[y.trade]) or 0) + n
                        S.yardDaysPaid = (S.yardDaysPaid or 0) + n
                    end
                    p.yd = today                                 -- (first sight, or a load back in time: nothing is paid)
                    S.dirty = true
                end
            end
        end
    end
end

local function familyTick(wf, w, today, dt, grace)
    local members = wf[w.id + 1].familyMembers
    for j = 1, #members do personTick(members[j], w, today, dt, grace) end
end

-- gt: the game's own clock now (its seconds), or nil when it could not be read (then nobody earns)
local function peoplePass(today, gt)
    local now, mem = S.tickNo, S.walk
    S.lowSpeed = nil
    local regions = {}
    local every = math.max(1, tonumber(CONFIG.LOOK_EVERY_TICKS) or 1)
    local daySec = tonumber(S.daySeconds) or 40
    local grace = math.max(1, math.ceil(2 * every * (tonumber(S.tickDays) or 0)))
    for i, w in ipairs(S.work) do
        -- families with pace every third tick (their speed is put back within nine seconds of leaving a work
        -- task); the others in turn
        if (now + i) % every == 0 or (w.pace and (now + i) % 3 == 0) then
            local dt, prev = 0, S.famGT[w.fkey]
            if gt and prev and gt > prev then dt = math.min((gt - prev) / daySec, CONFIG.MAX_ACCRUAL_DAYS) end
            if gt then S.famGT[w.fkey] = gt end
            local r = regions[w.rpath]
            if r == nil then                                         -- the region's family list, read once per pass
                local obj = find(w.rpath)
                r = false
                if obj then
                    local wf = obj.workerFamilies
                    r = { wf = wf, n = #wf }
                end
                regions[w.rpath] = r
            end
            if r and w.id < r.n then
                local ok, err = pcall(familyTick, r.wf, w, today, dt, grace)     -- (one protected call a family, no closure)
                if not ok then S.peopleError = tostring(err) end
            end
        end
    end
    -- anybody we changed who has not been looked at for a while (his family moved on, the place was paused):
    -- put him back (families with pace are looked at every third tick)
    local stale = false
    for _, m in pairs(mem) do
        if now - m.t > 4 then stale = true; break end
    end
    if stale then
        for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
            pcall(function()
                if not u:IsValid() then return end
                local m = mem[u.UniqueID]
                if m and now - m.t > 4 then applyWalk(u, nil) end
            end)
        end
        for uid, m in pairs(mem) do                              -- and whoever is left is gone (dead, another save)
            if now - m.t > 4 then mem[uid] = nil end
        end
        S.walkRestores = (S.walkRestores or 0) + 1
    end
    if S.lowSpeed then S.refSpeed = S.lowSpeed end
end

local function tick()
    S.tickNo = S.tickNo + 1

    -- the look at the town, a part of it per tick
    local tScan = os.clock()
    if S.scanAcc then
        local ok, done = pcall(scanSlice)
        if not ok then
            S.scanError = tostring(done)
            S.scanAcc = nil
        elseif done and S.scanAcc then
            local okf, errf = pcall(scanFinish)
            if not okf then S.scanError = "finish: " .. tostring(errf); S.scanAcc = nil end
            S.scanMs, S.scanWorstMs = S.scanSum or 0, S.scanMax or 0     -- the whole look, and its dearest part
            S.scanParts = S.tickNo - (S.lastScan or S.tickNo) + 1
        end
    elseif S.scanDue or not S.lastScan or S.tickNo - S.lastScan >= CONFIG.SCAN_EVERY_TICKS then
        S.scanSum, S.scanMax = 0, 0
        scanBegin()
    end
    local part = (os.clock() - tScan) * 1000
    S.scanPartMs, S.walkMs = part, 0
    S.scanSum = (S.scanSum or 0) + part
    if part > (S.scanMax or 0) then S.scanMax = part end
    if not S.world then return end

    local D = levelData()
    S.figLive = figuresLive(D)
    -- Workshops where somebody's rank cuts strokes are watched every tick (a craft must be caught at its
    -- start); the others only to see who makes what, and for that every third tick, in turn, will do.
    local tCraft = os.clock()
    local nowTick = S.tickNo
    local goneAt
    for i, c in ipairs(S.craft) do
        if c.cut or (nowTick + i) % 3 == 0 then
            local b = find(c.path)
            if b then
                local okc, errc = pcall(shortenCrafts, b, c, D)
                if not okc then S.craftError = tostring(errc) end
            else
                goneAt = i                                           -- demolished: looking a lost path up costs 20 ms,
                S.scanDue = true                                     -- so it is struck off now, not asked for again
            end
        end
    end
    if goneAt then table.remove(S.craft, goneAt) end
    S.craftMs = (os.clock() - tCraft) * 1000
    if nowTick % 40 == 0 then
        local _, ratio, compared = ownComparison(D)
        S.ownRatio, S.ownCompared = ratio, compared
        S.gameReadsFigure = ratio ~= nil and compared >= 2 and ratio < CONFIG.DOUBLE_COUNT_RATIO
    end
    -- has anybody been given another workplace? Then the next look at the town is due now.
    if nowTick % 4 == 0 and not S.scanAcc and not S.scanDue then
        local okr, h = pcall(rosterHash)
        if okr and h ~= S.rosterSeen then S.scanDue = true; S.rosterChanges = (S.rosterChanges or 0) + 1 end
    end

    -- the calendar, the people at work, the yards
    local tc = find(S.tcPath)
    if not tc then
        tc = FindFirstOf("TemporalComponent")
        S.tcPath = valid(tc) and pathOf(tc) or nil
        S.levelNow = nil                                             -- (another map: its name is asked for again)
        if not valid(tc) then tc = nil end
    end
    local today = tc and tonumber(tc.daysTotal) or S.today
    -- the game's own clock (its seconds; it stands still while the game is paused and runs with the game speed)
    local eng = find(S.engPath)
    if not eng then
        eng = FindFirstOf("MyRTSMultiEngineCPP_BP_C")
        S.engPath = valid(eng) and pathOf(eng) or nil
        if not valid(eng) then eng = nil end
    end
    local gt
    if eng then
        local okg, v = pcall(function() return eng:getGameTimeAdjusted() end)
        if okg and type(v) == "number" and v == v then gt = v end
    end
    if type(today) == "number" then
        if S.today ~= today then
            if S.today and today == S.today + 1 and gt then
                -- a day has turned: how many of the game's seconds a day lasts, measured over all the days
                -- seen in a row (about 40)
                if S.dsGt0 and gt > S.dsGt0 then
                    S.dsDays = (S.dsDays or 0) + 1
                    local est = (gt - S.dsGt0) / S.dsDays
                    if S.dsDays >= 3 and est > 15 and est < 300 then S.daySeconds = est end
                else
                    S.dsGt0, S.dsDays = gt, 0
                end
            else
                S.dsGt0, S.dsDays = nil, 0
            end
            if S.today and (today < S.today or today > S.today + 5) then
                -- the calendar jumped: a save was loaded. Unit numbers now mean other people until the next
                -- look at the families, which is asked for at once; and no time is owed to anybody.
                S.uidP, S.craftsBy, S.famGT = {}, {}, {}
                S.gtPrev = nil
                S.scanDue = true
            end
        end
        S.today = today
        if gt and S.gtPrev and gt >= S.gtPrev then
            S.tickDays = math.min((gt - S.gtPrev) / (tonumber(S.daySeconds) or 40), CONFIG.MAX_ACCRUAL_DAYS)
        end
        if gt and S.gtPrev and gt < S.gtPrev then S.famGT = {} end   -- the clock went back: a load
        S.gtPrev = gt
        if #S.work > 0 or next(S.walk) ~= nil then
            local t0 = os.clock()
            peoplePass(today, gt)
            S.walkMs = (os.clock() - t0) * 1000
        end
        if S.yardDay ~= today and #S.yards > 0 then
            S.yardDay = today
            local oky, erry = pcall(yardDay, D, today)
            if not oky then S.scanError = "yards: " .. tostring(erry) end
        end
    end

    if S.tickNo % CONFIG.FORGET_AFTER_TICKS == 0 then
        for uid, st in pairs(S.units) do
            if S.tickNo - (st.t or 0) > CONFIG.FORGET_AFTER_TICKS then S.units[uid] = nil end
        end
    end
    -- the data file: a piece of its writing, on a tick that has time for it (it never waits more than three)
    if (os.clock() - tScan) * 1000 < 5 or (S.flushWaited or 0) >= 3 then
        flush(false)
        S.flushWaited = 0
    else
        S.flushWaited = (S.flushWaited or 0) + 1
    end
end

-- ---- 4. the building's panel -------------------------------------------------------------------
-- Checked in the live game: the panel of a selected building is an Inventory_C widget. Its header has the
-- building's name and, under it, the region's name (regionName). Workplaces also get a yield row
-- (ProductivityTrackerWidget_C) whose Labor Speed and Efficiency figures each have a pop-up listing what
-- they are "Affected by" (ActiveProductionModifiersTooltip_C, ActiveYieldModifiersTooltip_C).
--
--   header   "An Der Dornlei  |  Journeyman 245 of 300"   (" (average of 2)" when it is an average), after
--            PANEL_MARK; everything from the mark on is ours and is rewritten each time, never added twice.
--   figures  changed by the hooks of part 3a, nothing is written on the yield row.
--   pop-ups  one row per benefit, made from the game's own row widget and marked with Type ROW_MARK. The game
--            empties and refills the list when it shows the pop-up; our hook adds the rows again right after.
--            On the tick a visible pop-up is only touched if its rows are not what they should be.
local PANEL_MARK = "  |  "
local ROW_MARK = "DomesdayRank"
local INVENTORY_CLASS = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/Inventory.Inventory_C"
local TIP_DIR = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/Production/"
local ENTRY_CLASS = TIP_DIR .. "YieldModifierEntryWidget.YieldModifierEntryWidget_C"
local ICON_DIR = "/Game/ManorLords/UI/Icons/Flat/"
local BUILDING_CLASS = "/Script/ManorLords.SMBuildingMaster"
local PANEL_HOOKS = {
    { key = "inv:InitFromBuilding",        path = INVENTORY_CLASS .. ":InitFromBuilding",      kind = "inventory" },
    { key = "inv:UpdateInventory",         path = INVENTORY_CLASS .. ":UpdateInventory",       kind = "inventory" },
    { key = "tip:UpdateProductionModifiers", path = TIP_DIR .. "ActiveProductionModifiersTooltip.ActiveProductionModifiersTooltip_C:UpdateProductionModifiers", kind = "prod" },
    { key = "tip:UpdateYieldModifiers",    path = TIP_DIR .. "ActiveYieldModifiersTooltip.ActiveYieldModifiersTooltip_C:UpdateYieldModifiers", kind = "yield" },
    { key = "fig:labor", path = BUILDING_CLASS .. ":GetTotalProductivityValueInPercents", figure = "labor" },
    { key = "fig:yield", path = BUILDING_CLASS .. ":GetSummedYieldModifierValue",         figure = "yield" },
    -- the People tab: the list being rebuilt (rare), and the family row's own Update (possibly every frame: "hot").
    -- (The person row's Update, W_UnitEntry_C:Update, was hooked too by an older version and did nothing: it is
    -- no longer registered. In a game still running from before, that hook finds no hot.unit and returns.)
    { key = "ppl:RebuildPeopleList", path = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/W_InventoryTab_People.W_InventoryTab_People_C:RebuildPeopleList", kind = "people" },
    { key = "ppl:FamilyUpdate",      path = "/Game/UI/Inventory/Lists/FamilyEntry.FamilyEntry_C:Update", hot = "family" },
}
S.panel = S.panel or {}
local PS = S.panel
PS.hooked = PS.hooked or {}          -- hook key -> true (registered once per run of the game)
PS.calls = PS.calls or {}            -- hook key -> how often the game called it
PS.writes = PS.writes or 0           -- how many times we changed a text on a panel
PS.rowsAdded = PS.rowsAdded or 0     -- rows put into a pop-up
PS.noneVis = PS.noneVis or {}        -- pop-up kind -> how the game showed its "No modifiers" line before we hid it

-- "Journeyman 245 of 300 (average of 3)": the rank of the people working here and their average points (what it
-- gives is in the game's own figures and pop-ups); without the "of 300" when it does not fit beside a region name
-- of `used` characters, and without the "(average of 3)" as well when even that does not fit
local function rankLine(info, used)
    local rank = info.rank
    local goal = (rank + 1) * CONFIG.RANK_SIZE
    if rank >= 4 or goal > CONFIG.EXPERTISE_CAP then goal = CONFIG.EXPERTISE_CAP end
    local shown = math.floor(info.e)
    if shown > CONFIG.EXPERTISE_CAP then shown = CONFIG.EXPERTISE_CAP end
    local a = { rank = trText(RANK_TITLES[rank]), points = shown, goal = goal, n = info.nPeople }
    local several = info.nPeople > 1
    local room = CONFIG.PANEL_MAX_CHARS - used - #PANEL_MARK
    local line = several and trText("{rank} {points} of {goal} (average of {n})", a) or trText("{rank} {points} of {goal}", a)
    if #line > room then line = several and trText("{rank} {points} (average of {n})", a) or trText("{rank} {points}", a) end
    if #line > room then line = trText("{rank} {points}", a) end       -- a long region name: rank and points alone
    return line
end

-- "Journeyman (average of 4)", or the rank alone for one person: who a row of ours is about
local function whoWords(info)
    local rank = trText(RANK_TITLES[info.rank])
    if info.nPeople > 1 then return trText("{rank} (average of {n})", { rank = rank, n = info.nPeople }) end
    return rank
end

-- What the people of a building would give it at rank n: the number for a row and, where the game's own words
-- ("Crafting Speed") do not fit, our words and icon. 0 when this building's kind of bonus is switched off.
-- (For a craft it is the settings' figure; the last ranks may give a little less where the stroke limit holds them.)
local function bonusAt(info, n)
    if info.lever == "strokes" then return laborFor(n), nil, "mallet2d" end
    if info.lever == "walk" then return pct(walkFor(n)), trText("Walking pace"), "walk" end
    if info.lever == "yard" then return pct(shareFrom(CONFIG.YARD_BY_RANK, n)), trText("Yard produce"), "ui_icon_yield" end
    return 0, nil, "mallet2d"
end

-- Put `line` after the game's own text in a text block (nil: leave only the game's text). `line` may be a
-- function of the length of the game's own text.
local function setLine(tb, line)
    if not valid(tb) then return nil end
    local ok, cur = pcall(function() return tb:GetText():ToString() end)
    if not ok or type(cur) ~= "string" then return nil end
    local at = cur:find(PANEL_MARK, 1, true)
    local base = at and cur:sub(1, at - 1) or cur
    if type(line) == "function" then line = line(#base) end
    local want = line and (base .. PANEL_MARK .. line) or base
    if want ~= cur then
        tb:SetText(FText(want))
        PS.writes = PS.writes + 1
    end
    return want
end

-- the region line in the panel's header
local function applyInventory(w)
    if not valid(w) then return end
    local b = w.building
    local info = CONFIG.PANEL_ENABLED and workplaceInfo(b) or nil
    if info and info.key then noteFigure(b, info, S.fig) end      -- the figures of the open building are always fresh
    -- shown wherever somebody works a trade: no people, no rank
    if not info or not info.key or info.nPeople == 0 then setLine(w.regionName, nil); return end
    local text = setLine(w.regionName, function(used) return rankLine(info, used) end)
    if text then PS.lastHeader, PS.lastBuilding, PS.lastExpertise = text, b:GetFullName():match("[^.]+$"), info.e end
end

-- the rows a building should have in a pop-up: { name, value (whole per cent), icon }
local function rowsFor(info, kind)
    local rows = {}
    if not info or not info.key or info.nPeople == 0 or not CONFIG.ENABLE_ROWS or not CONFIG.PANEL_ENABLED then return rows end
    -- A row reads "Rank  <name>" and under it "<effect>: +<value>%". Without an effect of ours the game's own
    -- words for the row stay ("Crafting Speed"), which is what fewer strokes are.
    local who = whoWords(info)
    if kind == "prod" then
        if info.lever == "strokes" and info.labor > 0 then
            rows[#rows + 1] = { name = who, value = info.labor, icon = "mallet2d" }
        elseif info.lever == "walk" and pct(info.walk) > 0 then
            rows[#rows + 1] = { name = who, effect = trText("Walking pace"), value = pct(info.walk), icon = "walk" }
        end
    else
        if pct(info.yard) > 0 then rows[#rows + 1] = { name = who, effect = trText("Yard produce"), value = pct(info.yard), icon = "ui_icon_yield" } end
        if pct(info.extra) > 0 then rows[#rows + 1] = { name = who, effect = trText("Chance of an extra item"), value = pct(info.extra), icon = "ui_icon_efficiency" } end
        -- what is given back is ONE unit of an input (one kind at a time, in turn) for this share of the items made
        -- (8%: about one unit in twelve items), not a share of all the inputs used: the row says so in plain words
        -- (rewards audit X8, 2026-12-06; it said "Inputs given back", then "Share of an input back per item")
        if pct(info.thrift) > 0 then rows[#rows + 1] = { name = who, effect = trText("Chance of a material saved"), value = pct(info.thrift), icon = "cog" } end
    end
    return rows
end

local function innerText(box)
    if not valid(box) then return nil end
    local tb = box.TextBlock_16
    if not valid(tb) then return nil end
    return tb
end

local function isEntry(c)
    local ok, yes = pcall(function() return c:GetClass():GetFullName():find("YieldModifierEntryWidget_C", 1, true) ~= nil end)
    return ok and yes == true
end

-- what one of our rows says now: its name, its effect words and the number in its value
local function rowText(c)
    local name, effect, value = "?", "?", "?"
    local tb = innerText(c.modifierName)
    if tb then name = tb:GetText():ToString() end
    tb = innerText(c.ModifierEffect)
    if tb then effect = tb:GetText():ToString() end
    local mv = c.ModifierValue
    if valid(mv) then value = tostring(mv:GetText():ToString():match("%d+")) end
    return name, effect, value
end

-- are the rows of ours that a pop-up holds (list of { name, effect, value }) the rows it should hold?
-- (compared without regard to case: the engine may show a name in the case it first met it)
local function sameRows(have, rows)
    if #have ~= #rows then return false end
    for i, r in ipairs(rows) do
        local h = have[i]
        if h[1]:lower() ~= r.name:lower() or h[3] ~= tostring(r.value) then return false end
        if r.effect and h[2]:lower() ~= r.effect:lower() then return false end
    end
    return true
end

local function makeRow(row)
    local cls = StaticFindObject(ENTRY_CLASS)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local pc = FindFirstOf("PlayerController")
    if not (valid(cls) and valid(lib) and valid(pc)) then return nil end
    local e = lib:Create(pc, cls, pc)
    if not valid(e) then return nil end
    local icon = row.icon and StaticFindObject(ICON_DIR .. row.icon .. "." .. row.icon) or nil
    if not valid(icon) then icon = nil end
    -- the game's own way of filling a row ("+14%" in its green style), then our words in place of its
    e:InitEntry(FName("Maintenance"), icon, FName("Double"), FName("CraftingSpeed"), tostring(row.value), true)
    local mn = e.modifierName
    if valid(mn) then mn:changeText(FName(row.name)) end        -- a key with no translation shows as itself
    if row.effect then
        local me = e.ModifierEffect
        if valid(me) then me:changeText(FName(row.effect)) end
    end
    local mt = e.ModifierType
    if valid(mt) then mt:SetText(FText(row.type or trText("Rank"))) end
    if row.value == 0 then
        -- nothing to give yet: the game would print "0%" in its warning colour; on this row of ours the
        -- number and the colon before it are not shown, the effect words say it ("No bonus yet")
        local mv, colon = e.ModifierValue, e.Colon
        if valid(mv) then mv:SetVisibility(1) end
        if valid(colon) then colon:SetVisibility(1) end
    end
    e.Type = FName(ROW_MARK)
    return e
end

-- ---- the People tab ------------------------------------------------------------------------------
-- A panel's People tab (W_InventoryTab_People_C) lists families (FamilyEntry_C, its job in JobText) and under
-- each its members (W_HumanEntry_C, a W_UnitEntry_C; what the person is doing in TaskText). Checked live on
-- rows of a closed panel: both texts are written afresh by the row's own Update each time it runs.
-- Seen live, a person's row is: Overlay > VerticalBox > [ NameOverlay > HorizontalBox > ( Overlay with the
-- editable name, the status icon ) ; TaskOverlay > TaskText ].
--   family   the game's job line gets the family's rank in front: "Apprentice Blacksmith". The rank is the
--            average of the family's living members in the trade of the family's job (the workplace it is
--            assigned to). Written by a post hook on the row's Update from the game's own fresh text; a rank
--            word already in front is taken off first, so it can never be there twice. A family without a
--            job keeps the game's text.
--   person   nothing of ours on the action text. Beside the NAME, his or her own rank in that trade and how
--            long he or she has worked in it ("Journeyman · 1 yr 4 mo"; the time is "first month", "3 mo",
--            "1 yr 4 mo", "12 yr"): one small text block of our own (the same class
--            as the row's TaskText, its font, dimmed) added to the HorizontalBox that holds the name. The
--            name itself is never touched (the player can edit it, and it is saved). Ours is the only
--            MLTextBlock in that box: that is how it is found again, so it is never added twice, and it is
--            taken out when there is nothing to say. Put there when the game rebuilds the list and on the tick.
--   summary  one row of the game's own kind at the foot of the tab's section: "Workers  Journeyman (average
--            of 4) / Crafting Speed: +6%", the same rank and number of people as the header line and the pop-up
--            rows (all three come from workplaceInfo); and under it "Next rank  Expert at 300 (55 to go) /
--            Crafting Speed: +10%" (nextRankRow).

-- The rank words with their space, as they may stand in front of a job line: English here; the look at the town
-- (scanFinish) puts the list in the player's language, with the English after it, into S.rankPrefix.
local RANK_PREFIX = {}
for r = 0, 4 do RANK_PREFIX[#RANK_PREFIX + 1] = RANK_TITLES[r] .. " " end

-- hot: after FamilyEntry_C:Update (possibly every frame for every family row: look up, compare, return)
local function hotFamilyRow(self)
    local w = self:get()
    if not w:IsValid() then return end
    local tb = w.JobText
    if not tb:IsValid() then return end
    local title = S.famTitle[w.workerFamilyID]
    local cur = tb:GetText():ToString()
    local base = cur
    -- a rank word already in front is taken off (compared as plain text from the first character on, so a word in
    -- any script is found; the old pattern knew Latin letters only)
    local pre = S.rankPrefix or RANK_PREFIX
    for i = 1, #pre do
        local p = pre[i]
        if base:find(p, 1, true) == 1 then base = base:sub(#p + 1); break end
    end
    local want = title and (title .. " " .. base) or base
    if want ~= cur then tb:SetText(FText(want)) end
end

local function isClass(c, name)
    local ok, yes = pcall(function() return c:GetClass():GetFullName():find(name, 1, true) ~= nil end)
    return ok and yes == true
end

-- The label with a person's rank and time. words nil: take ours out. Returns "made", "set", "same", "removed" or nil.
-- (2026-12-13 19:20: it stood in the HorizontalBox that holds the NAME, and there it took the name's room: the
-- screen showed "A Apprentice · 1 yr 2 mo" with the name cut to its first letter, in pale letters on the pale
-- ribbon. Now it is a line of its own UNDER the task line: a third child of the row's VerticalBox (NameOverlay,
-- TaskOverlay, ours), pale on the row's dark ground, and the name keeps its whole ribbon. Ours is the only
-- MLTextBlock that is a direct child of that box (the task text sits inside its Border).)
local function setTimeLabel(row, words)
    local task = row.TaskText
    if not valid(task) then return nil end
    local border = task:GetParent()
    local vb = valid(border) and border:GetParent() or nil
    if not valid(vb) or not isClass(vb, "VerticalBox") then return nil end
    -- a label of the old kind, beside the name: taken out wherever it is still found
    local en = row.EditableName
    local ov = valid(en) and en:GetParent() or nil
    local hb = valid(ov) and ov:GetParent() or nil
    if valid(hb) and isClass(hb, "HorizontalBox") then
        for i = (tonumber(hb:GetChildrenCount()) or 0) - 1, 0, -1 do
            local c = hb:GetChildAt(i)
            if valid(c) and isClass(c, "MLTextBlock") then hb:RemoveChild(c) end
        end
    end
    local lab
    for i = 0, (tonumber(vb:GetChildrenCount()) or 0) - 1 do
        local c = vb:GetChildAt(i)
        if valid(c) and isClass(c, "MLTextBlock") then lab = c end
    end
    if not words then
        if lab then vb:RemoveChild(lab); return "removed" end
        return "same"
    end
    local did = "same"
    if not lab then
        local wt = row.WidgetTree
        if not valid(wt) then return nil end
        lab = StaticConstructObject(task:GetClass(), wt)
        if not valid(lab) then return nil end
        lab:SetFont(task.Font)
        lab:SetRenderOpacity(1.0)
        local slot = vb:AddChildToVerticalBox(lab)
        if valid(slot) then
            slot:SetPadding({ Left = 8.0, Top = 0.0, Right = 0.0, Bottom = 2.0 })
            slot:SetHorizontalAlignment(1)
        end
        did = "made"
    end
    if lab:GetText():ToString() ~= words then
        lab:SetText(FText(words))
        if did == "same" then did = "set" end
    end
    return did
end

-- the one summary row for a building: { type, name, effect, value, icon }, or nil when nobody works a trade there
local function summaryRow(info)
    if not info or not info.key or info.nPeople == 0 then return nil end
    local row = { type = trText("Workers"), name = whoWords(info), value = 0, icon = "mallet2d" }
    if info.lever == "strokes" then row.value = info.labor
    elseif info.lever == "walk" then row.effect, row.value, row.icon = trText("Walking pace"), pct(info.walk), "walk"
    elseif info.lever == "yard" then row.type, row.effect, row.value, row.icon = trText("Household"), trText("Yard produce"), pct(info.yard), "ui_icon_yield" end
    if row.value == 0 then
        -- nothing yet: say why. The bonus of this kind of building is switched off in the settings; or the first
        -- rank that gives one is still ahead (which one, by the settings); or no rank gives any.
        row.effect = trText("No bonus yet")
        if not info.lever then
            row.effect = trText("Bonus switched off")
        elseif bonusAt(info, info.rank) <= 0 then
            for n = info.rank + 1, 4 do
                if bonusAt(info, n) > 0 then row.effect = trText("First bonus at {rank}", { rank = trText(RANK_TITLES[n]) }); break end
            end
        end
    end
    return row
end

-- The row under the summary: the next rank, how far the people here are from it, and what it will give.
-- "Next rank  Expert at 300 (55 to go)" and under it "Crafting Speed: +10%". nil at the last rank, where the next
-- rank lies beyond the most points anybody can have, and where it would give nothing.
local function nextRankRow(info)
    if not info or not info.key or info.nPeople == 0 or not info.lever or info.rank >= 4 then return nil end
    local n = info.rank + 1
    local at = n * CONFIG.RANK_SIZE
    if at > CONFIG.EXPERTISE_CAP then return nil end
    local value, effect, icon = bonusAt(info, n)
    if value <= 0 then return nil end
    return { type = trText("Next rank"), effect = effect, value = value, icon = icon,
        name = trText("{rank} at {points} ({n} to go)", { rank = trText(RANK_TITLES[n]), points = math.floor(at), n = math.max(1, math.ceil(at - info.e)) }) }
end

-- What the stewardship module says about this building (a hunting camp, a fishing hut), as a row of the same
-- kind as the summary: "Pond  105 of 390 fish" and under it the advice, no number. nil for other buildings,
-- or when that module is not there.
local LABEL_SEP = " \xC2\xB7 "                                    -- " · " between the time in the trade and an ox phrase
local function stewardRow(b)
    if type(Bridge.stewardshipLine) ~= "function" then return nil end
    local ok, text, parts = pcall(Bridge.stewardshipLine, b)
    if not ok or type(text) ~= "string" or text == "" then return nil end
    local D = Bridge.Domesday
    local stockWord = "Stock"
    if D and D.t then local okt, s = pcall(D.t, "Stock", nil, "workshop_expertise"); if okt and type(s) == "string" then stockWord = s end end
    if type(parts) ~= "table" then parts = { label = stockWord, stock = text, advice = "" } end
    local advice = tostring(parts.advice or "")
    if advice == "" then advice = "-" end
    return { type = tostring(parts.label or stockWord), name = tostring(parts.stock or ""), effect = advice, value = 0 }
end

-- Bring an open People tab in step: the words for its rows, and its summary row.
local function syncPeopleTab(tab)
    if not valid(tab) then return end
    local on = CONFIG.PANEL_ENABLED and CONFIG.ENABLE_PEOPLE_TAB
    local b = tab.building
    local info = on and workplaceInfo(b) or nil
    local list = tab.PeopleList_VB
    local families, persons, widest = 0, 0, 0
    -- how wide the list may be (the SizeBox around its scroll box), to compare the rows against
    local room = 0
    local sb = tab.PeopleListScrollBox
    local holder = valid(sb) and sb:GetParent() or nil
    for _ = 1, 3 do                                                  -- (the box that sets the width may be a level or two up)
        if not valid(holder) then break end
        room = tonumber(holder:GetDesiredSize().X) or 0
        if room > 0 then break end
        holder = holder:GetParent()
    end
    local bname = valid(b) and b:GetFullName() or "?"
    local farm = info ~= nil and info.trade == "j42"                -- a farmhouse (job 42): oxen are its business
    local oxDropped = PS.oxDropFor == bname                         -- (the ox phrases made this building's rows too wide)
    -- A farmhouse keeps the ox phrase, but not at any width: "1 yr 4 mo · Apprentice ox driver" ran over the names
    -- and the workplace icons there (2026-12-13). Too wide once: the ox phrase alone. Still too wide: the time alone.
    local farmTight = (farm and PS.farmTightFor == bname) and (tonumber(PS.farmTightLevel) or 0) or 0
    local oxShown = false
    if valid(list) then
        local n = tonumber(list:GetChildrenCount()) or 0
        for i = 0, n - 1 do
            local f = list:GetChildAt(i)
            if valid(f) and isClass(f, "FamilyEntry_C") then
                families = families + 1
                widest = math.max(widest, tonumber(f:GetDesiredSize().X) or 0)
                local fl = f.FamilyList
                if valid(fl) then
                    for j = 0, (tonumber(fl:GetChildrenCount()) or 0) - 1 do
                        local row = fl:GetChildAt(j)
                        local u = valid(row) and row.unit or nil
                        if valid(u) then
                            -- how long this person has worked in the family's trade (S.timeWords, from the scan)
                            local uid = u.UniqueID
                            local who = S.uidP[uid]
                            if who and who.a ~= u:GetAddress() then who = nil end
                            local words = on and who and S.timeWords[uid] or nil
                            -- an ox driver's standing, when the animal handling module is there to tell it:
                            -- after the time ("1 yr 4 mo · Apprentice ox driver"). Where both do not fit
                            -- the list, only a farmhouse's panel keeps it.
                            if on and (farm or not oxDropped) and type(Bridge.oxDriverLine) == "function" then
                                local oko, phrase = pcall(Bridge.oxDriverLine, u)
                                if oko and type(phrase) == "string" and phrase ~= "" then
                                    if farmTight == 1 then
                                        words = phrase
                                        oxShown = true
                                    elseif farmTight < 1 then
                                        words = words and (words .. LABEL_SEP .. phrase) or phrase
                                        oxShown = true
                                    end
                                end
                            end
                            local did = setTimeLabel(row, words)
                            if words and did then persons = persons + 1 end
                        end
                    end
                end
            end
        end
    end
    PS.tabFamilies, PS.tabPersons = families, persons
    -- the rows asked for more width than the list has while ox phrases were on them: leave those off here
    -- (the widths are those of the last layout, so this takes effect at the next look)
    if oxShown and not farm and room > 0 and widest > room then PS.oxDropFor = bname end
    if oxShown and farm and room > 0 and widest > room and farmTight < 2 then
        PS.farmTightFor, PS.farmTightLevel = bname, farmTight + 1
    end

    -- our rows at the foot of the tab's section: the summary, and what stewardship says about a camp or hut
    local box = tab.PeopleSection_VB
    if not valid(box) then return end
    local want = on and summaryRow(info) or nil
    if type(S.testRows) == "table" and S.testRows.people then want = S.testRows.people end
    local rows = want and { want } or {}
    -- under the summary: the next rank and what it will give (not on the test rows)
    local nextRank = (want and on and not (type(S.testRows) == "table" and S.testRows.people)) and nextRankRow(info) or nil
    if nextRank then rows[#rows + 1] = nextRank end
    local steward = on and stewardRow(b) or nil
    if steward then rows[#rows + 1] = steward end
    local ours, have = {}, {}
    for i = 0, (tonumber(box:GetChildrenCount()) or 0) - 1 do
        local c = box:GetChildAt(i)
        if valid(c) and isEntry(c) and c.Type:ToString() == ROW_MARK then
            ours[#ours + 1] = c
            have[#have + 1] = { rowText(c) }
        end
    end
    if not sameRows(have, rows) then
        for _, c in ipairs(ours) do box:RemoveChild(c) end
        for _, r in ipairs(rows) do
            local e = makeRow(r)
            if e then box:AddChild(e); PS.rowsAdded = PS.rowsAdded + 1 end
        end
        PS.lastSummary = want and (want.type .. ": " .. want.name .. " / " .. tostring(want.effect or "Crafting Speed") .. " +" .. want.value .. "%") or "none"
    end
end

-- The live widgets of a class, by a search through every object (0.2 ms a class, measured).
-- (Widgets are always found by the search, never by a remembered path: they come and go with the panel, and
-- looking up a path that no longer exists costs 20 ms, measured, against 0.2 ms for the search.)
local function widgetsOf(class)
    local out = {}
    for _, w in ipairs(FindAllOf(class) or {}) do
        if valid(w) and w:GetFullName():find("/Engine/Transient", 1, true) then out[#out + 1] = w end
    end
    return out
end

local function syncPeopleTabs()
    for _, tab in ipairs(widgetsOf("W_InventoryTab_People_C")) do
        local okv, vis = pcall(function() return tab:IsVisible() end)
        if okv and vis == true then
            local ok, e = pcall(syncPeopleTab, tab)
            if not ok then PS.lastError = "people tab: " .. tostring(e) end
        end
    end
end

-- Bring one pop-up in step with its building. Does nothing when our rows are already what they should be.
-- (S.testRows[kind]: a list of rows to use instead of the building's own, for testing only; never saved.)
local function syncTip(t, kind)
    if not valid(t) then return end
    local box = (kind == "prod") and t.ProductionModifiersEntries or t.YieldModifiersEntries
    if not valid(box) then return end
    local info = workplaceInfo(t.building)
    local rows = (type(S.testRows) == "table" and S.testRows[kind]) or rowsFor(info, kind)
    local ours, others, have = {}, 0, {}
    local n = tonumber(box:GetChildrenCount()) or 0
    for i = 0, n - 1 do
        local c = box:GetChildAt(i)
        if valid(c) then
            if isEntry(c) and c.Type:ToString() == ROW_MARK then
                ours[#ours + 1] = c
                have[#have + 1] = { rowText(c) }
            else
                others = others + 1
            end
        end
    end

    if not sameRows(have, rows) then
        for _, c in ipairs(ours) do box:RemoveChild(c) end
        local added, said = 0, {}
        for _, r in ipairs(rows) do
            local e = makeRow(r)
            if e then box:AddChild(e); added = added + 1; PS.rowsAdded = PS.rowsAdded + 1 end
            said[#said + 1] = r.name .. (r.effect and (" / " .. r.effect) or "") .. " +" .. r.value .. "%"
        end
        PS.lastRows = kind .. ": " .. (#said > 0 and table.concat(said, " | ") or "none") .. " (added " .. added .. ", removed " .. #ours .. ", game rows " .. others .. ")"
    end

    -- the game's "No modifiers" line: hidden while ours are the only rows, back as the game had it otherwise
    local ne = t.NoModifiersEntry
    if valid(ne) then
        local vis = tonumber(ne:GetVisibility())
        if #rows > 0 and others == 0 then
            if vis ~= 1 then
                PS.noneVis[kind] = vis
                ne:SetVisibility(1)
            end
            PS.hidNone = PS.hidNone or {}
            PS.hidNone[kind] = true
        elseif #rows == 0 and others == 0 and PS.hidNone and PS.hidNone[kind] then
            if vis == 1 then ne:SetVisibility(PS.noneVis[kind] or 4) end
            PS.hidNone[kind] = nil
        end
    end
end

local function syncTips(onlyVisible)
    for _, def in ipairs({ { "ActiveProductionModifiersTooltip_C", "prod" }, { "ActiveYieldModifiersTooltip_C", "yield" } }) do
        for _, t in ipairs(widgetsOf(def[1])) do
            local okv, vis = pcall(function() return t:IsVisible() end)
            if not onlyVisible or (okv and vis == true) then
                local ok, e = pcall(syncTip, t, def[2])
                if not ok then PS.lastError = tostring(e) end
            end
        end
    end
end

-- All panels the game has made (it keeps one or two and reuses them). Cheap: the classes have a handful of objects.
local function applyPanels(why)
    PS.applies = (PS.applies or 0) + 1
    PS.lastWhy = why
    local open, n = 0, 0
    for _, w in ipairs(widgetsOf("Inventory_C")) do
        n = n + 1
        local okv, vis = pcall(function() return w:IsVisible() end)
        if okv and vis == true then
            open = open + 1
            local ok, e = pcall(applyInventory, w)                   -- (a panel that is not shown is left as it is)
            if not ok then PS.lastError = tostring(e) end
        end
    end
    PS.panels, PS.open = n, open
    -- the pop-ups and the People tab only matter while a panel is open (and once after it closed, to tidy up)
    if open == 0 and PS.wasOpen == false and why == "tick" then return end
    PS.wasOpen = open > 0
    -- (the hooks put these right the moment the game touches them; the tick only checks, every other tick)
    if why == "tick" and open > 0 and S.tickNo % 2 == 1 then return end
    local ok, e = pcall(syncTips, why == "tick")
    if not ok then PS.lastError = tostring(e) end
    ok, e = pcall(syncPeopleTabs)
    if not ok then PS.lastError = tostring(e) end
end

-- Called by the game right after it has written its own texts or refilled a pop-up's list (a Lua hook on a
-- blueprint function runs after it). Only the one widget the game just updated is touched here.
local function onPanelHook(kind, w)
    if not valid(w) then return end
    if kind == "inventory" then
        applyInventory(w)
        if PS.open == 0 then PS.wasOpen = nil end                    -- (a panel has opened: the next tick looks at once)
    elseif kind == "people" then syncPeopleTab(w)
    elseif kind == "prod" or kind == "yield" then syncTip(w, kind) end
    -- (any other kind, from a hook an older copy of this file registered in this game run, is ignored)
end

-- Hooks are registered once per run of the game (PS.hooked) and only pass the call on to whatever code this
-- file last loaded (Bridge.mods.workshop_expertise), so re-reading the file never adds a second hook.
local function registerPanelHooks()
    for _, h in ipairs(PANEL_HOOKS) do
        if not PS.hooked[h.key] and (not h.figure or CONFIG.ENABLE_FIGURES) then
            local fn = StaticFindObject(h.path)
            if valid(fn) then                                  -- a widget's class is loaded once a building has been selected
                local key, kind, figure, hot = h.key, h.kind, h.figure, h.hot
                local ok, e = pcall(function()
                    if hot then
                        -- as little as possible per call: no closure is made, one protected call
                        local function body(self)
                            local m = Bridge.mods.workshop_expertise
                            local f = m and m.hot and m.hot[hot]
                            if not f then return end
                            local st = Bridge.G.workshop_expertise
                            local calls = st and st.panel and st.panel.calls
                            if calls then calls[key] = (calls[key] or 0) + 1 end
                            f(self)
                        end
                        RegisterHook(h.path, function(self)
                            if Bridge.featureOn and not Bridge.featureOn("workshop_expertise") then return end   -- switched off (a game update): hooks stay registered
                            pcall(body, self)
                        end)
                    elseif figure then
                        RegisterHook(h.path, function() end, function(self)
                            local answer
                            pcall(function()                   -- nothing in a hook may ever throw into the game
                                if Bridge.featureOn and not Bridge.featureOn("workshop_expertise") then return end   -- the game's own figure stands
                                local st = Bridge.G.workshop_expertise
                                if type(st) ~= "table" or st.inside then return end
                                local calls = st.panel and st.panel.calls
                                if type(calls) == "table" then calls[key] = (calls[key] or 0) + 1 end
                                local m = Bridge.mods.workshop_expertise
                                if m and m.onFigure then answer = m.onFigure(figure, self:get()) end
                            end)
                            return answer
                        end)
                    else
                        RegisterHook(h.path, function(self)
                            pcall(function()
                                if Bridge.featureOn and not Bridge.featureOn("workshop_expertise") then return end
                                local st = Bridge.G.workshop_expertise and Bridge.G.workshop_expertise.panel
                                if type(st) ~= "table" or type(st.calls) ~= "table" then return end
                                st.calls[key] = (st.calls[key] or 0) + 1
                                local m = Bridge.mods.workshop_expertise
                                if m and m.onPanelHook then
                                    local okh, err = pcall(function() m.onPanelHook(kind, self:get()) end)
                                    if not okh then st.lastError = tostring(err) end
                                end
                            end)
                        end)
                    end
                end)
                if ok then PS.hooked[key] = true else PS.hookError = key .. ": " .. tostring(e) end
            end
        end
    end
end

local function panelTick()
    local ok, e = pcall(registerPanelHooks)
    if not ok then PS.hookError = tostring(e) end
    -- with no panel open there is nothing to keep right (the hooks see one being opened): look every other tick
    if PS.open == 0 and PS.wasOpen == false and S.tickNo % 2 == 1 then return end
    ok, e = pcall(applyPanels, "tick")                         -- catches anything a hook missed, within 3 seconds
    if not ok then PS.lastError = tostring(e) end
end

-- ---- records that follow the save ----------------------------------------------------------------
-- The core keeps a copy of the data file with every save of the game and puts the right copy back when a
-- save is loaded (commands.lua, "records that follow the save"). It asks two things of this module.
--
-- recordsFlush: the game is writing a save (we are inside its hook), or the core is about to set the file
-- aside. Whatever of the ledger is still only in memory goes into the file now, whole. Plain Lua, no game
-- call, never throws. Nothing read yet, or nothing changed since the last write: nothing to do.
-- (Not in it, because only the game can tell them: the work time since each family was last looked at and
-- the crafts finished since a workshop was last looked at, a minute's worth at most. They are paid at the
-- next look if the game goes on, and never if this save is loaded: reload forgets where we stood.)
local function recordsFlush()
    local ok, err = pcall(function()
        if type(S.data) ~= "table" then return end                 -- nothing was read, so nothing is newer than the file
        if not (S.dirty or S.flushCo) then return end              -- (a write in pieces takes the dirty mark when it starts)
        flush(true)
    end)
    if not ok then S.flushError, S.dirty = tostring(err), true end
end

-- recordsReload: the core has just put another copy of the data file in place (a save was loaded), or taken
-- the file away (a town with no records yet). Everything read from the file or worked out from it is
-- forgotten, and nothing of the old state can reach the file any more; the next tick reads the file and
-- looks at the town as if the game had just been started. Plain Lua, no game call.
-- Kept on purpose: the hooks' marks (S.panel: registering one twice would run it twice), what we wrote on
-- crafts in progress (S.units: without it a craft we shortened
-- would be taken for a new one), and what was measured of the game itself (the length of a day, the
-- villagers' own pace, the counters of the status commands).
local function recordsReload()
    S.flushCo, S.dirty = nil, false                                -- a write in progress holds the old ledger: dropped
    S.data, S.levelNow = nil, nil                                  -- the file and the map's name are read again
    S.scanAcc, S.scanDue = nil, true                               -- a look in progress is dropped; a new one is due at once
    S.uidP, S.uidWho, S.craftsBy = {}, {}, {}                      -- who is who (these point into the old ledger)
    S.famGT, S.gtPrev, S.dsGt0, S.dsDays = {}, nil, nil, 0         -- the clock: no time is owed to anybody
    S.absDay, S.absLevel, S.today, S.yardDay = nil, nil, nil, nil  -- the calendar: nor days
    S.prod, S.gone = {}, nil                                       -- nor goods made before the next look; nothing counts as missing yet
    S.craft, S.work, S.yards = {}, {}, {}                          -- the lists of the last look
    S.fig, S.famTitle, S.timeWords = {}, {}, {}                    -- what the hooks show: nothing until the next look
    S.places, S.ranks = {}, nil
    S.figLive, S.gameReadsFigure, S.ownRatio, S.ownCompared = false, nil, nil, nil
    -- a pace given by an old rank: the next tick's pass over the people puts the game's own value back
    for _, m in pairs(S.walk) do
        if type(m) == "table" then m.t = -1e9 end
    end
end

Bridge.mods["workshop_expertise"] = {
    tick = function()
        local t0 = os.clock()
        local ok, e = pcall(tick)                              -- a fault in the work part must not stop the panel part
        S.inside = false
        -- The panel part (a safety net behind the hooks) waits a tick when the work part was dear (a slice of
        -- the look at the town), but never two ticks running.
        local tPanel = os.clock()
        if (tPanel - t0) * 1000 < 4 or S.panelWaited then
            panelTick()
            S.panelWaited = false
        else
            S.panelWaited = true
        end
        S.panelMs = (os.clock() - tPanel) * 1000
        S.tickMs = (os.clock() - t0) * 1000                    -- both parts together
        if S.tickMs > (S.worstTick or 0) then S.worstTick = S.tickMs end
        -- where the time goes, summed until somebody clears it (workshop_tick_cost)
        local pf = S.prof
        if type(pf) ~= "table" then pf = { n = 0, tick = 0, look = 0, craft = 0, people = 0, panel = 0, worst = 0 }; S.prof = pf end
        pf.n, pf.tick = pf.n + 1, pf.tick + S.tickMs
        pf.look, pf.craft = pf.look + (S.scanPartMs or 0), pf.craft + (S.craftMs or 0)
        pf.people, pf.panel = pf.people + (S.walkMs or 0), pf.panel + S.panelMs
        if S.tickMs > pf.worst then pf.worst = S.tickMs end
        if not ok then error(e, 0) end
    end,
    applyPanels = applyPanels, onPanelHook = onPanelHook, onFigure = onFigure, config = CONFIG,
    workplaceInfo = workplaceInfo, rankLine = rankLine, rowsFor = rowsFor,
    matchFamilies = matchFamilies, baseFigure = baseFigure, syncTip = syncTip, makeRow = makeRow, rowText = rowText,
    hot = { family = hotFamilyRow },         -- (nothing for the person row: see PANEL_HOOKS)
    syncPeopleTab = syncPeopleTab, summaryRow = summaryRow, censusFamily = censusFamily, personAdd = personAdd,
    peopleOf = peopleOf, timeWords = timeWords, setTimeLabel = setTimeLabel,
    peoplePass = peoplePass, rosterHash = rosterHash, stewardRow = stewardRow,     -- (for measuring and testing)
    -- for the core: the data file follows the save (not the one-time backup, not stewardship's own file)
    records = { files = { "workshop_expertise.lua" }, flush = recordsFlush, reload = recordsReload },
}

-- What the panel part is doing (also folded into workshop_expertise_status).
function Bridge.commands.workshop_panel_status()
    local hooks = {}
    for _, h in ipairs(PANEL_HOOKS) do hooks[h.key] = { hooked = PS.hooked[h.key] == true, calls = PS.calls[h.key] or 0 } end
    return {
        enabled = CONFIG.PANEL_ENABLED, figuresRaisedNow = S.figLive == true, rows = CONFIG.ENABLE_ROWS,
        panelsFound = PS.panels or 0, panelsOpen = PS.open or 0,
        textWrites = PS.writes, rowsAdded = PS.rowsAdded, applies = PS.applies or 0, lastReason = PS.lastWhy or "none",
        lastRegionLine = PS.lastHeader or "none", lastPopupRows = PS.lastRows or "none",
        peopleTab = { familiesOnOpenTab = PS.tabFamilies or 0, personsOnOpenTab = PS.tabPersons or 0, lastSummaryRow = PS.lastSummary or "none" },
        lastBuilding = PS.lastBuilding or "none", lastExpertise = PS.lastExpertise or 0,
        hooks = hooks, hookError = PS.hookError or "none", lastError = PS.lastError or "none",
    }
end

-- Where this module's tick time goes: averages per tick since the counters were last cleared
-- (Bridge.G.workshop_expertise.prof = nil clears them). The clock only counts whole milliseconds, so small
-- parts read low; the tick as a whole is measured in one piece.
function Bridge.commands.workshop_tick_cost()
    local pf = S.prof or { n = 0 }
    local n = math.max(1, pf.n or 0)
    local function avg(v) return string.format("%.2f", (v or 0) / n) end
    return { ticks = pf.n or 0, averageMs = avg(pf.tick), worstMs = pf.worst or 0,
             parts = { lookAtTheTown = avg(pf.look), crafts = avg(pf.craft), people = avg(pf.people), panel = avg(pf.panel) },
             lookAtTheTown = { wholeMs = S.scanMs or 0, dearestPartMs = S.scanWorstMs or 0, ticksItTook = S.scanParts or 0,
                               begunEveryTicks = CONFIG.SCAN_EVERY_TICKS, broughtForwardByReassignments = S.rosterChanges or 0 },
             fileWriteDearestPieceMs = S.flushMs or 0, peopleLookedAtEveryTicks = CONFIG.LOOK_EVERY_TICKS }
end

-- The game's own stroke counts per workplace and item, with the figure hook off and on (see recordOwn).
function Bridge.commands.workshop_own_strokes()
    if not S.world then return { worldLoaded = false } end
    local D = levelData()
    local pairsOut, ratio, compared = ownComparison(D)
    local nOff, nOn = 0, 0
    for _ in pairs(D.own.off) do nOff = nOff + 1 end
    for _ in pairs(D.own.on) do nOn = nOn + 1 end
    return {
        craftsWatchedBeforeRaising = tonumber(D.own.cal) or 0, craftsNeeded = CONFIG.CALIBRATION_CRAFTS,
        figuresRaisedNow = S.figLive == true, switchedOffByHand = S.figureOff == true,
        workplaceItemsNotRaised = nOff, workplaceItemsRaised = nOn, comparablePairs = compared,
        ownCountRaisedOverNotRaised = ratio and (math.floor(ratio * 1000 + 0.5) / 1000) or "not enough crafts yet",
        gameReadsOurFigure = S.gameReadsFigure == true,
        codeReading = "read from the game's code on 2026-12-13 (untested in play): the game's gameplay never calls the two getters this module hooks, so the raised figure is display only and the game cannot count the rank a second time; a ratio below the limit would have another cause",
        meaning = "1.0: the game's own stroke counts are the same whether or not its Labor Speed figure is raised, so the rank is counted once. "
            .. "Below " .. CONFIG.DOUBLE_COUNT_RATIO .. " (two workplace-items or more): the game uses the raised figure itself and this module stops cutting strokes.",
        pairs = pairsOut,
    }
end

-- Per family, the trades it knows.
function Bridge.commands.workshop_families_status()
    local out = {}
    if not S.world then return { worldLoaded = false } end
    local D = levelData()
    local byRank, people, gone = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }, 0, 0
    for rkey, R in pairs(D.fam) do
        for id, rec in pairs(R) do
            if type(rec) == "table" and type(rec.p) == "table" then
                local members = {}
                for key, p in pairs(rec.p) do
                    if type(p) == "table" then
                        if p.gone then gone = gone + 1
                        else
                            people = people + 1
                            local trades, best = {}, 0
                            for trade, v in pairs(p.t or {}) do
                                trades[#trades + 1] = trade .. " " .. math.floor(v)
                                if v > best then best = v end
                            end
                            byRank[rankOf(best)] = byRank[rankOf(best)] + 1
                            table.sort(trades)
                            members[#members + 1] = tostring(p.n or key) .. ": " .. (#trades > 0 and table.concat(trades, ", ") or "nothing yet")
                        end
                    end
                end
                table.sort(members)
                if #members > 0 then out[#out + 1] = { region = rkey, family = id, home = rec.home or "?", members = members } end
            end
        end
    end
    table.sort(out, function(a, b) return (tonumber(a.family) or 0) < (tonumber(b.family) or 0) end)
    local ranks = {}
    for r = 0, 4 do ranks[RANK_NAMES[r]] = byRank[r] end
    return { families = out, familiesLiving = S.familiesLiving or 0, peopleLiving = people, peopleGoneKept = gone,
             peopleByBestRank = ranks, familiesGoneKept = #D.famLost,
             recordsMovedBetweenIds = S.familyMoves or 0, personRecordsFollowedARenameOrMove = S.personMoves or 0,
             lastRenameOrMove = S.lastPersonMove or "none", resolveError = S.resolveError or "none",
             note = "trade: points (whole points shown, fractions kept). j<n> is a workplace's job, e<n>j<m> a plot's trade." }
end

function Bridge.commands.workshop_expertise_status()
    local tracked, walking = 0, 0
    for _ in pairs(S.units) do tracked = tracked + 1 end
    for _ in pairs(S.walk) do walking = walking + 1 end
    local places = {}
    local byRank, counted = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }, 0
    if S.world then
        for _, R in pairs(levelData().fam) do
            for _, rec in pairs(R) do
                for _, q in pairs(type(rec) == "table" and type(rec.p) == "table" and rec.p or {}) do
                    if type(q) == "table" and not q.gone then
                        local best = 0
                        for _, v in pairs(q.t or {}) do if v > best then best = v end end
                        byRank[rankOf(best)] = byRank[rankOf(best)] + 1
                        counted = counted + 1
                    end
                end
            end
        end
    end
    local rate = tonumber(CONFIG.XP_RATE) or 1
    local dayPts, craftPts = CONFIG.POINTS_PER_WORKING_DAY * rate, CONFIG.POINTS_PER_CRAFT * rate
    local function years(points, perDay) return perDay > 0 and (math.floor(points / perDay / 365 * 10 + 0.5) / 10) or 0 end
    local meta = S.data and S.data._meta or {}
    -- what was measured while we watched: per workplace, and for the three kinds of hand
    local nameOf = {}
    for _, p in ipairs(S.places or {}) do nameOf[p.key] = { name = p.name, lever = p.lever, plot = p.plot } end
    local measured, kinds = {}, { crafter = { all = 0, pts = 0, work = 0 }, gatherer = { all = 0, pts = 0, work = 0 }, storehouse = { all = 0, pts = 0, work = 0 } }
    local allDays, allPts, allWork = 0, 0, 0
    for key, st in pairs(S.acct or {}) do
        local who = nameOf[key]
        if who and st.all > 0 then
            local total = (st.pts + st.craft) * rate
            measured[#measured + 1] = who.name .. ": at work " .. pct(st.work / st.all) .. "% of the time, "
                .. string.format("%.3f", total / st.all) .. " points per person and calendar day ("
                .. string.format("%.3f", st.pts * rate / st.all) .. " from time, " .. string.format("%.3f", st.craft * rate / st.all) .. " from "
                .. string.format("%.1f", st.crafts or 0) .. " crafts) over " .. string.format("%.0f", st.all) .. " person-days"
            local job = tonumber(key:match("^(%d+)@"))
            local kind = (who.lever == "strokes") and "crafter" or ((job == 45 or job == 44) and "storehouse" or ((job == 1 or job == 18 or job == 23 or job == 15 or job == 3 or job == 66) and "gatherer" or nil))
            if kind then
                local k = kinds[kind]
                k.all, k.pts, k.work = k.all + st.all, k.pts + total, k.work + st.work
            end
            allDays, allPts, allWork = allDays + st.all, allPts + total, allWork + st.work
        end
    end
    table.sort(measured)
    local function kindLine(k)
        if k.all <= 0 then return "not measured yet" end
        local per = k.pts / k.all
        return string.format("%.3f", per) .. " points per person and calendar day (at work " .. pct(k.work / k.all) .. "% of the time, "
            .. string.format("%.0f", k.all) .. " person-days): apprentice after " .. years(CONFIG.RANK_SIZE, per) .. " years, master after " .. years(4 * CONFIG.RANK_SIZE, per)
    end
    for _, p in ipairs(S.places or {}) do
        local fams, gives = {}, {}
        for _, f in ipairs(p.people or {}) do
            fams[#fams + 1] = f.name .. " (family " .. f.fam .. "): " .. math.floor(f.points) .. " " .. RANK_NAMES[rankOf(f.points)]
        end
        if p.labor > 0 then gives[#gives + 1] = "+" .. p.labor .. " Labor Speed" end
        if pct(p.walk) > 0 then gives[#gives + 1] = "+" .. pct(p.walk) .. "% walking pace" end
        if pct(p.yard) > 0 then gives[#gives + 1] = "+" .. pct(p.yard) .. "% produce" end
        if pct(p.thrift) > 0 then gives[#gives + 1] = pct(p.thrift) .. " in 100 crafts give one input back" end
        if pct(p.extra) > 0 then gives[#gives + 1] = pct(p.extra) .. " in 100 give an extra item" end
        places[#places + 1] = { workplace = p.name, id = p.key, trade = p.trade, rank = RANK_NAMES[p.rank], average = math.floor(p.e),
            people = fams, averagedOver = p.seenWorking and "people seen working there lately" or "members of the assigned families",
            gives = gives, paused = p.asleep or nil,
            yearsInBusiness = p.days and (math.floor(p.days / 365 * 100 + 0.5) / 100) or nil,
            inputsSaved = p.saved, extraItems = p.extraItems, extraProduce = p.produce }
    end
    return {
        worldLoaded = S.world and true or false,
        ticks = S.tickNo,
        lastTickMs = S.tickMs or 0, worstTickMs = S.worstTick or 0, lastWalkPassMs = S.walkMs or 0,
        lookAtTheTown = { wholeMs = S.scanMs or 0, dearestPartMs = S.scanWorstMs or 0, parts = S.scanParts or 0,
                          budgetPerTickMs = CONFIG.SCAN_BUDGET_MS, begunEveryTicks = CONFIG.SCAN_EVERY_TICKS },
        writingTheFileMs = S.flushMs or 0,
        scale = {
            xpRate = tostring(rate), pointsPerFullDayOfWorkingTime = tostring(dayPts), pointsPerCraft = tostring(craftPts),
            pointsPerYardDay = tostring(CONFIG.POINTS_PER_YARD_DAY * rate),
            craftFactors = "ordinary " .. CONFIG.CRAFT_FACTOR_PLAIN .. ", two or more inputs " .. CONFIG.CRAFT_FACTOR_MULTI_INPUT .. ", arms and armour " .. CONFIG.CRAFT_FACTOR_ARMS,
            pointsPerRank = CONFIG.RANK_SIZE, cap = CONFIG.EXPERTISE_CAP, shown = "whole points, rounded down; fractions are kept",
            rule = "work time accrues by the game's own clock whenever a person is found on a work task, so that part of the pace does not depend on game speed; "
                .. "craft points are read from a workshop's production log at each look at the town (at most " .. CONFIG.MAX_CRAFT_CREDIT
                .. " points a look, and none when looks are more than " .. CONFIG.MAX_PRODUCE_GAP_DAYS .. " game days apart)",
            paceMeasured = {
                everybody = allDays > 0 and (string.format("%.3f", allPts / allDays) .. " points per person and calendar day, at work "
                    .. pct(allWork / allDays) .. "% of the time, over " .. string.format("%.0f", allDays) .. " person-days") or "not measured yet",
                crafter = kindLine(kinds.crafter), gatherer = kindLine(kinds.gatherer), storehouseHand = kindLine(kinds.storehouse),
                perWorkplace = measured,
                crafts = { credited = string.format("%.1f", S.craftsCredited or 0), toTheirMaker = string.format("%.1f", S.craftsToMaker or 0),
                           sharedAmongTheWorkshopsPeople = string.format("%.1f", S.craftsShared or 0),
                           perWorkshopAndDay = (S.shopDays or 0) > 0 and string.format("%.2f", (S.craftsCredited or 0) / S.shopDays) or "not measured yet" },
                yardDaysPaid = S.yardDaysPaid or 0, pointsPaidInAll = string.format("%.2f", S.earned or 0),
                aDayLastsGameSeconds = string.format("%.1f", tonumber(S.daySeconds) or 40), gameDaysPerTick = string.format("%.2f", tonumber(S.tickDays) or 0),
            },
        },
        rescale = type(meta.rescale) == "table" and {
            what = "Points earned on the old scale (5 a day, 5 a craft) were divided by " .. tostring(meta.rescale.divisor)
                .. " when each family's points were handed to its members: an old master (500) is now about " .. math.floor(500 / (tonumber(meta.rescale.divisor) or 30)) .. " points.",
            when = meta.rescale.at, backup = meta.rescale.backup, backupWritten = meta.rescale.backupWritten,
            familiesConvertedThisRun = S.familiesConverted or 0,
            undo = "close the game, set OLD_SCALE_DIVISOR = 1 (a constant near the top of mod_workshop_expertise.lua), copy the backup over workshop_expertise.lua, start the game",
        } or "not done yet",
        headStart = { ours = "our addition, not the game's: a son or daughter starting a trade a parent knows begins with "
                .. pct(CONFIG.HEAD_START_SHARE) .. "% of the better parent's points, at most " .. CONFIG.HEAD_START_MAX .. ", once per trade",
            given = S.headStarts or 0, last = S.lastHeadStart or "none" },
        peopleLiving = counted,
        peopleByBestRank = (function()
            local out = {}
            for r = 0, 4 do out[RANK_NAMES[r]] = byRank[r] end
            return out
        end)(),
        laborPointsByRank = table.concat(CONFIG.LABOR_POINTS_BY_RANK, "/"),
        staffedWorkplaces = S.staffed or 0, workplacesSeededToPeople = S.seededTotal or 0,
        familiesLiving = S.familiesLiving or 0, familyRecordsMoved = S.familyMoves or 0, personRecordsMoved = S.personMoves or 0,
        workshopsThatCraft = S.ranked or 0, familiesWatchedAtWork = #(S.work or {}), familiesWithYards = #(S.yards or {}),
        workersWalkingFasterNow = walking,
        walkSpeedWrites = S.walkWrites or 0, walkRestorePasses = S.walkRestores or 0,
        ranksOfWorkplaces = (function()
            local out = {}
            for r = 0, 4 do out[RANK_NAMES[r]] = (S.ranks or {})[r] or 0 end
            return out
        end)(),
        craftsSeen = S.crafts, craftsShortened = S.shortened, strokesSeen = S.strokesSeen, strokesSaved = S.strokesSaved,
        workersTracked = tracked,
        workplaces = places,
        householdNotes = "The game has no item quality: 'better work' is an input given back now and then and, for masters, the odd extra item. "
            .. "No crop-loss mechanism for backyards was found in the game's data, so none is reduced.",
        householdUnitsSeenMade = S.unitsSeen or 0, householdGifts = S.gifts or {}, lastGift = S.lastGift or "none",
        tradeChangesSeen = S.tradeChanges or 0,
        errors = { produce = S.produceError or "none", scan = S.scanError or "none", resolve = S.resolveError or "none", craft = S.craftError or "none",
                   people = S.peopleError or "none", fileWrite = S.flushError or "none", fileRead = S.readError or "none" },
        figuresRaisedNow = S.figLive == true, gameReadsOurFigure = S.gameReadsFigure == true,
        figuresAre = "display only: the raised Labor Speed and Efficiency figures are what the panel shows; the game's own work reads its modifier lists natively and never these figures (read from the game's code on 2026-12-13, untested in play). The effects are this module's own: fewer strokes, the odd extra item, walking pace",
        familiesRestoredFromSetAside = S.familiesRestored or 0,
        panel = Bridge.commands.workshop_panel_status(),
        savesData = true,
    }
end

-- on the platform: this feature's answers are named services, given in start() below so that they go with the
-- plugin when it is switched off (the old Bridge.* names then route through the core). Kept here as the functions
-- themselves: once given, Bridge.workplaceRank and the others are the core's stand-ins.
local ANSWERS = { workplaceRank = Bridge.workplaceRank, personRank = Bridge.personRank, familyRank = Bridge.familyRank }

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_workshop_expertise.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.workshop_expertise stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "workshop_expertise"
return {
    name = PLUGIN_FEATURE,
    title = "Worker experience",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Villagers learn their trade by working at it, from novice to master. Skilled hands craft and walk faster, waste less and grow more, and the building panel shows their rank.",
    author = "Domesday",

    start = function(api)
        api.provide("expertise.workplaceRank", ANSWERS.workplaceRank, "workplaceRank")
        api.provide("expertise.personRank", ANSWERS.personRank, "personRank")
        api.provide("expertise.familyRank", ANSWERS.familyRank, "familyRank")
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and type(m.tick) == "function" and not m.plugin then
            local real = m.tick
            m.tick, m.plugin = function() end, PLUGIN_FEATURE      -- the module loop's tick: nothing (it still runs the game-update check)
            api.every(3, function()
                if Bridge.featureOn and not Bridge.featureOn(PLUGIN_FEATURE) then return end
                real()
            end, "tick")
        end
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then says
    -- "off" for it, so the hooks it registered for the game run go quiet)
    stop = function(api)
        -- a pace given by rank goes with the plugin: everybody we made faster gets the game's own pace back (the same
        -- look and the same write as the tick makes for people it lost sight of). After a reload the tick gives it again.
        pcall(function()
            if next(S.walk) == nil then return end
            for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
                pcall(function() if u:IsValid() and S.walk[u.UniqueID] then applyWalk(u, nil) end end)
            end
            S.walk = {}
        end)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}