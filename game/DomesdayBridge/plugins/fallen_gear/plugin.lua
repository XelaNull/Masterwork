-- Arms of the fallen (fallen_gear): after a battle, a share of the arms and armour on the enemy's dead comes into
-- the storehouse of the side that holds the field.
--
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below, and while
-- one switch is false the plugin registers no listener and no timer: it only answers fallen_gear_status and
-- fallen_gear_step (one manual step a request, a write only with go = true).
--
-- The idea is another mod's (Battlefield Loot, knowledge\mods\battlefield-loot-and-bandit-loot.md): each dead soldier
-- still wears what he fought in, and unit:GetEquippedID(slot) names it for the slots Body 0, Weapon 1, Shield 2 and
-- Helmet 3. That mod needs two ALT keys and has no notion of a battle ending. Ours needs no key: the watchers
-- (Scripts\domesday_watch.lua) tell on the bus when a fight of the player's is over ("battle.ended"), and keep the
-- name of every man of both sides they saw in it (Bridge.G.watch.battle.units: plain Lua, read only here).
--
-- WHAT THE GAME DOES ALREADY (looked for before this was built):
--   * It has no stripping of the dead. Its task GrabLootOrDismantle and a unit's ItemsLooted are the raiders' theft
--     from buildings (knowledge\techniques\raids-and-bandit-camps.md).
--   * The player's OWN dead: by another team's measure a dead militiaman's weapons go from his home back to the
--     storehouse within about a day, by the game itself (knowledge\game\families-corpses-militia-gear.md). So the
--     player's own dead are NEVER searched here: their arms would exist twice.
--
-- THE RULES
--   Whose dead   The enemy's only: the men of the squads that fought the player's squads, as the watchers named them
--                while they lived. A side is never guessed from where a body lies.
--   Who gets it  The player, for a fight in which he holds the field. "battle.ended" carries the fallen of each side
--                and names no winner, so the field is looked at a few seconds after the fight: it is held when one of
--                the player's men who fought is alive and stands nearer to the middle of the enemy's dead than any
--                living man of the enemy who fought (or none of them lives). A fight that was not held gives nothing.
--   When         Fights that end soon after one another are one battle. The field is searched once, in small
--                portions, when no fight is on, K.SEARCH_AFTER_S seconds have passed, and the village events have
--                made up their mind about this battle (below).
--   How much     Not everything. Each piece survives or not by a fixed rule from the body's own numbers (where it
--                lies, its role, the slot, what is in it), so the same body gives the same pieces however often the
--                game is loaded. The share is the setting SHARE (30%); body armour survives half as often.
--   Where to     The player's finished storehouse nearest the field, then the other storehouses of that region, only
--                as far as each has room (storageLimitGeneric less numStoredGeneric). What does not fit is lost.
--   Once ever    A body that was searched, or left to the Spoils of war, is noted by its place (whole centimetres) in
--                this plugin's records, which follow the save. Nothing is written on the body. A battle that waits
--                is kept the same way, so a save made between the fight and the search loses nothing: after a load
--                the bodies are found again by their place.
--   Told how     No message. One line in the mod's log, and "fallen_gear.gathered" on the bus:
--                { day, battleDay, bodies, gone, found, kept, stored, lost, goods = { { item, n } } }.
--
-- THE VILLAGE EVENTS' "SPOILS OF WAR" (plugins\events, not changed by this plugin). After a battle won against a
-- real force the events raise a choice, days later: bread and ale, or silver. The two must not pay twice for one
-- battle. The events judge a battle with their own rule HQ.spoilsDue (reached as Bridge.eventsHunger.spoilsDue) on
-- their own record of it (Bridge.G.events.data.levels[map].battle), both plain Lua. This plugin asks that rule, and
-- copies none of it:
--   it answers "wait" or "raise"  -> this plugin waits too (the bodies lie for weeks);
--   it answers "drop"             -> the events give nothing for this battle: the field is searched;
--   the events' record is gone    -> they have judged. If their message came since this battle began to wait
--                                    (L.last.spoils is on or after its first day, and is not the day that stood
--                                    there before), the battle is THEIRS: nothing is gathered and the bodies are
--                                    noted as done. If not, the field is searched.
-- With the events switched off there is nobody to wait for. So the Spoils of war stand for the great victories (20
-- of the enemy fallen and more, at most once in 45 days, as the events' settings say) and the arms of the fallen for
-- every other fight the player holds the field in.
--
-- AI LORDS. Nothing is given to a lord who holds the field, and this is why: the only bodies he could strip there
-- are the player's dead, whose weapons the game already sends home (above), so the same spear would exist twice; a
-- baron and the bandits have no storehouse at all; and nobody has seen a village lord's AI use goods put into his
-- store. What is the same for both sides: only the holder of a field strips it. The player gets nothing from a field
-- he does not hold.
--
-- GAME CALLS
--   New to the pack: unit:GetEquippedID(slot) on a dead soldier (PROVEN.slots).
--   Of kinds the pack makes already: StaticFindObject and IsA on a unit and a building; a unit's dead, realPos,
--   currentUnitRole, assignedSquadID.Value and Equipment's numbers; FindAllOf("SMUnit") and
--   FindAllOf("VAMP_DefaultUnit_C"); the length of a region's corpses; a building's ownerPawn, Data.bType,
--   Data.constructed, Region, K2_GetActorLocation, storageLimitGeneric and numStoredGeneric;
--   region:getStockOfGood; building:addToInventory({ Type, amt }) (the lever store.give's own call, made here on the
--   building itself because the room is asked of that one building first).
--   No squad is read, no list of the game's is indexed, no text of the game's is read.

local NAME = "fallen_gear"
local UNIT, BUILDING = "/Script/ManorLords.SMUnit", "/Script/ManorLords.SMBuildingMaster"

-- Nothing runs by itself until all three have been watched in play (the order and what to watch: fallen_gear_step).
local PROVEN = {
    slots = false,   -- GetEquippedID(0..3) on a dead soldier answers with plain item numbers: step look_bodies
    give = false,    -- one body's goods arrive in a storehouse whose room was read first: step gear_once
    field = false,   -- after a real fight the plugin names the right bodies, the right side and the right store: step look_field
}

-- the game's numbers this file holds, each once (they stand in ENUMS below, which the platform checks before the
-- plugin starts: a number that now means something else refuses the plugin)
local SPEAR = 133            -- EItemType::spears
local GAMBESON = 163         -- EItemType::gambesons
local MAIL = 164             -- EItemType::mail_armor
local SIDEARM = 177          -- EItemType::weapons_sidearms
local POLEARM = 178          -- EItemType::weapons_polearms
local WARBOW = 205           -- EItemType::warbows
local CROSSBOW = 206         -- EItemType::crossbows
local SMALL_SHIELD = 270     -- EItemType::shields_small
local LARGE_SHIELD = 271     -- EItemType::shields_large
local HELMET = 273           -- EItemType::militia_helmets_resource
local PLATE = 293            -- EItemType::PlateArmor
-- worn things that are no trade good themselves, counted as the good of their kind
local SHORT_AXE = 223        -- EItemType::shortAxe
local RETINUE_POLEARM = 250  -- EItemType::retinue_polearms
local RETINUE_SIDEARM = 278  -- EItemType::retinue_sidearms
local RETINUE_SHIELD = 290   -- EItemType::shields_retinue_small
local HELMET_TIER0 = 285     -- EItemType::helmets_militia_tier0
local HELMET_RETINUE1 = 276  -- EItemType::helmets_retinue_tier1
local HELMET_RETINUE3 = 294  -- EItemType::helmets_retinue_tier3
local HELMET_POOR = 288      -- EItemType::mercenary_helmet_poor
local HELMET_MEDIUM = 289    -- EItemType::mercenary_helmet_medium
local STORE_SMALL = 72       -- EBuildingType::Storehouse_Lv1
local STORE_LARGE = 99       -- EBuildingType::Storehouse_Lv2
local SLOT_BODY = 0          -- EEquipmentSlot::Body
local SLOT_WEAPON = 1        -- EEquipmentSlot::Weapon
local SLOT_SHIELD = 2        -- EEquipmentSlot::Shield
local SLOT_HELMET = 3        -- EEquipmentSlot::Helmet
local ROLE_RETAINER = 4      -- EUnitRole::Retainer
local ROLE_SOLDIER = 5       -- EUnitRole::Soldier
local ROLE_BANDIT = 17       -- EUnitRole::BanditRecruit
local ENUMS = {
    { "EItemType", "spears", SPEAR }, { "EItemType", "gambesons", GAMBESON }, { "EItemType", "mail_armor", MAIL },
    { "EItemType", "weapons_sidearms", SIDEARM }, { "EItemType", "weapons_polearms", POLEARM }, { "EItemType", "warbows", WARBOW },
    { "EItemType", "crossbows", CROSSBOW }, { "EItemType", "shields_small", SMALL_SHIELD }, { "EItemType", "shields_large", LARGE_SHIELD },
    { "EItemType", "militia_helmets_resource", HELMET }, { "EItemType", "PlateArmor", PLATE },
    { "EItemType", "shortAxe", SHORT_AXE }, { "EItemType", "retinue_polearms", RETINUE_POLEARM },
    { "EItemType", "retinue_sidearms", RETINUE_SIDEARM }, { "EItemType", "shields_retinue_small", RETINUE_SHIELD },
    { "EItemType", "helmets_militia_tier0", HELMET_TIER0 }, { "EItemType", "helmets_retinue_tier1", HELMET_RETINUE1 },
    { "EItemType", "helmets_retinue_tier3", HELMET_RETINUE3 }, { "EItemType", "mercenary_helmet_poor", HELMET_POOR },
    { "EItemType", "mercenary_helmet_medium", HELMET_MEDIUM },
    { "EBuildingType", "Storehouse_Lv1", STORE_SMALL }, { "EBuildingType", "Storehouse_Lv2", STORE_LARGE },
    { "EEquipmentSlot", "Body", SLOT_BODY }, { "EEquipmentSlot", "Weapon", SLOT_WEAPON },
    { "EEquipmentSlot", "Shield", SLOT_SHIELD }, { "EEquipmentSlot", "Helmet", SLOT_HELMET },
    { "EUnitRole", "Retainer", ROLE_RETAINER, warn = true }, { "EUnitRole", "Soldier", ROLE_SOLDIER, warn = true },
    { "EUnitRole", "BanditRecruit", ROLE_BANDIT, warn = true },
}

