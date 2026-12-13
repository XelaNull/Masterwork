-- Royal tax message: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_popups.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Popups: finishing the game's "Royal Tax increased" message, and tidying the pile of "A New Message" scrolls.
--
-- What the game has (checked live): event popups are the widget popupMessageWidget_C. Its picture and
-- sound come from the DT_Popups table, which only has rows for "cold" and "hunger"; its words come from
-- translation rows named "popup_<type>". For the royal tax there is only a title ("Royal Tax increased"):
-- no picture row and no text, so the game shows a black box with nothing in it, and shows it again
-- every time the tax rises.
--
-- What this does: gives that popup a proper message (with the amount now expected), takes away the
-- empty picture, and shows it at most once in ROYAL_TAX_MIN_DAYS game days; in between it is accepted
-- for you at once, with the popup's own Accept action. Other popups without a picture row also lose
-- their black box; nothing else about them is changed.
--
-- The message scrolls (see "the A New Message scrolls" below): the game stacks one scroll per unread letter or
-- quest in the same place, with their numbers drawn over each other. Only the top one is drawn, carrying the
-- count, and the scroll of a village event or company message that no longer waits for an answer is put away.

local CONFIG = {
    ENABLED = true,              -- false: leave every popup exactly as the game shows it
    FILL_ROYAL_TAX = true,       -- write a message into the royal tax popup and remove its empty picture
    ROYAL_TAX_MIN_DAYS = 180,    -- show the royal tax popup at most once in this many game days (0: every time)
    HIDE_ROYAL_TAX = false,      -- true: never show the royal tax popup at all
    HIDE_EMPTY_PICTURE = true,   -- remove the black box from any popup that has no picture
    TIDY_MESSAGE_SCROLLS = true, -- the "A New Message" scrolls: one on show, carrying the count, instead of a pile of them
}
if Bridge.applySettings then Bridge.applySettings("popups", CONFIG) end   -- the player's own values from data/settings.lua

local WIDGET = "/Game/UI/Elements/popupMessageWidget.popupMessageWidget_C"
local ACCEPT = "BndEvt__popupMessageWidget_Button_Accept_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature"
local FILE = Bridge.data .. "popups.lua"

Bridge.G.popups = Bridge.G.popups or {}
local S = Bridge.G.popups
S.seen = S.seen or {}          -- message type -> how many times the game showed it this run
S.shown = S.shown or 0         -- royal tax popups let through with our message
S.dismissed = S.dismissed or 0 -- royal tax popups accepted at once

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

local function isRoyalTax(kind)
    local k = string.lower(kind or "")
    return k:find("royal", 1, true) ~= nil and k:find("tax", 1, true) ~= nil
end

-- remembered across saves: the game day the royal tax popup was last let through, per map
local function lastDays()
    if S.days then return S.days end
    local days = {}
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=popups", "t", {})
        if chunk then local ok, t = pcall(chunk); if ok and type(t) == "table" and type(t.lastRoyalTaxDay) == "table" then days = t.lastRoyalTaxDay end end
    end
    S.days = days
    return days
end
local function saveDays()
    local parts = {}
    for level, day in pairs(S.days or {}) do
        if type(level) == "string" and type(day) == "number" then parts[#parts + 1] = string.format("  [%q] = %d,", level, day) end
    end
    table.sort(parts)
    Bridge.atomicWrite(FILE, "return { lastRoyalTaxDay = {\n" .. table.concat(parts, "\n") .. "\n} }\n")
end

local function today()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local d = tonumber(tc.daysTotal)
    return d
end

-- which message types have a picture in the game's table (read once per run)
local function pictureRows()
    if S.rows then return S.rows end
    local rows = {}
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) and t:GetFullName():match("[^.]+$") == "DT_Popups" then
            pcall(function() t:ForEachRow(function(name) rows[tostring(name)] = true end) end)
        end
    end
    if next(rows) ~= nil then S.rows = rows end
    return rows
end

-- a text in the player's language (plugins\popups\lang\<lang>.lua); English with the {names} filled without the layer
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "popups"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

local function taxMessage()
    local amount = nil
    pcall(function()
        local p = Bridge.playerPawn(true)                              -- the player's own pawn, in the map
        if valid(p) then local v = tonumber(p.predictedRoyalTaxes); if v and v > 0 then amount = v end end
    end)
    if amount then
        return T("The Crown has reassessed your lands. It now expects {n} silver from your treasury when the royal tax next falls due. The tax grows with your settlement; the tax screen shows what is owed.", { n = math.floor(amount + 0.5) })
    end
    return T("The Crown has reassessed your lands and raised the royal tax. The tax grows with your settlement; the tax screen shows what is owed.")
