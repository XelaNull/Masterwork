-- camp.lua (company_camp.lua until 2026-12-01, now beside the companies plugin): the visible camp of a welcomed travelling company. Part of the companies feature: loaded by
-- mod_companies.lua (read and loaded again whenever this file changes), never listed in modules.txt.
-- Research and design: research\company_camp.md.
--
-- A welcomed band (mod_companies: cp.welcomed, not barred, not hired, still in the offer) pitches a camp on open
-- ground at the edge of the player's main settlement: tents, a campfire, sitting logs, barrels, a rack, a flag.
-- The camp is made of plain engine StaticMeshActors carrying the game's own camp meshes (the hunting camp's tents,
-- campfire, logs and barrels; the manor's flag). They are NOT SMBuilding/SMBuildingMaster, belong to no pawn and are
-- in no game list, so the game never counts, saves, attacks or taxes them. They die with the world on every load
-- (checked 2026-12-01: after a save and load no piece was left); the module puts the camp up again from the band's
-- record (cp.site, which follows the save) when the loaded save's records say the band is still camped and welcomed.
--
-- Proven in the user's game on 2026-12-01 (the step ladder below, one call per request, after a save):
--   world:SpawnActor(/Script/Engine.StaticMeshActor), StaticMeshComponent:SetMobility(2), SetStaticMesh,
--   SetActorEnableCollision(false), K2_DestroyActor, the whole 12-piece camp (Camp.pitch); the user approved the
--   look. Earlier: LineTraceSingle, K2_GetActorLocation, spline reads, GetInstanceTransform (survey, events).
-- Proven by mod_villager (2026-11-30/12-01): the card (BigTooltipGeneric_C: Create, AddToViewport, SetVisibility(3),
--   HeaderTextBlock/descr_RichTxt:SetText, SetAnchorsInViewport, SetDesiredSizeInViewport, SetPositionInViewport,
--   GetDesiredSize, RemoveFromParent), the game's own button (menuButton_C, TextBlock:SetText, a click found by the
--   mouse position), GetMousePositionOnViewport, GetViewportScale, GetViewportSize, ProjectWorldLocationToScreen,
--   the left-mouse key bind (shared through Bridge.worldClick, see mod_villager.lua).
-- NEVER RUN, behind steps (companies_step): camp_open_hire (the game's own hire screen), camp_close_hire,
--   camp_light_depth / camp_light_stencil / camp_light_off (the game's outline on our own meshes).
--
-- Loading this file makes no game call: it returns the table Camp (and makes the session table
-- Bridge.G.companyCamp if missing; it holds actor and widget paths as strings, never objects).
-- Read-only dry run from Invoke-Game:
--   local C = loadfile(Bridge.dir .. "plugins/companies/camp.lua")(); return Bridge.json(C.dry())

local Camp = {}
local CONFIG = {
    ENABLED = true,
    SPAWN = true,             -- the camp is put up (all its calls proven 2026-12-01); false: the spot is chosen and told only
    RING_FROM_M = 20,         -- the camp's middle lies this far beyond the village's edge (80th percentile of buildings) ...
    RING_TO_M = 140,          -- ... up to this far
    RING_STEP_M = 15,
    ANGLE_STEP = 10,          -- degrees between candidate bearings
    RADIUS_M = 11,            -- the camp's own radius for the choice of a spot and for the mouse (flag at 9 m). Since the tents
                              -- grew (Camp.SCALE, 2026-12-13) they ring 8.3-9.6 m round the fire, their far side about 12 m out
                              -- and the two barrels up to 14 m: still inside the 15 m kept clear of trees (RADIUS + CLEAR_TREE)
                              -- and the 17 m kept clear of a road, so the radius, and with it every chosen spot, stays as it was
    CLEAR_BUILDING_M = 18,    -- open ground between the camp's edge and any building's footprint (any owner)
    CLEAR_ROAD_M = 6,         -- ... and a road's edge (a camp beside a road looks right; on it, wrong)
    CLEAR_RIVER_M = 20,
    CLEAR_BORDER_M = 40,      -- stays well inside the player's region
    CLEAR_TREE_M = 4,         -- no sampled tree inside the camp's radius plus this
    TREE_SAMPLES = 2500,      -- trees read from the region's foliage (evenly through the lists)
    FLAT_CM = 140,            -- highest minus lowest ground under the camp (5 traces) at most this
    ROAD_BONUS_M = 70,        -- a road within this distance of the camp's edge makes the spot better
    MAX_TRIES = 14,           -- candidates checked for flat ground (5 line traces each)
    FLAT_PER_LOOK = 4,        -- candidates checked per look (the choice is spread over several looks)
    CROWD_CHECK_LOOKS = 20,   -- every this many looks, a camp that a new building has crowded moves
    CHECK_STANDING_LOOKS = 10,-- every this many looks, a camp whose pieces have gone is put up again
    PICK_RETRY_DAYS = 10,     -- nowhere to camp: try again after this many game days
    PITCH_RETRY_LOOKS = 20,   -- no tent mesh loaded: try again after this many looks
    CLICK_TOP = 0.08,         -- clicks in the top 8% and the bottom 15% of the screen (the game's bars) never open a camp
    CLICK_BOTTOM = 0.85,
    CARD_Z = 52,              -- above the villager card (50) and its button (51)
}
Camp.CONFIG = CONFIG

-- The game's own camp meshes (paths read live 2026-12-01; all are on the hunting camp, the flag on the manor).
-- A mesh that is not loaded is skipped (no LoadAsset: never run). Without any tent mesh there is no camp.
local M = "/Game/NotStronghold/Buildings/Merged/"
Camp.MESH = {
    tentA = M .. "SM_MERGED_C_HuntersTent.SM_MERGED_C_HuntersTent",
    tentB = M .. "SM_MERGED_C_TatteredTentA.SM_MERGED_C_TatteredTentA",
    tentC = M .. "SM_MERGED_tentHand_FixedColors.SM_MERGED_tentHand_FixedColors",
    fire = M .. "SM_MERGED_c_campfire.SM_MERGED_c_campfire",
    log = M .. "SM_MERGED_sittingLog.SM_MERGED_sittingLog",
    rack = M .. "SM_MERGED_C_SkinningRack.SM_MERGED_C_SkinningRack",
    barrel = "/Game/NotStronghold/Buildings/Generic/RopeBarrel/ropeBarrel_luv.ropeBarrel_luv",
    tub = "/Game/NotStronghold/Buildings/Generic/WoodenTubProper/woodenTubHoops1_water.woodenTubHoops1_water",
    flag = "/Game/NotStronghold/Buildings/Parts/Flag/flagBig.flagBig",
    wood = M .. "res_firewoodStack_mega.res_firewoodStack_mega",
}
-- HOW BIG A PIECE STANDS (2026-12-13). The owner, looking at a real camp: "These tents look like they need upsized."
-- The same day, 19:31, watched in play: SetActorScale3D({ X = 1.6, Y = 1.6, Z = 1.6 }) on the three tent pieces of the
-- standing camp; three scaled, no error, the game stayed up. So the CALL is made once in play; how 1.6 LOOKS is the
-- owner's to judge, and this is the one number to change (a kind not named here stands at the game's own size, 1;
-- all three at 1 makes no call at all). The layout pushes the tents and their barrels outward by the largest of
-- these numbers, so that bigger tents swallow neither the sitting logs nor each other. A camp that stood before
-- this number was written, or before it was changed, gets it at the module's next look (Camp.rescale).
-- TO LOOK AT: the tents against a villager and a house door (a man should be able to walk in upright; a tent should
-- not stand taller than a burgage house); five tents side by side with a gap between them; the logs free round the
-- fire; the barrels beside their tents and not inside them; nothing floating above or sunk into sloping ground.
Camp.SCALE = { tentA = 1.6, tentB = 1.6, tentC = 1.6 }
function Camp.scaleOf(kind) return tonumber(Camp.SCALE[kind]) or 1 end
-- how far the tents' ring is pushed outward: the largest tent scale (never inward)
function Camp.spread() return math.max(1, Camp.scaleOf("tentA"), Camp.scaleOf("tentB"), Camp.scaleOf("tentC")) end
local NAMES = { [3] = "houses", [8] = "houses", [60] = "houses", [484] = "houses", [4] = "logging camp", [6] = "trading post",
    [13] = "marketplace", [14] = "hunting camp", [18] = "sawpit", [21] = "well", [26] = "communal oven", [31] = "sheep farm",
    [32] = "charcoal kilns", [34] = "church", [36] = "forager's hut", [37] = "tavern", [42] = "stone gatherers' camp",
    [43] = "bloomery", [59] = "fisherman's hut", [68] = "granary", [69] = "farmhouse", [72] = "storehouse", [79] = "livestock trader",
    [80] = "granary", [86] = "forester's lodge", [89] = "woodcutter's lodge", [97] = "stable", [98] = "manor", [99] = "storehouse",
    [114] = "well", [116] = "tavern", [119] = "construction yard" }

-- ---------------------------------------------------------------- pure parts (plain numbers; no game calls)
local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
-- distance from (px,py) to the segment a-b
function Camp.segDist(px, py, ax, ay, bx, by)
    local vx, vy = bx - ax, by - ay
    local L2 = vx * vx + vy * vy
    local t = L2 > 0 and (((px - ax) * vx + (py - ay) * vy) / L2) or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    return math.sqrt(d2(px, py, ax + t * vx, ay + t * vy))
end
-- do segments p1-p2 and q1-q2 cross
function Camp.crosses(p1x, p1y, p2x, p2y, q1x, q1y, q2x, q2y)
    local function o(ax, ay, bx, by, cx, cy) local v = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax); return v > 0 and 1 or (v < 0 and -1 or 0) end
    local a, b = o(p1x, p1y, p2x, p2y, q1x, q1y), o(p1x, p1y, p2x, p2y, q2x, q2y)
    local c, d = o(q1x, q1y, q2x, q2y, p1x, p1y), o(q1x, q1y, q2x, q2y, p2x, p2y)
    return a ~= b and c ~= d and a ~= 0 and b ~= 0 and c ~= 0 and d ~= 0
end
local function angDiff(a, b) local d = math.abs(a - b) % 360; return d > 180 and 360 - d or d end

-- env (centimetres): { cx, cy, edge (cm), buildings = { {x, y, r} }, roads = { {ax, ay, bx, by, hw} },
--   rivers = { {ax, ay, bx, by, hw} }, borders = { {ax, ay, bx, by} }, trees = { {x, y} }, toward = {x, y} or nil }
-- Returns the candidates that pass, best first: { x, y, ring (m beyond the edge), bearing, nearRoad, score }, and
-- the count rejected per reason.
function Camp.candidates(env, cfg)
    cfg = cfg or CONFIG
    local out, rejected = {}, {}
    local R = cfg.RADIUS_M * 100
    local function reject(why) rejected[why] = (rejected[why] or 0) + 1 end
    local wantBearing = env.toward and math.deg(math.atan(env.toward.y - env.cy, env.toward.x - env.cx)) or nil
    for ring = cfg.RING_FROM_M, cfg.RING_TO_M, cfg.RING_STEP_M do
        local rad = env.edge + ring * 100
        for a = 0, 359, cfg.ANGLE_STEP do
            local x = env.cx + rad * math.cos(math.rad(a))
            local y = env.cy + rad * math.sin(math.rad(a))
            local ok, nearRoad = true, false
            for _, b in ipairs(env.buildings) do
                if d2(x, y, b.x, b.y) < (b.r + R + cfg.CLEAR_BUILDING_M * 100) ^ 2 then ok = false; reject("building"); break end
            end
            if ok then for _, s in ipairs(env.roads) do
                local dd = Camp.segDist(x, y, s.ax, s.ay, s.bx, s.by) - s.hw - R
                if dd < cfg.CLEAR_ROAD_M * 100 then ok = false; reject("road"); break end
                if dd < cfg.ROAD_BONUS_M * 100 then nearRoad = true end
            end end
            if ok then for _, s in ipairs(env.rivers) do
                if Camp.segDist(x, y, s.ax, s.ay, s.bx, s.by) - s.hw - R < cfg.CLEAR_RIVER_M * 100 then ok = false; reject("river"); break end
                if Camp.crosses(env.cx, env.cy, x, y, s.ax, s.ay, s.bx, s.by) then ok = false; reject("across a river"); break end
            end end
            if ok then for _, s in ipairs(env.borders) do
                if Camp.segDist(x, y, s.ax, s.ay, s.bx, s.by) - R < cfg.CLEAR_BORDER_M * 100 then ok = false; reject("border"); break end
                if Camp.crosses(env.cx, env.cy, x, y, s.ax, s.ay, s.bx, s.by) then ok = false; reject("outside the region"); break end
            end end
            if ok then
                local lim = (R + cfg.CLEAR_TREE_M * 100) ^ 2
                for _, t in ipairs(env.trees) do if d2(x, y, t.x, t.y) < lim then ok = false; reject("trees"); break end end
            end
            if ok then
                local score = ring + (nearRoad and -25 or 0) + (wantBearing and angDiff(a, wantBearing) * 0.4 or 0)
                out[#out + 1] = { x = math.floor(x), y = math.floor(y), ring = ring, bearing = a, nearRoad = nearRoad, score = score }
            end
        end
    end
    table.sort(out, function(p, q) return p.score < q.score end)
    return out, rejected
end

-- The camp's pieces round (0,0), facing the fire. n tents (2..5). seed: a number (the band's name hashed).
-- Offsets in cm, yaw in degrees (world yaw = base + yaw). Spacing copied from the game's hunting camp
-- (tents 3 m out, logs 1-2 m from the fire, barrels by a tent), stretched for a company. (Approved by the user.)
-- 2026-12-13: each piece carries its scale (Camp.SCALE), and the tents' ring with the two barrels is pushed outward
-- by the largest tent scale f (Camp.spread): r = (520..599) * f. At f = 1.6: 832..958 cm, so that five tents on the
-- 200 degree arc stand 5.7 m apart or more where they stood 3.6 m apart (the same gap for a tent 1.6 times as wide),
-- and a tent's near side is about 5.9 m from the fire where the logs sit at 1.7 m. With f = 1 it is the old layout.
function Camp.layout(n, seed, faceYaw)
    n = math.max(2, math.min(5, math.floor(n or 3)))
    seed = seed or 0
    faceYaw = faceYaw or 0                      -- the side that looks at the village (the flag stands there)
    local f = Camp.spread()
    local p = { { kind = "fire", dx = 0, dy = 0, yaw = seed % 360 } }
    local tents = { "tentA", "tentB", "tentC", "tentA", "tentB" }
    for i = 1, n do
        local a = faceYaw + 180 + (i - (n + 1) / 2) * (200 / n)     -- an arc on the far side from the village
        local r = (520 + (seed + i * 37) % 80) * f
        local x, y = r * math.cos(math.rad(a)), r * math.sin(math.rad(a))
        p[#p + 1] = { kind = tents[i], dx = math.floor(x), dy = math.floor(y), yaw = math.floor(a + 180 + ((seed + i) % 20) - 10), scale = Camp.scaleOf(tents[i]) }  -- door to the fire
        if i <= 2 then p[#p + 1] = { kind = "barrel", dx = math.floor(x * 1.25 + 120 * f), dy = math.floor(y * 1.25), yaw = (seed * 7 + i * 50) % 360 } end
    end
    for i = 1, 3 do
        local a = faceYaw + i * 120 + seed % 40
        p[#p + 1] = { kind = "log", dx = math.floor(170 * math.cos(math.rad(a))), dy = math.floor(170 * math.sin(math.rad(a))), yaw = math.floor(a + 90) }
    end
    p[#p + 1] = { kind = "wood", dx = math.floor(260 * math.cos(math.rad(faceYaw + 60))), dy = math.floor(260 * math.sin(math.rad(faceYaw + 60))), yaw = 0 }
    p[#p + 1] = { kind = "rack", dx = math.floor(330 * math.cos(math.rad(faceYaw - 70))), dy = math.floor(330 * math.sin(math.rad(faceYaw - 70))), yaw = math.floor(faceYaw) }
    p[#p + 1] = { kind = "flag", dx = math.floor(900 * math.cos(math.rad(faceYaw))), dy = math.floor(900 * math.sin(math.rad(faceYaw))), yaw = 0 }
    return p
end

-- words for messages: "on open ground about 140 m from the heart of the village, out past the houses, beside the road"
-- in the player's language (Scripts\domesday_i18n.lua, the companies' language files; English when missing)
local function T(s, a)
    local D = Bridge and Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "companies"); if ok and type(r) == "string" then return r end end
    return (tostring(s):gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
function Camp.words(site)
    if type(site) ~= "table" or site.failed or not site.x then return T("near the village") end
    local a = { m = math.floor((site.fromMiddle or 0) / 10 + 0.5) * 10, near = site.near and T(site.near) or nil }
    if site.near and site.byRoad then return T("on open ground about {m} m from the heart of the village, out past the {near}, beside the road", a) end
    if site.near then return T("on open ground about {m} m from the heart of the village, out past the {near}", a) end
    if site.byRoad then return T("on open ground about {m} m from the heart of the village, beside the road", a) end
    return T("on open ground about {m} m from the heart of the village", a)
end

-- ---------------------------------------------------------------- game reads (proven calls only)
local valid = (Bridge and Bridge.valid) or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function log(text) if Bridge and Bridge.log then Bridge.log("company camp: " .. tostring(text)) end end

local statsCache = {}
local function footprint(bt)
    if statsCache[bt] ~= nil then return statsCache[bt] end
    local r = 800
    pcall(function()
        local t = StaticFindObject("/Game/NotStronghold/Data/buildingStats.buildingStats")
        local row = t:FindRow(tostring(bt))
        if row then r = 0.5 * math.sqrt(num(row.Bounds.X) ^ 2 + num(row.Bounds.Y) ^ 2) end
    end)
    statsCache[bt] = r
    return r
end
-- a building's reach (cm) round its location: the type's usual size, or its own outline when it has one (fields,
-- pastures, AND burgage plots with their yards). The first test tent stood on a plot's yard (2026-12-01): only the
-- type's usual size had been used for plots. (The actor's bounds are no help: one plot reported hundreds of metres.)
-- b must be a building (class checked by the caller).
local function reachOf(b, l, bt)
    local r = footprint(bt)
    pcall(function()
        local fp = b.FieldPoints
        local far = 0
        for i = 1, #fp do local p = fp[i]; local dd = d2(num(p.X), num(p.Y), l.X, l.Y); if dd > far then far = dd end end
        if far > 0 then
            if bt == 5 or bt == 10 then r = math.sqrt(far) else r = math.max(r, math.sqrt(far)) end
        end
    end)
    return r
end

-- w = { me, meName, region } as mod_companies' world(). Returns env (see Camp.candidates) without trees
-- (Camp.gatherTrees adds them; wantTrees ~= false does both at once).
function Camp.gather(w, wantTrees)
    local env = { buildings = {}, roads = {}, rivers = {}, borders = {}, trees = {}, mine = {} }
    local regionName = w.region:GetFullName()
    local sx, sy, sn, dists = 0, 0, 0, {}
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    local all = {}
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BM) then return end
            local l = b:K2_GetActorLocation()
            local bt = math.floor(num(b.Data.bType))
            local e = { x = l.X, y = l.Y, r = reachOf(b, l, bt), t = bt }
            all[#all + 1] = e
            local own = b.ownerPawn
            local reg = b.Region
            if valid(own) and own:GetFullName() == w.meName and valid(reg) and reg:GetFullName() == regionName then
                env.mine[#env.mine + 1] = e
                if bt ~= 5 and bt ~= 10 then sx, sy, sn = sx + l.X, sy + l.Y, sn + 1 end
            end
        end)
    end
    if sn == 0 then return nil, "no buildings of yours in the main region" end
    env.cx, env.cy = sx / sn, sy / sn
    for _, e in ipairs(env.mine) do if e.t ~= 5 and e.t ~= 10 then dists[#dists + 1] = math.sqrt(d2(e.x, e.y, env.cx, env.cy)) end end
    table.sort(dists)
    env.edge = dists[math.max(1, math.ceil(#dists * 0.8))] or 3000
    local reach2 = (env.edge + (CONFIG.RING_TO_M + 150) * 100) ^ 2
    env.reach2 = reach2
    for _, e in ipairs(all) do if d2(e.x, e.y, env.cx, env.cy) < reach2 then env.buildings[#env.buildings + 1] = e end end
    -- roads and this region's borders: spline points every 10 m (as the survey)
    for _, r in ipairs(FindAllOf("Road") or {}) do
        pcall(function()
            local sp = r.Spline
            local len = sp:GetSplineLength()
            if len < 200 then return end
            local border = r.isBorder == true
            local mine = false
            if border then
                pcall(function()
                    local a, b = r.regionA, r.regionB
                    mine = (valid(a) and a:GetFullName() == regionName) or (valid(b) and b:GetFullName() == regionName)
                end)
                if not mine then return end
            end
            local n = math.max(1, math.ceil(len / 1000))
            local px, py = nil, nil
            local hw = num(r.roadWidth)
            for i = 0, n do
                local p = sp:GetLocationAtDistanceAlongSpline(len * i / n, 1)
                if px and (d2(p.X, p.Y, env.cx, env.cy) < reach2 or d2(px, py, env.cx, env.cy) < reach2) then
                    local seg = { ax = px, ay = py, bx = p.X, by = p.Y, hw = hw }
                    if border then env.borders[#env.borders + 1] = seg else env.roads[#env.roads + 1] = seg end
                end
                px, py = p.X, p.Y
            end
        end)
    end
    for _, r in ipairs(FindAllOf("BP_River_C") or {}) do
        pcall(function()
            local sp = r.SplineComp
            local len = sp:GetSplineLength()
            local n = math.max(1, math.ceil(len / 1500))
            local w0 = num(sp:GetFloatPropertyAtSplinePoint(0, FName("RiverWidth")))
            local px, py = nil, nil
            for i = 0, n do
                local p = sp:GetLocationAtDistanceAlongSpline(len * i / n, 1)
                if px and (d2(p.X, p.Y, env.cx, env.cy) < reach2 or d2(px, py, env.cx, env.cy) < reach2) then
                    env.rivers[#env.rivers + 1] = { ax = px, ay = py, bx = p.X, by = p.Y, hw = w0 / 2 }
                end
                px, py = p.X, p.Y
            end
        end)
    end
    if wantTrees ~= false then Camp.gatherTrees(w, env) end
    return env
end
-- the region's trees (mod_events Walk.sampleTrees, with more samples), kept only near the ring
function Camp.gatherTrees(w, env)
    local ISM = classOf("/Script/Engine.InstancedStaticMeshComponent")
    local comps, total = {}, 0
    local reach2 = env.reach2 or (env.edge + (CONFIG.RING_TO_M + 150) * 100) ^ 2
    env.trees = {}
    pcall(function()
        local rf = w.region.regionalFoliage
        for i = 1, #rf do
            local c = rf[i]
            if isA(c, ISM) then
                local m = ""
                pcall(function() local sm = c.StaticMesh; if valid(sm) then m = sm:GetFName():ToString():lower() end end)
                local tree = (m:find("oak") or m:find("fir") or m:find("pine") or m:find("birch") or m:find("beech") or m:find("spruce") or m:find("tree"))
                    and not (m:find("shrub") or m:find("bush") or m:find("fallen") or m:find("stump") or m:find("stone") or m:find("rock"))
                if tree then
                    local okn, nn = pcall(function() return c:GetInstanceCount() end)
                    nn = okn and math.floor(num(nn)) or 0
                    if nn > 0 then comps[#comps + 1] = { c = c, n = nn }; total = total + nn end
                end
            end
        end
    end)
    local stride = math.max(1, math.ceil(total / CONFIG.TREE_SAMPLES))
    for _, e in ipairs(comps) do
        for k = 0, e.n - 1, stride do
            local out = {}
            local ok, got = pcall(function() return e.c:GetInstanceTransform(k, out, true) end)
            if ok and got then pcall(function()
                local tr = out.Translation
                if d2(num(tr.X), num(tr.Y), env.cx, env.cy) < reach2 then env.trees[#env.trees + 1] = { x = num(tr.X), y = num(tr.Y) } end
            end) end
        end
    end
    env.treeTotal, env.treeStride = total, stride
    return env
end

-- ground height at (x, y) by a line trace from high above (as the survey); nil when nothing was hit
function Camp.ground(world, x, y)
    local KSL = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local black = { R = 0, G = 0, B = 0, A = 0 }
    local hit = {}
    local was = KSL:LineTraceSingle(world, { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
    if not was then return nil end
    local z = nil
    pcall(function() z = num(hit.ImpactPoint.Z) end)
    return z
end
-- a candidate is flat when five traces (middle and four points at the camp's radius) differ by at most FLAT_CM
function Camp.flat(world, c)
    local R = CONFIG.RADIUS_M * 100
    local zs = {}
    for _, o in ipairs({ { 0, 0 }, { R, 0 }, { -R, 0 }, { 0, R }, { 0, -R } }) do
        local z = Camp.ground(world, c.x + o[1], c.y + o[2])
        if not z then return false, nil, "no ground" end
        zs[#zs + 1] = z
    end
    local lo, hi = math.min(table.unpack(zs)), math.max(table.unpack(zs))
    return hi - lo <= CONFIG.FLAT_CM, zs[1], math.floor(hi - lo)
end
-- the site record (plain values: it is kept in the band's record and follows the save)
local function siteOf(env, c, z, spread, regionKey)
    local near, nd = nil, nil
    for _, e in ipairs(env.mine) do
        if NAMES[e.t] then local dd = d2(e.x, e.y, c.x, c.y); if not nd or dd < nd then near, nd = NAMES[e.t], dd end end
    end
    local face = math.deg(math.atan(env.cy - c.y, env.cx - c.x))
    return { x = c.x, y = c.y, z = math.floor(z), faceYaw = math.floor(face), bearing = c.bearing, ring = c.ring,
        fromMiddle = math.floor(math.sqrt(d2(c.x, c.y, env.cx, env.cy)) / 100), near = near, byRoad = c.nearRoad == true,
        region = regionKey, flatCm = spread }
end

-- The choice of a spot, one piece per call, so that no single look takes long (measured whole: 52 ms gathering
-- and 52 ms choosing). P = { name, regionName (the band's arrival region, to camp on that side), others = { {x, y} },
-- phase }. Returns done, site or nil, why. P holds plain numbers only between calls.
function Camp.pickStep(w, P)
    if P.phase == nil or P.phase == "gather" then
        local env, why = Camp.gather(w, false)
        if not env then return true, nil, why end
        if P.regionName then
            pcall(function()
                for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
                    if valid(r) and r.regionName:ToString() == P.regionName then local l = r:K2_GetActorLocation(); env.toward = { x = l.X, y = l.Y } end
                end
            end)
        end
        for _, o in ipairs(P.others or {}) do env.buildings[#env.buildings + 1] = { x = o.x, y = o.y, r = CONFIG.RADIUS_M * 100, t = -1 } end
        P.env, P.regionKey, P.phase = env, w.region:GetFullName(), "trees"
        return false
    elseif P.phase == "trees" then
        Camp.gatherTrees(w, P.env)
        P.phase = "candidates"
        return false
    elseif P.phase == "candidates" then
        P.cands, P.rejected = Camp.candidates(P.env)
        P.idx, P.tries, P.phase = 0, 0, "flat"
        P.env.trees = nil                             -- not needed any more (and large)
        if #P.cands == 0 then return true, nil, "no open ground found round the village" end
        return false
    end
    local world = Bridge.world()
    local n = 0
    while P.idx < #P.cands and P.tries < CONFIG.MAX_TRIES and n < (P.perLook or CONFIG.FLAT_PER_LOOK) do
        P.idx, P.tries, n = P.idx + 1, P.tries + 1, n + 1
        local c = P.cands[P.idx]
        local ok, z, spread = Camp.flat(world, c)
        if ok then return true, siteOf(P.env, c, z, spread, P.regionKey) end
        P.why = "ground too steep or uneven (" .. tostring(spread) .. " cm)"
    end
    if P.idx >= #P.cands or P.tries >= CONFIG.MAX_TRIES then return true, nil, P.why or "no open ground found round the village" end
    return false
end
-- the whole choice at once (dry run and camp_spot only): site or nil, why, info
function Camp.pick(w, towardName, others)
    local P = { regionName = towardName, others = others, perLook = CONFIG.MAX_TRIES }
    local t0 = os.clock()
    local done, site, why = false, nil, nil
    for _ = 1, 10 do
        done, site, why = Camp.pickStep(w, P)
        if P.phase == "trees" and not P.msGather then P.msGather = math.floor((os.clock() - t0) * 1000) end
        if done then break end
    end
    local env = P.env
    return site, why, { candidates = P.cands and #P.cands or 0, rejected = P.rejected, tries = P.tries, msGather = P.msGather,
        msAll = math.floor((os.clock() - t0) * 1000),
        env = env and { middle = { math.floor(env.cx), math.floor(env.cy) }, edgeM = math.floor(env.edge / 100), buildings = #env.buildings,
            roads = #env.roads, rivers = #env.rivers, borders = #env.borders, treeTotal = env.treeTotal, treeStride = env.treeStride } or nil }
end

-- a new building, field or road too close to the camp (any owner): the band moves
function Camp.crowded(site)
    if type(site) ~= "table" or not site.x then return false end
    local R = CONFIG.RADIUS_M * 100 + 300
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        local hitNow = false
        pcall(function()
            if not isA(b, BM) then return end
            local l = b:K2_GetActorLocation()
            if d2(l.X, l.Y, site.x, site.y) < (reachOf(b, l, math.floor(num(b.Data.bType))) + R) ^ 2 then hitNow = true end
        end)
        if hitNow then return true end
    end
    return false
end

-- ---------------------------------------------------------------- the camp's actors
-- Session state only: actor and widget paths (strings), never objects.
--   camps[name] = { pieces = { { path, mesh, x, y } }, site = { x, y, z }, world, title, lit }
--   test = the same for the developer's test camp (steps camp_full / camp_strike); panels = the widgets
Bridge = Bridge or {}
Bridge.G = Bridge.G or {}
Bridge.G.companyCamp = Bridge.G.companyCamp or { camps = {} }
local S = Bridge.G.companyCamp
S.camps = S.camps or {}
S.panels = S.panels or {}

local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
-- the world the game shows now (the player's pawn in the map, as the core's records do); nil in the main menu
local function worldNow()
    local key = nil
    pcall(function()
        local p = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if valid(p) then key = p:GetFullName() end
    end)
    return key
end
Camp.worldNow = worldNow
-- Another game was loaded: the old world's actors died with it, and their paths may name something else in the new
-- world (a map's own StaticMeshActor_N). They are never looked up again: everything about them is forgotten.
local function forgetOldWorld(key)
    if key and S.worldKey ~= key then
        S.camps, S.test, S.pick, S.worldKey, S.looks = {}, nil, nil, key, 0
        S.show = nil
        S.testSite, S.testActor, S.noTentUntil = nil, nil, nil
        return true
    end
    return false
end
Camp.forgetOldWorld = forgetOldWorld

-- one piece: a plain StaticMeshActor with one of the game's meshes. Returns { path, mesh, x, y } or nil and why.
-- scale (a number; nil or 1: the mesh's own size): SetActorScale3D right after the mesh is set (see Camp.SCALE);
-- the piece's record then carries it ({ ..., scale = 1.6 }), which is how Camp.rescale knows it has been done.
function Camp.spawnPiece(world, meshPath, x, y, z, yaw, scale)
    local SMA = classOf("/Script/Engine.StaticMeshActor")
    local mesh = classOf(meshPath)                         -- StaticFindObject: only if already loaded
    if not SMA then return nil, "no StaticMeshActor class" end
    if not mesh then return nil, "mesh not loaded: " .. meshPath end
    local a = world:SpawnActor(SMA, { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = yaw, Roll = 0 })
    if not valid(a) then return nil, "SpawnActor gave nothing" end
    local p = pathOf(a)
    local ok, e = pcall(function()
        local c = a.StaticMeshComponent
        c:SetMobility(2)                                   -- Movable: a registered Static component refuses a new mesh
        c:SetStaticMesh(mesh)
        if scale and scale ~= 1 then a:SetActorScale3D({ X = scale, Y = scale, Z = scale }) end   -- (it grows from its own foot: the place stays)
        a:SetActorEnableCollision(false)                   -- cursor, camera and unit traces pass through
    end)
    if not ok then pcall(function() a:K2_DestroyActor() end); return nil, tostring(e) end
    return { path = p, mesh = meshPath, x = math.floor(x), y = math.floor(y), scale = (scale and scale ~= 1) and scale or nil }
end

-- The actor of a piece, only when it is certainly ours: in this world, a plain StaticMeshActor that is not a
-- building part, carrying the mesh we gave it, standing where we put it.
local function pieceActor(rec, piece)
    if type(rec) ~= "table" or type(piece) ~= "table" or not piece.path then return nil end
    if rec.world ~= S.worldKey or S.worldKey ~= worldNow() then return nil end
    local ok, a = pcall(StaticFindObject, piece.path)
    if not (ok and valid(a)) then return nil end
    if not isA(a, classOf("/Script/Engine.StaticMeshActor")) or isA(a, classOf("/Script/ManorLords.SMBuilding")) then return nil end
    local mine = false
    pcall(function()
        local sm = a.StaticMeshComponent.StaticMesh
        if not (valid(sm) and pathOf(sm) == piece.mesh) then return end
        local l = a:K2_GetActorLocation()
        mine = math.abs(num(l.X) - num(piece.x)) < 100 and math.abs(num(l.Y) - num(piece.y)) < 100
    end)
    return mine and a or nil
end
-- A camp of ours that stands from before Camp.SCALE was written or changed (the plugin's file was loaded again
-- while it stood): each piece whose record does not carry the scale its mesh should have gets it now. Only on an
-- actor pieceActor proves to be ours (its mesh and its place: a scale changes neither, so the proof holds before
-- and after). The places stay as they were pitched. Decided from the records alone, with no read of the game: a
-- piece once set says so in its record; setting the same number twice changes nothing. Returns how many were set.
local function scaleByMesh()
    local by = {}
    for kind, path in pairs(Camp.MESH) do by[path] = Camp.scaleOf(kind) end
    return by
end
function Camp.rescale(rec)
    if type(rec) ~= "table" then return 0 end
    local sig = Camp.scaleOf("tentA") .. "/" .. Camp.scaleOf("tentB") .. "/" .. Camp.scaleOf("tentC")
    if rec.scaled == sig then return 0 end                  -- (looked at before with these numbers: nothing is looked up)
    local by, n, left = scaleByMesh(), 0, 0
    for _, p in ipairs(rec.pieces or {}) do
        local want = by[p.mesh] or 1
        if (tonumber(p.scale) or 1) ~= want then
            local a = pieceActor(rec, p)
            if a and pcall(function() a:SetActorScale3D({ X = want, Y = want, Z = want }) end) then
                p.scale = want ~= 1 and want or nil
                n = n + 1
            elseif a then left = left + 1 end              -- (the call failed: tried again at the next look)
        end
    end
    if left == 0 then rec.scaled = sig end
    if n > 0 then log("tents of a standing camp set to the size of Camp.SCALE: " .. n .. " pieces") end
    return n
end
local function standingCount(rec)
    local n = 0
    for _, p in ipairs(type(rec) == "table" and rec.pieces or {}) do if pieceActor(rec, p) then n = n + 1 end end
    return n
end
-- take a camp record's pieces away (proven: K2_DestroyActor); returns how many were taken down
local function strikeRec(rec)
    local n = 0
    for _, p in ipairs(type(rec) == "table" and rec.pieces or {}) do
        local a = pieceActor(rec, p)
        if a and pcall(function() a:K2_DestroyActor() end) then n = n + 1 end
    end
    return n
end
function Camp.strike(name)
    local rec = S.camps[name]
    S.camps[name] = nil
    if S.show == name then S.show = nil end
    return strikeRec(rec)
end
-- every camp the mod made this session (the bands' and the test camp); the widgets go too
function Camp.strikeAll()
    local n = 0
    for name in pairs(S.camps) do n = n + Camp.strike(name) end
    if S.test then n = n + strikeRec(S.test); S.test = nil end
    S.pick = nil
    if Camp.ui then pcall(Camp.ui.hideAll) end
    return n
end
-- anything to take down or close?
function Camp.any() return next(S.camps) ~= nil or S.test ~= nil or S.pick ~= nil or next(S.panels) ~= nil end
function Camp.anyPitched()
    for _, rec in pairs(S.camps) do if rec.world == S.worldKey and #(rec.pieces or {}) > 0 then return true end end
    return false
end
function Camp.isPitched(name) local rec = S.camps[name]; return type(rec) == "table" and rec.world == S.worldKey and #(rec.pieces or {}) > 0 end
function Camp.standing(name) return standingCount(S.camps[name]) end
function Camp.record(name) return S.camps[name] end

local function anyTent() return classOf(Camp.MESH.tentA) or classOf(Camp.MESH.tentB) or classOf(Camp.MESH.tentC) end
-- put a camp up at site (n tents). Returns its record (pieces may be fewer than the layout: a missing mesh is skipped).
local function pitchRec(site, nTents, seed, title)
    local rec = { pieces = {}, site = { x = site.x, y = site.y, z = site.z }, world = S.worldKey, title = title, at = os.time() }
    -- without a single tent mesh loaded (a game with no hunting camp), no camp: the words still say where they are
    if not anyTent() then rec.lastWhy = "no tent mesh loaded"; return rec end
    local world = Bridge.world()
    for _, piece in ipairs(Camp.layout(nTents, seed, site.faceYaw)) do
        local x, y = site.x + piece.dx, site.y + piece.dy
        local z = Camp.ground(world, x, y) or site.z
        local p, why = Camp.spawnPiece(world, Camp.MESH[piece.kind], x, y, z, (piece.yaw or 0), piece.scale)
        if p then rec.pieces[#rec.pieces + 1] = p else rec.lastWhy = why end
    end
    rec.scaled = Camp.scaleOf("tentA") .. "/" .. Camp.scaleOf("tentB") .. "/" .. Camp.scaleOf("tentC")   -- (see Camp.rescale)
    return rec
end
function Camp.pitch(name, site, nTents, seed, title)
    forgetOldWorld(worldNow())
    if S.camps[name] then Camp.strike(name) end
    local rec = pitchRec(site, nTents, seed, title)
    S.camps[name] = rec
    return #rec.pieces, rec.lastWhy
end
-- ---------------------------------------------------------------- a camp put up to be looked at (steps camp_show / camp_hide)
-- ONE camp, pitched by Camp.pitch (the proven builder) at a spot chosen as for a real visit, under a band's name,
-- its record marked test = true. It is nobody's visit: there is no entry for it in the companies' records (L.camp),
-- so no arrival message, no trade, no followers, no hire, no day of leaving and nothing in the save follow from it.
-- The module's look leaves it standing (it would strike any other camp without a visit) until a real camp is
-- wanted: then it gives way. The mouse finds it like any camp (the hover card); a click opens nothing.
function Camp.shown()
    local name = S.show
    local rec = name and S.camps[name] or nil
    if type(rec) == "table" and rec.test == true and rec.world == S.worldKey then return name, rec end
    return nil
end
function Camp.isTest(name) local rec = S.camps[name]; return type(rec) == "table" and rec.test == true end
-- a camp of a real visit that stands now, or a spot being chosen for one: its band's name, else nil
function Camp.realStanding()
    for name, rec in pairs(S.camps) do
        if not rec.test and rec.world == S.worldKey and #(rec.pieces or {}) > 0 then return name end
    end
    return S.pick and S.pick.name or nil
end
function Camp.show(name, site, nTents, seed, title)
    forgetOldWorld(worldNow())
    if Camp.realStanding() then return 0, "a real camp stands" end
    if Camp.shown() then return 0, "a camp put up to be looked at stands already" end
    if S.camps[name] then return 0, "a camp stands under that name" end
    local n, why = Camp.pitch(name, site, nTents, seed, title)
    local rec = S.camps[name]
    if n == 0 then S.camps[name] = nil; return 0, why or "no piece could be put up" end
    rec.test = true
    rec.site.faceYaw = site.faceYaw
    S.show = name
    return n, why
end
-- strikes exactly that camp: returns how many pieces came down and its band's name, or nil when none stands
function Camp.hide()
    local name = Camp.shown()
    if not name then S.show = nil; return nil end
    S.show = nil
    return Camp.strike(name), name
end

-- ---------------------------------------------------------------- the module's look (called from mod_companies' tick)
-- w = mod_companies' world(); L = its level data (L.camp[name] = cp). Writes cp.site (plain values: it follows the
-- save). hash = mod_companies' hash, titleOf(name) the band's title. At most one piece of heavy work per look (one
-- step of a choice, or one pitch). Returns what happened: { { kind = "picked" | "failed" | "pitched" | "struck" |
-- "moved", name, site, why, pieces } }.
local function wanted(cp, day)
    return type(cp) == "table" and cp.welcomed == true and not cp.barred and not cp.hired and (cp.leave or day) >= day
end
Camp.wanted = wanted
local function sameSite(rec, site)
    return type(rec) == "table" and type(rec.site) == "table" and type(site) == "table" and rec.site.x == site.x and rec.site.y == site.y
end
function Camp.update(w, L, hash, titleOf)
    local ev = {}
    if not CONFIG.ENABLED then return ev end
    local key = worldNow()
    if not key then return ev end
    forgetOldWorld(key)
    S.looks = (S.looks or 0) + 1
    local regionKey = w.region:GetFullName()
    -- what is no longer wanted comes down (a band gone from the records, hired, barred, past its day, or moved)
    local realWanted = false
    for _, cp in pairs(L.camp) do if wanted(cp, w.day) then realWanted = true end end
    for name, rec in pairs(S.camps) do
        local cp = L.camp[name]
        local why = nil
        if rec.test then
            -- the camp put up to be looked at (the step camp_show) is no band's visit: it stays until a real camp is
            -- wanted, then it goes without a word (no event: nothing is written or told about it)
            if realWanted then Camp.strike(name); log("the camp put up to be looked at gave way to a real camp") end
        elseif not cp then why = "gone"
        elseif not wanted(cp, w.day) then why = cp.hired and "hired" or (cp.barred and "barred" or "left")
        elseif type(cp.site) ~= "table" or cp.site.failed or not sameSite(rec, cp.site) then why = "moved" end
        if why then
            local n = Camp.strike(name)
            ev[#ev + 1] = { kind = "struck", name = name, why = why, pieces = n }
        end
    end
    -- a camp that stands from before the tents' size was written or changed gets it now (records only: see Camp.rescale)
    for _, rec in pairs(S.camps) do pcall(Camp.rescale, rec) end
    -- a choice in progress: its next piece
    local P = S.pick
    if P then
        local cp = L.camp[P.name]
        if P.world ~= S.worldKey or not wanted(cp, w.day) or (P.regionKey and P.regionKey ~= regionKey) then
            S.pick = nil
        else
            local done, site, why = Camp.pickStep(w, P)
            if done then
                S.pick = nil
                if site then
                    cp.site = site
                    ev[#ev + 1] = { kind = "picked", name = P.name, site = site }
                else
                    cp.site = { failed = tostring(why), region = regionKey, day = w.day }
                    ev[#ev + 1] = { kind = "failed", name = P.name, why = tostring(why) }
                end
            end
            return ev
        end
    end
    local names = {}
    for name in pairs(L.camp) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local cp = L.camp[name]
        if wanted(cp, w.day) then
            if type(cp.site) ~= "table" or cp.site.region ~= regionKey then
                -- once per welcome: the spot is kept in the band's record (and with it in the save)
                local others = {}
                for other, ocp in pairs(L.camp) do
                    if other ~= name and type(ocp.site) == "table" and ocp.site.x then others[#others + 1] = { x = ocp.site.x, y = ocp.site.y } end
                end
                cp.site = nil
                S.pick = { name = name, world = S.worldKey, regionName = cp.region, others = others, phase = "gather" }
                local done, site, why = Camp.pickStep(w, S.pick)
                if done then
                    S.pick = nil
                    if site then cp.site = site; ev[#ev + 1] = { kind = "picked", name = name, site = site }
                    else cp.site = { failed = tostring(why), region = regionKey, day = w.day }; ev[#ev + 1] = { kind = "failed", name = name, why = tostring(why) } end
                end
                return ev
            elseif cp.site.failed then
                if w.day - (cp.site.day or w.day) >= CONFIG.PICK_RETRY_DAYS then cp.site = nil end
            elseif not S.camps[name] then
                if CONFIG.SPAWN and (S.looks >= (S.noTentUntil or 0)) then
                    local units = type(cp.units) == "table" and #cp.units or 2
                    local rec = pitchRec(cp.site, units + 1, hash and hash(name) or 0, titleOf and titleOf(name) or name)
                    if #rec.pieces > 0 then
                        S.camps[name] = rec
                        ev[#ev + 1] = { kind = "pitched", name = name, pieces = #rec.pieces, why = rec.lastWhy }
                    else
                        S.noTentUntil = S.looks + CONFIG.PITCH_RETRY_LOOKS
                        ev[#ev + 1] = { kind = "nopitch", name = name, why = rec.lastWhy }
                    end
                    return ev
                end
            elseif S.looks % CONFIG.CROWD_CHECK_LOOKS == 0 and Camp.crowded(cp.site) then
                local n = Camp.strike(name)
                cp.site = nil                                 -- chosen again from the next look
                ev[#ev + 1] = { kind = "moved", name = name, pieces = n }
                return ev
            elseif S.looks % CONFIG.CHECK_STANDING_LOOKS == 0 and standingCount(S.camps[name]) * 2 < #(S.camps[name].pieces or {}) then
                Camp.strike(name)                             -- most pieces gone (not by us): put up again at the next look
                ev[#ev + 1] = { kind = "struck", name = name, why = "pieces missing" }
                return ev
            end
        end
    end
    return ev
end
function Camp.picking() return S.pick and S.pick.name or nil, S.pick and S.pick.phase or nil end

-- ---------------------------------------------------------------- the screen: mouse, projection, plain game view
local function layoutLib() return classOf("/Script/UMG.Default__WidgetLayoutLibrary") end
local function widgetLib() return classOf("/Script/UMG.Default__WidgetBlueprintLibrary") end
local function controller() local pc = FindFirstOf("PlayerController"); return valid(pc) and pc or nil end
local UI = {}
Camp.ui = UI
-- the viewport: wl, pc, scale, width, height (pixels)
function UI.view()
    local wl, pc = layoutLib(), controller()
    if not (wl and pc) then return nil end
    local size = wl:GetViewportSize(pc)
    local scale = num(wl:GetViewportScale(pc)); if scale <= 0 then scale = 1 end
    return wl, pc, scale, num(size.X), num(size.Y)
end
-- the mouse in pixels (the library gives it without the screen's scaling, as mod_villager found)
function UI.mouse()
    local wl, pc, scale = UI.view()
    if not wl then return nil end
    local ok, m = pcall(function() return wl:GetMousePositionOnViewport(pc) end)
    if not ok or not m then return nil end
    return num(m.X) * scale, num(m.Y) * scale
end
-- a world point on the screen (pixels) or nil when it is behind the camera
function UI.project(pc, x, y, z)
    local out = {}
    local ok, r = pcall(function() return pc:ProjectWorldLocationToScreen({ X = x, Y = y, Z = z }, out, false) end)
    if not ok or r == false or out.X == nil then return nil end
    return num(out.X), num(out.Y)
end
-- a camp's middle on the screen and its radius there (from points at the camp's radius), pixels
function UI.campOnScreen(pc, site)
    if type(site) ~= "table" or not site.x then return nil end
    local z = num(site.z) + 120
    local cx, cy = UI.project(pc, site.x, site.y, z)
    if not cx then return nil end
    local R = CONFIG.RADIUS_M * 100
    local rad = 0
    for _, o in ipairs({ { R, 0 }, { -R, 0 }, { 0, R }, { 0, -R } }) do
        local px, py = UI.project(pc, site.x + o[1], site.y + o[2], z)
        if px then rad = math.max(rad, math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)) end
    end
    if rad <= 0 then return nil end
    return cx, cy, rad
end
-- The plain game: no map view, no cinematic, the game's main UI in its gameplay mode (reads proven by the villager
-- card). For a click also: the ordinary cursor (not attack, build, the magnifying glass over a villager ...) and
-- nobody under the cursor.
function Camp.plainView(forClick)
    local ok, yes = pcall(function()
        local pawn = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if not valid(pawn) then return false end
        if pawn.mapViewMode == true or pawn.cinematicMode == true or num(pawn.currentUIMode) ~= 0 then return false end
        if forClick then
            if num(pawn.cursorMode) ~= 0 then return false end
            if valid(pawn.hoverUnit) then return false end
        end
        return true
    end)
    return ok and yes == true
end
-- the camp under the mouse: its band's name (nearest middle within the camp's radius on the screen), or nil
function Camp.underMouse(mx, my)
    if not Camp.anyPitched() then return nil end
    local wl, pc, scale, vw, vh = UI.view()
    if not wl then return nil end
    if not mx then mx, my = UI.mouse() end
    if not mx then return nil end
    if my < vh * CONFIG.CLICK_TOP or my > vh * CONFIG.CLICK_BOTTOM then return nil end
    local best, bd = nil, nil
    for name, rec in pairs(S.camps) do
        if rec.world == S.worldKey and #(rec.pieces or {}) > 0 then
            local cx, cy, rad = UI.campOnScreen(pc, rec.site)
            if cx then
                local d = math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2)
                if d <= rad and (not bd or d < bd) then best, bd = name, d end
            end
        end
    end
    return best
end

-- ---------------------------------------------------------------- widgets: a card and the game's own buttons
-- S.panels[key] = { card = full name, buttons = { { name, id, label, rect } }, rect, near = site, z }
local CARD_CLASS = "/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C"
local BUTTON_CLASS = "/Game/UI/Common/menuButton.menuButton_C"
local function byName(cls, full)
    if not full then return nil end
    for _, x in ipairs(FindAllOf(cls) or {}) do if valid(x) and x:GetFullName() == full then return x end end
    return nil
end
local function removeWidget(cls, full)
    local x = byName(cls, full)
    if x then pcall(function() x:RemoveFromParent() end) end
end
function UI.isOpen(key) return S.panels[key] ~= nil end
function UI.hide(key)
    local P = S.panels[key]
    S.panels[key] = nil
    if type(P) ~= "table" then return end
    removeWidget("BigTooltipGeneric_C", P.card)
    for _, b in ipairs(P.buttons or {}) do removeWidget("menuButton_C", b.name) end
end
function UI.hideAll() for key in pairs(S.panels) do UI.hide(key) end end
-- set size and place of a panel: beside its camp on the screen (or in the middle), buttons in a column below the card
function UI.place(key)
    local P = S.panels[key]
    if not P then return false end
    local card = byName("BigTooltipGeneric_C", P.card)
    if not card then UI.hide(key); return false end
    local wl, pc, scale, vw, vh = UI.view()
    if not wl then return false end
    local ds = card:GetDesiredSize()
    local cw, ch = num(ds and ds.X), num(ds and ds.Y)
    P.guessed = cw <= 0 or ch <= 0
    if P.guessed then cw, ch = 460, (#(P.buttons or {}) > 0 and 300 or 140) end
    card:SetAnchorsInViewport({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
    card:SetDesiredSizeInViewport({ X = cw, Y = ch })
    local gap = 6 * scale
    local total = ch * scale
    local bws = {}
    for i, b in ipairs(P.buttons or {}) do
        local bw = byName("menuButton_C", b.name)
        local bh = 46
        if bw then local bd = bw:GetDesiredSize(); if bd and num(bd.Y) > 0 then bh = num(bd.Y) end end
        bws[i] = { w = bw, h = bh }
        total = total + gap + bh * scale
    end
    local margin = 24 * scale
    local x, y
    local cx, cy, rad = nil, nil, nil
    if P.near then cx, cy, rad = UI.campOnScreen(pc, P.near) end
    if cx then
        x = cx + rad + 20 * scale
        if x + cw * scale > vw - margin then x = cx - rad - 20 * scale - cw * scale end
        y = cy - total / 2
    else
        x, y = (vw - cw * scale) / 2, (vh - total) / 2
    end
    x = math.max(margin, math.min(vw - cw * scale - margin, x))
    y = math.max(vh * CONFIG.CLICK_TOP, math.min(vh * CONFIG.CLICK_BOTTOM - total, y))
    card:SetPositionInViewport({ X = x, Y = y }, true)
    P.rect = { x = x, y = y, w = cw * scale, h = ch * scale }
    local by = y + ch * scale + gap
    for i, b in ipairs(P.buttons or {}) do
        local e = bws[i]
        if e and e.w then
            e.w:SetAnchorsInViewport({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
            e.w:SetDesiredSizeInViewport({ X = cw, Y = e.h })
            e.w:SetPositionInViewport({ X = x, Y = by }, true)
            b.rect = { x = x, y = by, w = cw * scale, h = e.h * scale }
        else
            b.rect = nil
        end
        by = by + e.h * scale + gap
    end
    return true
end
-- The game measures a widget only after its new text has been laid out (mod_villager, 2026-12-01): a quarter of a
-- second later, measure again and place from the real size.
function UI.refitSoon(key)
    if not Bridge.after then return end
    Bridge.after(250, function() if S.panels[key] then UI.place(key) end end)   -- on the game thread (no timer thread)
end
-- spec = { header, body, buttons = { { id, label } }, near = site or nil }. Returns true when shown.
function UI.show(key, spec)
    local wl, pc = UI.view()
    local l = widgetLib()
    if not (wl and pc and l) then return false, "no viewport" end
    local P = S.panels[key] or { buttons = {} }
    S.panels[key] = P
    P.near, P.z = spec.near, spec.z or CONFIG.CARD_Z
    local card = byName("BigTooltipGeneric_C", P.card)
    if not card then
        local cls = classOf(CARD_CLASS)
        if not cls then S.panels[key] = nil; return false, "the card is not loaded" end
        card = l:Create(pc, cls, pc)
        if not valid(card) then S.panels[key] = nil; return false, "Create gave nothing" end
        P.card = card:GetFullName()
        card:AddToViewport(P.z)
        card:SetVisibility(3)                              -- HitTestInvisible: the card itself never takes a click
    end
    pcall(function() card.HeaderTextBlock:SetText(FText(spec.header or "")) end)
    pcall(function() card.descr_RichTxt:SetText(FText(spec.body or "")) end)
    local want = spec.buttons or {}
    local made = {}
    for i, b in ipairs(want) do
        local e = P.buttons[i]
        local bw = e and byName("menuButton_C", e.name) or nil
        if not bw then
            local cls = classOf(BUTTON_CLASS)
            bw = cls and l:Create(pc, cls, pc) or nil
            if not valid(bw) then break end
            bw:AddToViewport(P.z + 1)                      -- a real button: it takes the click, so the click does not also land in the world
            e = { name = bw:GetFullName() }
        end
        e.id, e.label = b.id, b.label
        -- the label is set after the button is on screen (building it fills it from its own text key)
        pcall(function() bw.TextBlock:SetText(FText(b.label)) end)
        made[#made + 1] = e
    end
    for i = #made + 1, #P.buttons do removeWidget("menuButton_C", P.buttons[i].name) end
    P.buttons = made
    UI.place(key)
    UI.refitSoon(key)
    return true
end
-- what is under the mouse of a panel: a button's id, "card", or nil
function UI.hit(key, mx, my)
    local P = S.panels[key]
    if not P then return nil end
    local function inside(r) return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h end
    for _, b in ipairs(P.buttons or {}) do if inside(b.rect) then return b.id end end
    if inside(P.rect) then return "card" end
    return nil
end

-- ---------------------------------------------------------------- the outline (NEVER RUN: steps camp_light_*)
-- The game draws its outlines with a post-process material on the map's PostProcessVolume
-- (/Game/NotStronghold/Engine/OutlineMat, read 2026-12-01), which works from custom depth (FHISM rows carry a
-- CustomDepth number; the pawn has updateResourceOutlines). Building parts at rest render no custom depth
-- (300 of 300 read: false/0). What the game sets on a hovered or selected building is read by camp_outline_read.
-- on: SetRenderCustomDepth(on) on every piece; stencil >= 0 also SetCustomDepthStencilValue(stencil).
function Camp.light(name, on, stencil)
    local rec = (name == "test") and S.test or S.camps[name]
    if type(rec) ~= "table" or rec.lit == on then return 0 end
    local n = 0
    for _, p in ipairs(rec.pieces or {}) do
        local a = pieceActor(rec, p)
        if a and pcall(function()
            local c = a.StaticMeshComponent
            c:SetRenderCustomDepth(on == true)
            if on and stencil and stencil >= 0 then c:SetCustomDepthStencilValue(math.floor(stencil)) end
        end) then n = n + 1 end
    end
    rec.lit = on == true
    return n
end
-- light the camp of want (or none), put out every other
function Camp.lightOnly(want, stencil)
    for name, rec in pairs(S.camps) do
        local on = name == want
        if (rec.lit == true) ~= on then Camp.light(name, on, stencil) end
    end
end

-- ---------------------------------------------------------------- the game's own hire screen (NEVER RUN: camp_open_hire)
-- Read 2026-12-01 (reads only): MainUICPP_C (one, in the game instance) holds mercenaryScreen
-- (/Game/UI/Mercenary_Hire/mercenaryScreen.mercenaryScreen_C: Open, Close, updateCompanies, HireConfirmation) and
-- W_HUD_ArmyPanelV2 (/Game/UI/HUD/W_HUD_ArmyPanelV2.W_HUD_ArmyPanelV2_C), whose HireMercenariesButton's click
-- event is BndEvt__W_HUD_ArmyPanelV2_HireMercenariesButton_K2Node_ComponentBoundEvent_0_OnClicked__DelegateSignature.
-- Hiring itself stays the game's act on its own screen (engine:hireMercs is never called by the mod).
local MERC_SCREEN = "/Game/UI/Mercenary_Hire/mercenaryScreen.mercenaryScreen_C"
local ARMY_PANEL = "/Game/UI/HUD/W_HUD_ArmyPanelV2.W_HUD_ArmyPanelV2_C"
local HIRE_CLICK = "BndEvt__W_HUD_ArmyPanelV2_HireMercenariesButton_K2Node_ComponentBoundEvent_0_OnClicked__DelegateSignature"
local function mainUI()
    for _, o in ipairs(FindAllOf("MainUICPP_C") or {}) do
        if valid(o) and o:GetFullName():find("/Engine/Transient", 1, true) then return o end
    end
    return nil
end
local function hireParts()
    local ui = mainUI()
    if not ui then return nil, "no main UI" end
    local screen, panel, button = nil, nil, nil
    pcall(function() local s = ui.mercenaryScreen; if isA(s, classOf(MERC_SCREEN)) then screen = s end end)
    pcall(function() local p = ui.W_HUD_ArmyPanelV2; if isA(p, classOf(ARMY_PANEL)) then panel = p end end)
    if panel then pcall(function() local b = panel.HireMercenariesButton; if valid(b) then button = b end end) end
    return { ui = ui, screen = screen, panel = panel, button = button }
end
function Camp.hireRead()
    local parts, why = hireParts()
    if not parts then return { ok = false, error = why } end
    local out = { ok = parts.screen ~= nil, mainUI = parts.ui:GetFullName(), screen = parts.screen and parts.screen:GetFullName() or "none",
        armyPanel = parts.panel and "found" or "none", hireButton = parts.button and "found" or "none" }
    pcall(function() out.screenVisibility = tostring(parts.screen:GetVisibility()) end)
    pcall(function() out.screenInViewport = tostring(parts.screen:IsInViewport()) end)
    out.clickEvent = classOf(ARMY_PANEL .. ":" .. HIRE_CLICK) ~= nil
    out.openFn = classOf(MERC_SCREEN .. ":Open") ~= nil
    return out
end
-- how = "button": what a click on the army panel's Hire Mercenaries button does; "screen": mercenaryScreen:Open()
function Camp.openHire(how)
    local parts, why = hireParts()
    if not parts then return false, why end
    if how == "screen" then
        if not parts.screen then return false, "no mercenary screen" end
        log("mercenaryScreen:Open()")
        local ok, e = pcall(function() parts.screen:Open() end)
        return ok, ok and "opened" or tostring(e)
    end
    if not (parts.panel and parts.button) then return false, "no army panel or hire button" end
    log("W_HUD_ArmyPanelV2:" .. HIRE_CLICK .. "(HireMercenariesButton)")
    local ok, e = pcall(function() parts.panel[HIRE_CLICK](parts.panel, parts.button) end)
    return ok, ok and "clicked" or tostring(e)
end
function Camp.closeHire()
    local parts, why = hireParts()
    if not (parts and parts.screen) then return false, why or "no mercenary screen" end
    log("mercenaryScreen:Close()")
    local ok, e = pcall(function() parts.screen:Close() end)
    return ok, ok and "closed" or tostring(e)
end

-- ---------------------------------------------------------------- dry run (read only; proven calls only)
-- From Invoke-Game: local C = loadfile(Bridge.dir .. "plugins/companies/camp.lua")()
--                   return Bridge.json(C.dry())
function Camp.dry(args)
    args = args or {}
    local me = Bridge.playerPawn(true)
    if not valid(me) then return { ok = false, error = "no game" } end
    local meName = me:GetFullName()
    local region, people = nil, -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function() local own = r.ownerPawn; if valid(own) and own:GetFullName() == meName then local n = num(r:getNumTotalPopulation()); if n > people then region, people = r, n end end end)
    end
    if not region then return { ok = false, error = "no region" } end
    local w = { me = me, meName = meName, region = region }
    local site, why, info = Camp.pick(w, args.toward)
    local meshes = {}
    for k, p in pairs(Camp.MESH) do meshes[k] = classOf(p) ~= nil end
    return { ok = site ~= nil, region = region.regionName:ToString(), site = site, why = why, words = site and Camp.words(site) or nil,
        info = info, meshesLoaded = meshes, layout = site and Camp.layout(3, 7, site.faceYaw) or nil }
end

-- ---------------------------------------------------------------- the step ladder (companies_step { step = "camp_..." })
-- One kind of call per request, logged first with Bridge.log. camp_dialog and camp_dialog_close are handled by
-- mod_companies (they need its words and prices).
Camp.STEPS = {
    { "camp_spot", "read only: choose the camp's spot round your village and say where (line traces, as the survey)" },
    { "camp_actor", "PROVEN 2026-12-01: world:SpawnActor(StaticMeshActor) at the spot, nothing else" },
    { "camp_mobility", "PROVEN: SetMobility(2) on the test actor's StaticMeshComponent" },
    { "camp_mesh", "PROVEN: SetStaticMesh(hunter's tent) on it" },
    { "camp_nocollide", "PROVEN: SetActorEnableCollision(false) on it" },
    { "camp_strike_test", "PROVEN: K2_DestroyActor on the test actor" },
    { "camp_full", "PROVEN: the whole camp at the spot (about 12 pieces), as a test camp the module leaves alone" },
    { "camp_strike", "PROVEN: take the test camp down" },
    { "camp_show", "proven calls only (go): ONE camp to look at, pitched by the proven builder at the spot a real visit would use (chosen now, as for a welcomed band), under a band's name: { company = '...' } (else the first of the game's offer). No visit: no message, no deals, no leaving day, nothing in the save. Refused while a real camp stands or is wanted. Without go: what it would pitch and where" },
    { "camp_hide", "proven call (go): strikes exactly the camp of camp_show. Without go: which camp stands and where" },
    { "camp_hover", "read only: the camp under the mouse now, each camp's middle and radius on the screen, the cursor and UI mode" },
    { "camp_dialog", "proven calls only: open a camp's dialog as a click would: { company = '...' } (else the first camp standing)" },
    { "camp_dialog_close", "proven calls only: close the camp's dialog and the hover card" },
    { "camp_hire_read", "read only: the game's main UI, its mercenary screen, the army panel's Hire Mercenaries button" },
    { "camp_open_hire", "NEVER RUN: open the game's hire screen: { how = 'button' } (the army panel's Hire Mercenaries click event) or { how = 'screen' } (mercenaryScreen:Open()); then CAMP_HIRE_OPENS = that word" },
    { "camp_close_hire", "NEVER RUN: mercenaryScreen:Close() (the screen also has its own close button)" },
    { "camp_outline_read", "read only: select (click) one of your buildings first; reads custom depth and stencil on its parts (what the game's outline uses)" },
    { "camp_light_depth", "NEVER RUN: SetRenderCustomDepth(true) on ONE piece (the fire) of a standing camp: { company = '...' } or the test camp" },
    { "camp_light_stencil", "NEVER RUN: SetCustomDepthStencilValue(value) on that piece: { value = n } (default: what camp_outline_read saw)" },
    { "camp_light_off", "SetRenderCustomDepth(false) on that piece (the same function as camp_light_depth); then CAMP_HIGHLIGHT = true if the outline looked right" },
}
-- the piece the light steps work on: the first piece of the named band's camp, else of the test camp, else of any camp
local function lightPiece(args)
    local rec = nil
    if args.company and S.camps[tostring(args.company)] then rec = S.camps[tostring(args.company)] end
    if not rec and S.test then rec = S.test end
    if not rec then for _, r in pairs(S.camps) do rec = r; break end end
    if not rec then return nil, nil, "no camp stands (camp_full first, or a welcomed band's camp)" end
    local a = pieceActor(rec, rec.pieces and rec.pieces[1])
    if not a then return nil, nil, "the camp's first piece is not standing" end
    return a, rec
end
function Camp.step(args)
    args = args or {}
    local step = tostring(args.step or "")
    local world = Bridge.world()
    local function slog(t) Bridge.log("company camp step " .. step .. ": " .. t) end
    forgetOldWorld(worldNow())
    if step == "camp_spot" then
        local r = Camp.dry(args)
        if r.site then S.testSite = r.site end
        return r
    elseif step == "camp_hover" then
        local mx, my = UI.mouse()
        local wl, pc, scale, vw, vh = UI.view()
        local out = { ok = true, mouse = mx and { math.floor(mx), math.floor(my) } or "none", viewport = vw and { vw, vh, scale } or "none",
            plainView = Camp.plainView(false), plainForClick = Camp.plainView(true), under = Camp.underMouse(mx, my) or "nothing", camps = {} }
        pcall(function()
            local pawn = Bridge.playerPawn(true)
            out.cursorMode = num(pawn.cursorMode); out.uiMode = num(pawn.currentUIMode); out.hoverUnit = valid(pawn.hoverUnit)
        end)
        for name, rec in pairs(S.camps) do
            local cx, cy, rad = nil, nil, nil
            if pc then cx, cy, rad = UI.campOnScreen(pc, rec.site) end
            out.camps[#out.camps + 1] = { company = name, pieces = #(rec.pieces or {}), standing = standingCount(rec), lit = rec.lit == true,
                screen = cx and { math.floor(cx), math.floor(cy), math.floor(rad) } or "off screen" }
        end
        return out
    elseif step == "camp_hire_read" then
        return Camp.hireRead()
    elseif step == "camp_open_hire" then
        local ok, res = Camp.openHire(tostring(args.how or "button"))
        return { ok = ok, result = res, how = tostring(args.how or "button"), next = ok and "Did the game's mercenary screen open, as from the army panel? Then set CAMP_HIRE_OPENS to this word." or nil }
    elseif step == "camp_close_hire" then
        local ok, res = Camp.closeHire()
        return { ok = ok, result = res }
    elseif step == "camp_outline_read" then
        local out = { ok = false }
        local pawn = Bridge.playerPawn(true)
        if not valid(pawn) then return { ok = false, error = "no game" } end
        local BM, SB = classOf("/Script/ManorLords.SMBuildingMaster"), classOf("/Script/ManorLords.SMBuilding")
        local b = nil
        pcall(function() pawn.selectedBld:ForEach(function(i, e) if not b then local o = e:get(); if isA(o, BM) then b = o end end end) end)
        if not b then return { ok = false, error = "select (click) one of your buildings in the game first, then run this again" } end
        local full = b:GetFullName()
        local tally, parts = {}, 0
        for _, a in ipairs(FindAllOf("SMBuilding") or {}) do
            if isA(a, SB) then
                pcall(function()
                    local m = a.BuildingMaster
                    if not (valid(m) and m:GetFullName() == full) then return end
                    parts = parts + 1
                    local c = a.StaticMeshComponent
                    local k = tostring(c.bRenderCustomDepth) .. "/" .. tostring(c.CustomDepthStencilValue)
                    tally[k] = (tally[k] or 0) + 1
                end)
            end
        end
        out.building, out.parts, out.customDepthStencil = full:match("[^.]+$"), parts, tally
        local best, bn = nil, 0
        for k, n in pairs(tally) do local on, v = k:match("^(%a+)/(%-?%d+)$"); if on == "true" and n > bn then best, bn = tonumber(v), n end end
        S.outlineStencil = best
        out.ok, out.stencilSeen = true, best or "none (the selected building's parts render no custom depth: the outline may come from something else)"
        return out
    elseif step == "camp_light_depth" or step == "camp_light_stencil" or step == "camp_light_off" then
        local a, rec, why = lightPiece(args)
        if not a then return { ok = false, error = why } end
        local c = a.StaticMeshComponent
        if step == "camp_light_depth" then
            slog("SetRenderCustomDepth(true) on " .. tostring(rec.pieces[1].path))
            local ok, e = pcall(function() c:SetRenderCustomDepth(true) end)
            return { ok = ok, error = (not ok) and tostring(e) or nil, now = tostring(c.bRenderCustomDepth), look = "Is the fire outlined now?" }
        elseif step == "camp_light_stencil" then
            local v = math.floor(tonumber(args.value) or S.outlineStencil or 1)
            slog("SetCustomDepthStencilValue(" .. v .. ")")
            local ok, e = pcall(function() c:SetCustomDepthStencilValue(v) end)
            return { ok = ok, error = (not ok) and tostring(e) or nil, now = tostring(c.CustomDepthStencilValue), look = "Does the outline look like the game's own now?" }
        else
            slog("SetRenderCustomDepth(false)")
            local ok, e = pcall(function() c:SetRenderCustomDepth(false) end)
            return { ok = ok, error = (not ok) and tostring(e) or nil, now = tostring(c.bRenderCustomDepth) }
        end
    elseif step == "camp_full" then
        local site = S.testSite
        if not site then return { ok = false, error = "run camp_spot first" } end
        if S.test then strikeRec(S.test); S.test = nil end
        slog("the whole camp at " .. site.x .. "," .. site.y)
        S.test = pitchRec(site, tonumber(args.tents) or 3, 7, "test camp")
        return { ok = #S.test.pieces > 0, pieces = #S.test.pieces, lastWhy = S.test.lastWhy, words = Camp.words(site), tentScale = Camp.SCALE }
    elseif step == "camp_strike" then
        local n = strikeRec(S.test)
        S.test = nil
        return { ok = true, struck = n }
    end
    -- the single-actor steps (proven 2026-12-01; kept as developer tools)
    local site = S.testSite
    if not site then return { ok = false, error = "run camp_spot first" } end
    local a = nil
    if S.testActor then local ok, o = pcall(StaticFindObject, S.testActor); if ok and valid(o) and isA(o, classOf("/Script/Engine.StaticMeshActor")) and not isA(o, classOf("/Script/ManorLords.SMBuilding")) then a = o end end
    if step == "camp_actor" then
        if a then return { ok = false, error = "the test actor stands already: " .. S.testActor } end
        local SMA = classOf("/Script/Engine.StaticMeshActor")
        slog("SpawnActor(StaticMeshActor) at " .. site.x .. "," .. site.y .. "," .. site.z)
        local ok, o = pcall(function() return world:SpawnActor(SMA, { X = site.x, Y = site.y, Z = site.z }, { Pitch = 0, Yaw = site.faceYaw + 180, Roll = 0 }) end)
        if ok and valid(o) then S.testActor = pathOf(o) end
        return { ok = ok and valid(o), actor = S.testActor, error = (not ok) and tostring(o) or nil }
    end
    if not a then return { ok = false, error = "no test actor (camp_actor first)" } end
    if step == "camp_mobility" then
        slog("SetMobility(2)")
        local ok, e = pcall(function() a.StaticMeshComponent:SetMobility(2) end)
        return { ok = ok, error = (not ok) and tostring(e) or nil, mobility = tostring(a.StaticMeshComponent.Mobility) }
    elseif step == "camp_mesh" then
        local mesh = classOf(Camp.MESH.tentA)
        if not mesh then return { ok = false, error = "the hunter's tent mesh is not loaded" } end
        slog("SetStaticMesh(" .. Camp.MESH.tentA .. ")")
        local ok, e = pcall(function() return a.StaticMeshComponent:SetStaticMesh(mesh) end)
        return { ok = ok, returned = ok and tostring(e) or nil, error = (not ok) and tostring(e) or nil, words = Camp.words(site) }
    elseif step == "camp_nocollide" then
        slog("SetActorEnableCollision(false)")
        local ok, e = pcall(function() a:SetActorEnableCollision(false) end)
        return { ok = ok, error = (not ok) and tostring(e) or nil, collision = tostring(a:GetActorEnableCollision()) }
    elseif step == "camp_strike_test" then
        slog("K2_DestroyActor on the test actor")
        local ok, e = pcall(function() a:K2_DestroyActor() end)
        S.testActor = nil
        return { ok = ok, error = (not ok) and tostring(e) or nil }
    end
    return { ok = false, error = "unknown step" }
end

return Camp
