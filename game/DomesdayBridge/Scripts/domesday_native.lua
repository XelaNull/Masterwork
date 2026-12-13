-- domesday_native.lua: the framework's native service (design: game\research\native_service_design_2026-12-13.md).
-- Loaded by the plugin loader (domesday_plugins.lua) and again whenever its text changes. State: Bridge.G.native.
--
-- What it is for. A few things the game does cannot be reached from Lua: a number stored inside the game's own code,
-- a routine Lua cannot call. A small compiled HELPER can reach them. This file is everything around the helper: a
-- plugin states what it needs as DATA (which game build, which place, which bytes are there, which bytes to put
-- there), and the service checks, logs, writes, counts who uses what, and puts everything back. The owner's rule:
-- it "does the thing if it's compatible with the code and doesn't do the thing if the game author changes the code".
--
-- The helper is generic and knows nothing of the game. Four verbs: info, read, swap (compare, then write), call.
-- Two forms behind the same request and answer files (io\native_req.txt, io\native_ans.txt):
--   inside   a DLL built on the player's own PC and loaded into the game. Loading one is NOT built here: it waits
--            for its watched test (native_step probe_inside), and N.loadInside is nil until then.
--   outside  the companion (native\companion\): a small C# program compiled in memory by PowerShell. It can read and
--            swap; it cannot call. With the setting On and no helper answering, it is started once per game start,
--            hidden, the way the editor plugin starts its watcher.
-- The choice is ordered: the inside helper if it is loaded and answering, else the outside companion if it answers,
-- else none. status() says which, and why the better one is not in use.
--
-- Switched OFF by default: the one setting "Native helper" (module "native", ENABLED = false). Off, nothing is read,
-- written or started, and every function answers false, "off: switched off".
--
-- The order of the checks (design section 4); nothing is written unless every earlier one passed:
--   1 the setting, the kill switch file io\native_off.txt, the fault latch (the session mark only informs: it is
--     counted, logged and said in one quiet line, and holds nothing off; see sessionStart)
--   2 the game build (Steam's build number and the program's size on disk), before any helper is touched
--   3 the helper answers, and sees the same program (its name, time stamp and image size as loaded in memory)
--   4 the first bytes of every routine a patch sits in (a 64-bit FNV-1a hash)
--   5 every place of the group: the bytes around it (a hash) and the bytes themselves; the whole group, or nothing
--   6 the game thread; the write class the present helper can do safely
--   7 no write while a save is in progress
--   8 a line in io\native_log.txt, written and closed BEFORE the bytes change
--   9 undo: when a plugin stops, when the service stops or is switched off, when the kill switch appears, after a
--     fault. Undo is itself a checked write: the bytes must still be ours.
--
-- Rules kept: nothing here runs in a hook (the one bus handler only notes a time); no asset is loaded; no thread or
-- timer of its own; nothing is written outside the mod's io folder; never a popup, a letter or a message.

local N = { version = 1, protocol = 1 }
local D = Bridge.Domesday
Bridge.G.native = Bridge.G.native or {}
local G = Bridge.G.native            -- survives a reload of this file, not a restart of the game
G.decl = G.decl or {}                -- plugin -> { blocks = { build -> block }, refused = { build -> true }, known = { id -> true }, errors, title, feature }
G.sites = G.sites or {}              -- offset -> { at, old, new, oldBin, newBin, users = { plugin -> { id -> true } }, via }: what is changed now
G.last = G.last or {}                -- plugin -> id -> { ok, why, who, epoch }: the last check of each id
G.inside = G.inside or { state = "absent" }
G.outside = G.outside or {}
G.lost = G.lost or {}                -- places found holding bytes that are neither ours nor the old ones: left alone
G.helperEpoch = G.helperEpoch or 0
G.held = nil                         -- (until 2026-12-13 the session mark could hold the service off; it only informs now)

-- for the desk tests only (Bridge.TESTKIT exists nowhere but in tools\testkit): files, the clock, the start of a
-- program and the loading of a DLL are handed in, so that no test can touch a real file, process or DLL
local SEAM = (Bridge.TESTKIT and Bridge.G.nativeTest) or {}

local REQ, ANS = Bridge.io .. "native_req.txt", Bridge.io .. "native_ans.txt"
local LOG, LOG_OLD = Bridge.io .. "native_log.txt", Bridge.io .. "native_log.old.txt"
local OFF_FILE, SESSION = Bridge.io .. "native_off.txt", Bridge.io .. "native_session.txt"
local LAUNCHER = Bridge.dir .. "native/companion/companion.ps1"
local INSIDE_DLL = Bridge.dir .. "native/inside/domesday_native.dll"       -- built on the player's PC; never shipped
local PROBE_DLL, PROBE_ENTRY = Bridge.dir .. "native/inside/DomesdayProbe.dll", "luaopen_domesday_probe"
local GAME_FILE = "ManorLords-Win64-Shipping.exe"
local WAIT_S, SPINS = 0.05, 4000     -- one request waits 50 ms at most for the outside companion (design 4.6)
local FRESH_S = 10                   -- the companion answered a look within this many seconds: it is there
local START_AFTER_S = 8              -- switched on and nobody answering for this long: the companion is started (once)
local SAVE_HOLD_S = 10               -- after a save was asked for, nothing is written for this long (see saving())
local LOG_CAP = 256 * 1024

-- ---------------------------------------------------------------- the reasons a plugin can get (design 3.3)
-- The first nine are the design's fixed list. The last five were needed when it was built: an id the plugin did not
-- declare (or whose declaration was refused), a call off the game thread, arguments that do not fit the declared
-- shape or range, the field verb (declared and checked, not built yet), and (made with the other plugin's name)
-- "off: already used by <plugin>".
local R = {
    off = "off: switched off", version = "off: game version", nohelper = "off: no helper",
    refused = "off: helper refused by Windows", changed = "off: site changed", other = "off: used by another mod",
    outside = "off: cannot do that from outside", saving = "busy: saving", fault = "off: stopped after a fault",
    undeclared = "off: not declared", thread = "off: not on the game thread", args = "off: bad arguments",
    notbuilt = "off: not built yet", used = "off: already used by ",
}
N.reasons = R

-- ---------------------------------------------------------------- files, the clock, bytes
local fs = SEAM.fs or {
    read = function(p) local f = io.open(p, "rb"); if not f then return nil end; local t = f:read("*a"); f:close(); return t end,
    write = function(p, text) return Bridge.atomicWrite(p, text) end,
    append = function(p, text) local f = io.open(p, "ab"); if not f then return false end; f:write(text); f:close(); return true end,
    exists = function(p) local f = io.open(p, "rb"); if f then f:close(); return true end; return false end,
    size = function(p) local f = io.open(p, "rb"); if not f then return 0 end; local n = f:seek("end"); f:close(); return n or 0 end,
    remove = function(p) os.remove(p) end,
    rename = function(a, b) os.remove(b); return os.rename(a, b) end,
}
local clock = SEAM.clock or os.clock
local function hexOf(s) return (s:gsub(".", function(c) return string.format("%02X", c:byte()) end)) end
local function bytesOf(hex)
    if type(hex) ~= "string" then return nil end
    local h = hex:gsub("%s+", "")
    if h == "" or #h % 2 ~= 0 or h:find("[^%x]") then return nil end
    return (h:gsub("%x%x", function(b) return string.char(tonumber(b, 16)) end))
end
-- 64-bit FNV-1a, as 16 hex digits: a number about bytes the helper read, never the bytes themselves
local function fnv(s)
    local h = 0xcbf29ce484222325
    for i = 1, #s do h = (h ~ s:byte(i)) * 0x100000001b3 end
    return string.format("%016x", h)
end
local function winPath(p) return (tostring(p or ""):gsub("/", "\\")) end
-- cmd.exe expands %NAME% even inside quotes, and a quote would end the argument (the editor plugin's rule)
local function passable(p) return p ~= "" and not p:find('[%%"\r\n]') end
local function fillIn(s, a) return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end)) end

