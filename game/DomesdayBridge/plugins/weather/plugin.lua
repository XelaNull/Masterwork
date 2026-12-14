-- Weather: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_weather.lua, moved here
-- unchanged but for its registrations, which are in start() at the end; the hailstones are hail.lua beside it).
-- Extreme weather: the game's own weather made harsher, and the calamities it lacks.
--
-- What the game has (read live, 0.8.117; research/villagers_and_weather.md and research/storm_levers.md):
--   * All weather is one native component, TemporalComponent: rain, snow, cloud and wind each ease toward a target
--     the game picks itself (daily, and on a timer for the wind); a dry-spell counter (rainMeter); a summer drought
--     flag; a temperature curve by day of the year. These fields are kept in the save.
--   * The game's own "Weather Events" option (0 none, 1 balanced, 2 difficult) lets rain ruin goods left in the
--     open, thunder start fires and summer drought kill crops; a winter without firewood lets people freeze.
--     CORRECTED 2026-12-13, read from the game's decompiled program (research\redundancy_audit_2026-12-13\
--     D_work_trade_weather.md section 3), untested in play:
--       - Goods: only stacks OVER a building's storage limit lose anything (1 to 10 units a wet day, never more
--         than the overflow). On Balanced only every second rain is a "damaging" one; in the others the log line
--         is a warning and nothing is lost. Nothing within a store's limit is ever lost.
--       - Thunder: the game's spawnThunder is a FLASH and its sound near the camera, NOT a strike. It does nothing
--         unless the game's own thunderstorm switch is on and the rainfall is above 0.3. Only on Difficult, only in
--         a damaging rain, only after day 300 of a game, one flash in 50 sets a building on fire, and that building
--         is a random one of the whole map (another lord's too). On Balanced lightning never starts a fire. Each
--         call sets the game's own thunder timer again (8 to 14 seconds).
--       - Drought: decided at a month's start (days 183 to 241 of the year, little rain, 1 chance in 11), it lasts
--         exactly one month: at the next month start the game clears the flag, whoever set it. With Weather Events
--         at 0 the game never sets and never clears it. While the flag is on the game itself withers crops slot by
--         slot, ADDS 0.04 TO THE FOOD SPOILAGE RATE and makes fire spread more easily. For ponds only the picture
--         was found to change (a guess: visual only).
--       - The game's start-fire routine tests nothing about the building (built, flammable, whose, what kind): the
--         game's own callers test first. So does this plugin since 2026-12-13 (LEVERS.FIRE.may).
--   * Nothing more: no great storms, floods, gales, hail, hard frosts or bad years. (The reading found no effect of
--     rain, snow, wind or cold on work, walking, health or buildings beyond the above.)
--
-- What this adds: a level (off, harsh, brutal, extreme) and seven calamities fitted to the season: the great
-- thunderstorm, hail, the great gale, the deluge, drought and wildfire, the great frost, the late frost; and at
-- brutal and extreme the years of wrath (the Great Rains, the Year Without a Summer, the Long Winter, the Burning
-- Summer) that bend a whole year. Every calamity has an omen one to three days ahead that says what to prepare, an
-- arrival that shows in the sky, a toll that depends on how well the village was prepared and never passes the
-- level's caps, and an aftermath: village events only a calamity brings (a family burned out, the dead to bury, a
-- petition to the Crown) and letters from the other lords (aid, sympathy, gloating, a stricken neighbour who asks
-- to borrow). Calamities chain (a storm brings the flood), and at extreme something comes every season.
--
-- How it is built: through the game's own systems only, with the levers listed in LEVERS. Three are proven in this
-- game (a workplace's pause, a unit's walking pace, goods added to a store); the others have never been run, and
-- each waits for its own test step (weather_step), run once by hand right after a save, which records it in
-- data/weather_proven.lua (for every save: a fact about the game, not about one town). Until a lever is proven a
-- calamity does without it: it waits for the game's own weather to match (rain for a storm, snow or hard cold for
-- the frost, the game's own drought), tells of it, stops the work out of doors and changes the pace in the lanes.
-- Never touched: the manor, a well, the church, the last storehouse or granary, the retinue and soldiers.
--
-- What it keeps: data/weather.lua per map (the year's character, the next calamity, the one under way with its
-- toll so far, the history, which pauses are its own). It follows the save. What it changes only for a while
-- (pauses, pace, spoilage rates, the sky it holds, the drought flag it set) is put back when the calamity ends,
-- when the feature is switched off, and when another game is loaded.
--
-- The settings below: the comment on a setting's own line is shown to the player (the editor's Mod page, under "All
-- settings"), so it is in plain words; the reasons are here. HAILSTONES is weather_hail.lua, off since 2026-12-01:
-- its pour and fast-snow run on the task loop, the suspect of four crashes. SMOOTH_TASK: the same suspicion, see
-- smoothTo. REAL_GALE writes every frame, from the camera pawn's tick. The SHELTER_ settings: the reasons for 25 at a
-- time and for a day and a half are with the code ("shelter: people kept at home while it rages").

