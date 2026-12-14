-- Approval rows: one small service for the other plugins. A plugin asks "region R gets +N or -N approval, named 'X',
-- for D days"; the service writes it where the game itself shows it (the list behind the approval number, with the
-- name in it), holds it for those days and takes it away again.
--
-- WHAT THE GAME DOES BY ITSELF (settled 2026-12-13 from a study of the game's program on disk, build 26185246; NOT yet
-- watched in play, which is what the steps below are for):
--   * A region's approval is worked out once per game day, in the day change, for every owned region with at least one
--     family, and once more when the weapon-ban policy is taken back. Nothing else works it out.
--   * Each time, the game first EMPTIES the list of factor rows (Region.summedApprovalFactors), then builds it anew
--     from what every family remembers (hunger, cold, a death ...), and writes the sum, held between 0 and 100, into
--     Region.Approval. What the families remember is not open to a script, and no function of the game adds a memory.
--   * A region without families is left alone after the list was emptied: its number is never worked out anew.
--   * In the day change the arrival of new families is looked at BEFORE the number is worked out anew (so it sees the
--     number as it stood at the end of the day: with ours in it), and families leaving AFTER (so it sees the game's
--     own fresh number: without ours).
--
-- WHAT FOLLOWS FOR A ROW OF OURS:
--   * It must be put back ONCE PER GAME DAY, not many times a second: the row and the number stand until the next day
--     change. The service looks on the day tick and every 3 seconds; after each day change the game's own number and
--     list show for up to 3 seconds of real time before ours are back (a short flicker at the game's fastest pace).
--   * The row in the list is for show; the number is what the game reads. Our number counts for what the player sees
--     and for the arrival of new families; it never makes a family leave.
--   * A row cannot be taken out of the game's list by a script. A row that ends on its day leaves cleanly (the game
--     empties the list in that very day change). A row ended early has its number taken back at once and stays in the
--     list until the next day change, at most one game day.
--   * A new kind of factor cannot be made. A row borrows the kind of an existing one (a bonus: drinking; a malus:
--     missing entertainment, the two another published mod borrows) and its name is written on the row's widget each
--     time the game builds the tooltip.
--   * Kept small on purpose: a row is at most 5 either way and all rows of one region together at most 10. The game's
--     approval levels are 10 to 25 points wide, so this can nudge a village over a nearby edge but never by two levels.
--     The number is never written above 100 or below 0, and our rows never carry it across 20 in either direction:
--     that is where the game writes its "approval critically low" line, which we must neither cause nor swallow.
--
-- Every write to the game sits behind a switch in PROVEN that ships false. With every switch false this plugin does
-- nothing but answer its commands, and every caller is told "not proven yet" and goes on as it always did.

Bridge.G.approval_rows = Bridge.G.approval_rows or {}
local S = Bridge.G.approval_rows
S.steps = type(S.steps) == "table" and S.steps or {}      -- the manual steps' own notes (what a step wrote, for its undo)

-- number: one write of Region.Approval                    (approval_rows_step number_once / number_undo)
-- row:    one entry added to Region.summedApprovalFactors (row_once / row_undo)
-- name:   SetText on a row widget's DescriptionText       (name_look, name_once / name_undo)
-- hook:   the hook on the row widget's Construct          (hook_once / hook_undo)
-- redraw: PawnCPP.shouldUpdateApprovalUI = true           (redraw_once / redraw_undo; only wanted if the number at the
--         top of the screen does not follow a write by itself)
-- (2026-12-13 18:22 to 18:26, watched in play, save Foothills, region immenreuth. number_once: 73 to 74, read back; it
-- stood until the day turned, then the game had worked out 73 anew. row_once: 7 rows to 8, ours last; at the day
-- change the game had taken it out again by itself. whole_once through the service: 74 and 8 rows, then 73 and 7
-- rows at the day change, nothing of ours left, no error. So: number = true, row = true. hook_once registered
-- without error, but no tooltip was opened: hookSeen stayed 0, so hook and name stay false. NOT SEEN: the +1 on
-- the tooltip, a row kept over several days (the test rows last one day), the number at the top of the screen.)
-- (18:46, SEEN ON THE SCREEN: with the game paused and a test row in, the player hovered the approval number. The
-- hook counted the tooltip's rows (hookSeen 16) and the game's own tooltip read "Test  +1%" under Recent Factors,
-- in its own lettering; the top bar read 68%. So: name = true, hook = true. redraw was never needed.)
local PROVEN = { number = true, row = true, name = true, hook = true, redraw = false }

