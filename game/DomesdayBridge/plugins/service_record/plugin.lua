-- The service record: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_service_record.lua,
-- moved here unchanged but for its registrations, which are in start() at the end). Retainers as people: a service
-- record per retainer, and quirks earned by service.
--
-- What the game has: 53 quirks (one per retainer, stored on the unit in ASMUnit.quirks and written to the
-- save), an editable name, and an empty "Defeated foes" heading. It counts nothing per soldier.
--
-- What this module adds:
--   1. A service record per retainer, kept by the mod in data/service_record.lua: days served (since the
--      record began), battles fought and survived, the foes who fell in his battles (deaths in the enemy
--      squads his squad was engaged with; the game counts no kills per man, and its per-squad kill list
--      "killTimes" stayed empty in every battle recorded), battle experience earned, comrades lost, and every
--      quirk change with its day.
--   2. Earned quirks. Service can change a man, rarely and only in ways the record explains:
--        veteran  "Fought in many battles"       after surviving CONFIG.veteranBattles battles
--        scarred  (the scar on his backside)     after surviving a heavy defeat, or after his squad broke and fled
--        coward   "Always tries to avoid danger" after breaking a second time
--      "Broke" = his retinue squad was in the game's own fleeing state (FSquad.Control == ESquadControl
--      Fleeing, 3) on CONFIG.routTicks ticks of the battle while he was in it. The unit's "morale" is NOT
--      used: it stayed 1.00 in every sample ever recorded (188 fight samples, 46 battle entries), also in
--      battles where 4 of 22 retainers fell. The squad's cohesion is not used either: it goes well below
--      zero in battles the retinue wins (down to -0.40 in the recorded fight, which nobody fled).
--        chess    "A master of chess"            after a quiet year in garrison
--      Only a quirk that is flavour only (no effect in mod_quirks.lua) is ever replaced, or one this module
--      itself gave earlier (scarred -> coward, scarred/chess -> veteran, coward -> veteran when he redeems
--      himself). A quirk with an effect that the man came with is never touched.
--
-- How it stays honest:
--   * A battle is one engagement of the retinue squad, from the first sign of fighting until
--     CONFIG.battleQuietSeconds of game time without any. It only counts if men were actually seen fighting
--     (or a kill or a death was logged); a flag that flickers is thrown away.
--   * Every entry carries the game clock (the engine's game time, which the game keeps in its save file).
--     Since the records follow the save (commands.lua) a load normally brings back the record stored with
--     that very save, whose clock is never ahead of the loaded game's. The "rollback" below is the fallback
--     for a loaded game that was given a LATER record (a save with no copy of its own, the records of
--     before the load being kept, or another town's on the same map): the record's clock is then ahead of
--     the game's, and everything recorded after the loaded moment is removed again, so the record matches
--     the save being played, including the quirk (which the game itself saves and restores).
--   * The quirk is written once, at the moment it is earned, into the slot the game saves. Nothing is
--     applied per tick, so nothing can stack. The quirk's effect comes from mod_quirks.lua as for any quirk.
--   * Retainers are remembered by name (namesakes are told apart by quirk and experience), never by object.
--     A record that is "away" or presumed fallen is only given to a man of that name who also carries the
--     same quirk and about the same experience, so a new recruit or a renamed man never takes it over.
--   * If the calendar, the squad or the quirk table cannot be read, the module does nothing.
--
-- Other modules: Bridge.serviceRecordLines(unit) -> up to 5 short lines for the retinue screen;
-- Bridge.serviceRecordEarned(unit) -> text or nil.
-- Commands: service_record_status; developer commands (no button calls them): service_record_selftest,
-- service_record_rehearsal, service_record_revert.

local CONFIG = {
    enabled = true,               -- false: no counting, no quirk changes, no lines on the retinue screen
    earnQuirks = true,            -- false: keep the records but never change a quirk

    rosterEveryTicks = 5,         -- read the whole retinue (stood-down men too) every N module ticks (a tick is 3 s); every tick while the roll is called after a battle
    battleQuietSeconds = 60,      -- game seconds without fighting after which an engagement is over (one battle, not one per clash); a game day is about 45
    softOnlyMaxSeconds = 180,     -- an "engaged" flag with nobody actually fighting for this long ends the engagement
    minFightTicks = 2,            -- ticks with men seen fighting needed for an engagement to count as a battle (a kill or a death also counts)
    maxXpStep = 3.0,              -- experience growth above this in one tick is not battle experience (a load or an editor change) and is ignored
    missingScans = 10,            -- roster reads a man must be absent before he is "away", or presumed fallen after a battle

    heavyShare = 1 / 3,           -- a battle is a heavy defeat for the survivors when at least this share of the retainers in it fell...
    heavyMinDead = 2,             -- ...and at least this many
    countRouts = true,            -- a man "broke" when his squad fled (the game's own fleeing state) ... false: nobody ever breaks
    routTicks = 2,                -- ...on at least this many ticks (3 s apart) of one battle; an ordered retreat does not count

    veteranBattles = 5,           -- battles survived to earn "veteran" (also: battles a coward must stand firm in to redeem himself)
    cowardRouts = 2,              -- times a man must break before he is a "coward" (the first time leaves him "scarred")
    garrisonDays = 360,           -- days served, and days without a battle, to earn "chess" (a quiet year in garrison)
    garrisonSpread = 90,          -- ...plus up to this many days more, a different number for each man, so that men who joined together do not all change on the same day
    minBattlesBetweenChanges = 3, -- battles a man must survive after one quirk change before service can change him again
    maxChangesPerRetainer = 3,    -- most quirk changes one man can go through in his whole service

    keepSignals = 12,             -- battles whose squad readings (fleeing, wavering, cohesion, morale) are kept for checking the rules
    keepBattles = 40,             -- battles kept one by one per man; older ones are folded into his totals
    maxRecords = 80,              -- most records kept per map (the fallen and the long absent are dropped first)
    maxLineChars = 62,            -- display lines are kept to this length (the retinue screen cuts at 62)
}
if Bridge.applySettings then Bridge.applySettings("service_record", CONFIG) end   -- the player's own values from data/settings.lua

-- the quirks service can give, and which earlier EARNED quirk each may replace (a flavour quirk always may)
local EARNED = {
    coward  = { over = { scarred = true } },
    scarred = { over = {} },
    veteran = { over = { scarred = true, chess = true, coward = true } },
    chess   = { over = {} },
}

local FLEEING = 3   -- ESquadControl::Fleeing (ManorLords_enums.hpp: Full 0, Engaged 1, Partial 2, Fleeing 3, Encamped 4)
local FILE = Bridge.data .. "service_record.lua"

Bridge.G.service_record = Bridge.G.service_record or {}
local S = Bridge.G.service_record
S.tickCount = 0               -- the first tick after every (re)load of this file reads the whole retinue
S.mem = S.mem or {}           -- level name -> working memory (strings and numbers only, never game objects)

-- ------------------------------------------------------------------ small helpers
local function round(v, places)
    local m = 10 ^ (places or 0)
    return math.floor(v * m + 0.5) / m
end

local function deepcopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = deepcopy(x) end
    return t
end

-- Lua source for a value made of numbers, strings, booleans and tables (arrays or string-keyed maps).
local function ser(v, ind)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        if math.type(v) == "integer" or v == math.floor(v) then return string.format("%d", v) end
        local s = string.format("%.3f", v):gsub("0+$", "")
        s = s:gsub("%.$", "")                      -- 25.9999 prints as "26.000": write 26, not "26."
        return s
    elseif t == "string" then return string.format("%q", v)
    elseif t == "boolean" then return v and "true" or "false"
    elseif t == "table" then
        ind = ind or ""
        local inner = ind .. " "
        local parts = {}
        if #v > 0 then
            for i = 1, #v do parts[#parts + 1] = inner .. ser(v[i], inner) end
        else
            local keys = {}
            for k, _ in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            for _, k in ipairs(keys) do
                local x = v[k]
                if x == nil then x = v[tonumber(k)] end
                if x ~= nil then parts[#parts + 1] = inner .. string.format("[%q] = ", k) .. ser(x, inner) end
            end
        end
        if #parts == 0 then return "{}" end
        return "{\n" .. table.concat(parts, ",\n") .. "\n" .. ind .. "}"
    end
    return "nil"
end

local function plural(n, one, many) return n == 1 and one or many end
local function dayText(y, d) return "year " .. tostring(y or "?") .. ", day " .. tostring(d or "?") end   -- (English: for the status commands)

-- A text in the player's language (the English is the key in lang/<language>.lua); English when there is none.
-- Only what a player reads goes through here (the lines on the retinue screen and the villager card); the status
-- commands and the record file stay in English.
local function tr(s, a)
    if type(s) ~= "string" then return s end
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, "service_record")
        if ok and type(r) == "string" then return r end
    end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end))
end
-- the same without a language: the English with its {placeholders} filled (the stand-in tests read the lines)
local function plain(s, a) return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end)) end

-- Why service changed a man's quirk, as the player reads it. A change keeps the reason as a code and its numbers
-- (c.code, c.n1, c.n2) beside the English sentence c.why; a record written before 2026-12-06 has the sentence only.
local function reasonText(c, say)
    local tr = say or tr                        -- (the stand-in tests pass `plain`)
    local n1 = tonumber(c.n1) or 0
    local s1 = string.format("%d", math.floor(n1 + 0.5))
    local s2 = string.format("%d", math.floor((tonumber(c.n2) or 0) + 0.5))
    if c.code == "brokeAgain" then
        if n1 == 2 then return tr("broke a second time") end
        if n1 == 3 then return tr("broke a third time") end
        return tr("broke a {n}th time", { n = s1 })
    elseif c.code == "broke" then return tr("broke and fled")
    elseif c.code == "heavy" then return tr("heavy defeat, {lost} of {of} fell", { lost = s1, of = s2 })
    elseif c.code == "firm" then return tr("stood firm in {n} battles", { n = s1 })
    elseif c.code == "survived" then return tr("survived {n} battles", { n = s1 })
    elseif c.code == "garrisonYear" then return tr("a year in garrison")
    elseif c.code == "garrison" then return tr("{n} days in garrison", { n = s1 })
    end
    return tostring(c.why)
end

-- A line's length in characters, not bytes (a translated line has letters of several bytes).
local function chars(s)
    if utf8 then local ok, n = pcall(utf8.len, s); if ok and n then return n end end
    return #s
end
-- Cut to the line length, counted in characters and never inside one.
local function cut(s, C)
    s = tostring(s):gsub("[\r\n]+", " ")
    local max = (C or CONFIG).maxLineChars
    if chars(s) > max then
        local at = max - 2                      -- the byte where character number max - 2 begins
        if utf8 then local ok, b = pcall(utf8.offset, s, max - 2); at = ok and b or nil end
        if at then s = s:sub(1, at - 1) .. "..." end
    end
    return s
end

