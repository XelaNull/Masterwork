-- Hidden herds: a Domesday plugin (built-in, listed in Scripts\plugins_builtin.txt). Design: research\hidden_herds.md
-- (the first design, which moved the game's real herds, is research\wandering_herds.md; its code is kept as
-- research\herds_v1_plugin.lua.txt).
--
-- The user's goal: first-year food on every map. A start with only seasonal food cannot feed a village through its
-- first year, so players re-roll maps. While a village is young the plugin keeps up to two HIDDEN herds of hares of
-- its own: virtual herds that live only in this plugin's records (they follow the save). The game's real herds are
-- never touched.
--   * A rumour names a wood in the player's home region, 150-450 m from the village (one quiet line).
--   * Someone of the player's must spend 15 s within 40 m of that wood: the herd is found.
--   * The player's hunting camp then sends one of its people at a time: walk to the wood, walk between two or three
--     points in it, walk back to the camp, and Small Game (330) goes into the home granary.
--   * The herd regrows like a real one (full 16, about 2 every 6 days) and is never hunted below half.
--   * At each new season it moves to another wood of the home region (farther from the village by preference) and
--     must be found again; a hint of the direction is given.
--   * After the village's first year (from when the plugin first sees the save), or at EARLY_PEOPLE people, the herds
--     fade: no new rumours, regrowth and yields shrink over FADE_DAYS, then they leave.
--
-- Game calls (each proven in this game before, by another feature):
--   reads: regions (ownerPawn, getNumTotalPopulation, workerFamilies, familyMembers, assignedTo), buildings (Data,
--     ownerPawn, Region, K2_GetActorLocation), units (realPos, Tasks[1].Type, Tasks[1].finalLocation, DisplayName,
--     workerFamilyID, currentUnitRole, locomotionStance, Inventory length, assignedSquadID), getRegionByPos, the tree
--     foliage's GetInstancesOverlappingSphere, LineTraceSingle for ground, TemporalComponent:getTotalDaysAndHours,
--     region:getStockOfGood, rivers' splines.
--   writes (each behind PROVEN below and a test step, herds_step, one new kind per step):
--     unit:setTask(GoToLocation 17)  (events' walk to the woods; companies' deliveries)        PROVEN.walk
--     granary:addToInventory({ Type = 330, amt })  (companies' deals; lever store.give)        PROVEN.give
--     log text rows (AddRow, copied from fire_started) + pawn:addLog  (weather's log lines)      PROVEN.log_line
-- NEVER used here (they hung or crashed the game, or are unproven): SpawnLivestock, breedAnimal, LoadAsset, moving
-- resource nodes, steering hares, the Delaying task (19), equip/equipResource/unequip, ExecuteWithDelay, LoopAsync,
-- key-bind closures, the cheat manager, reading the player's log entries, FStrings inside list-of-struct entries.
--
-- THE SECOND WAY (2026-12-13): THE GAME'S OWN HERDS, UNMARKED UNTIL FOUND. WRITTEN AT THE DESK; NOTHING OF IT HAS RUN IN
-- THE GAME. It makes no herd, no animal and no node, and it moves and removes none. It takes a wild herd the game
-- itself made and takes away the two marks that show it: the circle on the ground (the node's ResourceZoneDecal) and
-- the picture on the paper map (its PaperMapDecal). The marks come back when one of the player's people has been near
-- the herd (the rule the rumoured woods have: EXPLORE_SECONDS within EXPLORE_RADIUS_M, 80 m at least), or when a
-- hunting camp could work it. Section "the game's own herds, unmarked until found" below; its three switches are in
-- PROVEN (look, hide, show), all false, and while one of them is false nothing of this way runs by itself: no look,
-- no write, no record.
--   reads: FindAllOf("ResourceNode"), node.PaperMapDecal / .ResourceZoneDecal (class-checked DecalComponent),
--     decal:GetDecalMaterial():GetFName() (how a hare ground is told; read in the live game on 2026-12-05 by the first
--     design), node:K2_GetActorLocation(), getRegionByPos + ownerPawn + regionName (as the woods' survey does), and
--     the decal's two flags bVisible and bHiddenInGame (new; decal:IsVisible() in the look step only).
--   writes: decal:SetHiddenInGame(flag, false) on the two decals of one node (or decal:SetVisibility(flag, false): see
--     MARK below). Nothing else of the node, its squad or its hares is touched.
--   the mark in the 3D view (herds_step float_look, reads only, NEVER RUN; each part only when asked with go = true):
--     the player's pawn (hoverSquadID.Value, lengths of visibleSquads and squadIconDrawList, the entries'
--     screenPos and squadID.Value), the HUD actor HudCPP (drawList: length and each entry's ID, Pos, scale and
--     Texture name; bShouldClearDrawList), the game instance's alwaysShowResourceIcons, and of SquadComponent:GetSquad's
--     copy: squadType, Icon, iconTexture's name, visibleToPlayer, concealmentLevel (WeightedCenter is proven).

-- Which kinds of game write the AUTOMATIC behaviour may do. Set one to true only after its test step has passed with
-- the user in play (herds_step log_line / walk / give). The test steps themselves run with go = true regardless.
local PROVEN = {
    log_line = false,   -- this plugin's rows in the log text tables, and its lines in the game's log
    walk = true,        -- setTask(GoToLocation) on a camp's hunter (trips) and on a villager sent to look (herds_send)
                        -- PASSED 2026-12-06 (Mistlitz, days 789-803): Cristina walked camp -> wood (408 m) -> 2 points
                        -- -> camp; called away 3 times on the way back and sent again each time (4 orders of 8)
    give = true,        -- Small Game into the home granary at the end of a trip (automatic trips wait for it as well as
                        -- for walk: a trip takes hares from the herd, so it must be able to bring them in)
                        -- PASSED 2026-12-06: 2 into the granary, Small Game in the stores 99 -> 101
    -- the game's own herds, unmarked until found (the second way). NONE HAS RUN IN THE GAME. What each needs seen:
    -- (2026-12-13 19:07, WATCHED BY THE PLAYER, Mistlitz herd n@-321,-727: hide_once wrote both flags and the player
    -- reported: "it hides it on the paper map but not on the zoomed in game". So the PaperMapDecal flag works and
    -- show_once brought it back; the mark in the 3D view is NOT the ResourceZoneDecal we hide, or the game draws it
    -- anew. All three stay false until the mark in the 3D view is found and goes too. TO DO: find what draws it.)
    look = false,       -- herds_step marks: every hare ground of the map is listed (as many as the map shows), with
                        -- its region and owner, and the flags read true / false for both decals. Run it with the
                        -- paper map closed and again with it open: "changed" names the flag the GAME moves. MARK.flag
                        -- below must be the OTHER one, or the game undoes the hiding at every map change.
    hide = false,       -- herds_step hide_once on one named node: the circle on the ground goes (resource overlay
                        -- on) and the picture on the paper map goes; both STAY gone through opening and closing the
                        -- paper map and the overlay (step marks again); the herd's hares, its count in the region's
                        -- list and a hunting camp's work go on as before; a save made now loads with the marks back.
    show = false,       -- herds_step show_once: both marks are back exactly as before, in both views.
    -- The mark in the 3D view (2026-12-13; section "what draws a herd's mark in the 3D view" below). The header dump
    -- does not say what draws it, so there is only a look so far: herds_step float_look, reads only, each part a new
    -- kind of read made once with go = true. NOTHING reads this switch yet: there is no float_hide_once, because no
    -- call is known that would take the mark away. It is here so that the hide, once one is found, has its switch.
    -- Before it may be true: a float_hide_once must exist, and the player must have SEEN the herd's mark go from the
    -- 3D view at every zoom, with the resource overlay on and off, stay gone through a paper-map change and a minute
    -- of play, and come back with its undo; the hares, the hunting camp's work and the region's list unchanged.
    float = false,
}
-- Which of a decal's two flags this plugin moves. "hidden": bHiddenInGame, through SetHiddenInGame. "visible":
-- bVisible, through SetVisibility. The game switches the two decals itself when the paper map opens and closes
-- (ResourceNode:onPaperMapViewChanged); with which flag is not known until the marks step has been run in both views.
-- We must use the flag the game leaves alone: then a hidden mark stays hidden without being set again, and putting it
-- back never shows a decal the game wants off. hide_once takes { how = "visible" } to try the other flag.
local MARK = { flag = "hidden" }
local function ready() return PROVEN.look == true and PROVEN.hide == true and PROVEN.show == true end

Bridge.G.herds2 = Bridge.G.herds2 or {}
local S = Bridge.G.herds2
S.steps = S.steps or {}
S.session = S.session or ("run" .. os.time())     -- a new one whenever a save's records are put back
-- the wild herds whose marks this plugin has taken away in this session: [node path] = { key, how, was = { zone, paper }
-- (each flag's value before), test (taken by herds_step hide_once: never touched by the automatic part), undone }.
-- It is kept here, outside the records, so that stop() can put every one back whatever the records say.
S.marks = S.marks or {}

local UNIT_PATH = "/Script/ManorLords.SMUnit"
local BUILDING_PATH = "/Script/ManorLords.SMBuildingMaster"
local REGION_PATH = "/Script/ManorLords.Region"
local RW = {}       -- the second way's names and helpers, in one table (the file's main part is near Lua's limit of 200 locals)
RW.NODE_PATH = "/Script/ManorLords.ResourceNode"
RW.DECAL_PATH = "/Script/Engine.DecalComponent"
RW.HERD_PICTURE = "resourceNodeDecal_SmallGame"        -- a hare ground's picture on the paper map (and ...SmallGameRich)
RW.DECALS = { { "zone", "ResourceZoneDecal" }, { "paper", "PaperMapDecal" } }
local T_GOTO, T_HUNT = 17, 18
local SMALL_GAME, CAMP_TYPE = 330, 14
local GRANARY = { [80] = true, [68] = true }
local MAP_EDGE = 111600 - 5000                 -- playable border (cm), kept clear of
local FREE = { [0] = true, [30] = true, [19] = true }          -- no task, waiting, delaying: free to be asked
local LEAVE = {}                                               -- never pulled out of: eat, warm up, fight, flee, fire, rally, go home
for _, t in ipairs({ 13, 14, 24, 36, 37, 38, 39, 45, 49, 50, 53, 54, 55 }) do LEAVE[t] = true end
local BAD_STANCE = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [10] = true, [13] = true }  -- armed, handcart, banner
local BOW_STANCE = 5                           -- a hunter at work carries his bow (read 2026-12-05): allowed for trips only
local OUTDOOR = {}                             -- outdoor work a villager sent to look may be taken from (events' walk list)
for _, t in ipairs({ 3, 23, 31, 56, 57, 62, 66, 67 }) do OUTDOOR[t] = true end
-- the walker (the shape of companies' deliveries.lua stepCarrier)
local K = {
    ARRIVE_M = 8,          -- this close to a wood point: there
    CAMP_NEAR_M = 20,      -- this close to the camp's middle: back
    CAMP_SIDE_CM = 1200,   -- the trip ends this far from the camp's middle, on the wood's side
    POINT_CM = 1400,       -- the wood's other points lie this far from its middle
    TOOK_NEAR = 2.5,       -- the game gave them other work within this many times the nearness: arrived
    PROGRESS_M = 3,        -- a walker who has not come this much nearer ...
    STUCK_DAYS = 0.6,      -- ... in this many game days is sent again
    LEG_DAYS = 4,          -- one leg taking longer than this, plus its length at PACE_M_DAY: given up
    PACE_M_DAY = 25,       -- a slow walker's metres in one game day (a hunter was measured at about 58)
    RESEND_S = 10,         -- real seconds between two orders to someone the game has given other work
    MAX_SENDS = 8,         -- orders per leg before giving up
    MAX_STUCK = 3,
    SCAN_GAP_S = 9,        -- real seconds between two looks for a free hunter
    MAX_LOOKS = 2,         -- people sent to look at once
    -- the game's own herds (the second way)
    REAL_LOOK_S = 60,      -- real seconds between two looks at the wild herds' nodes
    CAMP_REACH_CM = 40000, -- a hunting camp this near a wild herd could work it, whatever the region: never unmarked
    REAL_SIGHT_CM = 8000,  -- someone of the player's this near a wild herd sees it (or EXPLORE_RADIUS_M, if that is more)
    MOVED_CM = 30000,      -- a node this near a record's old place is the same herd (the game moves a lair away from buildings)
    MAX_UNDONE = 10,       -- the game put a mark back this often: the wrong flag is in use, the way rests for the session
    MAX_ERRORS = 3,        -- errors in a row before the way rests for the session
}
local DIRS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
local VOICES = { "dd_hdlog_rumour1", "dd_hdlog_rumour2", "dd_hdlog_rumour3" }
local LOG_TABLES = { "/Game/Translation/HoodedHorse/DT_Translation_LogEntries.DT_Translation_LogEntries",
    "/Game/Translation/HoodedHorse/CombinedDataTables/CDT_AllMenus_Resources_Logs.CDT_AllMenus_Resources_Logs" }
local LOG_TEMPLATE = "fire_started"
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
-- a line is "<words>+: <place>": the words are a row of the log tables, the place is added after them
local LOG_WORDS = {
    dd_hdlog_test = "A herd is watched (a test line from the Domesday mod).",
    dd_hdlog_rumour1 = "Charcoal burners speak of hares",
    dd_hdlog_rumour2 = "A swineherd has seen hares",
    dd_hdlog_rumour3 = "Woodcutters tell of hares",
    dd_hdlog_found = "Your people have found the hares",
    dd_hdlog_moved = "The hares have moved on",
    dd_hdlog_left = "The hares have left",
}

-- ---------------------------------------------------------------- small helpers (plain Lua)
local function num(v) local n = tonumber(v); if not n or n ~= n then return 0 end return n end
local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
local function dist(ax, ay, bx, by) return math.sqrt(d2(ax, ay, bx, by)) end
local function round(v) return math.floor(v + 0.5) end
local function m(cm) return round(num(cm) / 100) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function segDist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local L = dx * dx + dy * dy
    local t = L > 0 and ((px - ax) * dx + (py - ay) * dy) / L or 0
    t = clamp(t, 0, 1)
    return dist(px, py, ax + t * dx, ay + t * dy)
end
-- compass words as the editor's map shows it (top = -Y, right = +X); a guess until the user confirms it in play
local function compass(fx, fy, tx, ty)
    local ang = math.deg(math.atan(tx - fx, -(ty - fy)))          -- 0 = north, 90 = east
    return DIRS[(math.floor((ang + 22.5) / 45) % 8) + 1]
end
local function deepcopy(v) if type(v) ~= "table" then return v end local t = {}; for k, x in pairs(v) do t[k] = deepcopy(x) end return t end
-- a text in the player's language (the Domesday i18n layer, domain "herds"); English, filled in, without it
local function tx(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "herds"); if ok and type(r) == "string" then return r end end
    if type(a) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end))
end
-- A wood's name and a move's hint in the player's language, built from the plain parts the records keep (kind, dm,
-- dir: "fir wood" / "broadleaf wood" / "mixed wood", metres, one of DIRS). wood.name itself stays English in the
-- record (old saves, the events, the commands' answers).
local function woodName(w)
    if type(w) ~= "table" then return tx("the woods") end
    if not (w.kind and w.dm and w.dir) then return tostring(w.name or tx("the woods")) end
    return tx("the {kind} {m} m {dir} of the village", { kind = tx(w.kind), m = w.dm, dir = tx(w.dir) })
end
local function hintWords(p)      -- p = { dir, kind, dm }: where a herd moved to
    return tx("towards the {dir}, to a {kind} some {m} m from the village", { dir = tx(p.dir), kind = tx(p.kind), m = p.dm })
end

-- ---------------------------------------------------------------- game reads (each look finds its objects again)
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local CLS = {}
local function cls(path)
    local c = CLS[path]
    if c == nil then local ok, o = pcall(StaticFindObject, path); c = (ok and valid(o)) and o or false; CLS[path] = c end
    return c or nil
end
local function isA(o, path) local c = cls(path); if not (c and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(c) end); return ok and v == true end
local function vec(v) return { x = num(v.X), y = num(v.Y), z = num(v.Z) } end      -- copied at once into numbers
-- A unit's true place is its realPos: its actor location stays where it was drawn last (proven 2026-12-05).
local function unitPos(u)
    local ok, v = pcall(function() return vec(u.realPos) end)
    if ok and v and (v.x ~= 0 or v.y ~= 0) then return v end
    local ok2, v2 = pcall(function() return vec(u:K2_GetActorLocation()) end)
    return ok2 and v2 or nil
end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function find(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local function ground(x, y)
    local KSL = find("/Script/Engine.Default__KismetSystemLibrary")
    if not KSL then return nil end
    local black = { R = 0, G = 0, B = 0, A = 0 }
    local hit = {}
    local was = KSL:LineTraceSingle(Bridge.world(), { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
    if not was then return nil end
    local z = nil
    pcall(function() z = num(hit.ImpactPoint.Z) end)
    return z
end
local function engine() local e = FindFirstOf("RTSMultiEngineCPP"); return valid(e) and e or nil end
local function regionAt(x, y)
    local eng = engine()
    if not eng then return nil end
    local ok, r = pcall(function() return eng:getRegionByPos({ X = x, Y = y, Z = 0.0 }, false) end)
    if ok and isA(r, REGION_PATH) then return r end
    return nil
end
-- the tree foliage, found for this look only
local function treeComps()
    local eng = engine()
    if not eng then return {} end
    local names = {}
    pcall(function()
        local t = eng.treeMeshes
        for i = 1, #t do local mm = t[i]; if valid(mm) then names[mm:GetFName():ToString()] = true end end
    end)
    local out = {}
    for _, c in ipairs(FindAllOf("FoliageInstancedStaticMeshComponent") or {}) do
        pcall(function()
            if not valid(c) then return end
            local mm = c.StaticMesh
            if not valid(mm) then return end
            local n = mm:GetFName():ToString()
            if names[n] then out[#out + 1] = { c = c, fir = n:lower():find("fir") ~= nil } end
        end)
    end
    return out
end
local function treesAt(comps, x, y, z, rcm)
    local total, fir = 0, 0
    for _, e in ipairs(comps) do
        pcall(function()
            local a = e.c:GetInstancesOverlappingSphere({ X = x, Y = y, Z = z }, rcm, true)
            local n = type(a) == "table" and #a or 0
            total = total + n
            if e.fir then fir = fir + n end
        end)
    end
    return total, fir
end

-- the player, the home region (the one of the player's holding most people), the calendar and the game clock
local API
local function cfg() return API.settings end
local function world()
    local cal = API.view.calendar()
    if not cal then return nil end
    local me = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(me) then return nil end
    local w = { at = os.clock(), me = me, meName = me:GetFullName(), daysTotal = math.floor(num(cal.daysTotal)), season = math.floor(num(cal.season)),
        month = math.floor(num(cal.month)), year = math.floor(num(cal.year)) }
    w.level = tostring(Bridge.levelName and Bridge.levelName() or "?")
    -- one pass over the regions gives both: the people of all the player's regions (what API.view.population().total
    -- gives; that view walked the regions a second time) and the largest of them
    local best, bn, people = nil, nil, 0
    local mine = {}                                   -- every region of the player's (the objects, for this look only)
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not isA(r, REGION_PATH) then return end
            local own = r.ownerPawn
            if valid(own) and own:GetFullName() == w.meName then
                local n = num(r:getNumTotalPopulation())
                if n > 0 then people = people + math.floor(n) end
                if not bn or n > bn then best, bn = r, n end
                mine[#mine + 1] = r
            end
        end)
    end
    w.people, w.mine = people, mine
    if not best then return nil end
    w.region, w.homePeople = best, bn
    pcall(function() w.homeFull = best:GetFullName(); w.homeName = best.regionName:ToString() end)
    if not w.homeFull then return nil end
    w.clock = w.daysTotal
    -- the game's clock: by its remembered path (a search by class only when that no longer finds it)
    local tc = find(S.tcPath)
    if not tc then tc = FindFirstOf("TemporalComponent"); S.tcPath = valid(tc) and pathOf(tc) or nil end
    if valid(tc) then
        local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
        if ok and type(t) == "number" and t >= w.daysTotal - 1 then w.clock = t end
    end
    return w
end

-- buildings as plain values: all of them (woods keep clear of every building), the village's middle (the player's
-- buildings in the home region), and the player's finished hunting camps
local function lookBuildings(w)
    local all, camps, sx, sy, sn, ax, ay, an = {}, {}, 0, 0, 0, 0, 0, 0
    local granaries = 0
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BUILDING_PATH) then return end
            local l = vec(b:K2_GetActorLocation())
            local t = math.floor(num(b.Data.bType))
            local own = b.ownerPawn
            local mine = valid(own) and own:GetFullName() == w.meName
            all[#all + 1] = { x = l.x, y = l.y, t = t, mine = mine or nil }
            if not mine then return end
            local home = false
            pcall(function() local reg = b.Region; home = valid(reg) and reg:GetFullName() == w.homeFull end)
            local built = b.Data.constructed ~= false
            if t ~= 5 and t ~= 10 then
                ax, ay, an = ax + l.x, ay + l.y, an + 1
                if home then sx, sy, sn = sx + l.x, sy + l.y, sn + 1 end
            end
            if t == CAMP_TYPE and built then camps[#camps + 1] = { path = pathOf(b), full = b:GetFullName(), x = l.x, y = l.y, z = l.z, home = home } end
            if GRANARY[t] and built and home then granaries = granaries + 1 end
        end)
    end
    w.buildings, w.camps, w.granaries = all, camps, granaries
    if sn > 0 then w.cx, w.cy = sx / sn, sy / sn elseif an > 0 then w.cx, w.cy = ax / an, ay / an end
end
local function lookRivers()
    local segs = {}
    for _, r in ipairs(FindAllOf("BP_River_C") or {}) do
        pcall(function()
            local sp = r.SplineComp
            local len = num(sp:GetSplineLength())
            local n = math.max(1, math.ceil(len / 1500))
            local hw = num(sp:GetFloatPropertyAtSplinePoint(0, FName("RiverWidth"))) / 2
            local px, py
            for i = 0, n do
                local p = vec(sp:GetLocationAtDistanceAlongSpline(len * i / n, 1))
                if px then segs[#segs + 1] = { ax = px, ay = py, bx = p.x, by = p.y, hw = hw } end
                px, py = p.x, p.y
            end
        end)
    end
    return segs
end

-- ---------------------------------------------------------------- the woods: a survey in pieces (home region only)
local function startSurvey(W)
    local C = cfg()
    local cands = {}
    local r = C.NEAR_MIN_M
    while r <= C.NEAR_MAX_M do
        for k = 0, 15 do
            local a = k * math.pi / 8 + (r / 100) * 0.13          -- each ring turned a little, so bearings do not line up
            cands[#cands + 1] = { x = W.cx + math.cos(a) * r * 100, y = W.cy + math.sin(a) * r * 100 }
        end
        r = r + 50
    end
    S.survey = { cands = cands, i = 0, woods = {}, rejected = {}, cx = W.cx, cy = W.cy, homeFull = W.homeFull, day = W.daysTotal, at = os.clock() }
end
local function reject(job, why) job.rejected[why] = (job.rejected[why] or 0) + 1 end
local function surveyStep(W, perLook)
    local job = S.survey
    if not job then return true end
    local C = cfg()
    local comps = treeComps()
    local n = 0
    while job.i < #job.cands and n < perLook do
        job.i, n = job.i + 1, n + 1
        local c = job.cands[job.i]
        local ok = math.abs(c.x) < MAP_EDGE and math.abs(c.y) < MAP_EDGE
        if not ok then reject(job, "map edge") end
        if ok then for _, b in ipairs(W.buildings or {}) do if d2(c.x, c.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 100) ^ 2 then ok = false; reject(job, "buildings"); break end end end
        if ok then for _, s in ipairs(W.rivers or {}) do if segDist(c.x, c.y, s.ax, s.ay, s.bx, s.by) - s.hw < 3000 then ok = false; reject(job, "river"); break end end end
        if ok then
            local reg = regionAt(c.x, c.y)
            local inHome = false
            if reg then pcall(function() inHome = reg:GetFullName() == job.homeFull end) end
            if not inHome then ok = false; reject(job, "outside your home region") end
        end
        local z
        if ok then z = ground(c.x, c.y); if not z then ok = false; reject(job, "no ground") end end
        if ok then
            local t, fir = treesAt(comps, c.x, c.y, z + 500, C.WOODS_RADIUS_M * 100)
            if t < C.WOODS_MIN_TREES then ok = false; reject(job, "too few trees") else
                -- fir is the only kind told apart: the rest (oak, birch and the like) is a broadleaf wood
                local kind = fir > t * 0.6 and "fir wood" or (fir < t * 0.4 and "broadleaf wood" or "mixed wood")
                local dm = round(dist(c.x, c.y, job.cx, job.cy) / 1000) * 10
                local dir = compass(job.cx, job.cy, c.x, c.y)
                job.woods[#job.woods + 1] = { x = round(c.x), y = round(c.y), z = round(z), trees = t, fir = fir, kind = kind, dm = dm, dir = dir,
                    name = "the " .. kind .. " " .. dm .. " m " .. dir .. " of the village" }
            end
        end
    end
    return job.i >= #job.cands
end

-- ---------------------------------------------------------------- the records (follow the save, through api.store)
local function data()
    local d = API.store.get()
    d.levels = nil                                    -- the first design's records (moved real herds): not used any more
    d.games = type(d.games) == "table" and d.games or {}
    return d
end
local function fresh(day)
    return { startDay = day, herds = {}, nextId = 1, given = 0, nextRumourDay = nil, fadeDay = nil, lastDay = day, log = {}, walks = {},
        larder = 0, broughtIn = 0 }
end
local function rec(level, day)
    local d = data()
    local R = d.games[level]
    if type(R) ~= "table" then R = fresh(day); d.games[level] = R; S.dirty = true end
    R.herds = type(R.herds) == "table" and R.herds or {}
    R.walks = type(R.walks) == "table" and R.walks or {}
    R.log = type(R.log) == "table" and R.log or {}
    return R
end
local function note(R, day, text)
    R.log[#R.log + 1] = "day " .. tostring(day) .. ": " .. text
    while #R.log > 30 do table.remove(R.log, 1) end
    if S.dryRun then return end           -- a dry run plans on a copy: nothing is said, nothing saved
    S.dirty = true
    API.log(text)
end
local function saveSoon(force)
    if not S.dirty then return end
    if force or os.clock() - (S.savedAt or 0) > 30 then
        API.store.save(); S.dirty, S.savedAt = false, os.clock()
    end
end
local function herdById(R, id) for _, h in ipairs(R.herds) do if h.id == tonumber(id) then return h end end return nil end
local function liveHerds(R) local out = {}; for _, h in ipairs(R.herds) do if h.state ~= "gone" then out[#out + 1] = h end end return out end
local function unfound(h) return h.state == "rumoured" or h.state == "hidden" end

-- ---------------------------------------------------------------- log lines (the weather plugin's proven way)
local function ensureLogWords()
    local tables = 0
    for _, path in ipairs(LOG_TABLES) do
        local tt = find(path)
        if tt and tt:FindRow(LOG_TEMPLATE) then
            tables = tables + 1
            local have = {}
            tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 9) == "dd_hdlog_" then have[k] = true end end)
            for key, text in pairs(LOG_WORDS) do
                if not have[key] then tt:AddRow(key, tt:FindRow(LOG_TEMPLATE)); have[key] = true end
                local row = tt:FindRow(key)
                -- every language column in its own words (the Domesday i18n layer; English where it has none)
                local D = Bridge.Domesday
                local function TL(lang)
                    if D and D.tl then local ok, s = pcall(D.tl, lang, text, nil, "herds"); if ok and type(s) == "string" then return s end end
                    return text
                end
                if row and (row.en_US:ToString() ~= text or row.de_DE:ToString() ~= TL("de_DE")) then
                    for _, lang in ipairs(LANGS) do row[lang] = TL(lang) end
                end
            end
        end
    end
    return tables
end
-- one line in the game's log (never a popup), attached to the player's building nearest the spot
local function logLine(key, suffix, x, y)
    local me = Bridge.playerPawn(true)
    if not valid(me) then return false, "no player" end
    local meName = me:GetFullName()
    if S.logWordsWorld ~= meName then
        if ensureLogWords() == 0 then return false, "the log text tables were not found" end
        S.logWordsWorld = meName
    end
    local best, bd
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BUILDING_PATH) then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local l = vec(b:K2_GetActorLocation()); local dd = d2(l.x, l.y, x, y)
            if not bd or dd < bd then best, bd = b, dd end
        end)
    end
    if not best then return false, "no building of yours to attach it to" end
    local l = vec(best:K2_GetActorLocation())
    Bridge.log("herds: addLog " .. key)
    me:addLog(FName("pop"), key .. (suffix and ("+: " .. suffix) or ""), "", 0, { X = l.x, Y = l.y, Z = l.z }, best)
    return true
end
-- something the player should hear: the records, the Mod page, and (once proven, if switched on) the game's log
local function say(R, day, key, suffix, x, y)
    local text = tx(LOG_WORDS[key] or key) .. " " .. tostring(suffix or "")      -- the suffix comes in the player's language
    note(R, day, text)
    if S.dryRun then return end
    if cfg().LOG_LINES and PROVEN.log_line then
        local ok, did, why = pcall(logLine, key, suffix, x, y)
        if not (ok and did) then S.logProblem = tostring(ok and why or did) end
    end
end

-- ---------------------------------------------------------------- the plan (plain values: the dry run and stand-ins use it too)
-- W = { daysTotal, clock, season, people, cx, cy, buildings, woods, camps, ground = fn(x, y) or nil }
local function phase(W, R, C)
    local young = W.people < C.EARLY_PEOPLE and W.daysTotal - num(R.startDay) < C.YOUNG_DAYS
    local fadeT = 0
    if R.fadeDay then fadeT = clamp((W.daysTotal - R.fadeDay) / math.max(1, C.FADE_DAYS), 0, 1) end
    return young, fadeT
end
-- a wood may take a herd: clear of buildings now, and away from the other herds' woods
local function woodFree(W, R, C, wood, except)
    for _, b in ipairs(W.buildings or {}) do if d2(wood.x, wood.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 100) ^ 2 then return false end end
    for _, h in ipairs(R.herds) do
        if h ~= except and h.state ~= "gone" and h.wood and d2(wood.x, wood.y, h.wood.x, h.wood.y) < (C.SITE_APART_M * 100) ^ 2 then return false end
    end
    return true
end
-- the rumour's wood: a good wood round 250 m out (near enough for a young village, clear of the fields)
local function pickRumourWood(W, R, C)
    local best, bs
    for _, wd in ipairs(W.woods or {}) do
        if woodFree(W, R, C, wd, nil) then
            local s = wd.trees * 0.3 - math.abs(wd.dm - 250)
            if not bs or s > bs then best, bs = wd, s end
        end
    end
    return best
end
-- where a herd wanders to: another wood, farther from the village when there is one (one of the best three, by turn)
local function pickWanderWood(W, R, C, h)
    local here = h.wood
    local cands = {}
    for _, wd in ipairs(W.woods or {}) do
        if (not here or d2(wd.x, wd.y, here.x, here.y) >= (C.SITE_APART_M * 100) ^ 2) and woodFree(W, R, C, wd, h) then cands[#cands + 1] = wd end
    end
    if #cands == 0 then return nil end
    local farther = {}
    for _, wd in ipairs(cands) do if not here or wd.dm >= num(here.dm) then farther[#farther + 1] = wd end end
    local list = #farther > 0 and farther or cands
    table.sort(list, function(a, b) return a.dm + a.trees * 0.1 > b.dm + b.trees * 0.1 end)
    return list[(num(h.id) + num(h.moves)) % math.min(3, #list) + 1]
end
-- the wood's points: its middle and two more 14 m out, on the village's side
local function woodPoints(W, wood)
    local pts = { { x = wood.x, y = wood.y, z = wood.z } }
    local a0 = math.atan(num(W.cy) - wood.y, num(W.cx) - wood.x)
    for _, da in ipairs({ math.pi / 3, -math.pi / 3 }) do
        local x, y = round(wood.x + math.cos(a0 + da) * K.POINT_CM), round(wood.y + math.sin(a0 + da) * K.POINT_CM)
        local z = W.ground and W.ground(x, y) or nil
        pts[#pts + 1] = { x = x, y = y, z = round(z or wood.z) }
    end
    return pts
end
local function placeHerd(W, h, wood)
    h.wood = { x = wood.x, y = wood.y, z = wood.z, kind = wood.kind, dm = wood.dm, dir = wood.dir, name = wood.name, points = woodPoints(W, wood) }
    h.placedDay, h.presence, h.lastWho = W.daysTotal, 0, nil
end
-- Small Game one trip brings: generous while young, smaller as the herds fade; never below the floor (half of full,
-- falling to nothing while they fade, as they are leaving anyway). Returns n, floor, minimum.
-- A trip goes only when it can bring the setting's "at least" (lo); while the herds fade, 1 will do (the settings say
-- so). A "least" set above the "most" is taken down to the most, so "at most" always holds.
local function tripYield(C, h, young, fadeT)
    local lo, hi = C.YIELD_MIN, C.YIELD_MAX
    if young then lo, hi = C.YIELD_YOUNG_MIN, C.YIELD_YOUNG_MAX end
    lo, hi = math.max(1, math.floor(num(lo))), math.max(1, math.floor(num(hi)))
    if lo > hi then lo = hi end
    local base = lo + (num(h.trips) % (hi - lo + 1))
    local minimum = lo
    if fadeT > 0 then base = math.max(1, round(base * (1 - 0.5 * fadeT))); minimum = 1 end
    local floor = math.ceil(num(h.full) * C.FLOOR_PCT / 100 * (1 - fadeT))
    local n = math.min(base, math.floor(num(h.stock) - floor))
    return n, floor, minimum
end
local function herdLine(h)
    if not h.wood then return "herd " .. tostring(h.id) .. " (no wood)" end
    return h.wood.name
end

-- a new rumour, a find, a move, a departure (records and words; the caller saves)
local function giveRumour(W, R, C, wood)
    local h = { id = R.nextId, state = "rumoured", full = C.HERD_FULL, stock = C.HERD_FULL, givenDay = W.daysTotal, trips = 0, taken = 0, moves = 0 }
    R.nextId = R.nextId + 1
    placeHerd(W, h, wood)
    local voice = VOICES[(h.id - 1) % #VOICES + 1]
    local place = tx("in {place}", { place = woodName(wood) })
    h.heard = tx(LOG_WORDS[voice]) .. " " .. place
    R.herds[#R.herds + 1] = h
    R.given = num(R.given) + 1
    R.nextRumourDay = W.daysTotal + C.RUMOUR_GAP_DAYS
    say(R, W.daysTotal, voice, place, wood.x, wood.y)
    if not S.dryRun then API.emit("herds.rumour", { herd = h.id, place = wood.name, x = m(wood.x), y = m(wood.y), day = W.daysTotal }) end
    return h
end
local function markFound(W, R, h, who)
    h.state, h.foundDay, h.foundBy = "found", W.daysTotal, who
    -- who found them: "you", "your soldiers", "villagers" in the player's language; a villager's own name as it is
    local by = who and ((who == "you" or who == "your soldiers" or who == "villagers") and tx(who) or who) or nil
    say(R, W.daysTotal, "dd_hdlog_found", tx("in {place}", { place = woodName(h.wood) }) .. (by and (" (" .. by .. ")") or ""), h.wood.x, h.wood.y)
    if not S.dryRun then API.emit("herds.found", { herd = h.id, place = h.wood.name, by = who, x = m(h.wood.x), y = m(h.wood.y), day = W.daysTotal }) end
end
local function moveHerd(W, R, C, h, why)
    local to = pickWanderWood(W, R, C, h)
    if not to then h.moveDue = nil; h.moveWhy = "no other wood in your home region is free for it"; return false end
    local from = h.wood
    -- the hint's plain parts are kept too (hintTo), so it can be said again later in the player's language
    local part = { dir = compass(from.x, from.y, to.x, to.y), kind = to.kind, dm = to.dm }
    local hint = hintWords(part)
    placeHerd(W, h, to)
    h.state, h.moves, h.moveDue, h.moveWhy, h.hint, h.movedDay = "hidden", num(h.moves) + 1, nil, nil, hint, W.daysTotal
    h.hintTo = part
    h.heard = tx(LOG_WORDS.dd_hdlog_moved) .. " " .. hint
    say(R, W.daysTotal, "dd_hdlog_moved", hint .. (why and (" (" .. tx(why) .. ")") or ""), to.x, to.y)
    if not S.dryRun then API.emit("herds.moved", { herd = h.id, hint = hint, x = m(to.x), y = m(to.y), day = W.daysTotal }) end
    return true
end
local function leave(W, R, h)
    local wasFound = h.state == "found" or num(h.foundDay) > 0
    h.state, h.leftDay = "gone", W.daysTotal
    if wasFound then say(R, W.daysTotal, "dd_hdlog_left", tx("{place} for good", { place = woodName(h.wood) }), h.wood.x, h.wood.y)
    else note(R, W.daysTotal, "the hares in " .. h.wood.name .. " were never found, and have gone") end
    if not S.dryRun then API.emit("herds.left", { herd = h.id, place = h.wood.name, day = W.daysTotal }) end
end

-- once a game day (or for the days skipped): regrowth, the fade, wandering due, leaving
local function daily(W, R, C)
    local days = clamp(W.daysTotal - num(R.lastDay), 0, 60)
    R.lastDay = W.daysTotal
    local young, fadeT = phase(W, R, C)
    if not young and not R.fadeDay then
        R.fadeDay, fadeT = W.daysTotal, 0
        if #R.herds > 0 then note(R, W.daysTotal, "the village is no longer young: the hidden herds begin to fade") end
    end
    for _, h in ipairs(R.herds) do
        if h.state ~= "gone" then
            local grow = days * C.REGROW / math.max(1, C.REGROW_DAYS) * (1 - fadeT)
            h.stock = math.min(num(h.full), num(h.stock) + grow)
            if R.fadeDay and (fadeT >= 1 or num(h.stock) < 1) and not h.walk then leave(W, R, h)
            elseif C.WANDER and fadeT == 0 and C.WANDER_EVERY_DAYS > 0 and W.daysTotal - num(h.placedDay) >= C.WANDER_EVERY_DAYS then h.moveDue = "every " .. C.WANDER_EVERY_DAYS .. " days" end
        end
    end
    if R.lastSeason ~= nil and R.lastSeason ~= W.season and C.WANDER and C.WANDER_EVERY_DAYS <= 0 and fadeT == 0 then
        for _, h in ipairs(R.herds) do
            if h.state ~= "gone" and W.daysTotal - num(h.placedDay) >= C.MIN_STAY_DAYS then h.moveDue = "a new season" end
        end
    end
    R.lastSeason = W.season
    S.dirty = true
end
-- each look: a rumour due, herds to move (not while someone of yours is on the way to them), building near a herd
local function plan(W, R, C)
    local young, fadeT = phase(W, R, C)
    R.nextRumourDay = R.nextRumourDay or (num(R.startDay) + C.RUMOUR_FIRST_DAYS)
    S.why = nil
    if not young or R.fadeDay then S.why = "no new rumours: the village is no longer young (" .. (W.people >= C.EARLY_PEOPLE and (W.people .. " people") or "its first year is over") .. ")"
    elseif C.RUMOURS == false then S.why = "no new rumours: switched off (RUMOURS); the herds already given go on"
    elseif num(R.given) >= C.MAX_HERDS then S.why = "no new rumours: all " .. C.MAX_HERDS .. " hidden herds have been given"
    elseif W.daysTotal < R.nextRumourDay then S.why = "the next rumour comes about day " .. R.nextRumourDay
    elseif not W.woods then S.why = "a rumour is due: waiting for the look at the woods"
    else
        local wood = pickRumourWood(W, R, C)
        if wood then giveRumour(W, R, C, wood) else S.why = "a rumour is due, but no wood in your home region qualifies (" .. C.NEAR_MIN_M .. "-" .. C.NEAR_MAX_M .. " m out, " .. C.CLEAR_BUILDINGS_M .. " m from buildings)" end
    end
    if W.woods and fadeT == 0 then
        for _, h in ipairs(R.herds) do
            if h.state ~= "gone" and h.wood and not h.moveDue then
                for _, b in ipairs(W.buildings or {}) do
                    if d2(h.wood.x, h.wood.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 50) ^ 2 then h.moveDue = "scared off by building"; break end
                end
            end
            if h.moveDue and not h.walk then moveHerd(W, R, C, h, h.moveDue ~= "a new season" and h.moveDue or nil) end
        end
    end
end

-- ---------------------------------------------------------------- who of the player's is near each wood
-- { [i] = who } for spots { { x, y } }: you in visit mode, your soldiers (commanded squads), or a villager of the home
-- region (at work, or sent to look). Positions from realPos. regions: the regions whose villagers count (objects of
-- this look); left out: the home region only, as the rumoured woods have it.
local function explorersAt(W, spots, rcm, regions)
    local found = {}
    if #spots == 0 then return found end
    local R2 = rcm ^ 2
    local function mark(x, y, who)
        for i, s in ipairs(spots) do if not found[i] and d2(x, y, s.x, s.y) < R2 then found[i] = who end end
    end
    local me = W.me
    pcall(function()      -- the player walking about in visit mode: the controller holds another pawn
        local pc = FindFirstOf("PlayerController")
        local p = valid(pc) and pc.Pawn or nil
        if valid(p) and p:GetFullName() ~= W.meName then local v = unitPos(p); if v then mark(v.x, v.y, "you") end end
    end)
    pcall(function()      -- the player's squads (retinue, militia, hired companies) with men out
        local sc = FindFirstOf("SquadComponent")
        if not valid(sc) then return end
        local cs = me.commandedSquads
        for i = 1, #cs do
            local h = { Value = num(cs[i].Value) }
            if sc:IsValidSquad(h) and num(sc:GetSquadUnitCount(h)) > 0 then
                local s = sc:GetSquad(h)
                local wc = s.WeightedCenter
                mark(num(wc.X), num(wc.Y), "your soldiers")
                local arr = s.unitArr
                for k = 1, math.min(#arr, 4) do
                    local u = arr[k]:get()
                    if isA(u, UNIT_PATH) then local v = unitPos(u); if v then mark(v.x, v.y, "your soldiers") end end
                end
            end
        end
    end)
    for _, reg in ipairs(regions or { W.region }) do
    pcall(function()      -- the villagers of the home region (or of each region handed in)
        local wf = reg.workerFamilies
        for i = 1, #wf do
            pcall(function()
                local mm = wf[i].familyMembers
                for j = 1, #mm do
                    local u = mm[j]
                    if isA(u, UNIT_PATH) then
                        local v = unitPos(u)
                        if v then
                            for k, s in ipairs(spots) do
                                if not found[k] and d2(v.x, v.y, s.x, s.y) < R2 then
                                    local nm = "villagers"
                                    pcall(function() nm = u.DisplayName:ToString() end)
                                    found[k] = nm
                                end
                            end
                        end
                    end
                end
            end)
        end
    end)
    end
    return found
end
local function exploreLook(W, R, C, dt)
    local spots, idx = {}, {}
    for _, h in ipairs(R.herds) do if unfound(h) and h.wood then spots[#spots + 1] = { x = h.wood.x, y = h.wood.y }; idx[#spots] = h end end
    if #spots == 0 then return end
    local who = explorersAt(W, spots, C.EXPLORE_RADIUS_M * 100)
    for j, h in ipairs(idx) do
        if who[j] then
            h.presence = num(h.presence) + math.min(dt, 10)
            h.lastWho = who[j]
            if h.presence >= C.EXPLORE_SECONDS then markFound(W, R, h, who[j]) end
            S.dirty = true
        end
    end
end

-- ---------------------------------------------------------------- the game's own herds, unmarked until found
-- The second way (the head of the file; PROVEN.look / hide / show; MARK). Nothing is made, moved or removed.
--
-- Records, per map, beside the hidden herds' own: R.real = { nodes = { { key ("n@x,y", metres), x, y, z (cm), region
-- (its name), state, seenDay, sinceDay, foundDay, foundBy, presence, lastWho, why } } }.
--   state "hidden": no marks until found;  "found": someone was there, or a hunting camp came;  "known": never
--   unmarked (it was on the map when the plugin first looked at this game, or a rule keeps it there).
-- R.real is made only when the way runs: a game played without it has none, and the hidden herds' records (R.herds)
-- are not touched by any of this.
--
-- Which wild herds may go unmarked (RW.mayHide), and why:
--   * never one in another lord's land: the player cannot hunt there, and the lord's own camp works it;
--   * never one a hunting camp could work: a camp (anyone's, finished or still a building site) in the herd's region,
--     or within CAMP_REACH_CM of it. The game sends hunters to the herd of the camp's region whether the player sees
--     it or not, so the marks come back the moment a camp is placed, at the next look (REAL_LOOK_S at most);
--   * the home region always keeps its nearest herd on the map, unless HIDE_HOME_HERD says otherwise: a new village
--     with no food animal in sight in its first year is the complaint this plugin was written against;
--   * only in a NEW game (the plugin's first look falls within NEW_GAME_DAYS of its start): in a game under way the
--     player has seen every mark already, and taking one away would only confuse.
-- So what goes unmarked is: the herds of unclaimed land and of the player's further regions, and (with the setting)
-- the home region's own. AI lords are not touched: a lord does not read marks, and no herd of a lord's is unmarked.
--
-- Found: the rumoured woods' own rule, on the herd's place: EXPLORE_SECONDS within EXPLORE_RADIUS_M (REAL_SIGHT_CM at
-- least), by the player in visit mode, the player's squads, or a villager of ANY region of the player's (explorersAt,
-- the same reads). A hunter of a far camp who comes for one of its hares is such a villager: the herd he hunts is found.
--
-- Save and load: the game does not save a decal's flags (its record of a node has no such field), so a loaded game
-- has every mark; the records say which herds are not found yet and the next look takes those marks away again. With
-- the plugin switched off, removed, refused or resting after an error nothing takes them away: they stay. In a
-- running game stop() puts back every mark this session took (S.marks), whatever the records say.
function RW.realOn(C) return ready() and C.ENABLED == true and C.HIDE_REAL == true and not S.realHalted end
function RW.nodeKey(x, y) return "n@" .. m(x) .. "," .. m(y) end
function RW.nodeObj(path) local o = find(path); if isA(o, RW.NODE_PATH) then return o end return nil end
function RW.decalOf(node, field)
    local d
    pcall(function() d = node[field] end)
    if isA(d, RW.DECAL_PATH) then return d end
    return nil
end
-- a decal's flags as plain booleans, copied at once (full: also what the engine answers to IsVisible())
function RW.decalFlags(d, full)
    local f = {}
    pcall(function() f.visible = d.bVisible == true end)
    pcall(function() f.hiddenInGame = d.bHiddenInGame == true end)
    if full then pcall(function() f.shown = d:IsVisible() == true end) end
    return f
end
function RW.awayValue(how) return how ~= "visible" end            -- the flag's value that takes a mark away
function RW.flagOf(f, how) if how == "visible" then return f.visible end return f.hiddenInGame end
function RW.away(f, how) return RW.flagOf(f, how) == RW.awayValue(how) end
function RW.callWords(how, value)
    if how == "visible" then return "SetVisibility(" .. tostring(value) .. ", false)" end
    return "SetHiddenInGame(" .. tostring(value) .. ", false)"
end
-- One node's two decals. take = true: the marks go. take = false: each flag goes back to what `was` says (the flag's
-- ordinary value where nothing is known). A flag that already has the value is not written. Plain values back.
function RW.setMarks(node, how, take, was)
    local out = { how = how, before = {}, after = {}, wrote = 0 }
    for _, dn in ipairs(RW.DECALS) do
        local d = RW.decalOf(node, dn[2])
        if d then
            local b = RW.decalFlags(d, false)
            out.before[dn[1]] = b
            local value = RW.awayValue(how)
            if not take then
                value = nil
                if type(was) == "table" then value = was[dn[1]] end
                if value == nil then value = not RW.awayValue(how) end
            end
            if RW.flagOf(b, how) ~= nil and RW.flagOf(b, how) ~= value then
                if how == "visible" then d:SetVisibility(value, false) else d:SetHiddenInGame(value, false) end
                out.wrote = out.wrote + 1
            end
            out.after[dn[1]] = RW.decalFlags(d, false)
        end
    end
    return out
end
-- e = { path, key }: take the two marks of that node away, and remember how they were
function RW.takeMarks(e, how, test, why)
    local node = RW.nodeObj(e.path)
    if not node then return nil, "the node was not found again" end
    -- The note is made BEFORE the write, so that stop() puts the marks back even if a call fails half way.
    -- It keeps how each flag was: put back exactly so later. If both marks are away already (taken by us before this
    -- session's notes were lost) nothing is known of before, and the flag's ordinary value is put back later.
    local old = S.marks[e.path]
    local was = old and old.was or nil
    if not old then
        local seen, anyThere = {}, false
        for _, dn in ipairs(RW.DECALS) do
            local d = RW.decalOf(node, dn[2])
            if d then
                local v = RW.flagOf(RW.decalFlags(d, false), how)
                seen[dn[1]] = v
                if v ~= nil and v ~= RW.awayValue(how) then anyThere = true end
            end
        end
        if anyThere then was = seen end
    end
    S.marks[e.path] = { key = e.key, how = how, was = was, test = test or nil, at = os.time(), undone = old and old.undone or 0 }
    Bridge.log("herds: " .. RW.callWords(how, RW.awayValue(how)) .. " on the two decals of the wild herd " .. tostring(e.key) .. " (" .. tostring(why) .. ")")
    return RW.setMarks(node, how, true, nil)
end
function RW.giveMarks(path, why, how)
    local mk = S.marks[path]
    local node = RW.nodeObj(path)
    if not node then S.marks[path] = nil; return nil, "the node was not found again (the map was left, or a save was loaded: its marks are back anyway)" end
    how = mk and mk.how or how or MARK.flag
    Bridge.log("herds: " .. RW.callWords(how, not RW.awayValue(how)) .. " on the two decals of the wild herd " .. tostring(mk and mk.key or path) .. " (" .. tostring(why) .. ")")
    local r = RW.setMarks(node, how, false, mk and mk.was)
    S.marks[path] = nil
    return r
end
-- every mark this session took is put back (stop, an error, the game undoing us). Returns how many nodes.
function RW.marksBack(why)
    local paths, n = {}, 0
    for path in pairs(S.marks) do paths[#paths + 1] = path end
    for _, path in ipairs(paths) do
        local ok, r = pcall(RW.giveMarks, path, why)
        if ok and r then n = n + 1 end
        S.marks[path] = nil
    end
    return n
end

-- ---------------------------------------------------------------- what draws a herd's mark in the 3D view
-- (PROVEN.float; herds_step float_look. Reads only: nothing in this section writes. NEVER RUN. 2026-12-13.)
-- hide_once took the picture off the paper map but not the mark in the 3D view (watched in play). The header dump
-- was read for what draws that mark and what decides whether it shows. It does not settle either. What it says:
--   * A ResourceNode has nothing of its own to show or hide but the two decals: no flag, no icon, and one function
--     (onPaperMapViewChanged). The floaters of the main screen are kept by building, for buildings only.
--   * What is painted over the 3D view is painted by the HUD actor (HudCPP). It holds the pictures and a list of the
--     icons to paint (drawList: a number, a place on the screen, a size, a picture), filled by code that is not
--     reflected. Its pictures for RESOURCES are iron, stone, clay, salt, berries, mushrooms, bees, the trade point
--     and the bandit camp: none for hares or deer. Its pictures for SQUADS include a deer (squadDeer).
--   * A squad may be of the kind Wildlife (5); the game's saved record of a node carries a squad's number; and the
--     player's pawn keeps the squad icons on the screen (squadIconDrawList: place, squad), the squads it may see
--     (visibleSquads, renewed on a timer) and the squad under the mouse (hoverSquadID).
--   * One switch for all resource icons at once: the game instance's alwaysShowResourceIcons (the player's own
--     setting). It is no lever for one herd.
-- Two candidates:
--   A. the mark is the icon of the herd's SQUAD. Then the game's own sight rule for squads decides whether it shows
--      (the pawn's visibleSquads, the squad's visibleToPlayer), and no reflected call sets either: a script is handed
--      a copy of the squad, and the pawn's list is the game's to renew.
--   B. the mark is a resource icon the HUD paints from a list of nodes of its own (not reflected). Then the node's
--      actor is the only reflected thing left to hide, and what is known of another mod that hides deposit actors is
--      that their icons stayed.
-- ONE live read decides between them: with the mouse resting on the herd's mark in the 3D view,
-- float_look { part = "pawn", go = true } reads the pawn's hoverSquadID, and once more with the mouse on bare ground.
-- A number that is there only over the mark: A (then { part = "squad", squad = <it> } says whether that squad is
-- Wildlife and stands where the herd is). The same number both times: B (then { part = "icons" } says whether an
-- entry of the HUD's list sits at the herd's place on the screen, and with which picture).
-- Until that is read there is no float_hide_once and no float_show_once: no call is known that would do it.
RW.FLOAT = {
    PAWN = "/Script/ManorLords.PawnCPP", HUD = "/Script/ManorLords.HudCPP", GI = "/Script/ManorLords.MLGameInstance", TEX = "/Script/Engine.Texture",
    PC = "/Script/Engine.PlayerController", SC = "/Script/ManorLords.SquadComponent", MOST = 400, SHOWN = 40, NEAR_PX = 80, WILDLIFE = 5,
    PARTS = {
        { "pawn", "your own pawn: hoverSquadID.Value (the squad under the mouse) and how long its lists visibleSquads and squadIconDrawList are. Three numbers" },
        { "squad", "{ squad = <number> }: the copy SquadComponent:GetSquad hands out of that ONE squad: squadType (5 = Wildlife), Icon, the picture's name, visibleToPlayer, concealmentLevel, its middle, and how far that is from each wild herd. Its name is not read" },
        { "hud", "the HUD actor (HudCPP): how long its drawList is, and bShouldClearDrawList; the game instance: alwaysShowResourceIcons. Three values" },
        { "icons", "the HUD's drawList, 400 entries at most: ID, Pos, scale and the picture's name of each; and for each wild herd on the screen the entry nearest to it" },
        { "squadicons", "your pawn's squadIconDrawList, 400 entries at most: screenPos and squadID.Value of each; and for each wild herd on the screen the entry nearest to it" },
    },
}
function RW.floatPart(name) for _, p in ipairs(RW.FLOAT.PARTS) do if p[1] == name then return p end end return nil end
-- each wild herd's place on the screen now, in pixels (the controller's ProjectWorldLocationToScreen, as the cards of
-- the villager and the company camp use it): { { node, region, onScreen, sx, sy } }
function RW.floatSpots(W)
    local pc = FindFirstOf("PlayerController")
    if not isA(pc, RW.FLOAT.PC) then return {}, "the player's controller was not found: no herd's place on the screen" end
    local out = {}
    for _, n in ipairs(RW.lookNodes(W, false)) do
        local e = { node = n.key, region = n.region, onScreen = false }
        pcall(function()
            local scr = {}
            local r = pc:ProjectWorldLocationToScreen({ X = n.x, Y = n.y, Z = n.z }, scr, false)
            if r ~= false and scr.X ~= nil then e.onScreen, e.sx, e.sy = true, round(num(scr.X)), round(num(scr.Y)) end
        end)
        out[#out + 1] = e
    end
    return out
end
-- for each herd on the screen: the entry of `list` ({ x, y, ... }) nearest to it, and whether one is close by
function RW.floatNearest(spots, list, words)
    local close = 0
    for _, s in ipairs(spots) do
        if s.onScreen then
            local best, bd = nil, nil
            for _, e in ipairs(list) do
                if e.x and e.y then
                    local d = math.sqrt((e.x - s.sx) ^ 2 + (e.y - s.sy) ^ 2)
                    if not bd or d < bd then best, bd = e, d end
                end
            end
            if best then
                s.nearest, s.pixelsAway = words(best), round(bd)
                s.oneCloseBy = bd <= RW.FLOAT.NEAR_PX
                if s.oneCloseBy then close = close + 1 end
            end
        end
    end
    return close
end
-- One part of the look. Plain values back; every game object is class-checked before a field of it is read, and
-- every read stands in its own pcall. Returns the answer, or nil and why not.
function RW.floatLook(W, part, args)
    local F = RW.FLOAT
    local out = { part = part }
    if part == "pawn" then
        local me = W.me
        if not isA(me, F.PAWN) then return nil, "your pawn was not found" end
        pcall(function() local v = me.hoverSquadID.Value; if type(v) == "number" then out.squadUnderTheMouse = math.floor(v) end end)
        pcall(function() out.visibleSquads = #me.visibleSquads end)
        pcall(function() out.squadIconsOnScreen = #me.squadIconDrawList end)
        if out.squadUnderTheMouse == nil then return nil, "hoverSquadID could not be read" end
        -- (what a look saw of the number under the mouse, this session: plain numbers)
        S.floatHover = S.floatHover or {}
        local seen = false
        for _, v in ipairs(S.floatHover) do if v == out.squadUnderTheMouse then seen = true end end
        if not seen then S.floatHover[#S.floatHover + 1] = out.squadUnderTheMouse end
        out.numbersSeenThisSession = S.floatHover
        out.verdict = #S.floatHover < 2
            and "one number so far: look once with the mouse resting on the herd's mark in the 3D view and once with it on bare ground (the game may be paused)"
            or "the number under the mouse differed between looks: if it is there only while the mouse rests on the herd's mark, the mark is a SQUAD's icon (candidate A); float_look { part = \"squad\", squad = <that number>, go = true } says which squad"
        return out
    elseif part == "squad" then
        local id = tonumber(args.squad)
        if not id then return nil, "name ONE squad: { squad = <the number part pawn read under the mouse> }" end
        local sc = FindFirstOf("SquadComponent")
        if not isA(sc, F.SC) then return nil, "the squad component was not found" end
        local h = { Value = math.floor(id) }
        out.squad = h.Value
        local okV, isSquad = pcall(function() return sc:IsValidSquad(h) == true end)
        out.aSquad = okV and isSquad
        if not out.aSquad then out.verdict = "the game knows no squad of that number: it was no squad under the mouse"; return out end
        local okS, s = pcall(function() return sc:GetSquad(h) end)
        if not (okS and s) then return nil, "the squad could not be read" end
        pcall(function() out.squadType = math.floor(num(s.squadType)) end)
        pcall(function() out.icon = math.floor(num(s.Icon)) end)
        pcall(function() local t = s.iconTexture; if isA(t, F.TEX) then out.picture = t:GetFName():ToString() end end)
        pcall(function() out.visibleToPlayer = s.visibleToPlayer == true end)
        pcall(function() out.concealmentLevel = math.floor(num(s.concealmentLevel)) end)
        pcall(function() out.units = math.floor(num(sc:GetSquadUnitCount(h))) end)
        local cx, cy
        pcall(function() local wc = s.WeightedCenter; cx, cy = num(wc.X), num(wc.Y) end)
        out.wildlife = out.squadType == F.WILDLIFE
        if cx then
            out.middle = { x = m(cx), y = m(cy) }
            local best, bd = nil, nil
            for _, n in ipairs(RW.lookNodes(W, false)) do
                local d = math.sqrt(d2(cx, cy, n.x, n.y))
                if not bd or d < bd then best, bd = n, d end
            end
            if best then out.nearestHerd, out.metresFromIt = best.key, m(bd) end
        end
        out.verdict = out.wildlife and ("a Wildlife squad" .. (out.nearestHerd and (", " .. out.metresFromIt .. " m from the wild herd " .. out.nearestHerd) or "")
                .. ": if the mouse rested on that herd's mark, the mark is this squad's icon (candidate A). The game's own sight rule decides whether it shows; no reflected call sets it")
            or ("a squad of kind " .. tostring(out.squadType) .. ", not Wildlife: this was not a herd's mark")
        return out
    end
    local list = {}
    if part == "hud" or part == "icons" then
        local hud = FindFirstOf("HudCPP")
        if not isA(hud, F.HUD) then return nil, "the HUD actor was not found" end
        local n
        pcall(function() n = #hud.drawList end)
        if n == nil then return nil, "the HUD's drawList could not be read" end
        out.iconsInTheHudList = n
        if part == "hud" then
            pcall(function() out.listIsClearedEachFrame = hud.bShouldClearDrawList == true end)
            local gi = FindFirstOf("MLGameInstance")
            if isA(gi, F.GI) then pcall(function() out.alwaysShowResourceIcons = gi.alwaysShowResourceIcons == true end) end
            out.verdict = n == 0 and "the HUD's list is empty at this moment: it is filled and emptied within a frame, or nothing is on the screen. Look again with a herd's mark in view; if it stays empty, part icons can say nothing and only part pawn decides"
                or (n .. " icons in the HUD's list: float_look { part = \"icons\", go = true } says which sits at a herd's place")
            return out
        end
        local pictures, ids = {}, {}
        for i = 1, math.min(n, F.MOST) do
            local e = { i = i }
            pcall(function()
                local it = hud.drawList[i]
                e.id = math.floor(num(it.ID))
                local p = it.Pos
                e.x, e.y = round(num(p.X)), round(num(p.Y))
                e.scale = math.floor(num(it.scale) * 100 + 0.5) / 100
            end)
            pcall(function() local t = hud.drawList[i].Texture; if isA(t, F.TEX) then e.picture = t:GetFName():ToString() end end)
            local pk = e.picture or "(none)"
            pictures[pk] = (pictures[pk] or 0) + 1
            if e.id then ids[tostring(e.id)] = (ids[tostring(e.id)] or 0) + 1 end
            list[#list + 1] = e
        end
        out.byPicture, out.byId = pictures, ids
    elseif part == "squadicons" then
        local me = W.me
        if not isA(me, F.PAWN) then return nil, "your pawn was not found" end
        local n
        pcall(function() n = #me.squadIconDrawList end)
        if n == nil then return nil, "the pawn's squadIconDrawList could not be read" end
        out.squadIconsOnScreen = n
        for i = 1, math.min(n, F.MOST) do
            local e = { i = i }
            pcall(function()
                local it = me.squadIconDrawList[i]
                local p = it.screenPos
                e.x, e.y = round(num(p.X)), round(num(p.Y))
                e.squad = math.floor(num(it.squadID.Value))
            end)
            list[#list + 1] = e
        end
    else
        return nil, "no such part"
    end
    local spots, why = RW.floatSpots(W)
    out.herds, out.note = spots, why
    local close = RW.floatNearest(spots, list, function(e)
        if part == "icons" then return { id = e.id, picture = e.picture, scale = e.scale, x = e.x, y = e.y } end
        return { squad = e.squad, x = e.x, y = e.y }
    end)
    local onScreen = 0
    for _, s in ipairs(spots) do if s.onScreen then onScreen = onScreen + 1 end end
    out.herdsOnScreen, out.herdsWithOneCloseBy = onScreen, close
    out.entries = {}
    for i = 1, math.min(#list, args.all == true and F.MOST or F.SHOWN) do out.entries[i] = list[i] end
    if #list > #out.entries then out.entriesLeftOut = #list - #out.entries end
    local what = part == "icons" and "an icon of the HUD's list" or "a squad icon"
    out.verdict = onScreen == 0 and "no wild herd is on the screen: turn the view until a herd's mark shows, and look again"
        or (#list == 0 and ("the list is empty at this moment while " .. onScreen .. " herd(s) are on the screen: this list does not hold the mark when a script looks, or it is not the one that draws it"))
        or (close > 0 and (close .. " of " .. onScreen .. " herd(s) on the screen have " .. what .. " within " .. F.NEAR_PX .. " pixels: see `nearest` of each"
            .. (part == "icons" and " (its picture and its number say what is drawn there)" or " (float_look { part = \"squad\", squad = <its squad> } says whether it is Wildlife)")))
        or ("not " .. what .. " is within " .. F.NEAR_PX .. " pixels of a herd on the screen (the places may be counted differently: compare `nearest` by eye)")
    return out
end
-- herds_step float_look: what it would read, or one part read once
function RW.floatStep(W, args, go, record)
    local F = RW.FLOAT
    local part = args.part == nil and "pawn" or tostring(args.part)
    local p = RW.floatPart(part)
    if not p then
        local names = {}
        for _, x in ipairs(F.PARTS) do names[#names + 1] = x[1] .. ": " .. x[2] end
        return { ok = false, error = "part is one of: pawn (the default), squad, hud, icons, squadicons", parts = names }
    end
    if not go then
        local parts = {}
        for _, x in ipairs(F.PARTS) do parts[#parts + 1] = x[1] .. ": " .. x[2] end
        return { ok = true, would = "read, and write nothing: " .. p[2] .. ". A new kind of read, never made in this game: save first",
            parts = parts, switch = "float = " .. tostring(PROVEN.float) .. ": no float_hide_once exists yet",
            candidates = { A = "the mark is the icon of the herd's squad (Wildlife): the game's sight rule for squads decides whether it shows",
                B = "the mark is a resource icon the HUD paints from its own list of nodes" },
            decides = "rest the mouse on the herd's mark in the 3D view: float_look { part = \"pawn\", go = true }; then with the mouse on bare ground, once more. A number there only over the mark: A. The same number both times: B" }
    end
    Bridge.log("herds: float_look reads " .. p[2] .. " (reads only)")
    local called, r, why = pcall(RW.floatLook, W, part, args)
    if not called then return record(false, "the read failed: " .. tostring(r)) end
    if not r then return record(false, why) end
    return record(true, r)
end

-- every hare ground of the map as plain values: { key, path, x, y, z, rich, region, regionFull, owner ("you" /
-- "another lord" / "nobody"), home, zone = { visible, hiddenInGame }, paper = { ... }, unreadable }. Also: how many
-- other nodes there are, and (full) how many nodes carry which paper-map picture.
function RW.lookNodes(W, full)
    local out, others, pictures = {}, 0, {}
    for _, n in ipairs(FindAllOf("ResourceNode") or {}) do
        pcall(function()
            if not isA(n, RW.NODE_PATH) then return end
            local name = n:GetFullName()
            if name:find("Default__", 1, true) then return end
            local paper = RW.decalOf(n, "PaperMapDecal")
            local picture = ""
            if paper then local mm = paper:GetDecalMaterial(); if valid(mm) then picture = mm:GetFName():ToString() end end
            if full then local pk = picture ~= "" and picture or "(none)"; pictures[pk] = (pictures[pk] or 0) + 1 end
            if picture:sub(1, #RW.HERD_PICTURE) ~= RW.HERD_PICTURE then others = others + 1; return end
            local l = vec(n:K2_GetActorLocation())
            local e = { key = RW.nodeKey(l.x, l.y), path = name:match("^%S+%s+(.+)$"), x = round(l.x), y = round(l.y), z = round(l.z),
                rich = picture:lower():find("rich", 1, true) ~= nil, owner = "nobody" }
            e.paper = RW.decalFlags(paper, full)
            local zone = RW.decalOf(n, "ResourceZoneDecal")
            e.zone = zone and RW.decalFlags(zone, full) or nil
            if not e.path or not e.zone or e.zone.visible == nil or e.zone.hiddenInGame == nil or e.paper.visible == nil or e.paper.hiddenInGame == nil then e.unreadable = true end
            local reg = regionAt(l.x, l.y)
            if reg then
                pcall(function()
                    e.regionFull = reg:GetFullName()
                    local own = reg.ownerPawn
                    if valid(own) then e.owner = own:GetFullName() == W.meName and "you" or "another lord" end
                end)
                pcall(function() e.region = reg.regionName:ToString() end)
            end
            e.home = e.regionFull ~= nil and e.regionFull == W.homeFull
            out[#out + 1] = e
        end)
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out, others, pictures
end
-- every hunting camp on the map (anyone's, finished or a site), with the region it stands in
function RW.campsOf(W)
    local out = {}
    for _, b in ipairs(W.buildings or {}) do
        if b.t == CAMP_TYPE then
            local c = { x = b.x, y = b.y }
            local reg = regionAt(b.x, b.y)
            if reg then pcall(function() c.regionFull = reg:GetFullName() end) end
            out[#out + 1] = c
        end
    end
    return out
end
-- May this wild herd go unmarked? Plain values in; true, or false, why, and what its record becomes ("found": a camp
-- came; "known": it stays on the map by a rule). The rules are set out at the head of this section.
function RW.mayHide(C, node, nodes, camps, cx, cy)
    if node.owner == "another lord" then return false, "it lives in another lord's land", "known" end
    if not node.regionFull then return false, "it lies in no region", "known" end
    for _, c in ipairs(camps or {}) do
        if c.regionFull ~= nil and c.regionFull == node.regionFull then return false, "a hunting camp stands in its region", "found" end
        if d2(c.x, c.y, node.x, node.y) < K.CAMP_REACH_CM ^ 2 then return false, "a hunting camp stands within " .. m(K.CAMP_REACH_CM) .. " m of it", "found" end
    end
    if node.home and C.HIDE_HOME_HERD ~= true then
        local best, bd
        for _, o in ipairs(nodes or {}) do
            if o.home then local dd = d2(o.x, o.y, num(cx), num(cy)); if not bd or dd < bd then best, bd = o, dd end end
        end
        if best == nil or best.key == node.key then return false, "your home region keeps its nearest herd on the map", "known" end
    end
    return true
end
function RW.realRecords(R, make)
    if type(R.real) ~= "table" then
        if not make then return nil end
        R.real = { nodes = {} }
        S.dirty = true
    end
    R.real.nodes = type(R.real.nodes) == "table" and R.real.nodes or {}
    return R.real
end
-- a wild herd's marks come back for good. quiet: a rule keeps it on the map (a line on the Mod page only); else it
-- was found (by = who was there, or "a hunting camp"): the hidden herds' own "found" line and event.
function RW.realShown(W, R, r, state, by, quiet)
    r.state, r.foundDay, r.foundBy, r.presence = state, W.daysTotal, by, nil
    S.dirty, S.realDue = true, true
    local place = r.region or "the woods"
    if quiet then note(R, W.daysTotal, "the wild herd in " .. place .. " keeps its marks: " .. tostring(by)); return end
    local who = (by == "you" or by == "your soldiers" or by == "villagers" or by == "a hunting camp") and tx(by) or by
    say(R, W.daysTotal, "dd_hdlog_found", tx("in {place}", { place = place }) .. " (" .. tostring(who) .. ")", r.x, r.y)
    if not S.dryRun then API.emit("herds.found", { real = true, node = r.key, place = place, by = by, x = m(r.x), y = m(r.y), day = W.daysTotal }) end
end
-- the look (every REAL_LOOK_S seconds, and at once after a find or a load): the records are brought up to date with
-- the nodes that are there, and each node's marks are put as its record wants them
function RW.realLook(W, R, C)
    local nodes = RW.lookNodes(W, false)
    S.realScanAt, S.realSeen = W.at, #nodes
    local real = RW.realRecords(R, true)
    local camps = RW.campsOf(W)
    local used = {}
    for _, n in ipairs(nodes) do
        for _, r in ipairs(real.nodes) do if not used[r] and r.key == n.key then used[r] = true; n.rec = r; break end end
    end
    -- a node with no record, and a record with no node in the same region or within MOVED_CM: the same herd, its lair
    -- moved by the game (it moves a lair away from a new building, inside the herd's own region)
    for _, n in ipairs(nodes) do
        if not n.rec then
            local best, bd
            for _, r in ipairs(real.nodes) do
                if not used[r] then
                    local dd = d2(num(r.x), num(r.y), n.x, n.y)
                    local same = dd < K.MOVED_CM ^ 2 or (r.region ~= nil and r.region == n.region)
                    if same and (not bd or dd < bd) then best, bd = r, dd end
                end
            end
            if best then
                used[best] = true
                n.rec = best
                best.key, best.x, best.y, best.z, best.presence = n.key, n.x, n.y, n.z, nil
                S.dirty = true
            end
        end
    end
    local newGame = W.daysTotal <= math.floor(num(C.NEW_GAME_DAYS))
    for _, n in ipairs(nodes) do
        local ok, why, state = RW.mayHide(C, n, nodes, camps, W.cx, W.cy)
        local r = n.rec
        if not r then
            r = { key = n.key, x = n.x, y = n.y, z = n.z, region = n.region, seenDay = W.daysTotal }
            if ok and newGame and not n.unreadable then
                r.state, r.sinceDay = "hidden", W.daysTotal
                note(R, W.daysTotal, "a wild herd in " .. tostring(n.region or "unnamed land") .. " has no marks until one of your people has been near it")
            else
                r.state = "known"
                r.why = (not ok and why) or (n.unreadable and "its marks could not be read") or "the game was already under way when the plugin first looked"
            end
            real.nodes[#real.nodes + 1] = r
            n.rec = r
            S.dirty = true
        elseif r.state == "hidden" and not ok then
            r.why = why
            RW.realShown(W, R, r, state, state == "found" and "a hunting camp" or why, state ~= "found")
        end
        if n.region and r.region ~= n.region then r.region = n.region; S.dirty = true end
    end
    -- the marks. One taken by a test step (herds_step hide_once) is left to that step.
    for _, n in ipairs(nodes) do
        local mk = S.marks[n.path]
        if not (mk and mk.test) and not n.unreadable then
            local want = n.rec.state == "hidden"
            if want and not mk then RW.takeMarks(n, MARK.flag, false, "not found yet")
            elseif not want and mk then RW.giveMarks(n.path, n.rec.state) end
        end
    end
    S.realDue = nil
end
-- After a save was loaded (reloaded() marks every note "loaded"): a noted node that is gone, or that has a mark again,
-- belongs to the map as it was before the load, and the note is dropped; one whose marks are still away is the node
-- we knew (the records were put back without a new map), and the note stays.
function RW.settleMarks()
    for path, mk in pairs(S.marks) do
        if mk.loaded then
            local node = RW.nodeObj(path)
            local back = node == nil
            if node then
                for _, dn in ipairs(RW.DECALS) do
                    local d = RW.decalOf(node, dn[2])
                    if d and not RW.away(RW.decalFlags(d, false), mk.how) then back = true end
                end
            end
            if back then S.marks[path] = nil else mk.loaded = nil end
        end
    end
end
-- every tick: is each mark we took still away? If the game put one back, the wrong flag is in use (MARK): it is taken
-- away again and counted, and after MAX_UNDONE times the way rests. False: rest now.
function RW.keepMarks()
    RW.settleMarks()
    for path, mk in pairs(S.marks) do
        if not mk.test then
            local node = RW.nodeObj(path)
            if not node then S.marks[path] = nil          -- (the map was left or loaded: its nodes are new, with their marks)
            else
                local back = false
                for _, dn in ipairs(RW.DECALS) do
                    local d = RW.decalOf(node, dn[2])
                    if d and not RW.away(RW.decalFlags(d, false), mk.how) then back = true end
                end
                if back then
                    mk.undone = num(mk.undone) + 1
                    S.realUndone = num(S.realUndone) + 1
                    if mk.undone >= K.MAX_UNDONE then
                        S.realHalted = "the game put a mark back " .. mk.undone .. " times, so the flag in use (" .. tostring(mk.how)
                            .. ") is the one the game itself moves; every mark was put back, and nothing is unmarked until the game is started again"
                        return false
                    end
                    RW.takeMarks({ path = path, key = mk.key }, mk.how, false, "the game had put it back")
                end
            end
        end
    end
    return true
end
-- How near counts for a wild herd: the rumoured woods' radius, and REAL_SIGHT_CM at least (hares are seen from farther
-- than a wood is looked round; and a hunter who comes for a hare is caught by it at his first kill).
function RW.realSight(C) return math.max(num(C.EXPLORE_RADIUS_M) * 100, K.REAL_SIGHT_CM) end
-- who of the player's is near an unmarked herd (the rumoured woods' rule, on the herd's own place)
function RW.realExplore(W, R, C, dt)
    local real = RW.realRecords(R, false)
    if not real then return end
    local spots, idx = {}, {}
    for _, r in ipairs(real.nodes) do if r.state == "hidden" then spots[#spots + 1] = { x = num(r.x), y = num(r.y) }; idx[#spots] = r end end
    if #spots == 0 then return end
    local who = explorersAt(W, spots, RW.realSight(C), W.mine)
    for j, r in ipairs(idx) do
        if who[j] then
            r.presence = num(r.presence) + math.min(dt, 10)
            r.lastWho = who[j]
            if r.presence >= C.EXPLORE_SECONDS then RW.realShown(W, R, r, "found", who[j], false) end
            S.dirty = true
        end
    end
end
function RW.realTick(W, R, C, running, dt, exploreNow)
    if not RW.keepMarks() then RW.marksBack("the way rests"); return end
    if S.realDue or not S.realScanAt or W.at < S.realScanAt or W.at - S.realScanAt >= K.REAL_LOOK_S then RW.realLook(W, R, C) end
    if running and exploreNow then
        RW.realExplore(W, R, C, dt)
        if S.realDue then RW.realLook(W, R, C) end            -- found just now: its marks come back in this same look
    end
end
function RW.realTrouble(err)
    S.realErr = tostring(err)
    S.realErrs = num(S.realErrs) + 1
    if S.realErrs >= K.MAX_ERRORS then
        S.realHalted = "an error " .. S.realErrs .. " times in a row (" .. S.realErr .. "); every mark was put back, and nothing is unmarked until the game is started again"
        pcall(RW.marksBack, "an error")
    end
end
function RW.realHiddenLeft(R)
    local real = RW.realRecords(R, false)
    if not real then return false end
    for _, r in ipairs(real.nodes) do if r.state == "hidden" then return true end end
    return false
end

-- ---------------------------------------------------------------- the walker (shape of companies' deliveries.lua)
-- A walk: { kind = "trip" | "look", herd, key (the unit's path, this session only), name, fam, session, legs = { { x, y,
-- z, near, what } }, li, legSince, prog, progD, best, sends, stuck, at, carried, yield, noGoods, camp }. Plain values.
-- (Read from the decompiled game code on 2026-12-13, knowledge/game/inside-settask.md, untested live: ID is -1, a
-- work-slot number for field work only; a task to (0, 0, 0) is ended by the game at once, so sendLeg gives none
-- there; no label is set by these walks, and one would have to be set AFTER setTask, which clears it.)
local function goTask(x, y, z)
    local function point() return { Pos = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 }, floor = 0, Rotation = { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 } } end
    return { Type = T_GOTO, TargetLocation = point(), finalLocation = point(), targetEntityLocation = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
end
local function unitOf(wk)
    if wk.session ~= S.session then return nil end
    local u = find(wk.key)
    if not isA(u, UNIT_PATH) then return nil end
    local ok, same = pcall(function() return u.dead ~= true and u.DisplayName:ToString() == wk.name and math.floor(num(u.workerFamilyID)) == wk.fam end)
    if ok and same then return u end
    return nil
end
local function readUnit(u)
    local out = nil
    pcall(function()
        local ts = u.Tasks
        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
        local p = u.realPos
        out = { task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
        if task == T_GOTO then local f = ts[1].finalLocation.Pos; out.gx, out.gy = num(f.X), num(f.Y) end
    end)
    return out
end
local function sendLeg(u, wk, first)
    local leg = wk.legs[wk.li]
    wk.sends, wk.at = num(wk.sends) + 1, os.time()
    if first then Bridge.log("herds: setTask(GoToLocation " .. m(leg.x) .. "," .. m(leg.y) .. ") for " .. tostring(wk.name) .. " (" .. wk.kind .. ", " .. tostring(leg.what) .. ")") end
    -- (never to a place that reads as (0, 0, 0): counted as an order that failed, so the caps on orders still end it)
    local nowhere = num(leg.x) == 0 and num(leg.y) == 0 and num(leg.z) == 0
    local ok = not nowhere and pcall(function() u:setTask(goTask(leg.x, leg.y, leg.z)) end)
    if not ok then wk.failed = num(wk.failed) + 1 end
    return ok == true
end
if Bridge.TESTKIT then S.kit = { sendLeg = sendLeg, goTask = goTask } end   -- (the desk tests of tools\testkit)
local function beginLeg(W, u, wk)
    wk.legSince, wk.prog, wk.progD, wk.best, wk.sends, wk.stuck = W.clock, W.clock, nil, nil, 0, 0
    -- the leg's time limit grows with its length: a hunter covers about 58 m a game day (measured 2026-12-06), so the
    -- flat 4 days gave up a 400 m walk that was going well. Being stuck is caught sooner by STUCK_DAYS.
    wk.legLimit = K.LEG_DAYS
    local p = readUnit(u)
    local leg = wk.legs[wk.li]
    if p and leg then wk.legLimit = math.max(K.LEG_DAYS, K.LEG_DAYS + dist(p.x, p.y, leg.x, leg.y) / 100 / K.PACE_M_DAY) end
    return sendLeg(u, wk, true)
end

-- Small Game into the home granary (the companies' way: storeFor, addToInventory). Returns n put in, and where or why.
local function granaryOf(W)
    local found
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if not found then
            pcall(function()
                if not isA(b, BUILDING_PATH) or not GRANARY[math.floor(num(b.Data.bType))] then return end
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == W.meName) then return end
                if b.Data.constructed == false then return end
                local reg = b.Region
                if not (valid(reg) and reg:GetFullName() == W.homeFull) then return end
                found = b
            end)
        end
    end
    return found
end
local function stock(W)
    local ok, v = pcall(function() return tonumber(W.region:getStockOfGood(SMALL_GAME, false, false)) end)
    return ok and num(v) or nil
end
local function give(W, n)
    n = math.floor(num(n))
    if n <= 0 then return 0, "nothing to give" end
    local g = granaryOf(W)
    if not g then return 0, "no finished granary of yours in the home region" end
    local before = stock(W)
    Bridge.log("herds: addToInventory(" .. SMALL_GAME .. ", " .. n .. ") at a granary")
    local ok, err = pcall(function() g:addToInventory({ Type = SMALL_GAME, amt = n }) end)
    if not ok then return 0, "addToInventory failed: " .. tostring(err) end
    return n, "the granary (Small Game in the stores " .. tostring(before) .. " -> " .. tostring(stock(W)) .. ")"
end
-- what a trip brought home: into the granary once giving is proven, else kept in the larder record
local function bringIn(W, R, wk, n, how)
    if n <= 0 then return end
    local h = herdById(R, wk.herd)
    local place = (h and h.wood) and h.wood.name or "the woods"
    if wk.noGoods then
        place = woodName(h and h.wood)                 -- this line is said in the player's language
        note(R, W.daysTotal, tx("{who} came back from {place}{how}; {n} Small Game would go into the granary (a test trip: no goods, and the herd keeps its hares)",
            { who = wk.name, place = place, how = how, n = n }))
        return
    end
    if PROVEN.give then
        local put, where = give(W, n)
        if put > 0 then R.broughtIn = num(R.broughtIn) + put; note(R, W.daysTotal, wk.name .. " brought " .. put .. " Small Game from " .. place .. how .. " into " .. where); return end
        R.larder = num(R.larder) + n
        note(R, W.daysTotal, wk.name .. " brought " .. n .. " Small Game from " .. place .. how .. "; kept for now: " .. tostring(where))
        return
    end
    R.larder = num(R.larder) + n
    note(R, W.daysTotal, wk.name .. " brought " .. n .. " Small Game from " .. place .. how .. "; kept in the records (giving goods is not switched on yet)")
end

local function endWalk(W, R, wk, why)
    wk.done, wk.why, wk.endDay = true, why, W.daysTotal
    local h = herdById(R, wk.herd)
    if h then h.walk = nil end
    if wk.kind == "trip" then
        if h and not wk.noGoods then h.lastTripEnd = W.clock end          -- a test trip does not start the hunters' rest
        if num(wk.carried) > 0 then bringIn(W, R, wk, wk.carried, " (" .. why .. ", it came in at once)"); wk.carried = 0
        else note(R, W.daysTotal, "the hunting trip to " .. (h and herdLine(h) or "the woods") .. " was given up: " .. tostring(wk.name) .. " " .. why) end
    else
        note(R, W.daysTotal, tostring(wk.name) .. " stopped looking round " .. (h and herdLine(h) or "the woods") .. ": " .. why)
    end
    S.dirty = true
end
local function nextLeg(W, R, wk, u)
    local h = herdById(R, wk.herd)
    local leg = wk.legs[wk.li]
    local nxt = wk.legs[wk.li + 1]
    -- the last point in the wood: the hunt is done, what was caught leaves the herd now
    -- (a test trip, noGoods, brings nothing in, so it takes nothing: the herd keeps its hares and its count of trips)
    if wk.kind == "trip" and leg.what == "wood" and nxt and nxt.what == "camp" and h then
        local C = cfg()
        local young, fadeT = phase(W, R, C)
        local n = tripYield(C, h, young, fadeT)
        n = math.max(0, math.min(n, num(wk.yield)))
        if not wk.noGoods then
            h.stock = num(h.stock) - n
            h.taken, h.trips = num(h.taken) + n, num(h.trips) + 1
        end
        wk.carried = n
    end
    if not nxt then
        wk.done, wk.endDay = true, W.daysTotal
        if h then h.walk = nil end
        if wk.kind == "trip" then
            if h and not wk.noGoods then h.lastTripEnd = W.clock end
            bringIn(W, R, wk, num(wk.carried), "")
            wk.carried = 0
            if not S.dryRun then API.emit("herds.trip", { herd = wk.herd, by = wk.name, day = W.daysTotal }) end
        else
            note(R, W.daysTotal, tostring(wk.name) .. " has looked round " .. (h and herdLine(h) or "the woods"))
        end
        S.dirty = true
        return
    end
    wk.li = wk.li + 1
    if not beginLeg(W, u, wk) then endWalk(W, R, wk, "could not be sent on") end
end
local function stepWalk(W, R, wk)
    local hh = herdById(R, wk.herd)
    if wk.kind == "look" and not (hh and unfound(hh)) then          -- found (or gone) meanwhile: nothing more to look for
        wk.done, wk.why, wk.endDay = true, "the herd was found", W.daysTotal
        if hh then hh.walk = nil end
        return
    end
    local u = unitOf(wk)
    if not u then return endWalk(W, R, wk, wk.session ~= S.session and "was on the way when a save was loaded" or "could not be found (dead, or gone)") end
    local p = readUnit(u)
    if not p then return endWalk(W, R, wk, "could not be read") end
    local leg = wk.legs[wk.li]
    local near = num(leg.near)
    local d = dist(p.x, p.y, leg.x, leg.y) / 100
    local arrived = d <= near
    if wk.best == nil or d < wk.best then wk.best = d end
    local ours = p.task == T_GOTO and p.gx ~= nil and dist(p.gx, p.gy, leg.x, leg.y) < 150
    -- the game gave them other work right at the place (it may, the moment a walk ends): arrived
    if not arrived and not ours and wk.best <= near * K.TOOK_NEAR then arrived = true end
    if arrived then return nextLeg(W, R, wk, u) end
    if W.clock - num(wk.legSince) > math.max(K.LEG_DAYS, num(wk.legLimit)) then return endWalk(W, R, wk, "took too long on the way") end
    if ours then
        if wk.progD == nil or d < wk.progD - K.PROGRESS_M then wk.progD, wk.prog = d, W.clock
        elseif W.clock - num(wk.prog) > K.STUCK_DAYS then
            if num(wk.sends) >= K.MAX_SENDS or num(wk.stuck) >= K.MAX_STUCK then return endWalk(W, R, wk, "was stuck on the way") end
            wk.progD, wk.prog, wk.stuck = d, W.clock, num(wk.stuck) + 1
            sendLeg(u, wk, false)
        end
        return
    end
    if LEAVE[p.task] then wk.busy = p.task; return end       -- eating, fleeing, a fire ...: not pulled out; the leg's time runs on
    if os.time() - num(wk.at) < K.RESEND_S then return end
    if num(wk.sends) >= K.MAX_SENDS then return endWalk(W, R, wk, "kept being called away to other work") end
    wk.retasked = num(wk.retasked) + 1
    wk.progD, wk.prog = d, W.clock
    sendLeg(u, wk, false)
end

-- ---------------------------------------------------------------- who goes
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
local function walking(R, key) for _, wk in ipairs(R.walks) do if not wk.done and wk.key == key then return true end end return false end
-- one person as plain values (and the object, for this call only), or nil and why they may not go.
-- hunter: a camp's own hunter may carry his bow (stance 5) and may be taken from a hunt (task 18).
local function personOf(R, u, hunter)
    if not isA(u, UNIT_PATH) then return nil, "not a person" end
    local out, why = nil, nil
    local ok = pcall(function()
        if u.dead == true then why = "dead"; return end
        local role = math.floor(num(u.currentUnitRole))
        local ts = u.Tasks
        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
        if role ~= 0 and role ~= 1 and not (hunter and (role == 2 or role == 3) and task == T_HUNT) then why = "not a grown-up of the household"; return end
        local ar = math.floor(num(u.assignedUnitRole))
        if ar == 4 or ar == 5 then why = "a retainer or soldier (move their squad instead)"; return end
        -- a militia man at his everyday work may go: on 2026-12-06 all 24 men of a 77-person village carried a squad
        -- number (three militia squads of 16) with nobody called up, so "in a squad" left no hunter at all. A man
        -- called to arms is kept out by isBeingRallied, by his role (no longer 0/1) and by his armed stance.
        if u.isBeingRallied == true then why = "being called to arms (move the squad instead)"; return end
        local stance = math.floor(num(u.locomotionStance))
        if BAD_STANCE[stance] and not (hunter and stance == BOW_STANCE) then why = "armed, or with a cart"; return end
        if #u.Inventory > 0 then why = "carrying goods"; return end
        if LEAVE[task] then why = "busy (eating, warming up, fleeing or going home)"; return end
        if not (FREE[task] or task == T_GOTO or (hunter and task == T_HUNT) or (not hunter and (OUTDOOR[task] or task == T_HUNT))) then why = "busy at work (task " .. task .. ")"; return end
        local key = pathOf(u)
        if not key then why = "no name"; return end
        if heldElsewhere(key, u) then why = "held by another feature"; return end
        if walking(R, key) then why = "already walking for the herds"; return end
        local p = u.realPos
        out = { obj = u, key = key, name = u.DisplayName:ToString(), fam = math.floor(num(u.workerFamilyID)), task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
    end)
    if not ok then return nil, "could not be read" end
    return out, why
end
-- the camp's people who could go now, free ones first, then the nearest to the wood. Also: how many families work there.
local function huntersFor(W, R, camp, wood)
    local C = cfg()
    local out, fams = {}, 0
    local wf = W.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local a = f.assignedTo
            if not (isA(a, BUILDING_PATH) and a:GetFullName() == camp.full) then return end
            fams = fams + 1
            local sick = false
            pcall(function() local cs = f.ConsumptionStatus; sick = num(cs.sickness) > 0 or num(cs.injured) > 0 end)
            if sick then return end
            local mm = f.familyMembers
            for j = 1, #mm do
                local p = personOf(R, mm[j], true)
                if p then p.free = FREE[p.task] and 0 or 1; p.d = dist(p.x, p.y, wood.x, wood.y); out[#out + 1] = p end
            end
        end)
    end
    -- no family at the camp: any free grown-up of the home region, only if the setting allows it
    if fams == 0 and not C.CAMP_FAMILY_ONLY then
        for i = 1, #wf do
            pcall(function()
                local mm = wf[i].familyMembers
                for j = 1, #mm do
                    local p = personOf(R, mm[j], false)
                    if p and FREE[p.task] then p.free = 0; p.d = dist(p.x, p.y, wood.x, wood.y); out[#out + 1] = p end
                end
            end)
        end
    end
    table.sort(out, function(a, b) if a.free ~= b.free then return a.free < b.free end return a.d < b.d end)
    return out, fams
end
-- the nearest finished hunting camp of the HOME region (its families are the ones huntersFor looks at)
local function campFor(W, wood)
    local best, bd
    for _, c in ipairs(W.camps or {}) do
        if c.home then local dd = dist(c.x, c.y, wood.x, wood.y); if not bd or dd < bd then best, bd = c, dd end end
    end
    return best, bd
end
-- a trip for herd h now, or nil and why not. people = false: do not look for a hunter (the dry run's words)
local function tripPlan(W, R, C, h, people)
    if h.state ~= "found" then return nil, unfound(h) and "not found yet" or "gone" end
    if h.walk then return nil, "a trip is under way" end
    local gapLeft = num(h.lastTripEnd) + C.TRIP_GAP_DAYS - W.clock
    if h.lastTripEnd and gapLeft > 0 then return nil, "the hunters rest: the next trip in about " .. (math.floor(gapLeft * 10 + 0.5) / 10) .. " days" end
    local young, fadeT = phase(W, R, C)
    local n, floor, minimum = tripYield(C, h, young, fadeT)
    if n < minimum then return nil, "the herd is down to " .. math.floor(num(h.stock)) .. " of " .. num(h.full) .. "; hunting waits until it regrows to " .. (floor + minimum) .. " (a trip must bring at least " .. minimum .. ")" end
    local camp, cd = campFor(W, h.wood)
    if not camp then return nil, "you have no finished hunting camp in your home region: the herd waits" end
    if cd > C.TRIP_MAX_M * 100 then return nil, "your nearest hunting camp in the home region is " .. m(cd) .. " m from the wood (more than " .. C.TRIP_MAX_M .. " m): the herd waits" end
    local legs = {}
    local pts = h.wood.points or { { x = h.wood.x, y = h.wood.y, z = h.wood.z } }
    local stay = clamp(C.STAY_POINTS + (num(h.trips) % 2), 2, 4)
    for i = 1, stay do local p = pts[(i - 1) % #pts + 1]; legs[#legs + 1] = { x = p.x, y = p.y, z = p.z, near = K.ARRIVE_M, what = "wood" } end
    local L = math.max(1, dist(camp.x, camp.y, h.wood.x, h.wood.y))
    local bx, by = camp.x + (h.wood.x - camp.x) * K.CAMP_SIDE_CM / L, camp.y + (h.wood.y - camp.y) * K.CAMP_SIDE_CM / L
    legs[#legs + 1] = { x = round(bx), y = round(by), z = round(camp.z), near = K.CAMP_NEAR_M, what = "camp" }
    local plan = { herd = h.id, yield = n, camp = camp, campM = m(cd), legs = legs }
    if people == false then return plan end
    local cands, fams = huntersFor(W, R, camp, h.wood)
    plan.families = fams
    if #cands == 0 then
        if fams == 0 then return nil, "the hunting camp has no family working there" .. (C.CAMP_FAMILY_ONLY and "" or ", and nobody else is free") end
        return nil, "nobody of the hunting camp is free just now"
    end
    plan.hunter = cands[1]
    return plan
end
local function startWalk(W, R, kind, h, who, legs, extra)
    local wk = { kind = kind, herd = h.id, key = who.key, name = who.name, fam = who.fam, session = S.session, legs = legs, li = 1, startDay = W.daysTotal }
    for k, v in pairs(extra or {}) do wk[k] = v end
    if not beginLeg(W, who.obj, wk) then return nil, "the walk order failed" end
    R.walks[#R.walks + 1] = wk
    h.walk = kind
    S.dirty = true
    return wk
end
local function startTrip(W, R, plan, noGoods)
    local h = herdById(R, plan.herd)
    local wk, why = startWalk(W, R, "trip", h, plan.hunter, plan.legs, { yield = plan.yield, camp = plan.camp.path, noGoods = noGoods or nil })
    if wk then note(R, W.daysTotal, plan.hunter.name .. " sets off from the hunting camp for " .. herdLine(h) .. (noGoods and " (a test trip)" or "")) end
    return wk, why
end
-- the legs of a look: the wood's points, twice round (time enough within 40 m for the find)
local function lookLegs(h)
    local legs = {}
    local pts = h.wood.points or { { x = h.wood.x, y = h.wood.y, z = h.wood.z } }
    for i = 1, 2 * #pts do local p = pts[(i - 1) % #pts + 1]; legs[#legs + 1] = { x = p.x, y = p.y, z = p.z, near = K.ARRIVE_M, what = "wood" } end
    return legs
end

-- ---------------------------------------------------------------- the tick (every 3 s, on the game thread)
local function tick()
    local C = cfg()
    if not C.ENABLED then S.state = "switched off"; return end
    -- a finished game (the herds have faded and gone, nothing owed, no walk): looked at once a minute only
    if S.quietUntil and os.clock() < S.quietUntil then return end
    local t0 = os.clock()
    CLS = {}
    local w = world()
    if not w then S.state = "no game"; return end
    if S.levelKey ~= w.level then S.levelKey = w.level; S.slow, S.rivers, S.survey, S.woods = nil, nil, nil, nil; S.realScanAt = nil end
    local dt = S.lastTick and math.min(10, w.at - S.lastTick) or 3
    S.lastTick = w.at
    local running = S.lastClock ~= nil and w.clock > S.lastClock          -- the game's clock moved: not paused
    S.lastClock, S.paused = w.clock, not running
    -- slow reads: buildings once a minute, rivers once per map
    if not S.slow or w.at - S.slow.at > 60 then
        local slow = { at = w.at, meName = w.meName, homeFull = w.homeFull }
        lookBuildings(slow)
        S.slow = slow
    end
    if not S.rivers then S.rivers = lookRivers() end
    local W = w
    W.buildings, W.camps, W.granaries, W.cx, W.cy, W.rivers, W.ground = S.slow.buildings, S.slow.camps, S.slow.granaries, S.slow.cx, S.slow.cy, S.rivers, ground
    if not W.cx then S.state = "no village yet"; return end
    local R = rec(w.level, w.daysTotal)
    if w.daysTotal + 2 < num(R.startDay) then          -- the calendar is before the records began: another game on this map
        local d = data(); d.games[w.level] = fresh(w.daysTotal); R = d.games[w.level]; S.dirty = true
        S.woods, S.woodsDay, S.survey = nil, nil, nil
        note(R, w.daysTotal, "a new game on " .. w.level .. ": the hidden herds' records start afresh")
    end
    R.homeName = W.homeName
    -- the woods: looked at in pieces; again every SURVEY_DAYS days (the village grows)
    -- (a calendar before the survey's day means another game or an older save: the woods are looked at again)
    -- (not once the fade has begun: woods are wanted only for a new rumour and for a move, and neither comes then)
    if not R.fadeDay and not S.survey and (not S.woods or W.daysTotal < num(S.woodsDay) or W.daysTotal - num(S.woodsDay) >= C.SURVEY_DAYS) then startSurvey(W) end
    if S.survey and surveyStep(W, 4) then
        S.woods, S.woodsRejected, S.woodsDay, S.woodsMs = S.survey.woods, S.survey.rejected, S.survey.day, round((os.clock() - S.survey.at) * 1000)
        S.survey = nil
    end
    W.woods = S.woods
    if R.lastDay ~= W.daysTotal then daily(W, R, C) end
    if running then plan(W, R, C) end
    -- explorers, every other tick, while the game runs
    S.exploreTick = (S.exploreTick or 0) + 1
    if running and S.exploreTick % 2 == 0 then exploreLook(W, R, C, dt * 2) end
    -- the game's own herds, unmarked until found: nothing of it runs until its three switches are proven (RW.realOn)
    if RW.realOn(C) then
        local ok, err = pcall(RW.realTick, W, R, C, running, dt * 2, S.exploreTick % 2 == 0)
        if ok then S.realErrs = 0 else RW.realTrouble(err) end
    end
    -- walks under way (and those a load left behind)
    if running then
        for _, wk in ipairs(R.walks) do
            if not wk.done then
                local ok, err = pcall(stepWalk, W, R, wk)
                if not ok then wk.error = tostring(err); endWalk(W, R, wk, "an error: " .. tostring(err)) end
            end
        end
    end
    local keep = {}
    for _, wk in ipairs(R.walks) do if not wk.done or W.daysTotal - num(wk.endDay) <= 5 then keep[#keep + 1] = wk end end
    R.walks = keep
    -- new trips, one at a time per herd (the camp's people are looked at every SCAN_GAP_S seconds at most)
    S.tripWhy = S.tripWhy or {}
    S.huntScanAt = S.huntScanAt or {}
    -- A trip takes its catch from the herd, so it goes only once the catch can reach the granary too: with walking
    -- proven but giving not, no trip starts (the hares would be taken for nothing).
    local auto = C.HUNT_TRIPS and PROVEN.walk and PROVEN.give
    for _, h in ipairs(R.herds) do
        if h.state == "found" and not h.walk then
            if auto and running then
                if os.clock() - num(S.huntScanAt[h.id]) >= K.SCAN_GAP_S then
                    S.huntScanAt[h.id] = os.clock()
                    local p, why = tripPlan(W, R, C, h, true)
                    if p then
                        local wk, why2 = startTrip(W, R, p, nil)
                        why = wk and nil or why2
                    end
                    S.tripWhy[h.id] = why
                end
            elseif not auto then
                local p, why = tripPlan(W, R, C, h, false)
                if p then why = "a trip could go now (" .. p.yield .. " Small Game), but hunting trips are " .. ((PROVEN.walk and PROVEN.give) and "switched off (HUNT_TRIPS)" or "not switched on yet (test steps walk and give)") end
                S.tripWhy[h.id] = why
            end
        elseif S.tripWhy then S.tripWhy[h.id] = nil end
    end
    -- what the records kept while giving goods was off goes in once it is on
    if PROVEN.give and num(R.larder) > 0 and running then
        local put, where = give(W, R.larder)
        if put > 0 then R.broughtIn = num(R.broughtIn) + put; note(R, W.daysTotal, put .. " Small Game kept from earlier trips went into " .. where); R.larder = 0 end
    end
    S.W = { day = W.daysTotal, clock = math.floor(W.clock * 100) / 100, people = W.people, home = W.homeName, village = m(W.cx) .. "," .. m(W.cy), level = W.level,
        camps = #W.camps, granaries = W.granaries, paused = S.paused or nil }
    S.state = "running"
    S.tickMs = math.floor((os.clock() - t0) * 10000) / 10
    saveSoon(false)
    local busy = not R.fadeDay or num(R.larder) > 0 or #R.walks > 0 or S.dirty
    if not busy then for _, h in ipairs(R.herds) do if h.state ~= "gone" then busy = true; break end end end
    if not busy and RW.realOn(C) and (RW.realHiddenLeft(R) or next(S.marks) ~= nil) then busy = true end     -- an unmarked herd waits to be found
    S.quietUntil = (not busy) and (os.clock() + 60) or nil
end

-- ---------------------------------------------------------------- commands
local function openList(R)
    local out = {}
    for _, h in ipairs(R.herds) do
        if unfound(h) and h.wood then
            out[#out + 1] = { herd = h.id, state = h.state, wood = h.wood.name, x = m(h.wood.x), y = m(h.wood.y), heard = h.heard,
                secondsThere = round(num(h.presence)), needed = cfg().EXPLORE_SECONDS }
        end
    end
    return out
end
local function herdLines(W, R, C)
    local out = {}
    for _, h in ipairs(R.herds) do
        local e = { herd = h.id, state = h.state, wood = h.wood and h.wood.name, at = h.wood and (m(h.wood.x) .. "," .. m(h.wood.y)) or nil,
            hares = math.floor(num(h.stock) * 10) / 10, full = h.full, trips = h.trips, taken = h.taken, rumourDay = h.givenDay, foundDay = h.foundDay,
            foundBy = h.foundBy, moves = h.moves, hint = h.hint, moveDue = h.moveDue, moveProblem = h.moveWhy, leftDay = h.leftDay, walk = h.walk }
        if h.state == "found" then e.trip = (S.tripWhy and S.tripWhy[h.id]) or (h.walk and "a trip is under way") or "a trip can go" end
        out[#out + 1] = e
    end
    return out
end
local function walkLines(R)
    local out = {}
    for _, wk in ipairs(R.walks) do
        local leg = wk.legs[wk.li]
        out[#out + 1] = { kind = wk.kind, herd = wk.herd, who = wk.name, leg = wk.li .. " of " .. #wk.legs .. " (" .. tostring(leg and leg.what) .. ")",
            sends = wk.sends, carried = wk.carried, done = wk.done, why = wk.why, test = wk.noGoods }
    end
    return out
end
local function phaseWords(W, R, C)
    local young, fadeT = phase(W, R, C)
    if young and not R.fadeDay then return "young: day " .. (W.daysTotal - num(R.startDay)) .. " of the first " .. C.YOUNG_DAYS .. ", " .. W.people .. " of " .. C.EARLY_PEOPLE .. " people" end
    return "fading since day " .. tostring(R.fadeDay) .. " (" .. round(fadeT * 100) .. "% gone)"
end

-- the game's own herds, in plain words: what is proven, what the way does or would do, what is unmarked now, the
-- records, and the last error
function RW.realStatus(R)
    local C = cfg()
    local out = { proven = { look = PROVEN.look, hide = PROVEN.hide, show = PROVEN.show }, ready = ready(), setting = C.HIDE_REAL == true,
        flagInUse = MARK.flag, lastError = S.realErr, gamePutAMarkBack = S.realUndone, nodesAtLastLook = S.realSeen }
    local missing = {}
    for _, k in ipairs({ "look", "hide", "show" }) do if PROVEN[k] ~= true then missing[#missing + 1] = k end end
    if S.realHalted then out.says = "resting: " .. tostring(S.realHalted)
    elseif #missing > 0 then
        out.says = "not switched on: not proven in play yet (" .. table.concat(missing, ", ") .. "; herds_step marks, hide_once, show_once). Every wild herd keeps its marks, and the plugin does not look at them."
    elseif not C.ENABLED then out.says = "the plugin is switched off: every wild herd keeps its marks"
    elseif not C.HIDE_REAL then out.says = "switched off (HIDE_REAL): every wild herd keeps its marks"
    else out.says = "on: wild herds that are not found yet have no circle on the ground and no picture on the paper map" end
    out.would = "In a new game (the plugin's first look within " .. tostring(C.NEW_GAME_DAYS) .. " days of its start) a wild herd in your land or in unclaimed land loses its two marks until someone of yours has spent "
        .. tostring(C.EXPLORE_SECONDS) .. " s within " .. m(RW.realSight(C)) .. " m of it. Never: a herd in another lord's land; a herd with a hunting camp in its region or within "
        .. m(K.CAMP_REACH_CM) .. " m (a camp placed later brings the marks back); your home region's nearest herd" .. (C.HIDE_HOME_HERD and " (this last rule is switched off: HIDE_HOME_HERD)" or "")
        .. ". No animal is made, moved or removed. Switching the plugin off puts every mark back; a loaded save has its marks anyway."
    out.unmarkedNow = {}
    for _, mk in pairs(S.marks) do
        out.unmarkedNow[#out.unmarkedNow + 1] = { node = mk.key, how = mk.how, by = mk.test and "a test step (show_once puts it back)" or "the plugin's rule", gamePutItBack = num(mk.undone) }
    end
    table.sort(out.unmarkedNow, function(a, b) return tostring(a.node) < tostring(b.node) end)
    local real = R and RW.realRecords(R, false) or nil
    if real then
        out.records = {}
        for _, r in ipairs(real.nodes) do
            out.records[#out.records + 1] = { node = r.key, state = r.state, region = r.region, at = m(r.x) .. "," .. m(r.y), sinceDay = r.sinceDay, foundDay = r.foundDay,
                foundBy = r.foundBy, secondsThere = r.state == "hidden" and round(num(r.presence)) or nil, needed = r.state == "hidden" and C.EXPLORE_SECONDS or nil, why = r.why }
        end
    end
    return out
end

local function cmdStatus()
    local C = cfg()
    local out = { enabled = C.ENABLED, proven = PROVEN, huntTrips = C.HUNT_TRIPS, logLines = C.LOG_LINES, state = S.state, tickMs = S.tickMs, world = S.W,
        woods = S.woods and (#S.woods .. " woods in your home region " .. C.NEAR_MIN_M .. "-" .. C.NEAR_MAX_M .. " m from the village (looked on day " .. tostring(S.woodsDay) .. ")")
            or (S.survey and ("looking at the woods: " .. S.survey.i .. " of " .. #S.survey.cands) or "not looked at yet"),
        woodsRejected = S.woodsRejected, logProblem = S.logProblem }
    if S.levelKey and S.W then
        local R = rec(S.levelKey, S.W.day)
        local W = { daysTotal = S.W.day, clock = S.W.clock, people = S.W.people }
        out.phase = phaseWords(W, R, C)
        out.nextRumour = S.why
        out.open = openList(R)
        out.herds = herdLines(W, R, C)
        out.walks = walkLines(R)
        out.larder = num(R.larder) > 0 and (R.larder .. " Small Game kept in the records, not yet in the granary") or nil
        out.broughtIn = R.broughtIn
        out.startDay = R.startDay
        out.lately = R.log
        out.wildHerds = RW.realStatus(R)
    else
        out.wildHerds = RW.realStatus(nil)
    end
    out.stepsTried = S.steps
    return out
end

-- dry: plans from the live world, reads only; the records are planned on a copy. args: { people, fresh = true (look at
-- the woods again now, ~100-300 ms) }
local function cmdDry(args)
    local C = cfg()
    CLS = {}
    local w = world()
    if not w then return { ok = false, error = "no game" } end
    local slow = { meName = w.meName, homeFull = w.homeFull }
    lookBuildings(slow)
    if not slow.cx then return { ok = false, error = "no buildings of yours: no village to plan round" } end
    w.buildings, w.camps, w.granaries, w.cx, w.cy, w.rivers, w.ground = slow.buildings, slow.camps, slow.granaries, slow.cx, slow.cy, S.rivers or lookRivers(), ground
    if tonumber(args.people) then w.people = tonumber(args.people) end
    local out = { ok = true, home = w.homeName, village = m(w.cx) .. "," .. m(w.cy), people = w.people, camps = #w.camps, granaries = w.granaries }
    if args.fresh or not S.woods then
        local saved = S.survey
        startSurvey(w)
        local t0 = os.clock()
        while not surveyStep(w, 200) do end
        w.woods, out.woodsRejected, out.woodsMs = S.survey.woods, S.survey.rejected, round((os.clock() - t0) * 1000)
        S.survey = saved
    else w.woods = S.woods end
    out.woods = {}
    for _, wd in ipairs(w.woods) do out.woods[#out.woods + 1] = wd.name .. ": " .. wd.trees .. " trees at " .. m(wd.x) .. "," .. m(wd.y) end
    -- a fresh game's year on a copy: day 0 = today, the village young
    local R = fresh(w.daysTotal)
    local savedDirty, savedWhy = S.dirty, S.why
    S.dryRun = true
    local ok, err = pcall(function()
        local W = deepcopy(w); W.region, W.me = w.region, w.me
        if not tonumber(args.people) then W.people = math.min(W.people, C.EARLY_PEOPLE - 1) end
        local start = W.daysTotal
        out.timeline = {}
        for day = start, start + C.YOUNG_DAYS + C.FADE_DAYS + 5 do
            W.daysTotal, W.clock, W.season = day, day, math.floor(((day - start) / 91) % 4)
            local before = #R.log
            daily(W, R, C)
            plan(W, R, C)
            -- a herd found 5 days after its rumour, then hunted at the gap (no walking: the plan only)
            for _, h in ipairs(R.herds) do
                if unfound(h) and day - num(h.movedDay or h.givenDay) >= 5 then markFound(W, R, h, "the dry run") end
                if h.state == "found" then
                    local p = tripPlan(W, R, C, h, false)
                    if p then
                        local young, fadeT = phase(W, R, C)
                        local n = tripYield(C, h, young, fadeT)
                        h.stock, h.trips, h.taken, h.lastTripEnd = h.stock - n, num(h.trips) + 1, num(h.taken) + n, day
                        R.broughtIn = num(R.broughtIn) + n
                    end
                end
            end
            for i = before + 1, #R.log do out.timeline[#out.timeline + 1] = R.log[i] end
            if (day - start) % 30 == 29 then out.timeline[#out.timeline + 1] = "day " .. day .. ": brought in so far " .. num(R.broughtIn) .. " Small Game" end
        end
        out.broughtInFirstYearAndFade = R.broughtIn
    end)
    S.dryRun, S.dirty, S.why = false, savedDirty, savedWhy
    if not ok then return { ok = false, error = tostring(err) } end
    -- the live hunters now, for the first wood a rumour would name
    local R0 = fresh(w.daysTotal)
    local wood = pickRumourWood(w, R0, C)
    if wood then
        out.firstRumour = LOG_WORDS[VOICES[1]] .. " in " .. wood.name
        local camp, cd = campFor(w, wood)
        if camp then
            local cands, fams = huntersFor(w, R0, camp, wood)
            out.camp = "the hunting camp at " .. m(camp.x) .. "," .. m(camp.y) .. " is " .. m(cd) .. " m from that wood; " .. fams .. " families work there; " .. #cands .. " could go now"
                .. (cands[1] and (" (first: " .. cands[1].name .. ", task " .. cands[1].task .. ")") or "")
        else out.camp = "no finished hunting camp of yours in the home region: a found herd would wait" end
    end
    out.sustainedPerHerdMonth = round(C.REGROW / math.max(1, C.REGROW_DAYS) * 30)
    return out
end

-- send one villager to look round a rumoured wood (herds_send, and the service herds.sendToLook)
local function cmdSend(args)
    local C = cfg()
    S.quietUntil = nil                 -- a command may give the plugin work again: the next look is a full one
    CLS = {}
    local W = world()
    if not W then return { ok = false, error = "no game" } end
    if not S.levelKey then return { ok = false, error = "the plugin has not looked at the game yet" } end
    local R = rec(W.level, W.daysTotal)
    local u = find(args.unit)
    if not isA(u, UNIT_PATH) then return { ok = false, error = "no villager at that path" } end
    local ofMine = false
    pcall(function() local home = u.Home; local own = isA(home, BUILDING_PATH) and home.ownerPawn or nil; ofMine = valid(own) and own:GetFullName() == W.meName end)
    if not ofMine then return { ok = false, error = "not one of your villagers" } end
    local who, why = personOf(R, u, false)
    if not who then return { ok = false, error = "they cannot go: " .. tostring(why) } end
    local h = args.herd and herdById(R, args.herd) or nil
    if args.herd and not (h and unfound(h)) then return { ok = false, error = "herd " .. tostring(args.herd) .. " is not waiting to be found" } end
    if not h then
        local bd
        for _, x in ipairs(R.herds) do if unfound(x) and x.wood then local dd = d2(who.x, who.y, x.wood.x, x.wood.y); if not bd or dd < bd then h, bd = x, dd end end end
    end
    if not h then return { ok = false, error = "no rumour is open" } end
    local looks = 0
    for _, wk in ipairs(R.walks) do if not wk.done and wk.kind == "look" then looks = looks + 1 end end
    if looks >= K.MAX_LOOKS then return { ok = false, error = "already " .. looks .. " people out looking" } end
    local d = m(dist(who.x, who.y, h.wood.x, h.wood.y))
    local allowed = (C.LOOK_WALKS and PROVEN.walk) or args.go == true
    if not allowed then
        return { ok = true, would = who.name .. " would walk " .. d .. " m to " .. h.wood.name .. " and look round it (needs PROVEN.walk and LOOK_WALKS, or go = true)" }
    end
    -- switched off, the plugin does nothing at all: nobody is sent (a walk started now would never be stepped)
    if not C.ENABLED then return { ok = false, error = "hidden herds are switched off (ENABLED): nobody is sent" } end
    local wk = startWalk(W, R, "look", h, who, lookLegs(h))
    if not wk then return { ok = false, error = "the walk order failed" } end
    note(R, W.daysTotal, who.name .. " goes to look round " .. h.wood.name)
    return { ok = true, did = who.name .. " walks " .. d .. " m to " .. h.wood.name, herd = h.id }
end

-- ---------------------------------------------------------------- the step ladder: ONE new kind of call per request
-- Without go = true a step only says what it would do.
local STEPS = {
    { "read", "reads only: home region, village, hunting camps and their people, granary, Small Game in stock, the game clock" },
    { "explore_read", "reads only: who of yours is within EXPLORE_RADIUS_M of { x, y } in metres (default: the open rumour's wood)" },
    { "log_line", "WRITE (go): this plugin's rows in the log text tables, and one test line in the game's log" },
    { "rumour", "records only (go): a hidden herd now, in the best wood, whatever the village's age (its line goes to the game's log only once log_line is proven); it is a real herd of the save: it counts as one of MAX_HERDS and the next rumour comes RUMOUR_GAP_DAYS later" },
    { "find", "records only (go): mark { herd } found, as if someone had looked round its wood; with { node = <key> }: mark that unmarked wild herd found (its marks come back at the plugin's next look)" },
    { "walk", "WRITE (go): setTask(GoToLocation): one hunting trip to a found { herd } by a free person of your hunting camp; no goods are added, and the herd loses no hares and its hunters take no rest for it" },
    { "give", "WRITE (go): addToInventory { n = 2 } Small Game into your home granary; the stock is read before and after" },
    { "forget", "records only (go): wipe this map's hidden-herd records (to test again from the start); a walk under way stops after its current leg and what a hunter carries is lost; the young period and the count of hidden herds start again from today" },
    -- the game's own herds, unmarked until found (the second way; PROVEN.look, hide, show)
    { "marks", "reads only: every wild herd's node of the map with its place, its region and whose that is, and the flags of its two marks (zone = the circle on the ground, paper = the picture on the paper map; visible, hiddenInGame, shown = what IsVisible() answers). Run it with the paper map closed and again with it open: \"changed\" names the flag the game itself moved, and the plugin must use the other one. Proves: look." },
    { "hide_once", "WRITE (go): takes the two marks of ONE wild herd away, { node = <key from marks> }: SetHiddenInGame(true, false) on its ResourceZoneDecal and its PaperMapDecal ({ how = \"visible\" }: SetVisibility(false, false) instead); a line in the log first; nothing else of the herd is touched, and nothing takes the marks away again later. Proves: hide." },
    { "show_once", "WRITE (go): puts the marks hide_once took back as they were ({ node = <key> } for a herd no test holds: its flags go to their ordinary values). Proves: show." },
    -- the mark in the 3D view (PROVEN.float): a look only; no call is known yet that would take it away
    { "float_look", "reads only (go: a NEW kind of read, save first): what draws a wild herd's mark in the 3D view. { part = \"pawn\" } (the default): the squad under the mouse, read once with the mouse resting on the herd's mark and once on bare ground; then { part = \"squad\", squad = <number> }, \"hud\", \"icons\" or \"squadicons\". Without go it says what the part would read. Writes nothing; there is no float_hide_once yet." },
}
-- the steps that write to the game or to the records refuse while the plugin is switched off ("Off: the plugin does
-- nothing at all"); forget is still allowed (it only wipes the records), and so is show_once (it only puts back)
local WRITE_STEPS = { log_line = true, rumour = true, find = true, walk = true, give = true, hide_once = true }
local function cmdStep(args)
    local step = tostring(args.step or "list")
    local go = args.go == true
    S.quietUntil = nil                 -- a step may give the plugin work again: the next look is a full one
    if step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].result) .. "]") or "") end
        return { ok = true, steps = list, proven = PROVEN, note = "one step per request; without go = true a step only says what it would do" }
    end
    if go and WRITE_STEPS[step] and not cfg().ENABLED then
        return { ok = false, step = step, error = "hidden herds are switched off (ENABLED): this step does nothing while off" }
    end
    CLS = {}
    local function record(ok, result)
        S.steps[step] = { ok = ok, result = type(result) == "table" and "see the answer" or result, at = os.date("%H:%M:%S") }
        Bridge.log("herds step " .. step .. ": " .. tostring(ok))
        return { ok = ok, step = step, result = result }
    end
    local W = world()
    if not W then return { ok = false, error = "no game" } end
    local slow = { meName = W.meName, homeFull = W.homeFull }
    lookBuildings(slow)
    W.buildings, W.camps, W.granaries, W.cx, W.cy, W.ground, W.woods = slow.buildings, slow.camps, slow.granaries, slow.cx, slow.cy, ground, S.woods
    local R = rec(W.level, W.daysTotal)
    if step == "marks" or step == "hide_once" or step == "show_once" then RW.settleMarks() end

    if step == "read" then
        local camps = {}
        for _, c in ipairs(W.camps) do
            local cands, fams = huntersFor(W, R, c, { x = c.x, y = c.y })
            local names = {}
            for i = 1, math.min(4, #cands) do names[#names + 1] = cands[i].name .. " (task " .. cands[i].task .. ")" end
            camps[#camps + 1] = "camp at " .. m(c.x) .. "," .. m(c.y) .. (c.home and " (home region)" or "") .. ": " .. fams .. " families, free now: " .. (#names > 0 and table.concat(names, ", ") or "nobody")
        end
        return record(true, { home = W.homeName, homePeople = W.homePeople, people = W.people, village = W.cx and (m(W.cx) .. "," .. m(W.cy)) or "-", camps = camps,
            granaries = W.granaries, smallGameInStock = stock(W), clock = W.clock, woods = S.woods and #S.woods or "not looked at yet" })
    elseif step == "explore_read" then
        local x, y = tonumber(args.x), tonumber(args.y)
        local spot
        if x and y then spot = { x = x * 100, y = y * 100 } else for _, h in ipairs(R.herds) do if unfound(h) and h.wood then spot = { x = h.wood.x, y = h.wood.y } end end end
        if not spot then return { ok = false, error = "give { x, y } in metres (no rumour is open)" } end
        local who = explorersAt(W, { spot }, cfg().EXPLORE_RADIUS_M * 100)
        return record(true, { spot = m(spot.x) .. "," .. m(spot.y), someoneThere = who[1] or "nobody" })
    elseif step == "log_line" then
        if not go then return { ok = true, would = "add rows dd_hdlog_* to the two log text tables (copies of fire_started) and post: " .. LOG_WORDS.dd_hdlog_test } end
        S.logWordsWorld = nil
        local ok, did, why = pcall(logLine, "dd_hdlog_test", "herds", W.cx or 0, W.cy or 0)
        return record(ok and did == true, ok and (did and "posted: look for the line in the game's log (it should read in words, not dd_hdlog_test), and check that nothing popped up on screen: LOG_LINES promises a log line, never a popup" or why) or tostring(did))
    elseif step == "rumour" then
        if not W.woods then return { ok = false, error = "the woods have not been looked at yet (wait a minute, or run herds_dry)" } end
        local wood = pickRumourWood(W, R, cfg())
        if not wood then return { ok = false, error = "no free wood qualifies" } end
        if not go then return { ok = true, would = "a hidden herd in " .. wood.name .. " at " .. m(wood.x) .. "," .. m(wood.y) .. " (records only; it counts as one of the save's " .. cfg().MAX_HERDS .. " hidden herds, and the next rumour comes " .. cfg().RUMOUR_GAP_DAYS .. " days later)" } end
        local h = giveRumour(W, R, cfg(), wood)
        saveSoon(true)
        return record(true, "herd " .. h.id .. ": " .. h.heard .. " at " .. m(wood.x) .. "," .. m(wood.y))
    elseif step == "find" then
        if args.node ~= nil then          -- an unmarked wild herd of the game's own (records only)
            local real, r = RW.realRecords(R, false), nil
            if real then for _, x in ipairs(real.nodes) do if x.key == tostring(args.node) then r = x end end end
            if not (r and r.state == "hidden") then return { ok = false, error = "no unmarked wild herd " .. tostring(args.node) .. " in the records (step marks lists the nodes; herds_status the records)" } end
            if not go then return { ok = true, would = "mark the wild herd " .. r.key .. " found (records only); its marks come back at the plugin's next look, 3 seconds at most while that way is switched on" } end
            RW.realShown(W, R, r, "found", "a test step", false)
            saveSoon(true)
            return record(true, "the wild herd " .. r.key .. " is found in the records; its marks come back at the plugin's next look")
        end
        local h = args.herd and herdById(R, args.herd) or nil
        if not h then for _, x in ipairs(R.herds) do if unfound(x) then h = x; break end end end
        if not (h and unfound(h)) then return { ok = false, error = "no herd waiting to be found" } end
        if not go then return { ok = true, would = "mark herd " .. h.id .. " in " .. h.wood.name .. " found (records only)" } end
        markFound(W, R, h, "a test step")
        saveSoon(true)
        return record(true, "herd " .. h.id .. " found in " .. h.wood.name)
    elseif step == "walk" then
        local h = args.herd and herdById(R, args.herd) or nil
        if not h then for _, x in ipairs(R.herds) do if x.state == "found" then h = x; break end end end
        if not h then return { ok = false, error = "no found herd (steps rumour and find first)" } end
        local p, why = tripPlan(W, R, cfg(), h, true)
        if not p then return { ok = false, error = why } end
        if not go then return { ok = true, would = p.hunter.name .. " walks from where they are to " .. h.wood.name .. ", between " .. (#p.legs - 1) .. " points in it, and back to the hunting camp (" .. p.campM .. " m from the wood); no goods are added, and the herd loses no hares" } end
        local wk, why2 = startTrip(W, R, p, true)
        saveSoon(true)
        if not wk then return record(false, why2) end
        return record(true, p.hunter.name .. " sent: watch them walk; herds_status shows the leg; the walk is stepped every 3 s")
    elseif step == "give" then
        local n = math.floor(clamp(num(args.n ~= nil and args.n or 2), 1, 10))
        local g = granaryOf(W)
        if not g then return { ok = false, error = "no finished granary of yours in the home region" } end
        if not go then return { ok = true, would = "add " .. n .. " Small Game (330) to your granary; Small Game in the stores now " .. tostring(stock(W)) } end
        local put, where = give(W, n)
        return record(put > 0, put > 0 and (put .. " into " .. where) or where)
    elseif step == "forget" then
        if not go then return { ok = true, would = "wipe the hidden-herd records for " .. W.level .. " (" .. #R.herds .. " herds); a walk under way stops after its current leg and what a hunter carries is lost; the young period ("
            .. cfg().YOUNG_DAYS .. " days) and the count of hidden herds (" .. cfg().MAX_HERDS .. ") start again from today" } end
        local d = data(); d.games[W.level] = fresh(W.daysTotal); S.dirty = true; saveSoon(true)
        return record(true, "records wiped; walks under way are no longer followed (what they carried is lost); the young period and the count of hidden herds start again today; the first rumour comes about day " .. (W.daysTotal + cfg().RUMOUR_FIRST_DAYS) .. " if the village is young")
    elseif step == "marks" then
        local nodes, others, pictures = RW.lookNodes(W, true)
        local camps = RW.campsOf(W)
        local real = RW.realRecords(R, false)
        S.lastMarks = S.lastMarks or {}
        local list, gameMoved = {}, {}
        for i, n in ipairs(nodes) do
            local ok, why = RW.mayHide(cfg(), n, nodes, camps, W.cx, W.cy)
            local e = { n = i, node = n.key, x = m(n.x), y = m(n.y), rich = n.rich, region = n.region, owner = n.owner, home = n.home, zone = n.zone, paper = n.paper,
                unreadable = n.unreadable, couldGoUnmarked = ok == true, whyNot = why }
            local mk = S.marks[n.path]
            if mk then e.unmarkedBy, e.how = mk.test and "a test step" or "the plugin's rule", mk.how end
            if real then for _, r in ipairs(real.nodes) do if r.key == n.key then e.record = r.state end end end
            -- what moved since this step's last look at the node (open or close the paper map between two looks)
            local last = S.lastMarks[n.path]
            if last and not mk then
                local ch = {}
                for _, dn in ipairs(RW.DECALS) do
                    local a, b = last[dn[1]], n[dn[1]]
                    if a and b then
                        local moved = {}
                        if a.visible ~= b.visible then moved[#moved + 1] = "visible"; gameMoved.visible = true end
                        if a.hiddenInGame ~= b.hiddenInGame then moved[#moved + 1] = "hiddenInGame"; gameMoved.hidden = true end
                        if #moved > 0 then ch[dn[1]] = table.concat(moved, " and ") end
                    end
                end
                if next(ch) ~= nil then e.changed = ch end
            end
            S.lastMarks[n.path] = (not mk) and { zone = n.zone, paper = n.paper } or nil      -- (our own writes are not the game's)
            list[#list + 1] = e
        end
        local verdict = "no flag of a herd we hold no mark of moved since the last look (or this is the first look): look once with the paper map closed and once with it open"
        if gameMoved.visible and gameMoved.hidden then verdict = "the game moved BOTH flags: neither is free for the plugin; tell the developer before hide is switched on"
        elseif gameMoved[MARK.flag] then verdict = "the game moved the flag the plugin uses (" .. MARK.flag .. "): MARK.flag must be changed to \"" .. (MARK.flag == "hidden" and "visible" or "hidden") .. "\" before hide is switched on"
        elseif next(gameMoved) ~= nil then verdict = "the game moved the other flag; the one the plugin uses (" .. MARK.flag .. ") was left alone: as it should be" end
        return record(true, { herds = list, otherNodes = others, pictures = pictures, flagInUse = MARK.flag, verdict = verdict })
    elseif step == "hide_once" then
        local nodes = RW.lookNodes(W, false)
        local key, n = args.node ~= nil and tostring(args.node) or nil, nil
        for _, x in ipairs(nodes) do if x.key == key then n = x end end
        if not n then
            local keys = {}
            for _, x in ipairs(nodes) do keys[#keys + 1] = x.key .. " (" .. tostring(x.region or "?") .. ", " .. x.owner .. ")" end
            return { ok = false, error = "name ONE wild herd: { node = <key> }, as step marks lists them", nodes = keys }
        end
        local how = args.how == nil and MARK.flag or tostring(args.how)
        if how ~= "hidden" and how ~= "visible" then return { ok = false, error = "how is \"hidden\" (SetHiddenInGame) or \"visible\" (SetVisibility)" } end
        for _, mk in pairs(S.marks) do if mk.test then return { ok = false, error = "a hide test is still on (" .. tostring(mk.key) .. "): show_once first" } end end
        if S.marks[n.path] then return { ok = false, error = "the plugin's own rule has this herd unmarked already" } end
        if n.unreadable then return { ok = false, error = "the flags of its two decals could not be read: nothing is written" } end
        local ok, why = RW.mayHide(cfg(), n, nodes, RW.campsOf(W), W.cx, W.cy)
        local rule = ok and "the plugin's own rule would let this herd go unmarked" or ("the plugin's own rule would keep this herd's marks (" .. tostring(why) .. "); the test step does it all the same")
        local call = RW.callWords(how, RW.awayValue(how)) .. " on the ResourceZoneDecal and on the PaperMapDecal of the wild herd " .. n.key .. " (" .. tostring(n.region or "?") .. ")"
        if not go then
            return { ok = true, would = call .. "; a line goes to the log first; nothing else is touched; show_once puts both back, and so does switching the plugin off",
                now = { zone = n.zone, paper = n.paper }, rule = rule }
        end
        local called, r, err = pcall(RW.takeMarks, n, how, true, "herds_step hide_once")
        if not called then return record(false, "the call failed: " .. tostring(r) .. " (show_once puts back whatever was written)") end
        if not r then return record(false, err) end
        return record(true, { node = n.key, did = call, flagsWritten = r.wrote, before = r.before, after = r.after, rule = rule,
            watch = "the circle on the ground (resource overlay on) and the picture on the paper map are gone; open and close the paper map, then step marks: both are still away; the hares, the herd's line in the region's list and a hunting camp's work go on; show_once puts both back" })
    elseif step == "show_once" then
        local key = args.node ~= nil and tostring(args.node) or nil
        local path, mk
        for p, x in pairs(S.marks) do if (key and x.key == key) or (not key and x.test) then path, mk = p, x end end
        if not path and key then for _, x in ipairs(RW.lookNodes(W, false)) do if x.key == key then path = x.path end end end
        if not path then return { ok = false, error = key and ("no wild herd " .. key .. " (step marks lists them)") or "no hide test is on; { node = <key> } puts the flags of a herd no test holds at their ordinary values" } end
        if mk and not mk.test then return { ok = false, error = "the plugin's own rule has this herd unmarked: step find { node = \"" .. tostring(mk.key) .. "\" } marks it found, and its marks come back at the next look" } end
        local how = mk and mk.how or (args.how == "visible" and "visible" or (args.how == "hidden" and "hidden" or MARK.flag))
        local words = mk and "puts the two marks of the wild herd " .. tostring(mk.key) .. " back as hide_once found them"
            or (RW.callWords(how, not RW.awayValue(how)) .. " on the two decals of the wild herd " .. key .. " (no test holds it: the flag's ordinary value)")
        if not go then return { ok = true, would = words .. "; a line goes to the log first" } end
        local r, err = RW.giveMarks(path, "herds_step show_once", how)
        if not r then return record(false, err) end
        return record(true, { node = mk and mk.key or key, did = words, flagsWritten = r.wrote, before = r.before, after = r.after,
            watch = "the circle on the ground and the picture on the paper map are back, each in its own view, exactly as before" })
    elseif step == "float_look" then
        return RW.floatStep(W, args, go, record)
    end
    return { ok = false, error = "unknown step; try { step = 'list' }" }
end

-- ---------------------------------------------------------------- the camp's panel line (asked by stewardship)
-- One short sentence for the end of a hunting camp's line on its People tab, already in the player's language: the
-- rumour to follow, the herd that moved on and must be found again, or the found herd and its hares; nil when there
-- is nothing to say. Records only: no game call. (Written as breed_release's "breed_release.note".)
local function panelNote(path)
    if type(path) ~= "string" or not API or cfg().ENABLED ~= true then return nil end
    if not (S.levelKey and S.W) then return nil end
    local best, rank = nil, 0
    for _, h in ipairs(rec(S.levelKey, S.W.day).herds) do
        local r = h.wood and ((h.state == "rumoured" and 3) or (h.state == "hidden" and 2) or (h.state == "found" and 1)) or 0
        if r > rank then best, rank = h, r end
    end
    if not best then
        -- nothing of the plugin's own herds to say: a wild herd of the game's that nobody has found yet (only while
        -- that way runs; the land is named, the place is not)
        if not RW.realOn(cfg()) then return nil end
        local real = RW.realRecords(rec(S.levelKey, S.W.day), false)
        for _, r in ipairs(real and real.nodes or {}) do
            if r.state == "hidden" and r.region then return tx(". Hares are said to live in {place}, unseen so far", { place = r.region }) end
        end
        return nil
    end
    if rank == 3 then return tx(". Rumour: hares in {place}", { place = woodName(best.wood) }) end
    if rank == 2 then
        local hint = type(best.hintTo) == "table" and hintWords(best.hintTo) or best.hint
        if hint then return tx(". The hares have moved on {hint}", { hint = hint }) end
        return nil
    end
    return tx(". Hidden herd in {place}: {n} hares", { place = woodName(best.wood), n = math.floor(num(best.stock)) })
end

if Bridge.TESTKIT and S.kit then      -- (the desk tests of tools\testkit: seen only there)
    S.kit.PROVEN, S.kit.MARK, S.kit.mayHide, S.kit.ready, S.kit.marksBack = PROVEN, MARK, RW.mayHide, ready, RW.marksBack
end

-- ---------------------------------------------------------------- the plugin
return {
    name = "herds",
    title = "Hidden herds",
    version = "0.3.0",
    api = "1",
    about = "Experimental: while your village is young, rumours tell of hidden hares in the woods; find them and your hunting camp hunts them through the first year.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Hidden herds: rumours, finds, hunting trips and wandering. Off: all of it rests (a walk already under way goes on when you switch it on again)." },
        HUNT_TRIPS = { type = "bool", default = true, text = "Your hunting camp sends one person at a time to hunt a found herd and bring Small Game to the granary (that person leaves the camp's own hunting while away)." },
        LOOK_WALKS = { type = "bool", default = true, text = "A villager may be sent to look round a rumoured wood (there is no button for it in the game yet)." },
        LOG_LINES = { type = "bool", default = true, text = "One short line in the game's log for a rumour, a find, a move and a departure (not active yet in this version). They are always on the editor's Mod page." },
        CAMP_FAMILY_ONLY = { type = "bool", default = true, text = "Only the families working at the hunting camp go hunting. Off: if the camp has no family, any free grown-up of the home region may go." },
        WANDER = { type = "bool", default = true, text = "A herd moves to another wood of your home region now and then, and must be found again. Off: a herd moves only when a building goes up close to its wood." },
        EARLY_PEOPLE = { type = "number", default = 60, min = 10, max = 300, text = "A village with fewer people than this counts as young." },
        YOUNG_DAYS = { type = "number", default = 365, min = 30, max = 1000, text = "How many game days a village counts as young, counted from the day you first play it with this mod." },
        MAX_HERDS = { type = "number", default = 2, min = 0, max = 4, text = "How many hidden herds one game gets in all." },
        RUMOUR_FIRST_DAYS = { type = "number", default = 7, min = 0, max = 120, text = "Game days before the first rumour." },
        RUMOUR_GAP_DAYS = { type = "number", default = 45, min = 5, max = 200, text = "Game days between one rumour and the next." },
        HERD_FULL = { type = "number", default = 16, min = 4, max = 40, text = "Hares in a hidden herd when full." },
        REGROW = { type = "number", default = 2, min = 0, max = 10, text = "How many hares a hidden herd regrows at a time (a real herd: about 2 every 6 days)." },
        REGROW_DAYS = { type = "number", default = 6, min = 1, max = 60, text = "Game days between two regrowths of a hidden herd." },
        FLOOR_PCT = { type = "number", default = 50, min = 0, max = 90, text = "Hunting never takes a herd below this share of full, in per cent (falls to nothing while the herds fade)." },
        YIELD_YOUNG_MIN = { type = "number", default = 3, min = 1, max = 10, text = "The least Small Game one trip brings while the village is young." },
        YIELD_YOUNG_MAX = { type = "number", default = 4, min = 1, max = 10, text = "The most Small Game one trip brings while the village is young." },
        YIELD_MIN = { type = "number", default = 2, min = 1, max = 10, text = "The least Small Game one trip brings once the village is no longer young (less while the herds fade, which begins at once then)." },
        YIELD_MAX = { type = "number", default = 3, min = 1, max = 10, text = "The most Small Game one trip brings once the village is no longer young (less while the herds fade)." },
        TRIP_GAP_DAYS = { type = "number", default = 2, min = 0, max = 30, text = "Game days between the end of one trip to a herd and the next." },
        TRIP_MAX_M = { type = "number", default = 700, min = 100, max = 2000, text = "A hunting camp farther than this from the herd's wood, in metres, does not hunt it." },
        STAY_POINTS = { type = "number", default = 2, min = 2, max = 4, text = "Points in the wood a hunter walks between (every other trip one more)." },
        WANDER_EVERY_DAYS = { type = "number", default = 0, min = 0, max = 365, text = "0: herds move at each new season. More: a herd moves after this many game days in one wood." },
        MIN_STAY_DAYS = { type = "number", default = 20, min = 0, max = 120, text = "A herd stays at least this many game days in a wood before a new season moves it." },
        FADE_DAYS = { type = "number", default = 90, min = 10, max = 365, text = "Once the village is no longer young, the herds fade over this many game days and then leave." },
        NEAR_MIN_M = { type = "number", default = 150, min = 50, max = 600, text = "A herd's wood is at least this far from the middle of the village, in metres." },
        NEAR_MAX_M = { type = "number", default = 450, min = 150, max = 1200, text = "A herd's wood is at most this far from the middle of the village, in metres." },
        CLEAR_BUILDINGS_M = { type = "number", default = 80, min = 30, max = 300, text = "Woods for a herd are at least this far from any building, in metres (a building within half of it scares the herd away)." },
        SITE_APART_M = { type = "number", default = 120, min = 50, max = 600, text = "Two herds' woods, and a herd's old and new wood, are at least this far apart, in metres." },
        WOODS_MIN_TREES = { type = "number", default = 120, min = 10, max = 1000, text = "Trees needed within the counting radius for a spot to count as woods." },
        WOODS_RADIUS_M = { type = "number", default = 40, min = 15, max = 100, text = "The counting radius for those trees, in metres." },
        SURVEY_DAYS = { type = "number", default = 15, min = 3, max = 120, text = "The woods are looked at again every this many game days (the village grows)." },
        EXPLORE_RADIUS_M = { type = "number", default = 40, min = 10, max = 150, text = "Someone of yours within this many metres of a rumoured wood counts as being there (you in visit mode, your soldiers, or a villager of your home region)." },
        EXPLORE_SECONDS = { type = "number", default = 15, min = 3, max = 300, text = "Seconds of real time (game running) someone must spend there, in all, before the herd is found." },
        -- The game's own herds, unmarked until found (the second way). Hidden from the player until its three switches
        -- are proven in play (ready()); until then none of them changes anything, except RUMOURS, which does what it says.
        HIDE_REAL = { type = "bool", default = true, hide = not ready(), since = "0.3.0", group = "The game's own herds", label = "Wild herds must be found",
            text = "In a new game, a wild herd in your land or in unclaimed land has no circle on the ground and no picture on the map until one of your people has been near it. A herd that a hunting camp could work is always marked. Off: every herd is marked, as in the game itself." },
        HIDE_HOME_HERD = { type = "bool", default = false, hide = not ready(), since = "0.3.0", group = "The game's own herds", label = "Your home region's herd too",
            text = "Off: your home region always keeps its nearest wild herd on the map, so a new village sees its food animals. On: that herd must be found as well. This is settled when a new game begins." },
        RUMOURS = { type = "bool", default = true, hide = not ready(), since = "0.3.0", group = "The game's own herds", label = "Rumours of hidden hares",
            text = "Rumours tell of hares that are the mod's own, kept in its records and hunted by trips from your camp. Off: no new rumour comes, and herds already given go on; only the game's own herds are left to find." },
        NEW_GAME_DAYS = { type = "number", default = 10, min = 1, max = 5000, hide = true,
            text = "A game counts as new for this many days. Only in a new game do wild herds lose their marks; in a game under way every herd you have seen stays on the map." },
    },

    start = function(api)
        API = api
        S.quietUntil = nil
        api.every(3, function() tick() end, "tick")
        -- the hunting camp's People-tab line (stewardship asks): herds.note(campPath) -> one short sentence or nil
        api.provide("herds.note", panelNote)
        api.command("status", cmdStatus)
        api.command("dry", cmdDry)
        api.command("step", cmdStep)
        api.command("send", cmdSend)
        -- the villager card can offer "send to look": herds.sendToLook(unitPath[, herdId]) -> the herds_send answer
        api.provide("herds.sendToLook", function(unitPath, herdId) return cmdSend({ unit = unitPath, herd = herdId }) end)
        -- the rumoured woods waiting to be found: { { herd, state, wood, x, y, heard, secondsThere, needed } }
        api.provide("herds.open", function()
            if not (S.levelKey and S.W) then return {} end
            return openList(rec(S.levelKey, S.W.day))
        end)
        -- every hidden herd as plain values (these are the plugin's own; the game's real herds are not listed)
        api.provide("herds.list", function()
            if not (S.levelKey and S.W) then return {} end
            local out = {}
            for _, h in ipairs(rec(S.levelKey, S.W.day).herds) do
                out[#out + 1] = { herd = h.id, state = h.state, hidden = true, x = h.wood and m(h.wood.x), y = h.wood and m(h.wood.y), hares = math.floor(num(h.stock)) }
            end
            return out
        end)
    end,

    -- Switched off, reloaded (a setting changed, the file changed) or taken out: every mark of a wild herd that this
    -- session took away is put back, whatever the records say and whatever is proven. With none taken (always, until
    -- hide_once has been run or the second way is switched on) this calls nothing in the game.
    stop = function(api)
        pcall(function() saveSoon(true) end)
        if next(S.marks) ~= nil then
            CLS = {}
            pcall(RW.marksBack, "the plugin stops")
        end
    end,

    -- a save was loaded: the store now holds that save's records. Walks under way belong to the old session: the next
    -- look ends them (what a hunter carried goes in at once).
    -- The wild herds' marks: the loaded map's nodes are new and have their marks, so the notes of what this session
    -- took away are only marked "loaded" here (no game call while a save loads) and dropped at the next look; that
    -- look takes away again what the loaded records say is not found yet, if the second way runs.
    reloaded = function(api)
        S.slow, S.survey, S.W, S.why = nil, nil, nil, nil
        S.woods, S.woodsDay, S.woodsRejected = nil, nil, nil     -- another save (maybe another game on this map): look again
        S.dirty = false
        S.lastClock = nil
        S.quietUntil = nil
        S.session ="run" .. os.time() .. "-" .. math.random(1000)
        for _, mk in pairs(S.marks) do mk.loaded = true end       -- (settleMarks: dropped at the next look if the node is new)
        S.lastMarks, S.realScanAt, S.realDue, S.realSeen = nil, nil, nil, nil
    end,

    -- pure parts, for a stand-in test (no game calls): research\hidden_herds.md
    _pure = { phase = phase, pickRumourWood = pickRumourWood, pickWanderWood = pickWanderWood, tripYield = tripYield, daily = daily, plan = plan,
        fresh = fresh, compass = compass, woodPoints = woodPoints, tripPlan = tripPlan, mayHide = RW.mayHide, S = S, setApi = function(a) API = a end },
}
