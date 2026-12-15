-- Royal tax message: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_popups.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Popups: finishing the game's "Royal Tax increased" message, and tidying the pile of "A New Message" scrolls.
--
-- What the game has (checked live): event popups are the widget popupMessageWidget_C. Its picture and
-- sound come from the DT_Popups table, which only has rows for "cold" and "hunger"; its words come from
-- translation rows named "popup_<type>". For the royal tax there is only a title ("Royal Tax increased"):
-- no picture row and no text, so the game shows a black box with nothing in it, and shows it again
-- every time the tax rises.
-- CORRECTED 2026-12-13 ("shows it again every time the tax rises" is wrong within one sitting). Read from the
-- game's decompiled program (research\redundancy_audit_2026-12-13\E_screens_messages_people.md, section 2),
-- untested in play: the game HAS the same limit of 180 game days. It keeps a list of the popups it has shown (type,
-- day, region) and skips one of the same type and region that is younger than 180 days. But that list is not
-- saved: it is forgotten at every load, so after each load the next tax rise shows the popup again. That fits
-- what was seen live by a player who loads often. So what ROYAL_TAX_MIN_DAYS adds is the limit kept across loads
-- (remembered per map on disk), not a limit the game lacks. The hunger and cold popups use the same list and the
-- same 180 days, per region.
--
-- What this does: gives that popup a proper message (with the amount now expected), takes away the
-- empty picture, and shows it at most once in ROYAL_TAX_MIN_DAYS game days; in between it is accepted
-- for you at once, with the popup's own Accept action. Other popups without a picture row also lose
-- their black box; nothing else about them is changed.
--
-- The message scrolls (see "the A New Message scrolls" below): the game stacks one scroll per unread letter or
-- quest in the same place, with their numbers drawn over each other. Only the top one is drawn, carrying the
-- count, and the scroll of a village event or company message that no longer waits for an answer is put away.
--
-- Message kinds (see "message kinds" below; written 2026-12-13, not yet run in the game): the scrolls sorted by what
-- a message is (a letter, a village matter, a travelling company, raiders and war, an objective), one scroll for
-- each kind with its name and its own count. Until each part is proven in play it does nothing by itself: the pass
-- only counts the kinds for popups_status, and the manual steps of popups_step make the live looks.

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
            -- SEEN 2026-12-14 15:55 to 15:57 on an open box, by screenshot: the game's popups have no message of
            -- their own, so it keeps messageTxt COLLAPSED and its colour is the design's black. Until then the
            -- words were written and the player saw an empty box. Shown (visibility 4) and given the title's
            -- white, the words stand under the title's rule, wrapped by the game. None of the style table's
            -- own rows (H, I, B, N, G, R, ng, nr) is light enough for this dark box.
            pcall(function() if m:GetVisibility() ~= 4 then m:SetVisibility(4) end end)
            pcall(function()
                local t = w.title_txt
                if valid(t) then m:SetDefaultColorAndOpacity(t.ColorAndOpacity) end
            end)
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

