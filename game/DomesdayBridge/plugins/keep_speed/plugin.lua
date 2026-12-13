-- Keep my game speed: a built-in Domesday plugin (the user, 2026-12-05: "remove the behavior where when a new message
-- arrives it kicks me out of the faster game speed I was in").
--
-- What the game does: when a message arrives (a village event, a letter, a quest, a popup), it drops the game from a
-- faster speed back to normal (or pauses it). None of the Domesday mods change the speed; this is the game's own UI.
--
-- What this does: remembers the speed you play at. When the speed falls from a faster one AND a new message appeared
-- at that moment (the game made a new message widget), it puts your speed back. If the game paused for the message,
-- your speed comes back once the game runs again. A change of speed with no new message is yours and is left alone.
--
-- How (reads and calls, all of the game's own):
--   * the speed: RTSMultiEngineCPP.gameSpeed (1 normal; 0 paused; faster above 1), read every frame (a float read);
--   * a new message: the number of the game's message widgets (questMessageElaborate_C, popupMessageWidget_C,
--     MessageFullscreen_C), counted once a second while you play fast and once at the moment the speed drops;
--   * putting it back: the player pawn's increaseGameSpeed(false, false), the very call of the faster-speed key, one
--     step at a time until the remembered speed is reached (at most 3 steps).
-- NEVER used here: LoadAsset, hooks, the cheat manager, setGameSpeed on the engine (it would bypass the HUD).

Bridge.G.keep_speed = Bridge.G.keep_speed or {}
local S = Bridge.G.keep_speed
S.stats = S.stats or { restores = 0, steps = 0, drops = 0, ignored = 0 }

local API = nil
local MSG_CLASSES = { "questMessageElaborate_C", "popupMessageWidget_C", "MessageFullscreen_C" }

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function D() return Bridge.Domesday or Domesday end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end

local function engine()
    if valid(S.eng) then return S.eng end
    S.eng = nil
    S.prev, S.want, S.count, S.countAt = nil, nil, nil, nil      -- another game: nothing carried over from the last one
    local e = FindFirstOf("RTSMultiEngineCPP")
    if valid(e) then S.eng = e end
    return S.eng
end
local function speedNow()
    local e = engine()
    if not e then return nil end
    local ok, v = pcall(function() return tonumber(e.gameSpeed) end)
    return ok and v or nil
end
local function messageCount()
    local n = 0
    for _, c in ipairs(MSG_CLASSES) do
        local ok, list = pcall(FindAllOf, c)
        if ok and type(list) == "table" then
            for _, w in ipairs(list) do if valid(w) then n = n + 1 end end
        end
    end
    return n
end
local function note(text)
    S.last = os.date("%H:%M:%S") .. " " .. text
    if setting("LOG", false) and API then API.log(text) end
end

-- one step faster with the game's own key action; true when it was sent
local function stepUp()
    local p = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(p) then return false end
    local ok = pcall(function() p:increaseGameSpeed(false, false) end)
    if ok then S.stats.steps = S.stats.steps + 1 end
    return ok
end

local EPS = 0.01
local function frame(dt)
    local now = os.clock()
    if S.nextAt and now < S.nextAt then return end      -- ten looks a second are enough for a speed change
    S.nextAt = now + 0.1
    if setting("ENABLED", true) == false then S.want = nil; return end
    local sp = speedNow()
    if not sp then return end
    local prev = S.prev
    S.prev = sp

    -- playing fast: remember the speed, and how many message widgets there are (once a second)
    if sp > 1 + EPS then
        if not S.want then
            S.fast = sp
            if not S.countAt or now - S.countAt >= 1 then S.count, S.countAt = messageCount(), now end
        end
    end

    -- the speed just fell from a faster one: was it a new message?
    if prev and prev > 1 + EPS and sp < prev - EPS and not S.want then
        S.stats.drops = S.stats.drops + 1
        local n = messageCount()
        if S.count and n > S.count then
            S.want = { speed = prev, since = now, steps = 0, paused = sp < EPS }
            note(string.format("a new message dropped the speed %.2f -> %.2f; putting it back", prev, sp))
        else
            S.stats.ignored = S.stats.ignored + 1
            note(string.format("speed %.2f -> %.2f with no new message: yours, left alone", prev, sp))
        end
        S.count, S.countAt = n, now
    end

    -- putting it back: one step at a time (a quarter second apart), only while the game runs
    local w = S.want
    if w then
        local waitLimit = tonumber(setting("WAIT_PAUSED_SECONDS", 300)) or 300
        if sp >= w.speed - EPS then
            S.stats.restores = S.stats.restores + 1
            note(string.format("speed back to %.2f", sp))
            S.want = nil
        elseif w.steps >= 3 or now - w.since > waitLimit then
            note(string.format("gave up putting the speed back to %.2f (now %.2f)", w.speed, sp))
            S.want = nil
        elseif sp > EPS and (not w.stepAt or now - w.stepAt >= 0.25) then
            -- the game runs again (at normal speed or faster): one step up
            if stepUp() then w.steps = w.steps + 1; w.stepAt = now else S.want = nil end
        end
    end
end

local function cmdStatus()
    return { ok = true, enabled = setting("ENABLED", true) ~= false, speedNow = speedNow(), remembered = S.fast,
        messagesOnScreen = S.count, puttingBack = S.want and S.want.speed or "nothing", last = S.last or "nothing yet",
        stats = S.stats }
end

return {
    name = "keep_speed",
    title = "Keep my game speed",
    version = "0.1.0",
    api = "1",
    about = "When a new message arrives, the game no longer drops you out of the faster speed you were playing at: your speed comes back at once (or as soon as the game runs again, if it paused for the message).",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Put the game speed back when a new message drops it. Off: the game's own behaviour." },
        WAIT_PAUSED_SECONDS = { type = "number", default = 300, min = 5, max = 3600, text = "If the game paused for the message: how long to wait for it to run again, in seconds of real time. After that your speed is not put back." },
        LOG = { type = "bool", default = false, text = "Write every speed change the mod notices to its log." },
    },

    start = function(api)
        API = api
        S.prev, S.want, S.count, S.countAt, S.nextAt = nil, nil, nil, nil, nil
        local Dm = D()
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, frame) end
        api.command("status", cmdStatus)
    end,

    stop = function(api)
        S.want = nil
    end,
}
