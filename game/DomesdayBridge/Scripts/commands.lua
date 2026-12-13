-- DomesdayBridge commands. Re-read by main.lua whenever this file changes.

local UEHelpers = require("UEHelpers")

-- true only for a game object that is still there (nil, an empty object and a destroyed one are all false)
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
Bridge.valid = valid      -- shared with the modules (each keeps a fallback copy for a load before this file)

-- Text, numbers, true/false and tables of those as Lua source, on one line: a table's list part first, then its
-- text keys in order (other keys are left out). numFmt is the format for fractions (default "%.14g").
-- The record files of diplomacy, events, companies, weather and the core's own saves/ files are written with it.
function Bridge.ser(v, numFmt)
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        if math.type(v) == "integer" then return tostring(v) end
        return string.format(numFmt or "%.14g", v)
    end
    if t == "boolean" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local parts = {}
    for i = 1, #v do parts[#parts + 1] = Bridge.ser(v[i], numFmt) end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = "[" .. string.format("%q", k) .. "] = " .. Bridge.ser(v[k], numFmt) end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

function Bridge.world()
    return UEHelpers.GetWorld()
end

function Bridge.levelName()
    local full = Bridge.world():GetFullName()
    return full:match("([^./]+)$") or "Unknown"
end

-- The player's own pawn: the one that owns the regions and buildings. Looked up by its kind, because the
-- controller's pawn is somebody else while the player walks around as a villager (the features that asked the
-- controller then found no settlement at all). nil when there is no game. (The other lords are PawnCPP_AI, a
-- different class, checked 2026-12-01.) mapOnly = true: only the pawn in the map, never the controller's pawn.
function Bridge.playerPawn(mapOnly)
    local found = nil
    pcall(function()
        local p = FindFirstOf("MyPawnCPP_BP3_C")
        if valid(p) and p:GetFullName():find("PersistentLevel", 1, true) then found = p end
    end)
    if not found and not mapOnly then
        pcall(function()
            local pc = FindFirstOf("PlayerController")
            local p = valid(pc) and pc.Pawn or nil
            if valid(p) then found = p end
        end)
    end
    return found
end

-- Minimal JSON writer (numbers, strings, booleans, arrays, string-keyed tables).
local function esc(s)
    return (s:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
        return string.format("\\u%04x", string.byte(c))
    end))
end
function Bridge.json(v)
    local t = type(v)
    if t == "nil" then return "null" end
    if t == "boolean" then return v and "true" or "false" end
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        if math.type(v) == "integer" then return tostring(v) end
        return string.format("%.14g", v)
    end
    if t == "string" then return '"' .. esc(v) .. '"' end
    if t == "table" then
        if #v > 0 or next(v) == nil then
            local parts = {}
            for i = 1, #v do parts[i] = Bridge.json(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, val in pairs(v) do parts[#parts + 1] = '"' .. esc(tostring(k)) .. '":' .. Bridge.json(val) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return '"' .. esc(tostring(v)) .. '"'
end

function Bridge.statusExtra()
    return "commands 3"
end

-- ---------------------------------------------------------------- two banks (domesday_banks.lua, 2026-12-13)
-- Bridge.bankedWrite / Bridge.bankedRead keep a data file as two alternating complete copies, so that a hard stop
-- of the PC in the middle of a write costs that one change and not the file. The file is loaded here, before the
-- settings are first read, and looked at again by Bridge.loadModules (a changed text is loaded again). Should it
-- be missing or broken, a copy loaded before stays in use; with none, readOwn / writeOwn work on the single file
-- as before. Either way it is said once in the log.
local function loadBanks()
    local text = Bridge.readFile(Bridge.dir .. "Scripts/domesday_banks.lua") or false
    if text == Bridge.G.banksText then return end
    Bridge.G.banksText = text
    local ok, e = false, "the file is missing"
    if text then
        local chunk, err = load(text, "=domesday_banks", "t", _ENV)
        if chunk then ok, e = pcall(chunk) else e = err end
    end
    if ok then Bridge.log("two-bank files loaded")
    else
        Bridge.log("domesday_banks.lua could not be loaded (" .. tostring(e) .. "): " ..
            (Bridge.bankedRead and "the copy loaded before stays in use" or "the settings are read and written as one file, as before"))
    end
end
loadBanks()
-- one of the mod's own data files, in two banks where they can be had
local function readOwn(path)
    if Bridge.bankedRead then return (Bridge.bankedRead(path)) end
    return Bridge.readFile(path)
end
local function writeOwn(path, text)
    if Bridge.bankedWrite then return Bridge.bankedWrite(path, text) end
    return Bridge.atomicWrite(path, text)
end

-- ---------------------------------------------------------------- settings
-- data/settings.lua holds the player's own values for the simple (number, true/false, text) settings of any
-- module, for example:  return { workshop_expertise = { XP_RATE = 1.5 }, stewardship = { ENABLED = false } }
-- A module calls Bridge.applySettings("<name>", CONFIG) right after defining its CONFIG table; the values it
-- shipped with are remembered as the defaults. The Domesday editor reads and writes them with the two
-- commands below; changing one reloads that module so it takes effect at once.
-- Since 2026-12-13 the file is kept in two banks (above): data/settings.bankA.lua and data/settings.bankB.lua
-- hold the same text between two mark lines, and the newer good one is what is read. data/settings.lua itself is
-- read only while there is no good bank (the first run after that day), and is not written any more.
local SETTINGS_FILE = Bridge.data .. "settings.lua"
Bridge.G.defaults = Bridge.G.defaults or {}
local function simpleValue(v) local t = type(v) return t == "number" or t == "boolean" or t == "string" end
-- the second value: why not, when the file is there but cannot be read as a table (a slip while editing it by hand);
-- it is then never written over (settings_set, settings_reset)
local function readSettings()
    local broken = "data\\settings.lua cannot be read (a slip in it?) and is not written over: mend or delete the file"
    local text = readOwn(SETTINGS_FILE)
    if not text or not text:find("%S") then return {} end
    local chunk = load(text, "=settings", "t", {})
    if not chunk then return {}, broken end
    local ok, t = pcall(chunk)
    if ok and type(t) == "table" then return t end
    if ok and t == nil then return {} end              -- nothing but comments: as good as no file
    return {}, broken
end
function Bridge.applySettings(name, CONFIG)
    if type(CONFIG) ~= "table" then return CONFIG end
    local defaults = {}
    for k, v in pairs(CONFIG) do if type(k) == "string" and simpleValue(v) then defaults[k] = v end end
    Bridge.G.defaults[name] = defaults
    local mine = readSettings()[name]
    if type(mine) == "table" then
        for k, v in pairs(mine) do if defaults[k] ~= nil and type(v) == type(defaults[k]) then CONFIG[k] = v end end
    end
    return CONFIG
