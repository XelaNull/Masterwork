-- Scenes: a few villagers act out a moment in the village. A service for the mod's other parts: "play scene S in
-- region R now". Three scenes, each short:
--   gathering   a handful of people stand together at a free place near the houses, round a small fire
--   feast       the same, round a table with bread set out
--   vigil       a few people stand before the church and pray; the bell is rung once
--
-- NOTHING HERE HAS BEEN WATCHED IN PLAY. Every part sits behind a switch in PROVEN below, and all of them ship
-- false: the plugin then does nothing but answer its commands, and the service says "not proven in play yet".
-- The parts are tried one call at a time with scenes_step (the list is in ST.LIST, the order in the status).
--
-- THE PROMISE, kept by one function for every way out (R.finish, and H.back for one person): everybody is handed
-- back and every prop is removed
--   * when the scene is over, when it fails, when a step raises an error;
--   * when a building burns, a calamity of the weather begins, people are sheltering, a storm blows, the region is
--     attacked, or the game runs faster than a scene can follow;
--   * when the plugin stops or is loaded anew (stop); switched off for good, people get an idle task at once;
--   * when the game is saved (game.saved comes AFTER the save was written: the save itself still holds the people
--     with our order and our label, and none of the props; see the next point);
--   * after a load, and after the Lua side started anew: R.sweep clears our label from everybody who carries it
--     and gives them an idle task a little later; a prop an earlier run left in this same world is found by its
--     recorded path and removed when it is certainly ours; with the sweep switch proven, every plain mesh actor
--     that carries our mark is removed too.
-- A person handed back gets one Delaying where they stand (the game replaces it within seconds) and has the label
-- taken off; 15 seconds later whoever still stands in that Delaying gets an idle task (Lazy), looked at twice.
-- Nobody is given an order when their first task is no longer ours: the game, or another part of the mod, has them.
--
-- WHO IS TAKEN: few. At most MAX_PEOPLE (6; a vigil 4; never more than 8), never more than a third of the families,
-- one person of a family at most, within 150 m of the place. Adults only (the other mod takes no children). Never
-- soldiers, retainers or anybody called up; never anybody with goods or a tool in the hand; never anybody another
-- part of the mod leads (Bridge.G.taken and the other holds). First the idle; then people of families without a
-- workplace at plain outdoor work; last, and never in the harvest months, one person of a workplace that keeps
-- another family at work. Ploughing, sowing, reaping, leading animals, trading, fire fighting: never.
-- The mark for the mod's other parts: Bridge.G.taken[<the unit's path>] = "scenes" while a person is ours.
--
-- HOW LONG: counted on the game's own clock (a game day is 40 seconds of play at normal speed, so "an hour" of the
-- game is under two seconds: nobody can walk anywhere in that). 25 to 60 game seconds to come (as long as the
-- farthest person chosen needs at a walk: see K.PACE_CMS), then 25 (gathering), 35 (feast) or 20 (vigil) together:
-- 45 seconds to a minute and a half of play at normal speed. While the game is paused nothing is ordered. After 10
-- minutes of real time a scene ends whatever.
--
-- THE HOLD (2026-12-13). A villager with nothing to do is given work by the game at the unit's next turn, 2 to 4
-- seconds later, so today's hold is a Delaying given again and again (watched: 36 orders to keep 2 people 37
-- seconds). Three other ways, from our own study of how the game hands out tasks (library\game\notes, read from the
-- game's code, UNTESTED in play), each behind its switch in PROVEN and tried on ONE villager with its own steps:
--   stand      a task the game neither starts nor ends for a civilian (GrabLootOrDismantle, 58), given where they
--              stand: no task is chosen for somebody who has one, and danger is still looked at
--   walkstay   one order that walks to a place and has no arrival of its own (Assemble, 29; or 14): they stay
--   prayhold   the game's Pray at a place; once the praying plays, its count of repetitions is put back to 0 about
--              once a second so that it goes on, and it is let go by setting the count's target to 0
-- With stand or walkstay proven the scene's own loop uses it (H.keepHere, H.second) and gives no order twice; with
-- both false the loop is today's, order for order. The count of orders is in the status (orders, holds).
--
-- ASSETS: nothing is loaded. A mesh, a sound or the game's fire is looked up with StaticFindObject (or read from
-- the engine object) each time it is used, and its class is checked; what is not in memory is left out and the
-- scene runs without it.
--
-- The game calls (names and where the header dump confirms them are in the report of 2026-12-13):
--   people   unit:setTask (Delaying 19, Go To Location 17, Lazy 30, Pray 52), unit.taskLabelOverride
--   holds    unit:setTask (GrabLootOrDismantle 58, Assemble 29, GoingHomeToWarmUp 14), unit:GetAction(),
--            unit.repetitions = 0, unit.targetRepetitions = 0, unit.ClosestEnemyUnit   (NEW: the steps stand_once,
--            walkstay_once, prayhold_once and their looks; nothing of it runs by itself)
--   props    world:SpawnActor(StaticMeshActor), SetMobility, SetStaticMesh, SetActorEnableCollision(false),
--            K2_DestroyActor (the traders' and the camp's way); SetTranslucentSortPriority (the mark) and
--            IsActorBeingDestroyed / IsBeingDestroyed (asked before a destroy) are NEW to the pack
--   fire     GameplayStatics:SpawnEmitterAtLocation with the engine's PS_fireBig, never auto-destroyed;
--            Deactivate and K2_DestroyComponent                              (NEW to the pack)
--   bell     GameplayStatics:SpawnSoundAtLocation, one shot; its component is never kept or touched (NEW)
--   moves    VARuntimeComponent:SetAnimationByName / SetPlayRate             (NEW)
--   ground   KismetSystemLibrary:LineTraceSingle, building.FieldPoints       (as the traders and the camp)

