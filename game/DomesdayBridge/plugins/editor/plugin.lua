-- Editor link: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_editor.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Editor: the Domesday editor runs in the background while the game runs.
--
-- Once per run of the game this opens the "Domesday" start-up window (editor-launcher.ps1, kept beside the editor):
-- a title screen with the editor's address and what the mod adds, a countdown and three buttons (Close, Open
-- editor, Don't start the editor). Any key or a click stops the countdown so the window can be read; O opens the
-- editor in the browser, Esc skips the editor this time. When the countdown runs out or the window is closed, it
-- starts the hidden watcher (editor-with-game.ps1), so the game has the keyboard back. The watcher starts Domesday.exe
-- hidden (no browser window unless OPEN_BROWSER), waits for the game to close, and then stops the editor it
-- started, and only that one. An editor the player started themselves is never started twice nor stopped, and one
-- with unsaved edits is left running until they are written or undone.
--
-- The countdown is long at first and shortens with each start of the game, so there is time to read the window:
-- 15, 12, 10, 8, then 6 seconds for good. The count of starts is kept in data/editor_starts.lua, which an
-- update of the mod does not touch. COUNTDOWN_SEC fixes the length instead; RESTART_COUNTDOWN starts again at 15.
--
-- Where the editor is comes from editor_location.txt in this mod's folder, written by the installer:
--     exe = C:\...\Domesday\Domesday.exe
--     watcher = C:\...\Domesday\game\tools\editor-with-game.ps1
--     launcher = C:\...\Domesday\game\tools\editor-launcher.ps1
-- or from EDITOR_EXE below (then both scripts are looked for at game\tools\ beside the exe). No file: nothing happens.
-- An older location file without a launcher line: the launcher is looked for beside the watcher.
--
-- Lua can only start a program through cmd.exe (os.execute), so a command window flashes for a moment as cmd runs
-- "start" and closes. The start-up window is a Windows Forms window shown by a hidden PowerShell (the framework's
-- own assemblies; nothing is compiled at run time). SHOW_WINDOW = false starts the watcher hidden instead, with no
-- window and no countdown. This is done as soon as
-- the mod loads, once per run, and not again when the module is reloaded.
-- The watcher writes io/editor_watch.txt (time, "watching"/"done", notes); editor_status reads it.

local CONFIG = {
    ENABLED = true,            -- false: the game does not start the editor
    SHOW_WINDOW = true,        -- false: no start-up window; the editor starts hidden, as before
    COUNTDOWN_SEC = 0,         -- 0: the countdown shortens with each start (15, 12, 10, 8, then 6); 1-60: always this long
    RESTART_COUNTDOWN = false, -- true: the next start counts down from 15 again (once each time this is switched on)
    OPEN_BROWSER = false,      -- true: the editor also opens its page in the browser when it starts
    STOP_WITH_GAME = true,     -- false: the editor keeps running after the game closes
    EDITOR_EXE = "",           -- full path of Domesday.exe; empty: as the installer wrote it in editor_location.txt
}
if Bridge.applySettings then Bridge.applySettings("editor", CONFIG) end

local LOCATION_FILE = Bridge.dir .. "editor_location.txt"
local STATUS_FILE = Bridge.io .. "editor_watch.txt"
local STARTS_FILE = Bridge.data .. "editor_starts.lua"
local STEPS = { 15, 12, 10, 8, 6 }   -- seconds, one step per start of the game; the last one stays (6: the player asked for longer than 2, 2026-12-01)
local FRESH_SEC = 30         -- a watcher refreshes its file every few seconds (every ten while it waits on unsaved edits)
local RETRY_SEC = 60         -- while nothing could be started (no location yet, no exe), look again this often
local URL = "http://localhost:8765/"

Bridge.G.editor = Bridge.G.editor or {}
local S = Bridge.G.editor     -- survives reloads of this file, not a restart of the game

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function winPath(p) return (trim(p):gsub("/", "\\")) end
local function exists(p)
    if not p or p == "" then return false end
    local f = io.open(p, "rb")
    if f then f:close(); return true end
    return false
end
-- cmd.exe expands %NAME% even inside quotes, and a quote would end the argument
local function passable(p) return p ~= "" and not p:find('[%%"\r\n]') end
local function dirOf(p) return p and p:match("^(.*)\\[^\\]+$") end

