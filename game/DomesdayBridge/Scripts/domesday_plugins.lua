-- domesday_plugins.lua: the plugin loader and the plugin API (PLATFORM.md phase 3, begun 2026-12-01).
-- Loaded by commands.lua after the core and the warehouse, and again whenever its text changes. State: Bridge.G.plug.
--
-- A plugin is a folder:   <mod>\plugins\<name>\plugin.lua     listed by name in   <mod>\plugins\plugins.txt
-- plugin.lua returns a table:
--     return {
--         name = "<name>",  title = "...",  version = "1.0.0",  api = "1",  about = "...",  author = "...",
--         settings = { KEY = { type = "number"|"bool"|"text", default = ..., text = "what it means" } },   (optional)
--         start = function(api) ... end,      -- required: register what the plugin does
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
local IMPL = {
    -- goods into the player's storehouse: { item = <goods number>, amount = 1..500 }
    ["store.give"] = function(a)
        local item, n = math.floor(num(a.item)), math.floor(num(a.amount))
        if item <= 0 then error("store.give needs item = a goods number (216 is firewood)") end
        if n < 1 or n > 500 then error("store.give takes amount 1 to 500") end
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
        local schema = {}
        for k, s in pairs(rec.def.settings) do
            if type(k) == "string" and type(s) == "table" then
                -- (hide = true: a developer's setting, kept off the game's Settings > Mods tab; the editor shows it)
                schema[k] = { type = s.type, default = s.default, min = s.min, max = s.max, text = s.text, hide = s.hide }
            end
        end
        api.settings = D.settings("plugin_" .. name, schema)
    end
    return api, owner
end

-- ---------------------------------------------------------------- loading, reloading, stopping
local function stop(rec, why)
    if rec.api and rec.def and type(rec.def.stop) == "function" then pcall(rec.def.stop, rec.api) end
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
            commands = cmds, services = svcs, levers = rec.pulls or {}, log = rec.log or {}, settings = "plugin_" .. name }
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
    { group = "Village and weather", mods = { "events", "weather", "weather_pace", "tales", "journal", "villager" } },
    { group = "Work and land", mods = { "workshop_expertise", "animal_handling", "farm_fields", "forester", "stewardship", "herd_growth", "breed_release", "herds", "buildings_wip" } },
    { group = "Trade and lords", mods = { "traders", "companies", "diplomacy" } },
    { group = "Retinue", mods = { "retinue", "training", "quirks", "service_record", "retinue_skills", "retinue_ui" } },
    { group = "Comfort", mods = { "popups", "keep_speed", "keys", "game_texts", "editor" } },
    { group = "Examples and reports", mods = { "popwatch", "rainwatch", "windfall", "frontier" } },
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
                          on = on, state = rec and rec.state or "off", error = rec and rec.err }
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