-- (2026-12-13 18:50 to 18:53, watched in play and SEEN ON THE SCREEN at the wooden church of Schwarzholz: look_place
-- for a vigil chose free ground before the church. prop_once: a table with cups on it stood on the ground in the
-- churchyard; prop_undo took it away. fire_once: a fire with smoke burned beside it (nearer a bonfire than a
-- campfire at scale 0.3); fire_undo put it out. walk_once: Ottilig walked 18 m to 5 m, Anna 16 m to the spot.
-- So: place, walk, prop, fire = true. NOT PROVEN: a single hold or Pray lasts under four seconds before the game
-- gives other work (only the scene's own loop holds anyone: watch scenes_play); anim_once answered "set" but the
-- clip read back unchanged; the bell was rung but nobody has said they heard it.)
local PROVEN = {
    place = true,      -- the free place: buildings, plots and the ground read as the look says (look_place)
    walk = true,       -- one person led to a place, held there and handed back (walk_once ... lazy_once)
    prop = true,       -- a table set down and taken away again (prop_once, prop_undo)
    fire = true,       -- the game's fire started and put out (fire_once, fire_undo)
    bell = false,      -- the church bell rung once (bell_once)
    pray = false,      -- the game's own Pray task given by hand (pray_once)
    anim = false,      -- an animation set by name and set back (anim_once, anim_undo)
    whole = false,     -- ONE WHOLE SCENE played by the command scenes_play and watched: people come, are HELD by the
                       -- scene's own loop for its time, and go home. Until then other plugins are answered "not proven
                       -- in play yet" and the settings stay hidden; the command itself runs as soon as place and walk are.
    sweep = false,     -- the scan of every plain mesh actor for our mark (sweep_look, sweep_once)
    -- THE HOLD (the head of the file). NONE OF THE THREE HAS RUN IN THE GAME: they are read from the game's code.
    -- Each is tried with go = true on ONE villager; what must be SEEN before its switch may be set is said here.
    stand = false,     -- stand_once, stand_look, stand_undo: the task 58 on a civilian where they stand.
                       -- SEEN FIRST: the villager stays put for 60 seconds with the game at normal speed and again at
                       -- a fast speed (stand_look: the task still 58, moved 0 m, no path); stays through a night;
                       -- after a save and a load of it the villager is freed within seconds (the sweep; stand_look
                       -- says beforehand whom it would free); an enemy near, or their house on fire, still frees
                       -- them by the game's own doing; stand_undo has them back at work within seconds; they stand
                       -- in a plain pose with nothing odd on their panel. True: a scene holds with ONE order each,
                       -- lets go whoever the game calls away, and the sweep also frees a civilian found in task 58
                       -- with no label of ours.
    walkstay = false,  -- walkstay_once, walkstay_look, walkstay_undo: the walk order with task 29 in place of Go To
                       -- Location. SEEN FIRST: the villager walks to the place (a path within about 5 seconds),
                       -- stops there and stays 60 seconds at normal and at a fast speed (walkstay_look: the task
                       -- still 29, there, not moving); through a night; danger still frees them; walkstay_undo has
                       -- them back at work. Try it as the loop does it (a Delaying first) and with direct = true
                       -- (the one order alone): if only one of the two walks, K.STAY_KICK must say which.
    prayhold = false,  -- prayhold_once, prayhold_look, prayhold_undo: Pray at the place, kept going by repetitions = 0.
                       -- SEEN FIRST: the villager walks to the place and prays; prayhold_look reads action 55 and
                       -- a target count above 1, and the prayer goes on past its own length for the time asked
                       -- (60 seconds) at normal and at a fast speed; prayhold_undo ends it within one clip and they
                       -- go back to work; it is let go by itself when the region is attacked or an enemy comes near
                       -- (the study: somebody in an action does not look at danger, so THIS IS OURS TO DO), and when
                       -- the plugin stops. No scene uses it yet: the switch only records that it was seen.
}

local K = {
    DAY_S = 40,                    -- a game day in seconds of play at normal speed
    -- The time to come, and whom it lets in. (2026-12-13, the watched vigil: 4 were called and 2 "never arrived".
    -- People were asked from as far as 150 m and given 25 game seconds; at a walk that is 25 to 40 m once the
    -- order's own delay is taken off. So the reach and the time did not fit: now nobody is asked from farther than
    -- can be walked in WALK_MAX_S, and a scene waits as long as its farthest person needs, WALK_S at least.)
    WALK_S = 25, WALK_MAX_S = 60,  -- game seconds to come to the place; who is not there by then is let go
    PACE_CMS = 150,                -- a walking villager's cm in one game second (measured: a worker 195, a hunter about 145)
    LEAD_S = 8,                    -- seconds gone before the first step: the gap between the two orders, the unit's turn, the path search
    REAL_CAP_S = 600,              -- a scene older than this in real seconds ends whatever (a long pause included)
    JUMP_S = 400,                  -- the game clock moved this far between two looks: another save, not this scene's time
    FAST = 6,                      -- game seconds in one real second above which a scene cannot follow (the fastest speed)
    MIN_PEOPLE = 12,               -- no scene in a settlement smaller than this
    FEW = 2,                       -- a scene needs at least this many people
    HARD_CAP = 8, VIGIL_CAP = 4,   -- never more people than this, whatever is set
    FAMILY_SHARE = 3,              -- never more people than the families divided by this
    REACH_CM = 0,                  -- nobody farther from the place than this is asked to come (worked out below the table)
    ARRIVE_CM = 400,               -- this close to their spot: there
    NEAR_CM = 900,                 -- a walk that ended this close counts as there
    DRIFT_CM = 800,                -- a held person found farther from their spot than this is walked back
    KICK_MS = 500,                 -- between the Delaying and the Go To Location of one walk order
    NOPATH_S = 2,                  -- a Go To Location still without a path this long after it was given is given again
    RESEND_S = 6,                  -- at least this long between two walk orders to one person
    SENDS = 3,                     -- walk orders to one person in one scene
    PER_TICK = 4,                  -- walk orders in one look
    LAZY_S = 15, LAZY_LOOKS = 2,   -- after the hand-back: still in Delaying this much later: an idle task; looked at twice
    SWEEP_WAIT_S = 3,              -- after a load the sweep waits this long
    MARK = 27183,                  -- the mark on our props: their mesh component's translucent sort priority
    SCAN_MAX = 6000, SCAN_S = 0.05,-- the mark scan looks at this many actors and this long at most
    RING_FROM = 1000, RING_TO = 7000, RING_STEP = 400, RING_ARC = 600,     -- the search for a free place, cm
    CHURCH_FROM = 400, CHURCH_TO = 3000,                                   -- the same before a church, from its wall
    GAP_CM = 300, EDGE_CM = 200,   -- kept clear of a building's reach, and of a plot's edge
    POLY_MAX = 200,                -- an outline of more points than this is not read
    NEIGH_CM = 5000, HOUSES_MAX = 200, MIN_HOUSES = 4,
    FLAT_CM = 90, FLAT_R = 250, HEIGHT_CM = 1200, TRACE_MAX = 30, LOOK_S = 0.08,
    MINE_MAX = 400,                -- buildings of the region remembered for the fire look
    FIRE_SCALE = 0.3,              -- the game's building fire, made small (a guess: to be set by eye in fire_once)
    BELL_UP_CM = 500, BELL_VOLUME = 1.0,
    STORM = 0.8,                   -- rain or snow at or above this: no scene
    -- the three holds of the study (PROVEN.stand, walkstay, prayhold)
    STAND = 58,                    -- ETaskType::GrabLootOrDismantle: for a civilian the game neither starts nor ends it
    STAY = 29,                     -- ETaskType::Assemble: walked to like any place, and no arrival of its own
    STAY_OK = { 29, 14 },          -- the only numbers walkstay_once may give (14 = GoingHomeToWarmUp); never 55 (Rally), never a market or trade task
    STAY_KICK = true,              -- the walk-and-stay order comes after a Delaying, as the proven walk order does;
                                   -- false: the one order alone (only if walkstay_once { direct = true } was seen to walk)
    STILL_CM = 30, STILL_S = 6,    -- moved less than this between two looks, this long after the order: standing
    PRAY_ACTION = 55,              -- EActionType::Pray
    PRAY_HOLD_S = 60, PRAY_MAX_S = 180,   -- a kept prayer is let go after this many real seconds (the step's hold = seconds), at most
    ENEMY_CM = 20000,              -- an enemy this near somebody in a kept prayer: the prayer is let go
}
K.REACH_CM = (K.WALK_MAX_S - K.LEAD_S) * K.PACE_CMS       -- 78 m: what can be walked in the longest time allowed
-- a scene is a list of plain steps (R.steps); one or two of them are done in one look
local SCENES = {
    gathering = { cap = 6, together = 25, ring = 350, steps = { "place", "people", "fire", "walk", "talk", "wait" } },
    feast = { cap = 6, together = 35, ring = 320, steps = { "place", "people", "table", "walk", "talk", "wait" } },
    vigil = { cap = 4, together = 20, row = 150, vigil = true, steps = { "place", "people", "walk", "pray", "bell", "wait" } },
}
-- what a scene shows, by the path it has in the game. Looked up only; what is not in memory is left out.
local MESH = {
    table = "/Game/ManorLords/Buildings/CommonAssets/Tables/SM_Table_with_clutter_A.SM_Table_with_clutter_A",
    bread = "/Game/ManorLords/ResourcesStatic/Baskets/ResStatic_BreadBasket_Cart.ResStatic_BreadBasket_Cart",
    campfire = "/Game/NotStronghold/Buildings/Merged/SM_MERGED_c_campfire.SM_MERGED_c_campfire",
}
local SOUND = {
    bell = "/Game/ManorLords/Audio/Elements/ChurchBells/bellA_long.bellA_long",
    quiet = "/Game/ManorLords/Audio/Attenuations/Att_resourceFx.Att_resourceFx",
}
local CLIPS = { "work_conversationA", "work_conversationB" }
local IDLE_CLIP = "work_idle"
local CHURCH = { [34] = true, [77] = true, [120] = true }      -- EBuildingType: Church_Lv1, Church_Lv2, Church_Lv3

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
local function set(list) local s = {}; for _, v in ipairs(list) do s[v] = true end return s end
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end return n end

-- kept while the game runs, across a restart of this plugin: the scene in hand, who is looked at again, the test
-- steps' things. Nothing of the game is kept in it: paths and numbers only.
Bridge.G.scenes = Bridge.G.scenes or {}
local S = Bridge.G.scenes
local API = nil

-- the plugin's own words in the player's language
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "scenes"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- the record that follows the save: labels = every label text ever put on a villager (the sweep after a load knows
-- ours by it, in whatever language they were written), lastDay = the day of the last scene, out = props standing
-- now { world, props, fire } (for a Lua side that starts anew in the same world), propsEver
local function store()
    local d = nil
    if API and API.store and API.store.get then local ok, v = pcall(API.store.get); if ok and type(v) == "table" then d = v end end
    if not d then S.noStore = S.noStore or {}; d = S.noStore end
    if type(d.labels) ~= "table" then d.labels = {} end
    return d
end
local function saveStore() if API and API.store and API.store.save then pcall(API.store.save) end end
local function say(text) pcall(Bridge.log, "scenes: " .. tostring(text)) end
local function problem(where, e) S.lastError = tostring(where) .. ": " .. tostring(e); say("problem: " .. S.lastError) end

local W, L, P, H, A, X, R, ST = {}, {}, {}, {}, {}, {}, {}, {}

-- ---------------------------------------------------------------- the world: player, region, clock
function W.key()
    local key = nil
    pcall(function()
        local p = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if valid(p) then key = p:GetFullName() end
    end)
    return key
end
-- the game's clock in days, with the hour as the fraction; nil when it cannot be read
function W.clock()
    local tc = find(S.tcPath)
    if not (tc and isA(tc, classOf("/Script/ManorLords.TemporalComponent"))) then
        local ok, o = pcall(FindFirstOf, "TemporalComponent")
        if not (ok and valid(o)) then return nil end
        tc, S.tcPath = o, pathOf(o)
    end
    local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
    if ok and type(t) == "number" then return t end
    return nil
end
function W.world()
    local w = nil
    pcall(function() w = Bridge.world and Bridge.world() or nil end)
    return valid(w) and w or nil
end
-- the player and one of their regions: the one asked for (its number in the list, its path or its full name), or
-- the one with the most people. Looked up fresh; the objects are for this call only.
function W.now(ask)
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil, "no game is running" end
    local meName = me:GetFullName()
    local list, main = {}, nil
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not valid(r) then return end
            local own = r.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local e = { r = r, path = pathOf(r), full = r:GetFullName(), n = math.floor(num(r:getNumTotalPopulation())), attacked = r.isUnderAttack == true }
            list[#list + 1] = e
            if not main or e.n > main.n then main = e end
        end)
    end
    if not main then return nil, "you hold no region" end
    local pick = main
    if ask ~= nil then
        pick = nil
        for i, e in ipairs(list) do if ask == i or ask == e.path or ask == e.full then pick = e end end
        if not pick then return nil, "no region of yours answers to that" end
    end
    return { me = me, meName = meName, key = meName, region = pick.r, regionPath = pick.path, people = pick.n, attacked = pick.attacked,
        regions = #list, clock = W.clock() }
end
-- the same for a scene in hand, without a search through every object: the region by its path
function W.again(run)
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local r = find(run.region)
    if not (r and isA(r, classOf("/Script/ManorLords.Region"))) then return nil end
    local mine, attacked = false, false
    pcall(function() local own = r.ownerPawn; mine = valid(own) and own:GetFullName() == meName; attacked = r.isUnderAttack == true end)
    if not mine then return nil end
    return { me = me, meName = meName, key = meName, region = r, regionPath = run.region, attacked = attacked, clock = W.clock() }
end
-- does one of the region's buildings burn (the buildings remembered by path when the place was chosen)
function W.burning(paths)
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    if not BM then return false end
    for _, p in ipairs(paths or {}) do
        local b = find(p)
        if b and isA(b, BM) then
            local ok, f = pcall(function() return b.onFire == true end)
            if ok and f then return true end
        end
    end
    return false
end
-- a reason to stand back, or nil. What the weather tells on the bus comes only when a calamity is over, so what is
-- under way is read from the weather's own record: its calamity for this map, and the people it leads to shelter.
function W.quiet(w, run)
    if run and W.burning(run.mine) then return "a building burns" end
    if w.attacked then return "the region is under attack" end
    local G = Bridge.G.weather
    if type(G) == "table" then
        local phase, kind = nil, nil
        pcall(function() local c = G.data.levels[Bridge.levelName()].cal; phase, kind = c.phase, c.kind end)
        if phase == "raging" or phase == "waiting" then return "a calamity of the weather (" .. tostring(kind) .. ")" end
    end
    if type(Bridge.G.taken) == "table" then
        for _, who in pairs(Bridge.G.taken) do if who == "weather" then return "people are sheltering from the weather" end end
    end
    local sky = nil
    pcall(function() sky = API and API.view and API.view.weather and API.view.weather() or nil end)
    if type(sky) == "table" and (num(sky.raining) >= K.STORM or num(sky.snowing) >= K.STORM) then return "a storm" end
    return nil
end

-- ---------------------------------------------------------------- the free place
-- (the middle of the houses; rings round it; not on a plot, not near a building; even ground, traced)
local reachCache = {}
function L.reach(bt)
    if reachCache[bt] ~= nil then return reachCache[bt] end
    local r = 800
    pcall(function()
        local t = StaticFindObject("/Game/NotStronghold/Data/buildingStats.buildingStats")
        local row = t:FindRow(tostring(bt))
        if row then local bx, by = num(row.Bounds.X), num(row.Bounds.Y); if bx > 0 and by > 0 then r = 0.5 * math.sqrt(bx * bx + by * by) end end
    end)
    reachCache[bt] = r
    return r
end
-- a building's outline (plots, fields, pastures), copied to plain numbers. The points are taken as places in the
-- world (so the camp reads them, 2026-12-01); the other mod found outlines counted from the building too: when the
-- outline's middle lies nearer to the world's zero than to its building, the building's place is added.
function L.outline(b, e)
    pcall(function()
        local fp = b.FieldPoints
        local n = #fp
        if n < 3 or n > K.POLY_MAX then return end
        local poly, sx, sy = {}, 0, 0
        for i = 1, n do
            local p = fp[i]
            local px, py = num(p.X), num(p.Y)
            poly[i] = { px, py }
            sx, sy = sx + px, sy + py
        end
        local mx, my = sx / n, sy / n
        if mx * mx + my * my < (mx - e.x) ^ 2 + (my - e.y) ^ 2 then for i = 1, n do poly[i][1], poly[i][2] = poly[i][1] + e.x, poly[i][2] + e.y end end
        e.poly = poly
    end)
end
-- every building as plain numbers; the region's own houses and churches; the region's buildings by path
function L.survey(w)
    local out = { all = {}, houses = {}, churches = {}, mine = {}, fire = false }
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    if not BM then return out end
    local regionName = w.region:GetFullName()
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BM) then return end
            local l = b:K2_GetActorLocation()
            local e = { x = num(l.X), y = num(l.Y), z = num(l.Z), t = math.floor(num(b.Data.bType)) }
            if e.x == 0 and e.y == 0 then return end
            e.r = L.reach(e.t)
            L.outline(b, e)
            out.all[#out.all + 1] = e
            local own, reg = b.ownerPawn, b.Region
            if not (valid(own) and own:GetFullName() == w.meName and valid(reg) and reg:GetFullName() == regionName) then return end
            if #out.mine < K.MINE_MAX then out.mine[#out.mine + 1] = pathOf(b) end
            if b.onFire == true then out.fire = true end
            if b.Data.constructed ~= true then return end
            local fn = math.floor(num(b.buildingFunction))
            if fn == 1 then out.houses[#out.houses + 1] = e
            elseif fn == 4 or CHURCH[e.t] then out.churches[#out.churches + 1] = e end
        end)
    end
    return out
end
-- the house with the most houses within 50 m
function L.heart(houses)
    local best, most = nil, -1
    local n = math.min(#houses, K.HOUSES_MAX)
    for i = 1, n do
        local c, a = 0, houses[i]
        for j = 1, n do
            local b = houses[j]
            if i ~= j and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < K.NEIGH_CM ^ 2 then c = c + 1 end
        end
        if c > most then best, most = a, c end
    end
    return best
end
function L.inside(poly, x, y)
    local inside, n = false, #poly
    local j = n
    for i = 1, n do
        local xi, yi, xj, yj = poly[i][1], poly[i][2], poly[j][1], poly[j][2]
        if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then inside = not inside end
        j = i
    end
    return inside
end
function L.nearEdge(poly, x, y, margin)
    local n, m2 = #poly, margin * margin
    local j = n
    for i = 1, n do
        local ax, ay, bx, by = poly[j][1], poly[j][2], poly[i][1], poly[i][2]
        local dx, dy = bx - ax, by - ay
        local len2 = dx * dx + dy * dy
        local t = len2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / len2)) or 0
        local px, py = ax + t * dx - x, ay + t * dy - y
        if px * px + py * py < m2 then return true end
        j = i
    end
    return false
end
function L.clear(blds, x, y)
    for _, e in ipairs(blds) do
        local r = e.r + K.GAP_CM
        if (x - e.x) ^ 2 + (y - e.y) ^ 2 < r * r then return false end
        if e.poly and (L.inside(e.poly, x, y) or L.nearEdge(e.poly, x, y, K.EDGE_CM)) then return false end
    end
    return true
end
-- the ground's height at a point, or nil (a trace straight down, as the trader's post does it)
function L.ground(world, x, y)
    local z = nil
    pcall(function()
        local KSL = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        local black = { R = 0, G = 0, B = 0, A = 0 }
        local hit = {}
        local was = KSL:LineTraceSingle(world, { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
        if was then z = tonumber(hit.ImpactPoint.Z) end
    end)
    return z
end
-- even ground: the point and three round it within FLAT_CM of each other. Returns the height, or nil.
function L.flat(world, x, y)
    local z = L.ground(world, x, y)
    if not z then return nil end
    local lo, hi = z, z
    for i = 0, 2 do
        local a = i * 2 * math.pi / 3
        local h = L.ground(world, x + K.FLAT_R * math.cos(a), y + K.FLAT_R * math.sin(a))
        if not h then return nil end
        lo, hi = math.min(lo, h), math.max(hi, h)
    end
    if hi - lo > K.FLAT_CM then return nil end
    return z
end
-- The place a scene would choose: numbers only. vigil: before the church. Returns place or nil and why, and the survey.
function L.look(w, vigil)
    local t0 = os.clock()
    local world = W.world()
    if not world then return nil, "the world cannot be reached" end
    local B = L.survey(w)
    if B.fire then return nil, "a building burns", B end
    local c, from, to = nil, K.RING_FROM, K.RING_TO
    if vigil then
        c = B.churches[1]
        if not c then return nil, "no church stands here", B end
        from, to = c.r + K.CHURCH_FROM, c.r + K.CHURCH_TO
    else
        if #B.houses < K.MIN_HOUSES then return nil, "too few houses stand here", B end
        c = L.heart(B.houses)
    end
    local near, far = {}, (to + 30000) ^ 2
    for _, e in ipairs(B.all) do if (e.x - c.x) ^ 2 + (e.y - c.y) ^ 2 < far then near[#near + 1] = e end end
    local tried, traced, ring = 0, 0, 0
    for r = from, to, K.RING_STEP do
        ring = ring + 1
        local n = math.max(8, math.floor(2 * math.pi * r / K.RING_ARC))
        for i = 0, n - 1 do
            if traced >= K.TRACE_MAX or os.clock() - t0 > K.LOOK_S then return nil, "no free place was found in the time allowed", B end
            local a = (i + ring * 0.37) * 2 * math.pi / n
            local x, y = c.x + r * math.cos(a), c.y + r * math.sin(a)
            tried = tried + 1
            if L.clear(near, x, y) then
                traced = traced + 1
                local z = L.flat(world, x, y)
                if z and math.abs(z - c.z) <= K.HEIGHT_CM then
                    local p = { x = math.floor(x), y = math.floor(y), z = math.floor(z), cx = math.floor(c.x), cy = math.floor(c.y), cz = math.floor(c.z),
                        metres = math.floor(r / 100), houses = #B.houses, churches = #B.churches, buildings = #B.all, tried = tried, traced = traced,
                        ms = math.floor((os.clock() - t0) * 1000) }
                    if vigil then p.fx, p.fy, p.fz = p.cx, p.cy, p.cz end
                    return p, nil, B
                end
            end
        end
    end
    return nil, "no free, even place near the " .. (vigil and "church" or "houses"), B
end

-- ---------------------------------------------------------------- the people
P.ARMS = set({ 24, 34, 35, 36, 37, 38, 39, 45, 50, 51, 55, 59 })          -- fighting, drill, retreat, flight, fetching arms, rally, mounting
P.FIRE = 49                                                               -- fighting a fire
-- plain outdoor work a person may be asked away from: building, felling, gathering, herbs, planting, levelling, tending trees
P.WORK_OK = set({ 1, 3, 23, 31, 57, 62, 66 })
P.HARVEST = { [8] = true, [9] = true, [10] = true }                       -- months in which nobody is asked away from a workplace
function P.read(u)
    local r = nil
    pcall(function()
        local ts = u.Tasks
        local p = u.realPos
        r = { task = #ts > 0 and math.floor(num(ts[1].Type)) or 0, dead = u.dead == true, rallied = u.isBeingRallied == true,
            role = math.floor(num(u.currentUnitRole)), arole = math.floor(num(u.assignedUnitRole)),
            carrying = #u.Inventory > 0 or math.floor(num(u.locomotionStance)) ~= 0,
            x = num(p.X), y = num(p.Y), z = num(p.Z), fam = math.floor(num(u.workerFamilyID)) }
    end)
    return r
end
function P.name(u) local ok, n = pcall(function() return u.DisplayName:ToString() end); return (ok and type(n) == "string") and n or "" end
function P.steps(u) local ok, n = pcall(function() return #u.Path end); return ok and n or 0 end
-- led by another part of the mod: the shared mark, the hunting party, the ox drivers, ranked workers on a walk
function P.elsewhere(key, u)
    local tk = Bridge.G.taken
    if type(tk) == "table" and tk[key] ~= nil and tk[key] ~= "scenes" then return tostring(tk[key]) end
    local ev = Bridge.G.events
    if type(ev) == "table" and type(ev.partyHeld) == "table" and ev.partyHeld[key] then return "events" end
    local ah = Bridge.G.animal_handling
    if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[key] then return "animal_handling" end
    local we = Bridge.G.workshop_expertise
    if type(we) == "table" and type(we.walk) == "table" then
        local ok, uid = pcall(function() return u.UniqueID end)
        if ok and uid ~= nil and we.walk[uid] then return "workshop_expertise" end
    end
    return nil
end
function P.mark(key, on)
    if on then
        if type(Bridge.G.taken) ~= "table" then Bridge.G.taken = {} end
        Bridge.G.taken[key] = "scenes"
    elseif type(Bridge.G.taken) == "table" and Bridge.G.taken[key] == "scenes" then Bridge.G.taken[key] = nil end
end
-- may this person be asked: plain values { key, name, fam, tier, d, x, y, z, task }, or nil and why not.
-- work, workN: the family's workplace (a path) and how many families work there; place: where the scene is
function P.one(u, place, work, workN, harvest)
    local r = P.read(u)
    if not r then return nil, "could not be read" end
    if r.dead then return nil, "dead" end
    if r.role == 4 or r.role == 5 or r.arole == 4 or r.arole == 5 then return nil, "a soldier" end
    if r.role ~= 0 and r.role ~= 1 then return nil, "a child" end
    if r.rallied or P.ARMS[r.task] then return nil, "called to arms" end
    if r.carrying then return nil, "hands full" end
    if r.x == 0 and r.y == 0 then return nil, "no place" end
    local key = pathOf(u)
    if not key then return nil, "could not be read" end
    if P.elsewhere(key, u) then return nil, "led by another part of the mod" end
    local tier = nil
    if r.task == 0 or r.task == 30 then tier = 1
    elseif P.WORK_OK[r.task] then
        if not work then tier = 2
        elseif workN >= 2 and not harvest then tier = 3
        else return nil, "their workplace would stand still" end
    else return nil, "busy" end
    local d = math.sqrt((r.x - place.x) ^ 2 + (r.y - place.y) ^ 2)
    if d > K.REACH_CM then return nil, "too far away" end
    return { key = key, name = P.name(u), fam = r.fam, tier = tier, d = math.floor(d), x = r.x, y = r.y, z = r.z, task = r.task }
end
-- who would come: the nearest of the idle first, one of a family, one of a workplace. Returns the list and counts.
function P.pick(w, place, cap)
    local UNIT, BM = classOf("/Script/ManorLords.SMUnit"), classOf("/Script/ManorLords.SMBuildingMaster")
    local info = { families = 0, seen = 0, whyNot = {} }
    if not UNIT then return {}, info end
    local month = nil
    pcall(function() month = math.floor(num((API.view.calendar() or {}).month)) end)
    local harvest = P.HARVEST[month] == true
    local cands = {}
    pcall(function()
        local fams = w.region.workerFamilies
        for i = 1, #fams do
            info.families = info.families + 1
            local f = fams[i]
            local work, workN = nil, 0
            pcall(function() local b = f.assignedTo; if isA(b, BM) then work = pathOf(b); workN = math.floor(num(b.numActiveWorkerFamilies)) end end)
            local best = nil
            pcall(function()
                local ms = f.familyMembers
                for j = 1, #ms do
                    local u = ms[j]
                    if isA(u, UNIT) then
                        info.seen = info.seen + 1
                        local c, why = P.one(u, place, work, workN, harvest)
                        if c then
                            if not best or c.tier < best.tier or (c.tier == best.tier and c.d < best.d) then best = c end
                        else info.whyNot[why] = (info.whyNot[why] or 0) + 1 end
                    end
                end
            end)
            if best then best.work = work; cands[#cands + 1] = best end
        end
    end)
    table.sort(cands, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.d ~= b.d then return a.d < b.d end
        return a.key < b.key
    end)
    local most = math.max(0, math.min(math.floor(num(cap)), K.HARD_CAP, math.floor(info.families / K.FAMILY_SHARE)))
    local out, works = {}, {}
    for _, c in ipairs(cands) do
        if #out >= most then break end
        if c.tier < 3 or not works[c.work] then
            if c.tier == 3 then works[c.work] = true end
            out[#out + 1] = c
        end
    end
    info.free, info.most, info.harvest = #cands, most, harvest
    return out, info
end

-- ---------------------------------------------------------------- an animation by name
-- the person's first animation component, fetched fresh each time and never kept
function A.component(u)
    local rc = nil
    local RT = classOf("/Script/VertexAnimationManager.VARuntimeComponent")
    if not RT then return nil end
    pcall(function()
        local arr = u.VAMPControllers
        for k = 1, #arr do
            if rc then break end
            local c = nil
            pcall(function() c = arr[k]:Get() end)
            if valid(c) and math.floor(num(c.InstanceIndex)) >= 0 then
                local r = c:GetRuntimeComponent()
                if isA(r, RT) then rc = r end
            end
        end
    end)
    return rc
end
function A.now(u)
    local rc = A.component(u)
    if not rc then return nil end
    local ok, n = pcall(function() return rc.animationName:ToString() end)
    return ok and n or nil
end
-- set a clip (looping), keeping the pace it had. Returns true and the clip's name before, or false and why.
function A.set(u, clip)
    local rc = A.component(u)
    if not rc then return false, "no animation component" end
    local was = nil
    local ok, e = pcall(function()
        was = rc.animationName:ToString()
        local rate = rc:GetPlayRate()
        rc:SetAnimationByName(FName(clip), true)
        if type(rate) == "number" and rate > 0 then rc:SetPlayRate(rate) end
    end)
    if not ok then return false, tostring(e) end
    return true, was
end

-- ---------------------------------------------------------------- leading one person, and handing them back
-- a task at a point, in the shape of the game's own Go To Location seen live (as the weather's shelter builds it).
-- fx, fy, fz: the point looked at (Pray); otherwise the point itself.
function H.task(kind, x, y, z, fx, fy, fz)
    local function at() return { Pos = { X = x, Y = y, Z = z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } } end
    return { Type = kind, TargetLocation = at(), finalLocation = at(), targetEntityLocation = { X = fx or x, Y = fy or y, Z = fz or z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
end
-- (a task to a place that reads as zeros is ended by the game at once: no order is given there)
function H.nowhere(x, y, z) return type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0 and (tonumber(z) or 0) == 0) end
function H.order(u, kind, x, y, z, fx, fy, fz)
    if H.nowhere(x, y, z) then return false, "no place to give the order at" end
    local ok, e = pcall(function() u:setTask(H.task(kind, x, y, z, fx, fy, fz)) end)
    S.orders = (S.orders or 0) + 1
    if not ok then problem("setTask " .. tostring(kind), e) end
    return ok, ok and nil or tostring(e)
end
-- (setTask over a task the person has clears the label: a label is always set AFTER the order)
function H.label(u, text) pcall(function() u.taskLabelOverride = FName(text or "None") end) end
function H.labelOf(u)
    local s = nil
    pcall(function() s = u.taskLabelOverride:ToString() end)
    return s
end
function H.ours(text) return type(text) == "string" and store().labels[text] == true end
-- the person of a record, only when it is certainly the same one: in this world, a villager, the same name and family
function H.unit(rec)
    if type(rec) ~= "table" or (rec.world ~= nil and rec.world ~= W.key()) then return nil end
    local u = find(rec.key)
    if not (u and isA(u, classOf("/Script/ManorLords.SMUnit"))) then return nil end
    if rec.name ~= nil then
        local ok, same = pcall(function() return u.DisplayName:ToString() == rec.name and math.floor(num(u.workerFamilyID)) == rec.fam end)
        if not (ok and same) then return nil end
    end
    return u
end
-- Which task walks this person to their spot: Go To Location (17), today's and proven; with PROVEN.walkstay the
-- study's walk-and-stay (K.STAY); a test step names its own (rec.stayType).
function H.walkKind(rec) return rec.stayType or (PROVEN.walkstay and K.STAY) or 17 end
-- The walk-and-stay order to their spot: ONE order. there: they are at the spot already, so it only holds them.
function H.stay(rec, u, kind, there)
    local ok, e = H.order(u, kind, rec.sx, rec.sy, rec.sz)
    if not ok then return false, e end
    H.label(u, rec.label)
    rec.gave, rec.walk, rec.at, rec.wait, rec.hold = kind, kind, os.clock(), nil, "walkstay"
    if there then
        rec.st, rec.heldAt = "held", rec.at
        rec.holds, rec.animDue = (rec.holds or 0) + 1, true
    else rec.st = "go" end
    return true
end
-- The walk order: a Delaying where they stand, and half a second later the Go To Location (a Go To Location put
-- over another starts no path). The second half comes through the mod's own queue, or at the next look.
function H.send(rec, u, r)
    local kind = H.walkKind(rec)
    if kind ~= 17 and (rec.direct == true or (rec.direct == nil and not K.STAY_KICK)) then
        local okS, eS = H.stay(rec, u, kind, false)
        if okS then rec.sends, rec.gen = (rec.sends or 0) + 1, (rec.gen or 0) + 1 end
        return okS, eS
    end
    local ok, e = H.order(u, 19, r.x, r.y, r.z)
    if not ok then return false, e end
    H.label(u, rec.label)
    rec.st, rec.gave, rec.at, rec.sends, rec.gen = "go", 19, os.clock(), (rec.sends or 0) + 1, (rec.gen or 0) + 1
    rec.wait = rec.at + K.KICK_MS / 1000
    local gen = rec.gen
    if Bridge.after then
        Bridge.after(K.KICK_MS, function()
            local ok2, e2 = pcall(H.second, rec, gen)
            if not ok2 then problem("the walk's second half", e2) end
        end)
    end
    return true
end
function H.second(rec, gen)
    if rec.back or rec.st ~= "go" or not rec.wait or (gen ~= nil and gen ~= rec.gen) then return false end
    rec.wait = nil
    local u = H.unit(rec)
    if not u then return false end
    local r = P.read(u)
    -- (2026-12-13 18:28, seen in play at a fast game speed: half a second after the Delaying the villager stood idle
    -- again, task 0, and the walk was never ordered. A Delaying that has run out is not somebody else's order: idle
    -- (0 or 30) goes on to the walk. Any other task: somebody gave it meanwhile, and the next look sees it.)
    if not r or r.dead or r.rallied or (r.task ~= 19 and r.task ~= 0 and r.task ~= 30) then return false end
    local kind = H.walkKind(rec)
    local ok = H.order(u, kind, rec.sx, rec.sy, rec.sz)
    if ok then
        H.label(u, rec.label)
        rec.gave, rec.walk, rec.at = kind, kind, os.clock()
        if kind ~= 17 then rec.hold = "walkstay" end
    end
    return ok
end
-- held where they stand: a Delaying (the game ends one after a few seconds: it is given again when it was replaced),
-- or the game's own Pray, looking at fx, fy, fz
function H.hold(rec, u, r, pray)
    local ok, e
    if pray then ok, e = H.order(u, 52, r.x, r.y, r.z, rec.fx, rec.fy, rec.fz) else ok, e = H.order(u, 19, r.x, r.y, r.z) end
    if not ok then return false, e end
    H.label(u, rec.label)
    rec.st, rec.gave, rec.at, rec.wait = "held", pray and 52 or 19, os.clock(), nil
    rec.holds, rec.animDue = (rec.holds or 0) + 1, true              -- (a new order: a clip we set is set again)
    rec.hold = nil
    return true
end

-- ---------------------------------------------------------------- the three holds of the study
-- (PROVEN.stand, walkstay, prayhold; library\game\notes\villager_tasks.md: what we learned, in our own words.
-- Nothing here has run in the game.)
-- OUR hold types: a task of one of these never ends by itself, so whoever stands in one must be let go by us.
H.STAY = set(K.STAY_OK)
H.HOLDS = { [K.STAND] = "stand" }
for _, kind in ipairs(K.STAY_OK) do H.HOLDS[kind] = "walkstay" end
-- what the person is doing with their body, as the game's own number (55 = praying), or nil
function H.action(u)
    local ok, a = pcall(function() return u:GetAction() end)
    if ok and tonumber(a) then return math.floor(tonumber(a)) end
    return nil
end
-- "Stand here": the task 58 where they stand. For a civilian the game starts nothing for it and has no arrival for
-- it, and it picks no work for somebody who holds a task: so they stay until the game frees them for danger (it
-- still looks: nothing plays on their body), somebody else gives them a task, or we hand them back. ONE order.
function H.stand(rec, u, r)
    local ok, e = H.order(u, K.STAND, r.x, r.y, r.z)
    if not ok then return false, e end
    H.label(u, rec.label)
    rec.st, rec.gave, rec.at, rec.wait, rec.hold = "held", K.STAND, os.clock(), nil, "stand"
    rec.hx, rec.hy, rec.heldAt, rec.lostAt, rec.lostTo = r.x, r.y, rec.at, nil, nil
    rec.holds, rec.animDue = (rec.holds or 0) + 1, true
    return true
end
-- The scene's own hold. The stand of the study when it is proven; else the walk-and-stay order at their spot when
-- that is proven; else today's way (H.hold: a Delaying, given again each time the game replaces it). A prayer
-- (the vigil, PROVEN.pray) is today's Pray whatever is proven.
function H.keepHere(rec, u, r, pray)
    if pray or not (PROVEN.stand or PROVEN.walkstay) then return H.hold(rec, u, r, pray) end
    if PROVEN.stand then return H.stand(rec, u, r) end
    return H.stay(rec, u, K.STAY, true)
end
function H.holdWords()
    if PROVEN.stand and PROVEN.walkstay then return "walk-and-stay (task " .. K.STAY .. ") to come, stand here (task " .. K.STAND .. ") where that was replaced: one order each, none given again" end
    if PROVEN.stand then return "stand here (task " .. K.STAND .. "): one order on arrival, none given again" end
    if PROVEN.walkstay then return "walk-and-stay (task " .. K.STAY .. "): the order that brings them holds them" end
    return "today's way: a Delaying, given again each time the game replaces it"
end
-- A test villager in a hold, looked at (reads only): when the game replaced our task, and when they were there.
function H.watch(rec)
    if rec.back or rec.wait or rec.lostAt or not H.HOLDS[rec.gave] then return end
    local u = H.unit(rec)
    local r = u and P.read(u) or nil
    if not r then return end
    local now = os.clock()
    if r.task ~= rec.gave then rec.lostAt, rec.lostTo = now, r.task; return end
    if not rec.thereAt and (r.x - rec.sx) ^ 2 + (r.y - rec.sy) ^ 2 <= K.ARRIVE_CM ^ 2 then rec.thereAt = now end
end
-- is the region (by its path) under attack
function H.attacked(path)
    local r = find(path)
    if not (r and isA(r, classOf("/Script/ManorLords.Region"))) then return false end
    local ok, v = pcall(function() return r.isUnderAttack == true end)
    return ok and v
end
-- is the enemy the game has noted for this person alive and within K.ENEMY_CM (its class is checked before a read)
function H.enemyNear(u, r)
    local near = false
    pcall(function()
        local e = u.ClosestEnemyUnit
        if not isA(e, classOf("/Script/ManorLords.SMUnit")) then return end
        local p = P.read(e)
        if p and not p.dead and (p.x ~= 0 or p.y ~= 0) and (p.x - r.x) ^ 2 + (p.y - r.y) ^ 2 <= K.ENEMY_CM ^ 2 then near = true end
    end)
    return near
end
-- The kept prayer, first half: the game's Pray at a place (x, y, z), looking at the record's fx, fy, fz. The game
-- walks them there, starts the praying and ends the TASK in the same step: from then on the praying is something
-- their body does, they hold no task, and our label is gone with the task.
function H.prayAt(rec, u, x, y, z, seconds)
    local ok, e = H.order(u, 52, x, y, z, rec.fx, rec.fy, rec.fz)
    if not ok then return false, e end
    H.label(u, rec.label)
    rec.st, rec.gave, rec.at, rec.wait, rec.hold = "go", 52, os.clock(), nil, "pray"
    rec.sx, rec.sy, rec.sz = x, y, z
    rec.prayUntil, rec.praying, rec.keeps, rec.ended = rec.at + seconds, nil, 0, nil
    return true
end
-- The kept prayer, second half, about once a second for the ONE villager of the test step. While the praying plays
-- the game looks at nothing else of them (no danger, no new work) and ends it when its count of repetitions reaches
-- the target: so the count is put back to 0, and the looking at danger is OURS. The prayer is let go (H.back: the
-- target to 0, so the clip in play is the last) when the region is attacked, an enemy is near, a building burns,
-- they are called to arms, or the time asked for is up. When the Lua side dies without a word the writes stop and
-- the prayer ends by itself with its own count.
function H.prayKeep(rec)
    if rec.back or rec.hold ~= "pray" then return end
    local u = H.unit(rec)
    local r = u and P.read(u) or nil
    if not r or r.dead then H.back(rec, "gone", "plain"); return end
    local now = os.clock()
    local a = H.action(u)
    if a ~= K.PRAY_ACTION then
        if rec.praying then
            rec.ended = { after = math.floor(now - rec.praying), task = r.task, action = a }
            H.back(rec, "the prayer ended by itself", "plain")
        elseif r.rallied or P.ARMS[r.task] or r.task == P.FIRE then H.back(rec, "called away", "plain")
        elseif r.task ~= 52 then
            -- (the Pray task is gone and no praying was seen: the game gave them something else on the way, or the
            -- praying began and ended between two looks, which a look a second apart cannot tell)
            rec.ended = { unseen = true, task = r.task, action = a }
            H.back(rec, "the Pray task was gone and no praying was seen", "plain")
        elseif now >= rec.prayUntil then H.back(rec, "the time was up before the praying began", "plain") end
        return
    end
    rec.praying = rec.praying or now
    -- (keep = false of the step: the prayer is only watched, to learn how long one lasts by itself. No write, and no
    -- look at an enemy; when the time asked for is up it is let go like any other.)
    if rec.noKeep then
        if now >= rec.prayUntil then H.back(rec, "the time is up", "plain") end
        return
    end
    local why = (r.rallied and "called to arms") or (H.attacked(rec.region) and "the region is under attack")
        or (W.burning(rec.mine) and "a building burns") or (H.enemyNear(u, r) and "an enemy is near")
        or (now >= rec.prayUntil and "the time is up") or nil
    if why then H.back(rec, why, "plain"); return end
    local ok, e = pcall(function() u.repetitions = 0 end)
    if ok then rec.keeps = (rec.keeps or 0) + 1 else problem("keeping the prayer", e); H.back(rec, "a write failed", "plain") end
end
-- Hand one person back. Safe to call twice; never raises. mode: nil = a Delaying where they stand and a look 15 s
-- later; "plain" = the Delaying only (the test step); "final" = an idle task at once (nobody will look later).
-- An order is given only while their first task is still the one we gave: otherwise the game has them already.
function H.back(rec, why, mode)
    if type(rec) ~= "table" or rec.back then return false end
    rec.back, rec.backAt = why or "done", os.clock()
    local st, gave, anim, hold = rec.st, rec.gave, rec.anim, rec.hold
    rec.st, rec.wait, rec.anim = nil, nil, nil
    P.mark(rec.key, false)
    local ok, e = pcall(function()
        local u = H.unit(rec)
        if not u then return end
        local r = P.read(u)
        if not r or r.dead then return end
        local mine = H.ours(H.labelOf(u))
        if st and not r.rallied and (r.task == gave or (st == "go" and (r.task == 19 or r.task == 17))) then
            if anim then A.set(u, IDLE_CLIP) end
            H.order(u, mode == "final" and 30 or 19, r.x, r.y, r.z)
            if type(S.later) ~= "table" then S.later = {} end
            if mode == nil then S.later[rec.key] = { key = rec.key, name = rec.name, fam = rec.fam, world = rec.world, at = os.clock() + K.LAZY_S, n = 0 } end
            mine = true
        elseif st and hold == "pray" and H.action(u) == K.PRAY_ACTION then
            -- a kept prayer: they hold no task, so no order is due. The target of the count goes to 0: the clip in
            -- play is the last, and the game gives them work when it ends.
            local okP, eP = pcall(function() u.targetRepetitions = 0 end)
            if okP then rec.letGo = true else problem("letting a prayer go", eP) end
        end
        if mine then H.label(u, nil) end
    end)
    if not ok then problem("handing back", e) end
    return true
end
-- whoever was handed back and still stands in our Delaying a while later gets an idle task; looked at twice
function H.later()
    if type(S.later) ~= "table" or next(S.later) == nil then return 0 end
    local now, due, n = os.clock(), {}, 0
    for key, e in pairs(S.later) do if now >= (tonumber(e.at) or 0) then due[#due + 1] = key end end
    for _, key in ipairs(due) do
        local e, keep = S.later[key], false
        local ours = (S.run and S.run.people[key] and not S.run.people[key].back) or (S.test and S.test.person and S.test.person.key == key and not S.test.person.back)
        local u = not ours and H.unit(e) or nil
        if u and not P.elsewhere(key, u) then
            local r = P.read(u)
            local label = H.labelOf(u)
            local free = label == nil or label == "" or label == "None" or H.ours(label)
            -- (a hold of the study: the stand always, for no civilian is in it by the game's doing; a walk-and-stay
            -- only when the note says it was ours, for the game gives those tasks itself. Never a soldier.)
            local stood = r ~= nil and r.role ~= 5 and (r.task == K.STAND or (e.t ~= nil and r.task == e.t and H.HOLDS[r.task] ~= nil))
            if r and not r.dead and not r.rallied and (r.task == 19 or r.task == 52 or stood) and free then
                H.order(u, 30, r.x, r.y, r.z)
                H.label(u, nil)
                e.n, n = (tonumber(e.n) or 0) + 1, n + 1
                if e.n < K.LAZY_LOOKS then e.at = now + K.LAZY_S; keep = true end
            end
        end
        if not keep then S.later[key] = nil end
    end
    return n
end

-- ---------------------------------------------------------------- props, the fire, the bell
X.OURS = {}
for _, p in pairs(MESH) do X.OURS[p] = true end
-- Destroyed by us in this world, by path: never destroyed a second time (a destroyed actor may still be found for a
-- while, and destroying one twice crashed the other mod's game). Also asked of the engine: is it on its way out.
function X.gone(path, set)
    if type(S.gone) ~= "table" then S.gone = {} end
    if set ~= nil then S.gone[path] = set or nil end
    return S.gone[path] == true
end
function X.going(o, component)
    local ok, v = pcall(function() if component then return o:IsBeingDestroyed() end return o:IsActorBeingDestroyed() end)
    return ok and v == true
end
-- one piece: a plain StaticMeshActor with one of the game's meshes, without collision, carrying our mark.
-- Returns { path, mesh, x, y } or nil and why. The mesh is only looked up: not in memory, no piece.
function X.piece(world, meshPath, x, y, z, yaw)
    local SMA = classOf("/Script/Engine.StaticMeshActor")
    local mesh = find(meshPath)
    if not SMA then return nil, "no StaticMeshActor class" end
    if not (mesh and isA(mesh, classOf("/Script/Engine.StaticMesh"))) then return nil, "not in memory: " .. tostring(meshPath) end
    local a = world:SpawnActor(SMA, { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = yaw or 0, Roll = 0 })
    if not valid(a) then return nil, "SpawnActor gave nothing" end
    local p = pathOf(a)
    local ok, e = pcall(function()
        local c = a.StaticMeshComponent
        c:SetMobility(2)                                   -- Movable: a registered Static component refuses a new mesh
        c:SetStaticMesh(mesh)
        a:SetActorEnableCollision(false)                   -- cursor, camera, unit and path traces pass through
        c:SetTranslucentSortPriority(K.MARK)               -- the mark (the meshes are not see-through: it changes nothing seen)
    end)
    if not ok or not p then pcall(function() a:K2_DestroyActor() end); return nil, tostring(e or "the actor has no name") end
    X.gone(p, false)
    store().propsEver = true
    return { path = p, mesh = meshPath, x = math.floor(x), y = math.floor(y) }
end
-- the actor of a piece, only when it is certainly ours: a plain StaticMeshActor that is not a building part,
-- carrying the mesh we gave it, standing where we put it
function X.actor(piece)
    if type(piece) ~= "table" or not piece.path or X.gone(piece.path) then return nil end
    local a = find(piece.path)
    if not a or X.going(a) then return nil end
    if not isA(a, classOf("/Script/Engine.StaticMeshActor")) or isA(a, classOf("/Script/ManorLords.SMBuilding")) or isA(a, classOf("/Script/ManorLords.SMBuildingMaster")) then return nil end
    local mine = false
    pcall(function()
        local sm = a.StaticMeshComponent.StaticMesh
        if not (valid(sm) and pathOf(sm) == piece.mesh) then return end
        local l = a:K2_GetActorLocation()
        mine = math.abs(num(l.X) - num(piece.x)) < 100 and math.abs(num(l.Y) - num(piece.y)) < 100
    end)
    return mine and a or nil
end
-- Remove pieces. Each is taken out of the list FIRST and destroyed once: an actor is never destroyed twice.
function X.remove(list)
    local n = 0
    while type(list) == "table" and #list > 0 do
        local piece = table.remove(list)
        local a = X.actor(piece)
        if a then
            X.gone(piece.path, true)
            local ok, e = pcall(function() a:K2_DestroyActor() end)
            if ok then n = n + 1 else problem("removing a prop", e) end
        end
    end
    return n
end
-- the game's fire at a point. Never auto-destroyed (a copy of an emitter that destroyed itself crashed the game
-- on 2026-12-01); kept by its path only, and found again by it. Returns { path, sys, x, y, z } or nil and why.
function X.fireOn(world, x, y, z, scale)
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not (valid(eng) and isA(eng, classOf("/Script/ManorLords.RTSMultiEngineCPP"))) then return nil, "the engine object was not found" end
    local GS = classOf("/Script/Engine.Default__GameplayStatics")
    local PSC = classOf("/Script/Engine.ParticleSystemComponent")
    if not (GS and PSC) then return nil, "the engine's classes were not found" end
    local sys = eng.PS_fireBig
    if not isA(sys, classOf("/Script/Engine.ParticleSystem")) then return nil, "the game's fire is not in memory" end
    local s = tonumber(scale) or K.FIRE_SCALE
    local c = GS:SpawnEmitterAtLocation(world, sys, { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = 0, Roll = 0 }, { X = s, Y = s, Z = s }, false, 0, true)
    if not isA(c, PSC) then return nil, "no fire came" end
    X.gone(pathOf(c), false)
    return { path = pathOf(c), sys = pathOf(sys), x = math.floor(x), y = math.floor(y), z = math.floor(z), scale = s }
end
function X.fireOff(f)
    if type(f) ~= "table" or not f.path then return false, "no fire of ours" end
    if X.gone(f.path) then return false, "it was put out already" end
    local c = find(f.path)
    if not (c and isA(c, classOf("/Script/Engine.ParticleSystemComponent"))) or X.going(c, true) then return false, "it is gone already" end
    local same = false
    pcall(function() local t = c.Template; same = valid(t) and pathOf(t) == f.sys end)
    if not same then return false, "what stands there is not our fire" end
    X.gone(f.path, true)
    pcall(function() c:Deactivate() end)
    local ok, e = pcall(function() c:K2_DestroyComponent(c) end)
    if not ok then problem("putting the fire out", e) end
    return ok, ok and nil or tostring(e)
end
-- the church bell, once. The sound's component destroys itself when the bell has rung: it is never kept or touched.
function X.bell(world, x, y, z, volume)
    local GS = classOf("/Script/Engine.Default__GameplayStatics")
    local snd = find(SOUND.bell)
    if not GS then return false, "the engine's classes were not found" end
    if not (snd and isA(snd, classOf("/Script/Engine.SoundBase"))) then return false, "the bell's sound is not in memory" end
    local att = find(SOUND.quiet)
    if not (att and isA(att, classOf("/Script/Engine.SoundAttenuation"))) then att = nil end
    local vol = (tonumber(volume) or K.BELL_VOLUME) * (att and 1 or 0.5)       -- (without the fall-off it is heard everywhere: quieter)
    local ok, e = pcall(function()
        GS:SpawnSoundAtLocation(world, snd, { X = x, Y = y, Z = z + K.BELL_UP_CM }, { Pitch = 0, Yaw = 0, Roll = 0 }, vol, 1, 0, att, nil, true)
    end)
    if not ok then problem("the bell", e) end
    return ok, ok and (att and "rung" or "rung without the fall-off") or tostring(e)
end
function X.inUse(path)
    for _, p in ipairs(S.run and S.run.props or {}) do if p.path == path then return true end end
    return S.test ~= nil and S.test.prop ~= nil and S.test.prop.path == path
end
-- Every plain mesh actor that carries our mark and one of our meshes. destroy: remove those not in use now.
-- (FindAllOf gives building parts too: only the exact class is looked at; capped in number and time.)
function X.scan(destroy)
    local out = { seen = 0, plain = 0, marked = 0, removed = 0, capped = false }
    local t0 = os.clock()
    for _, a in ipairs(FindAllOf("StaticMeshActor") or {}) do
        if out.seen >= K.SCAN_MAX or os.clock() - t0 > K.SCAN_S then out.capped = true; break end
        out.seen = out.seen + 1
        pcall(function()
            if not valid(a) or a:GetClass():GetFullName() ~= "Class /Script/Engine.StaticMeshActor" then return end
            out.plain = out.plain + 1
            local c = a.StaticMeshComponent
            if not valid(c) or math.floor(num(c.TranslucencySortPriority)) ~= K.MARK then return end
            local m = c.StaticMesh
            if not (valid(m) and X.OURS[pathOf(m)]) then return end
            out.marked = out.marked + 1
            local p = pathOf(a)
            if destroy and p and not X.inUse(p) and not X.gone(p) and not X.going(a) then
                X.gone(p, true)
                a:K2_DestroyActor()
                out.removed = out.removed + 1
            end
        end)
    end
    out.ms = math.floor((os.clock() - t0) * 1000)
    return out
end
-- what stands now, written where a Lua side that starts anew in this same world finds it
function X.record()
    local st = store()
    local props, fire = {}, nil
    for _, p in ipairs(S.run and S.run.props or {}) do props[#props + 1] = copy(p) end
    if S.run and S.run.fire then fire = copy(S.run.fire) end
    if S.test and S.test.prop then props[#props + 1] = copy(S.test.prop) end
    if S.test and S.test.fire then fire = fire or copy(S.test.fire) end
    if #props == 0 and not fire then st.out = nil else st.out = { world = W.key(), props = props, fire = fire } end
    saveStore()
end

-- ---------------------------------------------------------------- a scene
function R.ready(name)
    local def = SCENES[tostring(name)]
    if not def then return false, "no such scene (gathering, feast, vigil)" end
    if not (PROVEN.place and PROVEN.walk) then return false, "not proven in play yet" end
    if name == "feast" and not PROVEN.prop then return false, "the table is not proven in play yet" end
    return true
end
function R.anyReady() return (R.ready("gathering")) or (R.ready("feast")) or (R.ready("vigil")) end
function R.cap(def)
    local want = math.floor(num(API and API.settings and API.settings.MAX_PEOPLE or def.cap))
    return math.max(K.FEW, math.min(want, def.vigil and K.VIGIL_CAP or K.HARD_CAP))
end
-- the words on a villager's own panel while they are at a scene
function R.label(name)
    if name == "feast" then return T("At a feast") end
    if name == "vigil" then return T("At a vigil") end
    return T("At a gathering")
end
function R.tell(event, info) if API and API.emit then pcall(API.emit, event, info) end end
-- Begin a scene: q = { scene, region, by, why }. Returns true and { id, scene, state = "begun" }, or false and why.
-- Only the asking is done here; the place and the people are looked for in the next looks, and how it went is told
-- on the bus (scenes.begun when people were found, scenes.ended always).
function R.begin(q)
    if type(q) ~= "table" then q = { scene = q } end
    local name = tostring(q.scene or "")
    local def = SCENES[name]
    if not def then return false, "no such scene (gathering, feast, vigil)" end
    if not API or API.settings.ENABLED == false then return false, "the scenes are switched off" end
    local okR, whyR = R.ready(name)
    if not okR then return false, whyR end
    if S.run then return false, "a scene is being played (" .. tostring(S.run.scene) .. ")" end
    if S.test and (S.test.person or S.test.prop or S.test.fire) then return false, "a test step's things still stand: undo them first" end
    local w, why = W.now(q.region)
    if not w then return false, why end
    if w.people < K.MIN_PEOPLE then return false, "too few people live here" end
    local st = store()
    local day = w.clock and math.floor(w.clock) or nil
    local gap = math.max(0, math.floor(num(API.settings.GAP_DAYS)))
    if day and st.lastDay and day >= st.lastDay and day - st.lastDay < gap then return false, "a scene was played " .. (day - st.lastDay) .. " day(s) ago" end
    local quiet = W.quiet(w)
    if quiet then return false, "not now: " .. quiet end
    S.n = (S.n or 0) + 1
    S.run = { id = S.n, scene = name, by = tostring(q.by or "somebody"), why = q.why ~= nil and tostring(q.why) or nil, region = w.regionPath, world = w.key,
        i = 1, people = {}, order = {}, props = {}, mine = {}, left = {}, came = 0, r0 = os.clock(), label = R.label(name), o0 = S.orders or 0 }
    st.labels[S.run.label] = true
    saveStore()
    say(name .. " asked for by " .. S.run.by .. (S.run.why and (" (" .. S.run.why .. ")") or ""))
    return true, { id = S.run.id, scene = name, state = "begun" }
end
-- End the scene, whatever state it is in: everybody handed back, every prop removed. Safe to call twice.
function R.finish(why, mode)
    local run = S.run
    if not run then return false end
    S.run = nil                                    -- first: whatever fails below, the scene is over
    for _, key in ipairs(run.order) do
        local ok, e = pcall(H.back, run.people[key], why, mode)
        if not ok then P.mark(key, false); problem("handing back", e) end
    end
    local props, fire = run.props, run.fire
    run.props, run.fire = {}, nil
    local removed = 0
    local okP, eP = pcall(function() removed = X.remove(props); if fire then X.fireOff(fire) end end)
    if not okP then problem("clearing the place", eP) end
    pcall(X.record)
    -- (the orders of this scene, the hand-backs included, and how many of them were holds: for the before and after
    -- of the hold. Watched on 2026-12-13 with today's way: 36 orders for 2 people in 37 seconds.)
    local holds = 0
    for _, key in ipairs(run.order) do holds = holds + (tonumber(run.people[key].holds) or 0) end
    S.last = { id = run.id, scene = run.scene, by = run.by, ended = tostring(why or "done"), people = #run.order, came = run.came, props = removed,
        left = run.left, seconds = math.floor(os.clock() - run.r0), orders = (S.orders or 0) - (run.o0 or 0), holds = holds, hold = H.holdWords(),
        walkSeconds = run.walkS, farthestMetres = run.far }
    say(run.scene .. " ended: " .. S.last.ended .. " (" .. run.came .. " of " .. #run.order .. " came; " .. S.last.orders .. " orders, " .. holds .. " of them holds)")
    R.tell("scenes.ended", { id = run.id, scene = run.scene, by = run.by, why = S.last.ended, came = run.came })
    return true
end
-- Another game was loaded: the old world's people and props died with it. Nothing of it is looked up or ordered
-- again; what the loaded save itself holds of ours is for the sweep.
function R.loaded(why)
    local run, test = S.run, S.test
    S.run, S.test, S.later, S.tcPath, S.gone = nil, nil, {}, nil, {}
    if run then for _, rec in pairs(run.people) do rec.back = "another game" end end
    if test and test.person then test.person.back = "another game" end
    if type(Bridge.G.taken) == "table" then
        for key, who in pairs(Bridge.G.taken) do if who == "scenes" then Bridge.G.taken[key] = nil end end
    end
    if run then
        S.last = { id = run.id, scene = run.scene, by = run.by, ended = tostring(why), people = #run.order, came = run.came }
        R.tell("scenes.ended", { id = run.id, scene = run.scene, by = run.by, why = tostring(why), came = run.came })
    end
    S.sweepDue = os.clock() + K.SWEEP_WAIT_S
end
-- Once after a load, and once when the Lua side starts: what an earlier run left.
-- force: the mark scan too, whatever the switch says (the test step).
function R.sweep(force)
    S.sweepDue = nil
    local st = store()
    local out = { people = 0, props = 0, fire = false }
    -- props an earlier run of the script left in this same world: by their recorded path, only when certainly ours
    if type(st.out) == "table" and not S.run and not (S.test and (S.test.prop or S.test.fire)) then
        if st.out.world ~= nil and st.out.world == W.key() then
            out.props = X.remove(st.out.props)
            if st.out.fire then out.fire = (X.fireOff(st.out.fire)) == true end
        end
        st.out = nil
        saveStore()
    end
    -- people who carry a label of ours: the label is taken off; who stands in our order gets an idle task later.
    -- A hold of the study never ends by itself (a save made in the middle of a scene, a mod that was stopped): who
    -- carries our label in one is freed at the next look. With the stand proven (PROVEN.stand; only then is every
    -- villager's task read here) a civilian in the stand's task WITHOUT our label is freed too, unless another
    -- part of the mod has them: the game gives that task to soldiers only. Never a soldier, never anybody called up.
    if (next(st.labels) ~= nil or PROVEN.stand) and not S.run then
        local w = W.now()
        local UNIT = classOf("/Script/ManorLords.SMUnit")
        local key = w and w.key or nil
        for _, r in ipairs((w and UNIT) and (FindAllOf("BP_Region_C") or {}) or {}) do
            pcall(function()
                local own = r.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                local fams = r.workerFamilies
                for i = 1, #fams do
                    local ms = fams[i].familyMembers
                    for j = 1, #ms do
                        local u = ms[j]
                        local labelled = isA(u, UNIT) and H.ours(H.labelOf(u))
                        if labelled or (PROVEN.stand and isA(u, UNIT)) then
                            local k = pathOf(u)
                            local mineNow = S.test and S.test.person and S.test.person.key == k and not S.test.person.back
                            if k and not mineNow then
                                local p = P.read(u)
                                local held = p ~= nil and not p.dead and H.HOLDS[p.task] ~= nil
                                if labelled then
                                    H.label(u, nil)
                                    out.people = out.people + 1
                                    if held then S.later[k] = { key = k, world = key, at = os.clock(), n = 0, t = p.task }
                                    elseif p and not p.dead and (p.task == 19 or p.task == 52) then S.later[k] = { key = k, world = key, at = os.clock() + K.LAZY_S, n = 0 } end
                                elseif held and p.task == K.STAND and p.role ~= 5 and not p.rallied and not P.elsewhere(k, u) then
                                    S.later[k] = { key = k, world = key, at = os.clock(), n = 0, t = p.task }
                                    out.stood = (out.stood or 0) + 1
                                end
                            end
                        end
                    end
                end
            end)
        end
    end
    if (force or PROVEN.sweep) and st.propsEver then out.scan = X.scan(true) end
    S.swept = out
    if out.people > 0 or out.props > 0 or out.stood then
        say("after a load or a new start: " .. out.people .. " people still labelled, " .. out.props .. " props left behind; cleared"
            .. (out.stood and ("; " .. out.stood .. " found standing in task " .. K.STAND .. " with no label: freed") or ""))
    end
    return out
end

-- the spots people stand on: a ring round the place, or a row before the church
function R.spots(def, place, n)
    local out = {}
    if def.vigil then
        local dx, dy = place.fx - place.x, place.fy - place.y
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 1 then dx, dy, len = 1, 0, 1 end
        local nx, ny = -dy / len, dx / len
        for i = 1, n do
            local off = (i - (n + 1) / 2) * def.row
            out[i] = { x = place.x + nx * off, y = place.y + ny * off, z = place.z }
        end
    else
        for i = 1, n do
            local a = (i - 1) * 2 * math.pi / n
            out[i] = { x = place.x + def.ring * math.cos(a), y = place.y + def.ring * math.sin(a), z = place.z }
        end
    end
    return out
end
function R.drop(run, rec, why, mode)
    if H.back(rec, why, mode) then run.left[why] = (run.left[why] or 0) + 1 end
end
-- One look at everybody of the scene: second halves of walk orders, arrivals, holds that the game replaced.
function R.keep(run, now)
    local sends = 0
    for _, key in ipairs(run.order) do
        local rec = run.people[key]
        if rec.st and not rec.back then
            local u = H.unit(rec)
            local r = u and P.read(u) or nil
            if not r or r.dead then R.drop(run, rec, "gone")
            elseif r.rallied or P.ARMS[r.task] or r.task == P.FIRE then R.drop(run, rec, "called away")
            elseif rec.st == "go" and rec.wait then
                if now >= rec.wait then H.second(rec) end
            else
                local d = math.sqrt((r.x - rec.sx) ^ 2 + (r.y - rec.sy) ^ 2)
                local again = false
                local walk = rec.walk or 17
                if rec.st == "go" then
                    -- (a walk-and-stay order that still stands holds them when they are there: at their spot, or near
                    -- it and standing still. No further order then.)
                    local staying = walk ~= 17 and r.task == walk
                    local still = staying and rec.lx ~= nil and now - rec.at >= K.STILL_S and (r.x - rec.lx) ^ 2 + (r.y - rec.ly) ^ 2 < K.STILL_CM ^ 2
                    rec.lx, rec.ly = r.x, r.y
                    if staying and (d <= K.ARRIVE_CM or (still and d <= K.NEAR_CM)) then
                        rec.st, rec.heldAt, rec.animDue = "held", now, true
                        if not rec.came then rec.came = true; run.came = run.came + 1 end
                    elseif d <= K.ARRIVE_CM or (r.task ~= walk and d <= K.NEAR_CM) then
                        if H.keepHere(rec, u, r, run.pray) then if not rec.came then rec.came = true; run.came = run.came + 1 end
                        else R.drop(run, rec, "an order failed") end
                    elseif r.task ~= walk then again = now - rec.at >= K.RESEND_S
                    elseif P.steps(u) == 0 and now - rec.at >= K.NOPATH_S then again = true end
                elseif r.task == rec.gave then
                    if H.labelOf(u) ~= rec.label then H.label(u, rec.label) end
                    if run.talk and PROVEN.anim and rec.animDue and now - rec.at >= 1 then
                        local clip = CLIPS[(rec.n % #CLIPS) + 1]
                        if A.set(u, clip) then rec.anim, rec.animDue = clip, nil end
                    end
                elseif H.HOLDS[rec.gave] then
                    -- a hold of the study does not end by itself: the game freed them for danger, or somebody gave
                    -- them a task. They are not ordered back: let go, the label off.
                    R.drop(run, rec, "the game called them away")
                elseif d > K.DRIFT_CM then again = true
                elseif not H.keepHere(rec, u, r, run.pray) then R.drop(run, rec, "an order failed") end
                if again then
                    if (rec.sends or 0) >= K.SENDS then R.drop(run, rec, "would not come")
                    elseif sends < K.PER_TICK and now - (rec.at or 0) >= K.RESEND_S then
                        sends = sends + 1
                        if not H.send(rec, u, r) then R.drop(run, rec, "an order failed") end
                    end
                end
            end
        end
    end
end
function R.counts(run)
    local c = { waiting = 0, going = 0, held = 0 }
    for _, key in ipairs(run.order) do
        local rec = run.people[key]
        if not rec.back then
            if rec.st == "held" then c.held = c.held + 1 elseif rec.st == "go" then c.going = c.going + 1 else c.waiting = c.waiting + 1 end
        end
    end
    return c
end

-- The steps. Each returns "next" (done), "stay" (not yet), or nil and why (the scene ends). t: the game's seconds.
R.steps = {}
function R.steps.place(run, w, def)
    local p, why, B = L.look(w, def.vigil)
    run.mine = B and B.mine or {}
    if not p then return nil, why end
    run.place = p
    return "next"
end
function R.steps.people(run, w, def)
    local list, info = P.pick(w, run.place, R.cap(def))
    run.asked = info
    if #list < K.FEW then return nil, "nobody is free to come" end
    local spots = R.spots(def, run.place, #list)
    local far = 0
    for i, c in ipairs(list) do
        local s = spots[i]
        far = math.max(far, c.d)
        if not H.nowhere(s.x, s.y, s.z) then
            run.people[c.key] = { key = c.key, name = c.name, fam = c.fam, world = run.world, label = run.label, n = i, tier = c.tier,
                sx = s.x, sy = s.y, sz = s.z, fx = run.place.fx, fy = run.place.fy, fz = run.place.fz }
            run.order[#run.order + 1] = c.key
            P.mark(c.key, true)
        end
    end
    -- the time to come: what the farthest of them needs at a walk, and the order's own delay
    run.walkS = math.floor(math.max(K.WALK_S, math.min(K.WALK_MAX_S, K.LEAD_S + far / K.PACE_CMS)) + 0.5)
    run.far = math.floor(far / 100)
    local st = store()
    st.lastDay = w.clock and math.floor(w.clock) or st.lastDay
    saveStore()
    R.tell("scenes.begun", { id = run.id, scene = run.scene, by = run.by, people = #run.order })
    return "next"
end
function R.setDown(run, what, dx, dy, yaw)
    if not PROVEN.prop then return end
    local world = W.world()
    local piece, why = nil, "the world cannot be reached"
    if world then piece, why = X.piece(world, MESH[what], run.place.x + (dx or 0), run.place.y + (dy or 0), run.place.z, yaw) end
    if piece then run.props[#run.props + 1] = piece; X.record() else run.left[what .. ": " .. tostring(why)] = 1 end
end
function R.steps.table(run)
    R.setDown(run, "table", 0, 0, 0)
    R.setDown(run, "bread", 130, 60, 30)
    return "next"
end
function R.steps.fire(run)
    R.setDown(run, "campfire", 0, 0, 0)
    if PROVEN.fire then
        local world = W.world()
        local f, why = nil, "the world cannot be reached"
        if world then f, why = X.fireOn(world, run.place.x, run.place.y, run.place.z + 20) end
        if f then run.fire = f; X.record() else run.left["fire: " .. tostring(why)] = 1 end
    end
    return "next"
end
function R.steps.walk(run, w, def, t)
    run.stepAt = run.stepAt or t
    local sends = 0
    for _, key in ipairs(run.order) do
        local rec = run.people[key]
        if not rec.st and not rec.back and sends < K.PER_TICK then
            local u = H.unit(rec)
            local r = u and P.read(u) or nil
            if not r or r.dead or r.rallied or r.carrying or P.elsewhere(key, u) or not (r.task == 0 or r.task == 30 or P.WORK_OK[r.task]) then R.drop(run, rec, "no longer free")
            else
                sends = sends + 1
                if not H.send(rec, u, r) then R.drop(run, rec, "an order failed") end
            end
        end
    end
    local c = R.counts(run)
    -- (the order's own delay is real time: at a faster game speed it costs more of the game's seconds)
    run.stepReal = run.stepReal or os.clock()
    local gone, real = t - run.stepAt, os.clock() - run.stepReal
    local rate = (real > 0 and gone / real > 1) and gone / real or 1
    if c.waiting + c.going > 0 and gone > (run.walkS or K.WALK_S) + K.LEAD_S * (rate - 1) then
        for _, key in ipairs(run.order) do
            local rec = run.people[key]
            if not rec.back and rec.st ~= "held" then R.drop(run, rec, "too far to come in time") end
        end
        c = R.counts(run)
    end
    if c.waiting + c.going > 0 then return "stay" end
    if c.held < 1 then return nil, "nobody came" end
    return "next"
end
function R.steps.talk(run) run.talk = true; return "next" end      -- (R.keep sets the clips, a second after each hold)
function R.steps.pray(run)
    if not PROVEN.pray then return "next" end
    run.pray = true
    for _, key in ipairs(run.order) do
        local rec = run.people[key]
        if rec.st == "held" and not rec.back then
            local u = H.unit(rec)
            local r = u and P.read(u) or nil
            if r and not r.dead and r.task == rec.gave then H.hold(rec, u, r, true) end
        end
    end
    return "next"
end
function R.steps.bell(run)
    if not PROVEN.bell then return "next" end
    local world = W.world()
    local ok, how = false, "the world cannot be reached"
    if world then ok, how = X.bell(world, run.place.fx or run.place.x, run.place.fy or run.place.y, run.place.fz or run.place.z) end
    if ok then run.bell = how else run.left["bell: " .. tostring(how)] = 1 end
    return "next"
end
function R.steps.wait(run, w, def, t)
    run.stepAt = run.stepAt or t
    if R.counts(run).held < 1 then return nil, "everybody was called away" end
    if t - run.stepAt >= def.together then return "next" end
    return "stay"
end

-- One look. A little each time: the people are kept, then one or two steps of the scene.
function R.tick()
    H.later()
    if S.sweepDue and os.clock() >= S.sweepDue then R.sweep() end
    -- (the test step's one walk order, when the mod's queue did not bring its second half)
    local tp = S.test and S.test.person or nil
    if tp and tp.wait and os.clock() >= tp.wait + 1 then H.second(tp) end
    -- (the test step's ONE villager in a hold of the study: a kept prayer is kept, a stand or a stay only looked at)
    if tp and tp.hold and not tp.back then
        if tp.hold == "pray" then H.prayKeep(tp) else H.watch(tp) end
        if tp.back then S.test.released, S.test.person = tp, nil end
    end
    local run = S.run
    if not run then return end
    local now = os.clock()
    if run.world ~= W.key() then return R.loaded("another game") end
    local w = W.again(run)
    if not w then return R.loaded("the region is gone") end
    if now - run.r0 > K.REAL_CAP_S then return R.finish("it took too long") end
    local t = now
    if w.clock then
        t = w.clock * K.DAY_S
        if run.t ~= nil then
            if t == run.t then run.paused = true; return end                       -- the game stands still: nothing is ordered
            if t < run.t or t - run.t > K.JUMP_S then return R.loaded("the calendar jumped") end
            if not run.paused and now > run.tAt and (t - run.t) / (now - run.tAt) > K.FAST then return R.finish("the game runs too fast for a scene") end
        end
        run.t, run.tAt, run.paused = t, now, nil
    end
    local def = SCENES[run.scene]
    local quiet = W.quiet(w, run)
    if quiet then return R.finish(quiet) end
    R.keep(run, now)
    for _ = 1, 2 do
        local name = def.steps[run.i]
        if not name then return R.finish("done") end
        run.step = name
        local res, why = R.steps[name](run, w, def, t)
        if res == nil then return R.finish(why or "it could not go on") end
        if res ~= "next" then return end
        run.i, run.stepAt, run.stepReal = run.i + 1, nil, nil
    end
end
function R.safeTick()
    if S.busy then return end
    S.busy = true
    local ok, e = pcall(R.tick)
    S.busy = false
    if not ok then problem("tick", e); pcall(R.finish, "an error") end
end
-- is the test step's villager in a kept prayer (the count is put back about once a second)
function R.praying()
    local tp = S.test and S.test.person or nil
    return tp ~= nil and tp.hold == "pray" and not tp.back
end
-- the regular look every 3 seconds; while a scene is played, or a test step keeps a prayer, two more in between
function R.beat()
    R.safeTick()
    R.between()
end
function R.between()
    if (S.run or R.praying()) and Bridge.after then
        local id = S.run and S.run.id or nil
        for _, ms in ipairs({ 1000, 2000 }) do
            Bridge.after(ms, function()
                if not S.on then return end
                if (id ~= nil and S.run and S.run.id == id) or (id == nil and not S.run and R.praying()) then R.safeTick() end
            end)
        end
    end
end

-- ---------------------------------------------------------------- the watched steps: scenes_step { step = "...", go = true }
ST.LIST = {
    { "look_world", "reads only: you, your region, the clock, what would hold a scene back, and which assets are in memory" },
    { "look_place", "reads only: the free place a scene would choose (scene = \"vigil\": before the church). Numbers only; remembered for the steps below" },
    { "look_people", "reads only: who would be asked to come to that place, by name, and why the others would not" },
    { "prop_once", "sets ONE table down at the place (mesh = \"table\", \"bread\" or \"campfire\"); marked, no collision" },
    { "prop_undo", "removes that prop again, when it is certainly ours" },
    { "fire_once", "starts the game's fire at the place, made small (scale = 0.3). NEW kind of call: save first" },
    { "fire_undo", "puts that fire out and removes it" },
    { "bell_once", "rings the church bell once at the place (volume = 1). NEW kind of call" },
    { "walk_once", "sends ONE villager (name = \"...\") to the place: a Delaying, and half a second later a Go To Location. Nothing follows by itself" },
    { "look_person", "reads only: that villager's first task, label, path, metres from the place, animation" },
    { "hold_once", "holds that villager where they stand: one Delaying, and the label" },
    { "pray_once", "gives that villager the game's own Pray task where they stand, looking at the place's middle" },
    { "anim_once", "sets an animation on that villager (anim = \"work_conversationA\"); hold them first. NEW kind of call" },
    { "anim_undo", "sets that villager's animation back to the idle one" },
    { "release_once", "hands that villager back: the label off, one Delaying where they stand" },
    { "lazy_once", "gives the villager just released an idle task, if they still stand in the Delaying" },
    { "sweep_look", "reads only: how many plain mesh actors there are, how many carry our mark, how many villagers carry our label" },
    { "sweep_once", "what is done after a load, now: labels of ours taken off, marked props that nobody uses removed" },
    -- the three holds of the study (PROVEN.stand, walkstay, prayhold): NEW kinds of order, each on ONE villager
    { "stand_once", "holds ONE villager where they stand with the task 58 (name = \"...\", or the one walk_once brought): ONE order and the label. NEW kind of order: save first" },
    { "stand_look", "reads only: that villager's task, metres moved, seconds held, and what the sweep after a load would free now (go = true: also GetAction(), a new call)" },
    { "stand_undo", "hands that villager back: the label off, one Delaying where they stand. With nobody in the test (after a load): name = \"...\" frees ONE villager found standing in task 58" },
    { "walkstay_once", "sends ONE villager (name = \"...\") to the place to stay there: a Delaying, then task 29 (type = 14: the other one; direct = true: the one order alone). NEW kind of order: save first" },
    { "walkstay_look", "reads only: that villager's task, path, metres from the place, whether they are there and staying (go = true: also GetAction())" },
    { "walkstay_undo", "hands that villager back: the label off, one Delaying where they stand. With nobody in the test (after a load): name = \"...\" frees ONE villager found standing in task 29 or 14" },
    { "prayhold_once", "sends ONE villager to pray at the place and keeps the prayer going (hold = 60 seconds): Pray, then repetitions = 0 about once a second while GetAction() reads 55. keep = false: the prayer is only watched, nothing is written. NEW kinds of call: save first" },
    { "prayhold_look", "reads only: that villager's task, the count of repetitions and its target, seconds praying, how often the count was put back (go = true: also GetAction() and the enemy the game has noted)" },
    { "prayhold_undo", "lets that prayer go (targetRepetitions = 0) and hands the villager back" },
}
ST.READ = { look_world = true, look_place = true, look_people = true, look_person = true, sweep_look = true, stand_look = true, walkstay_look = true, prayhold_look = true }
function ST.note(step, text) Bridge.log("scenes: " .. step .. ": " .. text) end
function ST.would(text) return { ok = true, would = text, note = "add go = true to do it" } end
function ST.test() S.test = S.test or {}; return S.test end
function ST.place(args)
    if tonumber(args.x) and tonumber(args.y) and tonumber(args.z) then return { x = tonumber(args.x), y = tonumber(args.y), z = tonumber(args.z) } end
    local p = S.test and S.test.place or nil
    if p and p.world == W.key() then return p end
    return nil
end
function ST.person()
    local rec = S.test and S.test.person or nil
    if not rec or rec.back then return nil, nil, "no villager is in the test: walk_once first" end
    local u = H.unit(rec)
    if not u then return rec, nil, "that villager is gone" end
    return rec, u
end
function ST.inMemory()
    local out = {}
    for k, p in pairs(MESH) do out[k] = find(p) ~= nil end
    for k, p in pairs(SOUND) do out[k] = find(p) ~= nil end
    local eng = FindFirstOf("RTSMultiEngineCPP")
    out.fire = false
    pcall(function() out.fire = isA(eng.PS_fireBig, classOf("/Script/Engine.ParticleSystem")) end)
    return out
end
ST.fn = {}
function ST.fn.look_world(args, w)
    return { ok = true, regions = w.regions, region = w.regionPath, people = w.people, clockDays = w.clock, attacked = w.attacked,
        holdsBack = W.quiet(w) or "nothing", world = W.world() ~= nil, inMemory = ST.inMemory(),
        classes = { unit = classOf("/Script/ManorLords.SMUnit") ~= nil, building = classOf("/Script/ManorLords.SMBuildingMaster") ~= nil,
            meshActor = classOf("/Script/Engine.StaticMeshActor") ~= nil, animation = classOf("/Script/VertexAnimationManager.VARuntimeComponent") ~= nil } }
end
function ST.fn.look_place(args, w)
    local p, why, B = L.look(w, args.scene == "vigil")
    if not p then return { ok = false, error = why, houses = B and #B.houses, churches = B and #B.churches, buildings = B and #B.all } end
    p.world = W.key()
    ST.test().place = p
    ST.test().mine = B and B.mine or nil               -- (the region's buildings by path: a kept prayer looks for a fire among them)
    return { ok = true, place = copy(p), note = "remembered: the write steps use this place" }
end
function ST.fn.look_people(args, w)
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    local def = SCENES[tostring(args.scene or "gathering")] or SCENES.gathering
    local list, info = P.pick(w, place, R.cap(def))
    local out = {}
    for _, c in ipairs(list) do out[#out + 1] = { name = c.name, metres = math.floor(c.d / 100), task = c.task, tier = c.tier } end
    return { ok = true, wouldCome = out, families = info.families, looked = info.seen, free = info.free, most = info.most, harvest = info.harvest, whyNot = info.whyNot }
end
function ST.fn.prop_once(args)
    local t = ST.test()
    local place = ST.place(args)
    local what = tostring(args.mesh or "table")
    if not MESH[what] then return { ok = false, error = "mesh is table, bread or campfire" } end
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    if t.prop then return { ok = false, error = "a test prop stands already: prop_undo first" } end
    if find(MESH[what]) == nil then return { ok = false, error = "not in memory, so nothing would be set down: " .. MESH[what] } end
    if args.go ~= true then return ST.would("set one " .. what .. " down at " .. place.x .. ", " .. place.y .. ", " .. place.z) end
    local world = W.world()
    if not world then return { ok = false, error = "the world cannot be reached" } end
    ST.note("prop_once", "SpawnActor StaticMeshActor with " .. what .. " at " .. place.x .. ", " .. place.y .. ", " .. place.z)
    local piece, why = X.piece(world, MESH[what], place.x, place.y, place.z, 0)
    if not piece then return { ok = false, error = why } end
    t.prop = piece
    X.record()
    return { ok = true, did = "set down", what = what, path = piece.path, x = piece.x, y = piece.y, standsAndIsOurs = X.actor(piece) ~= nil }
end
function ST.fn.prop_undo(args)
    local t = ST.test()
    if not t.prop then return { ok = false, error = "no test prop stands" } end
    local ours = X.actor(t.prop) ~= nil
    if args.go ~= true then return ST.would(ours and ("remove the prop " .. t.prop.path) or "forget the prop: it is gone, or no longer certainly ours") end
    ST.note("prop_undo", "K2_DestroyActor on " .. t.prop.path)
    local list = { t.prop }
    t.prop = nil
    local n = X.remove(list)
    X.record()
    return { ok = true, removed = n, wasOurs = ours }
end
function ST.fn.fire_once(args)
    local t = ST.test()
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    if t.fire then return { ok = false, error = "a test fire burns already: fire_undo first" } end
    local scale = tonumber(args.scale) or K.FIRE_SCALE
    if args.go ~= true then return ST.would("start the game's fire at " .. place.x .. ", " .. place.y .. ", scale " .. scale .. " (a new kind of call: save first)") end
    local world = W.world()
    if not world then return { ok = false, error = "the world cannot be reached" } end
    ST.note("fire_once", "SpawnEmitterAtLocation PS_fireBig at " .. place.x .. ", " .. place.y .. ", scale " .. scale .. ", not auto-destroyed")
    local f, why = X.fireOn(world, place.x, place.y, place.z + 20, scale)
    if not f then return { ok = false, error = why } end
    t.fire = f
    X.record()
    return { ok = true, did = "started", path = f.path, system = f.sys, scale = f.scale }
end
function ST.fn.fire_undo(args)
    local t = ST.test()
    if not t.fire then return { ok = false, error = "no test fire burns" } end
    if args.go ~= true then return ST.would("put out and remove the fire " .. tostring(t.fire.path)) end
    ST.note("fire_undo", "Deactivate and K2_DestroyComponent on " .. tostring(t.fire.path))
    local f = t.fire
    t.fire = nil
    local ok, why = X.fireOff(f)
    X.record()
    return { ok = ok, did = ok and "put out" or nil, error = not ok and why or nil, stillThere = find(f.path) ~= nil }
end
function ST.fn.bell_once(args)
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    if find(SOUND.bell) == nil then return { ok = false, error = "the bell's sound is not in memory, so nothing would ring" } end
    local vol = tonumber(args.volume) or K.BELL_VOLUME
    if args.go ~= true then return ST.would("ring the bell once at " .. place.x .. ", " .. place.y .. ", volume " .. vol) end
    local world = W.world()
    if not world then return { ok = false, error = "the world cannot be reached" } end
    ST.note("bell_once", "SpawnSoundAtLocation bellA_long at " .. place.x .. ", " .. place.y .. ", volume " .. vol)
    local ok, how = X.bell(world, place.x, place.y, place.z, vol)
    return { ok = ok, did = ok and how or nil, error = not ok and how or nil, fallOff = find(SOUND.quiet) ~= nil }
end
-- The villager of that name in the region, who would be taken: the unit and their plain values (P.one), or nil, nil
-- and why not. place: where they would go; nil: where they stand, so that nobody is too far.
function ST.named(args, w, place)
    local want = tostring(args.name or ""):lower()
    if want == "" then return nil, nil, "name = \"...\": the villager's name as look_people gives it" end
    local UNIT = classOf("/Script/ManorLords.SMUnit")
    local found, c, why = nil, nil, "nobody of that name lives in the region"
    pcall(function()
        local fams = w.region.workerFamilies
        for i = 1, #fams do
            local ms = fams[i].familyMembers
            for j = 1, #ms do
                local u = ms[j]
                -- (2026-12-13, seen in play: the first "Cuntz" of the region was a child, the one look_people had
                -- named was a grown man of the same name. Of several of one name, the first who would be taken.)
                if not c and isA(u, UNIT) and P.name(u):lower() == want then
                    local at = place
                    if not at then local r0 = P.read(u); at = { x = r0 and r0.x or 0, y = r0 and r0.y or 0 } end
                    local c1, why1 = P.one(u, at, nil, 0, false)
                    if c1 or not found then found, c, why = u, c1, why1 end
                end
            end
        end
    end)
    if not found then return nil, nil, why end
    if not c then return nil, nil, "that villager would not be taken: " .. tostring(why) end
    if c.tier == nil or (c.task ~= 0 and c.task ~= 30 and args.busy ~= true) then
        return nil, nil, "that villager is at work (task " .. c.task .. "): choose an idle one, or add busy = true"
    end
    return found, c
end
-- The villager a hold step works on: the one in the test (walk_once brought them to the place), or the one named,
-- where they stand. Returns the record, the unit and whether the record is new (not in the test yet); or nil and why.
function ST.subject(args, w)
    local t = ST.test()
    local want = tostring(args.name or ""):lower()
    if t.person and not t.person.back then
        local rec, u, why = ST.person()
        if not u then return nil, nil, nil, why end
        if want ~= "" and want ~= tostring(rec.name):lower() then
            return nil, nil, nil, "a villager is in the test already (" .. tostring(rec.name) .. "): release_once first"
        end
        return rec, u, false
    end
    local u, c, why = ST.named(args, w, nil)
    if not c then return nil, nil, nil, why end
    return { key = c.key, name = c.name, fam = c.fam, world = W.key(), label = R.label("gathering"), n = 0, test = true,
        sx = c.x, sy = c.y, sz = c.z, fx = c.x, fy = c.y, fz = c.z }, u, true
end
-- (the label is written to the record BEFORE it is put on anybody: the sweep after a load knows ours by it)
function ST.labelKnown(rec)
    store().labels[rec.label] = true
    saveStore()
end
-- a new record becomes the test's villager (after its first order was given)
function ST.adopt(rec)
    local t = ST.test()
    t.person, t.released = rec, nil
    P.mark(rec.key, true)
end
-- what the look steps say of the test's villager (or of the one just released): plain values, reads only
function ST.seen(rec, u)
    local r = P.read(u) or {}
    local now = os.clock()
    local out = { name = rec.name, inTheTest = not rec.back, handedBack = rec.back, task = r.task, weGave = rec.gave, stillOurs = r.task ~= nil and r.task == rec.gave,
        label = H.labelOf(u), pathPoints = P.steps(u), dead = r.dead, rallied = r.rallied,
        metres = math.floor(math.sqrt((num(r.x) - rec.sx) ^ 2 + (num(r.y) - rec.sy) ^ 2) / 10 + 0.5) / 10,
        secondsSinceOrder = rec.at and math.floor(now - rec.at) or nil }
    if rec.seenX ~= nil then out.movedSinceLastLook = math.floor(math.sqrt((num(r.x) - rec.seenX) ^ 2 + (num(r.y) - rec.seenY) ^ 2) / 10 + 0.5) / 10 end
    rec.seenX, rec.seenY = num(r.x), num(r.y)
    if rec.lostAt then out.gameReplacedItAfterS, out.replacedBy = math.floor(rec.lostAt - rec.at), rec.lostTo end
    return out, r
end
-- GetAction is a new call: a look makes it only when asked with go = true
function ST.actionOf(args, u)
    if args.go ~= true then return "not read: add go = true (GetAction() is a new call, made once on this one villager)" end
    ST.note(tostring(args.step), "GetAction() on the test's villager")
    local a = H.action(u)
    if a == nil then return "could not be read" end
    return a
end
-- the test's villager, or the one just released (for a look after the undo)
function ST.shown()
    local rec, u, why = ST.person()
    if not rec then rec = S.test and S.test.released or nil; u = rec and H.unit({ key = rec.key, name = rec.name, fam = rec.fam, world = rec.world }) or nil end
    if not u then return nil, nil, why or "that villager is gone" end
    return rec, u
end
-- Who stands in one of OUR hold types, and what the sweep after a load or a new start would do about each (reads
-- only): freed, or left and why.
function ST.standers(w)
    local out = { inAHold = 0, wouldFree = 0, freed = {}, left = {} }
    local UNIT = classOf("/Script/ManorLords.SMUnit")
    for _, reg in ipairs(UNIT and (FindAllOf("BP_Region_C") or {}) or {}) do
        pcall(function()
            local own = reg.ownerPawn
            if not (valid(own) and own:GetFullName() == w.meName) then return end
            local fams = reg.workerFamilies
            for i = 1, #fams do
                local ms = fams[i].familyMembers
                for j = 1, #ms do
                    local u = ms[j]
                    local p = isA(u, UNIT) and P.read(u) or nil
                    if p and not p.dead and H.HOLDS[p.task] then
                        out.inAHold = out.inAHold + 1
                        local k = pathOf(u)
                        local labelled = H.ours(H.labelOf(u))
                        local why = nil
                        if not k then why = "could not be read"
                        elseif S.test and S.test.person and S.test.person.key == k and not S.test.person.back then why = "the villager of the test in hand"
                        elseif p.role == 5 then why = "a soldier"
                        elseif p.rallied then why = "called to arms"
                        elseif P.elsewhere(k, u) then why = "led by another part of the mod"
                        elseif not labelled and p.task ~= K.STAND then why = "no label of ours, and the game gives task " .. p.task .. " itself"
                        elseif not labelled and not PROVEN.stand then why = "no label of ours: freed only once the stand switch is true (by hand: stand_undo with their name)" end
                        local line = P.name(u) .. " (task " .. p.task .. (labelled and ", our label" or ", no label") .. ")"
                        if why then
                            if #out.left < 12 then out.left[#out.left + 1] = line .. ": " .. why end
                        else
                            out.wouldFree = out.wouldFree + 1
                            if #out.freed < 12 then out.freed[#out.freed + 1] = line end
                        end
                    end
                end
            end
        end)
    end
    out.says = "at a load and at a new start: whoever carries our label in task " .. K.STAND .. " or " .. table.concat(K.STAY_OK, " or ")
        .. " loses the label and gets an idle task at the next look" .. (PROVEN.stand and "; so does a civilian in task " .. K.STAND .. " without a label (the stand switch is true)"
            or "; a civilian in task " .. K.STAND .. " WITHOUT a label is left (the stand switch is false: that read is not made)")
        .. ". Never a soldier, anybody called up, or anybody another part of the mod leads."
    return out
end
function ST.fn.walk_once(args, w)
    local t = ST.test()
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    if t.person and not t.person.back then return { ok = false, error = "a villager is in the test already (" .. tostring(t.person.name) .. "): release_once first" } end
    local found, c, why = ST.named(args, w, place)
    if not c then return { ok = false, error = why } end
    if args.go ~= true then return ST.would("send " .. c.name .. " " .. math.floor(c.d / 100) .. " m to " .. place.x .. ", " .. place.y) end
    local rec = { key = c.key, name = c.name, fam = c.fam, world = W.key(), label = R.label("gathering"), n = 0, test = true,
        sx = place.x, sy = place.y, sz = place.z, fx = place.cx or place.x, fy = place.cy or place.y, fz = place.cz or place.z }
    store().labels[rec.label] = true
    saveStore()
    ST.note("walk_once", "setTask Delaying, then Go To Location half a second later, for " .. c.name .. " to " .. place.x .. ", " .. place.y)
    local ok, e = H.send(rec, found, c)
    if not ok then return { ok = false, error = e } end
    t.person, t.released = rec, nil
    P.mark(rec.key, true)
    return { ok = true, did = "sent", name = c.name, metres = math.floor(c.d / 100), taskBefore = c.task, taskNow = (P.read(found) or {}).task, label = H.labelOf(found),
        note = "look_person shows how it goes; nothing more is ordered until you ask" }
end
function ST.fn.look_person()
    local rec, u, why = ST.person()
    if not rec then rec = S.test and S.test.released or nil; u = rec and H.unit({ key = rec.key, name = rec.name, fam = rec.fam, world = rec.world }) or nil end
    if not u then return { ok = false, error = why or "that villager is gone" } end
    local r = P.read(u) or {}
    return { ok = true, name = rec.name, inTheTest = not rec.back, task = r.task, label = H.labelOf(u), pathPoints = P.steps(u), dead = r.dead, rallied = r.rallied,
        metres = math.floor(math.sqrt((num(r.x) - rec.sx) ^ 2 + (num(r.y) - rec.sy) ^ 2) / 100), animation = A.now(u), weGave = rec.gave, state = rec.st }
end
function ST.fn.hold_once(args)
    local rec, u, why = ST.person()
    if not u then return { ok = false, error = why } end
    local r = P.read(u)
    if not r or r.dead or r.rallied then return { ok = false, error = "that villager cannot be held now" } end
    if args.go ~= true then return ST.would("hold " .. rec.name .. " where they stand: one Delaying, and the label '" .. rec.label .. "'") end
    ST.note("hold_once", "setTask Delaying for " .. rec.name .. " at their own place, then the label")
    local ok, e = H.hold(rec, u, r, false)
    return { ok = ok, did = ok and "held" or nil, error = e, taskBefore = r.task, taskNow = (P.read(u) or {}).task, label = H.labelOf(u) }
end
function ST.fn.pray_once(args)
    local rec, u, why = ST.person()
    if not u then return { ok = false, error = why } end
    local r = P.read(u)
    if not r or r.dead or r.rallied then return { ok = false, error = "that villager cannot be held now" } end
    if args.go ~= true then return ST.would("give " .. rec.name .. " the game's Pray task where they stand, looking at " .. rec.fx .. ", " .. rec.fy) end
    ST.note("pray_once", "setTask Pray for " .. rec.name .. " at their own place, looking at " .. rec.fx .. ", " .. rec.fy)
    local ok, e = H.hold(rec, u, r, true)
    return { ok = ok, did = ok and "praying" or nil, error = e, taskBefore = r.task, taskNow = (P.read(u) or {}).task, label = H.labelOf(u) }
end
function ST.fn.anim_once(args)
    local rec, u, why = ST.person()
    if not u then return { ok = false, error = why } end
    local clip = tostring(args.anim or CLIPS[1])
    if not clip:match("^[%w_]+$") then return { ok = false, error = "anim is a clip's name, such as work_conversationA" } end
    if rec.st ~= "held" then return { ok = false, error = "hold that villager first (hold_once): a walking person's animation is the game's" } end
    if not A.component(u) then return { ok = false, error = "that villager has no animation component now" } end
    if args.go ~= true then return ST.would("set the animation " .. clip .. " on " .. rec.name .. " (now: " .. tostring(A.now(u)) .. ")") end
    ST.note("anim_once", "SetAnimationByName " .. clip .. " (looping), then SetPlayRate, on " .. rec.name)
    local ok, was = A.set(u, clip)
    if ok then rec.anim = clip end
    return { ok = ok, did = ok and "set" or nil, error = not ok and was or nil, before = ok and was or nil, now = A.now(u) }
end
function ST.fn.anim_undo(args)
    local rec, u, why = ST.person()
    if not u then return { ok = false, error = why } end
    if args.go ~= true then return ST.would("set " .. rec.name .. "'s animation back to " .. IDLE_CLIP .. " (now: " .. tostring(A.now(u)) .. ")") end
    ST.note("anim_undo", "SetAnimationByName " .. IDLE_CLIP .. " on " .. rec.name)
    local ok, was = A.set(u, IDLE_CLIP)
    if ok then rec.anim = nil end
    return { ok = ok, did = ok and "set back" or nil, error = not ok and was or nil, before = ok and was or nil, now = A.now(u) }
end
function ST.fn.release_once(args)
    local rec, u = ST.person()
    if not rec then return { ok = false, error = "no villager is in the test" } end
    if args.go ~= true then return ST.would("hand " .. tostring(rec.name) .. " back: the label off, one Delaying where they stand") end
    ST.note("release_once", "label None and setTask Delaying for " .. tostring(rec.name))
    local before = u and (P.read(u) or {}).task or nil
    H.back(rec, "released by hand", "plain")
    local t = ST.test()
    t.released, t.person = rec, nil
    return { ok = true, did = "handed back", taskBefore = before, taskNow = u and (P.read(u) or {}).task or nil, label = u and H.labelOf(u) or nil,
        note = "the game should give them work within seconds; if they still stand: lazy_once" }
end
function ST.fn.lazy_once(args)
    local rec = S.test and S.test.released or nil
    if not rec then return { ok = false, error = "nobody was released in this test" } end
    local u = H.unit({ key = rec.key, name = rec.name, fam = rec.fam, world = rec.world })
    if not u then return { ok = false, error = "that villager is gone" } end
    local r = P.read(u)
    if not r or r.dead then return { ok = false, error = "that villager cannot be read" } end
    if r.task ~= 19 and r.task ~= 52 then return { ok = true, did = "nothing", task = r.task, note = "the game has given them something to do already" } end
    if args.go ~= true then return ST.would("give " .. rec.name .. " an idle task (Lazy) where they stand") end
    ST.note("lazy_once", "setTask Lazy for " .. rec.name)
    local ok, e = H.order(u, 30, r.x, r.y, r.z)
    return { ok = ok, did = ok and "idle task given" or nil, error = e, taskBefore = r.task, taskNow = (P.read(u) or {}).task }
end
-- ---------------- the three holds of the study, each on ONE villager (PROVEN.stand, walkstay, prayhold)
-- hands the test's villager back, as release_once does (the undo of each hold)
function ST.undo(args, step, what)
    local rec, u = ST.person()
    if not rec then return { ok = false, error = "no villager is in the test" } end
    local how = rec.hold == "pray" and "a prayer in play is let go (targetRepetitions = 0: the clip in play is the last); on the way there, one Delaying"
        or "the label off, one Delaying where they stand"
    if args.go ~= true then return ST.would("hand " .. tostring(rec.name) .. " back from " .. what .. ": " .. how) end
    ST.note(step, "hand-back of " .. tostring(rec.name) .. ": " .. how)
    local before = u and (P.read(u) or {}).task or nil
    H.back(rec, "released by hand", "plain")
    local t = ST.test()
    t.released, t.person = rec, nil
    return { ok = true, did = "handed back", taskBefore = before, taskNow = u and (P.read(u) or {}).task or nil, label = u and H.labelOf(u) or nil,
        prayerLetGo = rec.letGo == true or nil, heldSeconds = rec.heldAt and math.floor((rec.lostAt or os.clock()) - rec.heldAt) or nil,
        note = "the game should give them work within seconds (" .. step:gsub("_undo$", "_look") .. " shows it); if they still stand in the Delaying: lazy_once" }
end
function ST.fn.stand_once(args, w)
    local rec, u, fresh, why = ST.subject(args, w)
    if not rec then return { ok = false, error = why } end
    local r = P.read(u)
    if not r or r.dead or r.rallied or r.role == 5 then return { ok = false, error = "that villager cannot be held now" } end
    if args.go ~= true then
        return ST.would("give " .. rec.name .. " the task 'stand here' (GrabLootOrDismantle, " .. K.STAND .. ") where they stand, and the label '" .. rec.label
            .. "'. ONE order; nothing is given again. A new kind of order: save first. stand_undo hands them back")
    end
    ST.note("stand_once", "setTask GrabLootOrDismantle (" .. K.STAND .. ") for " .. rec.name .. " at their own place, then the label")
    ST.labelKnown(rec)
    local ok, e = H.stand(rec, u, r)
    if not ok then return { ok = false, error = e } end
    if fresh then ST.adopt(rec) end
    return { ok = true, did = "standing", name = rec.name, taskBefore = r.task, taskNow = (P.read(u) or {}).task, label = H.labelOf(u),
        note = "stand_look shows whether they stay; nothing more is ordered until you ask; stand_undo hands them back" }
end
function ST.fn.stand_look(args, w)
    local out = { ok = true, sweep = ST.standers(w) }
    local rec, u = ST.shown()
    if not u or rec.hx == nil then out.person = "no villager was given the stand in this test: stand_once { name = \"...\" }"; return out end
    local seen, r = ST.seen(rec, u)
    seen.movedMetres = math.floor(math.sqrt((num(r.x) - rec.hx) ^ 2 + (num(r.y) - rec.hy) ^ 2) / 10 + 0.5) / 10
    seen.secondsHeld = math.floor((rec.lostAt or rec.backAt or os.clock()) - rec.heldAt)
    seen.action = ST.actionOf(args, u)
    seen.verdict = rec.back and ("handed back (" .. tostring(rec.back) .. ")")
        or (seen.stillOurs and ("standing: the task is still " .. K.STAND .. " after " .. seen.secondsHeld .. " s, moved " .. seen.movedMetres .. " m")
            or ("the game replaced the task" .. (rec.lostAt and (" after " .. seen.secondsHeld .. " s") or "") .. " (now " .. tostring(r.task) .. ")"))
    out.person = seen
    return out
end
-- Nobody is in the test (a save was loaded, the Lua side started anew) and a villager still stands in a hold type:
-- ONE villager, by name, found in one of `kinds`, gets a Delaying where they stand; a label of ours comes off.
-- Never a soldier, anybody called up, or anybody another part of the mod leads.
function ST.freeNamed(args, w, step, kinds, warn)
    local want = tostring(args.name or ""):lower()
    local UNIT = classOf("/Script/ManorLords.SMUnit")
    local found, r, why = nil, nil, "nobody of that name stands in such a task"
    pcall(function()
        local fams = w.region.workerFamilies
        for i = 1, #fams do
            local ms = fams[i].familyMembers
            for j = 1, #ms do
                local u = ms[j]
                if not found and isA(u, UNIT) and P.name(u):lower() == want then
                    local p = P.read(u)
                    if p and not p.dead and kinds[p.task] then
                        local k = pathOf(u)
                        if p.role == 5 or p.arole == 5 then why = "a soldier: that task is the game's own for them"
                        elseif p.rallied then why = "called to arms"
                        elseif not k or P.elsewhere(k, u) then why = "led by another part of the mod"
                        else found, r = u, p end
                    end
                end
            end
        end
    end)
    if not found then return { ok = false, error = why } end
    local name = P.name(found)
    if args.go ~= true then
        return ST.would("free " .. name .. ", who stands in task " .. r.task .. " and is in nobody's record: one Delaying where they stand, a label of ours off" .. (warn or ""))
    end
    ST.note(step, "setTask Delaying for " .. name .. ", found standing in task " .. r.task .. " with no record of ours")
    local ours = H.ours(H.labelOf(found))
    local ok, e = H.order(found, 19, r.x, r.y, r.z)
    if ok and ours then H.label(found, nil) end
    return { ok = ok, error = e, did = ok and "freed" or nil, name = name, taskBefore = r.task, taskNow = (P.read(found) or {}).task, label = H.labelOf(found),
        note = "the Delaying runs out by itself within seconds, and the game gives them work" }
end
function ST.fn.stand_undo(args, w)
    if ST.person() or tostring(args.name or "") == "" then return ST.undo(args, "stand_undo", "the stand") end
    return ST.freeNamed(args, w, "stand_undo", { [K.STAND] = true })
end
function ST.fn.walkstay_once(args, w)
    local t = ST.test()
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    if t.person and not t.person.back then return { ok = false, error = "a villager is in the test already (" .. tostring(t.person.name) .. "): release_once first" } end
    local kind = K.STAY
    if args.type ~= nil then kind = tonumber(args.type) end
    if not (kind and H.STAY[kind]) then
        return { ok = false, error = "type is " .. table.concat(K.STAY_OK, " or ") .. " (29 = Assemble, the default; 14 = Going Home To Warm Up): the tasks the study found to be walked to and never ended on arrival. No other number is given: never 55 (Rally), never a market or trade task" }
    end
    local found, c, why = ST.named(args, w, place)
    if not c then return { ok = false, error = why } end
    local direct = args.direct == true or (args.kick ~= true and not K.STAY_KICK)
    local how = direct and ("ONE order, task " .. kind .. " at the place") or ("a Delaying, and half a second later task " .. kind .. " at the place (as the scene's loop would)")
    if args.go ~= true then
        return ST.would("send " .. c.name .. " " .. math.floor(c.d / 100) .. " m to " .. place.x .. ", " .. place.y .. " to stay there: " .. how
            .. ". A new kind of order: save first. walkstay_undo hands them back")
    end
    local rec = { key = c.key, name = c.name, fam = c.fam, world = W.key(), label = R.label("gathering"), n = 0, test = true, stayType = kind, direct = direct,
        sx = place.x, sy = place.y, sz = place.z, fx = place.cx or place.x, fy = place.cy or place.y, fz = place.cz or place.z }
    ST.labelKnown(rec)
    ST.note("walkstay_once", "setTask " .. how .. ", for " .. c.name .. " to " .. place.x .. ", " .. place.y)
    local ok, e = H.send(rec, found, c)
    if not ok then return { ok = false, error = e } end
    ST.adopt(rec)
    return { ok = true, did = "sent to stay", name = c.name, type = kind, direct = direct, metres = math.floor(c.d / 100), taskBefore = c.task, taskNow = (P.read(found) or {}).task,
        label = H.labelOf(found), note = "walkstay_look shows the walk and whether they stay; nothing more is ordered until you ask; walkstay_undo hands them back" }
end
function ST.fn.walkstay_look(args)
    local rec, u, why = ST.shown()
    if not u or rec.stayType == nil then return { ok = false, error = why or "no villager was sent to stay in this test: walkstay_once { name = \"...\" }" } end
    local seen, r = ST.seen(rec, u)
    seen.ok, seen.type = true, rec.stayType
    seen.thereAfterS = rec.thereAt and math.floor(rec.thereAt - rec.at) or nil
    seen.action = ST.actionOf(args, u)
    local there = num(seen.metres) * 100 <= K.ARRIVE_CM
    seen.verdict = rec.back and ("handed back (" .. tostring(rec.back) .. ")")
        or (rec.wait and "the second half of the order is still to come")
        or (not seen.stillOurs and ("the game replaced the task" .. (rec.lostAt and (" " .. seen.gameReplacedItAfterS .. " s after the order") or "") .. " (now " .. tostring(r.task) .. "), " .. seen.metres .. " m from the place"))
        or (there and ("there and staying: the task is still " .. rec.stayType .. ", " .. seen.secondsSinceOrder .. " s after the order"))
        or (seen.pathPoints == 0 and ("no path " .. seen.secondsSinceOrder .. " s after the order, " .. seen.metres .. " m from the place"))
        or ("walking: " .. seen.metres .. " m to go")
    return seen
end
function ST.fn.walkstay_undo(args, w)
    if ST.person() or tostring(args.name or "") == "" then return ST.undo(args, "walkstay_undo", "the walk-and-stay") end
    return ST.freeNamed(args, w, "walkstay_undo", H.STAY,
        ". The game gives this task itself (a muster, going home to warm up): free only somebody you saw a step of ours send")
end
function ST.fn.prayhold_once(args, w)
    local place = ST.place(args)
    if not place then return { ok = false, error = "no place yet: look_place first (or give x, y, z)" } end
    local rec, u, fresh, why = ST.subject(args, w)
    if not rec then return { ok = false, error = why } end
    local r = P.read(u)
    if not r or r.dead or r.rallied or r.role == 5 then return { ok = false, error = "that villager cannot be held now" } end
    local secs = math.floor(math.max(10, math.min(K.PRAY_MAX_S, tonumber(args.hold) or K.PRAY_HOLD_S)))
    local d = math.floor(math.sqrt((r.x - place.x) ^ 2 + (r.y - place.y) ^ 2) / 100)
    local keep = args.keep ~= false
    if not keep then
        -- the prayer only watched: how long one lasts by itself, and what its count and target read
        if args.go ~= true then
            return ST.would("give " .. rec.name .. " the game's Pray task at the place " .. place.x .. ", " .. place.y .. " (" .. d .. " m away) and only WATCH it: GetAction() about once a second, no write."
                .. " prayhold_look then says how long the praying lasted by itself and what its count and target read. If it has not ended after " .. secs .. " seconds it is let go (targetRepetitions = 0). A new kind of read: save first")
        end
        ST.labelKnown(rec)
        ST.note("prayhold_once", "setTask Pray for " .. rec.name .. " at " .. place.x .. ", " .. place.y .. "; then GetAction() about once a second, no write (keep = false)")
    elseif args.go ~= true then
        return ST.would("give " .. rec.name .. " the game's Pray task at the place " .. place.x .. ", " .. place.y .. " (" .. d .. " m away). Once GetAction() reads "
            .. K.PRAY_ACTION .. " (praying), repetitions = 0 is written about once a second for at most " .. secs .. " seconds, so that the prayer goes on. It is let go (targetRepetitions = 0)"
            .. " when the region is attacked, an enemy is within " .. math.floor(K.ENEMY_CM / 100) .. " m, a building burns, they are called to arms, the time is up, on prayhold_undo and when the plugin stops."
            .. " New kinds of call: save first (keep = false: the prayer is only watched, nothing is written)")
    else
        ST.labelKnown(rec)
        ST.note("prayhold_once", "setTask Pray for " .. rec.name .. " at " .. place.x .. ", " .. place.y .. "; then GetAction() and repetitions = 0 about once a second, for at most " .. secs .. " s")
    end
    rec.noKeep = (not keep) or nil
    rec.fx, rec.fy, rec.fz = place.fx or place.cx or place.x, place.fy or place.cy or place.y, place.fz or place.cz or place.z
    rec.region, rec.mine = w.regionPath, S.test and S.test.mine or nil
    local ok, e = H.prayAt(rec, u, place.x, place.y, place.z, secs)
    if not ok then return { ok = false, error = e } end
    if fresh then ST.adopt(rec) end
    R.between()                                    -- (the looks in between begin now, not at the next regular look)
    return { ok = true, did = "sent to pray", name = rec.name, metres = d, seconds = secs, kept = keep, taskBefore = r.task, taskNow = (P.read(u) or {}).task, label = H.labelOf(u),
        note = keep and ("prayhold_look shows the action and the count; the prayer is kept for " .. secs .. " s at most; prayhold_undo lets it go")
            or "only watched: prayhold_look says when the praying began, how long it lasted by itself, and what its count and target read" }
end
function ST.fn.prayhold_look(args)
    local rec, u, why = ST.shown()
    if not u or rec.keeps == nil then return { ok = false, error = why or "no villager was sent to pray in this test: prayhold_once" } end
    local seen, r = ST.seen(rec, u)
    seen.ok = true
    pcall(function() seen.repetitions, seen.targetRepetitions = math.floor(num(u.repetitions)), math.floor(num(u.targetRepetitions)) end)
    seen.action = ST.actionOf(args, u)
    seen.prayingSeconds = rec.praying and math.floor((rec.backAt or os.clock()) - rec.praying) or 0
    seen.countPutBack, seen.ended, seen.prayerLetGo, seen.onlyWatched = rec.keeps, rec.ended, rec.letGo == true or nil, rec.noKeep
    seen.secondsLeft = (not rec.back) and math.max(0, math.floor(rec.prayUntil - os.clock())) or nil
    if args.go == true then seen.enemyNear = H.enemyNear(u, r) end
    seen.verdict = rec.back and ("over: " .. tostring(rec.back) .. (rec.letGo and "; the prayer was let go (targetRepetitions = 0)" or ""))
        or (rec.praying and ("praying for " .. seen.prayingSeconds .. " s; the count was put back " .. rec.keeps .. " times"
            .. ((seen.targetRepetitions or 2) <= 1 and "; the target count reads " .. tostring(seen.targetRepetitions) .. ": putting the count back cannot keep a prayer of one clip going this way" or "")))
        or (r.task == 52 and ("on the way to the place: " .. seen.metres .. " m to go"))
        or ("not praying, and the Pray task is gone (task " .. tostring(r.task) .. ")")
    return seen
end
function ST.fn.prayhold_undo(args) return ST.undo(args, "prayhold_undo", "the kept prayer") end
function ST.labelled(w)
    local n, UNIT = 0, classOf("/Script/ManorLords.SMUnit")
    pcall(function()
        local fams = w.region.workerFamilies
        for i = 1, #fams do
            local ms = fams[i].familyMembers
            for j = 1, #ms do if isA(ms[j], UNIT) and H.ours(H.labelOf(ms[j])) then n = n + 1 end end
        end
    end)
    return n
end
function ST.fn.sweep_look(args, w)
    local st = store()
    local labels = {}
    for text in pairs(st.labels) do labels[#labels + 1] = text end
    table.sort(labels)
    return { ok = true, meshActors = X.scan(false), labelled = ST.labelled(w), labels = labels, recorded = st.out and #(st.out.props or {}) or 0, propsEver = st.propsEver == true }
end
function ST.fn.sweep_once(args, w)
    if args.go ~= true then return ST.would("take our label off " .. ST.labelled(w) .. " villager(s) and remove marked props that nobody uses") end
    ST.note("sweep_once", "labels of ours off; K2_DestroyActor on plain mesh actors with the mark " .. K.MARK)
    store().propsEver = true
    return { ok = true, did = R.sweep(true) }
end
function ST.step(args)
    args = type(args) == "table" and args or {}
    local name = tostring(args.step or "")
    local fn = ST.fn[name]
    if not fn then return { ok = name == "" or name == "list", error = (name ~= "" and name ~= "list") and ("no such step: " .. name) or nil, steps = ST.LIST } end
    if S.run and not ST.READ[name] then return { ok = false, error = "a scene is being played: stop it first (scenes_stop)" } end
    local w, why = W.now(args.region)
    if not w then return { ok = false, error = why } end
    local ok, r = pcall(fn, args, w)
    if not ok then problem("step " .. name, r); r = { ok = false, error = tostring(r) } end
    S.lastStep = { step = name, go = args.go == true, ok = r.ok ~= false, did = r.did, error = r.error }
    return r
end
-- the test steps' things, ended (the plugin stops)
function ST.clear(mode)
    local t = S.test
    if not t then return end
    if t.person then H.back(t.person, "the plugin stopped", mode or "plain") end
    local list = t.prop and { t.prop } or {}
    local f = t.fire
    t.person, t.prop, t.fire = nil, nil, nil
    pcall(function() X.remove(list); if f then X.fireOff(f) end end)
    pcall(X.record)
end

-- ---------------------------------------------------------------- status
local function cmdStatus()
    local out = { ok = true, proven = copy(PROVEN), ready = {}, scenes = {}, steps = {}, lastStep = S.lastStep, lastError = S.lastError, last = S.last, swept = S.swept }
    for name, def in pairs(SCENES) do
        local ok, why = R.ready(name)
        out.ready[name] = ok and true or why
        out.scenes[name] = "up to " .. R.cap(def) .. " people from within " .. math.floor(K.REACH_CM / 100) .. " m; " .. K.WALK_S .. " to " .. K.WALK_MAX_S
            .. " game seconds to come (as the farthest needs), " .. def.together .. " together; steps: " .. table.concat(def.steps, ", ")
    end
    for _, s in ipairs(ST.LIST) do out.steps[#out.steps + 1] = s[1] end
    local unproven = {}
    for k, v in pairs(PROVEN) do if not v then unproven[#unproven + 1] = k end end
    table.sort(unproven)
    out.why = #unproven == 0 and "every part was watched in play"
        or ("not watched in play yet: " .. table.concat(unproven, ", ") .. ". A scene needs place and walk (a feast also prop); the other parts are left out of a scene until proven.")
    out.order = "look_world, look_place, look_people; prop_once, prop_undo; walk_once, look_person, hold_once, release_once, lazy_once; pray_once; anim_once, anim_undo; bell_once; fire_once, fire_undo; sweep_look, sweep_once; then scenes_play"
        .. ". The hold, each on one villager: stand_once, stand_look, stand_undo; walkstay_once, walkstay_look, walkstay_undo; prayhold_once, prayhold_look, prayhold_undo; then scenes_play again and compare orders and holds"
    -- how a scene holds people now, and the count of orders to compare (last.orders, last.holds; running.orders)
    out.hold = H.holdWords()
    local run = S.run
    if run then
        local c = R.counts(run)
        local holds = 0
        for _, key in ipairs(run.order) do holds = holds + (tonumber(run.people[key].holds) or 0) end
        out.running = { id = run.id, scene = run.scene, by = run.by, step = run.step, people = #run.order, waiting = c.waiting, going = c.going, held = c.held,
            came = run.came, props = #run.props, fire = run.fire ~= nil, paused = run.paused == true, left = run.left, seconds = math.floor(os.clock() - run.r0),
            orders = (S.orders or 0) - (run.o0 or 0), holds = holds, walkSeconds = run.walkS, farthestMetres = run.far }
    else out.running = false end
    local w = W.now()
    if not w then out.would = "nothing: no game is running, or you hold no region"
    elseif not R.anyReady() then out.would = "nothing by itself: the service answers 'not proven in play yet'. The steps work when asked with go = true."
    else
        local quiet = W.quiet(w)
        out.would = quiet and ("no scene now: " .. quiet) or (w.people < K.MIN_PEOPLE and "no scene: too few people live here" or "a scene when one is asked for")
    end
    local taken = 0
    for _, who in pairs(type(Bridge.G.taken) == "table" and Bridge.G.taken or {}) do if who == "scenes" then taken = taken + 1 end end
    out.taken, out.lookedAtLater, out.orders = taken, count(S.later), S.orders or 0
    local t = S.test
    out.test = t and { person = t.person and t.person.name or nil, hold = t.person and t.person.hold or nil, prop = t.prop and t.prop.path or nil, fire = t.fire and t.fire.path or nil,
        place = t.place and { x = t.place.x, y = t.place.y, z = t.place.z } or nil } or nil
    return out
end

if Bridge.TESTKIT then S.kit = { PROVEN = PROVEN, K = K, SCENES = SCENES, MESH = MESH, SOUND = SOUND, W = W, L = L, P = P, H = H, A = A, X = X, R = R, ST = ST, store = store } end

local HIDE = not (R.anyReady() and PROVEN.whole == true)
return {
    name = "scenes",
    title = "Village scenes",
    version = "0.1.0",
    api = "1",
    about = "Not in play yet: a few villagers act out a moment in the village, such as a gathering, a feast or a vigil.",
    author = "Domesday",
    settings = {
        ENABLED = { type = "bool", default = true, hide = HIDE, text = "A few villagers act out a moment when a tale asks for it. Off: no scene is played." },
        MAX_PEOPLE = { type = "number", default = 6, min = 2, max = 8, step = 1, order = 1, hide = HIDE, label = "People in a scene",
            text = "At most this many villagers are asked to come. A vigil takes four at most. Nobody is taken from work that would stand still." },
        GAP_DAYS = { type = "number", default = 2, min = 0, max = 30, step = 1, unit = "days", order = 2, hide = HIDE, label = "Days between two scenes",
            text = "At least this many game days pass between one scene and the next." },
    },
    enums = {
        { "ETaskType", "GoToLocation", 17 }, { "ETaskType", "Delaying", 19 }, { "ETaskType", "Lazy", 30 }, { "ETaskType", "Pray", 52 },
        { "ETaskType", "GrabLootOrDismantle", 58 }, { "ETaskType", "Assemble", 29 }, { "ETaskType", "GoingHomeToWarmUp", 14 }, { "EActionType", "Pray", 55 },
        { "ETaskType", "Firefight", 49 }, { "ETaskType", "Construction", 1 }, { "ETaskType", "TreeChopping", 3 }, { "ETaskType", "Gathering", 23 },
        { "ETaskType", "GatherHerbs", 31 }, { "ETaskType", "PlantTree", 57 }, { "ETaskType", "FlattenGround", 62 }, { "ETaskType", "TendToTree", 66 },
        { "EUnitRole", "Husband", 0 }, { "EUnitRole", "Wife", 1 }, { "EUnitRole", "Retainer", 4 }, { "EUnitRole", "Soldier", 5 },
        { "EBuildingFunction", "Residential", 1 }, { "EBuildingFunction", "Church", 4 },
        { "EBuildingType", "Church_Lv1", 34 }, { "EBuildingType", "Church_Lv2", 77 }, { "EBuildingType", "Church_Lv3", 120 },
    },
    start = function(api)
        API = api
        S.on = true
        S.later = type(S.later) == "table" and S.later or {}
        S.busy = false
        S.sweepDue = os.clock() + K.SWEEP_WAIT_S
        -- the service: scenes.play { scene = "gathering" | "feast" | "vigil", region = nil | path, by = "who asks", why = "..." }
        -- answers true and { id, scene, state = "begun" }, or false and why. It never raises.
        api.provide("scenes.play", function(q)
            if PROVEN.whole ~= true then return false, "not proven in play yet" end
            local ok, yes, info = pcall(R.begin, q)
            if not ok then problem("scenes.play", yes); return false, "it failed" end
            return yes, info
        end)
        api.provide("scenes.ready", function(name)
            if PROVEN.whole ~= true then return false, "not proven in play yet" end
            local ok, why = R.ready(name); return ok, why
        end)
        api.provide("scenes.stop", function(why) return R.finish(tostring(why or "asked to stop")) end)
        api.every(3, R.beat, "tick")
        -- (game.saved comes after the save was written: the scene ends in the running game; the save is for the sweep)
        api.on("game.saved", function() R.finish("the game was saved") end)
        api.on("game.loaded", function() R.loaded("another game was loaded") end)
        api.on("day.jump", function() R.loaded("the calendar jumped") end)
        api.command("status", cmdStatus)
        api.command("step", ST.step)
        api.command("play", function(args)
            args = type(args) == "table" and args or {}
            if args.go ~= true then return { ok = true, would = "play the scene " .. tostring(args.scene or "gathering") .. " through the service (it answers by what is proven)", note = "add go = true to do it" } end
            local ok, info = R.begin({ scene = args.scene or "gathering", region = args.region, by = "the command" })
            return { ok = ok, error = not ok and info or nil, scene = ok and info or nil }
        end)
        api.command("stop", function() return { ok = true, ended = R.finish("stopped by hand") } end)
    end,
    -- a save was loaded under the running plugin: its record is another one now
    reloaded = function(api) API = api; R.loaded("another game was loaded") end,
    -- Stopped (switched off, or about to be started again after a changed setting or file): the scene ends and the
    -- test steps' things are cleared. Switched off for good, nobody will look later: people get an idle task at once.
    stop = function(api)
        local off = type(Bridge.G.plug) == "table" and type(Bridge.G.plug.off) == "table" and Bridge.G.plug.off.scenes
        local mode = off and "final" or nil
        pcall(R.finish, "the plugin stopped", mode)
        pcall(ST.clear, off and "final" or "plain")
        if off then
            for key, e in pairs(S.later or {}) do
                pcall(function()
                    local u = H.unit(e)
                    local r = u and P.read(u) or nil
                    local stood = r ~= nil and r.role ~= 5 and (r.task == K.STAND or (e.t ~= nil and r.task == e.t and H.HOLDS[r.task] ~= nil))
                    if r and not r.dead and not r.rallied and (r.task == 19 or r.task == 52 or stood) and not P.elsewhere(key, u) then H.order(u, 30, r.x, r.y, r.z); H.label(u, nil) end
                end)
            end
            S.later = {}
        end
        S.on = false
    end,
}
