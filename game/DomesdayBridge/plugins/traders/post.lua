-- post.lua: the screen side of the travelling traders (plugins\traders\plugin.lua loads it, and loads it again whenever
-- this file changes). Research and design: research\travelling_traders.md.
--
-- What is here:
--   * the dialog and the hover card: the game's tooltip card (BigTooltipGeneric_C) and its own buttons (menuButton_C),
--     placed beside the trading post on the screen. A copy of companies\camp.lua's UI part (proven by the villager
--     card and the company camp, 2026-11-30/12-01): Create, AddToViewport, SetVisibility, SetText, SetAnchorsInViewport,
--     SetDesiredSizeInViewport, SetPositionInViewport, GetDesiredSize, RemoveFromParent, GetMousePositionOnViewport,
--     GetViewportScale, GetViewportSize, ProjectWorldLocationToScreen.
--   * the sign: a cart, a flag and a barrel put beside the trading post while a trader is there (plain
--     StaticMeshActors carrying meshes the game has ALREADY loaded: the trading post's own cart, the manor's flag, the
--     trading post's barrel; never LoadAsset). The same calls as the company camp (SpawnActor, SetMobility(2),
--     SetStaticMesh, SetActorEnableCollision(false), K2_DestroyActor), but NEW at this place: the plugin uses them only
--     when its PROVEN.sign is true (after the steps sign_put and sign_take have passed with the player).
--
-- Loading this file makes no game call. It keeps actor and widget paths as strings (never objects) in
-- Bridge.G.tradersPost; another world (a load) forgets them without looking them up.

local Post = { ui = {} }
local UI = Post.ui
local valid = (Bridge and Bridge.valid) or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end

local CONFIG = {
    CARD_Z = 53,             -- above the villager card (50, 51) and the company camp's cards (52, 53 are theirs too: never both at once)
    CLICK_TOP = 0.08,        -- clicks in the top 8% and the bottom 15% of the screen (the game's bars) never open the dialog
    CLICK_BOTTOM = 0.85,
    POST_R_M = 10,           -- the trading post on the screen: a circle of this radius round its middle
    SIGN_R_M = 4,            -- the sign (cart and flag): this radius round its middle
    RING_M = { 12, 15, 18, 21 }, -- the sign stands this far from the trading post's middle (first that fits)
    BEARINGS = 12,           -- directions tried on each ring
    CLEAR_PART_M = 4,        -- open ground between the sign and any part of the trading post
    CLEAR_BUILDING_M = 10,   -- ... and any other building's middle
    FLAT_CM = 90,            -- highest minus lowest ground under the sign (3 traces) at most this
}
Post.CONFIG = CONFIG

-- Meshes the game has loaded while a trading post stands (read live 2026-12-05, Mistlitz): the trading post's own cart
-- and barrel parts; the flag is the manor's (and the company camp's). One that is not loaded is skipped.
Post.MESH = {
    cart = "/Game/MedievalPropsPack/Meshes/cart.cart",
    flag = "/Game/NotStronghold/Buildings/Parts/Flag/flagBig.flagBig",
    barrel = "/Game/NotStronghold/Buildings/Generic/RopeBarrel/ropeBarrel_luv.ropeBarrel_luv",
}
-- the sign's pieces round its middle (cm), turned with the site's yaw
local LAYOUT = {
    { kind = "cart", dx = 0, dy = 0, yaw = 0 },
    { kind = "flag", dx = 0, dy = 260, yaw = 0 },
    { kind = "barrel", dx = 180, dy = -180, yaw = 30 },
}

Bridge = Bridge or {}
Bridge.G = Bridge.G or {}
Bridge.G.tradersPost = Bridge.G.tradersPost or {}
local PS = Bridge.G.tradersPost
PS.panels = PS.panels or {}

-- ---------------------------------------------------------------- the world we are in
function Post.worldNow()
    local key = nil
    pcall(function()
        local p = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if valid(p) then key = p:GetFullName() end
    end)
    return key
