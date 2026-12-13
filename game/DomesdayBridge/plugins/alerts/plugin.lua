-- The "people are leaving" alert: a built-in Domesday plugin (the user, 2026-12-12: left the game running, came back
-- to "You have been defeated": over 89 days every family had walked out, one at a time, and the game never said a
-- word).
--
-- WHAT THE GAME ITSELF DOES (read from its decompiled program on 2026-12-13, untested in play:
-- research\redundancy_audit_2026-12-13\E_screens_messages_people.md, round one section 1 and second round section 5;
-- knowledge\game\the-players-log-and-its-alert-sounds.md and leaving-families-banditry-and-defeat.md):
--   * A FAMILY LEAVES. The region's daily migration step writes the log line family_left_town (tag "emigration") for
--     the human player, placed at the family's home, and the log writer plays the row of the game's alert table
--     DT_Alerts named after the tag: the row "emigration", the very sound this plugin plays. The line is written
--     only if new: not when a line with the same text and the same building is in the log (its last 100 lines) or
--     was closed by the player. So within one sitting the game stays SILENT in two gaps:
--       (1) a second family from the same house (the first one's line still stands or was closed);
--       (2) every homeless family after the first (no home, so no building; also after the house of an earlier
--           line was pulled down).
--     Every first leaving from a standing house is told and sounded. A load empties the game's lists.
--   * APPROVAL FALLS THROUGH 20%. The approval step writes the log line approval_critically_low (tag "approval")
--     with NO sound (DT_Alerts has no such row), once a sitting for all regions together.
--   * family_turned_to_banditry (tag "turned_to_bandit") is ONE PERSON made a bandit recruit, written with no
--     building, so announced once a sitting. "botched", "raiders" and "Enemy" are the game's own too. This plugin
--     sounds for none of these four.
--   * Whether a family leaves is not decided by the approval figure but by the sign of the region's monthly change
--     in families (region:GetMonthlyPopChange): minus N means N families leave that month, on days spread evenly
--     from day 1 (N = 3: days 1, 11, 21). This plugin's own test for "a family left" (below) is unchanged.
--   * Why the owner saw nothing in those 89 days is not known (lines fade and the log holds 100; the homeless gap;
--     the log closed). One live look settles it.
--
-- WHAT THIS PLUGIN ADDS (reshaped 2026-12-13 to fit the above; the owner approved). It plays the game's "emigration"
-- alert, and nothing else, in two cases:
--   (a) THE LOW-APPROVAL WARNING, which the game has no sound for: once when a region's approval is under 20%.
--       Once for each spell under 20%: the next warning comes only after approval has been back at 25% or over.
--   (b) A FAMILY LEFT AND THE GAME STAYED SILENT: a region has fewer families than at the last look while its
--       approval is under 20% (the plugin's own test, as before), AND the player's log gained no family_left_town
--       line for it in the same look. When the game told of the leaving itself, this plugin plays nothing for it,
--       and the game's own sound also counts as that spell's warning (a): else the two would sound within seconds.
--       UNTIL THE LOG READ IS PROVEN (LOG_READ_PROVEN below is false) the log is not read at all and (b) is what it
--       was: the alert for every family that left under 20%, which may double the game's own sound.
--   Never more than one alert in 5 game days for a region (a warning that falls in that time waits for its end, a
--   family that left in that time is passed over); one alert at a time however many regions are due; nothing in the
--   main menu; nothing on the day a game was loaded or begun and the whole day after it (the numbers settle). What
--   was last seen of each region and when its last alert was played is kept in the plugin's store, which follows the
--   save: a load does not replay an alert.
--   No popup, no letter, no card, no log line, no text of its own: the game's alert sound only.
--
-- How: every 3 seconds, for each region whose ownerPawn is the player's pawn, two integer reads (#workerFamilies,
-- Approval); the mark of 20% is read once from DT_Approval (the chronicle's way). The alert itself is one kind of
-- game call, in one function (sound, below): PawnCPP:playAlertFromTag(alertTag: Name) on the player's own pawn,
-- after a look that the pawn's DT_Alerts has the row. It is also reachable alone: alerts_test { tag = "emigration" }.
--
-- THE PLAYER'S LOG (the one NEW KIND OF READ, in one function: readLog). No plugin reads the player's log entries by
-- itself today, and a wide read of that log crashed the game on 2026-12-01 09:47 (BRIDGE_GUIDE.md: a probe that
-- read each entry's Tag, its two text strings, numbers, its actor and the dismissed list; the strings are the likely
-- cause). So:
--   * what is read: the length of pawn.log (APawnCPP.log, TArray<FLogEntry>; the length alone was read before, by
--     the weather plugin's LOG step) and the Tag of the last few entries (FLogEntry.Tag, an FName at +0x90 by the
--     header listing CXXHeaderDump\ManorLords.hpp), each copied to a plain Lua string at once;
--   * what is NEVER read: LogText and fullDescr (FString: the line's text key family_left_town is such a string, so
--     the line is known by its tag "emigration", which by the reading of the game's code only this line carries),
--     Location, Actor, Region, the numbers, proposal, pawn.dismissedEntries, pawn:getLog();
--   * the read stands behind LOG_READ_PROVEN = false and the manual step alerts_step { step = "log_look", go = true }.
--     Nothing automatic reads the log until the flag is set, after that step has passed with the owner in play.
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups, writes to the player's log. Nothing is written to
-- the game's data.
--
-- Commands: alerts_status (each region: last seen, last alert; the log read; the last error), alerts_rows (the
-- game's five alert rows: has each a sound and an icon; reads only), alerts_test { tag } (the alert call, alone),
-- alerts_dry (the rule on stand-in numbers; touches nothing), alerts_step (the manual look at the player's log).

Bridge.G.alerts = Bridge.G.alerts or {}
local S = Bridge.G.alerts
S.stats = S.stats or { played = 0, failed = 0, unread = 0 }
S.held = S.held or {}         -- [region] = why an alert that is due waits (this run of the game only)

local API = nil
-- Set to true only after alerts_step { step = "log_look", go = true } has passed with the owner in play (the read
-- returns, the game runs on, and a second look after a family left shows the line gained). While false: the log is
-- never read by the tick, and the alert for a family that left is played as before the reshape.
local LOG_READ_PROVEN = false
local CFG = {
    LEAVE_BELOW = 20,         -- families leave under this approval (%): used when the game's DT_Approval cannot be read
    REARM = 5,                -- a spell under the mark is over when approval is back at the mark + this (25%)
    GAP_DAYS = 5,             -- never more than one alert in this many game days for a region
    SETTLE_DAYS = 1,          -- no alert on the day a game was loaded or begun, nor on this many whole days after it
    STALE_DAYS = 3,           -- a region not looked at for more days than this is counted anew (no "a family left")
    SAVE_S = 60,              -- seconds between two writes of the store when only what was seen changed
    LOG_CAP = 100,            -- the game's log holds this many lines: a new one then pushes the oldest out
    LOG_TAIL = 8,             -- how many entries from the end of the log have their Tag read at a look
    LOG_DAYS = 2,             -- a look at the log older than this many game days tells nothing about this one
}
local APPROVAL_TABLE = "/Game/ManorLords/Database/Approval/DT_Approval.DT_Approval"
local PAWN_CLASS = "/Script/ManorLords.PawnCPP"
local EMIGRATION = "emigration"
-- the rows of the game's DT_Alerts (research\audit\table_rows.txt, 2026-12-12). alerts_test takes any of them.
-- All five are played by the game's own log writer (read from its code on 2026-12-13, untested in play). This
-- plugin plays "emigration" only.
-- The words that differ with LOG_READ_PROVEN (the player's texts say what the plugin does today, no more):
-- about = the plugin's description, leaves = the text of the setting ALERT_WHEN_FAMILY_LEAVES, emigration = TAGS,
-- status = alerts_status.
local function words(proven)
    if proven then
        return {
            about = "Sounds the game's alarm when approval falls under 20%, which the game only notes in its log, and when a family leaves and the game stays silent about it.",
            leaves = "Play the alert for a family that left a region under 20% approval when the game itself stayed silent: a second family from the same house, or a homeless family after the first.",
            emigration = "played by the game itself with its log line family_left_town, for the first family that leaves a standing house in one sitting; not for a second family from the same house, nor for homeless families after the first. Played by this plugin for those two gaps (a family left and the player's log gained no such line), and once when a region's approval falls under 20%, where the game writes approval_critically_low with no sound",
            status = "on: for a family that left, the alert is played only when the player's log gained no family_left_town line in the same look (the entry count and the entries' tags are compared; no text of an entry is read)",
        }
    end
    return {
        about = "Sounds the game's alarm when approval falls under 20%, which the game only notes in its log, and each time a family leaves, which may double the game's own.",
        leaves = "Play the alert each time a family has left a region whose approval is under 20%. The game sounds its own alert for most of them, so you may hear it twice.",
        emigration = "played by the game itself with its log line family_left_town, for the first family that leaves a standing house in one sitting; not for a second family from the same house, nor for homeless families after the first. Played by this plugin for every family that left a region under 20% approval, which may double the game's sound (until the read of the player's log is proven: then for those two gaps only), and once when a region's approval falls under 20%, where the game writes approval_critically_low with no sound",
        status = "NOT PROVEN, so not used: the player's log is not read, and the alert for a family that left is played whether or not the game sounded its own. It may double the game's sound. The look that proves the read: alerts_step { step = 'log_look', go = true }, by hand, after a save",
    }
end
local TAGS = {
    emigration = words(LOG_READ_PROVEN).emigration,
    turned_to_bandit = "played by the game itself with its log line family_turned_to_banditry, once a sitting: one person made a bandit recruit. Never played by this plugin (alerts_test aside)",
    botched = "played by the game itself: crafting botched for want of maintenance. Never played by this plugin (alerts_test aside)",
    raiders = "played by the game itself: a band of raiders seen. Never played by this plugin (alerts_test aside)",
    Enemy = "played by the game itself: an enemy squad spotted. Never played by this plugin (alerts_test aside)",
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

-- How many families a region has lost since it was last seen (the plugin's own test for "a family left", as before
-- the reshape), on plain numbers: 0 when the record is fresh (never seen, the calendar went back, or not looked at
-- for more than `stale` days). Second value: is the record fresh. Nothing is changed.
local function lostSince(rec, fam, day, stale)
    local fresh = type(rec.fam) ~= "number" or type(rec.day) ~= "number" or day < rec.day or day - rec.day > stale
    if fresh or fam >= rec.fam then return 0, fresh end
    return rec.fam - fam, fresh
end
-- The rule, on plain numbers only (the tick runs it on what the regions say, alerts_dry on stand-ins).
-- rec: what is kept of one region { fam, app, day = last seen; low = this spell under the mark has had its alert;
--      alertDay, alertWhy = the last alert }. It is brought up to date here.
-- o: { below, rearm, gap, stale, quiet, onLow, onLeft, told }. told = the game itself told of every family that
--      left at this look (its log gained a family_left_town line for each; watch works that out, and it is never
--      true while the log read is unproven).
-- Returns "low" (approval is under the mark) or "left" (a family left and the game stayed silent) when an alert is to
-- be played now, else nil; second, when one was due but may not be played, why; third, true when a family left and
-- nothing is played for it because the game told of it itself.
local function look(rec, fam, app, day, o)
    local lost, fresh = lostSince(rec, fam, day, o.stale)
    local under = app < o.below
    local wasUnder = not fresh and type(rec.app) == "number" and rec.app < o.below
    rec.fam, rec.app, rec.day = fam, app, day
    if type(rec.alertDay) == "number" and rec.alertDay > day then rec.alertDay, rec.alertWhy = nil, nil end   -- the calendar went back
    if rec.low and app >= o.below + o.rearm then rec.low = nil end                                           -- the spell is over
    local why = nil
    local told = lost > 0 and o.told == true
    if told then
        -- the game wrote its own line and played its own alert for it at this look: nothing of ours for the leaving.
        -- Its sound also stands for this spell's warning, which would else follow it within seconds.
        if under and fam > 0 then rec.low = true end
    elseif lost > 0 and (under or wasUnder) and o.onLeft then
        why = "left"
    end
    if not why and under and not rec.low and fam > 0 and o.onLow then why = "low" end
    if not why then return nil, nil, told end
    -- (a "low" that may not be played now stays due, since rec.low is not set; a "left" is passed over)
    if o.quiet then return nil, "the numbers settle after a load", told end
    if type(rec.alertDay) == "number" and day - rec.alertDay < o.gap then
        return nil, "an alert was played on day " .. rec.alertDay .. ", the next not before day " .. (rec.alertDay + o.gap), told
    end
    rec.alertDay, rec.alertWhy = day, why
    if under then rec.low = true end
    return why, nil, told
end
local function whyWords(why, below)
    if why == "left" then return LOG_READ_PROVEN and "a family left and the game's log gained no line for it" or "a family left" end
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

-- ---------------------------------------------------------------- the player's log
-- THE ONE NEW KIND OF READ in this file (see the head): the length of the player's log and the Tag of its last
-- `last` entries (0: the length alone, a kind of read made before). pawn must be the player's own pawn, a PawnCPP:
-- its class is checked first. Each tag is copied to a plain lower-case string at once (the game compares names
-- without regard to case); no entry and no name is kept. NOTHING ELSE of an entry is touched: no LogText, no
-- fullDescr (strings: the crash of 2026-12-01), no Actor, no Region, no number.
-- Returns { n = entries, tags = { oldest of the read ones first } }, or nil and why.
local function readLog(pawn, last)
    if not valid(pawn) then return nil, "the player's pawn is not in a map" end
    local okc, isPawn = pcall(function()
        local c = StaticFindObject(PAWN_CLASS)
        return c ~= nil and c:IsValid() and pawn:IsA(c)
    end)
    if not (okc and isPawn == true) then return nil, "the pawn is not a PawnCPP: its log was not read" end
    local out = { tags = {} }
    local ok, err = pcall(function()
        local lg = pawn.log
        local n = #lg
        if type(n) ~= "number" then return end
        out.n = n
        for i = math.max(1, n - last + 1), n do
            local tag = lg[i].Tag:ToString()
            out.tags[#out.tags + 1] = type(tag) == "string" and tag:lower() or "?"
        end
    end)
    if not ok then return nil, "the player's log could not be read: " .. tostring(err) end
    if type(out.n) ~= "number" then return nil, "the player's log gave no length" end
    return out
end
-- How many lines with the tag `tag` the log gained between two looks, on plain values only (the entry counts and the
-- tags of the last entries; no game call). prev, now: { n, tags } as readLog gives them.
--   * Both looks under the cap and the log no shorter: the new lines are the last (now.n - prev.n).
--   * A full log (each new line pushes the oldest out and the count stays), or a shorter one (the player closed
--     lines): the two ends are laid over each other; the smallest shift that fits gives the new lines.
-- Returns the number, or nil when it cannot be told (no earlier look; the ends do not fit over each other). A doubt
-- always falls to the smaller number or to nil, never to a line that may not be there: the caller then plays the
-- alert as it did before, which at worst doubles the game's sound and never swallows a warning.
local function logGain(prev, now, cap, tag)
    if type(prev) ~= "table" or type(now) ~= "table" or type(prev.n) ~= "number" or type(now.n) ~= "number" then return nil end
    local a, b = type(prev.tags) == "table" and prev.tags or {}, type(now.tags) == "table" and now.tags or {}
    if now.n == 0 or #b == 0 then return 0 end
    local new = nil
    if prev.n < cap and now.n < cap and now.n >= prev.n then
        new = now.n - prev.n
    else
        for k = 0, #b - 1 do
            local keep = #b - k                      -- so many of the old end would still stand at the head of the new one
            local fits = keep <= #a
            if fits then
                for i = 1, keep do
                    if b[i] ~= a[#a - keep + i] then fits = false; break end
                end
            end
            if fits then new = k; break end
        end
        if new == nil then return nil end
    end
    local gained = 0
    for i = math.max(1, #b - new + 1), #b do
        if b[i] == tag then gained = gained + 1 end
    end
    return gained
end
-- The tick's look at the log (only while LOG_READ_PROVEN): how many family_left_town lines it gained since the look
-- before this one, or nil when that cannot be told. The length is read at every look; the tags only when the length
-- changed or the log is full. What is kept (S.logSeen) is plain: a count, a few tag strings, the day, the pawn's
-- address.
local function logLook(pawn, day)
    local prev = S.logSeen
    if type(prev) == "table" and (prev.pawn ~= S.pawn or type(prev.day) ~= "number" or day < prev.day or day - prev.day > CFG.LOG_DAYS) then prev = nil end
    local count, why = readLog(pawn, 0)
    local now = nil
    if count and prev and count.n == prev.n and count.n < CFG.LOG_CAP then
        now = { n = count.n, tags = prev.tags }       -- nothing came, nothing went: the end is as it was
    elseif count then
        now, why = readLog(pawn, CFG.LOG_TAIL)
    end
    if not now then
        S.logSeen = nil
        S.stats.logUnread = (S.stats.logUnread or 0) + 1
        fail("log: " .. tostring(why))
        return nil
    end
    now.day, now.pawn = day, S.pawn
    S.logSeen = now
    if not prev then return nil end
    return logGain(prev, now, CFG.LOG_CAP, EMIGRATION)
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
    -- the player's log, before the regions: how many family_left_town lines it gained since the last look. Only
    -- once the read is proven; until then nothing of the log is touched and gain stays nil (not known).
    local gain = nil
    if LOG_READ_PROVEN then gain = logLook(pawn, day) else S.logSeen = nil end
    local o = { below = leaveBelow(), rearm = CFG.REARM, gap = CFG.GAP_DAYS, stale = CFG.STALE_DAYS, quiet = settling(day, S.quietFrom),
        onLow = setting("WARN_AT_LOW_APPROVAL", true) ~= false, onLeft = setting("ALERT_WHEN_FAMILY_LEAVES", true) ~= false }
    -- first every region's two numbers, as plain values, and how many families left in all since the last look
    local seen, leftAll = {}, 0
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
            seen[#seen + 1] = { key = key, fam = fam, app = app, rec = rec }
            leftAll = leftAll + lostSince(rec, fam, day, o.stale)
        else
            S.stats.unread = (S.stats.unread or 0) + 1
        end
    end
    -- The game told of them itself when its log gained as many family_left_town lines at this look as families left
    -- (in all the player's regions together: a line does not say which region it is for). Fewer lines than families:
    -- at least one left in silence, and the alert is played as for any family that left.
    o.told = gain ~= nil and leftAll > 0 and gain >= leftAll
    local due, told = nil, nil
    for _, e in ipairs(seen) do
        local key, fam, app, rec = e.key, e.fam, e.app, e.rec
        local famWas, lowWas = rec.fam, rec.low
        local why, held, byGame = look(rec, fam, app, day, o)
        S.held[key] = held
        if rec.fam ~= famWas or rec.low ~= lowWas then S.dirty = true end
        if why then
            due = due or {}
            due[#due + 1] = tostring(rec.name) .. " [" .. key .. "]: " .. whyWords(why, o.below) .. " (approval " .. app .. "%, families " .. fam .. ")"
        end
        if byGame then
            told = told or {}
            told[#told + 1] = tostring(rec.name) .. " [" .. key .. "] (approval " .. app .. "%, families " .. fam .. ")"
        end
    end
    if told then
        -- nothing is played and nothing is shown: one line in the mod's own log, and the count for alerts_status
        S.stats.told = (S.stats.told or 0) + 1
        S.told = { day = day, at = os.date("%H:%M:%S"), what = table.concat(told, "; ") }
        say("day " .. day .. ": a family left and the game told of it itself (its log gained " .. tostring(gain) .. " line(s) for " .. leftAll .. " families): no alert of ours. " .. S.told.what)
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
    -- (switched off: what was seen of the log is forgotten, so a look made long ago is never compared with a new one)
    if setting("ENABLED", true) == false then S.logSeen = nil; return end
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
        gapDays = CFG.GAP_DAYS, regions = regions, lastAlert = last, error = S.error or "none", stats = S.stats,
        logReadProven = LOG_READ_PROVEN, logRead = words(LOG_READ_PROVEN).status,
        logSeen = S.logSeen and (S.logSeen.n .. " entries on day " .. tostring(S.logSeen.day)) or "not looked at",
        lastToldByTheGame = S.told and ("day " .. tostring(S.told.day) .. " (" .. tostring(S.told.at) .. "), no alert of ours: " .. tostring(S.told.what)) or "none",
        theGameItself = "read from the game's code on 2026-12-13, untested in play: the game writes the log line family_left_town and plays this same alert for the first family that leaves a standing house in one sitting; it stays silent for a second family from the same house and for homeless families after the first. At 20% approval it writes approval_critically_low without a sound. family_turned_to_banditry is one person, told once a sitting. This plugin sounds the warning at 20% and, for a family that left, "
            .. (LOG_READ_PROVEN and "only when the game stayed silent" or "every time (the log read is not proven), so that alert may sound twice within seconds") }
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
-- the alert call, alone: { tag = "emigration" | "turned_to_bandit" | "botched" | "raiders" | "Enemy" }; no tag: emigration.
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
-- left = false }. A step with gameTold = true (or a fourth value true) stands for a look at which the game's own
-- log gained its line for the family that left (none of the stand-in steps is marked so).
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
            o.told = s.gameTold == true or s[4] == true
            local why, held, byGame = look(rec, fam, app, day, o)
            if why then alerts = alerts + 1 end
            lines[#lines + 1] = "day " .. day .. ", approval " .. app .. "%, families " .. fam .. ": "
                .. (why and ("ALERT, " .. whyWords(why, o.below)) or (held and ("no alert, one was due: " .. held) or "no alert"))
                .. (byGame and " (a family left and the game told of it itself: nothing of ours for it)" or "")
        end
    end
    return { ok = true, below = o.below, alerts = alerts, lines = lines, note = "stand-in numbers: nothing was read from the game, played or kept. A step marked as told by the game is what the tick sees only once the log read is proven (it is " .. (LOG_READ_PROVEN and "proven" or "not proven yet: until then every family that left under the mark gets the alert") .. ")" }
end
-- The manual look at the player's log: alerts_step { step = "log_look", go = true }. READ ONLY, and a NEW KIND OF
-- READ (the head of this file): by hand, one request, after a save. Without go = true it only says what it would
-- read. { last = N } reads the Tag of the last N entries (1 to 100; 8 when left out).
-- What it calls, exactly: StaticFindObject(PawnCPP class) and pawn:IsA(class); #pawn.log; and for each of the last N
-- entries pawn.log[i].Tag:ToString(). Nothing else. A second look after a family left shows how many
-- family_left_town lines the log gained since the first: that is the proof LOG_READ_PROVEN waits for.
local STEPS = { "log_look: READ ONLY, A NEW KIND OF READ, never run: the length of the player's log and the Tag (a name) of its last entries: { step = 'log_look', go = true } ({ last = 8 } entries; 1 to 100). No text of an entry, no actor, no number is read; nothing is written or played. A wider read of this log crashed the game on 2026-12-01: save first" }
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = tostring(args.step or "list")
    if step == "list" then
        return { ok = true, steps = STEPS, logReadProven = LOG_READ_PROVEN, tried = S.stepTried or "not in this run of the game",
            note = "one step per request; without go = true a step says what it would do" }
    end
    if step ~= "log_look" then return { ok = false, error = "unknown step; try { step = 'list' }" } end
    local last = math.max(1, math.min(CFG.LOG_CAP, int(args.last or CFG.LOG_TAIL)))
    if args.go ~= true then
        return { ok = true, step = step, logReadProven = LOG_READ_PROVEN,
            would = "read the length of the player's log (#pawn.log) and the Tag of its last " .. last .. " entries (pawn.log[i].Tag:ToString()), after a look that the pawn is a PawnCPP. Nothing else of an entry is read, nothing is written, nothing is played",
            warning = "a new kind of read, never run: a wider read of this log (texts, actor, numbers) crashed the game on 2026-12-01. Save first, then { step = 'log_look', go = true }" }
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(pawn) then return { ok = false, step = step, error = "no game is running (the player's pawn is not in a map)" } end
    say("step log_look: reading #pawn.log and the Tag of the last " .. last .. " entries")      -- (written before the read)
    local snap, why = readLog(pawn, last)
    if not snap then
        fail("step log_look: " .. tostring(why))
        S.stepTried = "failed: " .. tostring(why)
        return { ok = false, step = step, error = why }
    end
    local lines = 0
    for _, tag in ipairs(snap.tags) do if tag == EMIGRATION then lines = lines + 1 end end
    local gained = S.stepLog and logGain(S.stepLog, snap, CFG.LOG_CAP, EMIGRATION)
    local first = S.stepLog == nil
    S.stepLog = { n = snap.n, tags = snap.tags }
    S.stepTried = "read " .. snap.n .. " entries at " .. os.date("%H:%M:%S")
    say("step log_look done: " .. snap.n .. " entries, tags of the last " .. #snap.tags .. ": " .. table.concat(snap.tags, ", "))
    return { ok = true, step = step, entries = snap.n, tagsOfTheLast = snap.tags, familyLeftLinesAmongThem = lines,
        gainedSinceTheLastLogLook = first and "this was the first log_look of this run of the game" or (gained == nil and "cannot be told (the two ends of the log do not fit over each other)" or gained),
        logReadProven = LOG_READ_PROVEN,
        next = "the game runs on: the read is safe so far. For the proof: let a family leave (a line 'A family has left' in the game's log), run log_look again, and gainedSinceTheLastLogLook must read 1" }
end
-- (the desk tests of tools\testkit: the plugin's own rules, handed out only there, never in the game. prove(v) sets
-- LOG_READ_PROVEN for a test of what the tick does once the read is proven.)
if Bridge.TESTKIT then
    S.test = { look = look, lostSince = lostSince, logGain = logGain, readLog = readLog, words = words, TAGS = TAGS, CFG = CFG,
        proven = function() return LOG_READ_PROVEN end, prove = function(v) LOG_READ_PROVEN = v == true end }
end

return {
    name = "alerts",
    title = "Warning when families leave",
    version = "0.2.0",
    api = "1",
    about = words(LOG_READ_PROVEN).about,
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Play the game's alert for people leaving, at most once in 5 days for each region." },
        WARN_AT_LOW_APPROVAL = { type = "bool", default = true, text = "Play the alert once when a region's approval falls under 20%. The game itself only writes a line in its log then, without a sound." },
        ALERT_WHEN_FAMILY_LEAVES = { type = "bool", default = true, text = words(LOG_READ_PROVEN).leaves },
    },

    start = function(api)
        API = api
        S.level, S.tableTries, S.error, S.logSeen = nil, nil, nil, nil
        -- a save was loaded: the numbers settle first (the tick also sees it by the pawn, a new object)
        api.on("game.loaded", function() S.pawn, S.level, S.held, S.logSeen = nil, nil, {}, nil end)
        api.every(3, tick, "tick")
        api.command("status", cmdStatus)
        api.command("rows", cmdRows)
        api.command("test", cmdTest)
        api.command("dry", cmdDry)
        api.command("step", cmdStep)
    end,

    stop = function(api) end,

    -- a save was loaded: the store holds that save's record now
    reloaded = function(api) S.pawn, S.level, S.held, S.dirty, S.logSeen = nil, nil, {}, false, nil end,
}