-- one line in io\native_log.txt, written and closed before this returns; true when it is on disk
local function logLine(text)
    local line = os.date("%Y-%m-%d %H:%M:%S ") .. tostring(text) .. "\n"
    pcall(function() if fs.size(LOG) > LOG_CAP then fs.rename(LOG, LOG_OLD) end end)
    for _ = 1, 3 do                                  -- (the companion appends to the same file: it may hold it for a moment)
        local ok, done = pcall(fs.append, LOG, line)
        if ok and done then return true end
    end
    return false
end
local function say(text) if Bridge.log then Bridge.log("native: " .. tostring(text)) end end

-- ---------------------------------------------------------------- a plugin's declaration: data, checked when given
-- (PLUGINS.md, "Native needs"; the design's section 3.1.) A block with anything wrong in it is refused whole: its ids
-- then answer "off: not declared", and the plugin's card says what was wrong. The plugin itself always starts.
local CLASSES = { ["one-byte"] = true, word = true }
local function validateBlock(build, b)
    local errs = {}
    local function bad(t) errs[#errs + 1] = "build " .. build .. ": " .. t end
    local function int(v) return math.type(v) == "integer" and v >= 0 end
    local function hash(v) return type(v) == "string" and #v == 16 and not v:find("[^%x]") end
    local function text(v) return type(v) == "string" and v ~= "" end
    if type(b) ~= "table" then bad("the block is not a table"); return nil, errs end
    local out = { build = build, routines = {}, ids = {}, groups = {} }
    local function take(id, kind, e)
        if not text(id) then bad("a " .. kind .. " has no id"); return end
        if out.ids[id] then bad("the id " .. id .. " is used twice"); return end
        e.id, e.kind = id, kind
        out.ids[id] = e
    end
    local pr = b.program
    if type(pr) ~= "table" or not int(pr.stamp) or not int(pr.image) or (pr.size ~= nil and not int(pr.size)) then
        bad("program needs stamp and image (and size) as whole numbers")
    else
        out.program = { stamp = pr.stamp, image = pr.image, size = pr.size, sha256 = text(pr.sha256) and pr.sha256:lower() or nil }
    end
    for name, r in pairs(type(b.routines) == "table" and b.routines or {}) do
        if not text(name) or type(r) ~= "table" or not int(r.at) or not int(r.bytes) or r.bytes < 1 or r.bytes > 64 or not hash(r.fnv) then
            bad("routine " .. tostring(name) .. " needs at, bytes (1 to 64) and fnv (16 hex digits)")
        else
            out.routines[name] = { name = name, at = r.at, bytes = r.bytes, fnv = r.fnv:lower() }
        end
    end
    for i, p in ipairs(type(b.patches) == "table" and b.patches or {}) do
        local what = "patch " .. tostring(type(p) == "table" and p.id or i)
        if type(p) ~= "table" then bad(what .. " is not a table")
        else
            local ex, wr, w = bytesOf(p.expect), bytesOf(p.write), p.window
            if not int(p.at) then bad(what .. ": at must be a whole number (the offset from the program's start)")
            elseif not ex or not wr or #ex ~= #wr or #ex > 8 then bad(what .. ": expect and write must be the same number of bytes, 1 to 8, as hex")
            elseif ex == wr then bad(what .. ": write is the same as expect")
            elseif p.undo ~= "restore" then bad(what .. ": undo must be \"restore\" (a patch that cannot name its undo is refused)")
            elseif not CLASSES[p.class] then bad(what .. ": class must be \"one-byte\" or \"word\"" .. (p.class == "wide" and " (\"wide\" is not used in this version)" or ""))
            elseif p.class == "one-byte" and #ex ~= 1 then bad(what .. ": a one-byte patch changes exactly one byte")
            elseif p.class == "word" and (#ex < 2 or p.at % 8 + #ex > 8) then bad(what .. ": a word patch is 2 to 8 bytes inside one aligned 8-byte cell")
            elseif type(w) ~= "table" or not int(w.before) or not int(w.after) or w.before > 32 or w.after > 32 or w.before + w.after < 8 or not hash(w.fnv) then
                bad(what .. ": window needs before and after (0 to 32 bytes each, 8 together at least) and fnv (16 hex digits)")
            elseif p.at < w.before then bad(what .. ": the window begins before the program does")
            elseif not out.routines[p.inside] then bad(what .. ": inside must name a declared routine (its start is checked too)")
            else
                local others = {}                    -- the bytes of another mod's known patch at this place -> that mod's name
                for hex, who in pairs(type(p.others) == "table" and p.others or {}) do
                    local ob = bytesOf(hex)
                    if ob and #ob == #ex then others[hexOf(ob)] = tostring(who) end
                end
                take(p.id, "patch", { at = p.at, expect = hexOf(ex), write = hexOf(wr), expectBin = ex, writeBin = wr, class = p.class, inside = p.inside,
                    window = { before = w.before, after = w.after, fnv = w.fnv:lower() }, about = text(p.about) and p.about or nil, others = others })
            end
        end
    end
    for i, c in ipairs(type(b.calls) == "table" and b.calls or {}) do
        local what = "call " .. tostring(type(c) == "table" and c.id or i)
        local args, ret, shapeOk = {}, nil, false
        if type(c) == "table" and type(c.shape) == "string" then
            local a, r = c.shape:match("^([%w,]*)%->(%a)$")
            if a and (r == "v" or r == "i" or r == "p") then
                shapeOk, ret = true, r
                for tok in a:gmatch("[^,]+") do
                    if tok == "p" or tok == "i" or tok == "z16" then args[#args + 1] = tok else shapeOk = false end
                end
                if #args > 6 or a:find(",,", 1, true) or a:find("^,") or a:find(",$") then shapeOk = false end
            end
        end
        if type(c) ~= "table" then bad(what .. " is not a table")
        elseif not int(c.at) or not int(c.bytes) or c.bytes < 1 or c.bytes > 64 or not hash(c.fnv) then bad(what .. " needs at, bytes (1 to 64) and fnv")
        elseif not shapeOk then bad(what .. ": shape is up to six of p, i, z16, then -> and one of v, i, p")
        elseif c.thread ~= "game" then bad(what .. ": thread must be \"game\"")
        else take(c.id, "call", { at = c.at, bytes = c.bytes, fnv = c.fnv:lower(), args = args, ret = ret, shape = c.shape }) end
    end
    for i, f in ipairs(type(b.fields) == "table" and b.fields or {}) do
        local what = "field " .. tostring(type(f) == "table" and f.id or i)
        if type(f) ~= "table" then bad(what .. " is not a table")
        elseif not int(f.at) or f.bytes ~= 4 or f.kind ~= "int32" then bad(what .. " needs at, bytes = 4 and kind = \"int32\" (the only kind in this version)")
        elseif math.type(f.min) ~= "integer" or math.type(f.max) ~= "integer" or f.min > f.max then bad(what .. " needs min and max as whole numbers")
        elseif f.undo ~= "write-back" then bad(what .. ": undo must be \"write-back\"")
        elseif type(f.guard) ~= "table" or (type(f.find) ~= "table" and type(f.walk) ~= "table") then bad(what .. " needs guard, and find or walk")
        else take(f.id, "field", { at = f.at, bytes = 4, min = f.min, max = f.max, about = text(f.about) and f.about or nil }) end
    end
    -- a window that covers bytes another patch of this block changes would stop matching once that patch is applied
    local placed = {}
    for _, e in pairs(out.ids) do if e.kind == "patch" then placed[#placed + 1] = e end end
    table.sort(placed, function(a, b) return a.at < b.at end)
    for _, a in ipairs(placed) do
        for _, o in ipairs(placed) do
            local within = o.at >= a.at and o.at + #o.expectBin <= a.at + #a.expectBin      -- (the same place, wanted another way: left out of the hash anyway)
            if a ~= o and not within and o.at < a.at + #a.expectBin + a.window.after and a.at - a.window.before < o.at + #o.expectBin then
                bad("patch " .. a.id .. ": its window covers the bytes patch " .. o.id .. " changes (shorten the window on that side)")
            end
        end
    end
    -- a group: the patches that are checked and applied together; it may carry the words of its line in Settings
    --     roads_in_snow = { "offroad_ordinary", "offroad_cart", title = "Roads matter more in snow", instead = "The mod uses its own slower pace instead." }
    for name, g in pairs(type(b.groups) == "table" and b.groups or {}) do
        local list, ok = {}, type(g) == "table" and #g > 0
        for _, id in ipairs(ok and g or {}) do
            local e = out.ids[id]
            if e and e.kind == "patch" then list[#list + 1] = e else ok = false end
        end
        if not ok then bad("group " .. tostring(name) .. " must list ids of this block's patches")
        else
            take(name, "group", { patches = list, title = text(g.title) and g.title or nil, instead = text(g.instead) and g.instead or nil })
            if out.ids[name] and out.ids[name].kind == "group" then out.groups[#out.groups + 1] = name end
        end
    end
    table.sort(out.groups)
    if #errs > 0 then return nil, errs end
    return out
end
-- Accepts a plugin's `native` table. Returns the list of what was wrong (empty: all of it was accepted).
function N.declare(plugin, decl, meta)
    local d = { blocks = {}, refused = {}, known = {}, errors = {}, title = meta and meta.title or plugin, feature = meta and meta.feature or plugin }
    if type(decl) ~= "table" then d.errors[1] = "native must be a table: [\"<Steam build>\"] = { program, routines, patches, groups }"
    else
        for build, b in pairs(decl) do
            local key = tostring(build)
            local block, errs = validateBlock(key, b)
            if block then
                d.blocks[key] = block
                for id in pairs(block.ids) do d.known[id] = true end
            else
                d.refused[key] = true
                for _, e in ipairs(errs) do d.errors[#d.errors + 1] = e end
            end
        end
    end
    G.decl[plugin] = d
    G.last[plugin] = {}
    return d.errors
end

-- ---------------------------------------------------------------- check 1: the setting, the kill switch, the latch
local SCHEMA = { ENABLED = { type = "bool", default = false, label = "Native helper",
    text = "Off: no byte of the game's program is ever read or changed, and nothing is started. On: mods that ask for it may change single numbers inside the running game's code, checked first and put back afterwards." } }
local settle, dropAll, fault, gate                   -- (defined below)

local function killSwitch()
    local there = fs.exists(OFF_FILE) == true
    if there and not G.killed then
        G.killed = true
        logLine("the kill switch file native_off.txt is there: everything is put back and refused")
        dropAll()
    elseif not there and G.killed then
        G.killed = false
        logLine("the kill switch file is gone: the service answers again")
    end
    return there
end
-- A save is in progress (design 4.7). What is known without a new hook: the moment a save is ASKED for (the core's
-- "game.saved" on the bus). The design's proof that it finished (the game's IsSaving false and the file changed) is
-- another author's method that we have not run; until its live look, nothing is written for SAVE_HOLD_S seconds
-- after a save was asked for. N.savingProbe is the place for the proof once it is proven.
local function saving()
    if G.saveAt and os.time() - G.saveAt < SAVE_HOLD_S then return true end
    if type(N.savingProbe) == "function" then local ok, v = pcall(N.savingProbe); if ok and v == true then return true end end
    return false
end
local function offThread()
    if type(IsInGameThread) ~= "function" then return false end      -- (the loader's own; not yet tried by us on this build)
    local ok, v = pcall(IsInGameThread)
    return ok and v == false
end
gate = function(writing)
    if offThread() then return R.thread end
    if not G.on then return R.off end
    if killSwitch() then return R.off end
    if G.fault then return R.fault end
    if writing and saving() then return R.saving end
    return nil
end

-- the session mark (design 4.1): "armed" before the first write, "clean" when everything is put back. Armed at the
-- next start means the last session ended while a change was in place.
-- That is INFORMATION, not a verdict (changed 2026-12-13). Nothing writes "clean" when the game is simply closed with
-- a change on, so an ordinary quit leaves the same mark as a crash (and this PC stops hard by itself now and then,
-- which looks the same again). Until that day two in a row held the service off until the player switched it off and
-- on again, which punished every player who quit in the snow. Now the service counts it, writes it in its log, and
-- from two in a row says so in ONE quiet line under its own name in Settings (N.sessionLine). It does not hold
-- itself off for it. The count starts again when everything was put back in a session (disarm), when a session with
-- the helper on ended with no change in place (the mark it left is "seen": it read the count and never armed), and
-- when the player switches the helper off (N.refresh). The fault latch and every other check are as they were.
local SESSION_NOTE = "The last two sessions ended while a change was in place. If the game crashed, switch the native helper off."
local function sessionStart()
    if G.sessionRead then return end
    G.sessionRead = true
    local word, n = tostring(fs.read(SESSION) or ""):match("^(%a+)%s*(%d*)")
    n = tonumber(n) or 0
    if word == "armed" then
        G.streak = n + 1
        logLine("the last session ended while the game's code was changed (" .. G.streak .. " in a row)")
        fs.write(SESSION, "seen " .. G.streak .. "\n")
    else G.streak = 0 end        -- ("seen <n>": the session before read the count and changed nothing; the row is broken)
    if G.streak >= 2 then
        logLine("that is " .. G.streak .. " sessions in a row. The service goes on as before; if the game crashed, switch \"Native helper\" off.")
    end
end
-- the one quiet line about it (the Settings tab, under "Native helper"; native_status): nil when there is nothing to say
function N.sessionLine()
    if G.on and (G.streak or 0) >= 2 then return SESSION_NOTE end
    return nil
end
local function arm()
    if G.armed then return true end
    if not fs.write(SESSION, "armed " .. (G.streak or 0) .. "\n") then return false end
    G.armed = true
    return true
end
local function disarm()
    if G.armed and next(G.sites) == nil then
        G.armed = false
        G.streak = 0
        fs.write(SESSION, "clean\n")
    end
end

-- ---------------------------------------------------------------- check 2: the game build, without any helper
local function gameVersion()
    if G.version then return G.version end
    local v = nil
    pcall(function() local cv = Bridge.G.compat and Bridge.G.compat.version; if type(cv) == "table" and cv.build then v = cv end end)
    if not v then pcall(function() local r = Bridge.compat.gameVersion(Bridge.dir); if type(r) == "table" and r.build then v = r end end) end
    if v then G.version = { build = tostring(v.build), exeSize = tonumber(v.exeSize) } end
    return G.version
end
-- the block of this plugin for the running game, and the declared thing: block, entry; or nil, why
local function resolve(plugin, id)
    local d = G.decl[plugin]
    if not d or not d.known[id] then return nil, R.undeclared end
    local v = gameVersion()
    if not v then return nil, R.version end
    local b = d.blocks[v.build]
    if not b then return nil, R.version end                          -- declared, but for another build
    if b.program.size and v.exeSize and b.program.size ~= v.exeSize then return nil, R.version end
    local e = b.ids[id]
    if not e then return nil, R.version end                          -- an id the plugin has only for another build
    return b, e
end
local function patchesOf(e) if e.kind == "group" then return e.patches end return { e } end
-- the same, in the order of the checks: an id that was never declared is said first (the plugin's own mistake), then
-- the setting, the kill switch and the latch (check 1), and only then that the game is another build (check 2)
local function find(plugin, id)
    local block, e = resolve(plugin, id)
    if block then return block, e end
    if e ~= R.undeclared then
        local g = gate(false)
        if g then return nil, g end
    end
    return nil, e
end

-- ---------------------------------------------------------------- the helper: requests, answers, the choice
local function request(to, ops)
    G.seq = (G.seq or 0) + 1
    G.epoch = G.epoch or os.time()
    local id = G.epoch .. "." .. G.seq
    fs.remove(ANS)
    if not fs.write(REQ, "domesday-native " .. N.protocol .. "\nid=" .. id .. "\nto=" .. to .. "\ntime=" .. os.time() .. "\n" .. table.concat(ops, "\n") .. "\n") then return nil end
    return id
end
-- the answer to request `id` with `n` lines, one per asked verb in the same order; nil for anything else
local function parseAnswer(text, id, n)
    if type(text) ~= "string" then return nil end
    local lines = {}
    for line in text:gmatch("[^\r\n]+") do lines[#lines + 1] = line end
    if lines[1] ~= "domesday-native " .. N.protocol or lines[2] ~= "id=" .. id then return nil end
    local out = {}
    for i = 3, #lines do
        local state, verb, rest = lines[i]:match("^(%a+) (%a+)%s*(.*)$")
        if state == "ok" or state == "err" then
            local r = { ok = state == "ok", verb = verb }
            for k, v in rest:gmatch("([%w_]+)=(%S*)") do r[k] = v end
            out[#out + 1] = r
        end
    end
    if #out ~= n then return nil end
    return out
end
local function infoOf(r)
    if not (r and r.ok and r.verb == "info") then return nil end
    local can, journal = {}, {}
    for v in tostring(r.can or ""):gmatch("%a+") do can[v] = true end
    for at, old, new in tostring(r.journal or ""):gmatch("(%x+):(%x+):(%x+)") do
        journal[#journal + 1] = { at = tonumber(at, 16), old = old:upper(), new = new:upper() }
    end
    return { proto = tonumber(r.proto), kind = r.helper, name = r.name, pid = tonumber(r.pid), base = r.base, stamp = tonumber(r.stamp),
             image = tonumber(r.image), open = r.open, can = can, journal = journal, sha256 = r.sha256 and r.sha256:lower() or nil }
end
-- What the helper says it holds changed and this Lua state knows nothing of (the scripts were started again while
-- the companion ran on) is taken on record with no user, so that the next settle puts it back. Only from an info
-- that is fresh: one no request of ours has followed. A place that was left alone is not taken up again.
local function adopt(info)
    for _, j in ipairs(info and info.journal or {}) do
        if not G.sites[j.at] and not (G.lostAt and G.lostAt[j.at]) and bytesOf(j.old) and bytesOf(j.new) then
            G.sites[j.at] = { at = j.at, old = j.old, new = j.new, oldBin = bytesOf(j.old), newBin = bytesOf(j.new), users = {}, orphan = true, via = info.kind }
            logLine(string.format("the helper holds a change at +0x%X that nobody here asked for: it is put back", j.at))
        end
    end
end
local function outsideSeen(info)
    local O = G.outside
    if not (O.info and O.at and os.time() - O.at <= FRESH_S) then G.helperEpoch = G.helperEpoch + 1 end
    O.at = os.time()
    if info then O.info = info end
end
-- One request, answered before this returns, or nil. The inside helper answers during its one call. The outside
-- companion is waited for in place, 50 ms at most; a request nobody answered is taken back, so that a late helper
-- does not act on it.
local function exchange(to, ops)
    local id = request(to, ops)
    G.ping = nil
    if not id then return nil end
    if to == "inside" then
        local I = G.inside
        local ok = type(I.fn) == "function" and pcall(I.fn)
        local ans = ok and parseAnswer(fs.read(ANS), id, #ops) or nil
        if not ans then I.silent = true; I.why = "it is loaded but did not answer"; fs.remove(REQ) end
        return ans
    end
    local deadline, spins = clock() + WAIT_S, 0
    repeat
        local ans = parseAnswer(fs.read(ANS), id, #ops)
        if ans then outsideSeen(nil); return ans end
        spins = spins + 1
    until spins >= SPINS or clock() > deadline
    fs.remove(REQ)
    G.outside.at = nil                               -- not there until it answers a look again (no second wait in a row)
    return nil
end
-- The inside helper is looked for once per game start, and never again after Windows refused it. Loading a DLL into
-- the game is a kind of call we have never made (package.loadlib): N.loadInside stays nil until its watched test.
local function insideLook()
    local I = G.inside
    if I.state == "loaded" or I.state == "refused" then return end
    if not fs.exists(INSIDE_DLL) then I.state, I.why = "absent", "none has been built on this PC"; return end
    local load = SEAM.loadInside or N.loadInside
    if type(load) ~= "function" then I.state, I.why = "unused", "one is there, but loading it is not built yet in this version"; return end
    logLine("loading the inside helper " .. winPath(INSIDE_DLL))
    local ok, fn, err = pcall(load, INSIDE_DLL)
    if ok and type(fn) == "function" then
        I.state, I.fn, I.why = "loaded", fn, nil
        local ans = exchange("inside", { "op=info" })
        I.info = ans and infoOf(ans[1]) or nil
        if I.info then adopt(I.info) end
        if I.info then G.helperEpoch = G.helperEpoch + 1 else I.silent, I.why = true, "it is loaded but did not answer" end
        logLine(I.info and "the inside helper answers" or "the inside helper was loaded but does not answer: not used")
    else
        I.state, I.why = "refused", "Windows did not let it load: " .. tostring(ok and err or fn)
        logLine("the inside helper was refused: " .. tostring(ok and err or fn) .. " (not tried again in this run of the game)")
    end
end
-- which helper: "inside" | "outside", its info;  or nil, why
local function chooseHelper()
    local I, O = G.inside, G.outside
    if I.state == "loaded" and not I.silent and I.info then return "inside", I.info end
    if O.info and O.at and os.time() - O.at <= FRESH_S then
        if O.info.open == "denied" then return nil, R.refused end
        return "outside", O.info
    end
    if I.state == "refused" then return nil, R.refused end
    return nil, R.nohelper
end
local function insideWords()
    local I = G.inside
    if I.state == "loaded" and not I.silent and I.info then return "answering" end
    return "not in use: " .. tostring(I.why or "none has been built on this PC")
end
local function outsideWords()
    local O = G.outside
    if O.info and O.at and os.time() - O.at <= FRESH_S then
        if O.info.open == "denied" then return "running, but Windows did not let it open the game" end
        return "answering" .. (O.info.can.swap and "" or " (read-only)")
    end
    return "not running" .. (G.startResult and (" (" .. G.startResult .. ")") or "")
end

-- ---------------------------------------------------------------- checks 3 to 5: the program, the routines, the places
local function programFits(info, block)
    if info.proto ~= N.protocol then return R.nohelper end
    if info.open == "denied" then return R.refused end
    if info.name ~= GAME_FILE or info.stamp ~= block.program.stamp or info.image ~= block.program.image then return R.version end
    if block.program.sha256 and info.sha256 ~= block.program.sha256 then return R.version end
    return nil
end
local function ours(p, info)
    local s = G.sites[p.at]
    if s and s.newBin == p.writeBin and s.oldBin == p.expectBin then return true end
    for _, j in ipairs(info.journal) do if j.at == p.at and j.new == p.write and j.old == p.expect then return true end end
    return false
end
-- Reads only. For the given patches: the helper's info, each routine's start, each place with the bytes around it.
-- Returns the states ("clean" or "ours", one per patch); or nil, why, who (the other mod, when its bytes are known).
local function inspect(to, block, patches, routines)
    local ops, plan, seen = { "op=info" }, {}, {}
    local function routine(r)
        if r and not seen[r.name or r.id] then
            seen[r.name or r.id] = true
            ops[#ops + 1] = string.format("op=read at=0x%X len=%d", r.at, r.bytes)
            plan[#plan + 1] = { routine = r }
        end
    end
    for _, r in ipairs(routines or {}) do routine(r) end
    for _, p in ipairs(patches) do routine(block.routines[p.inside]) end
    for _, p in ipairs(patches) do
        ops[#ops + 1] = string.format("op=read at=0x%X len=%d", p.at - p.window.before, p.window.before + #p.expectBin + p.window.after)
        plan[#plan + 1] = { patch = p }
    end
    local ans = exchange(to, ops)
    local info = ans and infoOf(ans[1]) or nil
    if not info then return nil, R.nohelper end
    local why = programFits(info, block)
    if why then return nil, why end
    local states = {}
    for i, step in ipairs(plan) do
        local r = ans[i + 1]
        local bin = (r.ok and r.verb == "read") and bytesOf(r.bytes) or nil
        if step.routine then
            if not bin or #bin ~= step.routine.bytes or fnv(bin) ~= step.routine.fnv then return nil, R.changed end
        else
            local p = step.patch
            local b, n, a = p.window.before, #p.expectBin, p.window.after
            if not bin or #bin ~= b + n + a or fnv(bin:sub(1, b) .. bin:sub(b + n + 1)) ~= p.window.fnv then return nil, R.changed end
            local cur = bin:sub(b + 1, b + n)
            if cur == p.expectBin then states[#states + 1] = "clean"
            elseif cur == p.writeBin and ours(p, info) then states[#states + 1] = "ours"
            elseif p.others[hexOf(cur)] then return nil, R.other, p.others[hexOf(cur)]
            else return nil, R.changed end
        end
    end
    return states
end
-- the same place wanted with other bytes (or a place that overlaps): the name of who has it
local function conflict(plugin, p)
    for _, s in pairs(G.sites) do
        if p.at < s.at + #s.oldBin and s.at < p.at + #p.expectBin and (s.at ~= p.at or s.newBin ~= p.writeBin or s.oldBin ~= p.expectBin) then
            for who in pairs(s.users) do if who ~= plugin then return who end end
            return next(s.users) or plugin
        end
    end
    return nil
end
-- (design 4.6) one byte: either helper. 2 to 8 bytes in one aligned cell: only as one atomic step, so inside only.
local function classFits(class, to) return class == "one-byte" or to == "inside" end
local function remember(plugin, id, ok, why, who)
    G.last[plugin] = G.last[plugin] or {}
    G.last[plugin][id] = { ok = ok, why = why, who = who, epoch = G.helperEpoch }
end

-- ---------------------------------------------------------------- putting back
-- One place back to its old bytes: logged first, and a checked write (the bytes must still be ours). True when the
-- record is gone: put back, or found already holding the old bytes. False: to be tried again (no helper, a save).
-- A place holding anything else is left alone, logged, and latches the fault.
local function restore(s)
    if saving() then return false end
    local to, info = chooseHelper()
    if not to or not info.can.swap then return false end
    if not logLine(string.format("write (undo) +0x%X old %s new %s via %s", s.at, s.new, s.old, to)) then return false end
    local ans = exchange(to, { string.format("op=swap at=0x%X expect=%s write=%s", s.at, s.new, s.old) })
    local r = ans and ans[1]
    if not (r and r.verb == "swap") then logLine(string.format("no answer for +0x%X: it is tried again", s.at)); return false end
    local now, found = tostring(r.now or ""):upper(), tostring(r.found or ""):upper()
    if (r.ok and now == s.old) or (not r.ok and r.why == "mismatch" and found == s.old) then
        G.sites[s.at] = nil
        logLine(string.format("done: +0x%X holds its old bytes %s again", s.at, s.old))
        disarm()
        return true
    end
    if not r.ok and r.why ~= "mismatch" then         -- the helper could not write (not: found other bytes): tried again, three times at most
        s.tries = (s.tries or 0) + 1
        if s.tries < 3 then logLine(string.format("not put back yet: +0x%X (%s); it is tried again", s.at, tostring(r.why or "?"))); return false end
    end
    G.sites[s.at] = nil
    G.lostAt = G.lostAt or {}
    G.lostAt[s.at] = true
    G.lost[#G.lost + 1] = string.format("+0x%X", s.at)
    logLine(string.format("LEFT ALONE: +0x%X holds %s, neither our %s nor the old %s (%s)", s.at, found ~= "" and found or "?", s.new, s.old, tostring(r.why or "?")))
    disarm()
    fault(string.format("the place +0x%X no longer held our bytes when it was to be put back", s.at))
    return true
end
-- every place nobody uses any more goes back
settle = function()
    local idle = {}
    for at, s in pairs(G.sites) do if next(s.users) == nil then idle[#idle + 1] = at end end
    table.sort(idle)
    for _, at in ipairs(idle) do
        local s = G.sites[at]
        if s and not restore(s) then break end       -- (no helper, or a save: the rest waits for the next pass too)
    end
    disarm()
end
dropAll = function()
    for _, s in pairs(G.sites) do s.users = {} end
    settle()
end
-- something failed: everything is put back, and the service stays off until the game is started again
fault = function(why)
    if not G.fault then
        G.fault = { why = tostring(why), at = os.date("%H:%M:%S") }
        logLine("FAULT: " .. tostring(why) .. ". Everything is put back; the service stays off for this run of the game.")
        say("stopped after a fault: " .. tostring(why))
    end
    if G.faulting then return end                    -- (a fault found while putting back after a fault: the outer pass goes on)
    G.faulting = true
    pcall(dropAll)
    G.faulting = nil
end

-- ---------------------------------------------------------------- the verbs a plugin asks (through api.native)
local V = {}
function V.ready(plugin, id)
    local block, e = find(plugin, id)
    if not block then return false, e end
    local g = gate(false)
    if g then return false, g end
    if e.kind == "field" then return false, R.notbuilt end
    local to, info = chooseHelper()
    if not to then return false, info end
    local ok, why, who
    if e.kind == "call" then
        if not info.can.call then ok, why = false, R.outside
        else ok, why = inspect(to, block, {}, { e }); ok = ok ~= nil end
    else
        local patches = patchesOf(e)
        for _, p in ipairs(patches) do
            local taken = conflict(plugin, p)
            if taken then remember(plugin, id, false, R.used .. taken); return false, R.used .. taken end
            if not classFits(p.class, to) then remember(plugin, id, false, R.outside); return false, R.outside end
        end
        if not info.can.swap then                    -- (a read-only companion: it can look, not change)
            remember(plugin, id, false, R.nohelper, "read-only")
            return false, R.nohelper
        end
        ok, why, who = inspect(to, block, patches)
        ok = ok ~= nil
    end
    remember(plugin, id, ok, why, who)
    if ok then return true end
    return false, why
end
function V.apply(plugin, id)
    local block, e = find(plugin, id)
    if not block then return false, e end
    if e.kind ~= "patch" and e.kind ~= "group" then return false, R.undeclared end
    local g = gate(false)
    if g then return false, g end
    local patches, have = patchesOf(e), true
    for _, p in ipairs(patches) do
        local s = G.sites[p.at]
        if not (s and s.newBin == p.writeBin and s.users[plugin] and s.users[plugin][p.id]) then have = false end
    end
    if have then return true end                     -- already applied for this plugin: nobody is asked anything
    if saving() then return false, R.saving end
    for _, p in ipairs(patches) do
        local taken = conflict(plugin, p)
        if taken then remember(plugin, id, false, R.used .. taken); return false, R.used .. taken end
    end
    local to, info = chooseHelper()
    if not to then return false, info end
    for _, p in ipairs(patches) do if not classFits(p.class, to) then remember(plugin, id, false, R.outside); return false, R.outside end end
    if not info.can.swap then return false, R.nohelper end
    local states, why, who = inspect(to, block, patches)
    if not states then remember(plugin, id, false, why, who); return false, why end
    -- every place of the group passed: only now the first write. The kill switch is looked for once more.
    if killSwitch() then return false, R.off end
    local written = {}
    for i, p in ipairs(patches) do
        if states[i] == "clean" then
            if not arm() or not logLine(string.format("write %s %s +0x%X old %s new %s via %s", plugin, p.id, p.at, p.expect, p.write, to)) then
                for j = #written, 1, -1 do restore(written[j]) end
                fault("the log or the session mark could not be written, so nothing was")
                return false, R.fault
            end
            local ans = exchange(to, { string.format("op=swap at=0x%X expect=%s write=%s", p.at, p.expect, p.write) })
            local r = ans and ans[1]
            local s = { at = p.at, old = p.expect, new = p.write, oldBin = p.expectBin, newBin = p.writeBin, users = {}, via = to }
            if r and r.ok and r.verb == "swap" and tostring(r.now or ""):upper() == p.write then
                G.sites[p.at] = s
                written[#written + 1] = s
                logLine(string.format("done: +0x%X reads back %s", p.at, p.write))
            else
                logLine(string.format("FAILED: +0x%X %s", p.at, r and (tostring(r.why or "not as asked") .. (r.found and (", found " .. r.found) or "")) or "no answer"))
                -- no answer: the byte may or may not be changed. The record is kept so that it is looked at and put back.
                if not r then G.sites[p.at] = s end
                for j = #written, 1, -1 do restore(written[j]) end      -- what this call wrote goes back, last first
                fault("a write did not go through (" .. plugin .. " " .. p.id .. ")")
                return false, R.fault
            end
        elseif not G.sites[p.at] then
            -- ours by the helper's own journal (a Lua state that began after the change): taken over
            arm()
            G.sites[p.at] = { at = p.at, old = p.expect, new = p.write, oldBin = p.expectBin, newBin = p.writeBin, users = {}, via = to }
            logLine(string.format("taken over: +0x%X already holds our %s (the helper's journal)", p.at, p.write))
        end
    end
    for _, p in ipairs(patches) do
        local s = G.sites[p.at]
        s.users[plugin] = s.users[plugin] or {}
        s.users[plugin][p.id] = true
        s.orphan = nil
    end
    remember(plugin, id, true)
    return true
end
function V.undo(plugin, id)
    local d = G.decl[plugin]
    if not d or not d.known[id] then return false, R.undeclared end
    if offThread() then return false, R.thread end
    -- (the plugin's uses are found by its name and the id, so undo also works where apply no longer would: switched
    -- off, after a fault, on another build. While a save is in progress or no helper answers, the use is let go
    -- now and the bytes go back at a later pass; the answer then says what it waits for.)
    local ids = { [id] = true }
    for _, b in pairs(d.blocks) do
        local e = b.ids[id]
        if e and e.kind == "group" then for _, p in ipairs(e.patches) do ids[p.id] = true end end
    end
    local waiting, let = false, {}
    for at, s in pairs(G.sites) do
        local mine = s.users[plugin]
        if mine then
            for pid in pairs(ids) do if mine[pid] then mine[pid] = nil; let[#let + 1] = at end end
            if next(mine) == nil then s.users[plugin] = nil end
        end
    end
    settle()
    for _, at in ipairs(let) do if G.sites[at] and next(G.sites[at].users) == nil then waiting = true end end
    if G.last[plugin] then G.last[plugin][id] = nil end
    if G.fault then return false, R.fault end
    if waiting then
        if saving() then return false, R.saving end
        local _, why = chooseHelper()
        return false, (type(why) == "string" and why or R.nohelper)
    end
    return true
end
function V.call(plugin, id, ...)
    local block, e = find(plugin, id)
    if not block then return false, e end
    if e.kind ~= "call" then return false, R.undeclared end
    local g = gate(true)
    if g then return false, g end
    local given, parts, at = table.pack(...), {}, 0
    for _, kind in ipairs(e.args) do
        if kind ~= "z16" then
            at = at + 1
            local v = given[at]
            if math.type(v) ~= "integer" or (kind == "p" and v == 0) then return false, R.args end
            parts[#parts + 1] = string.format("a%d=%d", #parts + 1, v)
        else
            parts[#parts + 1] = string.format("a%d=z16", #parts + 1)
        end
    end
    if given.n ~= at then return false, R.args end
    local to, info = chooseHelper()
    if not to then return false, info end
    if not info.can.call then return false, R.outside end
    local ok, why = inspect(to, block, {}, { e })
    if not ok then return false, why end
    if killSwitch() then return false, R.off end
    if not logLine(string.format("call %s %s +0x%X %s (%s) via %s", plugin, id, e.at, e.shape, table.concat(parts, " "), to)) then
        fault("the log could not be written, so nothing was called")
        return false, R.fault
    end
    local ans = exchange(to, { string.format("op=call at=0x%X shape=%s %s", e.at, e.shape, table.concat(parts, " ")) })
    local r = ans and ans[1]
    if not (r and r.ok and r.verb == "call") then
        logLine("FAILED: call " .. id .. ": " .. (r and tostring(r.why or "?") or "no answer"))
        fault("a call did not come back as asked (" .. plugin .. " " .. id .. ")")
        return false, R.fault
    end
    local ret = e.ret ~= "v" and tonumber(r.ret) or nil
    logLine("done: call " .. id .. " answered " .. tostring(r.ret or "nothing"))
    return true, ret
end
-- A field write (design 3.1 `fields`, 4.6 "outside writes to fields"): declared and checked here, not built. What
-- names the record (`where`) and the walk through the game's list want their own watched looks first.
function V.set(plugin, id, where, value)
    local block, e = find(plugin, id)
    if not block then return false, e end
    if e.kind ~= "field" then return false, R.undeclared end
    local g = gate(true)
    if g then return false, g end
    if math.type(value) ~= "integer" or value < e.min or value > e.max or where == nil then return false, R.args end
    return false, R.notbuilt
end
function V.status(plugin)
    local v = gameVersion()
    local g = gate(false)
    local to, info = chooseHelper()
    local d = G.decl[plugin]
    local declared = d ~= nil and v ~= nil and d.blocks[v.build] ~= nil
    local why = g or (not to and info) or nil
    local can = {}
    if to and not g then for k in pairs(info.can) do can[k] = true end end
    local applied = 0
    for _, s in pairs(G.sites) do if s.users[plugin] then applied = applied + 1 end end
    return { available = why == nil, why = why, helper = to, build = v and v.build or nil, can = can, declared = declared,
             inside = insideWords(), outside = outsideWords(), applied = applied, fault = G.fault and G.fault.why or nil,
             thread = type(IsInGameThread) == "function" and "checked" or "not checked (the loader gives no IsInGameThread)" }
end
-- Nothing a plugin asks ever raises into it. A failure of the service itself is a fault like any other.
N.api = {}
for name, fn in pairs(V) do
    N.api[name] = function(...)
        local r = table.pack(pcall(fn, ...))
        if r[1] then return table.unpack(r, 2, r.n) end
        pcall(fault, "the service itself failed in " .. name .. ": " .. tostring(r[2]))
        if name == "status" then return { available = false, why = R.fault, can = {} } end
        return false, R.fault
    end
end
-- the plugin stopped, was switched off or was refused: its uses are let go, and what nobody else uses is put back
function N.release(plugin)
    for _, s in pairs(G.sites) do s.users[plugin] = nil end
    G.decl[plugin], G.last[plugin] = nil, nil
    pcall(settle)
end
-- the service stops (before this file is read again): everything goes back. What cannot go back now (no helper, a
-- save in progress) stays on record in Bridge.G.native, and the next copy of this file puts it back from its pass.
function N.stop()
    for _, s in pairs(G.sites) do s.users = {} end
    pcall(settle)
end

-- ---------------------------------------------------------------- what the player sees: one quiet line per group
-- { id, title, state = "on" | "ready" | "off" | "unavailable", text (English), key (the line's pattern), args, instead }
-- The Settings tab shows the pattern in the player's language; `text` goes to the compat log and the status commands.
local LINE = {
    on = "{what}: on.",
    onNoHelper = "{what}: on. The helper is not running, so it stays on until the game is closed.",
    ready = "{what}: ready.",
    off = "{what}: off (the native helper is switched off).",
    killed = "{what}: off (the file native_off.txt is there).",
    fault = "{what}: not available (stopped after a fault; it stays off until the game is started again).",
    version = "{what}: not available on this game version (build {build}).",
    nohelper = "{what}: not available (the helper is not running).",
    refused = "{what}: not available (Windows did not let the helper work).",
    changed = "{what}: not available (the game's code at that place is not what the mod expects).",
    other = "{what}: not available (another mod, {who}, has changed the same place).",
    otherUnknown = "{what}: not available (another mod has changed the same place).",
    outside = "{what}: not available (it needs the helper that runs inside the game).",
    readonly = "{what}: not available (the helper was started read-only).",
    used = "{what}: not available ({who} uses the same place with other values).",
    undeclared = "{what}: not available (the mod's own data for it was not accepted).",
}
N.LINE = LINE
local function lineFor(plugin, d, id, v)
    local title, instead, e = nil, nil, nil
    local b = v and d.blocks[v.build]
    if b then e = b.ids[id] end
    for _, blk in pairs(d.blocks) do
        local x = blk.ids[id]
        if x and x.kind == "group" then title, instead = title or x.title, instead or x.instead end
    end
    title = title or (id:gsub("_", " "):gsub("^%l", string.upper))
    local key, args, state = nil, { what = title }, "unavailable"
    local used, sitesHeld = e ~= nil, 0
    for _, p in ipairs(e and e.patches or {}) do
        local s = G.sites[p.at]
        if s and s.users[plugin] then sitesHeld = sitesHeld + 1 else used = false end
    end
    local to, hwhy = chooseHelper()
    local last = (G.last[plugin] or {})[id]
    if used and sitesHeld > 0 then key, state = to and "on" or "onNoHelper", "on"
    elseif not G.on then key, state = "off", "off"
    elseif G.killed then key, state = "killed", "off"
    elseif G.fault then key = "fault"
    elseif not e then key, args.build = "version", v and v.build or "unknown"
    elseif b.program.size and v.exeSize and b.program.size ~= v.exeSize then key, args.build = "version", v.build
    elseif not to then key = hwhy == R.refused and "refused" or "nohelper"
    elseif last and last.ok == false then
        if last.why == R.version then key, args.build = "version", v.build
        elseif last.why == R.refused then key = "refused"
        elseif last.why == R.other then key, args.who = last.who and "other" or "otherUnknown", last.who
        elseif last.why == R.outside then key = "outside"
        elseif last.why == R.nohelper then key = last.who == "read-only" and "readonly" or "nohelper"
        elseif tostring(last.why):sub(1, #R.used) == R.used then key, args.who = "used", last.why:sub(#R.used + 1)
        else key = "changed" end
    else key, state = "ready", "ready" end
    local text = fillIn(LINE[key], args)
    local unavailable = state ~= "on" and state ~= "ready"
    if unavailable and instead then text = text .. " " .. instead end
    return { id = id, title = title, state = state, key = LINE[key], args = args, text = text, instead = unavailable and instead or nil }
end
function N.lines(plugin)
    local d = G.decl[plugin]
    if not d then return {} end
    local ids, seen = {}, {}
    for _, b in pairs(d.blocks) do for _, id in ipairs(b.groups) do if not seen[id] then seen[id] = true; ids[#ids + 1] = id end end end
    table.sort(ids)
    local v, out = gameVersion(), {}
    for _, id in ipairs(ids) do out[#out + 1] = lineFor(plugin, d, id, v) end
    if #d.errors > 0 and #ids == 0 then
        local title = tostring(d.title)
        out[1] = { id = "", title = title, state = "unavailable", key = LINE.undeclared, args = { what = title }, text = fillIn(LINE.undeclared, { what = title }) }
    end
    return out
end
-- for compat.lua's nice.native: is there something to say about this group? Nothing when it is on, ready, or off
-- because the player has the service switched off: that is no change of the game's.
function N.groupState(plugin, id)
    local d = G.decl[plugin]
    if not d then return true end
    local l = lineFor(plugin, d, id, gameVersion())
    if l.state == "on" or l.state == "ready" or (l.state == "off" and not G.killed) then return true end
    return false, l.text
end
-- the service's own line (the Settings tab, under "Native helper"; N.sessionLine may add one more after it)
function N.ownLine()
    if G.fault then return "Stopped after a fault ({why}). Everything was put back; it stays off until the game is started again.", { why = G.fault.why } end
    if G.killed then return "Off: the file native_off.txt is in the mod's io folder." end
    if not G.on then return nil end
    local to = chooseHelper()
    local n = 0
    for _ in pairs(G.sites) do n = n + 1 end
    if to == "inside" then return "The helper inside the game is answering. Places changed now: {n}.", { n = n } end
    if to == "outside" then return "The helper beside the game is answering. Places changed now: {n}.", { n = n } end
    if G.outside.info and G.outside.info.open == "denied" and G.outside.at and os.time() - G.outside.at <= FRESH_S then return "Windows did not let the helper open the game." end
    if G.inside.state == "refused" then return "Windows did not let the helper load, and no other helper is running." end
    return "No helper is running."
end

-- ---------------------------------------------------------------- the pass (every 3 s, on the core's clock)
-- the outside companion is asked "are you there?" without waiting: the answer is picked up at the next pass. The
-- request also carries the service's time, which is the heartbeat the companion's dead-man rule watches.
local function pingCollect()
    local P = G.ping
    if not P then return end
    local ans = parseAnswer(fs.read(ANS), P.id, 1 + #P.sites)
    if not ans then
        if os.time() - P.at > FRESH_S then G.ping = nil end
        return
    end
    G.ping = nil
    local info = infoOf(ans[1])
    if not info or info.proto ~= N.protocol then return end
    outsideSeen(info)
    adopt(info)
    -- the places changed when the look was sent: do they still hold our bytes? (a "later check", design 4.9)
    for i, at in ipairs(P.sites) do
        local s, r = G.sites[at], ans[i + 1]
        local bin = (r.ok and r.verb == "read") and bytesOf(r.bytes) or nil
        if s and bin and s.via == "outside" and bin ~= s.newBin then
            G.sites[at] = nil
            if bin == s.oldBin then
                logLine(string.format("+0x%X holds its old bytes again (put back by the helper itself)", at))
                disarm()
            else
                G.lostAt = G.lostAt or {}
                G.lostAt[at] = true
                G.lost[#G.lost + 1] = string.format("+0x%X", at)
                logLine(string.format("LEFT ALONE: +0x%X holds %s, neither our %s nor the old %s", at, hexOf(bin), s.new, s.old))
                fault(string.format("the place +0x%X no longer holds our bytes", at))
            end
        end
    end
end
local function pingSend()
    local ops, sites = { "op=info" }, {}
    for at, s in pairs(G.sites) do
        if s.via == "outside" then ops[#ops + 1] = string.format("op=read at=0x%X len=%d", at, #s.newBin); sites[#sites + 1] = at end
    end
    local id = request("outside", ops)
    G.ping = id and { id = id, sites = sites, at = os.time() } or nil
end
-- Switched on and nobody answering: the companion's launcher is started, hidden, ONCE per game start, the way the
-- editor plugin starts its watcher (os.execute of `start "" /min powershell ... -File`). A line is on disk before.
-- Never from a hook (this runs on the core's clock), never again in the same run whatever came of it.
local function maybeStart()
    if G.startTried or not G.on then return end
    if G.outside.at and os.time() - G.outside.at <= FRESH_S then return end      -- one is there (it may be one Windows keeps from the game)
    if os.time() - (G.onSince or os.time()) < START_AFTER_S then return end
    G.startTried = true
    local launcher, ioDir = winPath(LAUNCHER), winPath(Bridge.io):gsub("\\+$", "")
    if not fs.exists(LAUNCHER) then G.startResult = "the launcher is not at " .. launcher; return end
    if not passable(launcher) or not passable(ioDir) then G.startResult = "a path holds a character (\" or %) that cannot be handed to cmd.exe"; return end
    local ps = (os.getenv("SystemRoot") or "C:\\Windows") .. "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
    local cmd = 'start "" /min "' .. ps .. '" -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden'
        .. ' -File "' .. launcher .. '" -Io "' .. ioDir .. '" -Write'
    if not logLine("starting the companion (once per game start): " .. cmd) then G.startResult = "the log could not be written, so nothing was started"; return end
    local ok, a, b, c = pcall(SEAM.execute or os.execute, cmd)
    G.startResult = ok and ("started hidden [" .. tostring(a) .. " " .. tostring(b) .. " " .. tostring(c) .. "]") or ("could not start it: " .. tostring(a))
    G.startCommand = cmd
    logLine("the companion's start: " .. G.startResult)
end
-- one group a pass is looked at (reads only) when a helper has appeared, so that its line says what is true
local function verifyOne()
    for plugin, d in pairs(G.decl) do
        local v = gameVersion()
        local b = v and d.blocks[v.build]
        for _, id in ipairs(b and b.groups or {}) do
            local last = (G.last[plugin] or {})[id]
            if not last or last.epoch ~= G.helperEpoch then N.api.ready(plugin, id); return end
        end
    end
end
-- the lines of a plugin changed: its contract is checked again, so the compat log and compat_status say the same
local function sayLines()
    G.said = G.said or {}
    for plugin, d in pairs(G.decl) do
        local parts = {}
        for _, l in ipairs(N.lines(plugin)) do parts[#parts + 1] = l.text end
        local sig = table.concat(parts, " | ")
        if G.said[plugin] ~= sig then
            G.said[plugin] = sig
            pcall(function() Bridge.commands.compat_recheck({ module = d.feature }) end)
        end
    end
end
function N.tick()
    if not G.on and next(G.sites) == nil then return end             -- off, and nothing left to put back: nothing at all
    sessionStart()
    killSwitch()
    -- in use: switched on and no kill switch file. Otherwise a helper is only looked for while something is still to
    -- be put back.
    local active = G.on and not G.killed
    pingCollect()
    if active then insideLook() end
    settle()
    local to = chooseHelper()
    if active and not G.fault then
        if to then verifyOne() else maybeStart() end
    end
    if to ~= "inside" and (active or next(G.sites) ~= nil) then pingSend() end
    sayLines()
end
-- the setting, read when this file is loaded and whenever the mod looks at its settings and files again
function N.refresh()
    local on = false
    if D and D.settings then
        local ok, cfg = pcall(D.settings, "native", SCHEMA)
        on = ok and type(cfg) == "table" and cfg.ENABLED == true
    end
    if on and not G.on then
        G.on, G.onSince = true, os.time()
        sessionStart()
        logLine("the native helper is switched on")
    elseif not on and G.on then
        G.on = false
        logLine("the native helper is switched off: everything is put back")
        dropAll()
        -- (the count of sessions that ended with a change in place starts again: the player has read the line and
        -- acted on it. Not while a place is still to be put back: then the mark stays until it is.)
        if (G.streak or 0) >= 2 and next(G.sites) == nil then G.streak = 0; fs.write(SESSION, "clean\n") end
    end
    return G.on == true
end

-- ---------------------------------------------------------------- status and the manual steps (the bridge, the editor)
function Bridge.commands.native_status()
    local v = gameVersion()
    local to, why = chooseHelper()
    local sites, plugins = {}, {}
    for at, s in pairs(G.sites) do
        local users = {}
        for who in pairs(s.users) do users[#users + 1] = who end
        table.sort(users)
        sites[#sites + 1] = { at = string.format("+0x%X", at), old = s.old, new = s.new, users = users, via = s.via }
    end
    table.sort(sites, function(a, b) return a.at < b.at end)
    for plugin, d in pairs(G.decl) do
        local builds, lines = {}, {}
        for b in pairs(d.blocks) do builds[#builds + 1] = b end
        table.sort(builds)
        for _, l in ipairs(N.lines(plugin)) do lines[#lines + 1] = l.text end
        plugins[#plugins + 1] = { plugin = plugin, builds = builds, lines = lines, problems = d.errors }
    end
    table.sort(plugins, function(a, b) return a.plugin < b.plugin end)
    return { feature = "native", on = G.on == true, killSwitch = G.killed == true, sessionNote = N.sessionLine() or "", fault = G.fault and G.fault.why or "none",
        build = v and v.build or "not read yet", helper = to or "none", why = (not to) and why or "", inside = insideWords(), outside = outsideWords(),
        companionStart = G.startResult or "not tried", sites = sites, leftAlone = G.lost, plugins = plugins, sessionsEndedWithAChangeInARow = G.streak or 0,
        saving = saving(), log = winPath(LOG) }
end
-- One step per request; without go = true a step only says what it would do. Each is one of the live looks owed.
--   look           the chosen helper is asked for its info (reads only)
--   verify         { file = "native/data/<name>.lua" }: every routine and place of that data, read and compared
--                  (reads only; the design's step 2)
--   probe_inside   loads the do-nothing probe DLL with package.loadlib (a kind of call we have never made); with
--                  call = true it is also called once. OFF unless go = true is given by hand.
function Bridge.commands.native_step(args)
    args = args or {}
    local step = tostring(args.step or "")
    if step == "" then return { ok = true, steps = { "look", "verify", "probe_inside" }, note = "one step per request; without go = true a step only says what it would do" } end
    if step == "probe_inside" then
        local path = winPath(PROBE_DLL)
        if args.go ~= true then
            return { ok = true, would = "package.loadlib(\"" .. path .. "\", \"" .. PROBE_ENTRY .. "\") inside pcall" .. (args.call == true and ", then one call of what it gives" or " (call = true: then one call of what it gives)"),
                     there = fs.exists(PROBE_DLL), note = "a new kind of call: loading any DLL into the game is a first for us. Save first; add go = true to do it" }
        end
        if not fs.exists(PROBE_DLL) then return { ok = false, error = "the probe is not at " .. path .. " (build it with native\\inside\\build-probe.cmd)" } end
        logLine("probe: package.loadlib " .. path .. " " .. PROBE_ENTRY)
        local okL, fn, err, how = pcall(package.loadlib, path, PROBE_ENTRY)
        logLine("probe: loadlib answered " .. tostring(okL) .. " " .. type(fn) .. " " .. tostring(err) .. " " .. tostring(how))
        local out = { ok = okL and type(fn) == "function", loaded = type(fn), error = (not okL) and tostring(fn) or err, how = how }
        if out.ok and args.call == true then
            logLine("probe: calling the probe's one function")
            local okC, r = pcall(fn)
            logLine("probe: the call answered " .. tostring(okC) .. " " .. tostring(r))
            out.called, out.result = okC, tostring(r)
        end
        return out
    end
    if step ~= "look" and step ~= "verify" then return { ok = false, error = "no step " .. step } end
    local g = gate(false)
    local to, info = chooseHelper()
    if step == "look" then
        if args.go ~= true then return { ok = true, would = "ask the helper (" .. tostring(to or "none answering") .. ") for its info; reads only", gate = g or "open" } end
        if g then return { ok = false, error = g } end
        if not to then return { ok = false, error = info } end
        local ans = exchange(to, { "op=info" })
        local i = ans and infoOf(ans[1])
        if not i then return { ok = false, error = R.nohelper } end
        return { ok = true, helper = to, pid = i.pid, name = i.name, base = i.base, stamp = i.stamp and string.format("0x%X", i.stamp), image = i.image and string.format("0x%X", i.image), open = i.open, sha256 = i.sha256 }
    end
    local file = tostring(args.file or "")
    if not file:match("^[%w_/%-]+%.lua$") then return { ok = false, error = "file = a .lua file under the mod's folder, for example native/data/offroad_26185246.lua" } end
    local text = Bridge.readFile(Bridge.dir .. file)
    local chunk = text and load(text, "=" .. file, "t", {})
    local okD, decl = false, nil
    if chunk then okD, decl = pcall(chunk) end
    if not okD or type(decl) ~= "table" then return { ok = false, error = "that file does not give a table" } end
    local v = gameVersion()
    local block, errs = validateBlock(v and v.build or "?", v and decl[v.build])
    if not block then return { ok = false, error = v and "no usable block for build " .. v.build or "the game's build is not read yet", problems = errs } end
    if args.go ~= true then return { ok = true, would = "read every routine start and every place of " .. file .. " for build " .. v.build .. " and compare; reads only", gate = g or "open", helper = to or "none answering" } end
    if g then return { ok = false, error = g } end
    if not to then return { ok = false, error = info } end
    local rows, names = {}, {}
    for name in pairs(block.routines) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local ok, why = inspect(to, block, {}, { block.routines[name] })
        rows[#rows + 1] = { what = "routine " .. name, at = string.format("+0x%X", block.routines[name].at), result = ok and "matches" or tostring(why) }
    end
    names = {}
    for id, e in pairs(block.ids) do if e.kind == "patch" then names[#names + 1] = id end end
    table.sort(names)
    for _, id in ipairs(names) do
        local ok, why = inspect(to, block, { block.ids[id] })
        rows[#rows + 1] = { what = "place " .. id, at = string.format("+0x%X", block.ids[id].at), result = ok and ("matches (" .. ok[1] .. ")") or tostring(why) }
    end
    for _, r in ipairs(rows) do logLine("verify " .. file .. ": " .. r.what .. " " .. r.at .. ": " .. r.result) end
    return { ok = true, build = v.build, helper = to, rows = rows }
end

-- for the desk tests: the pure parts
if Bridge.TESTKIT then N.test = { fnv = fnv, hexOf = hexOf, bytesOf = bytesOf, validateBlock = validateBlock, G = G } end

-- on the core's clock and bus. The bus handler runs inside the game's own save call (the core's save hook): it only
-- notes the time.
if D and D.every then
    D.every("native", "tick", 3, function() local S = Bridge.Native; if S and S.tick then S.tick() end end)
end
if D and D.on then
    D.on("game.saved", "native", function() local g = Bridge.G.native; if g then g.saveAt = os.time() end end)
end

Bridge.Native = N
N.refresh()
return N
