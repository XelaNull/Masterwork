-- Keyboard: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_keys.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Keys: a stand-in for the ALT key.
--
-- What the game has (checked live): ALT is not read from the keyboard directly. The game has an input
-- action named "Alt" and an axis named "AltAxis", both bound to Left Alt and Right Alt, and the player
-- pawn keeps "alt_pressed_b" from them; the road tool's remove mode ("roadRemoveMode") follows that.
-- Neither is listed on the game's Controls page, so a keyboard without ALT cannot remove a road.
--
-- What this does: binds one more key to that same action and axis, so holding it IS holding ALT, for
-- road removal and for everything else the game asks ALT for. Nothing is written to the game's settings
-- files: the extra binding lives in the running game only and is put back every time the game starts.
-- A key the game already uses for something else is refused.

local CONFIG = {
    ENABLED = true,   -- false: take the extra key away again
    ALT_KEY = "B",    -- hold this key and the game counts it as ALT. A letter, or a name such as CapsLock, BackSlash, Semicolon
}
if Bridge.applySettings then Bridge.applySettings("keys", CONFIG) end   -- the player's own values from data/settings.lua

local DEFAULT_KEY = "B"
local ACTION, AXIS = "Alt", "AltAxis"
local SETTINGS = "/Script/Engine.Default__InputSettings"
local KEYLIB = "/Script/Engine.Default__KismetInputLibrary"
local MAX_REPAIRS = 5          -- per run of the game
local FULL_CHECK_EVERY = 20    -- ticks (about a minute); in between only the list lengths are compared

Bridge.G.keys = Bridge.G.keys or {}
local S = Bridge.G.keys
if S.version ~= 1 then S.version = 1; S.decidedFor = nil end   -- a newer copy of this file decides afresh

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