-- { exe =, watcher =, launcher = } from editor_location.txt and EDITOR_EXE; second value: whether the file was there
local function readLocation()
    local loc = {}
    local text = Bridge.readFile(LOCATION_FILE)
    if text then
        for line in text:gmatch("[^\r\n]+") do
            if not line:match("^%s*#") then
                local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
                if k and v ~= "" then loc[k:lower()] = winPath(v) end
            end
        end
    end
    if trim(CONFIG.EDITOR_EXE) ~= "" then
        loc.exe = winPath(CONFIG.EDITOR_EXE)
        local tools = dirOf(loc.exe) and (dirOf(loc.exe) .. "\\game\\tools\\")
        if tools and (exists(tools .. "editor-with-game.ps1") or not loc.watcher) then loc.watcher = tools .. "editor-with-game.ps1" end
        if tools and (exists(tools .. "editor-launcher.ps1") or not loc.launcher) then loc.launcher = tools .. "editor-launcher.ps1" end
    end
    if not loc.launcher and loc.watcher and dirOf(loc.watcher) then loc.launcher = dirOf(loc.watcher) .. "\\editor-launcher.ps1" end
    return loc, text ~= nil
end

-- what the watcher (or the start-up window) last wrote: { time, age, state = "watching"/"done", note, editorPid, ... }
local function watcherState()
    local text = Bridge.readFile(STATUS_FILE)
    if not text then return nil end
    text = text:gsub("\r", "")
    local t, state = text:match("^(%d+)\n(%a+)")
    if not t then return nil end
    local w = { time = tonumber(t), state = state }
    w.age = os.time() - w.time
    for k, v in text:gmatch("\n(%w+): ([^\n]*)") do w[k] = v end
    return w
end

local function watcherAlive()
    local w = watcherState()
    return w ~= nil and w.state == "watching" and w.age ~= nil and w.age < FRESH_SEC
end

-- ---- the countdown's length: the count of starts lives in data/, which the installer never touches
local function readStarts()
    local t = {}
    local text = Bridge.readFile(STARTS_FILE)
    if text then
        local chunk = load(text, "=editor_starts", "t", {})
        if chunk then
            local ok, v = pcall(chunk)
            if ok and type(v) == "table" then t = v end
        end
    end
    t.starts = math.max(0, math.floor(tonumber(t.starts) or 0))
    t.restartDone = t.restartDone == true
    return t
end
local function writeStarts(t)
    Bridge.atomicWrite(STARTS_FILE, "-- how often the game has opened Domesday's start-up window (mod_editor.lua); its countdown shortens with each\n" ..
        string.format("return { starts = %d, restartDone = %s }\n", t.starts, tostring(t.restartDone == true)))
