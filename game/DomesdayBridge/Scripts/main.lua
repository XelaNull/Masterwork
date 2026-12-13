--[[
    DomesdayBridge: lets the Domesday editor talk to the running game.

    This file is the small, stable part: a loop that
      - writes io/heartbeat.txt every couple of seconds,
      - runs a request dropped into io/inbox.lua on the game thread and answers in io/out_<id>.txt,
      - advances long jobs (map survey, image capture) a little each tick,
      - calls Bridge.periodic() (defined in commands.lua) every few seconds.

    Everything that does real work lives in commands.lua, which is re-read whenever it changes,
    so it can be updated without restarting the game.
--]]

local FALLBACK_DIR = "C:/Program Files (x86)/Steam/steamapps/common/Manor Lords/ManorLords/Binaries/Win64/ue4ss/Mods/DomesdayBridge/"

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local t = f:read("*a")
    f:close()
    return t
end

local function writeFile(path, text)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(text)
    f:close()
    return true
end

local function atomicWrite(path, text)
    local tmp = path .. ".tmp"
    if not writeFile(tmp, text) then return false end
    os.remove(path)
    local ok = os.rename(tmp, path)
    if not ok then writeFile(path, text); os.remove(tmp) end
    return true
end

local function findDir()
    local src = ""
    pcall(function() src = debug.getinfo(1, "S").source or "" end)
    src = src:gsub("^@", ""):gsub("\\", "/")
    local dir = src:match("^(.*)/Scripts/[^/]*$")
    if dir and readFile(dir .. "/Scripts/main.lua") then return dir .. "/" end
    return FALLBACK_DIR
end

local DIR = findDir()

Bridge = {
    version = 1,
    mainVersion = 2,   -- 2: the loop is driven from the game thread (see THE DRIVERS below); commands.lua reads this
    dir = DIR,
    io = DIR .. "io/",
    data = DIR .. "data/",
    G = {},            -- free space that survives between requests
    jobs = {},         -- name -> coroutine
    jobState = {},     -- name -> last progress text
    commands = {},
    periodic = nil,
    readFile = readFile,
    writeFile = writeFile,
    atomicWrite = atomicWrite,
    startedAt = os.time(),
}

function Bridge.log(text)
    print("[DomesdayBridge] " .. tostring(text) .. "\n")
end

-- ---- commands.lua (reloadable) ----
local commandsText = nil
function Bridge.loadCommands(force)
    local path = DIR .. "Scripts/commands.lua"
    local text = readFile(path)
    if not text then return false, "commands.lua missing" end
    if not force and text == commandsText then return true, "unchanged" end
    local chunk, err = load(text, "=commands.lua", "t", _ENV)
    if not chunk then Bridge.log("commands.lua syntax error: " .. tostring(err)); return false, tostring(err) end
    local ok, e = pcall(chunk)
    if not ok then Bridge.log("commands.lua failed: " .. tostring(e)); return false, tostring(e) end
    commandsText = text
    Bridge.log("commands.lua loaded")
    return true, "loaded"
end

-- ---- jobs ----
function Bridge.startJob(name, fn)
    Bridge.jobs[name] = coroutine.create(fn)
    Bridge.progress(name, "started")
end

function Bridge.progress(name, text)
    Bridge.jobState[name] = text
    atomicWrite(Bridge.io .. "job_" .. name .. ".txt", os.time() .. "\n" .. tostring(text))
end

local function stepJobs()
    for name, co in pairs(Bridge.jobs) do
        local t0 = os.clock()
        repeat
            local ok, err = coroutine.resume(co)
            if not ok then
                Bridge.progress(name, "ERR " .. tostring(err) .. "\n" .. debug.traceback(co))
                Bridge.jobs[name] = nil
                break
            end
            if coroutine.status(co) == "dead" then
                if not tostring(Bridge.jobState[name] or ""):find("^DONE") then Bridge.progress(name, "DONE") end
                Bridge.jobs[name] = nil
                break
            end
        until os.clock() - t0 > 0.03
    end
