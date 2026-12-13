-- domesday_i18n.lua: the mod's languages (written 2026-12-05). Platform part, loaded by commands.lua after the core and
-- before the plugins, and again whenever its text changes (or the core was reloaded and lost these functions).
-- Research and the audit of every text the mod shows: research\translations.md.
--
-- How the game does it (read live, 0.8.117): the game does NOT use Unreal's localisation (GetLocalizedCultures lists
-- only "en"; no .locres files outside the encrypted paks). Every text is a row of a DataTable whose row struct is
-- /Script/ManorLords.LocalizedText: 19 FString columns, one per language, named by the game's own codes (below).
-- The player's language is the game instance's Settings.lang_txt (an FName, "en_US" etc.; BP_MLGameInstance_C),
-- chosen on the game's Settings > Language page; the game reads the matching column when it shows a text.
--
-- What this gives every part of the mod (the global `Domesday`):
--   Domesday.lang()                    the player's language now, as the game's column name ("en_US", "ja_JA" ...)
--   Domesday.t(text, args, domain)     `text` (the English) in the player's language, from the language files;
--                                      English when there is no translation. {name} in the text is filled from
--                                      args.name; a {placeholder} without an argument is left as it is ({br} stays).
--   Domesday.tl(lang, text, args, domain)  the same for a given language (to fill all 19 columns of a game row)
--   Domesday.tAll(text, args, domain)  { [lang] = text } for all 19 languages
--   Domesday.T(domain)                 a function(text, args) bound to a domain: local T = Domesday.T("events")
--   Domesday.languages()               the 19 column names, English first, in the game's own order
--   Domesday.rowText(row)              a game LocalizedText row's text in the player's language (English if empty)
--   the bus event "lang.changed" { from, to } when the player switches language (looked at every 3 s)
-- Language files: plugins\<domain>\lang\<lang>.lua, each `return { ["English text"] = "translation", ... }`.
-- The domain is the plugin's folder name; the platform's own texts (Mods page, Settings tab) are "_platform"
-- (plugins\_platform has no plugin.lua, so the plugin loader never sees it). A text not found under its domain is
-- looked for in every other domain's file of that language, so a shared phrase needs translating only once.
-- Commands: i18n_status, i18n_missing { lang, plugin, full }, i18n_lang { lang } (a stand-in language for the mod
-- only, for checking translations without touching the game's own setting; { lang = "" } ends it), i18n_reload.
--
-- Rules kept: one read of the game per look (the game instance by its remembered path, its class checked, the FName
-- copied to a plain string at once); nothing here writes to the game.

local D = Bridge.Domesday
if not D then return nil end
Bridge.G.i18n = Bridge.G.i18n or {}
local I = Bridge.G.i18n
I.files = I.files or {}        -- "domain|lang" -> { text, map, n }
I.seen = I.seen or {}          -- domain -> { [english] = true }: every text asked for in this game run
I.lost = nil                   -- (a list nobody read, dropped 2026-12-06; this frees one kept from before a reload)
I.state = I.state or { reads = 0, changes = 0, lookups = 0, misses = 0 }
I.merged = I.merged or {}      -- lang -> { [english] = translation } across every domain (rebuilt when files change)

local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU",
    "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
local NAMES = { en_US = "English", zh_CN = "简体中文", zh_TW = "繁體中文", ja_JA = "日本語", ko_KR = "한국어",
    de_DE = "Deutsch", es_ES = "Español", fr_FR = "Français", pt_BR = "Português (Brasil)", pl_PL = "Polski",
    ru_RU = "Русский", it_IT = "Italiano", tr_TR = "Türkçe", cs_CZ = "Čeština", hu_HU = "Magyar", uk_UA = "Українська",
    da_DK = "Dansk", nl_NL = "Nederlands", sv_SE = "Svenska" }
local IS = {}
for _, l in ipairs(LANGS) do IS[l] = true end
local PLATFORM = "_platform"
local DIR = Bridge.dir .. "plugins/"
local GI_CLASS = "BP_MLGameInstance_C"
local SEEN_MAX = 4000          -- per domain, so a text with a number baked in cannot grow the table without end

local function log(t) if Bridge.log then Bridge.log("i18n: " .. tostring(t)) end end
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

function D.languages() local t = {}; for i, l in ipairs(LANGS) do t[i] = l end; return t end
function D.languageName(l) return NAMES[l] end

-- ---------------------------------------------------------------- the player's language
-- The game instance lives as long as the game process: found once, then looked up by its path (a hit costs
-- nothing; only a miss is dear, and then it is found again).
local function gameInstance()
    if I.giPath then
        local ok, g = pcall(StaticFindObject, I.giPath)
        if ok and valid(g) then return g end
        I.giPath = nil
    end
    local ok, g = pcall(FindFirstOf, "MLGameInstance")
    if not (ok and valid(g)) then return nil end
    local okc, cname = pcall(function() return g:GetClass():GetFName():ToString() end)
    if not (okc and cname == GI_CLASS) then return nil end
    local okn, full = pcall(function() return g:GetFullName() end)
    if not okn or full:find("Default__", 1, true) then return nil end
    pcall(function() I.giPath = (g:GetFullName():gsub("^%S+%s+", "")) end)
    return g
end
local function readLang()
    local g = gameInstance()
    if not g then return nil end
    local ok, l = pcall(function() return g.Settings.lang_txt:ToString() end)
    I.state.reads = I.state.reads + 1
    if ok and type(l) == "string" and IS[l] then return l end
    return nil
end
-- look again (from the 3-second pass, and from lang() when the last look is old); tells the bus of a change
local function refresh()
    local l = readLang()
    I.langAt = os.clock()
    if not l then return I.lang end
    if I.lang and l ~= I.lang then
        I.state.changes = I.state.changes + 1
        I.state.lastChange = I.lang .. " -> " .. l .. " at " .. os.date("%H:%M:%S")
        log("the game's language is now " .. l .. " (was " .. I.lang .. ")")
        local was = I.lang
        I.lang = l
        if D.emit and not I.override then pcall(D.emit, "lang.changed", { from = was, to = l }) end
    end
    I.lang = l
    return l
end
function D.lang()
    if I.override then return I.override end
    if not I.lang or os.clock() - (I.langAt or 0) > 5 then refresh() end
    return I.lang or "en_US"
end
-- the game's own setting, whatever stand-in the mod uses
function D.gameLang() return I.lang or refresh() or "en_US" end

-- ---------------------------------------------------------------- language files
local function parse(text, where)
    local chunk, err = load(text, "=" .. where, "t", {})
    if not chunk then return nil, "syntax: " .. tostring(err) end
    local ok, t = pcall(chunk)
    if not ok then return nil, "loading: " .. tostring(t) end
    if type(t) ~= "table" then return nil, "it must return a table" end
    local map, n = {}, 0
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == "string" and v ~= "" then map[k] = v; n = n + 1 end
    end
    return map, n
end
local function fileOf(domain, lang) return DIR .. domain .. "/lang/" .. lang .. ".lua" end
-- one domain's file for one language, read once and again only by reload()
local function dict(domain, lang)
    local key = domain .. "|" .. lang
    local f = I.files[key]
    if f then return f.map end
    local text = Bridge.readFile(fileOf(domain, lang))
    f = { text = text or false, map = {}, n = 0 }
    if text then
        local map, n = parse(text, domain .. "/lang/" .. lang .. ".lua")
        if map then f.map, f.n = map, n else f.err = n; log(domain .. "/lang/" .. lang .. ".lua: " .. tostring(n)) end
    end
    I.files[key] = f
    return f.map
end
-- every domain the mod knows of: the platform, the built-in and added plugins, and any domain asked for so far
local function domains()
    local list, seen = {}, {}
    local function add(n) if type(n) == "string" and n ~= "" and not seen[n] then seen[n] = true; list[#list + 1] = n end end
    add(PLATFORM)
    pcall(function() for n in pairs(Bridge.G.plug.list or {}) do add(n) end end)
    pcall(function() for n in pairs(Bridge.G.plug.builtin or {}) do add(n) end end)
    for n in pairs(I.seen) do if n ~= "?" then add(n) end end
    for key in pairs(I.files) do add(key:match("^(.-)|")) end
    table.sort(list)
    return list
end
I.domains = domains
-- every domain's file of one language in one table (a domain's own entry wins over another's; the platform last)
local function merged(lang)
    local m = I.merged[lang]
    if m then return m end
    m = {}
    local list = domains()
    for i = #list, 1, -1 do
        for k, v in pairs(dict(list[i], lang)) do if m[k] == nil or list[i] ~= PLATFORM then m[k] = v end end
    end
    I.merged[lang] = m
    return m
end

-- read every file already looked at again (a translation added with the game running shows within 30 s)
local function reload(all)
    local changed = 0
    for key, f in pairs(I.files) do
        local domain, lang = key:match("^(.-)|(.+)$")
        if all or lang == D.lang() then
            local text = Bridge.readFile(fileOf(domain, lang))
            if (text or false) ~= f.text then I.files[key] = nil; changed = changed + 1 end
        end
    end
    -- a domain seen since the merged tables were made may have files of its own
    if changed > 0 or all then I.merged = {} else
        local have = I.mergedDomains or 0
        local n = #domains()
        if n ~= have then I.merged = {}; I.mergedDomains = n end
    end
    if changed > 0 then log(changed .. " language file(s) read again") end
    return changed
end

-- ---------------------------------------------------------------- translating
local function fill(s, args)
    if type(args) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k)
        local v = args[k]
        if v == nil then return nil end                     -- not ours ({br}, a placeholder of the game): left as it is
        return tostring(v)
    end))
