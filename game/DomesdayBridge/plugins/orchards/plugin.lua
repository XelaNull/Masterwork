-- Orchard harvests: a Domesday plugin. One setting: how many times a year the apple, pear and quince trees bear.
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below, and
-- while a part is not proven it runs only from a manual step (orchards_step, one step a request), never by itself.
--
-- The idea is another mod's (All Year Orchards, Nexus mod 387; knowledge\mods\all-year-orchards.md). Read there,
-- not run by us: the game keeps, for each of its 16 crop types, a harvest window as a pair of whole numbers (first
-- day of the year, last day of the year) on ONE settings object for the whole game,
-- /Script/ManorLords.Default__CropSettings, field HarvestSeason: a fixed block of 16 pairs, 8 bytes each. That mod
-- moves the FIRST day of the three fruit crops (apples 9, pears 13, quinces 14) shortly before 1 June and before
-- 1 September, so that the game sees a window open three times a year; the game's own code then gives the trees a
-- new crop each time. It never makes fruit itself. It also never learns the game's own windows, so it can never put
-- them back. This plugin does the same thing as a setting, and does learn them.
--
-- WHAT THIS PLUGIN DOES, once proven:
--   * Setting HARVESTS: 1 (the game's own: nothing is done, nothing of the game is even looked up), 2 or 3.
--     The year's LAST harvest always opens on the game's own first day (so the autumn harvest stays what it was);
--     the extra ones open on day 152 (1 June) and, for 3, also on day 60 (1 March), each only if it lies at least
--     MIN_GAP days before the game's own. Only the first day of a window is ever written; its last day stays the
--     game's own, and so does the winter without fruit.
--   * A window's first day is moved LEAD days before the opening it is moved to (the other mod: one day). On those
--     days today lies before the new first day, so the window is shut. Two, not one, because this mod looks at the
--     calendar every 3 seconds and at the game's fastest speed two days can pass between two looks: the write must
--     never land on the opening day itself. (Another author found, for grain on an older game, that the game works
--     out a crop only ON the first day of the window: a write that comes a day late would then cost that harvest.)
--   * Setting SAME_YEAR (a second switch of its own): each harvest is made a half or a third as large, so that the
--     year gives about what it gave. The lever is the same object's BaseYieldPer100Plants, 16 whole numbers, 4 bytes
--     each: another mod (Advanced Gameplay Settings, Nexus mod 495) writes exactly these entries for the three
--     fruits on our game version. Whether the game reads the number when a window opens (and not once, long before)
--     is NOT known: that is what its own watched steps are for.
--
-- HOW ONE ENTRY OF A FIXED BLOCK IS REACHED (knowledge\techniques\one-array-element-as-its-own-property.md): UE4SS is
-- told that the class has a whole number at "the field HarvestSeason plus 8 x crop" (RegisterCustomProperty with a
-- RELATIVE offset: if a game update moves the field, the entry moves with it), and from then on that one entry reads
-- and writes like any field. Advanced Gameplay Settings does this on game 0.8.117 with UE4SS 4.0.0 for the two
-- neighbouring blocks. The same way serves the read (which the orchard mod has none of) AND the write, so there is
-- one new kind of access, not two: the orchard mod's own write (an address from ContainerPtrToValuePtr handed to
-- ImportText) is NOT used here. It was only ever run on an older loader, and it hands a bare address around.
--
-- THE CHECKS BEFORE ANYTHING IS REGISTERED, READ OR WRITTEN (this is how the plugin switches itself off after a game
-- update; a failed check refuses the whole feature with a plain reason, see orchards_status):
--   * the two objects are there and are what their names say;
--   * HarvestSeason is still a pair of whole numbers: its struct's full name is ScriptStruct /Script/CoreUObject.IntPoint;
--   * crops 9, 13 and 14 still answer as fruit (CropTypeLibrary:IsFruitCropType) and as seasonal
--     (CropSettings:IsHarvestSeasonal): a moved number is caught by its meaning, not by its place;
--   * the block still has 16 entries: ECropType::MAX is 16 (`enums` below: the platform refuses the plugin before it
--     starts when a number has another name), and no entry outside 1 to 15 is ever asked for;
--   * what is read must be a first and a last day of a year (whole numbers, 1 <= first <= last <= 365).
--
-- THE GAME'S OWN VALUES ARE LEARNED BEFORE THE FIRST WRITE and kept (in memory, and in the plugin's record on disk).
-- They are written back when the plugin stops, when the setting goes back to 1, and when a new world begins (and
-- then written again as that world's day asks). The rules of a shared number are kept
-- (knowledge\techniques\held-values-that-yield-to-a-later-writer.md): an entry is only ever written or put back
-- while it still holds what this plugin last left there. If it holds anything else, another mod is at work: this
-- plugin puts its other entries back, leaves that one alone and stands aside until it is started again.
-- The record on disk closes one trap: if the mod's whole Lua is started again while a changed window is in place,
-- the next read would take our own number for the game's. The record says what we wrote and what the game had.
--
-- WHERE THE VALUES LIVE: on the settings object, in memory. They are in no save and are gone when the game closes.
-- A save made with 3 harvests holds the fruit that was picked (and whatever the game keeps of its trees), nothing of
-- the windows: loaded without this plugin, it simply goes on with the game's own harvest. What follows the save is
-- only this plugin's small record (the game's own numbers and what we wrote). The object is one for the whole game,
-- so every region and every lord, the AI lords too, has the same windows: nobody gains what another does not.
--
-- NEVER used here: hooks, timers of the loader, LoadAsset, popups, letters, the player's log, any list of the game
-- (no list is read, so none can be read past its end), any unit, building or tree.

local CROP_APPLES = 9      -- ECropType::Apples
local CROP_PEARS = 13      -- ECropType::Pears
local CROP_QUINCES = 14    -- ECropType::Quinces
local CROP_COUNT = 16      -- ECropType::MAX

local FRUIT = {
    { id = CROP_APPLES, key = "apples", name = "Apples" },
    { id = CROP_PEARS, key = "pears", name = "Pears" },
    { id = CROP_QUINCES, key = "quinces", name = "Quinces" },
}
local BY_KEY = {}
for _, f in ipairs(FRUIT) do BY_KEY[f.key] = f end