end

-- the live popup of this kind, looked up fresh (nothing is kept between calls)
-- (the game keeps an accepted popup around for a moment while it fades: only one that is on screen and
-- not already closing counts)
local function findPopup(kind)
    local found = nil
    for _, w in ipairs(FindAllOf("popupMessageWidget_C") or {}) do
        if valid(w) and w:GetFullName():find("/Engine/Transient", 1, true) then
            local ok, hit = pcall(function() return w.messageType:ToString() == kind and w.closing ~= true and w:IsVisible() == true end)
            if ok and hit then found = w end
        end
    end
    return found
end

local function dress(w, kind)
    if CONFIG.HIDE_EMPTY_PICTURE and not pictureRows()[kind] then
        local g = w.graphic
        if valid(g) then g:SetVisibility(1) end                       -- collapsed: no black box
        S.pictureHidden = (S.pictureHidden or 0) + 1
    end
    if CONFIG.FILL_ROYAL_TAX and isRoyalTax(kind) then
        local m = w.messageTxt
        if valid(m) then
            local want = taxMessage()
            local ok, cur = pcall(function() return m:GetText():ToString() end)
            if not ok or cur ~= want then m:SetText(FText(want)) end
            S.lastMessage = want
        end
    end
end

local function accept(w)
    local fn = w[ACCEPT]
    if fn == nil then return false end
    local ok = pcall(function() w[ACCEPT](w) end)
    return ok
end

-- called by the game right after it has built a popup
local function onPopup(w)
    if not CONFIG.ENABLED or not valid(w) then return end
    -- each popup is handled once, whether the hook or the sweep finds it first
    S.handled = S.handled or {}
    local key = w:GetFullName()
    local now = os.time()
    if S.handled[key] and now - S.handled[key] < 20 then return end
    S.handled[key] = now
    for k, t in pairs(S.handled) do if now - t > 120 then S.handled[k] = nil end end
    local kind = w.messageType:ToString()
    S.seen[kind] = (S.seen[kind] or 0) + 1
    local dismiss = false
    if isRoyalTax(kind) then
        local level, day, days = Bridge.levelName(), today(), lastDays()
        local last = days[level]
        if CONFIG.HIDE_ROYAL_TAX then dismiss = true
        elseif CONFIG.ROYAL_TAX_MIN_DAYS > 0 and day and last and day >= last and day - last < CONFIG.ROYAL_TAX_MIN_DAYS then dismiss = true
        elseif day then days[level] = day; saveDays() end
    end
    -- Dressed even when it is about to be accepted for you: if an older popup of this kind is still open, the
    -- Accept below may close that one instead, and the one left on screen must not be the game's empty black box.
    dress(w, kind)
    if not dismiss and isRoyalTax(kind) then S.shown = S.shown + 1 end
    -- once more a moment later: the game fills parts of the popup after it is built, and a popup can only
    -- be accepted once it is fully there. The widget is looked up again, never remembered.
    Bridge.after(350, function()                                      -- on the game thread (no timer thread)
        local again = findPopup(kind)
        if not again then return end
        if dismiss then
            if accept(again) then S.dismissed = S.dismissed + 1 else dress(again, kind) end
        else
            dress(again, kind)
        end
    end)
end

local function registerHook()
    if S.hooked then return end
    local fn = StaticFindObject(WIDGET .. ":Construct")
    if not valid(fn) then return end                                  -- the class is loaded once the game has shown a popup
    local ok, e = pcall(function()
        RegisterHook(WIDGET .. ":Construct", function(self)
            pcall(function()                                          -- nothing in a hook may ever throw into the game
                if Bridge.featureOn and not Bridge.featureOn("popups") then return end   -- switched off (a game update): hooks stay registered
                local m = Bridge.mods.popups
                if m and m.onPopup then m.onPopup(self:get()) end
            end)
        end)
    end)
    if ok then S.hooked = true; S.hookError = nil else S.hookError = tostring(e) end
end

