-- Breed and release: a Domesday plugin (written 2026-12-06 by a helper; NOT in plugins\plugins.txt yet: add a line
-- "breed_release" to the game copy of plugins.txt to load it). The user: a hunting camp "upgrade", a breed-and-release
-- programme, so that small game (hares) comes back faster in the woods near the camp.
--
-- HOW THE PLAYER GETS IT
--   * One switch in the game's Settings tab ("Breed and release", ENABLED; OFF by default until its test in play has
--     passed). Then every hunting camp of yours that is built and has at least one family assigned (resting or not:
--     the keepers tend the pens) runs the programme by itself for the herds of hares whose centre lies within REACH_M
--     of the camp, in the camp's own region.
--   * Paid like the other mods: UPKEEP Regional Wealth a month for each camp that runs it, taken from that camp's
--     region the first time the camp runs in a game month (region.regionalWealth = n: the write companies and events
--     use, proven). A region that cannot pay: that camp's pens stand empty until it can (said on its panel line; a log
--     line once a month; no message). Nothing is charged while the effect is not really running, nor while every
--     herd in the camp's reach is full (nothing to breed for), unless FULL_GOODS is on:
--   * FULL MEANS GOODS (setting FULL_GOODS, OFF by default: it changes the balance; 2026-12-13, the lesson of three
--     farming mods, knowledge\techniques\backyard-stock-that-grows-by-the-calendar.md): when a camp with pens and a
--     family has herds of hares in reach and EVERY one of them is full, the young that do not fit are given as goods,
--     once a game month: K.FULL_YOUNG Small Game for each such herd, K.FULL_MAX a camp at most, through the platform's
--     lever store.give (PLUGINS.md section 5). Since 2026-12-13 the lever takes `region` and `store`, and the give
--     names both: the camp's own region and "granary", so the Small Game lands in a granary of the region the camp
--     stands in and nowhere else (giveYoung below). Until then it went to the first finished storehouse of the
--     player's, in whichever region that was. A region with no finished granary gets no goods and is charged nothing
--     (the lever's own answer; said once a month in the plugin's log, and on the pens' tooltip). A framework from
--     before that day does not know the two arguments and makes the old call; its answer names no store, and the
--     record then says so. The
--     month's upkeep is charged with it (once a camp and month, whether it bred or paid in goods), and a region that
--     cannot pay gets no goods. Records and the plugin's log only: no message.
--   * THE MONTH (2026-12-13, knowledge\techniques\month-change-catch-up-with-a-date-check.md): two guards stand in
--     front of everything paid by the month. A date that is not positive (a world that is not ready reads zeros):
--     nothing is done. A date that went backwards: another save was loaded into this game run; the remembered month
--     is set anew and nothing is done at that look. The months that turned since the last look are counted and handed
--     to the monthly step, which settles a long gap ONCE, for the month at hand (nothing is owed for months nobody
--     watched). What was paid is still kept per camp by month id in the save's own records (d.paid, d.short, d.goods).
--   * Seen on the camp itself: the hunting camp's People tab already shows stewardship's line ("Herd: 12 of 18.
--     Hunting pauses at 9"); while the programme runs at that camp the line ends with "(hares bred and released here)"
--     (service breed_release.note, asked by the stewardship plugin). No popup, no letter.
--
-- WHY NOT AN ENTRY IN THE GAME'S OWN UPGRADE LIST (CXXHeaderDump\ManorLords.hpp and _enums.hpp, read 2026-12-06)
--   * A building's upgrade choices come from native code (SMBuildingMaster:getAllPossibleUpgrades) over the building
--     row's FStat.upgrades (TArray<int32>), looked up in the engine's own TArray<FUpgrade> `upgrades`, which the engine
--     fills once from DT_Upgrades (setupUpgrades). Every id is an EUpgradeType, a closed native enum (0..117); what an
--     upgrade DOES is native too (ApplyUpgradeSpecificModifications(EUpgradeType)). A new id would do nothing; reusing an
--     existing id brings that upgrade's own native effect.
--   * Adding one means appending an FUpgrade (FString name and text, a texture, a TMap and a TSet) to a live engine
--     array from Lua, which this project has never done and UE4SS cannot build safely; and buying it runs the native
--     construction and payment flow (BeginUpgrade, isBeingUpgraded, builders) that the mod cannot steer.
--   * The bought id is SAVED (FSavedBuilding.upgradesDone; the editor's save schema shows it): a mod-only id would sit
--     in the player's save, and the game reads it on load before any mod could add its row back. A risk to the save.
--   So: a Settings switch, a condition the mod can read (a staffed hunting camp of yours with hares in reach) and a
--   monthly price in Regional Wealth, the way other Domesday mods charge.
--
-- WHAT THE GAME DOES (from the dumps and from herd_growth's records of 40 births, Eichenhau/immenreuth/Nusslohe,
-- 2026-12-06; the step model is a FIT to those records, not yet watched step by step: PROVEN.model)
-- (herd_growth was a plugin that only watched how herds regrow. It was RETIRED on 2026-12-13 and is no longer in
-- the pack: the game regrows herds by their size itself. Its 40 recorded births remain the evidence quoted here.)
--   * A herd of hares is a squad of type Wildlife (5), units VAMP_Hare_C. FSquad.babyTime is its breeding counter (0 on
--     every full herd); FSquad.maxSize the full herd. GetSquad hands back a COPY: nothing per herd can be written.
--   * The counter rises in steps of floor(n / 2) (n = hares now; 16 hares: 0, 8, 16, 24, then 32 > 30) and when it
--     passes the threshold (strictly: a counter of exactly 30 waited for the next step) the game makes up to 2 hares
--     (capped at maxSize) and the counter starts again at 0. All 40 logged births fit that (bBefore 24 at 16 hares, 26
--     at 26, 24 at 24-25, 25-30 at 10-13). So a herd's pace is about one litter every ceil(31 / floor(n/2)) steps.
--     (The retired herd_growth's own model check counted 168 "misfits" because it assumed a smooth counter, not steps.)
--   * The threshold is ONE number for all hare herds: /Script/ManorLords.Default__ResourceSettings
--     .ResourceNodeData[<SmallGame row, type 10>].Properties.BreedingThreshold = 30 (read, proven). Not saved.
--   * 2026-12-13, read from the game's decompiled program (research\redundancy_audit_2026-12-13\
--     B_herds_woods_fields.md, section 4), untested in play beyond the fit above: the code is exactly this model.
--     Once a game day, for a herd with room and at least two animals, the counter gains floor(n / 2); past the
--     threshold there is one birth, or with room for two a second on a draw against the Teeming affinity of the
--     herd's region (so "up to 2" is not a fixed chance: woodland regions get more twins; the size of the chance
--     was not recovered); the counter goes to 0 when a birth succeeds. The game reads the threshold afresh each
--     day, and it is the same number for the herds of every region and every lord, the other lords' included:
--     the rule below, that no OTHER herd may pass the lowered threshold, is what keeps their herds at the game's
--     own pace. No money is touched in the game's herd step: the upkeep is this plugin's own. Where the perk
--     effect PlentifulWildlife (73) acts was not found in the herd step.
--
-- THE LEVER (the only one found): that shared threshold. Lowering it makes the counter pass sooner: 30 -> 15 is two
--   steps instead of four for a herd of 16 (about 2x). Writing it adds no animal and calls nothing; the game still
--   makes every birth itself, only in herds below full (full herds keep their counter at 0, and the threshold never
--   goes below MIN_T, so 0 can never pass it).
--   One shared number, but only the herds near a running camp should gain: every look (3 s) the threshold is set to
--   the boosted target floor(G0 / BOOST), raised where needed so that no OTHER herd below full can pass it before the
--   next look (each other herd needs T >= b + STEP_MARGIN x step + 1). A boosted herd that cannot have its lower
--   threshold this look waits (shown as `held`) and at worst breeds at the game's own pace. Other herds that are due
--   anyway (b + step > G0) breed as they would have. If other herds are seen breeding early anyway (`leaks`, the
--   game ran more steps than STEP_MARGIN between two looks) LEAK_LIMIT times, the plugin stops writing for this run.
--
-- PROVEN flags keep every unproven write off (the automatic behaviour needs both, plus ENABLED). The test step
-- threshold_once writes regardless of ENABLED (with go = true), as forester's shorten_one did.
local PROVEN = {
    model = true,        -- PASSED 2026-12-06 (days 541-570): 13 births fit, 0 misfit, 40 steps fit, no full herd with a counter.
                         -- the step model fits the game: breed_release_status().model shows >= FIT_NEEDED births that
                         -- fit and 0 that do not, and steps that are multiples of floor(n/2) (test plan step 2)
    threshold = true,    -- PASSED 2026-12-06 (days 698-703): written 15, read back 15, 4 early births (herd 267 bred at
                         -- counter 8, three times; herd 271 at 11), full herds stayed full with counter 0, the game
                         -- stayed responsive, restore read back 30.
                         -- the game obeys a written BreedingThreshold: threshold_once showed an early birth at the
                         -- lowered value, read back the same, no birth in a full herd (test plan step 3)
}
--
-- Reads: buildings (Data.bType, Data.constructed, ownerPawn, Region, assignedFamilyIDs, sleep, K2_GetActorLocation),
--   regions (regionName, regionalWealth), squads (IsValidSquad, GetSquad copy: squadType, maxSize, babyTime,
--   WeightedCenter, originRegion, unitArr[k]:get() class name; GetSquadUnitCount), the resource settings object.
-- Writes: BreedingThreshold (gated, above); region.regionalWealth (the monthly upkeep, only while the effect runs);
--   with FULL_GOODS on, goods through the lever store.give (api.pull), into a granary of the camp's own region.
-- NEVER used here: SpawnLivestock, breedAnimal, orderLivestock, spawnManorServantsInside, setTask, the cheat manager,
--   LoadAsset, hooks, ExecuteWithDelay, LoopAsync, popups, letters, the player's log.

local BT_HUNTING_CAMP = 14         -- buildingStats row 14 "Hunting camp" (PLUGINS.md; stewardship: job 3)
local SQUAD_WILDLIFE = 5           -- ESquadType::Wildlife
local NODE_SMALLGAME = 10          -- ENodeType::SmallGame
local SMALL_GAME = 330             -- EItemType::SmallGame (the goods full pens pay in; the herds plugin gives the same)
local ITEM_ENUM = "/Script/ManorLords.EItemType"
local HARE_CLASS = "VAMP_Hare_C"
local SETTINGS_PATH = "/Script/ManorLords.Default__ResourceSettings"
local BUILDING = "/Script/ManorLords.SMBuildingMaster"
local REGION = "/Script/ManorLords.Region"
local K = {
    SCAN_EVERY_TICKS = 20,   -- look for camps and herds every this many ticks (a tick is 3 s; a squad scan ~10 ms)
    SQUAD_ID_SCAN = 1500,    -- squad ids examined (the figure of herd_growth, retired 2026-12-13)
    MIN_T = 5,               -- never write the threshold below this (a full herd's counter is 0; 0 must never pass)
    MAX_BOOST = 3,
    STEP_MARGIN = 2,         -- counter steps that may come between two looks (a step is ~17 s at speed 1)
    SAFETY = 1,              -- one more, in case the game's test is ">=" and not ">"
    LEAK_LIMIT = 3,          -- early births in other herds before writing stops for this game run
    MAX_GAP_DAYS = 5,        -- two looks further apart than this (a load, a date change): start the herd's count again
    FIT_NEEDED = 5,          -- births that fit the model before status calls it holding
    BIRTH_LOG = 30,
    SAVE_EVERY_TICKS = 20,
    FULL_YOUNG = 2,          -- FULL_GOODS: Small Game a month for each full herd in a camp's reach (a litter is up to 2 hares)
    FULL_MAX = 10,           -- and never more than this a camp and month
}

Bridge.G.breed_release = Bridge.G.breed_release or {}
local S = Bridge.G.breed_release        -- kept across plugin reloads within one game run
S.tickNo = S.tickNo or 0
S.herds = S.herds or {}                 -- squad id -> { id, hare, x, y, region, regionName } (from the last scan)
S.camps = S.camps or {}                 -- list of { path, key, x, y, region, regionName } (from the last scan)
S.prev = S.prev or {}                   -- squad id -> what the last look saw { n, max, b, day, T, Tbefore }
S.maxId = S.maxId or 0
S.leaks = S.leaks or 0
-- S.original: the game's own threshold, first read in this game run (or, from a game run in which the plugin
-- herd_growth, retired 2026-12-13, still ran, the value it read first: see original below)
-- S.ours: the last value this plugin wrote (so that only our own value is ever put back)

local API = nil

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) local n = tonumber(v); if not n or n ~= n then return 0 end return n end
local function clamp(v, lo, hi) v = tonumber(v) or lo; if v < lo then return lo elseif v > hi then return hi end return v end
local function r2(v) return math.floor(num(v) * 100 + 0.5) / 100 end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function str(x)
    if type(x) == "string" then return x end
    local ok, v = pcall(function() return x:ToString() end)
    return ok and v or tostring(x)
end
local function pathOf(o)
    local ok, n = pcall(function() return o:GetFullName() end)
    if not ok or type(n) ~= "string" then return nil end
    return n:match("^%S+%s+(.+)$")
end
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
local function dist(ax, ay, bx, by)
    if not (ax and ay and bx and by) then return nil end
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end
-- the player's language (the Domesday i18n layer, domain "breed_release"); English with {names} filled without it
local function T(s, a)
    local Dm = Bridge.Domesday
    if Dm and Dm.t then local ok, r = pcall(Dm.t, s, a, "breed_release"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. text
    if API then API.log(text) end
end
local function calendar()
    local ok, c = pcall(function() return API and API.view.calendar() end)
    return ok and type(c) == "table" and c or nil
end
local function monthId(cal) if not cal then return nil end return math.floor(num(cal.year) * 12 + num(cal.month)) end
local function stepOf(n) return math.max(1, math.floor(num(n) / 2)) end
-- The two guards in front of everything that is paid by the month (the header's THE MONTH). Returns
-- { mid, months, day } when the look may go on, or nil and why. months: how many months turned since the last look
-- of this game run (0: the same month, or the first look). S.month / S.monthDay: the month and day of the last look,
-- kept in memory only; what was PAID is in the save's own records by month id, as before.
local function monthGate(cal)
    local day, month, year = num(cal.daysTotal), num(cal.month), num(cal.year)
    if month < 1 or month > 12 or year < 0 or day < 0 or (cal.dayOfMonth ~= nil and num(cal.dayOfMonth) < 1) then
        S.month, S.monthDay = nil, nil
        return nil, string.format("the date is not positive (day %s, month %s, year %s): nothing is done", tostring(cal.daysTotal), tostring(cal.month), tostring(cal.year))
    end
    local mid = monthId(cal)
    local was, wasDay = S.month, S.monthDay
    S.month, S.monthDay = mid, day
    if was and wasDay and (mid < was or day < wasDay) then
        -- another save was loaded: what was watched belongs to the other game (as at game.loaded)
        S.prev, S.rescan = {}, true
        return nil, "the date went backwards (day " .. day .. " after day " .. wasDay .. "): another save was loaded; nothing is done at this look"
    end
    return { mid = mid, months = was and (mid - was) or 0, day = day }, nil
end

-- ---------------------------------------------------------------- the threshold (read; the one gated write)
local function smallGameRow()
    local rs = lookup(SETTINGS_PATH)
    if not rs then return nil, "the resource settings object was not found" end
    local row = nil
    pcall(function()
        local arr = rs.ResourceNodeData
        for i = 1, #arr do
            if num(arr[i].Type) == NODE_SMALLGAME then row = arr[i]; return end
        end
    end)
    if not row then return nil, "no SmallGame row in ResourceNodeData" end
    return row, nil
end
local function thresholdNow()
    local row = smallGameRow()
    if not row then return nil end
    local ok, v = pcall(function() return num(row.Properties.BreedingThreshold) end)
    return ok and v or nil
end
-- The record Bridge.G.herd_growth belonged to the plugin herd_growth, which was retired on 2026-12-13 (the game
-- regrows herds by itself). The three places below that look at it are kept as they were and are harmless without
-- it: here a missing record is passed over; writeThreshold makes an empty one that holds the game's own value and
-- nothing else; herdGrowthWriting answers false for a missing record and for one without a write state (herd_growth
-- never wrote: its write was never proven). Desk test: breed_release_goods_test.lua.
local function original()
    local hg = Bridge.G.herd_growth
    if type(hg) == "table" and tonumber(hg.original) and hg.original > 0 then S.original = hg.original end
    if S.original == nil then
        local v = thresholdNow()
        if v and v > 0 then S.original = v end
    end
    return S.original
end
-- the write: returns ok, what
local function writeThreshold(v, why)
    v = math.floor(v)
    if v < K.MIN_T then return false, "refused: below " .. K.MIN_T end
    local row, err = smallGameRow()
    if not row then return false, err end
    local G0 = original()
    if not G0 then return false, "the game's own value is not known" end
    -- (from the time of herd_growth, retired 2026-12-13: it must never have taken our value for the game's own. The
    -- record is still written, as a second note of the game's own value; nothing but original() above reads it)
    Bridge.G.herd_growth = Bridge.G.herd_growth or {}
    if Bridge.G.herd_growth.original == nil then Bridge.G.herd_growth.original = G0 end
    local before = thresholdNow()
    local ok, e = pcall(function() row.Properties.BreedingThreshold = v end)
    if not ok then return false, "write failed: " .. tostring(e) end
    local after = thresholdNow()
    S.lastWrite = { at = os.date("%H:%M:%S"), from = before, to = v, readBack = after, why = why }
    if after ~= v then return false, "written, but it reads back as " .. tostring(after) end
    S.ours = (v ~= G0) and v or nil
    S.writes = (S.writes or 0) + 1
    return true, { from = before, to = v }
end
-- put the game's own value back, but only if the value now is ours
local function restoreOurs(why)
    local G0, G = original(), thresholdNow()
    if not (G0 and G) or G == G0 then S.ours = nil; return false end
    if S.ours == nil or G ~= S.ours then return false end
    local ok = writeThreshold(G0, why)
    if ok then note("threshold back to the game's own " .. G0 .. " (" .. tostring(why) .. ")") end
    return ok
end
-- herd_growth would have written the same number: while it wrote, this plugin left the number to it. The plugin
-- was retired on 2026-12-13 and never wrote, so this answers false; kept so that an old copy of it still running
-- beside this plugin cannot fight over the number
local function herdGrowthWriting()
    local hg = Bridge.G.herd_growth
    if type(hg) ~= "table" then return false end
    local ws = type(hg.writeState) == "string" and hg.writeState or ""
    return ws:match("^threshold") ~= nil or ws:match("^write refused") ~= nil
end

-- ---------------------------------------------------------------- data (follows the save)
local function data()
    local d = API.store.get()
    d.paid = d.paid or {}          -- camp key -> month id paid for
    d.short = d.short or {}        -- camp key -> month id the region could not pay (logged once)
    d.births = d.births or {}      -- { day, id, from, to, bBefore, T, near, early, fit }
    d.model = d.model or { birthsFit = 0, birthsMisfit = 0, stepsFit = 0, stepsMisfit = 0 }
    d.effect = d.effect or { extra = 0, leaks = 0, spent = 0 }
    d.pens = d.pens or {}          -- camp key -> { day, price }: the camps whose breeding pens were bought on their panel
    d.goods = d.goods or {}        -- camp key -> month id its full pens paid in goods for (FULL_GOODS)
    return d
end

-- ---------------------------------------------------------------- 1. the scan: camps and herds (once a minute)
local function scan(sc)
    S.scannedAt = S.tickNo
    S.rescan = nil
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(pawn) then S.world = false; S.camps, S.herds = {}, {}; return end
    S.world = true
    local mine = pathOf(pawn)
    local camps = {}
    local ok, all = pcall(FindAllOf, "SMBuildingMaster")
    if ok and type(all) == "table" then
        for _, b in ipairs(all) do
            pcall(function()
                if not (valid(b) and isA(b, BUILDING)) or num(b.Data.bType) ~= BT_HUNTING_CAMP then return end
                local own = b.ownerPawn
                if not (valid(own) and pathOf(own) == mine) then return end
                local p = pathOf(b)
                if not p then return end
                local loc = b:K2_GetActorLocation()
                local c = { path = p, x = num(loc.X), y = num(loc.Y) }
                -- the same key stewardship uses for a camp
                c.key = "camp@" .. math.floor(c.x / 100 + 0.5) .. "," .. math.floor(c.y / 100 + 0.5)
                local r = b.Region
                if valid(r) and isA(r, REGION) then c.region = pathOf(r); c.regionName = str(r.regionName) end
                camps[#camps + 1] = c
            end)
        end
    end
    S.camps = camps

    local herds = {}
    if sc then
        local top = math.max(K.SQUAD_ID_SCAN, S.maxId + 500)
        for id = 1, top do
            local okv, v = pcall(function() return sc:IsValidSquad({ Value = id }) end)
            if okv and v == true then
                if id > S.maxId then S.maxId = id end
                pcall(function()
                    local s = sc:GetSquad({ Value = id })
                    if num(s.squadType) ~= SQUAD_WILDLIFE or num(s.maxSize) <= 0 then return end
                    local wc = s.WeightedCenter
                    local h = { id = id, x = num(wc.X), y = num(wc.Y) }
                    pcall(function()
                        local reg = s.originRegion
                        if valid(reg) then h.region = pathOf(reg); h.regionName = reg:GetFName():ToString() end
                    end)
                    -- hares? the first living unit's class (nil: none alive to ask; counted as hares where it matters)
                    pcall(function()
                        local arr = s.unitArr
                        for k = 1, math.min(#arr, 3) do
                            local u = arr[k]:get()
                            if valid(u) then
                                local okc, cn = pcall(function() return u:GetClass():GetFName():ToString() end)
                                if okc then h.hare = (cn == HARE_CLASS) end
                                break
                            end
                        end
                    end)
                    herds[id] = h
                end)
            end
        end
    end
    S.herds = herds
end

-- ---------------------------------------------------------------- 2. each look: camps now, herds now
-- a camp's state now: built, families assigned, resting (copied into plain values)
local function campNow(c)
    local b = lookup(c.path)
    if not (b and isA(b, BUILDING)) then S.rescan = true; return nil end
    local out = { built = false, families = 0, resting = false }
    pcall(function()
        out.built = b.Data.constructed == true
        out.resting = b.sleep == true
        local ids = b.assignedFamilyIDs
        for i = 1, #ids do if num(ids[i]) >= 0 then out.families = out.families + 1 end end
        -- a camp put to rest (stewardship pauses hunting at the herd's floor) reads an empty id list, but the game
        -- keeps its count of assigned families (seen 2026-12-06: asleep, ids {}, then awake, ids {23}, count 1):
        -- the keepers tend the pens while the hunters rest, which is just when the herd needs them
        local kept = num(b.numActiveWorkerFamilies)
        if kept > out.families then out.families = kept end
    end)
    return out
end
local function herdNow(sc, id)
    local out = nil
    pcall(function()
        local h = { Value = id }
        if not sc:IsValidSquad(h) then return end
        local s = sc:GetSquad(h)
        if num(s.squadType) ~= SQUAD_WILDLIFE then return end
        out = { n = num(sc:GetSquadUnitCount(h)), max = num(s.maxSize), b = num(s.babyTime) }
    end)
    return out
end

-- the herds of hares in reach of each camp, in the camp's region: herd id -> { camp = key, m = metres }
local function inReach(camps)
    local reach = clamp(setting("REACH_M", 300), 50, 2000) * 100
    local out = {}
    for id, h in pairs(S.herds) do
        if h.hare ~= false then
            for _, c in ipairs(camps) do
                if c.eligibleNow and (not c.region or not h.region or c.region == h.region) then
                    local d = dist(c.x, c.y, h.x, h.y)
                    if d and d <= reach and (not out[id] or d < out[id].d) then out[id] = { camp = c.key, d = d, m = math.floor(d / 100 + 0.5) } end
                end
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------- 3. the watcher: steps and births (reads only)
local function observe(d, now, near, G0, day)
    for id, h in pairs(now) do
        local p = S.prev[id]
        if p and day and p.day and day >= p.day and day - p.day <= K.MAX_GAP_DAYS and p.max == h.max then
            local s = stepOf(p.n)
            if h.n > p.n and h.b < p.b then
                -- a birth: the counter started again and the herd grew
                local Tin = p.T or G0
                -- fits when a step or two could carry the counter past the threshold in force. (The helper's rule
                -- also wanted the counter at or under the threshold of the look before; wrong once the threshold is
                -- LOWERED under a counter, which is what the boost does: seen 2026-12-06, days 698, two "misfits"
                -- right after the test write 30 -> 15 with counters 26 and 21. The game breeds those at the next step.)
                local fit = p.b + K.STEP_MARGIN * s > Tin
                local early = G0 ~= nil and p.b + K.STEP_MARGIN * s <= G0       -- the game's own value would not have bred it yet
                if fit then d.model.birthsFit = d.model.birthsFit + 1 else d.model.birthsMisfit = d.model.birthsMisfit + 1 end
                local log = d.births
                log[#log + 1] = { day = day, id = id, from = p.n, to = h.n, bBefore = p.b, T = Tin, near = near[id] ~= nil or nil,
                                  early = early or nil, fit = fit }
                while #log > K.BIRTH_LOG do table.remove(log, 1) end
                if early and G0 and Tin < G0 then
                    local test = S.test
                    if test and test.active and Tin == test.value then
                        test.earlyBirths = (test.earlyBirths or 0) + 1
                        test.lastEarly = { herd = id, from = p.n, to = h.n, bBefore = p.b, threshold = Tin, day = day }
                    elseif near[id] then
                        d.effect.extra = d.effect.extra + (h.n - p.n)
                    else
                        d.effect.leaks = d.effect.leaks + 1
                        S.leaks = S.leaks + 1
                        note(string.format("leak: herd %d (not near a camp) bred early (counter %d, threshold %d, game's own %d)", id, p.b, Tin, G0))
                        if S.leaks >= K.LEAK_LIMIT and not S.halted then
                            S.halted = "other herds bred early " .. S.leaks .. " times (more counter steps between two looks than STEP_MARGIN?)"
                            note("writing stopped for this game run: " .. S.halted)
                        end
                    end
                end
                if h.n >= h.max and S.test and S.test.active then S.test.fullAfterBirth = (S.test.fullAfterBirth or 0) + 1 end
            elseif h.n == p.n and h.b > p.b and p.n < p.max then
                -- the counter moved: by whole steps of floor(n/2)?
                if (h.b - p.b) % s == 0 then d.model.stepsFit = d.model.stepsFit + 1 else d.model.stepsMisfit = d.model.stepsMisfit + 1 end
            end
            -- a full herd whose counter is not 0 would mean the model is wrong about full herds
            if h.n >= h.max and h.b > 0 then S.fullWithCounter = (S.fullWithCounter or 0) + 1 end
        end
    end
end
local function modelHolds(d)
    -- proven in play (PROVEN.model): a save need not wait for FIT_NEEDED births of its own; a misfit still stops it
    return num(d.model.birthsMisfit) == 0 and (PROVEN.model == true or num(d.model.birthsFit) >= K.FIT_NEEDED)
end
-- how many herds of hares live within reach of the camp with this key, pens or not (plain values of the last scan;
-- the same test as inReach). nil when the camp is not known yet.
local function haresNear(key)
    local c = nil
    for _, k in ipairs(S.camps or {}) do if k.key == key then c = k end end
    if not c then return nil end
    local reach, n = clamp(setting("REACH_M", 300), 50, 2000) * 100, 0
    for _, h in pairs(S.herds or {}) do
        if h.hare ~= false and (not c.region or not h.region or c.region == h.region) then
            local d = dist(c.x, c.y, h.x, h.y)
            if d and d <= reach then n = n + 1 end
        end
    end
    return n
end

-- ---------------------------------------------------------------- 4. the rule: which threshold now
-- Returns the threshold wanted, why (nil when the boost is given), and per herd what it means.
local function decide(G0, now, near)
    if not G0 then return nil, "the game's own threshold is not known", {} end
    local boost = clamp(setting("BOOST", 2), 1, K.MAX_BOOST)
    local TA = math.max(K.MIN_T, math.floor(G0 / boost))
    local lo, limitBy, boosted = 0, nil, {}
    for id, h in pairs(now) do
        if h.n > 0 and h.n < h.max then
            local s = stepOf(h.n)
            if near[id] then
                boosted[#boosted + 1] = id
            elseif (S.herds[id] or {}).hare ~= false and h.b + s <= G0 then
                local need = h.b + K.STEP_MARGIN * s + K.SAFETY
                if need > lo then lo, limitBy = need, id end
            end
        end
    end
    local per = { target = TA, raisedTo = lo, raisedBy = limitBy, boosted = boosted }
    if #boosted == 0 then return G0, "no herd in reach of a running camp is below full", per end
    local want = math.max(TA, lo, K.MIN_T)
    if want >= G0 then return G0, "held this look: herd " .. tostring(limitBy) .. " elsewhere would breed early", per end
    return want, nil, per
end

-- ---------------------------------------------------------------- 5. the upkeep (only while the effect runs)
local function pay(d, c, mid)
    local cost = math.floor(clamp(setting("UPKEEP", 0), 0, 100))
    if d.paid[c.key] == mid then return true end
    if cost <= 0 then d.paid[c.key] = mid; return true end
    local r = lookup(c.region)
    if not (r and isA(r, REGION)) then return false, "the camp's region was not found" end
    local have = num(r.regionalWealth)
    if have < cost then
        if d.short[c.key] ~= mid then
            d.short[c.key] = mid
            note(string.format("%s in %s: the region cannot pay the pens (%d Regional Wealth, has %d); empty this month until it can",
                c.key, tostring(c.regionName), cost, math.floor(have)))
        end
        return false, "the region cannot pay"
    end
    local ok = pcall(function() r.regionalWealth = math.floor(have - cost) end)
    local after = num(r.regionalWealth)
    if not ok or after > have - cost + 0.5 then return false, "the wealth write did not take (" .. math.floor(have) .. " -> " .. math.floor(after) .. ")" end
    d.paid[c.key] = mid
    d.effect.spent = num(d.effect.spent) + cost
    note(string.format("%s in %s: breeding pens paid for this month (-%d Regional Wealth, %d -> %d)", c.key, tostring(c.regionName), cost, math.floor(have), math.floor(after)))
    return true
end

-- ---------------------------------------------------------------- 5b. full means goods (FULL_GOODS, off by default)
-- does the game still call the goods number by its name? true or false; nil when it cannot be asked (the read the
-- platform's own check of a plugin's `enums` makes: the enum by its path, GetNameByValue)
local function itemStillNamed()
    local e = lookup(ITEM_ENUM)
    if not e then return nil end
    local ok, got = pcall(function() return e:GetNameByValue(SMALL_GAME):ToString() end)
    if not ok or type(got) ~= "string" then return nil end
    return (got:match("::(.+)$") or got) == "SmallGame"
end
-- Small Game for a camp, into a granary of the camp's OWN region: the lever store.give with its two arguments of
-- 2026-12-13 (PLUGINS.md section 5), region = the camp's region by its key (the region's path, as the scan keeps it:
-- a plain text, no game object is held) and store = "granary". The lever never puts goods into another region: with
-- no finished granary there it answers false and says so, and nothing is given.
-- An older framework: its version number did not change with the two arguments (api.coreVersion reads "1.0.0" before
-- and after), so the version cannot tell. The answer can: a framework that knows them answers with `store` and
-- `region`; one that does not has made the old call (the first finished storehouse of the player's, whichever its
-- region) and its answer names no store: taken as given, and marked `older`. A lever that answers an error other
-- than "no finished ..." (a framework that will not take the two arguments) is asked once more the old way.
-- Returns ok, what (the lever's answer), and "older" when the goods went the old way.
local function giveYoung(c, n)
    if not (API and API.pull) then return false, "no lever" end
    if type(c) ~= "table" or type(c.region) ~= "string" or c.region == "" then return false, "the camp's region is not known" end
    local ok, what = API.pull("store.give", { item = SMALL_GAME, amount = n, region = c.region, store = "granary" })
    if ok then
        if type(what) == "table" and what.store == nil then return true, what, "older" end
        return true, what
    end
    if tostring(what):find("no finished", 1, true) then return false, what end
    local ok2, what2 = API.pull("store.give", { item = SMALL_GAME, amount = n })
    if ok2 then return true, what2, "older" end
    return false, what
end
-- how many Small Game a camp whose herds are all full hands over in a month
local function fullAmount(c) return math.min(K.FULL_MAX, K.FULL_YOUNG * math.max(0, num(c.herdsInReach))) end
-- The monthly step of a camp whose herds in reach are ALL full: the young that do not fit become goods, once a game
-- month, and the month's upkeep is charged with them. gate: the month at hand and how many months turned since the
-- last look (a long gap is this one call: settled once, for the month at hand).
-- Returns true when the month's goods are given (now or earlier this month), else false and why.
local function fullGoods(d, c, gate)
    local mid = gate.mid
    if d.goods[c.key] == mid then return true end
    local n = fullAmount(c)
    if n < 1 then return false, "no full herd in reach" end
    -- a try that failed is made again the next game day, not at every look
    S.goodsTry = S.goodsTry or {}
    local last = S.goodsTry[c.key]
    if last and last.day == gate.day then return false, last.why end
    local function failed(why, say)
        if say and not (last and last.mid == mid and last.why == why) then note(c.key .. " in " .. tostring(c.regionName) .. ": no goods from the full pens: " .. why) end
        S.goodsTry[c.key] = { day = gate.day, mid = mid, why = why }
        return false, why
    end
    if itemStillNamed() == false then return failed("the game no longer calls goods number " .. SMALL_GAME .. " SmallGame", true) end
    -- the upkeep has to be there first (a region that cannot pay: the pens stand empty; pay says so once a month)
    local cost = math.floor(clamp(setting("UPKEEP", 0), 0, 100))
    if cost > 0 and d.paid[c.key] ~= mid then
        local r = lookup(c.region)
        if not (r and isA(r, REGION)) or num(r.regionalWealth) < cost then
            local _, why = pay(d, c, mid)
            return failed(why or "the region cannot pay", false)
        end
    end
    local ok, what, older = giveYoung(c, n)
    if not ok then return failed(tostring(what), true) end
    S.goodsTry[c.key] = nil
    d.goods[c.key] = mid
    d.effect.goods = num(d.effect.goods) + n
    local where = type(what) == "table" and what.where or "a store"
    if older then where = tostring(where) .. " (an older framework: the first storehouse of yours, not this region's granary)"
    else where = tostring(where) .. " of " .. tostring(c.regionName) end
    local gap = gate.months > 1 and (" (" .. gate.months .. " months since the last look: settled once, for this month)") or ""
    note(string.format("%s in %s: every herd in reach is full (%d); %d Small Game from the pens into %s%s", c.key, tostring(c.regionName), num(c.herdsInReach), n, tostring(where), gap))
    S.lastGoods = { camp = c.key, amount = n, where = tostring(where), day = gate.day, monthsSinceLastLook = gate.months, olderFramework = older and true or nil }
    local paid, payWhy = pay(d, c, mid)
    if not paid then note(c.key .. ": the goods were given, but the upkeep was not taken: " .. tostring(payWhy)) end
    return true
end

-- ---------------------------------------------------------------- the look (every 3 s)
local function squadComponent()
    local o = lookup(S.scPath)
    if o then return o end
    local ok, f = pcall(FindFirstOf, "SquadComponent")
    if ok and valid(f) then S.scPath = pathOf(f); return f end
    return nil
end

local function tick()
    S.tickNo = S.tickNo + 1
    local t0 = os.clock()
    local cal = calendar()
    local sc = squadComponent()
    if not (cal and sc) then S.world = false; return end
    -- the two guards in front of the month's payments: a date that is not positive, a date that went backwards
    local gate, gateWhy = monthGate(cal)
    S.gate, S.dateWhy = gate, gateWhy
    if not gate then return end
    if S.rescan or not S.scannedAt or S.tickNo - S.scannedAt >= K.SCAN_EVERY_TICKS or S.tickNo < S.scannedAt then scan(sc) end
    if not S.world then return end
    local d = data()
    local day = num(cal.daysTotal)
    local mid = gate.mid
    local G0 = original()
    local Gbefore = thresholdNow()

    -- which writes may happen now
    local enabled = setting("ENABLED", false) == true
    local live, why = false, nil
    if not enabled then why = "switched off (ENABLED)"
    elseif not PROVEN.model then why = "watching only: the birth model is not proven (PROVEN.model)"
    elseif not PROVEN.threshold then why = "watching only: the threshold write is not proven (PROVEN.threshold)"
    elseif not modelHolds(d) then why = "watching: the model has not held yet (" .. num(d.model.birthsFit) .. " births fit, " .. num(d.model.birthsMisfit) .. " do not)"
    elseif S.halted then why = "stopped for this game run: " .. S.halted
    elseif herdGrowthWriting() then why = "an old copy of herd_growth (retired 2026-12-13) is writing the threshold: left to it"
    elseif S.test and S.test.active then why = "a test value is in force (breed_release_step restore)"
    elseif not (G0 and Gbefore) then why = "the threshold could not be read"
    elseif Gbefore ~= G0 and Gbefore ~= S.ours then why = "another value (" .. Gbefore .. ") is in force, not this plugin's: left alone"
    else live = true end
    S.live, S.whyNot = live, why

    -- the herds now (plain numbers)
    local now = {}
    for id in pairs(S.herds) do
        local h = herdNow(sc, id)
        if h then now[id] = h else S.rescan = true end
    end

    -- the camps now: eligible = built, a family assigned, a herd of hares in reach that is below full (nothing to breed
    -- for a full herd, so nothing is charged then); running = eligible and paid for this month.
    -- full = built, a family assigned, herds in reach and every one of them full: with FULL_GOODS on, the monthly
    -- step hands the young over as goods and charges the month's upkeep (fullGoods).
    local goodsOn = setting("FULL_GOODS", false) == true
    for _, c in ipairs(S.camps) do
        local st = campNow(c)
        c.now = st
        c.pens = d.pens[c.key] ~= nil               -- bought on the camp's panel (the upgrade button)
        c.eligibleNow = st ~= nil and st.built and st.families > 0 and c.pens
    end
    local near = inReach(S.camps)
    local herdsOf, belowOf = {}, {}
    for id, r in pairs(near) do
        herdsOf[r.camp] = (herdsOf[r.camp] or 0) + 1
        local h = now[id]
        if h and h.n > 0 and h.n < h.max then belowOf[r.camp] = (belowOf[r.camp] or 0) + 1 end
    end
    for _, c in ipairs(S.camps) do
        c.herdsInReach, c.belowFull = herdsOf[c.key] or 0, belowOf[c.key] or 0
        c.eligible = c.eligibleNow == true and c.belowFull > 0
        c.full = c.eligibleNow == true and c.herdsInReach > 0 and c.belowFull == 0
        c.paid, c.payWhy, c.goods, c.goodsWhy = nil, nil, nil, nil
        if c.eligible and live and mid then c.paid, c.payWhy = pay(d, c, mid) end
        if c.full and live and goodsOn then c.goods, c.goodsWhy = fullGoods(d, c, gate) end
        c.running = c.eligible and (not live or c.paid == true)
        c.eligibleNow = c.running                  -- inReach below counts only running camps
    end
    near = inReach(S.camps)

    -- the watcher, the rule
    observe(d, now, near, G0, day)
    local want, whyWant, per = decide(G0, now, near)
    S.want, S.whyWant, S.per = want, whyWant, per

    if live and want and Gbefore and want ~= Gbefore then
        local ok, what = writeThreshold(want, whyWant or "boost")
        S.writeState = ok and ("threshold " .. tostring(Gbefore) .. " -> " .. tostring(want)) or ("write refused: " .. tostring(what))
        if not ok then note(S.writeState) end
    elseif not live and not (S.test and S.test.active) then
        restoreOurs(why or "not running")
        S.writeState = "no writes: " .. tostring(why)
    end
    local Gafter = thresholdNow()
    for id, h in pairs(now) do
        S.prev[id] = { n = h.n, max = h.max, b = h.b, day = day, T = Gafter, Tbefore = Gbefore }
    end
    S.tickMs = (os.clock() - t0) * 1000
    if S.tickNo % K.SAVE_EVERY_TICKS == 0 then API.store.save() end
end

-- ---------------------------------------------------------------- the camp's panel line (asked by stewardship)
-- " (hares bred and released here)" while the programme runs at this camp; " (breeding pens unpaid ...)" while the
-- region cannot pay; nil otherwise (nothing is shown for a programme that is not running).
local function panelNote(path)
    if type(path) ~= "string" or setting("ENABLED", false) ~= true then return nil end
    for _, c in ipairs(S.camps or {}) do
        if c.path == path then
            if not c.pens then return nil end
            if c.now and c.now.families == 0 then return T(" (breeding pens idle: no family works here)") end
            if S.live and c.running then return T(" (hares bred and released here)") end
            if S.live and c.full and c.goods == true and setting("FULL_GOODS", false) == true then
                return T(" (breeding pens: the herds are full, the young go to your stores)")
            end
            if S.live and c.eligible and c.paid == false then
                return T(" (breeding pens unpaid: {n} Regional Wealth a month)", { n = math.floor(clamp(setting("UPKEEP", 0), 0, 100)) })
            end
            return T(" (breeding pens)")
        end
    end
    return nil
end

-- ---------------------------------------------------------------- the upgrade button on a camp's own panel
-- Worked out and tried in play on 2026-12-06 (research\hunting_camp_upgrade.md):
--   * The building panel (Inventory_C; three instances live in the game instance) shows its upgrades as
--     upgradeWidget_C buttons in upgradesHB, a child of panelImage_overlay. A hunting camp has none (its row is
--     collapsed). A button the mod puts INTO upgradesHB is greyed again by the game at every refresh of the panel;
--     a button put straight on panelImage_overlay (same place: centred, padding 24/12) is left alone. Seen by the user.
--   * The button carries the id 1, a number with NO row in the game's upgrades table and no enum value (the table's
--     "Nothing" row is row 0; these notes called it "row 1" until 2026-12-13): camp:canUpgrade(1) is false, so
--     the game's own click does nothing (the user clicked: a press, a sound, nothing else). The mod sells the pens
--     itself: Regional Wealth (the proven write) and a record that follows the save (d.pens). Nothing is written to
--     the building, so nothing mod-made sits in the player's save.
--   * The click is read by asking the button each frame whether it is pressed (no hook); the tooltip
--     (BigTooltipUpgrade_C, which shows the row's untranslated keys "upgradeID_1") gets the mod's own words while
--     the mouse is on the button.
--   * A panel that is closed and opened again comes without the button: the look puts it back.
local UI = {
    ROW_ID = 1,                    -- the id on the button: 1, which has no row in DT_Upgrades ("Nothing" is row "0") and is used by no building
    PANEL = "Inventory_C",
    BUTTON = "/Game/UI/Inventory/upgradeWidget.upgradeWidget_C",
    TIP = "BigTooltipUpgrade_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    ICONS = {                      -- the first one that is loaded (never loaded by the mod)
        "/Game/ManorLords/UI/Icons/Flat/ml_map_resource_0005_wild_animals.ml_map_resource_0005_wild_animals",
        "/Game/ManorLords/UI/Icons/Flat/paw.paw",
    },
    LOOK_S = 0.12,                 -- the panels are looked at this often
    FIND_S = 3,                    -- the panels are searched for by class this often; by their remembered paths in between
    BUY_GAP_S = 0.6,               -- two releases closer than this are one click
    VISIBLE = 0, COLLAPSED = 1,    -- ESlateVisibility
}
S.ui = S.ui or {}
S.ui.buttons = S.ui.buttons or {}       -- panel path -> the mod's button on it (path)
S.ui.pressed = S.ui.pressed or {}       -- button path -> was pressed at the last frame

local function price() return math.floor(clamp(setting("PRICE", 25), 0, 500)) end
local function regionOf(b)
    local r = nil
    pcall(function() local x = b.Region; if valid(x) and isA(x, REGION) then r = x end end)
    return r
end
-- the hunting camp a panel shows, if it is the player's own and built: the building and its key
local function panelCamp(inv, mine)
    local b, key = nil, nil
    pcall(function()
        local x = inv.building
        if not (valid(x) and isA(x, BUILDING)) then return end
        if num(x.Data.bType) ~= BT_HUNTING_CAMP or x.Data.constructed ~= true then return end
        local own = x.ownerPawn
        if not (valid(own) and pathOf(own) == mine) then return end
        local loc = x:K2_GetActorLocation()
        b, key = x, "camp@" .. math.floor(num(loc.X) / 100 + 0.5) .. "," .. math.floor(num(loc.Y) / 100 + 0.5)
    end)
    return b, key
end
local function makeButton(inv, b)
    local l, cls = lookup(UI.LIB), lookup(UI.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (l and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    local w = l:Create(pc, cls, pc)
    if not valid(w) then return nil, "the button could not be made" end
    w.ID = UI.ROW_ID
    w.building = b
    w.Daddy = inv
    local slot = inv.panelImage_overlay:AddChild(w)
    if valid(slot) then
        pcall(function()
            slot:SetHorizontalAlignment(2)
            slot:SetVerticalAlignment(2)
            slot:SetPadding({ Left = 24, Top = 12, Right = 24, Bottom = 12 })
        end)
    end
    w:SetIsEnabled(true)
    for _, p in ipairs(UI.ICONS) do
        local t = lookup(p)
        if t then pcall(function() w.img:SetBrushFromTexture(t, false) end); break end
    end
    return w
end
local function tipWords(a)
    local x = clamp(setting("BOOST", 2), 1, K.MAX_BOOST)
    if a.owned then
        -- the camp has its pens: the button stays as the sign of it (no plus on it), and says how they are doing
        local body = T("This camp has breeding pens. Herds of hares within {m} m of it regrow about {x} times as fast while a family works here.",
            { m = math.floor(clamp(setting("REACH_M", 300), 50, 2000)), x = string.format("%g", r2(x)) })
        local c = nil
        for _, k in ipairs(S.camps or {}) do if k.key == a.key then c = k end end
        local state
        if c and c.now and c.now.families == 0 then state = T("Idle: no family works here.")
        elseif not S.live then
            state = S.halted and T("Stopped until the game is started again: the hares elsewhere bred too early.")
                or T("Not at work yet: the mod is still watching how the hares here breed.")
        elseif c and c.running then state = T("At work: hares are bred and released here.")
        -- full pens pay in goods (the setting FULL_GOODS): said while this month's young were given; a region with no
        -- finished granary is told so (the lever's own answer, kept in c.goodsWhy)
        elseif c and c.full and setting("FULL_GOODS", false) == true and c.goods == true then
            state = T("The herds nearby are full: the young go to your stores.")
        elseif c and c.full and setting("FULL_GOODS", false) == true and tostring(c.goodsWhy):find("no finished granary", 1, true) then
            state = T("The herds nearby are full, but this region has no finished granary to take the young.")
        elseif c and c.eligible and c.paid == false then state = T("Idle: the region cannot pay the upkeep.")
        elseif haresNear(a.key) == 0 then
            state = T("Idle: no herd of hares lives within {m} m of this camp.", { m = math.floor(clamp(setting("REACH_M", 300), 50, 2000)) })
        else state = T("Resting: no herd of hares nearby needs them now.") end
        return T("Breeding pens"), body .. "\n\n" .. state
    end
    local body = T("Hares are bred in pens here and released into the woods nearby. Herds of hares within {m} m of this camp regrow about {x} times as fast while a family works here.",
        { m = math.floor(clamp(setting("REACH_M", 300), 50, 2000)), x = string.format("%g", r2(x)) })
    local cost = price()
    body = body .. "\n\n" .. T("Cost: {n} Regional Wealth", { n = cost })
    if not a.can then body = body .. T(" (the region has {have})", { have = math.floor(a.have) }) end
    local keep = math.floor(clamp(setting("UPKEEP", 0), 0, 100))
    if keep > 0 then body = body .. "\n" .. T("Upkeep: {n} Regional Wealth a month while the pens are at work", { n = keep }) end
    -- said before the player pays: pens at a camp with no hares in reach would never work
    if haresNear(a.key) == 0 then
        body = body .. "\n\n" .. T("No herd of hares lives within {m} m of this camp: pens here would stand empty.", { m = math.floor(clamp(setting("REACH_M", 300), 50, 2000)) })
    end
    return T("Breeding pens"), body
end
-- the game's tooltip for our button: its texts are the row's untranslated keys; put ours in (only when they differ)
local function uiTip(a)
    local name, body = tipWords(a)
    local okA, all = pcall(FindAllOf, UI.TIP)
    if not (okA and type(all) == "table") then return end
    for _, t in ipairs(all) do
        pcall(function()
            if not valid(t) or num(t.ID) ~= UI.ROW_ID then return end
            local rb = t.relevantBuilding
            if not (valid(rb) and pathOf(rb) == a.camp) then return end
            if t.name_txt:GetText():ToString() ~= name then t.name_txt:SetText(FText(name)) end
            local okd, cur = pcall(function() return t.descr_RichTxt:GetText():ToString() end)
            if not okd or cur ~= body then t.descr_RichTxt:SetText(FText(body)) end
            -- the game's "why not" line shows the raw key "can_only_upgrade_once" for this row (seen by the user):
            -- hidden; what the player needs to know (the cost, what the region has) is in our own text
            local x = t.extraRequirements_richText
            if x:GetVisibility() ~= UI.COLLAPSED then x:SetVisibility(UI.COLLAPSED) end
            -- three ruled lines stood empty under the title (seen in a screenshot 2026-12-13): the two that frame
            -- the game's cost and requirement rows, which this upgrade does not have. The line under the title stays.
            for _, k in ipairs({ "construction_separator", "construction_separator_1" }) do
                pcall(function()
                    local sep = t[k]
                    if valid(sep) and sep:GetVisibility() ~= UI.COLLAPSED then sep:SetVisibility(UI.COLLAPSED) end
                end)
            end
        end)
    end
end
local function uiBuy(a)
    local U = S.ui
    local now = os.clock()
    if now - (U.boughtAt or 0) < UI.BUY_GAP_S then return end
    U.boughtAt = now
    local b = lookup(a.camp)
    if not (b and isA(b, BUILDING)) then return end
    local d = data()
    if d.pens[a.key] then return end
    local cost = price()
    local r = regionOf(b)
    if not r then U.lastBuy = "the camp's region was not found"; note("pens: " .. U.lastBuy); return end
    local have = num(r.regionalWealth)
    local where = str(r.regionName)
    if have < cost then
        U.lastBuy = string.format("%s in %s: the region cannot pay for the pens (%d Regional Wealth, has %d)", a.key, where, cost, math.floor(have))
        note(U.lastBuy)
        return
    end
    local after = have
    if cost > 0 then
        local ok = pcall(function() r.regionalWealth = math.floor(have - cost) end)
        after = num(r.regionalWealth)
        if not ok or after > have - cost + 0.5 then
            U.lastBuy = "the wealth write did not take (" .. math.floor(have) .. " -> " .. math.floor(after) .. "): nothing bought"
            note("pens: " .. U.lastBuy)
            return
        end
    end
    local cal = calendar()
    d.pens[a.key] = { day = cal and num(cal.daysTotal) or 0, price = cost }
    d.effect.spent = num(d.effect.spent) + cost
    API.store.save()
    U.lastBuy = string.format("%s in %s: breeding pens bought (-%d Regional Wealth, %d -> %d)", a.key, where, cost, math.floor(have), math.floor(after))
    note(U.lastBuy)
    a.owned = true                 -- the next look takes the plus off the button; it stays as the sign of the pens
    U.at = 0
    S.rescan = true
end
-- the building panels: found by class at most every FIND_S seconds (FindAllOf walks every object of the game), by
-- their remembered paths in between (they live in the game instance for the whole run)
local function uiPanels()
    local U = S.ui
    local now = os.clock()
    if U.panelPaths and now - (U.panelsAt or 0) < UI.FIND_S then
        local list, whole = {}, true
        for _, p in ipairs(U.panelPaths) do
            local o = lookup(p)
            if o then list[#list + 1] = o else whole = false end
        end
        if whole then return list end
    end
    local list, paths = {}, {}
    local okA, all = pcall(FindAllOf, UI.PANEL)
    if okA and type(all) == "table" then
        for _, inv in ipairs(all) do
            local p = pathOf(inv)
            if p then list[#list + 1] = inv; paths[#paths + 1] = p end
        end
    end
    U.panelPaths, U.panelsAt = paths, now
    return list
end
-- the panels now: our button on every open panel of a camp of the player's that has no pens yet
local function uiLook()
    local U = S.ui
    local on = API ~= nil and S.world ~= false and setting("ENABLED", false) == true
    -- switched off (the default) and no button of ours anywhere: nothing to show, nothing to hide
    if not on and next(U.buttons) == nil then U.active = {}; return end
    local mine = nil
    if on then local p = Bridge.playerPawn and Bridge.playerPawn(true); mine = valid(p) and pathOf(p) or nil end
    local d = mine and data() or nil
    local active, seen = {}, {}
    local okA, all = true, uiPanels()
    if okA and type(all) == "table" then
        for _, inv in ipairs(all) do
            local okp, e = pcall(function()
                local pp = pathOf(inv)
                if not pp then return end
                seen[pp] = true
                local w = lookup(U.buttons[pp])
                local b, key = nil, nil
                if d and inv:IsVisible() then b, key = panelCamp(inv, mine) end
                if not b then
                    if w and w:GetVisibility() ~= UI.COLLAPSED then w:SetVisibility(UI.COLLAPSED) end
                    return
                end
                local owned = d.pens[key] ~= nil
                if not (w and valid(w:GetParent())) then
                    local why
                    w, why = makeButton(inv, b)
                    if not w then U.error = why; return end
                    U.buttons[pp] = pathOf(w)
                    U.made = (U.made or 0) + 1
                end
                local cur = w.building
                if not (valid(cur) and pathOf(cur) == pathOf(b)) then w.building = b end
                if w:GetVisibility() ~= UI.VISIBLE then w:SetVisibility(UI.VISIBLE) end
                if not w:GetIsEnabled() then w:SetIsEnabled(true) end
                local r = regionOf(b)
                local have = r and num(r.regionalWealth) or 0
                local can = have >= price()
                local want = (owned or can) and 1 or 0.45   -- dimmed, not disabled: the tooltip must still say why
                if math.abs(num(w:GetRenderOpacity()) - want) > 0.01 then w:SetRenderOpacity(want) end
                -- the plus sign on the button (Image_45) means "to buy": off once the camp has its pens
                pcall(function()
                    local plus = w.Image_45
                    local pv = owned and UI.COLLAPSED or UI.VISIBLE
                    if plus:GetVisibility() ~= pv then plus:SetVisibility(pv) end
                end)
                active[#active + 1] = { btn = U.buttons[pp], camp = pathOf(b), key = key, have = have, can = can, owned = owned }
            end)
            if not okp then U.error = tostring(e) end
        end
    end
    for pp in pairs(U.buttons) do if not seen[pp] then U.buttons[pp] = nil end end
    U.active = active
end
-- every frame while a button is shown: was it clicked (pressed, then let go with the mouse still on it)?
local function uiPress()
    local U = S.ui
    for _, a in ipairs(U.active or {}) do
        local w = lookup(a.btn)
        if w then
            local okp, pressed, hovered = pcall(function() return w.Btn_Upgrade:IsPressed() == true, w:IsHovered() == true end)
            if okp then
                if U.pressed[a.btn] and not pressed and hovered and not a.owned then
                    U.clicks = (U.clicks or 0) + 1
                    local okb, e = pcall(uiBuy, a)
                    if not okb then U.error = tostring(e) end
                end
                U.pressed[a.btn] = pressed or nil
                if hovered then pcall(uiTip, a) end
            else
                U.error = tostring(pressed)
            end
        end
    end
end
local function uiFrame()
    local U = S.ui
    if U.active and #U.active > 0 then uiPress() end
    local now = os.clock()
    if now - (U.at or 0) < UI.LOOK_S then return end
    U.at = now
    uiLook()
end
local function uiRemove()
    for pp, bp in pairs(S.ui.buttons) do
        local w = lookup(bp)
        if w then pcall(function() w:RemoveFromParent() end) end
        S.ui.buttons[pp] = nil
    end
    S.ui.active, S.ui.pressed = {}, {}
end

-- ---------------------------------------------------------------- commands
-- The status takes one camp as its scope: { camp = "camp@x,y" }, or with nothing asked the hunting camp whose panel
-- the player has open now (what the upgrade button's look already knows: S.ui.active; no read is made for it).
-- { all = true }: every camp, whatever is open. Scoped: that camp's line, and the herds within its reach.
local function cmdStatus(args)
    args = type(args) == "table" and args or {}
    local d = data()
    local G0, G = original(), thresholdNow()
    local scopeKey, scopeBy = nil, nil
    if args.all ~= true then
        if type(args.camp) == "string" and args.camp ~= "" then scopeKey, scopeBy = args.camp, "asked for (camp)"
        else
            local a = S.ui and S.ui.active and S.ui.active[1]
            if a and a.key then scopeKey, scopeBy = a.key, "the hunting camp whose panel is open (all = true: every camp)" end
        end
    end
    local scopeCamp = nil
    local camps = {}
    for _, c in ipairs(S.camps or {}) do
        if not scopeKey or c.key == scopeKey then
            if scopeKey then scopeCamp = c end
            local st = c.now or {}
            camps[#camps + 1] = { camp = c.key, region = c.regionName, built = st.built, families = st.families, resting = st.resting, pensBought = c.pens or false,
                herdsInReach = c.herdsInReach, herdsBelowFull = c.belowFull, eligible = c.eligible or false, running = (S.live and c.running) or false, wouldRun = (not S.live and c.running) or nil,
                paidThisMonth = c.paid, payProblem = c.payWhy,
                allHerdsFull = c.full or false, goodsIfFull = c.full and fullAmount(c) or nil, goodsThisMonth = c.goods, goodsProblem = c.goodsWhy }
        end
    end
    local reach = clamp(setting("REACH_M", 300), 50, 2000) * 100
    local reachNow = inReach(S.camps or {})
    local herds = {}
    for id, h in pairs(S.herds or {}) do
        local p = S.prev[id] or {}
        local r = reachNow[id]
        -- scoped: only the herds of hares within reach of that camp (the test inReach makes, whether the camp runs or not)
        local inScope = scopeKey == nil
        if scopeCamp and h.hare ~= false and (not scopeCamp.region or not h.region or scopeCamp.region == h.region) then
            local dd = dist(scopeCamp.x, scopeCamp.y, h.x, h.y)
            inScope = dd ~= nil and dd <= reach
        end
        if inScope then
            local line = { squad = id, region = h.regionName, hares = h.hare, count = p.n, full = p.max, counter = p.b,
                step = p.n and stepOf(p.n) or nil, nearCamp = r and r.camp or nil, metres = r and r.m or nil }
            if p.n and p.max and p.n < p.max and G0 then
                local s = stepOf(p.n)
                line.stepsPerLitterAtGameValue = math.ceil((G0 + 1) / s)
                if r and S.per and S.per.target then
                    line.stepsPerLitterBoosted = math.ceil((S.per.target + 1) / s)
                    -- held: it would have bred at its own lower threshold, but another herd kept the shared one higher
                    line.held = (S.live and p.b + s > S.per.target and p.b + s <= (G or G0)) or nil
                end
            end
            herds[#herds + 1] = line
        end
    end
    table.sort(herds, function(a, b) return a.squad < b.squad end)
    return {
        ok = true, version = "0.3.0",
        scope = scopeKey and { camp = scopeKey, by = scopeBy, known = scopeCamp ~= nil } or "every camp",
        enabled = setting("ENABLED", false) == true, boost = setting("BOOST", 2), reachM = setting("REACH_M", 300), upkeep = setting("UPKEEP", 0),
        price = price(), pens = d.pens,
        fullGoods = { on = setting("FULL_GOODS", false) == true, item = SMALL_GAME, eachFullHerdAMonth = K.FULL_YOUNG, mostACampAMonth = K.FULL_MAX,
                      givenInAll = num(d.effect.goods), last = S.lastGoods, monthPaidInGoods = d.goods,
                      how = "the lever store.give with region = the camp's own region and store = granary: a finished granary of that region and nowhere else (none there: no goods, nothing charged); the month's upkeep is charged with it. A framework from before 2026-12-13 makes the old call instead (the first finished storehouse of yours): last.olderFramework says so" },
        month = { id = S.month, monthsSinceLastLook = S.gate and S.gate.months or nil, date = S.dateWhy or "fine" },
        button = { made = S.ui.made or 0, shownNow = S.ui.active and #S.ui.active or 0, clicks = S.ui.clicks or 0, lastBuy = S.ui.lastBuy, error = S.ui.error },
        proven = PROVEN,
        writesNow = S.live and "yes" or ("no: " .. tostring(S.whyNot or "not looked yet")),
        threshold = { now = G, gamesOwn = G0, wouldSet = S.want, why = S.whyWant, raisedBy = S.per and S.per.raisedBy or nil,
                      boostedTarget = S.per and S.per.target or nil, ours = S.ours, writes = S.writeState, lastWrite = S.lastWrite },
        model = { holds = modelHolds(d), birthsFit = d.model.birthsFit, birthsMisfit = d.model.birthsMisfit, needs = K.FIT_NEEDED,
                  stepsFit = d.model.stepsFit, stepsMisfit = d.model.stepsMisfit, fullHerdsWithCounter = S.fullWithCounter or 0,
                  rule = "counter += floor(n/2) a step; a litter of up to 2 when counter > threshold, then 0" },
        effect = { extraHares = d.effect.extra, leaks = d.effect.leaks, leaksThisRun = S.leaks, halted = S.halted, spentWealth = d.effect.spent },
        test = S.test or "none",
        camps = camps, herds = herds, births = d.births,
        tickMs = S.tickMs and r2(S.tickMs) or nil, last = S.last or "nothing yet",
    }
end

local STEPS = {
    { "threshold_once", "WRITE (go): set the SmallGame BreedingThreshold to { value = N } once (all hare herds), then watch for a birth the game's own value would not have made; ENABLED is not needed" },
    { "restore", "WRITE (go): put the game's own threshold back and end the test" },
    { "reset_model", "(go) forget the model's counts and the births log (no game write)" },
    { "pens_forget", "(go) forget which camps bought their pens, so the button comes back (a test tool: no refund, no game write)" },
    { "goods_once", "WRITE (go): give { amount = N } Small Game (2 unless said, 10 at most) through the lever store.give once, into a granary of the first known camp's own region, and read the region's stock of it before and after; FULL_GOODS is not needed, nothing is charged" },
}
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    local G0, G = original(), thresholdNow()
    if step == "threshold_once" then
        local v = math.floor(num(args.value))
        if not G0 then return { ok = false, error = "the game's own value is not known yet" } end
        if v < K.MIN_T or v >= G0 then return { ok = false, error = "value must be " .. K.MIN_T .. " to " .. (G0 - 1) } end
        local below = {}
        for id, p in pairs(S.prev) do if p.n and p.max and p.n > 0 and p.n < p.max then below[#below + 1] = id .. " (" .. p.n .. "/" .. p.max .. ", counter " .. p.b .. ")" end end
        local call = "StaticFindObject(\"" .. SETTINGS_PATH .. "\").ResourceNodeData[<SmallGame row>].Properties.BreedingThreshold = " .. v
        if args.go ~= true then
            return { ok = true, would = call, now = G, gamesOwn = G0, herdsBelowFull = below,
                     note = #below == 0 and "no herd is below full now: a test would show nothing (hunt one down first)" or "add go = true to write it" }
        end
        local ok, what = writeThreshold(v, "test")
        if ok then for _, p in pairs(S.prev) do p.T = v end end      -- the next look compares births with the new value
        S.test = { active = ok, value = v, at = os.date("%H:%M:%S"), gamesOwn = G0, readBack = thresholdNow(), herdsBelowFull = below,
                   earlyBirths = 0, result = ok and "watching: a birth with counter + 2 steps <= " .. G0 .. " passes" or tostring(what) }
        note("test: " .. call .. (ok and " (done)" or (" (" .. tostring(what) .. ")")))
        return { ok = ok, result = what, test = S.test }
    elseif step == "restore" then
        if args.go ~= true then return { ok = true, would = "put the game's own " .. tostring(G0) .. " back (now " .. tostring(G) .. ")" } end
        if S.test then S.test.active = false; S.test.endedAt = os.date("%H:%M:%S") end
        if not G0 then return { ok = false, error = "the game's own value is not known" } end
        if G == G0 then return { ok = true, result = "already the game's own value " .. G0 } end
        local ok, what = writeThreshold(G0, "restore")
        if ok then for _, p in pairs(S.prev) do p.T = G0 end end
        return { ok = ok, result = what }
    elseif step == "reset_model" then
        if args.go ~= true then return { ok = true, would = "forget the model's counts and the births log (nothing in the game changes); misfits = true: only the misfit counts" } end
        local d = data()
        if args.misfits == true then
            local was = { births = d.model.birthsMisfit, steps = d.model.stepsMisfit }
            d.model.birthsMisfit, d.model.stepsMisfit = 0, 0
            API.store.save()
            return { ok = true, misfitsForgotten = was }
        end
        d.model = { birthsFit = 0, birthsMisfit = 0, stepsFit = 0, stepsMisfit = 0 }
        d.births = {}
        S.fullWithCounter = 0
        API.store.save()
        return { ok = true, reset = true }
    elseif step == "pens_forget" then
        local d = data()
        local n = 0
        for _ in pairs(d.pens) do n = n + 1 end
        if args.go ~= true then return { ok = true, would = "forget the pens of " .. n .. " camp(s); nothing in the game changes, nothing is paid back" } end
        d.pens = {}
        API.store.save()
        S.rescan = true
        return { ok = true, forgotten = n }
    elseif step == "goods_once" then
        local n = math.floor(clamp(args.amount or K.FULL_YOUNG, 1, K.FULL_MAX))
        local camp = (S.camps or {})[1]
        local call = "api.pull(\"store.give\", { item = " .. SMALL_GAME .. ", amount = " .. n .. ", region = <the region of " .. tostring(camp and camp.key or "the first known camp") .. ">, store = \"granary\" })"
        local named = itemStillNamed()
        if args.go ~= true then
            return { ok = true, would = call .. ": Small Game into a finished granary of that camp's own region, once (no granary there: nothing is given)",
                     camp = camp and camp.key or "no hunting camp of yours is known yet", region = camp and camp.regionName or nil,
                     gameStillCallsItSmallGame = named == nil and "could not be asked" or named,
                     note = "watch for: the granary's goods and the region's Small Game. Add go = true to give it." }
        end
        if not camp then return { ok = false, error = "no hunting camp of yours is known yet: nothing given" } end
        if named == false then return { ok = false, error = "the game no longer calls goods number " .. SMALL_GAME .. " SmallGame: nothing given" } end
        -- the stock of the first known camp's region (a plain number; the read the herds plugin makes)
        local function stock()
            local c = (S.camps or {})[1]
            local r = c and lookup(c.region) or nil
            if not (r and isA(r, REGION)) then return nil end
            local ok, v = pcall(function() return tonumber(r:getStockOfGood(SMALL_GAME, false, false)) end)
            return ok and v or nil
        end
        local before = stock()
        local ok, what, older = giveYoung(camp, n)
        note("test: " .. call .. (ok and (older and " (done the old way: an older framework, the first storehouse of yours)" or " (done)") or (" (" .. tostring(what) .. ")")))
        return { ok = ok == true, result = what, olderFramework = older and true or nil, smallGameInTheCampsRegion = { before = before, after = stock() } }
    end
    return { ok = false, error = "no step " .. tostring(step) }
end

return {
    name = "breed_release",
    title = "Breeding pens",
    version = "0.3.0",
    api = "1",
    -- `about` and each setting's text are ONE plain string literal each: the loader reads them from the file's text
    -- while the mod is switched off (a `cond and A or B` gave no description at all). Both tests in play passed
    -- (PROVEN.model, PROVEN.threshold), so these are the plain texts.
    about = "A hunting camp can buy breeding pens on its own panel; hares bred there make the herds near that camp regrow faster. If you switch it on, pens whose herds are all full send their young to the granary of the camp's region as Small Game.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = false, text = "Hunting camps offer breeding pens on their panel (an upgrade, paid once). A camp with pens and a family assigned breeds hares and releases them nearby, so those herds regrow faster. Off: no button, and the game's own pace." },
        PRICE = { type = "number", default = 25, min = 0, max = 200, text = "Regional Wealth a hunting camp's breeding pens cost, paid once by the camp's region when you click the upgrade on its panel." },
        BOOST = { type = "number", default = 2, min = 1.25, max = 3, text = "How much faster a herd near a camp with pens regrows, against the game's own pace (2: about twice as fast). Now and then a herd waits a little, so that herds elsewhere keep the game's own pace." },
        REACH_M = { type = "number", default = 300, min = 100, max = 600, text = "How far from the camp, in metres, a herd of hares may live and still gain from its pens (in the camp's own region)." },
        UPKEEP = { type = "number", default = 0, min = 0, max = 20, text = "Regional Wealth a month for the upkeep of each camp's pens, on top of their price (0: none), paid by the camp's region in a month when the pens are at work: a herd near the camp is below full, or full pens pay in goods (the switch below). A region that cannot pay leaves that camp's pens empty until it can." },
        FULL_GOODS = { type = "bool", default = false, since = "0.3.0", label = "Full pens pay in goods",
            text = "When every herd of hares near a camp with pens is full, the young that do not fit go to the granary of the camp's region as Small Game: 2 a month for each such herd, 10 a camp at most. A region with no finished granary gets none. The pens' upkeep is charged in such a month too. Off: full pens do nothing and cost nothing." },
    },

    -- the one goods number held here. warn = true although FULL_GOODS gives by it: a moved number must not switch the
    -- pens off for everybody who has that setting off, so the giving itself asks the game first (itemStillNamed).
    enums = { { "EItemType", "SmallGame", SMALL_GAME, warn = true } },

    start = function(api)
        API = api
        S.prev, S.scannedAt, S.rescan = {}, nil, true
        api.every(3, tick)
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        api.provide("breed_release.note", panelNote)
        api.on("day.jump", function() S.prev = {}; S.rescan = true end)
        api.on("game.loaded", function() S.prev = {}; S.rescan = true; S.month, S.monthDay, S.goodsTry = nil, nil, nil end)
        -- the camp panel's upgrade button: looked at from the frame service (as forester does)
        local Dm = Bridge.Domesday
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, uiFrame) else api.every(3, uiLook, "ui") end
    end,

    -- another save was loaded: its own records are in api.store now; what was watched belongs to the old game
    -- (the remembered month too: the first look of the loaded game only stores it, and its own records decide)
    reloaded = function(api) S.prev = {}; S.rescan = true; S.month, S.monthDay, S.goodsTry = nil, nil, nil end,

    stop = function(api)
        -- put the game's own value back if this plugin's value is in force (a test value too)
        if S.test then S.test.active = false end
        pcall(uiRemove)
        local G0, G = S.original, thresholdNow()
        if G0 and G and G ~= G0 and (G == S.ours or (S.test and G == S.test.value)) then pcall(writeThreshold, G0, "stop") end
        S.live = false
    end,
}