end
-- seconds for the next countdown when nothing is counted (for the status report)
local function secondsFor(starts)
    local fixed = math.floor(tonumber(CONFIG.COUNTDOWN_SEC) or 0)
    if fixed > 0 then return math.min(60, fixed) end
    return STEPS[starts + 1] or STEPS[#STEPS]
end
-- the seconds for this start, and the start counted
local function takeCountdown()
    local t = readStarts()
    if CONFIG.RESTART_COUNTDOWN then
        if not t.restartDone then t.starts = 0; t.restartDone = true end
    else
        t.restartDone = false
    end
    local sec = secondsFor(t.starts)
    t.starts = t.starts + 1
    pcall(writeStarts, t)
    S.countdown = sec
    return sec
end

-- start the start-up window (or the watcher, hidden); true once a start was attempted (it then is not tried again this run)
local function launch()
    S.lastTry = os.time()
    local loc = readLocation()
    if not loc.exe then S.result = "no editor location: run the installer, or set EDITOR_EXE"; return false end
    if not exists(loc.exe) then S.result = "the editor is not at " .. loc.exe; return false end
    if not exists(loc.watcher) then S.result = "the watcher script is not at " .. tostring(loc.watcher); return false end
    local status = winPath(STATUS_FILE)
    if not passable(loc.exe) or not passable(loc.watcher) or not passable(status) then
        S.result = "a path holds a character (\" or %) that cannot be handed to cmd.exe"; return false
    end
    S.launched = true
    if watcherAlive() then S.result = "a watcher was already running"; return true end
    local sysRoot = os.getenv("SystemRoot") or "C:\\Windows"
    local ps = sysRoot .. "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
    local flags = (CONFIG.OPEN_BROWSER and " -OpenBrowser" or "") .. (CONFIG.STOP_WITH_GAME and "" or " -KeepAfterGame")
    local cmd, what
    if CONFIG.SHOW_WINDOW and exists(loc.launcher) and passable(loc.launcher) then
        -- a hidden PowerShell that shows one ordinary window (Windows Forms); its console starts minimised and hidden
        local sec = takeCountdown()
        cmd = 'start "" /min "' .. ps .. '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden'
            .. ' -File "' .. loc.launcher .. '" -Exe "' .. loc.exe .. '" -Watcher "' .. loc.watcher .. '" -Status "' .. status .. '"'
            .. ' -Seconds ' .. sec .. flags
        what = "start-up window opened (" .. sec .. " s countdown)"
    else
        cmd = 'start "" /min "' .. ps .. '" -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden'
            .. ' -File "' .. loc.watcher .. '" -Exe "' .. loc.exe .. '" -Status "' .. status .. '"' .. flags
        what = CONFIG.SHOW_WINDOW and "watcher started hidden (the start-up window script was not found)" or "watcher started hidden (SHOW_WINDOW is off)"
    end
    S.startedAt = os.time()
    S.command = cmd
    local ok, a, b, c = pcall(os.execute, cmd)
    if ok then S.result = what .. " [" .. tostring(a) .. " " .. tostring(b) .. " " .. tostring(c) .. "]"
    else S.result = "could not start it: " .. tostring(a) end
    return true
end

local function maybeLaunch(now)
    if not CONFIG.ENABLED or S.launched then return end
    if not now and S.lastTry and os.time() - S.lastTry < RETRY_SEC then return end
    local ok, e = pcall(launch)
    if not ok then S.launched = true; S.result = "failed: " .. tostring(e) end
end

local function tick()
    S.ticks = (S.ticks or 0) + 1
    maybeLaunch(false)
end

function Bridge.commands.editor_status()
    local loc, haveFile = readLocation()
    local w = watcherState()
    local starts = readStarts()
    return {
        feature = "editor", enabled = CONFIG.ENABLED, showWindow = CONFIG.SHOW_WINDOW,
        openBrowser = CONFIG.OPEN_BROWSER, stopWithGame = CONFIG.STOP_WITH_GAME,
        locationFile = winPath(LOCATION_FILE), locationFileFound = haveFile,
        exe = loc.exe or "none", exeFound = exists(loc.exe), watcher = loc.watcher or "none", watcherFound = exists(loc.watcher),
        launcher = loc.launcher or "none", launcherFound = exists(loc.launcher),
        startedThisRun = S.launched == true, lastResult = S.result or "not tried yet",
        countdownThisRun = S.countdown or 0, gameStartsCounted = starts.starts,
        nextCountdown = CONFIG.RESTART_COUNTDOWN and not starts.restartDone and secondsFor(0) or secondsFor(starts.starts),
        watcherState = w and w.state or "none", watcherNote = w and w.note or "", watcherAgeSec = w and w.age or -1,
        editorPid = w and w.editorPid or "", url = URL,
    }
end

-- start it now (for the console; it does nothing if an editor already answers)
function Bridge.commands.editor_start()
    S.launched = false
    S.lastTry = nil
    maybeLaunch(true)
    return Bridge.commands.editor_status()
end

-- the next start of the game counts down from 15 again
function Bridge.commands.editor_countdown_reset()
    local t = readStarts()
    t.starts = 0
    pcall(writeStarts, t)
    return Bridge.commands.editor_status()
end

Bridge.mods.editor = { tick = tick }

-- as early as possible in the run (the first load of this file happens while the game is still starting)
if not S.loadTried then
    S.loadTried = true
    maybeLaunch(true)
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_editor.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.editor stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "editor"
return {
    name = PLUGIN_FEATURE,
    title = "Editor at start-up",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "When the game starts, a small window offers to open the Domesday editor (save editor and mod settings); it then runs in the background and closes with the game.",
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