-- What the hook calls. A failure in there is caught by the hook either way; here it is also remembered, so it
-- shows in popups_status instead of vanishing.
local function onPopupGuarded(w)
    local ok, e = pcall(onPopup, w)
    if not ok then S.lastError = tostring(e) end
end
-- The hook can only be registered once the game has built its first popup of the run, so that first one used to
-- stay an empty black box (the player never saw the Royal Tax words). Every tick, any popup on screen that has not
-- been handled yet is handled now: at worst a few seconds late. Only calls already in use here.
local function sweepPopups()
    if not CONFIG.ENABLED then return end
    for _, w in ipairs(FindAllOf("popupMessageWidget_C") or {}) do
        if valid(w) then
            local ok, mine = pcall(function()
                return w:GetFullName():find("/Engine/Transient", 1, true) ~= nil and w.closing ~= true and w:IsVisible() == true
            end)
            local key = ok and mine and w:GetFullName() or nil
            if key and not (S.handled and S.handled[key]) then
                S.swept = (S.swept or 0) + 1
                onPopupGuarded(w)
            end
        end
    end
end

-- ---- the "A New Message" scrolls
-- What the game has (read live 2026-11-30): every unread letter or proposed quest gets its own
-- questMessageElaborate_C in the main screen's questMsg_Grid, all in the same cell (row 0, column 0), one on top
-- of the other. Each carries its own number (numMsgs_txt) and the game does not keep the lower ones' numbers out
-- of sight, so with three or more waiting the "2", "3", "4" are drawn over each other and nothing can be read.
-- Here only the top scroll is drawn (the ones under it are made fully transparent: still there, so the next one
-- shows the moment the top one is opened) and it carries the count of all of them. A scroll of a village event
-- that no longer waits for an answer (it lapsed) is put away.
local SCROLL = "/Game/UI/Elements/questMessageElaborate.questMessageElaborate_C"
local SCROLL_CLICK = "BndEvt__scrollButton_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature"
local function tidyScrolls()
    local ui = FindFirstOf("MainUICPP_C")
    if not valid(ui) then return end
    local grid = ui.questMsg_Grid
    if not valid(grid) then return end
    local live = {}
    local n = grid:GetChildrenCount()
    for i = 0, n - 1 do
        local c = grid:GetChildAt(i)
        -- A scroll already put away (collapsed, 1) needs nothing whatever it is: it is neither shown nor counted. The
        -- game keeps every finished one in the grid (79 of 81 in a year-5 town, 2026-12-01), and asking the events and
        -- companies about each, every tick, cost 17 of this feature's 20 ms a pass: so it is skipped before any question.
        local vis = valid(c) and c:GetVisibility() or 1
        if vis ~= 1 and c:GetFullName():find("^questMessageElaborate_C") then
            local stale = false
            pcall(function()
                local q = c.Quest.Name:ToString()
                if Bridge.eventScrollStale and Bridge.eventScrollStale(q) then stale = true end
                if Bridge.companiesScrollStale and Bridge.companiesScrollStale(q) then stale = true end   -- (a company's message that no longer waits)
            end)
            if stale and CONFIG.ENABLED then                      -- (switched off: every message is left as the game shows it)
                if vis ~= 1 then c:SetVisibility(1); S.scrollsPutAway = (S.scrollsPutAway or 0) + 1 end
            elseif vis ~= 1 and vis ~= 2 then
                live[#live + 1] = c
            end
        end
    end
    local tidy = CONFIG.ENABLED and CONFIG.TIDY_MESSAGE_SCROLLS
    for k, c in ipairs(live) do
        local top = (k == #live)
        local want = (top or not tidy) and 1.0 or 0.0
        pcall(function() if math.abs((tonumber(c.RenderOpacity) or 1) - want) > 0.01 then c:SetRenderOpacity(want) end end)
        if tidy then
            pcall(function()
                local num = c.numMsgs_txt
                if not valid(num) then return end
                if top and #live > 1 then
                    local text = tostring(#live)
                    if num:GetText():ToString() ~= text then num:SetText(FText(text)) end
                    if num:GetVisibility() ~= 3 then num:SetVisibility(3) end        -- shown (clicks go to the scroll)
                elseif num:GetVisibility() ~= 1 then
                    num:SetVisibility(1)
                end
            end)
        end
    end
    S.scrollsWaiting = #live
end
Bridge.popupsTidyScrolls = function() pcall(tidyScrolls) end
local function hookScrolls()
    if S.scrollHooked or S.scrollHookError then return end
    if not valid(StaticFindObject(SCROLL .. ":Construct")) then return end            -- loaded once the game has shown a scroll
    local ok, e = pcall(function()
        for _, fn in ipairs({ "Construct", SCROLL_CLICK }) do
            if valid(StaticFindObject(SCROLL .. ":" .. fn)) then
                RegisterHook(SCROLL .. ":" .. fn, function(self)
                    pcall(function()                                  -- nothing in a hook may ever throw into the game
                        if Bridge.featureOn and not Bridge.featureOn("popups") then return end
                        Bridge.after(120, function() if Bridge.popupsTidyScrolls then Bridge.popupsTidyScrolls() end end)   -- game thread
                    end)
                end)
            end
        end
    end)
    if ok then S.scrollHooked = true else S.scrollHookError = tostring(e) end
end

local function tick()
    if not S.hooked then pcall(registerHook) end
    pcall(sweepPopups)
    pcall(hookScrolls)
    pcall(tidyScrolls)
end

function Bridge.commands.popups_status()
    local seen = {}
    for k, v in pairs(S.seen) do seen[#seen + 1] = k .. " x" .. v end
    table.sort(seen)
    local level = Bridge.levelName()
    return {
        feature = "popups", enabled = CONFIG.ENABLED, watching = S.hooked == true, hookError = S.hookError or "none",
        lastError = S.lastError or "none",
        popupsSeenThisRun = seen, royalTaxShownWithMessage = S.shown, royalTaxAcceptedForYou = S.dismissed,
        emptyPicturesRemoved = S.pictureHidden or 0, lastRoyalTaxDayOnThisMap = (lastDays()[level]) or "never",
        showAtMostEveryDays = CONFIG.ROYAL_TAX_MIN_DAYS, neverShow = CONFIG.HIDE_ROYAL_TAX,
        lastMessage = S.lastMessage or "none",
        popupsCaughtBySweep = S.swept or 0,
        messageScrolls = CONFIG.TIDY_MESSAGE_SCROLLS and "one on show, with the count" or "as the game shows them",
        messageScrollsWaiting = S.scrollsWaiting or 0, lapsedEventScrollsPutAway = S.scrollsPutAway or 0,
        scrollHookError = S.scrollHookError or "none",
    }
end

-- For the core, which keeps a copy of the record files with every save of the game (commands.lua).
-- The core has just put another popups.lua in place (a save was loaded), or removed it: forget the days
-- read from the old file. They are read again at the next popup or status call; no file means "never shown".
-- The hook flag (S.hooked) and the counters of this run are not records and stay.
local function reloadRecords()
    S.days = nil
end

Bridge.mods.popups = { tick = tick, onPopup = onPopupGuarded,
    records = {
        files = { "popups.lua" },
        flush = function() end,   -- nothing waits in memory: saveDays() writes the file at once on every change
        reload = reloadRecords,
    },
}
pcall(registerHook)

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_popups.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.popups stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "popups"
return {
    name = PLUGIN_FEATURE,
    title = "Tidier messages",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "The empty 'Royal Tax increased' box gets real words and the new amount, and no longer shows every time (once in 180 days unless you set it otherwise). Blank black pictures go, and a pile of message scrolls becomes one scroll with a count.",
    author = "Domesday",

    start = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and type(m.tick) == "function" and not m.plugin then
            local real = m.tick
            m.tick, m.plugin = function() end, PLUGIN_FEATURE      -- the module loop's tick: nothing (it still runs the game-update check)
            api.every(3, function()
                if Bridge.featureOn and not Bridge.featureOn(PLUGIN_FEATURE) then return end
                real()
            end, "tick")
        end
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then says
    -- "off" for it, so the hooks it registered for the game run go quiet)
    stop = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            -- switched off for good (the loader marks that in Bridge.G.plug.off before it calls stop; not so on a
            -- reload): the scrolls this mod made transparent are shown again (tidyScrolls with the tidying off does
            -- exactly that)
            local P = Bridge.G and Bridge.G.plug
            if type(P) == "table" and type(P.off) == "table" and P.off[PLUGIN_FEATURE] then
                local was = CONFIG.TIDY_MESSAGE_SCROLLS
                CONFIG.TIDY_MESSAGE_SCROLLS = false
                pcall(tidyScrolls)
                CONFIG.TIDY_MESSAGE_SCROLLS = was
            end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}