local OWN = "approval_rows"
local WIDGET = "/Game/UI/Tooltips/approvalFactorWidget.approvalFactorWidget_C"
local CAP_ROW, CAP_REGION = 5, 10        -- the most one row may be, and all rows of one region together
local MAX_DAYS = 120                     -- the longest a row may last
local MAX_ROWS = 60                      -- a list longer than this is not read further and nothing is added to it
local MAX_OURS = 8                       -- our rows in one region
local EDGE = 20                          -- the game's "critically low" line: our rows never carry the number across it
local BONUS, MALUS = 16, 22              -- the borrowed kinds (EApprovalFactorType): drinking, missingEntertainment
-- the kinds by number, for the look (our own list: no text is read out of the game's list)
local FACTORS = { [0] = "hunger", "starvation", "cold", "freezing", "death", "homelessness", "missingMarketFood", "missingMarketFirewood",
    "missingMarketCloth", "missingMarketLeather", "noWaterAccess", "missingChurch", "foodVarietyGood", "churchLevelGood", "clothSuppliesGood",
    "lowApproval", "drinking", "unemployment", "patrols", "administration", "no_administration", "hardship", "missingEntertainment", "unburied",
    "taxation", "NewFortune_BurgagePlotLv1Buff", "FromTheAshes_ApprovalBuff", "FromTheAshes_ApprovalAndInfluenceOnDeath", "ApprovalOfTradeRoutes",
    "ApprovalFromMilitiaEquipment", "MissingMarketCommodities", "MissingAmenities", "SatisfiedMarketCommodities", "SatisfiedAmenities" }

local API = nil                          -- the plugin's api, while it runs
local AR = {}

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function whole(v) v = tonumber(v); if v == nil or v ~= v then return nil end return math.floor(v + 0.5) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

-- a text in the player's language. A row's name is given by its owner in English and put into the player's language
-- here, from the owner's own language files (domain = the owner's name unless it says otherwise).
local function T(s, a, domain)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, domain or OWN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- ---------------------------------------------------------------- records (they follow the save)
-- rows: id -> { id, owner, region, name, domain, amount, type, from, to, test, ended,
--               shown = { type, amount, from, to, day, tries } (the entry we put in the game's list, and on which day) }
-- held: region -> { base, wrote, want, day, lost } (the number we wrote over the game's own, and on which day)
local function data()
    if not API then return nil end
    local d = API.store.get()
    if type(d) ~= "table" then return nil end
    d.rows = type(d.rows) == "table" and d.rows or {}
    d.held = type(d.held) == "table" and d.held or {}
    return d
end
local function save() if API then pcall(API.store.save) end end

function AR.ready()
    for _, k in ipairs({ "number", "row", "name", "hook" }) do
        if PROVEN[k] ~= true then return false, "not proven yet: " .. k .. " (approval_rows_step)" end
    end
    return true
end
-- may the service write for its callers now?
function AR.on()
    if not S.running then return false, "the approval rows are not running" end
    if S.broken then return false, "set aside after a failure: " .. tostring(S.broken) end
    if API and API.settings and API.settings.ENABLED == false then return false, "switched off in the settings" end
    if S.trying then return true end                                   -- (the step whole_once, for its one call)
    return AR.ready()
end

function AR.today()
    local c = API and API.view and API.view.calendar and API.view.calendar() or nil
    return type(c) == "table" and whole(c.daysTotal) or nil
end
function AR.player()
    local p = Bridge.playerPawn and Bridge.playerPawn() or nil
    return valid(p) and p or nil
end
-- a region's key: the last part of its full name (the regions are placed on the map: the same in every save of it)
function AR.keyOf(r)
    if type(r) == "string" then return r:match("[^.:%s]+$") end
    if not valid(r) then return nil end
    local ok, k = pcall(function() return r:GetFullName():match("[^.:%s]+$") end)
    return ok and k or nil
end
-- every region of the map, by key (the objects are for this call only: never kept)
function AR.regions()
    local out = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then local k = AR.keyOf(r); if k then out[k] = r end end
    end
    return out
end
-- one region as plain numbers; nothing of the game's is kept
function AR.read(r)
    local v = { rows = {} }
    v.approval = whole(r.Approval)
    local okf, n = pcall(function() return #r.workerFamilies end)
    v.families = okf and tonumber(n) or 0
    local own = r.ownerPawn
    v.owned = valid(own)
    local me = AR.player()
    v.mine = v.owned and me ~= nil and own:GetAddress() == me:GetAddress()
    local arr = r.summedApprovalFactors
    v.count = #arr
    for i = 1, math.min(v.count, MAX_ROWS) do
        local e = arr[i]
        v.rows[i] = { type = whole(e.Type), value = tonumber(e.effectByPopulation) or 0, day = whole(e.day), to = whole(e.expirationDay),
            past = e.past == true, count = whole(e.count) }
    end
    return v
end
-- where in the list the entry we put there stands (by its numbers), or nil
function AR.find(v, shown)
    if type(shown) ~= "table" then return nil end
    for i, e in ipairs(v.rows) do
        if e.type == shown.type and not e.past and e.to == shown.to and e.day == shown.from and math.abs(e.value - shown.amount) < 0.01 then return i end
    end
    return nil
end

-- ---------------------------------------------------------------- the writes (each caller has checked its switch)
function AR.setNumber(r, n)
    r.Approval = n
    local back = whole(r.Approval)
    if back ~= n then error("Approval read back as " .. tostring(back) .. " after writing " .. tostring(n)) end
    S.numberWrites = (S.numberWrites or 0) + 1
end
function AR.append(r, shown)
    local arr = r.summedApprovalFactors
    local n = #arr
    if n >= MAX_ROWS then error("the region's list already holds " .. n .. " rows") end
    arr[n + 1] = { Type = shown.type, day = shown.from, expirationDay = shown.to, count = 1, past = false, effectByPopulation = shown.amount + 0.0 }
    local after = AR.read(r)
    if after.count ~= n + 1 or not AR.find(after, shown) then
        error("the row did not take (" .. n .. " rows before, " .. tostring(after.count) .. " after)")
    end
    S.rowWrites = (S.rowWrites or 0) + 1
    return n + 1
end
-- the number that stands for a region whose own number is base and whose rows of ours sum to want
function AR.target(base, want)
    local t = clamp(base + want, 0, 100)
    if base <= EDGE and t > EDGE then t = EDGE end
    if base > EDGE and t <= EDGE then t = EDGE + 1 end
    return t
end

-- ---------------------------------------------------------------- one region put right
-- write = false: only what was ours is taken back or forgotten; nothing new is written.
function AR.settle(d, key, r, day, write)
    local wanted, shownRecs, sum, changed = {}, {}, 0, false
    for id, rec in pairs(d.rows) do
        if rec.region == key then
            if rec.ended then
                -- ended early: kept for its name while its entry may still stand in the list (until the day changes)
                if rec.ended ~= day or not rec.shown then d.rows[id] = nil; changed = true else shownRecs[#shownRecs + 1] = rec end
            elseif day >= rec.to or day < rec.from then
                d.rows[id] = nil; changed = true                        -- its day has come (or this is another game)
            else
                wanted[#wanted + 1] = rec; sum = sum + rec.amount
                if rec.shown then shownRecs[#shownRecs + 1] = rec end
            end
        end
    end
    table.sort(wanted, function(a, b) return a.id < b.id end)
    local want = clamp(sum, -CAP_REGION, CAP_REGION)
    local held = d.held[key]
    if held and (type(held.day) ~= "number" or held.day > day) then held = nil; d.held[key] = nil; changed = true end   -- another game's
    if #wanted == 0 and not held then return changed end

    local v = AR.read(r)
    if not v.approval then error("the region's approval could not be read") end
    local live = v.families > 0 and v.owned               -- the game works this region's number out anew every day
    local present, here = 0, {}
    for _, rec in ipairs(shownRecs) do
        if AR.find(v, rec.shown) then present = present + 1; here[rec.id] = true end
    end

    -- the number
    if held then
        local dayChanged = held.day ~= day
        local ours = v.approval == held.wrote and not held.lost
        -- The game emptied the list and worked the number out anew: the witness is that no entry of ours stands any
        -- more (where we had put one), on a new day or with a number that is no longer the one we wrote.
        local rebuilt = live and ((#shownRecs > 0 and present == 0 and (dayChanged or not ours)) or (#shownRecs == 0 and dayChanged))
        if rebuilt then
            for _, rec in ipairs(shownRecs) do rec.shown = nil end
            held, d.held[key], here, changed = nil, nil, {}, true
            S.rebuilds = (S.rebuilds or 0) + 1
        else
            if dayChanged then held.day = day; changed = true end
            if not ours and not held.lost then held.lost = true; changed = true end    -- somebody else moved it: theirs now
            if want ~= held.want then
                if not held.lost then
                    local t = AR.target(held.base, want)
                    if t ~= v.approval then AR.setNumber(r, t); v.approval = t; AR.redraw(v) end
                    held.wrote = t
                end
                held.want = want
                changed = true
            end
            if #wanted == 0 then d.held[key] = nil; held = nil; changed = true end
        end
    end
    if not held and #wanted > 0 and write then
        local base = v.approval
        local t = AR.target(base, want)
        if t ~= base then AR.setNumber(r, t); v.approval = t; AR.redraw(v) end
        d.held[key] = { base = base, wrote = t, want = want, day = day }
        changed = true
        S.puts = (S.puts or 0) + 1
    end

    -- the rows, for show
    if write then
        for _, rec in ipairs(wanted) do
            local sh = rec.shown
            if not here[rec.id] and not (sh and sh.day == day and (sh.tries or 1) >= 2) then
                local new = { type = rec.type, amount = rec.amount, from = rec.from, to = rec.to, day = day,
                    tries = (sh and sh.day == day) and (sh.tries or 1) + 1 or 1 }
                AR.append(r, new)
                rec.shown = new
                changed = true
            end
        end
    end
    return changed
end
-- the number at the top of the screen (only once that switch is proven, and only for the player's own region)
function AR.redraw(v)
    if PROVEN.redraw ~= true or not v.mine then return end
    pcall(function() local p = AR.player(); if p then p.shouldUpdateApprovalUI = true end end)
end
-- a region that is not on this map: what we hold for it is forgotten
function AR.forget(d, key)
    for id, rec in pairs(d.rows) do if rec.region == key then d.rows[id] = nil end end
    d.held[key] = nil
end
-- is the plugin that owns a row no longer running? (the loader's own list; an owner it does not know is left alone)
function AR.ownerGone(owner)
    if owner == OWN then return false end
    local P = Bridge.G and Bridge.G.plug
    if type(P) ~= "table" then return false end
    if type(P.off) == "table" and P.off[owner] then return true end
    local rec = type(P.list) == "table" and P.list[owner] or nil
    return type(rec) == "table" and rec.state ~= nil and rec.state ~= "running"
end
local function fail(e)
    S.lastError = tostring(e)
    S.errors = (S.errors or 0) + 1
    -- a write that fails again and again is not tried for ever: the service steps aside until the game is closed
    if S.errors >= 3 and not S.broken then
        S.broken = S.lastError
        Bridge.log("approval_rows: set aside after 3 failures: " .. S.lastError)
    end
end
-- the look on the day tick and every 3 seconds: cheap when no row stands (two table looks)
function AR.pass()
    local d = data()
    if not d or (next(d.rows) == nil and next(d.held) == nil) then return end
    local day = AR.today()
    if not day then return end                                          -- the menu, a loading screen
    local on = AR.on() == true
    local keys, changed = {}, false
    for _, rec in pairs(d.rows) do
        -- the service may not write (any more), or the row's owner stopped: its rows end now. (A step's own test
        -- row is left for its one day: nothing is written for it here.)
        if not rec.ended and not rec.test and (not on or AR.ownerGone(rec.owner)) then rec.ended = day; changed = true end
        keys[rec.region] = true
    end
    for key in pairs(d.held) do keys[key] = true end
    local regs = AR.regions()
    for key in pairs(keys) do
        local r = regs[key]
        if not r then AR.forget(d, key); changed = true
        else
            local ok, e = pcall(AR.settle, d, key, r, day, on)
            if ok then changed = changed or e == true else fail(e) end
        end
    end
    if changed then save() end
    if PROVEN.hook == true then AR.hook() end
    if PROVEN.name == true then pcall(AR.nameWidgets) end
end

-- ---------------------------------------------------------------- the service
local function copyRow(rec)
    return { id = rec.id, owner = rec.owner, region = rec.region, name = rec.name, amount = rec.amount, from = rec.from, to = rec.to,
        type = rec.type, ended = rec.ended, test = rec.test, inList = rec.shown ~= nil }
end
-- add { owner = "weather", region = <a region object or its key>, amount = -2, name = "After the storm", days = 20 }
-- (domain = the language domain of the name, the owner's by default). The same owner, region and name again: the
-- one row is changed. Answers true and the row, or false and why. Never throws.
function AR.add(a, onlyChange)
    if type(a) ~= "table" then return false, "one table is wanted: { owner, region, amount, name, days }" end
    local ok, why = AR.on()
    if not ok then return false, why end
    local owner = type(a.owner) == "string" and a.owner:match("^[%w_]+$") or nil
    if not owner then return false, "owner must be the asking plugin's name" end
    local name = a.name
    if type(name) ~= "string" or name == "" or #name > 60 or name:find("[|<>\r\n]") then return false, "name must be a short plain text" end
    local day = AR.today()
    if not day then return false, "no game is running" end
    local key = AR.keyOf(a.region)
    local r = key and AR.regions()[key] or nil
    if not r then return false, "no such region" end
    local d = data()
    if not d then return false, "no records" end
    local id = owner .. "|" .. key .. "|" .. name
    local old = d.rows[id]
    local live = old ~= nil and not old.ended
    if onlyChange and not live then return false, "no such row" end
    local amount = whole(a.amount) or (live and old.amount) or nil
    if not amount or amount == 0 then return false, "amount must be a whole number, not 0" end
    amount = clamp(amount, -CAP_ROW, CAP_ROW)
    local to
    if a.days ~= nil or not live then
        local days = whole(a.days)
        if not days or days < 1 then return false, "days must be 1 or more" end
        to = day + math.min(days, MAX_DAYS)
    else
        to = old.to
    end
    if not live then
        local n = 0
        for _, rec in pairs(d.rows) do if rec.region == key and not rec.ended then n = n + 1 end end
        if n >= MAX_OURS then return false, "this region already carries " .. n .. " rows" end
    end
    local rec = { id = id, owner = owner, region = key, name = name, domain = type(a.domain) == "string" and a.domain or owner,
        amount = amount, type = amount > 0 and BONUS or MALUS, from = live and old.from or day, to = to,
        test = (owner == OWN and a.test == true) or nil, shown = old and old.shown or nil }
    d.rows[id] = rec
    local oks, e = pcall(AR.settle, d, key, r, day, true)
    if not oks then
        -- nothing half-done is kept: the row is taken away again (what was written of it is put back by the same rule)
        fail(e)
        rec.ended = day
        pcall(AR.settle, d, key, r, day, false)
        save()
        return false, "the game did not take it: " .. tostring(e)
    end
    save()
    if not live then Bridge.log("approval_rows: " .. owner .. " added '" .. name .. "' " .. amount .. " on " .. key .. " until day " .. to) end
    local out = copyRow(rec)
    local held = d.held[key]
    out.applied = held and (held.wrote - held.base) or 0              -- (what all our rows together moved the number by)
    return true, out
end
function AR.change(a) return AR.add(a, true) end
-- finish { owner = "weather" } (all of that owner's rows), or with region and / or name: only those.
-- Answers true and how many rows ended. Allowed at any time (taking away is never refused).
function AR.finish(a)
    if type(a) ~= "table" or type(a.owner) ~= "string" then return false, "one table is wanted: { owner, region, name }" end
    local d = data()
    if not d then return false, "no records" end
    local day = AR.today()
    if not day then return false, "no game is running" end
    local key = a.region ~= nil and AR.keyOf(a.region) or nil
    if a.region ~= nil and not key then return false, "no such region" end
    local keys, n = {}, 0
    for _, rec in pairs(d.rows) do
        if rec.owner == a.owner and not rec.ended and (key == nil or rec.region == key) and (a.name == nil or rec.name == a.name) then
            rec.ended = day; keys[rec.region] = true; n = n + 1
        end
    end
    if n == 0 then return true, 0 end
    local regs = AR.regions()
    for k in pairs(keys) do
        if regs[k] then
            local ok, e = pcall(AR.settle, d, k, regs[k], day, false)
            if not ok then fail(e) end
        else AR.forget(d, k) end
    end
    save()
    Bridge.log("approval_rows: " .. a.owner .. " ended " .. n .. " row(s)")
    return true, n
end
function AR.list(owner)
    local d, out = data(), {}
    if not d then return out end
    for _, rec in pairs(d.rows) do if owner == nil or rec.owner == owner then out[#out + 1] = copyRow(rec) end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end
-- everything of ours taken away: the numbers put back where they still stand as we wrote them. forGood: the records
-- go too (switched off); otherwise they stay and the rows are put back when the plugin starts again.
function AR.takeAway(forGood)
    local d = data()
    if not d then return end
    local day = AR.today()
    local regs = day and AR.regions() or {}
    for key, held in pairs(d.held) do
        local r = regs[key]
        if r and not held.lost then
            local ok, e = pcall(function()
                local v = AR.read(r)
                local stale = held.day ~= day and v.families > 0 and v.owned       -- the game has worked it out anew since
                if not stale and v.approval == held.wrote and held.base ~= held.wrote then AR.setNumber(r, held.base); AR.redraw(v) end
            end)
            if not ok then S.lastError = tostring(e) end
        end
        d.held[key] = nil
    end
    if forGood then d.rows = {} end
    save()
end

-- ---------------------------------------------------------------- the name on the row
-- The game builds one row widget for each entry every time the tooltip opens, and writes the kind's own name on it.
-- Ours are found by their numbers (kind, value, last day) and get their own name; the marks the game's text carries
-- (<...> ... </>) are kept.
function AR.shownKey(typ, amount, to) return tostring(typ) .. "|" .. string.format("%.0f", amount) .. "|" .. tostring(to) end
function AR.names()
    local names, d = {}, data()
    for _, rec in pairs(d and d.rows or {}) do
        local sh = rec.shown
        if sh then names[AR.shownKey(sh.type, sh.amount, sh.to)] = T(rec.name, nil, rec.domain) end
    end
    local t = S.steps.row
    if t then names[AR.shownKey(t.type, t.amount, t.to)] = "Test" end
    return names
end
function AR.dressed(cur, want)
    local open, close = tostring(cur):match("^(<[^/>][^>]*>).-(</>)$")
    if open then return open .. want .. close end
    return want
end
-- every row widget on screen, as plain values (the widget itself only when asked for, for this call)
function AR.widgets(withObject)
    local out = {}
    for _, w in ipairs(FindAllOf("approvalFactorWidget_C") or {}) do
        pcall(function()
            if not valid(w) then return end
            local full = w:GetFullName()
            if not full:find("/Engine/Transient", 1, true) then return end           -- (not the class's own template)
            local f = w.approvalFactor
            local e = { full = full, type = whole(f.Type), value = tonumber(f.effectByPopulation) or 0, day = whole(f.day), to = whole(f.expirationDay) }
            local block = w.DescriptionText
            if valid(block) then
                local ok, s = pcall(function() return block:GetText():ToString() end)
                e.text = ok and s or nil
                if withObject then e.block = block end
            end
            out[#out + 1] = e
        end)
    end
    return out
end
function AR.nameWidgets()
    local names = AR.names()
    if next(names) == nil then return 0 end
    local n = 0
    for _, e in ipairs(AR.widgets(true)) do
        local want = e.type and e.to and names[AR.shownKey(e.type, e.value, e.to)] or nil
        if want and e.block and e.text then
            local text = AR.dressed(e.text, want)
            if text ~= e.text then
                local ok = pcall(function() e.block:SetText(FText(text)) end)
                if ok then n = n + 1 end
            end
        end
    end
    S.named = (S.named or 0) + n
    return n
end
-- The hook on the row widget's Construct. A hook cannot be taken out again: it is registered once per game run, does
-- nothing but ask for a look on the game thread a moment later, and not even that while the plugin is stopped.
function AR.hook()
    if S.hooked then return true end
    if S.hookError then return false end
    if not valid(StaticFindObject(WIDGET .. ":Construct")) then return false end      -- loaded once the tooltip was shown
    local ok, e = pcall(function()
        RegisterHook(WIDGET .. ":Construct", function()
            pcall(function()                                          -- nothing in a hook may ever throw into the game
                S.hookSeen = (S.hookSeen or 0) + 1
                if S.hookQuiet or type(S.sweep) ~= "function" then return end
                local now = os.clock()
                if S.queuedAt and now - S.queuedAt >= 0 and now - S.queuedAt < 0.05 then return end   -- one look for all rows of a tooltip
                S.queuedAt = now
                Bridge.after(80, function() if type(S.sweep) == "function" then pcall(S.sweep) end end)
                Bridge.after(400, function() if type(S.sweep) == "function" then pcall(S.sweep) end end)
            end)
        end)
    end)
    if ok then S.hooked = true else S.hookError = tostring(e) end
    return ok
end

-- ---------------------------------------------------------------- the manual steps (approval_rows_step)
-- One request, one thing. Without go = true a writing step touches nothing and says what it would do.
AR.STEPS = {
    { "look", "READS ONLY. One region (the player's largest, or region = \"<key>\"): its approval number, its families, and every row of its factor list as plain numbers (kind, value, day, last day), with the kind's name from this plugin's own list and which rows are ours. No text is read out of the list." },
    { "number_once", "Writes the region's Approval ONE point up (one down at 100), a line in the log first, and reads it back. Proves: number. Watch the number at the top of the screen and on the region's panel; after the next day change the game's own number must stand again (look)." },
    { "number_undo", "Puts the old number back, if the step's number still stands (after a day change the game has done it already)." },
    { "row_once", "Adds ONE entry to the region's factor list: +1, kind 16 (drinking), from today to tomorrow; a line in the log first; reads the list back. The number is not moved. Proves: row. Watch: hover the approval number; one more row, +1, under the borrowed kind's name. It leaves by itself at the next day change." },
    { "row_undo", "A script cannot take an entry out of the game's list: this step only says whether the test entry still stands and forgets the test. The entry leaves at the game's next day change (at most one game day); nothing else was changed." },
    { "name_look", "READS ONLY. With the approval tooltip open: every row widget on screen, its numbers and the text on it, which of them is ours, and whether the widget's Construct can be hooked yet." },
    { "name_once", "With the tooltip open and a row of ours in it (row_once): writes its name (\"Test\") on that ONE row widget (SetText), a line in the log first, and reads it back. Proves: name. The game writes its own name again the next time the tooltip opens: that is what the hook is for." },
    { "name_undo", "Puts the old text back on that widget, if the tooltip is still open." },
    { "hook_once", "Registers the hook on the row widget's Construct (the tooltip must have been open once in this game run), a line in the log first. From then on each tooltip gets one look a moment after it is built, and the test row is named. Proves: hook (status: hookSeen grows with every row built; the test row reads \"Test\" whenever the tooltip opens)." },
    { "hook_undo", "A hook cannot be taken out before the game is closed: this makes it do nothing." },
    { "redraw_once", "ONLY IF the number at the top of the screen did not follow number_once by itself: sets the player's shouldUpdateApprovalUI to true (what the game sets after its own daily sum), a line in the log first. Proves: redraw." },
    { "redraw_undo", "Sets it back to false if the game has not taken it yet." },
    { "whole_once", "The whole thing once, through the service itself: +1 named \"Test\" on the player's region for one day (number and row; the name by the hook). Nothing is put back on later days: the row ends at the next day change. For a watched run before the switches are set." },
    { "whole_undo", "Ends that row now: the number is taken back at once; the entry leaves the list at the next day change." },
}
AR.ORDER = "look, number_once, number_undo, row_once, name_look, name_once, name_undo, hook_once, row_undo, (redraw_once, redraw_undo,) whole_once, whole_undo"
function AR.note(step, text)
    S.lastStep = step .. ": " .. text
    S.lastStepAt = os.time()
end
-- the region a step works on: region = "<key>", or the player's own region with the most families
function AR.pick(a)
    local regs = AR.regions()
    if type(a.region) == "string" then
        local k = AR.keyOf(a.region)
        if k and regs[k] then return k, regs[k] end
        return nil, nil, "no region with the key " .. tostring(a.region)
    end
    local me = AR.player()
    if not me then return nil, nil, "no game is running (no player)" end
    local best, bestKey, most = nil, nil, -1
    for k, r in pairs(regs) do
        pcall(function()
            local own = r.ownerPawn
            if valid(own) and own:GetAddress() == me:GetAddress() then
                local n = #r.workerFamilies
                if n > most or (n == most and k < bestKey) then best, bestKey, most = r, k, n end
            end
        end)
    end
    if not best then return nil, nil, "the player owns no region" end
    return bestKey, best
end
local function would(text) return { ok = true, would = text, note = "add go = true to do it" } end

function AR.stepLook(a)
    local key, r, why = AR.pick(a)
    if not r then return { ok = false, error = why } end
    local v = AR.read(r)
    local d = data()
    local rows, sum = {}, 0
    for i, e in ipairs(v.rows) do
        local ours = nil
        for _, rec in pairs(d and d.rows or {}) do
            if rec.region == key and rec.shown and AR.find({ rows = { e } }, rec.shown) then ours = rec.owner .. ": " .. rec.name end
        end
        local t = S.steps.row
        if not ours and t and t.region == key and AR.find({ rows = { e } }, t) then ours = "the step row_once" end
        if not e.past then sum = sum + e.value end
        rows[i] = { i = i, kind = e.type, kindName = FACTORS[e.type or -1] or "?", value = e.value, day = e.day, lastDay = e.to, past = e.past, count = e.count, ours = ours }
    end
    local name = nil
    pcall(function() name = r.regionName:ToString() end)
    local held = d and d.held[key] or nil
    return { ok = true, region = key, name = name, today = AR.today(), approval = v.approval, families = v.families, owned = v.owned, yours = v.mine,
        rowCount = v.count, rows = rows, sumOfFreshRows = sum,
        ours = held and { gameNumber = held.base, written = held.wrote, onDay = held.day } or nil,
        note = v.families == 0 and "no families: the game never works this region's number out anew" or nil }
end
function AR.stepNumber(a)
    if S.steps.number then return { ok = false, error = "a number test is still on: run number_undo first" } end
    local key, r, why = AR.pick(a)
    if not r then return { ok = false, error = why } end
    local d = data()
    if d and d.held[key] then return { ok = false, error = "the service holds this region's number already: end its rows first" } end
    local v = AR.read(r)
    if not v.approval then return { ok = false, error = "the approval number could not be read" } end
    local to = v.approval >= 100 and 99 or v.approval + 1
    if a.go ~= true then return would("one write: Approval of " .. key .. " from " .. v.approval .. " to " .. to) end
    Bridge.log("approval_rows: step number_once: about to write Approval = " .. to .. " on " .. key .. " (it is " .. v.approval .. ")")
    r.Approval = to
    local back = whole(r.Approval)
    S.steps.number = { region = key, old = v.approval, wrote = to, day = AR.today() }
    AR.note("number_once", key .. " " .. v.approval .. " -> " .. to .. ", read back " .. tostring(back))
    return { ok = back == to, region = key, old = v.approval, wrote = to, readBack = back, families = v.families,
        note = "it stands until the game's next day change; then run look: the game's own number must be back" }
end
function AR.stepNumberUndo(a)
    local t = S.steps.number
    if not t then return { ok = true, note = "no number test is on" } end
    local r = AR.regions()[t.region]
    if not r then S.steps.number = nil; return { ok = true, note = "that region is not in this game: forgotten" } end
    local cur = whole(r.Approval)
    if cur ~= t.wrote then
        S.steps.number = nil
        return { ok = true, now = cur, wrote = t.wrote, note = "the number is no longer the one the step wrote: the game has worked it out anew. Nothing to put back." }
    end
    if a.go ~= true then return would("one write: Approval of " .. t.region .. " back from " .. cur .. " to " .. t.old) end
    Bridge.log("approval_rows: step number_undo: about to write Approval = " .. t.old .. " on " .. t.region)
    r.Approval = t.old
    local back = whole(r.Approval)
    S.steps.number = nil
    AR.note("number_undo", t.region .. " back to " .. t.old .. ", read back " .. tostring(back))
    return { ok = back == t.old, region = t.region, wrote = t.old, readBack = back }
end
function AR.stepRow(a)
    local day = AR.today()
    if not day then return { ok = false, error = "no game is running" } end
    local t = S.steps.row
    if t and t.day == day then return { ok = false, error = "the test entry of today still stands in " .. t.region .. " until the day changes" } end
    local key, r, why = AR.pick(a)
    if not r then return { ok = false, error = why } end
    local v = AR.read(r)
    if v.count >= MAX_ROWS then return { ok = false, error = "the list already holds " .. v.count .. " rows" } end
    local shown = { region = key, type = BONUS, amount = 1, from = day, to = day + 1, day = day }
    if a.go ~= true then
        return would("one entry added to the factor list of " .. key .. " (" .. v.count .. " rows now): kind " .. BONUS .. " (" .. FACTORS[BONUS] .. "), +1, day " .. day .. " to " .. (day + 1) .. ", count 1, not past")
    end
    Bridge.log("approval_rows: step row_once: about to add one entry to summedApprovalFactors of " .. key .. " (" .. v.count .. " rows now)")
    local arr = r.summedApprovalFactors
    arr[v.count + 1] = { Type = shown.type, day = shown.from, expirationDay = shown.to, count = 1, past = false, effectByPopulation = 1.0 }
    S.steps.row = shown
    local after = AR.read(r)
    local at = AR.find(after, shown)
    AR.note("row_once", key .. " rows " .. v.count .. " -> " .. tostring(after.count) .. (at and (", ours at " .. at) or ", ours NOT found"))
    return { ok = after.count == v.count + 1 and at ~= nil, region = key, rowsBefore = v.count, rowsAfter = after.count, oursAt = at, last = after.rows[#after.rows],
        approval = after.approval, note = "the number was not moved. Hover the approval number: one more row, +1. It leaves at the next day change (look)." }
end
function AR.stepRowUndo()
    local t = S.steps.row
    if not t then return { ok = true, note = "no row test is on" } end
    local r = AR.regions()[t.region]
    local still = false
    if r then pcall(function() still = AR.find(AR.read(r), t) ~= nil end) end
    S.steps.row = nil
    AR.note("row_undo", t.region .. (still and ": the entry still stands until the day changes" or ": the entry is gone"))
    return { ok = true, region = t.region, stillInList = still,
        note = still and "A script cannot take an entry out of the game's list. It leaves at the game's next day change; it moves no number." or "the game has emptied the list since: the entry is gone" }
end
function AR.stepNameLook()
    local names = AR.names()
    local list = {}
    for i, e in ipairs(AR.widgets(false)) do
        list[i] = { widget = tostring(e.full):match("[^.:]+$"), kind = e.type, kindName = FACTORS[e.type or -1] or "?", value = e.value, day = e.day, lastDay = e.to,
            text = e.text, ours = e.type and e.to and names[AR.shownKey(e.type, e.value, e.to)] or nil }
    end
    return { ok = true, rowWidgets = #list, widgets = list, constructFound = valid(StaticFindObject(WIDGET .. ":Construct")),
        hooked = S.hooked == true, hookSeen = S.hookSeen or 0,
        note = #list == 0 and "no row widget is on screen: hover the approval number and keep the tooltip open while the step runs" or nil }
end
function AR.stepName(a)
    if S.steps.name then return { ok = false, error = "a name test is still on: run name_undo first" } end
    local names = AR.names()
    local hit, want = nil, nil
    for _, e in ipairs(AR.widgets(true)) do
        local n = e.type and e.to and names[AR.shownKey(e.type, e.value, e.to)] or nil
        if n and e.block and e.text and not hit then hit, want = e, AR.dressed(e.text, n) end
    end
    if not hit then return { ok = false, error = "no row widget of ours is on screen: run row_once, then hover the approval number and keep the tooltip open" } end
    if a.go ~= true then return would("one SetText on " .. tostring(hit.full):match("[^.:]+$") .. ".DescriptionText: \"" .. tostring(hit.text) .. "\" becomes \"" .. want .. "\"") end
    Bridge.log("approval_rows: step name_once: about to call SetText on DescriptionText of " .. tostring(hit.full):match("[^.:]+$"))
    hit.block:SetText(FText(want))
    local back = nil
    pcall(function() back = hit.block:GetText():ToString() end)
    S.steps.name = { widget = hit.full, old = hit.text, wrote = want }
    AR.note("name_once", "\"" .. tostring(hit.text) .. "\" -> \"" .. want .. "\", read back \"" .. tostring(back) .. "\"")
    return { ok = back == want, old = hit.text, wrote = want, readBack = back }
end
function AR.stepNameUndo(a)
    local t = S.steps.name
    if not t then return { ok = true, note = "no name test is on" } end
    local hit = nil
    for _, e in ipairs(AR.widgets(true)) do if e.full == t.widget and e.block then hit = e end end
    if not hit then
        S.steps.name = nil
        return { ok = true, note = "the tooltip was closed: the game builds its rows anew each time. Nothing to put back." }
    end
    if a.go ~= true then return would("one SetText: \"" .. tostring(hit.text) .. "\" back to \"" .. tostring(t.old) .. "\"") end
    Bridge.log("approval_rows: step name_undo: about to call SetText on DescriptionText (the old text back)")
    hit.block:SetText(FText(t.old))
    S.steps.name = nil
    AR.note("name_undo", "the old text is back")
    return { ok = true, wrote = t.old }
end
function AR.stepHook(a)
    if S.hooked then
        if a.go ~= true then return would("nothing in the game: the hook is registered already (until the game is closed); it would name the rows again") end
        S.hookQuiet, S.tryName = nil, true
        return { ok = true, hooked = true, hookSeen = S.hookSeen or 0, note = "the hook is registered already (until the game is closed); it names the rows again" }
    end
    if S.hookError then return { ok = false, error = "the hook could not be registered: " .. tostring(S.hookError) } end
    if not valid(StaticFindObject(WIDGET .. ":Construct")) then
        return { ok = false, error = "the row widget's class is not loaded yet: hover the approval number once, then run this again" }
    end
    if a.go ~= true then return would("RegisterHook on " .. WIDGET .. ":Construct (it stays until the game is closed; it only asks for one look a moment after a tooltip is built)") end
    Bridge.log("approval_rows: step hook_once: about to register a hook on " .. WIDGET .. ":Construct")
    local ok = AR.hook()
    if ok then S.hookQuiet, S.tryName = nil, true end
    AR.note("hook_once", ok and "registered" or ("failed: " .. tostring(S.hookError)))
    return { ok = ok, hooked = S.hooked == true, error = S.hookError,
        note = "close the tooltip and open it again: hookSeen (status) grows by one for each row, and a row of ours carries its own name" }
end
function AR.stepHookUndo()
    S.hookQuiet, S.tryName = true, nil
    AR.note("hook_undo", "the hook does nothing from now on")
    return { ok = true, hooked = S.hooked == true, note = "a hook cannot be taken out before the game is closed; it does nothing now (hook_once wakes it again)" }
end
function AR.stepRedraw(a, undo)
    local p = AR.player()
    if not p then return { ok = false, error = "no game is running (no player)" } end
    local now = p.shouldUpdateApprovalUI == true
    if undo then
        if not now then return { ok = true, now = false, note = "the game has taken it already: nothing to put back" } end
        if a.go ~= true then return would("one write: the player's shouldUpdateApprovalUI back to false") end
        Bridge.log("approval_rows: step redraw_undo: about to write shouldUpdateApprovalUI = false")
        p.shouldUpdateApprovalUI = false
        return { ok = p.shouldUpdateApprovalUI ~= true, readBack = p.shouldUpdateApprovalUI == true }
    end
    if a.go ~= true then return would("one write: the player's shouldUpdateApprovalUI from " .. tostring(now) .. " to true") end
    Bridge.log("approval_rows: step redraw_once: about to write shouldUpdateApprovalUI = true")
    p.shouldUpdateApprovalUI = true
    local back = p.shouldUpdateApprovalUI == true
    AR.note("redraw_once", "was " .. tostring(now) .. ", read back " .. tostring(back))
    return { ok = true, was = now, readBack = back, note = "watch the number at the top of the screen; run redraw_once without go a moment later: false means the game took it" }
end
function AR.stepWhole(a)
    local key, r, why = AR.pick(a)
    if not r then return { ok = false, error = why } end
    local d = data()
    if not d then return { ok = false, error = "no records" } end
    for _, rec in pairs(d.rows) do if rec.test and not rec.ended then return { ok = false, error = "the test row is still on: run whole_undo first" } end end
    if S.steps.number then return { ok = false, error = "a number test is still on: run number_undo first" } end
    local v = AR.read(r)
    if v.families == 0 or not v.owned then return { ok = false, error = "this region has no families or no owner: the game would never work its number out anew" } end
    local day = AR.today()
    if a.go ~= true then
        return would("through the service: +1 named \"Test\" on " .. key .. " for one day: Approval " .. tostring(v.approval) .. " -> " .. AR.target(v.approval or 0, 1)
            .. ", and one entry added to its list (" .. v.count .. " rows now), day " .. tostring(day) .. " to " .. tostring((day or 0) + 1))
    end
    Bridge.log("approval_rows: step whole_once: about to add the test row (+1, one day) on " .. key .. ": one write of Approval and one entry added to summedApprovalFactors")
    S.trying = true
    local ok, res, row = pcall(AR.add, { owner = OWN, region = key, amount = 1, name = "Test", days = 1, test = true })
    S.trying = nil
    if not ok then return { ok = false, error = tostring(res) } end
    local after = AR.read(r)
    AR.note("whole_once", key .. (res and (": Approval " .. tostring(v.approval) .. " -> " .. tostring(after.approval) .. ", rows " .. v.count .. " -> " .. after.count) or (": refused: " .. tostring(row))))
    return { ok = res == true, error = res ~= true and row or nil, region = key, row = res == true and row or nil, approvalBefore = v.approval, approvalNow = after.approval,
        rowsBefore = v.count, rowsNow = after.count,
        note = "hover the approval number: a row +1 (named \"Test\" once the hook is registered). At the next day change the game's own number and list must stand again, with nothing of ours left (look)." }
end
function AR.stepWholeUndo()
    local ok, n = AR.finish({ owner = OWN, name = "Test" })
    AR.note("whole_undo", ok and (tostring(n) .. " row(s) ended") or tostring(n))
    return { ok = ok, ended = ok and n or 0, error = (not ok) and n or nil,
        note = "the number is taken back at once where it still stood as written; the entry leaves the list at the next day change" }
end
function AR.step(a)
    a = type(a) == "table" and a or {}
    local step = a.step
    if step == nil then
        local list = {}
        for i, s in ipairs(AR.STEPS) do list[i] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, order = AR.ORDER, proven = { number = PROVEN.number, row = PROVEN.row, name = PROVEN.name, hook = PROVEN.hook, redraw = PROVEN.redraw },
            note = "approval_rows_step { step = \"look\" }; a writing step wants go = true" }
    end
    if not S.running then return { ok = false, error = "the plugin is not running" } end
    if step == "look" then return AR.stepLook(a) end
    if step == "number_once" then return AR.stepNumber(a) end
    if step == "number_undo" then return AR.stepNumberUndo(a) end
    if step == "row_once" then return AR.stepRow(a) end
    if step == "row_undo" then return AR.stepRowUndo() end
    if step == "name_look" then return AR.stepNameLook() end
    if step == "name_once" then return AR.stepName(a) end
    if step == "name_undo" then return AR.stepNameUndo(a) end
    if step == "hook_once" then return AR.stepHook(a) end
    if step == "hook_undo" then return AR.stepHookUndo() end
    if step == "redraw_once" then return AR.stepRedraw(a, false) end
    if step == "redraw_undo" then return AR.stepRedraw(a, true) end
    if step == "whole_once" then return AR.stepWhole(a) end
    if step == "whole_undo" then return AR.stepWholeUndo() end
    return { ok = false, error = "no step named " .. tostring(step) }
end
function AR.status()
    local ready, why = AR.ready()
    local on, whyOff = AR.on()
    local d = data()
    local held = {}
    for key, h in pairs(d and d.held or {}) do
        held[#held + 1] = { region = key, gameNumber = h.base, written = h.wrote, rowsSum = h.want, onDay = h.day, movedBySomebodyElse = h.lost or nil }
    end
    table.sort(held, function(a, b) return a.region < b.region end)
    return { ok = true, plugin = OWN, running = S.running == true, ready = ready, working = on == true, why = (on ~= true) and (whyOff or why) or nil,
        proven = { number = PROVEN.number, row = PROVEN.row, name = PROVEN.name, hook = PROVEN.hook, redraw = PROVEN.redraw },
        wouldDo = "With number, row, name and hook proven: a plugin's row (at most " .. CAP_ROW .. " either way, " .. CAP_REGION .. " for a region, "
            .. MAX_DAYS .. " days) is written once, put back once after each day change (looked at every 3 seconds), named on the tooltip, and taken away on its day.",
        today = AR.today(), rows = AR.list(), numbersHeld = held,
        hooked = S.hooked == true, hookSeen = S.hookSeen or 0, hookQuiet = S.hookQuiet or nil, hookError = S.hookError,
        named = S.named or 0, numberWrites = S.numberWrites or 0, rowWrites = S.rowWrites or 0, daysPutBack = S.puts or 0, gameRebuildsSeen = S.rebuilds or 0,
        stepsOn = { number = S.steps.number ~= nil or nil, row = S.steps.row ~= nil or nil, name = S.steps.name ~= nil or nil },
        lastStep = S.lastStep, lastError = S.lastError or "none", setAside = S.broken }
end

if Bridge.TESTKIT then S.test = { AR = AR, PROVEN = PROVEN } end      -- (for the desk tests of tools\testkit: seen only there)

-- ---------------------------------------------------------------- the plugin
return {
    name = OWN,
    title = "Approval rows",
    version = "0.1.0",
    api = "1",
    about = "A service for the other mods: a named, timed effect on a region's approval that shows in the game's own approval list.",
    author = "Domesday",

    -- the game's numbers this file holds (checked before the plugin starts)
    enums = { { "EApprovalFactorType", "drinking", 16 }, { "EApprovalFactorType", "missingEntertainment", 22 } },

    -- (out of the game's Settings until the writes are proven in play: a switch that does nothing is not shown)
    settings = {
        ENABLED = { type = "bool", default = true, hide = not AR.ready(),
            text = "Other mods may show a named effect of their own in a region's approval list. Off: none is shown, and what stands is taken away." },
    },

    start = function(api)
        API = api
        S.running = true
        S.errors = 0
        S.sweep = function() if PROVEN.name == true or S.tryName then AR.nameWidgets() end end
        api.provide("approval_rows.add", function(a) return AR.add(a) end)
        api.provide("approval_rows.change", function(a) return AR.change(a) end)
        api.provide("approval_rows.end", function(a) return AR.finish(a) end)
        api.provide("approval_rows.list", function(owner) return AR.list(owner) end)
        api.provide("approval_rows.ready", function() return (AR.on()) == true end)
        api.provide("approval_rows.key", function(region) return AR.keyOf(region) end)
        api.command("step", function(args)
            local ok, r = pcall(AR.step, args)
            if ok then return r end
            S.lastError = tostring(r)
            return { ok = false, error = tostring(r) }
        end)
        api.command("status", function() return AR.status() end)
        local function look() local ok, e = pcall(AR.pass); if not ok then S.lastError = tostring(e) end end
        api.onDay(look)
        api.every(3, look, "rows")
        -- switched off in the settings: what stands is taken away (the records too)
        if api.settings and api.settings.ENABLED == false then pcall(AR.takeAway, true) else look() end
    end,

    -- a save was loaded: the records are that save's now. The list and the number are saved with the region, so the
    -- next look finds what stands and puts back only what is missing.
    reloaded = function(api)
        API = api
        S.steps = {}
        S.errors = 0
        pcall(AR.pass)
    end,

    -- stopped or reloaded: every number of ours is put back at once (the entries leave the list at the game's next day
    -- change). Switched off for good (the loader marks that before it calls stop): the records go too. On a reload
    -- they stay, and the rows are put back when the plugin starts again.
    stop = function(api)
        local P = Bridge.G and Bridge.G.plug
        local forGood = type(P) == "table" and type(P.off) == "table" and P.off[OWN] == true
        pcall(AR.takeAway, forGood)
        if forGood then
            -- a manual test that is still on is undone first; the hook, which cannot be taken out, goes quiet
            if S.steps.number then pcall(AR.stepNumberUndo, { go = true }) end
            if S.steps.name then pcall(AR.stepNameUndo, { go = true }) end
            S.steps, S.hookQuiet, S.tryName = {}, true, nil
        end
        S.running, S.sweep = false, nil
        API = nil
    end,
}
