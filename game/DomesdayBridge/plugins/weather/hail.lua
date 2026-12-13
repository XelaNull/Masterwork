-- weather_hail.lua: hailstones the mod makes itself. Loaded by mod_weather.lua (part of the weather feature, gated
-- by the same switches), and loaded again whenever it changes.
--
-- Why (2026-12-01): the game has no hail. Its rain read as rain; snow mixed in read as snow ("it looked like it was
-- snowing"). The player asked: "could you add hail that we formulate and cause?" So: white stones spawned in the air
-- in front of the camera, falling under the game's own physics, landing with weight, lying a while, then taken away.
-- The player's notes after the first burst: "hail is different sized, and it isn't perfectly round either, so it
-- shouldn't roll down a hill like a ball; it should have weight to it." Hence the sizes (mostly small, the odd big
-- one), the lumpy shapes (each axis scaled on its own, a random tumble), and the grip (heavy spin damping).
--
-- Calls. PROVEN (the companies' camp): world:SpawnActor(StaticMeshActor), SetMobility(2), SetStaticMesh,
-- K2_DestroyActor, K2_GetActorLocation. PROVEN here 2026-12-01 10:44-10:55 (hail_step, the player watching):
--   size   SetActorScale3D                 white  SetMaterial(0, the engine's BasicShapeMaterial)
--   fall   SetSimulatePhysics(true)         burst  30 at once: 14 ms
-- NEVER RUN: grip  SetAngularDamping on a falling stone.
-- Seen: a stone put where the ground ahead rose above it started inside the hill and fell through the world; stones
-- are now let go above the camera's own height, and one that falls far below where it was let go is taken away.
-- A spawned actor is not in the save: a save and a load leaves none behind. Stones are found again only by their
-- path string, and only while they are still a StaticMeshActor carrying the sphere (never a game building).

local Hail = {}
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) v = tonumber(v); return v or 0 end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function log(t) if Bridge.log then Bridge.log("hail: " .. t) end end

local SMA_PATH = "/Script/Engine.StaticMeshActor"
local MESH_PATH = "/Engine/EngineMeshes/Sphere.Sphere"                       -- loaded by the game (checked 2026-12-01)
local CHUNK_PATH = "/Engine/BasicShapes/Cylinder.Cylinder"                   -- loaded too (no cube or cone is)
-- the stone shapes: "the hail pieces should look less like consistent ball shapes and more deformed" (2026-12-01).
-- A cylinder squashed to a thick disc and tumbled reads as a chipped chunk; the sphere, stretched, as a lump.
local MESHES = {
    { path = MESH_PATH, half = 160, share = 0.6, flat = 0.8 },
    { path = CHUNK_PATH, half = 50, share = 0.4, flat = 0.55 },
}
local MESH_OK = { [MESH_PATH] = true, [CHUNK_PATH] = true }
local MAT_PATH = "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial" -- loaded by the game (checked 2026-12-01)

Hail.CONFIG = {
    MESH_HALF_CM = 160, -- the sphere mesh's half-width. First taken as 50: a "14 cm" stone close up was "larger around
                        -- in width than a person" (2026-12-01), which fits the engine sphere's 160 cm radius
    SIZE_MIN_CM = 0.5,  -- the smallest stone (2 cm: "the smallest is not small enough")
    SIZE_MEAN_CM = 0.7, -- the mean of the exponential part above the smallest
    SIZE_MAX_CM = 4,    -- the biggest stone (9: "the largest hail is still too big slightly"; real hail rarely > 4) of a severity-3 hail (most are far smaller: sizes are skewed small).
                        -- 3-14 cm was "maybe at the upper end of how large hail should be" (2026-12-01)
    LUMPY = 0.5,        -- each axis of a stone scaled by 1 +- this (0.25 still read as "consistent ball shapes")
    GRIP = 12,          -- spin damping once proven: a stone lands, skids a little and stops instead of rolling away
    LIFE_S = 12,        -- seconds a stone lies before it is taken away (lesser hail) ...
    LIFE_TOP_S = 30,    -- ... and in the greatest hail, so it piles up ("more accumulation of hail on the ground as we
                        -- get to the upper end", 2026-12-01)
    PER_TICK = 40,      -- (test bursts) stones let go in one go
    PAST_EYE_SHARE = 0.7,        -- the share of stones let go above the camera, falling past the eye
    TRUE_SIZE_WITHIN_CM = 1500, -- stones are drawn at true size when the ground looked at is this close ...
    SEEN_SCALE_MAX = 6,          -- ... and up to this many times bigger further away (so they stay visible)
    FAR_SHARE = 0.2,   -- the share of RATE_PER_S still let fall when the player looks at ground far away
    BAKE_EVERY_S = 2,   -- settled stones go into the lying layer in one batch this often (one redraw per batch)
    RATE_PER_S = 200,   -- (was 300, then the game "IS slow": 2000-4000 physics stones and 3000 instances a second
                        -- added one by one, each redrawing a 40,000-stone layer; now only near the look point)
                        -- stones a second while a severity-3 hail pours (fewer for lesser hail), spread over the
                        -- mod's 10-a-second task loop: about 0.4 ms a stone, so 6 ms a step instead of one long hitch
                        -- (120 at once took 50 ms). 40 every 3 s was "a LOT more of them" too few.
    MAX_STONES = 1200,  -- never more physics stones in the world at once (they become the lying layer once still)
    AHEAD_MIN_CM = 600, AHEAD_MAX_CM = 5000, SIDE_CM = 2500,   -- where, in front of the camera (level distance)
    ABOVE_MIN_CM = 100, ABOVE_MAX_CM = 2200,                   -- how far above the camera's own height
}
-- the steps proven on build 26185246 (the player watched each); grip waits for its own
Hail.BASE = { size = true, white = true, fall = true, burst = true, grip = true, ccd = true,    -- grip, ccd: 10:52-10:55
    dead = true, thud = true,                                                                       -- 11:0x: landed and stayed
    fx = true, speed = true,                                                                        -- the fast snow, terminal speed
    ice_make = true, ice_color = true, ice_gloss = true, ice_stone = true }                         -- 11:3x: "that's ice"
-- The lying layer (ism_*) passed each test step alone, but the game crashed twice in real storms with it on
-- (12:00:33, and 12:09:21 right after a storm's first bucket was made: AddComponentByClass, SetStaticMesh, collision,
-- shadow, material). It stays OFF (not in BASE) until the cause is found away from the player's game.

Bridge.G.hail = Bridge.G.hail or {}
local H = Bridge.G.hail
-- this copy of the file: a pour or fx task started by an older copy stops itself, so the next weather tick starts
-- the new one (seen 2026-12-01: a storm ran the old 35 s melt because the old copy's tasks kept going)
local VERSION = tostring(os.clock()) .. "/" .. tostring(math.random(1, 1e9))
H.libVersion = VERSION
H.stones = type(H.stones) == "table" and H.stones or {}       -- { path, t = os.time(), z0 }
H.proven = type(H.proven) == "table" and H.proven or {}
local function proven(id) return H.proven[id] ~= nil or Hail.BASE[id] == true end

-- The camera: where it is and which way it looks (the camera manager's last view, read only). The player's pawn
-- is NOT where the player looks: seen 2026-12-01, the pawn stood 150 m from the camera and 10 m above the ground.
local function camera()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(p) then return nil end
    local cam = nil
    pcall(function()
        local pov = p.Controller.PlayerCameraManager.CameraCachePrivate.POV
        local l, r = pov.Location, pov.Rotation
        local pitch, yaw = math.rad(num(r.Pitch)), math.rad(num(r.Yaw))
        cam = { x = num(l.X), y = num(l.Y), z = num(l.Z),
            fx = math.cos(pitch) * math.cos(yaw), fy = math.cos(pitch) * math.sin(yaw), fz = math.sin(pitch),
            hx = math.cos(yaw), hy = math.sin(yaw),                            -- level forward
            rx = -math.sin(yaw), ry = math.cos(yaw) }                          -- level right
    end)
    return cam
end
-- a point in front of the camera: `dist` cm along the view, `side` cm to the right, `up` cm higher
local function ahead(c, dist, side, up)
    return { x = c.x + c.fx * dist + c.rx * side, y = c.y + c.fy * dist + c.ry * side, z = c.z + c.fz * dist + up }
end
-- a point to let a stone go: level distance ahead, to the side, ABOVE the camera's height (never inside a hill)
-- The ground the player looks at: the view ray met with the ground's height (H.groundZ, learnt from where stones
-- came to rest; until then, a guess 30 m below the camera). Returns the point and its distance from the camera.
local function lookPoint(c)
    local gz = tonumber(H.groundZ) or (c.z - 3000)
    if c.fz < -0.05 and c.z > gz then
        local t = (gz - c.z) / c.fz
        return { x = c.x + c.fx * t, y = c.y + c.fy * t, z = gz }, t
    end
    return { x = c.x + c.hx * 2000, y = c.y + c.hy * 2000, z = gz }, 2000 + math.max(0, c.z - gz)
end
Hail.lookPoint = lookPoint
-- where a stone is let go: around the look point (a circle that grows a little with distance), from 15-25 m above
-- the ground there, or from just above the camera when the camera is lower than that (it then falls past the eye)
local function nearPoint(c)
    local f, dist = lookPoint(c)
    local R = math.max(600, math.min(2500, dist * 0.45))
    local ang, r = math.random() * 2 * math.pi, math.sqrt(math.random()) * R
    local z = math.min(f.z + math.random(1500, 2500), c.z + math.random(100, 800))
    if z < f.z + 300 then z = f.z + math.random(300, 900) end
    return { x = f.x + math.cos(ang) * r, y = f.y + math.sin(ang) * r, z = z }
end
local function dropPoint(c)
    local C = Hail.CONFIG
    local d, s = math.random(C.AHEAD_MIN_CM, C.AHEAD_MAX_CM), math.random(-C.SIDE_CM, C.SIDE_CM)
    return { x = c.x + c.hx * d + c.rx * s, y = c.y + c.hy * d + c.ry * s, z = c.z + math.random(C.ABOVE_MIN_CM, C.ABOVE_MAX_CM) }
end

local function stoneActor(rec)
    if type(rec) ~= "table" or not rec.path then return nil end
    local ok, a = pcall(StaticFindObject, rec.path)
    if not (ok and valid(a)) then return nil end
    if not isA(a, classOf(SMA_PATH)) or isA(a, classOf("/Script/ManorLords.SMBuilding")) then return nil end
    local mine = false
    pcall(function() local sm = a.StaticMeshComponent.StaticMesh; mine = valid(sm) and MESH_OK[pathOf(sm) or ""] == true end)
    return mine and a or nil
end

-- a stone's width. Real hail sizes fall off exponentially (Cheng & English 1983): many small, few large
-- (research\hail_techniques.md): 0.5 cm + an exponential of mean ~0.7 cm, capped at SIZE_MAX_CM; `scale` 0..1
-- (lesser hail) shrinks the mean and the cap
local function stoneWidth(scale)
    local C = Hail.CONFIG
    local s = math.max(0.4, scale or 1)
    local d = C.SIZE_MIN_CM + (-math.log(1 - math.random() * 0.999)) * C.SIZE_MEAN_CM * s
    return math.min(d, C.SIZE_MAX_CM * s)
end

-- one stone (proven calls): an actor with a stone mesh, movable, tumbled at random. `kind` = an entry of MESHES
-- (default: picked by share; the single-stone test steps use the sphere)
local function pickMesh()
    local r = math.random()
    for _, m in ipairs(MESHES) do r = r - m.share; if r <= 0 then return m end end
    return MESHES[1]
end
local function spawnStone(x, y, z, kind)
    kind = kind or MESHES[1]
    local world = Bridge.world and Bridge.world()
    local SMA, mesh = classOf(SMA_PATH), classOf(kind.path)
    if not mesh and kind ~= MESHES[1] then kind = MESHES[1]; mesh = classOf(kind.path) end
    if not (world and SMA and mesh) then return nil, "no world, StaticMeshActor class or stone mesh" end
    local a = world:SpawnActor(SMA, { X = x, Y = y, Z = z }, { Pitch = math.random(0, 359), Yaw = math.random(0, 359), Roll = math.random(0, 359) })
    if not valid(a) then return nil, "SpawnActor gave nothing" end
    local ok, e = pcall(function()
        local c = a.StaticMeshComponent
        c:SetMobility(2)
        c:SetStaticMesh(mesh)
    end)
    if not ok then pcall(function() a:K2_DestroyActor() end); return nil, tostring(e) end
    local rec = { path = pathOf(a), t = os.time(), z0 = z, half = kind.half, flat = kind.flat }
    H.stones[#H.stones + 1] = rec
    return a, rec
end
-- its size and deformed shape (proven: SetActorScale3D); the last stone made unless `rec` is given
local function shapeStone(a, widthCm, rec)
    rec = rec or H.stones[#H.stones] or {}
    local base = (widthCm / 2) / (tonumber(rec.half) or Hail.CONFIG.MESH_HALF_CM)
    -- hailstones are triaxial ellipsoids (Shedd et al. 2021): middle axis 0.8-1.0 of the long one, short 0.4-0.8,
    -- bigger stones lumpier; the chunk mesh (a cylinder) is flattened further by its own `flat`
    local lumpy = math.min(1, widthCm / 3)
    local mid = 1 - math.random() * (0.2 + 0.1 * lumpy)
    local short = 0.8 - math.random() * (0.4 + 0.1 * lumpy)
    local flat = (rec.half == 50) and (tonumber(rec.flat) or 1) / 0.55 * 0.8 or 1
    a:SetActorScale3D({ X = base, Y = base * mid, Z = base * short * math.min(1, flat) })
    return base
end
local function whiten(a)
    local m = (Hail.stoneMaterial and Hail.stoneMaterial()) or classOf(MAT_PATH)
    if not m then return false end
    a.StaticMeshComponent:SetMaterial(0, m)
    if proven("ice_stone") then a.StaticMeshComponent:SetCastShadow(false) end
    return true
end
-- The stones' own physical material: almost no bounce, high friction, and both combined with the ground's by
-- "Min" so the ground's own springiness (the engine default, restitution 0.3) cannot win. Seen 2026-12-01 with the
-- default: "they bounce like bounce balls when they hit the ground". The game loads only the engine's two default
-- physical materials, so this one is made at run time, once per game run, and kept from collection by Bridge.G.
-- NEVER RUN: StaticConstructObject(PhysicalMaterial) with fields set (step "dead"); SetPhysMaterialOverride (step "thud").
-- Then, with restitution 0.02: "they drop with a thud and no bounce at all, which isn't realistic". Real hail hops a
-- little; so three materials with small, different bounces, one picked at random per stone.
local PM_CLASS = "/Script/PhysicsCore.PhysicalMaterial"
-- 0.08 / 0.15 / 0.22: "the bounciest is still a little too bouncy"
Hail.CONFIG.BOUNCES = { 0.05, 0.09, 0.13 }
H.mats = type(H.mats) == "table" and H.mats or {}
local function makeMaterial(i, restitution)
    local cls = classOf(PM_CLASS)
    if not cls then return nil, "no PhysicalMaterial class" end
    local outer = classOf("/Engine/Transient")
    log("StaticConstructObject(PhysicalMaterial) " .. i)
    local pm = StaticConstructObject(cls, outer or cls:GetOuter(), FName("DomesdayHailstone_" .. i))
    if not valid(pm) then return nil, "StaticConstructObject gave nothing" end
    pm.Friction, pm.StaticFriction, pm.Restitution = 1.0, 1.0, restitution
    pm.bOverrideFrictionCombineMode, pm.FrictionCombineMode = true, 3          -- EFrictionCombineMode::Max (3): grip
    pm.bOverrideRestitutionCombineMode, pm.RestitutionCombineMode = true, 1    -- ::Min: the ground's springiness never adds
    return pm
end
-- Objects the mod makes at run time are kept by PATH and looked up afresh each use, never held as Lua objects: the
-- engine may collect one that nothing of its own holds (BRIDGE_GUIDE.md, the crash of 2026-12-01 11:20).
local function byPath(p, clsPath)
    if type(p) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, p)
    if not (ok and valid(o)) then return nil end
    if clsPath and not isA(o, classOf(clsPath)) then return nil end
    return o
end
Hail.byPath = byPath
-- one of the stones' materials at random (made when missing: the engine may collect one no stone holds any more)
-- (kept by bounce value: a material, once used, keeps the values it had; a new bounce makes a new material)
function Hail.deadMaterial(create)
    local list = Hail.CONFIG.BOUNCES
    local r = list[math.random(1, #list)]
    local key = string.format("%.3f", r)
    local m = byPath(H.mats[key], PM_CLASS)
    if m then return m end
    if not create then
        for _, p in pairs(H.mats) do local o = byPath(p, PM_CLASS); if o then return o end end
        return nil
    end
    local pm, why = makeMaterial(key:gsub("%.", "_"), r)
    if pm then H.mats[key] = pathOf(pm) end
    return pm, why
end
-- Seen 2026-12-01: small fast stones went straight through the ground (2 of 5 in the burst, the grip stone too):
-- tunnelling between two physics steps. Continuous collision (SetUseCCD) is the engine's own answer.
-- Real hail arrives at its terminal speed (about 9 m/s for 1 cm, 20 m/s for 5 cm, 27 m/s for 9 cm: v ~ 9 * sqrt(d)),
-- slanted by the wind. A stone let go at rest "looks like it is just dropped from about 10 ft up" (2026-12-01), so
-- each stone is given its speed at once (SetPhysicsLinearVelocity, cm/s). `throw` = { x, y, z } or nil.
local function terminal(widthCm, windX, windY)
    local v = 900 * math.sqrt(math.max(0.5, widthCm)) * (0.85 + 0.3 * math.random())
    return { X = (windX or 0), Y = (windY or 0), Z = -v }
end
Hail.terminal = terminal
local function letFall(a, grip, ccd, dead, throw)
    local c = a.StaticMeshComponent
    if dead then c:SetPhysMaterialOverride(dead) end
    if ccd then c:SetUseCCD(true, FName("None")) end
    c:SetSimulatePhysics(true)
    if grip then c:SetAngularDamping(Hail.CONFIG.GRIP) end
    if throw then c:SetPhysicsLinearVelocity(throw, false, FName("None")) end
end
-- the wind's push on falling hail, in cm/s, from the game's own wind (0-1) blowing the way the camera looks across
local function windPush(c)
    local w = 0
    pcall(function() local tc = FindFirstOf("TemporalComponent"); w = num(tc.wind) end)
    local s = 1500 * w * (0.7 + 0.6 * math.random())                         -- up to ~15 m/s sideways in a full blast
                                                                            -- (6 m/s: "falls straight down")
    return c.rx * s, c.ry * s
end

-- ---------------------------------------------------------------- ice (research\hail_techniques.md, block A)
-- One shared dynamic material instance of the engine's BasicShapeMaterial, pale blue-grey and glossy so it catches
-- the light like ice ("looks more like snow than ice", 2026-12-01). Made once, kept by path, never one per stone.
-- NEVER RUN, one per step: ice_make (KismetMaterialLibrary:CreateDynamicMaterialInstance), ice_color
-- (SetVectorParameterValue "Color", read back with K2_GetVectorParameterValue), ice_gloss (SetScalarParameterValue
-- "Roughness"), ice_stone (a stone given it, and SetCastShadow(false)).
local MID_CLASS = "/Script/Engine.MaterialInstanceDynamic"
-- 0.78/0.84/0.90 at roughness 0.12 "looks like a snowball, maybe slightly blue"; this one: "yes, that's ice"
Hail.CONFIG.ICE_COLOR = { R = 0.66, G = 0.78, B = 0.92, A = 1.0 }
Hail.CONFIG.ICE_ROUGH = 0.03
local function makeIce()
    local lib, parent, world = classOf("/Script/Engine.Default__KismetMaterialLibrary"), classOf(MAT_PATH), Bridge.world and Bridge.world()
    if not (lib and parent and world) then return nil, "no KismetMaterialLibrary, BasicShapeMaterial or world" end
    log("KismetMaterialLibrary:CreateDynamicMaterialInstance(BasicShapeMaterial)")
    local mid = lib:CreateDynamicMaterialInstance(world, parent, FName("DomesdayHailIce"), 0)
    if not valid(mid) then return nil, "CreateDynamicMaterialInstance gave nothing" end
    H.icePath = pathOf(mid)
    return mid
end
local function dressIce(mid)
    if proven("ice_color") then mid:SetVectorParameterValue(FName("Color"), Hail.CONFIG.ICE_COLOR) end
    if proven("ice_gloss") then mid:SetScalarParameterValue(FName("Roughness"), Hail.CONFIG.ICE_ROUGH) end
end
-- the ice material, made and dressed when missing; nil until ice_make is proven
function Hail.ice()
    if not proven("ice_make") then return nil end
    local m = byPath(H.icePath, MID_CLASS)
    if m then return m end
    local mid = makeIce()
    if mid then pcall(dressIce, mid) end
    return mid
end
-- what a stone or an instanced layer is painted with: ice once proven far enough, else the plain white
local function stoneMaterial()
    if proven("ice_stone") then local m = Hail.ice(); if m then return m end end
    return classOf(MAT_PATH)
end
Hail.stoneMaterial = stoneMaterial

-- ---------------------------------------------------------------- the lying layer (research, block B)
-- Settled stones are baked into instanced meshes (one InstancedStaticMeshComponent draws thousands of copies as one
-- object), with "ghost" stones scattered around each, so the ground fills up without thousands of physics actors
-- ("still not nearly enough stones", 2026-12-01). The layers live in buckets: one host actor (a StaticMeshActor
-- with no mesh) per BUCKET_S of storm, carrying one instanced mesh per stone shape. A bucket melts as a whole
-- (K2_DestroyActor on its host, proven), so nothing is removed one instance at a time.
-- NEVER RUN, one per step: ism_make (AActor:AddComponentByClass), ism_mesh (SetMobility + SetStaticMesh on it),
-- ism_look (SetCollisionEnabled(0), SetCastShadow(false)), ism_one (AddInstance), ism_many (2000 AddInstance),
-- ism_bake (K2_GetComponentToWorld of a settled stone, baked with ghosts).
local ISM_CLASS = "/Script/Engine.InstancedStaticMeshComponent"
Hail.CONFIG.BUCKET_S = 5           -- seconds of storm per bucket (small: an added batch redraws only its own bucket)
Hail.CONFIG.BAKE_AFTER_S = 1       -- a stone is looked at for baking from this age on (baked once it has stopped)
Hail.CONFIG.GHOSTS = 3             -- extra lying stones scattered around each baked one (at the top end)
Hail.CONFIG.GHOST_RADIUS_CM = 90
Hail.CONFIG.MAX_INSTANCES = 20000  -- in all buckets together (40,000 laid in a burst slowed the game; small
                                   -- buckets laid a batch at a time keep each redraw small)
Hail.CONFIG.CHECKS_PER_BATCH = 200 -- stones looked at for baking in one batch (each a position read)
H.buckets = type(H.buckets) == "table" and H.buckets or {}         -- { host, isms = { [half] = path }, t, n }
local IDENT = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local function quat(pitch, yaw, roll)
    local p, y, r = math.rad(pitch) / 2, math.rad(yaw) / 2, math.rad(roll) / 2
    local sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(r), math.cos(r)
    return { X = cr * sp * sy - sr * cp * cy, Y = -cr * sp * cy - sr * cp * sy, Z = cr * cp * sy - sr * sp * cy, W = cr * cp * cy + sr * sp * sy }
end
local function bucketHost(b) return byPath(b and b.host, SMA_PATH) end
local function bucketIsm(b, half) return byPath(b and b.isms and b.isms[half], ISM_CLASS) end
local function instancesNow() local n = 0; for _, b in ipairs(H.buckets) do n = n + (b.n or 0) end; return n end
-- a new bucket at x, y, z: the host, then (by step) its instanced meshes
local function newBucket(x, y, z, upTo)
    local world, SMA = Bridge.world and Bridge.world(), classOf(SMA_PATH)
    if not (world and SMA) then return nil, "no world" end
    local host = world:SpawnActor(SMA, { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = 0, Roll = 0 })
    if not valid(host) then return nil, "SpawnActor gave nothing" end
    pcall(function() host.StaticMeshComponent:SetMobility(2) end)
    local b = { host = pathOf(host), isms = {}, t = os.time(), n = 0 }
    H.buckets[#H.buckets + 1] = b
    if upTo == "host" then return b end
    local cls = classOf(ISM_CLASS)
    for _, m in ipairs(MESHES) do
        log("AddComponentByClass(InstancedStaticMeshComponent) for " .. m.path)
        local ism = host:AddComponentByClass(cls, false, IDENT, false)
        if not isA(ism, cls) then return b, "AddComponentByClass gave no instanced mesh" end
        b.isms[m.half] = pathOf(ism)
        if upTo == "make" then return b end
        log("ism: SetMobility(2), SetStaticMesh")
        ism:SetMobility(2)
        ism:SetStaticMesh(classOf(m.path))
        if upTo ~= "mesh" then
            log("ism: SetCollisionEnabled(0), SetCastShadow(false), SetMaterial")
            ism:SetCollisionEnabled(0)
            ism:SetCastShadow(false)
            ism:SetMaterial(0, stoneMaterial())
        end
    end
    return b
end
local function currentBucket(x, y, z)
    local b = H.buckets[#H.buckets]
    if b and os.time() - b.t < Hail.CONFIG.BUCKET_S and bucketHost(b) then return b end
    return newBucket(x, y, z)
end
-- one lying stone into a bucket: world transform T, stone shape `half` (160 sphere, 50 chunk)
local function addLying(b, half, T)
    local ism = bucketIsm(b, half) or bucketIsm(b, 160)
    if not ism then return false end
    ism:AddInstance(T, true)
    b.n = (b.n or 0) + 1
    return true
end
-- a ghost stone near (x, y, z): random size from the hail's sizes, random tumble, a little sunk
local function ghostTransform(x, y, z, power, half, vis)
    vis = vis or 1
    local w = stoneWidth(power) * vis
    local s = (w / 2) / half
    local ang, r = math.random() * 2 * math.pi, math.sqrt(math.random()) * Hail.CONFIG.GHOST_RADIUS_CM * vis
    return { Translation = { X = x + math.cos(ang) * r, Y = y + math.sin(ang) * r, Z = z - s * half * 0.3 },
        Rotation = quat(math.random(0, 359), math.random(0, 359), math.random(0, 359)),
        Scale3D = { X = s, Y = s * (1 - math.random() * 0.25), Z = s * (0.8 - math.random() * 0.4) } }
end
-- bake the settled stones: each becomes an instance (its own transform) plus ghosts, and its actor goes
local function bakeSettled(power)
    if not proven("ism_bake") then return 0 end
    local now, baked, keep, checks = os.time(), 0, {}, 0
    local room = Hail.CONFIG.MAX_INSTANCES - instancesNow()
    for _, rec in ipairs(H.stones) do
        if room > 0 and checks < Hail.CONFIG.CHECKS_PER_BATCH and now - (rec.t or now) >= Hail.CONFIG.BAKE_AFTER_S and not rec.noBake then
            checks = checks + 1
            local a = stoneActor(rec)
            local okT, T = false, nil
            -- The returned struct is a view into a call buffer the engine reuses: it is copied into a plain Lua table
            -- AT ONCE, never kept or passed on as it is. (Suspected cause of the crash of 2026-12-01 12:00:33: the
            -- view was handed to AddInstance later, and a status read just before returned an object for a number.)
            if a then okT, T = pcall(function()
                local v = a.StaticMeshComponent:K2_GetComponentToWorld()
                local t, r, s = v.Translation, v.Rotation, v.Scale3D
                return { Translation = { X = num(t.X), Y = num(t.Y), Z = num(t.Z) },
                         Rotation = { X = num(r.X), Y = num(r.Y), Z = num(r.Z), W = num(r.W) },
                         Scale3D = { X = num(s.X), Y = num(s.Y), Z = num(s.Z) } }
            end) end
            -- only a stone that has come to rest: moved under 1.5 cm since the last pass (about a second ago).
            -- Baking by age alone froze small, slow stones in mid air (2026-12-01).
            local settled = false
            if okT and T and T.Translation then
                local tr = T.Translation
                if rec.lx then
                    -- under 4 cm since the last pass, or under 25 cm once 5 s old: tiny stones twitch on rough
                    -- ground and 1.5 cm let only one stone in ten be baked (the rest hit the 4000 cap)
                    local dx, dy, dz = num(tr.X) - rec.lx, num(tr.Y) - rec.ly, num(tr.Z) - rec.lz
                    local d2 = dx * dx + dy * dy + dz * dz
                    settled = d2 < 16 or (now - (rec.t or now) >= 5 and d2 < 625)
                end
                rec.lx, rec.ly, rec.lz = num(tr.X), num(tr.Y), num(tr.Z)
            end
            if settled then
                local tr = T.Translation
                -- the ground's height where the player looks, learnt from stones at rest (for lookPoint)
                H.groundZ = H.groundZ and (H.groundZ * 0.9 + num(tr.Z) * 0.1) or num(tr.Z)
                local b = currentBucket(num(tr.X), num(tr.Y), num(tr.Z))
                if b and addLying(b, rec.half or 160, T) then
                    local g = math.floor(Hail.CONFIG.GHOSTS * (power or 1) * (power or 1) + 0.5)
                    for _ = 1, math.min(g, room) do
                        local half = (math.random() < 0.6) and 160 or 50
                        addLying(b, half, ghostTransform(num(tr.X), num(tr.Y), num(tr.Z), power, half, rec.vis))
                    end
                    room = room - 1 - g
                    baked = baked + 1
                end
                pcall(function() a:K2_DestroyActor() end)
            elseif a then
                keep[#keep + 1] = rec                                      -- still falling or rolling: next pass
            end
        else
            keep[#keep + 1] = rec
        end
    end
    H.stones = keep
    return baked
end
-- Buckets melt away whole: never while the hail still falls (only the oldest, when the layer is full), then each
-- LAYER_LIFE_S after it was laid, so the oldest patches go first. "Leave some of the hail on the ground so it is a
-- mix of the snow piles that accumulate and the small hailstones" (2026-12-01): 35 s was far too short.
Hail.CONFIG.LAYER_LIFE_S = 240
local function meltBuckets(all)
    local keep, now = {}, os.time()
    local pouring = os.clock() < (H.pourUntil or 0)
    local over = instancesNow() - Hail.CONFIG.MAX_INSTANCES
    for i, b in ipairs(H.buckets) do
        local go = all or (not pouring and now - (b.t or now) >= Hail.CONFIG.LAYER_LIFE_S)
        if not go and over > 0 and i == 1 then go = true; over = over - (b.n or 0) end
        if go then
            local h = bucketHost(b)
            if h then pcall(function() h:K2_DestroyActor() end) end
        else
            keep[#keep + 1] = b
        end
    end
    H.buckets = keep
end
Hail.meltBuckets = meltBuckets

-- take away stones older than LIFE_S (or all). By age only: with continuous collision none falls through the ground,
-- and reading every stone's place each pass would cost more than the stones. Stones are kept in the order made, so
-- the pass stops at the first young one; at most `limit` go in one pass (spread over passes: no long hitch).
function Hail.sweep(all, limit)
    local now, gone, i = os.time(), 0, 1
    limit = limit or 400
    while i <= #H.stones and gone < limit do
        local rec = H.stones[i]
        if not all and now - (rec.t or 0) < (rec.life or Hail.CONFIG.LIFE_S) then break end
        local a = stoneActor(rec)
        if a then pcall(function() a:K2_DestroyActor() end) end
        gone = gone + 1
        i = i + 1
    end
    if gone > 0 then
        local keep = {}
        for k = gone + 1, #H.stones do keep[#keep + 1] = H.stones[k] end
        H.stones = keep
    end
    if Hail.meltBuckets then pcall(Hail.meltBuckets, all) end       -- the lying layer melts on the same rounds
    return gone
end

-- Pouring: stones let go a few at a time from the mod's task loop (10 steps a second) while H.pourUntil lasts.
-- keepPouring is called by the weather each tick of a hail (about 3 s); the pour stops by itself 4 s after the
-- last call, so a hail that ends, a load or a switch-off leaves no pour running.
local function pourStep()
    if H.libVersion ~= VERSION then return true end                 -- a newer copy of this file takes over
    if os.clock() > (H.pourUntil or 0) then H.pouring = false; return true end
    if not (proven("size") and proven("white") and proven("fall")) then H.pouring = false; return true end
    local c = camera()
    if not c then return false end
    -- by the clock, not by steps: the loop's steps come faster than ten a second (300 a second became ~550)
    local nowc = os.clock()
    local dt = math.max(0, math.min(0.5, nowc - (H.pourLast or nowc)))
    H.pourLast = nowc
    -- fewer stones the further the ground the player looks at: past ~25 m true-size hail is not seen at all
    -- (40,000 lying stones went unseen from the lord's height, 2026-12-01); the white ground carries it there
    local f, dist = lookPoint(c)
    local seen = dist <= 10000 and 1 or math.max(Hail.CONFIG.FAR_SHARE, 10000 / dist)   -- stones grow with distance
    H.pourDebt = (H.pourDebt or 0) + (H.pourRate or 0) * seen * dt
    local n = math.floor(H.pourDebt)
    H.pourDebt = H.pourDebt - n
    n = math.min(n, Hail.CONFIG.MAX_STONES - #H.stones)
    H.lookDist = dist
    H.sizeScale = math.max(1, math.min(Hail.CONFIG.SEEN_SCALE_MAX, dist / Hail.CONFIG.TRUE_SIZE_WITHIN_CM))
    local grip, ccd, thud, fast = proven("grip"), proven("ccd"), proven("thud"), proven("speed")
    local wx, wy = windPush(c)
    for _ = 1, n do
        -- Most stones fall past the eye: let go above the camera's own height, 6-50 m in front of it, at true size.
        -- That is what the player saw as hail in the earlier tests; putting every stone around the far look point
        -- (below the camera) showed none: "we were doing tests before and I was seeing the hail" (2026-12-01).
        -- The rest land around the look point, drawn bigger with distance so they stay visible there.
        local eye = math.random() < Hail.CONFIG.PAST_EYE_SHARE
        local p = eye and dropPoint(c) or nearPoint(c)
        local vis = eye and 1 or (H.sizeScale or 1)
        local a = spawnStone(p.x, p.y, p.z, pickMesh())
        if a then
            local dead = thud and Hail.deadMaterial(true) or nil
            local wcm = stoneWidth(H.pourPower or 1)
            local ok = pcall(shapeStone, a, wcm * vis) and pcall(whiten, a) and pcall(letFall, a, grip, ccd, dead, fast and terminal(wcm, wx, wy) or nil)
            if ok then
                H.stones[#H.stones].vis = vis
                H.made = (H.made or 0) + 1
                local pw = H.pourPower or 1
                H.stones[#H.stones].life = Hail.CONFIG.LIFE_S + (Hail.CONFIG.LIFE_TOP_S - Hail.CONFIG.LIFE_S) * pw * pw
            else pcall(function() a:K2_DestroyActor() end) end
        end
    end
    if #H.stones > 0 and (H.sweepAt or 0) < os.clock() then
        H.sweepAt = os.clock() + Hail.CONFIG.BAKE_EVERY_S                 -- one batch, one redraw of the layer
        local ok, e = pcall(bakeSettled, H.pourPower or 1)
        if not ok then H.bakeError = tostring(e) end
        pcall(Hail.sweep, false, 200)
        pcall(meltBuckets)
    end
    return false
end
-- The falling hail in bulk: the game's own snow emitter (TemporalComponent.psc_snow_light), turned up and run
-- several times faster (its CustomTimeDilation), so its white flakes come down hard and dense instead of drifting.
-- One actor per stone cannot give thousands (0.4 ms each); 150 a second was "a light drizzle, there needs to be
-- thousands more" (2026-12-01). The physics stones stay for what lies on the ground near the camera.
-- NEVER RUN until step "fx": writing CustomTimeDilation on the snow emitter.
Hail.CONFIG.FX_SPEED = 8          -- how many times faster than snow the flakes fall (5: "a LOT more hail still")
Hail.CONFIG.FX_SNOW = 1.0         -- how much "snow" (the flakes' density) while it hails
Hail.CONFIG.FX_GROUND = 0.6       -- the ground's whiteness (lying snow) under the greatest hail; less for lesser hail
Hail.CONFIG.FX_WIND = 0.85        -- the wind held under the hail when the weather gives less (gusting around it)
local function snowEmitter()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local psc = nil
    pcall(function() local p = tc.psc_snow_light; if isA(p, classOf("/Script/Engine.ParticleSystemComponent")) then psc = p end end)
    return psc, tc
end
-- More of it: copies of the same emitter attached to the player's camera (the game moves its own emitter to the
-- camera every frame; the copies ride the pawn's Camera component). "Still not nearly enough stones" (2026-12-01).
-- NEVER RUN until step "more": GameplayStatics:SpawnEmitterAttached, and DeactivateSystem on our copies (they were
-- spawned with bAutoDestroy, so a deactivated copy removes itself once its last flake has landed).
-- !! CRASHED THE GAME 2026-12-01 11:20:31, about 25 s into the first "more" run (access violation inside UE4SS
-- while Lua ran; 3 copies made, 300 stones a second, 4000 lying). The same pour without copies ran 75 s cleanly
-- just before, so the copies are the suspect: perhaps a copy auto-destroyed itself (bAutoDestroy, with no density
-- parameter of the game's it may have finished at once) and a later read of it by path touched a freed object.
-- "more" is not in Hail.BASE and stays off; do not run it again without a different plan (no bAutoDestroy, keep
-- the component by a reference the engine holds, never read it after it may have gone).
Hail.CONFIG.FX_COPIES = 3
Hail.CONFIG.FX_COPY_OFFSETS = { { X = 1200, Y = 0, Z = 300 }, { X = 600, Y = -1500, Z = 200 }, { X = 600, Y = 1500, Z = 200 } }
H.extras = type(H.extras) == "table" and H.extras or {}
local PSC_CLASS = "/Script/Engine.ParticleSystemComponent"
local function extraEmitters()
    local list = {}
    for _, p in ipairs(H.extras) do
        local ok, o = pcall(StaticFindObject, p)
        if ok and isA(o, classOf(PSC_CLASS)) then list[#list + 1] = o end
    end
    return list
end
local function spawnExtras(psc)
    if #extraEmitters() >= Hail.CONFIG.FX_COPIES then return #H.extras end
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    local cam = nil
    pcall(function() local c = pawn.Camera; if isA(c, classOf("/Script/Engine.CameraComponent")) then cam = c end end)
    local GS = classOf("/Script/Engine.Default__GameplayStatics")
    local tpl = nil
    pcall(function() tpl = psc.Template end)
    if not (cam and GS and valid(tpl)) then return 0, "no camera component, GameplayStatics or emitter template" end
    H.extras = {}
    for i = 1, Hail.CONFIG.FX_COPIES do
        local off = Hail.CONFIG.FX_COPY_OFFSETS[i] or { X = 0, Y = 0, Z = 0 }
        log("SpawnEmitterAttached(" .. tpl:GetFName():ToString() .. ") copy " .. i)
        local ok, p = pcall(function() return GS:SpawnEmitterAttached(tpl, cam, FName("None"), off, { Pitch = 0, Yaw = 0, Roll = 0 }, { X = 1, Y = 1, Z = 1 }, 0, true, 0, true) end)
        if ok and isA(p, classOf(PSC_CLASS)) then
            pcall(function() p.CustomTimeDilation = Hail.CONFIG.FX_SPEED end)
            local path = pathOf(p)
            if path then H.extras[#H.extras + 1] = path end
        end
    end
    return #H.extras
end
local function stopExtras()
    for _, p in ipairs(extraEmitters()) do pcall(function() p:DeactivateSystem() end) end
    H.extras = {}
end
Hail.stopExtras = stopExtras
-- while `untilClock` lasts the emitter runs fast and the snow is held; then both are put back (fxStep)
local function fxStep()
    if H.libVersion ~= VERSION then return true end                 -- a newer copy takes over (H.fxOn stays, so it
                                                                    -- keeps what was recorded before the storm)
    local psc, tc = snowEmitter()
    if not (psc and tc) then H.fxOn = false; return true end
    local C = Hail.CONFIG
    if os.clock() > (H.fxUntil or 0) then
        if not H.fxEnding then
            H.fxEnding = true
            pcall(stopExtras)
            pcall(function() psc.CustomTimeDilation = tonumber(H.fxWas) or 1 end)
            pcall(function() tc.targetSnowing = tonumber(H.fxSnowWas) or 0; tc.snowing = math.min(num(tc.snowing), tonumber(H.fxSnowWas) or 0) end)
            pcall(function() tc.snowTarget = tonumber(H.fxGroundWas) or 0 end)
            if H.fxOwnWind then pcall(function() tc.windTarget = tonumber(H.fxWindWas) or num(tc.windTarget) end) end
        end
        -- the white melts away over about half a minute, back to what lay before
        local done = true
        pcall(function()
            local to = tonumber(H.fxGroundLevelWas) or 0
            local now = num(tc.snowLevel)
            if now > to + 0.01 then tc.snowLevel = math.max(to, now - 0.0004); done = false end   -- a few minutes
        end)
        if done then H.fxOn, H.fxEnding = false, false; return true end
        return false
    end
    local pw = H.fxPower or 1
    if H.fxCopies and proven("more") and #H.extras < C.FX_COPIES and (H.extrasTried or 0) < os.clock() - 5 then
        H.extrasTried = os.clock()
        pcall(spawnExtras, psc)
    end
    pcall(function()
        if math.abs(num(psc.CustomTimeDilation) - C.FX_SPEED) > 0.01 then psc.CustomTimeDilation = C.FX_SPEED end
        local want = C.FX_SNOW * pw
        tc.targetSnowing = want
        if num(tc.snowing) < want - 0.02 then tc.snowing = num(tc.snowing) + (want - num(tc.snowing)) * 0.3 end
        -- the ground whitens as it piles up (slowly: about 0.6 a minute at the top)
        local g = C.FX_GROUND * pw * pw
        tc.snowTarget = g
        if num(tc.snowLevel) < g then tc.snowLevel = math.min(g, num(tc.snowLevel) + 0.001 * pw) end
        -- a hard, gusting wind when the weather itself gives less (a calamity's own gusts are left alone)
        if H.fxOwnWind then
            local base = C.FX_WIND * (0.6 + 0.4 * pw)
            tc.windTarget = base
            if math.random() < 0.08 then H.fxGust = (math.random() < 0.3) and 1.0 or base * (0.5 + math.random() * 0.7) end
            local gto = H.fxGust or base
            tc.wind = num(tc.wind) + (gto - num(tc.wind)) * 0.25
        end
    end)
    return false
end
function Hail.keepFx(power, seconds)
    local psc, tc = snowEmitter()
    if not (psc and tc) then return false, "no snow emitter" end
    if not H.fxOn then
        H.fxWas = num(psc.CustomTimeDilation)
        if H.fxWas <= 0 or H.fxWas > 1.5 then H.fxWas = 1 end
        H.fxSnowWas = num(tc.targetSnowing)
        H.fxGroundWas, H.fxGroundLevelWas = num(tc.snowTarget), num(tc.snowLevel)
        H.fxWindWas = num(tc.windTarget)
        -- hold our own wind only when no calamity holds one (the weather's gusts then do it)
        H.fxOwnWind = not (Bridge.G.weather and Bridge.G.weather.gust and (tonumber(Bridge.G.weather.gustAt) or 0) > os.clock() - 10) and H.fxWindWas < 0.6
    end
    H.fxEnding = false
    H.fxPower = math.max(0.3, math.min(1, tonumber(power) or 1))
    H.fxCopies = H.fxPower >= 0.66                                   -- the copies only in hail of severity 2 and 3
    H.fxUntil = os.clock() + (tonumber(seconds) or 4)
    if not (Bridge.tasks and Bridge.tasks.hail_fx) and Bridge.startTask then H.fxOn = true; Bridge.startTask("hail_fx", fxStep) end
    return true
end
function Hail.keepPouring(power, seconds)
    power = math.max(0.2, math.min(1, tonumber(power) or 1))
    H.pourPower, H.pourRate = power, Hail.CONFIG.RATE_PER_S * power
    H.pourUntil = os.clock() + (tonumber(seconds) or 4)
    if not (Bridge.tasks and Bridge.tasks.hail_pour) and Bridge.startTask then H.pouring = true; Bridge.startTask("hail_pour", pourStep) end
end

-- one weather tick of a hailstorm: `power` 0..1 (severity / 3). Only with every step proven; never more than MAX.
function Hail.storm(power, count)
    if not (proven("size") and proven("white") and proven("fall") and proven("burst")) then return 0, "the stone steps are not all proven" end
    local c = camera()
    if not c then return 0, "no camera" end
    local C = Hail.CONFIG
    local n = tonumber(count) or math.floor(C.PER_TICK * math.max(0.2, math.min(1, power or 1)) + 0.5)
    n = math.min(n, C.MAX_STONES - #H.stones)
    local grip, ccd, made = proven("grip"), proven("ccd"), 0
    local thud = proven("thud")
    for _ = 1, n do
        local p = dropPoint(c)
        local a = spawnStone(p.x, p.y, p.z)
        if a then
            local dead = thud and Hail.deadMaterial(true) or nil
            local ok = pcall(shapeStone, a, stoneWidth(power)) and pcall(whiten, a) and pcall(letFall, a, grip, ccd, dead)
            if ok then made = made + 1 else pcall(function() a:K2_DestroyActor() end) end
        end
    end
    H.made = (H.made or 0) + made
    return made
end

-- where the test stones are now (read only)
function Hail.status()
    local out = { stones = #H.stones, made = H.made or 0, proven = H.proven, positions = {} }
    for i = 1, math.min(#H.stones, 5) do
        local a = stoneActor(H.stones[i])
        if a then
            local ok, l = pcall(function() return a:K2_GetActorLocation() end)
            if ok and l then out.positions[#out.positions + 1] = string.format("fell %.0f cm (now z %.0f), %ds old", num(H.stones[i].z0) - num(l.Z), num(l.Z), os.time() - H.stones[i].t) end
        else
            out.positions[#out.positions + 1] = "gone"
        end
    end
    return out
end

local STEPS = {
    size = "one stone 15 m in front of the camera, made 12 cm across (SetActorScale3D). It hangs in the air, grey",
    white = "one stone, sized, given the engine's plain white material (SetMaterial). It hangs in the air",
    fall = "one stone, sized and white, given physics (SetSimulatePhysics): it drops and lies on the ground",
    burst = "30 falling stones at once in front of the camera (only calls proven by then)",
    grip = "one big stone let fall with heavy spin damping (SetAngularDamping): it should land and stop, not roll",
    ccd = "one big stone with spin damping and continuous collision (SetUseCCD): it should land, not fall through the ground",
    dead = "makes the stones' own physical material (StaticConstructObject: no bounce, high grip), used on nothing yet",
    thud = "one stone with that material (SetPhysMaterialOverride): it should land with a thud and hardly bounce",
    storm = "one weather tick of a hailstorm: about 40 stones of mixed sizes and shapes (needs grip for the weight)",
    pour = "hail pouring for `seconds` (10) at `power` (1): RATE_PER_S stones a second, a few every tenth of a second",
    ice_make = "makes the ice material (KismetMaterialLibrary:CreateDynamicMaterialInstance of BasicShapeMaterial); nothing uses it yet",
    ice_color = "sets the ice material's Color pale blue-grey and reads it back",
    ice_gloss = "sets the ice material's Roughness low (glossy) and reads it back",
    ice_stone = "one 8 cm stone in the ice material, no shadow, hanging 12 m in front of the camera",
    ism_make = "a host actor with an instanced-mesh component added (AddComponentByClass); nothing shown",
    ism_mesh = "the same, the instanced mesh given its stone mesh (SetMobility, SetStaticMesh); nothing shown",
    ism_look = "the same, with no collision and no shadow and the stone material; nothing shown",
    ism_one = "one instanced stone (AddInstance), 4 cm, in the air 15 m in front of the camera",
    ism_many = "2000 instanced stones in a cloud 15 m in front of the camera, timed",
    ism_bake = "stones pour for `seconds` (20); each settled one is baked into the lying layer with ghosts around it",
    more = "three more copies of the snow emitter on the camera, run fast too, for `seconds` (45), with the stones",
    speed = "one stone given its terminal speed at once (SetPhysicsLinearVelocity): it should come down fast, not drop",
    fx = "the game's snow emitter run fast and dense for `seconds` (30) as falling hail, with the stones pouring; then put back",
}
Hail.STEPS = STEPS
local ORDER = { "size", "white", "fall", "burst", "grip", "ccd", "dead", "thud", "storm", "pour", "fx", "speed", "more",
    "ice_make", "ice_color", "ice_gloss", "ice_stone", "ism_make", "ism_mesh", "ism_look", "ism_one", "ism_many", "ism_bake" }

function Hail.step(args)
    args = args or {}
    local id = tostring(args.step or "")
    if id == "" then
        local list = {}
        for i, s in ipairs(ORDER) do list[#list + 1] = i .. ". " .. s .. (proven(s) and " (proven)" or "") .. ": " .. STEPS[s] end
        return { ladder = list, how = "weather_hail_step { step = \"grip\", go = true }: save first", status = Hail.status() }
    end
    if not STEPS[id] then return { ok = false, error = "steps: " .. table.concat(ORDER, ", ") } end
    local need = ({ white = "size", fall = "white", burst = "fall", grip = "fall", ccd = "grip", dead = "ccd", thud = "dead", storm = "burst", pour = "burst", fx = "burst", speed = "thud", more = "fx",
        ice_color = "ice_make", ice_gloss = "ice_color", ice_stone = "ice_make",
        ism_mesh = "ism_make", ism_look = "ism_mesh", ism_one = "ism_look", ism_many = "ism_one", ism_bake = "ism_many" })[id]
    if need and not proven(need) then return { ok = false, error = "run " .. need .. " first" } end
    if not args.go then return { ok = false, wouldDo = STEPS[id], how = "add go = true" } end
    if id == "dead" then
        local pm, why = Hail.deadMaterial(true)
        if not pm then return { ok = false, step = id, error = tostring(why) } end
        local back = {}
        pcall(function() back = { restitution = pm.Restitution, friction = pm.Friction, rMode = pm.RestitutionCombineMode, fMode = pm.FrictionCombineMode } end)
        H.proven.dead = os.date("%H:%M:%S")
        return { ok = true, step = id, did = STEPS[id], readBack = back, name = pm:GetFullName() }
    end
    local c = camera()
    if not c then return { ok = false, error = "no camera (is a game loaded?)" } end
    -- block A: the ice material
    if id == "ice_make" then
        local mid, why = makeIce()
        if not mid then return { ok = false, step = id, error = tostring(why) } end
        H.proven.ice_make = os.date("%H:%M:%S")
        return { ok = true, step = id, did = "made the ice material (not used yet)", name = H.icePath }
    end
    if id == "ice_color" or id == "ice_gloss" then
        local mid = byPath(H.icePath, MID_CLASS) or makeIce()
        if not mid then return { ok = false, step = id, error = "no ice material" } end
        local back
        if id == "ice_color" then
            log("ice: SetVectorParameterValue(Color)")
            mid:SetVectorParameterValue(FName("Color"), Hail.CONFIG.ICE_COLOR)
            local okb, v = pcall(function() return mid:K2_GetVectorParameterValue(FName("Color")) end)
            back = okb and v and string.format("%.2f %.2f %.2f", num(v.R), num(v.G), num(v.B)) or ("unread: " .. tostring(v))
        else
            log("ice: SetScalarParameterValue(Roughness)")
            mid:SetScalarParameterValue(FName("Roughness"), Hail.CONFIG.ICE_ROUGH)
            local okb, v = pcall(function() return mid:K2_GetScalarParameterValue(FName("Roughness")) end)
            back = okb and tostring(v) or ("unread: " .. tostring(v))
        end
        H.proven[id] = os.date("%H:%M:%S")
        return { ok = true, step = id, did = "set on the ice material", readBack = back, note = "a read-back of 0 or black means the material has no parameter of that name" }
    end
    if id == "ice_stone" then
        local mid = Hail.ice() or byPath(H.icePath, MID_CLASS)
        if not mid then return { ok = false, step = id, error = "no ice material" } end
        pcall(dressIce, mid)
        local f = ahead(c, 1200, 0, 0)
        local a, rec = spawnStone(f.x, f.y, f.z)
        if not a then return { ok = false, step = id, error = tostring(rec) } end
        rec.noBake = true
        pcall(shapeStone, a, 8, rec)
        log("ice_stone: SetMaterial(ice), SetCastShadow(false)")
        a.StaticMeshComponent:SetMaterial(0, mid)
        a.StaticMeshComponent:SetCastShadow(false)
        H.proven.ice_stone = os.date("%H:%M:%S")
        return { ok = true, step = id, did = "one 8 cm stone in the ice material hangs 12 m in front of the camera" }
    end
    -- block B: the lying layer
    if id == "ism_make" or id == "ism_mesh" or id == "ism_look" then
        local f = ahead(c, 1500, 0, 0)
        local b, why = newBucket(f.x, f.y, f.z, id == "ism_make" and "make" or id == "ism_mesh" and "mesh" or nil)
        if not b or why then return { ok = false, step = id, error = tostring(why or "no bucket") } end
        H.proven[id] = os.date("%H:%M:%S")
        return { ok = true, step = id, did = STEPS[id], bucket = b }
    end
    if id == "ism_one" or id == "ism_many" then
        local f = ahead(c, 1500, 0, 0)
        local b, why = newBucket(f.x, f.y, f.z)
        if not b or why then return { ok = false, step = id, error = tostring(why or "no bucket") } end
        local n = id == "ism_one" and 1 or 2000
        local t0, made = os.clock(), 0
        for i = 1, n do
            local half = (i % 5 < 3) and 160 or 50
            local T = ghostTransform(f.x, f.y, f.z, 1, half)
            if id == "ism_one" then T.Scale3D = { X = 4 / half, Y = 3.5 / half, Z = 2.5 / half }; T.Translation = { X = f.x, Y = f.y, Z = f.z } end
            if id == "ism_many" then T.Translation.Z = f.z + (math.random() - 0.5) * 300 end
            if addLying(b, half, T) then made = made + 1 end
        end
        H.proven[id] = os.date("%H:%M:%S")
        return { ok = made > 0, step = id, did = made .. " instances added", ms = math.floor((os.clock() - t0) * 1000), look = "15 m in front of the camera, in the air" }
    end
    if id == "ism_bake" then
        local secs = math.max(5, math.min(90, tonumber(args.seconds) or 20))
        H.proven.ism_bake = os.date("%H:%M:%S")
        Hail.keepPouring(tonumber(args.power) or 1, secs)
        return { ok = true, step = id, did = string.format("stones pour for %d s; each settled one is baked into the lying layer with %d ghosts", secs, Hail.CONFIG.GHOSTS) }
    end
    if id == "more" then
        local psc = snowEmitter()
        if not psc then return { ok = false, step = id, error = "no snow emitter" } end
        H.proven.more = os.date("%H:%M:%S")
        local secs = math.max(5, math.min(90, tonumber(args.seconds) or 45))
        Hail.keepFx(1, secs)
        local n, why = spawnExtras(psc)
        if (n or 0) == 0 then H.proven.more = nil; return { ok = false, step = id, error = tostring(why or "no copy was made") } end
        if args.stones ~= false then Hail.keepPouring(1, secs) end
        return { ok = true, step = id, did = string.format("%d copies of the snow emitter on the camera, all %dx fast, with the stones, for %d s", n, Hail.CONFIG.FX_SPEED, secs) }
    end
    if id == "speed" then
        local f = ahead(c, 1500, 0, 600)
        local a = spawnStone(f.x, f.y, f.z)
        if not a then return { ok = false, step = id, error = "no stone" } end
        pcall(shapeStone, a, 5); pcall(whiten, a)
        local v = terminal(5, 0, 0)
        log(string.format("step speed: SetPhysicsLinearVelocity(0, 0, %.0f)", v.Z))
        local okf, ef = pcall(letFall, a, true, true, Hail.deadMaterial(true), v)
        if not okf then return { ok = false, step = id, error = tostring(ef) } end
        H.proven.speed = os.date("%H:%M:%S")
        return { ok = true, step = id, did = string.format("one 5 cm stone thrown down at %.0f m/s from 6 m above the middle of the screen", -v.Z / 100) }
    end
    if id == "fx" then
        local secs = math.max(1, math.min(90, tonumber(args.seconds) or 30))
        local psc = snowEmitter()
        local was = psc and num(psc.CustomTimeDilation) or nil
        log("step fx: psc_snow_light.CustomTimeDilation -> " .. Hail.CONFIG.FX_SPEED .. " for " .. secs .. " s")
        local ok, why = Hail.keepFx(tonumber(args.power) or 1, secs)
        if not ok then return { ok = false, step = id, error = tostring(why) } end
        if args.stones ~= false then Hail.keepPouring(tonumber(args.power) or 1, secs) end
        H.proven.fx = os.date("%H:%M:%S")
        return { ok = true, step = id, did = string.format("the snow emitter runs %dx fast and dense for %d s%s, then is put back", Hail.CONFIG.FX_SPEED, secs, args.stones ~= false and ", with the stones pouring" or ""), emitterSpeedWas = was }
    end
    if id == "pour" then
        local secs = math.max(1, math.min(60, tonumber(args.seconds) or 10))
        Hail.keepPouring(tonumber(args.power) or 1, secs)
        return { ok = true, did = string.format("hail pours for %d s at %d stones a second", secs, math.floor(H.pourRate or 0)) }
    end
    if id == "storm" then
        local made = Hail.storm(tonumber(args.power) or 1, tonumber(args.count))
        return { ok = made > 0, did = made .. " stones of mixed sizes let fall", grip = proven("grip") }
    end
    if id == "burst" then
        local made = 0
        for _ = 1, 30 do
            local p = dropPoint(c)
            local a = spawnStone(p.x, p.y, p.z)
            if a then pcall(shapeStone, a, 12); pcall(whiten, a); pcall(letFall, a, false); made = made + 1 end
        end
        H.proven.burst = os.date("%H:%M:%S")
        return { ok = made > 0, did = made .. " stones let fall" }
    end
    local f = ahead(c, 1500, 0, 0)
    log("step " .. id .. ": spawning one stone")
    local falls = id == "fall" or id == "grip" or id == "ccd" or id == "thud"
    local a, rec = spawnStone(f.x, f.y, f.z + (falls and 300 or 0))
    if not a then return { ok = false, error = tostring(rec) } end
    local ok, e = pcall(shapeStone, a, id == "thud" and 9 or 12)
    if not ok then pcall(function() a:K2_DestroyActor() end); return { ok = false, step = id, error = "size: " .. tostring(e) } end
    if id ~= "size" then
        log("step " .. id .. ": SetMaterial(0, BasicShapeMaterial)")
        local okw, ew = pcall(whiten, a)
        if not okw then return { ok = false, step = id, error = "white: " .. tostring(ew) } end
    end
    if falls then
        log("step " .. id .. ": " .. (id == "thud" and "SetPhysMaterialOverride + " or "") .. ((id == "ccd" or id == "thud") and "SetUseCCD(true) + " or "") .. "SetSimulatePhysics(true)" .. (id ~= "fall" and " + SetAngularDamping(" .. Hail.CONFIG.GRIP .. ")" or ""))
        local okf, ef = pcall(letFall, a, id ~= "fall", id == "ccd" or id == "thud", id == "thud" and Hail.deadMaterial(false) or nil)
        if not okf then return { ok = false, step = id, error = "fall: " .. tostring(ef) } end
    end
    H.proven[id] = os.date("%H:%M:%S")
    return { ok = true, step = id, did = STEPS[id], where = string.format("15 m in front of the camera, in the middle of the screen (camera z %.0f)", c.z),
        check = "weather_hail_step {} shows where it is now" }
end

return Hail