end
-- Another game was loaded: the old world's actors died with it; their paths are never looked up again.
function Post.forgetOldWorld(key)
    if key and PS.worldKey ~= key then
        pcall(UI.hideAll)
        PS.sign, PS.worldKey, PS.panels = nil, key, {}
        return true
    end
    return false
end

-- ---------------------------------------------------------------- ground and the sign's place
function Post.ground(world, x, y)
    local KSL = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local black = { R = 0, G = 0, B = 0, A = 0 }
    local hit = {}
    local was = KSL:LineTraceSingle(world, { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
    if not was then return nil end
    local z = nil
    pcall(function() z = num(hit.ImpactPoint.Z) end)
    return z
end

-- Where the sign would stand: open, flat ground on a ring round the trading post. post must be the player's trading
-- post (an SMBuildingMaster, class checked by the caller). Reads only. Returns { x, y, z, yaw, ring } or nil, why.
function Post.chooseSite(world, post)
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    if not (BM and isA(post, BM)) then return nil, "not a building" end
    local l = post:K2_GetActorLocation()
    local px, py, pz = num(l.X), num(l.Y), num(l.Z)
    local yaw0 = 0
    pcall(function() yaw0 = num(post:K2_GetActorRotation().Yaw) end)
    local postName = post:GetFullName()
    -- the post's own parts (plain points)
    local parts = {}
    pcall(function()
        local bs = post.buildings
        for i = 1, #bs do
            local a = bs[i]
            if valid(a) then local p = a:K2_GetActorLocation(); parts[#parts + 1] = { num(p.X), num(p.Y) } end
        end
    end)
    -- other buildings near by (their middles)
    local others = {}
    local reach = (CONFIG.RING_M[#CONFIG.RING_M] + CONFIG.CLEAR_BUILDING_M + 30) * 100
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(b) then
            pcall(function()
                if b:GetFullName() == postName then return end
                local p = b:K2_GetActorLocation()
                local bx, by = num(p.X), num(p.Y)
                if math.abs(bx - px) < reach and math.abs(by - py) < reach then others[#others + 1] = { bx, by } end
            end)
        end
    end
    local partClear, bldClear = (CONFIG.CLEAR_PART_M * 100) ^ 2, (CONFIG.CLEAR_BUILDING_M * 100) ^ 2
    local tried = 0
    for _, ringM in ipairs(CONFIG.RING_M) do
        for k = 0, CONFIG.BEARINGS - 1 do
            local a = math.rad(yaw0 + k * 360 / CONFIG.BEARINGS)
            local x, y = px + math.cos(a) * ringM * 100, py + math.sin(a) * ringM * 100
            local ok = true
            for _, p in ipairs(parts) do if (p[1] - x) ^ 2 + (p[2] - y) ^ 2 < partClear then ok = false; break end end
            if ok then for _, p in ipairs(others) do if (p[1] - x) ^ 2 + (p[2] - y) ^ 2 < bldClear then ok = false; break end end end
            if ok and tried < 12 then
                tried = tried + 1
                local zs = {}
                for _, o in ipairs({ { 0, 0 }, { 250, 0 }, { 0, 250 } }) do
                    local z = Post.ground(world, x + o[1], y + o[2])
                    if not z then ok = false; break end
                    zs[#zs + 1] = z
                end
                if ok then
                    local lo, hi = math.min(table.unpack(zs)), math.max(table.unpack(zs))
                    if hi - lo <= CONFIG.FLAT_CM then
                        -- the cart faces the trading post
                        local face = math.deg(math.atan(py - y, px - x))
                        return { x = math.floor(x), y = math.floor(y), z = math.floor(zs[1]), yaw = math.floor(face), ring = ringM, post = { x = math.floor(px), y = math.floor(py), z = math.floor(pz) } }
                    end
                end
            end
        end
    end
    return nil, "no open, flat ground within " .. CONFIG.RING_M[#CONFIG.RING_M] .. " m of the trading post (" .. tried .. " places checked for ground)"
end

-- ---------------------------------------------------------------- the sign's actors (NEW here: behind PROVEN.sign)
local function spawnPiece(world, meshPath, x, y, z, yaw)
    local SMA = classOf("/Script/Engine.StaticMeshActor")
    local mesh = classOf(meshPath)                         -- StaticFindObject: only if already loaded (never LoadAsset)
    if not SMA then return nil, "no StaticMeshActor class" end
    if not mesh then return nil, "mesh not loaded: " .. meshPath end
    local a = world:SpawnActor(SMA, { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = yaw, Roll = 0 })
    if not valid(a) then return nil, "SpawnActor gave nothing" end
    local p = pathOf(a)
    local ok, e = pcall(function()
        local c = a.StaticMeshComponent
        c:SetMobility(2)                                   -- Movable: a registered Static component refuses a new mesh
        c:SetStaticMesh(mesh)
        a:SetActorEnableCollision(false)                   -- cursor, camera and unit traces pass through
    end)
    if not ok then pcall(function() a:K2_DestroyActor() end); return nil, tostring(e) end
    return { path = p, mesh = meshPath, x = math.floor(x), y = math.floor(y) }
end
-- the actor of a piece, only when it is certainly ours: this world, a plain StaticMeshActor (not a building part),
-- carrying the mesh we gave it, standing where we put it
local function pieceActor(piece)
    if type(PS.sign) ~= "table" or type(piece) ~= "table" or not piece.path then return nil end
    if PS.sign.world ~= PS.worldKey or PS.worldKey ~= Post.worldNow() then return nil end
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
function Post.signRecord() return PS.sign end
function Post.signAny() return type(PS.sign) == "table" and #(PS.sign.pieces or {}) > 0 end
function Post.signStanding()
    local n = 0
    for _, p in ipairs(type(PS.sign) == "table" and PS.sign.pieces or {}) do if pieceActor(p) then n = n + 1 end end
    return n
end
-- what the sign would be made of now: the meshes that are loaded
function Post.signMeshes()
    local out = {}
    for _, piece in ipairs(LAYOUT) do out[#out + 1] = { kind = piece.kind, loaded = classOf(Post.MESH[piece.kind]) ~= nil } end
    return out
end
-- put the sign up at site (plain values). Returns pieces put, why (the last thing that went wrong)
function Post.signPut(site)
    Post.forgetOldWorld(Post.worldNow())
    if PS.sign then Post.signTake() end
    if type(site) ~= "table" or not site.x then return 0, "no site" end
    local world = Bridge.world()
    local rec = { pieces = {}, site = { x = site.x, y = site.y, z = site.z, yaw = site.yaw }, world = PS.worldKey, at = os.time() }
    local why = nil
    local a = math.rad(num(site.yaw))
    local ca, sa = math.cos(a), math.sin(a)
    for _, piece in ipairs(LAYOUT) do
        local x = site.x + piece.dx * ca - piece.dy * sa
        local y = site.y + piece.dx * sa + piece.dy * ca
        local z = Post.ground(world, x, y) or site.z
        local p, w = spawnPiece(world, Post.MESH[piece.kind], x, y, z, num(site.yaw) + piece.yaw)
        if p then rec.pieces[#rec.pieces + 1] = p else why = w end
    end
    PS.sign = rec
    return #rec.pieces, why
end
-- take the sign down (K2_DestroyActor on our own pieces only). Returns how many were taken down.
function Post.signTake()
    local n = 0
    for _, p in ipairs(type(PS.sign) == "table" and PS.sign.pieces or {}) do
        local a = pieceActor(p)
        if a and pcall(function() a:K2_DestroyActor() end) then n = n + 1 end
    end
    PS.sign = nil
    return n
end

-- ---------------------------------------------------------------- the screen: mouse, projection, plain game view
local function layoutLib() return classOf("/Script/UMG.Default__WidgetLayoutLibrary") end
local function widgetLib() return classOf("/Script/UMG.Default__WidgetBlueprintLibrary") end
local function controller() local pc = FindFirstOf("PlayerController"); return valid(pc) and pc or nil end
function UI.view()
    local wl, pc = layoutLib(), controller()
    if not (wl and pc) then return nil end
    local size = wl:GetViewportSize(pc)
    local scale = num(wl:GetViewportScale(pc)); if scale <= 0 then scale = 1 end
    return wl, pc, scale, num(size.X), num(size.Y)
end
function UI.mouse()
    local wl, pc, scale = UI.view()
    if not wl then return nil end
    local ok, m = pcall(function() return wl:GetMousePositionOnViewport(pc) end)
    if not ok or not m then return nil end
    return num(m.X) * scale, num(m.Y) * scale
end
function UI.project(pc, x, y, z)
    local out = {}
    local ok, r = pcall(function() return pc:ProjectWorldLocationToScreen({ X = x, Y = y, Z = z }, out, false) end)
    if not ok or r == false or out.X == nil then return nil end
    return num(out.X), num(out.Y)
end
-- a place on the screen: { x, y, z, r } (cm, r in metres) -> middle and radius in pixels, or nil (behind the camera)
function UI.onScreen(pc, near)
    if type(near) ~= "table" or not near.x then return nil end
    local z = num(near.z) + 150
    local cx, cy = UI.project(pc, near.x, near.y, z)
    if not cx then return nil end
    local R = num(near.r) * 100
    local rad = 0
    for _, o in ipairs({ { R, 0 }, { -R, 0 }, { 0, R }, { 0, -R } }) do
        local px, py = UI.project(pc, near.x + o[1], near.y + o[2], z)
        if px then rad = math.max(rad, math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)) end
    end
    if rad <= 0 then return nil end
    return cx, cy, rad
end
-- The plain game (no map view, no cinematic). forClick: also the ordinary cursor (not building, not attack ...) and no
-- villager under the cursor. The game's own building panel may be open (currentUIMode is not read for a click: a click
-- on the trading post opens it).
function Post.plain(forClick)
    local ok, yes = pcall(function()
        local pawn = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if not valid(pawn) then return false end
        if pawn.mapViewMode == true or pawn.cinematicMode == true then return false end
        if forClick then
            if num(pawn.cursorMode) ~= 0 then return false end
            if valid(pawn.hoverUnit) then return false end
        else
            if num(pawn.currentUIMode) ~= 0 then return false end
        end
        return true
    end)
    return ok and yes == true
end
-- what of ours is under the mouse: "sign", "post" or nil. postPos / site: plain { x, y, z } (cm)
function Post.under(mx, my, postPos, site)
    local wl, pc, scale, vw, vh = UI.view()
    if not wl then return nil end
    if not mx then mx, my = UI.mouse() end
    if not mx then return nil end
    if my < vh * CONFIG.CLICK_TOP or my > vh * CONFIG.CLICK_BOTTOM then return nil end
    if type(site) == "table" and site.x and Post.signAny() then
        local cx, cy, rad = UI.onScreen(pc, { x = site.x, y = site.y, z = site.z, r = CONFIG.SIGN_R_M })
        if cx and math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2) <= rad then return "sign" end
    end
    if type(postPos) == "table" and postPos.x then
        local cx, cy, rad = UI.onScreen(pc, { x = postPos.x, y = postPos.y, z = postPos.z, r = CONFIG.POST_R_M })
        if cx and math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2) <= rad then return "post" end
    end
    return nil
end

-- ---------------------------------------------------------------- widgets: a card and the game's own buttons
-- PS.panels[key] = { card = full name, buttons = { { name, id, label, rect } }, rect, near = { x, y, z, r }, z }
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
function UI.isOpen(key) return PS.panels[key] ~= nil end
function UI.hide(key)
    local P = PS.panels[key]
    PS.panels[key] = nil
    if type(P) ~= "table" then return end
    removeWidget("BigTooltipGeneric_C", P.card)
    for _, b in ipairs(P.buttons or {}) do removeWidget("menuButton_C", b.name) end
end
function UI.hideAll() for key in pairs(PS.panels) do UI.hide(key) end end
-- size and place a panel: beside its place on the screen (or in the middle), buttons in a column below the card
function UI.place(key)
    local P = PS.panels[key]
    if not P then return false end
    local card = byName("BigTooltipGeneric_C", P.card)
    if not card then UI.hide(key); return false end
    local wl, pc, scale, vw, vh = UI.view()
    if not wl then return false end
    local ds = card:GetDesiredSize()
    local cw, ch = num(ds and ds.X), num(ds and ds.Y)
    if cw <= 0 or ch <= 0 then cw, ch = 460, (#(P.buttons or {}) > 0 and 300 or 140) end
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
    if P.near then cx, cy, rad = UI.onScreen(pc, P.near) end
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
        by = by + (e and e.h or 46) * scale + gap
    end
    return true
end
-- the game measures a widget only after its new text is laid out: a quarter of a second later, place it again
-- (Bridge.after is the game-thread queue of main.lua version 2; with an older main.lua nothing is queued)
function UI.refitSoon(key)
    if not (Bridge.after and Bridge.mainVersion and Bridge.mainVersion >= 2) then return end
    Bridge.after(250, function() if PS.panels[key] then pcall(UI.place, key) end end)
end
-- spec = { header, body, buttons = { { id, label } }, near = { x, y, z, r } or nil }. Returns true when shown.
function UI.show(key, spec)
    local wl, pc = UI.view()
    local l = widgetLib()
    if not (wl and pc and l) then return false, "no viewport" end
    local P = PS.panels[key] or { buttons = {} }
    PS.panels[key] = P
    P.near, P.z = spec.near, spec.z or CONFIG.CARD_Z
    local card = byName("BigTooltipGeneric_C", P.card)
    if not card then
        local cls = classOf(CARD_CLASS)
        if not cls then PS.panels[key] = nil; return false, "the card is not loaded" end
        card = l:Create(pc, cls, pc)
        if not valid(card) then PS.panels[key] = nil; return false, "Create gave nothing" end
        P.card = card:GetFullName()
        card:AddToViewport(P.z)
        card:SetVisibility(3)                              -- HitTestInvisible: the card itself never takes a click
    end
    pcall(function() card.HeaderTextBlock:SetText(FText(spec.header or "")) end)
    pcall(function() card.descr_RichTxt:SetText(FText(spec.body or "")) end)
    local made = {}
    for i, b in ipairs(spec.buttons or {}) do
        local e = P.buttons[i]
        local bw = e and byName("menuButton_C", e.name) or nil
        if not bw then
            local cls = classOf(BUTTON_CLASS)
            bw = cls and l:Create(pc, cls, pc) or nil
            if not valid(bw) then break end
            bw:AddToViewport(P.z + 1)                      -- a real button: it takes the click, so it does not also land in the world
            e = { name = bw:GetFullName() }
        end
        e.id, e.label = b.id, b.label
        pcall(function() bw.TextBlock:SetText(FText(b.label)) end)
        made[#made + 1] = e
    end
    for i = #made + 1, #P.buttons do removeWidget("menuButton_C", P.buttons[i].name) end
    P.buttons = made
    UI.place(key)
    UI.refitSoon(key)
    return true
end
-- what of a panel is under the mouse: a button's id, "card", or nil
function UI.hit(key, mx, my)
    local P = PS.panels[key]
    if not P then return nil end
    local function inside(r) return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h end
    for _, b in ipairs(P.buttons or {}) do if inside(b.rect) then return b.id end end
    if inside(P.rect) then return "card" end
    return nil
end

return Post
