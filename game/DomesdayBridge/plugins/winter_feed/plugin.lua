-- Winter feed: a Domesday plugin. In a hard winter of the weather plugin, sheep and cattle need more animal feed.
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below, and
-- while a part is not proven it runs only from a manual step (winter_feed_step, one step a request), never by itself.
--
-- The idea is another mod's, turned round (Pastures Without Feed, Nexus mod 447; knowledge\mods\pastures-without-feed.md
-- and knowledge\game\livestock-feed-table.md). That mod takes the monthly feed of the pasture animals away: four
-- whole numbers set to 0, through a native helper. Here the same four numbers go UP while a hard winter lasts, with
-- no native code, and come back when it is over.
--
-- WHAT THE GAME DOES (from the pages; none of it measured by us):
--   * How much feed an animal needs is one whole number per kind of unit on ONE settings object for the whole game,
--     /Script/ManorLords.Default__LivestockSettings, field FeedConsumptionMonthly: a fixed block of 23 whole numbers,
--     4 bytes each, one per EUnitRole. Another author (Advanced Gameplay Settings, Nexus mod 495, made for our game
--     version) gives the game's own as: sheep 1, lamb 1, cow 2, calf 1 a month, and 0 for chicken, ox, goat, horse,
--     mule and pig. So only the pasture animals eat it. This plugin never trusts those four numbers: it reads them.
--   * What they eat is the good Animal Feed (item 351), out of the stores of their own region.
--   * When the feed is not there: after DaysHungryForProblemBanner (10) hungry days the game shows its own banner
--     "Pasture Animals are starving!"; after DaysHungryForStarvation (20) an animal has a
--     PercentageChanceOfDeathWhenStarving (40) chance to die ("Animal starved to death."). Those three numbers stand
--     on the same object and are NEVER written here. Nothing on the pages says that hungry animals leave or stop
--     breeding.
--   * NOT KNOWN: on which day of a month the game takes the feed (once at the month's turn, or a little every day),
--     and whether it takes feed in every month or only in the winter months (an outside guide says only in winter).
--     The settings object has no number for a season, so the game's own winter does not cost MORE feed than its
--     other feeding months: nothing here doubles what the game already does.
--
-- THE RULE, once proven:
--   * While the weather plugin shows a HARD WINTER on this map, each of the four numbers is the game's own times
--     K.FACTOR (2): sheep 1 -> 2, lamb 1 -> 2, cow 2 -> 4, calf 1 -> 2. The numbers are whole, so twice is the
--     smallest rise a sheep can have. A flock of 20 sheep then needs 40 feed in a month instead of 20.
--   * A hard winter is: a great frost (kind "frost") of severity K.MIN_SEV (2) or more while it rages (2 to 6 game
--     days), or a Long Winter (the year of wrath "long_winter") in its months, January to April, once it has been
--     announced. A late frost (April, May) is not one: the animals are out at grass by then.
--   * The game's own numbers go back when the hard winter is over, when the plugin stops, when the setting is
--     switched off, and when a new world begins (and are then raised again if that world has a hard winter).
--
-- HOW IT KNOWS THAT A HARD WINTER RUNS. The bus does not say: "weather.calamity" and "weather.over" both come at
-- the END of a calamity (the weather plugin's aftermath), nothing comes when one begins, and a Long Winter sends
-- nothing at all. So this plugin READS the weather plugin's own record for this map (Bridge.G.weather.data: plain
-- Lua tables of this mod, no call into the game): the calamity under way with its kind, severity and phase, and the
-- year's wrath. It only reads. "weather.over" is still listened to: a frost that is over is over at once.
-- A record that does not fit the calendar (a frost that should have ended days ago) is not believed.
--
-- HOW ONE ENTRY OF THE BLOCK IS REACHED (knowledge\techniques\one-array-element-as-its-own-property.md): UE4SS is
-- told that the class has a whole number at "the field FeedConsumptionMonthly plus 4 x role" (RegisterCustomProperty
-- with a RELATIVE offset: if a game update moves the field, the entry moves with it), and from then on that entry
-- reads and writes like any field. Advanced Gameplay Settings does exactly this for this very block on game 0.8.117
-- with UE4SS 4.0.0. The same way serves the read and the write.
--
-- THE CHECKS BEFORE ANYTHING IS REGISTERED, READ OR WRITTEN (a failed check refuses the whole feature with a plain
-- reason, see winter_feed_status):
--   * the settings object is there and is what its name says;
--   * FeedConsumptionMonthly is still a block of whole numbers (the loader calls it an IntProperty);
--   * the four roles still carry their names and the block still has 23 entries: EUnitRole::Sheep 10, Lamb 11,
--     Cow 21, Calf 22, Max 23 (`enums` below: the platform refuses the plugin before it starts when a number has
--     another name), and no entry outside 0 to 22 is ever asked for;
--   * what is read must be a feed: a whole number from 0 to K.FEED_MAX.
--
-- THE GAME'S OWN VALUES ARE LEARNED BEFORE THE FIRST WRITE and kept (in memory, and in the plugin's record on disk).
-- NO WRITE IS POSSIBLE WHILE THE READ IS UNPROVEN, not even from a manual step. The rules of a shared number are
-- kept (knowledge\techniques\held-values-that-yield-to-a-later-writer.md): an entry is only ever written or put back
-- while it still holds what this plugin last left there. If it holds anything else, another mod is at work: this
-- plugin puts its other entries back, leaves that one alone and stands aside until it is started again. The raised
-- number is always the game's own times the factor, never what stands there times the factor.
-- The record on disk closes one trap: if the mod's whole Lua is started again while a raised number is in place, the
-- next read would take our own number for the game's. The record says what we wrote and what the game had, and it
-- is believed only when it was written for the same settings object in memory (the same run of the game).
--
-- WHERE THE VALUES LIVE: on the settings object, in memory. They are in no save and are gone when the game closes.
-- The object is one for the whole game, so every lord's sheep and cattle need the same: nobody gains what another
-- does not. Whether the other lords keep such animals at all is not on the pages: the step look_flocks counts them.
--
-- NOTHING OF OTHER PLUGINS IS TOUCHED: animal_handling (oxen at the plough: an ox needs no feed in the game),
-- breed_release (wild hares, the breeding number of the game's resource settings, another object) and stewardship
-- (hunting and fishing reserves) neither read nor write the feed or this object.
--
-- NEVER used here: hooks, timers of the loader, LoadAsset, popups, letters, the player's log, widgets, any unit or
-- building. No list of the game is indexed. The three starvation numbers are never written.

local ROLE_SHEEP = 10      -- EUnitRole::Sheep
local ROLE_LAMB = 11       -- EUnitRole::Lamb
local ROLE_COW = 21        -- EUnitRole::Cow
local ROLE_CALF = 22       -- EUnitRole::Calf
local ROLE_COUNT = 23      -- EUnitRole::Max
local ITEM_FEED = 351      -- EItemType::AnimalFeed

local ANIMALS = {
    { role = ROLE_SHEEP, key = "sheep", name = "Sheep", many = "sheep" },
    { role = ROLE_LAMB, key = "lamb", name = "Lamb", many = "lambs" },
    { role = ROLE_COW, key = "cow", name = "Cow", many = "cows" },
    { role = ROLE_CALF, key = "calf", name = "Calf", many = "calves" },
}
local BY_KEY = {}
for _, a in ipairs(ANIMALS) do BY_KEY[a.key] = a end

local K = {
    SETTINGS = "/Script/ManorLords.Default__LivestockSettings",
    SETTINGS_CLASS = "/Script/ManorLords.LivestockSettings",
    FEED = "FeedConsumptionMonthly",                 -- 23 whole numbers: 4 bytes a role
    FEED_BYTES = 4,
    ALIAS = "DomesdayWinterFeed",                    -- our names for the single entries begin with this
    FACTOR = 2,              -- the game's own number times this while a hard winter lasts (the texts say "twice": change both)
    MIN_SEV = 2,             -- a great frost counts from this severity (1 to 3)
    WINTER_KINDS = { frost = true },                 -- the weather plugin's calamities that are a hard winter while they rage
    WRATH = "long_winter",                           -- the year of wrath that is one, in its months
    WRATH_MONTHS = { [1] = true, [2] = true, [3] = true, [4] = true },   -- (used when the weather plugin does not say)
    FEED_MAX = 100,          -- a feed read above this is not believed, and none is ever written above it
    TEST_MAX = 20,           -- the most the step feed_once writes when a value is given
    FLOCK = 20,              -- the flock of the example in the status
    OTHER_AUTHOR = { sheep = 1, lamb = 1, cow = 2, calf = 1 },   -- the game's own as Advanced Gameplay Settings gives them: for comparison only
    MAX_FAILS = 3,           -- failures in a row before the plugin rests until it is started again
}

-- What has been WATCHED IN PLAY. Everything ships false: with every switch false the plugin answers its commands
-- and does nothing else (tools\testkit\tests\winter_feed_switches_test.lua proves that at the desk).
--   read     winter_feed_step look_feed gave four numbers that are plainly a feed (small whole numbers; by another
--            author: 1, 1, 2, 1) and the game went on untroubled. NO WRITE OF ANY KIND IS POSSIBLE WHILE THIS IS
--            FALSE, not even from a manual step.
--   write    feed_once raised ONE animal's number, the number stayed, the animals of that kind ate more (or the
--            game's own panel said so), and feed_undo put the game's own back. With read and write the setting
--            shows in the game and the rule works by itself.
--   flocks   look_flocks gave believable head counts and feed stocks. Only then are the player's animals counted
--            (once a game day, and only while a hard winter is on) for the sums in the status and in the line.
-- (2026-12-13 17:52, watched in play, save Foothills: look_feed read sheep 1, lamb 1, cow 2, calf 1, the numbers
-- another author gives for this game version; the game ran on. So: read = true. look_flocks ran too, but the
-- player keeps no sheep or cattle in that save: all counts 0, nothing to compare, flocks stays false.)
local PROVEN = { read = true, write = false, flocks = false }

Bridge.G.winter_feed = Bridge.G.winter_feed or {}
local S = Bridge.G.winter_feed     -- (stays while the plugin is reloaded; gone when the mod's whole Lua starts again)
-- S.feed[key] = { own = the game's number, wrote = the number we left there (nil: the game's own) }
-- S.raisedFor = the id of the hard winter the rule raised the feed for (nil: the rule holds nothing)

local API = nil                    -- the plugin's api, given when it starts
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- a text in the player's language (plugins\winter_feed\lang\<lang>.lua, when there is one); English with the
-- {names} filled without the layer
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "winter_feed"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

local function ready() return PROVEN.read == true and PROVEN.write == true end
local function enabled() return API ~= nil and API.settings ~= nil and API.settings.ENABLED ~= false end
local function whole(v) return type(v) == "number" and v == math.floor(v) end
local function isFeed(v) return whole(v) and v >= 0 and v <= K.FEED_MAX end

-- ---------------------------------------------------------------- the rules (plain numbers; no game object comes in)
-- The feed of a hard winter for an animal whose game's own is `own`: times the factor, whole, never less than the
-- game's own and never above FEED_MAX. An animal that needs none (0) needs none in a hard winter either.
local function raised(own)
    if not whole(own) or own <= 0 then return own end
    return math.floor(math.min(K.FEED_MAX, math.max(own, math.floor(own * K.FACTOR + 0.5))))
end

-- What the weather plugin holds for this map: its record (read only), or nil and why not.
local function weatherRecord()
    local mod = type(Bridge.mods) == "table" and Bridge.mods.weather or nil
    if type(mod) ~= "table" then return nil, "the weather plugin is not running" end
    if type(Bridge.featureOn) == "function" then
        local ok, on = pcall(Bridge.featureOn, "weather")
        if ok and on == false then return nil, "the weather plugin is switched off" end
    end
    local cfg = type(mod.config) == "table" and mod.config or {}
    local level = tostring(cfg.LEVEL or ""):lower()
    if cfg.ENABLED == false or level == "off" or (type(mod.levels) == "table" and mod.levels[level] == nil) then
        return nil, "the weather is set to off"
    end
    local G = type(Bridge.G) == "table" and Bridge.G.weather or nil
    local data = type(G) == "table" and G.data or nil
    local okL, map = pcall(function() return Bridge.levelName() end)
    local D = (okL and map ~= nil and type(data) == "table" and type(data.levels) == "table") and data.levels[map] or nil
    if type(D) ~= "table" then return nil, "the weather plugin has no record of this map yet" end
    return D, nil, mod
end

-- the id of the calamity the weather plugin shows raging now, or nil
local function ragingId()
    local D = weatherRecord()
    local c = D and D.cal or nil
    if type(c) ~= "table" or c.phase ~= "raging" then return nil end
    return tostring(c.id or (tostring(c.kind) .. "@" .. tostring(c.day)))
end

-- Is a hard winter on, on this day? cal = api.view.calendar(). Returns { id, kind, sev, what } or nil and why not.
local function hardWinter(cal)
    local D, why, mod = weatherRecord()
    if not D then return nil, why end
    local today, month = tonumber(cal and cal.daysTotal), tonumber(cal and cal.month)
    local c, stale = D.cal, nil
    if type(c) == "table" and c.phase == "raging" and K.WINTER_KINDS[c.kind] then
        local sev, start, dur = tonumber(c.sev) or 0, tonumber(c.start), tonumber(c.dur)
        local id = tostring(c.id or (tostring(c.kind) .. "@" .. tostring(c.day)))
        if id == S.overId then
            stale = "the great frost has just been said to be over"
        elseif sev < K.MIN_SEV then
            stale = "a great frost is on, but a light one (severity " .. sev .. "; the feed rises from severity " .. K.MIN_SEV .. ")"
        elseif start and dur and today and (today < math.floor(start) - 1 or today > start + dur + 1) then
            stale = "the weather plugin's record shows a great frost that does not fit this game's calendar: not believed"
        else
            return { id = id, kind = c.kind, sev = sev, what = "a great frost of severity " .. sev, days = dur }
        end
    end
    local y = D.year
    if type(y) == "table" and y.wrath == K.WRATH and y.told == true and month then
        local months = type(mod.wraths) == "table" and type(mod.wraths[K.WRATH]) == "table" and mod.wraths[K.WRATH].months or nil
        if type(months) ~= "table" then months = K.WRATH_MONTHS end
        if months[math.floor(month)] then
            return { id = K.WRATH .. "@" .. tostring(y.y), kind = K.WRATH, what = "the Long Winter" }
        end
        return nil, stale or "this is a year of the Long Winter, but not one of its months"
    end
    return nil, stale or "no hard winter now"
end

local function holding()
    for _, cell in pairs(S.feed or {}) do if cell.wrote ~= nil then return true end end
    return false
end
-- the game's own feed is learned and is 0 for all four (another mod took it away): the rule has nothing to raise
local function nothingToRaise()
    if type(S.feed) ~= "table" then return false end
    for _, cell in pairs(S.feed) do if raised(cell.own) ~= cell.own then return false end end
    return true
end

-- ---------------------------------------------------------------- the record on disk (the plugin's own store)
-- What the game had and what we left there, so that a restart of the mod's whole Lua cannot mistake the second for
-- the first; and which settings object in memory it was written for. Written only when it changed.
local function remember()
    if not API or type(S.feed) ~= "table" then return end
    local feed, parts = {}, { tostring(S.object) }
    for _, a in ipairs(ANIMALS) do
        local cell = S.feed[a.key]
        if cell then
            feed[a.key] = { own = cell.own, wrote = cell.wrote }
            parts[#parts + 1] = a.key .. tostring(cell.own) .. ":" .. tostring(cell.wrote)
        end
    end
    local sig = table.concat(parts, ",")
    if sig == S.sig then return end
    local d = API.store.get()
    d.feed, d.object = feed, S.object
    API.store.save()
    S.sig = sig
end

-- ---------------------------------------------------------------- what touches the game
-- EVERY function from here to "the pass" is called only from a manual step with go = true, or from the pass, which
-- runs only when ready().
local function note(text)
    S.last, S.lastAt = text, os.time()
    Bridge.log("winter_feed: " .. text)              -- the mod's own log file; nothing the player sees
end

local function alias(a) return K.ALIAS .. a.role end       -- DomesdayWinterFeed10, ...11, ...21, ...22

-- the settings object, checked for what it is; or nil and why
local function settingsObject()
    local settings = StaticFindObject(K.SETTINGS)
    if not valid(settings) or settings:GetFullName() ~= "LivestockSettings " .. K.SETTINGS then
        return nil, "the game's livestock settings were not found (" .. K.SETTINGS .. ")"
    end
    return settings
end

-- The checks of the feed block (see the top). Returns the plain answers, or nil and the reason.
local function checkFeed(settings)
    local prop = settings:Reflection():GetProperty(K.FEED)
    local there = prop ~= nil
    if there then
        local ok, v = pcall(function() return prop:IsValid() end)
        if ok and v == false then there = false end
    end
    if not there then return nil, "the livestock settings have no field " .. K.FEED .. " any more" end
    if type(PropertyTypes) ~= "table" or PropertyTypes.IntProperty == nil or prop:IsA(PropertyTypes.IntProperty) ~= true then
        return nil, K.FEED .. " is no longer a block of whole numbers"
    end
    for _, a in ipairs(ANIMALS) do
        if not whole(a.role) or a.role < 0 or a.role >= ROLE_COUNT then return nil, "role " .. tostring(a.role) .. " is outside the block of " .. ROLE_COUNT .. " entries" end
    end
    return { feedIsWholeNumbers = true, entries = ROLE_COUNT }
end

-- Make the four entries readable and writable under names of our own: once in a run of the mod's Lua. A name that
-- already answers with a number was registered before the mod's Lua was started again, and is not registered twice.
local function registerAliases(settings)
    if S.aliased then return true end
    if type(RegisterCustomProperty) ~= "function" or type(PropertyTypes) ~= "table" or PropertyTypes.IntProperty == nil then
        return false, "this UE4SS offers no RegisterCustomProperty (or no whole-number type)"
    end
    for _, a in ipairs(ANIMALS) do
        if a.role < 0 or a.role >= ROLE_COUNT then return false, "role " .. a.role .. " is outside the block of " .. ROLE_COUNT .. " entries" end
    end
    for _, a in ipairs(ANIMALS) do
        local name = alias(a)
        local okP, there = pcall(function() return settings[name] end)
        if not (okP and type(there) == "number") then
            RegisterCustomProperty({ Name = name, Type = PropertyTypes.IntProperty, BelongsToClass = K.SETTINGS_CLASS,
                OffsetInternal = { Property = K.FEED, RelativeOffset = K.FEED_BYTES * a.role } })
        end
    end
    S.aliased = os.date("%H:%M:%S")
    return true
end

-- Object, checks, names: everything a read or a write needs. Returns the settings object, or nil and the reason.
-- The checks are made once in a run (and again by the look step); a failure is never remembered as a pass.
local function prepare(again)
    local settings, why = settingsObject()
    if not settings then return nil, why end
    if again or not S.checked then
        S.checked = nil
        local ok, facts, bad = pcall(checkFeed, settings)
        if not ok then return nil, "the checks on the livestock settings failed: " .. tostring(facts) end
        if not facts then return nil, bad end
        S.checked = facts
    end
    local okR, done, whyR = pcall(registerAliases, settings)
    if not okR then return nil, "the single entries could not be made readable: " .. tostring(done) end
    if not done then return nil, whyR end
    -- which object in memory this is: the same for a whole run of the game (the record on disk names it)
    local okA, addr = pcall(function() return settings:GetAddress() end)
    S.object = (okA and addr ~= nil) and tostring(addr) or nil
    return settings
end

-- the four numbers as they stand now: { sheep = n, lamb = n, cow = n, calf = n }; or nil and why
local function readFeed(settings)
    local out = {}
    for _, a in ipairs(ANIMALS) do
        local v = settings[alias(a)]
        if type(v) ~= "number" then return nil, a.name .. "'s feed could not be read (no number came back)" end
        out[a.key] = v
    end
    return out
end

-- Learn the game's own four numbers: once in a run, before any write. Where the record on disk says that the
-- number standing there is one we wrote (and what the game had), and it was written for this very settings object
-- in memory, the record is believed.
local function learn(settings, noRecord)
    local now, why = readFeed(settings)
    if not now then return false, why end
    local d = (not noRecord and API) and API.store.get() or nil
    local rec = type(d) == "table" and type(d.feed) == "table" and d.feed or nil
    local sameRun = rec ~= nil and S.object ~= nil and d.object == S.object
    local feed = {}
    for _, a in ipairs(ANIMALS) do
        local v, r = now[a.key], rec and rec[a.key] or nil
        local cell = { own = v }
        if sameRun and type(r) == "table" and isFeed(r.own) and v ~= r.own and (v == r.wrote or v == raised(r.own)) then
            cell.own, cell.wrote = r.own, v
            S.adopted = "a feed we had raised was still in place (the mod's Lua was started again): the record on disk gave the game's own"
        end
        if not isFeed(cell.own) then
            return false, a.name .. "'s feed reads as " .. tostring(cell.own) .. ": not a whole number from 0 to " .. K.FEED_MAX
        end
        feed[a.key] = cell
    end
    S.feed = feed
    remember()
    return true
end

-- One entry, by the rules of a shared number. cell = { own, wrote }. Answers, with the number the entry holds then:
--   "kept"     it holds what is wanted already: nothing written
--   "written"  it held what we last left there (or the game's own), and now holds `want`
--   "aside"    it holds something else: another hand changed it. Left alone, and our note of it is dropped
--   "failed"   no number came back, or the number read back is not the one written
local function put(settings, name, cell, want, what)
    local cur = settings[name]
    if type(cur) ~= "number" then return "failed", nil end
    local ours = cell.wrote
    if ours == nil then ours = cell.own end
    if cur ~= ours then cell.wrote = nil; return "aside", cur end
    if cur == want then return "kept", cur end
    if not isFeed(want) then return "failed", cur end        -- (never anything but a feed, whoever asks)
    Bridge.log("winter_feed: about to write " .. what .. ": " .. tostring(want) .. " (it holds " .. tostring(cur) .. ")")
    settings[name] = want
    local back = settings[name]
    if back ~= want then
        if type(back) == "number" and back ~= cell.own then cell.wrote = back else cell.wrote = nil end
        return "failed", back
    end
    if want ~= cell.own then cell.wrote = want else cell.wrote = nil end
    S.writes = (S.writes or 0) + 1
    return "written", back
end

-- Everything of ours goes back to the game's own (the entries another hand changed are left alone). Makes no call
-- into the game when nothing of ours is in place.
local function restoreAll(why)
    S.raisedFor, S.flock = nil, nil
    if not holding() then return true end
    local settings, bad = settingsObject()
    if not settings then S.lastError = "could not put the game's own feed back (" .. tostring(why) .. "): " .. tostring(bad); return false end
    local done, left = 0, 0
    for _, a in ipairs(ANIMALS) do
        local cell = S.feed[a.key]
        if cell and cell.wrote ~= nil then
            local how = put(settings, alias(a), cell, cell.own, a.name .. "'s monthly feed, the game's own")
            if how == "written" then done = done + 1 else left = left + 1 end
        end
    end
    S.test = nil                                     -- (a manual test that was still on is over: its number went back too)
    remember()
    note("put back the game's own feed (" .. tostring(why) .. "): " .. done .. " written" .. (left > 0 and (", " .. left .. " left as they stood") or ""))
    return left == 0
end

-- another hand is at work on a number we hold: everything else of ours goes back, and the plugin rests
local function standAside(what, holds)
    S.aside = what .. " holds " .. tostring(holds) .. ", which is neither the game's own nor what this plugin wrote: another mod is changing it. "
        .. "This plugin put its other numbers back and leaves the feed alone until it is started again"
    restoreAll("another mod changes the same numbers")
    note(S.aside)
end

-- The regions that have an owner, as plain numbers: whose, how many sheep, lambs, cows and calves, how much animal
-- feed in the stores. all = false: the player's only. Reads only. Returns the rows, or nil and why.
local function lookRegions(all)
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil, "no game is running (the player was not found)" end
    local meName = me:GetFullName()
    local rows, failed, lastBad = {}, 0, nil
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        local ok, row = pcall(function()
            if not r:IsValid() then return nil end
            local own = r.ownerPawn
            if not valid(own) then return nil end              -- nobody's land: nothing is asked of it
            local owner = own:GetFullName()
            local mine = owner == meName
            if not mine and not all then return nil end
            local full = r:GetFullName()
            local e = { region = full:match("([^.:]+)$") or full, path = full:match("^%S+%s+(.+)$") or full, yours = mine,
                lord = (not mine) and (owner:match("([^.:]+)$") or owner) or nil }
            for _, a in ipairs(ANIMALS) do
                local n = r:GetTotalLivestockCountOfType(a.role)
                if type(n) ~= "number" then error("no head count came back for " .. a.many) end
                e[a.many] = math.floor(n)
            end
            local have = r:getStockOfGood(ITEM_FEED, false, false)
            if type(have) ~= "number" then error("no stock of animal feed came back") end
            e.feed = math.floor(have)
            return e
        end)
        if ok and row then rows[#rows + 1] = row elseif not ok then failed = failed + 1; lastBad = tostring(row) end
    end
    if failed > 0 and #rows == 0 then return nil, "no region could be read: " .. tostring(lastBad) end
    return rows, nil, failed
end
-- what the animals of one row need in a month: at the game's own, and in a hard winter (nil while not learned)
local function needOf(row)
    if type(S.feed) ~= "table" then return nil end
    local usual, hard = 0, 0
    for _, a in ipairs(ANIMALS) do
        local n, own = tonumber(row[a.many]) or 0, S.feed[a.key].own
        usual, hard = usual + n * own, hard + n * raised(own)
    end
    return usual, hard
end

-- ---------------------------------------------------------------- the pass (every 3 seconds; only when ready())
local function pass()
    if not ready() or S.refused or S.aside or S.broken or not API then return end
    local cal = API.view.calendar()
    if not cal then return end                               -- the menu, a loading screen: nothing is asked of the game
    local total = tonumber(cal.daysTotal)
    -- a new world (a save loaded, the date changed, the day count gone backwards): the game's own goes back first,
    -- then this world's weather says what stands there
    if S.fresh or (total and S.lastTotal and total < S.lastTotal) then
        S.fresh, S.passKey, S.overId = nil, nil, nil
        restoreAll("a new world")
    end
    S.lastTotal = total
    if S.test then return end                                -- a manual test is on: the rule waits for feed_undo
    if not enabled() then
        restoreAll("the setting is off")                     -- (no call into the game when nothing of ours is in place)
        return
    end
    local w = hardWinter(cal)
    if not w then
        S.passKey = nil
        -- (the same: nothing in place, nothing asked. A number that would not go back is tried again, and after
        -- MAX_FAILS looks in a row the plugin rests)
        if not restoreAll("the hard winter is over") and holding() then error("the game's own feed could not be put back") end
        return
    end
    -- once a game day is enough (and at once when a hard winter begins): a pass that failed is made again at the
    -- next look
    local key = tostring(total) .. ":" .. w.id
    if S.passKey == key then return end
    local settings, bad = prepare()
    if not settings then S.refused = bad; restoreAll("a check failed"); note("switched itself off: " .. bad); return end
    if not S.feed then
        local ok, bad2 = learn(settings)
        if not ok then S.refused = bad2; note("switched itself off: " .. bad2); return end
    end
    if nothingToRaise() then S.passKey = key; return end     -- (every animal's feed is 0: the status says so)
    for _, a in ipairs(ANIMALS) do
        local cell = S.feed[a.key]
        local how, now = put(settings, alias(a), cell, raised(cell.own), a.name .. "'s monthly feed in a hard winter")
        if how == "aside" then return standAside(a.name .. "'s monthly feed", now) end
        if how == "failed" then error(a.name .. "'s monthly feed did not take the write (it holds " .. tostring(now) .. ")") end
    end
    if S.raisedFor ~= w.id then note("a hard winter (" .. w.what .. "): sheep and cattle need " .. K.FACTOR .. " times their feed") end
    S.raisedFor = w.id
    remember()
    -- the player's animals and feed, for the status and the line: once a game day, and only once that read is proven
    if PROVEN.flocks == true then
        local okF, rows = pcall(lookRegions, false)
        if okF and type(rows) == "table" then
            local flock = { total = total, regions = {} }
            for _, row in ipairs(rows) do
                local usual, hard = needOf(row)
                flock.regions[row.path] = { region = row.region, usual = usual, need = hard, have = row.feed }
            end
            S.flock = flock
        end
    end
    S.passKey = key
end
local function tick()
    local ok, e = pcall(pass)
    if ok then S.fails = 0; return end
    S.fails, S.lastError = (S.fails or 0) + 1, tostring(e)
    if S.fails >= K.MAX_FAILS then
        S.broken = "the pass failed " .. S.fails .. " times in a row: " .. tostring(e)
        pcall(restoreAll, "the pass keeps failing")
        note("resting until it is started again: " .. S.broken)
    end
end

-- ---------------------------------------------------------------- what other plugins may ask (texts only)
-- May the player be told that a hard winter costs feed? Only when it really will.
local function acts() return ready() and enabled() and not (S.refused or S.aside or S.broken) and not nothingToRaise() end

-- winter_feed.warning(kind, severity): one sentence for an omen, in the player's language, or nil when this
-- calamity will not raise the feed (kind: "frost" with its severity, or "long_winter"). Touches nothing.
local function warning(kind, sev)
    if not acts() then return nil end
    if kind == K.WRATH then return tr("Sheep and cattle will need twice their feed until it breaks.") end
    if K.WINTER_KINDS[kind] and (tonumber(sev) or 0) >= K.MIN_SEV then return tr("Sheep and cattle will need twice their feed while it lasts.") end
    return nil
end
-- winter_feed.line(regionPath): one quiet line for a building's panel while the feed is raised, or nil.
-- regionPath: the full path of the building's region (a text), for that region's own numbers; without it, or
-- while the animals are not counted, the plain sentence. A region with no sheep or cattle gets no line.
local function line(regionPath)
    if not (acts() and S.raisedFor) then return nil end
    local f = type(S.flock) == "table" and S.flock.regions or nil
    local r = (f and type(regionPath) == "string") and f[regionPath] or nil
    if r then
        if (tonumber(r.usual) or 0) <= 0 then return nil end
        return tr("Hard winter: the animals here need {need} feed a month, not {usual}. The stores hold {have}.", { need = r.need, usual = r.usual, have = r.have })
    end
    return tr("Hard winter: sheep and cattle need twice their feed.")
end

-- ---------------------------------------------------------------- the manual steps (winter_feed_step { step = "...", go = true })
-- The watched tests, in the order they should be made. Without go = true a step touches nothing and only says what
-- it would do. Nothing is ever armed to fire later.
local STEPS = {
    { "look_feed", "READS ONLY. THE FIRST TEST OF ALL. Makes the checks (the settings object's full name, FeedConsumptionMonthly as a block of whole numbers), makes four whole numbers of the livestock settings readable (RegisterCustomProperty, relative to FeedConsumptionMonthly, at 4 x role) and reads them: the monthly feed of a sheep, a lamb, a cow and a calf as plain numbers. Learns them as the game's own (once in a run; fresh = true forgets what was learned and learns again, refused while a number of ours is in place). Proves: read." },
    { "feed_once", "Refused while PROVEN.read is false. Writes ONE animal's monthly feed (animal = \"sheep\" | \"lamb\" | \"cow\" | \"calf\", sheep if left out): the game's own times " .. K.FACTOR .. ", or value = <whole number from 0 to " .. K.TEST_MAX .. ">. A line in the log first; the number is read back. Proves: write (watch the number stay, and what the animals of that kind eat)." },
    { "feed_undo", "Writes back the number look_feed learned, if the entry still holds what feed_once wrote (force = true: whatever it holds)." },
    { "look_flocks", "READS ONLY, and not needed for the rule. Counts sheep, lambs, cows and calves (Region:GetTotalLivestockCountOfType) and the animal feed in the stores (Region:getStockOfGood) of every region that has an owner: yours and the other lords'. Says whether the other lords keep such animals. Proves: flocks." },
}

local function refuse(why)
    S.refused = why
    note("refused: " .. why)
    return { ok = false, refused = true, error = why }
end
-- the feed as the plugin knows it: plain numbers for an answer
local function feedKnown()
    if not S.feed then return nil end
    local out = {}
    for _, a in ipairs(ANIMALS) do
        local cell = S.feed[a.key]
        out[a.key] = { game = cell.own, inAHardWinter = raised(cell.own), ours = cell.wrote }
    end
    return out
end
-- what a flock of K.FLOCK costs in a month, from the learned numbers (or, marked so, from the other author's)
local function example()
    local from, src = {}, "the numbers learned from the game"
    for _, a in ipairs(ANIMALS) do from[a.key] = S.feed and S.feed[a.key].own or K.OTHER_AUTHOR[a.key] end
    if not S.feed then src = "NOT read from the game yet: the numbers another mod's author gives (Advanced Gameplay Settings)" end
    return { from = src,
        sheep = K.FLOCK .. " sheep: " .. K.FLOCK * from.sheep .. " feed a month in the game, " .. K.FLOCK * raised(from.sheep) .. " in a hard winter",
        cows = K.FLOCK .. " cows: " .. K.FLOCK * from.cow .. " feed a month in the game, " .. K.FLOCK * raised(from.cow) .. " in a hard winter" }
end

local function stepLookFeed(args)
    if args.go ~= true then
        return { ok = true, would = "ask " .. K.SETTINGS .. " for its field " .. K.FEED .. " (Reflection():GetProperty, IsA IntProperty), make four whole numbers readable "
            .. "(RegisterCustomProperty, IntProperty, at " .. K.FEED .. " + 4 x role, for roles 10, 11, 21 and 22) and read them. Reads only.",
            learned = feedKnown(), note = "add go = true to read" }
    end
    if args.fresh == true and holding() then
        return { ok = false, error = "a number of ours is in place: put it back first (feed_undo, or the setting off); then the game's own can be learned afresh" }
    end
    Bridge.log("winter_feed: look_feed: about to check the livestock settings and read the feed of sheep, lamb, cow and calf (reads only)")
    S.refused = nil
    local settings, why = prepare(true)
    if not settings then return refuse(why) end
    local now, bad = readFeed(settings)
    if not now then return refuse(bad) end
    if args.fresh == true then S.feed, S.adopted, S.sig = nil, nil, nil end
    if not S.feed then
        local ok, bad2 = learn(settings, args.fresh == true)
        if not ok then return refuse(bad2) end
    end
    local asOther = true
    for _, a in ipairs(ANIMALS) do if S.feed[a.key].own ~= K.OTHER_AUTHOR[a.key] then asOther = false end end
    note("look_feed: sheep " .. now.sheep .. ", lamb " .. now.lamb .. ", cow " .. now.cow .. ", calf " .. now.calf)
    return { ok = true, feedNow = now, learned = feedKnown(), checks = S.checked, example = example(),
        asAnotherAuthorGivesThem = asOther, anotherAuthorGives = K.OTHER_AUTHOR, adopted = S.adopted, madeReadableAt = S.aliased,
        note = "feedNow is what stands in the game at this moment; learned.<animal>.game is kept as the game's own and is what feed_undo, the end of a hard "
            .. "winter and a stop write back. Believable: small whole numbers (another mod's author gives sheep 1, lamb 1, cow 2, calf 1; all four 0 means "
            .. "another mod has taken the feed away, and then there is nothing to raise). If so, set PROVEN.read = true in the plugin file." }
end

local function animalOf(args)
    local key = args.animal ~= nil and string.lower(tostring(args.animal)) or "sheep"
    return BY_KEY[key], key
end

local function stepFeedOnce(args)
    local a, key = animalOf(args)
    if args.go ~= true then
        return { ok = true, would = "write ONE whole number: the monthly feed of a " .. (a and a.key or key) .. " (the game's own times " .. K.FACTOR .. ", or value = <number>); "
            .. "a line goes to the log before the write and the number is read back; feed_undo writes the game's own back",
            proven = PROVEN.read == true, learned = feedKnown(), test = S.test, note = "add go = true to do it" }
    end
    if PROVEN.read ~= true then return { ok = false, error = "the read is not proven (PROVEN.read is false): no write is possible. Run look_feed, and if its numbers are right, mark the read proven in the plugin file" } end
    if S.refused then return { ok = false, error = "the plugin has switched itself off: " .. S.refused } end
    if not a then return { ok = false, error = "no such animal: " .. key .. " (sheep, lamb, cow or calf)" } end
    if not S.feed then return { ok = false, error = "the game's own feed is not learned in this run: look_feed first" } end
    if S.test then return { ok = false, error = "a feed test is still on: feed_undo first", test = S.test } end
    if S.raisedFor then return { ok = false, error = "the rule itself holds the feed raised now (a hard winter is on): nothing to test by hand" } end
    local cell = S.feed[a.key]
    local value = args.value
    if value == nil then
        value = raised(cell.own)
        if value == cell.own then return { ok = false, error = "the game's own feed of a " .. a.key .. " is " .. cell.own .. ": times " .. K.FACTOR .. " changes nothing. Give value = <number>" } end
    end
    value = tonumber(value)
    if not whole(value) or value < 0 or value > K.TEST_MAX then
        return { ok = false, error = "value must be a whole number from 0 to " .. K.TEST_MAX }
    end
    local settings, why = prepare()
    if not settings then return refuse(why) end
    local cur = settings[alias(a)]
    if cur == value then return { ok = false, error = "a " .. a.key .. "'s feed is " .. value .. " already: nothing to write. Give value = <another number>" } end
    local how, now = put(settings, alias(a), cell, value, a.name .. "'s monthly feed (feed_once)")
    if how ~= "written" then
        return { ok = false, error = (how == "aside") and ("the entry holds " .. tostring(now) .. ", which is not the game's own (" .. cell.own .. "): another hand changed it. Left alone")
            or ("the write did not take: the entry holds " .. tostring(now)), holds = now }
    end
    S.test = { animal = a.key, from = cur, to = value, game = cell.own, at = os.time() }
    remember()
    note("feed_once: a " .. a.key .. "'s monthly feed is " .. value .. " now (it was " .. tostring(cur) .. ")")
    return { ok = true, test = S.test, readBack = now,
        note = "watch: look_feed again in a minute and after a game day (is the number still there), and the animal feed in the stores over the next "
            .. "month against the head count (" .. a.many .. " x " .. value .. " instead of x " .. cell.own .. "). feed_undo writes " .. cell.own .. " back" }
end

local function stepFeedUndo(args)
    local t = S.test
    if args.go ~= true then
        return { ok = true, would = t and ("write " .. tostring(t.game) .. " (the game's own, as look_feed learned it) as the monthly feed of a " .. t.animal) or "nothing: no feed test is on",
            test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no feed test is on" } end
    local a = BY_KEY[t.animal]
    local cell = S.feed and S.feed[a.key]
    if not cell then return { ok = false, error = "the game's own feed is not known any more" } end
    local settings, why = settingsObject()
    if not settings then return { ok = false, error = why } end
    if cell.wrote == nil then cell.wrote = t.to end           -- (what the test left there)
    if args.force == true then
        local cur = settings[alias(a)]
        if type(cur) == "number" then cell.wrote = cur end
    end
    local how, now = put(settings, alias(a), cell, cell.own, a.name .. "'s monthly feed, the game's own (feed_undo)")
    if how == "aside" then
        cell.wrote = t.to
        return { ok = false, error = "the entry holds " .. tostring(now) .. ", which is not what the test wrote (" .. tostring(t.to) .. "): another hand changed it. Left alone; force = true writes "
            .. cell.own .. " over it", holds = now, test = t }
    end
    if how == "failed" then return { ok = false, error = "the write did not take: the entry holds " .. tostring(now), holds = now, test = t } end
    S.test, S.testBefore = nil, t
    remember()
    note("feed_undo: a " .. a.key .. "'s monthly feed is the game's own again (" .. cell.own .. ")")
    return { ok = true, putBack = cell.own, readBack = now, test = t }
end

local function stepLookFlocks(args)
    if args.go ~= true then
        return { ok = true, would = "for every region that has an owner: ask Region:GetTotalLivestockCountOfType for roles 10, 11, 21 and 22 and Region:getStockOfGood for item "
            .. ITEM_FEED .. " (animal feed). Reads only.", note = "add go = true to read" }
    end
    Bridge.log("winter_feed: look_flocks: about to count sheep, lambs, cows and calves and the animal feed in every owned region (reads only)")
    local rows, why, failed = lookRegions(true)
    if not rows then return { ok = false, error = why } end
    local yours = { regions = 0, sheep = 0, lambs = 0, cows = 0, calves = 0, feed = 0 }
    local others = { regions = 0, sheep = 0, lambs = 0, cows = 0, calves = 0, feed = 0 }
    for _, row in ipairs(rows) do
        local sum = row.yours and yours or others
        sum.regions = sum.regions + 1
        for _, k in ipairs({ "sheep", "lambs", "cows", "calves", "feed" }) do sum[k] = sum[k] + row[k] end
        row.feedAMonth, row.feedAMonthInAHardWinter = needOf(row)
        row.path = nil
    end
    yours.feedAMonth, yours.feedAMonthInAHardWinter = needOf(yours)
    others.feedAMonth, others.feedAMonthInAHardWinter = needOf(others)
    local heads = others.sheep + others.lambs + others.cows + others.calves
    S.flocksSeen = { at = os.time(), yours = yours, otherLords = others }
    note("look_flocks: yours " .. yours.sheep .. " sheep, " .. yours.lambs .. " lambs, " .. yours.cows .. " cows, " .. yours.calves .. " calves, " .. yours.feed
        .. " feed; the other lords' " .. heads .. " head in " .. others.regions .. " regions")
    return { ok = true, regions = rows, yours = yours, otherLords = others, otherLordsKeepSuchAnimals = heads > 0, regionsThatCouldNotBeRead = failed,
        note = "compare your own numbers with the game's panels (the pasture's head count, the animal feed in the stores). feedAMonth stands only once look_feed has "
            .. "learned the feed. If the numbers are right, set PROVEN.flocks = true in the plugin file. otherLordsKeepSuchAnimals false with no other lord's region "
            .. "listed means only that no other lord holds land here." }
end

local function provenCopy() return { read = PROVEN.read, write = PROVEN.write, flocks = PROVEN.flocks } end

-- winter_feed_step {}: the list. winter_feed_step { step = "look_feed" }: what it would do. With go = true: it does it.
local function step(args)
    args = type(args) == "table" and args or {}
    local name = args.step
    if name == nil then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = provenCopy(), note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    if name == "look_feed" then return stepLookFeed(args) end
    if name == "feed_once" then return stepFeedOnce(args) end
    if name == "feed_undo" then return stepFeedUndo(args) end
    if name == "look_flocks" then return stepLookFlocks(args) end
    return { ok = false, error = "no step " .. tostring(name) }
end

-- winter_feed_status: what is proven, what it does and would do, the last error. From memory, the calendar and the
-- weather plugin's record only: it asks nothing of the game's livestock settings.
local function status()
    local cal = API and API.view.calendar() or nil
    local w, wWhy = nil, "no game is running"
    if cal then w, wWhy = hardWinter(cal) end
    local notProven = {}
    for _, k in ipairs({ "read", "write" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local why, says
    if S.refused then
        why = "switched itself off: " .. S.refused
        says = tr("Winter feed is switched off: {why}.", { why = S.refused })
    elseif S.broken then
        why = "resting until it is started again: " .. S.broken
        says = tr("Winter feed is resting: something failed. The game's own feed applies.")
    elseif S.aside then
        why = "stands aside: " .. S.aside
        says = tr("Another mod is changing the animals' feed. This setting stands aside.")
    elseif not ready() then
        why = "not proven in play yet: " .. table.concat(notProven, ", ") .. ". It does nothing by itself; the steps of winter_feed_step are the watched tests"
        says = tr("Winter feed is not tested in play yet. The game's own feed applies.")
    elseif not enabled() then
        why = "the setting is off: the game's own feed, nothing is changed"
        says = tr("Winter feed is switched off. The game's own feed applies.")
    elseif nothingToRaise() then
        why = "the game's own feed is 0 for all four animals (another mod has taken it away?): there is nothing to raise"
        says = tr("Sheep and cattle need no feed in this game, so a hard winter changes nothing.")
    elseif S.test then
        why = "a manual test is on (feed_once): the rule waits for feed_undo"
        says = tr("Winter feed is being tested by hand.")
    elseif w then
        why = "it runs: " .. w.what .. " is on, and sheep and cattle need " .. K.FACTOR .. " times their feed"
        says = tr("A hard winter: sheep and cattle need twice their feed.")
    else
        why = "it runs, and waits: " .. tostring(wWhy)
        says = tr("No hard winter now: sheep and cattle need the game's own feed.")
    end
    local flock = nil
    if type(S.flock) == "table" then
        flock = {}
        for _, r in pairs(S.flock.regions) do flock[#flock + 1] = { region = r.region, feedAMonthInTheGame = r.usual, feedAMonthNow = r.need, feedInTheStores = r.have } end
        table.sort(flock, function(a, b) return tostring(a.region) < tostring(b.region) end)
    end
    return {
        feature = "winter_feed", proven = provenCopy(), actsByItself = acts(), settingOn = enabled(), why = why, says = says,
        factor = K.FACTOR, fromSeverity = K.MIN_SEV,
        hardWinterNow = w and w.what or false, weatherSays = w and ("on: " .. w.what) or tostring(wWhy),
        howItKnows = "read from the weather plugin's own record of this map (the bus says nothing when a calamity begins); reads only",
        feed = feedKnown() or "not learned in this run (look_feed, or the first hard winter once proven)",
        example = example(), raisedFor = S.raisedFor or "nothing", holdingAChange = holding(), writesThisRun = S.writes or 0,
        yourAnimals = flock or ((PROVEN.flocks == true) and "counted once a game day while a hard winter is on" or "not counted (PROVEN.flocks is false; look_flocks counts them once)"),
        flocksLastLooked = S.flocksSeen or "never", madeReadable = S.aliased or "not yet",
        test = S.test or S.testBefore or "none", adopted = S.adopted or "nothing", last = S.last or "nothing yet", lastError = S.lastError or "none",
        warningForAFrost = warning("frost", K.MIN_SEV) or "none (the weather's news is not given a sentence while this does nothing)",
        lineNow = line() or "none",
    }
end

if Bridge.TESTKIT then S.desk = { PROVEN = PROVEN, K = K, raised = raised, hardWinter = hardWinter } end   -- (for the desk tests of tools\testkit: seen only there)

return {
    name = "winter_feed",
    title = "Winter feed",
    version = "0.1.0",
    api = "1",
    about = "In a hard winter of the Weather mod (a hard great frost, a Long Winter) sheep and cattle need twice their animal feed. When it is over they need what the game gives them again.",
    author = "Domesday",

    -- The row stays out of the game (hide: the editor still shows it) until what it switches is proven in play: a
    -- switch that does nothing is not shown to the player.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not ready(),
            text = "In a hard winter sheep and cattle need twice their animal feed: in a great frost that is hard or worse, and all through a Long Winter. When it is over they need the game's own amount again. The same holds for every lord on the map. Off: the game's own feed, always." },
    },

    -- the game's numbers this file holds: the platform refuses the plugin before it starts when one has another name
    -- (Max is the length of the feed block: no entry beyond it is ever asked for; the feed's item number is only
    -- used for a count)
    enums = {
        { "EUnitRole", "Sheep", ROLE_SHEEP }, { "EUnitRole", "Lamb", ROLE_LAMB }, { "EUnitRole", "Cow", ROLE_COW }, { "EUnitRole", "Calf", ROLE_CALF },
        { "EUnitRole", "Max", ROLE_COUNT }, { "EItemType", "AnimalFeed", ITEM_FEED, warn = true },
    },

    start = function(api)
        API = api
        S.refused, S.aside, S.broken, S.fails, S.passKey = nil, nil, nil, 0, nil      -- (a restart is a fresh try)
        api.command("step", function(args)
            local ok, r = pcall(step, args)
            if ok then return r end
            S.lastError = tostring(r)
            return { ok = false, error = tostring(r) }
        end)
        api.command("status", function() return status() end)
        api.provide("winter_feed.warning", warning)
        api.provide("winter_feed.line", line)
        api.on("game.loaded", function() S.fresh = true end)
        api.on("day.jump", function() S.fresh = true end)
        -- the bus's one word on a calamity comes at its end: a frost that is over is over at once, also while the
        -- weather plugin's record still shows it for a moment
        api.on("weather.over", function(d)
            if type(d) ~= "table" or not K.WINTER_KINDS[d.kind] then return end
            S.overId = ragingId() or S.overId
            S.passKey = nil
            tick()
        end)
        api.every(3, tick, "pass")
        -- at once, not in 3 seconds: a restart (a changed setting, this file saved again) follows a stop in the same
        -- moment, and the feed must not stand at the game's own in between. Does nothing while unproven.
        tick()
    end,

    -- switched off or reloaded: the game's own values go back (a manual test that is still on is undone with them)
    stop = function(api)
        API = api
        local ok, e = pcall(restoreAll, "the plugin stops")
        if not ok then S.lastError = tostring(e) end
    end,

    -- a save was loaded: a new world
    reloaded = function(api)
        API = api
        S.fresh, S.sig = true, nil       -- (the record on disk is that save's copy now: it is written afresh)
    end,
}
