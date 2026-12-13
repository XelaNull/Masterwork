-- Tales: branching quests and negotiations with characters who remember you (built-in plugin, 2026-12-05).
-- Design: game\research\quest_system_design.md (section 7 is the build plan). This file is PHASE 1 of it:
--   * the ledger (flags, characters, tales in hand, timers, what was said) kept in api.store, so it follows the save;
--   * the evaluator (engine.lua: the prototype's tales.lua, changed 2026-12-06 only in how it translates, each piece
--     of a scene by itself) and the book (book\*.lua, plain data);
--   * the village's state for the tales' conditions, from reads the mod already uses (calendar, population,
--     buildings, silver, regional wealth, influence, the king's favour, stock of a good, the retinue);
--   * commands to begin a tale, read its scene, answer it, run follow-ups, and a dry run on a copy.
-- NOTHING IN THE GAME IS CHANGED: the world changes an answer brings (silver, goods, good name ...) are only
-- reported (phase 2 makes them through proven levers). Nothing is shown on screen (phases 3-5), and no tale
-- begins by itself (setting BEGIN_BY_ITSELF, off until the tales can be seen and answered in the game).

local DIR = Bridge.dir .. "plugins/tales/"
local BOOK = {                               -- book\<name>.lua, in this order (no folder listing in the game's Lua)
    "wendreda", "goat", "tibb_wedding", "swans", "odo_grievance",         -- the first tale to describe a character gives his description
    "miller", "bell", "ghost", "pig", "well", "hermit",                   -- the village
    "fair", "wat_meg", "misrule", "harvest", "plough", "visitation",      -- the year's turning, and long threads
    "boundary", "hawk", "survey", "knight", "paychest", "butts",          -- lords, the Crown, companies
}
local SEASONS = { [0] = "winter", [1] = "spring", [2] = "summer", [3] = "autumn" }

-- the engine and the tales get only plain Lua: no game, no files, no globals of the mod
local function sandbox()
    return { math = math, string = string, table = table, pairs = pairs, ipairs = ipairs, next = next, type = type,
        tostring = tostring, tonumber = tonumber, select = select, error = error, pcall = pcall, assert = assert,
        setmetatable = setmetatable, getmetatable = getmetatable, rawget = rawget, rawset = rawset, rawequal = rawequal }
end

local API = nil
local S = { texts = {}, problems = {} }      -- this run only: the loaded engine and book, and what loading said

-- (re)load the engine and the book whenever one of their files changed
-- keep = true (the day's work): the book as it is loaded, without reading its 24 files again to see whether one
-- changed; a command, or the plugin starting, still looks.
local function loadBook(keep)
    if keep and S.T and S.B then return S.T, S.B end
    local changed = false
    local function read(key, path)
        local text = Bridge.readFile(path)
        if text ~= S.texts[key] then S.texts[key] = text; changed = true end
        return text
    end
    local engineText = read("engine", DIR .. "engine.lua")
    local tales = {}
    for _, id in ipairs(BOOK) do tales[id] = read(id, DIR .. "book/" .. id .. ".lua") end
    if not changed and S.T and S.B then return S.T, S.B end
    S.T, S.B, S.loadError, S.problems = nil, nil, nil, {}
    if not engineText then S.loadError = "engine.lua is missing"; return nil end
    local chunk, err = load(engineText, "=tales_engine", "t", sandbox())
    if not chunk then S.loadError = "engine: " .. tostring(err); return nil end
    local ok, T = pcall(chunk)
    if not ok or type(T) ~= "table" then S.loadError = "engine: " .. tostring(T); return nil end
    local stories = {}
    for _, id in ipairs(BOOK) do
        local text = tales[id]
        if not text then
            S.problems[#S.problems + 1] = "book\\" .. id .. ".lua is missing"
        else
            local c, e = load(text, "=tale_" .. id, "t", {})
            local okc, story = false, e
            if c then okc, story = pcall(c) end
            if okc and type(story) == "table" then stories[#stories + 1] = story
            else S.problems[#S.problems + 1] = id .. ": " .. tostring(story) end
        end
    end
    local okb, B = pcall(T.book, stories)
    if not okb then S.loadError = "book: " .. tostring(B); return nil end
    local okv, problems = pcall(T.validate, B)
    for _, p in ipairs(okv and problems or { "validate: " .. tostring(problems) }) do S.problems[#S.problems + 1] = p end
    -- the tales' words in the player's language (the Domesday i18n layer, domain "tales"; the English where none)
    T.translate = function(text)
        local D = Bridge.Domesday
        if D and D.t then return D.t(text, nil, "tales") end
        return text
    end
    S.T, S.B = T, B
    return T, B
end

-- ---------------------------------------------------------------- the record that follows the save
local function data()
    local d = API.store.get()
    d.ledger = type(d.ledger) == "table" and d.ledger or {}
    d.world = type(d.world) == "table" and d.world or {}         -- world changes the answers asked for (reported only, phase 1)
    d.recent = type(d.recent) == "table" and d.recent or {}      -- follow-ups and silences, newest last
    return d
end
local function remember(list, item, keep)
    list[#list + 1] = item
    while #list > (keep or 30) do table.remove(list, 1) end
end

-- ---------------------------------------------------------------- the village as the tales see it (reads only)
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function homeRegion(pawn)
    local name = valid(pawn) and pawn:GetFullName() or nil
    if not name then return nil end
    local best, people = nil, -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if valid(own) and own:GetFullName() == name then
                    local n = tonumber(r:getNumTotalPopulation()) or 0
                    if n > people then best, people = r, n end
                end
            end)
        end
    end
    return best
end
-- the state table the engine reads. vars: what a command adds (a band, a lord) for tales that need one.
local function gameState(vars)
    local cal = API.view.calendar()
    if not cal then return nil, "no game running (the calendar is not there)" end
    local s = { day = tonumber(cal.daysTotal) or 0, month = tonumber(cal.month) or 1, season = SEASONS[tonumber(cal.season) or 1] or "spring" }
    local pop = API.view.population()
    s.people = (pop and tonumber(pop.total)) or 0
    s.scale = clamp(s.people / 40, 0.5, 3)
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or nil
    s.silver, s.influence, s.favour, s.wealth = 0, 0, 0, 0
    if valid(pawn) then
        pcall(function() s.silver = tonumber(pawn.silver) or 0 end)
        pcall(function() s.influence = tonumber(pawn.influence) or 0 end)
        pcall(function() s.favour = tonumber(pawn.kingsFavour) or 0 end)
    end
    local region = homeRegion(pawn)
    -- (no English stand-in for the village's name: with none the engine says "the village" in the player's language)
    if region then
        pcall(function() s.wealth = tonumber(region.regionalWealth) or 0 end)
        pcall(function() s.village = region.regionName:ToString() end)
    end
    -- a good's stock is read when a tale asks for it, not before
    s.goods = setmetatable({}, { __index = function(t, item)
        local n = 0
        if region then pcall(function() n = tonumber(region:getStockOfGood(tonumber(item), false, false)) or 0 end) end
        rawset(t, item, n)
        return n
    end })
    s.buildings = {}
    for _, b in ipairs(API.view.buildings() or {}) do
        if b.built ~= false then s.buildings[b.type] = (s.buildings[b.type] or 0) + 1 end
    end
    s.retinue = 0
    pcall(function() s.retinue = #(Bridge.retinueUnits() or {}) end)
    s.honour = 50                                -- (the good name is diplomacy's; not read yet: no tale tests it)
    s.lords = {}
    if type(vars) == "table" then
        if type(vars.band) == "table" then s.band = vars.band end
        if type(vars.lords) == "table" then s.lords = vars.lords end
    end
    local d = data()
    s.ledger = d.ledger
    if not s.ledger.seed then s.ledger.seed = tostring(Bridge.levelName and Bridge.levelName() or "domesday") .. "|" .. s.day end
    -- "co.camped": a company camps by the village with your welcome (the companies mod's records, read each time).
    -- Only when the companies mod answers; a tale run by hand with flags set keeps them when it does not.
    if API.has and API.has("companies.camped") then
        local okC, band = pcall(API.ask, "companies.camped")
        s.ledger.flags = type(s.ledger.flags) == "table" and s.ledger.flags or {}
        if okC and type(band) == "table" then
            s.ledger.flags["co.camped"] = band.key
            -- (no English stand-ins for title and captain: with none the engine says them in the player's language)
            if not s.band then s.band = { key = tostring(band.key), title = band.title and tostring(band.title) or nil, regard = tonumber(band.regard) or 0 } end
        elseif okC then
            s.ledger.flags["co.camped"] = nil
        end
    end
    return s
end

local function setPace(T)
    T.pace.maxOpen = API.settings.MAX_OPEN or 3
    T.pace.gapDays = API.settings.GAP_DAYS or 40
    T.pace.firstDay = API.settings.FIRST_DAY or 60
end
local function ready(vars, keep)
    local T, B = loadBook(keep)
    if not T then return nil, nil, nil, S.loadError or "the tales could not be loaded" end
    setPace(T)
    local s, why = gameState(vars)
    if not s then return nil, nil, nil, why end
    return T, B, s
end
-- world changes are reported, never made, in this phase
local function report(d, s, tid, ops, how)
    for _, op in ipairs(ops or {}) do
        local words = {}
        for i, v in ipairs(op) do words[i] = tostring(v) end
        remember(d.world, { day = s.day, tale = tid, how = how, op = table.concat(words, " ") }, 40)
    end
end
local function deepCopy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[deepCopy(k, seen)] = deepCopy(x, seen) end
    return out
end
-- a stand-in company for a tale that needs one (args.band = "crazy_goose" or a table { key, title, captain, regard })
-- A band given once (when its tale opens) is kept in the record (d.bands[key]), so later answers, scenes and the
-- matters page still name it; with no band in args, the tale's own band (its thread's vars.band) is used.
local function bandVars(args)
    local d = data()
    d.bands = d.bands or {}
    local b = args and args.band
    if b == nil then
        local threads = d.ledger.threads or {}
        local th = args and args.tale and threads[tostring(args.tale)]
        local key = th and th.vars and th.vars.band
        if not key then
            for _, t in pairs(threads) do if t.status == "open" and t.vars and t.vars.band then key = t.vars.band; break end end
        end
        local kept = key and d.bands[key]
        if not kept then return nil end
        return { band = kept }
    end
    if type(b) == "string" then b = d.bands[b] or { key = b } end
    if type(b) ~= "table" then return nil end
    local band = { key = tostring(b.key or "company"), title = b.title and tostring(b.title) or nil,
        captain = b.captain and tostring(b.captain) or nil, regard = tonumber(b.regard) or 0 }
    d.bands[band.key] = band
    return { band = band }
end

-- ---------------------------------------------------------------- the day's work: follow-ups and silence (ledger only)
local function daily()
    if not API.settings.ENABLED then return end
    local d = data()
    local any = false
    for _, th in pairs(d.ledger.threads or {}) do if th.status == "open" then any = true end end
    if not any and #(d.ledger.timers or {}) == 0 then
        if not API.settings.BEGIN_BY_ITSELF then return end
    end
    local T, B, s = ready(nil, true)
    if not T then return end
    for _, f in ipairs(T.due(B, s)) do remember(d.recent, { day = s.day, text = f.thread .. " moves on to " .. tostring(f.node) }) end
    for _, r in ipairs(T.silence(B, s)) do
        report(d, s, r.thread, r.world, "silence")
        remember(d.recent, { day = s.day, text = "no answer in " .. tostring(r.thread) .. ": " .. tostring(r.said or r.ended) })
    end
    if API.settings.BEGIN_BY_ITSELF then
        local begun = T.begin(B, s)
        if begun then remember(d.recent, { day = s.day, text = "a tale begins: " .. begun }) end
    end
    API.store.save()
end

-- ---------------------------------------------------------------- commands (tales_<name>)
local function cmdStatus()
    local T, B = loadBook()
    local d = data()
    local out = { ok = T ~= nil, error = S.loadError, engine = T and T.version or nil, problems = S.problems, tales = {}, inHand = {},
        timers = {}, recent = d.recent, worldReported = d.world, settings = { enabled = API.settings.ENABLED, beginByItself = API.settings.BEGIN_BY_ITSELF } }
    if B then
        for _, id in ipairs(B.order) do
            local st = B.stories[id]
            local th = (d.ledger.threads or {})[id]
            out.tales[#out.tales + 1] = { id = id, title = st.title, kind = st.kind, scenes = (function() local n = 0; for _ in pairs(st.nodes or {}) do n = n + 1 end; return n end)(),
                state = th and (th.status .. (th.node and (" at " .. th.node) or (th.status == "open" and ", waiting for a follow-up" or "")) .. (th.outcome and (" (" .. th.outcome .. ")") or "")) or "not begun" }
        end
    end
    for _, t in ipairs(d.ledger.timers or {}) do out.timers[#out.timers + 1] = { day = t.day, tale = t.thread, scene = t.node } end
    for id, th in pairs(d.ledger.threads or {}) do if th.status == "open" then out.inHand[#out.inHand + 1] = id end end
    return out
end
local function cmdOffers(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local snap = { day = s.day, season = s.season, people = s.people, silver = s.silver, wealth = s.wealth, retinue = s.retinue }
    return { ok = true, couldBegin = T.offers(B, s), village = snap }
end
local function cmdOpen(args)
    args = args or {}
    local vars = bandVars(args)
    local T, B, s, why = ready(vars)
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local th, err = T.open(B, s, tid, vars and { band = vars.band.key } or nil)
    if not th then return { ok = false, error = err } end
    API.store.save()
    return { ok = true, tale = tid, scene = T.scene(B, s, tid) }
end
local function cmdScene(args)
    args = args or {}
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local sc = T.scene(B, s, tid)
    if not sc then return { ok = false, error = "nothing waits in " .. tid } end
    return { ok = true, scene = sc }
end
local function cmdChoose(args)
    args = args or {}
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local r = T.choose(B, s, tid, tostring(args.choice or ""))
    if not r.ok then return r end
    local d = data()
    report(d, s, tid, r.world, "answer " .. tostring(args.choice))
    API.store.save()
    r.worldNote = "phase 1: these world changes are reported, not made"
    r.nextScene = T.scene(B, s, tid)
    return r
end
local function cmdDue(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local d = data()
    local fired = T.due(B, s)
    local silent = T.silence(B, s)
    for _, r in ipairs(silent) do report(d, s, r.thread, r.world, "silence") end
    API.store.save()
    return { ok = true, day = s.day, followUps = fired, silences = silent }
end
local function cmdMatters(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    return { ok = true, matters = T.matters(B, s) }
end
-- A whole walk on a COPY of the ledger: { tale, choices = { "examine", "spare" }, days = 0 } or { tale, steps = { { choose = "buy" }, { pass = 36 }, ... } }.
-- The village is the real one, read now; the ledger and the world are copies (T.simulate makes the world changes on them).
local function cmdDry(args)
    args = args or {}
    local vars = bandVars(args)
    local T, B, s, why = ready(vars)
    if not T then return { ok = false, error = why } end
    s.ledger = deepCopy(s.ledger)
    -- the stock of every good the book asks about, read through the lazy reader BEFORE it is taken off (taken off
    -- first, the dry run saw an empty village store); then a plain copy the walk may change
    local goods = {}
    for _, item in ipairs({ 6, 12, 16, 18, 28, 172, 216, 330, 335 }) do goods[item] = tonumber(s.goods[item]) or 0 end
    s.goods = goods
    local tid = tostring(args.tale or "")
    local lines = {}
    local function show()
        local sc = T.scene(B, s, tid)
        if not sc then lines[#lines + 1] = "(nothing waits in " .. tid .. ")"; return end
        lines[#lines + 1] = "== " .. tostring(sc.title) .. " [day " .. s.day .. "]" .. (sc.speakerName and (" - " .. sc.speakerName .. ", " .. tostring(sc.moodWords)) or "")
        lines[#lines + 1] = sc.text
        if sc.quip then lines[#lines + 1] = "(" .. sc.quip .. ")" end
        for _, rc in ipairs(sc.recall or {}) do lines[#lines + 1] = "You recall: " .. rc end
        for i, c in ipairs(sc.choices) do lines[#lines + 1] = i .. ". [" .. c.id .. "] " .. c.label .. (c.ok and "" or ("  [closed: " .. tostring(c.why) .. "]")) end
    end
    if not s.ledger.threads or not s.ledger.threads[tid] or s.ledger.threads[tid].status ~= "open" then
        if s.ledger.threads then s.ledger.threads[tid] = nil end
        local th, err = T.open(B, s, tid, vars and { band = vars.band.key } or nil)
        if not th then return { ok = false, error = err } end
    end
    local steps = args.steps
    if type(steps) ~= "table" then
        steps = {}
        for _, c in ipairs(args.choices or {}) do steps[#steps + 1] = { choose = c } end
    end
    show()
    for _, st in ipairs(steps) do
        if st.pass then
            s.day = s.day + (tonumber(st.pass) or 0)
            for _, f in ipairs(T.due(B, s)) do lines[#lines + 1] = "... day " .. s.day .. ": " .. f.thread .. " moves on to " .. tostring(f.node) end
            for _, r in ipairs(T.silence(B, s)) do
                local did = T.simulate(s, r.world)
                lines[#lines + 1] = "... no answer: " .. tostring(r.said or r.ended) .. (#did > 0 and (" [" .. table.concat(did, ", ") .. "]") or "")
            end
        else
            local r = T.choose(B, s, tid, tostring(st.choose))
            if not r.ok then lines[#lines + 1] = "> " .. tostring(st.choose) .. ": refused (" .. tostring(r.why) .. ")"; break end
            local did = T.simulate(s, r.world)
            lines[#lines + 1] = "> " .. tostring(r.label or st.choose) .. (r.luck and ("  (" .. r.luck .. " luck)") or "")
            if r.said then lines[#lines + 1] = "  " .. r.said end
            if #did > 0 then lines[#lines + 1] = "  [" .. table.concat(did, ", ") .. "]" end
            if r.ended then lines[#lines + 1] = "  [the tale ends: " .. r.ended .. "]" end
        end
        show()
    end
    return { ok = true, transcript = lines, note = "a copy: the save's record and the game are untouched" }
end
local function cmdReset(args)
    args = args or {}
    local d = data()
    if args.tale then
        local tid = tostring(args.tale)
        if d.ledger.threads then d.ledger.threads[tid] = nil end
        local keep = {}
        for _, t in ipairs(d.ledger.timers or {}) do if t.thread ~= tid then keep[#keep + 1] = t end end
        d.ledger.timers = keep
        if d.ledger.unlocked then d.ledger.unlocked[tid] = nil end
    else
        d.ledger, d.world, d.recent = {}, {}, {}
    end
    API.store.save()
    return { ok = true, reset = args.tale or "everything" }
end

return {
    name = "tales",
    title = "Tales",
    version = "0.1.0",
    api = "1",
    about = "Stories that branch and remember: a friar with a doubtful relic, a mercenary's goat. Being built; nothing in it shows in the game yet.",
    author = "Domesday",
    settings = {
        ENABLED = { type = "bool", default = true, text = "the tales run: their record is kept, and what follows from your answers comes due" },
        BEGIN_BY_ITSELF = { type = "bool", default = false, text = "a tale may begin by itself when one fits the village (off until the tales can be seen and answered in the game)" },
        MAX_OPEN = { type = "number", default = 3, min = 1, max = 6, text = "at most this many tales in hand at once" },
        GAP_DAYS = { type = "number", default = 40, min = 5, max = 365, text = "at least this many days between two tales beginning" },
        FIRST_DAY = { type = "number", default = 60, min = 0, max = 720, text = "no tale begins before this many days into a game" },
    },
    start = function(api)
        API = api
        loadBook()
        api.onDay(function() local ok, e = pcall(daily); if not ok then api.log("day: " .. tostring(e)) end end)
        api.command("status", cmdStatus)
        api.command("offers", cmdOffers)
        api.command("open", cmdOpen)
        api.command("scene", cmdScene)
        api.command("choose", cmdChoose)
        api.command("due", cmdDue)
        api.command("matters", cmdMatters)
        api.command("dry", cmdDry)
        api.command("reset", cmdReset)
        if S.loadError then api.log("could not load: " .. S.loadError) end
    end,
    reloaded = function(api) API = api end,
}