local K = {
    SETTINGS = "/Script/ManorLords.Default__CropSettings",
    SETTINGS_CLASS = "/Script/ManorLords.CropSettings",
    LIBRARY = "/Script/ManorLords.Default__CropTypeLibrary",
    WINDOWS = "HarvestSeason",                                   -- 16 pairs (first day, last day): 8 bytes a crop
    WINDOW_STRUCT = "ScriptStruct /Script/CoreUObject.IntPoint",
    WINDOW_BYTES = 8, LAST_AT = 4,
    YIELDS = "BaseYieldPer100Plants",                            -- 16 whole numbers: 4 bytes a crop
    YIELD_BYTES = 4,
    ALIAS = "DomesdayOrchard",                                   -- our names for the single entries begin with this
    EXTRA = { 60, 152 },     -- the extra openings: 1 March and 1 June, the first days of spring and summer (3: both; 2: the second)
    LEAD = 2,                -- a first day is moved this many days before the opening it is moved to (see the top)
    MIN_GAP = 60,            -- an extra opening must lie at least this many days before the game's own
    YEAR = 365,
    YIELD_MAX = 100000,      -- a yield read above this is not believed
    MAX_FAILS = 3,           -- failures in a row before the plugin rests until it is started again
}

-- What has been WATCHED IN PLAY. Everything ships false: with every switch false the plugin answers its commands
-- and does nothing else (tools\testkit\tests\orchards_switches_test.lua proves that at the desk).
--   read        orchards_step look_windows gave three windows that are plainly days of a year, the three crops
--               answered as fruit and seasonal, and the game went on untroubled. NO WRITE OF ANY KIND IS POSSIBLE
--               WHILE THIS IS FALSE, not even from a manual step.
--   write       window_once moved ONE crop's first day, the number stayed, the trees of that crop bore again when
--               the day came, and window_undo put the game's own day back. With read and write the setting
--               HARVESTS shows in the game and works by itself.
--   yieldRead   look_yields gave three believable yields.
--   yieldWrite  yield_once made ONE crop's next harvest smaller by about the share written, and yield_undo put the
--               game's own number back. With all four the setting SAME_YEAR shows and works.
-- (2026-12-13 17:52, watched in play, save Foothills: look_windows made the three entries readable and read day 244
-- to day 273, 1 to 30 September, for apples, pears and quinces alike; the game ran on. So: read = true.)
local PROVEN = { read = true, write = false, yieldRead = false, yieldWrite = false }

Bridge.G.orchards = Bridge.G.orchards or {}
local S = Bridge.G.orchards        -- (stays while the plugin is reloaded; gone when the mod's whole Lua starts again)
S.aliases = type(S.aliases) == "table" and S.aliases or {}     -- which entries were made readable in this run of the mod's Lua
S.checked = type(S.checked) == "table" and S.checked or {}
-- S.win[key] = { own = the game's first day, last = its last day, wrote = the first day we left there (nil: the game's own) }
-- S.yld[key] = { own = the game's yield, wrote = the yield we left there (nil: the game's own) }

local API = nil                    -- the plugin's api, given when it starts
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- a text in the player's language (plugins\orchards\lang\<lang>.lua, when there is one); English with the {names}
-- filled without the layer
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "orchards"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

local function ready() return PROVEN.read == true and PROVEN.write == true end
local function yieldReady() return ready() and PROVEN.yieldRead == true and PROVEN.yieldWrite == true end

local function whole(v) return type(v) == "number" and v == math.floor(v) end
local function isWindow(first, last) return whole(first) and whole(last) and first >= 1 and first <= last and last <= K.YEAR end
local function isYield(v) return whole(v) and v >= 1 and v <= K.YIELD_MAX end

local MONTHS = { { "January", 31 }, { "February", 28 }, { "March", 31 }, { "April", 30 }, { "May", 31 }, { "June", 30 },
    { "July", 31 }, { "August", 31 }, { "September", 30 }, { "October", 31 }, { "November", 30 }, { "December", 31 } }
-- "day 152 (1 June)": for the status and the steps, which a tester reads
local function dayText(day)
    if not whole(day) or day < 1 or day > K.YEAR then return "day " .. tostring(day) end
    local left = day
    for _, m in ipairs(MONTHS) do
        if left <= m[2] then return "day " .. day .. " (" .. left .. " " .. m[1] .. ")" end
        left = left - m[2]
    end
    return "day " .. day
end