-- ---- message kinds: the scrolls sorted by what a message is
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below, and
-- while a part is not proven it runs only from a manual step (popups_step, one step a request), never by itself.
--
-- The owner's wish: "message types", shown "as a second bubble beneath A New Message", so that the player can choose
-- what to read first. The agreed shape: one scroll for each kind that waits, beneath each other, each naming its
-- kind and carrying its own count. It adds no popup, no letter and no line in the player's log: it only sorts the
-- scrolls the game already shows, and names the kind on a text block the scroll already has.
--
-- What is not known until somebody looks in the game (each line is one switch of PROVEN):
--   read   what a scroll holds: Quest.letterForm, and the Letter (its sender, how many paragraphs) that tells a
--          lord's letter from a quest; and what the scroll's text blocks Title1, Message and sender show today.
--          By the header listing (questMessageElaborate.hpp) those three are plain text blocks. contractAvailable_txt
--          is NOT: it is a localizedTextBox_C, a widget of its own (by another mod's reading the one that says
--          "A New Message"). A text written into a field that holds a widget ended another team's game
--          (knowledge\crash-rules\coop-mod-crashes.md), so a text is only ever set on a field whose object says it
--          is a TextBlock, and only on the three named in TEXT_BLOCKS.
--   label  whether a text set on one of the three stays, or the scroll's own Tick / UpdateMsgCount /
--          UpdateOtherQuestMsgCounts writes its own back; and where on the scroll it shows.
--   rows   whether a scroll can stand in another row of the grid and is still opened by a click there. The move is
--          GridSlot:SetRow on the scroll's own slot (UMG.hpp), A NEW KIND OF CALL FOR THIS MOD. Why that one, of the
--          four the header listing offers: it takes one whole number and nothing else, the grid makes the row as
--          high as the scroll (no pixel size has to be known), a widget laid out in a row is clicked there, and its
--          undo is exact (SetRow with the old row). The others need the scroll's height in pixels and a struct
--          argument: GridSlot:SetNudge, GridSlot:SetPadding, and Widget:SetRenderTranslation, which the scroll's own
--          animations (duck, FadeIn) may also drive.
--   hide   whether a scroll made transparent and deaf to clicks does any harm. Known from the game's code: its own
--          standing quests wait while it counts a message on show (getNumShowingQuestMessages, a blueprint count we
--          cannot read), and a scroll kept out of sight is still such a message. So a hidden kind can hold other
--          messages back, and a hidden message with days to answer lapses unread.
-- WATCHED IN PLAY 2026-12-13 (two scrolls waiting: a company note under a village event with two choices):
--   read   PROVEN. The scrolls step read both scrolls a dozen times: row names, letter form, texts, slot, visibility.
--   label  PROVEN, on the CAPTION. A text set on Title1 stayed and showed nowhere (Title1 belongs to the opened
--          letter). Set on the caption's own text block (contractAvailable_txt.TextBlock_16) it showed at once in the
--          game's own lettering ("Village matter" where "A New Message" stood), and still stood after 2 and 10 seconds.
--   rows   THE CALLS WORK; NOT SWITCHED ON. GridSlot:SetRow(1) moved the scroll, the game left it there (20 seconds),
--          SetRow(0) put it back. But the grid's rows are no use for sorting: a row is as high as the tallest scroll
--          in it (desired size 806 x 204, so the next row lies about 284 of the slot's units down while the band one
--          sees is about 98 high), and an EMPTY row has no height at all, so where a row stands depends on what the
--          rows above it hold (seen: a lone scroll in row 1 stood where row 0 is, and a lift meant to close the gap
--          threw it up under the top bar). So the grid row is LEFT ALONE and a scroll is placed by the slot's own
--          shift: GridSlot:SetNudge({ X, Y }) moved it by exactly Y, read back, and went back with Y = 0. Looked at
--          on screen: Y = 96 set the scroll's band right beneath its own place, the two just touching; ROW_STEP
--          below is that plus a small gap. A CLICK ON A SHIFTED SCROLL OPENS IT (clicked on screen with the
--          owner's yes: the village event's letter came up, its choices on show). STILL TO WATCH before the switch:
--          the sorting running by itself while a new message arrives (does the game put a shifted scroll back, does
--          the count on each scroll stay right).
--   hide   not looked at.
local PROVEN = { read = true, label = true, rows = false, hide = false }
local SET = {}                 -- the plugin's own settings (MESSAGE_KINDS, HIDE_<KIND>): given when the plugin starts
local MK = {
    LAYOUT = "rows",           -- "rows": one scroll for each kind, beneath each other (needs read, label and rows proven)
                               -- "one":  one scroll as today; it names the top message's kind, and a second text block
                               --         says how many of each kind wait (needs read and label proven; no row is moved)
    LABEL_BLOCK = "caption",   -- the text block that names the kind (one of TEXT_BLOCKS; the live looks choose it).
                               -- SEEN IN PLAY 2026-12-13: a closed scroll shows only its caption ("A New Message") and
                               -- the count; Title1, Message and sender belong to the opened letter. A label written on
                               -- Title1 stayed (2 and 10 seconds) and the player saw nothing of it
    BREAKDOWN_BLOCK = "Message",   -- layout "one": the text block for "2 letters, 1 village matter"
    LABEL_SHOW = true,         -- a label's text block that is collapsed or hidden is put on show (SetVisibility(3), as numMsgs_txt)
    ROW_STEP = 104,            -- layout "rows": how far down, in the slot's own units, each further row of scrolls
                               -- stands (GridSlot:SetNudge; the grid row itself is never changed). See "rows" above
    TEXT_BLOCKS = { Title1 = true, Message = true, sender = true, caption = true },
    CAPTION_FIELD = "contractAvailable_txt",   -- the caption: a localizedTextBox_C, whose own text block is TextBlock_16
    CAPTION_CLASS = "localizedTextBox_C",
    CAPTION_TEXT = "TextBlock_16",
    MAX_FIGHTS = 10,           -- the game put its own text or row back this often in one run: the sorting stops for the run
    ORDER = { "war", "letter", "company", "village", "goal", "other" },     -- top to bottom on the screen
    NAMES = { war = "Raiders and war", letter = "Letter", company = "Travelling company", village = "Village matter",
        goal = "Objective", other = "Other message" },
    COUNT_WORDS = {            -- layout "one": one of a kind, several of a kind
        war = { "1 war message", "{n} war messages" }, letter = { "1 letter", "{n} letters" },
        company = { "1 company message", "{n} company messages" }, village = { "1 village matter", "{n} village matters" },
        goal = { "1 objective", "{n} objectives" }, other = { "1 other", "{n} others" },
    },
    CAN_HIDE = { "war", "letter", "company", "village", "goal" },           -- (never "other": nobody knows what that is)
    -- WHICH ROW IS WHICH KIND: the one place to extend. A name is what the scroll carries (Quest.Name), compared in
    -- lower case. For most quest rows that is the row's own name; for a few it is the quest's (the row techQuest_21_1
    -- makes the quest develop_leatherworking; msg_knight_intro and msg_baron_intro both make No_Title). The game's 47
    -- rows are listed in research\audit\table_rows.txt; ours are the events' dd_ev_ and the companies' dd_co_.
    ROWS = {
        war = "raiders_near spoils_of_war spoils_of_war_resources spoils_of_war_money dd_ev_spoils",
        goal = "restoring_the_peace restoring_the_peace_storyonly weapons_delivery weapons_delivery_schedule weapons_delivery_complete "
            .. "victory_conquest victory_conquest_old victory_dominance victory_growth develop_leatherworking "
            .. "small_village heavy_plow manorial_t1 trade_logistics trapping advanced_pondkeeping medium_village large_village "
            .. "small_town medium_town large_town orchardry orchardry_2 apfelkuchle communal_lands self_sufficient village_green "
            .. "irrigation family_millers bakeries sheepbreeding fertilization pretzels meat_pies loyal_hounds advanced_butchery",
        letter = "no_title msg_knight_intro msg_knight_tutorial_01 msg_baron_intro restoring_the_peace_tut_storage "
            .. "restoring_the_peace_tut_residential promised_to_pay",
    },
    -- a name none of the lines above holds: the first pattern that fits (Lua patterns, on the lower-case name)
    PATTERNS = {
        { "^dd_ev_", "village" },      -- village events, the cards other plugins ask for (dd_ev_choice: the tales), outcome notes, weather news
        { "^dd_co_", "company" },      -- the travelling companies
        { "^techquest_", "goal" }, { "^develop_", "goal" }, { "^victory_", "goal" },
        { "^msg_", "letter" }, { "^respond_", "letter" }, { "^promised_to_pay", "letter" },   -- (respond_ and promised_to_pay: made by the game's letter code; never seen as a scroll)
        { "^raider", "war" }, { "^spoils_of_war", "war" },
    },
}
MK.isKind, MK.byName = {}, {}
for _, k in ipairs(MK.ORDER) do MK.isKind[k] = true end
for kind, names in pairs(MK.ROWS) do
    for name in names:gmatch("%S+") do MK.byName[string.lower(name)] = MK.isKind[kind] and kind or "other" end
end
S.kinds = type(S.kinds) == "table" and S.kinds or {}
for _, k in ipairs({ "cache", "label", "label2", "moved", "rowAt", "deaf", "unknown", "seen" }) do
    S.kinds[k] = type(S.kinds[k]) == "table" and S.kinds[k] or {}
end

-- The kind of one message, from plain values only (no game object comes in here):
--   q = { name = "raiders_near", letterForm = false, hasSender = false, paras = 0, opportunity = false, choices = 2 }
-- In this order: a letter (it has a sender, or paragraphs); the row's name; a pattern on the name; a quest in the
-- form of a letter; else "other". The second answer says which of them it was ("unknown" for other).
-- opportunity and choices are handed in by the "scrolls" step and are not used yet: no row we know sets them apart.
function MK.kindOf(q)
    q = type(q) == "table" and q or {}
    if q.hasSender == true or (tonumber(q.paras) or 0) > 0 then return "letter", "letter" end
    local name = string.lower(tostring(q.name or ""))
    local k = MK.byName[name]
    if k then return k, "name" end
    for _, p in ipairs(MK.PATTERNS) do
        if name:find(p[1]) then return MK.isKind[p[2]] and p[2] or "other", "pattern" end
    end
    if q.letterForm == true then return "letter", "letterForm" end
    return "other", "unknown"
end

-- Who stands where. kinds: the kind of every waiting scroll in the grid's order (the last is drawn on top);
-- hidden: { kind = true } for the kinds kept out of sight; layout: "rows", "one", or "plain" (nothing sorted: the one
-- scroll of today, only without the hidden kinds). Gives a plan for each scroll:
--   { kind, show (drawn or transparent), row (its grid row), count (the number it carries; nil: none),
--     label (the kind it names; nil: none), breakdown (true: it carries the line of counts), deaf (kept out of sight) }
-- and the sums { count = { kind = n }, order = { kinds on show, top to bottom }, shown, kept }.
function MK.arrange(kinds, hidden, layout)
    hidden = hidden or {}
    local count, top = {}, {}
    for _, k in ipairs(MK.ORDER) do count[k] = 0 end
    local shown, kept, topAll = 0, 0, nil
    for i, k in ipairs(kinds) do
        count[k] = (count[k] or 0) + 1
        if hidden[k] then kept = kept + 1 else shown = shown + 1; top[k] = i; topAll = i end
    end
    local order, rowOf = {}, {}
    for _, k in ipairs(MK.ORDER) do
        if top[k] then rowOf[k] = #order; order[#order + 1] = k end
    end
    local plan = {}
    for i, k in ipairs(kinds) do
        local p = { kind = k, show = false, row = 0 }
        if hidden[k] then
            p.deaf = true
        elseif layout == "rows" then
            p.row = rowOf[k] or 0
            if top[k] == i then
                p.show, p.label = true, k
                if count[k] > 1 then p.count = count[k] end
            end
        elseif topAll == i then
            p.show = true
            if shown > 1 then p.count = shown end
            if layout == "one" then p.label = k; p.breakdown = shown > 1 end
        end
        plan[i] = p
    end
    return plan, { count = count, order = order, shown = shown, kept = kept }
end
-- "2 letters, 1 village matter": the kinds on show, in their fixed order
function MK.breakdown(count, order)
    local parts = {}
    for _, k in ipairs(order) do
        local n, w = count[k] or 0, MK.COUNT_WORDS[k]
        if n > 0 and w then parts[#parts + 1] = (n == 1) and T(w[1]) or T(w[2], { n = n }) end
    end
    return table.concat(parts, ", ")
end
-- every part the chosen layout needs has been proven in play
function MK.ready()
    -- (S.kinds.tryRows: the step rows_try, a watched run of the rows before they are marked proven; it lasts until
    -- the game is closed)
    return PROVEN.read == true and PROVEN.label == true and (MK.LAYOUT ~= "rows" or PROVEN.rows == true or S.kinds.tryRows == true)
end
function MK.canHide() return PROVEN.hide == true and PROVEN.read == true end
-- the kinds the player keeps out of sight (nil: none, or not proven)
function MK.hideSet()
    if not MK.canHide() then return nil end
    local h = nil
    for _, k in ipairs(MK.CAN_HIDE) do
        if SET["HIDE_" .. string.upper(k)] == true then h = h or {}; h[k] = true end
    end
    return h
end
function MK.noteUnknown(name)
    local U = S.kinds.unknown
    local key = (name == nil or name == "") and "(no name)" or tostring(name)
    if U[key] == nil then
        local n = 0
        for _ in pairs(U) do n = n + 1 end
        if n >= 40 then key = "(more names)" end
    end
    U[key] = (U[key] or 0) + 1
end

-- ---- the kinds: what touches the game (every call of these is made inside pcall by its caller, or guards itself)
-- One scroll's plain values beyond its name. Each read stands alone: one that fails is named in `failed` and loses
-- only itself. Of the letter only "is there a sender" and the number of paragraphs are read, never a paragraph.
function MK.facts(c, name, failed, more)
    local f = { name = name }
    local function try(what, fn) if not pcall(fn) and failed then failed[#failed + 1] = what end end
    try("Quest.letterForm", function() f.letterForm = c.Quest.letterForm == true end)
    try("Letter.sender", function() f.hasSender = valid(c.Letter.sender) end)
    try("Letter.paras", function() f.paras = tonumber(#c.Letter.paras) or 0 end)
    if more then
        try("Quest.opportunity", function() f.opportunity = c.Quest.opportunity == true end)
        try("Quest.choices", function() f.choices = tonumber(#c.Quest.choices) or 0 end)
    end
    return f
end
-- a text block of the scroll, or nil: only a field named in TEXT_BLOCKS, and only when its object is a TextBlock
function MK.block(c, field)
    if not MK.TEXT_BLOCKS[field] then return nil end
    if field == "caption" then
        -- the caption is a widget of its own; its text block is asked for only after the widget's class was checked
        local w = c[MK.CAPTION_FIELD]
        if not valid(w) then return nil end
        if not w:GetFullName():find("^" .. MK.CAPTION_CLASS .. " ") then return nil end
        local tb = w[MK.CAPTION_TEXT]
        if not valid(tb) then return nil end
        if not tb:GetFullName():find("^TextBlock ") then return nil end
        return tb
    end
    local b = c[field]
    if not valid(b) then return nil end
    if not b:GetFullName():find("^TextBlock ") then return nil end
    return b
end
-- the scroll's grid slot, or nil when it hangs in something else
function MK.slot(c)
    local s = c.Slot
    if not valid(s) then return nil end
    if not s:GetFullName():find("^GridSlot ") then return nil end
    return s
end
-- book: S.kinds.label (the kind's name) or S.kinds.label2 (the line of counts): scroll -> { field, old, wrote, vis }
function MK.setLabel(c, full, field, text, book)
    local MS = S.kinds
    local b = MK.block(c, field)
    if not b then MS.noBlock = (MS.noBlock or 0) + 1; return end
    local cur = b:GetText():ToString()
    local e = book[full]
    if cur ~= text then
        if e and e.wrote == text then MS.fights = (MS.fights or 0) + 1 end      -- ours was there and is gone: the game wrote its own again
        if not e then e = { field = field, old = cur }; book[full] = e end
        b:SetText(FText(text))
        e.wrote = text
        MS.labels = (MS.labels or 0) + 1
    elseif not e then
        e = { field = field, wrote = text }                                      -- (it says so already; what stood there before is not known)
        book[full] = e
    end
    if MK.LABEL_SHOW then
        local v = b:GetVisibility()
        if v == 1 or v == 2 then
            if e.vis == nil then e.vis = v end
            b:SetVisibility(3)                                                   -- shown (clicks go to the scroll)
        end
    end
end
function MK.unLabel(c, full, book)
    local e = book[full]
    if not e then return end
    book[full] = nil
    local b = MK.block(c, e.field)
    if not b then return end
    if e.old ~= nil and b:GetText():ToString() == e.wrote then b:SetText(FText(e.old)) end   -- (only our own text is taken back)
    if e.vis ~= nil then b:SetVisibility(e.vis) end
end
-- A scroll's row. The game keeps every waiting scroll in one cell of its grid, and that is left alone: a scroll in
-- row n of ours is shifted n steps down from the game's own place by its slot's Nudge (see "rows" above PROVEN).
-- MS.moved keeps the shift the game had on the slot (0 as seen), MS.rowAt the row we gave it.
function MK.shiftTo(s, y)
    local x = 0
    pcall(function() x = tonumber(s.Nudge.X) or 0 end)
    s:SetNudge({ X = x + 0.0, Y = y + 0.0 })
end
function MK.setRow(c, full, want)
    local MS = S.kinds
    local s = MK.slot(c)
    if not s then MS.noSlot = (MS.noSlot or 0) + 1; return end
    local cur = tonumber(s.Nudge.Y)
    if cur == nil then return end
    local base = MS.moved[full] or cur
    local y = base + want * MK.ROW_STEP
    if math.abs(cur - y) > 0.5 then
        if MS.rowAt[full] == want then MS.fights = (MS.fights or 0) + 1 end     -- we had put it there: the game moved it back
        if MS.moved[full] == nil then MS.moved[full] = cur end                  -- the game's own shift
        MK.shiftTo(s, y)
        MS.rowMoves = (MS.rowMoves or 0) + 1
    end
    MS.rowAt[full] = want
    if want == 0 then MS.moved[full], MS.rowAt[full] = nil, nil end              -- in the game's own place: nothing of ours is left
end
-- back to the game's own place
function MK.rowBack(c, full)
    local MS = S.kinds
    local base = MS.moved[full]
    MS.moved[full], MS.rowAt[full] = nil, nil
    if base == nil then return end
    local s = MK.slot(c)
    if not s then return end
    local cur = tonumber(s.Nudge.Y)
    if cur ~= nil and math.abs(cur - base) > 0.5 then MK.shiftTo(s, base) end
end
-- kept out of sight: deaf to clicks (HitTestInvisible, 3), so that an unseen scroll does not take a click meant for the map
function MK.setDeaf(c, full, on)
    local D = S.kinds.deaf
    local v = c:GetVisibility()
    if on then
        if v ~= 3 then
            if D[full] == nil then D[full] = v end
            c:SetVisibility(3)
        end
    elseif D[full] ~= nil then
        if v == 3 then c:SetVisibility(D[full]) end
        D[full] = nil
    end
end
-- every waiting scroll's kind, remembered by the scroll's name so that the reads are made once for each scroll.
-- While "read" is not proven the kind comes from the row name alone, which the tidy pass has read anyway.
function MK.count(live, names, fulls)
    local MS = S.kinds
    local read = PROVEN.read == true
    local cache, count = {}, {}
    for _, k in ipairs(MK.ORDER) do count[k] = 0 end
    for i = 1, #live do
        local full, name = fulls[i], names[i]
        local e = MS.cache[full]
        if not e or e.name ~= name or e.facts ~= read then
            local fresh = (e == nil)
            local kind, how = MK.kindOf(read and MK.facts(live[i], name) or { name = name })
            e = { kind = kind, name = name, facts = read }
            if how == "unknown" and fresh then MK.noteUnknown(name) end
        end
        cache[full] = e
        count[e.kind] = count[e.kind] + 1
    end
    MS.cache, MS.count = cache, count
end
-- the sorted pass: opacity and number as the tidy pass writes them, and the label, the row and the hiding on top
function MK.act(live, fulls, layout, hidden)
    local MS = S.kinds
    local kinds, on = {}, {}
    for i = 1, #live do kinds[i] = MS.cache[fulls[i]].kind; on[fulls[i]] = true end
    for _, book in ipairs({ MS.label, MS.label2, MS.moved, MS.rowAt, MS.deaf }) do      -- a scroll that is gone: forgotten
        for full in pairs(book) do if not on[full] then book[full] = nil end end
    end
    local plan, tot = MK.arrange(kinds, hidden, layout)
    local line = nil
    for i, c in ipairs(live) do
        local p, full = plan[i], fulls[i]
        local want = p.show and 1.0 or 0.0
        pcall(function() if math.abs((tonumber(c.RenderOpacity) or 1) - want) > 0.01 then c:SetRenderOpacity(want) end end)
        pcall(function()
            local num = c.numMsgs_txt
            if not valid(num) then return end
            if p.count then
                local text = tostring(p.count)
                if num:GetText():ToString() ~= text then num:SetText(FText(text)) end
                if num:GetVisibility() ~= 3 then num:SetVisibility(3) end        -- shown (clicks go to the scroll)
            elseif num:GetVisibility() ~= 1 then
                num:SetVisibility(1)
            end
        end)
        if p.label then pcall(MK.setLabel, c, full, MK.LABEL_BLOCK, T(MK.NAMES[p.label]), MS.label)
        elseif layout == "plain" and MS.label[full] then pcall(MK.unLabel, c, full, MS.label) end
        if p.breakdown then
            line = line or MK.breakdown(tot.count, tot.order)
            pcall(MK.setLabel, c, full, MK.BREAKDOWN_BLOCK, line, MS.label2)
        elseif MS.label2[full] then pcall(MK.unLabel, c, full, MS.label2) end
        if layout == "rows" then pcall(MK.setRow, c, full, p.row or 0)
        elseif MS.moved[full] ~= nil then pcall(MK.rowBack, c, full) end      -- (no rows in this layout: back where the game had put it)
        if p.deaf or MS.deaf[full] ~= nil then pcall(MK.setDeaf, c, full, p.deaf == true) end
    end
    return tot
end
-- everything the sorting changed on the waiting scrolls is put back (labels, rows, deafness); opacity and numbers
-- are the tidy pass's own and it sets them right after this
function MK.restore(live, fulls)
    local MS = S.kinds
    for i, c in ipairs(live) do
        local full = fulls[i]
        pcall(MK.unLabel, c, full, MS.label)
        pcall(MK.unLabel, c, full, MS.label2)
        if MS.moved[full] ~= nil then pcall(MK.rowBack, c, full) end
        pcall(MK.setDeaf, c, full, false)
    end
    MS.label, MS.label2, MS.moved, MS.rowAt, MS.deaf = {}, {}, {}, {}, {}
end
-- Called by the tidy pass with the scrolls that wait (bottom to top), their row names and their full names.
-- It always counts them by kind for the status: plain Lua on names the pass has read anyway, no call into the game.
-- It sorts, labels or hides only when that is proven and switched on; then it answers true and how many are on
-- show, and the tidy pass has nothing left to do. Otherwise it answers false and the tidy pass runs as it always did.
function MK.pass(live, names, fulls, tidy)
    local MS = S.kinds
    local ht = MS.hideTest                     -- (a manual hide test: that one scroll is left out, as a hidden kind would be)
    if ht then
        for i = #live, 1, -1 do
            if fulls[i] == ht.full then table.remove(live, i); table.remove(names, i); table.remove(fulls, i) end
        end
    end
    MK.count(live, names, fulls)
    MS.lastAt = os.time()
    local hidden = tidy and MK.hideSet() or nil
    local sort = tidy and SET.MESSAGE_KINDS == true and MK.ready()
    if MS.broken or not (sort or hidden) then
        if MS.acting or next(MS.label) or next(MS.label2) or next(MS.moved) or next(MS.deaf) then
            pcall(MK.restore, live, fulls)
            MS.last = "put back what the sorting had changed"
        else
            MS.last = "counted by kind; nothing written"
        end
        MS.acting, MS.kept = false, 0
        return false
    end
    local layout = sort and MK.LAYOUT or "plain"
    local ok, tot = pcall(MK.act, live, fulls, layout, hidden or {})
    if not ok then
        MS.errors, MS.lastError = (MS.errors or 0) + 1, tostring(tot)
        if MS.errors >= 3 then MS.broken = "the sorted pass failed three times: " .. tostring(tot) end
        return false
    end
    if (MS.fights or 0) >= MK.MAX_FIGHTS then MS.broken = "the game put its own text or row back " .. MS.fights .. " times" end
    MS.acting, MS.kept, MS.errors = true, tot.kept, 0
    MS.last = "sorted: layout " .. layout .. ", " .. tot.shown .. " on show, " .. tot.kept .. " kept out of sight"
    return true, tot.shown
end

local function tidyScrolls()
    local ui = FindFirstOf("MainUICPP_C")
    if not valid(ui) then return end
    local grid = ui.questMsg_Grid
    if not valid(grid) then return end
    local live, names, fulls = {}, {}, {}                         -- (names and fulls: for the kinds, MK.pass)
    local n = grid:GetChildrenCount()
    for i = 0, n - 1 do
        local c = grid:GetChildAt(i)
        -- A scroll already put away (collapsed, 1) needs nothing whatever it is: it is neither shown nor counted. The
        -- game keeps every finished one in the grid (79 of 81 in a year-5 town, 2026-12-01), and asking the events and
        -- companies about each, every tick, cost 17 of this feature's 20 ms a pass: so it is skipped before any question.
        local vis = valid(c) and c:GetVisibility() or 1
        local full = vis ~= 1 and c:GetFullName() or nil
        if full and full:find("^questMessageElaborate_C") then
            local stale, name = false, ""
            pcall(function()
                local q = c.Quest.Name:ToString()
                name = q
                if Bridge.eventScrollStale and Bridge.eventScrollStale(q) then stale = true end
                if Bridge.companiesScrollStale and Bridge.companiesScrollStale(q) then stale = true end   -- (a company's message that no longer waits)
            end)
            if stale and CONFIG.ENABLED then                      -- (switched off: every message is left as the game shows it)
                if vis ~= 1 then c:SetVisibility(1); S.scrollsPutAway = (S.scrollsPutAway or 0) + 1 end
            elseif vis ~= 1 and vis ~= 2 then
                live[#live + 1] = c
                names[#live], fulls[#live] = name, full
            end
        end
    end
    local tidy = CONFIG.ENABLED and CONFIG.TIDY_MESSAGE_SCROLLS
    -- The kinds (above): counted for the status on every pass. Sorted, labelled or kept out of sight only when that
    -- is proven in play and switched on; then the lines below have nothing left to do.
    local okKinds, sorted, shown = pcall(MK.pass, live, names, fulls, tidy)
    if okKinds and sorted then S.scrollsWaiting = shown or #live; return end
    if not okKinds then S.kinds.lastError = tostring(sorted) end       -- (it failed: said in the status, and the old pass runs)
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

-- ---- message kinds: the manual steps (popups_step { step = "...", go = true }), one a request
-- The live looks, in the order they should be made; each proves one thing. Without go = true a step touches nothing
-- and only says what it would do. A widget is never kept: a test remembers its scroll by full name and looks it up.
MK.STEPS = {
    { "scrolls", "READS ONLY. Every message scroll that is not put away: row name, letterForm, whether its letter has a sender, the texts of Title1, Message, sender and numMsgs_txt, visibility, opacity, grid row and column, and the kind it would get. Proves: read." },
    { "label_once", "Writes the kind's name on ONE text block of the top scroll (SetText; block = \"Title1\" | \"Message\" | \"sender\", show = true to also put a hidden block on show), keeps the old text, and looks again after 2 and 10 seconds. Proves: label." },
    { "label_undo", "Puts the old text (and visibility) back." },
    { "rows_once", "RUN IN PLAY 2026-12-13. Moves ONE scroll (the top one) one row down: its place in the grid stays, its slot's shift grows by one step (GridSlot:SetNudge), a line in the log first. Proves: rows (watch that it stands right beneath its own place, that a click still opens it, and run scrolls again to see whether the game moved it back)." },
    { "rows_undo", "GridSlot:SetNudge with the old shift." },
    { "rows_try", "For a watched run of the whole sorting before the rows are marked proven: on = true lets it use rows until the game is closed, on = false ends that (the next pass puts every scroll back). The step writes nothing to the game itself; the sorting still needs the setting MESSAGE_KINDS." },
    { "hide_once", "Makes ONE scroll (the top one) transparent and deaf to clicks (SetRenderOpacity(0), SetVisibility(3)); the tidy pass leaves it out of the count. Proves: hide (watch that the next scroll shows, and whether new messages still come)." },
    { "hide_undo", "Puts visibility and opacity back." },
}
function MK.grid()
    local ui = FindFirstOf("MainUICPP_C")
    if not valid(ui) then return nil end
    local grid = ui.questMsg_Grid
    return valid(grid) and grid or nil
end
-- the scrolls that are not put away, bottom to top: { c, full, vis, name }; and how many children are put away
function MK.scrolls()
    local grid = MK.grid()
    if not grid then return nil end
    local list, away = {}, 0
    local n = grid:GetChildrenCount()
    for i = 0, n - 1 do
        local c = grid:GetChildAt(i)
        local vis = valid(c) and c:GetVisibility() or 1
        if vis == 1 then
            away = away + 1                    -- (skipped before any question, as the tidy pass does)
        else
            local full = c:GetFullName()
            if full:find("^questMessageElaborate_C") then
                local name = ""
                pcall(function() name = c.Quest.Name:ToString() end)
                list[#list + 1] = { c = c, full = full, vis = vis, name = name }
            end
        end
    end
    return list, away
end
-- a scroll of the grid by its full name, put away or not
function MK.find(full)
    local grid = MK.grid()
    if not grid then return nil end
    local n = grid:GetChildrenCount()
    for i = 0, n - 1 do
        local c = grid:GetChildAt(i)
        if valid(c) and c:GetFullName() == full then return c end
    end
    return nil
end
-- the scroll a step acts on: number `index` of the "scrolls" list, else the top one that is on show
function MK.target(list, index)
    if index ~= nil then return list[math.floor(tonumber(index) or 0)] end
    for i = #list, 1, -1 do if list[i].vis ~= 2 then return list[i] end end
    return nil
end
function MK.short(full) return tostring(full):match("[^.:]+$") or tostring(full) end
function MK.note(step, text)
    S.kinds.lastStep = step .. ": " .. text
    S.kinds.lastStepAt = os.time()
    Bridge.log("popups: " .. step .. ": " .. text)                 -- the mod's own log file; nothing the player sees
end

function MK.stepScrolls(go)
    if not go then
        return { ok = true, would = "read, of every scroll in MainUICPP_C.questMsg_Grid that is not put away (at most 12 in full): Quest.Name, Quest.letterForm, "
            .. "Quest.opportunity, the number of Quest.choices, whether Letter.sender is there, the number of Letter.paras, RenderOpacity, GetVisibility, "
            .. "its Slot's class, row and column, and class, text and visibility of Title1, Message, sender and numMsgs_txt, and the caption's text "
            .. "(contractAvailable_txt.TextBlock_16). Reads only; no paragraph of a letter is read.", note = "add go = true to read" }
    end
    local list, away = MK.scrolls()
    if not list then return { ok = false, error = "the main screen's message grid was not found (MainUICPP_C.questMsg_Grid): is a game running?" } end
    local MS = S.kinds
    MS.seen = {}
    local out, per = {}, {}
    for _, k in ipairs(MK.ORDER) do per[k] = 0 end
    for i, e in ipairs(list) do
        local c, failed = e.c, {}
        local f = MK.facts(c, e.name, failed, true)
        local kind, how = MK.kindOf(f)
        MS.seen[e.full] = kind
        per[kind] = per[kind] + 1
        if #out < 12 then
            local row = { index = i, widget = MK.short(e.full), rowName = e.name, kind = kind, kindName = MK.NAMES[kind], foundBy = how,
                letterForm = f.letterForm, opportunity = f.opportunity, choices = f.choices, letterHasSender = f.hasSender,
                letterParagraphs = f.paras, visibility = e.vis, texts = {} }
            if not pcall(function() row.opacity = tonumber(c.RenderOpacity) end) then failed[#failed + 1] = "RenderOpacity" end
            if not pcall(function()
                local s = c.Slot
                if not valid(s) then row.slot = "none"; return end
                row.slot = s:GetFullName():match("^(%S+)")
                if row.slot == "GridSlot" then row.gridRow, row.gridColumn, row.shift = tonumber(s.row), tonumber(s.column), tonumber(s.Nudge.Y) end
            end) then failed[#failed + 1] = "Slot" end
            for _, field in ipairs({ "Title1", "Message", "sender", "numMsgs_txt" }) do
                local t = {}
                if not pcall(function()
                    local b = c[field]
                    if not valid(b) then t.found = false; return end
                    t.class = b:GetFullName():match("^(%S+)")
                    if t.class ~= "TextBlock" then return end           -- (not a text block: nothing more is asked of it)
                    t.text = b:GetText():ToString()
                    t.visibility = b:GetVisibility()
                end) then failed[#failed + 1] = field end
                row.texts[field] = t
            end
            local cap = {}                                              -- the caption ("A New Message"), a widget of its own
            if not pcall(function()
                local w = c.contractAvailable_txt
                if not valid(w) then cap.found = false; return end
                cap.class = w:GetFullName():match("^(%S+)")
                if cap.class ~= "localizedTextBox_C" then return end
                cap.visibility = w:GetVisibility()
                local b = w.TextBlock_16
                if valid(b) and b:GetFullName():find("^TextBlock ") then cap.text = b:GetText():ToString() end
            end) then failed[#failed + 1] = "contractAvailable_txt" end
            row.texts.caption = cap
            if #failed > 0 then row.failed = failed end
            out[#out + 1] = row
        end
    end
    MK.note("scrolls", #list .. " read")
    return { ok = true, waiting = #list, putAway = away, perKind = per, scrolls = out,
        visibilityMeans = "0 visible, 1 collapsed, 2 hidden, 3 seen but deaf to clicks, 4 seen, itself deaf to clicks",
        note = "index 1 is the lowest; the last one is drawn on top. A read named in `failed` gave nothing." }
end

function MK.labelLook(id, seconds)
    local t = S.kinds.labelTest
    if not t or t.id ~= id then return end
    local look = { }
    pcall(function()
        local c = MK.find(t.full)
        if not c then look.gone = true; return end
        local b = MK.block(c, t.block)
        if not b then look.gone = true; return end
        look.text = b:GetText():ToString()
        look.visibility = b:GetVisibility()
        look.stayed = (look.text == t.wrote)
    end)
    t["after" .. seconds .. "s"] = look
    MK.note("label_once", "after " .. seconds .. " s: " .. (look.gone and "the scroll is gone" or (look.stayed and "our text is still there" or ("the game wrote: " .. tostring(look.text)))))
end
function MK.stepLabel(args)
    local MS = S.kinds
    local field = args.block ~= nil and tostring(args.block) or MK.LABEL_BLOCK
    if args.go ~= true then
        return { ok = true, would = "SetText(the kind's name) on the text block " .. field .. " of the top scroll"
            .. (args.show == true and ", and SetVisibility(3) on that block if it is collapsed or hidden" or "")
            .. "; the old text is kept for label_undo; two looks, 2 and 10 seconds later, say whether the game wrote its own text back",
            blocks = { "caption", "Title1", "Message", "sender" }, test = MS.labelTest, note = "add go = true to do it" }
    end
    if MS.labelTest then return { ok = false, error = "a label test is still on: label_undo first", test = MS.labelTest } end
    if not MK.TEXT_BLOCKS[field] then return { ok = false, error = "no such text block: " .. field .. " (caption, Title1, Message or sender)" } end
    local list = MK.scrolls()
    if not list then return { ok = false, error = "the main screen's message grid was not found: is a game running?" } end
    local e = MK.target(list, args.index)
    if not e then return { ok = false, error = "no message scroll waits" .. (args.index ~= nil and " at that index" or "") } end
    local c = e.c
    local b = MK.block(c, field)
    if not b then return { ok = false, error = "the scroll has no text block " .. field .. " (the field is empty, or holds something that is not a TextBlock)" } end
    local kind = MS.seen[e.full] or MK.kindOf({ name = e.name })    -- (the kind the scrolls step found; else by the row name alone)
    local text = T(MK.NAMES[kind])
    local old, oldVis = b:GetText():ToString(), b:GetVisibility()
    MK.note("label_once", "about to call SetText(\"" .. text .. "\") on " .. field .. " of " .. MK.short(e.full) .. " (it says \"" .. tostring(old) .. "\", visibility " .. tostring(oldVis) .. ")")
    b:SetText(FText(text))
    local shown = false
    if args.show == true and (oldVis == 1 or oldVis == 2) then b:SetVisibility(3); shown = true end
    MS.testId = (MS.testId or 0) + 1
    local id = MS.testId
    MS.labelTest = { id = id, full = e.full, scroll = MK.short(e.full), rowName = e.name, kind = kind, block = field, old = old, oldVisibility = oldVis,
        wrote = text, madeVisible = shown, at = os.time() }
    Bridge.after(2000, function() MK.labelLook(id, 2) end)
    Bridge.after(10000, function() MK.labelLook(id, 10) end)
    local back = nil
    pcall(function() back = b:GetText():ToString() end)
    return { ok = true, test = MS.labelTest, readBack = back,
        note = "look at the scroll now. popups_status (messageKinds.labelTest) holds the looks after 2 and 10 seconds; label_undo puts the old text back" }
end
function MK.stepLabelUndo(args)
    local MS = S.kinds
    local t = MS.labelTest
    if args.go ~= true then
        return { ok = true, would = t and ("SetText(\"" .. tostring(t.old) .. "\") on " .. t.block .. " of " .. t.scroll .. (t.madeVisible and ", and its old visibility" or ""))
            or "nothing: no label test is on", test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no label test is on" } end
    local c = MK.find(t.full)
    local b = c and MK.block(c, t.block) or nil
    if not b then
        MS.labelTest, MS.labelTestBefore = nil, t
        MK.note("label_undo", "the scroll is gone; nothing to put back")
        return { ok = true, note = "the scroll is gone; nothing to put back", test = t }
    end
    MK.note("label_undo", "about to call SetText(\"" .. tostring(t.old) .. "\") on " .. t.block .. " of " .. t.scroll)
    b:SetText(FText(t.old))
    if t.madeVisible then b:SetVisibility(t.oldVisibility) end
    MS.labelTest, MS.labelTestBefore = nil, t
    return { ok = true, putBack = t.old, test = t }
end

function MK.stepRows(args)
    local MS = S.kinds
    if args.go ~= true then
        return { ok = true, would = "GridSlot:SetNudge(Y + " .. MK.ROW_STEP .. ") on the Slot of the top scroll (its class is checked first); a line goes to the log before the call; rows_undo calls SetNudge with the old shift",
            why = "the grid's own rows are no use: a row is as high as its tallest scroll and an empty row has no height, so a row's place depends on the rows above it; the shift moves a scroll by exactly what is asked",
            test = MS.rowTest, note = "add go = true to do it" }
    end
    if MS.rowTest then return { ok = false, error = "a row test is still on: rows_undo first", test = MS.rowTest } end
    local list = MK.scrolls()
    if not list then return { ok = false, error = "the main screen's message grid was not found: is a game running?" } end
    local e = MK.target(list, args.index)
    if not e then return { ok = false, error = "no message scroll waits" .. (args.index ~= nil and " at that index" or "") } end
    local s = MK.slot(e.c)
    if not s then return { ok = false, error = "the scroll's Slot is not a GridSlot (the scrolls step names what it is)" } end
    local row, column, y = tonumber(s.row), tonumber(s.column), tonumber(s.Nudge.Y)
    if y == nil then return { ok = false, error = "the slot's shift could not be read" } end
    local to = y + MK.ROW_STEP
    MK.note("rows_once", "about to call GridSlot:SetNudge(Y = " .. to .. ") on the slot of " .. MK.short(e.full) .. " (shift " .. y .. ", grid row " .. tostring(row) .. ", column " .. tostring(column) .. ")")
    MK.shiftTo(s, to)
    MS.rowTest = { full = e.full, scroll = MK.short(e.full), rowName = e.name, from = y, to = to, gridRow = row, column = column, at = os.time() }
    local back = nil
    pcall(function() back = tonumber(s.Nudge.Y) end)
    return { ok = true, test = MS.rowTest, readBack = back,
        note = "watch: does the scroll stand right beneath its own place, does a click still open it, and (scrolls again) is its shift still there. rows_undo puts it back" }
end
function MK.stepRowsUndo(args)
    local MS = S.kinds
    local t = MS.rowTest
    if args.go ~= true then
        return { ok = true, would = t and ("GridSlot:SetNudge(Y = " .. t.from .. ") on the slot of " .. t.scroll) or "nothing: no row test is on", test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no row test is on" } end
    local c = MK.find(t.full)
    local s = c and MK.slot(c) or nil
    if not s then
        MS.rowTest, MS.rowTestBefore = nil, t
        MK.note("rows_undo", "the scroll is gone; nothing to put back")
        return { ok = true, note = "the scroll is gone; nothing to put back", test = t }
    end
    MK.note("rows_undo", "about to call GridSlot:SetNudge(Y = " .. t.from .. ") on the slot of " .. t.scroll)
    MK.shiftTo(s, t.from)
    MS.rowTest, MS.rowTestBefore = nil, t
    local back = nil
    pcall(function() back = tonumber(s.Nudge.Y) end)
    return { ok = true, readBack = back, test = t }
end

function MK.stepHide(args)
    local MS = S.kinds
    if args.go ~= true then
        return { ok = true, would = "SetRenderOpacity(0) and SetVisibility(3) on the top scroll; the tidy pass then leaves it out of the count and shows the next one; hide_undo puts both back",
            risk = "the game still counts it as a message on show: its own standing quests wait meanwhile, and a message with days to answer lapses unread",
            test = MS.hideTest, note = "add go = true to do it" }
    end
    if MS.hideTest then return { ok = false, error = "a hide test is still on: hide_undo first", test = MS.hideTest } end
    local list = MK.scrolls()
    if not list then return { ok = false, error = "the main screen's message grid was not found: is a game running?" } end
    local e = MK.target(list, args.index)
    if not e then return { ok = false, error = "no message scroll waits" .. (args.index ~= nil and " at that index" or "") } end
    local c = e.c
    local opacity = tonumber(c.RenderOpacity) or 1
    MK.note("hide_once", "about to call SetRenderOpacity(0) and SetVisibility(3) on " .. MK.short(e.full) .. " (opacity " .. tostring(opacity) .. ", visibility " .. tostring(e.vis) .. ")")
    c:SetRenderOpacity(0.0)
    c:SetVisibility(3)
    MS.hideTest = { full = e.full, scroll = MK.short(e.full), rowName = e.name, opacity = opacity, visibility = e.vis, at = os.time() }
    return { ok = true, test = MS.hideTest,
        note = "watch: the next scroll shows within 3 seconds with a count one less; no click lands where the scroll was; do new messages of the game still come. hide_undo puts it back" }
end
function MK.stepHideUndo(args)
    local MS = S.kinds
    local t = MS.hideTest
    if args.go ~= true then
        return { ok = true, would = t and ("SetVisibility(" .. tostring(t.visibility) .. ") and SetRenderOpacity(" .. tostring(t.opacity) .. ") on " .. t.scroll) or "nothing: no hide test is on",
            test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no hide test is on" } end
    local c = MK.find(t.full)
    if not c then
        MS.hideTest, MS.hideTestBefore = nil, t
        MK.note("hide_undo", "the scroll is gone; nothing to put back")
        return { ok = true, note = "the scroll is gone; nothing to put back", test = t }
    end
    MK.note("hide_undo", "about to call SetVisibility(" .. tostring(t.visibility) .. ") and SetRenderOpacity(" .. tostring(t.opacity) .. ") on " .. t.scroll)
    if c:GetVisibility() == 3 then c:SetVisibility(t.visibility) end      -- (put away by the game meanwhile: left put away)
    c:SetRenderOpacity(t.opacity)
    MS.hideTest, MS.hideTestBefore = nil, t
    return { ok = true, test = t }
end

-- popups_step {}: the list. popups_step { step = "scrolls" }: what it would do. With go = true: it does it.
function MK.step(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(MK.STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = { read = PROVEN.read, label = PROVEN.label, rows = PROVEN.rows, hide = PROVEN.hide },
            note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    if step == "scrolls" then return MK.stepScrolls(args.go == true) end
    if step == "label_once" then return MK.stepLabel(args) end
    if step == "label_undo" then return MK.stepLabelUndo(args) end
    if step == "rows_once" then return MK.stepRows(args) end
    if step == "rows_undo" then return MK.stepRowsUndo(args) end
    if step == "rows_try" then
        local now = S.kinds.tryRows == true
        if args.go ~= true then
            return { ok = true, tryRows = now, would = "set the watched run of the rows " .. (args.on == true and "on" or "off") .. " (it is " .. (now and "on" or "off") .. "); nothing is written to the game by this step",
                note = "add go = true to do it" }
        end
        S.kinds.tryRows = (args.on == true) or nil
        MK.note("rows_try", "the watched run of the rows is " .. (S.kinds.tryRows and "on (until the game is closed)" or "off"))
        return { ok = true, tryRows = S.kinds.tryRows == true, setting = SET.MESSAGE_KINDS == true, ready = MK.ready(),
            note = S.kinds.tryRows and (SET.MESSAGE_KINDS == true and "the sorting runs from the next pass" or "the setting MESSAGE_KINDS is still off: nothing is sorted until it is on")
                or "off: the next pass puts every scroll back" }
    end
    if step == "hide_once" then return MK.stepHide(args) end
    if step == "hide_undo" then return MK.stepHideUndo(args) end
    return { ok = false, error = "no step " .. tostring(step) }
end

-- for popups_status: the kinds waiting, the rows nobody has placed yet, what is proven, what ran last
function MK.status()
    local MS = S.kinds
    local waiting, unknown, keep, notProven = {}, {}, {}, {}
    for _, k in ipairs(MK.ORDER) do waiting[k] = (MS.count and MS.count[k]) or 0 end
    for name, n in pairs(MS.unknown) do unknown[#unknown + 1] = name .. " x" .. n end
    table.sort(unknown)
    for _, k in ipairs(MK.CAN_HIDE) do if SET["HIDE_" .. string.upper(k)] == true then keep[#keep + 1] = k end end
    for _, k in ipairs({ "read", "label", "rows", "hide" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local why = "it runs"
    if MS.acting ~= true then
        if MS.broken then why = "stopped for this run: " .. tostring(MS.broken)
        elseif not (CONFIG.ENABLED and CONFIG.TIDY_MESSAGE_SCROLLS) then why = "the tidy scrolls are switched off"
        elseif SET.MESSAGE_KINDS ~= true then why = "the setting MESSAGE_KINDS is off"
        elseif not MK.ready() then why = "not proven in play yet: " .. table.concat(notProven, ", ")
        else why = "no pass has run yet" end
    end
    return {
        setting = SET.MESSAGE_KINDS == true, layout = MK.LAYOUT, labelOn = MK.LABEL_BLOCK, breakdownOn = MK.BREAKDOWN_BLOCK,
        proven = { read = PROVEN.read, label = PROVEN.label, rows = PROVEN.rows, hide = PROVEN.hide },
        actsByItself = MS.acting == true, why = why, tryRows = MS.tryRows == true,
        waiting = waiting, kindsFrom = PROVEN.read == true and "the row name, the letter form and the letter" or "the row name only (the other reads are not proven)",
        keepOutOfSight = keep, keptOutOfSight = MS.kept or 0, unknownRows = unknown,
        lastPass = MS.last or "none yet", lastPassSecondsAgo = MS.lastAt and (os.time() - MS.lastAt) or -1,
        lastStep = MS.lastStep or "none", labelTest = MS.labelTest or MS.labelTestBefore or "none", rowTest = MS.rowTest or MS.rowTestBefore or "none",
        hideTest = MS.hideTest or MS.hideTestBefore or "none",
        labelsWritten = MS.labels or 0, rowMoves = MS.rowMoves or 0, putBackByTheGame = MS.fights or 0,
        failures = MS.errors or 0, lastError = MS.lastError or "none",
    }
end
if Bridge.TESTKIT then S.test = { MK = MK, PROVEN = PROVEN, tidy = tidyScrolls } end   -- (for the desk tests of tools\testkit: seen only there)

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
        messageKinds = MK.status(),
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
-- Everything above is the module mod_popups.lua as it was until 2026-12-01 (since 2026-12-13 with the message kinds
-- added: the parts marked "message kinds"). This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.popups stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "popups"
return {
    name = PLUGIN_FEATURE,
    title = "Tidier messages",
    version = "2.1.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "The empty 'Royal Tax increased' box gets its words and the new amount and comes less often, and a pile of message scrolls becomes one scroll with a count.",
    author = "Domesday",

    -- The message kinds' own rows on the game's Settings > Mods tab (PLUGINS.md, "A setting's row in the game"). The
    -- older settings of this feature (CONFIG at the top) keep their hand-written rows in the platform's list.
    -- A row stays out of the game (hide: the editor still shows it) until what it switches is proven in play: a
    -- switch that does nothing is not shown to the player.
    settings = {
        MESSAGE_KINDS = { type = "bool", default = false, order = 1, since = "2.1.0", hide = not MK.ready(),
            label = "Sort messages by kind",
            text = "On: the message scrolls say what kind of message waits (a letter, a village matter, a travelling company, raiders and war, an objective), with a count for each kind. Off: one scroll with the count of all." },
        HIDE_LETTER = { type = "bool", default = false, order = 2, since = "2.1.0", hide = not MK.canHide(),
            group = "Kinds kept out of sight", label = "Keep letters out of sight",
            text = "On: no scroll is shown for a letter. The letter still waits unread, and one that asks for an answer can lapse." },
        HIDE_VILLAGE = { type = "bool", default = false, order = 3, since = "2.1.0", hide = not MK.canHide(),
            group = "Kinds kept out of sight", label = "Keep village matters out of sight",
            text = "On: no scroll is shown for a village matter. It still waits, and lapses unanswered when its days run out." },
        HIDE_COMPANY = { type = "bool", default = false, order = 4, since = "2.1.0", hide = not MK.canHide(),
            group = "Kinds kept out of sight", label = "Keep travelling companies out of sight",
            text = "On: no scroll is shown for a travelling company's message. It still waits, and silence settles it when its days run out." },
        HIDE_WAR = { type = "bool", default = false, order = 5, since = "2.1.0", hide = not MK.canHide(),
            group = "Kinds kept out of sight", label = "Keep raiders and war out of sight",
            text = "On: no scroll is shown for raiders or the spoils of war. The message still waits, and its time can run out while you do not see it." },
        HIDE_GOAL = { type = "bool", default = false, order = 6, since = "2.1.0", hide = not MK.canHide(),
            group = "Kinds kept out of sight", label = "Keep objectives out of sight",
            text = "On: no scroll is shown for a new objective. It still waits, and other messages of the game may wait behind it." },
    },

    start = function(api)
        SET = api.settings or {}
        S.kinds.broken, S.kinds.fights, S.kinds.errors = nil, 0, 0      -- (a restart is a fresh try for the sorting)
        api.command("step", function(args)                                -- popups_step: the message kinds' manual steps
            local ok, r = pcall(MK.step, args)
            if ok then return r end
            return { ok = false, error = tostring(r) }
        end)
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
            -- exactly that; with it the message kinds put back their labels, rows and hidden scrolls, and a manual
            -- test that is still on is undone first)
            local P = Bridge.G and Bridge.G.plug
            if type(P) == "table" and type(P.off) == "table" and P.off[PLUGIN_FEATURE] then
                if S.kinds.labelTest then pcall(MK.stepLabelUndo, { go = true }) end
                if S.kinds.rowTest then pcall(MK.stepRowsUndo, { go = true }) end
                if S.kinds.hideTest then pcall(MK.stepHideUndo, { go = true }) end
                local was = CONFIG.TIDY_MESSAGE_SCROLLS
                CONFIG.TIDY_MESSAGE_SCROLLS = false
                pcall(tidyScrolls)
                CONFIG.TIDY_MESSAGE_SCROLLS = was
            end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}