-- What a slot's number gives. Only what is known to be an arm or a piece of armour: a number that is not here gives
-- NOTHING and is counted for the status (S.unknown), so that the table can grow from what was seen in play. (The other
-- mod gives a helmet for whatever the helmet slot holds, a hood too, and a gambeson for a brigand's rags: not here.)
-- Seen on bodies by the other mod's author on this game build: the eleven goods themselves, the short axe and the
-- retinue's small shield. By the item's name only, never seen on a body: the retinue's polearm and sidearm and the
-- five helmets.
local GOOD = {
    [SLOT_BODY] = { [GAMBESON] = GAMBESON, [MAIL] = MAIL, [PLATE] = PLATE },
    [SLOT_WEAPON] = { [SPEAR] = SPEAR, [SIDEARM] = SIDEARM, [POLEARM] = POLEARM, [WARBOW] = WARBOW, [CROSSBOW] = CROSSBOW,
        [SHORT_AXE] = SIDEARM, [RETINUE_POLEARM] = POLEARM, [RETINUE_SIDEARM] = SIDEARM },
    [SLOT_SHIELD] = { [SMALL_SHIELD] = SMALL_SHIELD, [LARGE_SHIELD] = LARGE_SHIELD, [RETINUE_SHIELD] = SMALL_SHIELD },
    [SLOT_HELMET] = { [HELMET] = HELMET, [HELMET_TIER0] = HELMET, [HELMET_RETINUE1] = HELMET, [HELMET_RETINUE3] = HELMET,
        [HELMET_POOR] = HELMET, [HELMET_MEDIUM] = HELMET },
}
-- for the log and the status only (English; nothing the player reads)
local GOOD_NAME = { [SPEAR] = "Spears", [GAMBESON] = "Gambesons", [MAIL] = "Mail Armor", [SIDEARM] = "Sidearms", [POLEARM] = "Polearms",
    [WARBOW] = "Warbows", [CROSSBOW] = "Crossbows", [SMALL_SHIELD] = "Small Shields", [LARGE_SHIELD] = "Large Shields",
    [HELMET] = "Helmets", [PLATE] = "Plate Armor" }
local STORES = { [STORE_SMALL] = true, [STORE_LARGE] = true }
local FIGHTERS = { [ROLE_RETAINER] = true, [ROLE_SOLDIER] = true, [ROLE_BANDIT] = true }     -- (for the step look_bodies only: whom it shows first)

local K = {
    SHARE = 0.3,            -- the setting's default: of each piece on a body, the chance that it can be used again
    ARMOUR_FACTOR = 0.5,    -- body armour (gambeson, mail, plate) survives this much as often: the blow that kills a man goes through his coat
    SEARCH_AFTER_S = 30,    -- real seconds without a fight before the field is searched (the watchers' own end of a fight is 20 s)
    LOOK_PORTION = 60,      -- men looked at in one pass (every 3 s) when a fight has ended: alive or dead, and where
    PORTION = 25,           -- bodies searched in one pass
    MAX_MEN = 2000,         -- of one fight, at most this many names are taken from the watchers
    TOL = 30,               -- cm: a body is "the same place" within this (the note of a searched body, and finding a body again after a load)
    CELL = 200,             -- cm: the grid the places are sorted into for that
    GIVE_UP_DAYS = 25,      -- a battle still waiting this many game days after its last fight is given up (a body lies about 30 days)
    DONE_DAYS = 60,         -- a searched body's note is kept this many game days (no body lies that long)
    MAX_DONE = 4000,        -- and at most this many notes a map
    MAX_SLOT = 10000,       -- a slot's number counts when it is above 0 and below this
}

Bridge.G.fallen_gear = Bridge.G.fallen_gear or {}
local S = Bridge.G.fallen_gear
S.fresh = S.fresh or {}        -- fights that have ended and are being looked at: { day, names, i, bodies, mine, enemy, gone }
S.pathOf = S.pathOf or {}      -- "x:y" of a waiting body -> its object's path, for this sitting only
S.unknown = S.unknown or {}    -- "slot:number" -> how often a slot held a number that is no good of GOOD
S.calls = S.calls or { slots = 0, give = 0 }

local API = nil
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function ready() return PROVEN.slots == true and PROVEN.give == true and PROVEN.field == true end
local function note(text)
    S.last = tostring(text)
    if API then API.log(text) end
end
local function fail(what, e) S.error = what .. ": " .. tostring(e) end

-- ---------------------------------------------------------------- the rules (plain values in, plain values out)
-- The good a slot's number gives, or nil.
local function goodFor(slot, value)
    local t = GOOD[slot]
    return t and t[value] or nil
end
-- 0 to 1, the same for the same numbers (FNV-1a and a last stir, as the weather plugin's)
local function chance(x, y, role, slot, value)
    local s = x .. ":" .. y .. ":" .. role .. ":" .. slot .. ":" .. value
    local h = 2166136261
    for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
    h = h ~ (h >> 16); h = (h * 0x85EBCA6B) & 0xFFFFFFFF
    h = h ~ (h >> 13); h = (h * 0xC2B2AE35) & 0xFFFFFFFF
    h = h ~ (h >> 16)
    return h / 4294967296
end
local function shareNow()
    local v = tonumber(setting("SHARE", K.SHARE)) or K.SHARE
    return math.max(0, math.min(1, v))
end
-- What one body gives. slots = { body, weapon, shield, helmet } (numbers; 0 nothing), x, y, role: the body's own.
-- Returns pieces = { { slot, value, good, kept } } for the slots that hold a good, and the unknown numbers.
local function gearOf(slots, x, y, role, share)
    local pieces, unknown = {}, {}
    for slot = 0, 3 do
        local v = math.floor(num(slots[slot + 1]))
        if v > 0 and v < K.MAX_SLOT then
            local good = goodFor(slot, v)
            if good then
                local odds = share * (slot == SLOT_BODY and K.ARMOUR_FACTOR or 1)
                pieces[#pieces + 1] = { slot = slot, value = v, good = good, kept = chance(x, y, role, slot, v) < odds }
            else
                unknown[#unknown + 1] = slot .. ":" .. v
            end
        end
    end
    return pieces, unknown
end
local function distSq(ax, ay, bx, by) return (ax - bx) * (ax - bx) + (ay - by) * (ay - by) end
-- Who holds the field. bodies: the enemy's dead of this fight, mine and enemy: the living men of each side who
-- fought, each { x, y }. Returns held, why, cx, cy (the middle of the bodies).
local function holds(bodies, mine, enemy)
    if #bodies == 0 then return false, "none of the enemy's men lies dead" end
    local cx, cy = 0, 0
    for _, b in ipairs(bodies) do cx, cy = cx + b.x, cy + b.y end
    cx, cy = cx / #bodies, cy / #bodies
    local function nearest(list)
        local best = nil
        for _, m in ipairs(list) do local d = distSq(m.x, m.y, cx, cy); if not best or d < best then best = d end end
        return best and math.sqrt(best) / 100 or nil                 -- metres
    end
    local dm, de = nearest(mine), nearest(enemy)
    if not dm then return false, "none of your men who fought is alive", cx, cy end
    if de and de < dm then
        return false, string.format("a living enemy stands %d m from the dead, your nearest man %d m", math.floor(de), math.floor(dm)), cx, cy
    end
    return true, de and string.format("your nearest man stands %d m from the dead, the nearest living enemy %d m", math.floor(dm), math.floor(de))
        or string.format("your nearest man stands %d m from the dead and no enemy who fought is alive", math.floor(dm)), cx, cy
end
-- places sorted into a grid, to ask "is one of them within K.TOL of here"
local function cellOf(x, y) return math.floor(x / K.CELL) .. ":" .. math.floor(y / K.CELL) end
local function gridOf(list)
    local g = {}
    for i, p in ipairs(list) do
        local c = cellOf(p.x, p.y)
        g[c] = g[c] or {}
        g[c][#g[c] + 1] = i
    end
    return g
end
local function gridAdd(g, list, p)
    list[#list + 1] = p
    local c = cellOf(p.x, p.y)
    g[c] = g[c] or {}
    g[c][#g[c] + 1] = #list
end
-- the nearest entry of list within K.TOL of x, y that `fits` (optional), or nil: its index
local function nearIn(g, list, x, y, fits)
    local cx, cy = math.floor(x / K.CELL), math.floor(y / K.CELL)
    local best, bestD = nil, K.TOL * K.TOL
    for dx = -1, 1 do
        for dy = -1, 1 do
            for _, i in ipairs(g[(cx + dx) .. ":" .. (cy + dy)] or {}) do
                local p = list[i]
                local d = distSq(p.x, p.y, x, y)
                if d <= bestD and (not fits or fits(p)) then best, bestD = i, d end
            end
        end
    end
    return best
end
local function placeKey(x, y) return x .. ":" .. y end
local function sortedKeys(t)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    table.sort(ks)
    return ks
end
local function goodsWords(by)
    local parts = {}
    for _, good in ipairs(sortedKeys(by)) do
        if by[good] > 0 then parts[#parts + 1] = by[good] .. " " .. (GOOD_NAME[good] or ("item " .. good)) end
    end
    return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

-- ---------------------------------------------------------------- reading the game (plain reads; every object checked)
local function lookup(path)
    if type(path) ~= "string" or path == "" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local CLS = {}
local function isA(o, clsPath)
    if not valid(o) then return false end
    local c = CLS[clsPath]
    if not valid(c) then c = lookup(clsPath); CLS[clsPath] = c end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function pathOf(o)
    local ok, full = pcall(function() return o:GetFullName() end)
    if not ok or type(full) ~= "string" then return nil end
    return full:match("^%S+%s+(.+)$")
end
-- The game's lists this plugin asks for, each written out (the name check of tools\namecheck reads the names here).
-- A list is nil when the game has none of the kind.
local LIST = {
    SMUnit = function() return FindAllOf("SMUnit") end,
    VAMP_DefaultUnit_C = function() return FindAllOf("VAMP_DefaultUnit_C") end,
    SMBuildingMaster = function() return FindAllOf("SMBuildingMaster") end,
}
local function allOf(class)
    local ok, all = pcall(LIST[class])
    if not ok then return nil, false end
    return type(all) == "table" and all or {}, true
end
local function short(path) return tostring(path):match("[^.:]+$") or tostring(path) end
-- a unit by its path, checked to be a unit; nil when it is gone
local function unitAt(path)
    local u = lookup(path)
    if u and isA(u, UNIT) then return u end
    return nil
end
-- a unit's plain numbers: { dead, x, y, role } (whole centimetres), or nil when they cannot be read or it stands at 0, 0
local function unitFacts(u)
    local f = nil
    pcall(function()
        local dead = u.dead == true
        local p = u.realPos
        local x, y = tonumber(p.X), tonumber(p.Y)
        if not x or not y or (x == 0 and y == 0) then return end
        f = { dead = dead, x = math.floor(x + 0.5), y = math.floor(y + 0.5), role = math.floor(tonumber(u.currentUnitRole) or -1) }
    end)
    return f
end
-- THE NEW CALL: what a dead soldier wears in the four slots, as plain numbers (0: nothing, or no answer)
local function readSlots(u)
    local out = {}
    for slot = 0, 3 do
        local v = nil
        pcall(function() v = tonumber(u:GetEquippedID(slot)) end)
        S.calls.slots = S.calls.slots + 1
        out[slot + 1] = (v and v > 0 and v < K.MAX_SLOT) and math.floor(v) or 0
    end
    return out
end
local function today()
    local cal = nil
    pcall(function() cal = API and API.view.calendar() end)
    return type(cal) == "table" and tonumber(cal.daysTotal) or nil
end
local function mapName()
    local ok, name = pcall(function() return Bridge.levelName() end)
    return ok and type(name) == "string" and name or nil
end
-- how much more a storehouse takes, by its own two numbers; nil when they do not say (no limit read, or none above 0)
local function roomOf(b)
    local ok, lim, held = pcall(function() return tonumber(b.storageLimitGeneric), tonumber(b.numStoredGeneric) end)
    if not ok or not lim or not held or lim <= 0 or held < 0 then return nil end
    return math.max(0, math.floor(lim - held))
end
-- the player's finished storehouses: { { path, type, x, y, region, room } } (plain values; no object is kept)
local function storehouses()
    local out = {}
    local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(me) then return out, "the player's own lord was not found" end
    local okm, meName = pcall(function() return me:GetFullName() end)
    if not okm then return out, "the player's own lord could not be read" end
    local all, okA = allOf("SMBuildingMaster")
    if not okA then return out, "the buildings could not be listed" end
    for _, b in ipairs(all) do
        pcall(function()
            if not valid(b) then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local t = math.floor(num(b.Data.bType))
            if not STORES[t] or b.Data.constructed == false then return end
            local path = pathOf(b)
            if not path then return end
            local l = b:K2_GetActorLocation()
            local e = { path = path, type = t, x = num(l.X), y = num(l.Y), room = roomOf(b) }
            pcall(function() local r = b.Region; if valid(r) then e.region = pathOf(r) end end)
            out[#out + 1] = e
        end)
    end
    return out
end
-- The stores the goods of a field at cx, cy go to, in the order they are filled: the nearest storehouse, then the
-- others of its region, nearest first. Pure (list: what storehouses() gives).
local function storesFor(list, cx, cy)
    local sorted = {}
    for _, s in ipairs(list) do sorted[#sorted + 1] = s end
    table.sort(sorted, function(a, b)
        local da, db = distSq(a.x, a.y, cx, cy), distSq(b.x, b.y, cx, cy)
        if da ~= db then return da < db end
        return a.path < b.path
    end)
    local first = sorted[1]
    if not first then return {} end
    local out = {}
    for _, s in ipairs(sorted) do
        if s == first or (first.region ~= nil and s.region == first.region) then out[#out + 1] = s end
    end
    return out
end
-- The one write: goods into one storehouse. The building is found again by its path and its class is checked.
local function give(path, good, n)
    local b = lookup(path)
    if not (b and isA(b, BUILDING)) then return false, "the storehouse is gone" end
    S.calls.give = S.calls.give + 1
    local ok, e = pcall(function() b:addToInventory({ Type = good, amt = n }) end)
    if not ok then return false, tostring(e) end
    return true
end

-- ---------------------------------------------------------------- the records (they follow the save)
-- For this map: battle = the fights of one battle whose field waits to be searched
--   { first, last (game days), fights, mine, enemy (the fallen, as "battle.ended" told them), cx, cy,
--     spoilsAt (the day of the village events' last Spoils of war when it began to wait), bodies = { { x, y, r } } }, done = { { x, y, d } } (searched bodies: their place and the day),
--   last = what came of the last battle, total = sums since the plugin began.
-- peek = true: only what is there already (the status and the looks make no record)
local function records(peek)
    if not API then return nil end
    local name = mapName()
    if not name then return nil end
    local d = API.store.get()
    if peek then
        local P = type(d.levels) == "table" and d.levels[name] or nil
        if type(P) ~= "table" then return nil end
        return { battle = P.battle, done = type(P.done) == "table" and P.done or {}, total = P.total, last = P.last, lastFight = P.lastFight }
    end
    d.levels = type(d.levels) == "table" and d.levels or {}
    local L = d.levels[name]
    if type(L) ~= "table" then L = {}; d.levels[name] = L end
    L.done = type(L.done) == "table" and L.done or {}
    L.total = type(L.total) == "table" and L.total or { battles = 0, bodies = 0, kept = 0, stored = 0, lost = 0 }
    return L
end
local function markDone(L, x, y, day)
    L.done[#L.done + 1] = { x = x, y = y, d = day }
end
local function prune(L, day)
    local keep = {}
    for _, p in ipairs(L.done) do
        if type(p) == "table" and day - num(p.d) <= K.DONE_DAYS and day >= num(p.d) then keep[#keep + 1] = p end
    end
    while #keep > K.MAX_DONE do table.remove(keep, 1) end
    L.done = keep
end

-- ---------------------------------------------------------------- what the village events say of a battle
-- The village events' record of this map and their rules, or nil and why not (not running, set aside, no record).
local function eventsRecord()
    local HQ = Bridge.eventsHunger
    local running = type(Bridge.mods) == "table" and Bridge.mods.events ~= nil
    if running and Bridge.featureOn then
        local ok, on = pcall(Bridge.featureOn, "events")
        if ok and on == false then running = false end
    end
    if not running or type(HQ) ~= "table" or type(HQ.spoilsDue) ~= "function" then return nil, nil, "the village events are not running" end
    local E = Bridge.G and Bridge.G.events
    local levels = type(E) == "table" and type(E.data) == "table" and E.data.levels or nil
    local L = type(levels) == "table" and levels[mapName() or ""] or nil
    if type(L) ~= "table" then return nil, nil, "the village events keep no record of this map" end
    return L, HQ
end
-- the day their Spoils of war message last came (0: never, or they do not run). Noted when a battle begins to
-- wait, so that a message that came BEFORE the battle is never taken for the battle's own.
local function spoilsDay()
    local L = eventsRecord()
    return L and tonumber(type(L.last) == "table" and L.last.spoils or nil) or 0
end
-- "free" (search the field), "wait", or "theirs" (their Spoils of war message came for it), and why. Reads the
-- events' own rule and record (the top of this file); no game call. first: the battle's first day; seen: the day of
-- their last message as it was when the battle began to wait (spoilsDay).
local function spoilsSays(first, day, people, seen)
    local L, HQ, whyNot = eventsRecord()
    if not L then return "free", whyNot end
    if type(L.battle) == "table" then
        local fighting = type(Bridge.G.watch) == "table" and type(Bridge.G.watch.battle) == "table" and Bridge.G.watch.battle.on == true
        local ok, verdict, why = pcall(HQ.spoilsDue, L, day, people, fighting)
        if not ok then return "wait", "the village events' rule failed: " .. tostring(verdict) end
        if verdict == "drop" then return "free", "no Spoils of war for this battle: " .. tostring(why) end
        if verdict == "none" then return "free", "the village events remember no battle" end
        return "wait", "the village events have not judged the battle yet: " .. tostring(why)
    end
    local last = tonumber(type(L.last) == "table" and L.last.spoils or nil)
    if last and last >= first and last ~= (tonumber(seen) or 0) then return "theirs", "the Spoils of war message came on day " .. last end
    return "free", "the village events raised no Spoils of war for this battle"
end
local function peopleNow()
    local p = nil
    pcall(function() p = API and API.view.population() end)
    return type(p) == "table" and tonumber(p.total) or 0
end

-- ---------------------------------------------------------------- a fight has ended: who lies where
-- The names of both sides, as the watchers keep them until the next fight begins: { { p = path, mine = bool } }
local function namesFromWatch()
    local W = Bridge.G and Bridge.G.watch
    local units = type(W) == "table" and type(W.battle) == "table" and W.battle.units or nil
    if type(units) ~= "table" then return nil, "the watchers keep no fight (Bridge.G.watch.battle.units)" end
    local names = {}
    for full, rec in pairs(units) do
        if type(full) == "string" and type(rec) == "table" and (rec.side == "mine" or rec.side == "enemy") then
            local path = full:match("^%S+%s+(.+)$")
            if path then names[#names + 1] = { p = path, mine = rec.side == "mine" } end
        end
    end
    table.sort(names, function(a, b) return a.p < b.p end)
    while #names > K.MAX_MEN do names[#names] = nil end
    return names
end
local function newFight(names, day, e)
    return { day = day, names = names, i = 0, bodies = {}, mine = {}, enemy = {}, gone = 0,
        mineFell = math.max(0, int(e and e.mine)), enemyFell = math.max(0, int(e and e.enemy)) }
end
-- the next `count` men of a fight: alive or dead, and where
local function lookAtMen(f, count)
    for _ = 1, count do
        local e = f.names[f.i + 1]
        if not e then break end
        f.i = f.i + 1
        local u = unitAt(e.p)
        local t = u and unitFacts(u) or nil
        if not t then f.gone = f.gone + 1
        elseif e.mine then if not t.dead then f.mine[#f.mine + 1] = { x = t.x, y = t.y } end
        elseif t.dead then f.bodies[#f.bodies + 1] = { x = t.x, y = t.y, r = t.role, p = e.p }
        else f.enemy[#f.enemy + 1] = { x = t.x, y = t.y } end
    end
    return f.i >= #f.names
end
-- Every man of the fight has been looked at: is the field held, and which bodies are new. Held: they join the
-- battle that waits. Returns held, why, how many bodies joined.
local function settle(L, f)
    local held, why, cx, cy = holds(f.bodies, f.mine, f.enemy)
    L.lastFight = "day " .. tostring(f.day) .. ": " .. #f.bodies .. " of the enemy lie dead, " .. #f.enemy .. " of his men and " .. #f.mine ..
        " of yours who fought are alive; " .. (held and "you hold the field" or "you do not hold the field") .. " (" .. why .. ")"
    if not held then return false, why, 0 end
    local B = type(L.battle) == "table" and L.battle or { first = f.day, fights = 0, mine = 0, enemy = 0, bodies = {}, spoilsAt = spoilsDay() }
    B.bodies = type(B.bodies) == "table" and B.bodies or {}
    local doneGrid, bodyGrid = gridOf(L.done), gridOf(B.bodies)
    local joined = 0
    for _, b in ipairs(f.bodies) do
        if not nearIn(doneGrid, L.done, b.x, b.y) and not nearIn(bodyGrid, B.bodies, b.x, b.y) then
            gridAdd(bodyGrid, B.bodies, { x = b.x, y = b.y, r = b.r })
            S.pathOf[placeKey(b.x, b.y)] = b.p
            joined = joined + 1
        end
    end
    if #B.bodies == 0 then return true, why, 0 end
    B.first = math.min(num(B.first), f.day)
    B.last = math.max(num(B.last), f.day)
    B.fights, B.mine, B.enemy = num(B.fights) + 1, num(B.mine) + f.mineFell, num(B.enemy) + f.enemyFell
    B.cx, B.cy = math.floor(cx + 0.5), math.floor(cy + 0.5)
    L.battle = B
    return true, why, joined
end

-- ---------------------------------------------------------------- the search
-- After a load the bodies' objects have other names: every dead unit on the map is looked at once and matched to the
-- waiting bodies by its place and role. Both class names are asked, as the other mod does (either may leave out
-- units the other gives). Returns how many bodies were found again.
local function findAgain(bodies)
    local need, list = {}, {}
    for _, b in ipairs(bodies) do if not b.p then list[#list + 1] = b end end
    if #list == 0 then return 0 end
    need = gridOf(list)
    local seen, found = {}, 0
    for _, class in ipairs({ "SMUnit", "VAMP_DefaultUnit_C" }) do
        for _, u in ipairs(allOf(class) or {}) do
            pcall(function()
                if not u:IsValid() or u.dead ~= true then return end
                local path = pathOf(u)
                if not path or seen[path] then return end
                seen[path] = true
                if not isA(u, UNIT) then return end
                local t = unitFacts(u)
                if not t then return end
                local i = nearIn(need, list, t.x, t.y, function(b) return not b.p and b.r == t.role end)
                if i then list[i].p = path; found = found + 1 end
            end)
        end
    end
    return found
end
local function startSearch(L, day, why)
    local B = L.battle
    local doneGrid = gridOf(L.done)
    local bodies = {}
    for _, b in ipairs(B.bodies) do
        if type(b) == "table" and not nearIn(doneGrid, L.done, num(b.x), num(b.y)) then
            bodies[#bodies + 1] = { x = num(b.x), y = num(b.y), r = math.floor(num(b.r)), p = S.pathOf[placeKey(num(b.x), num(b.y))] }
        end
    end
    local again = findAgain(bodies)
    local all, err = storehouses()
    local stores = storesFor(all, num(B.cx), num(B.cy))
    for _, st in ipairs(stores) do st.room0, st.given = st.room, 0 end
    S.work = { bodies = bodies, i = 0, stores = stores, share = shareNow(), day = day, first = num(B.first), last = num(B.last),
        searched = 0, gone = 0, found = 0, kept = 0, lost = 0, stored = {}, why = why, foundAgain = again, noStore = (#stores == 0) and (err or "you have no finished storehouse") or nil }
    Bridge.log(NAME .. ": searching the field of the battle of day " .. tostring(B.last) .. ": " .. #bodies .. " of the enemy's dead" ..
        (again > 0 and (" (" .. again .. " found again by their place)") or "") .. "; the goods go to " ..
        (stores[1] and (short(stores[1].path) .. (#stores > 1 and (" and " .. (#stores - 1) .. " more of its region") or "")) or "no store: they are lost") ..
        " (" .. tostring(why) .. ")")
end
-- what a store takes now: its own numbers read afresh, and never more than it had at the start less what was put in
local function roomNow(st)
    local b = lookup(st.path)
    if not (b and isA(b, BUILDING)) then return 0 end
    local now = roomOf(b)
    if now == nil or st.room0 == nil then return 0 end
    return math.max(0, math.min(now, st.room0 - st.given))
end
-- sums: good -> pieces. Into the stores as far as there is room; the rest is lost.
local function deposit(w, sums)
    for _, good in ipairs(sortedKeys(sums)) do
        local left = sums[good]
        for _, st in ipairs(w.stores) do
            if left <= 0 then break end
            local n = math.min(left, roomNow(st))
            if n > 0 then
                local ok, e = give(st.path, good, n)
                if ok then
                    st.given, left = st.given + n, left - n
                    w.stored[good] = (w.stored[good] or 0) + n
                else fail("addToInventory", e) end
            end
        end
        if left > 0 then w.lost = w.lost + left end
    end
end
local function searchPortion(L, w)
    local sums = {}
    for _ = 1, K.PORTION do
        local b = w.bodies[w.i + 1]
        if not b then break end
        w.i = w.i + 1
        local u = b.p and unitAt(b.p) or nil
        local t = u and unitFacts(u) or nil
        -- only a dead man who still lies where he was noted: anything else is not the body any more
        if t and t.dead and math.abs(t.x - b.x) <= K.TOL and math.abs(t.y - b.y) <= K.TOL then
            w.searched = w.searched + 1
            local pieces, unknown = gearOf(readSlots(u), b.x, b.y, b.r, w.share)
            for _, key in ipairs(unknown) do S.unknown[key] = (S.unknown[key] or 0) + 1 end
            for _, p in ipairs(pieces) do
                w.found = w.found + 1
                if p.kept then w.kept = w.kept + 1; sums[p.good] = (sums[p.good] or 0) + 1 end
            end
        else
            w.gone = w.gone + 1
        end
        markDone(L, b.x, b.y, w.day)
        S.pathOf[placeKey(b.x, b.y)] = nil
    end
    deposit(w, sums)
    return w.i >= #w.bodies
end
local function finish(L, w)
    local stored, goods = 0, {}
    for _, good in ipairs(sortedKeys(w.stored)) do
        stored = stored + w.stored[good]
        goods[#goods + 1] = { item = good, n = w.stored[good] }
    end
    L.battle = nil
    L.last = { day = w.day, battleDay = w.last, bodies = w.searched, gone = w.gone, found = w.found, kept = w.kept, stored = stored, lost = w.lost,
        goods = goods, store = w.stores[1] and short(w.stores[1].path) or nil,
        words = "day " .. tostring(w.day) .. ": the field of the battle of day " .. tostring(w.last) .. " was searched: " .. w.searched .. " bodies (" .. w.gone ..
            " were gone), " .. w.found .. " pieces on them, " .. w.kept .. " fit to use; into the store: " .. goodsWords(w.stored) ..
            (w.lost > 0 and ("; " .. w.lost .. " lost (" .. (w.noStore or "no room") .. ")") or "") }
    local T = L.total
    T.battles, T.bodies, T.kept, T.stored, T.lost = num(T.battles) + 1, num(T.bodies) + w.searched, num(T.kept) + w.kept, num(T.stored) + stored, num(T.lost) + w.lost
    prune(L, w.day)
    S.work = nil
    note(L.last.words)
    pcall(function()
        API.emit("fallen_gear.gathered", { day = w.day, battleDay = w.last, bodies = w.searched, gone = w.gone, found = w.found, kept = w.kept,
            stored = stored, lost = w.lost, goods = goods })
    end)
    pcall(API.store.save)
end
-- the battle is the Spoils of war's, or was given up: its bodies are noted as done and nothing is gathered
local function letGo(L, day, words)
    local B = L.battle
    for _, b in ipairs(type(B.bodies) == "table" and B.bodies or {}) do
        if type(b) == "table" then markDone(L, num(b.x), num(b.y), day); S.pathOf[placeKey(num(b.x), num(b.y))] = nil end
    end
    L.last = { day = day, battleDay = num(B.last), bodies = 0, stored = 0, words = "day " .. tostring(day) .. ": the field of the battle of day " .. tostring(B.last) .. " was not searched: " .. words }
    L.battle = nil
    prune(L, day)
    note(L.last.words)
    pcall(API.store.save)
end
-- Is the battle that waits to be searched now? "none", "wait", "search", "theirs" or "drop", and why.
local function due(L, day)
    local B = L.battle
    if type(B) ~= "table" then return "none", "no battle waits" end
    if day < num(B.last) then return "drop", "its last fight was on day " .. tostring(B.last) .. ", which is later than today (the calendar went back)" end
    if #S.fresh > 0 then return "wait", "a fight that has just ended is still being looked at" end
    local W = Bridge.G and Bridge.G.watch
    if type(W) == "table" and type(W.battle) == "table" and W.battle.on == true then return "wait", "a fight is going on now" end
    if S.lastFightAt and os.clock() - S.lastFightAt < K.SEARCH_AFTER_S then
        return "wait", "the field is searched " .. K.SEARCH_AFTER_S .. " seconds after the last fight"
    end
    local says, why = spoilsSays(num(B.first), day, peopleNow(), B.spoilsAt)
    if says == "theirs" then return "theirs", why end
    if says == "wait" then
        if day - num(B.last) > K.GIVE_UP_DAYS then return "drop", "it waited more than " .. K.GIVE_UP_DAYS .. " days for the village events" end
        return "wait", why
    end
    return "search", why
end

-- ---------------------------------------------------------------- the two things that run by themselves
-- The bus event "battle.ended": plain Lua only. The men's names are taken now, because the watchers forget them
-- when the next fight begins.
local function battleEnded(e)
    if not (ready() and setting("ENABLED", true) ~= false) then return end
    local names, err = namesFromWatch()
    S.lastFightAt = os.clock()
    if not names then fail("battle.ended", err); return end
    if #names == 0 then return end
    local day = tonumber(type(e) == "table" and e.day or nil) or today()
    if not day then fail("battle.ended", "the day is not known"); return end
    S.fresh[#S.fresh + 1] = newFight(names, math.floor(day), e)
end
local function tick()
    if not ready() then return end
    if setting("ENABLED", true) == false then S.fresh, S.work = {}, nil; return end     -- switched off: nothing is kept for later
    local day = today()
    if not day then return end                                -- the menu, a loading screen
    day = math.floor(day)
    local L = records()
    if not L then return end
    local f = S.fresh[1]
    if f then
        if lookAtMen(f, K.LOOK_PORTION) then
            table.remove(S.fresh, 1)
            local held, _, joined = settle(L, f)           -- (what came of it is in the status: lastFight. No line in the log)
            if held and joined > 0 then pcall(API.store.save) end
        end
        return
    end
    local w = S.work
    if w then
        if searchPortion(L, w) then finish(L, w) end
        return
    end
    local verdict, why = due(L, day)
    S.dueWhy = verdict .. ": " .. tostring(why)
    if verdict == "search" then startSearch(L, day, why)
    elseif verdict == "theirs" then letGo(L, day, "left to the Spoils of war (" .. tostring(why) .. ")")
    elseif verdict == "drop" then letGo(L, day, tostring(why)) end
end
-- a save was loaded: what is only for this sitting is forgotten (object names, the fights being looked at, a search
-- under way). The battle that waits and the bodies already searched come from the save's own records.
local function newSitting()
    S.fresh, S.pathOf, S.work, S.lastFightAt, S.look, S.dueWhy = {}, {}, nil, nil, nil, nil
end

-- ---------------------------------------------------------------- the manual steps (fallen_gear_step { step = "...", go = true })
local STEPS = {
    { "look_bodies", "READS ONLY, and THE NEW CALL. Counts the units and the dead on the map (FindAllOf \"SMUnit\" and \"VAMP_DefaultUnit_C\", and the length of every region's corpses), then, for the first few dead (n = 5, at most 12; soldiers first), after checking the class: role, squad number, place, and GetEquippedID(0), (1), (2), (3), with the good each number would give and whether it would survive. fields = true also reads Equipment's four numbers for comparison. Proves: slots." },
    { "gear_once", "THE WRITE. Puts every piece of ONE body (index = its number in the last look_bodies, 1 if left out) into your storehouse nearest to it, as far as it has room: one addToInventory({ Type, amt }) a good, a line in the log before each. Says what was added, the store's numStoredGeneric and the region's stock before and after, and notes the body as searched. Nothing to undo: take the goods out by hand if you mind. Proves: give." },
    { "look_field", "READS ONLY. Right after a fight: what the plugin makes of the fight the watchers remember. How many men of each side are alive, dead or gone, whether you hold the field and why, which storehouses would be filled and their room, and what the village events say. slots = true also reads the slots of the enemy's dead (at most 40) and sums what would be gathered. Proves: field." },
}
local function stepNote(step, text)
    S.lastStep = step .. ": " .. text
    Bridge.log(NAME .. ": " .. step .. ": " .. text)             -- the mod's own log file; nothing the player sees
end
local function countDead(class)
    local units, dead, list = 0, 0, {}
    for _, u in ipairs(allOf(class) or {}) do
        pcall(function()
            if not u:IsValid() then return end
            units = units + 1
            if u.dead == true then dead = dead + 1; list[#list + 1] = u end
        end)
    end
    return units, dead, list
end
local function stepLookBodies(args)
    local n = math.max(1, math.min(12, math.floor(tonumber(args.n) or 5)))
    if args.go ~= true then
        return { ok = true, would = "count the units and the dead (FindAllOf \"SMUnit\" and \"VAMP_DefaultUnit_C\", the length of each region's corpses), and for the first " .. n ..
            " dead whose class is SMUnit read dead, realPos, currentUnitRole, assignedSquadID.Value and call GetEquippedID(0), (1), (2), (3)" ..
            (args.fields == true and ", and read Equipment.bodyType, wpnType, shieldType, helmetType" or "") .. ". Reads only.",
            newCall = "unit:GetEquippedID(slot) on a dead unit", note = "add go = true to read" }
    end
    local units, dead, list = countDead("SMUnit")
    local units2, dead2, list2 = countDead("VAMP_DefaultUnit_C")
    local corpses, regions = 0, 0
    pcall(function()
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function() if r:IsValid() then corpses = corpses + #r.corpses; regions = regions + 1 end end)
        end
    end)
    -- the dead of both lists, each once; soldiers first, then by path (so that the same look gives the same order)
    local seen, bodies = {}, {}
    for _, l in ipairs({ list, list2 }) do
        for _, u in ipairs(l) do
            local path = pathOf(u)
            if path and not seen[path] then
                seen[path] = true
                local okA = isA(u, UNIT)
                local t = okA and unitFacts(u) or nil
                bodies[#bodies + 1] = { path = path, classOk = okA, t = t, fighter = t ~= nil and FIGHTERS[t.role] == true }
            end
        end
    end
    table.sort(bodies, function(a, b)
        if a.fighter ~= b.fighter then return a.fighter end
        return a.path < b.path
    end)
    local share = shareNow()
    local L = records(true)
    local doneGrid = L and gridOf(L.done) or {}
    local out, paths = {}, {}
    local show = math.min(n, #bodies)
    stepNote("look_bodies", "about to call GetEquippedID(0..3) on " .. show .. " dead unit(s) of " .. #bodies)
    for i = 1, show do
        local b = bodies[i]
        paths[i] = b.path
        local row = { index = i, unit = short(b.path), classOk = b.classOk }
        if b.classOk and b.t then
            local u = unitAt(b.path)
            row.role, row.x, row.y = b.t.role, b.t.x, b.t.y
            row.alreadySearched = L ~= nil and nearIn(doneGrid, L.done, b.t.x, b.t.y) ~= nil
            if u then
                pcall(function() row.squad = tonumber(u.assignedSquadID.Value) end)
                row.slots = readSlots(u)
                local pieces, unknown = gearOf(row.slots, b.t.x, b.t.y, b.t.role, share)
                row.goods, row.wouldSurvive, row.noGoodFor = {}, {}, unknown
                for _, p in ipairs(pieces) do
                    row.goods[#row.goods + 1] = p.good
                    if p.kept then row.wouldSurvive[#row.wouldSurvive + 1] = p.good end
                end
                if args.fields == true then
                    pcall(function()
                        local e = u.Equipment
                        row.equipment = { tonumber(e.bodyType) or -1, tonumber(e.wpnType) or -1, tonumber(e.shieldType) or -1, tonumber(e.helmetType) or -1 }
                    end)
                end
            end
        else
            row.note = b.classOk and "its place could not be read" or "not an SMUnit: nothing was asked of it"
        end
        out[#out + 1] = row
    end
    S.look = { paths = paths, at = os.time() }
    stepNote("look_bodies", show .. " read")
    return { ok = true, units = units, dead = dead, unitsByBlueprintName = units2, deadByBlueprintName = dead2, deadOfBothOnce = #bodies,
        regions = regions, corpsesInRegions = corpses, sharePct = math.floor(share * 100 + 0.5), bodies = out,
        slotsMean = "body, weapon, shield, helmet (0: nothing)", rolesMean = "4 retainer, 5 soldier, 17 bandit; 0 husband, 2 son",
        note = "Watch: are the slot numbers item numbers (133 spears, 177 sidearms, 270 and 271 shields, 273 helmets, 163, 164, 293 armour)? A number under noGoodFor is one this plugin gives nothing for. gear_once takes a body by its index here." }
end
local function stepGearOnce(args)
    local index = math.max(1, math.floor(tonumber(args.index) or 1))
    local path = S.look and S.look.paths and S.look.paths[index] or nil
    if args.go ~= true then
        return { ok = true, would = path and ("read the four slots of " .. short(path) .. " and put every piece that is a good into your nearest storehouse with room: one addToInventory({ Type, amt = 1 }) a good, a line in the log before each; the body is then noted as searched")
            or "nothing yet: run look_bodies with go = true first (it lists the bodies; index picks one)", index = index, note = "add go = true to do it" }
    end
    if not path then return { ok = false, error = "run look_bodies with go = true first: it lists the bodies, and index picks one of them" } end
    local u = unitAt(path)
    local t = u and unitFacts(u) or nil
    if not (t and t.dead) then return { ok = false, error = "body " .. index .. " of the last look is gone, or is no dead unit any more: look again" } end
    if not mapName() then return { ok = false, error = "no game is running (the map's name could not be read)" } end
    local P = records(true)                                         -- (a record is made only when something is written)
    if P and nearIn(gridOf(P.done), P.done, t.x, t.y) then return { ok = false, error = "this body was searched already (its place is in the records)" } end
    -- the body is noted as searched from the first piece that went in, whatever happens after it
    local function noteBody()
        local L = records()
        if not L then return end
        markDone(L, t.x, t.y, math.floor(today() or 0))
        pcall(API.store.save)
    end
    local slots = readSlots(u)
    local pieces, unknown = gearOf(slots, t.x, t.y, t.role, shareNow())
    local all, err = storehouses()
    local stores = storesFor(all, t.x, t.y)
    local st = stores[1]
    if not st then return { ok = false, error = err or "you have no finished storehouse", slots = slots } end
    if #pieces == 0 then
        return { ok = true, added = {}, slots = slots, noGoodFor = unknown, note = "this body wears nothing this plugin gives a good for: nothing was written. Try another index." }
    end
    local b = lookup(st.path)
    if not (b and isA(b, BUILDING)) then return { ok = false, error = "the storehouse is gone" } end
    local room = roomOf(b)
    if room == nil then return { ok = false, error = "the storehouse's room could not be read (storageLimitGeneric, numStoredGeneric): nothing was written", store = short(st.path) } end
    local region = nil
    pcall(function() local r = b.Region; if valid(r) then region = r end end)
    local function stock(good)
        local v = nil
        if region then pcall(function() v = tonumber(region:getStockOfGood(good, false, false)) end) end
        return v
    end
    local storedBefore = tonumber(b.numStoredGeneric)
    local added, lost, left = {}, 0, room
    for _, p in ipairs(pieces) do
        if left <= 0 then lost = lost + 1
        else
            local before = stock(p.good)
            stepNote("gear_once", "about to call addToInventory({ Type = " .. p.good .. ", amt = 1 }) on " .. short(st.path) .. " (room " .. left .. ")")
            local ok, e = give(st.path, p.good, 1)
            if ok then
                left = left - 1
                added[#added + 1] = { item = p.good, name = GOOD_NAME[p.good], n = 1, fromSlot = p.slot, wouldHaveSurvived = p.kept, stockBefore = before, stockAfter = stock(p.good) }
            else
                fail("gear_once", e)
                if #added > 0 then noteBody() end
                return { ok = false, error = "addToInventory failed: " .. tostring(e), added = added }
            end
        end
    end
    noteBody()
    local storedAfter = nil
    pcall(function() storedAfter = tonumber(b.numStoredGeneric) end)
    stepNote("gear_once", #added .. " piece(s) of " .. short(path) .. " put into " .. short(st.path))
    return { ok = true, body = short(path), slots = slots, noGoodFor = unknown, added = added, lostForNoRoom = lost, store = short(st.path),
        storeKind = st.type == STORE_LARGE and "large storehouse" or "storehouse", roomBefore = room, numStoredBefore = storedBefore, numStoredAfter = storedAfter,
        bodyNotedAsSearched = true,
        note = "Watch: the goods in the storehouse's list, and whether numStoredGeneric and the region's stock rose by what was added. Nothing is undone: take them out by hand (trade or the editor) if you mind." }
end
local function stepLookField(args)
    if args.go ~= true then
        return { ok = true, would = "take the names of the fight the watchers remember (plain Lua), find each man by his path, check his class, read dead, realPos and currentUnitRole, read your storehouses (ownerPawn, Data.bType, Data.constructed, Region, K2_GetActorLocation, storageLimitGeneric, numStoredGeneric) and ask the village events' own rule" ..
            (args.slots == true and "; and call GetEquippedID(0..3) on at most 40 of the enemy's dead" or "") .. ". Reads only; nothing is queued.", note = "add go = true to read" }
    end
    local names, err = namesFromWatch()
    if not names then return { ok = false, error = err } end
    if #names == 0 then return { ok = false, error = "the watchers remember no man of a fight: fight first (their record is emptied when the next fight begins and at a load)" } end
    local day = math.floor(today() or 0)
    local f = newFight(names, day, nil)
    lookAtMen(f, #names)
    local held, why, cx, cy = holds(f.bodies, f.mine, f.enemy)
    local L = records(true)
    local doneGrid = L and gridOf(L.done) or {}
    local fresh = 0
    for _, b in ipairs(f.bodies) do if not (L and nearIn(doneGrid, L.done, b.x, b.y)) then fresh = fresh + 1 end end
    local out = { ok = true, men = #names, enemyDead = #f.bodies, enemyDeadNotYetSearched = fresh, enemyAlive = #f.enemy, yoursAlive = #f.mine, notFound = f.gone,
        youHoldTheField = held, why = why, fieldX = cx and math.floor(cx) or nil, fieldY = cy and math.floor(cy) or nil }
    if cx then
        local all, serr = storehouses()
        local stores = storesFor(all, cx, cy)
        out.storehouses = {}
        for _, st in ipairs(stores) do
            out.storehouses[#out.storehouses + 1] = { store = short(st.path), large = st.type == STORE_LARGE, room = st.room or "not readable",
                metres = math.floor(math.sqrt(distSq(st.x, st.y, cx, cy)) / 100) }
        end
        if #stores == 0 then out.storeNote = serr or "you have no finished storehouse: everything would be lost" end
    end
    local waits = L and type(L.battle) == "table" and L.battle or nil
    local says, swhy = spoilsSays(waits and num(waits.first) or day, day, peopleNow(), waits and waits.spoilsAt or spoilsDay())
    out.villageEvents = says .. ": " .. tostring(swhy)
    if args.slots == true then
        local share, found, kept, by = shareNow(), 0, 0, {}
        local m = math.min(40, #f.bodies)
        stepNote("look_field", "about to call GetEquippedID(0..3) on " .. m .. " of the enemy's dead")
        for i = 1, m do
            local b = f.bodies[i]
            local u = unitAt(b.p)
            if u then
                local pieces, unknown = gearOf(readSlots(u), b.x, b.y, b.r, share)
                for _, key in ipairs(unknown) do S.unknown[key] = (S.unknown[key] or 0) + 1 end
                for _, p in ipairs(pieces) do
                    found = found + 1
                    if p.kept then kept = kept + 1; by[p.good] = (by[p.good] or 0) + 1 end
                end
            end
        end
        out.bodiesRead, out.piecesFound, out.piecesFitToUse, out.wouldGather = m, found, kept, goodsWords(by)
    end
    stepNote("look_field", #names .. " men looked at; " .. (held and "the field is held" or "the field is not held"))
    return out
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = { slots = PROVEN.slots, give = PROVEN.give, field = PROVEN.field },
            note = "one step a request, in this order; without go = true a step only says what it would do" }
    end
    local fn = (step == "look_bodies" and stepLookBodies) or (step == "gear_once" and stepGearOnce) or (step == "look_field" and stepLookField) or nil
    if not fn then return { ok = false, error = "no step " .. tostring(step) } end
    local ok, r = pcall(fn, args)
    if ok then return r end
    fail(tostring(step), r)
    return { ok = false, error = tostring(r) }
end
local function cmdStatus()
    local notProven = {}
    for _, k in ipairs({ "slots", "give", "field" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local on = setting("ENABLED", true) ~= false
    local out = { plugin = NAME, proven = { slots = PROVEN.slots, give = PROVEN.give, field = PROVEN.field }, ready = ready(), enabled = on,
        actsByItself = ready() and on,
        why = (not ready() and ("not proven in play yet: " .. table.concat(notProven, ", ") .. " (fallen_gear_step lists the steps)")) or (not on and "switched off (ENABLED)") or "it runs",
        whatItDoes = "after a fight in which you hold the field, " .. math.floor(shareNow() * 100 + 0.5) .. "% of the arms on the enemy's dead (body armour half as often) go into your storehouse nearest the field, as far as it has room; a battle the village events raise their Spoils of war for is left to them; your own dead are never searched",
        sharePct = math.floor(shareNow() * 100 + 0.5), fightsBeingLookedAt = #S.fresh, searching = S.work and (S.work.i .. " of " .. #S.work.bodies .. " bodies") or "no",
        calls = { GetEquippedID = S.calls.slots, addToInventory = S.calls.give },
        lastLine = S.last or "none", lastStep = S.lastStep or "none", lastError = S.error or "none" }
    local unknown = {}
    for key, n in pairs(S.unknown) do unknown[#unknown + 1] = key .. " x" .. n end
    table.sort(unknown)
    out.slotNumbersWithNoGood = unknown
    local L, inGame = nil, false
    pcall(function() inGame = mapName() ~= nil and today() ~= nil; L = records(true) end)
    if not inGame then
        out.battleWaiting = "no game is running"
    elseif not L then
        out.battleWaiting, out.lastFight, out.lastBattle, out.bodiesNoted = "none", "none", "none", 0
    else
        local B, day = L.battle, math.floor(today() or 0)
        if type(B) == "table" then
            local verdict, why = due(L, day)
            out.battleWaiting = #(B.bodies or {}) .. " of the enemy's dead of " .. num(B.fights) .. " fight(s), the last on day " .. tostring(B.last) .. "; " .. verdict .. " (" .. tostring(why) .. ")"
        else out.battleWaiting = "none" end
        out.lastFight = L.lastFight or "none"
        out.lastBattle = type(L.last) == "table" and L.last.words or "none"
        out.total = L.total
        out.bodiesNoted = #L.done
    end
    return out
end

-- (for the desk tests of tools\testkit: seen only there)
if Bridge.TESTKIT then
    S.test = { PROVEN = PROVEN, K = K, GOOD = GOOD, goodFor = goodFor, chance = chance, gearOf = gearOf, holds = holds, storesFor = storesFor,
        spoilsSays = spoilsSays, due = due, records = records, nearIn = nearIn, gridOf = gridOf }
end

return {
    name = NAME,
    title = "Arms of the fallen",
    version = "0.1.0",
    api = "1",
    about = "After a fight in which you hold the field, part of the arms and armour on the enemy's dead comes into your nearest storehouse. Not proven in play yet: until then it does nothing by itself.",
    author = "Domesday",

    -- Both rows stay out of the game until the plugin is proven in play (hide: the editor still shows them): a switch
    -- that does nothing is not shown to the player.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not ready(),
            text = "After a fight in which you hold the field, arms and armour of the enemy's dead come into your nearest storehouse. Off: nothing is gathered." },
        SHARE = { type = "number", default = K.SHARE, min = 0.05, max = 1, scale = 100, unit = "%", step = 5, order = 1, hide = not ready(),
            label = "Arms fit to use again",
            text = "Of the spears, shields, helmets and other arms on the enemy's dead, about this share can be used again. Body armour half as often." },
    },

    enums = ENUMS,                 -- the game's numbers this plugin holds (above): checked before it starts

    start = function(api)
        API = api
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        -- Nothing runs by itself until every part is proven in play: no listener, no timer.
        if ready() then
            api.on("battle.ended", function(e)
                local ok, err = pcall(battleEnded, e)
                if not ok then fail("battle.ended", err) end
            end)
            api.on("game.loaded", newSitting)
            api.every(3, function()
                local ok, err = pcall(tick)
                if not ok then fail("tick", err) end
            end, "tick")
        end
    end,

    stop = function(api)
        S.work = nil                -- a search under way starts again from the records (searched bodies are noted)
        API = nil
    end,

    reloaded = function(api) newSitting() end,
}