-- ---------------------------------------------------------------- the rules (plain numbers; no game object comes in)
-- The openings of one crop's year, in order, for n harvests: the extra ones that fit, then the game's own first day.
-- w = { own = the game's first day, last = its last day }.
local function openings(w, n)
    local list = {}
    if n >= 2 then
        for i = (n >= 3) and 1 or 2, #K.EXTRA do
            if K.EXTRA[i] + K.MIN_GAP <= w.own then list[#list + 1] = K.EXTRA[i] end
        end
    end
    list[#list + 1] = w.own
    return list
end
-- The first day the window should carry on this day of the year: after the window's last day (winter) the year's
-- first opening; else the latest opening that is at most LEAD days ahead.
local function wanted(day, w, list)
    if day > w.last then return list[1] end
    local want = list[1]
    for i = 2, #list do
        if day >= list[i] - K.LEAD then want = list[i] end
    end
    return want
end
-- SAME_YEAR: the yield of one harvest when the year has `count` of them (never below 1)
local function shareOf(own, count)
    if count <= 1 then return own end
    return math.max(1, math.floor(own / count + 0.5))
end

local function harvests()
    local n = math.floor((tonumber(API and API.settings and API.settings.HARVESTS) or 1) + 0.5)
    if n < 1 then return 1 elseif n > 3 then return 3 end
    return n
end
local function sameYear() return API ~= nil and API.settings ~= nil and API.settings.SAME_YEAR == true end

local function holding()
    for _, book in ipairs({ S.win or {}, S.yld or {} }) do
        for _, cell in pairs(book) do if cell.wrote ~= nil then return true end end
    end
    return false
end

-- ---------------------------------------------------------------- the record on disk (the plugin's own store)
-- What the game had and what we left there, so that a restart of the mod's whole Lua cannot mistake the second for
-- the first. Written only when it changed.
local function remember()
    if not API then return end
    local parts = {}
    local function copy(book, fields)
        if type(book) ~= "table" then return nil end
        local out = {}
        for _, f in ipairs(FRUIT) do
            local cell = book[f.key]
            if cell then
                out[f.key] = {}
                for _, k in ipairs(fields) do out[f.key][k] = cell[k]; parts[#parts + 1] = f.key .. k .. tostring(cell[k]) end
            end
        end
        return out
    end
    local windows, yields = copy(S.win, { "own", "last", "wrote" }), copy(S.yld, { "own", "wrote" })
    local sig = table.concat(parts, ",")
    if sig == S.sig then return end
    local d = API.store.get()
    if windows then d.windows = windows end          -- (a part not learned in this run keeps its record: the next
    if yields then d.yields = yields end             -- learning of that part is what the record is for)
    API.store.save()
    S.sig = sig
end
local function recordOf(what)
    if not API then return nil end
    local d = API.store.get()
    return type(d) == "table" and type(d[what]) == "table" and d[what] or nil
end

-- ---------------------------------------------------------------- what touches the game
-- EVERY function from here to "the pass" is called only from a manual step with go = true, or from the pass, which
-- runs only when ready().
local function note(text)
    S.last, S.lastAt = text, os.time()
    Bridge.log("orchards: " .. text)                 -- the mod's own log file; nothing the player sees
end

local function alias(f, part) return K.ALIAS .. part .. f.id end       -- DomesdayOrchardFirst9, ...Last9, ...Yield9

-- the two settings objects, each checked for what it is; or nil, nil and why
local function objects()
    local settings = StaticFindObject(K.SETTINGS)
    if not valid(settings) or settings:GetFullName() ~= "CropSettings " .. K.SETTINGS then
        return nil, nil, "the game's crop settings were not found (" .. K.SETTINGS .. ")"
    end
    local types = StaticFindObject(K.LIBRARY)
    if not valid(types) or types:GetFullName() ~= "CropTypeLibrary " .. K.LIBRARY then
        return nil, nil, "the game's crop type helper was not found (" .. K.LIBRARY .. ")"
    end
    return settings, types
end

-- the loader's description of one field of the settings object, or nil
local function propertyOf(settings, field)
    local prop = settings:Reflection():GetProperty(field)
    if prop == nil then return nil end
    local ok, v = pcall(function() return prop:IsValid() end)
    if ok and v == false then return nil end
    return prop
end

-- The checks of the harvest windows (see the top). Returns the plain answers, or nil and the reason.
local function checkWindows(settings, types)
    local facts = { fruit = {}, seasonal = {} }
    local prop = propertyOf(settings, K.WINDOWS)
    if not prop then return nil, "the crop settings have no field " .. K.WINDOWS .. " any more" end
    facts.struct = tostring(prop:GetStruct():GetFullName())
    if facts.struct ~= K.WINDOW_STRUCT then
        return nil, "a harvest window is no longer a pair of whole numbers (" .. K.WINDOWS .. " is now: " .. facts.struct .. ")"
    end
    for _, f in ipairs(FRUIT) do
        if f.id < 1 or f.id >= CROP_COUNT then return nil, "crop " .. f.id .. " is outside the block of " .. CROP_COUNT .. " entries" end
        facts.fruit[f.key] = types:IsFruitCropType(f.id) == true
        if not facts.fruit[f.key] then return nil, "crop " .. f.id .. " no longer answers as fruit (it was " .. f.name .. ")" end
        facts.seasonal[f.key] = settings:IsHarvestSeasonal(f.id) == true
        if not facts.seasonal[f.key] then return nil, "crop " .. f.id .. " (" .. f.name .. ") no longer has a harvest season" end
    end
    return facts
end
-- The check of the yields: the field is there and is a block of whole numbers.
local function checkYields(settings)
    local prop = propertyOf(settings, K.YIELDS)
    if not prop then return nil, "the crop settings have no field " .. K.YIELDS .. " any more" end
    if type(PropertyTypes) ~= "table" or PropertyTypes.IntProperty == nil or prop:IsA(PropertyTypes.IntProperty) ~= true then
        return nil, K.YIELDS .. " is no longer a block of whole numbers"
    end
    return { yieldsAreWholeNumbers = true }
end

-- Make single entries readable and writable under names of our own: once in a run of the mod's Lua. A name that
-- already answers with a number was registered before the mod's Lua was started again, and is not registered twice.
local function registerAliases(settings, which)
    if S.aliases[which] then return true end
    if type(RegisterCustomProperty) ~= "function" or type(PropertyTypes) ~= "table" or PropertyTypes.IntProperty == nil then
        return false, "this UE4SS offers no RegisterCustomProperty (or no whole-number type)"
    end
    local list = {}
    for _, f in ipairs(FRUIT) do
        if f.id < 1 or f.id >= CROP_COUNT then return false, "crop " .. f.id .. " is outside the block of " .. CROP_COUNT .. " entries" end
        if which == "windows" then
            list[#list + 1] = { alias(f, "First"), K.WINDOWS, K.WINDOW_BYTES * f.id }
            list[#list + 1] = { alias(f, "Last"), K.WINDOWS, K.WINDOW_BYTES * f.id + K.LAST_AT }
        else
            list[#list + 1] = { alias(f, "Yield"), K.YIELDS, K.YIELD_BYTES * f.id }
        end
    end
    for _, a in ipairs(list) do
        local okP, there = pcall(function() return settings[a[1]] end)
        if not (okP and type(there) == "number") then
            RegisterCustomProperty({ Name = a[1], Type = PropertyTypes.IntProperty, BelongsToClass = K.SETTINGS_CLASS,
                OffsetInternal = { Property = a[2], RelativeOffset = a[3] } })
        end
    end
    S.aliases[which] = os.date("%H:%M:%S")
    return true
end

-- Objects, checks, names: everything a read or a write needs. Returns the settings object, or nil and the reason.
-- The checks are made once in a run (and again by the look steps); a failure is never remembered as a pass.
local function prepare(which, again)
    local settings, types, why = objects()
    if not settings then return nil, why end
    if again or not S.checked[which] then
        S.checked[which] = nil
        local ok, facts, bad
        if which == "windows" then ok, facts, bad = pcall(checkWindows, settings, types) else ok, facts, bad = pcall(checkYields, settings) end
        if not ok then return nil, "the checks on the crop settings failed: " .. tostring(facts) end
        if not facts then return nil, bad end
        S.checked[which] = facts
    end
    local okR, done, whyR = pcall(registerAliases, settings, which)
    if not okR then return nil, "the single entries could not be made readable: " .. tostring(done) end
    if not done then return nil, whyR end
    return settings
end

-- the three windows as they stand now, plain numbers: { apples = { first, last }, ... }; or nil and why
local function readWindows(settings)
    local out = {}
    for _, f in ipairs(FRUIT) do
        local first, last = settings[alias(f, "First")], settings[alias(f, "Last")]
        if type(first) ~= "number" or type(last) ~= "number" then return nil, f.name .. "'s window could not be read (no number came back)" end
        out[f.key] = { first = first, last = last }
    end
    return out
end
local function readYields(settings)
    local out = {}
    for _, f in ipairs(FRUIT) do
        local v = settings[alias(f, "Yield")]
        if type(v) ~= "number" then return nil, f.name .. "'s yield could not be read (no number came back)" end
        out[f.key] = v
    end
    return out
end

-- Is `now` a number this plugin would have left in an entry whose game value the record gives as r.own? The number
-- the record says we wrote, or one the rules write by themselves (list).
local function isOurs(now, r, list)
    if type(r) ~= "table" or not whole(r.own) or now == r.own then return false end
    if whole(r.wrote) and now == r.wrote then return true end
    for _, v in ipairs(list) do if now == v then return true end end
    return false
end

-- Learn the game's own windows: once in a run, before any write. Where the record on disk says that the number
-- standing there is one we wrote (and what the game had), the record is believed.
local function learnWindows(settings, noRecord)
    local now, why = readWindows(settings)
    if not now then return false, why end
    local rec, win = (not noRecord) and recordOf("windows") or nil, {}
    for _, f in ipairs(FRUIT) do
        local v, r = now[f.key], rec and rec[f.key] or nil
        local w = { own = v.first, last = v.last }
        if type(r) == "table" and isWindow(r.own, r.last) and v.last == r.last and isOurs(v.first, r, openings(r, 3)) then
            w.own, w.wrote = r.own, v.first
            S.adopted = "a window we had changed was still in place (the mod's Lua was started again): the record on disk gave the game's own"
        end
        if not isWindow(w.own, w.last) then
            return false, f.name .. "'s window reads as " .. tostring(w.own) .. " to " .. tostring(w.last) .. ": not a first and a last day of a year"
        end
        win[f.key] = w
    end
    S.win = win
    remember()
    return true
end
local function learnYields(settings, noRecord)
    local now, why = readYields(settings)
    if not now then return false, why end
    local rec, yld = (not noRecord) and recordOf("yields") or nil, {}
    for _, f in ipairs(FRUIT) do
        local v, r = now[f.key], rec and rec[f.key] or nil
        local y = { own = v }
        if type(r) == "table" and isYield(r.own) and isOurs(v, r, { shareOf(r.own, 2), shareOf(r.own, 3) }) then
            y.own, y.wrote = r.own, v
            S.adopted = "a yield we had changed was still in place (the mod's Lua was started again): the record on disk gave the game's own"
        end
        if not isYield(y.own) then return false, f.name .. "'s yield reads as " .. tostring(y.own) .. ": not believed" end
        yld[f.key] = y
    end
    S.yld = yld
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
    Bridge.log("orchards: about to write " .. what .. ": " .. tostring(want) .. " (it holds " .. tostring(cur) .. ")")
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
    if not holding() then return true end
    local settings, _, bad = objects()
    if not settings then S.lastError = "could not put the game's own values back (" .. tostring(why) .. "): " .. tostring(bad); return false end
    local done, left = 0, 0
    for _, f in ipairs(FRUIT) do
        local w, y = S.win and S.win[f.key], S.yld and S.yld[f.key]
        if w and w.wrote ~= nil then
            local how = put(settings, alias(f, "First"), w, w.own, f.name .. "'s first harvest day, the game's own")
            if how == "written" then done = done + 1 else left = left + 1 end
        end
        if y and y.wrote ~= nil then
            local how = put(settings, alias(f, "Yield"), y, y.own, f.name .. "'s yield, the game's own")
            if how == "written" then done = done + 1 else left = left + 1 end
        end
    end
    S.windowTest, S.yieldTest = nil, nil           -- (a manual test that was still on is over: its number went back too)
    remember()
    note("put back the game's own values (" .. tostring(why) .. "): " .. done .. " written" .. (left > 0 and (", " .. left .. " left as they stood") or ""))
    return left == 0
end

-- another hand is at work on a number we hold: everything else of ours goes back, and the plugin rests
local function standAside(what, holds)
    S.aside = what .. " holds " .. tostring(holds) .. ", which is neither the game's own nor what this plugin wrote: another mod is changing it. "
        .. "This plugin put its other numbers back and leaves the orchards alone until it is started again"
    restoreAll("another mod changes the same numbers")
    note(S.aside)
end

-- ---------------------------------------------------------------- the pass (every 3 seconds; only when ready())
local function pass()
    if not ready() or S.refused or S.aside or S.broken or not API then return end
    local cal = API.view.calendar()
    if not cal then return end                               -- the menu, a loading screen: nothing is asked of the game
    local day, total = tonumber(cal.day), tonumber(cal.daysTotal)
    if not day then return end
    day = math.floor(day)
    -- a new world (a save loaded, the date changed, the day count gone backwards): the game's own goes back first,
    -- then this world's day says what stands there
    if S.fresh or (total and S.lastTotal and total < S.lastTotal) then
        S.fresh, S.passKey = nil, nil
        restoreAll("a new world")
    end
    S.lastTotal = total
    local n = harvests()
    if n <= 1 then
        restoreAll("the setting is 1")                       -- (no call into the game when nothing of ours is in place)
        return
    end
    -- once a game day is enough (and at once after a start, a new world or a changed setting): the windows only
    -- ever move with the day. A pass that failed is made again at the next look.
    local key = tostring(total) .. ":" .. day .. ":" .. n .. ":" .. tostring(sameYear())
    if S.passKey == key then return end
    local settings, why = prepare("windows")
    if not settings then S.refused = why; restoreAll("a check failed"); note("switched itself off: " .. why); return end
    if not S.win then
        local ok, bad = learnWindows(settings)
        if not ok then S.refused = bad; note("switched itself off: " .. bad); return end
    end
    local even = sameYear() and yieldReady()
    if even then
        local ySettings, yWhy = prepare("yields")
        if not ySettings then
            S.yieldRefused = yWhy; even = false
        elseif not S.yld then
            local ok, bad = learnYields(settings)
            if not ok then S.yieldRefused = bad; even = false end
        end
    end
    for _, f in ipairs(FRUIT) do
        local w = S.win[f.key]
        local list = openings(w, n)
        local how, now = put(settings, alias(f, "First"), w, wanted(day, w, list), f.name .. "'s first harvest day")
        if how == "aside" then return standAside(f.name .. "'s first harvest day", now) end
        if how == "failed" then error(f.name .. "'s first harvest day did not take the write (it holds " .. tostring(now) .. ")") end
        local y = S.yld and S.yld[f.key]
        if y and (even or y.wrote ~= nil) then
            local share = even and shareOf(y.own, #list) or y.own
            local howY, nowY = put(settings, alias(f, "Yield"), y, share, f.name .. "'s yield for one harvest")
            if howY == "aside" then return standAside(f.name .. "'s yield", nowY) end
            if howY == "failed" then error(f.name .. "'s yield did not take the write (it holds " .. tostring(nowY) .. ")") end
        end
    end
    remember()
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

-- ---------------------------------------------------------------- the manual steps (orchards_step { step = "...", go = true })
-- The watched tests, in the order they should be made. Without go = true a step touches nothing and only says what
-- it would do. Nothing is ever armed to fire later.
local STEPS = {
    { "look_windows", "READS ONLY. THE FIRST TEST OF ALL. Makes the checks (the struct's full name, the three crops as fruit and as seasonal), makes six whole numbers of the crop settings readable (RegisterCustomProperty, relative to HarvestSeason) and reads them: the harvest windows of apples, pears and quinces as plain numbers. Learns them as the game's own (once in a run; fresh = true forgets what was learned and learns again, refused while a number of ours is in place). Proves: read." },
    { "window_once", "Refused while PROVEN.read is false. Writes ONE crop's first harvest day (crop = \"apples\" | \"pears\" | \"quinces\", apples if left out): the day three harvests a year would ask for on the present day, or first = <day of the year>. A line in the log first; the number is read back. Proves: write (watch the number stay, and the trees of that crop bear when the day comes)." },
    { "window_undo", "Writes back the first day look_windows learned, if the entry still holds what window_once wrote (force = true: whatever it holds)." },
    { "look_yields", "READS ONLY. The yield per 100 plants of the three fruits as plain numbers (three more whole numbers made readable, relative to BaseYieldPer100Plants). Learns them as the game's own (fresh = true: as for look_windows). Proves: yieldRead." },
    { "yield_once", "Refused while PROVEN.read or PROVEN.yieldRead is false. Writes ONE crop's yield: a third of the game's own, or value = <whole number from 1 to the game's own>. Proves: yieldWrite (watch whether that crop's NEXT harvest is smaller by that share: the game may take the number only when a window opens)." },
    { "yield_undo", "Writes back the yield look_yields learned, if the entry still holds what yield_once wrote (force = true: whatever it holds)." },
}

local function refuse(why)
    S.refused = why
    note("refused: " .. why)
    return { ok = false, refused = true, error = why }
end
local function today()
    local cal = API and API.view.calendar() or nil
    local day = cal and tonumber(cal.day) or nil
    return day and math.floor(day) or nil
end
-- the windows as the plugin knows them: plain numbers for an answer
local function windowsKnown()
    if not S.win then return nil end
    local out = {}
    for _, f in ipairs(FRUIT) do
        local w = S.win[f.key]
        out[f.key] = { gameFirst = w.own, gameLast = w.last, gameWindow = dayText(w.own) .. " to " .. dayText(w.last), ourFirst = w.wrote }
    end
    return out
end
local function yieldsKnown()
    if not S.yld then return nil end
    local out = {}
    for _, f in ipairs(FRUIT) do out[f.key] = { game = S.yld[f.key].own, ours = S.yld[f.key].wrote } end
    return out
end
-- what 2 and 3 harvests would mean for each crop, from the learned windows: plain numbers
local function plan(day)
    if not S.win then return nil end
    local out = {}
    for _, f in ipairs(FRUIT) do
        local w, p = S.win[f.key], {}
        for n = 2, 3 do
            local list = openings(w, n)
            p["with" .. n] = { openings = list, harvestsThatFit = #list, firstDayToday = day and wanted(day, w, list) or nil }
        end
        out[f.key] = p
    end
    return out
end

local function stepLookWindows(args)
    if args.go ~= true then
        return { ok = true, would = "ask " .. K.SETTINGS .. " for its field " .. K.WINDOWS .. " (Reflection():GetProperty, GetStruct():GetFullName), ask "
            .. "CropTypeLibrary:IsFruitCropType and CropSettings:IsHarvestSeasonal for crops 9, 13 and 14, make six whole numbers readable "
            .. "(RegisterCustomProperty, IntProperty, at " .. K.WINDOWS .. " + 8 x crop and + 4) and read them. Reads only.",
            learned = windowsKnown(), note = "add go = true to read" }
    end
    if args.fresh == true and holding() then
        return { ok = false, error = "a number of ours is in place: put it back first (window_undo, yield_undo, or the setting at 1); then the game's own can be learned afresh" }
    end
    Bridge.log("orchards: look_windows: about to check the crop settings and read the three fruit windows (reads only)")
    S.refused = nil
    local settings, why = prepare("windows", true)
    if not settings then return refuse(why) end
    local now, bad = readWindows(settings)
    if not now then return refuse(bad) end
    if args.fresh == true then S.win, S.adopted = nil, nil end
    if not S.win then
        local ok, bad2 = learnWindows(settings, args.fresh == true)
        if not ok then return refuse(bad2) end
    end
    local day = today()
    note("look_windows: apples " .. now.apples.first .. " to " .. now.apples.last .. ", pears " .. now.pears.first .. " to " .. now.pears.last
        .. ", quinces " .. now.quinces.first .. " to " .. now.quinces.last)
    return { ok = true, windowsNow = now, learned = windowsKnown(), checks = S.checked.windows, dayToday = day, plan = plan(day),
        adopted = S.adopted, madeReadableAt = S.aliases.windows,
        note = "windowsNow is what stands in the game at this moment; learned.gameFirst and gameLast are kept as the game's own and are what "
            .. "window_undo, the setting at 1 and a stop write back. Believable: whole days of a year, the same or nearly so for the three, an autumn window. "
            .. "If so, set PROVEN.read = true in the plugin file." }
end

local function cropOf(args)
    local key = args.crop ~= nil and string.lower(tostring(args.crop)) or "apples"
    return BY_KEY[key], key
end

local function stepWindowOnce(args)
    local f, key = cropOf(args)
    if args.go ~= true then
        return { ok = true, would = "write ONE whole number: the first harvest day of " .. (f and f.name or key) .. " (the day three harvests a year would ask for today, or first = <day>); "
            .. "a line goes to the log before the write and the number is read back; window_undo writes the game's own day back",
            proven = PROVEN.read == true, learned = windowsKnown(), test = S.windowTest, note = "add go = true to do it" }
    end
    if PROVEN.read ~= true then return { ok = false, error = "the read is not proven (PROVEN.read is false): no write is possible. Run look_windows, and if its numbers are right, mark the read proven in the plugin file" } end
    if S.refused then return { ok = false, error = "the plugin has switched itself off: " .. S.refused } end
    if not f then return { ok = false, error = "no such crop: " .. key .. " (apples, pears or quinces)" } end
    if not S.win then return { ok = false, error = "the game's own windows are not learned in this run: look_windows first" } end
    if S.windowTest then return { ok = false, error = "a window test is still on: window_undo first", test = S.windowTest } end
    local w, day = S.win[f.key], today()
    local first = args.first
    if first == nil then
        if not day then return { ok = false, error = "no game is running (the day of the year could not be read): give first = <day>" } end
        first = wanted(day, w, openings(w, 3))
    end
    first = tonumber(first)
    if not whole(first) or first < 1 or first > w.last then
        return { ok = false, error = "first must be a whole day of the year from 1 to " .. w.last .. " (the window's last day)" }
    end
    local settings, why = prepare("windows")
    if not settings then return refuse(why) end
    local cur = settings[alias(f, "First")]
    if cur == first then
        return { ok = false, error = f.name .. "'s window opens on " .. dayText(first) .. " already: nothing to write. Give first = <another day>, for example tomorrow's day of the year", dayToday = day }
    end
    local how, now = put(settings, alias(f, "First"), w, first, f.name .. "'s first harvest day (window_once)")
    if how ~= "written" then
        return { ok = false, error = (how == "aside") and ("the entry holds " .. tostring(now) .. ", which is not the game's own (" .. w.own .. "): another hand changed it. Left alone")
            or ("the write did not take: the entry holds " .. tostring(now)), holds = now }
    end
    S.windowTest = { crop = f.key, from = cur, to = first, gameFirst = w.own, gameLast = w.last, dayOfYear = day, at = os.time() }
    remember()
    note("window_once: " .. f.name .. "'s first harvest day is " .. first .. " now (it was " .. tostring(cur) .. ")")
    return { ok = true, test = S.windowTest, readBack = now, wroteText = dayText(first),
        note = "watch: look_windows again in a minute and after a game day (is the number still there), and the " .. f.name .. " trees when " .. dayText(first)
            .. " comes. window_undo writes " .. w.own .. " back" }
end

local function stepWindowUndo(args)
    local t = S.windowTest
    if args.go ~= true then
        return { ok = true, would = t and ("write " .. tostring(t.gameFirst) .. " (the game's own, as look_windows learned it) as the first harvest day of " .. BY_KEY[t.crop].name) or "nothing: no window test is on",
            test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no window test is on" } end
    local f = BY_KEY[t.crop]
    local w = S.win and S.win[f.key]
    if not w then return { ok = false, error = "the game's own windows are not known any more" } end
    local settings, _, why = objects()
    if not settings then return { ok = false, error = why } end
    if w.wrote == nil then w.wrote = t.to end                 -- (what the test left there)
    if args.force == true then
        local cur = settings[alias(f, "First")]
        if type(cur) == "number" then w.wrote = cur end
    end
    local how, now = put(settings, alias(f, "First"), w, w.own, f.name .. "'s first harvest day, the game's own (window_undo)")
    if how == "aside" then
        w.wrote = t.to
        return { ok = false, error = "the entry holds " .. tostring(now) .. ", which is not what the test wrote (" .. tostring(t.to) .. "): another hand changed it. Left alone; force = true writes "
            .. w.own .. " over it", holds = now, test = t }
    end
    if how == "failed" then return { ok = false, error = "the write did not take: the entry holds " .. tostring(now), holds = now, test = t } end
    S.windowTest, S.windowTestBefore = nil, t
    remember()
    note("window_undo: " .. f.name .. "'s first harvest day is the game's own again (" .. w.own .. ")")
    return { ok = true, putBack = w.own, readBack = now, test = t }
end

local function stepLookYields(args)
    if args.go ~= true then
        return { ok = true, would = "ask " .. K.SETTINGS .. " for its field " .. K.YIELDS .. " (Reflection():GetProperty, IsA IntProperty), make three whole numbers readable "
            .. "(RegisterCustomProperty, IntProperty, at " .. K.YIELDS .. " + 4 x crop) and read them. Reads only.", learned = yieldsKnown(), note = "add go = true to read" }
    end
    if args.fresh == true and holding() then
        return { ok = false, error = "a number of ours is in place: put it back first (window_undo, yield_undo, or the setting at 1); then the game's own can be learned afresh" }
    end
    Bridge.log("orchards: look_yields: about to check the crop settings and read the three fruit yields (reads only)")
    local settings, why = prepare("windows", true)            -- the three crops must still be the fruit
    if not settings then return refuse(why) end
    settings, why = prepare("yields", true)
    if not settings then S.yieldRefused = why; note("look_yields refused: " .. why); return { ok = false, refused = true, error = why } end
    local now, bad = readYields(settings)
    if not now then S.yieldRefused = bad; return { ok = false, refused = true, error = bad } end
    if args.fresh == true then S.yld = nil end
    if not S.yld then
        local ok, bad2 = learnYields(settings, args.fresh == true)
        if not ok then S.yieldRefused = bad2; return { ok = false, refused = true, error = bad2 } end
    end
    S.yieldRefused = nil
    local shares = {}
    for _, f in ipairs(FRUIT) do shares[f.key] = { half = shareOf(S.yld[f.key].own, 2), third = shareOf(S.yld[f.key].own, 3) } end
    note("look_yields: apples " .. now.apples .. ", pears " .. now.pears .. ", quinces " .. now.quinces)
    return { ok = true, yieldsNow = now, learned = yieldsKnown(), shares = shares, adopted = S.adopted, madeReadableAt = S.aliases.yields,
        note = "yield per 100 plants, as the game's field is named. Believable: small whole numbers. If so, set PROVEN.yieldRead = true in the plugin file." }
end

local function stepYieldOnce(args)
    local f, key = cropOf(args)
    if args.go ~= true then
        return { ok = true, would = "write ONE whole number: the yield per 100 plants of " .. (f and f.name or key) .. " (a third of the game's own, or value = <number>); "
            .. "a line goes to the log before the write and the number is read back; yield_undo writes the game's own back",
            proven = PROVEN.read == true and PROVEN.yieldRead == true, learned = yieldsKnown(), test = S.yieldTest, note = "add go = true to do it" }
    end
    if PROVEN.read ~= true or PROVEN.yieldRead ~= true then
        return { ok = false, error = "the reads are not proven (PROVEN.read and PROVEN.yieldRead must both be true): no write is possible. Run look_windows and look_yields first" }
    end
    if S.refused then return { ok = false, error = "the plugin has switched itself off: " .. S.refused } end
    if not f then return { ok = false, error = "no such crop: " .. key .. " (apples, pears or quinces)" } end
    if not S.yld then return { ok = false, error = "the game's own yields are not learned in this run: look_yields first" } end
    if S.yieldTest then return { ok = false, error = "a yield test is still on: yield_undo first", test = S.yieldTest } end
    local y = S.yld[f.key]
    local value = args.value ~= nil and tonumber(args.value) or shareOf(y.own, 3)
    if not whole(value) or value < 1 or value > y.own then
        return { ok = false, error = "value must be a whole number from 1 to " .. y.own .. " (the game's own yield)" }
    end
    local settings, why = prepare("yields")
    if not settings then return { ok = false, error = why } end
    local cur = settings[alias(f, "Yield")]
    if cur == value then return { ok = false, error = f.name .. "'s yield is " .. value .. " already: nothing to write" } end
    local how, now = put(settings, alias(f, "Yield"), y, value, f.name .. "'s yield (yield_once)")
    if how ~= "written" then
        return { ok = false, error = (how == "aside") and ("the entry holds " .. tostring(now) .. ", which is not the game's own (" .. y.own .. "): another hand changed it. Left alone")
            or ("the write did not take: the entry holds " .. tostring(now)), holds = now }
    end
    S.yieldTest = { crop = f.key, from = cur, to = value, game = y.own, at = os.time() }
    remember()
    note("yield_once: " .. f.name .. "'s yield is " .. value .. " now (it was " .. tostring(cur) .. ")")
    return { ok = true, test = S.yieldTest, readBack = now,
        note = "watch the NEXT harvest of the " .. f.name .. " trees against the other two fruits: about " .. value .. " for every " .. y.own .. ". yield_undo writes " .. y.own .. " back" }
end

local function stepYieldUndo(args)
    local t = S.yieldTest
    if args.go ~= true then
        return { ok = true, would = t and ("write " .. tostring(t.game) .. " (the game's own, as look_yields learned it) as the yield of " .. BY_KEY[t.crop].name) or "nothing: no yield test is on",
            test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no yield test is on" } end
    local f = BY_KEY[t.crop]
    local y = S.yld and S.yld[f.key]
    if not y then return { ok = false, error = "the game's own yields are not known any more" } end
    local settings, _, why = objects()
    if not settings then return { ok = false, error = why } end
    if y.wrote == nil then y.wrote = t.to end
    if args.force == true then
        local cur = settings[alias(f, "Yield")]
        if type(cur) == "number" then y.wrote = cur end
    end
    local how, now = put(settings, alias(f, "Yield"), y, y.own, f.name .. "'s yield, the game's own (yield_undo)")
    if how == "aside" then
        y.wrote = t.to
        return { ok = false, error = "the entry holds " .. tostring(now) .. ", which is not what the test wrote (" .. tostring(t.to) .. "): another hand changed it. Left alone; force = true writes "
            .. y.own .. " over it", holds = now, test = t }
    end
    if how == "failed" then return { ok = false, error = "the write did not take: the entry holds " .. tostring(now), holds = now, test = t } end
    S.yieldTest, S.yieldTestBefore = nil, t
    remember()
    note("yield_undo: " .. f.name .. "'s yield is the game's own again (" .. y.own .. ")")
    return { ok = true, putBack = y.own, readBack = now, test = t }
end

local function provenCopy() return { read = PROVEN.read, write = PROVEN.write, yieldRead = PROVEN.yieldRead, yieldWrite = PROVEN.yieldWrite } end

-- orchards_step {}: the list. orchards_step { step = "look_windows" }: what it would do. With go = true: it does it.
local function step(args)
    args = type(args) == "table" and args or {}
    local name = args.step
    if name == nil then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = provenCopy(), note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    if name == "look_windows" then return stepLookWindows(args) end
    if name == "window_once" then return stepWindowOnce(args) end
    if name == "window_undo" then return stepWindowUndo(args) end
    if name == "look_yields" then return stepLookYields(args) end
    if name == "yield_once" then return stepYieldOnce(args) end
    if name == "yield_undo" then return stepYieldUndo(args) end
    return { ok = false, error = "no step " .. tostring(name) }
end

-- orchards_status: what is proven, what it does and would do, the last error. From memory and the calendar only:
-- it asks nothing of the game's crop settings.
local function status()
    local n, day = harvests(), today()
    local notProven = {}
    for _, k in ipairs({ "read", "write", "yieldRead", "yieldWrite" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local why, says
    if S.refused then
        why = "switched itself off: " .. S.refused
        says = tr("Orchard harvests are switched off: {why}.", { why = S.refused })
    elseif S.broken then
        why = "resting until it is started again: " .. S.broken
        says = tr("Orchard harvests are resting: something failed. The game's own harvests apply.")
    elseif S.aside then
        why = "stands aside: " .. S.aside
        says = tr("Another mod is changing the fruit harvests. This setting stands aside.")
    elseif not ready() then
        why = "not proven in play yet: " .. table.concat(notProven, ", ") .. ". It does nothing by itself; the steps of orchards_step are the watched tests"
        says = tr("Orchard harvests are not tested in play yet. The game's own harvests apply.")
    elseif n <= 1 then
        why = "the setting is 1: the game's own harvest, nothing is changed"
        says = tr("Orchards bear once a year, as the game has it.")
    else
        why = "it runs: " .. n .. " harvests a year are asked for"
        says = tr("Orchards bear up to {n} times a year.", { n = n })
    end
    local yieldWhy
    if not sameYear() then yieldWhy = "the setting SAME_YEAR is off: every harvest is a full one"
    elseif not yieldReady() then yieldWhy = "not proven in play yet: every harvest is a full one"
    elseif S.yieldRefused then yieldWhy = "switched itself off: " .. S.yieldRefused
    elseif n <= 1 then yieldWhy = "the setting is 1: nothing is changed"
    else yieldWhy = "it runs: each harvest gives its share of the game's yield" end
    return {
        feature = "orchards", proven = provenCopy(), actsByItself = ready() and not (S.refused or S.aside or S.broken) and n > 1,
        harvestsAsked = n, sameYearAsked = sameYear(), why = why, says = says, yields = yieldWhy,
        dayOfYear = day, dayText = day and dayText(day) or "no game is running",
        windows = windowsKnown() or "not learned in this run (look_windows, or the first pass once proven)",
        plan = plan(day), yieldsKnown = yieldsKnown() or "not learned in this run",
        holdingAChange = holding(), writesThisRun = S.writes or 0, madeReadable = { windows = S.aliases.windows, yields = S.aliases.yields },
        windowTest = S.windowTest or S.windowTestBefore or "none", yieldTest = S.yieldTest or S.yieldTestBefore or "none",
        adopted = S.adopted or "nothing", last = S.last or "nothing yet", lastError = S.lastError or "none",
        leadDays = K.LEAD, note = "a window's first day is moved " .. K.LEAD .. " days before an extra opening; on those days the window is shut",
    }
end

if Bridge.TESTKIT then S.desk = { PROVEN = PROVEN, K = K, openings = openings, wanted = wanted, shareOf = shareOf, dayText = dayText } end   -- (for the desk tests of tools\testkit: seen only there)

return {
    name = "orchards",
    title = "Orchard harvests",
    version = "0.1.0",
    api = "1",
    about = "Apple, pear and quince trees can bear two or three times a year instead of once. One setting; at 1 nothing in the game is changed.",
    author = "Domesday",

    -- A row stays out of the game (hide: the editor still shows it) until what it switches is proven in play: a
    -- switch that does nothing is not shown to the player.
    settings = {
        HARVESTS = { type = "number", default = 1, min = 1, max = 3, step = 1, order = 1, hide = not ready(),
            label = "Orchard harvests a year",
            text = "1: as the game has it, and nothing is changed. 2: apple, pear and quince trees bear a second time, from 1 June. 3: a third time too, from 1 March. Every harvest is a full one, so 2 gives about twice the fruit of a year and 3 about three times. For two days before an extra harvest the trees cannot be picked. The same holds for every lord on the map." },
        SAME_YEAR = { type = "bool", default = false, order = 2, hide = not yieldReady(),
            label = "Keep the year's fruit the same",
            text = "On: with 2 or 3 harvests each one is a half or a third as large, so a year gives about as much fruit as before, spread over the year. Off: every harvest is a full one." },
    },

    -- the game's numbers this file holds: the platform refuses the plugin before it starts when one has another name
    -- (MAX is the length of the blocks of the crop settings: no entry beyond it is ever asked for)
    enums = {
        { "ECropType", "Apples", CROP_APPLES }, { "ECropType", "Pears", CROP_PEARS }, { "ECropType", "Quinces", CROP_QUINCES },
        { "ECropType", "MAX", CROP_COUNT },
    },

    start = function(api)
        API = api
        S.refused, S.aside, S.broken, S.fails, S.yieldRefused, S.passKey = nil, nil, nil, 0, nil, nil      -- (a restart is a fresh try)
        api.command("step", function(args)
            local ok, r = pcall(step, args)
            if ok then return r end
            S.lastError = tostring(r)
            return { ok = false, error = tostring(r) }
        end)
        api.command("status", function() return status() end)
        api.on("game.loaded", function() S.fresh = true end)
        api.on("day.jump", function() S.fresh = true end)
        api.every(3, tick, "pass")
        -- at once, not in 3 seconds: a restart (a changed setting, this file saved again) follows a stop in the same
        -- moment, and the windows must not stand at the game's own in between. Does nothing while unproven.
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
