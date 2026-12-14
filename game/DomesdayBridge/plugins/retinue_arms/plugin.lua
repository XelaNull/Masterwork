-- Retinue arms: a Domesday plugin (written at the desk 2026-12-13; NOT in plugins\plugins.txt: a line "retinue_arms"
-- there loads it). The user, looking at the game's Retinue screen: "why can't I choose whether each individual
-- retinue is ranged or not? or at least what weapon?"
--
-- NOTHING OF THIS HAS RUN IN THE GAME. Every kind of game write, and the one new kind of read, sits behind its own
-- switch in PROVEN below, all false. With them false the plugin's own look reads no soldier and writes nothing; only
-- the steps of retinue_arms_step do, once, on one named retainer, with go = true.
--
-- WHAT THE PLAYER WILL GET (once the switches are true)
--   * For each retainer one of the CHOICES below: his own arms, sword and shield, polearm, spear and large shield,
--     crossbow (warbow: behind a switch of its own). The choice is made on the game's Retinue screen: plugins\
--     retinue_ui asks the three services at the end of this file. No popup, no message, no letter.
--   * When his retinue is called up he takes the chosen arms; when it stands down he carries his own again.
--   * The standard bearer keeps sword and banner: he has no choice.
--   * The setting MODE: "retainer" (each man his own choice: what the user asked for) or "retinue" (one choice for
--     all men of a retinue but the bearer: the fallback if mixed squads fight badly, see MIXED SQUADS).
--
-- WHAT IS ESTABLISHED, AND FROM WHERE
--   READ in the header dump of 0.8.117 (CXXHeaderDump: ManorLords.hpp, ManorLords_enums.hpp, retinueEditor.hpp,
--   equipmentVariationCustomizationWidget.hpp, RetinueSet.hpp):
--   * A soldier (ASMUnit) holds FEquipment Equipment and FEquipment equipmentOnRally (bodyType, headType, wpnType,
--     shieldType, coifType, helmetType, bonusType: whole numbers, item numbers of EItemType), rangedAtt,
--     shootingRange, shootingRangeSq, bHoldFire, and the functions SetVAMPVariationsToEquipment(),
--     setCrossbowHolsterStateIfNeeded(bool), isRangedUnit(), pickNewShootingTarget(), equip(goodID, forceChange,
--     useCarryingVariationIfPossible), and three maps equipmentMeshVariations / TextureVariations / ColorSchemeUVs
--     keyed by EEquipmentSlot.
--   * THE GAME'S OWN "WEAPON" ARROWS on the Retinue screen's Personalization panel: the editor holds five widgets
--     of the class equipmentVariationCustomizationWidget_C (in personalizationItems_VB). Each has an EquipmentSlot,
--     a retainer, the buttons prevMeshVariationButton / nextMeshVariationButton with a click handler each, and
--     colour boxes. Beside them the soldier has changeMapVariationID(map, slot, change) and
--     getItemVariationName(goodID). So by every name the arrows step through the MESH VARIATIONS OF THE ITEM HE
--     ALREADY HAS in that slot: a look. Nothing in that widget names an item number.
--   * The editor also holds RS_Weapons (a list of FRetinueSet), ID_Weapon, ID_Shield, isTwoHanded, isSpear. Of its
--     own buttons only cat_next_1, cat_next_6, prev_pattern_body and prev_pattern_shield have click handlers; no
--     button named for weapons has one. A GUESS from that: the weapon sets are what is left of an older screen, or
--     are stepped by code the header does not show.
--   NOT SETTLED FROM DISK: whether a click on the Weapon arrows ever changes Equipment.wpnType. The step arms_look
--   settles it: look, click the arrow in the game, look again.
--   READ in other people's files (knowledge\techniques\squad-roles-by-re-equipping.md; the Invasion Mod's export of
--   DT_Items for game 0.8.111, library\github\GarrettGruss__manor-lords-mod\...\levers.md), NOT RUN BY US:
--   * A shipped mod (Adaptive Retinue Manager 3.4.3) arms a retinue squad with spears (wpnType 133, shieldType 271)
--     or crossbows (wpnType 0, shieldType 206: the crossbow sits in the SHIELD field) by writing those two numbers,
--     then rangedAtt 32, shootingRange 11500 and shootingRangeSq, then SetVAMPVariationsToEquipment() and, for the
--     crossbow, setCrossbowHolsterStateIfNeeded(false). It leaves the standard bearer alone and never writes
--     equipmentOnRally, from which it copies a man's own arms back.
--   * Item rows (0.8.111): 278 retinue_sidearms att 3; 250 retinue_polearms att 5, charge 5, pierce 2; 290
--     shields_retinue_small def 3, block 3; 133 spears att 1, reach 120; 271 shields_large def 4, block 8; 205
--     warbows slot Shield, rangedAtt 16, range 12750; 206 crossbows slot Shield, rangedAtt 32, range 11500.
--   SEEN IN PLAY by us (knowledge\game\inside-the-soldier-stat-rebuild-and-training.md, a read on 2026-12-13): of
--   one rallied retinue some men read weapon +5 and no shield (the polearm), others weapon +3 and defence +3 (sword
--   and small shield). So the game itself already arms retainers in two ways: sword and shield, or polearm.
--   READ in the game's decompiled program, untested: one routine rebuilds a soldier's fight numbers from his worn
--   items at every equip, unequip, spawn and load; it sets rangedAtt and shootingRange to 0 and adds the rows of
--   the items, the shield slot's rangedAtt and shootingRange among them. A plain field write does not call it.
--   GUESSES: that the two field writes plus the redraw call are enough for a man to FIGHT with the new arms (his
--   attack and defence stay those of his old arms until the game rebuilds them: arms_look after arms_redraw_once
--   shows whether the redraw does); that a retainer shoots once the three ranged numbers are set (the other mod
--   says so, nobody here saw it); the warbow kit (by likeness to the crossbow only).
--
-- THE DESIGN
--   * RECORDS, per retainer, in the plugin's store (they follow the save): d.men[key] = { kit, day }. The key is the
--     man's name, as the core's retinue ledger keys men (after a load every unit is a new object, and the game
--     keeps no number of a man that Lua can read); of two men with one name the second by experience is "Name#2",
--     the pairing the ledger makes. A man the player renames loses his choice and carries his own arms.
--     d.squads[region] = kit for the mode "retinue".
--   * THE LOOK (every 3 s, only with every switch true and ENABLED): for each living retainer of the core's list
--     (Bridge.retinueUnits) his equipment numbers are read and copied. In the field (his squad's rallyingStatus 1
--     or 2) and armed by the game with his own arms (Equipment equals equipmentOnRally): the kit's two numbers are
--     written, for a ranged kit the three ranged numbers, then the redraw call. Stood down and still holding what
--     this plugin gave him: his own two numbers are copied back from equipmentOnRally, which the game keeps and this
--     plugin never writes. No hook, no timer of its own, at most K.MAX_PER_PASS men a look.
--   * "DOES HE CARRY IT" is asked of the equipment numbers only, never of rangedAtt (see TWO WRITERS).
--   * THE STANDARD BEARER: a man whose Equipment or equipmentOnRally holds the banner (157) or the banner sword
--     (312) is never written and cannot be given a choice. The game appoints the bearer late in a rally: a squad in
--     the field with no bearer seen is left alone for K.BEARER_WAIT_PASSES looks first.
--   * A WRITE THAT DOES NOT READ BACK stops the automatic part for this game run (S.halted).
--   * SWITCHED OFF while men carry chosen arms: the look gives them their own back (the same proven writes). The
--     plugin's stop() writes nothing to the game: it runs at every reload of this file. A man left with chosen arms
--     gets his own from the game at his next rally.
--
-- TWO WRITERS ON rangedAtt (the knowledge page's warning)
--   The core's stat applier (Scripts\commands.lua, applyBonus) writes rangedAtt on every retainer every 3 s: the
--   game's value plus the shares that quirks and training registered. Read in that code: a value it did not write
--   itself is taken as the new base, so a 32 written here becomes 32 plus the man's share at its next look, and
--   nothing stacks. The other mod fought it only because it tested "is rangedAtt still 32" and wrote again. This
--   plugin never tests the ranged numbers to decide anything; it writes them when it writes the arms, and again
--   only where rangedAtt reads 0 on a man who carries a ranged kit (the game rebuilt his numbers).
--   ONE WRITER, once the core offers it: Bridge.setStatBase(unit, source, { rangedAtt = n } or nil). Where that
--   function exists this plugin hands the base to the applier and never writes rangedAtt itself (rangedWrite
--   below); shootingRange and shootingRangeSq, which the applier does not touch, stay this plugin's.
--   A side effect that fits: the training plugin lets archery grow only while rangedAtt is above 0, so a man with a
--   crossbow trains archery while his retinue is in the field.
--
-- MIXED SQUADS (orders are given to a squad, not to a man)
--   READ: shooting is a matter of the single soldier (his own rangedAtt, shootingRange, bHoldFire,
--   pickNewShootingTarget, isRangedUnit); a squad keeps averages of its men's numbers (avgStats), which the AI of
--   the other lords sorts squads by. GUESS: in a retinue of swords with two crossbows the two shoot at what comes
--   into their range while the squad stands, and walk into the melee with everyone else when the squad is sent to
--   attack, with no weapon in the weapon field (attack from training alone). Whether an attack order stops a mixed
--   squad at shooting range is NOT KNOWN; the retinue's own row may also lack the skill "fire at will". The watched
--   test of two crossbowmen in one retinue answers it; MODE = "retinue" is there if the answer is bad.
--
-- NEVER used here: equip(), unequip(), equipFromTemplate, equipmentOnRally as a target of a write, the data tables,
--   LoadAsset, hooks, timers of its own, the cheat manager, the player's log, popups, letters, setTask, any spawn.

local NAME = "retinue_arms"

-- the game's numbers held here (each with its name beside it: the desk tool namecheck and the list `enums` below)
local SPEAR = 133            -- EItemType::spears
local BANNER = 157           -- EItemType::Banner
local WARBOW = 205           -- EItemType::warbows
local CROSSBOW = 206         -- EItemType::crossbows
local POLEARM = 250          -- EItemType::retinue_polearms
local LARGE_SHIELD = 271     -- EItemType::shields_large
local SIDEARM = 278          -- EItemType::retinue_sidearms
local SMALL_SHIELD = 290     -- EItemType::shields_retinue_small
local BANNER_SWORD = 312     -- EItemType::banner_carrier_sword
local RALLYING = 1           -- ERallyingStatus::Rallying
local RALLIED = 2            -- ERallyingStatus::Rallied
local UNIT = "/Script/ManorLords.SMUnit"
local REGION = "/Script/ManorLords.Region"

-- EVERY SWITCH IS FALSE: nothing here has run in the game. A switch is set to true by hand, in this file, only after
-- its own step of retinue_arms_step has been watched in the live game, one step a request, on one rallied retainer.
local PROVEN = {
    look = false,     -- the READ (step arms_look): Equipment and equipmentOnRally numbers, the ranged numbers, att
                      -- and def of one retainer, his squad's rallyingStatus, the open editor's ID_Weapon.
                      -- SEEN before it is set: the step answers with numbers that fit the man on screen (a
                      -- swordsman reads 278 / 290, a polearm man 250 / 0, the bearer 312 / 157), stood down and
                      -- rallied, and the game runs on.
    equip = false,    -- the WRITE of Equipment.wpnType and Equipment.shieldType (steps arms_once and arms_undo).
                      -- SEEN: the two numbers read back, the game runs on, the man still stands in his squad and
                      -- answers orders; arms_undo puts his old numbers back and they read back.
    redraw = false,   -- the CALL unit:SetVAMPVariationsToEquipment() (step arms_redraw_once).
                      -- SEEN: after arms_once and this call the man is DRAWN with the new arms (a spear and a large
                      -- shield in his hands), and after arms_undo with his own again. Note from arms_look whether
                      -- att and def changed with the call.
    ranged = false,   -- the WRITE of rangedAtt, shootingRange and shootingRangeSq (step arms_ranged_once).
                      -- SEEN: the three numbers read back; the man SHOOTS at an enemy inside his range (a bandit
                      -- camp will do) and the bolt does harm; arms_undo sets them back and he stops.
    holster = false,  -- the CALL unit:setCrossbowHolsterStateIfNeeded(false) (step arms_holster_once). Not needed
                      -- by the automatic part; used by it only once true. SEEN: the crossbow is in his hands, not
                      -- on his back, and the game runs on.
    bow = false,      -- the warbow kit (205 in the shield field, 16 / 12750): no mod we read uses it on a retainer.
                      -- SEEN: arms_once with kit = "bow", the redraw and arms_ranged_once pass as for the crossbow
                      -- and he looses arrows. Until then the kit is not offered to the player.
    auto = false,     -- the automatic part (step arms_auto_once, which needs look, equip, redraw and ranged true).
                      -- SEEN: a choice recorded for two men, the retinue called up, arms_auto_once: both carry
                      -- their kits, the bearer his banner, everyone else his own; stood down and one more
                      -- arms_auto_once: nobody holds a chosen kit; called up again: the game armed them with their
                      -- own first. Then, and only then, the look does this by itself.
}

-- THE CHOICES, in one place. wpn and shield are what is written to Equipment.wpnType and Equipment.shieldType;
-- ranged = { att, range } what a ranged kit needs besides; twoHanded is told to the screen and changes nothing here.
-- foreign: arms no retainer carries by himself (so a man found holding them was armed by this plugin).
-- needs: a switch of PROVEN beyond the common ones. Only item numbers the game's own unit rows already use.
local CHOICES = {
    { id = "own", name = "His own arms" },
    { id = "sword", name = "Sword and shield", wpn = SIDEARM, shield = SMALL_SHIELD, twoHanded = false },      -- the retinue's own pair
    { id = "polearm", name = "Polearm", wpn = POLEARM, shield = 0, twoHanded = true },                         -- the retinue's own other weapon
    { id = "spear", name = "Spear and large shield", wpn = SPEAR, shield = LARGE_SHIELD, twoHanded = false, foreign = true },   -- the spear militia's pair
    { id = "crossbow", name = "Crossbow", wpn = 0, shield = CROSSBOW, twoHanded = true, foreign = true, ranged = { att = 32, range = 11500 } },
    { id = "bow", name = "Warbow", wpn = 0, shield = WARBOW, twoHanded = true, foreign = true, ranged = { att = 16, range = 12750 }, needs = "bow" },
}
local BY_ID = {}
for _, c in ipairs(CHOICES) do BY_ID[c.id] = c end

local K = {
    MAX_PER_PASS = 12,           -- men armed or put back in one look (a redraw's cost is not measured yet)
    BEARER_WAIT_PASSES = 5,      -- looks a squad in the field is left alone while no man of it holds the banner
    REGION_SCAN_PASSES = 20,     -- the regions' retinue squads are looked up again this often (mode "retinue")
}

Bridge.G.retinue_arms = Bridge.G.retinue_arms or {}
local S = Bridge.G.retinue_arms          -- kept across reloads of this file within one game run
S.on = S.on or {}                        -- unit path -> { key, kit, wpn, shield, ranged }: armed by this plugin in this run
S.wait = S.wait or {}                    -- squad id -> looks waited for its bearer
S.count = S.count or { reads = 0, equip = 0, redraw = 0, ranged = 0, holster = 0 }
S.passNo = S.passNo or 0
-- S.test: the one change a step made and has not undone: { active, key, path, kit, before = {...}, did = {...} }

local API = nil

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) local n = tonumber(v); if not n or n ~= n then return 0 end return n end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function str(x)
    if type(x) == "string" then return x end
    local ok, v = pcall(function() return x:ToString() end)
    return ok and type(v) == "string" and v or ""
end
local function pathOf(o)
    local ok, n = pcall(function() return o:GetFullName() end)
    if not ok or type(n) ~= "string" then return nil end
    return n:match("^%S+%s+(.+)$")
end
local CLS = {}
local function isA(o, clsPath)
    local c = CLS[clsPath]
    if not valid(c) then
        local ok, f = pcall(StaticFindObject, clsPath)
        c = ok and valid(f) and f or nil
        CLS[clsPath] = c
    end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
-- the player's language (the Domesday i18n layer, domain "retinue_arms"); English without it
local function T(s, a)
    local Dm = Bridge.Domesday
    if Dm and Dm.t then local ok, r = pcall(Dm.t, s, a, NAME); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. text
    if API then API.log(text) end
end
local function data()
    local d = API.store.get()
    d.men = d.men or {}            -- key -> { kit = "spear", day = n }
    d.squads = d.squads or {}      -- region key -> kit id (mode "retinue")
    return d
end
local function today()
    local ok, c = pcall(function() return API.view.calendar() end)
    return ok and type(c) == "table" and num(c.daysTotal) or nil
end
local function mode() return setting("MODE", "retainer") == "retinue" and "retinue" or "retainer" end
local function offered(c) return c ~= nil and (c.needs == nil or PROVEN[c.needs] == true) end
local function writesProven() return PROVEN.look == true and PROVEN.equip == true and PROVEN.redraw == true and PROVEN.ranged == true end
local function provenSays()
    return "look = " .. tostring(PROVEN.look) .. ", equip = " .. tostring(PROVEN.equip) .. ", redraw = " .. tostring(PROVEN.redraw) ..
        ", ranged = " .. tostring(PROVEN.ranged) .. ", auto = " .. tostring(PROVEN.auto)
end
-- may the look arm men by itself now? true, or false and why
local function autoReady()
    if not (writesProven() and PROVEN.auto == true) then
        return false, "not proven in play yet (" .. provenSays() .. "): the look reads no soldier and writes nothing; only the steps do"
    end
    if S.halted then return false, "stopped for this game run: " .. tostring(S.halted) end
    if setting("ENABLED", false) ~= true then return false, "switched off (ENABLED)" end
    return true, nil
end
local function kitOfPair(wpn, shield)
    for _, c in ipairs(CHOICES) do if c.wpn ~= nil and c.wpn == wpn and c.shield == shield then return c end end
    return nil
end

-- ---------------------------------------------------------------- reading (plain values, copied at once)
-- The living retainers of the core's list, each with his key. Reads the core itself makes every 3 s: the name, dead,
-- the experience. m.u is the game object: used inside the one call, never kept.
local function roster()
    local list, byName = {}, {}
    if type(Bridge.retinueUnits) ~= "function" then return list end
    local ok, units = pcall(Bridge.retinueUnits)
    if not ok or type(units) ~= "table" then return list end
    for _, u in ipairs(units) do
        pcall(function()
            if not (valid(u) and isA(u, UNIT)) or u.dead then return end
            local m = { u = u, path = pathOf(u), name = str(u.DisplayName), xp = num(u.combatExperience) }
            if not m.path or m.name == "" then return end
            list[#list + 1] = m
            byName[m.name] = byName[m.name] or {}
            table.insert(byName[m.name], m)
        end)
    end
    for name, same in pairs(byName) do
        table.sort(same, function(a, b) if a.xp ~= b.xp then return a.xp > b.xp end return a.path < b.path end)
        for i, m in ipairs(same) do m.key = (i == 1) and name or (name .. "#" .. i) end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end
local function keysOf(men) local t = {}; for i, m in ipairs(men) do t[i] = m.key end return t end
local function manByKey(men, key)
    for _, m in ipairs(men) do if m.key == key then return m end end
    return nil
end
local function manByPath(men, path)
    for _, m in ipairs(men) do if m.path == path then return m end end
    return nil
end
-- THE NEW READ (PROVEN.look): a man's equipment and ranged numbers, as plain numbers; nil when it could not be read
local function gear(u)
    local g = nil
    pcall(function()
        local e, r = u.Equipment, u.equipmentOnRally
        g = { wpn = num(e.wpnType), shield = num(e.shieldType), rallyWpn = num(r.wpnType), rallyShield = num(r.shieldType),
              rangedAtt = num(u.rangedAtt), range = num(u.shootingRange), rangeSq = num(u.shootingRangeSq) }
    end)
    if g then S.count.reads = S.count.reads + 1 end
    return g
end
local function isBearer(g)
    return g.shield == BANNER or g.rallyShield == BANNER or g.wpn == BANNER_SWORD or g.rallyWpn == BANNER_SWORD
end
local function squadIdOf(u)
    local id = 0
    pcall(function() id = num(u.assignedSquadID.Value) end)
    return id
end
local function squadComponent()
    local ok, f = pcall(FindFirstOf, "SquadComponent")
    if ok and valid(f) then return f end
    return nil
end
-- a squad's rallyingStatus (0 stood down, 1 rallying, 2 rallied) from the copy GetSquad hands out; nil: no such squad
local function squadStatus(sc, id)
    local st = nil
    pcall(function()
        local h = { Value = id }
        if id <= 0 or sc:IsValidSquad(h) ~= true then return end
        st = num(sc:GetSquad(h).rallyingStatus)
    end)
    return st
end
-- mode "retinue": which region's retinue a squad is (region key = the last part of the region's full name, the key
-- the approval rows keep in their records too)
local function regionKeyOf(squadId)
    if squadId <= 0 then return nil end
    S.regions = S.regions or {}
    if S.regions[squadId] == nil or not S.regionsAt or S.passNo - S.regionsAt >= K.REGION_SCAN_PASSES or S.passNo < S.regionsAt then
        local map = {}
        local ok, all = pcall(FindAllOf, "BP_Region_C")
        if ok and type(all) == "table" then
            for _, r in ipairs(all) do
                pcall(function()
                    if not (valid(r) and isA(r, REGION)) then return end
                    local id = num(r.retinueSquadID.Value)
                    local p = pathOf(r)
                    if id > 0 and p then map[id] = p:match("([^%.:]+)$") end
                end)
            end
        end
        S.regions, S.regionsAt = map, S.passNo
    end
    return S.regions[squadId]
end
-- the kit recorded for this man (an entry of CHOICES with arms of its own), or nil: his own
local function wanted(d, m)
    local id = nil
    if mode() == "retinue" then
        local rk = regionKeyOf(m.squad or 0)
        id = rk and d.squads[rk] or nil
    else
        local rec = d.men[m.key]
        id = type(rec) == "table" and rec.kit or nil
    end
    local c = id and BY_ID[id] or nil
    if c and c.wpn ~= nil and offered(c) then return c end
    return nil
end

-- ---------------------------------------------------------------- the writes (one kind each)
-- KIND "equip": the two equipment numbers. Returns ok, what was read back.
local function writeEquip(u, wpn, shield)
    S.count.equip = S.count.equip + 1
    local ok, e = pcall(function()
        u.Equipment.wpnType = wpn
        u.Equipment.shieldType = shield
    end)
    if not ok then return false, "write failed: " .. tostring(e) end
    local back = nil
    pcall(function() local q = u.Equipment; back = { wpn = num(q.wpnType), shield = num(q.shieldType) } end)
    if not back or back.wpn ~= wpn or back.shield ~= shield then
        return false, "written " .. wpn .. " / " .. shield .. ", but it reads back as " .. tostring(back and back.wpn) .. " / " .. tostring(back and back.shield)
    end
    return true, back
end
-- KIND "redraw": the figure is drawn again from his equipment
local function redraw(u)
    S.count.redraw = S.count.redraw + 1
    local ok, e = pcall(function() u:SetVAMPVariationsToEquipment() end)
    if not ok then return false, "the call failed: " .. tostring(e) end
    return true
end
-- KIND "ranged": the three ranged numbers. rangedAtt goes through the core's applier where the core offers a base
-- (Bridge.setStatBase: one writer); else it is written here, once, and the applier adds its share on top.
local function rangedWrite(u, att, range, rangeSq)
    S.count.ranged = S.count.ranged + 1
    local via = type(Bridge.setStatBase) == "function" and "the core's applier" or "this plugin"
    local ok, e = pcall(function()
        if via == "this plugin" then u.rangedAtt = att
        else Bridge.setStatBase(u, NAME, att > 0 and { rangedAtt = att } or nil) end
        u.shootingRange = range
        u.shootingRangeSq = rangeSq or (range * range)
    end)
    if not ok then return false, "write failed: " .. tostring(e) end
    local back = num(u.shootingRange)
    if math.abs(back - range) > 0.5 then return false, "shootingRange written " .. range .. ", but it reads back as " .. back end
    return true, via
end
-- KIND "holster": the crossbow off his back
local function holster(u)
    S.count.holster = S.count.holster + 1
    local ok, e = pcall(function() u:setCrossbowHolsterStateIfNeeded(false) end)
    if not ok then return false, "the call failed: " .. tostring(e) end
    return true
end

-- ---------------------------------------------------------------- the pass (the look's work; also the step arms_auto_once)
-- opts.backOnly: nobody is armed, men holding chosen arms get their own back. opts.dry: reads only; the plan is told.
-- opts.noWait: a squad with no bearer in sight is not waited for (the step, which is refused such a squad unless told).
local function pass(opts)
    opts = opts or {}
    local out = { men = 0, armed = 0, back = 0, ranged = 0, carrying = 0, bearers = 0, waiting = 0, later = 0, left = 0, plan = opts.dry and {} or nil }
    local d = data()
    if next(d.men) == nil and next(d.squads) == nil and next(S.on) == nil then
        out.idle = "no choice is recorded: no soldier was read"
        return out
    end
    local sc = squadComponent()
    if not sc then out.idle = "no world: no soldier was read"; return out end
    local men = roster()
    out.men = #men
    local squads = {}
    for _, m in ipairs(men) do
        m.g = gear(m.u)
        m.squad = squadIdOf(m.u)
        local q = squads[m.squad]
        if not q then q = { status = squadStatus(sc, m.squad), bearer = false }; squads[m.squad] = q end
        if m.g and isBearer(m.g) then m.bearer = true; q.bearer = true end
    end
    -- a squad in the field with no bearer yet: the game appoints him late; wait a few looks before arming its men
    for id, q in pairs(squads) do
        local inField = q.status == RALLYING or q.status == RALLIED
        if inField and not q.bearer then
            out.noBearer = out.noBearer or {}
            out.noBearer[#out.noBearer + 1] = id
            if not (opts.dry or opts.noWait) then S.wait[id] = (S.wait[id] or 0) + 1 end
            q.wait = not opts.noWait and (S.wait[id] or 0) <= K.BEARER_WAIT_PASSES
        else
            S.wait[id] = nil
        end
    end
    for id in pairs(S.wait) do if not squads[id] then S.wait[id] = nil end end

    local budget = K.MAX_PER_PASS
    local function halt(m, why)
        S.halted = tostring(m.key) .. ": " .. tostring(why)
        note("the automatic arming is stopped for this game run: " .. S.halted)
    end
    -- his own arms back, from the game's own memory of them
    local function putBack(m, mine, carried)
        local g = m.g
        if g.rallyWpn == 0 and g.rallyShield == 0 then out.left = out.left + 1; return end    -- the game's memory is empty: nothing to copy
        if budget <= 0 then out.later = out.later + 1; return end
        budget = budget - 1
        if opts.dry then out.plan[#out.plan + 1] = m.key .. ": his own arms back (" .. g.rallyWpn .. " / " .. g.rallyShield .. ")"; return end
        local ok, why = writeEquip(m.u, g.rallyWpn, g.rallyShield)
        if not ok then halt(m, why); return end
        if (mine and mine.ranged) or (carried and carried.ranged) then
            local okr, whyr = rangedWrite(m.u, 0, 0, 0)
            if not okr then halt(m, whyr); return end
        end
        local okd, whyd = redraw(m.u)
        if not okd then halt(m, whyd); return end
        S.on[m.path] = nil
        out.back = out.back + 1
    end
    local function arm(m, kit, wasRanged)
        if budget <= 0 then out.later = out.later + 1; return end
        budget = budget - 1
        if opts.dry then out.plan[#out.plan + 1] = m.key .. ": " .. kit.id .. " (" .. kit.wpn .. " / " .. kit.shield .. (kit.ranged and (", ranged " .. kit.ranged.att .. " at " .. kit.ranged.range) or "") .. ")"; return end
        local ok, why = writeEquip(m.u, kit.wpn, kit.shield)
        if not ok then halt(m, why); return end
        if kit.ranged then
            local okr, whyr = rangedWrite(m.u, kit.ranged.att, kit.ranged.range)
            if not okr then halt(m, whyr); return end
            out.ranged = out.ranged + 1
        elseif wasRanged then
            local okr, whyr = rangedWrite(m.u, 0, 0, 0)       -- from a ranged kit of ours to a melee one
            if not okr then halt(m, whyr); return end
        end
        local okd, whyd = redraw(m.u)
        if not okd then halt(m, whyd); return end
        if kit.id == "crossbow" and PROVEN.holster == true then holster(m.u) end
        S.on[m.path] = { key = m.key, kit = kit.id, wpn = kit.wpn, shield = kit.shield, ranged = kit.ranged ~= nil or nil }
        out.armed = out.armed + 1
    end

    local seen = {}
    for _, m in ipairs(men) do
        seen[m.path] = true
        local g, q = m.g, squads[m.squad]
        local mine = S.on[m.path]
        if S.halted and not opts.dry then
            out.left = out.left + 1
        elseif not g then
            out.left = out.left + 1
        elseif m.bearer then
            S.on[m.path] = nil
            out.bearers = out.bearers + 1
        elseif S.test and S.test.active and S.test.path == m.path then
            out.left = out.left + 1                       -- a step's change is on him: arms_undo first
        else
            local inField = q.status == RALLYING or q.status == RALLIED
            local ownNow = g.wpn == g.rallyWpn and g.shield == g.rallyShield
            local carried = kitOfPair(g.wpn, g.shield)
            -- does he hold what this plugin gave him? what this run wrote, or arms no retainer has by himself
            local holdsOurs = not ownNow and ((mine ~= nil and g.wpn == mine.wpn and g.shield == mine.shield) or (carried ~= nil and carried.foreign == true))
            local kit = (not opts.backOnly) and wanted(d, m) or nil
            if not inField then
                -- stood down: the game arms him with his own at the next rally. Only what this plugin left on him goes back.
                if holdsOurs then putBack(m, mine, carried) elseif mine then S.on[m.path] = nil end
            elseif not kit then
                if holdsOurs then putBack(m, mine, carried) elseif mine then S.on[m.path] = nil end
            elseif g.wpn == kit.wpn and g.shield == kit.shield then
                -- he carries it: told by the equipment numbers alone. The ranged numbers are written again only
                -- where the game wiped them (0), never because the applier raised them.
                out.carrying = out.carrying + 1
                if kit.ranged and g.rangedAtt <= 0 then
                    if opts.dry then out.plan[#out.plan + 1] = m.key .. ": ranged numbers again (they read 0)"
                    else
                        local okr, whyr = rangedWrite(m.u, kit.ranged.att, kit.ranged.range)
                        if okr then out.ranged = out.ranged + 1 else halt(m, whyr) end
                    end
                end
            elseif q.wait then
                out.waiting = out.waiting + 1
            elseif (ownNow and (g.wpn ~= 0 or g.shield ~= 0)) or holdsOurs then
                arm(m, kit, holdsOurs and ((mine ~= nil and mine.ranged == true) or (carried ~= nil and carried.ranged ~= nil)))
            else
                out.left = out.left + 1                   -- not armed by the game yet, or arms nobody here knows
            end
        end
    end
    for p in pairs(S.on) do if not seen[p] then S.on[p] = nil end end
    return out
end

local function tick()
    S.passNo = S.passNo + 1
    local ok, why = autoReady()
    S.autoWhy = why
    if ok then
        S.lastPass = pass({})
    elseif writesProven() and PROVEN.auto == true and not S.halted and next(S.on) ~= nil then
        S.lastPass = pass({ backOnly = true })            -- switched off while men carry chosen arms: their own back
    end
end

-- ---------------------------------------------------------------- choosing (records only: no game write)
local function currentId(d, m)
    local c = wanted(d, m)
    return c and c.id or "own"
end
-- Returns true and what was recorded, or false and why.
local function chooseFor(m, id)
    local c = BY_ID[id]
    if not c then return false, "no such choice: " .. tostring(id) end
    if not offered(c) then return false, "not offered yet: " .. c.id .. " has not passed its test in play" end
    if not writesProven() then return false, "not proven in play yet (" .. provenSays() .. "): no choice is kept" end
    local g = gear(m.u)
    if g and isBearer(g) then return false, "the standard bearer keeps his banner" end
    local d = data()
    local what = { key = m.key, kit = c.id, mode = mode() }
    if mode() == "retinue" then
        local rk = regionKeyOf(squadIdOf(m.u))
        if not rk then return false, "his retinue's region was not found" end
        d.squads[rk] = (c.id ~= "own") and c.id or nil
        what.retinue = rk
    else
        d.men[m.key] = (c.id ~= "own") and { kit = c.id, day = today() } or nil
    end
    API.store.save()
    local auto, autoWhy = autoReady()
    what.takesEffect = auto and "within a few seconds if his retinue is in the field, else when it is called up"
        or ("recorded only: the automatic arming is not at work (" .. tostring(autoWhy) .. ")")
    return true, what
end
local function manOfUnit(unit)
    if not (valid(unit) and isA(unit, UNIT)) then return nil end
    local p = pathOf(unit)
    return p and manByPath(roster(), p) or nil
end
-- SERVICE retinue_arms.choices(unit): everything the Retinue screen needs for one retainer (unit may be left out:
-- the list alone). Reads his equipment only once PROVEN.look is true.
local function svcChoices(unit)
    local ready, why = autoReady()
    local out = { mode = mode(), ready = ready, why = why, canChoose = writesProven(), choices = {} }
    for _, c in ipairs(CHOICES) do
        out.choices[#out.choices + 1] = { id = c.id, name = T(c.name), ranged = c.ranged ~= nil, twoHanded = c.twoHanded == true, offered = offered(c) }
    end
    local m = unit ~= nil and manOfUnit(unit) or nil
    if m then
        m.squad = squadIdOf(m.u)
        out.key, out.current = m.key, currentId(data(), m)
        if PROVEN.look == true then
            local g = gear(m.u)
            if g then
                out.bearer = isBearer(g)
                local c = kitOfPair(g.wpn, g.shield)
                out.carries = c and c.id or nil
            end
        end
    end
    return out
end
-- SERVICE retinue_arms.current(unit): the id of his choice ("own" when none), or nil for something that is no retainer
local function svcCurrent(unit)
    local m = manOfUnit(unit)
    if not m then return nil end
    m.squad = squadIdOf(m.u)
    return currentId(data(), m)
end
-- SERVICE retinue_arms.choose(unit, id): true and { key, kit, mode, takesEffect }, or false and why. Never raises.
local function svcChoose(unit, id)
    local ok, a, b = pcall(function()
        local m = manOfUnit(unit)
        if not m then return false, "not a living retainer of yours" end
        return chooseFor(m, id)
    end)
    if not ok then return false, tostring(a) end
    return a, b
end

-- ---------------------------------------------------------------- commands
local function cmdStatus()
    local d = data()
    local ready, why = autoReady()
    local list = {}
    for _, c in ipairs(CHOICES) do
        list[#list + 1] = { id = c.id, name = c.name, wpnType = c.wpn, shieldType = c.shield, rangedAtt = c.ranged and c.ranged.att or nil,
            shootingRange = c.ranged and c.ranged.range or nil, twoHanded = c.twoHanded, offered = offered(c) }
    end
    return {
        ok = true, version = "0.1.0", proven = PROVEN,
        atWork = ready, whyNot = why, enabled = setting("ENABLED", false) == true, mode = mode(),
        rangedAttWrittenBy = type(Bridge.setStatBase) == "function" and "the core's applier (Bridge.setStatBase)" or "this plugin, once; the core's applier adds its share on top",
        choices = list, men = d.men, retinues = d.squads,
        armedNow = S.on, waitingForBearer = S.wait, halted = S.halted,
        counts = S.count, lastPass = S.lastPass, test = S.test or "none",
        testStill = (S.test and S.test.active) and ("a step's change is still on " .. tostring(S.test.key) .. ": run arms_undo") or nil,
        last = S.last or "nothing yet",
    }
end

local STEPS = {
    { "arms_look", "READ (go): one retainer's Equipment and equipmentOnRally numbers, ranged numbers, att, def, his squad's rallyingStatus, and the open Retinue screen's ID_Weapon. { name = \"...\" }" },
    { "arms_once", "WRITE (go): Equipment.wpnType and shieldType of ONE rallied retainer, nothing else. { name = \"...\", kit = \"spear\" }" },
    { "arms_redraw_once", "CALL (go): SetVAMPVariationsToEquipment() on that retainer. { name = \"...\" }" },
    { "arms_ranged_once", "WRITE (go): rangedAtt, shootingRange, shootingRangeSq of the retainer arms_once gave a ranged kit. { name = \"...\" }" },
    { "arms_holster_once", "CALL (go): setCrossbowHolsterStateIfNeeded(false) on the retainer arms_once gave the crossbow. { name = \"...\" }" },
    { "arms_undo", "WRITE (go): everything the steps did to that retainer is put back as it was before arms_once" },
    { "arms_choose", "(go) record a choice, as the Retinue screen will: { name = \"...\", kit = \"spear\" }; no game write" },
    { "arms_auto_once", "WRITES (go): ONE pass of the automatic part, now: every retainer with a recorded choice. Needs look, equip, redraw and ranged true. Without go: the plan, from reads" },
    { "arms_forget", "(go) forget every recorded choice; no game write" },
}
local function findMan(args)
    local men = roster()
    if #men == 0 then return nil, nil, "no living retainer of yours was found" end
    local name = args.name
    if type(name) ~= "string" or name == "" then return nil, men, "name = \"...\" is needed: one of " .. table.concat(keysOf(men), ", ") end
    local m = manByKey(men, name)
    if not m then return nil, men, "no retainer \"" .. name .. "\": there are " .. table.concat(keysOf(men), ", ") end
    return m, men, nil
end
local function gearSays(g)
    return { wpnType = g.wpn, shieldType = g.shield, onRallyWpnType = g.rallyWpn, onRallyShieldType = g.rallyShield,
             rangedAtt = g.rangedAtt, shootingRange = g.range, shootingRangeSq = g.rangeSq }
end
-- the Retinue screen, if it is open: plain numbers of the game's own weapon choice (never a text of a set)
local function editorSays(manPath)
    local out = { open = false }
    pcall(function()
        local ui = FindFirstOf("MainUICPP_C")
        if not valid(ui) then return end
        local w = ui.retiuneEditor_C_0
        if not valid(w) then return end
        local full = w:GetFullName()
        if type(full) ~= "string" or not full:find("retinueEditor_C", 1, true) then return end
        if w:IsVisible() ~= true then return end
        out.open = true
        out.ID_Weapon, out.ID_Shield = num(w.ID_Weapon), num(w.ID_Shield)
        out.isTwoHanded, out.isSpear = w.isTwoHanded == true, w.isSpear == true
        out.weaponSets = #w.RS_Weapons
        local sel = w.selectedRetainer
        if valid(sel) and isA(sel, UNIT) then out.selectedIsHim = pathOf(sel) == manPath end
    end)
    return out
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = PROVEN, note = "one step a request; without go = true a step only says what it would do" }
    end
    local go = args.go == true
    local t = S.test

    if step == "arms_forget" then
        local d = data()
        local n = 0
        for _ in pairs(d.men) do n = n + 1 end
        for _ in pairs(d.squads) do n = n + 1 end
        if not go then return { ok = true, would = "forget " .. n .. " recorded choice(s); nothing in the game changes" } end
        d.men, d.squads = {}, {}
        API.store.save()
        return { ok = true, forgotten = n }
    elseif step == "arms_auto_once" then
        if not writesProven() then return { ok = false, error = "refused: this step does several kinds of write on several men; look, equip, redraw and ranged must each have passed alone first (" .. provenSays() .. ")" } end
        local plan = pass({ dry = true, noWait = true })
        local warn = plan.noBearer and ("no standard bearer was seen in squad " .. table.concat(plan.noBearer, ", ") ..
            ": the game may not have appointed him yet, and the man it picks afterwards would be armed. Wait until one man holds the banner, or add anyway = true") or nil
        if not go then
            return { ok = true, would = plan.plan, counts = plan, warning = warn, halted = S.halted,
                     note = "reads only so far. Add go = true to do it once" .. (S.halted and "; a stop from an earlier failure is in force: add again = true to lift it" or "") }
        end
        if warn and args.anyway ~= true then return { ok = false, error = warn } end
        if S.halted then
            if args.again ~= true then return { ok = false, error = "stopped earlier in this game run (" .. tostring(S.halted) .. "): add again = true to lift the stop and try once more" } end
            S.halted = nil
        end
        local out = pass({ noWait = true })
        note("test: one automatic pass (armed " .. out.armed .. ", put back " .. out.back .. ")")
        return { ok = S.halted == nil, result = out, halted = S.halted, armedNow = S.on }
    end

    if step == "arms_undo" then
        if not (t and t.active) then return { ok = true, result = "no step's change is on anybody: nothing to undo" } end
        local m = manByPath(roster(), t.path)
        if not m then
            if go then t.active = false end
            return { ok = true, result = tostring(t.key) .. " is gone (dead, or another game was loaded): nothing to undo" }
        end
        local b = t.before
        local would = "on " .. m.key .. ": Equipment.wpnType = " .. b.wpn .. ", shieldType = " .. b.shield ..
            (t.did.ranged and ("; rangedAtt = " .. b.rangedAtt .. ", shootingRange = " .. b.range .. ", shootingRangeSq = " .. b.rangeSq) or "") ..
            (t.did.redraw and "; SetVAMPVariationsToEquipment()" or "")
        if not go then return { ok = true, would = would } end
        local g = gear(m.u)
        local kit = BY_ID[t.kit]
        if g and kit and (g.wpn ~= kit.wpn or g.shield ~= kit.shield) then
            t.active = false
            return { ok = true, result = "left alone: he no longer holds what the step wrote (now " .. g.wpn .. " / " .. g.shield .. "): the game armed him anew", now = gearSays(g) }
        end
        local ok, why = writeEquip(m.u, b.wpn, b.shield)
        if not ok then return { ok = false, error = why } end
        local okr, whyr = true, nil
        if t.did.ranged then okr, whyr = rangedWrite(m.u, b.rangedAtt, b.range, b.rangeSq) end
        local okd, whyd = true, nil
        if t.did.redraw then okd, whyd = redraw(m.u) end
        t.active, t.undoneAt = false, os.date("%H:%M:%S")
        note("test: undone on " .. m.key)
        local after = gear(m.u)
        return { ok = okr and okd, did = would, rangedProblem = whyr, redrawProblem = whyd, now = after and gearSays(after) or nil,
                 note = t.did.holster and "the holster call was not taken back: the redraw with his own arms is what puts the crossbow away" or nil }
    end

    local m, men, err = findMan(args)
    if not m then return { ok = false, error = err, men = men and keysOf(men) or nil } end
    local sc = squadComponent()
    local squad = squadIdOf(m.u)
    local status = sc and squadStatus(sc, squad) or nil

    if step == "arms_choose" then
        local c = BY_ID[args.kit]
        if not c then return { ok = false, error = "kit = one of own, sword, polearm, spear, crossbow, bow" } end
        if not go then return { ok = true, would = "record " .. c.id .. " for " .. m.key .. " (mode " .. mode() .. "); nothing in the game changes" } end
        local ok, what = chooseFor(m, c.id)
        if not ok then return { ok = false, error = what } end
        return { ok = true, result = what }
    elseif step == "arms_look" then
        if not go then
            return { ok = true, would = "read of " .. m.key .. ": Equipment and equipmentOnRally (wpnType, shieldType), rangedAtt, shootingRange, shootingRangeSq, att, def, block, range, his squad's rallyingStatus; and, with the Retinue screen open, its ID_Weapon, ID_Shield, isTwoHanded, isSpear and the length of RS_Weapons. Nothing is written",
                     note = "a read of a new kind: add go = true" }
        end
        local g = gear(m.u)
        if not g then return { ok = false, error = "his equipment could not be read" } end
        local out = { ok = true, name = m.key, squad = squad, rallyingStatus = status, standardBearer = isBearer(g), equipment = gearSays(g) }
        local c = kitOfPair(g.wpn, g.shield)
        out.carries = c and c.id or "nothing this plugin knows"
        out.ownArmsNow = g.wpn == g.rallyWpn and g.shield == g.rallyShield
        pcall(function() out.att, out.def, out.block, out.range = num(m.u.att), num(m.u.def), num(m.u.block), num(m.u.range) end)
        out.record = currentId(data(), { key = m.key, squad = squad })
        if type(Bridge.statModTotal) == "function" then
            local okt, share = pcall(Bridge.statModTotal, m.u:GetFullName(), "rangedAtt")
            if okt then out.coresRangedShare = share end
        end
        out.retinueScreen = editorSays(m.path)
        out.note = "to settle what the game's own Weapon arrows do: look, click the arrow on this man in the game, look again. The same wpnType both times: the arrows change the look only"
        return out
    elseif step == "arms_once" then
        local c = BY_ID[args.kit]
        if not (c and c.wpn ~= nil) then return { ok = false, error = "kit = one of sword, polearm, spear, crossbow, bow" } end
        if t and t.active then return { ok = false, error = "a step's change is still on " .. tostring(t.key) .. ": run arms_undo first (one retainer at a time)" } end
        local g = gear(m.u)
        if not g then return { ok = false, error = "his equipment could not be read" } end
        if isBearer(g) then return { ok = false, error = m.key .. " is the standard bearer: he keeps his banner" } end
        if status ~= RALLIED and args.anyway ~= true then
            return { ok = false, error = m.key .. "'s retinue is not rallied (rallyingStatus " .. tostring(status) .. "): call it up and wait until it stands, so that the game has armed him first" }
        end
        local would = "Equipment.wpnType = " .. c.wpn .. " and Equipment.shieldType = " .. c.shield .. " on " .. m.key .. " (now " .. g.wpn .. " / " .. g.shield .. "); nothing else: no redraw, no stat"
        if not go then return { ok = true, would = would, note = "watch for: nothing to see yet (the figure is not drawn anew). Add go = true to write it" } end
        local ok, why = writeEquip(m.u, c.wpn, c.shield)
        S.test = { active = ok, key = m.key, path = m.path, kit = c.id, at = os.date("%H:%M:%S"), did = { equip = true },
                   before = { wpn = g.wpn, shield = g.shield, rangedAtt = g.rangedAtt, range = g.range, rangeSq = g.rangeSq } }
        note("test: " .. would .. (ok and " (done)" or (" (" .. tostring(why) .. ")")))
        -- a write that did not take: his old numbers are written back at once (the same kind of write); no change stays on him
        local backOk = nil
        if not ok then backOk = writeEquip(m.u, g.wpn, g.shield) end
        local after = gear(m.u)
        return { ok = ok, error = (not ok) and why or nil, did = would, before = gearSays(g), now = after and gearSays(after) or nil,
                 oldNumbersWrittenBack = backOk, next = ok and "arms_redraw_once, then arms_look; arms_undo puts it back" or nil }
    end

    -- the three steps that go on from arms_once, on the same man
    if not (t and t.active) then return { ok = false, error = "run arms_once first: this step works on the retainer arms_once changed" } end
    if t.path ~= m.path then return { ok = false, error = "the step's change is on " .. tostring(t.key) .. ", not on " .. m.key } end
    local kit = BY_ID[t.kit]
    if step == "arms_redraw_once" then
        local would = m.key .. ":SetVAMPVariationsToEquipment()"
        if not go then return { ok = true, would = would, note = "watch for: he is drawn with the " .. kit.name:lower() .. ". Add go = true to call it" } end
        local ok, why = redraw(m.u)
        t.did.redraw = true
        note("test: " .. would .. (ok and " (done)" or (" (" .. tostring(why) .. ")")))
        return { ok = ok, error = (not ok) and why or nil, did = would, next = "arms_look: did att and def change with the call?" }
    elseif step == "arms_ranged_once" then
        if not kit.ranged then return { ok = false, error = "the " .. kit.id .. " is no ranged kit: arms_undo, then arms_once with kit = \"crossbow\"" } end
        local r = kit.ranged
        local would = "on " .. m.key .. ": rangedAtt = " .. r.att .. ", shootingRange = " .. r.range .. ", shootingRangeSq = " .. (r.range * r.range)
        if not go then return { ok = true, would = would, note = "watch for: he shoots at an enemy within " .. math.floor(r.range / 100) .. " m. Add go = true to write it" } end
        local ok, via = rangedWrite(m.u, r.att, r.range)
        t.did.ranged = true
        note("test: " .. would .. (ok and " (done)" or (" (" .. tostring(via) .. ")")))
        local after = gear(m.u)
        return { ok = ok, error = (not ok) and via or nil, did = would, rangedAttWrittenBy = ok and via or nil, now = after and gearSays(after) or nil,
                 note = "within 3 seconds the core's applier may raise rangedAtt by this man's share from quirks and training: that is its one addition, not a second write of ours" }
    elseif step == "arms_holster_once" then
        if kit.id ~= "crossbow" then return { ok = false, error = "only for the crossbow" } end
        local would = m.key .. ":setCrossbowHolsterStateIfNeeded(false)"
        if not go then return { ok = true, would = would, note = "watch for: the crossbow in his hands, not on his back. Add go = true to call it" } end
        local ok, why = holster(m.u)
        t.did.holster = true
        note("test: " .. would .. (ok and " (done)" or (" (" .. tostring(why) .. ")")))
        return { ok = ok, error = (not ok) and why or nil, did = would }
    end
    return { ok = false, error = "no step " .. tostring(step) }
end

-- what belongs to the game that was running: forgotten when another save is loaded (every unit is a new object)
local function fresh()
    S.on, S.wait, S.regions, S.regionsAt = {}, {}, nil, nil
    S.test, S.halted, S.lastPass = nil, nil, nil
end

if Bridge.TESTKIT then S.kit = { PROVEN = PROVEN, CHOICES = CHOICES, K = K, tick = tick, pass = pass, roster = roster } end

return {
    name = NAME,
    title = "Retinue arms",
    version = "0.1.0",
    api = "1",
    about = "Choose each retainer's arms: sword and shield, polearm, spear and large shield, or crossbow. Not at work yet: its tests in play have not passed.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = false, text = "Each retainer takes up the arms you chose for him when his retinue is called up, and his own again when it stands down. Off: every man carries his own arms." },
        MODE = { type = "choice", default = "retainer", order = 1, label = "Arms are chosen for",
            text = "Each man: every retainer has his own choice. Whole retinue: one choice for all men of a retinue but its standard bearer.",
            choices = { { value = "retainer", label = "Each man" }, { value = "retinue", label = "Whole retinue" } } },
    },

    -- every item number written to a soldier, and the two the bearer is known by: a number that now means something
    -- else refuses the plugin before anything of it runs
    enums = {
        { "EItemType", "spears", SPEAR }, { "EItemType", "Banner", BANNER }, { "EItemType", "warbows", WARBOW },
        { "EItemType", "crossbows", CROSSBOW }, { "EItemType", "retinue_polearms", POLEARM }, { "EItemType", "shields_large", LARGE_SHIELD },
        { "EItemType", "retinue_sidearms", SIDEARM }, { "EItemType", "shields_retinue_small", SMALL_SHIELD },
        { "EItemType", "banner_carrier_sword", BANNER_SWORD },
        { "ERallyingStatus", "Rallying", RALLYING }, { "ERallyingStatus", "Rallied", RALLIED },
    },

    start = function(api)
        API = api
        api.every(3, tick)
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        api.provide("retinue_arms.choices", svcChoices)
        api.provide("retinue_arms.current", svcCurrent)
        api.provide("retinue_arms.choose", svcChoose)
        api.on("game.loaded", fresh)
    end,

    -- another save was loaded: its own choices are in api.store now; what was armed belongs to the old game
    reloaded = function(api) fresh() end,

    -- nothing is written to the game here: this runs at every reload of the file and every change of a setting. A man
    -- left with chosen arms is given his own by the game at his next rally; a step's change stays for arms_undo.
    stop = function(api) end,
}
