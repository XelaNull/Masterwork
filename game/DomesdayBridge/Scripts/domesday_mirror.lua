-- domesday_mirror.lua: a spare copy of the mod's settings and records outside the loader's folder. Platform part,
-- begun 2026-12-13 at the owner's word ("Yes, mirror them"). Read by the plugin loader (domesday_plugins.lua,
-- mirrorLib) beside the native service, and again whenever its text changes. State: Bridge.G.mirror.
--
-- WHY. Everything the player owns in this mod lies inside the mod's own folder, and that folder lies inside the
-- loader's: a mod manager deletes the whole loader folder when the loader is installed again and before "start
-- without mods" (knowledge\mods\mltoolbox-portable.md,
-- knowledge\techniques\keep-player-data-where-a-mod-manager-does-not-delete-it.md). So a copy is kept where no
-- manager looks: beside the game's saves.
--
-- WHERE.   %LOCALAPPDATA%\ManorLords\Saved\Domesday\      (beside SaveGames, never inside it)
--   settings.lua            the settings
--   <record file>           each record file of data\ under its own name
--   saves\index.lua  saves\live.lua  saves\legacy.lua  saves\<save>.lua  saves\parked_<1..6>.lua
--                           the per-save copies of the records and their index (commands.lua, "records that follow
--                           the save"), under their own names
--   plugins.txt             the player's own choice of mods (plugins\plugins.txt)
--   templates.lua           the player's mod templates of the Mods page (plugins\templates.lua)
--   mirror.lua              the stamp: written here, one value a line, each at the start of its line (the installer
--                           reads it as text and never runs it; it looks for  mark = "<letters and digits>"):
--                             version, mark, framework, build, at (seconds), when (text), files
--   README.txt              the installer's: what the folder is
-- Every file in the spare is a PLAIN file under its plain name, whatever it is here. Here a data file may be kept in
-- two banks (domesday_banks.lua: settings.bankA.lua and settings.bankB.lua; data\settings.lua itself is no longer
-- written). So a data file's text is taken through the banks' own reader, Bridge.bankedRead: the newest good bank,
-- and the plain file where there is no good bank. That is what the file's owner reads, and it is why the installer
-- can bring back plain files only: with no bank beside it, the plain file is the one that is read. (In today's source
-- only the settings are banked; the record files, the plugin stores and the per-save copies are plain.)
-- Steam Cloud: on the owner's PC Steam's own list of cloud files for the game holds only ManorLords/Saved/SaveGames,
-- so this folder beside it is not carried around by Steam (one PC's evidence).
-- The INSTALLER makes the folder and saves\ inside it. Nothing here ever makes a folder or runs a program. No
-- folder: the spare copy is off, and says so in one line.
--
-- WHICH FILES. Lua cannot list a folder, so only files are copied whose names the framework itself knows:
--   the settings; the record files (the list of the records system: Bridge.commands.records_status().recordFiles,
--   which is the core's own plus every module's and plugin's  records.files); the store of a plugin that is switched
--   off (plugin_<name>.lua, the loader's own rule); the saves index and the copies it names, live.lua, legacy.lua and
--   the six parked copies; plugins.txt and templates.lua (the loader's own two files in plugins\).
-- NOT copied: data\survey\ (map pictures: large, and they can be made again); data\warehouse\ (the history log: files
-- that only ever grow, a line at a time, for as long as a town is played; a copy would have to be written whole each
-- time, and losing it loses no setting and no record); io\, logs, *.tmp, and files named *.before_* or *_before_*.
-- NOT SEEN, because no contract names them: data files a feature writes beside its records without declaring them
-- (weather_runtime.lua, weather_proven.lua, diplomacy_lines.lua, editor_starts.lua, game_version.lua and the like).
--
-- WHEN. A pass begins about every five minutes of wall-clock time, and ten seconds after the game saved (the core's
-- "game.saved": the handler only notes the time). The pass is worked off by the core's timer, a file or a few at a
-- step (a few milliseconds), never inside a hook. A file is written only when its text differs from the spare's: a
-- length and a checksum are kept per file, and the spare's file is read once to begin with. The per-save copies are
-- looked at when the index changed, after a save, in the first pass and in every sixth.
--
-- THE GUARDS.
--   1 A source that is empty, holds a NUL byte, or (a .lua) does not compile is NOT copied: this PC stops hard now
--     and then and leaves such files behind (the head of domesday_banks.lua). The spare keeps what it had.
--   2 Nothing in the spare is ever removed or emptied because its source is missing.
--   3 The pairing mark. Before the first file is ever written, one random mark (letters and digits) goes into
--     data\mirror_mark.txt (the bare mark: no line end) and into mirror.lua. A spare with a mark, beside a mod folder
--     with none or another: the two do not belong together, and NOTHING is copied (fresh defaults must not write
--     over the good spare). One line says so. Which line depends on the installer's own test for a wiped folder:
--     data\ holds none of settings.lua, settings.bankA.lua, settings.bankB.lua. Then "this folder looks new", and
--     the installer brings the files back (and writes the spare's mark into data\mirror_mark.txt). A folder that has
--     settings of its own is not new: the line then says only that the spare belongs to another folder and is kept.
--     To make this folder the spare's on purpose:  mirror_step { step = "adopt", go = true }.
--   4 One write that fails switches the spare copy off for this run of the game: one log line, one status line.
--   5 Every write goes through Bridge.atomicWrite, and is read back.
--
-- BRINGING BACK is not done here. This file is read after the settings and the records were first read
-- (commands.lua reads the settings as it loads, long before the plugin loader runs), so nothing could be put back
-- in time without changing commands.lua or main.lua. The installer brings back.
--
-- What the player sees: the switch "Spare copy of settings and records" on the Mods tab of the game's Settings (on
-- unless switched off) and one quiet line under it. No popup, no letter, no message.
-- Plain Lua io only: no game call, no hook.

local Mi = {}
local D = Bridge.Domesday
Bridge.G.mirror = Bridge.G.mirror or {}
local G = Bridge.G.mirror
G.known = G.known or {}              -- file in the spare -> { len, sum } of what is there; false: there is none
G.bad = G.bad or {}                  -- file -> { len, sum, why }: a source found damaged (so it is not compiled again)
G.said = G.said or {}                -- log lines written once
G.copied = G.copied or 0             -- files written in this run of the game
local SEAM = (Bridge.TESTKIT and Bridge.G.mirrorTest) or {}

local PASS_S = 300                   -- wall-clock seconds from the end of one pass to the start of the next
local FIRST_S = 20                   -- the first pass: this long after the file was read
local AFTER_SAVE_S = 10              -- a pass this long after the game saved
local STEP_S = 5                     -- the timer: one step of a pass every so often
local BUDGET = 0.004                 -- seconds of work in one step (one file at least)
local SAVES_EVERY = 6                -- the per-save copies are looked at in every sixth pass whatever the index says
local PARKED = 6                     -- parked copies the records system keeps (commands.lua, SB_PARKED)
local DATA = Bridge.data
local LIVE_MARK = DATA .. "mirror_mark.txt"
local RESERVED = { ["mirror.lua"] = true, ["README.txt"] = true, ["settings.lua"] = true, ["plugins.txt"] = true, ["templates.lua"] = true,
    ["mirror_mark.txt"] = true }

local function rawRead(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local t = f:read("*a")
    f:close()
    return t
end
local read = SEAM.read or Bridge.readFile or rawRead
local write = SEAM.write or Bridge.atomicWrite
-- a data file's text as its owner reads it: through the banks where they are loaded (the newest good bank, else the
-- plain file), plainly otherwise
local function source(path)
    if Bridge.bankedRead then return (Bridge.bankedRead(path)) end
    return read(path)
end
local wall = SEAM.time or os.time
local clock = SEAM.clock or os.clock
local getenv = SEAM.getenv or os.getenv
local function log(text) if Bridge.log then Bridge.log("spare copy: " .. tostring(text)) end end
local function logOnce(key, text) if not G.said[key] then G.said[key] = true; log(text) end end

-- a cheap checksum: every byte counts, and so does its place (four bytes at a step, kept below 2^32)
local unpack = string.unpack
local function sumOf(s)
    local h, n, i = 5381, #s, 1
    while unpack and i + 15 <= n do
        local a, b, c, d = unpack("<I4I4I4I4", s, i)
        h = ((((h * 31 + a) % 4294967296 * 31 + b) % 4294967296 * 31 + c) % 4294967296 * 31 + d) % 4294967296
        i = i + 16
    end
    while i <= n do
        h = (h * 31 + s:byte(i)) % 4294967296
        i = i + 1
    end
    return h
end

-- ---------------------------------------------------------------- the place
local function place()
    local base = getenv("LOCALAPPDATA")
    if type(base) ~= "string" or base == "" then return nil end
    return (base:gsub("[\\/]+$", "")) .. "\\ManorLords\\Saved\\Domesday\\"
end
-- the stamp of the spare (mirror.lua) as a table, or nil
local function readStamp(dir)
    local text = read(dir .. "mirror.lua")
    if type(text) ~= "string" or text == "" or text:find("\0", 1, true) then return nil end
    local chunk = load(text, "=mirror.lua", "t", {})
    if not chunk then return nil end
    local ok, t = pcall(chunk)
    if ok and type(t) == "table" and type(t.mark) == "string" and t.mark:match("^%w+$") then return t end
    return nil
end
local function readLiveMark()
    local text = read(LIVE_MARK)
    if type(text) ~= "string" then return nil end
    return text:match("^%s*(%w+)%s*$")              -- (written bare; a line end a hand added does no harm)
end
-- the installer's own test for a wiped mod folder: data\ holds none of the three settings files
local function looksNew()
    return read(DATA .. "settings.lua") == nil and read(DATA .. "settings.bankA.lua") == nil and read(DATA .. "settings.bankB.lua") == nil
end
local function newMark()
    if SEAM.mark then return SEAM.mark() end
    local seed = tostring(os.time()) .. "|" .. tostring(os.clock()) .. "|" .. tostring({}) .. "|" .. tostring(math.random(1, 1073741824))
    return os.date("%Y%m%d%H%M%S") .. string.format("%08x", sumOf(seed))
end
local function kept()
    local n = 0
    for _, k in pairs(G.known) do if k then n = n + 1 end end
    return n
end
local function fail(why)
    G.failed = why
    G.queue = nil
    logOnce("failed", "OFF until the game is started again: " .. why)
end
-- a write that is read back: true only when the file now holds exactly this text
local function put(path, text)
    local ok = write(path, text)
    if ok == false then return false end
    return read(path) == text
end
local function writeStamp()
    local v = Bridge.G.compat and Bridge.G.compat.version
    local at = wall()
    -- (each value at the start of its line: the installer finds  mark = "..."  as text)
    local text = "-- Domesday: the stamp of this spare copy. Written by the mod; one value a line.\nreturn {\n"
        .. "version = 1,\n"
        .. "mark = \"" .. tostring(G.mark) .. "\",\n"
        .. string.format("framework = %q,\n", tostring(D and D.version or ""))
        .. string.format("build = %q,\n", tostring(type(v) == "table" and v.build or ""))
        .. string.format("at = %d,\n", at)
        .. string.format("when = %q,\n", os.date("%Y-%m-%d %H:%M:%S", at))
        .. string.format("files = %d,\n", kept())
        .. "}\n"
    if not put(G.dir .. "mirror.lua", text) then fail("the stamp mirror.lua could not be written"); return false end
    G.stampDue = nil
    return true
end
-- the mark in both places, before the first file of a new pair is written (so a stop in between leaves a pair)
local function pair()
    if G.paired then return true end
    G.mark = G.mark or newMark()
    if not tostring(G.mark):match("^%w+$") then fail("the mark is not letters and digits"); return false end
    if not put(LIVE_MARK, G.mark) then fail("the mark data\\mirror_mark.txt could not be written"); return false end
    if not writeStamp() then return false end
    G.paired = true
    logOnce("paired", "this mod folder and the spare copy in " .. G.dir .. " now belong together")
    return true
end

-- Is the folder there, and do the two belong together? Sets G.state:
--   "noplace" (Windows names no folder), "nofolder" (the installer has not made it), "hold" (the spare has a mark
--   this folder does not carry: nothing is copied; G.hold.fresh says whether this folder looks new by the
--   installer's test), "ready".
local function check(t)
    G.checked = true
    G.recheckAt = t + PASS_S
    G.hold = nil
    local dir = place()
    if not dir then G.state = "noplace"; logOnce("noplace", "off: Windows names no folder (LOCALAPPDATA is not set)"); return end
    G.dir = dir
    local stamp = readStamp(dir)
    local hasData = read(dir .. "settings.lua") ~= nil or read(dir .. "plugins.txt") ~= nil
    if not (stamp or hasData or read(dir .. "README.txt") ~= nil) then
        G.state = "nofolder"
        logOnce("nofolder", "off: the folder " .. dir .. " is not there (the installer makes it)")
        return
    end
    local mine = readLiveMark()
    if stamp and mine == stamp.mark then
        G.mark, G.paired, G.state = mine, true, "ready"
    elseif stamp then
        local fresh = looksNew()
        G.state, G.hold = "hold", { at = tonumber(stamp.at), mark = stamp.mark, fresh = fresh }
        logOnce("hold", "nothing is copied: the spare copy in " .. dir .. " carries a mark this mod folder does not ("
            .. (mine and "another one" or "it has none") .. "). "
            .. (fresh and "This folder has no settings file, so it is new or was wiped: the installer brings the settings and records back."
                or "This folder has settings of its own, so it is not new: the spare is kept as it is (mirror_step adopt makes this folder its own)."))
    elseif mine then
        -- the stamp is gone or damaged, the mark here is not: they belonged together. The stamp is written again.
        G.mark, G.paired, G.state, G.stampDue = mine, true, "ready", true
    elseif hasData then
        local fresh = looksNew()
        G.state, G.hold = "hold", { fresh = fresh }
        logOnce("hold", "nothing is copied: the folder " .. dir .. " holds a copy with no stamp, and this mod folder has no mark. "
            .. (fresh and "This folder has no settings file: the installer brings the settings and records back."
                or "This folder has settings of its own: the spare is kept as it is (mirror_step adopt makes this folder its own)."))
    else
        G.mark, G.paired, G.state = nil, false, "ready"          -- a first time: the pair is made with the first file
    end
end

-- ---------------------------------------------------------------- what is copied
local function wanted(n)
    if type(n) ~= "string" or not n:match("^[%w_%.%-]+$") or n:find("..", 1, true) then return false end
    if RESERVED[n] or n:match("%.tmp$") or n:find(".before_", 1, true) or n:find("_before_", 1, true) then return false end
    return true
end
-- the record files by name, from the records system itself; without it, from what the modules declare
local function recordFiles()
    local names = {}
    local st = nil
    if Bridge.commands and type(Bridge.commands.records_status) == "function" then
        local ok, r = pcall(Bridge.commands.records_status)
        if ok and type(r) == "table" and type(r.recordFiles) == "table" then st = r.recordFiles end
    end
    if st then
        for _, n in ipairs(st) do names[#names + 1] = n end
    else
        for _, mod in pairs(Bridge.mods or {}) do
            if type(mod) == "table" and type(mod.records) == "table" and type(mod.records.files) == "table" then
                for _, n in ipairs(mod.records.files) do names[#names + 1] = n end
            end
        end
    end
    -- the store of a plugin that is switched off now (it is in no module list while it is off)
    for _, n in ipairs(G.offStores or {}) do names[#names + 1] = n end
    table.sort(names)
    return names
end
local function offStores()
    local out = {}
    pcall(function()
        for _, e in ipairs(Bridge.Plugins.catalog() or {}) do
            if type(e) == "table" and e.on == false and type(e.name) == "string" and e.name:match("^[%w_]+$") then out[#out + 1] = "plugin_" .. e.name .. ".lua" end
        end
    end)
    return out
end
-- the saves index: its text, and the names of the copies it lists
local function savesIndex()
    local text = source(DATA .. "saves/index.lua")
    local ids = {}
    if type(text) == "string" and text ~= "" and not text:find("\0", 1, true) then
        local chunk = load(text, "=saves/index.lua", "t", {})
        local ok, t = false, nil
        if chunk then ok, t = pcall(chunk) end
        if ok and type(t) == "table" and type(t.saves) == "table" then
            for id in pairs(t.saves) do
                if type(id) == "string" and id:match("^[%w_%-]+$") then ids[#ids + 1] = id end
            end
        end
    end
    table.sort(ids)
    return text, ids
end
-- the list of one pass: { dst = name in the spare, src = path here, plain = true for a file that is no data file }
local function begin(t)
    G.passes = (G.passes or 0) + 1
    local list, seen = {}, {}
    local function add(dst, src, plain)
        if not seen[dst] then seen[dst] = true; list[#list + 1] = { dst = dst, src = src, plain = plain } end
    end
    add("settings.lua", DATA .. "settings.lua")
    add("plugins.txt", Bridge.dir .. "plugins/plugins.txt", true)      -- (the player's own list, in plugins\: never banked)
    add("templates.lua", Bridge.dir .. "plugins/templates.lua", true)  -- (the Mods page's templates, written by the loader)
    -- (which plugins are off is read once, and again when plugins.txt changed)
    local listText = read(Bridge.dir .. "plugins/plugins.txt")
    local listSum = type(listText) == "string" and sumOf(listText) or -1
    if G.offStores == nil or G.listSum ~= listSum then G.offStores, G.listSum = offStores(), listSum end
    for _, n in ipairs(recordFiles()) do
        if wanted(n) then add(n, DATA .. n) end
    end
    local ixText, ids = savesIndex()
    local ixSum = type(ixText) == "string" and sumOf(ixText) or -1
    local saves = G.wantSaves or G.ixSum ~= ixSum or G.passes % SAVES_EVERY == 1
    G.ixSum, G.wantSaves = ixSum, nil
    add("saves\\index.lua", DATA .. "saves/index.lua")
    add("saves\\live.lua", DATA .. "saves/live.lua")
    if saves then
        add("saves\\legacy.lua", DATA .. "saves/legacy.lua")
        for _, id in ipairs(ids) do add("saves\\" .. id .. ".lua", DATA .. "saves/" .. id .. ".lua") end
        for i = 1, PARKED do add("saves\\parked_" .. i .. ".lua", DATA .. "saves/parked_" .. i .. ".lua") end
    end
    G.queue, G.at = list, 1
    G.pass = { began = t, seen = #list, copied = 0, same = 0, absent = 0, damaged = 0, saves = saves == true, ms = 0, steps = 0 }
    G.wantAt = nil
end
-- guard 1. Returns why the text must not be copied, or nil. (Whether a .lua compiles is asked by the caller, and
-- only when the text would be written.)
local function damaged(text)
    if text == "" then return "it is empty" end
    if text:find("\0", 1, true) then return "it holds NUL bytes" end
    return nil
end
local function skip(it, len, sum, why)
    G.bad[it.dst] = { len = len, sum = sum, why = why }
    G.pass.damaged = G.pass.damaged + 1
    logOnce("bad:" .. it.dst .. ":" .. why, it.dst .. " is not copied: " .. why .. ". The spare keeps what it had.")
end
local function one(it)
    local text
    if it.plain then text = read(it.src) else text = source(it.src) end
    if type(text) ~= "string" then G.pass.absent = G.pass.absent + 1; return end        -- guard 2: the spare is left as it is
    local why = damaged(text)
    if why then skip(it, #text, 0, why); return end
    local len, sum = #text, sumOf(text)
    local k = G.known[it.dst]
    if k == nil then                                         -- the first look at this file: what does the spare hold?
        local have = read(G.dir .. it.dst)
        k = type(have) == "string" and { len = #have, sum = sumOf(have) } or false
        G.known[it.dst] = k
    end
    if k and k.len == len and k.sum == sum then G.bad[it.dst] = nil; G.pass.same = G.pass.same + 1; return end
    local b = G.bad[it.dst]
    if b and b.len == len and b.sum == sum then G.pass.damaged = G.pass.damaged + 1; return end   -- the same damaged text as before
    if it.dst:match("%.lua$") and not load(text, "=" .. it.dst, "t", {}) then skip(it, len, sum, "it does not read as Lua"); return end
    G.bad[it.dst] = nil
    if not pair() then return end
    if not put(G.dir .. it.dst, text) then fail(it.dst .. " could not be written to " .. G.dir); return end
    G.known[it.dst] = { len = len, sum = sum }
    G.pass.copied = G.pass.copied + 1
    G.copied = G.copied + 1
end
local function finish()
    local p = G.pass
    G.queue = nil
    G.nextAt = wall() + PASS_S
    p.ended = wall()
    G.last = p
    if (p.copied > 0 or G.stampDue) and G.paired and not G.failed then
        if writeStamp() and p.copied > 0 then G.copiedAt = wall() end
    end
    if p.copied > 0 then logOnce("first", "the first copy of this run: " .. p.copied .. " file(s) written to " .. G.dir) end
end
local function work()
    local t0 = clock()
    G.pass.steps = G.pass.steps + 1
    while G.queue and G.at <= #G.queue do
        local it = G.queue[G.at]
        G.at = G.at + 1
        local ok, e = pcall(one, it)
        if not ok then fail("the copy of " .. tostring(it.dst) .. " failed by itself: " .. tostring(e)) end
        if G.failed then break end
        if clock() - t0 >= BUDGET then break end
    end
    if G.pass then G.pass.ms = G.pass.ms + math.floor((clock() - t0) * 10000 + 0.5) / 10 end
    if G.queue and G.at > #G.queue then finish() end
end

-- the core's timer: one step
function Mi.tick()
    if not G.on or G.failed then return end
    local t = wall()
    if not G.checked or ((G.state == "noplace" or G.state == "nofolder") and t >= (G.recheckAt or 0)) then check(t) end
    if G.state ~= "ready" then return end
    if not G.queue then
        if not (t >= (G.nextAt or 0) or (G.wantAt and t >= G.wantAt)) then return end
        begin(t)
    end
    work()
end
-- the setting, read when this file is loaded and whenever the mod looks at its settings and files again
local SCHEMA = { ENABLED = { type = "bool", default = true, label = "Spare copy of settings and records",
    text = "On: every few minutes the mod's settings, its records and your choice of mods are copied to the folder ManorLords\\Saved\\Domesday beside the game's saves, where a mod manager does not delete them. That folder is not among the game's cloud saves. Map pictures and the history log are not copied." } }
function Mi.refresh()
    local on = true
    if D and D.settings then
        local ok, cfg = pcall(D.settings, "mirror", SCHEMA)
        if ok and type(cfg) == "table" then on = cfg.ENABLED ~= false end
    end
    if on and not G.on then
        G.on = true
        G.checked, G.queue = nil, nil                    -- the place and the pair are looked at afresh
        G.nextAt = wall() + FIRST_S
    elseif not on and G.on then
        G.on = false
        G.queue = nil
        log("switched off: nothing more is copied; the spare stays as it is")
    end
    return G.on == true
end
function Mi.stop() G.queue = nil end

-- ---------------------------------------------------------------- what the player sees
-- The quiet lines under "Spare copy of settings and records" on the Settings tab: { { text, args }, ... }, text being
-- the English pattern (the tab shows it in the player's language). Switched off by the player: no line, the switch
-- says it.
function Mi.lines()
    if not G.on then return {} end
    if G.failed then return { { "Spare copy: off until the game is started again (a file could not be written)." } } end
    if G.state == "noplace" then return { { "Spare copy: off (Windows names no folder for it)." } } end
    if G.state == "nofolder" then return { { "Spare copy: off (its folder is not there; run Install.cmd once)." } } end
    if G.state == "hold" then
        local at = G.hold and G.hold.at
        if not (G.hold and G.hold.fresh) then
            -- a folder with settings of its own: not new by the installer's test, so Install.cmd is not what helps
            if at then return { { "Spare copy: off (the copy from {date} belongs to another mod folder and is kept as it is).", { date = os.date("%Y-%m-%d", at) } } } end
            return { { "Spare copy: off (an older copy belongs to another mod folder and is kept as it is)." } }
        end
        if at then
            return { { "Spare copy: a copy from {date} is kept, and this folder looks new. Run Install.cmd to bring your settings and records back.", { date = os.date("%Y-%m-%d", at) } } }
        end
        return { { "Spare copy: an older copy is kept, and this folder looks new. Run Install.cmd to bring your settings and records back." } }
    end
    local out = {}
    if G.copiedAt then
        out[1] = { "Spare copy: on. Last copied {when}; files kept: {n}.", { when = os.date("%Y-%m-%d %H:%M", G.copiedAt), n = kept() } }
    elseif G.last then
        out[1] = { "Spare copy: on. Nothing has changed since the game was started; files kept: {n}.", { n = kept() } }
    else
        out[1] = { "Spare copy: on. Nothing has been looked at yet." }
    end
    local n = 0
    for _ in pairs(G.bad) do n = n + 1 end
    if n > 0 then out[#out + 1] = { "Files left alone because they look damaged: {n}.", { n = n } } end
    return out
end
local function fillIn(s, a)
    if type(a) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end))
end

-- ---------------------------------------------------------------- status and the manual steps (the bridge, the editor)
function Bridge.commands.mirror_status()
    local lines, bad = {}, {}
    for _, l in ipairs(Mi.lines()) do lines[#lines + 1] = fillIn(l[1], l[2]) end
    for name, b in pairs(G.bad) do bad[#bad + 1] = name .. ": " .. tostring(b.why) end
    table.sort(bad)
    local names = {}
    for name, k in pairs(G.known) do if k then names[#names + 1] = name end end
    table.sort(names)
    return { feature = "mirror", on = G.on == true, state = G.failed and "failed" or G.state or "not looked at yet",
        failed = G.failed or "none", folder = G.dir or place() or "none", paired = G.paired == true,
        folderLooksNew = G.state == "hold" and G.hold ~= nil and G.hold.fresh == true,
        lines = lines, lastCopy = G.copiedAt and os.date("%Y-%m-%d %H:%M:%S", G.copiedAt) or "none in this run",
        filesKept = kept(), filesKeptByName = names, copiedThisRun = G.copied or 0, passes = G.passes or 0,
        lastPass = G.last or "none", passInProgress = G.queue ~= nil, leftAloneAsDamaged = bad,
        nextPassInSeconds = (G.on and G.state == "ready" and not G.queue and not G.failed) and math.max(0, (G.nextAt or 0) - wall()) or -1,
        notCopied = "data\\survey, data\\warehouse, io, logs, *.tmp, *.before_*, *_before_*; and data files no records contract names",
        bringingBack = "not done in the game: the installer brings the spare back" }
end
-- One step per request; without go = true a step only says what it would do.
--   now     begin a pass at once (the same pass as every five minutes; the per-save copies included)
--   adopt   only while the spare is held back ("this folder looks new"): take THIS mod folder as the one the spare
--           belongs to. From then on its files are copied over the spare's, as they are now. For a player who wants
--           to begin afresh on purpose. What the spare holds of files this folder does not have stays.
function Bridge.commands.mirror_step(args)
    args = args or {}
    local step = tostring(args.step or "")
    if step == "" then
        return { ok = true, steps = { "now", "adopt" }, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step ~= "now" and step ~= "adopt" then return { ok = false, error = "no step " .. step } end
    if not G.on then return { ok = false, error = "the spare copy is switched off" } end
    if G.failed then return { ok = false, error = "off until the game is started again: " .. tostring(G.failed) } end
    if not G.checked then check(wall()) end
    if step == "now" then
        if G.state ~= "ready" then return { ok = false, error = "nothing can be copied now: " .. tostring(G.state) } end
        if args.go ~= true then return { ok = true, would = "begin a pass at once: every file the framework knows is compared with the spare in " .. tostring(G.dir) .. ", and written where it differs" } end
        G.nextAt, G.wantSaves = 0, true
        return { ok = true, note = "the pass begins with the next step of the timer; see mirror_status" }
    end
    if G.state ~= "hold" then return { ok = false, error = "nothing to adopt: the spare copy is not held back (" .. tostring(G.state) .. ")" } end
    local from = G.hold and G.hold.at and os.date("%Y-%m-%d %H:%M", G.hold.at) or "an unknown day"
    if args.go ~= true then
        return { ok = true, would = "take this mod folder as the one the spare copy belongs to: the spare of " .. from .. " in " .. tostring(G.dir)
            .. " is then written over, file by file, with this folder's settings and records as they are now",
            note = "to get the old settings and records back instead, run Install.cmd and do NOT do this. Add go = true to do it" }
    end
    G.mark = G.hold and G.hold.mark or newMark()
    if not put(LIVE_MARK, G.mark) then fail("the mark data\\mirror_mark.txt could not be written"); return { ok = false, error = G.failed } end
    G.paired, G.state, G.hold, G.stampDue = true, "ready", nil, true
    G.nextAt, G.wantSaves = 0, true
    log("adopted by hand: this mod folder is now the one the spare copy of " .. from .. " belongs to; its files are copied from now on")
    return { ok = true, did = "this folder is now the one the spare copy belongs to; the next pass copies its files", was = from }
end

if Bridge.TESTKIT then Mi.test = { sumOf = sumOf, wanted = wanted, G = G, PASS_S = PASS_S, FIRST_S = FIRST_S, AFTER_SAVE_S = AFTER_SAVE_S } end

-- on the core's clock and bus. The bus handler runs inside the game's own save call (the core's save hook): it only
-- notes the time.
if D and D.every then
    D.every("mirror", "step", STEP_S, function() local S = Bridge.Mirror; if S and S.tick then S.tick() end end)
end
if D and D.on then
    D.on("game.saved", "mirror", function()
        local g = Bridge.G.mirror
        if g then g.wantAt = wall() + AFTER_SAVE_S; g.wantSaves = true end
    end)
end

Bridge.Mirror = Mi
Mi.refresh()
return Mi