local CONFIG = {
    ENABLED = true,            -- false: every pause, pace and spoilage change this feature made is put back, and nothing more happens
    LEVEL = "harsh",           -- "off", "harsh" (1-2 calamities a year, light), "brutal" (3-4, severe), "extreme" (the end times)
    TELL = true,               -- omens, arrivals and tolls as messages (through the village events' message path)
    FREQUENCY = 1.0,           -- multiplies how often calamities come (inside the level's limits)
    MIN_PEOPLE = 20,           -- no new calamity in a settlement smaller than this
    GRACE_DAYS = -1,           -- game days from the start of a game before the first calamity (-1: the level's: a year, half a year, 30 days)
    MAX_BUILDINGS = -1,        -- most buildings one calamity may cost (-1: the level's: 1, 2, 5)
    MAX_DEATHS = -1,           -- most deaths one calamity may cause (-1: the level's: 1, 3, 8)
    MAX_FIELDS = -1,           -- most fields one calamity may cost (-1: the level's: 1, 2, 4)
    MAX_STORE_PCT = -1,        -- largest share of a store one calamity may take, in percent (-1: the level's: 10, 20, 40)
    -- the calamities
    THUNDERSTORM = true, HAILSTORM = true, GALE = true, FLOOD = true, DROUGHT = true, GREAT_FROST = true, LATE_FROST = true,
    YEARS_OF_WRATH = true,     -- whole years of bad weather (brutal: now and then; extreme: most years)
    -- the levers; each never-run one also waits for its test step (weather_status lists which)
    USE_PAUSE = true, USE_PACE = true, USE_WINDFALL = true,
    USE_SKY = true, USE_THUNDER = true, USE_FIRE = true, USE_STORES = true, USE_SPOIL = true, USE_DROUGHT = true,
    USE_CROPS = true, USE_COLLAPSE = true, USE_DEMOLISH = true, USE_DEATH = true, USE_LOG = true, USE_SHELTER = true,
    HAILSTONES = false,       -- Hail drops the mod's own hailstones in front of the camera. Off by default: it is suspected of crashing the game.
    REAL_GALE = true,          -- In storms the trees thrash harder than the game's own strongest wind.
    SMOOTH_TASK = false,      -- Finer smoothing of sky, light and wind. Off by default: it is suspected of crashing the game.
    GUSTS = true,             -- in a gale, storm, hail, flood or frost the wind swings between lulls and full blasts
    SKY_LEAD_DAYS = 0.4,      -- the sky starts turning this long (in game days) before a calamity breaks
    SKY_GATHER_RATE = 0.06,    -- How fast the sky turns before a calamity: the share of the remaining change made every 3 seconds.
    SKY_RAGE_RATE = 0.2,       -- How fast the sky turns while a calamity rages, and while it clears after: the share of the remaining change made every 3 seconds.
    SKY_CLEAR_DAYS = 0.4,      -- how long (game days) the sky is helped back to the game's own weather afterwards
    SHELTER_MIN_SEV = 2,      -- people run for home and stay there in a storm, hail, gale, flood or frost of at least this severity (1-3)
    SHELTER_PER_PASS = 25,     -- most people started for home at one time (every 3 seconds until all are on their way)
    SHELTER_TRIES = 3,         -- how often one person is started for home again when the order did not take or other work called them away, per calamity
    SHELTER_MAX_DAYS = 1.5,    -- longest one person is kept from work in one calamity, in game days; after that they go about their work again (0: no limit)
    AFTERMATH_MOOD = true,     -- After a calamity that killed someone or cost a building, the region's approval is a little lower for some weeks, and the approval list says why. It needs the mod's approval rows; without them nothing changes.
    USE_GAME_SETTING = true,
}
if Bridge.applySettings then Bridge.applySettings("weather", CONFIG) end   -- the player's own values from data/settings.lua

local FILE = Bridge.data .. "weather.lua"
local PROVEN_FILE = Bridge.data .. "weather_proven.lua"      -- game-wide, not a record: which levers have passed their test
local RUNTIME_FILE = Bridge.data .. "weather_runtime.lua"    -- game-wide: the item table's own spoilage rates while raised
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }

-- the player's language (Scripts\domesday_i18n.lua; texts in plugins\weather\lang\<code>.lua). Without the language
-- layer: English, {placeholders} filled. One local only (the main chunk is at Lua's 200-locals limit): tr(text, args)
-- translates; tr.lang(code, text) gives one language's words; tr.english() is the player's language English;
-- tr.list/tr.thing/tr.grouped/tr.CAUSE are added below, next to the English they stand for.
-- (named tr, not T: several functions below hold the village survey in a local T)
local tr = setmetatable({}, { __call = function(_, text, args)
    local D = Bridge.Domesday
    if D and type(D.t) == "function" then
        local ok, s = pcall(D.t, text, args, "weather")
        if ok and type(s) == "string" then return s end
    end
    local s = tostring(text or "")
    if type(args) ~= "table" then return s end
    return (s:gsub("{(%w+)}", function(k) local v = args[k]; if v == nil then return "{" .. k .. "}" end return tostring(v) end))
end })
function tr.lang(lang, text)
    local D = Bridge.Domesday
    if lang ~= "en_US" and D and type(D.tl) == "function" then
        local ok, s = pcall(D.tl, lang, text, nil, "weather")
        if ok and type(s) == "string" then return s end
    end
    return text
end
function tr.english()
    local D = Bridge.Domesday
    if not (D and type(D.lang) == "function") then return true end
    local ok, l = pcall(D.lang)
    return not ok or l == nil or l == "en_US"
end

Bridge.G.weather = Bridge.G.weather or {}
local S = Bridge.G.weather
S.ticks = S.ticks or 0
S.speed = S.speed or {}        -- unit path -> { base = the game's own Speed, wrote = what this feature set }
S.spoil = S.spoil or {}        -- item table row -> the game's own spoilageRate, while raised
S.broken = S.broken or {}      -- lever -> what went wrong (a call that threw: not tried again this session)
S.pulled = S.pulled or {}      -- lever -> calls made this session
S.watch = S.watch or {}        -- test steps watched for a while after they ran
S.alive0 = S.alive0 or {}      -- calamity -> the people alive when it began (for the frost's own dead)
S.sheltered = nil              -- (until 2026-12-13: who had been sent home once. Now S.shelter: who is held, see SH.state)

-- ---------------------------------------------------------------- the game's numbers
local WELLS = { [21] = true, [114] = true }
local STOREHOUSES = { [72] = true, [99] = true }
local GRANARIES = { [80] = true, [68] = true }
local HOUSES = { [3] = true, [8] = true, [60] = true, [484] = true }
local FIELD, MANOR = 5, 98
local WELL_RANGE = 8000        -- buildingStats "well" range: 80 m (fire fighting is fetched from wells)
local NEVER = {}               -- no calamity ever touches these
for _, t in ipairs({ 50, 57, 58, 81, 82, 83, 95, 98, 470, 471, 472, 474, 475, 476, 477, 478, 479, 480, 481, 482,   -- the manor
    21, 114, 34, 77, 120, 84,                                  -- wells, church, shrine
    5, 10, 13, 39, 40, 45, 53, 62, 73, 75, 85, 87, 88, 100, 102, 103, 104, 106, 107, 110, 111, 113, 115, 483 }) do NEVER[t] = true end
local OUTDOOR = {}             -- workplaces whose work is done out of doors (they stand down in a storm)
for _, t in ipairs({ 4, 14, 18, 31, 32, 35, 36, 42, 51, 59, 69, 76, 86, 89, 117, 118, 485 }) do OUTDOOR[t] = true end
local NAMES = { [3] = "house", [8] = "house", [60] = "house", [484] = "house", [4] = "logging camp", [6] = "trading post", [14] = "hunting camp",
    [18] = "sawpit", [25] = "smithy", [26] = "communal oven", [28] = "tannery", [31] = "sheep farm", [32] = "charcoal kilns", [33] = "weaver's",
    [35] = "quarry", [36] = "forager's hut", [37] = "tavern", [42] = "stone gatherers' camp", [43] = "bloomery", [51] = "apiary", [59] = "fisherman's hut",
    [61] = "malt house", [68] = "granary", [69] = "farmhouse", [72] = "storehouse", [74] = "livestock market", [76] = "willow plantation",
    [79] = "livestock trader", [80] = "granary", [86] = "forester's lodge", [89] = "woodcutter's lodge", [91] = "food stall", [92] = "firewood stall",
    [93] = "goods stall", [97] = "stable", [99] = "large storehouse", [108] = "clay furnace", [116] = "tavern", [117] = "stonemason's camp",
    [118] = "lime kiln", [119] = "construction yard", [121] = "dunghill", [122] = "stone-lined pit", [473] = "dyer's", [485] = "honey hunter's hut" }
local CROPS = { [1] = "wheat", [2] = "flax", [3] = "barley", [7] = "rye", [15] = "oats" }
-- ETaskType: work done in the open (lightning finds them), and work any feature may hold the pace of
local OUT_TASKS = { [3] = true, [10] = true, [11] = true, [12] = true, [18] = true, [23] = true, [31] = true, [46] = true, [56] = true, [57] = true, [62] = true, [66] = true, [67] = true }
local FIELD_TASKS = { [10] = true, [11] = true, [12] = true, [46] = true }
local WORK_TASKS = {}
for _, t in ipairs({ 3, 4, 5, 6, 7, 10, 11, 12, 18, 20, 22, 23, 25, 27, 28, 29, 31, 33, 40, 42, 46, 47, 48, 56, 57, 58, 60, 61, 62, 63, 65, 66, 67 }) do WORK_TASKS[t] = true end
local T_GOING_HOME = 53        -- ETaskType::Garrison, shown as "Going Home"
local ITEM_FIREWOOD = 216
local GRAIN = { 1, 299, 349, 165, 5 }   -- wheat, rye, oats, barley, flour: what a flood soaks
local SKY_HOLDABLE = { targetRaining = true, targetSnowing = true, snowTarget = true, targetCloudiness = true, windTarget = true }
local T_STATS = "/Game/NotStronghold/Data/buildingStats.buildingStats"
local T_ITEMS = "/Game/NotStronghold/Data/DT_Items.DT_Items"
local LOG_TABLES = { "/Game/Translation/HoodedHorse/DT_Translation_LogEntries.DT_Translation_LogEntries",
    "/Game/Translation/HoodedHorse/CombinedDataTables/CDT_AllMenus_Resources_Logs.CDT_AllMenus_Resources_Logs" }
local LOG_TEMPLATE = "fire_started"

-- ---------------------------------------------------------------- levels
-- perYear: calamities a year on average (years of wrath add more); gaps in game days; sev: severities drawn from;
-- caps per calamity; grace: days from the start of a game; chain: chance a calamity brings another; wrath: chance a
-- year is a year of wrath; kill: may the weather itself kill; houses: may houses and stores burn or lose roofs;
-- wait: days a calamity waits for the game's weather to match; omen: days of warning.
local LEVELS = {
    harsh = { title = "Harsh", perYear = 1.5, minGap = 90, maxGap = 300, sev = { 1, 1, 1, 2 }, buildings = 1, deaths = 1, fields = 1, store = 0.10,
        grace = 365, chain = 0.10, wrath = 0.0, kill = false, houses = false, wait = 12, omen = 3 },
    brutal = { title = "Brutal", perYear = 3.5, minGap = 45, maxGap = 140, sev = { 1, 2, 2, 3 }, buildings = 2, deaths = 3, fields = 2, store = 0.20,
        grace = 180, chain = 0.30, wrath = 0.20, kill = true, houses = true, wait = 10, omen = 2 },
    extreme = { title = "Extreme", perYear = 7.0, minGap = 15, maxGap = 75, sev = { 2, 3, 3 }, buildings = 5, deaths = 8, fields = 4, store = 0.40,
        grace = 30, chain = 0.60, wrath = 0.80, kill = true, houses = true, wait = 8, omen = 1 },
}

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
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
local function num(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) v = tonumber(v) or lo; if v < lo then return lo elseif v > hi then return hi end return v end
local function set(list) local t = {}; for _, v in ipairs(list) do t[v] = true end; return t end
-- FNV-1a with a final mix: the same words always give the same number, and words that differ in one letter do not
-- give neighbouring numbers
local function hash(s)
    s = tostring(s)
    local h = 2166136261
    for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
    h = h ~ (h >> 16); h = (h * 0x85EBCA6B) & 0xFFFFFFFF
    h = h ~ (h >> 13); h = (h * 0xC2B2AE35) & 0xFFFFFFFF
    return h ~ (h >> 16)
end
local function rnd(s) return hash(s) / 4294967296 end      -- 0 to 1
local function cap1(s) s = tostring(s or ""); return (s:gsub("^%l", string.upper)) end
local function listWords(t)
    if #t == 0 then return "" elseif #t == 1 then return t[1] end
    return table.concat(t, ", ", 1, #t - 1) .. " and " .. t[#t]
end
-- the same in the player's language ("{a}, {b}" and "{a} and {b}" in the language file)
function tr.list(t)
    if #t <= 1 or tr.english() then return listWords(t) end
    local s = t[1]
    for i = 2, #t - 1 do s = tr("{a}, {b}", { a = s, b = t[i] }) end
    return tr("{a} and {b}", { a = s, b = t[#t] })
end
local function note(text) Bridge.log("weather: " .. tostring(text)) end

local function ser(v) return Bridge.ser(v, "%.10g") end      -- the core's serializer (commands.lua), looked up when used
local function loadLua(path, name)
    local text = Bridge.readFile(path)
    if not text then return nil end
    local chunk = load(text, name, "t", {})
    if not chunk then return nil end
    local ok, t = pcall(chunk)
    return (ok and type(t) == "table") and t or nil
end

-- ---------------------------------------------------------------- calendar
local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local MONTH_NAMES = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
-- day of the year (1-365) -> month, day of the month
local function monthOf(yd)
    yd = ((math.floor(yd) - 1) % 365) + 1
    local m = 1
    while m < 12 and yd > MONTH_DAYS[m] do yd = yd - MONTH_DAYS[m]; m = m + 1 end
    return m, yd
end
-- K: { day0 = an absolute game day, yd0 = its day of the year, year0 = its year } -> day of the year, month, year of `day`
local function clockAt(K, day)
    local off = day - K.day0
    local yd = ((K.yd0 - 1 + off) % 365) + 1
    local year = K.year0 + math.floor((K.yd0 - 1 + off) / 365)
    local m = monthOf(yd)
    return yd, m, year
end
local function within(days)
    days = math.floor(days + 0.5)
    if days <= 0 then return tr("before the day is out") elseif days == 1 then return tr("within the day") end
    -- (each a whole text of its own: a text put together before it is translated cannot be found in the language files)
    if days == 2 then return tr("within two days") elseif days == 3 then return tr("within three days") end
    if days == 4 then return tr("within four days") elseif days == 5 then return tr("within five days") end
    return tr("within {n} days", { n = days })
end

-- ---------------------------------------------------------------- the calamities
-- months: weight by month; days: how long it rages by severity; pace: walking pace while it lasts (1: unchanged);
-- standDown: outdoor work stops; chain: what it may bring after it; hold: the sky it holds (lever SKY); match: is the
-- game's own weather already like this (without SKY a calamity waits for that).
local KIND_ORDER = { "thunder", "hail", "gale", "flood", "drought", "frost", "late_frost" }
local KINDS = {
    thunder = { switch = "THUNDERSTORM", title = "A great thunderstorm", what = "the great thunderstorm", omenTitle = "Thunder in the air", afterTitle = "After the storm",
        months = { [4] = 1, [5] = 1, [6] = 2, [7] = 2, [8] = 2, [9] = 1 }, days = { 0.5, 1, 1.5 }, pace = 1.10, standDown = true, chain = { "flood", "hail" },
        omen = "The air is close and heavy, the cattle will not settle, and the swallows fly low over the fields. A great storm is coming {when}.",
        arrive = "The storm has broken over the village. Lightning walks the hills and the rain comes down in sheets. Work out of doors has stopped.",
        -- (arriveGoesOn: the same without "Work out of doors has stopped", said when nothing is paused: USE_PAUSE off)
        arriveGoesOn = "The storm has broken over the village. Lightning walks the hills and the rain comes down in sheets.",
        passBy = "The storm broke over the hills to the north and passed us by.",
        hold = function(sev) return { targetRaining = 0.7 + 0.1 * sev, targetCloudiness = 1.0, windTarget = math.min(0.6, 0.3 + 0.1 * sev) } end,
        match = function(s) return num(s.raining) >= 0.25 or num(s.targetRaining) >= 0.5 end },
    hail = { switch = "HAILSTORM", title = "A hailstorm", what = "the hail", omenTitle = "A bruised sky", afterTitle = "After the hail",
        months = { [5] = 1, [6] = 2, [7] = 2, [8] = 1 }, days = { 0.3, 0.5, 0.8 }, pace = 1.15, standDown = true, chain = { "flood" },
        omen = "The western sky has turned the colour of a bruise, and the old men say hail. It may come {when}.",
        arrive = "Hail is coming down, stones the size of pigeons' eggs, hammering the thatch and the standing corn.",
        passBy = "The hail fell on the high moors and spared our fields.",
        -- the game has no hail. Tried 2026-12-01: snow mixed into the rain read as snow, not hail ("it looked like it
        -- was snowing"), so no snow. Hail is the heaviest rain the game has, on its hardest wind, under full cloud.
        -- What hail does leave that the game can show: the ground white with stones for a while (snowTarget, the
        -- lying snow), melted quickly after (SKY_NOW clears it with the rest of the sky).
        -- (the white ground and the falling mass are weather_hail.lua's keepFx while the stones are on; without
        -- them, the ground still whitens a little through snowTarget)
        hold = function(sev) return { targetRaining = 1.0, targetCloudiness = 1.0, windTarget = math.min(1.0, 0.7 + 0.1 * (sev or 1)),
            snowTarget = CONFIG.HAILSTONES and nil or (0.25 + 0.1 * (sev or 1)) } end,
        match = function(s) return num(s.raining) >= 0.2 or num(s.targetRaining) >= 0.4 end },
    gale = { switch = "GALE", title = "A great gale", what = "the great gale", omenTitle = "The wind is rising", afterTitle = "After the gale",
        months = { [10] = 1, [11] = 2, [12] = 2, [1] = 2, [2] = 1, [3] = 1 }, days = { 1, 1.5, 2 }, pace = 0.85, standDown = true, chain = { "flood", "frost" },
        omen = "The wind has backed into the north-west and the gulls have come inland. A great gale is coming {when}.",
        arrive = "The gale is on us. Trees are coming down in the woods and the thatch is lifting from the roofs. Work out of doors has stopped.",
        arriveGoesOn = "The gale is on us. Trees are coming down in the woods and the thatch is lifting from the roofs.",
        passBy = "The gale blew itself out before it reached us.",
        hold = function(sev) return { windTarget = math.min(1.0, 0.7 + 0.1 * sev), targetCloudiness = 0.85, targetRaining = 0.35 } end,
        match = function(s) return num(s.wind) >= 0.45 or num(s.windTarget) >= 0.5 end },
    flood = { switch = "FLOOD", title = "The deluge", what = "the flood", omenTitle = "The river is rising", afterTitle = "The waters go down",
        months = { [3] = 1, [4] = 2, [5] = 1, [9] = 1, [10] = 2, [11] = 1 }, days = { 2, 3.5, 5 }, pace = 0.8, standDown = true, chain = { "hail" },
        omen = "It has rained in the hills for a week, and the river is high and still rising. A flood is coming {when}.",
        arrive = "The deluge has come. The river is over its banks, the low ground is under water and the lanes are knee-deep in mud.",
        passBy = "The river crested a hand's breadth below its banks, and fell again.",
        hold = function() return { targetRaining = 1.0, targetCloudiness = 1.0, windTarget = 0.25 } end,
        match = function(s) return num(s.raining) >= 0.4 or num(s.targetRaining) >= 0.6 end },
    drought = { switch = "DROUGHT", title = "A great drought", what = "the drought", omenTitle = "No rain", afterTitle = "The rain returns",
        months = { [6] = 1, [7] = 2, [8] = 2 }, days = { 10, 16, 24 }, pace = 0.9, standDown = false, chain = { "thunder" },
        omen = "No rain worth the name has fallen for weeks and the brooks are failing. A great drought will set in {when}.",
        arrive = "The drought has the land by the throat. The ponds are shrinking, the corn is burning in the ear, and the thatch is as dry as tinder.",
        passBy = "Rain came at last, before the drought could take hold.",
        -- no snow either, and what lies melts: a drought forced into January kept the game's winter snow falling,
        -- "a drought while it is snowing ... is not a drought" (2026-12-01)
        hold = function() return { targetRaining = 0.0, targetCloudiness = 0.0, targetSnowing = 0.0, snowTarget = 0.0 } end,
        match = function(s) return s.isDrought == true or num(s.rainMeter) <= -14 end },
    frost = { switch = "GREAT_FROST", title = "The great frost", what = "the great frost", omenTitle = "A bitter cold coming", afterTitle = "The thaw",
        months = { [12] = 1, [1] = 2, [2] = 2 }, days = { 2, 4, 6 }, pace = 0.7, standDown = true, chain = { "frost", "gale" },
        omen = "The geese went south early and the ice on the troughs is thick at noon. A great frost is coming {when}.",
        arrive = "The great frost has come down on the village. Snow blows through every gap, and nobody goes out who can stay in.",
        passBy = "The cold turned back before it reached us.",
        hold = function(sev) return { targetSnowing = math.min(1, 0.6 + 0.13 * sev), snowTarget = math.min(1, 0.5 + 0.15 * sev), targetCloudiness = 1.0, windTarget = 0.5, targetRaining = 0.0 } end,
        match = function(s, temp) return num(s.snowing) >= 0.2 or num(s.targetSnowing) >= 0.3 or (temp ~= nil and temp <= -3) end },
    late_frost = { switch = "LATE_FROST", title = "A late frost", what = "the late frost", omenTitle = "A clear, still night", afterTitle = "After the frost",
        months = { [4] = 2, [5] = 1 }, days = { 0.5, 1, 1.5 }, pace = 1.0, standDown = false, chain = {},
        omen = "The wind has gone round to the east and the stars are very bright. A late frost may come {when} and take the young shoots.",
        arrive = "A hard frost came down in the night. The young corn is white with rime.",
        passBy = "A cloud came over in the night, and the frost never settled.",
        hold = function() return { targetSnowing = 0.15, snowTarget = 0.2, targetCloudiness = 0.1, targetRaining = 0.0 } end,
        match = function(s, temp) return num(s.snowing) > 0.05 or (temp ~= nil and temp <= 6 and num(s.cloudiness) <= 0.35) end },
}

-- Years of wrath: a whole year bent one way. weights multiply the calamities' weights, extra lets a calamity come in
-- months it otherwise would not, rate makes them come more often, ambient is what the sky does between calamities
-- (lever SKY; and SPOIL, DROUGHT where named) in the months it names.
local WRATH_ORDER = { "great_rains", "no_summer", "long_winter", "burning_summer" }
local WRATHS = {
    great_rains = { title = "The Great Rains", months = set({ 4, 5, 6, 7, 8, 9 }), announce = set({ 3, 4 }), rate = 1.4,
        weights = { flood = 3, hail = 2, thunder = 1.5, drought = 0 }, extra = { flood = set({ 3, 4, 5, 6, 7, 8, 9, 10 }) },
        ambient = function(m, day, seed)
            if m < 4 or m > 9 then return nil end
            return { sky = (hash(seed .. "|rain|" .. day) % 3 ~= 0) and { targetRaining = 0.45, targetCloudiness = 0.9 } or nil, spoil = m >= 6 and 1.3 or nil }
        end,
        omen = "It has rained since Candlemas, and the old men talk of the year the harvest rotted in the fields and the people ate the seed corn. This will be a year of the Great Rains. Keep the grain dry in the granary, look to the low fields, and do not count on the harvest." },
    no_summer = { title = "The Year Without a Summer", months = set({ 5, 6, 7, 8 }), announce = set({ 4, 5 }), rate = 1.3,
        weights = { late_frost = 3, hail = 2, thunder = 0.5, drought = 0, frost = 1 }, extra = { late_frost = set({ 5, 6, 7, 8 }), frost = set({ 6, 7 }) },
        ambient = function(m, day, seed)
            if m < 6 or m > 8 then return nil end
            return { sky = { targetCloudiness = 0.85, targetSnowing = (hash(seed .. "|snow|" .. day) % 3 == 0) and 0.25 or nil } }
        end,
        omen = "The sun rose red and dim all spring, as if through smoke, and the cuckoo has not been heard. The wise women say there will be no summer this year: frost in June and snow at harvest. Lay in food and firewood as if for a second winter." },
    long_winter = { title = "The Long Winter", months = set({ 1, 2, 3, 4 }), announce = set({ 1, 2 }), rate = 1.2,
        weights = { frost = 3, gale = 1.5 }, extra = { frost = set({ 1, 2, 3, 4 }), late_frost = set({ 5, 6 }) },
        ambient = function(m)
            if m ~= 3 and m ~= 4 then return nil end
            return { sky = { targetSnowing = 0.4, snowTarget = 0.4, targetCloudiness = 0.9 } }
        end,
        omen = "The oak leafed before the ash, the berries were thick on the holly, and the old shepherd says this winter will not let go. It will be a Long Winter, running deep into spring. Every house will need firewood until May." },
    burning_summer = { title = "The Burning Summer", months = set({ 5, 6, 7, 8, 9 }), announce = set({ 5, 6 }), rate = 1.3,
        weights = { drought = 4, thunder = 2, flood = 0, hail = 0.5 }, extra = { drought = set({ 5, 6, 7, 8, 9 }) }, longer = { drought = 1.5 },
        ambient = function(m)
            if m < 6 or m > 8 then return nil end
            return { sky = { targetRaining = 0.0, targetCloudiness = 0.0 }, drought = m >= 7 and 0.5 or nil }
        end,
        omen = "The spring rains never came and the wells are low already in May. This will be a Burning Summer: the ponds will shrink, the corn will wither, and the thatch will burn at a spark. Keep the wells close to the roofs." },
}

-- ---------------------------------------------------------------- the levers
-- proven: already used in this game by other features. use: the setting that switches it (USE_<name>).
local LEVERS = {
    PAUSE = { proven = true, about = "outdoor work stops: the workplace's own pause (stewardship's lever)" },
    PACE = { proven = true, about = "walking pace in the lanes (unit Speed, held and put back)" },
    WINDFALL = { proven = true, about = "wood from fallen trees added to a store" },
    LOGWORDS = { use = "LOG", about = "this feature's words in the game's log text tables" },
    LOG = { about = "a line in the game's own log, naming the dead and the cause" },
    SPOIL = { about = "food spoils faster while it lasts (the item table's rates, put back after)" },
    GAME_SETTING = { about = "the game's own Weather Events set to Difficult at brutal and extreme" },
    STORES = { about = "goods taken from the stores (firewood burned in the frost, grain soaked in the flood)" },
    SKY = { about = "the sky made to match: rain, snow, cloud and wind targets held while it rages" },
    DARK = { use = "SKY", about = "the sun's exposure lowered while a storm rages, so the day goes dark (put back after)" },
    GLOOM = { use = "SKY", about = "the game's fog thickened while a storm rages, to darken the day (put back after)" },
    SKY_NOW = { use = "SKY", about = "the sky's present rain, snow, cloud and wind brought to the held targets in minutes (the game alone takes days)" },
    DROUGHT = { about = "the game's own drought flag (the game then withers crops, spoils food faster and lets fire spread more easily by itself; it clears the flag at each month start and this feature sets it again)" },
    SHELTER = { about = "people out of doors run home and are kept there while it rages (the game's own Going Home, Go To Location, Delaying and Lazy tasks)" },
    THUNDER = { about = "the game's own thunder: a flash and its sound near the camera, only while the game's own thunderstorm is on and it rains hard; it is not a strike on a building (the fires of a storm are this feature's own, lever FIRE)" },
    FIRE = { about = "a building set on fire (the game's own fire, fire fighting and spread); only a finished building that the game itself calls flammable" },
    DEMOLISH = { about = "unfinished building work blown down (refunded)" },
    COLLAPSE = { about = "a roof falls in (the game's own collapse, which may crush a worker)" },
    CROPS = { about = "a field's standing crop lost (the ploughing is kept)" },
    DEATH = { about = "a villager killed by the weather" },
}
-- (2026-12-13) The game's start-fire routine tests nothing about the building it is called on; the game's own
-- callers first ask the building's isFlammable() and whether it is built (read from the game's decompiled program,
-- untested in play). So before every StartFire of ours: the building is finished (Data.constructed, read in survey)
-- and its own isFlammable() says true. A refusal is counted (weather_status, fireRefused) and no call is made.
-- isFlammable is a read-only function of the game's building class with a true/false answer (the header listing
-- and the object dump); it was never called by this pack before, so a call that fails refuses the fire too.
LEVERS.FIRE.may = function(e)
    local why = nil
    if type(e) ~= "table" or e.obj == nil then why = "gone"
    elseif e.built ~= true then why = "unfinished"
    else
        local ok, v = pcall(function() return e.obj:isFlammable() end)
        if not ok then why = "unreadable" elseif v ~= true then why = "notFlammable" end
    end
    if not why then return true end
    local R = type(S.fireRefused) == "table" and S.fireRefused or { unfinished = 0, notFlammable = 0, unreadable = 0, gone = 0 }
    S.fireRefused = R
    R[why] = (R[why] or 0) + 1
    R.last = why .. ": " .. tostring(type(e) == "table" and e.key or nil)
    return false, why
end
local LEVER_ORDER = { "PAUSE", "PACE", "WINDFALL", "LOGWORDS", "LOG", "SPOIL", "GAME_SETTING", "STORES", "SKY", "SKY_NOW", "DARK", "GLOOM", "DROUGHT", "SHELTER", "THUNDER", "FIRE", "DEMOLISH", "COLLAPSE", "CROPS", "DEATH" }
-- what each step of a toll needs
local ACT_LEVER = { strike = "THUNDER", fire = "FIRE", kill = "DEATH", flatten = "CROPS", drown_field = "CROPS", nip = "CROPS", unroof = "DEMOLISH",
    windfall = "WINDFALL", damp = "SPOIL", soak = "STORES", burn = "STORES", parch = "DROUGHT" }
local ACT_WORDS = { strike = "lightning flash", fire = "fire", kill = "death", flatten = "field flattened", drown_field = "low field drowned", nip = "young field frozen",
    unroof = "scaffolding or roof brought down", windfall = "windfall wood", damp = "damp stores", soak = "grain soaked", burn = "day of firewood burned", parch = "the game's own drought" }

local function loadProven()
    if not S.proven then S.proven = loadLua(PROVEN_FILE, "=weather_proven") or {} end
    return S.proven
end
local function saveProven()
    Bridge.atomicWrite(PROVEN_FILE, "-- weather: the never-run levers that have passed their test step in this game (for every save; written by mod_weather.lua)\nreturn " .. ser(S.proven or {}) .. "\n")
end
-- The levers proven on the developer's game (2026-11-30 and 12-01), shipped as a baseline so that a fresh install
-- on the SAME game build has them unlocked without repeating the tests (the player decided: "proven on"). On any
-- other build the baseline does not apply and each lever waits for its own test again.
local BASELINE = { build = "Steam build 26185246", version = "Version 0.8.117",
    levers = { LOGWORDS = true, LOG = true, SPOIL = true, GAME_SETTING = true, SKY = true, DROUGHT = true,
               THUNDER = true, COLLAPSE = true, DEATH = true, SHELTER = true,
               SKY_NOW = true, GLOOM = true, DARK = true } }      -- the sky's look, tested 2026-12-01 10:18-10:33
local function baselineApplies()
    -- (only a yes is kept: on a fresh install the core writes game_version.lua a moment after the first start)
    if S.baselineOk then return true end
    local v = loadLua(Bridge.data .. "game_version.lua", "=game_version")
    local text = type(v) == "table" and tostring(v.text or "") or ""
    if text:find(BASELINE.version, 1, true) and text:find(BASELINE.build, 1, true) then S.baselineOk = true end
    return S.baselineOk == true
end
local function proven(id)
    local lv = LEVERS[id]
    if not lv then return false end
    if lv.proven then return true end
    if type(loadProven()[id]) == "table" then return true end
    return BASELINE.levers[id] == true and baselineApplies()
end
local function switchedOn(id) local lv = LEVERS[id]; return lv ~= nil and CONFIG["USE_" .. (lv.use or id)] ~= false end
local function can(id) return switchedOn(id) and S.broken[id] == nil and proven(id) end
-- one call of a lever, guarded: a call that throws sets the lever aside for the rest of the session
local function pull(id, fn)
    if not can(id) then return false end
    local ok, res = pcall(fn)
    if not ok then
        S.broken[id] = tostring(res)
        note("lever " .. id .. " failed and is set aside until the game is restarted: " .. tostring(res))
        return false
    end
    S.pulled[id] = (S.pulled[id] or 0) + 1
    return true, res
end

-- ---------------------------------------------------------------- records (they follow the save)
local function data()
    if S.data then return S.data end
    local d = loadLua(FILE, "=weather") or {}
    d.levels = type(d.levels) == "table" and d.levels or {}
    S.data = d
    return d
end
local function save()
    if not S.data then return end
    Bridge.atomicWrite(FILE, "-- weather: the year, the calamity under way, what came before, and this feature's own pauses, per map (written by mod_weather.lua)\nreturn " .. ser(S.data) .. "\n")
    S.dirty = false
end
local function levelData(level)
    local d = data()
    level = level or Bridge.levelName()
    local D = d.levels[level]
    if type(D) ~= "table" then D = {}; d.levels[level] = D end
    for _, k in ipairs({ "history", "paused", "missing" }) do if type(D[k]) ~= "table" then D[k] = {} end end
    if type(D.seed) ~= "string" then D.seed = level .. "-" .. tostring(os.time()) .. "-" .. tostring(math.floor((os.clock() * 1000) % 1000)); S.dirty = true end
    return D
end
local function remember(D, day, text)
    D.history[#D.history + 1] = { day = day, text = text }
    while #D.history > 40 do table.remove(D.history, 1) end
    S.dirty = true
end

-- ---------------------------------------------------------------- the level and its caps
local function levelKey()
    if not CONFIG.ENABLED then return nil end
    local k = tostring(CONFIG.LEVEL or ""):lower()
    if LEVELS[k] then return k end
    return nil
end
local function graceOf(lv) return (tonumber(CONFIG.GRACE_DAYS) or -1) >= 0 and math.floor(CONFIG.GRACE_DAYS) or lv.grace end
local function capsOf(lv)
    local function pick(v, own) v = tonumber(v) or -1; if v >= 0 then return math.floor(v) end return own end
    local pct = tonumber(CONFIG.MAX_STORE_PCT) or -1
    return { buildings = pick(CONFIG.MAX_BUILDINGS, lv.buildings), deaths = pick(CONFIG.MAX_DEATHS, lv.deaths), fields = pick(CONFIG.MAX_FIELDS, lv.fields),
        store = pct >= 0 and clamp(pct / 100, 0, 1) or lv.store }
end
local function kindOn(kind) local K = KINDS[kind]; return K ~= nil and CONFIG[K.switch] ~= false end

-- ---------------------------------------------------------------- planning (plain Lua: the dry run uses the same functions)
local function wrathOfYear(lvKey, seed, year)
    local lv = LEVELS[lvKey]
    if not lv or lv.wrath <= 0 or CONFIG.YEARS_OF_WRATH == false then return nil end
    if rnd(seed .. "|wrath|" .. year) >= lv.wrath then return nil end
    -- the kind walks one, two or three places along the list each year, so two years running are never the same
    local n = #WRATH_ORDER
    local i = hash(seed .. "|wrathkind")
    for y = 1, math.min(math.max(1, math.floor(year)), 400) do i = i + 1 + hash(seed .. "|wrathstep|" .. y) % (n - 1) end
    return WRATH_ORDER[i % n + 1]
end
local function weightsAt(month, wrathId)
    local wr = wrathId and WRATHS[wrathId] or nil
    local list, total = {}, 0
    for _, k in ipairs(KIND_ORDER) do
        local w = KINDS[k].months[month] or 0
        if wr then
            if w == 0 and wr.extra[k] and wr.extra[k][month] then w = 1 end
            if wr.weights[k] then w = w * wr.weights[k] end
        end
        if not kindOn(k) then w = 0 end
        if w > 0 then list[#list + 1] = { k, w }; total = total + w end
    end
    return list, total
end
local function pickKind(seed, month, wrathId)
    local list, total = weightsAt(month, wrathId)
    if total <= 0 then return nil end
    local x = rnd(seed) * total
    for _, e in ipairs(list) do x = x - e[2]; if x < 0 then return e[1] end end
    return list[#list][1]
end
local function sevFor(lvKey, seed, kind, wrathId)
    local lv = LEVELS[lvKey]
    local s = lv.sev[hash(seed .. "|sev") % #lv.sev + 1]
    local wr = wrathId and WRATHS[wrathId] or nil
    if wr and (wr.weights[kind] or 1) > 1 then s = s + 1 end       -- what the year of wrath is about comes harder
    return math.floor(clamp(s, 1, 3))
end
local function durationOf(kind, sev, wrathId)
    local d = KINDS[kind].days[clamp(sev, 1, 3)]
    local wr = wrathId and WRATHS[wrathId] or nil
    if wr and wr.longer and wr.longer[kind] then d = d * wr.longer[kind] end
    return d
end
local function gapFor(lvKey, seed, wrathId)
    local lv = LEVELS[lvKey]
    local freq = clamp(tonumber(CONFIG.FREQUENCY) or 1, 0.1, 5)
    local rate = lv.perYear * freq * ((wrathId and WRATHS[wrathId].rate) or 1)
    local g = (365 / rate) * (0.5 + rnd(seed .. "|gap"))
    return math.floor(clamp(g, lv.minGap / freq, lv.maxGap / freq) + 0.5)
end
-- The next calamity after the absolute game day `from`: { day, kind, sev, wrath, level } (nil when every calamity is switched off)
local function planNext(lvKey, seed, from, K)
    local _, _, y0 = clockAt(K, from)
    local day = from + gapFor(lvKey, seed .. "|" .. from, wrathOfYear(lvKey, seed, y0))
    for _ = 1, 30 do
        local _, m, year = clockAt(K, day)
        local wr = wrathOfYear(lvKey, seed, year)
        local kind = pickKind(seed .. "|kind|" .. day, m, wr)
        if kind then return { day = day, kind = kind, sev = sevFor(lvKey, seed .. "|" .. day, kind, wr), wrath = wr, level = lvKey } end
        day = day + 15
    end
    return nil
end
-- What a calamity may bring after it (at extreme a chained one may chain once more)
local function chainAfter(lvKey, seed, c, endDay, K)
    local lv = LEVELS[lvKey]
    local depth = tonumber(c.depth) or 0
    if depth >= (lvKey == "extreme" and 2 or 1) then return nil end
    if rnd(seed .. "|chain|" .. c.kind .. c.day) >= lv.chain then return nil end
    local day = endDay + 2 + hash(seed .. "|chaingap|" .. c.day) % 7
    local _, m, year = clockAt(K, day)
    local wr = wrathOfYear(lvKey, seed, year)
    local list = weightsAt(m, wr)
    local fits = {}
    for _, k in ipairs(KINDS[c.kind].chain) do for _, e in ipairs(list) do if e[1] == k then fits[#fits + 1] = k end end end
    if #fits == 0 then return nil end
    local kind = fits[hash(seed .. "|chainkind|" .. c.day) % #fits + 1]
    local sev = math.max(1, (tonumber(c.sev) or 1) - (lvKey == "extreme" and 0 or 1))
    return { day = day, kind = kind, sev = sev, wrath = wr, level = lvKey, depth = depth + 1, after = c.kind }
end

-- The toll of one calamity as a list of steps, each at a share of its length. Counts only: what is hit is chosen
-- when the step comes, and the caps are kept then. prep: 0 (unprepared) to 1 (well prepared).
local function tollPlan(kind, sev, lv, prep, seed)
    local steps = {}
    local function add(at, act, extra)
        local s = { at = clamp(at, 0, 1), act = act }
        if extra then for k, v in pairs(extra) do s[k] = v end end
        steps[#steps + 1] = s
    end
    prep = clamp(prep or 0, 0, 1)
    local cut = 1 - 0.6 * prep
    if kind == "thunder" then
        local n = 2 * sev + ((lv.kill and sev == 3) and 1 or 0)
        for i = 1, n do
            local at = (i - 0.5) / n
            add(at, "strike")
            if rnd(seed .. "|fire|" .. i) < ({ 0.25, 0.4, 0.55 })[sev] * (1 - 0.7 * prep) then add(at + 0.01, "fire") end
            if lv.kill and rnd(seed .. "|kill|" .. i) < 0.12 * sev then add(at + 0.02, "kill", { cause = "struck" }) end
        end
    elseif kind == "hail" then
        local n = math.floor(sev * 0.9 * cut + rnd(seed .. "|hail"))
        if n < 1 and rnd(seed .. "|hail1") < 0.6 * cut then n = 1 end
        for i = 1, n do add(0.3 + 0.4 * i / (n + 1), "flatten") end
    elseif kind == "gale" then
        local n = (sev - 1) + (rnd(seed .. "|gale") < 0.5 and 1 or 0)
        for i = 1, n do add(0.2 + 0.6 * i / (n + 1), "unroof") end
        if lv.kill and sev >= 2 and rnd(seed .. "|tree") < 0.15 * sev then add(0.5, "kill", { cause = "tree" }) end
        add(0.99, "windfall")
    elseif kind == "flood" then
        add(0, "damp")
        add(0.5, "soak", { share = lv.store * sev / 3 * cut })
        local n = (sev - 1) + ((lv.title == "Extreme" and rnd(seed .. "|low") < 0.5) and 1 or 0)
        for i = 1, n do add(0.3 + 0.5 * i / (n + 1), "drown_field") end
        if lv.kill and rnd(seed .. "|drown") < 0.15 * sev then add(0.6, "kill", { cause = "drowned" }) end
    elseif kind == "drought" then
        add(0, "parch")
        local n = math.floor((sev - 1 + rnd(seed .. "|wild")) * (1 - 0.7 * prep) + 0.5)
        for i = 1, n do add(0.3 + 0.6 * i / (n + 1), "fire", { dry = true }) end
    elseif kind == "frost" then
        local days = math.max(1, math.floor(KINDS.frost.days[sev] + 0.5))
        for i = 1, days do add((i - 0.5) / days, "burn") end
        if lv.kill and rnd(seed .. "|frozen") < 0.2 * sev then add(0.7, "kill", { cause = "frozen" }) end
    elseif kind == "late_frost" then
        local n = math.max(1, math.floor(sev * cut + rnd(seed .. "|nip")))
        for i = 1, n do add(0.4 + 0.4 * i / (n + 1), "nip") end
    end
    table.sort(steps, function(a, b) return a.at < b.at end)
    return steps
end
local function planWords(steps)
    local count, order = {}, {}
    for _, st in ipairs(steps) do
        local key = st.act .. (st.cause and (":" .. st.cause) or "")
        if not count[key] then count[key] = 0; order[#order + 1] = key end
        count[key] = count[key] + 1
    end
    local bits = {}
    for _, key in ipairs(order) do
        local act, cause = key:match("^([^:]+):?(.*)$")
        bits[#bits + 1] = count[key] .. " x " .. (ACT_WORDS[act] or act) .. (cause ~= "" and (" (" .. cause .. ")") or "")
    end
    return #bits > 0 and table.concat(bits, ", ") or "no toll"
end

-- ---------------------------------------------------------------- reading the game
local function temperatureOf(tc)
    local ok, v = pcall(function() return tc.TemperatureCurve:GetFloatValue(tc.day) end)
    return (ok and type(v) == "number") and v or nil
end
local SKY_FIELDS = { "raining", "targetRaining", "snowing", "targetSnowing", "snowLevel", "snowTarget", "cloudiness", "targetCloudiness",
    "wind", "windTarget", "rainMeter", "isDrought", "droughtLevel", "wetness" }
local function skyOf(tc)
    local s = {}
    for _, k in ipairs(SKY_FIELDS) do local ok, v = pcall(function() return tc[k] end); if ok and (type(v) == "number" or type(v) == "boolean") then s[k] = v end end
    return s
end
-- the player, the settlement and the calendar, looked up fresh (nothing is kept)
local function world()
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    -- the weather component by its path, kept once found (FindFirstOf walks every object: see tcByPath)
    local tc = find(S.tcPath)
    if not tc then
        tc = FindFirstOf("TemporalComponent")
        if not valid(tc) then return nil end
        S.tcPath = pathOf(tc)
    end
    local regions, main, people = {}, nil, 0
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not r:IsValid() then return end
            local own = r.ownerPawn
            if valid(own) and own:GetFullName() == meName then
                local n = tonumber(r:getNumTotalPopulation()) or 0
                regions[#regions + 1] = r
                people = people + n
                if not main or n > main.n then main = { r = r, n = n } end
            end
        end)
    end
    if not main then return nil end
    local w = { me = me, meName = meName, tc = tc, regions = regions, region = main.r, people = people,
        day = math.floor(num(tc.daysTotal)), yd = math.floor(num(tc.day)), month = math.floor(num(tc.month)), year = math.floor(num(tc.Year)) }
    if w.month < 1 then w.month = monthOf(w.yd) end
    local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
    w.clock = (ok and type(t) == "number" and t >= w.day - 1) and t or w.day
    w.temp = temperatureOf(tc)
    pcall(function() w.regionName = w.region:GetFullName() end)
    return w
end
local function stockOf(region, item)
    local ok, v = pcall(function() return region:getStockOfGood(item, false, false) end)
    return ok and math.floor(num(v)) or 0
end
local function flammable(t)
    S.flam = S.flam or {}
    local v = S.flam[t]
    if v == nil then
        v = false
        pcall(function() local r = StaticFindObject(T_STATS):FindRow(tostring(t)); if r then v = r.flammable == true end end)
        S.flam[t] = v
    end
    return v
end
local function nameOf(e) return NAMES[e.t] or "building" end
local function fieldName(e) return "the " .. (CROPS[e.crop or 0] or "corn") .. " field" end
local function keyOf(t, x, y) return t .. "@" .. math.floor(x / 100 + 0.5) .. "," .. math.floor(y / 100 + 0.5) end

-- Every building of the player's, as plain values plus the object (the object is for this tick only: never kept).
local function survey(w)
    local T = { all = {}, wells = {}, stores = {}, granaries = {}, fields = {}, sites = {}, houses = 0, byKey = {}, regionName = w.regionName }
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not b:IsValid() then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == w.meName) then return end
            local t = math.floor(num(b.Data.bType))
            local loc = b:K2_GetActorLocation()
            local e = { obj = b, t = t, x = loc.X, y = loc.Y, z = loc.Z, key = keyOf(t, loc.X, loc.Y), built = b.Data.constructed ~= false,
                asleep = b.sleep == true, workers = math.floor(num(b.numActiveWorkerFamilies)), fire = b.onFire == true }
            T.all[#T.all + 1] = e
            T.byKey[e.key] = e
            if t == FIELD then
                e.crop = math.floor(num(b:getCropType())); e.sown = num(b.field_numSown); e.growth = num(b.Field_PlantedAvgGrowth)
                T.fields[#T.fields + 1] = e
            elseif not e.built then T.sites[#T.sites + 1] = e
            elseif WELLS[t] then T.wells[#T.wells + 1] = e
            elseif STOREHOUSES[t] or GRANARIES[t] then
                local reg = b.Region
                e.main = valid(reg) and reg:GetFullName() == w.regionName
                if STOREHOUSES[t] then T.stores[#T.stores + 1] = e else T.granaries[#T.granaries + 1] = e end
            elseif HOUSES[t] then
                T.houses = T.houses + 1
                -- (those of the main region apart: its firewood is what the frost's omen counts)
                local reg = b.Region
                if valid(reg) and reg:GetFullName() == w.regionName then T.housesMain = (T.housesMain or 0) + 1 end
            end
            if t == MANOR then T.manor = e end
        end)
    end
    for _, e in ipairs(T.all) do
        if e.built and e.t ~= FIELD and not NEVER[e.t] and flammable(e.t) then
            e.flam = true
            local best = math.huge
            for _, wl in ipairs(T.wells) do local d = (e.x - wl.x) ^ 2 + (e.y - wl.y) ^ 2; if d < best then best = d end end
            e.wellDist = math.sqrt(best)
            e.covered = e.wellDist <= WELL_RANGE
        end
    end
    T.actor = (T.manor and T.manor.obj) or (T.all[1] and T.all[1].obj) or nil
    return T
end
-- never hit by a calamity: see NEVER; the last storehouse and the last granary; at harsh no house or store at all
local function shielded(e, T, lv)
    if NEVER[e.t] then return true end
    if STOREHOUSES[e.t] and #T.stores <= 1 then return true end
    if GRANARIES[e.t] and #T.granaries <= 1 then return true end
    -- The last logging camp (type 4): timber is the root of all building, and a camp costs timber to rebuild. A test
    -- fire burned the player's only camp with 1 timber left (2026-12-01) and the town could not build anything.
    if e.t == 4 then
        local camps = 0
        for _, o in ipairs(T.all) do if o.t == 4 and o.built then camps = camps + 1 end end
        if camps <= 1 then return true end
    end
    if not lv.houses and (HOUSES[e.t] or STOREHOUSES[e.t] or GRANARIES[e.t]) then return true end
    return false
end

-- The settlement's villagers: family members of the player's regions. Never retainers or soldiers.
local function villagers(w)
    local list, seen, adults = {}, {}, {}
    for _, r in ipairs(w.regions) do
        pcall(function()
            local wf = r.workerFamilies
            for i = 1, #wf do
                pcall(function()
                    local members = wf[i].familyMembers
                    for j = 1, #members do
                        pcall(function()
                            local u = members[j]
                            if not valid(u) or u.dead == true then return end
                            local role = math.floor(num(u.currentUnitRole))
                            if role == 4 or role == 5 or math.floor(num(u.assignedUnitRole)) == 4 then return end
                            local key = pathOf(u)
                            if not key or seen[key] then return end
                            seen[key] = true
                            local tasks = u.Tasks
                            local p = { u = u, key = key, role = role, task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0, fam = math.floor(num(u.workerFamilyID)) }
                            list[#list + 1] = p
                            if role == 0 or role == 1 then adults[p.fam] = (adults[p.fam] or 0) + 1 end
                        end)
                    end
                end)
            end
        end)
    end
    for _, p in ipairs(list) do p.adultsInFamily = adults[p.fam] or 0 end
    return list
end
local function personName(u) local ok, n = pcall(function() return u.DisplayName:ToString() end); return (ok and n ~= "") and n or "a villager" end

-- How ready the village is for this calamity: { prep = 0..1, words = { ... } } (what the omen says to prepare)
local function readiness(w, T, kind, cal)
    local m = { prep = 0, words = {} }
    local function say(t) m.words[#m.words + 1] = t end
    if kind == "thunder" or kind == "drought" then
        local n, cov = 0, 0
        for _, e in ipairs(T.all) do if e.flam then n = n + 1; if e.covered then cov = cov + 1 end end end
        m.prep = n > 0 and cov / n or 1
        if #T.wells == 0 then say(tr("There is no well in the village: a fire, once started, will burn until it has nothing left."))
        elseif n > 0 and n - cov > 0 then say(tr("A well is within reach of {cov} of your {n} buildings that can burn; a fire in the other {k} would burn unchecked.", { cov = cov, n = n, k = n - cov }))
        elseif n > 0 then say(tr("Every building that can burn stands within reach of a well.")) end
        say(kind == "thunder" and tr("Keep the people close to home when it breaks.") or tr("A well near the thatch is the best defence against fire."))
    elseif kind == "frost" then
        local fw = stockOf(w.region, ITEM_FIREWOOD)
        local per = T.houses > 0 and fw / T.houses or fw
        m.prep = clamp(per / 12, 0, 1)
        m.firewood = fw
        -- what is said: the main region's firewood against the main region's houses (prep above stays on every
        -- house of the player's: a gameplay number, not changed)
        local houses = T.housesMain or T.houses
        local shown = houses > 0 and fw / houses or fw
        say(tr("The stores hold {fw} firewood for {houses} houses: {per} a house. Every hearth needs its fuel or people will freeze; a dozen a house would see us through.",
            { fw = fw, houses = houses, per = string.format("%.1f", shown) }))
    elseif kind == "flood" then
        m.prep = #T.granaries > 0 and 0.6 or 0
        -- (the soak takes no grain out of a granary, see take(); the damp still speeds spoiling everywhere, less with a granary)
        say(#T.granaries > 0 and tr("Grain in the granary keeps drier; what lies in the storehouse will rot in the damp.") or tr("There is no granary: the grain in the storehouse will rot in the damp."))
        local low = nil
        for _, f in ipairs(T.fields) do if f.sown > 0 and (not low or f.z < low.z) then low = f end end
        if low then say(tr("The lowest field, with its {crop}, may go under.", { crop = tr(CROPS[low.crop] or "crop") })) end
    elseif kind == "hail" then
        local standing, young = {}, {}
        for _, f in ipairs(T.fields) do
            if f.sown > 0 and f.growth >= 0.3 then standing[#standing + 1] = tr(CROPS[f.crop] or "corn")
            elseif f.sown > 0 and f.growth >= 0.1 then young[#young + 1] = tr(CROPS[f.crop] or "corn") end
        end
        m.prep = #T.fields > 0 and 1 - #standing / #T.fields or 1
        -- each crop named once, however many fields carry it (prep above counts the fields)
        for _, names in ipairs({ standing, young }) do
            local seen, i = {}, 1
            while i <= #names do
                if seen[names[i]] then table.remove(names, i) else seen[names[i]] = true; i = i + 1 end
            end
        end
        if #standing > 0 then say(tr("Still standing in the fields: {crops}. What is brought in before the hail comes cannot be lost.", { crops = tr.list(standing) }))
        elseif #young > 0 then say(tr("Only young shoots are up in the fields ({crops}); a great hail could shred even those.", { crops = tr.list(young) }))
        else say(tr("There is no standing crop for it to flatten.")) end
        say(tr("Anyone caught out of doors when it comes should run for home."))
    elseif kind == "late_frost" then
        -- in a Year Without a Summer the frost takes any sown field, grown or young (pickField's "nip")
        local any = cal ~= nil and cal.wrath == "no_summer"
        local young = 0
        for _, f in ipairs(T.fields) do if f.sown > 0 and (any or f.growth < 0.5) then young = young + 1 end end
        if any and young > 0 then
            say(young == 1 and tr("1 sown field lies open to it: in this summerless year a frost can kill grown corn as well as young shoots.")
                or tr("{n} sown fields lie open to it: in this summerless year a frost can kill grown corn as well as young shoots.", { n = young }))
        else
            say(young == 1 and tr("1 field has young shoots that a frost would kill.") or young > 1 and tr("{n} fields have young shoots that a frost would kill.", { n = young })
                or tr("Nothing young is growing in the fields for it to kill."))
        end
    elseif kind == "gale" then
        -- only the sites a gale can blow down (pickSite: never the manor, church or wells), and only while that
        -- lever can act (unproven, it does nothing to scaffolding)
        local n = 0
        if can("DEMOLISH") then for _, e in ipairs(T.sites) do if not NEVER[e.t] and e.t ~= FIELD then n = n + 1 end end end
        say(n == 1 and tr("1 building is still in scaffolding, and unfinished work will not stand a gale.")
            or n > 1 and tr("{n} buildings are still in scaffolding, and unfinished work will not stand a gale.", { n = n })
            or tr("Tie down the thatch and stack the wood."))
    end
    return m
end

-- ---------------------------------------------------------------- what the levers do
-- messages through the village events (proven path), and the game's log once proven
local function tell(title, text, urgent)
    S.lastTold = title
    if not CONFIG.TELL then return false end
    if type(Bridge.eventsTell) ~= "function" then S.tellProblem = "the village events feature is not running, so nothing is shown"; return false end
    local ok, shown, why = pcall(Bridge.eventsTell, title, text, urgent)
    if ok and shown then S.tellProblem = nil else S.tellProblem = tostring(why or shown or "the village events would not show it") end
    return ok and shown == true
end
local LOG_WORDS = {
    dd_wxlog_test = "The weather is watched (a test line from the Domesday mod).",
    dd_wxlog_omen = "Hard weather is coming.",
    dd_wxlog_thunder = "A great thunderstorm has broken!",
    dd_wxlog_hail = "Hail is hammering the village!",
    dd_wxlog_gale = "A great gale is blowing!",
    dd_wxlog_flood = "The river has burst its banks!",
    dd_wxlog_drought = "A great drought has the land by the throat!",
    dd_wxlog_frost = "The great frost has come!",
    dd_wxlog_late_frost = "A late frost has come down in the night!",
    dd_wxlog_over = "The weather has eased.",
    dd_wxlog_wrath = "A year of wrath has begun.",
    dd_wxlog_struck = "Struck by lightning",
    dd_wxlog_frozen = "Found frozen in the snow",
    dd_wxlog_drowned = "Drowned in the flood",
    dd_wxlog_tree = "Killed by a falling tree",
    dd_wxlog_crushed = "Crushed when a roof fell in",
}
-- the words of the log lines, in both tables the game reads them from (a row copied from fire_started, its texts set)
local function ensureLogWords()
    local n, tables = 0, 0
    for _, path in ipairs(LOG_TABLES) do
        local tt = find(path)
        if tt and tt:FindRow(LOG_TEMPLATE) then
            tables = tables + 1
            local have = {}
            tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 9) == "dd_wxlog_" then have[k] = true end end)
            for key, text in pairs(LOG_WORDS) do
                if not have[key] then tt:AddRow(key, tt:FindRow(LOG_TEMPLATE)); have[key] = true end
                local row = tt:FindRow(key)
                -- each language its own words (plugins\weather\lang); de_DE stands for all the others in the check
                if row and (row.en_US:ToString() ~= text or row.de_DE:ToString() ~= tr.lang("de_DE", text)) then
                    for _, lang in ipairs(LANGS) do row[lang] = tr.lang(lang, text) end; n = n + 1
                end
            end
        end
    end
    return n, tables
end
local function logLine(w, key, suffix, actor)
    if not (can("LOG") and can("LOGWORDS")) then return false end
    if S.logWordsWorld ~= w.meName then
        local ok, _, tables = pcall(ensureLogWords)
        if not ok or (tables or 0) == 0 then return false end
        S.logWordsWorld = w.meName
    end
    local pos = { X = 0.0, Y = 0.0, Z = 0.0 }
    if not valid(actor) then actor = nil end
    if actor then pcall(function() local l = actor:K2_GetActorLocation(); pos = { X = l.X, Y = l.Y, Z = l.Z } end) end
    if not actor then return false end
    local text = key .. (suffix and ("+: " .. suffix) or "")
    return pull("LOG", function() w.me:addLog(FName("pop"), text, "", 0, pos, actor) end)
end

-- walking pace, held the way animal_handling holds an ox: the game's own value is remembered per unit and put back
local EPS = 0.001
local function sane(v) return type(v) == "number" and v == v and v > 1 and v < 100 end
-- The game's own Speed of a unit now showing `cur` (m: what was remembered of it, or nil).
-- The game works Speed out afresh at every equip and unequip (goods in hand, a tool, a handcart, clothes): 15.625 x
-- the body item's row value (knowledge/game/inside-walking-speed.md, read from decompiled game code, untested). So a
-- value that is no longer the one written here is the game's own again, whatever it is, and the next look builds on
-- it (until 2026-12-13 a value outside half to twice the remembered one was taken for junk and written over: that
-- fought the game). Only something that is no walking pace at all falls back on the remembered value.
local function ownSpeed(cur, m)
    if m then
        if type(cur) == "number" and math.abs(cur - m.wrote) <= EPS then return m.base end     -- still ours
        if not sane(cur) then return m.base end
        return cur
    end
    if sane(cur) then return cur end
    return nil
end
local function setPace(u, key, factor)
    local cur = u.Speed
    local base = ownSpeed(cur, S.speed[key])
    if not base then S.speed[key] = nil; return false end
    local want = base * factor
    if type(cur) ~= "number" or math.abs(cur - want) > EPS then u.Speed = want; S.paceWrites = (S.paceWrites or 0) + 1 end
    S.speed[key] = { base = base, wrote = want }
    return true
end
-- Give the game's own pace back and forget the unit. The remembered value is written only while the field still
-- holds what was written here (or no walking pace at all); any other value is the game's own already (it reset the
-- unit at an equip or unequip) or another feature's, and is left as it is.
local function releasePace(u, key)
    local m = S.speed[key]
    if not m then return end
    local cur = u.Speed
    local ours = type(cur) == "number" and math.abs(cur - m.wrote) <= EPS
    if (ours or not sane(cur)) and sane(m.base) and (type(cur) ~= "number" or math.abs(cur - m.base) > EPS) then u.Speed = m.base end
    S.speed[key] = nil
end
local function releaseAllPace()
    for key in pairs(S.speed) do
        local u = find(key)
        if u then pcall(releasePace, u, key) end
        S.speed[key] = nil
    end
end
-- held by another feature: the ox drivers (animal_handling) and ranked workers on the job (workshop_expertise)
local function heldElsewhere(p)
    local ah = Bridge.G.animal_handling
    if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[p.key] then return true end
    local we = Bridge.G.workshop_expertise
    if type(we) == "table" and type(we.walk) == "table" then
        local ok, uid = pcall(function() return p.u.UniqueID end)
        if ok and uid ~= nil and we.walk[uid] then return true end
    end
    return false
end
-- (list: the villagers already read this tick, when the shelter pass shares them)
local function pace(w, factor, list)
    local n = 0
    for _, p in ipairs(list or villagers(w)) do
        if heldElsewhere(p) then
            S.speed[p.key] = nil                  -- another feature has this one now: ours is dropped without a write
        elseif WORK_TASKS[p.task] then
            if S.speed[p.key] then pcall(releasePace, p.u, p.key) end   -- at work: the workers' own pace belongs to workshop_expertise
        elseif pcall(setPace, p.u, p.key, factor) then n = n + 1 end
    end
    S.paceHeld = n
end

-- the item table's spoilage rates: raised while it lasts, the game's own kept (in memory and on disk) and put back
local function writeRuntime()
    if next(S.spoil) then Bridge.atomicWrite(RUNTIME_FILE, "-- weather: the item table's own spoilage rates while raised (put back on the next start)\nreturn " .. ser({ spoil = S.spoil }) .. "\n")
    else os.remove(RUNTIME_FILE) end
end
local function raiseSpoil(factor)
    local dt = find(T_ITEMS)
    if not dt then return 0 end
    if not S.spoilRows then
        local rows = {}
        dt:ForEachRow(function(name, row)
            local ok, v = pcall(function() return row.spoilageRate end)
            if ok and type(v) == "number" and v > 0 then rows[#rows + 1] = tostring(name) end
        end)
        S.spoilRows = rows
    end
    local n = 0
    for _, name in ipairs(S.spoilRows) do
        local row = dt:FindRow(name)
        if row then
            local cur = row.spoilageRate
            if S.spoil[name] == nil then S.spoil[name] = cur end
            local want = S.spoil[name] * factor
            if type(cur) ~= "number" or math.abs(cur - want) > 1e-6 then row.spoilageRate = want; n = n + 1 end
        end
    end
    S.spoilFactor = factor
    writeRuntime()
    return n
end
local function restoreSpoil()
    if next(S.spoil) == nil then return 0 end
    local dt = find(T_ITEMS)
    if not dt then return 0 end
    local n = 0
    for name, orig in pairs(S.spoil) do
        local row = dt:FindRow(name)
        if row and type(orig) == "number" then row.spoilageRate = orig; n = n + 1 end
    end
    S.spoil, S.spoilFactor, S.spoilWhy = {}, nil, nil
    writeRuntime()
    return n
end

-- the sky: each target written only when it has drifted from what is held
local function holdSky(tc, hold)
    local n = 0
    for f, v in pairs(hold or {}) do
        if SKY_HOLDABLE[f] then
            local ok, cur = pcall(function() return tc[f] end)
            if ok and type(cur) == "number" and math.abs(cur - v) > 0.01 then tc[f] = v; n = n + 1 end
        end
    end
    S.skyWrites = (S.skyWrites or 0) + n
    return n
end
-- the sky's present state hurried toward the held targets (SKY_NOW). The game eases its weather toward a target over
-- days (seen 2026-12-01: 1.2 game days took rain from 0.02 to 0.19 against a target of 0.55), so a calamity was over
-- before the sky had turned and the player saw "Hail is coming down!" under a light grey sky. Each call closes `rate`
-- of the gap on each of the four pairs; the game goes on easing from wherever it is left.
-- GLOOM: the fog level each kind brings at severity 3 (scaled down for lesser ones). Tested 2026-12-01: fog 0.6
-- alone is only "a very slight haze"; the darkness comes from DARK.
local GLOOM_OF = { thunder = 0.45, hail = 0.6, flood = 0.4, gale = 0.3, frost = 0.35 }
-- DARK: the share of the sun's usual exposure a kind leaves at severity 3 (lesser ones darken less). The sun is the
-- map's DirectionalLightActor_C; its globalExposure (2.4 on Foothills) is not rewritten by its blueprint: tested
-- 2026-12-01, 2.4 -> 1.2 held for 30 s and the player saw the day go darker, then back. (The game's own storm
-- switch, TemporalComponent.enableThunderstorm, was seen reset by the game within seconds of our write; its
-- storm_exposure acts only through lerpedStorm, which stayed 0. NOT CONFIRMED by the reading of the game's
-- decompiled program on 2026-12-13: there the switch is written at the day change (off in winter and when the rain
-- counter runs out), at a rain roll (set anew, on 1 time in 4) and at a drought's start (off); nothing was found
-- that resets it within seconds. The live observation stands until it is measured again with the day clock in
-- view; a likely cause is a day change soon after the write.)
-- Half (1.2) read as "evening time" to the player, who asked for darker: storms go past that.
local DARK_OF = { thunder = 0.35, hail = 0.4, flood = 0.5, gale = 0.6, frost = 0.7, late_frost = 0.9 }
local function sunActor()
    local a = FindFirstOf("DirectionalLightActor_C")
    if valid(a) and a:GetClass():GetFName():ToString() == "DirectionalLightActor_C" then return a end
    return nil
end
-- the real gale by kind, at severity 3 (lesser storms scale toward 1, the game's own windiest day): the trees' lean
-- (windLevel), how far gusts swing, and how much faster the sway runs. Gale 1.5 / 0.35 / 1.2 was approved in play
-- 2026-12-01 ("looks better ... I like the randomness of it"); a deeper lean bends trees evenly down the trunk.
local REAL_GALE_OF = {
    gale = { level = 1.5, gust = 0.35, boost = 1.2 },
    thunder = { level = 1.3, gust = 0.35, boost = 0.9 },
    hail = { level = 1.3, gust = 0.3, boost = 0.9 },
    flood = { level = 1.15, gust = 0.25, boost = 0.6 },
    frost = { level = 1.1, gust = 0.2, boost = 0.5 },
}
local SKY_NOW_PAIRS = { targetRaining = "raining", targetSnowing = "snowing", targetCloudiness = "cloudiness", windTarget = "wind", snowTarget = "snowLevel" }
-- Smoothing. Every write of the sky's present state, the wind and the light is a goal that the mod's 10-a-second task
-- loop walks to in small steps by the clock. Before, the weather tick jumped them every 3 s and the game eased them
-- back in between: "the trees in the background are seeing some kind of weird stuttering like a loop resetting ...
-- the changing of shades are too stark ... the shade of the entire forest changed kind of all at once" (2026-12-01,
-- in a great frost: the lying snow, which also whitens the trees, jumped 0.56 -> 0.86 -> 0.93 in two ticks).
-- Rates are units a second; a goal not renewed for 8 s is dropped and the game has the value back.
local SMOOTH_RATE = { raining = 0.12, snowing = 0.12, cloudiness = 0.10, wind = 0.35, snowLevel = 0.025, globalExposure = 0.12 }
S.smooth = type(S.smooth) == "table" and S.smooth or {}
local SMOOTH_VERSION = tostring(os.clock()) .. "/" .. tostring(math.random(1, 1e9))
S.smoothVersion = SMOOTH_VERSION
local function smoothStep()
    if S.smoothVersion ~= SMOOTH_VERSION then return true end        -- a newer copy of this file takes over
    local nowc = os.clock()
    local dt = clamp(nowc - (S.smoothLast or nowc), 0, 0.25)
    S.smoothLast = nowc
    local any, tc, sun = false, nil, nil
    for key, g in pairs(S.smooth) do
        if nowc - (g.at or 0) > 8 then
            S.smooth[key] = nil
        else
            any = true
            local obj = nil
            if g.obj == "sun" then sun = sun or sunActor(); obj = sun
            else if not tc then local t = FindFirstOf("TemporalComponent"); tc = valid(t) and t or false end; obj = tc or nil end
            if obj then
                pcall(function()
                    local cur = tonumber(obj[g.field])
                    if not cur then return end
                    local step, d = (g.perSec or 0.1) * dt, g.to - cur
                    if math.abs(d) <= step then
                        if math.abs(d) > 1e-4 then obj[g.field] = g.to end
                    else
                        obj[g.field] = cur + (d > 0 and step or -step)
                    end
                end)
            end
        end
    end
    if not any then return true end
    return false
end
-- SMOOTH_TASK = false (the default since 2026-12-01 12:29): no task; each weather tick (about 3 s) takes ONE small
-- step of at most perSec * 3 toward the goal. Four game crashes that day (11:20, 12:00, 12:09, 12:29) all came while
-- the mod's task loop was busy many times a second (hail pour, fast snow, baking, then this smoothing alone); that loop
-- runs from a UE4SS LoopAsync timer, Lua on a second thread beside the game thread's, and heavy use is the suspected
-- cause. The steps are capped so the forest does not jump the way it did (0.56 -> 0.86 in one tick).
local function smoothTo(obj, field, to, perSec)
    if type(to) ~= "number" then return end
    perSec = perSec or SMOOTH_RATE[field] or 0.1
    if CONFIG.SMOOTH_TASK then
        S.smooth[obj .. "." .. field] = { obj = obj, field = field, to = to, perSec = perSec, at = os.clock() }
        if not (Bridge.tasks and Bridge.tasks.weather_smooth) and Bridge.startTask then Bridge.startTask("weather_smooth", smoothStep) end
        return
    end
    local target = nil
    if obj == "sun" then target = sunActor() else local t = find(S.tcPath) or FindFirstOf("TemporalComponent"); target = valid(t) and t or nil end
    if not target then return end
    pcall(function()
        local cur = tonumber(target[field])
        if not cur then return end
        local step, d = perSec * 3, to - cur
        if math.abs(d) <= step then
            if math.abs(d) > 1e-4 then target[field] = to end
        else
            target[field] = cur + (d > 0 and step or -step)
        end
    end)
end
-- gusts: how far the wind swings below and above what is held, by kind (2026-12-01, the player: "not much variance in
-- the wind as you'd see in a severe storm"). Every 2 to 4 ticks a new gust or lull is chosen; one in four is a full blast.
local GUST_OF = { gale = 0.45, thunder = 0.4, hail = 0.35, flood = 0.2, frost = 0.2 }
local function gust(tc, cal, base)
    local amp = (GUST_OF[cal.kind] or 0) * math.min(1, (tonumber(cal.sev) or 1) / 3 + 0.34)
    if amp <= 0 or type(base) ~= "number" then return end
    S.gust = type(S.gust) == "table" and S.gust or { left = 0, to = base }
    local g = S.gust
    if g.left <= 0 then
        g.to = (math.random() < 0.25) and 1.0 or clamp(base - amp + 2 * amp * math.random(), 0.05, 1.0)
        g.left = math.random(2, 4)
    end
    g.left = g.left - 1
    smoothTo("tc", "wind", g.to, SMOOTH_RATE.wind)
end
local function hurrySky(tc, hold, rate)
    local n = 0
    local scale = (tonumber(rate) or 0.2) / 0.2                      -- the gathering sky moves slower than a raging one
    for tf, v in pairs(hold or {}) do
        local cf = SKY_NOW_PAIRS[tf]
        if cf and type(v) == "number" then
            smoothTo("tc", cf, v, (SMOOTH_RATE[cf] or 0.1) * scale)
            n = n + 1
        end
    end
    S.skyNowWrites = (S.skyNowWrites or 0) + n
    return n
end
-- the game's own targets before a calamity took the sky, to give back when it ends
local function skyTargets(tc)
    local t = {}
    for tf in pairs(SKY_NOW_PAIRS) do local ok, v = pcall(function() return tc[tf] end); if ok and type(v) == "number" then t[tf] = v end end
    return t
end
-- the game's drought flag: what it was is kept in `rec` and put back when the reason ends
local function saneLevel(v) v = tonumber(v); if not v or v ~= v or v < 0 or v > 10 then return 0 end; return v end
local function holdDrought(tc, rec, level)
    if not rec.droughtWas then rec.droughtWas = { on = tc.isDrought == true, level = saneLevel(tc.droughtLevel) }; S.dirty = true end
    if tc.isDrought ~= true then tc.isDrought = true end
    if not (saneLevel(tc.droughtLevel) >= level) then tc.droughtLevel = level end
end
local function releaseDrought(tc, rec)
    local was = rec and rec.droughtWas
    if not was then return end
    if not was.on then tc.isDrought = false; tc.droughtLevel = saneLevel(was.level) end
    rec.droughtWas = nil
    S.dirty = true
end

-- goods out of the stores with the game's own consumeGood, from the store of the main region holding the most
-- (noGranary: never a granary, for the flood's soak: the omen says grain in the granary keeps drier)
local function holderOf(T, item, noGranary)
    local best, most = nil, 0
    for _, list in ipairs(noGranary and { T.stores } or { T.stores, T.granaries }) do
        for _, e in ipairs(list) do
            if e.main then
                pcall(function()
                    local inv = e.obj.Inventory
                    for i = 1, #inv do
                        local g = inv[i]
                        if math.floor(num(g.Type)) == item and num(g.amt) > most then most = num(g.amt); best = e end
                    end
                end)
            end
        end
    end
    -- None in a store or granary: firewood often stays where it was chopped (the player saw this 2026-12-01).
    -- Then any building of the main region that holds the item.
    if not best then
        for _, e in ipairs(T.all) do
            pcall(function()
                if noGranary and GRANARIES[e.t] then return end
                local reg = e.obj.Region
                if not (valid(reg) and reg:GetFullName() == T.regionName) then return end
                local inv = e.obj.Inventory
                for i = 1, #inv do
                    local g = inv[i]
                    if math.floor(num(g.Type)) == item and num(g.amt) > most then most = num(g.amt); best = e end
                end
            end)
        end
    end
    return best, most
end
local function take(w, T, item, n, noGranary)
    n = math.floor(n)
    if n <= 0 then return 0 end
    local holder, most = holderOf(T, item, noGranary)
    if not holder then return 0 end
    local before = stockOf(w.region, item)
    n = math.min(n, before)
    if noGranary then n = math.min(n, math.floor(most)) end           -- no more than that store itself holds
    if n <= 0 then return 0 end
    local ok = pull("STORES", function() w.region:consumeGood(item, n, holder.obj, false, false, false) end)
    if not ok then return 0 end
    return math.max(0, before - stockOf(w.region, item))
end

-- outdoor work stands down: only awake workplaces are paused, only this feature's own pauses are ever woken, and a
-- workplace the player wakes during the calamity is left alone (stewardship's rule)
local function standDown(w, D, cal, T)
    cal.woke = type(cal.woke) == "table" and cal.woke or {}
    for _, e in ipairs(T.all) do
        if OUTDOOR[e.t] and e.built then
            local mine = D.paused[e.key] ~= nil
            if mine and not e.asleep then
                D.paused[e.key] = nil; cal.woke[e.key] = true; S.dirty = true
            elseif not mine and not e.asleep and e.workers > 0 and not cal.woke[e.key] then
                local okc, cs = pcall(function() return e.obj:canSleep() end)
                if okc and cs == true and pull("PAUSE", function() e.obj:setSleep(true) end) then
                    D.paused[e.key] = { t = e.t, day = w.day }
                    cal.toll.paused[e.key] = nameOf(e)
                    S.dirty = true
                end
            end
        end
    end
end
-- wake this feature's own pauses; one that cannot be found is forgotten only after three looks in a row
local function wakeOwn(w, D, T)
    if next(D.paused) == nil then return end
    T = T or survey(w)
    for key in pairs(D.paused) do
        local e = T.byKey[key]
        if e then
            if e.asleep then pcall(function() e.obj:setSleep(false) end) end
            D.paused[key], D.missing[key] = nil, nil
        else
            D.missing[key] = (tonumber(D.missing[key]) or 0) + 1
            if D.missing[key] >= 3 then D.paused[key], D.missing[key] = nil, nil end
        end
        S.dirty = true
    end
end

-- ---------------------------------------------------------------- shelter: people kept at home while it rages
-- 2026-12-01, the player: "villagers should take shelter in exceptionally bad weather". 2026-12-13: "does not work
-- properly". Until then a person was sent home once and nothing kept them there: the game handed out work again and
-- they walked back out into the storm (12 people every 15 seconds, at most 3 times each, in a calamity that lasts
-- 20 seconds to 4 minutes of play: a game day is 40 seconds at normal speed).
--
-- Now sheltering is a state, held for as long as the calamity rages, the way the Village Festivals mod leads its
-- people (knowledge/techniques/leading-villagers-with-settask.md): the game undoes almost every order within
-- seconds, so no order is trusted to last. Each person's first task is looked at on every weather tick (3 s) and set
-- again when the game has replaced it.
--   "go"    on the way: Going Home (53) copied from a housemate already on it; else the "kick": Delaying (19) at
--           the person's own place and, half a second later, Go To Location (17) to the house (a 17 given over a
--           running or finished 17 starts no path search). A 17 of ours found without a path is kicked again.
--   "held"  at home: within ARRIVE_M of the house (a radius: the game ends a path short of the spot). Delaying at
--           the person's own place, given again whenever the game has put idling or outdoor work in its place.
--   "away"  the game gave them indoor work (carrying to the market, a craft, a stall). That is not fought. Found
--           idle or at outdoor work again, they are held or walked home again.
--   let go: Delaying at the own place and the label cleared (the game then hands out work); whoever still stands in
--           Delaying 15 s later gets a Lazy task (30), the game's idle state from which it gives work. One function,
--           SH.release, for every way out; safe to call twice.
-- Never taken or held: retainers and soldiers (villagers() leaves them out); anyone called to arms, fighting,
-- fleeing or fetching arms; anyone another feature leads (SH.elsewhere); anyone with something in the hand or on the
-- back (goods, a tool, a bucket, a cart: taken like that they keep it); the ploughman with his ox or plough; anyone
-- already at home by the game's own doing (going home, eating, warming up); and nobody at all while a building of
-- the village burns: then everyone is let go at once, to fight it, and taken in again when the fire is out.
-- Sons and daughters are taken like their parents (they work and walk as they do; the old code sent them too).
-- So that the village does not starve: only from SHELTER_MIN_SEV up, only while it rages, indoor work is never taken
-- from anybody, and nobody is kept longer than SHELTER_MAX_DAYS in one calamity, counted from when they were first
-- taken. A day and a half (a minute of play at normal speed) covers every thunderstorm and hailstorm whole and most
-- of a gale; in a flood or a great frost (3 to 6 days) it is the first day and a half, after which stalls, fuel and
-- building go on (a frost in which nobody carries fuel kills).
-- How many at a time: SHELTER_PER_PASS people are started for home in one pass, 25 by default: the most the Village
-- Festivals mod leads at once, so the largest batch of walk orders this game has been shown to take in one step.
-- The passes come on every tick (3 s) while people are still waiting their turn, then on every second tick (the
-- one on which the pace reads the villagers anyway): a town of 200 is on its way in under half a minute. Delaying
-- orders (no path is searched for them) have a cap of their own, REHOLD a pass, handed round in turn.
-- The game calls: unit:setTask with types 53, 17, 19 and 30, and unit.taskLabelOverride. Every order that takes or
-- holds goes through pull("SHELTER"). Letting go is not behind the switch (a switch turned off must not leave
-- anybody standing); after a setTask that threw it only clears the label.
-- Read from the decompiled game code on 2026-12-13 (knowledge/game/inside-settask.md; untested live), and kept to
-- here: a setTask over a task the person already has clears taskLabelOverride, so every label is set AFTER its
-- order, also after the second half of the kick; ID is -1 on every task built here (it is a field-work slot number);
-- a task to (0, 0, 0) is ended by the game at once, so no order is given to a place that reads as zeros
-- (SH.nowhere); a Delaying never holds longer than about 4 of the game's time units, which is why the hold is given
-- again on every look. The game's own way indoors is Garrison (53) with the house as targetBuilding: built by hand
-- it is a THIRD way home, for the watched test step only (SH.garrison, how = "garrison"), not for the storm.
-- The mark for other features: Bridge.G.taken[<the unit's path>] = "weather" while a person is on the way or held
-- (the key animal_handling's mem uses). Other owners' entries there are respected (SH.elsewhere).
-- (one table, not locals: the main chunk is near Lua's 200-locals limit)
local SH = { K = {
    ARRIVE_M = 15,                 -- this close to the house: at home
    DRIFT_M = 25,                  -- a held person found idle farther from the house than this is walked home again
    KICK_MS = 500,                 -- between the Delaying and the Go To Location of one walk order (the other mod: 0.45 s; 0.1 s was too short)
    NOPATH_S = 2,                  -- a Go To Location still without a path this long after it was given is given again
    RESEND_S = 9,                  -- at least this long between two walk orders to one person
    REHOLD = 60,                   -- most Delaying orders in one pass
    LAZY_S = 15, LAZY_KICKS = 2,   -- after letting go: still in Delaying this much later: a Lazy task; looked at twice
    TEST_S = 180,                  -- the watched test person is let go by itself after this long
    GARRISON_S = 300,              -- the garrison test (how = "garrison") is watched this long at most; nothing is ordered in that time
    RUBBLE = 75,                   -- EBuildingType::Rubble: the game refuses to put anybody inside (as it does a burning house)
    CHILDREN = true,               -- sons and daughters are taken too
    LABELS = true,                 -- the label on the villager while on the way and while held
    GO_LABEL = "task_run_to_shelter", HOME_LABEL = "task_restingAtHome",    -- the game's own labels: "Runs to shelter", "Resting at Home"
    NOT_TASK = { [10] = true, [46] = true },                               -- ploughing with the ox, ploughing by hand: never taken
    HOME_TASK = { [13] = true, [14] = true, [53] = true, [54] = true },    -- eating or warming up at home, going home, coming out: the game's own
    ARMS_TASK = set({ 24, 34, 35, 36, 37, 38, 39, 45, 50, 51, 55, 59 }),   -- fighting, drill, retreat, flight, fetching arms, rally, mounting
    FIRE_TASK = 49,                                                        -- fighting a fire
} }
function SH.now() return os.clock() end
-- S.shelter = { cal (the calamity's id), recs = { [unit path] = rec }, order = { unit path ... } (in the order taken),
--   n (people taken in this calamity), more (people were left waiting by the last pass), fire (a building burns:
--   true / false / nil not looked yet), later = { [unit path] = { at, n } } (let go: looked at again), gen (walk
--   orders waiting for their second half belong to one gen), test (the watched test person's rec), failed }
-- rec = { key, st ("go" | "held" | "away" | nil: not ours now), out (why they are not taken again in this calamity),
--   why, how ("home" | "door" | "garrison": the test only), wait (the Go To Location is due then), at (the last
--   order), t0 (the game clock when first taken), hx, hy, hz (the house), d (metres from it), sends, kicks, holds,
--   counted, g (the garrison test's notes, SH.gwatch) }. This session only.
function SH.state()
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.recs) ~= "table" then
        sh = { recs = {}, order = {}, later = {}, n = 0, gen = 0, sweep = true }
        S.shelter = sh
    end
    if type(sh.order) ~= "table" then sh.order = {} end
    if type(sh.later) ~= "table" then sh.later = {} end
    return sh
end
function SH.classes()
    SH.UNIT, SH.BM = classOf("/Script/ManorLords.SMUnit"), classOf("/Script/ManorLords.SMBuildingMaster")
    return SH.UNIT ~= nil and SH.BM ~= nil
end
function SH.unit(key)
    local u = find(key)
    if u and isA(u, SH.UNIT) then return u end
    return nil
end
-- a task at a point, in the shape of the game's own Go To Location seen live (the village events' Walk.pointTask,
-- used when that feature runs; the same shape here, so that sheltering does not need it)
function SH.task(kind, x, y, z)
    local W = Bridge.eventsWalk
    if type(W) == "table" and type(W.pointTask) == "function" then
        local ok, t = pcall(W.pointTask, kind, x, y, z)
        if ok and type(t) == "table" then return t end
    end
    local function at() return { Pos = { X = x, Y = y, Z = z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } } end
    return { Type = kind, TargetLocation = at(), finalLocation = at(), targetEntityLocation = { X = x, Y = y, Z = z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
end
-- no place at all: a position that could not be read comes out as zeros here, and the game ends a task whose
-- TargetLocation is (0, 0, 0) at once (inside-settask.md). No order is given to such a place.
function SH.nowhere(x, y, z) return type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0 and (tonumber(z) or 0) == 0) end
-- The game's own way indoors, built by hand: a Garrison task (53, shown as "Going Home") with the house as
-- targetBuilding and the house's own place as TargetLocation. UNTESTED LIVE: the shape is read from the decompiled
-- game code (knowledge/game/inside-settask.md), not from play. As read: the game walks the person there, hides them
-- inside for about 10 of its time units (longer while the region is under attack) and takes them out by itself
-- (Ungarrison, 54); it refuses a house that is rubble or on fire; if the point lies outside the task's arrival
-- radius the person stands at the door ("Garrison Failed"). Used by the watched test step only (SH.test, how =
-- "garrison"); the storm's own shelter keeps to the copy of a housemate's task and to the kick.
function SH.garrison(home, x, y, z)
    local function at() return { Pos = { X = x, Y = y, Z = z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } } end
    return { Type = T_GOING_HOME, TargetLocation = at(), finalLocation = at(), targetEntityLocation = { X = x, Y = y, Z = z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false, targetBuilding = home }
end
-- why the game would not put anybody into this house (nil: nothing against it). Field reads only.
function SH.houseBad(h)
    local why = "the house could not be read"
    pcall(function()
        local d = h.Data
        if h.onFire == true then why = "the house is on fire"
        elseif math.floor(num(d.bType)) == SH.K.RUBBLE then why = "the house is rubble"
        elseif d.constructed == false then why = "the house is not built yet"
        else why = nil end
    end)
    return why
end
-- a copy of the Going Home task somebody of the same house is already on (the first proven way home, 2026-12-01)
function SH.copy(t)
    local function pt(p) return { Pos = { X = p.Pos.X, Y = p.Pos.Y, Z = p.Pos.Z }, floor = math.floor(num(p.floor)), Rotation = { Pitch = p.Rotation.Pitch, Yaw = p.Rotation.Yaw, Roll = p.Rotation.Roll } } end
    local e = t.targetEntityLocation
    local task = { Type = T_GOING_HOME, TargetLocation = pt(t.TargetLocation), finalLocation = pt(t.finalLocation), targetEntityLocation = { X = e.X, Y = e.Y, Z = e.Z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
    if isA(t.targetBuilding, SH.BM) then task.targetBuilding = t.targetBuilding end
    if isA(t.finalBuilding, SH.BM) then task.finalBuilding = t.finalBuilding end
    return task
end
-- the Going Home tasks under way now, by house
function SH.homes(list)
    local byHome = {}
    for _, p in ipairs(list) do
        if p.task == T_GOING_HOME and isA(p.u, SH.UNIT) then
            pcall(function() local t = p.u.Tasks[1]; local hb = t.targetBuilding; if isA(hb, SH.BM) then byHome[hb:GetFullName()] = t end end)
        end
    end
    return byHome
end
-- what a person is doing, as plain values (nil: could not be read)
function SH.read(u)
    local r = nil
    pcall(function()
        local ts = u.Tasks
        r = { task = #ts > 0 and math.floor(num(ts[1].Type)) or 0, dead = u.dead == true, rallied = u.isBeingRallied == true }
    end)
    return r
end
function SH.pos(u)
    local x, y, z = nil, nil, nil
    pcall(function() local p = u.realPos; x, y, z = num(p.X), num(p.Y), num(p.Z) end)
    return x, y, z
end
-- may this person be taken: not called up, nothing in the hand or on the back, a house to go to. Plain values:
-- { x, y, z (where they stand), hx, hy, hz (the house), home (its name) }, or nil
function SH.person(u)
    local c = nil
    pcall(function()
        if u.dead == true or u.isBeingRallied == true then return end
        if #u.Inventory > 0 or math.floor(num(u.locomotionStance)) ~= 0 then return end
        local h = u.Home
        if not isA(h, SH.BM) then return end
        local l = h:K2_GetActorLocation()
        local p = u.realPos
        c = { x = num(p.X), y = num(p.Y), z = num(p.Z), hx = num(l.X), hy = num(l.Y), hz = num(l.Z), home = h:GetFullName() }
    end)
    -- (a place that reads as zeros is no place: such a person is not taken at all)
    if c and (SH.nowhere(c.x, c.y, c.z) or SH.nowhere(c.hx, c.hy, c.hz)) then return nil end
    return c
end
-- out of doors with nothing that must be finished: no task, idling, or outdoor work that is not ploughing
function SH.outside(task) return (OUT_TASKS[task] or task == 30 or task == 0) and not SH.K.NOT_TASK[task] end
-- led by another feature: the shared mark, the village events' hunting party, the ox drivers, ranked workers
function SH.elsewhere(key, u)
    local tk = Bridge.G.taken
    if type(tk) == "table" and tk[key] ~= nil and tk[key] ~= "weather" then return true end
    local ev = Bridge.G.events
    if type(ev) == "table" and type(ev.partyHeld) == "table" and ev.partyHeld[key] then return true end
    return heldElsewhere({ key = key, u = u })
end
function SH.mark(key, on)
    if on then
        if type(Bridge.G.taken) ~= "table" then Bridge.G.taken = {} end
        Bridge.G.taken[key] = "weather"
    elseif type(Bridge.G.taken) == "table" and Bridge.G.taken[key] == "weather" then Bridge.G.taken[key] = nil end
end
function SH.label(u, name)
    if SH.K.LABELS == false then return end
    pcall(function() u.taskLabelOverride = FName(name or "None") end)
end
-- no label of anybody's on this person (a label left there is somebody's hold: not ours to end)
function SH.unlabelled(u)
    local s = nil
    pcall(function() s = u.taskLabelOverride:ToString() end)
    return s == nil or s == "" or s == "None"
end
function SH.labelIs(u, name)
    local s = nil
    pcall(function() s = u.taskLabelOverride:ToString() end)
    return s == name
end
function SH.any(testToo)
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.recs) ~= "table" then return false end
    for _, rec in pairs(sh.recs) do if rec.st then return true end end
    return testToo == true and type(sh.test) == "table" and sh.test.st ~= nil
end
-- B: what one pass may still order: { walk = people started for home, hold = Delaying orders }
-- Hold a person where they stand. "held", "wait" (no order left in this pass) or nil (the order was refused)
function SH.hold(sh, rec, u, x, y, z, B)
    if B.hold <= 0 then return "wait" end
    if SH.nowhere(x, y, z) then return nil end
    if not pull("SHELTER", function() u:setTask(SH.task(19, x, y, z)) end) then return nil end
    B.hold = B.hold - 1
    rec.st, rec.wait, rec.at, rec.holds = "held", nil, SH.now(), (rec.holds or 0) + 1
    sh.later[rec.key] = nil
    SH.mark(rec.key, true)
    SH.label(u, SH.K.HOME_LABEL)
    return "held"
end
-- Start a person for home: with a housemate's Going Home (t53) when there is one, else the kick. "sent", "wait",
-- "free" (started too often: let go for the rest of the calamity) or nil
function SH.send(sh, rec, u, x, y, z, B, t53, task)
    local K = SH.K
    if (rec.sends or 0) >= 1 + math.max(0, math.floor(tonumber(CONFIG.SHELTER_TRIES) or 3)) then
        return SH.free(sh, rec, u, task or -1, rec.how == "door" and (rec.kicks or 0) > 0 and "no way home was found" or "kept being called away", false)
    end
    if B.walk <= 0 then return "wait" end
    local now, how = SH.now(), nil
    if t53 then
        local okc, copy = pcall(SH.copy, t53)
        local tp = okc and copy.TargetLocation.Pos or nil
        if tp and not SH.nowhere(tp.X, tp.Y, tp.Z) and pull("SHELTER", function() u:setTask(copy) end) then how = "home" end
    end
    if not how then
        if SH.nowhere(x, y, z) or SH.nowhere(rec.hx, rec.hy, rec.hz) then return nil end
        if not pull("SHELTER", function() u:setTask(SH.task(19, x, y, z)) end) then return nil end
        how = "door"
        rec.wait = now + K.KICK_MS / 1000
        local key, gen = rec.key, sh.gen
        if Bridge.after then Bridge.after(K.KICK_MS, function() SH.go(key, gen) end) end      -- (the game thread's queue; without it the next pass gives the order)
    else rec.wait = nil end
    B.walk = B.walk - 1
    rec.st, rec.how, rec.at, rec.sends = "go", how, now, (rec.sends or 0) + 1
    sh.later[rec.key] = nil
    SH.mark(rec.key, true)
    SH.label(u, K.GO_LABEL)
    return "sent"
end
-- the second half of the kick: Go To Location to the house, half a second after the Delaying
function SH.go(key, gen)
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.recs) ~= "table" or sh.gen ~= gen then return end
    local rec = (type(sh.test) == "table" and sh.test.key == key) and sh.test or sh.recs[key]
    if not rec or rec.st ~= "go" or not rec.wait then return end
    rec.wait = nil
    if not SH.classes() then return end
    local u = SH.unit(key)
    local r = u and SH.read(u) or nil
    -- (given work, gone home or called up in that half second: the next pass decides)
    if not r or r.dead or r.rallied or not (r.task == 19 or r.task == 0 or r.task == 30) then return end
    if SH.nowhere(rec.hx, rec.hy, rec.hz) then return end           -- (the game would end a walk to (0, 0, 0) at once)
    rec.at = SH.now()
    -- the label again, after the order: this setTask goes over the Delaying of the kick, and the game clears the
    -- label whenever a task is put over another (until 2026-12-13 the walker lost "Runs to shelter" right here)
    if pull("SHELTER", function() u:setTask(SH.task(17, rec.hx, rec.hy, rec.hz)) end) then SH.label(u, SH.K.GO_LABEL) end
end
-- Stop leading one person. Delaying at their own place only where the first task is still ours (the Delaying of
-- the hold or the kick, or our Go To Location), so that nobody's real work is broken off; the label cleared; a look
-- LAZY_S later. again: they may be taken again in this calamity (a fire, a reload); else not.
function SH.free(sh, rec, u, task, why, again)
    local ours = rec.how ~= "garrison" and ((rec.st == "held" and task == 19) or (rec.st == "go" and (task == 19 or task == 17)))
    if u and ours and S.broken.SHELTER == nil then
        local x, y, z = SH.pos(u)
        if x then
            pcall(function() u:setTask(SH.task(19, x, y, z)) end)
            sh.later[rec.key] = { at = SH.now() + SH.K.LAZY_S, n = 0 }
        end
    end
    -- (the garrison test: only this feature's own label is cleared; one the game put on a person it took indoors is
    -- the game's, and no order was given that would need undoing)
    if u and (rec.how ~= "garrison" or SH.labelIs(u, SH.K.GO_LABEL)) then SH.label(u, nil) end
    SH.mark(rec.key, false)
    rec.st, rec.wait, rec.why = nil, nil, why
    if again then rec.sends, rec.kicks = 0, 0 else rec.out = why end
    return "free"
end
-- The garrison test's look, on every weather tick. NOTHING is ordered here: the game's own Garrison task is only
-- watched. Noted in rec.g, each with seconds since the order and game days: `left` when the task was no longer 53
-- (arrived, refused, or replaced by the game); `inside` when the person was then found at the house with no task
-- (the nearest thing to "indoors" Lua can read: the game's "inside this building" field is hidden; as read, the task
-- is finished on going in and the game's idle picker keeps the person there); `out` when that ended (a new task, or
-- gone from the house). The label is noted with each, as a second sign (the game sets "Resting at Home" on going
-- in; whether it lasts was not read). Ends the watch at `out`, when the task ended without the person being found
-- at the house, or after GARRISON_S. The eye is the real judge: is the villager gone from sight meanwhile?
function SH.gwatch(sh, rec, now, clock)
    local K, g = SH.K, rec.g
    local u = SH.unit(rec.key)
    if not u then return SH.drop(rec, "gone from the game") end
    local r = SH.read(u)
    if not r or r.dead then return SH.drop(rec, "gone from the village") end
    local x, y = SH.pos(u)
    local d = x and math.sqrt((x - rec.hx) ^ 2 + (y - rec.hy) ^ 2) / 100 or nil
    if d then rec.d = math.floor(d) end
    local points = nil
    pcall(function() points = #u.Path end)
    local function stamp()
        return { s = math.floor(now - g.t0), days = (type(clock) == "number" and type(g.c0) == "number") and (clock - g.c0) or nil, task = r.task, d = rec.d, points = points,
            label = SH.labelIs(u, K.HOME_LABEL) and K.HOME_LABEL or SH.labelIs(u, K.GO_LABEL) and K.GO_LABEL or "another or none" }
    end
    g.looks = (g.looks or 0) + 1
    local resting = r.task == 0 and d ~= nil and d <= K.ARRIVE_M
    if r.task == T_GOING_HOME and not g.left then
        g.on = stamp()                                               -- still on the task: on the way, or standing at the door
    elseif not g.left then
        g.left = stamp()
        if resting then g.inside = g.left end
    elseif g.inside and not resting then
        g.out = stamp()
    elseif not g.inside then
        if resting then g.inside = stamp() else g.missed = stamp() end
    end
    if g.inside and not g.out then rec.st = "held" end              -- (held by the game: shown as such; nothing is ordered)
    local why = g.out and "came out again" or g.missed and "the Going Home task ended, but they were not found indoors"
        or (now >= (tonumber(rec.untilT) or 0)) and "the watch's time was up" or nil
    if why then SH.free(sh, rec, u, r.task, why, false) end
end
-- the garrison test's notes in words (act = "look", weather_status)
function SH.gline(g)
    local function at(e) return e.s .. " s" .. (e.days and string.format(" (%.2f game days)", e.days) or "") end
    local function seen(e) return "task " .. tostring(e.task) .. ", " .. tostring(e.d or "?") .. " m from the house, path points " .. tostring(e.points or "?") .. ", label " .. tostring(e.label) end
    local bits = { "the Garrison task built by hand (UNTESTED way), " .. tostring(g.far or "?") .. " m from the house when given" }
    if not g.left then
        bits[#bits + 1] = g.on and ("still on it after " .. at(g.on) .. ": " .. seen(g.on)) or "not looked at yet"
    else
        bits[#bits + 1] = "the task ended after " .. at(g.left) .. ": " .. seen(g.left)
        if g.inside then
            bits[#bits + 1] = "WENT IN as far as can be read: at the house with no task after " .. at(g.inside) .. " (label " .. tostring(g.inside.label) .. ")"
            if g.out then
                bits[#bits + 1] = "CAME OUT after " .. at(g.out) .. ", " .. (g.out.s - g.inside.s) .. " s later"
                    .. ((g.out.days and g.inside.days) and string.format(" (%.2f game days)", g.out.days - g.inside.days) or "") .. ": " .. seen(g.out)
            else bits[#bits + 1] = "not out yet" end
        elseif g.missed then bits[#bits + 1] = "DID NOT GO IN as far as can be read: at the next look " .. seen(g.missed)
        else bits[#bits + 1] = "not found at the house with no task yet" end
    end
    return table.concat(bits, "; ")
end
-- no longer ours, without an order: gone from the game or from the village, or led by another feature
function SH.drop(rec, why)
    SH.mark(rec.key, false)
    rec.st, rec.wait, rec.why, rec.out = nil, nil, why, why
end
-- the game gave them work that is not ours to take away
function SH.away(rec, u, task)
    rec.st, rec.wait = "away", nil
    -- (for the report only: which task took them, and how often; a watched test on 2026-12-13 saw a held man 142 m
    -- from his house before he was turned round, and nothing said what work had called him)
    if task ~= nil then rec.awayTask, rec.aways = task, (rec.aways or 0) + 1 end
    SH.label(u, nil)
    SH.mark(rec.key, false)
    return "away"
end
-- the looks after letting go, also when no weather tick comes any more (the plugin stopped)
function SH.after()
    if not Bridge.after then return end
    local K = SH.K
    Bridge.after((K.LAZY_S + 1) * 1000, function() pcall(SH.later) end)
    Bridge.after((2 * K.LAZY_S + 2) * 1000, function() pcall(SH.later) end)
end
-- Let everyone go (testToo: the watched test person as well). Returns how many were let go; a second call finds nobody.
function SH.release(why, again, testToo)
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.recs) ~= "table" then return 0 end
    SH.state()
    SH.classes()
    local n = 0
    local function one(rec)
        if type(rec) ~= "table" or not rec.st then return end
        n = n + 1
        local ok = pcall(function()
            local u = SH.unit(rec.key)
            local r = u and SH.read(u) or nil
            SH.free(sh, rec, u, r and r.task or -1, why, again)
        end)
        if not ok then SH.drop(rec, why); if again then rec.out = nil end end
    end
    for _, key in ipairs(sh.order) do one(sh.recs[key]) end
    for _, rec in pairs(sh.recs) do one(rec) end                    -- (anyone the order list has lost)
    if testToo then one(sh.test) end
    sh.gen = (tonumber(sh.gen) or 0) + 1                            -- walk orders still waiting for their second half are dropped
    if n > 0 then
        sh.last = tostring(why) .. ": " .. n .. " let go"
        SH.after()
    end
    return n
end
-- the calamity is over (or another game was loaded): the records are forgotten. After a load nothing is ordered
-- by the old names (in the loaded game they may be other people); the loaded game is looked through once instead
-- (SH.sweep). At a calamity's end the looks still due and the test person stay.
function SH.forget(loaded)
    local old = type(S.shelter) == "table" and S.shelter or {}
    local sh = { recs = {}, order = {}, later = {}, n = 0, gen = (tonumber(old.gen) or 0) + 1 }
    if loaded then
        sh.sweep = true
        if type(Bridge.G.taken) == "table" then for k, v in pairs(Bridge.G.taken) do if v == "weather" then Bridge.G.taken[k] = nil end end end
    else
        sh.later = type(old.later) == "table" and old.later or {}
        sh.test, sh.clock, sh.pausedNow, sh.resumed, sh.last, sh.lazy, sh.sweep = old.test, old.clock, old.pausedNow, old.resumed, old.last, old.lazy, old.sweep
    end
    S.shelter = sh
    return sh
end
-- Whoever was let go and still stands in Delaying gets a Lazy task. Not somebody taken again since, not somebody
-- another feature leads or has put a label on.
function SH.later()
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.later) ~= "table" or next(sh.later) == nil then return end
    local K, now = SH.K, SH.now()
    if not SH.classes() then return end
    local due = {}
    for key, e in pairs(sh.later) do if now >= (tonumber(e.at) or 0) then due[#due + 1] = key end end
    for _, key in ipairs(due) do
        local e, keep = sh.later[key], false
        local rec = type(sh.recs) == "table" and sh.recs[key] or nil
        local led = (rec and rec.st) or (type(sh.test) == "table" and sh.test.key == key and sh.test.st)
        local u = SH.unit(key)
        if u and not led and S.broken.SHELTER == nil and not SH.elsewhere(key, u) then
            local r = SH.read(u)
            if r and not r.dead and r.task == 19 and SH.unlabelled(u) then
                local x, y, z = SH.pos(u)
                if x then
                    pcall(function() u:setTask(SH.task(30, x, y, z)) end)
                    e.n = (tonumber(e.n) or 0) + 1
                    sh.lazy = (tonumber(sh.lazy) or 0) + 1
                    if e.n < K.LAZY_KICKS then e.at = now + K.LAZY_S; keep = true end
                end
            end
        end
        if not keep then sh.later[key] = nil end
    end
end
-- Once after a game was loaded (and once when the Lua side starts): a save written while people were held brings
-- them back with their Delaying and their label (both are kept in the save). Those labels are cleared, and whoever
-- still stands in Delaying 15 s later gets a Lazy task. Only people in Delaying or Go To Location with one of the two
-- labels are touched (the game uses the same labels itself, with tasks of its own).
function SH.sweep(w)
    local sh = SH.state()
    sh.sweep = nil
    if not proven("SHELTER") or not SH.classes() then return 0 end
    local K, now, n = SH.K, SH.now(), 0
    for _, p in ipairs(villagers(w)) do
        if (p.task == 19 or p.task == 17) and isA(p.u, SH.UNIT) and not (sh.recs[p.key] and sh.recs[p.key].st) then
            local s = nil
            pcall(function() s = p.u.taskLabelOverride:ToString() end)
            if s == K.GO_LABEL or s == K.HOME_LABEL then
                SH.label(p.u, nil)
                if p.task == 19 then sh.later[p.key] = { at = now + K.LAZY_S, n = 0 } end
                n = n + 1
            end
        end
    end
    if n > 0 then
        sh.last = "after a load: " .. n .. " found still labelled as sheltering, let go"
        SH.after()
    end
    return n
end
-- One look at one person of ours. Returns "wait" when an order was due but the pass had none left.
function SH.step(sh, rec, now, clock, B)
    local K = SH.K
    local u = SH.unit(rec.key)
    if not u then return SH.drop(rec, "gone from the game") end
    if SH.elsewhere(rec.key, u) then SH.label(u, nil); return SH.drop(rec, "led by another feature") end
    local r = SH.read(u)
    if not r or r.dead then return SH.drop(rec, "gone from the village") end
    local task = r.task
    if r.rallied or K.ARMS_TASK[task] then return SH.free(sh, rec, u, task, "called to arms or in danger", false) end
    if task == K.FIRE_TASK then sh.fire = true; return end
    if rec.test then
        if now >= (tonumber(rec.untilT) or 0) then return SH.free(sh, rec, u, task, "the test's time was up", false) end
    else
        local max = tonumber(CONFIG.SHELTER_MAX_DAYS) or 0
        if max > 0 and type(clock) == "number" and clock - (tonumber(rec.t0) or clock) >= max then return SH.free(sh, rec, u, task, "kept from work long enough", false) end
    end
    if rec.st == "go" and rec.wait then
        if now >= rec.wait + 1 then SH.go(rec.key, sh.gen) end      -- (the queued second half never came: given here)
        return
    end
    if K.HOME_TASK[task] then return end                             -- going home, eating or warming up there: the game's own shelter
    if rec.st == "held" and task == 19 then return end              -- held, and the hold still stands: nothing more is read
    local x, y, z = SH.pos(u)
    if not x then return end
    local d = math.sqrt((x - rec.hx) ^ 2 + (y - rec.hy) ^ 2) / 100
    rec.d = math.floor(d)
    if rec.st == "go" then
        if d <= K.ARRIVE_M then return SH.hold(sh, rec, u, x, y, z, B) end
        if task == 17 then
            -- ours, by where it leads (a walk order of another feature or of the game is not fought)
            local ours = false
            pcall(function() local f = u.Tasks[1].finalLocation.Pos; ours = math.sqrt((num(f.X) - rec.hx) ^ 2 + (num(f.Y) - rec.hy) ^ 2) <= 300 end)
            if not ours then return SH.away(rec, u, task) end
            local points = nil
            pcall(function() points = #u.Path end)
            if points == 0 and now - math.max(tonumber(rec.at) or 0, tonumber(sh.resumed) or 0) >= K.NOPATH_S then
                rec.kicks = (rec.kicks or 0) + 1
                return SH.send(sh, rec, u, x, y, z, B, nil, task)
            end
            return
        end
        if SH.outside(task) or task == 19 then                       -- called away on the road, or the order did not take
            if now - (tonumber(rec.at) or 0) >= K.RESEND_S then return SH.send(sh, rec, u, x, y, z, B, nil, task) end
            return
        end
        return SH.away(rec, u, task)
    end
    -- held and the hold was replaced, or away at work
    if not SH.outside(task) then
        if rec.st == "held" then return SH.away(rec, u, task) end
        return
    end
    if d <= K.DRIFT_M then return SH.hold(sh, rec, u, x, y, z, B) end
    if now - (tonumber(rec.at) or 0) >= K.RESEND_S then return SH.send(sh, rec, u, x, y, z, B, nil, task) end
end
-- The send pass: everyone out of doors who is not ours yet, up to what the pass may still order.
function SH.take(sh, list, now, clock, B)
    local K = SH.K
    local byHome = SH.homes(list)
    local seen, more = {}, false
    for _, p in ipairs(list) do
        seen[p.key] = true
        local rec = sh.recs[p.key]
        if not (rec and (rec.st or rec.out)) and SH.outside(p.task) and (K.CHILDREN or p.role == 0 or p.role == 1)
            and not (type(sh.test) == "table" and sh.test.key == p.key and sh.test.st) then
            if B.walk <= 0 then more = true
            elseif isA(p.u, SH.UNIT) and not SH.elsewhere(p.key, p.u) then
                local c = SH.person(p.u)
                if c then
                    rec = rec or { key = p.key }
                    rec.hx, rec.hy, rec.hz, rec.t0 = c.hx, c.hy, c.hz, rec.t0 or clock
                    local res
                    if math.sqrt((c.x - c.hx) ^ 2 + (c.y - c.hy) ^ 2) / 100 <= K.ARRIVE_M then
                        res = SH.hold(sh, rec, p.u, c.x, c.y, c.z, B)
                        if res == "held" then B.walk = B.walk - 1 end
                    else res = SH.send(sh, rec, p.u, c.x, c.y, c.z, B, byHome[c.home], p.task) end
                    if res == "held" or res == "sent" then
                        if not sh.recs[p.key] then sh.recs[p.key] = rec; sh.order[#sh.order + 1] = p.key end
                        -- people, not sendings: a person is counted once in a calamity ("131 people" in a town of
                        -- 195, 2026-12-01, counted every sending)
                        if not rec.counted then rec.counted = true; sh.n = (tonumber(sh.n) or 0) + 1 end
                    elseif res == "wait" then more = true end
                end
            end
        end
    end
    sh.more = more
    -- no longer among the villagers (a soldier now, moved away, dead): let go without an order
    for _, key in ipairs(sh.order) do
        local rec = sh.recs[key]
        if rec and rec.st and not seen[key] then
            local u = SH.unit(key)
            if u then SH.label(u, nil) end
            SH.drop(rec, "no longer a villager")
        end
    end
end
function SH.burning(T)
    for _, e in ipairs(T.all) do if e.fire and e.t ~= FIELD then return true end end
    return false
end
-- One pass while a calamity rages (every weather tick). list: the villagers when they were read this tick already;
-- fire: does a building of the village burn (nil: not looked at on this tick).
function SH.pass(w, cal, list, fire)
    local K = SH.K
    local sh = SH.state()
    if sh.cal ~= cal.id then
        if sh.cal ~= nil then SH.release("another calamity", false); sh = SH.forget(false) end
        sh.cal = cal.id
    end
    if fire ~= nil then sh.fire = fire end
    if sh.failed or sh.pausedNow or sh.fire == nil then return end   -- an error ended it; the game stands still; no look at the village yet
    if not sh.fire and SH.classes() then
        local now, clock = SH.now(), w.clock
        local B = { walk = math.max(1, math.floor(tonumber(CONFIG.SHELTER_PER_PASS) or 25)), hold = K.REHOLD }
        -- the hold pass: everyone of ours, beginning where the last pass ran out of orders
        local order = sh.order
        local n = #order
        if n > 0 then
            local i = math.floor(tonumber(sh.cursor) or 1)
            if i < 1 or i > n then i = 1 end
            local first = nil
            for _ = 1, n do
                local rec = sh.recs[order[i]]
                if rec and rec.st then
                    if SH.step(sh, rec, now, clock, B) == "wait" and not first then first = i end
                    if sh.fire then break end                         -- somebody of ours is fighting a fire
                end
                i = i % n + 1
            end
            sh.cursor = first or i
        end
        -- the send pass: on every tick while people wait their turn, else on every second tick
        if not sh.fire then
            if not list and (sh.more ~= false or S.ticks % 2 == 0) then list = villagers(w) end
            if list then SH.take(sh, list, now, clock, B) end
            if (tonumber(sh.n) or 0) > (tonumber(cal.sheltered) or 0) then cal.sheltered = sh.n; S.dirty = true end
        end
    end
    if sh.fire and SH.any(false) then
        SH.release("a building is on fire: everyone was let go to fight it", true)
        sh.fires, sh.more = (tonumber(sh.fires) or 0) + 1, nil
    end
end
-- an error in the pass: everyone is let go and nobody is taken again in this calamity
function SH.fail(e)
    local sh = SH.state()
    sh.failed = tostring(e)
    pcall(SH.release, "an error", false)
end
-- the test person's state in one line (weather_status, tests.shelter)
function SH.line(rec)
    local K = SH.K
    local bits = { tostring(rec.name or "the test person") .. ": " .. (rec.st == "go" and "on the way" or rec.st == "held" and "held" or rec.st == "away" and "at other work (not held)"
        or ("let go" .. (rec.why and (" (" .. tostring(rec.why) .. ")") or ""))) }
    local u = SH.classes() and SH.unit(rec.key) or nil
    if u then
        local r = SH.read(u)
        if r then bits[#bits + 1] = "task " .. r.task .. " (19 Delaying, 17 Go To Location, 53 Going Home, 30 Lazy, 0 none)" end
        pcall(function() bits[#bits + 1] = "path points " .. #u.Path end)
        local x, y = SH.pos(u)
        if x and rec.hx then bits[#bits + 1] = math.floor(math.sqrt((x - rec.hx) ^ 2 + (y - rec.hy) ^ 2) / 100) .. " m from " .. (rec.spot and "the spot" or "the house") end
        pcall(function() bits[#bits + 1] = "label " .. tostring(u.taskLabelOverride:ToString()) end)
    else bits[#bits + 1] = "not found in the game" end
    bits[#bits + 1] = "walk orders " .. (rec.sends or 0) .. " (for no path: " .. (rec.kicks or 0) .. "), Delaying orders " .. (rec.holds or 0)
    if rec.aways then bits[#bits + 1] = "left to other work " .. rec.aways .. " time(s), last for task " .. tostring(rec.awayTask) end
    if type(rec.g) == "table" then bits[#bits + 1] = SH.gline(rec.g) end
    local sh = S.shelter
    local e = type(sh) == "table" and type(sh.later) == "table" and sh.later[rec.key] or nil
    if e then bits[#bits + 1] = "looked at again in " .. math.max(0, math.floor((tonumber(e.at) or 0) - SH.now())) .. " s (Lazy tasks given so far: " .. (tonumber(e.n) or 0) .. ")" end
    if rec.st and rec.untilT then bits[#bits + 1] = "let go by itself in " .. math.max(0, math.floor(rec.untilT - SH.now())) .. " s" end
    return table.concat(bits, ", ")
end
-- Every weather tick, calamity or not: is the game standing still; the looks after letting go; the one look
-- through a loaded game; the lever switched off or set aside; the watched test person.
function SH.tick(w)
    local sh = SH.state()
    local c = w.clock
    -- paused: the game clock has not moved since the last tick (a clock in whole days cannot tell: taken as running)
    local stood = type(c) == "number" and c == sh.clock and c % 1 ~= 0
    if sh.pausedNow and not stood then sh.resumed = SH.now() end
    sh.pausedNow, sh.clock = stood, c
    if sh.sweep then SH.sweep(w) end
    SH.later()
    if not can("SHELTER") and SH.any(true) then SH.release("sheltering was switched off or set aside", true, true) end
    local T = sh.test
    if type(T) == "table" then
        if T.st and not stood and SH.classes() then
            -- (the garrison test is only watched: no order follows its one Garrison task)
            if T.how == "garrison" then SH.gwatch(sh, T, SH.now(), c) else SH.step(sh, T, SH.now(), c, { walk = 1, hold = 1 }) end
        end
        local watch = S.watch.shelter
        if type(watch) == "table" and watch.path == T.key then
            watch.result = SH.line(T)
            watch.open = T.st ~= nil or sh.later[T.key] ~= nil
        end
    end
end
-- The watched test (weather_step SHELTER): one person, by hand. args.act: "send" (the default: start one idle
-- grown-up for home; how = "home" or "door" insists on a housemate's Going Home or on the kick), "hold" (hold the test
-- person, or else one idle person, on the spot where they stand), "release", "look". child = true: a son or daughter.
-- From then on the person is led like anybody in a storm, on every weather tick, with no calamity needed, until
-- released by hand or TEST_S have passed.
-- how = "garrison" (with act = "send"): the THIRD way, for this step only and UNTESTED LIVE: one Garrison task (53)
-- built by hand, with the person's own Home as targetBuilding and the house's place as TargetLocation (SH.garrison).
-- After that one order nothing more is ordered: the person is only watched (SH.gwatch) for GARRISON_S at most, and
-- act = "look" says whether they went in and when they came out. It never marks the SHELTER lever proven, and a
-- call that throws does not set the lever aside. act = "release" ends the watch (no order: the game takes them out).
function SH.test(w, args)
    local K, sh = SH.K, SH.state()
    local act = tostring(args.act or "send"):lower()
    if not SH.classes() then return { ok = false, error = "the unit or building class is not loaded" } end
    local T = type(sh.test) == "table" and sh.test or nil
    if act == "look" then
        if not T then return { ok = false, error = "nobody is under test: run the step with act = \"send\" or \"hold\" first" } end
        local res = { did = "looked at " .. tostring(T.name), saw = SH.line(T) }
        if T.how == "garrison" then res.proves = false end
        return res
    end
    if act == "release" then
        if not (T and T.st) then return { ok = false, error = "nobody is under test" } end
        local u = SH.unit(T.key)
        local r = u and SH.read(u) or nil
        if T.how == "garrison" then
            Bridge.log("weather_step SHELTER: the garrison test's watch of " .. tostring(T.name) .. " ended by hand (no order is given)")
            SH.free(sh, T, u, r and r.task or -1, "the watch was ended by hand", false)
            return { did = "stopped watching " .. tostring(T.name) .. " (no order was given: the game takes them out of the house by itself)", saw = SH.line(T), proves = false }
        end
        Bridge.log("weather_step SHELTER: letting " .. tostring(T.name) .. " go (setTask(Delaying) at the own place, the label cleared)")
        SH.free(sh, T, u, r and r.task or -1, "let go by hand", false)
        SH.after()
        S.watch.shelter = { open = true, path = T.key, at = os.time() }
        return { did = "let " .. tostring(T.name) .. " go", saw = SH.line(T) .. ". Read weather_status, tests.shelter, in 20 s: the task should no longer be 19" }
    end
    if act ~= "send" and act ~= "hold" then return { ok = false, error = "act is one of: send, hold, release, look" } end
    if not switchedOn("SHELTER") then return { ok = false, error = "USE_SHELTER is switched off (nothing was called)" } end
    if S.broken.SHELTER then return { ok = false, error = "the lever was set aside after a failure: " .. tostring(S.broken.SHELTER) .. " (nothing was called)" } end
    if act == "hold" and T and T.st and T.how == "garrison" then
        return { ok = false, error = tostring(T.name) .. " is under the garrison test, which gives no second order: act = \"release\" first (nothing was called)" }
    end
    if act == "hold" and T and T.st then
        local u = SH.unit(T.key)
        local x, y, z = nil, nil, nil
        if u then x, y, z = SH.pos(u) end
        if not x or SH.nowhere(x, y, z) then return { ok = false, error = tostring(T.name) .. " could not be found (nothing was called)" } end
        Bridge.log("weather_step SHELTER: setTask(Delaying) on " .. tostring(T.name))
        u:setTask(SH.task(19, x, y, z))
        T.st, T.wait, T.at, T.holds, T.spot, T.hx, T.hy, T.hz = "held", nil, SH.now(), (T.holds or 0) + 1, true, x, y, z
        SH.label(u, K.HOME_LABEL)
        return { did = "held " .. tostring(T.name) .. " on the spot", saw = SH.line(T) }
    end
    if T and T.st then return { ok = false, error = tostring(T.name) .. " is under test already: act = \"release\" first, or act = \"hold\" to hold them where they stand (nothing was called)" } end
    local want = tostring(args.how or ""):lower()
    local list = villagers(w)
    local byHome = SH.homes(list)
    local pick, c, t53 = nil, nil, nil
    for _, p in ipairs(list) do
        local grown = p.role == 0 or p.role == 1
        if not pick and (p.task == 30 or p.task == 0) and grown == (args.child ~= true) and isA(p.u, SH.UNIT) and not SH.elsewhere(p.key, p.u)
            and not (sh.recs[p.key] and sh.recs[p.key].st) then
            local cc = SH.person(p.u)
            local t = cc and byHome[cc.home] or nil
            if cc and (act == "hold" or want ~= "home" or t) then pick, c, t53 = p, cc, (act ~= "hold" and want ~= "door" and want ~= "garrison") and t or nil end
        end
    end
    if not pick then
        return { ok = false, error = "nobody idle right now with empty hands and a house" .. ((act == "send" and want == "home") and " whose household has somebody going home" or "")
            .. ": try again in a moment (nothing was called)" }
    end
    local name = personName(pick.u)
    local rec = { key = pick.key, name = name, test = true, t0 = w.clock, untilT = SH.now() + K.TEST_S, sends = 0, at = SH.now() }
    local did
    if act == "hold" then
        rec.hx, rec.hy, rec.hz, rec.spot = c.x, c.y, c.z, true
        Bridge.log("weather_step SHELTER: setTask(Delaying) on " .. name)
        pick.u:setTask(SH.task(19, c.x, c.y, c.z))
        rec.st, rec.holds = "held", 1
        SH.label(pick.u, K.HOME_LABEL)
        did = "held " .. name .. " on the spot"
    elseif want == "garrison" then
        -- the third way, UNTESTED LIVE (see SH.garrison): one order, then only watched. Only where the lever's own
        -- ways are proven: an unproven lever lets every test person go at the next tick (SH.tick)
        if not proven("SHELTER") then return { ok = false, error = "run the plain SHELTER step first (without how): the garrison way is tried only once the lever itself is proven (nothing was called)" } end
        local h = nil
        pcall(function() h = pick.u.Home end)
        if not isA(h, SH.BM) then return { ok = false, error = name .. "'s house could not be found (nothing was called)" } end
        local bad = SH.houseBad(h)
        if bad then return { ok = false, error = name .. ": " .. bad .. ", and the game puts nobody into such a house (nothing was called)" } end
        local m = math.floor(math.sqrt((c.x - c.hx) ^ 2 + (c.y - c.hy) ^ 2) / 100)
        rec.hx, rec.hy, rec.hz = c.hx, c.hy, c.hz
        Bridge.log("weather_step SHELTER: setTask(Garrison 53 built by hand: targetBuilding the own house, TargetLocation the house's place) on " .. name)
        local okg, err = pcall(function() pick.u:setTask(SH.garrison(h, c.hx, c.hy, c.hz)) end)
        Bridge.log("weather_step SHELTER: the Garrison order returned " .. tostring(okg))
        -- (a throw here does not set the SHELTER lever aside: this shape is not the lever's)
        if not okg then return { ok = false, error = "setTask(Garrison) on " .. name .. " failed: " .. tostring(err), proves = false } end
        SH.label(pick.u, K.GO_LABEL)                                 -- after the order: a setTask clears the label
        rec.st, rec.how, rec.sends, rec.untilT = "go", "garrison", 1, SH.now() + K.GARRISON_S
        rec.g = { t0 = SH.now(), c0 = w.clock, far = m }
        sh.test = rec
        sh.later[rec.key] = nil
        SH.mark(rec.key, true)
        S.watch.shelter = { open = true, path = rec.key, at = os.time() }
        local r = SH.read(pick.u)
        return { proves = false, did = "gave " .. name .. " one Garrison task to their own house, " .. m .. " m away (built by hand: the untested third way)",
            saw = "task now " .. (r and tostring(r.task) or "unread") .. " (53 Going Home). Nothing more is ordered. Watch " .. name .. ": do they walk home, vanish indoors, and come out by themselves? "
                .. "weather_step { step = \"SHELTER\", go = true, act = \"look\" } says what was read (looked at every 3 s for " .. K.GARRISON_S .. " s at most)" }
    else
        rec.hx, rec.hy, rec.hz = c.hx, c.hy, c.hz
        local m = math.floor(math.sqrt((c.x - c.hx) ^ 2 + (c.y - c.hy) ^ 2) / 100)
        if t53 then
            local task = SH.copy(t53)
            Bridge.log("weather_step SHELTER: setTask(Going Home) on " .. name)
            pick.u:setTask(task)
            rec.how = "home"
        else
            Bridge.log("weather_step SHELTER: setTask(Delaying) on " .. name .. ", then setTask(Go To Location) to the house half a second later")
            pick.u:setTask(SH.task(19, c.x, c.y, c.z))
            rec.how, rec.wait = "door", SH.now() + K.KICK_MS / 1000
            local key, gen = rec.key, sh.gen
            if Bridge.after then Bridge.after(K.KICK_MS, function() SH.go(key, gen) end) end
        end
        rec.st, rec.sends = "go", 1
        SH.label(pick.u, K.GO_LABEL)
        did = "sent " .. name .. " home, " .. m .. " m away (" .. (t53 and "a copy of a housemate's Going Home" or "Delaying, then Go To Location to the house") .. ")"
    end
    sh.test = rec
    sh.later[rec.key] = nil
    SH.mark(rec.key, true)
    S.watch.shelter = { open = true, path = rec.key, at = os.time() }
    local now = SH.read(pick.u)
    return { did = did, saw = "task now " .. (now and tostring(now.task) or "unread") .. " (19 Delaying, 53 Going Home). From now on " .. name
        .. " is led as in a storm: held within " .. K.ARRIVE_M .. " m of the house, held again when the game gives other outdoor work or idling. Let go after "
        .. K.TEST_S .. " s, or with act = \"release\". Read weather_status, tests.shelter" }
end
-- for weather_status: how many are held, on the way, let go
function SH.status()
    local sh = S.shelter
    if type(sh) ~= "table" or type(sh.recs) ~= "table" then return "nobody was taken in this session" end
    local c = { go = 0, held = 0, away = 0, out = 0, free = 0 }
    for _, rec in pairs(sh.recs) do
        if rec.st and c[rec.st] then c[rec.st] = c[rec.st] + 1 elseif rec.out then c.out = c.out + 1 else c.free = c.free + 1 end
    end
    local looks = 0
    for _ in pairs(type(sh.later) == "table" and sh.later or {}) do looks = looks + 1 end
    return string.format("held at home %d, on the way %d, at indoor work %d, let go for the rest of it %d, let go for now %d; people taken in this calamity %d; %s%s%s%s",
        c.held, c.go, c.away, c.out, c.free, tonumber(sh.n) or 0,
        sh.fire == true and "a building is on fire: nobody is held; " or "", sh.pausedNow and "the game stands still; " or "",
        sh.failed and ("ended by an error: " .. tostring(sh.failed) .. "; ") or "",
        "looks still due after letting go " .. looks .. ", Lazy tasks given " .. (tonumber(sh.lazy) or 0) .. (sh.last and ("; last: " .. tostring(sh.last)) or ""))
end

-- ---------------------------------------------------------------- the mood after a calamity
-- (a field of SH, not a local: the main chunk is near Lua's 200-locals limit)
-- After a calamity of ours that killed someone or cost a building, the region where it happened carries a small malus
-- on its approval for some weeks, and the game's own approval list names it ("After the storm"). The writing is not
-- done here: it is asked of the approval rows (another plugin) through its service. With that service missing, not
-- proven in play or switched off, nothing here does anything: no note is taken, nothing is read and nothing is asked.
-- What counts as harm, by this plugin's own count: a death of the toll (also the crushed and the frost's dead), a roof
-- or building the gale brought down, a building a fire took. Not counted: scaffolding, fields, goods, a fire put out.
-- The game itself already lowers approval for a death (the dead person's own family remembers it) and for a family
-- left homeless; in a village of twenty families one death is a quarter of a point there and shows no row at all
-- (2026-12-13, read from the game's program on disk, untested in play).
-- This is the whole village's shock, kept small: 2, 3 or 4 points by severity, for 15, 20 or 25 days.
-- The names are plain English here; the approval rows put them into the player's language from this plugin's files.
tr.MOOD = { thunder = "After the storm", hail = "After the hail", gale = "After the gale", late_frost = "After the frost",
    flood = "After the flood", drought = "After the drought", frost = "After the great frost" }
SH.mood = { OWNER = "weather", SIZE = { 2, 3, 4 }, DAYS = { 15, 20, 25 } }
-- is there anybody to ask, and may they write?
function SH.mood.on()
    if CONFIG.AFTERMATH_MOOD == false then return false end
    local ok, ready = pcall(function()
        local D = Bridge.Domesday
        return D ~= nil and D.has ~= nil and D.ask ~= nil and D.has("approval_rows.add") == true and D.ask("approval_rows.ready") == true
    end)
    return ok and ready == true
end
-- the key (as the approval rows keep it) of the region a building stands in, or nil
function SH.mood.keyOf(building)
    local key = nil
    pcall(function()
        if not valid(building) then return end
        local reg = building.Region
        if valid(reg) then key = Bridge.Domesday.ask("approval_rows.key", reg) end
    end)
    return type(key) == "string" and key or nil
end
-- one death or one building lost: counted for the region of that building, or under key; "?" where the place is
-- not known (the player's main region carries it). Never throws, and does nothing while nobody can be asked.
function SH.mood.note(cal, building, key)
    pcall(function()
        if not SH.mood.on() then return end
        local k = (type(key) == "string" and key) or SH.mood.keyOf(building) or "?"
        local t = cal.toll
        t.harm = type(t.harm) == "table" and t.harm or {}
        t.harm[k] = (t.harm[k] or 0) + 1
        S.dirty = true
    end)
end
-- a building that caught fire: its region is remembered by the building's key, for the day the fire has taken it
function SH.mood.mark(cal, e)
    pcall(function()
        if not SH.mood.on() then return end
        local k = SH.mood.keyOf(e.obj)
        if not k then return end
        local t = cal.toll
        t.burnReg = type(t.burnReg) == "table" and t.burnReg or {}
        t.burnReg[e.key] = k
    end)
end
-- what one region would be asked to carry after a calamity of this kind and severity
function SH.mood.ask(regionKey, kind, sev)
    sev = clamp(math.floor(num(sev)), 1, 3)
    return { owner = SH.mood.OWNER, region = regionKey, amount = -SH.mood.SIZE[sev], name = tr.MOOD[kind] or tr.MOOD.thunder, days = SH.mood.DAYS[sev] }
end
-- the calamity is over (aftermath): every region that came to real harm is given its malus
function SH.mood.after(w, cal)
    local harm = cal.toll.harm
    if type(harm) ~= "table" or next(harm) == nil or not SH.mood.on() then return end
    local D = Bridge.Domesday
    local main = D.ask("approval_rows.key", w.region)
    local per = {}
    for key, n in pairs(harm) do
        local k = key == "?" and main or key
        if type(k) == "string" then per[k] = (per[k] or 0) + n end
    end
    local asked = {}
    for key in pairs(per) do
        local a = SH.mood.ask(key, cal.kind, cal.sev)
        local ok, took, why = pcall(D.ask, "approval_rows.add", a)
        asked[#asked + 1] = key .. ": " .. ((ok and took == true) and (a.amount .. " for " .. a.days .. " days (" .. a.name .. ")")
            or ("not taken: " .. tostring((ok and why) or took or "no answer")))
    end
    table.sort(asked)
    S.mood = { day = w.day, asked = asked }
end
-- every malus of ours taken away (the weather switched off, or this setting)
function SH.mood.clear()
    local D = Bridge.Domesday
    if not (D and D.has and D.ask and D.has("approval_rows.end")) then return end
    pcall(D.ask, "approval_rows.end", { owner = SH.mood.OWNER })
    S.mood = nil
end
-- every tick: the setting switched off takes the malus away once
function SH.mood.tick()
    if CONFIG.AFTERMATH_MOOD == false then
        if not S.moodOff then S.moodOff = true; SH.mood.clear() end
    else
        S.moodOff = nil
    end
end
-- for weather_status
function SH.mood.status()
    if CONFIG.AFTERMATH_MOOD == false then return "off" end
    local D = Bridge.Domesday
    if not (D and D.has and D.has("approval_rows.add")) then return "waits: the approval rows are not running (nothing is changed)" end
    if not SH.mood.on() then return "waits: the approval rows are not proven in play yet or are switched off (nothing is changed)" end
    local m = SH.mood
    local text = string.format("on: a calamity that kills someone or costs a building leaves -%d, -%d or -%d approval (by severity) on that region for %d, %d or %d days",
        m.SIZE[1], m.SIZE[2], m.SIZE[3], m.DAYS[1], m.DAYS[2], m.DAYS[3])
    if type(S.mood) == "table" then text = text .. "; last asked on day " .. tostring(S.mood.day) .. ": " .. table.concat(S.mood.asked, "; ") end
    return text
end
-- weather_mood: a watched look at the malus without waiting for a calamity. { kind = "thunder", sev = 1, go = true }
-- asks for it on the player's main region exactly as a calamity's end would; { undo = true, go = true } takes every
-- malus of ours away. Without go = true it only says what it would ask.
function SH.mood.command(args, w)
    args = type(args) == "table" and args or {}
    local D = Bridge.Domesday
    if args.undo == true then
        if args.go ~= true then return { ok = true, would = "ask the approval rows to end every row of the weather's", note = "add go = true to do it" } end
        SH.mood.clear()
        return { ok = true, note = "asked; the numbers are taken back at once, the entries leave the game's list at its next day change" }
    end
    local kind = tr.MOOD[tostring(args.kind)] and tostring(args.kind) or "thunder"
    if not w then return { ok = false, error = "no game is running" } end
    if not (D and D.has and D.has("approval_rows.add")) then return { ok = false, error = "the approval rows are not running", status = SH.mood.status() } end
    local a = SH.mood.ask(D.ask("approval_rows.key", w.region), kind, args.sev or 1)
    if args.go ~= true then return { ok = true, would = "ask the approval rows for this row", row = a, status = SH.mood.status(), note = "add go = true to do it" } end
    if not SH.mood.on() then return { ok = false, error = "nothing was asked", status = SH.mood.status() } end
    local ok, took, why = pcall(D.ask, "approval_rows.add", a)
    if ok and took == true then S.mood = { day = w.day, asked = { tostring(a.region) .. ": " .. a.amount .. " for " .. a.days .. " days (" .. a.name .. "), by weather_mood" } } end
    return { ok = ok and took == true, row = a, answer = (ok and took == true) and why or nil, error = not (ok and took == true) and tostring((ok and why) or took or "no answer") or nil }
end
if Bridge.TESTKIT then S.test = { SH = SH, CONFIG = CONFIG, pace = { set = setPace, release = releasePace, own = ownSpeed } } end

-- ---------------------------------------------------------------- choosing what a calamity hits
local function pickFire(T, lv, cal)
    local cands, total = {}, 0
    for _, e in ipairs(T.all) do
        if e.flam and not e.fire and not cal.hit[e.key] and not shielded(e, T, lv) then
            local wgt = (e.covered and 1 or 3) * (1 + math.min(2, (e.wellDist or 0) / WELL_RANGE))
            if HOUSES[e.t] then wgt = wgt * 0.7 end
            cands[#cands + 1] = { e = e, w = wgt }
            total = total + wgt
        end
    end
    if total <= 0 then return nil end
    local x = rnd(cal.id .. "|firetarget|" .. #cal.toll.burned .. "|" .. S.ticks) * total
    for _, c in ipairs(cands) do x = x - c.w; if x < 0 then return c.e end end
    return cands[#cands].e
end
local function pickField(T, act, cal, lv)
    local sown = 0
    for _, f in ipairs(T.fields) do if f.sown > 0 then sown = sown + 1 end end
    -- never the whole harvest at once: half the sown fields (two thirds at extreme), at least one
    local limit = math.max(1, math.floor(sown * (lv.title == "Extreme" and 0.67 or 0.5)))
    if #cal.toll.fields >= limit then return nil end
    local cands = {}
    for _, f in ipairs(T.fields) do
        if f.sown > 0 and not cal.hit[f.key] then
            -- great hail (severity 3) shreds young shoots too; lesser hail only beats down standing corn
            if act == "flatten" and f.growth >= ((tonumber(cal.sev) or 1) >= 3 and 0.1 or 0.3) then cands[#cands + 1] = f
            elseif act == "nip" and (f.growth < 0.5 or cal.wrath == "no_summer") then cands[#cands + 1] = f
            elseif act == "drown_field" then cands[#cands + 1] = f end
        end
    end
    if #cands == 0 then return nil end
    if act == "drown_field" then table.sort(cands, function(a, b) return a.z < b.z end); return cands[1] end   -- the lowest ground goes under first
    return cands[hash(cal.id .. "|field|" .. #cal.toll.fields) % #cands + 1]
end
local function pickSite(T, cal)
    local cands = {}
    for _, e in ipairs(T.sites) do if not NEVER[e.t] and e.t ~= FIELD and not cal.hit[e.key] then cands[#cands + 1] = e end end
    if #cands == 0 then return nil end
    return cands[hash(cal.id .. "|site|" .. #cal.toll.unroofed) % #cands + 1]
end
-- safe(e): may this roof fall at all, given who stands near it (see doStep's "unroof")
local function pickRoof(T, lv, cal, mayCrush, safe)
    local empty, manned = {}, {}
    for _, e in ipairs(T.all) do
        if e.built and e.t ~= FIELD and not cal.hit[e.key] and not shielded(e, T, lv) and not HOUSES[e.t] and not STOREHOUSES[e.t] and not GRANARIES[e.t] and not WELLS[e.t]
            and (safe == nil or safe(e)) then
            if e.workers > 0 then manned[#manned + 1] = e else empty[#empty + 1] = e end
        end
    end
    local pool = #empty > 0 and empty or (mayCrush and manned or {})
    if #pool == 0 then return nil end
    return pool[hash(cal.id .. "|roof|" .. #cal.toll.unroofed) % #pool + 1]
end
local function pickVictim(w, cause, cal)
    local cands = {}
    for _, p in ipairs(villagers(w)) do
        -- an adult of a family with another adult in it (no household is left without one), out in the open
        if (p.role == 0 or p.role == 1) and p.adultsInFamily >= 2 then
            local out = OUT_TASKS[p.task]
            if cause == "drowned" then out = out or FIELD_TASKS[p.task] or p.task == 22 end
            if cause == "frozen" then out = out or p.task == 22 or p.task == 17 or p.task == 15 end
            if out then cands[#cands + 1] = p end
        end
    end
    if #cands == 0 then return nil end
    return cands[hash(cal.id .. "|victim|" .. #cal.toll.dead .. "|" .. S.ticks) % #cands + 1]
end

-- ---------------------------------------------------------------- one step of a toll
local function newToll() return { strikes = 0, burned = {}, unroofed = {}, fields = {}, dead = {}, coldDead = {}, goods = {}, paused = {}, windfall = 0, would = {} } end
local function doStep(w, D, cal, st, T, lv)
    local toll, caps = cal.toll, cal.caps
    local function wants(id)
        if can(id) then return true end
        if switchedOn(id) and not proven(id) then toll.would[id] = (toll.would[id] or 0) + 1 end
        return false
    end
    -- people near a fallen roof not yet looked at (lookCrushed): their lives are held back from the cap meanwhile
    local pending = 0
    for _, c in ipairs(type(cal.crush) == "table" and cal.crush or {}) do
        for _, p in ipairs(c.who or {}) do if not p.done then pending = pending + 1 end end
    end
    local a = st.act
    if a == "strike" then
        -- (2026-12-13, read from the game's code, untested in play) one call is at most one FLASH: nothing happens unless
        -- the game's own thunderstorm switch is on and the rainfall is above 0.3, and it is never a strike on a chosen
        -- building. toll.strikes therefore counts calls made, not strikes; the fires of a storm are the "fire" steps.
        if wants("THUNDER") and pull("THUNDER", function() w.tc:spawnThunder() end) then toll.strikes = toll.strikes + 1 end
    elseif a == "fire" then
        if #toll.burned + #toll.unroofed >= caps.buildings or not wants("FIRE") then return end
        local e = pickFire(T, lv, cal)
        if e and not LEVERS.FIRE.may(e) then return end                          -- (refused and counted: weather_status, fireRefused)
        if e and pull("FIRE", function() e.obj:StartFire() end) then
            toll.burned[#toll.burned + 1] = "the " .. nameOf(e); cal.hit[e.key] = true; e.fire = true
            -- (its key, to see at the end whether the fire took the building or was put out: finish)
            toll.burnKeys = type(toll.burnKeys) == "table" and toll.burnKeys or {}
            toll.burnKeys[#toll.burned] = e.key
            SH.mood.mark(cal, e)                                             -- (its region, should the fire take it)
        end
    elseif a == "kill" then
        if not lv.kill or #toll.dead + pending >= caps.deaths or not wants("DEATH") then return end
        local p = pickVictim(w, st.cause, cal)
        if not p then return end
        local name = personName(p.u)
        local home = nil
        pcall(function() home = p.u.Home end)
        if pull("DEATH", function() p.u:just_die() end) then
            toll.dead[#toll.dead + 1] = { name = name, cause = st.cause }
            logLine(w, "dd_wxlog_" .. tostring(st.cause), name, valid(home) and home or T.actor)
            SH.mood.note(cal, home)                                          -- (a death, in the region of their house)
        end
    elseif a == "flatten" or a == "drown_field" or a == "nip" then
        if #toll.fields >= caps.fields or not wants("CROPS") then return end
        local f = pickField(T, a, cal, lv)
        if not f and a == "flatten" then toll.hailNothing = true end      -- (the toll's "found nothing standing")
        if f and pull("CROPS", function() f.obj:eraseCrops(false) end) then
            toll.fields[#toll.fields + 1] = fieldName(f); cal.hit[f.key] = true
        end
    elseif a == "unroof" then
        if #toll.burned + #toll.unroofed >= caps.buildings then return end
        local site = pickSite(T, cal)
        if site and wants("DEMOLISH") then
            if pull("DEMOLISH", function() site.obj:demolish(true) end) then
                toll.unroofed[#toll.unroofed + 1] = "the scaffolding of the " .. nameOf(site); cal.hit[site.key] = true
            end
            return
        end
        if not lv.houses or not wants("COLLAPSE") then return end            -- (harsh: no roof falls in)
        -- The game's collapse may crush whoever is at the building. A roof falls only where that could not break what
        -- the settings promise: no more people near it than lives left under the cap, every one of them a grown-up
        -- villager whose household keeps another grown-up, and no retainer, soldier or stranger near it. Who was near
        -- is remembered and looked at afterwards (lookCrushed): the crushed are named in the toll and counted.
        local left = lv.kill and math.max(0, caps.deaths - #toll.dead - pending) or 0
        local R2 = 2500 * 2500                                               -- 25 m round the building's middle
        local folk, mine = {}, {}
        for _, p in ipairs(villagers(w)) do
            mine[p.key] = true
            pcall(function() local l = p.u:K2_GetActorLocation(); p.x, p.y = l.X, l.Y end)
            if p.x then folk[#folk + 1] = p end
        end
        local others = {}
        for _, u in ipairs(FindAllOf("SMUnit") or {}) do
            pcall(function()
                if not u:IsValid() or u.dead == true then return end
                local key = pathOf(u)
                if not key or mine[key] then return end
                local l = u:K2_GetActorLocation()
                others[#others + 1] = { x = l.X, y = l.Y }
            end)
        end
        local function safe(e)
            for _, o in ipairs(others) do if (o.x - e.x) ^ 2 + (o.y - e.y) ^ 2 <= R2 then return false end end
            local list, per = {}, {}
            for _, p in ipairs(folk) do
                if (p.x - e.x) ^ 2 + (p.y - e.y) ^ 2 <= R2 then
                    if not (p.role == 0 or p.role == 1) then return false end
                    per[p.fam] = (per[p.fam] or 0) + 1
                    if p.adultsInFamily - per[p.fam] < 1 then return false end
                    list[#list + 1] = p
                end
            end
            if #list > left then return false end
            return true, list
        end
        local mayCrush = lv.kill and #toll.dead + pending < caps.deaths
        local e = pickRoof(T, lv, cal, mayCrush, safe)
        if not e then return end
        local _, near = safe(e)
        local moodKey = SH.mood.on() and SH.mood.keyOf(e.obj) or nil         -- (its region, read while it still stands)
        if pull("COLLAPSE", function() e.obj:collapseBuilding() end) then
            -- the whole building gone, or only its roof (the object still stands)
            toll.unroofed[#toll.unroofed + 1] = (valid(e.obj) and "the roof of the " or "the ") .. nameOf(e); cal.hit[e.key] = true
            SH.mood.note(cal, nil, moodKey)                                  -- (a building lost)
            if near and #near > 0 then
                local who = {}
                for _, p in ipairs(near) do who[#who + 1] = { key = p.key, name = personName(p.u) } end
                cal.crush = type(cal.crush) == "table" and cal.crush or {}
                cal.crush[#cal.crush + 1] = { at = os.time(), where = nameOf(e), who = who, reg = moodKey }
                S.dirty = true
            end
        end
    elseif a == "windfall" then
        if not can("WINDFALL") then return end
        local n = math.floor(6 * cal.sev * clamp(w.people / 40, 0.5, 3) + 0.5)
        local store = nil
        for _, e in ipairs(T.stores) do if e.main and not store then store = e end end
        if not store then return end
        -- what the store really took (a full store may take less): its own firewood before and after
        local function held()
            local ok, v = pcall(function()
                local inv, s = store.obj.Inventory, 0
                for i = 1, #inv do if math.floor(num(inv[i].Type)) == ITEM_FIREWOOD then s = s + num(inv[i].amt) end end
                return s
            end)
            return ok and v or nil
        end
        local before = held()
        if pull("WINDFALL", function() store.obj:addToInventory({ Type = ITEM_FIREWOOD, amt = n }) end) then
            local after = held()
            toll.windfall = (before and after) and math.max(0, math.floor(after - before + 0.5)) or n
        end
    elseif a == "damp" then
        if not wants("SPOIL") then return end
        local f = ({ 1.6, 2.2, 3.0 })[cal.sev]
        if #T.granaries > 0 then f = 1 + (f - 1) * 0.6 end                   -- the granary keeps grain drier
        if pull("SPOIL", function() raiseSpoil(f) end) then S.spoilWhy = "calamity"; cal.damp = f end
    elseif a == "soak" then
        if not wants("STORES") then return end
        local share = math.min(caps.store, st.share or 0)
        for _, item in ipairs(GRAIN) do
            local got = take(w, T, item, stockOf(w.region, item) * share, true)     -- never out of a granary
            if got > 0 then toll.goods[tostring(item)] = (toll.goods[tostring(item)] or 0) + got end
        end
    elseif a == "burn" then
        if not wants("STORES") then return end
        local fw0 = cal.firewood or stockOf(w.region, ITEM_FIREWOOD)
        local left = math.floor(fw0 * caps.store) - (toll.goods["216"] or 0)
        local n = math.min(left, math.ceil(T.houses * 0.5 * cal.sev * (1 - 0.6 * (cal.prep or 0))))
        local got = take(w, T, ITEM_FIREWOOD, n)
        if got > 0 then toll.goods["216"] = (toll.goods["216"] or 0) + got end
    elseif a == "parch" then
        -- (2026-12-13, read from the game's code, untested in play) the game's drought flag by itself adds 0.04 to the
        -- food spoilage rate. Checked against SPOIL: a drought of ours makes no "damp" step, and the Burning Summer's
        -- months between calamities hold the flag without SPOIL, so the two are not both applied by one cause. One
        -- overlap is left as it is (no balance changed here): in a year of the Great Rains the damp of June to
        -- September (SPOIL x1.3) stays on while a calamity rages, and the game's own drought may fall in such a month.
        -- The game clears the flag at each month start (Weather Events not 0) and holdDrought sets it again on the
        -- next tick: across a month start it is set anew, not held. droughtLevel is the game's to move: it eases to
        -- the flag by itself, so our write of it lasts seconds.
        if wants("DROUGHT") then cal.parch = ({ 0.4, 0.7, 1.0 })[cal.sev] end   -- held from now on, every tick (see rage)
    end
end

-- ---------------------------------------------------------------- what is told
-- "the house", "the house", "the sawpit" -> "two houses and the sawpit"
local function grouped(list)
    local count, order = {}, {}
    for _, n in ipairs(list) do if not count[n] then count[n] = 0; order[#order + 1] = n end; count[n] = count[n] + 1 end
    local out = {}
    for _, n in ipairs(order) do
        if count[n] == 1 then out[#out + 1] = n
        else
            local many = ({ "one", "two", "three", "four", "five", "six", "seven", "eight" })[count[n]] or tostring(count[n])
            -- English only (other languages: tr.grouped). "weaver's" -> "weaver's workshops", "smithy" -> "smithies",
            -- "scaffolding" stays ("the scaffolding of two houses")
            local function plural(s)
                if s == "scaffolding" then return s end
                if s:find("'s$") then return s .. " workshops" end
                if s:find("[^aeiou]y$") then return s:sub(1, -2) .. "ies" end
                return s:find("s$") and s or (s .. "s")
            end
            local bare = n:gsub("^the ", "")
            local part, thing = bare:match("^(%a+) of the (.+)$")          -- "roof of the sawpit" twice: "the roofs of two sawpits"
            if part then out[#out + 1] = "the " .. plural(part) .. " of " .. many .. " " .. plural(thing)
            else out[#out + 1] = many .. " " .. plural(bare) end
        end
    end
    return listWords(out)
end
-- the same in another language: each thing by its translated name, "×2" when it came more than once
-- ("the roof of the sawpit" -> the language file's "the roof of the {building}" with "sawpit")
function tr.thing(n)
    local bare = tostring(n):gsub("^the ", "")
    local part, thing = bare:match("^(%a+) of the (.+)$")
    if part == "roof" then return tr("the roof of the {building}", { building = tr(thing) }) end
    if part == "scaffolding" then return tr("the scaffolding of the {building}", { building = tr(thing) }) end
    local crop = bare:match("^(.+) field$")
    if crop then return tr("the {crop} field", { crop = tr(crop) }) end
    return tr(bare)
end
function tr.grouped(list)
    if tr.english() then return grouped(list) end
    local count, order = {}, {}
    for _, n in ipairs(list) do if not count[n] then count[n] = 0; order[#order + 1] = n end; count[n] = count[n] + 1 end
    local out = {}
    for _, n in ipairs(order) do
        out[#out + 1] = count[n] == 1 and tr.thing(n) or tr("{thing} ×{n}", { thing = tr.thing(n), n = count[n] })
    end
    return tr.list(out)
end
tr.CAUSE = { struck = "{name} was struck down by lightning in the open.", frozen = "{name} was found frozen on the road.",
    drowned = "{name} was drowned when the water rose.", tree = "{name} was killed by a falling tree.",
    crushed = "{name} was crushed when the {building} came down." }
local function tollText(cal)
    local t, bits = cal.toll, {}
    local en = tr.english()
    -- (2026-12-13: t.strikes counts the calls of the game's thunder, each at most a flash; see doStep. The three lines
    -- below are left as they read, in 19 languages; a strike the player can believe is on the list of wishes.)
    if t.strikes > 0 then bits[#bits + 1] = t.strikes == 1 and tr("Lightning struck once in and around the village.") or t.strikes == 2 and tr("Lightning struck twice in and around the village.")
        or tr("Lightning struck {n} times in and around the village.", { n = t.strikes }) end
    -- fires: the mod's own and those it did not light (the game's lightning, spread). At the end (finish) each is
    -- looked at: a building gone was taken by the fire; one still standing only had a fire break out. While it
    -- still rages nothing is known yet, so every fire is one that broke out.
    local took, at = t.fireTook, t.fireAt
    if type(took) ~= "table" or type(at) ~= "table" then
        took, at = {}, {}
        for _, n in ipairs(t.burned) do at[#at + 1] = n end
        local sp = {}
        for _, n in pairs(type(t.spread) == "table" and t.spread or {}) do sp[#sp + 1] = n end
        table.sort(sp)
        for _, n in ipairs(sp) do at[#at + 1] = n end
    end
    if #took > 0 then bits[#bits + 1] = tr("Fire took {list}.", { list = tr.grouped(took) }) end
    if #at > 0 then bits[#bits + 1] = tr("Fire broke out at {list}.", { list = tr.grouped(at) }) end
    if #t.unroofed > 0 then bits[#bits + 1] = en and (cap1(grouped(t.unroofed)) .. " came down.") or tr("Came down: {list}.", { list = tr.grouped(t.unroofed) }) end
    if #t.fields > 0 then bits[#bits + 1] = tr("The crop was lost on {list}.", { list = tr.grouped(t.fields) })
    elseif cal.kind == "hail" then
        local pending = false
        for _, st in ipairs(cal.plan or {}) do if st.act == "flatten" and not st.done then pending = true end end
        -- "found nothing standing" only when a hail step really looked and found no field to beat down; otherwise
        -- (no such step, crop loss switched off or not yet proven, a cap reached) the fields were simply spared
        if not pending then
            bits[#bits + 1] = t.hailNothing and tr("The hail found nothing standing in the fields to beat down.") or tr("The hail spared the fields.")
        end
    end
    if (tonumber(cal.sheltered) or 0) > 0 then bits[#bits + 1] = cal.sheltered == 1 and tr("One soul caught out of doors ran for shelter.")
        or tr("{n} people caught out of doors ran for shelter.", { n = cal.sheltered }) end
    local fw = t.goods["216"]
    if fw and fw > 0 then bits[#bits + 1] = tr("{n} firewood went up the chimneys against the cold.", { n = fw }) end
    local grain = 0
    for _, id in ipairs(GRAIN) do grain = grain + (t.goods[tostring(id)] or 0) end
    if grain > 0 then bits[#bits + 1] = tr("{n} measures of grain and flour were spoiled by the water.", { n = grain }) end
    if cal.damp then bits[#bits + 1] = tr("The damp got into the stores, and food spoiled faster while it lasted.") end
    if cal.parch then bits[#bits + 1] = tr("The drought withered the crops and shrank the ponds.") end
    for _, d in ipairs(t.dead) do bits[#bits + 1] = tr(tr.CAUSE[d.cause] or "{name} died.", { name = d.name, building = d.where and tr(d.where) or nil }) end
    if #t.coldDead > 0 then bits[#bits + 1] = tr("{names} did not live to see the thaw.", { names = tr.list(t.coldDead) }) end
    local idle, seen = {}, {}
    for _, n in pairs(t.paused) do if not seen[n] then seen[n] = true; idle[#idle + 1] = n end end
    table.sort(idle)
    if #idle > 0 then
        if en then bits[#bits + 1] = "Work stood still at the " .. listWords(idle) .. " while it lasted."
        else
            local names = {}
            for i, n in ipairs(idle) do names[i] = tr(n) end
            bits[#bits + 1] = tr("Work stood still while it lasted: {list}.", { list = tr.list(names) })
        end
    end
    if t.windfall > 0 then bits[#bits + 1] = tr("The fallen trees gave {n} firewood for the stores.", { n = t.windfall }) end
    if #bits == 0 then bits[1] = tr("The village came through it without loss.") end
    return table.concat(bits, " ")
end

-- ---------------------------------------------------------------- a calamity from omen to aftermath
local function newCalamity(w, n)
    return { id = n.kind .. "@" .. n.day, kind = n.kind, sev = n.sev, wrath = n.wrath, depth = n.depth, after = n.after, forced = n.forced,
        day = math.max(n.day, w.day), phase = "omen", omenDay = w.day, hit = {}, toll = newToll() }
end
local function omen(w, D, cal, lv)
    local K = KINDS[cal.kind]
    local T = survey(w)
    local r = readiness(w, T, cal.kind, cal)
    cal.omenWords = table.concat(r.words, " ")
    local when = tr("before long")                                 -- without the sky lever the game's own weather decides when
    if can("SKY") then when = within(cal.day - w.day) end
    -- how hard it will be (severity 2 and 3; nothing more is said of a light one): how much to prepare
    local hard = cal.sev == 2 and tr("By every sign it will be a hard one.") or cal.sev == 3 and tr("The old folk say they have never seen the signs so plain.") or nil
    local text = tr(K.omen, { when = when }) .. (hard and (" " .. hard) or "") .. (cal.omenWords ~= "" and ("{br}{br}" .. cal.omenWords) or "")
    cal.omenText = text
    tell(tr(K.omenTitle), text, true)
    -- the game's log names it and says when: "Hard weather is coming: Thunder in the air (within two days)"
    logLine(w, "dd_wxlog_omen", tr(K.omenTitle) .. " (" .. when .. ")", T.actor)
    remember(D, w.day, "omen: " .. K.title:lower() .. (cal.wrath and (" (" .. WRATHS[cal.wrath].title .. ")") or "") .. ", severity " .. cal.sev)
end
local function begin(w, D, cal, lv, how)
    local K = KINDS[cal.kind]
    local T = survey(w)
    local r = readiness(w, T, cal.kind, cal)
    cal.phase, cal.how, cal.start = "raging", how, w.clock
    cal.dur = durationOf(cal.kind, cal.sev, cal.wrath)
    cal.prep = r.prep
    cal.caps = capsOf(lv)
    cal.plan = tollPlan(cal.kind, cal.sev, lv, cal.prep, D.seed .. "|" .. cal.id)
    cal.firewood = stockOf(w.region, ITEM_FIREWOOD)
    if how == "sky" then
        cal.hold = K.hold(cal.sev)
        if type(cal.skyWas) ~= "table" then cal.skyWas = skyTargets(w.tc) end
    end
    if cal.kind == "frost" then
        local alive = {}
        for _, p in ipairs(villagers(w)) do alive[p.key] = personName(p.u) end
        S.alive0[cal.id] = alive
    end
    -- buildings already on fire when a storm or drought begins are not its doing (lookFires)
    if cal.kind == "thunder" or cal.kind == "drought" then
        cal.fire0 = {}
        for _, e in ipairs(T.all) do if e.fire then cal.fire0[e.key] = true end end
    end
    local stops = K.standDown and can("PAUSE")
    if stops then standDown(w, D, cal, T) end
    if cal.hold then
        pull("SKY", function() holdSky(w.tc, cal.hold) end)
        pull("SKY_NOW", function() hurrySky(w.tc, cal.hold, tonumber(CONFIG.SKY_RAGE_RATE) or 0.2) end)
    end
    -- the arrival is a line in the game's log; a message only when the log could not take it (the omen was a
    -- message already, the toll will be one: the player gets too many)
    local logged = logLine(w, "dd_wxlog_" .. cal.kind, nil, T.actor)
    -- "Work out of doors has stopped" only when it has (USE_PAUSE on)
    if not logged then tell(tr(K.title), tr((not stops and K.arriveGoesOn) or K.arrive), true) end
    remember(D, w.day, K.title:lower() .. " began" .. (how == "sky" and "" or " (with the game's own weather)"))
    S.dirty = true
end
local function letGo(w, D, cal)
    -- (put back whether or not the lever is still switched on: a switch turned off must not leave the flag behind)
    if cal and cal.droughtWas then pcall(releaseDrought, w.tc, cal) end
    if S.spoilWhy == "calamity" then pcall(restoreSpoil) end
    releaseAllPace()
    wakeOwn(w, D)
    -- everyone held at home is let go (also with the lever switched off since), and the records of it forgotten
    pcall(SH.release, "the weather eased", false)
    SH.forget(false)
    if cal and cal.fogWas ~= nil then S.fogBack = tonumber(cal.fogWas) or 0 end
    if cal and cal.expoWas ~= nil then S.expoBack = tonumber(cal.expoWas) end
    -- the sky clears as quickly as it came: the game's own targets back, and the present state hurried to them for a while
    if cal and type(cal.skyWas) == "table" and w and w.tc and (cal.hold or cal.gather) then
        pull("SKY", function() holdSky(w.tc, cal.skyWas) end)
        if can("SKY_NOW") and type(w.clock) == "number" then S.clearing = { untilClock = w.clock + (tonumber(CONFIG.SKY_CLEAR_DAYS) or 0.4), to = cal.skyWas } end
    end
end
local function aftermath(w, D, cal)
    local t = cal.toll
    local names = {}
    for _, d in ipairs(t.dead) do names[#names + 1] = d.name end
    for _, n in ipairs(t.coldDead) do names[#names + 1] = n end
    local info = { kind = cal.kind, what = KINDS[cal.kind].what, title = KINDS[cal.kind].title, day = w.day, sev = cal.sev, dead = #names,
        deadNames = #names > 0 and tr.list(names) or nil, burned = #t.burned, lost = #t.burned + #t.unroofed + #t.fields }
    local goods = 0
    for _, n in pairs(t.goods) do goods = goods + (tonumber(n) or 0) end
    -- only a calamity that cost something has an aftermath (a storm that only stopped the work for a day has none)
    if info.dead > 0 or info.lost > 0 or goods > 0 or cal.damp or cal.parch then
        -- on the platform: one event on the bus; the village events and the lords listen for it themselves
        -- (PLATFORM.md: the one-off Bridge.xxx calls between features become events). Without the core, the old calls.
        if Bridge.Domesday and Bridge.Domesday.emit then
            Bridge.Domesday.emit("weather.calamity", info)
        else
            if type(Bridge.eventsCalamity) == "function" then pcall(Bridge.eventsCalamity, info) end
            if type(Bridge.diplomacyCalamity) == "function" then pcall(Bridge.diplomacyCalamity, info) end
        end
    end
    if Bridge.Domesday and Bridge.Domesday.emit then
        Bridge.Domesday.emit("weather.over", { kind = cal.kind, sev = cal.sev, day = w.day, dead = info.dead, lost = info.lost })
    end
    -- the mood after it: the regions where someone died or a building was lost (nothing without the approval rows)
    local okm, em = pcall(SH.mood.after, w, cal)
    if not okm then S.actProblem = "the mood after a calamity: " .. tostring(em) end
end
local function scheduleAfter(w, D, lvKey, cal, endDay)
    local K = { day0 = w.day, yd0 = w.yd, year0 = w.year }
    D.next = (cal and chainAfter(lvKey, D.seed, cal, endDay, K)) or planNext(lvKey, D.seed, endDay, K)
    S.dirty = true
end
-- What the game itself does in a calamity, looked at while it rages (rage) and a last time at its end (finish).
-- (fields of KINDS, not locals: the main chunk is at Lua's 200-locals limit)
-- The people who stood near a roof the gale brought down (doStep "unroof"): each one found dead is named in the toll
-- as crushed, counts against the lives (MAX_DEATHS) and goes to the aftermath with the other dead. Looked at for a
-- minute after the fall; final: the last look. Someone whose unit is gone from the game is not counted (nothing shows
-- that they died).
KINDS.gale.lookCrushed = function(w, cal, final)
    if type(cal.crush) ~= "table" or #cal.crush == 0 then return end
    local named = {}                                                   -- (one already in the toll is not named twice)
    for _, d in ipairs(cal.toll.dead) do named[d.name] = true end
    local keep = {}
    for _, c in ipairs(cal.crush) do
        local open = false
        for _, p in ipairs(c.who or {}) do
            if not p.done then
                local u, dead = find(p.key), false
                if u then pcall(function() dead = u.dead == true end) end
                if dead and named[p.name] then p.done = true
                elseif dead then
                    p.done = true
                    named[p.name] = true
                    cal.toll.dead[#cal.toll.dead + 1] = { name = p.name, cause = "crushed", where = c.where }
                    SH.mood.note(cal, nil, c.reg)                            -- (a death, in the region of that building)
                    local home = nil
                    pcall(function() home = u.Home end)
                    if w and valid(home) then pcall(logLine, w, "dd_wxlog_crushed", p.name, home) end
                    S.dirty = true
                elseif not u then p.done = true
                else open = true end
            end
        end
        if open and not final and os.time() - (tonumber(c.at) or 0) < 60 then keep[#keep + 1] = c end
    end
    cal.crush = keep
end
-- The frost's own dead (the game's cold, not a step of ours): of the people alive when it began, those whose unit is
-- now dead. Someone merely gone from the village's people (made a retainer or soldier, left the regions, or gone from
-- the game) is not counted as dead and is no longer looked at.
KINDS.frost.lookCold = function(w, cal)
    local alive = S.alive0[cal.id]
    if type(alive) ~= "table" then return end
    local now = {}
    for _, p in ipairs(villagers(w)) do now[p.key] = true end
    local ours, have = {}, {}
    for _, d in ipairs(cal.toll.dead) do ours[d.name] = true end
    for _, n in ipairs(cal.toll.coldDead) do have[n] = true end
    for key, name in pairs(alive) do
        if not now[key] then
            local u, dead = find(key), false
            if u then pcall(function() dead = u.dead == true end) end
            if dead and not ours[name] and not have[name] then
                cal.toll.coldDead[#cal.toll.coldDead + 1] = name; have[name] = true
                SH.mood.note(cal)                                            -- (a death; where is not known: the main region)
            end
            alive[key] = nil
        end
    end
end
-- Fires the mod did not light: the game's own lightning (Weather Events at Difficult) and fire that spread. Every
-- building of the player's found on fire during a storm or drought, unless it already burned when it began.
KINDS.thunder.lookFires = function(cal, T)
    local t = cal.toll
    t.spread = type(t.spread) == "table" and t.spread or {}
    for _, e in ipairs(T.all) do
        if e.fire and e.t ~= FIELD and not cal.hit[e.key] and not (type(cal.fire0) == "table" and cal.fire0[e.key]) and not t.spread[e.key] then
            t.spread[e.key] = "the " .. nameOf(e)
            SH.mood.mark(cal, e)
            S.dirty = true
        end
    end
end
local function finish(w, D, cal, lv, lvKey)
    local T = survey(w)
    for _, st in ipairs(cal.plan or {}) do                         -- whatever of the toll had not come yet
        if not st.done then st.done = true; pcall(doStep, w, D, cal, st, T, lv) end
    end
    letGo(w, D, cal)
    -- the last look at the crushed and the frost's dead (only those really dead are named)
    pcall(KINDS.gale.lookCrushed, w, cal, true)
    if S.alive0[cal.id] then
        pcall(KINDS.frost.lookCold, w, cal)
        table.sort(cal.toll.coldDead)
        S.alive0[cal.id] = nil
    end
    -- the fires, the mod's own and the others: a building gone from the village now was taken by the fire; one still
    -- standing only had a fire break out (tollText)
    local t = cal.toll
    if cal.kind == "thunder" or cal.kind == "drought" or #t.burned > 0 then
        local Tn = survey(w)
        if cal.kind == "thunder" or cal.kind == "drought" then pcall(KINDS.thunder.lookFires, cal, Tn) end
        local took, at = {}, {}
        local burnReg = type(t.burnReg) == "table" and t.burnReg or {}     -- (the regions of what caught fire: SH.mood.mark)
        for i, n in ipairs(t.burned) do
            local key = type(t.burnKeys) == "table" and t.burnKeys[i] or nil
            if key and not Tn.byKey[key] then took[#took + 1] = n; SH.mood.note(cal, nil, burnReg[key]) else at[#at + 1] = n end
        end
        for key, n in pairs(type(t.spread) == "table" and t.spread or {}) do
            if Tn.byKey[key] then at[#at + 1] = n else took[#took + 1] = n; SH.mood.note(cal, nil, burnReg[key]) end
        end
        table.sort(took); table.sort(at)
        t.fireTook, t.fireAt = took, at
    end
    local K = KINDS[cal.kind]
    local text = tollText(cal)
    local eased = logLine(w, "dd_wxlog_over", nil, T.actor)
    -- nothing lost, and the game's log has said the weather eased: no message on top of it (the player gets too many)
    if not (eased and text == tr("The village came through it without loss.")) then tell(tr(K.afterTitle), text, true) end
    aftermath(w, D, cal)
    local would = {}
    for id, n in pairs(cal.toll.would) do would[#would + 1] = id .. " x" .. n end
    table.sort(would)
    remember(D, w.day, K.title .. " (severity " .. cal.sev .. ", " .. (cal.how == "sky" and "the sky held by the mod" or "the game's own weather") .. "): " .. text ..
        (#would > 0 and (" [waited for tests: " .. table.concat(would, ", ") .. "]") or ""))
    D.cal = nil
    scheduleAfter(w, D, lvKey, cal, w.day)
end
if Bridge.TESTKIT and type(S.test) == "table" then       -- (for the desk tests of the mood after a calamity: seen only there)
    S.test.toll = { new = newToll, step = doStep, aftermath = aftermath, finish = finish, world = world, data = levelData, survey = survey }
end
-- a calamity ended early (switched off, another game, too old): put back what it holds; no more toll
local function callOff(w, D, why)
    local cal = D.cal
    if not cal then return end
    letGo(w, D, cal)
    -- (anyone crushed under a roof it already brought down is still named, in the history)
    if w then pcall(KINDS.gale.lookCrushed, w, cal, true) end
    local crushed = {}
    for _, d in ipairs(cal.toll and cal.toll.dead or {}) do if d.cause == "crushed" then crushed[#crushed + 1] = d.name end end
    remember(D, w and w.day or 0, KINDS[cal.kind].title .. " was called off: " .. tostring(why) .. (#crushed > 0 and ("; crushed under a falling roof: " .. table.concat(crushed, ", ")) or ""))
    D.cal = nil
    S.dirty = true
end
-- the mod's own hailstones (weather_hail.lua, part of this feature): loaded once per load of this file
local HAIL_FILE = Bridge.dir .. "plugins/weather/hail.lua"        -- (Scripts/weather_hail.lua until it moved here)
local HailLib, hailError, hailText = nil, nil, nil
-- fresh = true: read the file again and reload it when its text changed (the step command and the start of each
-- hail; ticks use the cached copy)
local function hailLib(fresh)
    if HailLib and not fresh then return HailLib end
    local f = io.open(HAIL_FILE, "r")
    if not f then hailError = "weather_hail.lua is missing"; return HailLib end
    local text = f:read("*a")
    f:close()
    if HailLib and text == hailText then return HailLib end
    local chunk, err = load(text, "=weather_hail", "t", _ENV)
    if not chunk then hailError = tostring(err); return HailLib end
    local ok, lib = pcall(chunk)
    if not ok or type(lib) ~= "table" then hailError = tostring(lib); return HailLib end
    HailLib, hailText = lib, text
    return HailLib
end
local function rage(w, D, cal, lv, lvKey)
    local K = KINDS[cal.kind]
    local progress = (w.clock - (cal.start or w.clock)) / math.max(0.05, cal.dur or 1)
    if progress < -0.5 or progress > 6 then callOff(w, D, "its time does not fit this game's calendar (another save?)"); scheduleAfter(w, D, lvKey, nil, w.day); return end
    -- the sky a storm holds is read afresh each tick, so a change to a kind's sky reaches one already raging
    if cal.how == "sky" and K.hold then local okh, h = pcall(K.hold, cal.sev); if okh and type(h) == "table" then cal.hold = h end end
    if cal.hold and can("SKY") then
        pull("SKY", function() holdSky(w.tc, cal.hold) end)
        pull("SKY_NOW", function() hurrySky(w.tc, cal.hold, tonumber(CONFIG.SKY_RAGE_RATE) or 0.2) end)
        if cal.hold.windTarget and CONFIG.GUSTS ~= false then pull("SKY_NOW", function() gust(w.tc, cal, cal.hold.windTarget) end) end
    end
    -- the trees' wind past the game's cap, every frame from the camera pawn's tick (see "the real gale" below):
    -- renewed each weather tick for 5 s, so it fades by itself when the calamity ends or the feature stops
    local RG = REAL_GALE_OF[cal.kind]
    if RG and CONFIG.REAL_GALE ~= false and Bridge.weatherGale then
        local f = math.min(1, (tonumber(cal.sev) or 1) / 3)
        pcall(Bridge.weatherGale, 1 + (RG.level - 1) * f, 5, RG.gust, RG.boost * f)
    end
    -- the mod's own hailstones fall in front of the camera while hail rages (weather_hail.lua)
    if cal.kind == "hail" and CONFIG.HAILSTONES == true and progress >= 0.05 and progress <= 0.95 then
        local H = hailLib(S.ticks % 10 == 0)                             -- a changed weather_hail.lua is picked up
        if H then
            local power = (tonumber(cal.sev) or 1) / 3
            local ok, e = pcall(H.keepPouring, power)
            if not ok then S.actProblem = "hailstones: " .. tostring(e) end
            -- the falling mass (the snow emitter run fast) and the white ground under it
            if H.keepFx then
                local ok2, e2 = pcall(H.keepFx, power)
                if not ok2 then S.actProblem = "hail fx: " .. tostring(e2) end
            end
        end
    end
    if cal.parch and can("DROUGHT") then pull("DROUGHT", function() holdDrought(w.tc, cal, cal.parch) end) end
    -- the steps that are due, one a tick (several in one tick only at the end)
    local stepped = false
    for _, st in ipairs(cal.plan or {}) do
        if not st.done and progress >= st.at then
            st.done = true
            stepped = true
            local ok, e = pcall(doStep, w, D, cal, st, survey(w), lv)
            if not ok then S.actProblem = st.act .. ": " .. tostring(e) end
            S.dirty = true
            break
        end
    end
    -- the village and its people are each read once at most on a tick, for whoever needs them below
    local T5, folk = nil, nil
    local function village() T5 = T5 or survey(w); return T5 end
    -- what the game does meanwhile: the people under a fallen roof, the frost's dead, fires the mod did not light
    if type(cal.crush) == "table" and #cal.crush > 0 then pcall(KINDS.gale.lookCrushed, w, cal, false) end
    if cal.kind == "frost" and S.ticks % 5 == 0 then pcall(KINDS.frost.lookCold, w, cal) end
    if (cal.kind == "thunder" or cal.kind == "drought") and S.ticks % 5 == 0 then pcall(function() KINDS.thunder.lookFires(cal, village()) end) end
    if K.standDown and can("PAUSE") and S.ticks % 5 == 0 then standDown(w, D, cal, village()) end
    if K.pace ~= 1 and can("PACE") then
        if S.ticks % 2 == 0 then folk = villagers(w); pace(w, K.pace, folk) end
    elseif next(S.speed) ~= nil then releaseAllPace() end          -- the pace switched off while it rages: put back now
    -- people out of doors go home and are held there (SH): on every tick; is a building burning is looked at every
    -- fifth tick, right after a step of the toll (it may have lit a fire), and before anybody is taken at all
    if K.standDown and can("SHELTER") and (tonumber(cal.sev) or 1) >= (tonumber(CONFIG.SHELTER_MIN_SEV) or 2) then
        local fire = nil
        if S.ticks % 5 == 0 or stepped or SH.state().fire == nil then
            local okf, T = pcall(village)
            if okf then fire = SH.burning(T) end
        end
        local ok, e = pcall(SH.pass, w, cal, folk, fire)
        if not ok then S.actProblem = "shelter: " .. tostring(e); SH.fail(e) end
    end
    if progress >= 1 then finish(w, D, cal, lv, lvKey) end
end
local function step(w, D, lv, lvKey)
    local K = { day0 = w.day, yd0 = w.yd, year0 = w.year }
    local cal = D.cal
    if S.gloomTest and os.time() - (tonumber(S.gloomTest.at) or 0) >= 30 then           -- the GLOOM test's fog put back
        local was = tonumber(S.gloomTest.was) or 0
        S.gloomTest = nil
        pcall(function() w.tc.fogLevel = was end)
    end
    if S.darkTest and os.time() - (tonumber(S.darkTest.at) or 0) >= 30 then             -- the DARK test's exposure put back
        local was = tonumber(S.darkTest.was)
        S.darkTest = nil
        local a = sunActor()
        if a and was then pcall(function() a.globalExposure = was end) end
    end
    -- a storm's darkness: the sun's exposure eased down while the sky gathers and rages (DARK), and back after
    local dark = cal and ((cal.phase == "raging" and cal.hold) or (cal.phase == "omen" and cal.gather)) and DARK_OF[cal.kind]
    if dark and can("DARK") and not S.darkTest then
        local a = sunActor()
        if a then
            if cal.expoWas == nil then cal.expoWas = tonumber(a.globalExposure); S.dirty = true end
            local base = tonumber(cal.expoWas)
            if base and base > 0 then
                local want = base * (1 - (1 - dark) * math.min(1, (tonumber(cal.sev) or 1) / 3))
                -- smoothly, by the clock (see SMOOTH_RATE): about 13 s from a clear day to a storm's dark
                pull("DARK", function() smoothTo("sun", "globalExposure", want, cal.phase == "raging" and SMOOTH_RATE.globalExposure or SMOOTH_RATE.globalExposure * 0.6) end)
            end
        end
    elseif S.expoBack and not S.darkTest then
        -- (put back whether or not the lever is still switched on: a switch turned off must not leave the day dark)
        local a = sunActor()
        local oke = a and pcall(function()
            local e, to = tonumber(a.globalExposure) or S.expoBack, S.expoBack
            if math.abs(to - e) > 0.01 then smoothTo("sun", "globalExposure", to, SMOOTH_RATE.globalExposure * 0.6)
            else a.globalExposure = to; S.expoBack = nil end
        end)
        if not oke then S.expoBack = nil end                         -- no sun on this map, or the write threw
    end
    -- a storm's gloom: the fog eased toward the kind's level while it rages (GLOOM), and back to the game's after
    if cal and cal.phase == "raging" and cal.hold and can("GLOOM") then
        local g = (GLOOM_OF[cal.kind] or 0) * ((tonumber(cal.sev) or 1) / 3)
        if g > 0 then
            if cal.fogWas == nil then cal.fogWas = num(w.tc.fogLevel); S.dirty = true end
            pull("GLOOM", function() smoothTo("tc", "fogLevel", g, 0.04) end)
        end
    elseif S.fogBack then
        -- (the same: the fog goes back whether or not the lever is still switched on)
        local okf = pcall(function()
            local f, to = num(w.tc.fogLevel), tonumber(S.fogBack) or 0
            if math.abs(to - f) > 0.02 then smoothTo("tc", "fogLevel", to, 0.04) else w.tc.fogLevel = to; S.fogBack = nil end
        end)
        if not okf then S.fogBack = nil end
    end
    -- the sky clearing after a calamity (letGo): only while no new calamity holds the sky
    if S.clearing then
        if cal and (cal.hold or cal.gather) or type(w.clock) ~= "number" or w.clock > (tonumber(S.clearing.untilClock) or 0) or w.clock < (tonumber(S.clearing.untilClock) or 0) - 2 then
            S.clearing = nil
        else
            pull("SKY_NOW", function() hurrySky(w.tc, S.clearing.to, tonumber(CONFIG.SKY_RAGE_RATE) or 0.2) end)
        end
    end
    if not cal then
        local n = D.next
        -- a plan made at another level, or one left far behind (another save): planned afresh
        if type(n) ~= "table" or (n.level ~= lvKey and not n.forced) or w.day > (tonumber(n.day) or 0) + lv.wait + 30 then
            D.next = planNext(lvKey, D.seed, math.max(w.day, graceOf(lv)), K)
            S.dirty = true
            return
        end
        if w.day < n.day - lv.omen then return end
        if not n.forced then
            if w.people < CONFIG.MIN_PEOPLE or not kindOn(n.kind) or w.day < graceOf(lv) then
                D.next = planNext(lvKey, D.seed, math.max(w.day, graceOf(lv)), K); S.dirty = true; return
            end
        end
        D.cal = newCalamity(w, n)
        D.next = nil
        S.dirty = true
        omen(w, D, D.cal, lv)
        return
    end
    -- the sky gathers before it breaks: the game eases its weather toward a target over hours, so a short calamity
    -- (hail lasts under a day) was over before the sky had turned (seen 2026-12-01: rain 0.14, snow 0.21 at its end).
    -- The same targets are held from SKY_LEAD_DAYS before it comes; the game takes its own weather back if it never does.
    if cal.phase == "omen" and can("SKY") and type(w.clock) == "number" and w.clock >= cal.day - (tonumber(CONFIG.SKY_LEAD_DAYS) or 0.4) then
        local Kg = KINDS[cal.kind]
        if Kg.hold then
            if type(cal.skyWas) ~= "table" then cal.skyWas = skyTargets(w.tc); S.dirty = true end
            cal.gather = type(cal.gather) == "table" and cal.gather or Kg.hold(cal.sev)
            pull("SKY", function() holdSky(w.tc, cal.gather) end)
            pull("SKY_NOW", function() hurrySky(w.tc, cal.gather, tonumber(CONFIG.SKY_GATHER_RATE) or 0.06) end)
        end
    end
    -- the day before it comes, a reminder in the game's log (no message): an omen three days old is easily forgotten.
    -- Only when the mod holds the sky (else the game's own weather decides the day) and the omen was not today's.
    if cal.phase == "omen" and not cal.reminded and can("SKY") and w.day > (tonumber(cal.omenDay) or w.day) and cal.day - w.day == 1 then
        cal.reminded = true; S.dirty = true
        logLine(w, "dd_wxlog_omen", tr(KINDS[cal.kind].omenTitle) .. " (" .. within(1) .. ")", survey(w).actor)
    end
    if cal.phase == "omen" and w.day >= cal.day then cal.phase = "waiting"; cal.waitUntil = cal.day + lv.wait; S.dirty = true end
    if cal.phase == "waiting" then
        local K2 = KINDS[cal.kind]
        if can("SKY") then begin(w, D, cal, lv, "sky")
        elseif K2.match(skyOf(w.tc), w.temp) then begin(w, D, cal, lv, "game")
        elseif w.day > (cal.waitUntil or cal.day) then
            tell(tr("Spared"), tr(K2.passBy), false)
            remember(D, w.day, K2.title:lower() .. " passed us by (the game's weather never turned)")
            D.cal = nil
            scheduleAfter(w, D, lvKey, nil, w.day)
        end
        return
    end
    if cal.phase == "raging" then rage(w, D, cal, lv, lvKey) end
end

-- ---------------------------------------------------------------- the year, the wrath, the game's own setting
local function yearOf(w, D, lvKey)
    local y = D.year
    if type(y) ~= "table" or y.y ~= w.year or y.level ~= lvKey then
        local told = type(y) == "table" and y.y == w.year and y.told or false
        local wr = wrathOfYear(lvKey, D.seed, w.year)
        D.year = { y = w.year, wrath = wr or false, told = told and (type(y) == "table" and y.wrath == wr), level = lvKey }
        S.dirty = true
        y = D.year
    end
    if y.wrath and not y.told then
        local W = WRATHS[y.wrath]
        if W.announce[w.month] or W.months[w.month] then
            y.told = true
            tell(tr("A year of wrath: {title}", { title = tr(W.title) }), tr(W.omen), true)
            local T = survey(w)
            logLine(w, "dd_wxlog_wrath", nil, T.actor)
            remember(D, w.day, "a year of wrath: " .. W.title)
            S.dirty = true
        end
    end
end
-- between calamities a year of wrath keeps its sky (SKY), its damp (SPOIL) and its drought (DROUGHT)
local function ambient(w, D)
    local wr = D.year and D.year.wrath and WRATHS[D.year.wrath] or nil
    local raging = D.cal ~= nil and D.cal.phase == "raging"
    local want = (wr and not raging) and wr.ambient(w.month, w.day, D.seed) or nil
    if want and want.sky and can("SKY") then pull("SKY", function() holdSky(w.tc, want.sky) end) end
    if not raging then
        if want and want.spoil and can("SPOIL") then
            if S.spoilFactor ~= want.spoil then pull("SPOIL", function() raiseSpoil(want.spoil) end) end
            S.spoilWhy = "wrath"
        elseif S.spoilWhy == "wrath" then pcall(restoreSpoil) end
    end
    D.ambient = type(D.ambient) == "table" and D.ambient or {}
    if want and want.drought and can("DROUGHT") and not raging then pull("DROUGHT", function() holdDrought(w.tc, D.ambient, want.drought) end)
    elseif D.ambient.droughtWas then pcall(releaseDrought, w.tc, D.ambient) end      -- (released with the lever switched off too)
end
local function gameSetting(w, D, lvKey)
    -- (switched off while the game's setting is raised: this still runs, to put the setting back)
    local on = can("GAME_SETTING")
    if S.ticks % 20 ~= 1 or (not on and D.damageWas == nil) then return end
    local gi = FindFirstOf("MLGameInstance")
    if not valid(gi) then return end
    local cur = math.floor(num(gi.gameSetup.currentGameSetup.weatherDamage))
    local wantTwo = on and (lvKey == "brutal" or lvKey == "extreme")
    if wantTwo and cur < 2 then
        if pull("GAME_SETTING", function() gi.gameSetup.currentGameSetup.weatherDamage = 2 end) then
            if D.damageWas == nil then D.damageWas = cur end
            S.dirty = true
            note("the game's own Weather Events raised from " .. cur .. " to 2 (Difficult)")
        end
    elseif not wantTwo and D.damageWas ~= nil then
        local was = math.floor(num(D.damageWas))
        if cur == 2 and was < 2 then pcall(function() gi.gameSetup.currentGameSetup.weatherDamage = was end) end
        D.damageWas = nil
        S.dirty = true
    end
end

-- ---------------------------------------------------------------- watching a test step for a while
local function watches(w)
    local sw = S.watch.sky
    if sw and sw.open then
        local ok, v = pcall(function() return w.tc.targetCloudiness end)
        if ok and type(v) == "number" and math.abs(v - sw.want) > 0.001 then
            sw.open = false; sw.result = string.format("the game replaced the written %.2f with %.2f after %.2f game days", sw.want, v, w.clock - sw.clock)
        elseif w.clock - sw.clock >= 2 then
            sw.open = false; sw.result = string.format("the game kept the written %.2f for two game days", sw.want)
        end
    end
    local th = S.watch.thunder
    if th and th.open and os.time() - th.at >= 20 then
        local fires = 0
        for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do pcall(function() if b:IsValid() and b.onFire == true then fires = fires + 1 end end) end
        th.open = false
        th.result = "buildings on fire 20 s after the flash: " .. fires .. " (before: " .. th.fires .. ")"
    end
    local fw = S.watch.fire
    if fw and fw.open and os.time() - fw.at >= 30 then
        fw.open = false
        local b = find(fw.path)
        if not b then fw.result = "30 s later the building is gone"
        else pcall(function() fw.result = string.format("30 s later: onFire %s, fireAmt %.2f", tostring(b.onFire), num(b.fireAmt)) end) end
    end
    -- (the SHELTER test's person is led and described by SH.tick, on every tick)
end

-- ---------------------------------------------------------------- every few seconds
local function quietAll(w, D, why)
    if D then
        if D.cal then callOff(w, D, why) end
        wakeOwn(w, D)
        -- (both put back whether or not their levers are still switched on)
        if D.ambient and D.ambient.droughtWas then pcall(releaseDrought, w.tc, D.ambient) end
        if D.damageWas ~= nil then
            local gi = FindFirstOf("MLGameInstance")
            if valid(gi) then
                local was = math.floor(num(D.damageWas))
                pcall(function() if math.floor(num(gi.gameSetup.currentGameSetup.weatherDamage)) == 2 and was < 2 then gi.gameSetup.currentGameSetup.weatherDamage = was end end)
            end
            D.damageWas = nil
            S.dirty = true
        end
    end
    pcall(restoreSpoil)
    releaseAllPace()
    pcall(SH.release, why, false, true)                              -- nobody stays held at home (the test person neither)
    pcall(SH.mood.clear)                                             -- the malus a calamity left on a region's approval
    -- step() does not run while the weather is off: the dark and the fog a storm left (letGo) are put back here, at
    -- once, and the sky is no longer hurried. (With SMOOTH_TASK on, a step toward the storm's dark may still be
    -- queued: dropped first, or it would be written over what is put back here.)
    if type(S.smooth) == "table" then S.smooth["sun.globalExposure"], S.smooth["tc.fogLevel"] = nil, nil end
    if S.expoBack then
        local a, to = sunActor(), tonumber(S.expoBack)
        if a and to then pcall(function() a.globalExposure = to end) end
        S.expoBack = nil
    end
    if S.fogBack then
        local to = tonumber(S.fogBack) or 0
        if w and w.tc then pcall(function() w.tc.fogLevel = to end) end
        S.fogBack = nil
    end
    S.clearing = nil
end
local function run()
    S.ticks = S.ticks + 1
    -- once per start of the Lua side: spoilage rates raised before a restart of the mod are put back
    if not S.runtimeChecked then
        S.runtimeChecked = true
        local t = loadLua(RUNTIME_FILE, "=weather_runtime")
        if t and type(t.spoil) == "table" and next(S.spoil) == nil then S.spoil = t.spoil; pcall(restoreSpoil) end
    end
    local lvKey = levelKey()
    local w = world()
    if not w then return end
    local D = levelData()
    if S.afterLoad then
        -- another game (or another save's records): what this feature held for a while is put back; a calamity the
        -- loaded records still show raging keeps its pauses, every other pause of ours is lifted
        S.afterLoad = false
        pcall(restoreSpoil)
        releaseAllPace()
        S.alive0 = {}
        -- the people held at home belong to the game that was left: forgotten without an order (the loaded game's
        -- people are looked through once instead, SH.sweep)
        SH.forget(true)
        -- (what was remembered to ease back belongs to the game that was left; a gale still blowing lapses by itself)
        S.expoBack, S.fogBack, S.clearing = nil, nil, nil
        if not (D.cal and D.cal.phase == "raging") then wakeOwn(w, D) end
        if D.cal and D.cal.droughtWas and D.cal.phase ~= "raging" and can("DROUGHT") then pcall(releaseDrought, w.tc, D.cal) end
    end
    -- shelter, calamity or not: the looks after letting go, the lever switched off, the watched test person
    local oks, es = pcall(SH.tick, w)
    if not oks then S.actProblem = "shelter: " .. tostring(es); pcall(SH.release, "an error", false, true) end
    pcall(SH.mood.tick)
    if not lvKey then
        if not S.quiet then quietAll(w, D, CONFIG.ENABLED and "the weather was set to off" or "the feature was switched off"); S.quiet = true end
        if next(D.paused) and S.ticks % 5 == 0 then wakeOwn(w, D) end
        if S.dirty then save() end
        return
    end
    S.quiet = false
    local lv = LEVELS[lvKey]
    watches(w)
    gameSetting(w, D, lvKey)
    yearOf(w, D, lvKey)
    local ok, e = pcall(step, w, D, lv, lvKey)
    if ok then S.stepProblem = nil else S.stepProblem = tostring(e) end
    ambient(w, D)
    if not (D.cal and D.cal.phase == "raging") and next(D.paused) and S.ticks % 5 == 0 then wakeOwn(w, D) end
    if S.dirty then save() end
end
local cmd_hail_step = function(args)
    local H = hailLib(true)
    if not H then return { ok = false, error = "weather_hail.lua could not be loaded: " .. tostring(hailError) } end
    return H.step(args)
end
local function tick()
    local t0 = os.clock()
    local HG = Bridge.G.hail
    if type(HG) == "table" and ((type(HG.stones) == "table" and #HG.stones > 0) or (type(HG.buckets) == "table" and #HG.buckets > 0)) and hailLib(S.ticks % 10 == 0) then pcall(HailLib.sweep) end
    local ok, e = pcall(run)
    S.tickMs = (os.clock() - t0) * 1000
    if not ok then error(e, 0) end
end

-- ---------------------------------------------------------------- the test steps (each: ONE never-run call)
-- where: "your save" (right after saving, it changes almost nothing) or "a throwaway save" (it destroys something).
local STEPS = {
    { id = "LOGWORDS", where = "your save, right after saving", what = "adds this feature's words to the game's two log text tables (a copy of the row fire_started with its texts changed: the kind of write already proven on the event and letter tables)" },
    { id = "LOG", needs = "LOGWORDS", where = "your save, right after saving", what = "posts one line in the game's log: \"The weather is watched (a test line from the Domesday mod).\"" },
    { id = "SPOIL", where = "your save, right after saving", what = "raises Wheat Grain's spoilage rate by 0.01 and puts it back in the same call (the first write on the item table)" },
    { id = "GAME_SETTING", where = "your save, right after saving", what = "writes the game's Weather Events setting with the value it already has (no change)" },
    { id = "STORES", where = "your save, right after saving", what = "takes 1 firewood from the stores with the game's own consumeGood" },
    { id = "SKY", where = "your save, right after saving", what = "moves the sky's target cloudiness by 0.1, once; the feature then watches whether the game keeps it (weather_status, tests)" },
    { id = "SKY_NOW", needs = "SKY", where = "your save, right after saving", what = "writes the sky's present cloudiness (not its target) 0.4 darker, once; the game then eases it back toward its own target over the following days" },
    { id = "DARK", needs = "SKY", where = "your save, right after saving", what = "lowers the sun's exposure (the map's DirectionalLightActor_C, globalExposure) to half for 30 seconds, then puts it back: does the day go dark?" },
    { id = "GLOOM", needs = "SKY", where = "your save, right after saving", what = "writes the game's fog level to 0.6 for 30 seconds, then puts back what it was (the first write of fogLevel): does the day turn darker and murkier?" },
    { id = "DROUGHT", where = "your save, right after saving", what = "writes the game's drought flag with the value it already has (no change). What the game does with a drought of ours is first seen in a real one: let that be on a throwaway save" },
    { id = "SHELTER", where = "your save, right after saving", what = "sends one idle villager home (a copy of the Going Home task somebody of the same house is on, else a walk order to the house), holds them there, and lets them go after three minutes; act = \"hold\", \"release\" or \"look\" does each by hand" },
    { id = "THUNDER", where = "a throwaway save", what = "calls the game's own thunder once: a flash and its sound near the camera, and only while the game's own thunderstorm is on and it rains hard, else nothing. By the reading of the game's code (untested in play) one flash in 50 sets a random building of the whole map on fire, only on Difficult weather, in a damaging rain, after day 300" },
    { id = "FIRE", where = "a throwaway save", what = "sets the most isolated small flammable workplace on fire" },
    { id = "DEMOLISH", where = "a throwaway save", what = "demolishes, with refund, an unfinished building site (or, with go = \"any\", the smallest finished workplace)" },
    { id = "COLLAPSE", where = "a throwaway save", what = "brings down the roof of a workplace that nobody works in" },
    { id = "CROPS", where = "a throwaway save", what = "wipes the crop of an unsown field, or of the smallest one (the ploughing is kept)" },
    { id = "DEATH", where = "a throwaway save", what = "one villager dies (just_die): an adult of a family with another adult in it" },
}
local function stepOf(id) for _, st in ipairs(STEPS) do if st.id == id then return st end end return nil end
local function nextStep() for _, st in ipairs(STEPS) do if not proven(st.id) then return st.id .. " (" .. st.where .. ")" end end return "none: every lever is proven" end
local RUN = {}
function RUN.LOGWORDS(w)
    Bridge.log("weather_step LOGWORDS: adding rows to the log text tables")
    local n, tables = ensureLogWords()
    if tables == 0 then return { ok = false, error = "the game's log text tables are not loaded" } end
    S.logWordsWorld = w.meName
    return { did = "added or updated " .. n .. " entries in " .. tables .. " log text tables", saw = "rows dd_wxlog_* present" }
end
function RUN.LOG(w)
    if S.logWordsWorld ~= w.meName then ensureLogWords(); S.logWordsWorld = w.meName end
    local T = survey(w)
    local actor = T.actor
    if not actor then return { ok = false, error = "no building to attach the line to" } end
    local l = actor:K2_GetActorLocation()
    local before = #w.me.log
    Bridge.log("weather_step LOG: addLog with dd_wxlog_test")
    w.me:addLog(FName("pop"), "dd_wxlog_test+: weather", "", 0, { X = l.X, Y = l.Y, Z = l.Z }, actor)
    -- only the list's length: reading an entry's text (an FString inside a list of structs) is a crash risk
    -- (BRIDGE_GUIDE.md, crash of 2026-12-01 09:47)
    local saw = "log entries " .. before .. " -> " .. #w.me.log
    return { did = "posted one line in the game's log", saw = saw .. ". Look at the log on screen: does it read \"The weather is watched ...: weather\"?" }
end
function RUN.SPOIL()
    local dt = find(T_ITEMS)
    if not dt then return { ok = false, error = "the item table is not loaded" } end
    local row = dt:FindRow("1")
    local orig = row.spoilageRate
    Bridge.log("weather_step SPOIL: DT_Items 1 spoilageRate " .. tostring(orig) .. " -> +0.01 and back")
    row.spoilageRate = orig + 0.01
    local mid = dt:FindRow("1").spoilageRate
    row.spoilageRate = orig
    local after = dt:FindRow("1").spoilageRate
    local good = math.abs(mid - (orig + 0.01)) < 1e-5 and math.abs(after - orig) < 1e-6
    return { ok = good, did = "wrote Wheat Grain's spoilage rate and put it back", saw = string.format("before %.4f, written %.4f, back %.4f", orig, mid, after) }
end
function RUN.GAME_SETTING()
    local gi = FindFirstOf("MLGameInstance")
    if not valid(gi) then return { ok = false, error = "no game instance" } end
    local v = gi.gameSetup.currentGameSetup.weatherDamage
    Bridge.log("weather_step GAME_SETTING: weatherDamage " .. tostring(v) .. " written with the same value")
    gi.gameSetup.currentGameSetup.weatherDamage = v
    local back = gi.gameSetup.currentGameSetup.weatherDamage
    return { ok = num(back) == num(v), did = "wrote Weather Events with its own value", saw = "before " .. tostring(v) .. ", after " .. tostring(back) }
end
function RUN.STORES(w)
    local T = survey(w)
    local holder, has = holderOf(T, ITEM_FIREWOOD)
    if not holder or has < 1 then return { ok = false, error = "no building of the main region holds firewood" } end
    local before = stockOf(w.region, ITEM_FIREWOOD)
    Bridge.log("weather_step STORES: consumeGood(216, 1) at the " .. nameOf(holder))
    local ret = w.region:consumeGood(ITEM_FIREWOOD, 1, holder.obj, false, false, false)
    local after = stockOf(w.region, ITEM_FIREWOOD)
    local _, hasAfter = holderOf(survey(w), ITEM_FIREWOOD)
    return { ok = after == before - 1, did = "took 1 firewood from the " .. nameOf(holder), saw = "region firewood " .. before .. " -> " .. after .. ", the store's " .. has .. " -> " .. tostring(hasAfter) .. ", returned " .. tostring(ret) }
end
function RUN.SKY(w)
    local tc = w.tc
    local cur = num(tc.targetCloudiness)
    local want = cur <= 0.9 and cur + 0.1 or cur - 0.1
    Bridge.log(string.format("weather_step SKY: targetCloudiness %.3f -> %.3f", cur, want))
    tc.targetCloudiness = want
    local back = num(tc.targetCloudiness)
    S.watch.sky = { open = true, want = want, clock = w.clock }
    return { ok = math.abs(back - want) < 0.001, did = "moved the sky's target cloudiness once", saw = string.format("before %.3f, written %.3f, read back %.3f; watched for two game days (weather_status, tests.sky)", cur, want, back) }
end
function RUN.SKY_NOW(w)
    local tc = w.tc
    local cur = num(tc.cloudiness)
    local want = cur <= 0.6 and cur + 0.4 or cur - 0.4
    Bridge.log(string.format("weather_step SKY_NOW: cloudiness (present, not target) %.3f -> %.3f", cur, want))
    tc.cloudiness = want
    local back = num(tc.cloudiness)
    -- (nothing is watched after this one: it is seen in the sky at once, so its entry is closed from the start)
    S.watch.skyNow = { open = false, want = want, clock = w.clock, result = string.format("wrote the present cloudiness %.2f once; nothing more is watched", want) }
    return { ok = math.abs(back - want) < 0.001, did = "wrote the sky's present cloudiness once",
        saw = string.format("before %.3f, written %.3f, read back %.3f. Look at the sky: it should have turned %s at once", cur, want, back, want > cur and "darker and greyer" or "clearer") }
end
function RUN.DARK(w)
    local a = sunActor()
    if not a then return { ok = false, error = "no DirectionalLightActor_C on this map" } end
    local was = tonumber(a.globalExposure)
    if not was or was <= 0 then return { ok = false, error = "the sun's exposure reads " .. tostring(was) } end
    Bridge.log(string.format("weather_step DARK: globalExposure %.3f -> %.3f for 30 s", was, was / 2))
    a.globalExposure = was / 2
    local back = tonumber(a.globalExposure)
    S.darkTest = { was = was, at = os.time() }
    return { ok = back ~= nil and math.abs(back - was / 2) < 0.001, did = "halved the sun's exposure (put back in 30 s)",
        saw = string.format("before %.3f, read back %.3f. Look now: has the day gone dark? It comes back in 30 seconds", was, back or -1) }
end
function RUN.GLOOM(w)
    local tc = w.tc
    local was = num(tc.fogLevel)
    Bridge.log(string.format("weather_step GLOOM: fogLevel %.3f -> 0.600 for 30 s", was))
    tc.fogLevel = 0.6
    local back = num(tc.fogLevel)
    S.gloomTest = { was = was, at = os.time() }
    return { ok = math.abs(back - 0.6) < 0.001, did = "wrote the game's fog level to 0.6 (put back in 30 s)",
        saw = string.format("before %.3f, read back %.3f. Look now: is the day darker and murkier? It goes back in 30 seconds", was, back) }
end
function RUN.DROUGHT(w)
    local tc = w.tc
    local v = tc.isDrought == true
    Bridge.log("weather_step DROUGHT: isDrought written with its own value " .. tostring(v))
    tc.isDrought = v
    local back = tc.isDrought == true
    return { ok = back == v, did = "wrote the drought flag with its own value", saw = "before " .. tostring(v) .. ", after " .. tostring(back) .. ", drought level " .. tostring(tc.droughtLevel) }
end
-- one person, watched: act = "send" (the default), "hold", "release" or "look"; how = "home" or "door"; child = true
-- (see SH.test). how = "garrison": the game's own way indoors built by hand, UNTESTED LIVE, for this step only:
--   weather_step { step = "SHELTER", go = true, how = "garrison" }     one Garrison task (53) to the person's own Home
--   weather_step { step = "SHELTER", go = true, act = "look" }         did they go in, and when did they come out
function RUN.SHELTER(w, args) return SH.test(w, args or {}) end
function RUN.THUNDER(w)
    local fires = 0
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do pcall(function() if b:IsValid() and b.onFire == true then fires = fires + 1 end end) end
    local s = skyOf(w.tc)
    Bridge.log("weather_step THUNDER: spawnThunder()")
    w.tc:spawnThunder()
    S.watch.thunder = { open = true, at = os.time(), fires = fires }
    return { did = "called the game's own thunder once (a flash near the camera, if the game's thunderstorm is on and it rains hard; not a strike)", saw = string.format("raining %.2f at the time; buildings on fire before: %d; counted again after 20 s (weather_status, tests.thunder)", num(s.raining), fires) }
end
function RUN.FIRE(w)
    local T = survey(w)
    -- (never a logging camp: the test once burned the player's only one, with no timber left to rebuild it)
    local small = { [14] = true, [36] = true, [31] = true, [59] = true, [89] = true, [18] = true, [86] = true, [51] = true, [92] = true }
    local best, bestD = nil, -1
    for _, e in ipairs(T.all) do
        if e.flam and small[e.t] and not e.fire and not NEVER[e.t] then
            local near = math.huge
            for _, o in ipairs(T.all) do if o ~= e and o.flam then local d = (e.x - o.x) ^ 2 + (e.y - o.y) ^ 2; if d < near then near = d end end end
            if near > bestD then best, bestD = e, near end
        end
    end
    if not best then return { ok = false, error = "no small flammable workplace found" } end
    local may, whyNot = LEVERS.FIRE.may(best)
    if not may then return { ok = false, error = "the " .. nameOf(best) .. " at " .. best.key .. " is not one the game itself would set on fire (" .. tostring(whyNot) .. "): no call made" } end
    Bridge.log("weather_step FIRE: StartFire() on the " .. nameOf(best) .. " at " .. best.key)
    best.obj:StartFire()
    local on, amt = best.obj.onFire, num(best.obj.fireAmt)
    S.watch.fire = { open = true, path = pathOf(best.obj), at = os.time() }
    return { did = "set the " .. nameOf(best) .. " on fire (nearest other flammable building " .. math.floor(math.sqrt(bestD) / 100) .. " m away)", saw = "onFire " .. tostring(on) .. ", fireAmt " .. amt .. "; looked at again after 30 s (weather_status, tests.fire)" }
end
function RUN.DEMOLISH(w, args)
    local T = survey(w)
    local pick = nil
    -- (never a logging camp, built or not: the test once knocked down the site the player had placed to replace a
    -- burned camp, 2026-12-01; a timber producer is the town's way out)
    for _, e in ipairs(T.sites) do if not NEVER[e.t] and e.t ~= FIELD and e.t ~= 4 then pick = pick or e end end
    if not pick and args.go == "any" then
        for _, e in ipairs(T.all) do if e.built and not NEVER[e.t] and not HOUSES[e.t] and not STOREHOUSES[e.t] and not GRANARIES[e.t] and e.workers == 0 and e.t ~= FIELD and e.t ~= 4 then pick = pick or e end end
    end
    if not pick then return { ok = false, error = "no unfinished building site (place one, or use go = \"any\" for an empty finished workplace)" } end
    Bridge.log("weather_step DEMOLISH: demolish(true) on the " .. nameOf(pick) .. " at " .. pick.key)
    pick.obj:demolish(true)
    return { did = "demolished the " .. (pick.built and "" or "unfinished ") .. nameOf(pick) .. " with refund", saw = "the building object " .. (valid(pick.obj) and "is still there" or "is gone") .. ". Look for refunded goods and debris." }
end
function RUN.COLLAPSE(w)
    local T = survey(w)
    local pick = nil
    for _, e in ipairs(T.all) do
        if e.built and e.workers == 0 and not NEVER[e.t] and not HOUSES[e.t] and not STOREHOUSES[e.t] and not GRANARIES[e.t] and e.t ~= FIELD then pick = pick or e end
    end
    if not pick then return { ok = false, error = "no workplace without workers (unassign one first)" } end
    Bridge.log("weather_step COLLAPSE: collapseBuilding() on the " .. nameOf(pick) .. " at " .. pick.key)
    pick.obj:collapseBuilding()
    return { did = "brought down the " .. nameOf(pick), saw = "the building object " .. (valid(pick.obj) and "is still there" or "is gone") .. ". Look for debris and the log." }
end
function RUN.CROPS(w)
    local T = survey(w)
    local pick = nil
    for _, f in ipairs(T.fields) do if f.sown <= 0 then pick = f end end
    if not pick then
        local size = math.huge
        for _, f in ipairs(T.fields) do local ok, s = pcall(function() return f.obj:GetFieldSizeInMorgen() end); s = ok and num(s) or 1; if s < size then size, pick = s, f end end
    end
    if not pick then return { ok = false, error = "no field" } end
    Bridge.log("weather_step CROPS: eraseCrops(false) on " .. fieldName(pick) .. " at " .. pick.key)
    pick.obj:eraseCrops(false)
    return { did = "wiped the crop of " .. fieldName(pick), saw = "plants sown " .. pick.sown .. " -> " .. tostring(pick.obj.field_numSown) }
end
function RUN.DEATH(w)
    local pick = nil
    for _, p in ipairs(villagers(w)) do if (p.role == 0 or p.role == 1) and p.adultsInFamily >= 2 and not pick then pick = p end end
    if not pick then return { ok = false, error = "no adult of a family with two adults" } end
    local name = personName(pick.u)
    Bridge.log("weather_step DEATH: just_die() on " .. name)
    pick.u:just_die()
    return { did = name .. " died", saw = "dead " .. tostring(pick.u.dead) .. ". Look for the body, the burial problem, a log line, the approval." }
end

-- ---------------------------------------------------------------- commands
-- Run ONE test step. args: { step = "LOG", go = true }. Without go it only says what it would do. With forget = true
-- the step's lever is marked unproven again. With no step: the ladder, safest first.
local function cmd_step(args)
    args = args or {}
    local id = tostring(args.step or ""):upper()
    if id == "" then
        local list = {}
        for i, st in ipairs(STEPS) do list[#list + 1] = i .. ". " .. st.id .. (proven(st.id) and " (proven)" or "") .. ": " .. st.what .. ". Where: " .. st.where .. "." end
        return { ladder = list, next = nextStep(), how = "weather_step { step = \"<ID>\", go = true }: one never-run call; save first" }
    end
    local st = stepOf(id)
    if not st then return { ok = false, error = "no such step: " .. id } end
    loadProven()
    if args.forget then S.proven[id] = nil; saveProven(); return { ok = true, step = id, proven = false } end
    if not args.go then return { ok = false, step = id, wouldDo = st.what, where = st.where, proven = proven(id), how = "add go = true to run it" } end
    if st.needs and not proven(st.needs) then return { ok = false, step = id, error = "run " .. st.needs .. " first" } end
    local w = world()
    if not w then return { ok = false, step = id, error = "no settlement (is a game loaded?)" } end
    local ok, res = pcall(RUN[id], w, args)
    if not ok then
        S.broken[id] = tostring(res)
        Bridge.log("weather_step " .. id .. " failed: " .. tostring(res))
        return { ok = false, step = id, error = tostring(res), note = "not marked proven; the lever is set aside until the game is restarted" }
    end
    res = type(res) == "table" and res or {}
    if res.ok == false then res.step = id; res.proven = false; return res end
    -- (a run that says of itself that it proves nothing about the lever, the garrison test of SHELTER: answered, not recorded)
    if res.proves == false then res.ok, res.step, res.proven, res.proves = true, id, proven(id), nil; return res end
    S.proven[id] = { at = os.date("%Y-%m-%d %H:%M:%S"), saw = tostring(res.saw or ""), level = Bridge.levelName(), day = w.day }
    saveProven()
    S.broken[id] = nil
    res.ok, res.step, res.proven, res.next = true, id, true, nextStep()
    return res
end

-- Bring a calamity forward for a test. args: { kind = "thunder", days = 2, sev = 2 }: its omen now, it comes in `days`.
-- kind: thunder, hail, gale, flood, drought, frost, late_frost. replace = true ends one under way first.
local function cmd_soon(args)
    args = args or {}
    local kind = tostring(args.kind or "thunder")
    if not KINDS[kind] then return { ok = false, error = "kind is one of: " .. table.concat(KIND_ORDER, ", ") } end
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local lvKey = levelKey()
    if not lvKey then return { ok = false, error = "the weather is off (ENABLED or LEVEL)" } end
    local D = levelData()
    -- its own months only (a drought in January made no sense), unless anySeason = true
    if not args.anySeason and type(KINDS[kind].months) == "table" then
        local okm, m = pcall(function() return math.floor(num(w.tc.month)) end)
        if okm and m and not KINDS[kind].months[m] then
            local list = {}
            for mm in pairs(KINDS[kind].months) do list[#list + 1] = MONTH_NAMES[mm] or tostring(mm) end
            table.sort(list)
            return { ok = false, error = KINDS[kind].title .. " does not come in " .. tostring(MONTH_NAMES[m] or m) .. " (its months: " .. table.concat(list, ", ") .. "); add anySeason = true to force it" }
        end
    end
    if D.cal and not args.replace then return { ok = false, error = "a calamity is under way (" .. D.cal.kind .. ", " .. D.cal.phase .. "): add replace = true" } end
    if D.cal then callOff(w, D, "replaced by a test") end
    local days = math.floor(clamp(tonumber(args.days) or 2, 0, 60))
    local sev = math.floor(clamp(tonumber(args.sev) or LEVELS[lvKey].sev[#LEVELS[lvKey].sev], 1, 3))
    D.next = { day = w.day + days, kind = kind, sev = sev, level = lvKey, forced = true, wrath = D.year and D.year.wrath or nil }
    S.dirty = true
    save()
    return { ok = true, kind = kind, sev = sev, comesOnDay = w.day + days, omenFrom = w.day + days - LEVELS[lvKey].omen,
        how = can("SKY") and "the mod brings the sky" or ("it waits up to " .. LEVELS[lvKey].wait .. " days for the game's own weather to match") }
end

-- End the calamity under way now: everything it holds is put back, no more toll, the next one is planned.
local function cmd_calm()
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local D = levelData()
    local had = D.cal and D.cal.kind or "none"
    callOff(w, D, "ended by request")
    local lvKey = levelKey()
    if lvKey then scheduleAfter(w, D, lvKey, nil, w.day) end
    save()
    return { ok = true, ended = had }
end

local function leverList()
    local out = {}
    for _, id in ipairs(LEVER_ORDER) do
        local lv = LEVERS[id]
        local state = not switchedOn(id) and "switched off" or S.broken[id] and ("set aside after a failure: " .. S.broken[id])
            or lv.proven and "proven by other features"
            or proven(id) and (type(loadProven()[id]) == "table" and ("proven " .. tostring(loadProven()[id].at)) or ("proven on this game build (" .. BASELINE.build .. ")"))
            or "waits for its test step"
        out[#out + 1] = id .. ": " .. state .. " (" .. lv.about .. ")" .. ((S.pulled[id] or 0) > 0 and (", used " .. S.pulled[id] .. " times this session") or "")
    end
    return out
end
local function cmd_status()
    local lvKey = levelKey()
    local lv = lvKey and LEVELS[lvKey] or nil
    local out = { feature = "weather", enabled = CONFIG.ENABLED, level = tostring(CONFIG.LEVEL), levelUnknown = (CONFIG.ENABLED and not lvKey and tostring(CONFIG.LEVEL):lower() ~= "off") or nil,
        current = "none", next = "not planned yet", year = "unknown", history = {}, levers = leverList(), nextTestStep = nextStep(),
        ownPauses = {}, paceHeldNow = 0, spoilageRaisedRows = 0, tests = {}, lastTickMs = S.tickMs or 0,
        messages = not CONFIG.TELL and "off" or (type(Bridge.eventsTell) == "function" and (S.tellProblem or "through the village events") or "the village events feature is not running"),
        leverProblem = "none", stepProblem = S.stepProblem or "none", lastTollStepProblem = S.actProblem or "none",
        aftermathMood = SH.mood.status() }
    for id, why in pairs(S.broken) do out.leverProblem = id .. ": " .. why end
    if lv then
        local caps = capsOf(lv)
        out.levelMeans = string.format("%s: about %.1f calamities a year%s; caps per calamity: %d buildings, %d deaths, %d fields, %d%% of a store; omen %s ahead; grace %d days from a game's start%s",
            lv.title, lv.perYear * clamp(tonumber(CONFIG.FREQUENCY) or 1, 0.1, 5), lv.wrath > 0 and string.format(", a year of wrath %d%% of years", math.floor(lv.wrath * 100 + 0.5)) or "",
            caps.buildings, caps.deaths, caps.fields, math.floor(caps.store * 100 + 0.5), lv.omen == 1 and "a day" or (lv.omen .. " days"), graceOf(lv), lv.kill and "; the weather itself may kill" or "; the weather itself kills nobody")
    end
    for _ in pairs(S.speed) do out.paceHeldNow = out.paceHeldNow + 1 end
    for _ in pairs(S.spoil) do out.spoilageRaisedRows = out.spoilageRaisedRows + 1 end
    -- fires not started because the game's own test said no (LEVERS.FIRE.may), since the mod's Lua side started
    out.fireRefused = type(S.fireRefused) == "table" and S.fireRefused or "none (before each fire of ours the building must be finished and its own isFlammable() true)"
    out.thunderMeans = "the THUNDER lever is a flash, not a strike: 'Lightning struck N times' in a toll counts the calls made (read from the game's code on 2026-12-13, untested in play)"
    for k, v in pairs(S.watch) do out.tests[k] = v.result or (v.open and "watching") or "" end
    pcall(function() out.shelter = SH.status() end)
    pcall(function()
        local tc = FindFirstOf("TemporalComponent")
        if valid(tc) then
            local s = skyOf(tc)
            out.gameWeather = string.format("rain %.2f (target %.2f), snow %.2f (target %.2f), cloud %.2f, wind %.2f, dry days %d, drought %s, %s",
                num(s.raining), num(s.targetRaining), num(s.snowing), num(s.targetSnowing), num(s.cloudiness), num(s.wind), -math.floor(num(s.rainMeter)),
                tostring(s.isDrought == true), temperatureOf(tc) and string.format("%.1f C", temperatureOf(tc)) or "temperature unknown")
        end
        local gi = FindFirstOf("MLGameInstance")
        if valid(gi) then out.gameWeatherEvents = math.floor(num(gi.gameSetup.currentGameSetup.weatherDamage)) end
    end)
    pcall(function()
        local tc = FindFirstOf("TemporalComponent")
        if not valid(tc) then return end
        local day = math.floor(num(tc.daysTotal))
        local D = levelData()
        if D.year then out.year = "year " .. tostring(D.year.y) .. ": " .. (D.year.wrath and ("a year of wrath, " .. WRATHS[D.year.wrath].title) or "an ordinary year") end
        local c = D.cal
        if c then
            local K = KINDS[c.kind]
            local cur = { kind = c.kind, title = K.title, severity = c.sev, phase = c.phase, wrath = c.wrath and WRATHS[c.wrath].title or nil,
                omen = c.omenText, how = c.how == "sky" and "the mod holds the sky" or c.how == "game" and "riding the game's own weather" or nil }
            if c.phase == "omen" then cur.comesInDays = c.day - day end
            if c.phase == "waiting" then cur.waitsForTheGamesWeatherUntilDay = c.waitUntil end
            if c.phase == "raging" then
                local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
                local clock = (ok and type(t) == "number") and t or day
                cur.progressPct = math.floor(clamp((clock - (c.start or clock)) / math.max(0.05, c.dur or 1), 0, 1) * 100)
                cur.tollSoFar = tollText(c)
                local would = {}
                for id, n in pairs(c.toll.would) do would[#would + 1] = id .. " x" .. n end
                table.sort(would)
                cur.waitedForTests = #would > 0 and table.concat(would, ", ") or "nothing"
                cur.caps = c.caps
            end
            out.current = cur
        end
        if D.next then
            local yd = math.floor(num(tc.day))
            local _, m = clockAt({ day0 = day, yd0 = yd, year0 = 0 }, D.next.day)
            out.next = string.format("%s, severity %d, in about %d days (%s)%s%s", KINDS[D.next.kind].title:lower(), D.next.sev, D.next.day - day, MONTH_NAMES[m],
                D.next.depth and (", brought on by " .. KINDS[D.next.after].what) or "", D.next.forced and ", brought forward by request" or "")
        end
        for key, rec in pairs(D.paused) do out.ownPauses[#out.ownPauses + 1] = (NAMES[rec.t] or "workplace") .. " " .. key end
        for i = #D.history, math.max(1, #D.history - 11), -1 do out.history[#out.history + 1] = "day " .. tostring(D.history[i].day) .. ": " .. tostring(D.history[i].text) end
        if D.damageWas ~= nil then out.gameWeatherEventsRaisedFrom = D.damageWas end
    end)
    return out
end

-- Some years of weather at a level, worked out with the same planning as the game and nothing touched.
-- args: { level = "extreme", years = 3, startYearDay = 60, prep = 0.4 (how well prepared, 0-1),
--         proven = "current" | "all" | "none" (which never-run levers to take as proven), seed = "dry" }
local function cmd_dry(args)
    args = args or {}
    local lvKey = LEVELS[tostring(args.level or ""):lower()] and tostring(args.level):lower() or levelKey() or "harsh"
    local lv = LEVELS[lvKey]
    local years = math.floor(clamp(tonumber(args.years) or 3, 1, 10))
    local seed = tostring(args.seed or "dry")
    local K = { day0 = 0, yd0 = math.floor(clamp(tonumber(args.startYearDay) or 60, 1, 365)), year0 = 1 }
    local prep = clamp(tonumber(args.prep) or 0.4, 0, 1)
    local assume = tostring(args.proven or "current")
    local function provenDry(id)
        if not id or LEVERS[id].proven then return true end
        if assume == "all" then return true elseif assume == "none" then return false end
        return proven(id)
    end
    local caps = capsOf(lv)
    local out = { level = lvKey, years = years, grace = graceOf(lv), assumedProven = assume, prep = prep,
        caps = string.format("per calamity: %d buildings, %d deaths, %d fields, %d%% of a store", caps.buildings, caps.deaths, caps.fields, math.floor(caps.store * 100 + 0.5)),
        wraths = {}, perYear = {}, calamities = {}, waitedFor = {} }
    for y = 1, years do
        local wr = wrathOfYear(lvKey, seed, y)
        out.wraths[#out.wraths + 1] = "year " .. y .. ": " .. (wr and WRATHS[wr].title or "an ordinary year")
    end
    local count, waited = {}, {}
    local n = planNext(lvKey, seed, graceOf(lv), K)
    local made = 0
    while n and n.day < years * 365 and made < 300 do
        made = made + 1
        local yd, m, year = clockAt(K, n.day)
        local _, dm = monthOf(yd)
        local steps = tollPlan(n.kind, n.sev, lv, prep, seed .. "|" .. n.kind .. "@" .. n.day)
        local needs, seen = {}, {}
        for _, st in ipairs(steps) do
            local lever = ACT_LEVER[st.act]
            local ok
            if st.act == "unroof" and lv.houses then lever = "DEMOLISH/COLLAPSE"; ok = provenDry("DEMOLISH") or provenDry("COLLAPSE")
            else ok = provenDry(lever) end
            if not ok and not seen[lever] then seen[lever] = true; needs[#needs + 1] = lever; waited[lever] = (waited[lever] or 0) + 1 end
        end
        local K2 = KINDS[n.kind]
        out.calamities[#out.calamities + 1] = string.format("year %d, %d %s (day %d): %s, severity %d, %.1f days%s%s | %s%s%s",
            year, dm, MONTH_NAMES[m], n.day, K2.title, n.sev, durationOf(n.kind, n.sev, n.wrath),
            n.depth and (", brought on by " .. KINDS[n.after].what) or "", n.wrath and (" [" .. WRATHS[n.wrath].title .. "]") or "",
            planWords(steps), K2.standDown and "; outdoor work stops" or "", #needs > 0 and (" | waits for: " .. table.concat(needs, ", ")) or "")
        count[year] = (count[year] or 0) + 1
        local endDay = n.day + math.ceil(durationOf(n.kind, n.sev, n.wrath))
        n = chainAfter(lvKey, seed, n, endDay, K) or planNext(lvKey, seed, endDay, K)
    end
    for y = 1, years do out.perYear[#out.perYear + 1] = "year " .. y .. ": " .. (count[y] or 0) end
    for id, c in pairs(waited) do out.waitedFor[#out.waitedFor + 1] = id .. ": " .. c .. " calamities would use it" end
    table.sort(out.waitedFor)
    out.note = "Without the SKY lever a calamity waits for the game's own weather to match and may pass by; the dry run cannot know the game's weather."
    return out
end

-- ---------------------------------------------------------------- the core's copy of the records per save
local function flushRecords() pcall(function() if S.dirty and S.data then save() end end) end
local function reloadRecords()
    -- the file was replaced (another save was loaded): forget what was read from it; the next tick puts back what
    -- this feature held for a while (see S.afterLoad in run) and reads the loaded game's records afresh
    S.data = nil
    S.dirty = false
    S.afterLoad = true
    S.logWordsWorld = nil
    S.tcPath = nil                -- the weather component is looked for afresh in the loaded game (world, tcByPath)
end

-- planning functions are exposed for dry tests with stand-ins
-- ---------------------------------------------------------------- the real gale (every frame, on the game thread)
-- The trees sway by BuildingsMPC's `windLevel`, which the game rewrites every frame from a wind it caps at 1.0, so
-- the greatest gale looked "just like a moderately windy day" (2026-12-01). While S.gale is set, `windLevel` is
-- written again every frame from a hook on the sun blueprint's ReceiveTick (the game thread: not the task loop, the
-- suspect of four crashes). The hook is registered once per game run, cannot be taken back, and returns at once when
-- no gale is up. S.gale = { level, untilClock, gustAmp }: a gale level and how far gusts swing around it.
-- Measured 2026-12-01 (weather_tick_probe): the game's C++ writes windLevel (= the capped wind) every frame and
-- every blueprint tick comes after it, but the sun ticks 30 a second, the sky 10, the fog 4: only the camera pawn
-- and the player controller tick every frame (88 a second there). The gale rides the camera pawn's tick.
local FRAME_TICK = "/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C:ReceiveTick"
local BMPC = "/Game/NotStronghold/MPC/BuildingsMPC.BuildingsMPC"
-- The falling snow and rain follow the game's own wind (capped at 1) and their emitters' speed, not the trees'
-- windLevel: in a gale the trees thrashed while "the wispy snow falling does not match" (2026-12-01). So while a
-- gale blows: the game's wind held at its maximum, and the snow and rain emitters run faster with each gust
-- (CustomTimeDilation, the kind of write the fast-snow hail used), put back to 1 when the gale ends.
-- The weather component is found once by path and looked up by path each frame (FindFirstOf walks every object).
local function tcByPath()
    local p = S.tcPath
    if p then
        local ok, o = pcall(StaticFindObject, p)
        if ok and valid(o) then return o end
    end
    local tc = FindFirstOf("TemporalComponent")
    if valid(tc) then pcall(function() S.tcPath = tc:GetFullName():match("^%S+%s+(.+)$") end) end
    return valid(tc) and tc or nil
end
local GALE_EMITTERS = { "psc_snow_light", "psc_rain_heavy" }
local function galeParticles(tc, dil)
    for _, f in ipairs(GALE_EMITTERS) do
        pcall(function()
            local p = tc[f]
            if valid(p) and math.abs(num(p.CustomTimeDilation) - dil) > 0.05 then p.CustomTimeDilation = dil end
        end)
    end
end
local function frameGale(dt)
    local g = S.gale
    if not g then return end
    local nowc = os.clock()
    if nowc > (g.untilClock or 0) then
        S.gale = nil
        local tc = tcByPath()
        if tc then galeParticles(tc, 1) end                         -- the particles back to the game's own pace
        return
    end
    -- gusts: a new target every 0.6-2.5 s, eased toward each frame (smooth: this runs every frame)
    if nowc >= (g.nextGust or 0) then
        g.nextGust = nowc + 0.6 + math.random() * 1.9
        local amp = g.gustAmp or 0.3
        g.to = math.max(0.2, g.level * (1 - amp + 2 * amp * math.random()))
        if math.random() < 0.2 then g.to = g.level * (1 + amp * 1.5) end
    end
    local d = tonumber(dt) or 0.016
    g.cur = (g.cur or g.level) + ((g.to or g.level) - (g.cur or g.level)) * math.min(1, d * 2.5)
    -- the falling snow and rain with it: the game's wind at its top, the emitters faster in the gusts
    local tc = tcByPath()
    if tc then
        pcall(function() if num(tc.wind) < 0.999 then tc.wind = 1 end end)
        galeParticles(tc, 1 + math.max(0, (g.cur or 1) - 1) * 1.6)
    end
    -- (the world context for the material calls is the weather component itself: Bridge.world() went through
    -- UE4SS's world helper, which searches objects, every frame; that was most of the gale's ~0.65 ms a frame)
    local lib, mpc, world = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary"), StaticFindObject(BMPC), tc
    if lib and mpc and world and lib:IsValid() and mpc:IsValid() then
        -- measurement: calls a second, and whether the game rewrote windLevel since our last write
        local st = S.galeStats
        if st then
            st.calls = st.calls + 1
            st.dtSum = (st.dtSum or 0) + (tonumber(dt) or 0)
            local pre = lib:GetScalarParameterValue(world, mpc, FName("windLevel"))
            if g.wrote and math.abs((tonumber(pre) or 0) - g.wrote) < 1e-4 then st.ours = st.ours + 1 else st.theirs = st.theirs + 1 end
        end
        lib:SetScalarParameterValue(world, mpc, FName("windLevel"), g.cur)
        g.wrote = g.cur
        -- faster thrashing: the sway clock runs ahead of the game's by an amount that grows `boost` a second (and its
        -- previous-frame partner by last frame's amount, so motion is not smeared). A deep lean bends a tree evenly
        -- down the whole trunk ("not what it would look like", 2026-12-01): a gale is a moderate lean, thrashing fast.
        local boost = tonumber(g.boost) or 0
        if boost > 0 then
            local wt = lib:GetScalarParameterValue(world, mpc, FName("windTime"))
            local wp = lib:GetScalarParameterValue(world, mpc, FName("windTimePrevFrame"))
            g.extraPrev = g.extra or 0
            g.extra = (g.extra or 0) + boost * d * math.max(0.3, (g.cur or 1) / math.max(0.1, g.level))
            lib:SetScalarParameterValue(world, mpc, FName("windTime"), wt + g.extra)
            lib:SetScalarParameterValue(world, mpc, FName("windTimePrevFrame"), wp + g.extraPrev)
        end
    end
end
local function registerFrameHook()
    if CONFIG.REAL_GALE == false then return end
    -- on the platform: the core's frame service (the same camera-pawn tick, shared by every feature)
    if Bridge.Domesday and Bridge.Domesday.onFrame then
        Bridge.Domesday.onFrame("weather", function(dt)
            if S.gale then frameGale(dt) end
        end)
        Bridge.G.weatherPawnHook = Bridge.Domesday.frameReady() and "registered (core frame service)" or ("core frame service: " .. tostring(Bridge.G.core and Bridge.G.core.frameHook))
        return
    end
    if Bridge.G.weatherPawnHook then return end
    Bridge.G.weatherPawnHook = "trying"
    local ok, e = pcall(function()
        RegisterHook(FRAME_TICK, function(ctx, dtParam)
            if not (Bridge.G.weather and Bridge.G.weather.gale) then return end      -- nothing to do: at once
            local mod = Bridge.mods and Bridge.mods.weather
            if mod and mod.frameEvery then
                local dt = 0.011
                pcall(function() dt = dtParam:get() end)
                pcall(mod.frameEvery, dt)
            end
        end)
    end)
    Bridge.G.weatherPawnHook = ok and "registered" or ("failed: " .. tostring(e))
    Bridge.G.weatherFrameHook = Bridge.G.weatherPawnHook
    Bridge.log("weather: frame hook on the camera pawn's ReceiveTick " .. Bridge.G.weatherPawnHook)
end
-- (Removed 2026-12-06: the probes of the gale experiments, weather_mpc_count and weather_tick_probe. They found what
-- the notes above say: only the camera pawn ticks every frame. The hook on SetScalarParameterValue that was to swap
-- the game's own windLevel write was never switched on, and the tick probe did its reading inside the hooks.)
-- hold a gale: level (2.5 is a hard gale; the game's own wind tops out at 1), for `seconds`
function Bridge.weatherGale(level, seconds, gustAmp, boost)
    registerFrameHook()
    if not tostring(Bridge.G.weatherPawnHook):find("^registered") then return false, Bridge.G.weatherPawnHook end
    local old = S.gale
    S.gale = { level = tonumber(level) or 1.5, untilClock = os.clock() + (tonumber(seconds) or 5), gustAmp = tonumber(gustAmp) or 0.3,
        boost = tonumber(boost) or 0, cur = old and old.cur or nil, extra = old and old.extra or nil, extraPrev = old and old.extraPrev or nil }
    return true
end
local cmd_gale_test = function(args)
    args = args or {}
    Bridge.log(string.format("weather_gale_test: windLevel %.2f for %d s", tonumber(args.level) or 2.5, tonumber(args.seconds) or 30))
    if args.measure then S.galeStats = { calls = 0, ours = 0, theirs = 0, t0 = os.clock() } end
    local ok, why = Bridge.weatherGale(args.level or 1.5, args.seconds or 30, args.gust, args.boost)
    return { ok = ok, hook = Bridge.G.weatherFrameHook, why = why }
end
local cmd_gale_stats = function()
    local st = S.galeStats
    if not st then return { none = true } end
    local secs = math.max(0.001, os.clock() - st.t0)
    return { callsPerSecond = math.floor(st.calls / secs + 0.5), stillOursAtNextCall = st.ours, rewrittenByGameBetween = st.theirs, seconds = math.floor(secs),
        meanDeltaSeconds = st.calls > 0 and (st.dtSum or 0) / st.calls or nil }
end

-- the stand-in module entry (registered in start() below): the records system copies weather.lua with every save and
-- puts it back on a load; the game-update check (compat.lua's contract "weather") gates it; the Mod page finds its
-- settings; the storm tables are read from it. Its tick does nothing: the work is the plugin's timer.
local MODULE_ENTRY = {
    tick = function() end, plugin = "weather",
    -- frameEvery: only for the weather's own hook (no core); with the core, the gale runs from Domesday.onFrame
    frameEvery = not (Bridge.Domesday and Bridge.Domesday.onFrame) and frameGale or nil,
    config = CONFIG, levels = LEVELS, kinds = KINDS, wraths = WRATHS,
    planNext = planNext, chainAfter = chainAfter, tollPlan = tollPlan, wrathOfYear = wrathOfYear, clockAt = clockAt,
    records = { files = { "weather.lua" }, flush = flushRecords, reload = reloadRecords },
}

-- ---------------------------------------------------------------- the plugin
return {
    name = "weather",
    title = "Weather",
    version = "2.0.0",
    api = "1",
    feature = "weather",               -- its settings, records and game-update check keep the feature's old name
    about = "Seasonal calamities (great storms, hail, gales, floods, drought, hard frosts), each with a warning days ahead; mild at Harsh, deadly at Brutal and Extreme.",
    author = "Domesday",

    start = function(api)
        Bridge.mods.weather = MODULE_ENTRY
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("weather") then                    -- the game-update check
                if SH.any(true) then pcall(SH.release, "the feature was switched off", false, true) end   -- nobody stays held at home
                return
            end
            tick()
        end, "tick")
        -- the same command names as before (weather_status, weather_soon, weather_calm, weather_step ...)
        api.command("step", cmd_step)
        api.command("soon", cmd_soon)
        api.command("calm", cmd_calm)
        api.command("status", cmd_status)
        api.command("dry", cmd_dry)
        api.command("hail_step", cmd_hail_step)
        api.command("gale_test", cmd_gale_test)
        api.command("gale_stats", cmd_gale_stats)
        api.command("mood", function(args) return SH.mood.command(args, world()) end)   -- weather_mood: see SH.mood.command
    end,

    -- switched off or reloaded: the per-frame work stops (a storm in progress is kept in its records and goes on
    -- when the plugin starts again: a changed setting restarts it)
    stop = function(api)
        -- everyone held at home is let go, on a reload too (a storm that goes on takes them in again on its next
        -- ticks); the look 15 s later is queued on the game thread, should no tick of this plugin come any more
        pcall(SH.release, "the plugin stopped or was loaded again", true, true)
        -- switched off for good on the Mods page (a line -weather in plugins.txt; the loader notes it before it calls
        -- this): everything this feature holds is put back, as ENABLED = false does. Not on a reload or a changed
        -- setting: the plugin starts again at once and the storm goes on.
        pcall(function()
            local off = Bridge.G.plug and Bridge.G.plug.off
            if not (type(off) == "table" and off.weather) then return end
            local w = world()
            if not w then return end
            quietAll(w, levelData(), "the mod was switched off")
            S.quiet = true
            if S.dirty then save() end
        end)
        pcall(flushRecords)
        -- the gale's frame handler goes below: the snow and rain emitters get the game's own pace back now (a storm
        -- that goes on raises the gale again on its next tick)
        pcall(function()
            if not S.gale then return end
            S.gale = nil
            local tc = tcByPath()
            if tc then galeParticles(tc, 1) end
        end)
        if Bridge.Domesday and Bridge.Domesday.off then Bridge.Domesday.off("weather") end
        Bridge.weatherGale = nil
        if Bridge.mods.weather == MODULE_ENTRY then Bridge.mods.weather = nil end
    end,
}