-- ------------------------------------------------------------------ the record
-- foes = deaths in the enemy squads engaged with his squad, summed over the battles in which they could be
-- read (foesKnown counts those battles). The old field "kills" (from the squad's empty killTimes list) is
-- no longer read: it was 0 in every battle, never a measurement.
local function totals(r)
    local b = r.base or {}
    local T = { fought = b.fought or 0, survived = b.survived or 0, foes = b.foes or 0, foesKnown = b.foesKnown or 0, lost = b.lost or 0,
        xp = b.xp or 0, heavy = b.heavy or 0, broke = b.broke or 0 }
    for _, e in ipairs(r.battles) do
        T.fought = T.fought + 1
        if not e.died then T.survived = T.survived + 1 end
        if e.foes then T.foes = T.foes + e.foes; T.foesKnown = T.foesKnown + 1 end
        T.lost = T.lost + (e.lost or 0)
        T.xp = T.xp + (e.xp or 0)
        if e.heavy then T.heavy = T.heavy + 1 end
        if e.broke then T.broke = T.broke + 1 end
    end
    return T
end

-- battles survived after game time t; firmOnly leaves out the ones he broke in
local function survivedSince(r, t, firmOnly)
    local n = 0
    for _, e in ipairs(r.battles) do
        if e.t > t and not e.died and not (firmOnly and e.broke) then n = n + 1 end
    end
    return n
end

local function lastChange(r) return r.changes[#r.changes] end

-- May service replace the quirk he carries now?
local function replaceable(env, r, cur, over)
    local info = env.quirkInfo(cur)
    if not info then return false end                 -- a quirk we know nothing about: leave it alone
    if info.flavourOnly then return true end
    local lc = lastChange(r)
    return (lc ~= nil and lc.to == cur and over ~= nil and over[cur] == true)
end

-- Decide whether this man earns a quirk now. entry = the battle that just ended (nil on the daily check).
-- Returns the new quirk and the reason in plain words, or nil.
local function decide(env, r, now, entry, unitQuirks)
    local C = env.cfg
    if not C.earnQuirks or r.locked then return nil end
    if #r.changes >= C.maxChangesPerRetainer then return nil end
    local cur = r.quirk
    if type(cur) ~= "string" or cur == "" or cur:find(",", 1, true) then return nil end   -- none, or several: do nothing
    local lc = lastChange(r)
    if lc and survivedSince(r, lc.t, false) < C.minBattlesBetweenChanges then return nil end
    local T = totals(r)

    -- why: the reason in English (kept in the record as before); code, n1, n2: the same as a code and its numbers,
    -- from which reasonText() words it in the player's language
    local function try(to, why, code, n1, n2)
        if to == cur then return nil end
        if not env.known(to) or not env.quirkInfo(to) then return nil end     -- not in the game's quirk table: do nothing
        if not replaceable(env, r, cur, EARNED[to].over) then return nil end
        -- the game's own conflict rules (DT_Quirks.conflictingQuirks), against any other quirk he keeps
        local bad = env.conflicts(to) or {}
        for _, q in ipairs(unitQuirks or {}) do
            if q ~= cur and (bad[q] or (env.conflicts(q) or {})[to]) then return nil end
        end
        return to, why, code, n1, n2
    end

    if entry and not entry.died then
        if entry.broke and T.broke >= C.cowardRouts then
            -- the reasons are kept short: "Earned '<quirk>' (year N, day N): <reason>" must fit one line of 62
            local to, why, code, n1, n2 = try("coward", "broke a " .. (T.broke == 2 and "second" or (T.broke == 3 and "third" or (T.broke .. "th"))) .. " time",
                "brokeAgain", T.broke)
            if to then return to, why, code, n1, n2 end
        end
        if entry.broke then
            -- "broke" = his squad was in the game's fleeing state during the battle (not an ordered retreat)
            local to, why, code, n1, n2 = try("scarred", "broke and fled", "broke")
            if to then return to, why, code, n1, n2 end
        elseif entry.heavy then
            local to, why, code, n1, n2 = try("scarred", "heavy defeat, " .. (entry.lost or 0) .. " of " .. (entry.of or 0) .. " fell",
                "heavy", entry.lost or 0, entry.of or 0)
            if to then return to, why, code, n1, n2 end
        end
        if not entry.broke then
            if cur == "coward" then
                -- only reachable for a coward this module made (replaceable() checks that): redemption
                local firm = lc and survivedSince(r, lc.t, true) or 0
                if firm >= C.veteranBattles then
                    local to, why, code, n1, n2 = try("veteran", "stood firm in " .. firm .. " battles", "firm", firm)
                    if to then return to, why, code, n1, n2 end
                end
            elseif T.survived >= C.veteranBattles then
                local to, why, code, n1, n2 = try("veteran", "survived " .. T.survived .. " battles", "survived", T.survived)
                if to then return to, why, code, n1, n2 end
            end
        end
    elseif not entry then
        local served = (now.day or 0) - (r.firstDay or now.day or 0)
        -- each man's own few days on top (always the same for the same man): they used to change all at once
        local spread = math.max(0, math.floor(tonumber(C.garrisonSpread) or 0))
        local extra = spread > 0 and (((tonumber(r.id) or 0) * 37 + 11) % (spread + 1)) or 0
        if served >= C.garrisonDays + extra then
            local quiet = true
            for _, e in ipairs(r.battles) do
                if (e.day or 0) > now.day - C.garrisonDays then quiet = false; break end
            end
            if quiet then
                -- the wording follows the setting: only about 365 days is "a year"
                local aYear = C.garrisonDays >= 360 and C.garrisonDays <= 366
                local to, why, code, n1, n2 = try("chess", aYear and "a year in garrison" or (math.floor(C.garrisonDays) .. " days in garrison"),
                    aYear and "garrisonYear" or "garrison", math.floor(C.garrisonDays))
                if to then return to, why, code, n1, n2 end
            end
        end
    end
    return nil
end

-- What he can still earn by fighting, for the display: quirk and battles to go (or nil).
local function nextStep(env, r)
    local C = env.cfg
    if not C.earnQuirks or r.locked or #r.changes >= C.maxChangesPerRetainer then return nil end
    local cur = r.quirk
    if type(cur) ~= "string" or cur == "" or cur:find(",", 1, true) or cur == "veteran" then return nil end
    if not env.known("veteran") or not env.quirkInfo("veteran") then return nil end
    if not replaceable(env, r, cur, EARNED.veteran.over) then return nil end
    local lc = lastChange(r)
    local need
    if cur == "coward" then
        need = C.veteranBattles - (lc and survivedSince(r, lc.t, true) or 0)
    else
        need = C.veteranBattles - totals(r).survived
        if lc then need = math.max(need, C.minBattlesBetweenChanges - survivedSince(r, lc.t, false)) end
    end
    return "veteran", math.max(1, need)
end

-- A quirk's name as the player reads it (the game's row names have underscores and one misspelling).
local QUIRK_WORDS = { chess = "chess master", chivalrious = "chivalrous", afraid_horses = "afraid of horses" }
-- In another language than English the short words above would stand in English inside a translated line (the
-- villager card showed „veteran“ in German, 2026-12-06): there the quirk is named by the game's own line for it
-- in that language (DT_Translation_Quirks, what the game itself shows on the man). Read once per quirk and language.
S.quirkLines = S.quirkLines or {}
local function gameQuirkLine(q)
    local Dm = Bridge.Domesday
    local lang = Dm and type(Dm.lang) == "function" and Dm.lang() or "en_US"
    if lang == "en_US" or type(Dm.rowText) ~= "function" then return nil end
    local L = S.quirkLines[lang]
    if not L then L = {}; S.quirkLines[lang] = L end
    local v = L[q]
    if v == nil then
        v = false
        pcall(function()
            local t = S.quirkTextPath and StaticFindObject(S.quirkTextPath) or nil
            if not (t and t:IsValid()) then
                t = nil
                for _, d in ipairs(FindAllOf("DataTable") or {}) do
                    if d:IsValid() then
                        local full = d:GetFullName()
                        if full:match("[^.]+$") == "DT_Translation_Quirks" then t = d; S.quirkTextPath = full:match("^%S+%s+(.+)$"); break end
                    end
                end
            end
            if not t then return end
            local r = t:FindRow(q)
            if not r then return end
            local s = Dm.rowText(r)
            if type(s) == "string" and s ~= "" then v = (s:gsub("%.%s*$", "")) end
        end)
        L[q] = v
    end
    return v or nil
end
-- (theGames: also look for the game's line; the stand-in tests ask for the English words whatever the language)
local function quirkWord(q, theGames)
    q = tostring(q or "")
    return (theGames and gameQuirkLine(q)) or QUIRK_WORDS[q] or (q:gsub("_", " "))
end
-- A name made shorter by `over` characters and one for the "…" (never under 10): the game's line for a quirk can
-- be long, and the sentence around it has to keep its end on a line of the retinue screen.
local function shorter(name, over)
    name = tostring(name)
    local n = chars(name)
    local keep = math.max(10, n - over - 1)
    if keep >= n or not utf8 then return nil end
    local ok, at = pcall(utf8.offset, name, keep + 1)
    if not ok or type(at) ~= "number" then return nil end
    return (name:sub(1, at - 1):gsub("%s+$", "")) .. "\xE2\x80\xA6"
end

-- Up to five short lines about one man, the most telling first (the retinue screen shows the first two).
-- Each line is one sentence with {placeholders}, or a heading with a list of counted things joined by ", " (the
-- English has a key for one and a key for many: "{n} day" and "{n} days"). env.tr: the stand-in tests' own wording.
local function lines(D, r, env)
    local tr = env.tr or tr
    local C = env.cfg
    local T = totals(r)
    local out = {}
    local function whole(n) return string.format("%d", math.floor((tonumber(n) or 0) + 0.5)) end
    local function date(y, d) return tr("year {y}, day {d}", { y = tostring(y or "?"), d = tostring(d or "?") }) end
    local days = math.max(0, (D.day or 0) - (r.firstDay or D.day or 0))
    local l1 = { days == 1 and tr("Service: {n} day", { n = whole(days) }) or tr("Service: {n} days", { n = whole(days) }),
        T.survived == 1 and tr("{n} battle survived", { n = whole(T.survived) }) or tr("{n} battles survived", { n = whole(T.survived) }) }
    if T.heavy > 0 then
        l1[#l1 + 1] = T.heavy == 1 and tr("{n} heavy defeat", { n = whole(T.heavy) }) or tr("{n} heavy defeats", { n = whole(T.heavy) })
    end
    out[#out + 1] = table.concat(l1, ", ")

    -- the quirk line comes second when service has changed, or can still change, his quirk; else fourth
    local cur = r.quirk or ""
    local lc = lastChange(r)
    local to, need = nextStep(env, r)
    local info = cur ~= "" and env.quirkInfo(cur) or nil
    local quirkLine, telling = nil, true
    -- the quirks' names: the game's own lines outside English (not in the stand-in tests, which read English)
    local theGames = env.tr == nil
    local names = { cur = quirkWord(cur, theGames), to = to and quirkWord(to, theGames) or "" }
    local function quirkSentence()
        if lc and lc.to == cur and lc.byPlayer then
            return tr("You put '{quirk}' back; service will not change it", { quirk = names.cur }), true
        elseif lc and lc.to == cur then
            local a = { quirk = names.cur, date = date(lc.y, lc.d), next = names.to, n = to and whole(need) or "",
                reason = reasonText(lc, tr) }
            if to and need == 1 then return tr("Earned '{quirk}' ({date}); '{next}' in {n} battle", a), true
            elseif to then return tr("Earned '{quirk}' ({date}); '{next}' in {n} battles", a), true end
            return tr("Earned '{quirk}' ({date}): {reason}", a), true
        elseif to then
            local a = { quirk = names.cur, next = names.to, n = whole(need) }
            return (need == 1 and tr("'{quirk}' is only for show; '{next}' after {n} more battle", a)
                or tr("'{quirk}' is only for show; '{next}' after {n} more battles", a)), true
        elseif info and not info.flavourOnly then
            return tr("Quirk '{quirk}' is his own; service will not change it", { quirk = names.cur }), false
        end
        return nil, true
    end
    quirkLine, telling = quirkSentence()
    -- The game's line for a quirk is longer than the English word: such a sentence may run to a line and a half
    -- (the retinue screen breaks it at a space, the villager card has the room). Past that the longer name is
    -- shortened, not the sentence's end cut off.
    local longNames = theGames and (gameQuirkLine(cur) or (to and gameQuirkLine(to))) and true or false
    local quirkMax = C.maxLineChars + 40
    if longNames then
        for _ = 1, 4 do
            if not quirkLine or chars(quirkLine) <= quirkMax then break end
            local which = chars(names.to) > chars(names.cur) and "to" or "cur"
            local short = shorter(names[which], chars(quirkLine) - quirkMax)
            if not short then break end
            names[which] = short
            quirkLine, telling = quirkSentence()
        end
    end
    if quirkLine and telling then out[#out + 1] = quirkLine end
    -- the foes are named only for battles in which the enemy squads could be read; otherwise no number
    -- at all rather than a 0 that was never measured
    local comrades = T.lost == 1 and tr("{n} comrade lost", { n = whole(T.lost) }) or tr("{n} comrades lost", { n = whole(T.lost) })
    if T.foesKnown > 0 then
        local foes = T.foes == 1 and tr("{n} foe fell", { n = whole(T.foes) }) or tr("{n} foes fell", { n = whole(T.foes) })
        out[#out + 1] = tr("In his battles: {list}", { list = foes .. ", " .. comrades })
    else
        out[#out + 1] = tr("In his battles: {list}", { list = comrades })
    end
    out[#out + 1] = tr("Battle experience earned: +{xp}", { xp = string.format("%.1f", T.xp) })
    if quirkLine and not telling then out[#out + 1] = quirkLine end

    local last = r.battles[#r.battles]
    if last then
        -- who was lost (men of his squad) and that it was the squad that fled; the foes go first and are the
        -- first to be left out when the line would be longer than the screen's
        local a = { lost = whole(last.lost or 0), of = whole(last.of or 0) }
        local tail = { tr("{lost} of {of} men lost", a) }
        if last.broke then tail[#tail + 1] = tr("squad fled") end
        local when = date(last.y, last.d)
        local line
        if last.foes then
            local foes = last.foes == 1 and tr("{n} foe fell", { n = whole(last.foes) }) or tr("{n} foes fell", { n = whole(last.foes) })
            line = tr("Last battle ({date}): {list}", { date = when, list = foes .. ", " .. table.concat(tail, ", ") })
        end
        if not line or chars(line) > C.maxLineChars then
            line = tr("Last battle ({date}): {list}", { date = when, list = table.concat(tail, ", ") })
        end
        out[#out + 1] = line
    else
        out[#out + 1] = tr("No battle since his record began ({date})", { date = date(r.firstY, r.firstD) })
    end
    while #out > 5 do table.remove(out) end
    for i = 1, #out do
        if longNames and out[i] == quirkLine then out[i] = cut(out[i], { maxLineChars = quirkMax }) else out[i] = cut(out[i], C) end
    end
    return out
end

-- ------------------------------------------------------------------ the bookkeeping (pure Lua: no game calls in here)
-- D   = the saved data for one map         { clock, day, year, doy, nextId, seq, records = {...}, open = {...} }
-- M   = working memory for that map        { keys = unit key -> record id, missing = id -> count, sq = squad -> last counts }
-- obs = what was seen this tick            { clock, day, year, doy, full, units = {...}, squads = {...} }
-- env = { cfg, quirkInfo(q), known(q), conflicts(q), setQuirk(unit, from, to) }
local function stampOf(obs) return { t = obs.clock, day = obs.day, y = obs.year, d = obs.doy } end

local function newRecord(D, u, obs)
    local r = { id = D.nextId, name = u.name, firstT = obs.clock, firstDay = obs.day, firstY = obs.year, firstD = obs.doy,
        quirk = u.quirk, origQuirk = u.quirk, lastXp = u.xp, battles = {}, changes = {} }
    D.nextId = D.nextId + 1
    D.records[#D.records + 1] = r
    return r
end

local function markFallen(M, r, obs, presumed)
    r.fell = stampOf(obs)
    if presumed then r.fell.presumed = true end
    r.away = nil
    M.dirty = true
end

-- An earlier save was loaded: take back everything recorded after the moment we are now at.
local function rollback(D, M, obs, env)
    local keep, removed = {}, 0
    for _, r in ipairs(D.records) do
        if (r.firstT or 0) <= obs.clock then
            for i = #r.battles, 1, -1 do
                if r.battles[i].t > obs.clock then table.remove(r.battles, i); removed = removed + 1 end
            end
            for i = #r.changes, 1, -1 do
                if r.changes[i].t > obs.clock then table.remove(r.changes, i); removed = removed + 1 end
            end
            if r.fell and r.fell.t > obs.clock then r.fell = nil; removed = removed + 1 end
            if r.away and r.away.t > obs.clock then r.away = nil end
            if r.locked and r.locked > obs.clock then r.locked = nil end
            r.lastXp = nil                                   -- read afresh; the difference is not battle experience
            local lc = lastChange(r)
            r.quirk = lc and lc.to or r.origQuirk            -- what the loaded save should hold; re-read from the unit below
            keep[#keep + 1] = r
        else
            removed = removed + 1                            -- he joined after the moment we went back to
        end
    end
    D.records = keep
    if type(D.signals) == "table" then
        for i = #D.signals, 1, -1 do
            if (D.signals[i].t or 0) > obs.clock then table.remove(D.signals, i) end
        end
    end
    for sid, o in pairs(D.open) do
        if o.t0 > obs.clock then D.open[sid] = nil
        else
            if o.lastActive > obs.clock then o.lastActive = obs.clock end
            if o.lastHard and o.lastHard > obs.clock then o.lastHard = obs.clock end
        end
    end
    M.keys, M.missing, M.sq = {}, {}, {}
    D.rollbacks = (D.rollbacks or 0) + 1
    D.lastRollback = { from = D.clock, to = obs.clock, removed = removed, day = obs.day }
    M.dirty = true
end

local function fold(r, C)
    while #r.battles > C.keepBattles do
        local e = table.remove(r.battles, 1)
        local b = r.base or { fought = 0, survived = 0, lost = 0, xp = 0, heavy = 0, broke = 0 }
        b.fought = b.fought + 1
        if not e.died then b.survived = b.survived + 1 end
        if e.foes then b.foes = (b.foes or 0) + e.foes; b.foesKnown = (b.foesKnown or 0) + 1 end
        b.kills = nil                                    -- the old, never-measured figure
        b.lost = b.lost + (e.lost or 0); b.xp = b.xp + (e.xp or 0)
        if e.heavy then b.heavy = b.heavy + 1 end
        if e.broke then b.broke = b.broke + 1 end
        r.base = b
    end
end

local function prune(D, C)
    while #D.records > C.maxRecords do
        local best, bt
        for i, r in ipairs(D.records) do
            local t = (r.fell and r.fell.t) or (r.away and (r.away.t + 1e9)) or nil    -- the fallen first, oldest first; then the absent
            if t and (not bt or t < bt) then best, bt = i, t end
        end
        if not best then break end
        table.remove(D.records, best)
    end
end

local function tryEarn(D, M, r, u, obs, env, entry)
    local to, why, code, n1, n2 = decide(env, r, obs, entry, u.quirks)
    if not to then return end
    local from = r.quirk
    local ok, done = pcall(env.setQuirk, u, from, to)
    if ok and done == true then
        local c = stampOf(obs)
        c.from, c.to, c.why = from, to, why
        c.code, c.n1, c.n2 = code, n1, n2            -- the reason as a code and its numbers: worded in the player's language when shown
        r.changes[#r.changes + 1] = c
        r.quirk = to; u.quirk = to; u.quirks = { to }
        M.dirty = true; M.rescan = true
        M.lastChange = r.name .. ": '" .. from .. "' became '" .. to .. "' (" .. why .. ")"
    else
        M.lastSetProblem = r.name .. ": could not write '" .. to .. "' over '" .. tostring(from) .. "': " .. tostring(done)
    end
end

local function step(D, M, obs, env)
    local C = env.cfg
    M.keys = M.keys or {}; M.missing = M.missing or {}; M.sq = M.sq or {}
    if D.clock and obs.clock < D.clock - 2.0 then rollback(D, M, obs, env) end
    D.clock, D.day, D.year, D.doy = obs.clock, obs.day, obs.year, obs.doy

    -- ---- who is who: by remembered unit key, else by name (namesakes: same quirk first, then closest experience)
    local byId, taken = {}, {}
    for _, r in ipairs(D.records) do byId[r.id] = r end
    for _, u in ipairs(obs.units) do
        u.quirk = table.concat(u.quirks, ",")
        local r = byId[M.keys[u.key] or -1]
        if r and r.name == u.name and not taken[r.id] then taken[r.id] = true; u.rec = r end
    end
    -- A record of a man who is "away" (long unseen) or presumed fallen is only handed to a man of that name
    -- who also carries the same quirk and about the same experience: a new recruit of the same first name,
    -- or a man renamed to it, must start his own record. (loose: the old rule, name first, used for the dead.)
    local function strictFit(r, u)
        if (r.quirk or "") ~= u.quirk then return false end
        return r.lastXp == nil or math.abs(r.lastXp - u.xp) <= C.maxXpStep
    end
    local function bestByName(u, presumedFallen, loose)
        -- the unit is still remembered as the man of another record, under another name: he was renamed,
        -- which the rename step below decides; he must not take over a namesake's away or fallen record
        local mapped = byId[M.keys[u.key] or -1]
        local renamed = mapped ~= nil and mapped.name ~= u.name and not taken[mapped.id] and not mapped.fell
        local best, bs
        for _, r in ipairs(D.records) do
            local fits
            if presumedFallen then fits = r.fell ~= nil and r.fell.presumed == true else fits = r.fell == nil end
            if fits and not loose and (presumedFallen or r.away) and (renamed or not strictFit(r, u)) then fits = false end
            if r.name == u.name and not taken[r.id] and fits then
                local s = (((r.quirk or "") == u.quirk) and 0 or 100) + math.abs((r.lastXp or u.xp) - u.xp)
                if not bs or s < bs then best, bs = r, s end
            end
        end
        return best
    end
    local unknown = {}
    for _, u in ipairs(obs.units) do
        if not u.rec and not u.dead then
            local r = bestByName(u, false) or bestByName(u, true)
            if r then taken[r.id] = true; u.rec = r; M.keys[u.key] = r.id
            else unknown[#unknown + 1] = u end
        end
    end
    -- nobody of that name on record. Either a new man, or the player gave a man a new name (the retinue
    -- screen allows it): the same unit, same quirk, same experience, and nobody left who carries the old name.
    for _, u in ipairs(unknown) do
        local r, wait = nil, false
        local old = byId[M.keys[u.key] or -1]
        if old and not taken[old.id] and not old.fell and old.name ~= u.name and (old.quirk or "") == u.quirk
            and math.abs((old.lastXp or u.xp) - u.xp) <= C.maxXpStep then
            if not obs.full then
                wait = true                                  -- decide when the whole retinue has been read
            else
                local carried = false
                for _, v in ipairs(obs.units) do
                    if v ~= u and v.name == old.name then carried = true; break end
                end
                if not carried then
                    M.lastRename = "'" .. old.name .. "' is now '" .. u.name .. "'"
                    old.name = u.name
                    r = old
                    M.dirty = true
                end
            end
        end
        if not wait then
            if not r then r = newRecord(D, u, obs); byId[r.id] = r; M.dirty = true end
            taken[r.id] = true; u.rec = r; M.keys[u.key] = r.id
        end
    end
    -- the dead: forget them as living men (the record moves to the roll of the fallen)
    for _, u in ipairs(obs.units) do
        if u.dead then
            if not u.rec and obs.full then
                local r = bestByName(u, false, true)
                if r then taken[r.id] = true; u.rec = r; M.keys[u.key] = r.id end
            end
            local r = u.rec
            if r and (not r.fell or r.fell.presumed) then markFallen(M, r, obs, false) end
        end
    end
    local unitOf = {}     -- record id -> the living unit seen this tick (never kept beyond this call)
    for _, u in ipairs(obs.units) do
        local r = u.rec
        if r and not u.dead then
            unitOf[r.id] = u
            if r.fell then                                   -- presumed fallen, but here he is
                r.fell = nil
                for _, e in ipairs(r.battles) do e.died = nil end
                M.dirty = true
            end
            if r.away then r.away = nil; M.dirty = true end
            M.missing[r.id] = nil
            if not r.origQuirk then r.origQuirk = u.quirk end
            if r.quirk ~= u.quirk then r.quirk = u.quirk; M.dirty = true end
        end
    end

    -- ---- engagements, one per retinue squad
    for _, sq in ipairs(obs.squads) do
        local sid = tostring(sq.id)
        local o = D.open[sid]
        local fighting = 0
        for _, u in ipairs(obs.units) do
            if not u.dead and u.fighting and (u.member == sq.id or u.squad == sq.id) then fighting = fighting + 1 end
        end
        local last = M.sq[sid]
        local dd = last and math.max(0, (sq.deaths or 0) - last.deaths) or 0
        -- the game's own fleeing state; while any man of the squad is on an ordered (tactical) retreat it is
        -- not counted as breaking
        local ordered = false
        for _, u in ipairs(obs.units) do
            if not u.dead and u.member == sq.id and u.retreating then ordered = true end
        end
        local fleeing = sq.control == FLEEING
        M.sq[sid] = { deaths = sq.deaths or 0, fighting = fighting, engaged = sq.engaged == true, engPct = sq.engPct or 0,
            control = sq.control, wavering = sq.wavering, cohesion = sq.cohesion }
        -- foes: growth of the death lists of the enemy squads engaged with this one (first sight = baseline)
        local df = 0
        if o and sq.foes then
            o.foeBase = o.foeBase or {}
            for eid, n in pairs(sq.foes) do
                local before = o.foeBase[eid]
                if before and n > before then df = df + (n - before) end
                o.foeBase[eid] = n
            end
        end
        local hard = fighting > 0 or df > 0 or dd > 0
        local soft = sq.engaged == true or (sq.engPct or 0) > 0 or fleeing
        if not o and (hard or soft) then
            o = { t0 = obs.clock, day = obs.day, y = obs.year, d = obs.doy, lastActive = obs.clock, hardTicks = 0, deaths = 0, parts = {} }
            D.open[sid] = o
            -- the enemy squads' deaths seen on this first tick are the baseline
            if sq.foes then
                o.foeBase = {}
                for eid, n in pairs(sq.foes) do o.foeBase[eid] = n end
            end
        end
        if o then
            if hard or soft then
                o.lastActive = obs.clock
                for _, u in ipairs(obs.units) do
                    if u.rec and not u.dead and (u.member == sq.id or (u.squad == sq.id and u.fighting)) then
                        local pid = tostring(u.rec.id)
                        if not o.parts[pid] then o.parts[pid] = { xp = 0, fled = 0 } end
                    end
                end
            end
            if hard then
                o.hardTicks = o.hardTicks + 1
                o.lastHard = obs.clock
                if o.hardTicks == C.minFightTicks then M.dirty = true end     -- a real battle is under way: remember it
            end
            if sq.foes then o.foesRead = true; o.foes = (o.foes or 0) + df end
            o.deaths = o.deaths + dd
            -- what the squad showed during the battle (kept with the battle, so the rules can be checked)
            if fleeing and ordered then o.orderedTicks = (o.orderedTicks or 0) + 1
            elseif fleeing then
                o.fledTicks = (o.fledTicks or 0) + 1
                for _, u in ipairs(obs.units) do
                    if u.rec and not u.dead and u.member == sq.id then
                        local p = o.parts[tostring(u.rec.id)]
                        if p then p.fled = (p.fled or 0) + 1 end
                    end
                end
            end
            if sq.wavering then o.waverTicks = (o.waverTicks or 0) + 1 end
            local function low(field, v)
                if type(v) == "number" and v == v and (o[field] == nil or v < o[field]) then o[field] = round(v, 3) end
            end
            low("minCohesion", sq.cohesion); low("minCohesionFactor", sq.cohesionFactor); low("minSquadMorale", sq.morale)
            for _, u in ipairs(obs.units) do
                if not u.dead and u.member == sq.id then low("minUnitMorale", u.morale) end
            end
        end
    end

    -- ---- each living man: battle experience while his battle lasts
    local partOf = {}
    for _, o in pairs(D.open) do
        for pid, p in pairs(o.parts) do partOf[tonumber(pid)] = p end
    end
    for id, u in pairs(unitOf) do
        local r, p = byId[id], partOf[id]
        if r.lastXp and p then
            local d = u.xp - r.lastXp
            if d > 0.0005 and d <= C.maxXpStep then p.xp = p.xp + d end
        end
        r.lastXp = u.xp
    end

    -- ---- the absent (only when the whole retinue was read)
    if obs.full then
        for _, r in ipairs(D.records) do
            if not r.fell and not unitOf[r.id] then
                local n = (M.missing[r.id] or 0) + 1
                M.missing[r.id] = n
                if n >= C.missingScans and not r.away and not partOf[r.id] then
                    r.away = stampOf(obs); M.dirty = true
                end
            end
        end
    end

    -- ---- engagements that have gone quiet
    for sid, o in pairs(D.open) do
        local quiet = obs.clock - o.lastActive >= C.battleQuietSeconds
        local stale = obs.clock - (o.lastHard or o.t0) >= C.softOnlyMaxSeconds
        if quiet or stale then
            local anyFell = false
            for pid, _ in pairs(o.parts) do
                local r = byId[tonumber(pid)]
                if r and r.fell and r.fell.t >= o.t0 then anyFell = true end
            end
            local counted = o.hardTicks >= C.minFightTicks or (o.foes or 0) > 0 or anyFell
            if not counted or next(o.parts) == nil then      -- no fighting seen, or no retainer was in it
                D.open[sid] = nil
                M.discarded = (M.discarded or 0) + 1
            elseif not obs.full then
                M.wantFull = true                            -- need the whole retinue to call the roll
            else
                -- call the roll; wait if somebody is merely out of sight for a moment
                local wait = false
                for pid, _ in pairs(o.parts) do
                    local r = byId[tonumber(pid)]
                    if r and not r.fell and not unitOf[r.id] and (M.missing[r.id] or 0) < C.missingScans then wait = true end
                end
                if not wait then
                    local n, lost = 0, 0
                    for pid, _ in pairs(o.parts) do
                        local r = byId[tonumber(pid)]
                        if r then
                            n = n + 1
                            if not r.fell and not unitOf[r.id] then markFallen(M, r, obs, true) end   -- gone without a trace
                            if r.fell then lost = lost + 1 end
                        end
                    end
                    local heavy = lost >= math.max(C.heavyMinDead, math.ceil(C.heavyShare * n))
                    D.seq = (D.seq or 0) + 1
                    local earners = {}
                    for pid, p in pairs(o.parts) do
                        local r = byId[tonumber(pid)]
                        if r then
                            local died = r.fell ~= nil
                            local e = { n = D.seq, t = obs.clock, day = o.day, y = o.y, d = o.d, of = n,
                                xp = round(p.xp, 2), lost = died and math.max(0, lost - 1) or lost }
                            if o.foesRead then e.foes = o.foes or 0 end            -- only when the enemy squads could be read
                            if died then e.died = true end
                            if heavy and not died then e.heavy = true end
                            if not died and C.countRouts and (p.fled or 0) >= C.routTicks then e.broke = true end
                            r.battles[#r.battles + 1] = e
                            fold(r, C)
                            if not died then earners[#earners + 1] = { r = r, e = e } end
                        end
                    end
                    for _, x in ipairs(earners) do
                        local u = unitOf[x.r.id]
                        if u then tryEarn(D, M, x.r, u, obs, env, x.e) end
                    end
                    -- the squad's readings during this battle, kept (a few battles) so that the "broke" rule can be
                    -- checked against what the game really showed
                    local sig = { n = D.seq, t = obs.clock, y = o.y, d = o.d, squad = sid, retainers = n, fell = lost,
                        foes = o.foesRead and (o.foes or 0) or nil, fightTicks = o.hardTicks, fledTicks = o.fledTicks or 0,
                        orderedRetreatTicks = o.orderedTicks or 0, waveredTicks = o.waverTicks or 0,
                        minCohesion = o.minCohesion, minCohesionFactor = o.minCohesionFactor,
                        minSquadMorale = o.minSquadMorale, minUnitMorale = o.minUnitMorale }
                    D.signals = D.signals or {}
                    D.signals[#D.signals + 1] = sig
                    while #D.signals > math.max(1, C.keepSignals or 12) do table.remove(D.signals, 1) end
                    M.lastBattle = { n = D.seq, day = o.day, year = o.y, dayOfYear = o.d, retainers = n, fell = lost,
                        foesFell = sig.foes or "not read", fledTicks = sig.fledTicks, heavyDefeat = heavy, seconds = round(obs.clock - o.t0, 0) }
                    D.open[sid] = nil
                    M.wantFull = nil
                    M.dirty = true
                end
            end
        end
    end

    -- ---- once a day: long service
    if obs.full and M.lastDay ~= obs.day then
        M.lastDay = obs.day
        for id, u in pairs(unitOf) do
            if not partOf[id] then tryEarn(D, M, byId[id], u, obs, env, nil) end
        end
    end

    prune(D, C)
end

-- ------------------------------------------------------------------ the game side
-- DT_Quirks: which quirks exist and the game's conflict rules (read once; names only)
local function quirkTable()
    if S.dt then return S.dt end
    local names, conflicts, rows, pairsN = {}, {}, 0, 0
    pcall(function()
        for _, t in ipairs(FindAllOf("DataTable") or {}) do
            if t:IsValid() and t:GetFullName():match("[^.]+$") == "DT_Quirks" then
                t:ForEachRow(function(rowName, row)
                    local q = tostring(rowName)
                    names[q] = true; rows = rows + 1
                    pcall(function()
                        for i = 1, #row.conflictingQuirks do
                            local c = row.conflictingQuirks[i]:ToString()
                            conflicts[q] = conflicts[q] or {}; conflicts[q][c] = true
                            conflicts[c] = conflicts[c] or {}; conflicts[c][q] = true
                            pairsN = pairsN + 1
                        end
                    end)
                end)
            end
        end
    end)
    if rows == 0 then return nil end
    S.dt = { names = names, conflicts = conflicts, rows = rows, conflictPairs = pairsN }
    return S.dt
end

local realEnv = {
    cfg = CONFIG,
    quirkInfo = function(q)
        if type(Bridge.quirkInfo) ~= "function" then return nil end       -- the quirks module is not loaded: change nothing
        local ok, info = pcall(Bridge.quirkInfo, q)
        if ok and type(info) == "table" then return info end
        return nil
    end,
    known = function(q) local dt = quirkTable(); return dt ~= nil and dt.names[q] == true end,
    conflicts = function(q) local dt = quirkTable(); return dt and dt.conflicts[q] or {} end,
    -- The one place this module writes to the game: the retainer's single quirk slot, which the game saves.
    setQuirk = function(u, from, to)
        local obj = u.obj
        if not obj or not obj:IsValid() then return "unit gone" end
        if obj.dead then return "unit dead" end
        if not u.inRetinue then return "not a member of a retinue squad" end   -- never write to anyone else
        if #obj.quirks ~= 1 then return "not exactly one quirk" end
        if obj.quirks[1]:ToString() ~= from then return "quirk is not what the record says" end
        obj.quirks[1] = FName(to)
        if obj.quirks[1]:ToString() ~= to then return "write did not take" end
        return true
    end,
}

local function readQuirks(u)
    local res = {}
    for i = 1, #u.quirks do
        local s = u.quirks[i]:ToString()
        if s and s ~= "" and s ~= "None" then res[#res + 1] = s end
    end
    return res
end

-- Read what is needed from the game. Returns nil when the clock or calendar cannot be read (menu, loading).
local function observe(full)
    local eng = FindFirstOf("MyRTSMultiEngineCPP_BP_C")
    if not eng or not eng:IsValid() then return nil end
    local clock = eng:getGameTimeAdjusted()
    if type(clock) ~= "number" or clock ~= clock or clock <= 0 then return nil end
    local tc = FindFirstOf("TemporalComponent")
    if not tc or not tc:IsValid() then return nil end
    local day, year, doy = tonumber(tostring(tc.daysTotal)), tonumber(tc.Year), tonumber(tc.day)
    if not day or not year or not doy then return nil end
    local sc = FindFirstOf("SquadComponent")
    if not sc or not sc:IsValid() then return nil end

    local obs = { clock = clock, day = math.floor(day), year = year, doy = doy, full = full == true, units = {}, squads = {} }
    local byKey = {}
    local function add(u, memberOf)
        pcall(function()
            if not u or not u:IsValid() then return end
            local key = u:GetFullName()
            local e = byKey[key]
            if not e then
                local dead = u.dead == true
                local name, xp = u.DisplayName:ToString(), u.combatExperience
                if type(name) ~= "string" or name == "" or type(xp) ~= "number" then return end
                -- of a dead man only what is needed to find his record is read (name and experience)
                e = { key = key, obj = u, name = name, xp = xp, dead = dead, fighting = false, quirks = {}, squad = 0 }
                if not dead then
                    e.fighting = u.fightingStance == true
                    e.morale = u.morale
                    e.quirks = readQuirks(u)
                    e.squad = u.assignedSquadID.Value
                    pcall(function() e.retreating = u.tacticalRetreat == true end)
                end
                byKey[key] = e
                obs.units[#obs.units + 1] = e
            end
            if memberOf then e.member = memberOf end
        end)
    end
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            local id = r.retinueSquadID.Value
            if not id or id <= 0 then return end
            local s = sc:GetSquad({ Value = id })
            local sq = { id = id, engaged = s.isEngaged == true, engPct = tonumber(s.engagementPercentage) or 0,
                deaths = #s.deathTimes }
            -- what the game says about the squad's state (each read on its own: one failure loses only that)
            pcall(function() sq.control = tonumber(s.Control) end)
            pcall(function() sq.owner = tonumber(s.ownerPawnSetupIndex) end)   -- 0 for the player's retinue (seen live)
            pcall(function() sq.wavering = s.moraleDropChangedStance == true end)
            pcall(function() local c = s.cohesion; if type(c) == "number" then sq.cohesion = c end end)
            pcall(function() local m = s.avgStats.morale; if type(m) == "number" then sq.morale = m end end)
            pcall(function()
                local pf = s.potentialFactors
                for i = 1, #pf do
                    local f, name, eff = pf[i], nil, nil
                    -- the element itself, or (an array inside a struct returned by value) the value it wraps
                    pcall(function() name = f.factorName:ToString(); eff = f.effect end)
                    if type(name) ~= "string" then
                        pcall(function() local g = f:get(); name = g.factorName:ToString(); eff = g.effect end)
                    end
                    if name == "cohesion" and type(eff) == "number" then sq.cohesionFactor = eff end
                end
            end)
            -- the enemy squads it is fighting: its target and its engaged squads (numbers only)
            pcall(function()
                local ids = {}
                pcall(function() local v = tonumber(s.targetSquad.Value); if v and v > 0 then ids[#ids + 1] = v end end)
                local es = s.engagedSquads
                for i = 1, #es do
                    local h, v = es[i], nil
                    pcall(function() v = tonumber(h.Value) end)
                    if not v then pcall(function() v = tonumber(h:get().Value) end) end
                    if v and v > 0 then ids[#ids + 1] = v end
                end
                sq.enemyIds = ids
            end)
            local arr = s.unitArr
            for i = 1, #arr do add(arr[i]:get(), id) end
            obs.squads[#obs.squads + 1] = sq
        end)
    end
    if full then
        for _, u in ipairs(Bridge.retinueUnits()) do add(u, nil) end
    end
    -- a quirk is only ever written to a man who is in, or assigned to, one of the retinue squads just read
    local retinueSquad = {}
    for _, sq in ipairs(obs.squads) do retinueSquad[sq.id] = true end
    -- foes: how many have died so far in each enemy squad engaged with a retinue squad (the game fills each
    -- squad's deathTimes list: seen live, 116 entries on the hares' squad; its killTimes list was empty on all
    -- 24 squads and in all 46 battle entries). sq.foes is set only when at least one enemy squad was read.
    for _, sq in ipairs(obs.squads) do
        if sq.enemyIds then
            local foes = {}
            for _, eid in ipairs(sq.enemyIds) do
                if not retinueSquad[eid] and foes[tostring(eid)] == nil then
                    pcall(function()
                        if sc:IsValidSquad({ Value = eid }) == true then
                            local es = sc:GetSquad({ Value = eid })
                            -- a squad of the same lord is a friend, not a foe
                            local own = sq.owner ~= nil and sq.owner >= 0 and tonumber(es.ownerPawnSetupIndex) == sq.owner
                            if not own then foes[tostring(eid)] = #es.deathTimes end
                        end
                    end)
                end
            end
            if next(foes) ~= nil then sq.foes = foes end    -- no enemy squad read: no number (never a 0 that was not measured)
            sq.enemyIds = nil
        end
    end
    for _, e in ipairs(obs.units) do
        e.inRetinue = (e.member ~= nil) or (retinueSquad[e.squad] == true)
    end
    return obs
end

-- ------------------------------------------------------------------ the data file
local function loadFile()
    if S.file then return S.file end
    local text = Bridge.readFile(FILE)
    if not text or text == "" then
        S.file = { version = 1, levels = {} }
        return S.file
    end
    local chunk = load(text, "=service_record", "t", {})
    local ok, t
    if chunk then ok, t = pcall(chunk) end
    if not ok or type(t) ~= "table" or type(t.levels) ~= "table" then
        S.loadError = "data/service_record.lua could not be read; the module is doing nothing so as not to overwrite it"
        return nil
    end
    S.loadError = nil
    S.fileText = text
    S.file = t
    return t
end

local function dataset(F, level)
    local D = F.levels[level]
    if not D then
        D = { nextId = 1, seq = 0, records = {}, open = {} }
        F.levels[level] = D
    end
    D.records = D.records or {}; D.open = D.open or {}; D.nextId = D.nextId or 1; D.seq = D.seq or 0
    for _, r in ipairs(D.records) do
        r.battles = r.battles or {}; r.changes = r.changes or {}
    end
    return D
end

local function memory(level)
    local M = S.mem[level]
    if not M then M = { keys = {}, missing = {}, sq = {} }; S.mem[level] = M end
    return M
end

local function saveFile(F)
    local text = "-- Domesday service records. Written by mod_service_record.lua; one data set per map.\nreturn " .. ser(F) .. "\n"
    if text == S.fileText then return true end
    if Bridge.atomicWrite(FILE, text) then S.fileText = text; return true end
    return false
end

local function levelName()
    local ok, name = pcall(Bridge.levelName)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- ------------------------------------------------------------------ tick
local function tick()
    if not CONFIG.enabled then S.note = "switched off"; return end
    local t0 = os.clock()
    local F = loadFile()
    if not F then S.note = S.loadError; return end
    S.tickCount = (S.tickCount or 0) + 1
    local level = levelName()
    if not level then S.note = "no map loaded"; return end
    local D, M = dataset(F, level), memory(level)
    -- between roster reads only the rallied squad is read, which is enough to notice and follow a fight
    -- (ticks 1, 1 + N, 1 + 2N ... are roster reads; written this way so that N = 1 means every tick)
    local every = math.max(1, math.floor(tonumber(CONFIG.rosterEveryTicks) or 5))
    local full = ((S.tickCount - 1) % every == 0) or M.wantFull == true
    local obs = observe(full)
    if not obs then S.note = "the game clock or calendar cannot be read: doing nothing"; return end
    S.level = level
    if #obs.units == 0 and next(D.open) == nil then
        S.note = full and "no retainers found" or "idle"
        if not full then S.lastMs = (os.clock() - t0) * 1000 end
        return
    end
    step(D, M, obs, realEnv)
    -- the data file was deleted while the game runs: write it again from what is remembered
    if full and S.fileText and not Bridge.readFile(FILE) then S.fileText = nil; M.dirty = true end
    if M.rescan then
        M.rescan = nil
        pcall(function() Bridge.mods.quirks.rescan() end)      -- the new quirk's effect applies at once
    end
    if M.dirty then
        if saveFile(F) then M.dirty = nil end
    end
    S.note = "running"
    S.lastMs = (os.clock() - t0) * 1000
    if full then S.lastFullMs = S.lastMs end
end

-- ------------------------------------------------------------------ for the core: a copy of the records with every save
-- The game is saving. Write everything that is only in memory, not just what the "dirty" flag covers: the
-- game clock the record stands at, each man's last experience and a battle still open change on every tick
-- without it, and the copy kept with the save must stand at the moment of the save.
-- Plain Lua (no game calls) and it never throws. saveFile() writes only when the text differs.
local function flushRecords()
    pcall(function()
        local F = S.file
        if not F then return end                               -- nothing read yet, or the file could not be read: write nothing
        if saveFile(F) then
            for _, M in pairs(S.mem) do M.dirty = nil end
        end
    end)
end

-- The core has just put another service_record.lua in place (a save was loaded), or removed it. Forget
-- everything read from the old file and all working memory that went with it, so that nothing of the old
-- game is written over the new file. The next tick reads the new file and the whole retinue; no file means
-- no records yet. Until then the functions for other modules answer "nothing" (current() gives nil).
local function reloadRecords()
    S.file, S.fileText, S.loadError = nil, nil, nil
    S.mem = {}                -- per map: unit key -> record id, absence counts, squad kill counts, the dirty flag
    S.level = nil
    S.tickCount = 0           -- the next tick reads the whole retinue
end

-- (registered in start() below: the stand-in module entry "service_record" keeps these records, the settings and the
-- game-update check under the feature's old name)

-- ------------------------------------------------------------------ for other modules
local function current()
    if not CONFIG.enabled or not S.file or not S.level then return nil end
    local D = S.file.levels[S.level]
    if not D then return nil end
    return D, memory(S.level)
end

-- the record of a unit: by remembered key, else by name when exactly one living man has that name
local function recordForUnit(D, M, unit)
    local key = unit:GetFullName()
    local id = M.keys and M.keys[key]
    local name = unit.DisplayName:ToString()
    local byName, count = nil, 0
    for _, r in ipairs(D.records) do
        if id and r.id == id and r.name == name and not r.fell then return r end
        if r.name == name and not r.fell and not r.away then byName = r; count = count + 1 end
    end
    if count == 1 then return byName end
    return nil
end

-- Up to 5 short lines about this retainer for the retinue screen ({} when there is nothing to say).
local function serviceRecordLines(unit)
    local ok, res = pcall(function()
        if not unit or not unit:IsValid() then return {} end
        local D, M = current()
        if not D then return {} end
        local r = recordForUnit(D, M, unit)
        if not r then return {} end
        return lines(D, r, realEnv)
    end)
    if ok and type(res) == "table" then return res end
    return {}
end

local function summary(D, r, env)
    local T = totals(r)
    local to, need = nextStep(env, r)
    local lc = lastChange(r)
    local changes = {}
    for _, c in ipairs(r.changes) do
        changes[#changes + 1] = dayText(c.y, c.d) .. ": '" .. tostring(c.from) .. "' became '" .. tostring(c.to) .. "' (" .. tostring(c.why) .. ")"
    end
    return {
        name = r.name, daysServed = math.max(0, (D.day or 0) - (r.firstDay or D.day or 0)), recordBegan = dayText(r.firstY, r.firstD),
        battlesFought = T.fought, battlesSurvived = T.survived, heavyDefeats = T.heavy, timesBroke = T.broke,
        foesFellInHisBattles = T.foesKnown > 0 and T.foes or "not counted yet", battlesWithFoesCounted = T.foesKnown, comradesLost = T.lost, battleExperienceEarned = string.format("%.2f", T.xp),
        quirk = r.quirk or "", quirkAtStart = r.origQuirk or "", quirkEarned = (lc ~= nil and lc.to == r.quirk and not lc.byPlayer),
        quirkChanges = changes, canStillEarn = to or "nothing", battlesToGo = to and need or 0, lockedByPlayer = r.locked ~= nil,
    }
end

-- "earned by service, year 6, day 201: survived 5 battles" when his present quirk came from his service, else nil.
local function serviceRecordEarned(unit)
    local ok, res = pcall(function()
        if not unit or not unit:IsValid() then return nil end
        local D, M = current()
        if not D then return nil end
        local r = recordForUnit(D, M, unit)
        local lc = r and lastChange(r)
        if lc and lc.to == r.quirk and not lc.byPlayer then
            return tr("earned by service, {date}: {reason}", { reason = reasonText(lc),
                date = tr("year {y}, day {d}", { y = tostring(lc.y or "?"), d = tostring(lc.d or "?") }) })
        end
        return nil
    end)
    if ok then return res end
    return nil
end

-- ------------------------------------------------------------------ commands
local function cmdStatus()
    local F = S.file
    local D = F and S.level and F.levels[S.level] or nil
    local M = S.level and memory(S.level) or {}
    local dt = quirkTable()
    -- the share is a setting, so the rule is worded from it ("a third" only while it is a third)
    local heavyText = math.abs(CONFIG.heavyShare - 1 / 3) < 0.01 and "a third" or (math.floor(CONFIG.heavyShare * 100 + 0.5) .. "%")
    local out = {
        module = "service_record", enabled = CONFIG.enabled, earnQuirks = CONFIG.earnQuirks, state = S.note or "not run yet",
        level = S.level or "none", dataFile = FILE, loadError = S.loadError or "none",
        quirksModule = type(Bridge.quirkInfo) == "function", quirkTableRows = dt and dt.rows or 0, gameConflictPairs = dt and dt.conflictPairs or 0,
        lastTickMs = string.format("%.2f", S.lastMs or 0), lastFullTickMs = string.format("%.2f", S.lastFullMs or 0),
        rules = {
            veteran = "survive " .. CONFIG.veteranBattles .. " battles",
            scarred = "survive a heavy defeat (" .. heavyText .. " of the retainers in it fell, at least " .. CONFIG.heavyMinDead ..
                "), or break: be in a retinue squad the game shows fleeing on " .. CONFIG.routTicks ..
                " ticks of a battle (not an ordered retreat)" .. (CONFIG.countRouts and "" or " [breaking is switched off]"),
            coward = "break in battle " .. CONFIG.cowardRouts .. " times; redeemed to veteran by standing firm in " .. CONFIG.veteranBattles .. " battles",
            broke = "measured from the squad's state FSquad.Control == Fleeing (3); the unit's morale is not used (it stayed 1.00 in every recorded battle)",
            foes = "deaths in the enemy squads engaged with his squad (their deathTimes lists), counted while the battle lasts; shown only for battles in which they could be read",
            chess = CONFIG.garrisonDays .. " days served with no battle in that time (and up to " .. (tonumber(CONFIG.garrisonSpread) or 0) .. " days more, different for each man)",
            limits = "only a quirk with no effect, or one this module gave; " .. CONFIG.minBattlesBetweenChanges .. " battles between changes; at most " ..
                CONFIG.maxChangesPerRetainer .. " changes per man",
        },
    }
    if not D then return out end
    out.gameClock = string.format("%.0f", D.clock or 0)
    out.today = dayText(D.year, D.doy)
    out.dayNumber = D.day or 0
    out.battlesCounted = D.seq or 0
    out.engagementsDiscarded = M.discarded or 0
    out.rollbacks = D.rollbacks or 0
    if D.lastRollback then
        out.lastRollback = string.format("day %s: game clock went from %.0f back to %.0f, %d entries taken back", tostring(D.lastRollback.day),
            D.lastRollback.from or 0, D.lastRollback.to or 0, D.lastRollback.removed or 0)
    end
    out.lastBattle = M.lastBattle or "none"
    out.lastQuirkChange = M.lastChange or "none"
    out.lastWriteProblem = M.lastSetProblem or "none"
    out.lastRename = M.lastRename or "none"
    local squads = {}
    for sid, q in pairs(M.sq or {}) do
        local o = D.open[sid]
        squads[#squads + 1] = { squad = sid, fightingNow = q.fighting, engagedFlag = q.engaged, engagementPct = string.format("%.2f", q.engPct or 0),
            deathLog = q.deaths, control = q.control, fleeingNow = q.control == FLEEING, moraleDropChangedStance = q.wavering, cohesion = q.cohesion,
            inBattle = o ~= nil,
            battle = o and { startedDay = o.day, fightTicks = o.hardTicks, foesFell = o.foesRead and (o.foes or 0) or "not read",
                fledTicks = o.fledTicks or 0, waveredTicks = o.waverTicks or 0, quietFor = round((D.clock or 0) - o.lastActive, 0) } or nil }
    end
    out.squads = squads
    out.recentBattleSignals = D.signals or {}
    local retainers, fallen, away = {}, {}, 0
    for _, r in ipairs(D.records) do
        if r.fell then
            fallen[#fallen + 1] = r.name .. ", " .. dayText(r.fell.y, r.fell.d) .. (r.fell.presumed and " (missing after a battle)" or "") ..
                ", " .. totals(r).fought .. " battles"
        elseif r.away then away = away + 1
        else
            local s = summary(D, r, realEnv)
            s.lines = lines(D, r, realEnv)
            retainers[#retainers + 1] = s
        end
    end
    out.retainers = retainers
    out.fallen = fallen
    out.awayRecords = away
    return out
end

-- Put a retainer's quirk back to the one he had when his record began, and stop service changing it again.
-- args: { name = "Kurt" }  (with namesakes: { name = "Kurt", quirk = "coward" } picks the one carrying that quirk)
local function cmdRevert(args)
    args = args or {}
    local D, M = current()
    if not D then return { ok = false, why = "no record data yet" } end
    local obs = observe(true)
    if not obs then return { ok = false, why = "the game cannot be read just now" } end
    local found = {}
    for _, u in ipairs(obs.units) do
        u.quirk = table.concat(u.quirks, ",")
        if not u.dead and u.name == args.name and (not args.quirk or args.quirk == u.quirk) then found[#found + 1] = u end
    end
    if #found ~= 1 then return { ok = false, why = #found == 0 and "no living retainer of that name" or "several retainers match; add quirk = \"...\"" } end
    local u = found[1]
    local r = recordForUnit(D, M, u.obj)
    if not r then return { ok = false, why = "no record for him" } end
    local from, to = u.quirk, r.origQuirk
    if not to or to == "" then return { ok = false, why = "the record does not know his first quirk" } end
    if from ~= to then
        local ok, done = pcall(realEnv.setQuirk, u, from, to)
        if not ok or done ~= true then return { ok = false, why = tostring(done) } end
        local c = stampOf(obs)
        c.from, c.to, c.why, c.byPlayer = from, to, "put back by the player", true
        r.changes[#r.changes + 1] = c
        r.quirk = to
    end
    r.locked = obs.clock
    if S.file and saveFile(S.file) then M.dirty = nil else M.dirty = true end
    pcall(function() Bridge.mods.quirks.rescan() end)
    return { ok = true, name = r.name, quirk = to, was = from, note = "service will not change his quirk again" }
end

-- ------------------------------------------------------------------ stand-in tests (no game object is read or written)
local function testEnv(cfg, dryLog)
    local flavour = { poet = true, joker = true, philosopher = true }
    local effect = { veteran = true, scarred = true, coward = true, chess = true, healer = true }
    return {
        cfg = cfg,
        tr = plain,                                                   -- the lines in English whatever the game's language (the checks read them)
        quirkInfo = function(q)
            if flavour[q] then return { quirk = q, flavourOnly = true } end
            if effect[q] then return { quirk = q, flavourOnly = false } end
            return nil
        end,
        known = function(q) return flavour[q] or effect[q] or false end,
        conflicts = function() return {} end,
        setQuirk = function(u, from, to)
            if not u.fake or u.fake.quirks[1] ~= from then return "stand-in mismatch" end
            u.fake.quirks[1] = to
            if dryLog then dryLog[#dryLog + 1] = u.name .. ": " .. from .. " -> " .. to end
            return true
        end,
    }
end

-- Runs the whole bookkeeping on invented retainers and invented battles, in a sandbox. Touches nothing real.
local function cmdSelftest()
    local cfg = deepcopy(CONFIG)
    cfg.garrisonSpread = 0                                        -- the test counts the days exactly
    local changesLog = {}
    local env = testEnv(cfg, changesLog)
    local D, M = { nextId = 1, seq = 0, records = {}, open = {} }, { keys = {}, missing = {}, sq = {} }
    local clock, day, killLog, keyGen = 1000.0, 100, 0, 0
    local men = {}
    local function man(name, quirk)
        keyGen = keyGen + 1
        local m = { key = "unit_" .. keyGen, name = name, xp = 5.0, quirks = { quirk }, morale = 1.0 }
        men[#men + 1] = m
        return m
    end
    local hansA, hansB, otto, kurt = man("Hans", "poet"), man("Hans", "joker"), man("Otto", "healer"), man("Kurt", "philosopher")
    kurt.sq = 2                                                   -- Kurt serves in a second retinue squad (another region's)
    local extra = {}
    for i = 1, 6 do extra[i] = man("Extra" .. i, "healer") end

    -- one tick of 3 game seconds; o = { fight = true, soft = true, kill = n, flee = true, ordered = true, cohesion = x, xp = 0.1 }
    -- Squad 1 fights an enemy squad (id 900) whose death list grows by o.kill; squad 2 (Kurt's) has no enemy
    -- squad that can be read. flee: squad 2 is in the game's fleeing state; ordered: the same, on an ordered retreat.
    local function tickOnce(o)
        o = o or {}
        clock = clock + 3
        if o.kill then killLog = killLog + o.kill end
        -- as in the game: while they fight only the rallied squad is read, the whole retinue otherwise
        local obs = { clock = clock, day = day, year = 1, doy = day, full = not o.fight and not o.partial, units = {}, squads = {} }
        for _, m in ipairs(men) do
            if not m.gone then
                if o.fight and not m.dead and o.xp ~= 0 then m.xp = m.xp + (o.xp or 0.1) end
                local sid = m.sq or 1
                obs.units[#obs.units + 1] = { key = m.key, name = m.name, xp = m.xp, dead = m.dead == true, fake = m,
                    fighting = (o.fight and not m.dead) or false, morale = m.morale,
                    retreating = (o.fight and o.ordered and sid == 2) and true or nil,
                    quirks = { m.quirks[1] }, squad = sid, member = (o.fight or o.soft) and sid or nil }
            end
        end
        local engaged = (o.fight or o.soft) and true or false
        obs.squads[1] = { id = 1, engaged = engaged, engPct = 0, deaths = 0, control = 0, cohesion = o.cohesion or 1.0,
            foes = o.fight and { ["900"] = killLog } or nil }
        obs.squads[2] = { id = 2, engaged = engaged, engPct = 0, deaths = 0, cohesion = o.cohesion or 1.0,
            control = (o.fight and (o.flee or o.ordered)) and FLEEING or 0 }
        step(D, M, obs, env)
    end
    local function idle(n) for _ = 1, n do tickOnce() end end
    -- a battle: 6 ticks of fighting, then quiet until the engagement closes
    local function battle(o)
        o = o or {}
        for i = 1, 6 do
            if i == 3 then
                for _, m in ipairs(o.die or {}) do m.dead = true end
                for _, m in ipairs(o.vanish or {}) do m.gone = true end
            end
            if i == 4 and o.jump then o.jump.xp = o.jump.xp + 15 end   -- an editor change in mid-battle
            tickOnce({ fight = true, kill = (i == 2) and 3 or nil, flee = o.flee, ordered = o.ordered, cohesion = o.cohesion })
        end
        for _, m in ipairs(o.die or {}) do m.gone = true end       -- the corpse disappears later
        idle(math.ceil(cfg.battleQuietSeconds / 3) + cfg.missingScans)
        day = day + 3
    end
    local function rec(m)
        for _, r in ipairs(D.records) do if M.keys[m.key] == r.id then return r end end
        return nil
    end

    local checks, failed = {}, {}
    local function check(name, cond, got)
        checks[#checks + 1] = name
        if not cond then failed[#failed + 1] = name .. " (got " .. tostring(got) .. ")" end
    end

    idle(3)
    check("ten records, two for the namesakes", #D.records == 10 and rec(hansA) ~= rec(hansB), #D.records)

    for _ = 1, 2 do tickOnce({ soft = true }) end                -- an "engaged" flag with nobody fighting
    idle(math.ceil(cfg.battleQuietSeconds / 3) + 5)
    check("a flag that flickers is not a battle", D.seq == 0 and next(D.open) == nil and totals(rec(kurt)).fought == 0, D.seq)

    battle({ die = { extra[1] }, flee = true, cohesion = -0.4 })  -- battle 1: one man falls in squad 1; Kurt's squad 2 flees
    local T = totals(rec(hansA))
    check("one battle per squad engagement, not per tick", D.seq == 2 and T.fought == 1 and T.survived == 1, D.seq .. "/" .. T.fought)
    check("foes who fell and comrades lost are counted", T.foes == 3 and T.foesKnown == 1 and T.lost == 1, T.foes .. "/" .. T.foesKnown .. "/" .. T.lost)
    check("no foes figure where no enemy squad could be read", totals(rec(kurt)).foesKnown == 0 and rec(kurt).battles[1].foes == nil, totals(rec(kurt)).foesKnown)
    check("battle experience comes from growth", math.abs(T.xp - 0.6) < 0.011, T.xp)
    check("the dead man is on the roll of the fallen", rec(extra[1]) ~= nil and rec(extra[1]).fell ~= nil and rec(extra[1]).battles[1].died == true, "not fallen")
    check("a squad that broke and fled earns scarred", kurt.quirks[1] == "scarred" and #rec(kurt).changes == 1 and rec(kurt).changes[1].why == "broke and fled", kurt.quirks[1])
    check("low cohesion alone is not breaking", hansA.quirks[1] == "poet" and otto.quirks[1] == "healer" and not rec(hansA).battles[1].broke, hansA.quirks[1])
    check("the battle's squad readings are kept", type(D.signals) == "table" and #D.signals == 2 and (function()
        for _, s in ipairs(D.signals) do
            if s.squad == "2" and s.fledTicks == 6 and s.minCohesion == -0.4 then return true end
        end
        return false
    end)(), D.signals and #D.signals)

    -- a load of the same moment: every unit object is new; the namesakes must keep their own records
    local idA, idB = rec(hansA).id, rec(hansB).id
    for _, m in ipairs(men) do keyGen = keyGen + 1; m.key = "reloaded_" .. keyGen end
    M.keys = {}
    idle(1)
    check("namesakes are told apart after a load", rec(hansA).id == idA and rec(hansB).id == idB and #D.records == 10, #D.records)

    battle({ jump = hansA, ordered = true }); battle()             -- battles 2 and 3; Hans's experience is edited during 2,
                                                                   -- and Kurt's squad falls back on an ordered retreat
    check("an experience jump is not battle experience", math.abs(totals(rec(hansA)).xp - 1.7) < 0.011, totals(rec(hansA)).xp)
    check("an ordered retreat is not breaking", totals(rec(kurt)).broke == 1 and not rec(kurt).battles[2].broke, totals(rec(kurt)).broke)
    check("no second change before three more battles", kurt.quirks[1] == "scarred", kurt.quirks[1])

    battle({ die = { extra[2] }, flee = true })                   -- battle 4: Kurt's squad breaks again
    check("breaking a second time earns coward", kurt.quirks[1] == "coward" and #rec(kurt).changes == 2, kurt.quirks[1])
    check("four battles are not enough for veteran", hansA.quirks[1] == "poet", hansA.quirks[1])

    battle()                                                       -- battle 5
    check("five battles survived earn veteran", hansA.quirks[1] == "veteran" and hansB.quirks[1] == "veteran", hansA.quirks[1] .. "/" .. hansB.quirks[1])
    check("a quirk with an effect of his own is never replaced", otto.quirks[1] == "healer" and #rec(otto).changes == 0, otto.quirks[1])
    check("the change is in the record with its reason", rec(hansA).changes[1] and rec(hansA).changes[1].why == "survived 5 battles", "no reason")

    local saveClock, saveDay = clock, day                          -- "a save is made here"
    battle({ die = { extra[3], extra[4] }, vanish = { extra[5] } })   -- battle 6: three of the seven in squad 1 fall
    T = totals(rec(otto))
    check("a heavy defeat is recorded", T.heavy == 1 and T.lost == 5, T.heavy .. "/" .. T.lost)
    check("a man who vanishes in battle is presumed fallen", (function()
        for _, r in ipairs(D.records) do if r.name == "Extra5" then return r.fell ~= nil and r.fell.presumed == true end end
        return false
    end)(), "not presumed")
    check("an earned veteran is not changed by a defeat", hansA.quirks[1] == "veteran" and kurt.quirks[1] == "coward", hansA.quirks[1])

    battle(); battle(); battle()                                   -- battles 7 to 9: Kurt stands firm in 5 since battle 4
    check("a coward who stands firm five times is redeemed", kurt.quirks[1] == "veteran" and #rec(kurt).changes == 3, kurt.quirks[1])
    battle({ die = { extra[6] }, flee = true })                   -- battle 10
    check("no more than three changes for one man", kurt.quirks[1] == "veteran" and #rec(kurt).changes == 3, kurt.quirks[1])
    local l = lines(D, rec(kurt), env)
    check("at most five display lines, none too long", #l >= 3 and #l <= 5 and (function()
        for _, s in ipairs(l) do if #s > cfg.maxLineChars then return false end end
        return true
    end)(), #l)
    local function hasLine(ls, pat)
        for _, s in ipairs(ls) do if s:find(pat) then return true end end
        return false
    end
    local lh = lines(D, rec(hansA), env)
    check("the lines name the foes only where they were counted", hasLine(lh, "^In his battles: 30 foes fell") and hasLine(l, "^In his battles: %d+ comrades? lost"),
        table.concat(lh, " / "))

    -- the earlier save is loaded: the clock goes back, the game restores the saved quirks and the dead
    clock, day = saveClock, saveDay
    kurt.quirks[1] = "coward"
    for i = 3, 6 do extra[i].dead = nil; extra[i].gone = nil end
    for _, m in ipairs(men) do keyGen = keyGen + 1; m.key = "loaded_" .. keyGen end
    idle(2)
    check("loading an earlier save takes back later battles", totals(rec(hansA)).fought == 5 and totals(rec(otto)).heavy == 0, totals(rec(hansA)).fought)
    check("...and later quirk changes", #rec(kurt).changes == 2 and rec(kurt).quirk == "coward", #rec(kurt).changes)
    check("...and brings back the men who fell later", rec(extra[3]) ~= nil and rec(extra[3]).fell == nil and rec(extra[5]) ~= nil and rec(extra[5]).fell == nil, "still fallen")
    check("...but keeps what happened before", rec(hansA).quirk == "veteran" and (D.rollbacks or 0) == 1, rec(hansA).quirk)

    -- long service: a year in garrison without a battle
    local hugo = man("Hugo", "philosopher")
    idle(2)
    day = day + cfg.garrisonDays - 1; idle(2)
    check("not quite a year in garrison changes nothing", hugo.quirks[1] == "philosopher", hugo.quirks[1])
    day = day + 1; idle(2)
    check("a quiet year in garrison earns chess", hugo.quirks[1] == "chess", hugo.quirks[1])
    check("the calendar changes nobody else", otto.quirks[1] == "healer" and hansA.quirks[1] == "veteran" and kurt.quirks[1] == "coward", otto.quirks[1])

    -- the player renames a man on the retinue screen: his record follows him
    local ottoId, nRec = rec(otto).id, #D.records
    otto.name = "Otto the Bold"
    tickOnce({ partial = true })                                  -- a read of the rallied squad only: no decision yet
    local undecided = #D.records == nRec
    idle(1)
    check("a renamed man keeps his record", undecided and rec(otto) ~= nil and rec(otto).id == ottoId and rec(otto).name == "Otto the Bold" and #D.records == nRec,
        #D.records .. " records")

    -- a man long absent ("away") and a new recruit of the same first name: the recruit starts his own record
    local hugoId = rec(hugo).id
    local hugoRec = rec(hugo)
    hugo.gone = true
    idle(cfg.missingScans + 1)
    local wasAway = hugoRec.away ~= nil
    local nBefore = #D.records
    local hugo2 = man("Hugo", "poet")
    idle(1)
    check("a new recruit does not take over an absent namesake's record", wasAway and rec(hugo2) ~= nil and rec(hugo2).id ~= hugoId
        and #D.records == nBefore + 1 and hugoRec.away ~= nil and #hugoRec.changes == 1, tostring(wasAway) .. " " .. #D.records .. " records")
    -- the first Hugo comes back as a new unit object (as after a load): same name, quirk and experience
    hugo.gone = nil; keyGen = keyGen + 1; hugo.key = "back_" .. keyGen
    idle(1)
    check("...while the absent man himself gets his record back", rec(hugo) ~= nil and rec(hugo).id == hugoId and rec(hugo).away == nil
        and rec(hugo2).id ~= hugoId, rec(hugo) and rec(hugo).id)

    -- the data survives being written and read back
    local text = "return " .. ser({ version = 1, levels = { Test = D } })
    local chunk = load(text, "=selftest", "t", {})
    local ok, back = false, nil
    if chunk then ok, back = pcall(chunk) end
    local same, where = false, chunk and tostring(back) or "the text does not parse"
    if ok and type(back) == "table" and type(back.levels) == "table" then
        local a, b = ser(back.levels.Test), ser(D)
        same = a == b
        if not same then
            local i = 1
            while i <= #a and a:sub(i, i) == b:sub(i, i) do i = i + 1 end
            where = "read back [" .. a:sub(math.max(1, i - 40), i + 20) .. "] written [" .. b:sub(math.max(1, i - 40), i + 20) .. "]"
        end
    end
    check("the data file text reads back the same", same, where)

    return { checks = #checks, passed = #checks - #failed, failed = failed, quirkChangesInTest = changesLog,
        exampleLines = l, note = "invented retainers and battles in a sandbox; no game object and no data file was touched" }
end

-- A rehearsal with the REAL retainers as they are now: reads them once, then plays invented battles on a copy
-- of the record. Nothing is written to the game or to the data file. args: { battles = 5, flee = false }
local function cmdRehearsal(args)
    args = args or {}
    local n = math.max(1, math.min(12, math.floor(tonumber(args.battles) or 5)))
    local F = loadFile()
    local level = levelName()
    if not F or not level then return { ok = false, why = "no data or no map" } end
    local seen = observe(true)
    if not seen then return { ok = false, why = "the game cannot be read just now" } end
    local D = deepcopy(dataset(F, level))
    local M = { keys = deepcopy(memory(level).keys or {}), missing = {}, sq = {} }
    local would = {}
    local env = { cfg = CONFIG, quirkInfo = realEnv.quirkInfo, known = realEnv.known, conflicts = realEnv.conflicts,
        setQuirk = function(u, from, to)
            if u.fake.quirks[1] ~= from then return "mismatch" end
            u.fake.quirks[1] = to
            would[#would + 1] = u.name .. ": '" .. from .. "' would become '" .. to .. "'"
            return true
        end }
    local men = {}
    for _, u in ipairs(seen.units) do
        if not u.dead then men[#men + 1] = { key = u.key, name = u.name, xp = u.xp, quirks = u.quirks, squad = u.squad, morale = u.morale } end
    end
    if #men == 0 then return { ok = false, why = "no living retainers" } end
    local clock, kills = seen.clock, 0
    local function tickOnce(fight)
        clock = clock + 3
        local obs = { clock = clock, day = seen.day, year = seen.year, doy = seen.doy, full = true, units = {}, squads = {} }
        local squads = {}
        for _, m in ipairs(men) do
            if fight then m.xp = m.xp + 0.1 end
            obs.units[#obs.units + 1] = { key = m.key, name = m.name, xp = m.xp, dead = false, fake = m, fighting = fight, morale = m.morale,
                quirks = { m.quirks[1] }, squad = m.squad, member = fight and m.squad or nil }
            squads[m.squad] = true
        end
        if fight then kills = kills + 1 end
        -- an invented enemy squad loses a man each fighting tick; args.flee = true makes every squad flee in each battle
        for id, _ in pairs(squads) do
            obs.squads[#obs.squads + 1] = { id = id, engaged = fight, engPct = 0, deaths = 0, foes = { ["rehearsal"] = kills },
                control = (fight and args.flee == true) and FLEEING or 0 }
        end
        step(D, M, obs, env)
    end
    for _ = 1, n do
        for _ = 1, 5 do tickOnce(true) end
        for _ = 1, math.ceil(CONFIG.battleQuietSeconds / 3) + 3 do tickOnce(false) end
    end
    local res = {}
    for _, r in ipairs(D.records) do
        if not r.fell and not r.away then res[#res + 1] = { name = r.name, lines = lines(D, r, env) } end
    end
    return { ok = true, battlesPlayed = n, battlesCounted = (D.seq or 0) - (dataset(F, level).seq or 0), wouldChange = would, retainers = res,
        note = "a rehearsal on a copy: nothing was written to the game or to the data file" }
end

-- ------------------------------------------------------------------ the plugin
return {
    name = "service_record",
    title = "Service records",
    version = "2.0.0",
    api = "1",
    feature = "service_record",        -- its settings, records and game-update check keep the feature's old name
    about = "Each retainer keeps a record of days served, battles, fallen comrades and foes. Service can change his quirk: veteran after 5 battles, scarred after a heavy defeat, coward after fleeing twice.",
    author = "Domesday",

    start = function(api)
        -- the stand-in module entry: the records system copies service_record.lua with every save and puts it back on a
        -- load (flush, reload); the game-update check (compat.lua's contract "service_record") gates it; the Mod page
        -- finds CONFIG. Its tick does nothing: the work is the plugin's timer below, so the plugin card measures it.
        Bridge.mods["service_record"] = { tick = function() end, config = CONFIG, plugin = "service_record",
            records = { files = { "service_record.lua" }, flush = flushRecords, reload = reloadRecords } }
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("service_record") then S.note = "switched off by the game-update check"; return end
            tick()
        end, "tick")
        -- the answers other features ask for, under the platform's names and the old Bridge.* names
        api.provide("serviceRecord.lines", serviceRecordLines, "serviceRecordLines")
        api.provide("serviceRecord.earned", serviceRecordEarned, "serviceRecordEarned")
        -- the same command names as before: service_record_status, _revert, _selftest, _rehearsal
        api.command("status", cmdStatus)
        api.command("revert", cmdRevert)
        api.command("selftest", cmdSelftest)
        api.command("rehearsal", cmdRehearsal)
    end,

    stop = function(api)
        flushRecords()
        if Bridge.mods["service_record"] and Bridge.mods["service_record"].plugin == "service_record" then Bridge.mods["service_record"] = nil end
    end,
}