end
D.i18nFill = fill
local function note(domain, text, lang)
    local d = domain or "?"
    local s = I.seen[d]
    if not s then s = { n = 0 }; I.seen[d] = s end
    if not s[text] and s.n < SEEN_MAX then s[text] = true; s.n = s.n + 1 end
end
local function lookup(lang, text, domain)
    if lang == "en_US" then return nil end
    local v = domain and dict(domain, lang)[text]
    if v then return v end
    return merged(lang)[text]
end
function D.tl(lang, text, args, domain)
    if type(text) ~= "string" or text == "" then return text end
    if not IS[lang] then lang = "en_US" end
    I.state.lookups = I.state.lookups + 1
    local out = lookup(lang, text, domain)
    if not out then
        if lang ~= "en_US" then I.state.misses = I.state.misses + 1 end
        note(domain, text, lang)
        out = text
    elseif I.seen[domain or "?"] == nil or not I.seen[domain or "?"][text] then
        note(domain, text, "en_US")
    end
    return fill(out, args)
end
function D.t(text, args, domain) return D.tl(D.lang(), text, args, domain) end
function D.tAll(text, args, domain)
    local out = {}
    for _, l in ipairs(LANGS) do out[l] = D.tl(l, text, args, domain) end
    return out
end
function D.T(domain) return function(text, args) return D.tl(D.lang(), text, args, domain) end end
-- a LocalizedText row of the game (from DataTable:FindRow) in the player's language; English when that is empty
function D.rowText(row)
    if row == nil then return nil end
    local l = D.lang()
    local ok, s = pcall(function() return row[l]:ToString() end)
    if ok and type(s) == "string" and s ~= "" then return s end
    local ok2, en = pcall(function() return row.en_US:ToString() end)
    if ok2 and type(en) == "string" then return en end
    return nil