end
function Bridge.commands.settings_list()
    local saved, out = readSettings(), {}
    for name, defaults in pairs(Bridge.G.defaults) do
        local keys, list = {}, {}
        for k in pairs(defaults) do keys[#keys + 1] = k end
        table.sort(keys)
        local mine = type(saved[name]) == "table" and saved[name] or {}
        for _, k in ipairs(keys) do
            local cur = defaults[k]
            if mine[k] ~= nil and type(mine[k]) == type(cur) then cur = mine[k] end
            -- what the setting means: the feature's own words (its schema, or the comment in its file; the platform core)
            local text = nil
            if Bridge.Domesday and Bridge.Domesday.settingText then
                local okt, t = pcall(Bridge.Domesday.settingText, name, k)
                if okt and type(t) == "string" and t ~= "" then text = t end
            end
            list[#list + 1] = { key = k, kind = type(defaults[k]), default = defaults[k], value = cur, changed = cur ~= defaults[k], text = text }
        end
        out[#out + 1] = { module = name, settings = list }
    end
    table.sort(out, function(a, b) return a.module < b.module end)
    return { modules = out }
end
-- args: { module = "...", key = "...", value = <number, true/false or text> }   or   { module = "...", key = "...", reset = true }
function Bridge.commands.settings_set(args)
    args = args or {}
    local name, key = tostring(args.module or ""), tostring(args.key or "")
    local defaults = Bridge.G.defaults[name]
    if not defaults or defaults[key] == nil then return { ok = false, error = "no such setting: " .. name .. "." .. key } end
    local saved, broken = readSettings()
    if broken then return { ok = false, error = broken } end
    saved[name] = type(saved[name]) == "table" and saved[name] or {}
    if args.reset then
        saved[name][key] = nil
    else
        local v, want = args.value, type(defaults[key])
        if want == "number" then v = tonumber(v) end
        if want == "boolean" and type(v) ~= "boolean" then v = (v == "true" or v == 1) end
        if type(v) ~= want then return { ok = false, error = "that setting takes " .. (want == "number" and "a number" or want == "boolean" and "true or false" or "text") } end
        if want == "number" and (v ~= v or v == math.huge or v == -math.huge) then return { ok = false, error = "not a usable number" } end
        saved[name][key] = v
    end
    Bridge.writeSettings(saved)
    Bridge.reloadFeature(name)
    return { ok = true, module = name, key = key }
end
-- args: { module = "..." }: put every setting of one feature back to what it shipped with
function Bridge.commands.settings_reset(args)
    local name = tostring((args or {}).module or "")
    if not Bridge.G.defaults[name] then return { ok = false, error = "no such feature: " .. name } end
    local saved, broken = readSettings()
    if broken then return { ok = false, error = broken } end
    saved[name] = nil
    Bridge.writeSettings(saved)
    Bridge.reloadFeature(name)
    return { ok = true, module = name }
end
-- make changed settings take effect now: re-run that module's file (or this file, for the retinue settings kept here)
function Bridge.reloadFeature(name)
    if name == "retinue" then Bridge.loadCommands(true)
    elseif Bridge.Plugins and Bridge.Plugins.reloadFeature and Bridge.Plugins.reloadFeature(name) then return   -- a feature that is a built-in plugin now
    elseif Bridge.G.modText then Bridge.G.modText[name] = nil; if Bridge.loadModules then Bridge.loadModules() end end
end
function Bridge.writeSettings(saved)
    local parts = {}
    for m, t in pairs(saved) do
        if type(m) == "string" and m:match("^[%a_][%w_]*$") and type(t) == "table" then
            local kv = {}
            for k, v in pairs(t) do
                if type(k) == "string" and k:match("^[%a_][%w_]*$") and simpleValue(v) then
                    kv[#kv + 1] = k .. " = " .. (type(v) == "string" and string.format("%q", v) or tostring(v))
                end
            end
            table.sort(kv)
            if #kv > 0 then parts[#parts + 1] = "  " .. m .. " = { " .. table.concat(kv, ", ") .. " }," end
        end
    end
    table.sort(parts)
    writeOwn(SETTINGS_FILE, "-- your own settings for the mod (written by the Domesday editor; safe to edit by hand)\nreturn {\n" .. table.concat(parts, "\n") .. "\n}\n")
end
-- Everything the editor's Mod page shows, in one answer (one request instead of a dozen).
function Bridge.commands.overview()
    local out, names = { level = Bridge.levelName() }, {}
    for k, v in pairs(Bridge.commands) do
        if type(v) == "function" and (k:match("_status$") or k == "retinue" or k == "settings_list") then names[#names + 1] = k end
    end
    table.sort(names)
    for _, k in ipairs(names) do
        local ok, res = pcall(Bridge.commands[k])
        out[k] = ok and res or { error = tostring(res) }
    end
    return out
end

-- ---------------------------------------------------------------- survey
local function round(v) return math.floor(v + 0.5) end

local function splinePoints(sp, step)
    local pts = {}
    local len = sp:GetSplineLength()
    if len <= 0 then return pts, len end
    local n = math.max(1, math.ceil(len / step))
    for i = 0, n do
        local p = sp:GetLocationAtDistanceAlongSpline(len * i / n, 1)
        pts[#pts + 1] = { round(p.X), round(p.Y) }
    end
    return pts, len
end

local function surveyRoads(out)
    out.roads, out.borders, out.built = {}, {}, {}
    for _, r in ipairs(FindAllOf("Road") or {}) do
        pcall(function()
            local pts, len = splinePoints(r.Spline, 1000)
            if len < 500 or #pts < 2 then return end
            local item = { w = round(r.roadWidth * 2), pts = pts }
            if r.isBorder then out.borders[#out.borders + 1] = item
            elseif r.kingsRoad then out.roads[#out.roads + 1] = item
            else out.built[#out.built + 1] = item end
        end)
    end
end

local function surveyRivers(out)
    out.rivers = {}
    for _, r in ipairs(FindAllOf("BP_River_C") or {}) do
        pcall(function()
            local sp = r.SplineComp
            local n = sp:GetNumberOfSplinePoints()
            -- widths are stored per control point; sample between them along the curve
            local pts, widths = {}, {}
            for i = 0, n - 1 do
                local w0 = sp:GetFloatPropertyAtSplinePoint(i, FName("RiverWidth"))
                local w1 = i < n - 1 and sp:GetFloatPropertyAtSplinePoint(i + 1, FName("RiverWidth")) or w0
                local d0 = sp:GetDistanceAlongSplineAtSplinePoint(i)
                local d1 = i < n - 1 and sp:GetDistanceAlongSplineAtSplinePoint(i + 1) or d0
                local parts = math.max(1, math.ceil((d1 - d0) / 1500))
                if i == n - 1 then parts = 1 end
                for k = 0, parts - 1 do
                    local f = k / parts
                    local p = sp:GetLocationAtDistanceAlongSpline(d0 + (d1 - d0) * f, 1)
                    pts[#pts + 1] = { round(p.X), round(p.Y) }
                    widths[#widths + 1] = round(w0 + (w1 - w0) * f)
                end
            end
            if #pts >= 2 then out.rivers[#out.rivers + 1] = { w = widths, pts = pts } end
        end)
    end
end

-- ---- tasks: step functions run on the game thread, a little at a time ----
-- (UE4SS functions cannot be called from inside a Lua coroutine, so long work is written as steps.)
Bridge.tasks = Bridge.tasks or {}
function Bridge.startTask(name, stepFn)
    Bridge.tasks[name] = stepFn
    Bridge.progress(name, "started")
end
-- One pass over the tasks, on the game thread. With main.lua version 2 the frame driver calls this every 0.1 s
-- (2026-12-01: the task loop's own LoopAsync timer ran Lua on a timer thread beside the game thread, the suspected
-- cause of five crashes), so the old timer below is only started for an older main.lua.
-- Bridge.after(ms, fn): run fn on the game thread about ms later. With main.lua version 2 it is a queue the frame
-- driver works through (every 0.1 s); UE4SS's ExecuteWithDelay ran its callback on a timer thread.
Bridge.G.after = Bridge.G.after or {}
function Bridge.after(ms, fn)
    if type(fn) ~= "function" then return end
    if Bridge.mainVersion and Bridge.mainVersion >= 2 then
        table.insert(Bridge.G.after, { at = os.clock() + (tonumber(ms) or 0) / 1000, fn = fn })
    elseif type(ExecuteWithDelay) == "function" then
        ExecuteWithDelay(tonumber(ms) or 0, function() ExecuteInGameThread(function() pcall(fn) end) end)
    end
end
local function runAfter()
    local q = Bridge.G.after
    if #q == 0 then return end
    local now, due, keep = os.clock(), {}, {}
    for _, a in ipairs(q) do if now >= a.at then due[#due + 1] = a else keep[#keep + 1] = a end end
    if #due == 0 then return end
    Bridge.G.after = keep
    for _, a in ipairs(due) do pcall(a.fn) end
end
function Bridge.runTasks()
    runAfter()
    if next(Bridge.tasks) == nil then return end
    local names = {}
    for name in pairs(Bridge.tasks) do names[#names + 1] = name end
    for _, name in ipairs(names) do
        local fn = Bridge.tasks[name]
        if fn then
            local ok, done = pcall(fn)
            if not ok then pcall(Bridge.progress, name, "ERR " .. tostring(done)); Bridge.tasks[name] = nil
            elseif done then Bridge.tasks[name] = nil end
        end
    end
end
-- The loop must survive a step that never comes back (a save load can drop the scheduled call) and a task
-- that adds or removes tasks while the list is being walked; the first version died on one of those.
if not Bridge.G.taskLoopV2 and not Bridge.mainVersion then
    Bridge.G.taskLoopV2 = true
    Bridge.G.taskBusySince = nil
    LoopAsync(100, function()
        pcall(function()
            if next(Bridge.tasks) == nil then return end
            local since = Bridge.G.taskBusySince
            if since and os.time() - since < 5 then return end     -- a step is still out; after 5 s assume it was lost
            Bridge.G.taskBusySince = os.time()
            ExecuteInGameThread(function()
                pcall(function()
                    local names = {}
                    for name in pairs(Bridge.tasks) do names[#names + 1] = name end
                    for _, name in ipairs(names) do
                        local fn = Bridge.tasks[name]
                        if fn then
                            local ok, done = pcall(fn)
                            if not ok then pcall(Bridge.progress, name, "ERR " .. tostring(done)); Bridge.tasks[name] = nil
                            elseif done then Bridge.tasks[name] = nil end
                        end
                    end
                end)
                Bridge.G.taskBusySince = nil
            end)
        end)
        return false
    end)
end

-- args: { tiles = 4, px = 2048, half = 115200, heightN = 256, photos = true }
function Bridge.commands.survey(args)
    args = args or {}
    local tiles = math.max(1, math.min(8, math.floor(tonumber(args.tiles) or 4)))
    local px = math.max(256, math.min(4096, math.floor(tonumber(args.px) or 2048)))
    local half = tonumber(args.half) or 115200
    local n = math.max(32, math.min(512, math.floor(tonumber(args.heightN) or 256)))
    local photos = args.photos ~= false
    local level = Bridge.levelName()
    local dir = Bridge.data .. "survey/" .. level
    local name = "survey"
    local KRL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    local KSL = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local world = Bridge.world()
    local size = 2 * half / tiles
    local black = { R = 0, G = 0, B = 0, A = 0 }
    local S = { phase = photos and "setup" or "vectors", tile = 0, placed = false, row = 0, z = {}, list = {} }
    local out = { level = level, bounds = { -half, -half, half, half }, capturedAt = os.time() }

    Bridge.startTask(name, function()
        -- The survey runs over many steps and holds on to the world and to the camera it made. A load or a return
        -- to the menu in between takes them away: stop then, and never touch what is gone.
        if not valid(world) or (S.phase == "tiles" and not (valid(S.actor) and valid(S.comp) and valid(S.rt))) then
            error("the game was loaded or closed while the map was being surveyed; start the survey again", 0)
        end
        if S.phase == "setup" then
            S.rt = KRL:CreateRenderTarget2D(world, px, px, 3, { R = 0, G = 0, B = 0, A = 1 }, false, false)
            S.actor = world:SpawnActor(StaticFindObject("/Script/Engine.SceneCapture2D"), { X = 0, Y = 0, Z = 30000 }, { Pitch = 0, Yaw = 0, Roll = 0 })
            S.comp = S.actor.CaptureComponent2D
            S.comp.ProjectionType = 1        -- orthographic
            S.comp.OrthoWidth = size
            S.comp.TextureTarget = S.rt
            S.comp.CaptureSource = 7         -- base colour: independent of time of day, weather and exposure
            S.comp.bCaptureEveryFrame = false
            S.comp.bCaptureOnMovement = false
            S.phase = "tiles"
        elseif S.phase == "tiles" then
            local row, col = S.tile // tiles, S.tile % tiles
            local minX, minY = -half + col * size, -half + row * size
            if not S.placed then
                local hit = {}
                S.actor:K2_SetActorLocationAndRotation({ X = minX + size / 2, Y = minY + size / 2, Z = 30000 }, { Pitch = -90, Yaw = -90, Roll = 0 }, false, hit, true)
                S.placed = true
            else
                S.comp:CaptureScene()
                local file = "tile_" .. row .. "_" .. col .. ".png"
                KRL:ExportRenderTarget(world, S.rt, dir, file)
                S.list[#S.list + 1] = { file = file, minX = minX, minY = minY, maxX = minX + size, maxY = minY + size }
                S.placed = false
                S.tile = S.tile + 1
                Bridge.progress(name, "Photographing the map: picture " .. S.tile .. " of " .. (tiles * tiles))
                if S.tile >= tiles * tiles then
                    pcall(function() S.actor:K2_DestroyActor() end)
                    S.phase = "vectors"
                end
            end
        elseif S.phase == "vectors" then
            Bridge.progress(name, "Reading roads, borders and rivers")
            surveyRoads(out)
            surveyRivers(out)
            S.phase = "heights"
        elseif S.phase == "heights" then
            local step = 2 * half / n
            for _ = 1, 4 do
                if S.row >= n then break end
                local y = -half + (S.row + 0.5) * step
                for col = 0, n - 1 do
                    local x = -half + (col + 0.5) * step
                    local hit = {}
                    local was = KSL:LineTraceSingle(world, { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
                    local v = 0
                    if was then pcall(function() v = round(hit.ImpactPoint.Z) end) end
                    S.z[#S.z + 1] = v
                end
                S.row = S.row + 1
            end
            if S.row % 16 == 0 or S.row >= n then Bridge.progress(name, "Measuring terrain height " .. math.floor(100 * S.row / n) .. "%") end
            if S.row >= n then
                out.height = { n = n, minX = -half, minY = -half, step = step, z = S.z }
                S.phase = "write"
            end
        elseif S.phase == "write" then
            if not photos then
                -- no picture was exported, so make sure the folder exists by exporting a tiny one
                local rt = KRL:CreateRenderTarget2D(world, 4, 4, 3, { R = 0, G = 0, B = 0, A = 1 }, false, false)
                KRL:ExportRenderTarget(world, rt, dir, "folder.png")
            end
            if not Bridge.atomicWrite(dir .. "/survey.json", Bridge.json(out)) then error("could not write survey.json in " .. dir) end
            if photos then
                Bridge.atomicWrite(dir .. "/capture.json", Bridge.json({ level = level, px = px, tiles = S.list, gain = 1.9, flipX = false, flipY = false, swapXY = false }))
            end
            Bridge.progress(name, "DONE " .. level .. ": " .. #out.roads .. " roads, " .. #out.borders .. " border lines, " .. #out.rivers .. " rivers, " ..
                (photos and (#S.list .. " photographs") or "no photographs"))
            return true
        end
        return false
    end)
    return { started = true, level = level, job = "survey" }
end
-- ---------------------------------------------------------------- retinue experience
-- The game raises a retainer's combatExperience in battle (+0.1 to both men at every blow) but does not save it, and
-- uses it for one thing only: a squad morale factor capped at +0.25, which every retinue has in full from the day it
-- is hired (read from the game's code 2026-12-13, untested in play).
-- This part (1) remembers it in data/retinue_ledger.lua and puts it back after a load, and
-- (2) turns it into a capped attack and defence bonus.
-- Domesday can override values through data/retinue_xp.lua: return { byName = { ["Fritz"] = 12.5 } }

local BASE_XP = 5.0          -- what the game gives a retainer when he is made (a fixed number in the routine that creates a hired man)
local FULL_XP = 41.0         -- experience at which the bonus is at its cap
local MAX_BONUS = 0.30       -- +30% attack and defence at the cap
-- Share of the experience the game awards in battle that is kept. 1.0 = the game's own pace (about 3 to 6
-- in a two-minute fight). The player asked for slower gains for BUILDINGS only, so this stays at 1.0; a
-- lower value (0.2 was tried briefly) makes the mod take the rest back at once.
local GAIN_SCALE = 1.0
do  -- these three can be changed from the editor (settings "retinue")
    local RET = Bridge.applySettings("retinue", { FULL_XP = FULL_XP, MAX_BONUS = MAX_BONUS, GAIN_SCALE = GAIN_SCALE })
    FULL_XP, MAX_BONUS, GAIN_SCALE = RET.FULL_XP, RET.MAX_BONUS, RET.GAIN_SCALE
    if FULL_XP <= BASE_XP then FULL_XP = BASE_XP + 1 end
    if MAX_BONUS < 0 then MAX_BONUS = 0 elseif MAX_BONUS > 1 then MAX_BONUS = 1 end
    if GAIN_SCALE < 0 then GAIN_SCALE = 0 elseif GAIN_SCALE > 1 then GAIN_SCALE = 1 end
end
-- the starting and the full experience, for the retinue screen's bar and ranks (read them when drawing: this
-- file is re-run when the retinue settings change)
Bridge.XP = { base = BASE_XP, full = FULL_XP }
local LEDGER = Bridge.data .. "retinue_ledger.lua"

-- The retainers are the members of each region's retinue squad. (Unit template and role are not reliable:
-- after a load a rallied retainer has no template, and bandits share the same role numbers.)
local function retinueUnits()
    -- during one periodic pass every module shares one lookup (the scan costs about 3 ms)
    if Bridge.G.retinueCache then return Bridge.G.retinueCache end
    local res, seen = {}, {}
    pcall(function()
        local sc = FindFirstOf("SquadComponent")
        if not valid(sc) then return end
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                if not r:IsValid() then return end
                local id = r.retinueSquadID.Value
                if not id or id <= 0 then return end
                local arr = sc:GetSquad({ Value = id }).unitArr
                for i = 1, #arr do
                    pcall(function()
                        local u = arr[i]:get()
                        if u and u:IsValid() then
                            local key = u:GetFullName()
                            if not seen[key] then seen[key] = true; res[#res + 1] = u end
                        end
                    end)
                end
            end)
        end
    end)
    -- Stood-down retainers are not in the squad's unit list; they are the units whose current AND assigned role is 4.
    pcall(function()
        for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
            pcall(function()
                if u:IsValid() and tonumber(u.assignedUnitRole) == 4 and tonumber(u.currentUnitRole) == 4 then
                    local key = u:GetFullName()
                    if not seen[key] then seen[key] = true; res[#res + 1] = u end
                end
            end)
        end
    end)
    return res
end
Bridge.retinueUnits = retinueUnits

function Bridge.xpBonus(xp)
    local f = (xp - BASE_XP) / (FULL_XP - BASE_XP)
    if f < 0 then f = 0 elseif f > 1 then f = 1 end
    return MAX_BONUS * f
end

local function loadLedger()
    if Bridge.G.ledger then return Bridge.G.ledger end
    local led = {}
    local text = Bridge.readFile(LEDGER)
    if text then
        local chunk = load(text, "=ledger", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" and type(t.byName) == "table" then
                led = t.byName
                if not t.gainScaled then
                    -- records from before the slower pace: bring what was earned (the part above the starting 5)
                    -- onto the new scale, once, and mark the file. A copy is kept first only when the scale really
                    -- changes something (below 1.0; it ships at 1.0).
                    if GAIN_SCALE < 1 then Bridge.atomicWrite(Bridge.data .. "retinue_ledger.before_rescale.lua", text) end
                    for _, list in pairs(led) do
                        if type(list) == "table" then
                            for i, v in ipairs(list) do
                                if type(v) == "number" and v > BASE_XP then list[i] = BASE_XP + (v - BASE_XP) * GAIN_SCALE end
                            end
                        end
                    end
                    Bridge.G.ledgerRescaled = true
                end
            end
        end
    end
    Bridge.G.ledger = led
    return led
end

local function saveLedger(led)
    local names = {}
    for name, _ in pairs(led) do names[#names + 1] = name end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local vals = {}
        for _, v in ipairs(led[name]) do vals[#vals + 1] = string.format("%.2f", v) end
        if #vals > 0 then parts[#parts + 1] = string.format("  [%q] = { %s },", name, table.concat(vals, ", ")) end
    end
    Bridge.atomicWrite(LEDGER, "return { gainScaled = true, byName = {\n" .. table.concat(parts, "\n") .. "\n} }\n")
end

-- ---- shared stat modifiers ----
-- Several features may want to change the same soldier's stats. None of them writes the stats directly:
-- each registers a fraction per stat under its own source name, and one applier (below) adds them up
-- on top of whatever the game last computed, without ever stacking.
--   Bridge.setStatMod(unit, "quirks", { att = 0.05, def = -0.03 })   -- +5% attack, -3% defence
--   Bridge.setStatMod(unit, "quirks", nil)                            -- remove this source
-- Stats: att, def, block, charge, rangedAtt, armorPierce. Applied to retinue soldiers every 3 seconds.
local STAT_FIELDS = { "att", "def", "block", "charge", "rangedAtt", "armorPierce" }
Bridge.G.statMods = Bridge.G.statMods or {}
function Bridge.setStatMod(unit, source, mods)
    if unit == nil then return end
    local ok, key = pcall(function() return unit:IsValid() and unit:GetFullName() or nil end)
    if not ok or not key then return end
    local t = Bridge.G.statMods[key]
    if not t then t = {}; Bridge.G.statMods[key] = t end
    t[source] = mods
end
function Bridge.statModTotal(key, field)
    local total = 0
    for _, mods in pairs(Bridge.G.statMods[key] or {}) do
        if type(mods) == "table" and tonumber(mods[field]) then total = total + mods[field] end
    end
    if total > 1.0 then total = 1.0 elseif total < -0.5 then total = -0.5 end   -- overall safety clamp
    return total
end

-- Apply all registered modifiers on top of whatever the game last computed for this soldier.
local function applyBonus(u, key, xp)
    Bridge.setStatMod(u, "experience", { att = Bridge.xpBonus(xp), def = Bridge.xpBonus(xp) })
    local st = Bridge.G.bonus[key]
    if not st or not st.add then st = { add = {}, wrote = {} }; Bridge.G.bonus[key] = st end
    for _, f in ipairs(STAT_FIELDS) do
        local cur = u[f]
        -- "still our own value" uses a relative tolerance: attack can be about 1.0, where 0.01 would hide a reset
        local ours = st.wrote[f] and math.abs(cur - st.wrote[f]) < 1e-4 * math.max(1, math.abs(st.wrote[f]))
        local base = ours and (cur - (st.add[f] or 0)) or cur
        st.add[f] = base * Bridge.statModTotal(key, f)
        st.wrote[f] = base + st.add[f]
        if math.abs(cur - st.wrote[f]) > 0.000001 then u[f] = st.wrote[f] end   -- written unless the value is already there (to a millionth): a wider tolerance made the base estimate drift
    end
    st.att, st.def = st.add.att, st.add.def
end
-- Experience for every living retainer from something other than a battle (a village event). It is added at
-- the next look at the retinue, in full: experience written straight onto a soldier would be taken for battle
-- experience and cut down. Returns how many retainers will get it.
function Bridge.retinueGrant(amount)
    amount = tonumber(amount) or 0
    local n = 0
    for _, u in ipairs(retinueUnits()) do
        pcall(function() if u:IsValid() and not u.dead then n = n + 1 end end)
    end
    if n > 0 and amount ~= 0 then Bridge.G.xpGrant = (tonumber(Bridge.G.xpGrant) or 0) + amount end
    return n
end
function Bridge.retinueTick()
    Bridge.G.bonus = Bridge.G.bonus or {}
    Bridge.G.deadSeen = Bridge.G.deadSeen or {}
    local led = loadLedger()
    local changed = false
    -- right after old records were brought onto the slower scale: write them out, and set the soldiers to them
    local justRescaled = Bridge.G.ledgerRescaled == true
    if justRescaled then Bridge.G.ledgerRescaled = nil; changed = true end
    -- experience handed out by a module (Bridge.retinueGrant): added in full, to the record and the man alike
    local grant = tonumber(Bridge.G.xpGrant) or 0
    Bridge.G.xpGrant = nil

    -- Explicit values from the editor win once: in the save they were written for, once that save is the loaded
    -- one. (They used to be taken by whichever game was running when the editor wrote them, and a file written
    -- while the game was shut was used up in the main menu, where there is no retinue to give it to.)
    local xpPath = Bridge.data .. "retinue_xp.lua"
    local text = Bridge.readFile(xpPath)
    local override = nil
    if text and text ~= Bridge.G.xpText then
        local held = Bridge.G.xpHeld
        if not held or held.text ~= text then
            held = { text = text }
            local chunk = load(text, "=retinue_xp", "t", {})
            if chunk then
                local ok, t = pcall(chunk)
                if ok and type(t) == "table" and type(t.byName) == "table" and next(t.byName) ~= nil then held.byName = t.byName; held.slot = tostring(t.slot or "") end
            end
            Bridge.G.xpHeld = held
        end
        if not held.byName then
            Bridge.G.xpText = text                                   -- nothing in it
        else
            local sb = Bridge.G.sb or {}
            if sb.state == "settled" and (held.slot == "" or held.slot:lower() == tostring(sb.slot or ""):lower()) then
                override = held.byName
                Bridge.G.xpText = text
                -- used: put it aside, so that a later run of the game does not hand the same values out again
                -- over whatever the retinue has earned since
                pcall(function()
                    local aside = Bridge.data .. "retinue_xp.applied.lua"
                    os.remove(aside)
                    if not os.rename(xpPath, aside) then Bridge.writeFile(xpPath, "return { byName = {} }\n") end
                end)
                Bridge.log("retinue: took the editor's experience values for " .. (held.slot ~= "" and held.slot or "the loaded game"))
            end
        end
    end

    Bridge.G.lastSeen = Bridge.G.lastSeen or {}
    local byName, present = {}, {}
    for _, u in ipairs(retinueUnits()) do
        pcall(function()
            if not u:IsValid() then return end
            local key = u:GetFullName()
            present[key] = true
            if u.dead then
                -- touch a dead unit as little as possible: use what was remembered while he lived
                local was = Bridge.G.lastSeen[key]
                if was and not Bridge.G.deadSeen[key] then
                    Bridge.G.deadSeen[key] = true
                    local list = led[was.name]
                    if list and #list > 0 then
                        -- forget the fallen man's experience (the stored value closest to his)
                        local best, bd = 1, math.huge
                        for i, v in ipairs(list) do local d = math.abs(v - was.xp); if d < bd then best, bd = i, d end end
                        table.remove(list, best); changed = true
                    end
                end
                Bridge.G.deadSeen[key] = true
                return
            end
            local name, xp = u.DisplayName:ToString(), u.combatExperience
            Bridge.G.lastSeen[key] = { name = name, xp = xp }
            byName[name] = byName[name] or {}
            table.insert(byName[name], { unit = u, key = key, xp = xp })
        end)
    end

    for name, live in pairs(byName) do
        table.sort(live, function(a, b) return a.xp > b.xp end)
        local stored = led[name] or {}
        led[name] = stored
        table.sort(stored, function(a, b) return a > b end)
        for i, m in ipairs(live) do
            local ov = override and tonumber(override[name])
            if ov then
                stored[i] = ov; m.xp = ov; m.unit.combatExperience = ov; changed = true
            elseif stored[i] == nil then
                stored[i] = m.xp; changed = true
            elseif justRescaled then
                m.xp = stored[i]; m.unit.combatExperience = stored[i]
            elseif m.xp > stored[i] + 0.001 then
                -- earned in battle: keep only GAIN_SCALE of what the game awarded and write that back
                local kept = stored[i] + (m.xp - stored[i]) * GAIN_SCALE
                stored[i] = kept; m.xp = kept; m.unit.combatExperience = kept; changed = true
            elseif m.xp < stored[i] - 0.001 then
                m.xp = stored[i]; m.unit.combatExperience = stored[i]   -- the game reset it (a load): put it back
            end
            if not ov and stored[i] < BASE_XP then
                -- a retainer the game left at 0 (loaded but never given his template): start him at the normal 5
                stored[i] = BASE_XP; m.xp = BASE_XP; m.unit.combatExperience = BASE_XP; changed = true
            end
            if grant ~= 0 and not ov then
                stored[i] = math.max(BASE_XP, stored[i] + grant); m.xp = stored[i]; m.unit.combatExperience = stored[i]; changed = true
            end
            pcall(function() applyBonus(m.unit, m.key, m.xp) end)
        end
    end
    if changed then saveLedger(led) end
    -- drop remembered state for soldiers who are no longer there (after a load every unit gets a new name)
    for _, tbl in ipairs({ Bridge.G.statMods, Bridge.G.bonus, Bridge.G.lastSeen, Bridge.G.deadSeen }) do
        for key in pairs(tbl) do if not present[key] then tbl[key] = nil end end
    end
end

function Bridge.commands.retinue()
    local list = {}
    for _, u in ipairs(retinueUnits()) do
        pcall(function()
            local st = (Bridge.G.bonus or {})[u:GetFullName()] or { att = 0, def = 0 }
            list[#list + 1] = { name = u.DisplayName:ToString(), xp = u.combatExperience, dead = u.dead and true or false,
                bonusPct = Bridge.xpBonus(u.combatExperience) * 100, att = u.att, def = u.def, attBonus = st.att, defBonus = st.def,
                melee = u.meleeTraining, archery = u.archeryTraining }   -- the GAME's own fields (the base of attack and defence), not the training plugin's count
        end)
    end
    return { level = Bridge.levelName(), units = list }
end

-- ---------------------------------------------------------------- feature modules
-- Scripts/modules.txt lists one module name per line; each is Scripts/mod_<name>.lua.
-- A module sets Bridge.mods["<name>"] = { tick = function() ... end } and may add Bridge.commands.*.
-- Modules are re-read when their text changes, so they can be updated while the game runs.
Bridge.mods = Bridge.mods or {}
Bridge.G.modText = Bridge.G.modText or {}
local function modError(name, what, err)
    local line = os.date("%H:%M:%S ") .. name .. " " .. what .. ": " .. tostring(err)
    Bridge.G.modErrors = Bridge.G.modErrors or {}
    if Bridge.G.modErrors[name .. what] ~= tostring(err) then
        Bridge.G.modErrors[name .. what] = tostring(err)
        local f = io.open(Bridge.io .. "mod_errors.txt", "a")
        if f then f:write(line .. "\n"); f:close() end
        Bridge.log(line)
    end
end
function Bridge.loadModules()
    loadBanks()                          -- the two-bank file functions, when their text has changed (see "two banks" above)
    -- the platform core first (domesday_core.lua, PLATFORM.md phase 1), so features can use `Domesday` as they load
    local coreText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_core.lua")
    if coreText and coreText ~= Bridge.G.modText["@core"] then
        Bridge.G.modText["@core"] = coreText
        local chunk, err = load(coreText, "=domesday_core", "t", _ENV)
        if not chunk then modError("core", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("core", "load", e) else Bridge.log("platform core loaded (API " .. tostring(Bridge.Domesday and Bridge.Domesday.version) .. ")") end
        end
    end
    -- then the warehouse (domesday_warehouse.lua, PLATFORM.md phase 2), which listens to the core's bus
    local whText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_warehouse.lua")
    if whText and Bridge.Domesday and whText ~= Bridge.G.modText["@warehouse"] then
        Bridge.G.modText["@warehouse"] = whText
        local chunk, err = load(whText, "=domesday_warehouse", "t", _ENV)
        if not chunk then modError("warehouse", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("warehouse", "load", e) else Bridge.log("warehouse loaded") end
        end
    end
    -- then the watchers (domesday_watch.lua, PLATFORM.md phase 4): stalls, a task census, battles
    local wtText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_watch.lua")
    if wtText and Bridge.Domesday and wtText ~= Bridge.G.modText["@watch"] then
        Bridge.G.modText["@watch"] = wtText
        local chunk, err = load(wtText, "=domesday_watch", "t", _ENV)
        if not chunk then modError("watch", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("watch", "load", e) else Bridge.log("watchers loaded") end
        end
    end
    -- then the languages (domesday_i18n.lua, 2026-12-05; research\translations.md): Domesday.t and the player's
    -- language, before the plugins so they can use them. Loaded again when its text changes, or when a reload of the
    -- core made a new Domesday table without them. A failure here only leaves the mod in English.
    local okI, eI = pcall(function()
        local i18nText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_i18n.lua")
        if i18nText and Bridge.Domesday and (i18nText ~= Bridge.G.modText["@i18n"] or Bridge.G.i18nFor ~= Bridge.Domesday) then
            Bridge.G.modText["@i18n"] = i18nText
            Bridge.G.i18nFor = Bridge.Domesday
            local chunk, err = load(i18nText, "=domesday_i18n", "t", _ENV)
            if not chunk then modError("i18n", "syntax", err)
            else
                local ok, e = pcall(chunk)
                if not ok then modError("i18n", "load", e) else Bridge.log("languages loaded (" .. tostring(Bridge.Domesday.lang and Bridge.Domesday.lang()) .. ")") end
            end
        end
    end)
    if not okI then pcall(modError, "i18n", "load", eI) end
    -- then the plugin loader (domesday_plugins.lua, PLATFORM.md phase 3); the plugins themselves come after the features
    local plText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_plugins.lua")
    if plText and Bridge.Domesday and plText ~= Bridge.G.modText["@plugins"] then
        Bridge.G.modText["@plugins"] = plText
        local chunk, err = load(plText, "=domesday_plugins", "t", _ENV)
        if not chunk then modError("plugins", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("plugins", "load", e) else Bridge.log("plugin loader loaded") end
        end
    end
    -- the Mods page on the game's menu (domesday_modsmenu.lua, 2026-12-05)
    local mmText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_modsmenu.lua")
    if mmText and Bridge.Plugins and mmText ~= Bridge.G.modText["@modsmenu"] then
        Bridge.G.modText["@modsmenu"] = mmText
        local chunk, err = load(mmText, "=domesday_modsmenu", "t", _ENV)
        if not chunk then modError("modsmenu", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("modsmenu", "load", e) else Bridge.log("mods menu loaded") end
        end
    end
    -- the Mods tab in the game's Settings screen (domesday_settingsmenu.lua, 2026-12-05; research\settings_menu.md)
    local smText = Bridge.readFile(Bridge.dir .. "Scripts/domesday_settingsmenu.lua")
    if smText and Bridge.Plugins and smText ~= Bridge.G.modText["@settingsmenu"] then
        Bridge.G.modText["@settingsmenu"] = smText
        local chunk, err = load(smText, "=domesday_settingsmenu", "t", _ENV)
        if not chunk then modError("settingsmenu", "syntax", err)
        else
            local ok, e = pcall(chunk)
            if not ok then modError("settingsmenu", "load", e) else Bridge.log("settings menu loaded") end
        end
    end
    local list = Bridge.readFile(Bridge.dir .. "Scripts/modules.txt") or ""
    for name in list:gmatch("[%w_]+") do
        local text = Bridge.readFile(Bridge.dir .. "Scripts/mod_" .. name .. ".lua")
        if text and text ~= Bridge.G.modText[name] then
            Bridge.G.modText[name] = text
            local chunk, err = load(text, "=mod_" .. name, "t", _ENV)
            if not chunk then modError(name, "syntax", err)
            else
                local ok, e = pcall(chunk)
                if not ok then modError(name, "load", e) else Bridge.log("module " .. name .. " loaded") end
            end
        end
    end
    -- other people's plugins (plugins/plugins.txt), each guarded on its own
    if Bridge.Plugins and Bridge.Plugins.scan then
        local ok, e = pcall(Bridge.Plugins.scan)
        if not ok then modError("plugins", "scan", e) end
    end
end

-- ---------------------------------------------------------------- records that follow the save
-- Everything the mod remembers (experience ledgers, service records, chosen skills, own fields ...) lives in
-- files under data/. The game knows nothing about them, so on their own they would be the same whichever
-- save is loaded: an older save would keep the newest experience, and a new town would inherit the old one's.
--
-- This part makes them behave as if they were inside the save file:
--   * when the game writes a save (any slot, autosave included) a copy of every record file is stored as
--     data/saves/<slot>.lua, together with a stamp: the map, the game day and who lives in the town;
--   * when a game is loaded, the copy for that slot is put back, provided its stamp matches the loaded game;
--   * a save the mod has no copy for (made before this existed, or written by the Domesday editor) gets the
--     nearest copy that belongs to the same town; a town the mod has never seen starts with no records;
--   * what was in use before a load is parked first (data/saves/parked_N.lua; the last six are kept), so a
--     wrong match can be put right by hand.
-- A module takes part by adding   records = { files = { "x.lua" }, flush = fn, reload = fn }   to its
-- Bridge.mods entry: flush writes what is still only in memory, reload forgets what was read from the files.
-- While a newly loaded game is being matched, no module ticks.
local SB_DIR = Bridge.data .. "saves/"
local SB_INDEX = SB_DIR .. "index.lua"
local SB_LIVE = SB_DIR .. "live.lua"          -- the stamp of the records in use
local SB_LOG = SB_DIR .. "log.txt"
local SB_LEGACY = SB_DIR .. "legacy.lua"      -- everything the mod knew on the day records began to follow the save
local SB_CORE_FILES = { "retinue_ledger.lua" }
local SB_PARKED = 6                           -- parked copies kept, oldest replaced first
local SB_FIT = 0.4                            -- share of the smaller town's people that must be in both to count as the same town
local SB_DAY_SLACK = 1                        -- game days a loaded game may differ from its copy's stamp
Bridge.G.sb = Bridge.G.sb or {}
local SB = Bridge.G.sb

local sbValid = valid
local function sbLog(text)
    local f = io.open(SB_LOG, "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S ") .. tostring(text) .. "\n"); f:close() end
    Bridge.log("records: " .. tostring(text))
end
local function sbFileCount(n) return n .. (n == 1 and " record file" or " record files") end
-- (what is written here is a list, or a table with text keys, never both: Bridge.ser writes it as the old copy did)
local sbSer = Bridge.ser
local function sbLoad(path)
    local text = Bridge.readFile(path)
    if not text then return nil end
    local chunk = load(text, "=records", "t", {})
    if not chunk then return nil end
    local ok, t = pcall(chunk)
    return (ok and type(t) == "table") and t or nil
end
local function sbId(slot)
    local id = tostring(slot or ""):gsub("[^%w_%-]", "_")
    if id == "" or id:match("^parked_%d+$") or id == "index" or id == "live" or id == "legacy" then return nil end
    return id
end
-- every record file, by name: the core's own and whatever the modules declare
local function sbFiles()
    local list, seen = {}, {}
    local function add(n)
        if type(n) == "string" and n:match("^[%w_%.%-]+$") and not seen[n] then seen[n] = true; list[#list + 1] = n end
    end
    for _, n in ipairs(SB_CORE_FILES) do add(n) end
    for _, mod in pairs(Bridge.mods or {}) do
        if type(mod) == "table" and type(mod.records) == "table" and type(mod.records.files) == "table" then
            for _, n in ipairs(mod.records.files) do add(n) end
        end
    end
    table.sort(list)
    return list
end
-- where and when the game is, and who is in it (looked up fresh; nothing is kept)
local function sbStamp()
    local st = { level = Bridge.levelName(), at = os.time() }
    pcall(function()
        local tc = FindFirstOf("TemporalComponent")
        if sbValid(tc) then st.daysTotal = tonumber(tc.daysTotal); st.day = tonumber(tc.day); st.year = tonumber(tc.Year) end
    end)
    -- a person is "family number | name": both are in the save. (The unit's own number is not: it changes with every load.)
    -- (Everybody is gathered and put in order before the list is cut to 800: cut first, a big town's two stamps
    -- held whichever 800 the game happened to list first, and could share too few to pass for one town.)
    local people, seen = {}, {}
    pcall(function()
        for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
            if #people >= 6000 then break end
            pcall(function()
                if u:IsValid() then
                    local name = u.DisplayName:ToString()
                    local k = tostring(u.workerFamilyID) .. "|" .. name
                    if name ~= "" and not seen[k] then seen[k] = true; people[#people + 1] = k end   -- bandits and the like have no name
                end
            end)
        end
    end)
    table.sort(people)
    for i = #people, 801, -1 do people[i] = nil end
    st.people = people
    st.v = 2                                  -- how people are written; stamps written another way cannot be compared
    return st
end
-- share of the smaller town's people that is in both stamps, and how many people that is; nil when that cannot be told
local function sbFit(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or a.v ~= b.v then return nil end
    local pa, pb = a.people, b.people
    if type(pa) ~= "table" or type(pb) ~= "table" or #pa == 0 or #pb == 0 then return nil end
    local set, hit = {}, 0
    for _, k in ipairs(pa) do set[k] = true end
    for _, k in ipairs(pb) do if set[k] then hit = hit + 1 end end
    return hit / math.min(#pa, #pb), hit
end
local function sbIndex()
    local t = sbLoad(SB_INDEX) or {}
    t.saves = type(t.saves) == "table" and t.saves or {}
    t.parked = tonumber(t.parked) or 0
    return t
end
local function sbWriteIndex(ix)
    Bridge.atomicWrite(SB_INDEX, "return " .. sbSer({ saves = ix.saves, parked = ix.parked, legacy = ix.legacy == true }) .. "\n")
end
-- the game's save folder, or nil when it cannot be found
local function sbSaveFolder()
    local base = os.getenv and os.getenv("LOCALAPPDATA")
    if not base then return nil end
    local dir = base .. "\\ManorLords\\Saved\\SaveGames\\"
    local probe = io.open(dir .. "rtsSettings.sav", "rb")              -- only when this really is the save folder
    if not probe then return nil end
    probe:close()
    return dir
end
local function sbFileSize(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local n = f:seek("end")
    f:close()
    return n
end
local function sbWriteLive(stamp)
    Bridge.atomicWrite(SB_LIVE, "return " .. sbSer(stamp) .. "\n")
end
-- the record files as they are on disk now, as one copy
local function sbWriteSnapshot(id, stamp, why)
    local files, parts = sbFiles(), {}
    for _, n in ipairs(files) do
        local text = Bridge.readFile(Bridge.data .. n)
        if text then parts[#parts + 1] = string.format("  [%q] = %q,", n, text) end
    end
    local body = "return {\n stamp = " .. sbSer(stamp) .. ",\n why = " .. sbSer(why or "") .. ",\n known = " .. sbSer(files) ..
        ",\n files = {\n" .. table.concat(parts, "\n") .. "\n }\n}\n"
    return Bridge.atomicWrite(SB_DIR .. id .. ".lua", body), #parts
end
local function sbFlush()
    for name, mod in pairs(Bridge.mods or {}) do
        if type(mod) == "table" and type(mod.records) == "table" and type(mod.records.flush) == "function" then
            local ok, e = pcall(mod.records.flush)
            if not ok then modError(name, "records flush", e) end
        end
    end
end
local function sbReload()
    Bridge.G.ledger = nil; Bridge.G.ledgerRescaled = nil      -- the core's own retinue ledger is read again
    for name, mod in pairs(Bridge.mods or {}) do
        if type(mod) == "table" and type(mod.records) == "table" and type(mod.records.reload) == "function" then
            local ok, e = pcall(mod.records.reload)
            if not ok then modError(name, "records reload", e) end
        end
    end
end
-- is what is on disk now exactly this copy?
local function sbSameAsLive(snap)
    for _, name in ipairs(sbFiles()) do
        local live, kept = Bridge.readFile(Bridge.data .. name), snap and type(snap.files) == "table" and snap.files[name] or nil
        if live ~= kept then return false end
    end
    return true
end
-- put a copy in place of the record files (snap nil: no records at all), then have everybody read them again
local function sbApply(snap, liveFits)
    local known = {}
    if snap and type(snap.known) == "table" then for _, k in ipairs(snap.known) do known[k] = true end end
    local put, removed = 0, 0
    for _, name in ipairs(sbFiles()) do
        local path = Bridge.data .. name
        local text = snap and type(snap.files) == "table" and snap.files[name] or nil
        if type(text) == "string" then
            Bridge.atomicWrite(path, text); put = put + 1
        elseif not snap or known[name] or not liveFits then
            -- the copy had no such records. (A file the copy never knew about, from a feature added later,
            -- is left alone when the records in use belong to this town anyway.)
            if Bridge.readFile(path) then os.remove(path); removed = removed + 1 end
        end
    end
    sbReload()
    return put, removed
end
-- Once, on the day records begin to follow the save: keep everything the mod knows now as the records of
-- every save that already exists. Those saves were made without a copy of their own; until now they all
-- shared these same records, so that is what they get when they are loaded (as long as the save file is
-- still the same one: its size is remembered).
local function sbMakeLegacy(ix)
    if Bridge.readFile(SB_LEGACY) then
        -- it was made on an earlier day and only the index's note of it is gone (a lost or damaged index.lua):
        -- never make it again, for that would replace what the mod knew then with the records of today's town
        ix.legacy = true
        sbWriteIndex(ix)
        return true, 0
    end
    local slots, dir = {}, sbSaveFolder()
    if dir then
        local names = { "autosave", "quicksave" }
        for i = 0, 199 do names[#names + 1] = "saveGame_" .. i end
        for _, n in ipairs(names) do
            if not ix.saves[n] then
                local size = sbFileSize(dir .. n .. ".sav")
                if size then slots[n] = size end
            end
        end
    end
    sbFlush()
    local count = 0
    for _ in pairs(slots) do count = count + 1 end
    local ok, n = sbWriteSnapshot("legacy", { level = "any", at = os.time(), people = {}, slots = slots }, "everything the mod knew before records followed the save")
    if ok then
        ix.legacy = true
        sbWriteIndex(ix)
        sbLog("kept the records as they are now for the " .. count .. (count == 1 and " save" or " saves") .. " made before today (" .. sbFileCount(n) .. ")")
    end
    return ok, count
end

-- Which game this is: the player's own pawn, by its full name. It is made anew by every load, and it is still
-- there while the player walks around as a villager, so it is looked up by its kind and not through the
-- controller. nil when there is no game. (Looked up fresh every time; only the name is kept.)
local function sbWorldKey()
    local key = nil
    pcall(function()
        local pawn = FindFirstOf("MyPawnCPP_BP3_C")
        if not sbValid(pawn) then return end
        local n = pawn:GetFullName()
        if n and n:find("PersistentLevel", 1, true) then key = n end
    end)
    return key
end

-- the game is writing a save: store the records beside it. Called from inside the game's own save function.
local function sbSave(slot, saveName)
    local id = sbId(slot)
    if not id then return end
    -- The records in use must be this game's own. They are not before the first game of this run has been
    -- matched, and not while a newly loaded game still waits for its records (the game that is saving is then
    -- not the one last matched): until then the files, and what the modules remember, belong to the game
    -- before, and a copy made now would tie them to the wrong save.
    if SB.worldKey == nil or sbWorldKey() ~= SB.worldKey then
        sbLog("save to " .. tostring(slot) .. " not recorded: the loaded game was still being matched")
        SB.lastSave = { save = tostring(slot), ok = false, why = "the loaded game was still being matched to its records" }
        return
    end
    sbFlush()
    local stamp = sbStamp()
    stamp.slot, stamp.name = tostring(slot), tostring(saveName or "")
    local ok, n = sbWriteSnapshot(id, stamp, "saved")
    if not ok then sbLog("could not store records for " .. id); SB.lastSave = { save = tostring(slot), ok = false }; return end
    local ix = sbIndex()
    ix.saves[id] = { slot = stamp.slot, name = stamp.name, level = stamp.level, daysTotal = stamp.daysTotal or -1, day = stamp.day or 0, year = stamp.year or 0, at = stamp.at, people = #stamp.people }
    sbWriteIndex(ix)
    sbWriteLive(stamp)
    SB.savesSeen = (SB.savesSeen or 0) + 1
    SB.lastSave = { save = stamp.slot, name = stamp.name, gameDay = stamp.daysTotal, files = n, people = #stamp.people, at = os.date("%H:%M:%S", stamp.at), ok = true }
    sbLog("saved " .. id .. ": " .. sbFileCount(n) .. " stored, game day " .. tostring(stamp.daysTotal) .. ", " .. #stamp.people .. " people")
    -- on the platform: the save, on the bus (the warehouse marks where its timeline stood; PLATFORM.md phase 2)
    if Bridge.Domesday and Bridge.Domesday.emit then
        pcall(Bridge.Domesday.emit, "game.saved", { slot = stamp.slot, name = stamp.name, level = stamp.level, daysTotal = stamp.daysTotal, people = #stamp.people })
    end
end
-- what the save hook calls. It runs inside the game's own save, so it never throws; a failure is written down.
function Bridge.sbOnSave(slot, saveName)
    local ok, e = pcall(sbSave, slot, saveName)
    if not ok then
        pcall(sbLog, "could not store records for " .. tostring(slot) .. ": " .. tostring(e))
        SB.lastSave = { save = tostring(slot), ok = false, why = tostring(e) }
    end
end

local SB_HOW = {
    exact = "the record stored when this save was written",
    nearest = "no record for this save: the nearest one of the same town was used",
    kept = "no record for this save: the records in use belong to this town and were kept",
    empty = "a town the mod has no records for: started with none",
    legacy = "a save from before records followed the save: it got everything the mod knew then",
    adopted = "first run: the records in use were taken as this town's",
}
-- a game has just been loaded (or started): decide which records belong to it and put them in place
local function sbResolve(worldKey)
    local now = sbStamp()
    local slot = ""
    pcall(function() local gi = FindFirstOf("GameInstance"); if sbValid(gi) then slot = gi.savefileToLoad:ToString() end end)
    if type(slot) ~= "string" then slot = "" end
    local id = sbId(slot)
    local ix = sbIndex()
    local live = sbLoad(SB_LIVE)
    local firstDay = (now.daysTotal or 0) <= 1
    -- what the loaded game is called in the log and on the editor's Mod page
    local what = slot ~= "" and slot or (firstDay and "a new game" or "a game with no save name")
    local d = { save = slot, loaded = what, gameDay = now.daysTotal, level = now.level, people = #now.people, at = os.date("%H:%M:%S") }

    -- forget copies whose save file the player has deleted
    pcall(function()
        local dir = sbSaveFolder()
        if not dir then return end
        local gone = {}
        for sid, s in pairs(ix.saves) do
            -- only when the file is really not there (error 2, "no such file"): one that is there but cannot be
            -- opened this moment (still being written, held by a backup or cloud tool) keeps its records
            local f, _, code = io.open(dir .. tostring(s.slot or sid) .. ".sav", "rb")
            if f then f:close() elseif code == 2 then gone[#gone + 1] = sid end
        end
        for _, sid in ipairs(gone) do os.remove(SB_DIR .. sid .. ".lua"); ix.saves[sid] = nil; sbLog("forgot the records of deleted save " .. sid) end
        if #gone > 0 then sbWriteIndex(ix) end
    end)

    local how, chosen, chosenId = nil, nil, nil
    if slot == "" and firstDay then
        -- a new game: there is no save behind it (seen 2026-11-30: new games arrive with an empty save name and
        -- game day 0). It starts with no records whoever its first settlers happen to be.
        how = "empty"
    elseif live == nil and next(ix.saves) == nil and ix.parked == 0 then
        how = "adopted"
    else
        -- 1. the copy stored when this very save was written
        local snap = id and sbLoad(SB_DIR .. id .. ".lua") or nil
        if snap and type(snap.stamp) == "table" then
            local s = snap.stamp
            local fit = sbFit(s, now)
            if s.level == now.level and tonumber(s.daysTotal) and now.daysTotal and math.abs(s.daysTotal - now.daysTotal) <= SB_DAY_SLACK and (fit == nil or fit >= SB_FIT) then
                how, chosen, chosenId = "exact", snap, id
                d.fit = fit
            else
                d.slotRecordRejected = "map " .. tostring(s.level) .. ", game day " .. tostring(s.daysTotal) .. ", people in common " .. (fit and string.format("%.0f%%", fit * 100) or "unknown")
            end
        end
        -- 2. otherwise the nearest copy of the same town: the latest one not after the loaded day, else the earliest one
        --    (not on a game's first day: a new game can carry the name of the save loaded before it, and on one
        --    map every new game begins with the same settlers, so an older town's copy would pass for this
        --    town's. Seen 2026-11-30 16:53 in log.txt: a new game took an older town's records as "nearest".)
        if not chosen and firstDay then
            how = "empty"
        elseif not chosen then
            local best = nil
            local function consider(cid, stamp, load)
                if type(stamp) ~= "table" or stamp.level ~= now.level then return end
                local fit, shared = sbFit(stamp, now)
                if not fit or fit < SB_FIT then return end
                local day = tonumber(stamp.daysTotal) or -1
                -- Two towns begun on the same map share their first settlers, so a few shared names prove little.
                -- A copy counts as this town's only with 30 people in common, or when it is from within a month
                -- of the loaded day (a save written by the editor has no copy of its own, and is of the same day
                -- as the save it was made from).
                if (shared or 0) < 30 and (now.daysTotal == nil or day < 0 or math.abs(day - now.daysTotal) > 30) then return end
                local past = now.daysTotal == nil or day <= now.daysTotal + SB_DAY_SLACK
                local c = { id = cid, load = load, fit = fit, day = day, group = past and 1 or 2, value = past and day or -day, at = tonumber(stamp.at) or 0 }
                if not best or c.group < best.group or (c.group == best.group and (c.value > best.value or (c.value == best.value and c.at > best.at))) then best = c end
            end
            for sid in pairs(ix.saves) do
                local s = sbLoad(SB_DIR .. sid .. ".lua")
                if s then consider(sid, s.stamp, s) end
            end
            for i = 1, SB_PARKED do
                local s = sbLoad(SB_DIR .. "parked_" .. i .. ".lua")
                if s then consider("parked_" .. i, s.stamp, s) end
            end
            if live then consider("live", live, nil) end
            if best and best.id == "live" then how = "kept"; d.fit = best.fit
            elseif best then how, chosen, chosenId = "nearest", best.load, best.id; d.fit = best.fit; d.usedRecordOf = best.id; d.usedRecordGameDay = best.day
            else how = "empty" end
        end
        -- 3. a save that was already there on the day records began to follow the save, and is still the same file
        --    (not on a game's first day: a new game can carry the name of the save loaded before it)
        if how == "empty" and ix.legacy and id and not firstDay then
            local leg = sbLoad(SB_LEGACY)
            local size = leg and type(leg.stamp) == "table" and type(leg.stamp.slots) == "table" and leg.stamp.slots[slot] or nil
            local dir = size and sbSaveFolder() or nil
            if dir and sbFileSize(dir .. slot .. ".sav") == size then how, chosen, chosenId = "legacy", leg, "legacy" end
        end
    end

    if how == "exact" or how == "nearest" or how == "empty" or how == "legacy" then
        if not sbSameAsLive(chosen) then
            -- park what was in use, unless there is nothing there to keep
            local any = false
            for _, name in ipairs(sbFiles()) do if Bridge.readFile(Bridge.data .. name) then any = true; break end end
            if any then
                sbFlush()
                ix.parked = (ix.parked % SB_PARKED) + 1
                sbWriteSnapshot("parked_" .. ix.parked, live or { level = "unknown", people = {}, at = os.time() }, "in use before " .. what .. " was loaded")
                sbWriteIndex(ix)
                d.parkedAs = "parked_" .. ix.parked
            end
            local liveFits = live ~= nil and live.level == now.level and (sbFit(live, now) or 0) >= SB_FIT
            d.filesPut, d.filesRemoved = sbApply(chosen, liveFits)
        else
            sbReload()          -- same content, but whatever is in memory may be from another game
            d.filesPut, d.filesRemoved = 0, 0
        end
    else
        -- the records in use stay: write out what is only in memory, then have everybody start clean in the
        -- loaded game (what a module remembers about units and buildings is from the game before)
        sbFlush()
        sbReload()
    end
    now.slot = slot
    sbWriteLive(now)
    d.how, d.recordsCameFrom = how, SB_HOW[how]
    SB.worldKey, SB.slot, SB.lastLoad = worldKey, slot, d
    SB.loadsSeen = (SB.loadsSeen or 0) + 1
    sbLog("loaded " .. what .. " (" .. tostring(now.level) .. ", game day " .. tostring(now.daysTotal) .. ", " .. #now.people .. " people): " .. how ..
        (chosenId and (" from " .. chosenId) or "") .. (d.fit and string.format(", people in common %.0f%%", d.fit * 100) or "") ..
        (d.parkedAs and (", previous records parked as " .. d.parkedAs) or ""))
    -- on the platform: the load, on the bus (the warehouse continues or branches the save's timeline)
    if Bridge.Domesday and Bridge.Domesday.emit then
        pcall(Bridge.Domesday.emit, "game.loaded", { slot = slot and tostring(slot) or nil, level = now.level, daysTotal = now.daysTotal, how = how, people = #now.people })
    end
end

-- every tick, before anything else: false while a newly loaded game is still being matched (nobody may tick)
local function sbTick()
    if not SB.hooked and not SB.hookError then
        local ok, e = pcall(function()
            RegisterHook("/Script/ManorLords.PawnCPP:requestSaveFile", function(self, slotName, saveName)
                pcall(function()                              -- nothing in a hook may ever throw into the game
                    local slot, name = slotName:get():ToString(), ""
                    pcall(function() name = saveName:get():ToString() end)
                    if Bridge.sbOnSave then Bridge.sbOnSave(slot, name) end
                end)
            end)
        end)
        if ok then SB.hooked = true else SB.hookError = tostring(e) end
    end
    if not SB.dirOk then                                      -- the folder for the copies: make it if it is not there (once)
        if Bridge.writeFile(SB_DIR .. "write_test.tmp", "x") then os.remove(SB_DIR .. "write_test.tmp"); SB.dirOk = true
        elseif not SB.dirTried then
            SB.dirTried = true
            local dir = SB_DIR:gsub("/", "\\"):gsub("\\$", "")
            pcall(function() os.execute('mkdir "' .. dir .. '"') end)
        end
    end
    local key = sbWorldKey()                                  -- which game this is (the player's own pawn)
    if not key then SB.state = "not in a game"; SB.pending = nil; return true end
    if key == SB.worldKey then
        SB.state = "settled"
        SB.pending = nil
        SB.ticks = (SB.ticks or 0) + 1
        if SB.ticks % 100 == 0 then                           -- every five minutes: keep the stamp of the records in use fresh
            pcall(function() local st = sbStamp(); st.slot = SB.slot; if #st.people > 0 then sbWriteLive(st) end end)
        end
        if not SB.legacyChecked then                          -- once, as soon as the modules that keep records are loaded
            local any = false
            for _, mod in pairs(Bridge.mods or {}) do if type(mod) == "table" and type(mod.records) == "table" then any = true; break end end
            if any then
                SB.legacyChecked = true
                pcall(function() local ix = sbIndex(); if not ix.legacy then sbMakeLegacy(ix) end end)
            end
        end
        return true
    end
    -- the main menu has a scene of its own: never a game to match
    local okl, level = pcall(Bridge.levelName)
    if okl and type(level) == "string" and level:lower():find("menu", 1, true) then SB.state = "in the menu"; SB.pending = nil; return true end
    -- a different game than last tick: wait until its people are there and their number has stopped changing
    local count, clock = 0, false
    pcall(function() count = #(FindAllOf("VAMP_DefaultUnit_C") or {}) end)
    pcall(function() clock = sbValid(FindFirstOf("TemporalComponent")) end)
    local p = SB.pending
    if not p or p.key ~= key then
        SB.pending = { key = key, count = count, tries = 0 }
        SB.state = "matching the loaded game to its records"
        return false
    end
    p.tries = p.tries + 1
    if (count == 0 or not clock) and p.tries > 100 then
        -- five minutes and still no people or no calendar: this is no game that can be matched. The records in
        -- use stay and everything runs on, instead of standing still for the rest of the session.
        SB.pending = nil
        SB.worldKey = key
        SB.slot, SB.lastLoad = nil, nil
        SB.loadProblem = "the loaded game showed no people or no calendar for five minutes, so the records in use were kept"
        pcall(sbLog, "gave up matching a loaded game without people or calendar; the records in use were kept")
        SB.state = "settled"
        return true
    end
    if count == 0 or not clock then p.count = count; SB.state = "waiting for the loaded game to finish loading"; return false end   -- a world without people is never matched
    if count ~= p.count and p.tries < 10 then p.count = count; SB.state = "matching the loaded game to its records"; return false end
    SB.pending = nil
    local ok, e = pcall(sbResolve, key)
    if not ok then
        modError("records", "match", e)
        SB.worldKey = key                                     -- do not try again every tick; the records in use stay
        SB.slot, SB.lastLoad = nil, nil                       -- what was known about the game before says nothing about this one
        SB.loadProblem = "the loaded game could not be matched to its records, so the records in use were kept (" .. tostring(e) .. ")"
        pcall(sbLog, "could not match the loaded game, the records in use were kept: " .. tostring(e))
    else
        SB.loadProblem = nil
    end
    SB.state = "settled"
    return true
end

function Bridge.commands.records_status()
    local ix = sbIndex()
    local saves = {}
    for id, s in pairs(ix.saves) do
        saves[#saves + 1] = { save = s.slot or id, name = s.name or "", level = s.level, gameDay = s.daysTotal, people = s.people, stored = os.date("%Y-%m-%d %H:%M:%S", tonumber(s.at) or 0), at = tonumber(s.at) or 0 }
    end
    table.sort(saves, function(a, b) return a.at > b.at end)
    for _, s in ipairs(saves) do s.at = nil end
    local with, without = {}, {}
    for name, mod in pairs(Bridge.mods or {}) do
        if type(mod) == "table" then
            if type(mod.records) == "table" then with[#with + 1] = name else without[#without + 1] = name end
        end
    end
    table.sort(with); table.sort(without)
    return {
        feature = "records", watchingSaves = SB.hooked == true, hookError = SB.hookError or "none", state = SB.state or "starting",
        loadProblem = SB.loadProblem or "none",
        -- the save that was loaded; a game with no save behind it is named by what it is ("a new game")
        loadedSave = (SB.slot ~= nil and SB.slot ~= "") and SB.slot or (SB.lastLoad and SB.lastLoad.loaded) or "",
        recordsCameFrom = SB.lastLoad and SB.lastLoad.recordsCameFrom or "not decided yet",
        lastLoad = SB.lastLoad or "none", lastSave = SB.lastSave or "none",
        savesSeenThisRun = SB.savesSeen or 0, loadsSeenThisRun = SB.loadsSeen or 0,
        savesWithRecords = saves, parkedCopies = math.min(ix.parked, SB_PARKED), recordFiles = sbFiles(),
        olderSavesCovered = ix.legacy == true,
        featuresWithRecords = with, featuresWithoutRecords = without,
    }
end
-- for tests from the editor's console: the working parts by name
Bridge.sb = { stamp = sbStamp, fit = sbFit, files = sbFiles, load = sbLoad, index = sbIndex, snapshot = sbWriteSnapshot, apply = sbApply,
    sameAsLive = sbSameAsLive, resolve = sbResolve, flush = sbFlush, reload = sbReload, dir = SB_DIR,
    touch = function() local st = sbStamp(); st.slot = SB.slot; sbWriteLive(st); return st end }

-- ---------------------------------------------------------------- game updates: switched-off and paused features
-- Scripts/compat.lua holds a contract per feature: the classes, fields, functions, data-table rows and enum
-- numbers it relies on. Each contract is checked (reads only) once per game run, and again after another game
-- is loaded for the parts the game had not loaded before. A feature whose needs are gone is not ticked and is
-- reported "switched off" with the reason (compat_status, the editor's Mod page, io/compat_log.txt), unless the
-- player set compat.FORCE_ON_<feature> = true. A feature whose tick fails 5 times in a row is paused until its
-- file changes, another game is loaded, or compat_resume is called. A hook body can ask Bridge.featureOn(name).
-- The game's version is recorded in data/game_version.lua; a change is logged.
Bridge.G.compat = Bridge.G.compat or { results = {}, paused = {}, fails = {}, said = {} }
local CP = Bridge.G.compat
local COMPAT_LOG = Bridge.io .. "compat_log.txt"
local VERSION_FILE = Bridge.data .. "game_version.lua"
local PAUSE_AFTER = 5            -- tick errors in a row before a feature is paused
local CHECK_BUDGET = 0.010       -- seconds of checking per 3-second pass; features not checked yet wait for the next pass
local STARVE_S = 20              -- ... but never longer than this (then checked out of turn)
local STALL_S = 30               -- a feature that should tick and has not for this long is named (the watchdog)
local RECHECK_PENDING = 60       -- seconds between looks at parts the game had not loaded yet
CP.paused.retinue, CP.fails.retinue = nil, nil   -- the core's own retinue tick gets another chance with every new commands.lua

local function compatLog(text)
    local line = os.date("%Y-%m-%d %H:%M:%S ") .. text
    local f = io.open(COMPAT_LOG, "a")
    if f then f:write(line .. "\n"); f:close() end
    Bridge.log("compat: " .. text)
end
-- compat.lua, read again when its text changes (then every feature is checked again)
local function compatLib()
    local text = Bridge.readFile(Bridge.dir .. "Scripts/compat.lua")
    if text and text ~= CP.text then
        CP.text = text
        local chunk, err = load(text, "=compat.lua", "t", _ENV)
        local ok, lib = false, err
        if chunk then ok, lib = pcall(chunk) end
        if ok and type(lib) == "table" and type(lib.check) == "function" and type(lib.contracts) == "table" then
            Bridge.compat = lib
            CP.results, CP.loadError = {}, nil
        else
            CP.loadError = tostring(lib)              -- the previous contracts (or none) stay; nothing is switched off for this
            modError("compat", "load", lib)
        end
    end
    return Bridge.compat
end
local function compatSettings(lib)
    local defaults = { CHECKS_ON = true }
    for name, c in pairs(lib.contracts) do
        if type(c) == "table" and not c.reportOnly and type(name) == "string" and name:match("^[%a_][%w_]*$") then defaults["FORCE_ON_" .. name] = false end
    end
    return Bridge.applySettings("compat", defaults)
end
-- the game's version: recorded once per game run; a change from the last run is logged and reported
local function compatVersion(lib)
    if CP.version or type(lib.gameVersion) ~= "function" then return end
    local ok, v = pcall(lib.gameVersion, Bridge.dir)
    if not ok or type(v) ~= "table" or type(v.text) ~= "string" then CP.version = { text = "unknown" }; return end
    CP.version = v
    local old = nil
    local text = Bridge.readFile(VERSION_FILE)
    if text then
        local chunk = load(text, "=game_version", "t", {})
        if chunk then local okc, t = pcall(chunk); if okc and type(t) == "table" then old = t end end
    end
    local now = os.date("%Y-%m-%d %H:%M:%S")
    local rec = { text = v.text, since = now, previous = nil, changedAt = nil }
    if old and old.text == v.text then
        rec.since, rec.previous, rec.changedAt = old.since or now, old.previous, old.changedAt
    elseif old and type(old.text) == "string" then
        rec.previous, rec.changedAt = old.text, now
        compatLog("the game was updated: " .. old.text .. "  ->  " .. v.text .. ". Every feature is checked against it.")
    else
        compatLog("game version first recorded: " .. v.text)
    end
    CP.versionRecord = rec
    if not old or old.text ~= v.text then
        local q = function(s) return s and string.format("%q", s) or "nil" end
        Bridge.atomicWrite(VERSION_FILE, "-- the game's version as the mod last saw it (written by commands.lua)\nreturn { text = " .. q(rec.text) ..
            ", since = " .. q(rec.since) .. ", previous = " .. q(rec.previous) .. ", changedAt = " .. q(rec.changedAt) .. " }\n")
    end
end
local function compatReason(r)
    local m = r.missing or {}
    if #m == 0 then return nil end
    return "the game changed: " .. m[1] .. (#m > 1 and (" (and " .. (#m - 1) .. " more)") or "")
end
-- may this feature tick now? (checks its contract when that is due and the pass has time left for it)
local function compatGate(name, ctx)
    local world = ctx.world
    local p = CP.paused[name]
    if p then
        local why = nil
        if p.text ~= Bridge.G.modText[name] then why = "its file changed" elseif p.world ~= world then why = "another game was loaded" end
        if not why then return false end
        CP.paused[name], CP.fails[name] = nil, nil
        compatLog(name .. " resumed: " .. why)
    end
    local lib = ctx.lib
    if not lib or ctx.settings.CHECKS_ON == false then return true end
    local contract = lib.contracts[name]
    if type(contract) ~= "table" then return true end
    local r = CP.results[name]
    local due = not r
        or (r.world ~= world and (#r.pending > 0 or #r.errors > 0))
        or (#r.pending > 0 and os.time() - (r.at or 0) >= RECHECK_PENDING)
    -- the budget counts only the time spent checking, not the features' own ticks before this one: counted from
    -- the start of the pass, the ticks of the first features in the list (~22 ms) used it all up every pass after a
    -- restart, and weather, villager, workshop_expertise and four more were never checked, so never ticked
    -- (2026-12-01 12:04)
    -- Guard: a feature never waits more than STARVE_S for its check. If the budget keeps running out before its turn,
    -- it is checked out of turn (one such per pass) and the log says so.
    CP.waiting = CP.waiting or {}
    if not r then CP.waiting[name] = CP.waiting[name] or os.time() else CP.waiting[name] = nil end
    local starving = not r and os.time() - CP.waiting[name] >= STARVE_S and not ctx.forcedOne
    if due and ((ctx.spent or 0) < CHECK_BUDGET or starving) then
        if starving and (ctx.spent or 0) >= CHECK_BUDGET then
            ctx.forcedOne = true
            compatLog(name .. " waited " .. (os.time() - CP.waiting[name]) .. " s for its check; checked out of turn (the check budget kept running out)")
        end
        local t0 = os.clock()
        ctx.pass = ctx.pass or (type(lib.newPass) == "function" and lib.newPass() or nil)
        local ok, res = pcall(lib.check, contract, ctx.pass)
        ctx.spent = (ctx.spent or 0) + (os.clock() - t0)
        if not ok or type(res) ~= "table" then
            res = { ok = true, missing = {}, warnings = {}, pending = {}, errors = { "the check itself failed: " .. tostring(res) } }
        end
        res.at, res.when, res.world = os.time(), os.date("%H:%M:%S"), world
        CP.results[name] = res
        r = res
        local forced = ctx.settings["FORCE_ON_" .. name] == true
        local said = (res.ok and "ok" or "off") .. (forced and " forced" or "") .. "|" .. table.concat(res.missing, ";") .. "|" .. table.concat(res.warnings, ";") .. "|" .. table.concat(res.errors, ";")
        if CP.said[name] ~= said then
            CP.said[name] = said
            if not res.ok then compatLog(name .. (forced and " would be switched off but is forced on: " or " switched off: ") .. table.concat(res.missing, "; "))
            elseif CP.said[name .. ":wasOff"] then compatLog(name .. " is fine with the game again") end
            CP.said[name .. ":wasOff"] = not res.ok or nil
            if #res.warnings > 0 then compatLog(name .. " works, but some extras are gone: " .. table.concat(res.warnings, "; ")) end
            if #res.errors > 0 then compatLog(name .. " could not be fully checked: " .. table.concat(res.errors, "; ")) end
        end
    end
    if not r then return false end                     -- not checked yet: wait for a pass with time for it
    return r.ok or ctx.settings["FORCE_ON_" .. name] == true
end
-- a tick failed: after PAUSE_AFTER failures in a row the feature is paused (its errors stop filling the log)
local function compatTickFailed(name, err, world)
    local n = (CP.fails[name] or 0) + 1
    CP.fails[name] = n
    if n >= PAUSE_AFTER and not CP.paused[name] then
        CP.paused[name] = { reason = "paused after " .. n .. " errors in a row: " .. tostring(err), at = os.date("%H:%M:%S"), text = Bridge.G.modText[name], world = world }
        compatLog(name .. " " .. CP.paused[name].reason)
    end
end
local function compatContext()
    local lib = nil
    pcall(function() lib = compatLib() end)
    local ctx = { lib = lib, settings = {}, world = (Bridge.G.sb or {}).worldKey, deadline = os.clock() + CHECK_BUDGET }
    if lib then
        pcall(function() ctx.settings = compatSettings(lib) or {} end)
        CP.settings = ctx.settings           -- plain values only (for Bridge.featureOn, which hooks may call often)
        pcall(compatVersion, lib)
    end
    return ctx
end
-- for hook bodies: false (and the reason) while a feature is switched off or paused
function Bridge.featureOn(name)
    -- a feature that is a built-in plugin now, switched off in plugins.txt (or failed to start): off everywhere
    if Bridge.Plugins and Bridge.Plugins.featureOff then
        local off, why = Bridge.Plugins.featureOff(name)
        if off then return false, why end
    end
    local p = CP.paused[name]
    if p then return false, p.reason end
    local r = CP.results[name]
    if r and not r.ok and (CP.settings or {})["FORCE_ON_" .. name] ~= true then return false, "switched off: " .. tostring(compatReason(r)) end
    return true
end
-- What is switched off and why, per feature: { ok, state, reason, missing, warnings, pending, errors, forcedOn, paused }
function Bridge.commands.compat_status()
    local lib = Bridge.compat
    local settings = {}
    if lib then pcall(function() settings = compatSettings(lib) or {} end) end
    local names, seen = {}, {}
    local function add(n) if type(n) == "string" and not seen[n] then seen[n] = true; names[#names + 1] = n end end
    for n in pairs(lib and lib.contracts or {}) do add(n) end
    for n in pairs(Bridge.mods or {}) do add(n) end
    for n in pairs(CP.paused) do add(n) end
    table.sort(names)
    local modules, off = {}, {}
    for _, n in ipairs(names) do
        local c = lib and lib.contracts[n]
        local r = CP.results[n]
        local forced = settings["FORCE_ON_" .. n] == true
        local e = { ok = r == nil or r.ok == true, forcedOn = forced, missing = r and r.missing or {}, warnings = r and r.warnings or {},
            pending = r and r.pending or {}, errors = r and r.errors or {}, checkedAt = r and r.when or "not yet",
            about = type(c) == "table" and c.about or "", hasContract = type(c) == "table", reportOnly = type(c) == "table" and c.reportOnly == true }
        local p = CP.paused[n]
        if p then
            e.state, e.reason, e.paused = "paused", p.reason, true
        elseif r and not r.ok and c and c.reportOnly then
            e.state, e.reason = "out of date", compatReason(r)
        elseif r and not r.ok then
            e.state = forced and "forced on" or "switched off"
            e.reason = (forced and "forced on by you although " or "") .. compatReason(r)
        elseif type(c) ~= "table" then
            e.state = "no contract"
        elseif not r then
            e.state = settings.CHECKS_ON == false and "not checked (checks are off)" or "not checked yet"
        else
            e.state = "on"
        end
        if e.state == "switched off" or e.state == "paused" then off[#off + 1] = n end
        if CP.ticked then e.lastTickedSecondsAgo = CP.ticked[n] and (os.time() - CP.ticked[n]) or nil end
        if CP.stalled and CP.stalled[n] then e.stalled = CP.stalled[n] end
        modules[n] = e
    end
    local stalled = {}
    for n, why in pairs(CP.stalled or {}) do
        if why ~= "switched off by its check" and not why:find("^paused") then stalled[#stalled + 1] = n .. ": " .. why end
    end
    table.sort(stalled)
    local vr = CP.versionRecord or {}
    return {
        feature = "compat", checksOn = settings.CHECKS_ON ~= false, switchedOff = off, modules = modules,
        stalled = stalled,                 -- the watchdog: features that should tick and have not for STALL_S
        gameVersion = (CP.version and CP.version.text) or "not read yet", versionSince = vr.since or "",
        previousVersion = vr.previous or "none", versionChangedAt = vr.changedAt or "none",
        contractsProblem = CP.loadError or "none",
    }
end
-- args: { module = "..." }: un-pause a paused feature now (it is also un-paused when its file changes or a game is loaded)
function Bridge.commands.compat_resume(args)
    local n = tostring((args or {}).module or "")
    if not CP.paused[n] then return { ok = false, error = "not paused: " .. n } end
    CP.paused[n], CP.fails[n] = nil, nil
    compatLog(n .. " resumed by request")
    return { ok = true, module = n }
end
-- args: { module = "..." } or none: check that feature's contract (or all) again at the next pass
function Bridge.commands.compat_recheck(args)
    local n = (args or {}).module
    if n then CP.results[tostring(n)] = nil else CP.results = {} end
    return { ok = true }
end

function Bridge.periodic()
    Bridge.G.retinueCache = nil
    local okc, list = pcall(retinueUnits)
    Bridge.G.retinueCache = okc and list or nil
    local okp, ep = pcall(Bridge.periodicBody)
    Bridge.G.retinueCache = nil          -- never keep game objects between ticks
    if not okp then modError("core", "periodic", ep) end
end
-- The mod's own files are looked at for changes every FILES_EVERY passes (30 s), not at every 3-second pass.
-- Measured 2026-12-06: each look reads the 7 platform scripts and all 31 plugin files in full (about 3 MB of text)
-- only to compare them with what is loaded; at every pass that was 1 MB of garbage a second, 40 MB between two
-- garbage collections, and a hitch of 50 to 120 ms each time the collector finished (about once a minute).
-- The three small list files are still read at every pass, so switching a mod on or off by hand is seen at once;
-- a changed setting and the Mods page call Bridge.loadModules / Plugins.scan themselves, as before.
local FILES_EVERY = 10
local function filesChanged()
    local G = Bridge.G
    G.filesPass = (G.filesPass or 0) + 1
    local lists = (Bridge.readFile(Bridge.dir .. "plugins/plugins.txt") or "") .. "\n" ..
        (Bridge.readFile(Bridge.dir .. "Scripts/plugins_builtin.txt") or "") .. "\n" ..
        (Bridge.readFile(Bridge.dir .. "Scripts/modules.txt") or "")
    if G.filesLists ~= lists or G.filesPass % FILES_EVERY == 1 or not (Bridge.Domesday and Bridge.Plugins) then
        G.filesLists = lists
        return true
    end
    return false
end
function Bridge.periodicBody()
    if filesChanged() then
        local t0 = os.clock()
        Bridge.loadModules()
        local ms = (os.clock() - t0) * 1000
        Bridge.G.filesMs, Bridge.G.filesMsMax = ms, math.max(Bridge.G.filesMsMax or 0, ms)      -- what one look at the files costs
    end
    if Bridge.ModsMenu and Bridge.ModsMenu.tick then             -- the menu's Mods button (also while a game loads)
        local okm, em = pcall(Bridge.ModsMenu.tick)
        if not okm then modError("modsmenu", "tick", em) end
    end
    local oks, go = pcall(sbTick)
    if not oks then modError("records", "tick", go); go = true end
    if go == false then return end       -- a loaded game is being matched to its records: nobody ticks until that is done
    local ctx = compatContext()          -- which features the game still supports (see "game updates" above)
    if Bridge.Domesday and Bridge.Domesday.periodic then          -- the platform's clocks: every(), the calendar events
        local okd, ed = pcall(Bridge.Domesday.periodic)
        if not okd then modError("core", "periodic", ed) end
    end
    if compatGate("retinue", ctx) then
        local ok, e = pcall(Bridge.retinueTick)
        if ok then CP.fails.retinue = nil else modError("retinue", "tick", e); compatTickFailed("retinue", e, ctx.world) end
    end
    CP.ticked, CP.seen, CP.stalled = CP.ticked or {}, CP.seen or {}, CP.stalled or {}
    local now = os.time()
    for name, mod in pairs(Bridge.mods) do
        if type(mod) == "table" and type(mod.tick) == "function" then
            CP.seen[name] = CP.seen[name] or now
            if compatGate(name, ctx) then
                CP.ticked[name] = now
                local ok2, e2 = pcall(mod.tick)
                if ok2 then CP.fails[name] = nil else modError(name, "tick", e2); compatTickFailed(name, e2, ctx.world) end
            end
        end
    end
    if ctx.lib then                     -- report-only contracts (the records system): checked for the report, gate nothing
        for name, c in pairs(ctx.lib.contracts) do if type(c) == "table" and c.reportOnly then compatGate(name, ctx) end end
    end
    ctx.pass = nil
    -- The watchdog (2026-12-01, after weather and six other features silently stopped ticking for 8 minutes): a
    -- feature that should tick and has not for STALL_S is named once in the compat log and in compat_status. A
    -- feature switched off by its check, or paused after errors, is off on purpose and only reported.
    for name, mod in pairs(Bridge.mods) do
        if type(mod) == "table" and type(mod.tick) == "function" then
            local last = CP.ticked[name] or CP.seen[name] or now
            if now - last >= STALL_S then
                local r = CP.results[name]
                local why = CP.paused[name] and "paused after its tick failed again and again"
                    or (r and not r.ok and not (ctx.settings and ctx.settings["FORCE_ON_" .. name])) and "switched off by its check"
                    or (not r) and "still waiting for its compatibility check"
                    or "not ticking, cause unknown"
                local onPurpose = why == "switched off by its check" or why:find("^paused") ~= nil
                if CP.stalled[name] ~= why then
                    CP.stalled[name] = why
                    if not onPurpose then compatLog("WATCHDOG: " .. name .. " has not ticked for " .. (now - last) .. " s: " .. why) end
                end
            elseif CP.stalled[name] then
                compatLog("WATCHDOG: " .. name .. " is ticking again")
                CP.stalled[name] = nil
            end
        end
    end
end
Bridge.loadModules()