local DIGITS = { ["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine" }
local ALIASES = {
    ["\\"] = "BackSlash", ["/"] = "Slash", [";"] = "Semicolon", ["'"] = "Apostrophe", [","] = "Comma", ["."] = "Period",
    ["["] = "LeftBracket", ["]"] = "RightBracket", ["-"] = "Hyphen", ["="] = "Equals", ["`"] = "Tilde",
    caps = "CapsLock", capslock = "CapsLock", ["caps lock"] = "CapsLock", space = "SpaceBar", spacebar = "SpaceBar",
    backslash = "BackSlash", semicolon = "Semicolon", apostrophe = "Apostrophe", rightcontrol = "RightControl",
    ["right ctrl"] = "RightControl", ["right control"] = "RightControl", rightshift = "RightShift", ["right shift"] = "RightShift",
}
-- what the player typed -> the game's name for that key
local function clean(text)
    local k = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #k == 1 then
        if DIGITS[k] then return DIGITS[k] end
        if k:match("%a") then return k:upper() end
    end
    return ALIASES[k:lower()] or k
end

local function fkey(name) return { KeyName = FName(name) } end
local function same(a, b) return string.lower(a) == string.lower(b) end

-- every other thing the game binds to this key, by name
local function usedBy(s, key)
    local names, seen = {}, {}
    local function note(n) if not seen[n] then seen[n] = true; names[#names + 1] = n end end
    local am = s.ActionMappings
    for i = 1, #am do
        local m = am[i]
        if same(m.Key.KeyName:ToString(), key) then
            local n = m.ActionName:ToString()
            if n ~= ACTION then note(n) end
        end
    end
    local ax = s.AxisMappings
    for i = 1, #ax do
        local m = ax[i]
        if same(m.Key.KeyName:ToString(), key) then
            local n = m.AxisName:ToString()
            if n ~= AXIS then note(n) end
        end
    end
    return names
end

-- nil when the key can stand in for ALT, otherwise the reason it cannot
local function unusable(s, key)
    if key == "" then return "No key is set." end
    if same(key, "LeftAlt") or same(key, "RightAlt") then return "That is the ALT key itself." end
    local lib = StaticFindObject(KEYLIB)
    if not valid(lib) then return "The game's key list could not be read." end
    local okv, isKey = pcall(function() return lib:Key_IsValid(fkey(key)) end)
    if not okv or isKey ~= true then return "\"" .. key .. "\" is not a key name the game knows." end
    local okk, isKeyboard = pcall(function() return lib:Key_IsKeyboardKey(fkey(key)) end)
    if not okk or isKeyboard ~= true then return "Only a keyboard key can stand in for ALT." end
    local okm, isModifier = pcall(function() return lib:Key_IsModifierKey(fkey(key)) end)
    if okm and isModifier == true then return "Ctrl, Shift and the like already mean something else to the game." end
    local oku, others = pcall(usedBy, s, key)
    if not oku then return "The game's key bindings could not be read." end
    if #others > 0 then return "The game already uses " .. key .. " for: " .. table.concat(others, ", ") .. "." end
    return nil
end

-- which key to use, worked out once for each value the player sets
local function decide(s)
    S.problem = nil
    local key = nil
    if CONFIG.ENABLED then
        local asked = clean(CONFIG.ALT_KEY)
        local why = unusable(s, asked)
        if not why then
            key = asked
        else
            S.problem = why
            if not same(asked, DEFAULT_KEY) and not unusable(s, DEFAULT_KEY) then
                key = DEFAULT_KEY
                S.problem = why .. " Using " .. DEFAULT_KEY .. " instead."
            end
        end
    end
    S.key = key
end

-- is the key on the game's ALT action and axis; puts it there when asked to. Returns present, changed.
local function ensure(s, key, add)
    local hasAction, hasAxis, changed = false, false, false
    local am = s.ActionMappings
    for i = 1, #am do
        local m = am[i]
        if m.ActionName:ToString() == ACTION and same(m.Key.KeyName:ToString(), key) then hasAction = true; break end
    end
    local ax = s.AxisMappings
    for i = 1, #ax do
        local m = ax[i]
        if m.AxisName:ToString() == AXIS and same(m.Key.KeyName:ToString(), key) then
            hasAxis = true
            if add and tonumber(m.scale) ~= 1 then m.scale = 1.0; changed = true end   -- (never from keys_status: a report changes nothing)
            break
        end
    end
    if add then
        if not hasAction then
            s:AddActionMapping({ ActionName = FName(ACTION), bShift = false, bCtrl = false, bAlt = false, bCmd = false, Key = fkey(key) }, false)
            hasAction, changed = true, true
        end
        if not hasAxis then
            -- the struct's own field is spelled "scale"; both spellings are given so neither is left at 0
            s:AddAxisMapping({ AxisName = FName(AXIS), scale = 1.0, Scale = 1.0, Key = fkey(key) }, false)
            hasAxis, changed = true, true
        end
    end
    return hasAction and hasAxis, changed
end

local function remove(s, key)
    pcall(function() s:RemoveActionMapping({ ActionName = FName(ACTION), bShift = false, bCtrl = false, bAlt = false, bCmd = false, Key = fkey(key) }, false) end)
    pcall(function() s:RemoveAxisMapping({ AxisName = FName(AXIS), scale = 1.0, Scale = 1.0, Key = fkey(key) }, false) end)
end

-- hand the changed bindings to the player in the game: the engine's own rebuild, then the game's
-- rebinding manager, so that keys changed on the Controls page stay as the player set them
local function rebuild(s, pc)
    pcall(function() s:ForceRebuildKeymaps() end)
    if valid(pc) then
        local mgr = FindFirstOf("InputMappingManager")
        if valid(mgr) then pcall(function() mgr:InitializePlayerInputOverridesStatic(pc) end) end
    end
    S.rebuilds = (S.rebuilds or 0) + 1
end

local function tick()
    local s = StaticFindObject(SETTINGS)
    if not valid(s) then return end
    S.ticks = (S.ticks or 0) + 1
    local pc = FindFirstOf("PlayerController")

    local raw = (CONFIG.ENABLED and "on:" or "off:") .. tostring(CONFIG.ALT_KEY)
    local full = false
    if S.decidedFor ~= raw then decide(s); S.decidedFor = raw; full = true end

    local changed = false
    if S.added and (not S.key or not same(S.added, S.key)) then   -- a key from before that is no longer wanted
        remove(s, S.added); S.added = nil; changed = true; full = true
    end
    if S.key then
        local na, nx = #s.ActionMappings, #s.AxisMappings
        if full or na ~= S.na or nx ~= S.nx or S.ticks % FULL_CHECK_EVERY == 0 then
            local present, did = ensure(s, S.key, true)
            if present then S.added = S.key end
            if did then changed = true end
            S.na, S.nx = #s.ActionMappings, #s.AxisMappings
        end
    end
    -- A loaded game gets a new player controller, and its key bindings are made without our key even though
    -- the game's own list has it (seen after a real restart: the key was "bound" and did nothing). So the
    -- bindings are handed over again whenever the controller is not the one seen last.
    if S.key and valid(pc) then
        local okn, pcName = pcall(function() return pc:GetFullName() end)
        if okn and pcName ~= S.pcName then
            S.pcName = pcName
            S.pcSince = S.ticks
            changed = true
            S.handovers = (S.handovers or 0) + 1
        elseif okn and S.pcSince and S.ticks - S.pcSince == 10 then
            changed = true                -- once more half a minute later, in case the game set its keys up after us
        end
    end
    if changed then rebuild(s, pc) end

    -- proof, and repair: whenever the key happens to be down, the game must be counting ALT
    if S.key and valid(pc) then
        local okd, down = pcall(function() return pc:IsInputKeyDown(fkey(S.key)) end)
        if okd and down == true then
            local pawn = pc.Pawn
            if valid(pawn) then
                local alt = pawn.alt_pressed_b
                if alt == true then
                    S.confirmed = (S.confirmed or 0) + 1; S.missStreak = 0
                    if pawn.roadRemoveMode == true then S.roadRemove = (S.roadRemove or 0) + 1 end
                elseif alt == false then
                    S.missed = (S.missed or 0) + 1; S.missStreak = (S.missStreak or 0) + 1
                    if S.missStreak >= 2 and (S.repairs or 0) < MAX_REPAIRS then
                        S.repairs = (S.repairs or 0) + 1; S.missStreak = 0
                        ensure(s, S.key, true); rebuild(s, pc)
                    end
                end
            end
        end
    end
end

function Bridge.commands.keys_status()
    local s = StaticFindObject(SETTINGS)
    local bound, inPlay = false, {}
    if valid(s) and S.key then
        local ok, present = pcall(ensure, s, S.key, false)
        bound = ok and present == true
    end
    -- what the game's own rebinding manager says the player's ALT keys are
    pcall(function()
        local mgr, pc = FindFirstOf("InputMappingManager"), FindFirstOf("PlayerController")
        if not valid(mgr) or not valid(pc) then return end
        local list = mgr:GetPlayerActionMappings(pc, FName(ACTION), -1, { TagName = FName("None") }, false)
        for i = 1, #list do
            local e = list[i]
            local ok, name = pcall(function() return e.Key.KeyName:ToString() end)
            if not ok then ok, name = pcall(function() return e:get().Key.KeyName:ToString() end) end   -- a list handed back by value
            if ok then inPlay[#inPlay + 1] = name end
        end
    end)
    return {
        feature = "keys", enabled = CONFIG.ENABLED, askedFor = tostring(CONFIG.ALT_KEY),
        standInForAlt = S.key or "none", problem = S.problem or "none",
        boundInGame = bound, altKeysThePlayerHas = inPlay,
        seenHeldAndCountedAsAlt = S.confirmed or 0, seenHeldWithRoadRemovalOn = S.roadRemove or 0,
        seenHeldButNotCounted = S.missed or 0, repairs = S.repairs or 0, rebuilds = S.rebuilds or 0,
        handedToLoadedGames = S.handovers or 0,
        howToUse = S.key and ("Hold " .. S.key .. " wherever the game asks for ALT: with the road tool open, hold it and click a road to remove it.") or "No stand-in key is active.",
    }
end

Bridge.mods.keys = { tick = tick }

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_keys.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.keys stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "keys"
return {
    name = PLUGIN_FEATURE,
    title = "A key for ALT",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Hold B (or a key you choose) and the game counts it as ALT, for example to remove a road with the road tool, so you can play without an ALT key.",
    author = "Domesday",

    start = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and type(m.tick) == "function" and not m.plugin then
            local real = m.tick
            m.tick, m.plugin = function() end, PLUGIN_FEATURE      -- the module loop's tick: nothing (it still runs the game-update check)
            api.every(3, function()
                if Bridge.featureOn and not Bridge.featureOn(PLUGIN_FEATURE) then return end
                real()
            end, "tick")
        end
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then says
    -- "off" for it, so the hooks it registered for the game run go quiet)
    stop = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}