end

-- ---------------------------------------------------------------- the passes
if D.every then
    D.every("i18n", "lang", 3, function() refresh() end)
    D.every("i18n", "files", 30, function() reload(false) end)
end
refresh()

-- ---------------------------------------------------------------- finding the English a domain shows
-- What a domain says is known three ways: what was asked for in this game run (I.seen); what its source files hold in
-- a call T("..."), Domesday.t("...") and the like, or as the value of a field a player reads (title = "...",
-- text = "...", label = "..." ...); and what any language file of the domain has (so a text one translator added is
-- missing in the other languages). The game's Lua cannot list a folder: a plugin's other files are found from the
-- names its plugin.lua gives them ("camp.lua", BOOK = { "wendreda", ... } -> book/wendreda.lua).
local FIELDS = { title = true, text = true, label = true, about = true, hint = true, goodText = true, badText = true,
    help = true, header = true, body = true, descr = true, who = true, words = true, line = true, group = true, intro = true,
    question = true, answer = true, reply = true, tale = true, summary = true, caption = true, tooltip = true,
    omen = true, omenTitle = true, afterTitle = true, arrive = true, passBy = true }
local CALLS = { "T", "t", "tl", "tAll", "_T", "L", "tr" }
-- a Lua string literal starting at position i (the quote); returns its text and the position after it
local function literal(src, i)
    local q = src:sub(i, i)
    if q ~= '"' and q ~= "'" then return nil end
    local out, j = {}, i + 1
    while j <= #src do
        local c = src:sub(j, j)
        if c == "\\" then
            local n = src:sub(j + 1, j + 1)
            local map = { n = "\n", t = "\t", ['"'] = '"', ["'"] = "'", ["\\"] = "\\", r = "\r" }
            if map[n] then out[#out + 1] = map[n]; j = j + 2
            elseif n == "\n" then out[#out + 1] = "\n"; j = j + 2
            else
                local d = src:match("^%d%d?%d?", j + 1)
                if d then out[#out + 1] = string.char(tonumber(d) % 256); j = j + 1 + #d
                else out[#out + 1] = n; j = j + 2 end
            end
        elseif c == q then return table.concat(out), j + 1
        elseif c == "\n" then return nil
        else out[#out + 1] = c; j = j + 1 end
    end
    return nil
end
-- literals joined by `..` only (a value with anything else in it is built at run time: not a fixed text)
local function joined(src, i)
    local s, j = literal(src, i)
    if not s then return nil end
    while true do
        local k = src:match("^%s*%.%.%s*()", j)
        if not k then break end
        local s2, j2 = literal(src, k)
        if not s2 then return nil, j end
        s, j = s .. s2, j2
    end
    local after = src:match("^[ \t]*()", j)
    local c = src:sub(after, after)
    if c ~= "," and c ~= "}" and c ~= ")" and c ~= "" and c ~= "\n" and c ~= "\r" and c ~= ";" then
        if not src:sub(after, after + 2):match("^end") then return nil, j end
    end
    return s, j
end
local function stripComments(src)
    -- long comments, then line comments outside strings (a rough cut, enough for finding texts)
    src = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")
    local out = {}
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        local inS, q, cut = false, nil, nil
        local k = 1
        while k <= #line do
            local c = line:sub(k, k)
            if inS then
                if c == "\\" then k = k + 1 elseif c == q then inS = false end
            elseif c == '"' or c == "'" then inS, q = true, c
            elseif c == "-" and line:sub(k + 1, k + 1) == "-" then cut = k; break end
            k = k + 1
        end
        out[#out + 1] = cut and line:sub(1, cut - 1) or line
    end
    return table.concat(out, "\n")
end
local function plausible(s)
    return #s >= 2 and s:find("%a") and not s:find("^[%w_]+$") or (s:find("^%u%l+$") ~= nil)
end
local function isField(key)
    return FIELDS[key] or key == "LABEL" or key:match("_LABEL$") or key:match("_TITLE$") or key:match("_TEXT$")
end
local function scanSource(src, found)
    -- developer text between the two comments  -- i18n:off  and  -- i18n:on  is not a text a player reads
    src = src:gsub("%-%-[ \t]*i18n:off.-%-%-[ \t]*i18n:on", "")
    src = stripComments(src)
    -- an explicit call: whatever text it is given (a bare table or row name such as DT_Translation_Jobs is not a text)
    local function take(pos) local s = joined(src, pos); if s and s:find("%a") and not s:find("^%w+_[%w_]+$") then found[s] = true end end
    for _, name in ipairs(CALLS) do
        for pos in src:gmatch("[^%w_%.:]" .. name .. "%s*%(%s*()[\"']") do take(pos) end
        for pos in src:gmatch("[%.:]" .. name .. "%s*%(%s*()[\"']") do take(pos) end
        if name == "tl" then
            for pos in src:gmatch("[%.:]tl%s*%(%s*[%w_%.]+%s*,%s*()[\"']") do take(pos) end
        end
    end
    -- a field a player reads (title = "...", label = "...", LABEL = "Mods" ...)
    for key, pos in src:gmatch("([%a_][%w_]*)%s*=%s*()[\"']") do
        if isField(key) then
            local s = joined(src, pos)
            if s and plausible(s) then found[s] = true end
        end
    end
    -- a choice: { "value", "Words" } inside a choices = { ... } list, and a tale's { "chronicle", "Words." }. Any
    -- other pair of strings is a test step, a flag or a table name (655 such pairs counted 2026-12-06), not a text.
    for list in src:gmatch("choices%s*=%s*(%b{})") do
        for words in list:gmatch("{%s*\"[%w_]+\"%s*,%s*\"([^\"\\]+)\"%s*}") do
            if plausible(words) then found[words] = true end
        end
    end
    for words in src:gmatch("{%s*\"chronicle\"%s*,%s*\"([^\"\\]+)\"%s*}") do
        if plausible(words) then found[words] = true end
    end
    return found
end
I.scanSource = scanSource
-- a domain's files: plugin.lua and the files it names
local function sourceFiles(domain)
    if domain == PLATFORM then
        return { Bridge.dir .. "Scripts/domesday_modsmenu.lua", Bridge.dir .. "Scripts/domesday_settingsmenu.lua", Bridge.dir .. "Scripts/domesday_plugins.lua" }
    end
    local base = DIR .. domain .. "/"
    local main = Bridge.readFile(base .. "plugin.lua")
    if not main then return {} end
    local list, seen = { base .. "plugin.lua" }, { ["plugin.lua"] = true }
    for n in main:gmatch("[\"']([%w_/]+%.lua)[\"']") do
        local rel = n:gsub("^plugins/" .. domain .. "/", "")
        if not seen[rel] and Bridge.readFile(base .. rel) then seen[rel] = true; list[#list + 1] = base .. rel end
    end
    local book = main:match("BOOK%s*=%s*(%b{})")
    if book then
        for n in book:gmatch("[\"']([%w_]+)[\"']") do
            local rel = "book/" .. n .. ".lua"
            if not seen[rel] and Bridge.readFile(base .. rel) then seen[rel] = true; list[#list + 1] = base .. rel end
        end
    end
    return list
end
I.sourceFiles = sourceFiles
-- the platform's settings rows whose meaning comes from a plugin's own comment (they have no help of their own)
local function settingsTexts(domain, found)
    local SM = Bridge.SettingsMenu
    if not (SM and SM.CATALOG and D.settingText and SM.domainOf) then return end
    for _, m in ipairs(SM.CATALOG) do
        if SM.domainOf(m.module) == domain then
            for _, e in ipairs(m.rows) do
                if e.key and not e.help then
                    local ok, t = pcall(D.settingText, m.module, e.key)
                    if ok and type(t) == "string" and t ~= "" then found[t] = true end
                end
            end
        end
    end
end
local function known(domain)
    local found = {}
    for _, f in ipairs(sourceFiles(domain)) do
        local src = Bridge.readFile(f)
        if src then pcall(scanSource, src, found) end
    end
    for t in pairs(I.seen[domain] or {}) do if t ~= "n" then found[t] = true end end
    -- the title and about the Mods page shows for it
    pcall(function()
        for _, e in ipairs(Bridge.Plugins.catalog() or {}) do
            if e.name == domain then
                if type(e.title) == "string" then found[e.title] = true end
                if type(e.about) == "string" and e.about ~= "" then found[e.about] = true end
            end
        end
    end)
    for _, l in ipairs(LANGS) do for k in pairs(dict(domain, l)) do found[k] = true end end
    settingsTexts(domain, found)
    return found
end
I.known = known

-- ---------------------------------------------------------------- commands
function Bridge.commands.i18n_status()
    local files = {}
    for key, f in pairs(I.files) do
        if f.text then files[#files + 1] = key .. ": " .. f.n .. (f.err and (" (" .. f.err .. ")") or "") end
    end
    table.sort(files)
    return { lang = D.lang(), gameLang = I.lang, override = I.override, name = NAMES[D.lang()], languages = LANGS,
        state = I.state, filesRead = files, domains = domains() }
end
-- args: { lang = "ja_JA" (default: the player's), plugin = "<domain>" (default: all), full = true (every text, not 20) }
-- A plugin that is built but shows nothing in the game yet is counted apart (notShownYet), not in `missing`: take it
-- out of this table when it goes live.
I.NOT_SHOWN_YET = { tales = true }
function Bridge.commands.i18n_missing(args)
    args = type(args) == "table" and args or {}
    local lang = args.lang or D.lang()
    if not IS[lang] then return { error = "no such language: " .. tostring(lang) .. " (one of: " .. table.concat(LANGS, ", ") .. ")" } end
    local list = args.plugin and { args.plugin } or domains()
    local out, totalMissing, totalKnown, totalParked = {}, 0, 0, 0
    for _, domain in ipairs(list) do
        local all = known(domain)
        local mine = dict(domain, lang)
        local missing, n = {}, 0
        for text in pairs(all) do
            n = n + 1
            if lang ~= "en_US" and not mine[text] and not merged(lang)[text] then missing[#missing + 1] = text end
        end
        table.sort(missing)
        if n > 0 then
            local parked = I.NOT_SHOWN_YET[domain] == true
            if parked then totalParked = totalParked + #missing else totalMissing = totalMissing + #missing end
            totalKnown = totalKnown + n
            local shown = missing
            if not args.full and #missing > 20 then
                shown = {}
                for i = 1, 20 do shown[i] = missing[i] end
                shown[21] = "... and " .. (#missing - 20) .. " more (full = true lists them all)"
            end
            out[#out + 1] = { plugin = domain, file = "plugins/" .. domain .. "/lang/" .. lang .. ".lua", texts = n,
                translated = n - #missing, missing = #missing, list = shown, notShownYet = parked or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.notShownYet == true) ~= (b.notShownYet == true) then return b.notShownYet == true end
        return a.missing > b.missing
    end)
    return { lang = lang, name = NAMES[lang], texts = totalKnown, missing = totalMissing, notShownYet = totalParked, plugins = out,
        note = "texts = what the source files show plus what was asked for since the game started; a text built at run time (numbers in it) is found only once it is shown" }
end
-- a stand-in language for the mod's own texts (session only; the game's setting is never touched)
function Bridge.commands.i18n_lang(args)
    args = type(args) == "table" and args or {}
    local l = args.lang
    if l == nil or l == "" or l == "auto" then I.override = nil
    elseif IS[l] then I.override = l
    else return { ok = false, error = "no such language: " .. tostring(l) } end
    pcall(D.emit, "lang.changed", { from = nil, to = D.lang(), standIn = I.override ~= nil })
    return { ok = true, lang = D.lang(), gameLang = I.lang, override = I.override }
end
function Bridge.commands.i18n_reload()
    I.files, I.merged = {}, {}
    return { ok = true, lang = D.lang() }
end

Bridge.I18n = I
return I
