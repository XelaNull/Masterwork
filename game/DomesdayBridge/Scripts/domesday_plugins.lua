-- domesday_plugins.lua: the plugin loader and the plugin API (PLATFORM.md phase 3, begun 2026-12-01).
-- Loaded by commands.lua after the core and the warehouse, and again whenever its text changes. State: Bridge.G.plug.
--
-- A plugin is a folder:   <mod>\plugins\<name>\plugin.lua     listed by name in   <mod>\plugins\plugins.txt
-- plugin.lua returns a table:
--     return {
--         name = "<name>",  title = "...",  version = "1.0.0",  api = "1",  about = "...",  author = "...",
--         settings = { KEY = { type = "number"|"bool"|"text", default = ..., text = "what it means" } },   (optional;
--                                              -- the row's own fields, label, step, unit ...: P.settingsSchema below)
--         enums = { { "ETaskType", "PlantTree", 57 }, ... },   (optional: the game's numbers it relies on; enumCheck below)
--         native = { ["<Steam build>"] = { ... } },   (optional: what it would like of the native service; nativeDeclare below)
--         needsCore = "1.2.0",                        (optional: the framework version it needs at least; coreCheck below)
--         start =function(api) ... end,      -- required: register what the plugin does
--         stop  = function(api) ... end,      -- optional: tidy up (its handlers are removed for it anyway)
--     }
-- The `api` handed to start() is the plugin's own handle on the platform: everything it registers carries the
-- plugin's name, so a plugin can be switched off, reloaded or set aside after errors without touching anything else.
-- The reference is game\PLUGINS.md. Rules kept here for every plugin:
--   * all plugin code runs on the game thread, from the core's clocks: no timers or threads of its own;
--   * a handler that fails 5 times in a row is set aside (the core's guard); a start() that fails leaves the
--     plugin "failed" with its error shown, and nothing of it running;
--   * writes to the game go only through levers that are proven on this game build (api.pull).

local P = {}
local D = Bridge.Domesday
if not D then return P end
Bridge.G.plug = Bridge.G.plug or {}
local G = Bridge.G.plug
G.list = G.list or {}                 -- name -> { state, def, api, err, log, text, loadedAt, commands, services, pulls }
local DIR = Bridge.dir .. "plugins/"
local LIST = DIR .. "plugins.txt"
local API_MAJOR = tonumber(tostring(D.version):match("^(%d+)")) or 1
local valid = Bridge.valid
local function num(v) v = tonumber(v); return v or 0 end
local function log(t) if Bridge.log then Bridge.log("plugins: " .. tostring(t)) end end

-- ---------------------------------------------------------------- levers a plugin can pull
-- Each does one kind of write that is proven on this game build (the core's lever registry says which), the
-- proven way, and returns what it did. args are plain values. More are added as they are proven.
local function me() local p = Bridge.playerPawn and Bridge.playerPawn(true); return valid(p) and p or nil end
local function myBuildings(types)
    local p = me(); if not p then return {} end
    local meName, out = p:GetFullName(), {}
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not b:IsValid() then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local t = math.floor(num(b.Data.bType))
            if types and not types[t] then return end
            out[#out + 1] = { obj = b, type = t, built = b.Data.constructed ~= false }
        end)
    end
    return out
end
local STOREHOUSES = { [72] = true, [99] = true }
local GRANARIES = { [80] = true, [68] = true }          -- (the numbers the herds' and the companies' own gives use)
-- store.give with a region or a kind of store named (2026-12-13). The region is told the way the herds and the
-- companies tell it: the building's own Region, by its full name. `region` is the region object, or its key as a
-- plugin keeps it: the region's full name, or that name without its first word (the path). `store` is "storehouse"
-- (72, 99; what the lever always used) or "granary" (80, 68). Goods never go to another region than the one asked
-- for: no such store there is an error, not a reason to look elsewhere.
local function giveWhere(a, item, n)
    local kind = a.store == nil and "storehouse" or a.store
    if kind ~= "storehouse" and kind ~= "granary" then error("store.give: store is \"storehouse\" or \"granary\"") end
    local key = nil
    if a.region ~= nil then
        if type(a.region) == "string" then key = a.region
        elseif valid(a.region) then pcall(function() key = a.region:GetFullName() end) end
        if type(key) ~= "string" or key == "" then error("store.give: region is a region of the game, or its key (its full name or path)") end
    end
    for _, s in ipairs(myBuildings(kind == "granary" and GRANARIES or STOREHOUSES)) do
        local here = s.built
        if here and key then
            here = false
            pcall(function()
                local reg = s.obj.Region
                if not valid(reg) then return end
                local full = reg:GetFullName()
                here = full == key or (full:gsub("^%S+%s+", "")) == key
            end)
        end
        if here then
            s.obj:addToInventory({ Type = item, amt = n })
            local where = kind == "granary" and "the granary" or (s.type == 99 and "the large storehouse" or "the storehouse")
            return { item = item, amount = n, where = where, store = kind, region = key }
        end
    end
    error("you have no finished " .. kind .. (key and " in that region" or "") .. " to put it in")
end
local IMPL = {
    -- goods into the player's storehouse: { item = <goods number>, amount = 1..500 }
    -- optional: region = <the region, or its key>, store = "storehouse" | "granary" (giveWhere above); with neither,
    -- the first finished storehouse of the player's in any region, exactly as before
    ["store.give"] = function(a)
        local item, n = math.floor(num(a.item)), math.floor(num(a.amount))
        if item <= 0 then error("store.give needs item = a goods number (216 is firewood)") end
        if n < 1 or n > 500 then error("store.give takes amount 1 to 500") end
        if a.region ~= nil or a.store ~= nil then return giveWhere(a, item, n) end
        for _, s in ipairs(myBuildings(STOREHOUSES)) do
            if s.built then
                s.obj:addToInventory({ Type = item, amt = n })
                return { item = item, amount = n, where = s.type == 99 and "the large storehouse" or "the storehouse" }
            end
        end
        error("you have no finished storehouse to put it in")
    end,
    -- pause or wake every workplace of one kind: { type = <building number>, pause = true|false }
    ["building.sleep"] = function(a)
        local t, pause, n = math.floor(num(a.type)), a.pause ~= false, 0
        for _, b in ipairs(myBuildings({ [t] = true })) do
            if b.built then
                local okc, can = pcall(function() return b.obj:canSleep() end)
                if (not pause or (okc and can == true)) and pcall(function() b.obj:setSleep(pause) end) then n = n + 1 end
            end
        end
        return { type = t, pause = pause, buildings = n }
    end,
}

-- ---------------------------------------------------------------- a plugin's settings, as the platform keeps them
-- What is kept of one entry of a plugin's `settings` (PLUGINS.md, "Settings"): type, default, min, max, text and hide
-- as always, and since 2026-12-13 what the setting's row on the game's Settings > Mods tab is made from. Each of the
-- new fields is optional, and one of the wrong kind is dropped, so a plugin that sets none gets the row it always had
-- (the lesson: knowledge\techniques\settings-declared-in-a-data-file.md):
--   label    a short name for the row; `text` is then the line under it
--   step     the slider's step, in the numbers shown
--   unit     after the number: "days", "s", "%", "x" (a multiple: shown with the multiple sign), or a word of the plugin's own
--   scale    shown = value x scale (a value 0.2 with scale 100 and unit "%" reads 20%); min and max stay the value's own
--   choices  a text setting with a row of buttons: { { value, label }, ... }, also { value = , label = } or a bare text
--   group    the heading the row stands under
--   order    its place among the plugin's rows (lower first)
--   since    the plugin version the setting came with (the row says so while that is the plugin's version)
function P.settingsSchema(settings)
    local schema = {}
    if type(settings) ~= "table" then return schema end
    local function text(v) return type(v) == "string" and v ~= "" end
    local function size(v) return type(v) == "number" and v > 0 and v < math.huge end
    for k, s in pairs(settings) do
        if type(k) == "string" and type(s) == "table" then
            -- (hide = true: a developer's setting, kept off the game's Settings > Mods tab; the editor shows it)
            local e = { type = s.type, default = s.default, min = s.min, max = s.max, text = s.text, hide = s.hide }
            if text(s.label) then e.label = s.label end
            if size(s.step) then e.step = s.step end
            if text(s.unit) then e.unit = s.unit end
            if size(s.scale) then e.scale = s.scale end
            if text(s.group) then e.group = s.group end
            if type(s.order) == "number" and s.order == s.order then e.order = s.order end
            if text(s.since) or type(s.since) == "number" then e.since = tostring(s.since) end
            if type(s.choices) == "table" then
                local list = {}
                for _, c in ipairs(s.choices) do
                    local v, l = c, nil
                    if type(c) == "table" then v, l = c.value or c[1], c.label or c[2] end
                    if text(v) then list[#list + 1] = { v, text(l) and l or v } end
                end
                if #list > 0 then e.choices = list end
            end
            schema[k] = e
        end
    end
    return schema
end

-- ---------------------------------------------------------------- the game's numbers a plugin relies on
-- A plugin names the enum numbers its code holds:  enums = { { "ETaskType", "PlantTree", 57 }, ... }  (PLUGINS.md).
-- They are checked when the plugin starts, by compat.lua's checkEnums (the read a contract's `enums` have always
-- had: the enum by its path, the name it gives the number). A number the plugin acts on that now means something
-- else refuses the plugin with the reason, as a contract switches a feature off; one marked warn = true only says
-- so. Nothing is refused when the check itself cannot be made (compat.lua unreadable, the checks switched off).
-- commands.lua reads compat.lua at its first pass, which comes after the plugins' first start: so it is read here
-- when Bridge.compat is not there yet (or is an older one without checkEnums), and kept until its text changes.
local function compatLib()
    if Bridge.compat and type(Bridge.compat.checkEnums) == "function" then return Bridge.compat end
    local text = Bridge.readFile(Bridge.dir .. "Scripts/compat.lua")
    if not text then return nil end
    if G.compatText ~= text then
        G.compatText, G.compatLib = text, nil
        local chunk = load(text, "=compat.lua", "t", _ENV)
        local ok, lib = false, nil
        if chunk then ok, lib = pcall(chunk) end
        if ok and type(lib) == "table" and type(lib.checkEnums) == "function" then G.compatLib = lib end
    end
    return G.compatLib
end
-- one line in io\compat_log.txt (the file commands.lua keeps for what a game update switched off), once per text
local function compatSay(name, text)
    G.said = G.said or {}
    if G.said[name] == text then return end
    G.said[name] = text
    pcall(function()
        if not Bridge.io then return end
        local f = io.open(Bridge.io .. "compat_log.txt", "a")
        if f then f:write(os.date("%Y-%m-%d %H:%M:%S ") .. text .. "\n"); f:close() end
    end)
end
-- returns the refusal (text) or nil; rec.warnings gets what is only worth saying
local function enumCheck(rec, list)
    rec.warnings = {}
    if type(list) ~= "table" or #list == 0 then return nil end
    if ((Bridge.G.compat or {}).settings or {}).CHECKS_ON == false then return nil end     -- the player switched the update checks off
    local okL, lib = pcall(compatLib)
    if not okL or not lib then rec.warnings[1] = "its enum numbers were not checked: Scripts/compat.lua could not be read"; return nil end
    local ok, res = pcall(lib.checkEnums, list)
    if not ok or type(res) ~= "table" then rec.warnings[1] = "its enum numbers were not checked: " .. tostring(res); return nil end
    for _, w in ipairs(res.warnings or {}) do rec.warnings[#rec.warnings + 1] = "the game changed: " .. tostring(w) .. " (the plugin only reports with this number, so it still runs)" end
    for _, e in ipairs(res.errors or {}) do rec.warnings[#rec.warnings + 1] = "its enum numbers could not be fully checked: " .. tostring(e) end
    local m = res.missing or {}
    if #m == 0 then return nil end
    return "the game changed: " .. table.concat(m, "; ")
end
P.enumCheck = enumCheck

-- ---------------------------------------------------------------- the framework version a plugin needs (2026-12-13)
-- `api = "1"` names the API a plugin was written for: the major number, within which calls are only ever added. A
-- plugin that uses a call added later says from which version of the framework on it works:
--     needsCore = "1.2.0"          (compared with what the plugin reads as api.coreVersion)
-- A framework older than that refuses the plugin when it starts: nothing of it runs, and its line on the Mods page
-- names both numbers, as the refusal over a moved enum number does (enumCheck above). The numbers are compared part by
-- part ("1.10.0" is newer than "1.9.3"); a part left out counts as 0 ("1.2" is "1.2.0").
-- A needsCore that is not a version ("soon", the number 1.2) cannot be compared: the plugin runs, and its card says so.
local function versionParts(v)
    if type(v) ~= "string" then return nil end
    local a, b, c = v:match("^%s*(%d+)%s*$")
    if not a then a, b = v:match("^%s*(%d+)%.(%d+)%s*$") end
    if not a then a, b, c = v:match("^%s*(%d+)%.(%d+)%.(%d+)%s*$") end
    if not a then return nil end
    return { tonumber(a), tonumber(b) or 0, tonumber(c) or 0 }
end
-- is version `have` at least version `want`? true or false; nil when either is not a version
function P.versionAtLeast(have, want)
    local h, w = versionParts(have), versionParts(want)
    if not (h and w) then return nil end
    for i = 1, 3 do
        if h[i] ~= w[i] then return h[i] > w[i] end
    end
    return true
end
-- returns the refusal (text) or nil, and what is only worth saying (text) or nil
local function coreCheck(def)
    local want = def.needsCore
    if want == nil then return nil end
    local enough = P.versionAtLeast(D.version, want)
    if enough == nil then return nil, "its needsCore (" .. tostring(want) .. ") is not a version such as \"1.2.0\", so it was not checked" end
    if enough then return nil end
    return "needs Domesday " .. tostring(want) .. " or newer; this is " .. tostring(D.version)
end
P.coreCheck = coreCheck

-- ---------------------------------------------------------------- the native service (2026-12-13)
-- Scripts\domesday_native.lua (game\research\native_service_design_2026-12-13.md): a plugin states as data what it
-- would like changed inside the game's own program, and the service checks, logs, writes and puts back. The file is
-- read here (commands.lua does not know it) and kept until its text changes; before a changed copy is read, the old
-- one puts everything back (its stop). A plugin gets it as api.native, and declares its needs in plugin.lua:
--     native = { ["26185246"] = { program = ..., routines = ..., patches = ..., groups = ... } }     (PLUGINS.md)
-- or  native = "native.lua"    a data file beside plugin.lua that returns that table.
-- A need that cannot be met never refuses the plugin: the plugin must work without the service. What is wrong with
-- a declaration is a line on the plugin's card. A plugin that declares nothing is started exactly as before.
local function nativeData(rec)
    local n = rec.def.native
    if type(n) ~= "string" then return n end
    if not n:match("^[%w_]+%.lua$") then return nil, "native = \"" .. n .. "\" is not a file name of letters, digits and _ that ends in .lua" end
    local text = Bridge.readFile(DIR .. rec.name .. "/" .. n)
    if not text then return nil, "no file plugins/" .. rec.name .. "/" .. n end
    local chunk, err = load(text, "=" .. rec.name .. "/" .. n, "t", {})        -- data only: it runs with nothing in reach
    if not chunk then return nil, n .. ": " .. tostring(err) end
    local ok, t = pcall(chunk)
    if not ok or type(t) ~= "table" then return nil, n .. " must return a table" end
    return t
end
-- each of the plugin's groups is a `nice.native` entry of its contract (compat.lua): a native part that is not
-- available is then a line in compat_status and io\compat_log.txt, and never switches the plugin off.
-- groups = nil: the plugin stopped, and the entry goes. (Kept in Bridge.G.nativeNice, so a compat.lua that is read
-- again finds them: its last lines.)
local function nativeContract(rec, groups)
    local feature = (rec.def and rec.def.feature) or rec.name
    Bridge.G.nativeNice = Bridge.G.nativeNice or {}
    local reg = (groups and #groups > 0) and { plugin = rec.name, groups = groups, about = (rec.def and rec.def.title) or rec.name } or nil
    Bridge.G.nativeNice[feature] = reg
    for _, lib in ipairs({ Bridge.compat or false, G.compatLib or false }) do
        if lib and type(lib.registerNative) == "function" then pcall(lib.registerNative, feature, reg) end
    end
    pcall(function() Bridge.commands.compat_recheck({ module = feature }) end)
end
-- returns what was wrong with the declaration, as lines for the plugin's card (none: all of it was accepted)
local function nativeDeclare(rec)
    local lib, problems = Bridge.Native, {}
    local data, why = nativeData(rec)
    rec.native = true
    if not (lib and type(lib.declare) == "function") then problems[1] = "its native needs were not looked at: Scripts/domesday_native.lua could not be read"
    elseif data == nil then problems[1] = "its native needs were not accepted: " .. tostring(why)
    else
        local ok, errs = pcall(lib.declare, rec.name, data, { title = rec.def.title, feature = rec.def.feature })
        if not ok then problems[1] = "its native needs were not accepted: " .. tostring(errs)
        else for _, e in ipairs(errs or {}) do problems[#problems + 1] = "its native needs were not accepted: " .. tostring(e) end end
    end
    local groups = {}
    pcall(function() for _, l in ipairs(lib.lines(rec.name)) do if l.id ~= "" then groups[#groups + 1] = l.id end end end)
    nativeContract(rec, groups)
    return problems
end
local function nativeRelease(rec)
    if not rec.native then return end
    rec.native = nil
    if Bridge.Native and type(Bridge.Native.release) == "function" then pcall(Bridge.Native.release, rec.name) end
    pcall(nativeContract, rec, nil)
end
local function nativeLib()
    local text = Bridge.readFile(Bridge.dir .. "Scripts/domesday_native.lua")
    if not text then return Bridge.Native end
    if G.nativeText ~= text then
        if Bridge.Native and type(Bridge.Native.stop) == "function" then pcall(Bridge.Native.stop) end
        G.nativeText = text
        local chunk, err = load(text, "=domesday_native", "t", _ENV)
        local ok, lib = false, err
        if chunk then ok, lib = pcall(chunk) end
        if ok and type(lib) == "table" and type(lib.api) == "table" then
            Bridge.Native = lib
            log("native service loaded")
            -- the plugins that are running declared their needs to the copy before: said again to this one
            for _, rec in pairs(G.list) do
                if rec.state == "running" and rec.def and rec.def.native ~= nil then pcall(nativeDeclare, rec) end
            end
        else
            log("native service could not be loaded: " .. tostring(lib))       -- the copy before (or none) stays
        end
    elseif Bridge.Native and type(Bridge.Native.refresh) == "function" then
        pcall(Bridge.Native.refresh)                                            -- its one setting may have changed
    end
    return Bridge.Native
end
-- The spare copy of the settings and records outside the loader's folder (Scripts\domesday_mirror.lua, 2026-12-13):
-- read here the way the native service is, when its text changed; otherwise its one setting is looked at again.
-- It has nothing to do with plugins beyond that: a plugin's store is one of the files it copies, by itself.
local function mirrorLib()
    local text = Bridge.readFile(Bridge.dir .. "Scripts/domesday_mirror.lua")
    if not text then return Bridge.Mirror end
    if G.mirrorText ~= text then
        if Bridge.Mirror and type(Bridge.Mirror.stop) == "function" then pcall(Bridge.Mirror.stop) end
        G.mirrorText = text
        local chunk, err = load(text, "=domesday_mirror", "t", _ENV)
        local ok, lib = false, err
        if chunk then ok, lib = pcall(chunk) end
        if ok and type(lib) == "table" and type(lib.tick) == "function" then
            Bridge.Mirror = lib
            log("spare copy loaded")
        else
            log("spare copy could not be loaded: " .. tostring(lib))            -- the copy before (or none) stays
        end
    elseif Bridge.Mirror and type(Bridge.Mirror.refresh) == "function" then
        pcall(Bridge.Mirror.refresh)                                            -- its one setting may have changed
    end
    return Bridge.Mirror
end
-- the quiet lines of a plugin's native groups, for the Settings tab, the Mods page and the status commands
-- (nil: it has none): { { id, title, state, text, key, args, instead } }
function P.nativeLines(name)
    local lib = Bridge.Native
    if not (lib and type(lib.lines) == "function") then return nil end
    local ok, lines = pcall(lib.lines, name)
    if ok and type(lines) == "table" and #lines > 0 then return lines end
    return nil
end
-- the same lines as the player reads them, in the player's language: { "Roads matter more in snow: on.", ... }
-- (none: an empty list). The line's pattern is the platform's text; the group's name and its "instead" sentence are
-- the plugin's own words, looked up in the plugin's language files.
function P.nativeText(name)
    local out = {}
    for _, l in ipairs(P.nativeLines(name) or {}) do
        local args = {}
        for k, v in pairs(l.args or {}) do args[k] = v end
        args.what = D.t and D.t(l.title, nil, name) or l.title
        local line = D.t and D.t(l.key, args, "_platform") or l.text
        if l.instead then line = line .. " " .. (D.t and D.t(l.instead, nil, name) or l.instead) end
        out[#out + 1] = line
    end
    return out
end

-- ---------------------------------------------------------------- the api one plugin gets
local function makeApi(rec)
    local name = rec.name
    local owner = "plugin:" .. name
    local api = { name = name, coreVersion = D.version }
    local function guard(what, fn)
        return function(...)
            local ok, e = pcall(fn, ...)
            if not ok then error(e, 0) end          -- the core's guard counts it; the message names the plugin's own line
            return e
        end
    end
    -- what the plugin says, in the mod's log and on its status
    function api.log(text)
        local line = os.date("%H:%M:%S ") .. tostring(text)
        rec.log[#rec.log + 1] = line
        while #rec.log > 20 do table.remove(rec.log, 1) end
        log(name .. ": " .. tostring(text))
    end
    -- the bus
    function api.on(event, fn) D.on(event, owner, guard(event, fn)) end
    function api.emit(event, data) return D.emit(event, data) end
    -- clocks: every n seconds (3 at least); once a game day / month / season
    function api.every(seconds, fn, key) D.every(owner, key or ("every" .. tostring(seconds)), seconds, guard("every", fn)) end
    function api.onDay(fn) D.on("day.begin", owner, guard("day", fn)) end
    function api.onMonth(fn) D.on("month.begin", owner, guard("month", fn)) end
    function api.onSeason(fn) D.on("season.begin", owner, guard("season", fn)) end
    -- services: answer a question others may ask, or ask one
    -- (a built-in plugin may also answer under a feature's old Bridge.<legacy> name, which other features still call)
    function api.provide(service, fn, legacy) rec.services[service] = true; return D.provide(service, owner, fn, rec.builtin and legacy or nil) end
    function api.ask(service, ...) return D.ask(service, ...) end
    function api.has(service) return D.has(service) end
    -- reads, as plain values
    api.view = {
        calendar = function() return D.view.calendar() end,
        weather = function() return D.view.weather() end,
        population = function() return D.view.population() end,
        -- the player's buildings: { { type, built } }, optionally only some kinds: api.view.buildings({ [18] = true })
        buildings = function(types) local out = {}; for _, b in ipairs(myBuildings(types)) do out[#out + 1] = { type = b.type, built = b.built } end; return out end,
    }
    -- a command anyone can call through the bridge or the editor's HTTP API: named <plugin>_<name>
    function api.command(cname, fn)
        if not tostring(cname):match("^[%a_][%w_]*$") then error("a command name is letters, digits and _", 2) end
        local full = name .. "_" .. cname
        Bridge.commands[full] = function(args)
            local ok, r = pcall(fn, args or {})
            if not ok then return { ok = false, error = tostring(r) } end
            return r
        end
        rec.commands[full] = true
        return full
    end
    -- levers: a write to the game, only of a kind proven on this game build
    function api.pull(id, args)
        local impl = IMPL[id]
        if not impl then return false, "no lever " .. tostring(id) .. " for plugins (there are: " .. table.concat(P.leverNames(), ", ") .. ")" end
        local ok, r = D.pull(id, impl, args or {})
        rec.pulls[#rec.pulls + 1] = os.date("%H:%M:%S ") .. id .. (ok and " done" or (": " .. tostring(r)))
        while #rec.pulls > 20 do table.remove(rec.pulls, 1) end
        return ok, r
    end
    -- the native service (PLUGINS.md, "Native needs"): what the plugin declared in `native`, asked for by id. Every
    -- call answers ok, what and never raises. With no service or no helper: false and the reason ("off: no helper").
    -- The service is looked up at each call, so a copy read again later is the one that answers.
    local function native(verb)
        return function(...)
            local lib = Bridge.Native
            if not (lib and lib.api and lib.api[verb]) then return false, "off: no helper" end
            return lib.api[verb](name, ...)
        end
    end
    api.native = { ready = native("ready"), apply = native("apply"), undo = native("undo"), call = native("call"), set = native("set"),
        status = function()
            local lib = Bridge.Native
            if not (lib and lib.api and lib.api.status) then return { available = false, why = "off: no helper", can = {} } end
            return lib.api.status(name)
        end }
    -- the plugin's own data: a table kept in data\plugin_<name>.lua, which follows the save like the mod's records.
    -- A built-in plugin (one of the mod's own features, moved here) keeps the file its feature had (storeFile), so
    -- the copies kept with older saves still fit.
    local file = "plugin_" .. name .. ".lua"
    if rec.builtin and type(rec.def.storeFile) == "string" and rec.def.storeFile:match("^[%w_]+%.lua$") then file = rec.def.storeFile end
    api.store = {
        get = function()
            if rec.data == nil then
                local text = Bridge.readFile(Bridge.data .. file)
                local t = nil
                if text then local chunk = load(text, "=" .. file, "t", {}); if chunk then local ok, v = pcall(chunk); if ok then t = v end end end
                -- a file that is there but cannot be read is never written over: the plugin gets an empty table to
                -- work on, and save() refuses until the file reads again (or is removed)
                rec.storeBroken = text ~= nil and text ~= "" and type(t) ~= "table"
                if rec.storeBroken then api.log("data\\" .. file .. " could not be read; it will not be written over") end
                rec.data = type(t) == "table" and t or {}
            end
            return rec.data
        end,
        save = function()
            if type(rec.data) ~= "table" or rec.storeBroken then return false end
            Bridge.atomicWrite(Bridge.data .. file, "-- " .. name .. "'s data (a Domesday plugin)\nreturn " .. Bridge.ser(rec.data) .. "\n")
            return true
        end,
    }
    Bridge.mods["plugin_" .. name] = { records = { files = { file },
        flush = function() if type(rec.data) == "table" then api.store.save() end end,
        reload = function() rec.data = nil; if type(rec.def.reloaded) == "function" then pcall(rec.def.reloaded, api) end end } }
    -- settings: the player's values over the plugin's defaults (the editor shows and changes them)
    api.settings = {}
    if type(rec.def.settings) == "table" then
        api.settings = D.settings("plugin_" .. name, P.settingsSchema(rec.def.settings))
    end
    return api, owner
end

-- ---------------------------------------------------------------- loading, reloading, stopping
local function stop(rec, why)
    if rec.api and rec.def and type(rec.def.stop) == "function" then pcall(rec.def.stop, rec.api) end
    nativeRelease(rec)                   -- what it had changed through the native service is put back (after its own stop)
    D.off("plugin:" .. rec.name)
    for full in pairs(rec.commands or {}) do Bridge.commands[full] = nil end
    for service in pairs(rec.services or {}) do
        local s = Bridge.G.core.services[service]
        if s and s.owner == "plugin:" .. rec.name then s.fn = nil end
    end
    if type(rec.data) == "table" then pcall(function() rec.api.store.save() end) end
    rec.commands, rec.services, rec.api = {}, {}, nil
    rec.state = why or "off"
end
local function start(name, text)
    local rec = G.list[name]
    if rec and rec.state == "running" then stop(rec, "reloading") end
    rec = { name = name, state = "starting", log = rec and rec.log or {}, pulls = rec and rec.pulls or {}, commands = {}, services = {}, text = text, loadedAt = os.date("%H:%M:%S"),
            builtin = G.builtin and G.builtin[name] == true }
    G.list[name] = rec
    -- its own globals table: it can read everything, and what it sets stays its own
    local env = setmetatable({}, { __index = _ENV })
    local chunk, err = load(text, "=" .. name .. "/plugin.lua", "t", env)
    if not chunk then rec.state, rec.err = "failed", "syntax: " .. tostring(err); log(name .. " " .. rec.err); return end
    local ok, def = pcall(chunk)
    if not ok then rec.state, rec.err = "failed", "loading: " .. tostring(def); log(name .. " " .. rec.err); return end
    if type(def) ~= "table" or type(def.start) ~= "function" then rec.state, rec.err = "failed", "plugin.lua must return a table with a start function"; return end
    rec.def = def
    if def.name and def.name ~= name then rec.state, rec.err = "failed", "its name is \"" .. tostring(def.name) .. "\" but its folder is \"" .. name .. "\""; return end
    local want = tonumber(tostring(def.api or "1"):match("^(%d+)")) or 1
    if want ~= API_MAJOR then rec.state, rec.err = "refused", "written for Domesday API " .. tostring(def.api) .. "; this is " .. D.version; return end
    -- the framework version it needs (def.needsCore, see coreCheck above): an older framework refuses it
    local tooOld, coreSays = coreCheck(def)
    if tooOld then
        rec.state, rec.err = "refused", tooOld
        log(name .. " refused: " .. tooOld)
        return
    end
    -- the game's own numbers it relies on (def.enums, see enumCheck above): checked before anything of it runs
    local refusal = enumCheck(rec, def.enums)
    if coreSays then table.insert(rec.warnings, 1, coreSays) end
    for _, w in ipairs(rec.warnings) do
        rec.log[#rec.log + 1] = os.date("%H:%M:%S ") .. w
        log(name .. ": " .. w)
    end
    while #rec.log > 20 do table.remove(rec.log, 1) end
    if #rec.warnings > 0 then compatSay(name .. ":warn", "plugin " .. name .. ": " .. table.concat(rec.warnings, "; ")) end
    if refusal then
        rec.state, rec.err = "refused", refusal
        log(name .. " refused: " .. refusal)
        compatSay(name, "plugin " .. name .. " refused: " .. refusal)
        return
    end
    if G.said and G.said[name] then compatSay(name, "plugin " .. name .. " is fine with the game again"); G.said[name] = nil end
    -- what it would like of the native service (def.native, see nativeDeclare above): declared, never a refusal
    if def.native ~= nil then
        pcall(nativeLib)
        local okN, problems = pcall(nativeDeclare, rec)
        if not okN then problems = { "its native needs were not looked at: " .. tostring(problems) } end
        for _, w in ipairs(problems) do
            rec.warnings[#rec.warnings + 1] = w
            rec.log[#rec.log + 1] = os.date("%H:%M:%S ") .. w
            log(name .. ": " .. w)
        end
        while #rec.log > 20 do table.remove(rec.log, 1) end
    end
    local api = makeApi(rec)
    rec.api = api
    local okS, e = pcall(def.start, api)
    if not okS then
        rec.err = "start: " .. tostring(e)
        stop(rec, "failed")
        log(name .. " " .. rec.err)
        return
    end
    rec.state, rec.err = "running", nil
    log(name .. " " .. tostring(def.version or "") .. " running")
end

-- Which plugins run: the built-in ones (the mod's own features, Scripts\plugins_builtin.txt, PLATFORM.md phase 5)
-- unless plugins.txt has a line "-<name>", and every name on a line of its own in plugins.txt (# starts a comment).
-- Re-read each time the mod looks at its files.
local BUILTIN = Bridge.dir .. "Scripts/plugins_builtin.txt"
function P.scan()
    -- `order`: the order they load in, the built-in ones first in their file's order (the order the features loaded
    -- in as modules, since one may expect another to be there), then plugins.txt's
    local want, off, order, listed = {}, {}, {}, {}
    pcall(nativeLib)                     -- the native service: read when its text changed; its setting looked at again
    pcall(mirrorLib)                     -- the spare copy of settings and records: the same
    G.builtin = {}
    for line in (Bridge.readFile(BUILTIN) or ""):gmatch("[^\r\n]+") do
        local n = line:match("^%s*([%w_]+)%s*$")
        if n and not G.builtin[n] then G.builtin[n] = true; want[n] = true; order[#order + 1] = n end
    end
    for line in (Bridge.readFile(LIST) or ""):gmatch("[^\r\n]+") do
        local n = line:match("^%s*([%w_]+)%s*$")
        if n and not want[n] then want[n] = true; order[#order + 1] = n end
        local o = line:match("^%s*%-%s*([%w_]+)%s*$")
        if o then off[o] = true end
    end
    for n in pairs(off) do want[n] = nil end
    G.off = off
    for name, rec in pairs(G.list) do
        if not want[name] then
            if rec.state == "running" then stop(rec, "off"); log(name .. " switched off") end
            rec.state = "off"
            if not Bridge.readFile(DIR .. name .. "/plugin.lua") then G.list[name] = nil end   -- its folder is gone too
        end
    end
    for _, name in ipairs(order) do
        if want[name] then
        local text = Bridge.readFile(DIR .. name .. "/plugin.lua")
        local rec = G.list[name]
        -- a changed file, a changed setting (the editor clears modText[plugin_<name>]), or never loaded
        local stale = Bridge.G.modText["plugin_" .. name] == nil
        if not text then
            if not rec or rec.state ~= "missing" then G.list[name] = { name = name, state = "missing", err = "no file plugins/" .. name .. "/plugin.lua", log = {}, pulls = {}, commands = {}, services = {} } end
        elseif not rec or rec.text ~= text or stale or rec.state == "off" or rec.state == "missing" then
            Bridge.G.modText["plugin_" .. name] = text
            start(name, text)
        end
        end
    end
end
-- Is this feature a built-in plugin the player has switched off (a line -<name> in plugins.txt), or one that failed?
-- Bridge.featureOn asks this, so the hooks a feature registered (which stay for the game run) go quiet as well.
function P.featureOff(feature)
    for name, rec in pairs(G.list) do
        if rec.builtin and rec.def and rec.def.feature == feature and rec.state ~= "running" and rec.state ~= "reloading" and rec.state ~= "starting" then
            return true, (G.off and G.off[name]) and ("switched off in plugins.txt (-" .. name .. ")") or ("its plugin is " .. tostring(rec.state))
        end
    end
    return false
end
-- A built-in plugin that took over a feature (def.feature = its old module name) keeps that name for its settings:
-- a setting changed in the editor reloads the feature (Bridge.reloadFeature), which restarts the plugin; and the
-- settings' meanings are read from the plugin's file.
local function byFeature(feature)
    for name, rec in pairs(G.list) do if rec.def and rec.def.feature == feature then return name, rec end end
end
function P.reloadFeature(feature)
    local name = byFeature(feature)
    if name then Bridge.G.modText["plugin_" .. name] = nil; P.scan(); return true end
    return false
end
function P.featureText(feature)
    local _, rec = byFeature(feature)
    return rec and rec.text or nil
end
function P.leverNames() local t = {}; for id in pairs(IMPL) do t[#t + 1] = id end; table.sort(t); return t end

-- ---------------------------------------------------------------- status (the editor's Mod page, the bridge)
function Bridge.commands.plugins_status()
    local out = {}
    local C = Bridge.G.core
    for name, rec in pairs(G.list) do
        local owner = "plugin:" .. name
        local handlers, calls, ms, failing = {}, 0, 0, {}
        for ev, hs in pairs(C.handlers) do
            local h = hs[owner]
            if h then handlers[#handlers + 1] = ev; calls, ms = calls + h.calls, ms + h.ms; if h.fails > 0 then failing[#failing + 1] = ev .. ": " .. tostring(h.lastError) end end
        end
        for key, e in pairs(C.every) do
            if e.owner == owner then handlers[#handlers + 1] = key:gsub("^plugin:", ""); calls, ms = calls + e.calls, ms + e.ms; if e.fails > 0 then failing[#failing + 1] = key .. ": " .. tostring(e.lastError) end end
        end
        table.sort(handlers)
        local cmds, svcs = {}, {}
        for c in pairs(rec.commands or {}) do cmds[#cmds + 1] = c end
        for s in pairs(rec.services or {}) do svcs[#svcs + 1] = s end
        table.sort(cmds); table.sort(svcs)
        local d = rec.def or {}
        out[#out + 1] = { name = name, state = rec.state, error = rec.err, title = d.title, version = d.version, about = d.about, author = d.author, builtin = rec.builtin == true,
            api = d.api, loadedAt = rec.loadedAt, listens = handlers, calls = calls, ms = math.floor(ms * 10 + 0.5) / 10, failing = failing,
            commands = cmds, services = svcs, levers = rec.pulls or {}, log = rec.log or {}, settings = "plugin_" .. name,
            warnings = rec.warnings or {},           -- (what its enum check found that did not refuse it)
            native = (function() local t = {}; for _, l in ipairs(P.nativeLines(name) or {}) do t[#t + 1] = l.text end; return t end)() }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return { folder = DIR, list = LIST, api = D.version, levers = P.leverNames(), plugins = out }
end
-- The Mods listing (the main menu's Mods panel, and anyone else who asks): every registered mod, the platform first,
-- then the mod's own features (one line for all of them), then each added plugin with its version, author and state.
function P.modsListing()
    local builtin, added, run = {}, {}, 0
    for name, rec in pairs(G.list) do
        local d = rec.def or {}
        local e = { name = name, title = d.title or name, version = d.version, author = d.author, about = d.about, state = rec.state, error = rec.err }
        if rec.builtin then builtin[#builtin + 1] = e; if rec.state == "running" then run = run + 1 end else added[#added + 1] = e end
    end
    table.sort(builtin, function(a, b) return a.title < b.title end)
    table.sort(added, function(a, b) return a.title < b.title end)
    local off = {}
    for _, e in ipairs(builtin) do if e.state ~= "running" then off[#off + 1] = e.title .. " (" .. tostring(e.state) .. ")" end end
    return { platform = { title = "Domesday", version = D.version, about = "The base every mod here runs on: it keeps each mod's records with your saves, lets you switch mods on and off here, and turns a mod off, with the reason, if a game update breaks it." },
             features = { running = run, total = #builtin, notRunning = off, titles = (function() local t = {}; for _, e in ipairs(builtin) do t[#t + 1] = e.title end; return t end)(),
                          list = builtin },
             plugins = added }
end
function Bridge.commands.mods_list() return P.modsListing() end

-- The mods in themed groups, for the order of the Mods page and of the Settings screen's Mods tab (2026-12-06). By
-- plugin name ("retinue" is the retinue's settings, which have no plugin). A mod in no group comes last, under no
-- heading. The headings are shown in the player's language (plugins\_platform\lang).
P.GROUP_LIST = {
    { group = "Village and weather", mods = { "events", "weather", "weather_pace", "journal", "villager", "alerts", "chronicle" } },
    { group = "Work and land", mods = { "workshop_expertise", "animal_handling", "farm_fields", "forester", "stewardship", "breed_release", "herds" } },
    { group = "Trade and lords", mods = { "traders", "companies", "diplomacy" } },
    { group = "War", mods = { "fair_fight", "provisions", "claims" } },
    { group = "Retinue", mods = { "retinue", "training", "quirks", "service_record", "retinue_skills", "retinue_ui" } },
    { group = "Comfort", mods = { "popups", "keys", "game_texts", "editor" } },
    { group = "Reports and unfinished work", mods = { "popwatch", "rainwatch", "windfall", "frontier", "tales", "buildings_wip" } },
}
-- a mod's group heading (English; nil for none) and its place in the order (99 for none)
function P.groupOf(name)
    for i, g in ipairs(P.GROUP_LIST) do
        for _, n in ipairs(g.mods) do if n == name then return g.group, i end end
    end
    return nil, 99
end

-- ---------------------------------------------------------------- the mod selector (2026-12-05)
-- The menu's Mods page switches mods on and off, and keeps templates (named sets of which mods are on). Both write
-- plugins.txt the way it is read above: a built-in feature is on unless a line "-<name>" says otherwise; an added
-- plugin is on with a line "<name>" and off with "# <name>" (so it stays listed). A change applies at once (P.scan).
local TEMPLATES = DIR .. "templates.lua"
local function splitLines(text)
    local t = {}
    for line in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do t[#t + 1] = line end
    while #t > 0 and t[#t] == "" do t[#t] = nil end
    return t
end
local function lineName(line)
    return line:match("^%s*([%w_]+)%s*$") or line:match("^%s*%-%s*([%w_]+)%s*$") or line:match("^%s*#%s*([%w_]+)%s*$")
end
-- title and the rest of a plugin that is not loaded (switched off), read from its file without running it
-- The fields are read after the plugin's own `name = "<folder>"` (its last one): a built-in plugin's file holds its
-- old module first, whose settings and texts have titles and abouts of their own (a switched-off weather plugin
-- showed "Harsh"; found 2026-12-05).
local function fileFacts(name)
    local text = Bridge.readFile(DIR .. name .. "/plugin.lua")
    if not text then return nil end
    local from, at = 1, nil
    repeat
        local s, e = text:find("[%s,{]name%s*=%s*\"" .. name .. "\"", from)
        if s then at, from = s, e + 1 end
    until not s
    if at then text = text:sub(at) end
    local function f(k) return text:match("[%s,{]" .. k .. "%s*=%s*\"([^\"]*)\"") end
    return { title = f("title"), version = f("version"), author = f("author"), about = f("about") }
end
P.fileFacts = fileFacts
-- every mod the player can switch: the built-in features, then each plugin plugins.txt names (on or off)
function P.catalog()
    local lines = splitLines(Bridge.readFile(LIST))
    local plain, minus, added, seen = {}, {}, {}, {}
    for _, line in ipairs(lines) do
        local n = line:match("^%s*([%w_]+)%s*$"); if n then plain[n] = true end
        local o = line:match("^%s*%-%s*([%w_]+)%s*$"); if o then minus[o] = true end
        local any = lineName(line)
        if any and not (G.builtin or {})[any] and not seen[any] then seen[any] = true; added[#added + 1] = any end
    end
    local out = {}
    local function entry(n, builtin)
        local rec = G.list[n]
        local d = (rec and rec.def) or fileFacts(n)
        if not d then return end                                  -- named, but no plugin.lua: nothing to switch
        local on
        if builtin then on = not minus[n] else on = plain[n] == true and not minus[n] end
        out[#out + 1] = { name = n, title = d.title or n, version = d.version, author = d.author, about = d.about, builtin = builtin,
                          on = on, state = rec and rec.state or "off", error = rec and rec.err,
                          native = P.nativeLines(n) }                 -- (the quiet lines of its native groups; nil: none)
    end
    for n in pairs(G.builtin or {}) do entry(n, true) end
    for _, n in ipairs(added) do entry(n, false) end
    table.sort(out, function(a, b)
        if a.builtin ~= b.builtin then return not a.builtin end   -- the added ones first
        return a.title < b.title
    end)
    return out
end
-- changes: { <name> = true | false }. Rewrites plugins.txt (its comments and other lines kept) and applies it.
function P.setOn(changes)
    local keep = {}
    for _, line in ipairs(splitLines(Bridge.readFile(LIST))) do
        local n = lineName(line)
        if not (n and changes[n] ~= nil) then keep[#keep + 1] = line end
    end
    local names = {}
    for n in pairs(changes) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
        local b = G.builtin and G.builtin[n]
        if changes[n] then
            if not b then keep[#keep + 1] = n end
        else
            keep[#keep + 1] = b and ("-" .. n) or ("# " .. n)
        end
    end
    Bridge.atomicWrite(LIST, table.concat(keep, "\n") .. "\n")
    P.scan()
    return true
end
-- templates: { { name, saved, on = { <name> = true|false } } }. A file that is there but cannot be read is never
-- written over.
function P.templates()
    local text = Bridge.readFile(TEMPLATES)
    if not text or text == "" then return {} end
    local chunk = load(text, "=templates", "t", {})
    local ok, t = false, nil
    if chunk then ok, t = pcall(chunk) end
    if ok and type(t) == "table" then return t end
    return nil, "plugins\\templates.lua could not be read; it will not be written over"
end
local function writeTemplates(list)
    Bridge.atomicWrite(TEMPLATES, "-- Domesday mod templates: which mods are on in each (the menu's Mods page)\nreturn " .. Bridge.ser(list) .. "\n")
end
function P.saveTemplate(name)
    local list, err = P.templates()
    if not list then return false, err end
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then
        -- the first free number (counting the list could give a name already there, which was then saved over)
        local taken, n = {}, 1
        for _, x in ipairs(list) do taken[tostring(x.name)] = true end
        while taken["Template " .. n] do n = n + 1 end
        name = "Template " .. n
    end
    local on = {}
    for _, e in ipairs(P.catalog()) do on[e.name] = e.on end
    local t = { name = name, saved = os.date("%Y-%m-%d %H:%M"), on = on }
    local at = #list + 1
    for i, x in ipairs(list) do if x.name == name then at = i end end  -- the same name: saved over
    list[at] = t
    writeTemplates(list)
    return true, name
end
-- a mod the template does not mention (added since) is left as it is
function P.applyTemplate(i)
    local list, err = P.templates()
    if not list then return false, err end
    local t = list[tonumber(i) or 0]
    if not t then return false, "no template " .. tostring(i) end
    local changes = {}
    for _, e in ipairs(P.catalog()) do
        if t.on[e.name] ~= nil and t.on[e.name] ~= e.on then changes[e.name] = t.on[e.name] end
    end
    if next(changes) then P.setOn(changes) end
    return true, t.name
end
function P.deleteTemplate(i)
    local list, err = P.templates()
    if not list then return false, err end
    i = tonumber(i) or 0
    if not list[i] then return false, "no template " .. tostring(i) end
    local name = list[i].name
    table.remove(list, i)
    writeTemplates(list)
    return true, name
end
function Bridge.commands.mods_catalog() return P.catalog() end
function Bridge.commands.mods_set(a) a = a or {}; return { ok = P.setOn({ [tostring(a.name)] = a.on == true }) } end
function Bridge.commands.mods_templates() local t, e = P.templates(); return { templates = t, error = e } end
function Bridge.commands.mods_template_save(a) local ok, r = P.saveTemplate((a or {}).name); return { ok = ok, result = r } end
function Bridge.commands.mods_template_apply(a) local ok, r = P.applyTemplate((a or {}).index); return { ok = ok, result = r } end
function Bridge.commands.mods_template_delete(a) local ok, r = P.deleteTemplate((a or {}).index); return { ok = ok, result = r } end
-- reload one plugin now (or all): { name = "..." }
function Bridge.commands.plugins_reload(args)
    args = args or {}
    for name in pairs(G.list) do if not args.name or args.name == name then Bridge.G.modText["plugin_" .. name] = nil end end
    P.scan()
    return Bridge.commands.plugins_status()
end

Bridge.Plugins = P
return P