end

-- ---- requests ----
local function runRequest(code)
    local id = code:match("^%-%-id:([%w_%-]+)") or "0"
    local buf = {}
    local env = setmetatable({
        P = function(...)
            local t = {}
            for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
            buf[#buf + 1] = table.concat(t, "\t")
        end,
        G = Bridge.G,
    }, { __index = _G })
    Bridge.loadCommands(false)
    local chunk, err = load(code, "=inbox", "t", env)
    local ok, res
    if chunk then
        ok, res = xpcall(chunk, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
    else
        ok, res = false, "syntax: " .. tostring(err)
    end
    local text = (ok and "OK" or "ERR") .. "\n" .. table.concat(buf, "\n")
    if res ~= nil then text = text .. "\n=> " .. tostring(res) end
    atomicWrite(Bridge.io .. "out_" .. id .. ".txt", text)
end

local function heartbeat()
    local level, extra = "?", ""
    pcall(function()
        local UEHelpers = require("UEHelpers")
        local world = UEHelpers.GetWorld()
        if world and world:IsValid() then level = world:GetFullName() end
    end)
    pcall(function() if Bridge.statusExtra then extra = tostring(Bridge.statusExtra() or "") end end)
    local jobs = {}
    for name, _ in pairs(Bridge.jobs) do jobs[#jobs + 1] = name end
    atomicWrite(Bridge.io .. "heartbeat.txt",
        os.time() .. "\nversion " .. Bridge.version .. "\nlevel " .. level .. "\njobs " .. table.concat(jobs, ",") .. "\n" .. extra)
end

local INBOX = Bridge.io .. "inbox.lua"
local tick, busy, busySince = 0, false, 0

Bridge.loadCommands(true)

-- One step of the loop, ON THE GAME THREAD: the inbox, the jobs, the 3-second pass, the heartbeat. Called every
-- 0.25 s by whichever driver is running (below).
local function step()
    tick = tick + 1
    local code = readFile(INBOX)
    if code then os.remove(INBOX) end
    pcall(function()
        if code then runRequest(code) end
        stepJobs()
        if tick % 12 == 0 then
            Bridge.loadCommands(false)
            if Bridge.periodic then
                local ok, e = pcall(Bridge.periodic)
                if not ok then Bridge.log("periodic failed: " .. tostring(e)) end
            end
        end
        if tick % 8 == 0 then heartbeat() end
    end)
end

-- THE DRIVERS (2026-12-01). Five crashes that day, and UE4SS's "Ref was not function" before the last, point at
-- Lua running on two threads at once: UE4SS timers (LoopAsync) ran this loop's Lua on a timer thread while hooks ran
-- Lua on the game thread every frame. Lua allows one thread at a time; its garbage collector can run in either.
-- So: the loop is driven from the game thread, by the camera pawn's ReceiveTick (the one blueprint tick that runs
-- every frame, measured), and the timer is only a fallback where there is no camera pawn (the main menu). While the
-- frame driver runs, the timer reads one number and returns: it allocates nothing, so it cannot disturb the game
-- thread's Lua. The frame driver also runs the tasks (Bridge.runTasks, every 0.1 s) and the platform core's frame
-- service (Domesday.frameDispatch, every frame).
local frameDrivenAt = -1000                 -- os.clock() of the last frame-driven step; the timer only reads it
local acc, taskAcc = 0, 0
Bridge.mainVersion = 2
Bridge.frameDriver = { hooked = false, state = "not yet" }
local FRAME_TICK = "/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C:ReceiveTick"
local function onFrame(dt)
    frameDrivenAt = os.clock()
    dt = tonumber(dt) or 0.011
    if dt > 0.5 then dt = 0.5 end
    acc, taskAcc = acc + dt, taskAcc + dt
    local api = Bridge.Domesday
    if api and api.frameDispatch and api.hasFrameWork and api.hasFrameWork() then pcall(api.frameDispatch, dt) end
    if taskAcc >= 0.1 then
        taskAcc = 0
        if Bridge.runTasks then pcall(Bridge.runTasks) end
    end
    if acc >= 0.25 then
        acc = 0
        step()
    end
end
local function hookFrame()
    if Bridge.frameDriver.hooked then return end
    local ok, e = pcall(function()
        local cls = StaticFindObject("/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C")
        if not (cls and cls:IsValid()) then error("the camera pawn's class is not loaded yet") end
        RegisterHook(FRAME_TICK, function(ctx, dtP)
            local dt = 0.011
            pcall(function() dt = dtP:get() end)
            onFrame(dt)
        end)
    end)
    Bridge.frameDriver.hooked = ok
    Bridge.frameDriver.state = ok and "driving from the camera pawn's ReceiveTick" or ("waiting: " .. tostring(e))
    if ok then Bridge.log("the loop is now driven from the game thread (camera pawn ReceiveTick)") end
end
function Bridge.frameDriven() return os.clock() - frameDrivenAt < 2 end

-- the fallback, only while no frame drives the loop (the main menu has no camera pawn).
-- 2026-12-13: where this UE4SS has LoopInGameThreadWithDelay (4.0.0 has; measured in the running game: it fires on
-- time and CancelDelayedAction stops it), the fallback is that game-thread timer, and the old LoopAsync timer below
-- ENDS ITSELF as soon as the game-thread timer has been seen to fire while no frame was driving. Then no Lua of this
-- mod runs on a timer thread at all. (The Invasion Mod's authors traced a third of their crashes to Lua run from
-- LoopAsync / ExecuteWithDelay threads: knowledge/crash-rules/calls-that-crash.md.) Where the game-thread timer is
-- missing, or never fires without frames, everything stays as it was.
local hookTriedAt = -1000
local clock = os.clock                       -- an upvalue: the timer's first line touches no shared table
local gameTimerProven = false                -- the game-thread timer fired while no frame was driving
Bridge.fallback = { kind = "LoopAsync", gameTimer = "not there" }
if type(LoopInGameThreadWithDelay) == "function" then
    local ok, e = pcall(function()
        LoopInGameThreadWithDelay(250, function()
            if os.clock() - frameDrivenAt < 2 then return end    -- the frame hook is driving: nothing else here
            if not gameTimerProven then
                gameTimerProven = true
                Bridge.fallback.kind = "game-thread timer"
                Bridge.log("the fallback loop now runs on the game thread (LoopInGameThreadWithDelay); the timer-thread loop ends")
            end
            pcall(function()
                if not Bridge.frameDriver.hooked and os.clock() - hookTriedAt > 5 then hookTriedAt = os.clock(); hookFrame() end
                if os.clock() - frameDrivenAt < 2 then return end
                step()
                if Bridge.runTasks then pcall(Bridge.runTasks) end
            end)
        end)
    end)
    Bridge.fallback.gameTimer = ok and "started" or ("failed: " .. tostring(e))
end
LoopAsync(250, function()
    if gameTimerProven then return true end                      -- (true ends a LoopAsync loop for good)
    if clock() - frameDrivenAt < 2 then return false end         -- the game thread is driving: nothing else here
    pcall(function()
        if busy and os.time() - busySince > 30 then busy = false end
        if busy then return end
        busy = true
        busySince = os.time()
        ExecuteInGameThread(function()
            pcall(function()
                if not Bridge.frameDriver.hooked and os.clock() - hookTriedAt > 5 then hookTriedAt = os.clock(); hookFrame() end
                if os.clock() - frameDrivenAt < 2 then return end      -- it started meanwhile
                step()
                if Bridge.runTasks then pcall(Bridge.runTasks) end
            end)
            busy = false
        end)
    end)
    return false
end)

Bridge.log("loaded, folder " .. DIR)
