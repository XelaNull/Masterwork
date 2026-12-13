-- The "people are leaving" alert: a built-in Domesday plugin (the user, 2026-12-12: left the game running, came back
-- to "You have been defeated": over 89 days every family had walked out, one at a time, and the game never said a
-- word).
--
-- What the game does: when a region's approval is under 20% one family leaves it every month, under 5% three do (the
-- game's table DT_Approval). The game ships an alert for exactly this: its alert table DT_Alerts (5 rows, each a
-- sound and an icon) holds the row "emigration", and its text table DT_Translation_MainUI the words "People are
-- leaving". By the audit of 2026-12-12 nothing in the game ever plays that row, nor the rows "turned_to_bandit" and
-- "botched" (the other two rows, "raiders" and "Enemy", are taken to be the ones in use).
--
-- What this does: watches the player's regions and plays the game's "emigration" alert
--   (a) once when a region's approval is under 20% (the families will now begin to leave: the warning that matters).
--       Once for each spell under 20%: the next warning comes only after approval has been back at 25% or over;
--   (b) each time a region has fewer families than at the last look while its approval is under 20% (a family left).
--   Never more than one alert in 5 game days for a region (a warning that falls in that time waits for its end, a
--   family that left in that time is passed over); one alert at a time however many regions are due; nothing in the
--   main menu; nothing on the day a game was loaded or begun and the whole day after it (the numbers settle). What
--   was last seen of each region and when its last alert was played is kept in the plugin's store, which follows the
--   save: a load does not replay an alert.
--   No popup, no letter, no card, no text of its own: the game's alert only.
--
-- How: every 3 seconds, for each region whose ownerPawn is the player's pawn, two integer reads (#workerFamilies,
-- Approval); the mark of 20% is read once from DT_Approval (the chronicle's way). The alert itself is ONE NEW KIND of
-- game call, in one function (sound, below): PawnCPP:playAlertFromTag(alertTag: Name) on the player's own pawn,
-- after a look that the pawn's DT_Alerts has the row. It is also reachable alone: alerts_test { tag = "emigration" }.
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups, the player's log. Nothing is written to the game's data.
--
-- Commands: alerts_status (each region: last seen, last alert; the last error), alerts_rows (the game's five alert
-- rows: has each a sound and an icon; reads only), alerts_test { tag } (the new call, alone), alerts_dry (the rule
-- on stand-in numbers; touches nothing).

Bridge.G.alerts = Bridge.G.alerts or {}
local S = Bridge.G.alerts
S.stats = S.stats or { played = 0, failed = 0, unread = 0 }
S.held = S.held or {}         -- [region] = why an alert that is due waits (this run of the game only)

local API = nil
local CFG = {
    LEAVE_BELOW = 20,         -- families leave under this approval (%): used when the game's DT_Approval cannot be read
    REARM = 5,                -- a spell under the mark is over when approval is back at the mark + this (25%)
    GAP_DAYS = 5,             -- never more than one alert in this many game days for a region
    SETTLE_DAYS = 1,          -- no alert on the day a game was loaded or begun, nor on this many whole days after it
    STALE_DAYS = 3,           -- a region not looked at for more days than this is counted anew (no "a family left")
    SAVE_S = 60,              -- seconds between two writes of the store when only what was seen changed
}
local APPROVAL_TABLE = "/Game/ManorLords/Database/Approval/DT_Approval.DT_Approval"
local EMIGRATION = "emigration"
-- the rows of the game's DT_Alerts (research\audit\table_rows.txt, 2026-12-12). alerts_test takes any of them.
local TAGS = {
    emigration = "never played by the game: families leaving",
    turned_to_bandit = "never played by the game: a family turned to banditry",
    botched = "never played by the game: crafting botched for want of maintenance",
    raiders = "taken to be played by the game itself (for comparison)",
    Enemy = "taken to be played by the game itself (for comparison)",
}

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function say(text) if API then pcall(API.log, text) end end
local function fail(text) S.error = os.date("%H:%M:%S") .. " " .. tostring(text) end

-- ---------------------------------------------------------------- the game's rule
-- the approval under which families leave: the highest level of DT_Approval whose families effect is under 0, + 1.
-- Read once in a run of the game (three tries), else the mark the game had on 2026-12-12.
local function leaveBelow()
    if S.leaveBelow then return S.leaveBelow end
    if (S.tableTries or 0) >= 3 then return CFG.LEAVE_BELOW end
    S.tableTries = (S.tableTries or 0) + 1
    local top = nil
    pcall(function()
        local d = StaticFindObject(APPROVAL_TABLE)
        if not valid(d) then return end
        d:ForEachRow(function(name, row)
            local upTo, families = int(row.HigherApprovalRate), 0
            for i = 1, #row.Effects do
                local e = row.Effects[i]
                if e.RowName:ToString() == "approvalEffect_Families" then families = num(e.Value) end
            end
            if families < 0 and (top == nil or upTo > top) then top = upTo end
        end)
    end)
    if top and top >= 1 and top <= 60 then S.leaveBelow = top + 1; return S.leaveBelow end
    return CFG.LEAVE_BELOW
end
-- no alerts on the day a game was loaded or begun (from) and SETTLE_DAYS whole days after it
local function settling(day, from) return from ~= nil and day < from + CFG.SETTLE_DAYS + 1 end

-- The rule, on plain numbers only (the tick runs it on what the regions say, alerts_dry on stand-ins).
-- rec: what is kept of one region { fam, app, day = last seen; low = this spell under the mark has had its alert;
--      alertDay, alertWhy = the last alert }. It is brought up to date here.
-- o: { below, rearm, gap, stale, quiet, onLow, onLeft }.
-- Returns "low" (approval is under the mark) or "left" (a family left) when an alert is to be played now, else nil
-- and, when one was due but may not be played, why.
local function look(rec, fam, app, day, o)
    local fresh = type(rec.fam) ~= "number" or type(rec.day) ~= "number" or day < rec.day or day - rec.day > o.stale
    local under = app < o.below
    local wasUnder = not fresh and type(rec.app) == "number" and rec.app < o.below
    local lost = (not fresh and fam < rec.fam) and (rec.fam - fam) or 0
    rec.fam, rec.app, rec.day = fam, app, day
    if type(rec.alertDay) == "number" and rec.alertDay > day then rec.alertDay, rec.alertWhy = nil, nil end   -- the calendar went back
    if rec.low and app >= o.below + o.rearm then rec.low = nil end                                           -- the spell is over
    local why = nil
    if lost > 0 and (under or wasUnder) and o.onLeft then
        why = "left"
    elseif under and not rec.low and fam > 0 and o.onLow then
        why = "low"
    end
    if not why then return nil, nil end
    -- (a "low" that may not be played now stays due, since rec.low is not set; a "left" is passed over)
    if o.quiet then return nil, "the numbers settle after a load" end
    if type(rec.alertDay) == "number" and day - rec.alertDay < o.gap then
        return nil, "an alert was played on day " .. rec.alertDay .. ", the next not before day " .. (rec.alertDay + o.gap)
    end
    rec.alertDay, rec.alertWhy = day, why
    if under then rec.low = true end
    return why, nil
end
local function whyWords(why, below)
    if why == "left" then return "a family left" end
    if why == "low" then return "approval is under " .. tostring(below) .. "%" end
    return "none"
end

-- ---------------------------------------------------------------- the game's alert
-- what the pawn's alert table holds for a tag (reads of proven kinds only): { table, row, sound, icon }
local function rowFacts(pawn, tag)
    local f = { table = false, row = false, sound = "none", icon = "none" }
    local ok, err = pcall(function()
        local dt = pawn.DT_Alerts
        if not valid(dt) then return end
        f.table = true
        local row = dt:FindRow(tag)
        if not row then return end
        f.row = true
        local sfx, icon = row.SFX, row.Icon
        if valid(sfx) then f.sound = sfx:GetFName():ToString() end
        if valid(icon) then f.icon = icon:GetFName():ToString() end
    end)
    if not ok then f.error = tostring(err) end
    return f
end
-- THE ONE NEW KIND OF GAME CALL in this file: PawnCPP:playAlertFromTag(alertTag: Name), on the player's own pawn in
-- the map (class MyPawnCPP_BP3_C, a PawnCPP; never the controller's pawn, which is a villager in visit mode).
-- Not called when the pawn's DT_Alerts is empty or has no such row (force = true, from alerts_test only, calls all
-- the same). Returns true or false, what happened, and what the row holds.
local function sound(tag, force)
    if type(tag) ~= "string" or not TAGS[tag] then return false, "not a row of the game's DT_Alerts: " .. tostring(tag) end
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(pawn) then return false, "no game is running (the player's pawn is not in a map)" end
    local facts = rowFacts(pawn, tag)
    if not force then
        if not facts.table then return false, "the pawn's DT_Alerts is empty: not called", facts end
        if not facts.row then return false, "the pawn's DT_Alerts has no row " .. tag .. ": not called", facts end
    end
    say("calling pawn:playAlertFromTag(" .. tag .. ")")
    local ok, err = pcall(function() pawn:playAlertFromTag(FName(tag)) end)
    if not ok then return false, "playAlertFromTag(" .. tag .. ") failed: " .. tostring(err), facts end
    return true, "called pawn:playAlertFromTag(" .. tag .. ")", facts
end

-- ---------------------------------------------------------------- the player's regions
local function myRegions(pawn)
    local addr, out = pawn:GetAddress(), {}
    local okl, list = pcall(FindAllOf, "BP_Region_C")
    if not okl or type(list) ~= "table" then return out end
    for _, r in ipairs(list) do
        if valid(r) then
            local ok, mine = pcall(function() return r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr end)
            if ok and mine then out[#out + 1] = r end
        end
    end
    return out
end
-- a region's name among the game's objects (the same after a load: the journal keys its people by it) and its two
-- numbers, as plain values; nil when one of them could not be read
local function readRegion(r)
    local key, fam, app = nil, nil, nil
    local ok = pcall(function()
        key = r:GetFName():ToString()
        fam = #r.workerFamilies
        app = tonumber(r.Approval)
    end)
    if not ok or type(key) ~= "string" or key == "" or type(fam) ~= "number" or type(app) ~= "number" or app ~= app then return nil end
    return key, fam, math.floor(app + 0.5)
end

-- ---------------------------------------------------------------- the record (per map, in the plugin's store)
local function levelData(name)
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local L = d.levels[name]
    if type(L) ~= "table" then L = {}; d.levels[name] = L end
    if type(L.regions) ~= "table" then L.regions = {} end
    return L
end
local function writeStore() API.store.save(); S.dirty, S.savedAt = false, os.time() end

-- ---------------------------------------------------------------- every 3 seconds
local function watch()
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(pawn) then return end                       -- the main menu, a loading screen
    local cal = API.view.calendar()
    if not cal then return end
    local day = int(cal.daysTotal)
    -- another world (a load, a new game: the pawn is a new object), or the calendar jumped: the numbers settle first
    local addr = pawn:GetAddress()
    if S.pawn ~= addr or S.quietFrom == nil or day < S.quietFrom or (S.day ~= nil and math.abs(day - S.day) > 2) then
        S.pawn, S.quietFrom, S.level, S.held = addr, day, nil, {}
    end
    S.day = day
    if not S.level then
        local okl, name = pcall(Bridge.levelName)
        if not okl or type(name) ~= "string" or name == "" then return end
        S.level = name
    end
    local L = levelData(S.level)
    local o = { below = leaveBelow(), rearm = CFG.REARM, gap = CFG.GAP_DAYS, stale = CFG.STALE_DAYS, quiet = settling(day, S.quietFrom),
        onLow = setting("WARN_AT_LOW_APPROVAL", true) ~= false, onLeft = setting("ALERT_WHEN_FAMILY_LEAVES", true) ~= false }
    local due = nil
    for _, r in ipairs(myRegions(pawn)) do
        local key, fam, app = readRegion(r)
        if key then
            local rec = L.regions[key]
            if type(rec) ~= "table" then rec = {}; L.regions[key] = rec; S.dirty = true end
            if rec.name == nil then
                -- the town's name, for alerts_status only (read once for a region)
                local okn, n = pcall(function() return r.regionName:ToString() end)
                rec.name = (okn and type(n) == "string" and n ~= "") and n or "?"
            end
            local famWas, lowWas = rec.fam, rec.low
            local why, held = look(rec, fam, app, day, o)
            S.held[key] = held
            if rec.fam ~= famWas or rec.low ~= lowWas then S.dirty = true end
            if why then
                due = due or {}
                due[#due + 1] = tostring(rec.name) .. " [" .. key .. "]: " .. whyWords(why, o.below) .. " (approval " .. app .. "%, families " .. fam .. ")"
            end
        else
            S.stats.unread = (S.stats.unread or 0) + 1
        end
    end
    if due then
        -- one alert, however many regions are due (each of them has it written down as played)
        local ok, what = sound(EMIGRATION, false)
        local told = table.concat(due, "; ")
        S.last = { day = day, at = os.date("%H:%M:%S"), played = ok == true, what = told }
        if ok then
            S.stats.played = (S.stats.played or 0) + 1
            say("day " .. day .. ": the emigration alert was played. " .. told)
        else
            S.stats.failed = (S.stats.failed or 0) + 1
            fail("day " .. day .. ": " .. tostring(what))
            say("day " .. day .. ": the emigration alert could not be played (" .. tostring(what) .. "). " .. told)
        end
        writeStore()
    elseif S.dirty and (not S.savedAt or os.time() - S.savedAt > CFG.SAVE_S) then
        writeStore()
    end
end
local function tick()
    if setting("ENABLED", true) == false then return end
    local ok, err = pcall(watch)
    if not ok then fail("tick: " .. tostring(err)) end
end

-- ---------------------------------------------------------------- commands
local function cmdStatus()
    local regions = {}
    if API and S.level then
        for key, rec in pairs(levelData(S.level).regions) do
            if type(rec) == "table" then
                regions[#regions + 1] = { region = tostring(key), name = rec.name or "?", families = rec.fam, approval = rec.app, seenOnDay = rec.day,
                    spellUnderTheMarkAlerted = rec.low == true, lastAlertDay = rec.alertDay or "none", lastAlertFor = whyWords(rec.alertWhy, S.leaveBelow or CFG.LEAVE_BELOW),
                    waiting = S.held[key] or "no" }
            end
        end
        table.sort(regions, function(a, b) return a.region < b.region end)
    end
    local quietTo = S.quietFrom and (S.quietFrom + CFG.SETTLE_DAYS + 1) or nil
    local last = "none"
    if S.last then last = "day " .. tostring(S.last.day) .. " (" .. tostring(S.last.at) .. "), " .. (S.last.played and "played" or "NOT played") .. ": " .. tostring(S.last.what) end
    return { ok = true, enabled = setting("ENABLED", true) ~= false, warnAtLowApproval = setting("WARN_AT_LOW_APPROVAL", true) ~= false,
        alertWhenFamilyLeaves = setting("ALERT_WHEN_FAMILY_LEAVES", true) ~= false, level = S.level or "not yet", day = S.day or "not yet",
        leaveBelow = S.leaveBelow and (S.leaveBelow .. "% (the game's DT_Approval)") or (CFG.LEAVE_BELOW .. "% (the game's DT_Approval not read)"),
        settling = (S.day and quietTo and S.day < quietTo) and ("no alert before day " .. quietTo .. " (a game was loaded or begun on day " .. S.quietFrom .. ")") or "no",
        gapDays = CFG.GAP_DAYS, regions = regions, lastAlert = last, error = S.error or "none", stats = S.stats }
end
-- the game's five alert rows as the player's pawn holds them: is there a sound, an icon. Reads only.
local function cmdRows()
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(pawn) then return { ok = false, error = "no game is running (the player's pawn is not in a map)" } end
    local rows = {}
    for tag, about in pairs(TAGS) do
        local f = rowFacts(pawn, tag)
        f.tag, f.about = tag, about
        rows[#rows + 1] = f
    end
    table.sort(rows, function(a, b) return a.tag < b.tag end)
    return { ok = true, rows = rows }
end
-- the new call, alone: { tag = "emigration" | "turned_to_bandit" | "botched" | "raiders" | "Enemy" }; no tag: emigration.
-- { force = true } calls even when the pawn's table or the row could not be seen. Works whatever the settings say.
local function cmdTest(args)
    args = type(args) == "table" and args or {}
    local tag = type(args.tag) == "string" and args.tag or EMIGRATION
    local ok, what, facts = sound(tag, args.force == true)
    facts = type(facts) == "table" and facts or {}
    if not ok then fail("test: " .. tostring(what)) end
    return { ok = ok == true, tag = tag, about = TAGS[tag] or "unknown", what = what, table = facts.table, row = facts.row, sound = facts.sound, icon = facts.icon, rowError = facts.error }
end
-- The rule on stand-in numbers; nothing is read from the game, played or kept. No arguments: a village on its way
-- down. { steps = { { day = 10, approval = 30, families = 5 }, ... }, loadedOnDay = N, below = 20, warn = false,
-- left = false }.
local DRY = { { 10, 30, 5 }, { 11, 19, 5 }, { 12, 18, 4 }, { 14, 18, 4 }, { 16, 17, 3 }, { 18, 22, 3 }, { 19, 19, 3 }, { 21, 26, 3 }, { 22, 15, 3 },
    { 24, 4, 2 }, { 27, 4, 1 }, { 40, 4, 0 } }
local function cmdDry(args)
    args = type(args) == "table" and args or {}
    local steps = type(args.steps) == "table" and args.steps or DRY
    local o = { below = tonumber(args.below) or S.leaveBelow or CFG.LEAVE_BELOW, rearm = CFG.REARM, gap = CFG.GAP_DAYS, stale = CFG.STALE_DAYS,
        onLow = args.warn ~= false, onLeft = args.left ~= false }
    local from = tonumber(args.loadedOnDay)
    local rec, lines, alerts = {}, {}, 0
    for _, s in ipairs(steps) do
        if type(s) == "table" then
            local day, app, fam = int(s.day or s[1]), int(s.approval or s[2]), int(s.families or s[3])
            o.quiet = settling(day, from)
            local why, held = look(rec, fam, app, day, o)
            if why then alerts = alerts + 1 end
            lines[#lines + 1] = "day " .. day .. ", approval " .. app .. "%, families " .. fam .. ": "
                .. (why and ("ALERT, " .. whyWords(why, o.below)) or (held and ("no alert, one was due: " .. held) or "no alert"))
        end
    end
    return { ok = true, below = o.below, alerts = alerts, lines = lines, note = "stand-in numbers: nothing was read from the game, played or kept" }
end

return {
    name = "alerts",
    title = "Emigration alert",
    version = "0.1.0",
    api = "1",
    about = "Plays the game's own unused alert for people leaving: once when a region's approval falls under 20%, the level at which families begin to leave, and again each time a family has left. At most one alert in 5 days for each region.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Play the game's alert for people leaving, at most once in 5 days for each region." },
        WARN_AT_LOW_APPROVAL = { type = "bool", default = true, text = "Play the alert once when a region's approval falls under 20%, the level at which families begin to leave." },
        ALERT_WHEN_FAMILY_LEAVES = { type = "bool", default = true, text = "Play the alert each time a family has left a region whose approval is under 20%." },
    },

    start = function(api)
        API = api
        S.level, S.tableTries, S.error = nil, nil, nil
        -- a save was loaded: the numbers settle first (the tick also sees it by the pawn, a new object)
        api.on("game.loaded", function() S.pawn, S.level, S.held = nil, nil, {} end)
        api.every(3, tick, "tick")
        api.command("status", cmdStatus)
        api.command("rows", cmdRows)
        api.command("test", cmdTest)
        api.command("dry", cmdDry)
    end,

    stop = function(api) end,

    -- a save was loaded: the store holds that save's record now
    reloaded = function(api) S.pawn, S.level, S.held, S.dirty = nil, nil, {}, false end,
}
