-- Marks on building labels (house_marks): a Domesday plugin.
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part that touches the game is switched by
-- PROVEN below; while a switch is false the part runs only from a manual step (house_marks_step, one step a request).
--
-- WHAT IT IS FOR. While the player holds TAB the game shows a label over each building. The owner wants things said
-- on the game's own panels and labels, not in messages. So a label may carry a word or two of ours under the game's
-- own content: "On fire", "Paused", "Journeyman". At most two on a label, in the label's own font and colour, one
-- text block of our own; the game's own texts and pictures on the label are never written to.
--
-- WHAT THE GAME'S LABEL SAYS ALREADY (so it is NOT built here). Read from the names of the label's own update
-- function in the loader's object listing of 0.8.117 (UE4SS_ObjectDump.txt, BuildingFloater_C:updateContents), not
-- seen in play:
--   * a house's wants: the label has pictures req_food, req_fuel, req_water, req_clothes, req_church, req_fun and
--     asks the house for GetMissingSupplyCategories and GetSupplyCategoriesTriggeringApprovalLoss. A house with no
--     fuel or no food is the game's own mark.
--   * a workplace's families: it asks getMaxWorkerFamilies and formats two whole numbers into counter_txt. "No
--     workers" would repeat that counter.
--   * also its own: living space, oxen, the harvest ready on a field, building progress, "an upgrade is possible".
-- The step "look" reads what a label shows beside what the building says, so this can be checked in play.
--
-- THE FIRST MARKS (reads this plugin makes itself, each of a kind another plugin already makes in play):
--   fire     building.onFire                      weather\plugin.lua: its survey of the player's buildings, and its
--                                                 shelter and fire watch
--   paused   building.sleep                       weather\plugin.lua (survey), stewardship\plugin.lua
--   skill    the service expertise.workplaceRank  answered by workshop_expertise; asked in play by stewardship and
--                                                 the villager card. Shown from apprentice up, where people work
--   damaged  building.Data.hp under Data.maxHp    A NEW READ (no plugin reads hp): behind PROVEN.hp, read only by the
--                                                 step "look" until then
-- and with them: Data.bType, Data.constructed, ownerPawn, K2_GetActorLocation (weather's survey, the warehouse).
-- Only the player's own buildings are marked. A lord's building gets nothing: this plugin gives the player no gain
-- to share, only words about what is his.
--
-- A SERVICE FOR OTHER PLUGINS ("plugin X says building B carries mark M until day D"):
--   api.ask("house_marks.mark", { plugin = "weather", building = b, mark = "Storm damage", untilDay = 412 })
--       building: the building itself (nothing of it is kept), or its id as the bus gives it ("18@12,-34": type@x,y
--       in metres), or "12,-34", or { x = 12, y = -34 }. mark: a word or two in the player's language (the asker
--       translates it; more than 24 letters are cut). untilDay: the last game day it shows (daysTotal; never more than
--       60 days ahead). Optional: key (your own name for it: asking again with the same key replaces it; without one
--       the text is the key), priority 0 to 9 (5 without one; the higher is shown first).
--       Answers true and { plugin, place, mark, untilDay, key, shown }, or false and why. It never raises an error.
--   api.ask("house_marks.unmark", { plugin = "weather", building = b, key = ... })   building and key may be left out
--   api.ask("house_marks.marks")                                                     the list, plain values
-- A mark is a record in memory, kept by the building's place: it stays through an upgrade, goes when the building
-- goes (the bus's building.gone), when its day has passed, and AFTER A LOAD (say it again then). The service keeps
-- records whether or not the labels are proven; `shown` in its answer says whether anything is drawn today.
--
-- HOW (FamilyOverlay showed the door; knowledge\techniques\widgets-on-building-floaters.md). Ours differs in every
-- point that page lists under "what to do differently":
--   * THE HOOK on the main screen's Blueprint function ShouldBuildingFloaterBeDisplayed(Floater, building) does no
--     work. It counts its calls and, only while somebody listens, puts the two objects into a short list: 64 labels
--     between two frames at most; the calls before and after them only count. It reads nothing of the game, makes no
--     widget, searches no object, and returns nothing (the game's own answer stands).
--   * THE PASS runs on the game thread from the core's frame service. Every frame it takes the hook's list (64
--     labels at most); for most it only compares two addresses with what it knows. Real work (reads of a building, a
--     widget made or changed) is done for at most 4 labels a frame, and the skill of at most one building is asked a
--     frame. It then tells the hook where in the game's round of questions to start noting next, so that every
--     label comes up in its turn however many buildings there are.
--   * TAB is read from the player's pawn (b_tab_pressed), which is found once and kept; it is looked for again only
--     when it is gone, every 3 seconds at most. No object search runs on a frame.
--   * A LABEL IS USED AGAIN FOR OTHER BUILDINGS. So nothing is remembered about a label but numbers: the address of
--     the label, the address of the building the hook handed over with it, the building's id (type and place), the
--     text written, and when. A label is looked at afresh when the hook hands it over with another building, and
--     every 2 seconds regardless (an address can be given to a new building). At each fresh look the building is
--     read from the label's own field (label.building), never taken from memory, and our text is found again as the
--     canvas's one plain TextBlock child that is not one of the label's own four texts. The label's object is kept
--     for one hold of TAB only, to take the marks away at the release; before that use it is checked (valid, a
--     BuildingFloater_C, still at the same address).
--   * MARKS GO: when TAB is released (ours are collapsed, a few a frame); when the building is gone (its label goes,
--     and a mark asked through the service is dropped); when the plugin stops or is switched off (collapsed at
--     once); after a load (everything kept is dropped untouched: those widgets died with the old world). A widget of
--     ours is collapsed, never removed from a panel the game owns.
--
-- NEW KINDS OF GAME CALL IN THIS FILE, each behind its switch:
--   tab    the read of PawnCPP.b_tab_pressed
--   hook   RegisterHook on MainUICPP_C:ShouldBuildingFloaterBeDisplayed. NOT KNOWN: whether a hook on this Blueprint
--          function fires on our loader at all, and how often the game calls it (for every label on every frame?).
--          The pass never takes the hook away again; switched off it only counts. (The step unhook_once can take
--          it away with UnregisterHook, a call this pack has never made: for the case that it costs frames.)
--   mark   reads of a label (building, CanvasPanel_0, buildingNameTxt, the slot of the canvas's own child), a
--          TextBlock made with the label as its owner (the recipe of game_texts' Yield line), the canvas's AddChild,
--          and on the new slot SetAutoSize(true) (new) and SetLayout (as the Mods page does on the menu's canvas)
--   run    the whole pass by itself, watched (the step "try")
--   hp     the read of Data.hp and Data.maxHp
-- NEVER used here: LoadAsset, FindAllOf or FindFirstOf on a frame, a delegate, a timer thread, a key bind, GetOuter,
-- a walk of a widget class's design tree, a write to any text or widget of the game's own, a popup or a message.
--
-- Commands: house_marks_status, house_marks_step (the watched tests, in order: tab, hook_once, listen, look,
-- mark_once, unmark_once, try; and unhook_once, only if the hook proves too dear).

Bridge.G.house_marks = Bridge.G.house_marks or {}
local S = Bridge.G.house_marks
S.calls, S.noted = S.calls or 0, S.noted or 0       -- the hook: its calls, and how many labels it noted
S.qf, S.qb = S.qf or {}, S.qb or {}                 -- the hook's list: labels and the buildings handed over with them
S.n, S.cap, S.skip = S.n or 0, S.cap or 0, S.skip or 0    -- how many it holds, how many it may hold, how many calls it lets pass first
S.live = type(S.live) == "table" and S.live or {}   -- this hold of TAB: [label address] = { f, hb, id, text, at }
S.marks = type(S.marks) == "table" and S.marks or {}    -- the service: [place] = { [plugin|key] = mark }
S.skill = type(S.skill) == "table" and S.skill or {}    -- [place] = { type, rank, people, trade, at }
S.stats = type(S.stats) == "table" and S.stats or { made = 0, written = 0, collapsed = 0, looked = 0, holds = 0 }

local API = nil
-- Set a switch to true only after its step has passed with the owner watching (the order and what to watch for are
-- in STEPS below and in house_marks_status). With every switch false this plugin registers no hook, no timer and no
-- frame handler and reads nothing of the game: it answers its commands and keeps the service's records.
-- WHEN tab, hook, mark AND run ARE ALL TRUE: take the last sentence off `about` at the foot of this file.
local PROVEN = { tab = false, hook = false, mark = false, run = false, hp = false,
    -- (2026-12-13, SEEN IN PLAY: the step mark_once put its text on the label's CANVAS, and it stood BESIDE the
    -- label, without a dark plate behind it, half covered by neighbouring labels. So the canvas is the wrong box.
    -- "under" is the new place, WRITTEN AT THE DESK AND NEVER RUN: our text goes into the box the label's own name
    -- stands in (the nearest VerticalBox above buildingNameTxt, found on the live label with GetParent: the header
    -- names no such box), as its last child, centred; where the name's dark plate belongs to the name's own row
    -- alone, a Border of our own wears a copy of that plate. See W.under below.
    -- The step: house_marks_step { step = "mark_once", go = true } (it takes this place by itself; where = "canvas"
    -- is the old one), undone by unmark_once. BEFORE under MAY BE SET, SEEN with TAB held: the test words stand
    -- directly UNDER the building's name, centred on it, on a dark plate like the name's own, in the name's
    -- lettering; the label's own name, counter and pictures stand where they stood; a neighbouring label covers our
    -- words no more than it covers the name; after unmark_once the label is as it was (no empty plate, no gap).
    -- With under false the pass (once mark and run are true) would still use the canvas: so set mark only together
    -- with under, or after the canvas place has been made right by hand (x, y, ax, ay).)
    under = false }
local CFG = {
    LIST = 512,            -- labels the hook notes at most while a step listens by hand
    SCAN = 64,             -- labels the hook notes between two frames, and the pass looks at in one
    PER_TICK = 4,          -- labels given real work in one frame
    SKILL_PER_TICK = 1,    -- buildings whose skill is asked in one frame
    REFRESH_S = 2,         -- a label is looked at afresh after this many seconds
    SKILL_S = 20,          -- a building's skill is asked again after this many seconds
    MIN_RANK = 1,          -- the skill mark from this rank up (1 apprentice ... 4 master; 0 would mark every novice)
    MAX_ON_LABEL = 2,      -- marks on one label
    MAX_CHARS = 24,        -- letters of a mark asked through the service
    SEP = "  \194\183  ",  -- between two marks: two spaces, a middle dot, two spaces (as game_texts' Yield line)
    GAP = 2,               -- our text stands this far under the game's own content of the label
    CHAIN = 6,             -- boxes looked at above the label's name when the place under it is searched
    PLATE_PAD = { Left = 8.0, Top = 1.0, Right = 8.0, Bottom = 2.0 },   -- our words inside a plate of our own
    HURT_UNDER = 0.98,     -- "damaged": hp under this share of maxHp
    SERVICE_MAX = 300, SERVICE_PER_PLACE = 4, SERVICE_MAX_DAYS = 60,
    MAX_ERRORS = 5,        -- failures in a row after which the pass stops for this run of the plugin
    STOP_MAX = 600,        -- labels put right at once when the plugin stops
    SHOWN = 3, COLLAPSED = 1,      -- ESlateVisibility: HitTestInvisible (seen, takes no click), Collapsed
}
local HOOK = "/Game/UI/HUD/MainUICPP.MainUICPP_C:ShouldBuildingFloaterBeDisplayed"
local LABEL_CLASS = "BuildingFloater_C"            -- /Game/UI/HUD/buildingFloater.BuildingFloater_C
local BUILDING = "/Script/ManorLords.SMBuildingMaster"
local PAWN = "/Script/ManorLords.PawnCPP"
local TEXT_CLASS = "/Script/UMG.TextBlock"
local GAME_TEXTS = { "buildingNameTxt", "counter_txt", "animal_counter_txt", "lvTxt" }    -- the label's own four texts

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function fail(text) S.lastError = os.date("%H:%M:%S") .. " " .. tostring(text) end
-- a text in the player's language (plugins\house_marks\lang\<lang>.lua, when there is one; a word another plugin's
-- file holds is found too); English with the {names} filled without the layer
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "house_marks"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
-- the words a label may carry: each a T("...") of its own, so that the translation tools find them in this file.
-- (The four ranks are Worker experience's own words for them; its language files have them already.)
local WORDS = {
    fire = function() return T("On fire") end,
    paused = function() return T("Paused") end,
    hurt = function() return T("Damaged") end,
    rank = function(r)
        if r == 1 then return T("Apprentice") end
        if r == 2 then return T("Journeyman") end
        if r == 3 then return T("Expert") end
        if r == 4 then return T("Master") end
        return nil
    end,
}
local function ready() return PROVEN.tab == true and PROVEN.hook == true and PROVEN.mark == true and PROVEN.run == true end
local function today()
    local c = API and API.view and API.view.calendar and API.view.calendar()
    local d = type(c) == "table" and tonumber(c.daysTotal) or nil
    return d and math.floor(d) or nil
end

-- ---------------------------------------------------------------- the rules: plain values only, no game call
local RULES = {}
-- a mark's text as it may stand on a label: one line, no more than `max` letters ("..." where it was cut)
function RULES.cut(text, max)
    if type(text) ~= "string" then return "" end
    text = (text:gsub("%c", " "))
    text = (text:gsub("^%s+", ""))
    text = (text:gsub("%s+$", ""))
    local n = nil
    if type(utf8) == "table" then local ok, l = pcall(utf8.len, text); if ok then n = l end end
    if n and n > max then
        text = (text:sub(1, utf8.offset(text, max + 1) - 1):gsub("%s+$", "")) .. "..."
    elseif not n and #text > max then
        text = text:sub(1, max) .. "..."
    end
    return text
end
-- The marks of one building, most pressing first, MAX_ON_LABEL at most.
--   f       what the building says: { mine, built, fire, asleep, hurt }
--   skill   { trade (it has one), rank 0 to 4, people } or nil
--   others  the marks asked through the service: { { text, priority, seq } }
--   set     the settings (a kind whose setting is false is left out; nil: all on)
--   hp      true: "damaged" may be said (PROVEN.hp)
-- Order: on fire; what other plugins ask (higher priority first, then the newer); damaged; paused; the skill.
function RULES.texts(f, skill, others, set, hp)
    local out, have = {}, {}
    if type(f) ~= "table" or f.mine ~= true then return out end
    local function on(k) return type(set) ~= "table" or set[k] ~= false end
    local function add(text)
        if type(text) == "string" and text ~= "" and not have[text] then have[text] = true; out[#out + 1] = text end
    end
    if f.fire and on("MARK_FIRE") then add(WORDS.fire()) end
    if type(others) == "table" and #others > 0 and on("MARK_OTHERS") then
        local list = {}
        for i, o in ipairs(others) do list[i] = o end
        table.sort(list, function(a, b)
            if (a.priority or 5) ~= (b.priority or 5) then return (a.priority or 5) > (b.priority or 5) end
            return (a.seq or 0) > (b.seq or 0)
        end)
        for _, o in ipairs(list) do add(o.text) end
    end
    if f.built then
        if hp == true and f.hurt and on("MARK_DAMAGED") then add(WORDS.hurt()) end
        if f.asleep and on("MARK_PAUSED") then add(WORDS.paused()) end
        if type(skill) == "table" and skill.trade == true and num(skill.people) > 0 and num(skill.rank) >= CFG.MIN_RANK and on("MARK_SKILL") then
            add(WORDS.rank(skill.rank))
        end
    end
    while #out > CFG.MAX_ON_LABEL do out[#out] = nil end
    return out
end
-- Where our text goes, from the numbers of the slot of the game's own content on the label's canvas:
--   g = { left, top, right, bottom, minX, minY, maxX, maxY, alignX, alignY, auto }
-- Under that content, never over it: our top edge GAP under its low edge, at the same anchor, centred on it where
-- its width is known. nil when the low edge cannot be told from the numbers (anchors that stretch; a content that
-- sizes itself and does not hang from its low edge).
function RULES.under(g)
    if type(g) ~= "table" or g.minX ~= g.maxX or g.minY ~= g.maxY then return nil end
    local low = nil
    if g.auto then
        if g.alignY >= 0.999 then low = g.top end
    else
        low = g.top + (1 - g.alignY) * g.bottom
    end
    if low == nil then return nil end
    local x, ax = g.left, g.alignX
    if not g.auto then x, ax = g.left + (0.5 - g.alignX) * g.right, 0.5 end
    return { x = x, y = low + CFG.GAP, ax = ax, ay = 0, minX = g.minX, minY = g.minY, from = "under the game's own content" }
end
-- (nothing could be told: just under the canvas's own origin, centred on it; FamilyOverlay's dots stand 5 above it)
function RULES.fallback() return { x = 0, y = CFG.GAP, ax = 0.5, ay = 0, minX = 0, minY = 0, from = "the fallback place" } end

-- ---------------------------------------------------------------- the service's records (no game call but placeOf)
local MARKS = {}
local function classAt(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, path)
    if not valid(o) then return false end
    local c = classAt(path)
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function isBuilding(b) return isA(b, BUILDING) end
local function className(o) local ok, n = pcall(function() return o:GetFullName():match("^(%S+)") end); if ok then return n end return nil end
local function shortName(o) local ok, n = pcall(function() return o:GetFullName():match("[^.:]+$") end); if ok then return n end return nil end
local function addr(o) local ok, a = pcall(function() return o:GetAddress() end); if ok then return a end return nil end
local function isLabel(f) return valid(f) and className(f) == LABEL_CLASS end

-- a building's place and type, copied to plain values at once (b: checked to be a building by the caller)
local function whereOf(b)
    local t = int(b.Data.bType)
    local loc = b:K2_GetActorLocation()
    local x, y = math.floor(num(loc.X) / 100 + 0.5), math.floor(num(loc.Y) / 100 + 0.5)
    return t, x .. "," .. y
end
-- the place a service call means: "x,y" in metres, or nil and why
function MARKS.placeOf(b)
    if type(b) == "string" then
        local x, y = b:match("(%-?%d+),(%-?%d+)$")
        if x then return x .. "," .. y end
        return nil, "building: an id looks like 18@12,-34 (type@x,y in metres)"
    end
    if type(b) == "table" and type(rawget(b, "x")) == "number" and type(rawget(b, "y")) == "number" then
        return math.floor(rawget(b, "x") + 0.5) .. "," .. math.floor(rawget(b, "y") + 0.5)
    end
    if b == nil then return nil, "building: the building, its id (18@12,-34) or { x, y } in metres" end
    if not isBuilding(b) then return nil, "building: that is not a building" end
    local ok, _, place = pcall(whereOf, b)
    if ok and place then return place end
    return nil, "building: its place could not be read"
end
function MARKS.count() local n = 0; for _, at in pairs(S.marks) do for _ in pairs(at) do n = n + 1 end end return n end
function MARKS.mark(req)
    if type(req) ~= "table" then return false, "house_marks.mark takes one table: { plugin, building, mark, untilDay }" end
    local who = req.plugin
    if type(who) ~= "string" or who == "" then return false, "plugin: say who asks" end
    local text = RULES.cut(req.mark, CFG.MAX_CHARS)
    if text == "" then return false, "mark: a word or two to show" end
    local day = today()
    if not day then return false, "no game is running" end
    local last = tonumber(req.untilDay)
    if not last then return false, "untilDay: the last game day the mark shows (daysTotal)" end
    last = math.floor(last)
    if last < day then return false, "untilDay is past (today is day " .. day .. ")" end
    if last > day + CFG.SERVICE_MAX_DAYS then last = day + CFG.SERVICE_MAX_DAYS end
    local place, why = MARKS.placeOf(req.building)
    if not place then return false, why end
    local key = tostring(req.key ~= nil and req.key or text)
    local id = who .. "|" .. key
    local at = S.marks[place]
    if not (at and at[id]) then
        local here = 0
        if at then for _ in pairs(at) do here = here + 1 end end
        if here >= CFG.SERVICE_PER_PLACE then return false, "that building carries " .. here .. " marks already" end
        if MARKS.count() >= CFG.SERVICE_MAX then return false, "too many marks are kept (" .. CFG.SERVICE_MAX .. ")" end
    end
    if not at then at = {}; S.marks[place] = at end
    S.seq = (S.seq or 0) + 1
    local pr = math.max(0, math.min(9, math.floor(tonumber(req.priority) or 5)))
    at[id] = { plugin = who, key = key, text = text, untilDay = last, priority = pr, seq = S.seq }
    return true, { plugin = who, place = place, mark = text, untilDay = last, key = key,
        shown = (ready() or S.try == true) and setting("ENABLED", true) ~= false and setting("MARK_OTHERS", true) ~= false }
end
function MARKS.unmark(req)
    if type(req) ~= "table" then return false, "house_marks.unmark takes one table: { plugin, building, key }" end
    local who = req.plugin
    if type(who) ~= "string" or who == "" then return false, "plugin: say who asks" end
    local only = nil
    if req.building ~= nil then
        local place, why = MARKS.placeOf(req.building)
        if not place then return false, why end
        only = place
    end
    local gone = 0
    for place, at in pairs(S.marks) do
        if not only or place == only then
            for id, m in pairs(at) do
                if m.plugin == who and (req.key == nil or m.key == tostring(req.key)) then at[id] = nil; gone = gone + 1 end
            end
            if next(at) == nil then S.marks[place] = nil end
        end
    end
    return true, gone
end
function MARKS.list()
    local out = {}
    for place, at in pairs(S.marks) do
        for _, m in pairs(at) do
            out[#out + 1] = { plugin = m.plugin, place = place, mark = m.text, untilDay = m.untilDay, key = m.key, priority = m.priority }
        end
    end
    table.sort(out, function(a, b) if a.place ~= b.place then return a.place < b.place end return a.plugin .. a.key < b.plugin .. b.key end)
    return out
end
-- the marks that stand at a place today (one whose day has passed is dropped here)
function MARKS.at(place, day)
    local at = S.marks[place]
    if not at then return nil end
    local out = {}
    for id, m in pairs(at) do
        if day and m.untilDay < day then at[id] = nil else out[#out + 1] = m end
    end
    if next(at) == nil then S.marks[place] = nil end
    return out
end
function MARKS.expire(day)
    if not day then return end
    for place in pairs(S.marks) do MARKS.at(place, day) end
end
function MARKS.dropPlace(place) if place then S.marks[place] = nil end end

-- ---------------------------------------------------------------- what touches the game: a building, a label
-- what a building says, as plain values (b: checked to be a building by the caller). withHp: Data.hp and Data.maxHp
-- too (a new read: only the step "look", and the pass once PROVEN.hp)
local function factsOf(b, withHp)
    local t, place = whereOf(b)
    local f = { type = t, place = place, id = t .. "@" .. place, built = b.Data.constructed ~= false,
        fire = b.onFire == true, asleep = b.sleep == true, mine = false }
    if withHp then
        f.hp, f.maxHp = num(b.Data.hp), num(b.Data.maxHp)
        f.hurt = f.maxHp > 0 and f.hp < f.maxHp * CFG.HURT_UNDER
    end
    local own = b.ownerPawn
    if valid(own) and valid(S.pawn) then
        local a = addr(own)
        f.mine = a ~= nil and a == addr(S.pawn)
    end
    return f
end

local W = {}
-- the label's canvas, or nil
function W.canvas(f)
    local c = f.CanvasPanel_0
    if valid(c) and className(c) == "CanvasPanel" then return c end
    return nil
end
-- Our own text on a label: the canvas's one child that is a plain TextBlock and is none of the label's own four
-- texts. (By the object listing the canvas has ONE child of the game's own, a box that holds everything else.)
function W.ours(f, canvas)
    local n = tonumber(canvas:GetChildrenCount()) or 0
    for k = 0, n - 1 do                                   -- (never past the last child)
        local c = canvas:GetChildAt(k)
        if valid(c) and className(c) == "TextBlock" then
            local a, own = addr(c), false
            for _, field in ipairs(GAME_TEXTS) do
                local g = f[field]
                if valid(g) and addr(g) == a then own = true end
            end
            if not own then return c end
        end
    end
    return nil
end
-- the numbers of a canvas slot, copied at once; nil for anything that is not a CanvasPanelSlot
function W.geo(slot)
    if not valid(slot) or className(slot) ~= "CanvasPanelSlot" then return nil end
    local d = slot.LayoutData
    local g = { left = num(d.Offsets.Left), top = num(d.Offsets.Top), right = num(d.Offsets.Right), bottom = num(d.Offsets.Bottom),
        minX = num(d.Anchors.Minimum.X), minY = num(d.Anchors.Minimum.Y), maxX = num(d.Anchors.Maximum.X), maxY = num(d.Anchors.Maximum.Y),
        alignX = num(d.Alignment.X), alignY = num(d.Alignment.Y) }
    g.auto = slot.bAutoSize == true
    g.z = int(slot.ZOrder)
    return g
end
-- where our text goes on this label: o (a step's own numbers: x, y, ax, ay) wins; else under the game's own content
-- (the first child of the canvas that is not ours); else the fallback place
function W.layout(canvas, mine, o)
    local L = nil
    pcall(function()
        local n = tonumber(canvas:GetChildrenCount()) or 0
        local ma = mine and addr(mine) or nil
        for k = 0, n - 1 do
            local c = canvas:GetChildAt(k)
            if valid(c) and addr(c) ~= ma then
                L = RULES.under(W.geo(c.Slot))
                return
            end
        end
    end)
    L = L or RULES.fallback()
    if type(o) == "table" then
        local own = false
        for _, k in ipairs({ "x", "y", "ax", "ay" }) do
            if tonumber(o[k]) then L[k] = tonumber(o[k]); own = true end
        end
        if own then L.from = "the step's own numbers" end
    end
    return L
end
-- A text block of our own on the label: made with the label as its owner, given the font and colour of the label's
-- own name, added to the label's canvas, and placed. Returns it and where it was put; or nil and why.
function W.make(f, canvas, text, o)
    local cls = classAt(TEXT_CLASS)
    if not cls then return nil, "the engine's TextBlock class was not found" end
    local t = StaticConstructObject(cls, f)
    if not valid(t) then return nil, "StaticConstructObject gave nothing" end
    local src = f.buildingNameTxt
    if valid(src) and tostring(className(src)):find("TextBlock$") then
        pcall(function() t:SetFont(src.Font) end)
        pcall(function() t:SetColorAndOpacity(src.ColorAndOpacity) end)
    end
    t:SetText(FText(text))
    t:SetVisibility(CFG.SHOWN)
    local L = W.layout(canvas, nil, o)
    W.place(canvas:AddChild(t), L)
    return t, L
end
-- our text's slot on the canvas is told to size itself and where to stand (L from W.layout); L.slot says what it was
function W.place(slot, L)
    if valid(slot) and className(slot) == "CanvasPanelSlot" then
        slot:SetAutoSize(true)
        slot:SetLayout({ Offsets = { Left = L.x + 0.0, Top = L.y + 0.0, Right = 0.0, Bottom = 0.0 },
            Anchors = { Minimum = { X = L.minX + 0.0, Y = L.minY + 0.0 }, Maximum = { X = L.minX + 0.0, Y = L.minY + 0.0 } },
            Alignment = { X = L.ax + 0.0, Y = L.ay + 0.0 } })
        L.slot = "CanvasPanelSlot"
    else
        L.slot = valid(slot) and tostring(className(slot)) or "none"
    end
end
-- ---------------------------------------------------------------- the mark under the label's name (PROVEN.under)
-- The header (buildingFloater.hpp) names the label's texts, pictures and four rows (counter_HB, counter_Animals,
-- requirements_hb, ResidentialRequirementsMissing_HB) but not the box the name stands in: that box is no variable of
-- the Blueprint. So it is found on the live label: GetParent from buildingNameTxt upwards, CFG.CHAIN boxes at most,
-- never past the canvas. (An instance's own parents; the class's design tree is never walked.)
-- the boxes the name stands in, the innermost first: { { w, class, name, child (the one of its children that leads to the name) } }
function W.chain(f, canvas)
    local out = {}
    local w = f.buildingNameTxt
    if not valid(w) then return out end
    local ca = addr(canvas)
    for _ = 1, CFG.CHAIN do
        local ok, p = pcall(function() return w:GetParent() end)
        if not (ok and valid(p)) or addr(p) == ca then break end
        out[#out + 1] = { w = p, class = className(p), name = shortName(p), child = w }
        w = p
    end
    return out
end
-- The dark plate the name stands on, when it belongs to the name's own row (a box BELOW the column our words go
-- into): a Border's own background, or the first picture of an Overlay that is not on the way to the name. Returns
-- { brush, tint, from } or nil: then the plate, if there is one, lies round the whole column and grows with it.
function W.plate(chain, level)
    for i = 1, level - 1 do
        local e = chain[i]
        if e.class == "Border" then return { brush = e.w.Background, tint = e.w.BrushColor, from = "the Border " .. tostring(e.name) } end
        if e.class == "Overlay" then
            local n = tonumber(e.w:GetChildrenCount()) or 0
            local on = addr(e.child)
            for k = 0, math.min(n, 8) - 1 do
                local c = e.w:GetChildAt(k)
                if valid(c) and className(c) == "Image" and addr(c) ~= on then
                    return { brush = c.Brush, tint = c.ColorAndOpacity, from = "the picture " .. tostring(shortName(c)) .. " in the Overlay " .. tostring(e.name) }
                end
            end
        end
    end
    return nil
end
-- our words on this label by the paths kept of them (strings; never an object): the text, and the widget that is
-- shown and collapsed (the text itself, or the plate of our own round it). nil when they are gone.
function W.kept(f)
    local path = f:GetFullName():match("^%S+%s+(.+)$")
    local k = path and S.kept and S.kept[path] or nil
    if not k then return nil end
    local t, top = classAt(k.text), classAt(k.top)
    local hangs = false
    if t and top and className(t) == "TextBlock" then pcall(function() hangs = valid(top:GetParent()) end) end
    if hangs then return t, top end
    S.kept[path] = nil
    return nil
end
-- is the place under the name wanted: a step says so itself (where = "name" or "canvas"), else the switch
function W.wantsUnder(o)
    if type(o) == "table" and o.where ~= nil then return o.where == "name" end
    return PROVEN.under == true
end
-- Our words under the name: a TextBlock as W.make makes it, added as the LAST child of the nearest VerticalBox the
-- name stands in (o.level: a step's own choice of box, counted from the name), centred, GAP under what is there.
-- NEW HERE, never run: GetParent on the label's own widgets, AddChildToVerticalBox on a box of the label (the call
-- workshop_expertise makes on the People tab's rows), and for a plate of our own a Border (StaticConstructObject,
-- SetBrush and SetBrushColor from the plate found, SetPadding, SetContent: the traders plugin's calls on its own
-- Button and Image). Returns the text and where it stands, or nil and why (then the caller falls back to the canvas).
function W.under(f, canvas, text, o)
    if S.underBroken then return nil, S.underBroken end
    local chain = W.chain(f, canvas)
    local level = type(o) == "table" and tonumber(o.level) or nil
    if not level then for i, e in ipairs(chain) do if e.class == "VerticalBox" then level = i; break end end end
    local home = level and chain[math.floor(level)] or nil
    if not home then return nil, "the label's name stands in no VerticalBox (" .. #chain .. " boxes above it were looked at)" end
    if home.class ~= "VerticalBox" then return nil, "the box chosen is a " .. tostring(home.class) .. ", not a VerticalBox" end
    local cls = classAt(TEXT_CLASS)
    if not cls then return nil, "the engine's TextBlock class was not found" end
    local t = StaticConstructObject(cls, f)
    if not valid(t) then return nil, "StaticConstructObject gave nothing" end
    local src = f.buildingNameTxt
    if valid(src) and tostring(className(src)):find("TextBlock$") then
        pcall(function() t:SetFont(src.Font) end)
        pcall(function() t:SetColorAndOpacity(src.ColorAndOpacity) end)
    end
    t:SetText(FText(text))
    t:SetVisibility(CFG.SHOWN)
    local L = { from = "under the name, in the label's own column", home = tostring(home.class) .. " " .. tostring(home.name), level = math.floor(level),
        plate = "the label's own, if the column stands on one (no plate was found in the name's own row)" }
    local top = t
    local okp, plate = pcall(W.plate, chain, math.floor(level))
    if okp and plate then
        local bc = classAt("/Script/UMG.Border")
        local b = bc and StaticConstructObject(bc, f) or nil
        if valid(b) then
            local ok, e = pcall(function()
                b:SetBrush(plate.brush)
                pcall(function() b:SetBrushColor(plate.tint) end)
                b:SetPadding(CFG.PLATE_PAD)
                b:SetContent(t)
                b:SetVisibility(CFG.SHOWN)
            end)
            if ok then top, L.plate = b, "a Border of our own with the brush of " .. plate.from
            else L.plate = "none: the plate of our own could not be made (" .. tostring(e) .. ")" end
        end
    end
    local slot = home.w:AddChildToVerticalBox(top)
    L.slot = valid(slot) and tostring(className(slot)) or "none"
    if valid(slot) then
        pcall(function() slot:SetHorizontalAlignment(2); slot:SetPadding({ Left = 0.0, Top = CFG.GAP + 0.0, Right = 0.0, Bottom = 0.0 }) end)
    end
    local hangs = false
    pcall(function() hangs = valid(top:GetParent()) end)
    if not hangs then return nil, "AddChildToVerticalBox left our words hanging nowhere" end
    -- Our words are found again by their paths (W.kept). A widget made by StaticConstructObject has not been asked
    -- for by its path here before: if it is not found, a new one would be made at every look, so it is taken out
    -- again and the place under the name is not used any more in this run (the canvas, as before).
    local lp, tp, pp = f:GetFullName():match("^%S+%s+(.+)$"), t:GetFullName():match("^%S+%s+(.+)$"), top:GetFullName():match("^%S+%s+(.+)$")
    if not (lp and tp and pp and classAt(tp) and classAt(pp)) then
        pcall(function() top:RemoveFromParent() end)
        S.underBroken = "the words under the name were made but are not found again by their path: taken out, and not tried again in this run"
        return nil, S.underBroken
    end
    S.kept = S.kept or {}
    S.kept[lp] = { text = tp, top = pp }
    return t, L
end
-- The label says `text` ("" : nothing of ours shows). Makes our text block only when there is something to say.
-- Returns what was done: "made", "written", "collapsed", "as it was"; or nil and why.
function W.apply(f, text, o)
    local canvas = W.canvas(f)
    if not canvas then return nil, "the label has no canvas" end
    local onCanvas = W.ours(f, canvas)
    local mine, top = W.kept(f)                           -- (words under the name, made before: they are the ones written to)
    if text == "" then
        local did = "as it was"
        if top and top:GetVisibility() ~= CFG.COLLAPSED then top:SetVisibility(CFG.COLLAPSED); did = "collapsed" end
        if onCanvas and onCanvas:GetVisibility() ~= CFG.COLLAPSED then onCanvas:SetVisibility(CFG.COLLAPSED); did = "collapsed" end
        if did == "collapsed" then S.stats.collapsed = S.stats.collapsed + 1 end
        return did
    end
    local why = nil
    if not mine and W.wantsUnder(o) then
        local t, L = W.under(f, canvas, text, o)
        if t then
            -- (a text of ours left on the canvas by the old way goes out of sight: one mark on a label)
            if onCanvas and onCanvas:GetVisibility() ~= CFG.COLLAPSED then onCanvas:SetVisibility(CFG.COLLAPSED) end
            S.stats.made = S.stats.made + 1
            return "made", L
        end
        why = L                                           -- no column on this label: the canvas, as before
    end
    if not mine then mine, top = onCanvas, onCanvas end
    if not mine then
        local t, L = W.make(f, canvas, text, o)
        if not t then return nil, L end
        if why and type(L) == "table" then L.notUnderTheName = why end
        S.stats.made = S.stats.made + 1
        return "made", L
    end
    local did, L = "as it was", nil
    if mine:GetText():ToString() ~= text then mine:SetText(FText(text)); S.stats.written = S.stats.written + 1; did = "written" end
    if top:GetVisibility() ~= CFG.SHOWN then top:SetVisibility(CFG.SHOWN); did = "written" end
    if mine == onCanvas and type(o) == "table" and (tonumber(o.x) or tonumber(o.y) or tonumber(o.ax) or tonumber(o.ay)) then
        L = W.layout(canvas, mine, o)                    -- (a step gave a place of its own: the text is moved there)
        W.place(mine.Slot, L)
        did = "written"
    end
    return did, L
end

-- ---------------------------------------------------------------- the hook: counts, and notes while somebody listens
local HOOKS = {}
-- again = true (the step hook_once): tried even after a failure. The pass itself tries once and then leaves it.
function HOOKS.register(again)
    if S.hooked then return true end
    if S.hookError and not again then return false, "RegisterHook failed before: " .. tostring(S.hookError) end
    if type(RegisterHook) ~= "function" then return false, "the loader has no RegisterHook" end
    if not classAt(HOOK) then return false, "the main screen's class is not loaded: is a game running?" end
    local q = S                            -- the hook holds this table, and nothing else of this file
    local function note(floater, building)
        q.calls = q.calls + 1
        if q.listen ~= true then return end
        if q.skip > 0 then q.skip = q.skip - 1; return end
        local n = q.n
        if n >= q.cap then return end
        n = n + 1
        q.qf[n], q.n = floater:get(), n
        q.noted = q.noted + 1
        q.qb[n] = building:get()           -- (the function's second value; the pass does not depend on it)
    end
    Bridge.log("house_marks: RegisterHook(" .. HOOK .. ") (it counts its calls; it notes label and building only while somebody listens)")
    local ok, e, e2 = pcall(RegisterHook, HOOK, function(self, floater, building)
        pcall(note, floater, building)     -- nothing in a hook may ever throw into the game; nothing is returned
    end)
    if not ok then S.hookError = tostring(e); return false, "RegisterHook failed: " .. tostring(e) end
    S.hooked, S.hookError, S.hookedAt = true, nil, os.time()
    S.hookIds = (type(e) == "number" and type(e2) == "number") and { e, e2 } or nil     -- (the loader's two numbers for it)
    return true
end

-- ---------------------------------------------------------------- the pass (game thread: the core's frame service)
local PASS = {}
function PASS.running() return (ready() or S.try == true) and setting("ENABLED", true) ~= false and not S.broken end
-- the hook's list is emptied and opened afresh: the hook lets `skip` calls pass, then notes up to `cap` labels
function PASS.open(skip, cap)
    for i = S.n, 1, -1 do S.qf[i], S.qb[i] = nil, nil end
    S.n, S.skip, S.cap, S.mark = 0, skip, cap, S.calls
end
function PASS.clearList()
    S.qf, S.qb, S.n, S.offset = {}, {}, 0, 0
    PASS.open(0, S.manual and CFG.LIST or CFG.SCAN)
end
-- the player's own pawn: found once and kept; every use asks first whether it is still there
function PASS.findPawn()
    if valid(S.pawn) then return S.pawn end
    S.pawn = nil
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if valid(p) and isA(p, PAWN) then S.pawn = p; return p end
    return nil
end
function PASS.tabDown()
    local p = S.pawn
    if not valid(p) then return false end
    local ok, v = pcall(function() return p.b_tab_pressed end)
    return ok and v == true
end
function PASS.failed(err)
    S.errors = (S.errors or 0) + 1
    fail(err)
    if S.errors >= CFG.MAX_ERRORS then S.broken = "the pass failed " .. S.errors .. " times in a row: " .. tostring(err) end
end
-- a building's skill, asked of workshop_expertise at most every SKILL_S seconds; second value true: it could not be
-- asked on this frame (the frame's one question is spent), ask again soon
function PASS.skill(b, f, now, budget)
    if not f.built then return nil end
    local c = S.skill[f.place]
    if c and c.type == f.type and now - c.at < CFG.SKILL_S then return c end
    if budget.skill <= 0 then return nil, true end
    budget.skill = budget.skill - 1
    c = { type = f.type, at = now, rank = 0, people = 0, trade = false }
    if API and API.has and API.has("expertise.workplaceRank") then
        local ok, r = pcall(API.ask, "expertise.workplaceRank", b)
        if ok and type(r) == "table" then c.rank, c.people, c.trade = int(r.rank), int(r.people), r.key ~= nil end
    end
    S.skill[f.place] = c
    return c
end
-- what a building's label should say now (b: checked to be a building); second value true: look again soon
function PASS.textFor(b, now, budget)
    local f = factsOf(b, PROVEN.hp == true)
    if not f.mine then return "", false, f end
    local skill, again = nil, false
    if setting("MARK_SKILL", true) ~= false then skill, again = PASS.skill(b, f, now, budget) end
    local texts = RULES.texts(f, skill, MARKS.at(f.place, S.day), API and API.settings, PROVEN.hp == true)
    return table.concat(texts, CFG.SEP), again == true, f
end
-- the real work for one label that came through the hook
function PASS.label(f, fa, hb, now, budget)
    -- noted first, whatever comes of it: not again before the next fresh look, and a text that may stand on it is
    -- not forgotten should a call below fail
    local old = S.live[fa]
    local e = { f = f, hb = hb, text = old and old.text or "", at = now }
    S.live[fa] = e
    if not isLabel(f) then e.text = ""; S.stats.notLabels = (S.stats.notLabels or 0) + 1; return end
    local b = f.building                      -- the label's own building NOW: nothing remembered is trusted
    if not isBuilding(b) then
        S.stats.noBuilding = (S.stats.noBuilding or 0) + 1
        W.apply(f, "")
        e.text = ""
        return
    end
    local text, again, facts = PASS.textFor(b, now, budget)
    e.id = facts.id
    if text ~= "" then e.text = text end      -- (before the write: the release looks at this label whatever happens)
    W.apply(f, text)
    e.text = text
    if again then e.at = now - CFG.REFRESH_S + 0.25 end
    S.stats.looked = S.stats.looked + 1
end
-- One frame while TAB is down. Since the last frame the hook noted up to SCAN labels of the game's round of
-- questions, starting `offset` calls into the round. Most are known: two addresses are compared. Real work is done
-- for PER_TICK labels at most; where that runs out, the next window starts at the first label left over. So every
-- label of a round comes up in its turn, however many there are.
function PASS.scan(now)
    local budget = { heavy = CFG.PER_TICK, skill = CFG.SKILL_PER_TICK }
    local done = 0
    for i = 1, S.n do
        local f, b = S.qf[i], S.qb[i]
        local fa = f ~= nil and addr(f) or nil
        if fa ~= nil then
            local hb = b ~= nil and addr(b) or nil
            local e = S.live[fa]
            -- known, handed over with the same building as last time, and looked at lately: nothing to do
            if not (e ~= nil and e.hb == hb and now - e.at < CFG.REFRESH_S) then
                if budget.heavy <= 0 then break end            -- (it comes first in the next window)
                budget.heavy = budget.heavy - 1
                local ok, err = pcall(PASS.label, f, fa, hb, now, budget)
                if ok then S.errors = 0 else PASS.failed(err) end
            end
        end
        done = i
    end
    local round = S.calls - (S.mark or S.calls)        -- the game's questions since the window was opened
    if round <= 0 then return end                      -- it has not asked since: the window stays open as it is
    local at = (S.offset or 0) + done
    if (S.n == 0 and S.skip > 0) or at >= round then at = 0 end     -- past the end of the round: from its start again
    S.offset = at
    PASS.open(at, CFG.SCAN)
end
-- TAB was released, or the pass stops: our texts on the labels of this hold are collapsed, `max` a call.
-- True when none is left.
function PASS.release(max)
    local n = 0
    for fa, e in pairs(S.live) do
        if e.text ~= "" then
            if n >= max then return false end
            n = n + 1
            pcall(function()
                local f = e.f
                if isLabel(f) and addr(f) == fa then W.apply(f, "") end
            end)
        end
        S.live[fa] = nil
    end
    return true
end
-- the pass goes quiet at once (switched off, stopped, the watched run ended): nothing of ours stays on a label
function PASS.quiet()
    S.passOn, S.tab, S.listen, S.manual = false, false, false, nil
    PASS.release(CFG.STOP_MAX)
    S.live = {}
    PASS.clearList()
end
-- the world is gone (a load, the menu): everything kept of it is dropped and nothing is touched
function PASS.worldGone(why)
    S.live, S.skill, S.kept = {}, {}, {}
    S.pawn, S.tab, S.listen, S.manual, S.passOn = nil, false, false, nil, false
    PASS.clearList()
    if S.trial then S.trialBefore, S.trial = S.trial, nil; S.trialBefore.ended = "the world changed: " .. tostring(why) end
    S.world = os.date("%H:%M:%S") .. " " .. tostring(why)
end
function PASS.frame()
    if not PASS.running() then
        if S.passOn then PASS.quiet() end
        return
    end
    if not S.hooked then return end
    if PASS.tabDown() then
        if not S.tab then                              -- TAB went down: a new hold, a fresh window at the round's start
            S.tab, S.manual = true, nil
            S.stats.holds = S.stats.holds + 1
            PASS.clearList()
        end
        S.passOn, S.listen = true, true
        PASS.scan(os.clock())
    elseif S.passOn then
        S.tab, S.listen = false, false
        if PASS.release(CFG.PER_TICK * 2) then S.passOn = false; PASS.clearList() end
    end
end
-- every 3 seconds: the world, the hook, the pawn, the day
function PASS.tick()
    if S.pawn ~= nil and not valid(S.pawn) then PASS.worldGone("the player's pawn is gone") end
    if not PASS.running() then return end
    if not S.hooked then
        local ok, why = HOOKS.register()
        S.hookWait = (not ok) and why or nil
    end
    PASS.findPawn()
    local day = today()
    if day ~= S.day then S.day = day; MARKS.expire(day) end
end
-- the frame handler and the timer: registered when the plugin starts ready, or by the step "try"
function PASS.arm()
    if not API then return false, "the plugin has not started" end
    local Dm = Bridge.Domesday
    if not (Dm and Dm.onFrame) then return false, "the core's frame service is not there" end
    local function guarded(fn)
        return function()
            local ok, err = pcall(fn)
            if not ok then PASS.failed(err) end
        end
    end
    API.every(3, guarded(PASS.tick), "tick")
    Dm.onFrame("plugin:" .. API.name, guarded(PASS.frame))             -- (the loader takes it away when the plugin stops)
    S.armed = true
    return true
end

-- ---------------------------------------------------------------- the watched tests: house_marks_step
local STEP = {}
STEP.LIST = {
    { "tab", "READS ONLY. The player's pawn (class checked) and its b_tab_pressed, once. Run it with TAB held and again without: the answer must follow the key. Proves: tab." },
    { "hook_once", "RegisterHook on MainUICPP_C:ShouldBuildingFloaterBeDisplayed. The hook counts its calls and does nothing else until somebody listens. It then stays until the game is closed (or unhook_once). Proves (with look): hook." },
    { "listen", "on = true: the hook notes the labels and their buildings it is asked about (the first 512; look empties the list so that it fills afresh). on = false: it only counts again and the list is emptied. Writes nothing to the game." },
    { "look", "READS ONLY. How often the hook is called (a second, since the look before), how many labels it handed over and their class; for a few of them the building (type, place, on fire, paused, hp), what the game's own label shows (name, counter, its problem pictures), the canvas's children with their slots' numbers, and the marks our rules would give. Hold TAB while it runs." },
    { "mark_once", "Writes ONE text (text = \"...\", else \"Domesday\") on ONE label: a TextBlock of our own with the label's font and colour, added UNDER THE LABEL'S NAME: as the last child of the nearest VerticalBox the name stands in (level = n: another of the boxes look lists), on a Border of our own with a copy of the name's plate where that plate is the name's alone. where = \"canvas\": on the label's canvas, the old place (seen 2026-12-13: beside the label, no plate); a label without such a box gets that too. building = \"18@12,-34\" or label = \"BuildingFloater_C_12\" chooses it, else the first label at hand; x, y, ax, ay place it on the canvas by hand. Proves: mark, and under." },
    { "unmark_once", "Collapses that text again, with its plate if it has one of its own (it is not removed: the panel is the game's)." },
    { "try", "on = true: the whole pass runs by itself until the game is closed or on = false (needs hook_once; the settings still count). on = false: it stops and every mark of ours is collapsed. Proves: run." },
    { "unhook_once", "ONLY IF NEEDED (look says the hook is called so often that it costs frames): takes the hook away again with the loader's UnregisterHook, a call this pack has never made. Otherwise the hook stays, idle, until the game is closed." },
}
function STEP.note(step, text)
    S.lastStep, S.lastStepAt = step .. ": " .. text, os.time()
    Bridge.log("house_marks: " .. step .. ": " .. text)          -- the mod's own log file; nothing the player sees
end
-- the labels at hand, each once: the hook's list (in the order the game asked), then those the pass keeps for this hold
function STEP.labels()
    local list, seen = {}, {}
    local function add(f, b, from)
        if f == nil then return end
        local a = addr(f)
        if a == nil or seen[a] then return end
        seen[a] = true
        list[#list + 1] = { f = f, b = b, from = from }
    end
    for i = 1, S.n do add(S.qf[i], S.qb[i], "the hook") end
    for _, e in pairs(S.live) do add(e.f, nil, "the pass") end
    return list
end

function STEP.tab(args)
    if args.go ~= true then
        return { ok = true, would = "find the player's own pawn (Bridge.playerPawn, class checked to be a PawnCPP) and read its b_tab_pressed once. Reads only.",
            note = "add go = true to read; run it once with TAB held and once without" }
    end
    local p = PASS.findPawn()
    if not p then return { ok = false, error = "the player's pawn was not found in a map: is a game running?" } end
    STEP.note("tab", "about to read b_tab_pressed of " .. tostring(shortName(p)))
    local v = p.b_tab_pressed
    local looks = type(S.tabLooks) == "table" and S.tabLooks or {}
    looks[#looks + 1] = os.date("%H:%M:%S") .. " " .. tostring(v)
    while #looks > 8 do table.remove(looks, 1) end
    S.tabLooks = looks
    return { ok = true, pawn = className(p), tabPressed = v == true, raw = tostring(v), looks = looks,
        note = "run it once with TAB held and once without: tabPressed must follow the key" }
end

function STEP.hook(args)
    if args.go ~= true then
        return { ok = true, registered = S.hooked == true, would = "RegisterHook(" .. HOOK .. "): the hook adds one to a count on every call and, only while somebody listens, notes the label and the building in a short list. It returns nothing, so the game's own answer stands.",
            risk = "not known whether a hook on this Blueprint function fires on this loader, nor how often the game calls it; if it is called for every label on every frame the hook itself costs time while it is registered (look measures it; unhook_once would take it away)",
            note = "add go = true to register it" }
    end
    if S.hooked then return { ok = true, registered = true, calls = S.calls, note = "it was registered already" } end
    local ok, why = HOOKS.register(true)
    if not ok then return { ok = false, error = why } end
    STEP.note("hook_once", "registered")
    return { ok = true, registered = true, calls = S.calls,
        note = "it only counts now. Run look (go = true) twice, a few seconds apart, once with TAB held and once without: callsPerSecond says how often the game asks" }
end

function STEP.listen(args)
    local on = args.on == true
    if args.go ~= true then
        return { ok = true, listening = S.listen == true, would = on and "let the hook note the labels and buildings it is asked about, " .. CFG.LIST .. " at most (nothing reads them but look and mark_once)" or "let the hook only count again, and empty its list",
            note = "add go = true to do it" }
    end
    if not S.hooked then return { ok = false, error = "the hook is not registered: hook_once first" } end
    if S.passOn or (PASS.running() and S.armed) then return { ok = false, error = "the pass runs and listens by itself while TAB is down (try with on = false ends a watched run)" } end
    S.manual = on or nil
    S.listen = on
    PASS.clearList()
    STEP.note("listen", on and "on" or "off, the list emptied")
    return { ok = true, listening = on, note = on and "hold TAB, then run look" or "off" }
end

-- one label, read: plain values only. A read that fails is named in `failed` and loses only itself.
function STEP.describe(e)
    local f, row, failed = e.f, { from = e.from }, {}
    local function try(what, fn) if not pcall(fn) then failed[#failed + 1] = what end end
    row.class = className(f)
    row.label = shortName(f)
    if not isLabel(f) then row.note = "not a live BuildingFloater_C: nothing more was read"; return row end
    try("label", function() row.visibility = f:GetVisibility(); row.opacity = tonumber(f.RenderOpacity) end)
    local b = nil
    try("building", function() b = f.building end)
    if e.b ~= nil then
        row.handedClass = className(e.b) or "not valid"
        row.handedIsTheLabelsOwn = b ~= nil and addr(b) ~= nil and addr(b) == addr(e.b)
    end
    if isBuilding(b) then
        try("building facts", function()
            local x = factsOf(b, true)
            row.building = { class = className(b), id = x.id, type = x.type, built = x.built, mine = x.mine, onFire = x.fire, paused = x.asleep,
                hp = x.hp, maxHp = x.maxHp, families = int(b.numActiveWorkerFamilies) }
            local skill = nil
            if x.built and API and API.has and API.has("expertise.workplaceRank") then
                local ok, r = pcall(API.ask, "expertise.workplaceRank", b)
                if ok and type(r) == "table" then
                    skill = { rank = int(r.rank), people = int(r.people), trade = r.key ~= nil }
                    row.building.skill = skill
                end
            end
            row.wouldSay = table.concat(RULES.texts(x, skill, MARKS.at(x.place, today()), API and API.settings, true), CFG.SEP)
        end)
    else
        row.building = "the label's building field holds no building"
    end
    -- what the game's own label shows (its own texts and whether its pictures are on show)
    local game = {}
    for _, field in ipairs({ "buildingNameTxt", "counter_txt", "animal_counter_txt", "lvTxt" }) do
        try(field, function()
            local t = f[field]
            if valid(t) and tostring(className(t)):find("TextBlock$") then game[field] = { text = t:GetText():ToString(), visibility = t:GetVisibility() } end
        end)
    end
    for _, field in ipairs({ "counter_HB", "counter_Animals", "problemIcon", "exclam_", "req_exclam", "requirements_hb", "ResidentialRequirementsMissing_HB", "upgAvailable_1", "extAvailable" }) do
        try(field, function() local w = f[field]; if valid(w) then game[field] = w:GetVisibility() end end)
    end
    row.game = game
    try("canvas", function()
        local canvas = W.canvas(f)
        if not canvas then row.canvas = "none"; return end
        local n = tonumber(canvas:GetChildrenCount()) or 0
        local kids = {}
        for k = 0, math.min(n, 6) - 1 do
            local c = canvas:GetChildAt(k)
            if valid(c) then
                local kid = { class = className(c), name = shortName(c), visibility = c:GetVisibility() }
                local s = c.Slot
                kid.slot = valid(s) and className(s) or "none"
                kid.numbers = W.geo(s)
                kids[#kids + 1] = kid
            end
        end
        row.canvas = { children = n, first = kids }
        local mine = W.ours(f, canvas)
        if mine then row.ours = { text = mine:GetText():ToString(), visibility = mine:GetVisibility() } end
        local L = W.layout(canvas, mine)
        row.oursWouldStand = { x = L.x, y = L.y, alignX = L.ax, alignY = L.ay, from = L.from }
        -- the boxes the label's name stands in, the innermost first (level 1), each with its children's classes:
        -- where the mark under the name would go (the first VerticalBox), and what a step's level = n would choose
        local chain, boxes = W.chain(f, canvas), {}
        for i, e in ipairs(chain) do
            local box = { level = i, class = e.class, name = e.name, children = {} }
            pcall(function()
                for k = 0, math.min(tonumber(e.w:GetChildrenCount()) or 0, 8) - 1 do
                    local c = e.w:GetChildAt(k)
                    if valid(c) then box.children[#box.children + 1] = tostring(className(c)) .. " " .. tostring(shortName(c)) .. (addr(c) == addr(e.child) and " (the way to the name)" or "") end
                end
            end)
            boxes[i] = box
            if not row.underTheNameWouldGoInto and e.class == "VerticalBox" then
                row.underTheNameWouldGoInto = "level " .. i .. ", " .. tostring(e.name)
                local okp, plate = pcall(W.plate, chain, i)
                row.plateOfOurOwn = (okp and plate) and ("copied from " .. plate.from) or "none: no plate in the name's own row (the column's own plate, if any, grows with it)"
            end
        end
        row.nameStandsIn = boxes
        local kt, ktop = W.kept(f)
        if kt then row.oursUnderTheName = { text = kt:GetText():ToString(), visibility = ktop:GetVisibility() } end
    end)
    if #failed > 0 then row.failed = failed end
    return row
end
function STEP.look(args)
    if args.go ~= true then
        return { ok = true, would = "read: the hook's count; class and name of every label in the hook's list; for the first few (max = 6, 12 at most) the label's building (Data.bType, Data.constructed, Data.hp, Data.maxHp, onFire, sleep, numActiveWorkerFamilies, ownerPawn, place), its skill (the service expertise.workplaceRank), the game's own texts and the visibility of its pictures on the label, the canvas's children and their slots' numbers, and our own text if one is there. Reads only.",
            note = "add go = true to read; needs hook_once and listen (on = true), with TAB held" }
    end
    PASS.findPawn()
    local now = os.clock()
    local out = { ok = true, hook = { registered = S.hooked == true, error = S.hookError, calls = S.calls, handedOver = S.noted, listening = S.listen == true },
        tabPressed = PASS.tabDown() }
    local was = S.lookWas
    if was and now > was.at then
        out.hook.secondsSinceTheLookBefore = math.floor((now - was.at) * 10 + 0.5) / 10
        out.hook.callsPerSecond = math.floor((S.calls - was.calls) / (now - was.at) + 0.5)
    end
    S.lookWas = { at = now, calls = S.calls }
    -- how many labels the game asks about in one round: the place in the list where its first label comes again
    local first, round = S.n > 0 and addr(S.qf[1]) or nil, nil
    if first then
        for i = 2, S.n do if addr(S.qf[i]) == first then round = i - 1; break end end
    end
    out.hook.inTheList = S.n
    out.hook.labelsInOneRound = round or "the first label did not come again in the list"
    local list = STEP.labels()
    local classes, handed, same, differ = {}, {}, 0, 0
    for i, e in ipairs(list) do
        if i > 300 then break end
        local c = className(e.f) or "not valid"
        classes[c] = (classes[c] or 0) + 1
        if e.b ~= nil then
            local bc = className(e.b) or "not valid"
            handed[bc] = (handed[bc] or 0) + 1
        end
    end
    out.labels, out.labelClasses, out.handedBuildingClasses = #list, classes, handed
    local max = math.max(1, math.min(12, math.floor(tonumber(args.max) or 6)))
    out.rows = {}
    for i = 1, math.min(max, #list) do
        local row = STEP.describe(list[i])
        if row.handedIsTheLabelsOwn == true then same = same + 1 elseif row.handedIsTheLabelsOwn == false then differ = differ + 1 end
        out.rows[i] = row
    end
    out.handedBuildingIsTheLabelsOwn = { yes = same, no = differ }
    out.visibilityMeans = "0 visible, 1 collapsed, 2 hidden, 3 seen but deaf to clicks, 4 seen, itself deaf to clicks"
    if not S.hooked then out.note = "the hook is not registered (hook_once): no label can be at hand"
    elseif #list == 0 then out.note = S.listen and "no label came through the hook: is TAB held? (calls says whether the hook fires at all)" or "nobody listens: listen with on = true first" end
    STEP.note("look", #list .. " labels at hand, " .. #out.rows .. " read; the hook was called " .. S.calls .. " times")
    if S.manual and not S.passOn then PASS.open(0, CFG.LIST) end        -- (the list fills afresh for the next step)
    return out
end

-- the label a write step acts on: by the building's id, by the label's own name, else the first with a building of the player's
function STEP.pick(args)
    local list = STEP.labels()
    local first = nil
    for _, e in ipairs(list) do
        if isLabel(e.f) then
            local b = e.f.building
            if isBuilding(b) then
                local ok, f = pcall(factsOf, b, false)
                if ok then
                    if args.building ~= nil then
                        if f.id == args.building or f.place == args.building then return e.f, f end
                    elseif args.label ~= nil then
                        if shortName(e.f) == args.label then return e.f, f end
                    elseif f.mine then
                        return e.f, f
                    elseif not first then
                        first = { e.f, f }
                    end
                end
            end
        end
    end
    if first then return first[1], first[2] end
    return nil
end
-- a label found again by the path kept of it (never by a kept object)
function STEP.find(path)
    local ok, f = pcall(StaticFindObject, path)
    if ok and isLabel(f) then return f end
    return nil
end
function STEP.mark(args)
    local text = RULES.cut(type(args.text) == "string" and args.text or "Domesday", 40)
    if text == "" then text = "Domesday" end
    if args.go ~= true then
        return { ok = true, trial = S.trial, would = "on ONE label: StaticConstructObject(TextBlock, the label), SetFont and SetColorAndOpacity from the label's own name text, SetText(\"" .. text .. "\"), SetVisibility(3); then, under the label's name (the default): GetParent from buildingNameTxt upwards to the nearest VerticalBox and AddChildToVerticalBox there (centred), inside a Border of our own (SetBrush, SetBrushColor, SetPadding, SetContent) where the name's plate is the name's alone; with where = \"canvas\", or on a label without such a box: CanvasPanel_0:AddChild, and on the new slot SetAutoSize(true) and SetLayout (x, y, ax, ay place it by hand). A line goes to the log first. Where a text of ours is on the label already, only its words are set.",
            note = "add go = true to do it; needs hook_once and listen (on = true), with TAB held" }
    end
    if S.trial then return { ok = false, error = "a test text is still on a label: unmark_once first", trial = S.trial } end
    if S.passOn or (PASS.running() and S.armed) then return { ok = false, error = "the pass runs: it would write over a test text (try with on = false first)" } end
    if not S.hooked then return { ok = false, error = "the hook is not registered: hook_once first" } end
    -- where: "name" (under the label's name, in the label's own column: the place wanted since 2026-12-13) unless the
    -- step says "canvas" or places the text by hand (x, y, ax, ay are the canvas's numbers)
    if args.where ~= "name" and args.where ~= "canvas" then
        args.where = (tonumber(args.x) or tonumber(args.y) or tonumber(args.ax) or tonumber(args.ay)) and "canvas" or "name"
    end
    PASS.findPawn()
    local f, facts = STEP.pick(args)
    if not f then return { ok = false, error = "no label with a building is at hand" .. ((args.building or args.label) and " by that name" or "") .. ": listen (on = true), hold TAB, and run look" } end
    local canvas = W.canvas(f)
    if not canvas then return { ok = false, error = "the label has no CanvasPanel_0 that is a CanvasPanel" } end
    local before = tonumber(canvas:GetChildrenCount()) or 0
    local had = W.kept(f)
    if not had then had = W.ours(f, canvas) end
    local old = had and { text = had:GetText():ToString(), visibility = had:GetVisibility() } or nil
    local label = shortName(f)
    STEP.note("mark_once", "about to " .. (had and "set the words of our text" or (args.where == "name" and "make a TextBlock and add it under the label's name (the box the name stands in)" or "make a TextBlock and add it to the canvas")) .. " on " .. tostring(label) .. " (building " .. tostring(facts.id) .. "): \"" .. text .. "\"")
    local did, L = W.apply(f, text, args)
    if not did then return { ok = false, error = tostring(L) } end
    local path = f:GetFullName():match("^%S+%s+(.+)$")
    S.trial = { label = label, path = path, building = facts.id, text = text, made = did == "made", old = old, at = os.time(),
        place = type(L) == "table" and { x = L.x, y = L.y, alignX = L.ax, alignY = L.ay, from = L.from, slot = L.slot,
            home = L.home, level = L.level, plate = L.plate, notUnderTheName = L.notUnderTheName } or nil }
    local back = {}
    pcall(function()
        back.children = tonumber(canvas:GetChildrenCount()) or 0
        local mine, top = W.kept(f)
        if not mine then mine = W.ours(f, canvas); top = mine end
        if mine then back.text, back.visibility = mine:GetText():ToString(), top:GetVisibility() end
    end)
    return { ok = true, did = did, trial = S.trial, childrenBefore = before, readBack = back,
        note = "look at that building's label while TAB is held: do the words stand directly UNDER the building's name, centred on it, on a dark plate like the name's own, in the name's lettering, with the label's own name, counter and pictures where they stood, and covered by a neighbouring label no more than the name itself? (trial.place says which box they went into and whose plate they wear; look lists the boxes, and level = n chooses another.) Let go of TAB and hold it again: still there, and on the same building? unmark_once takes it away" }
end
function STEP.unmark(args)
    local t = S.trial
    if args.go ~= true then
        return { ok = true, trial = t, would = t and ("SetVisibility(1) on our text on " .. tostring(t.label) .. " (collapsed; it is not removed)" .. (t.old and ", after its old words are put back" or "")) or "nothing: no test text is on a label",
            note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no test text is on a label" } end
    local f = t.path and STEP.find(t.path) or nil
    local canvas = f and W.canvas(f) or nil
    local mine, top = nil, nil
    if f then mine, top = W.kept(f) end
    if not mine then mine = canvas and W.ours(f, canvas) or nil; top = mine end
    S.trial, S.trialBefore = nil, t
    if not mine then
        STEP.note("unmark_once", "the label or our text on it is gone; nothing to put back")
        return { ok = true, note = "the label or our text on it is gone; nothing to put back", trial = t }
    end
    STEP.note("unmark_once", "about to collapse our text on " .. tostring(t.label))
    if t.old and mine:GetText():ToString() == t.text then mine:SetText(FText(t.old.text)) end
    top:SetVisibility(CFG.COLLAPSED)
    local back = nil
    pcall(function() back = top:GetVisibility() end)
    return { ok = true, collapsed = true, readBackVisibility = back, trial = t }
end
function STEP.try(args)
    local on = args.on == true
    if args.go ~= true then
        return { ok = true, running = S.try == true, would = on and "let the whole pass run by itself until the game is closed or on = false: the frame handler and the 3-second timer are registered, and while TAB is down marks are written" or "end the watched run: every mark of ours is collapsed at once",
            note = "add go = true to do it" }
    end
    if on then
        if not S.hooked then return { ok = false, error = "the hook is not registered: hook_once first" } end
        if S.trial then return { ok = false, error = "a test text is still on a label: unmark_once first", trial = S.trial } end
        S.manual, S.listen = nil, false                   -- (listening by hand ends: the pass listens while TAB is down)
        PASS.clearList()
        S.broken, S.errors = nil, 0
        S.try = true
        local ok, why = PASS.arm()
        if not ok then S.try = nil; return { ok = false, error = why } end
        PASS.findPawn()
        S.day = today()
        STEP.note("try", "the watched run is on (until the game is closed)")
        return { ok = true, running = true, enabled = setting("ENABLED", true) ~= false,
            note = "hold TAB: marks should come within a second or two, follow the buildings, and go when TAB is let go. house_marks_status says what the pass did" }
    end
    S.try = nil
    if not ready() then PASS.quiet() end
    STEP.note("try", "the watched run is off; our marks were collapsed")
    return { ok = true, running = false }
end
function STEP.unhook(args)
    if args.go ~= true then
        return { ok = true, registered = S.hooked == true, would = "UnregisterHook(" .. HOOK .. ", the two numbers RegisterHook gave): the hook is gone until hook_once registers it again",
            risk = "UnregisterHook has never been called by this pack: not known whether this loader takes a hook on a Blueprint function away cleanly",
            note = "add go = true to do it; only if the hook costs frames" }
    end
    if not S.hooked then return { ok = false, error = "the hook is not registered" } end
    if S.trial then return { ok = false, error = "a test text is still on a label: unmark_once first", trial = S.trial } end
    if PASS.running() and S.armed then return { ok = false, error = "the pass runs and needs the hook (try with on = false ends a watched run)" } end
    if type(UnregisterHook) ~= "function" then return { ok = false, error = "the loader has no UnregisterHook" } end
    local ids = S.hookIds
    if type(ids) ~= "table" then return { ok = false, error = "RegisterHook gave no numbers for the hook: it cannot be named to the loader" } end
    S.listen, S.manual = false, nil
    PASS.clearList()
    STEP.note("unhook_once", "about to UnregisterHook(" .. HOOK .. ", " .. tostring(ids[1]) .. ", " .. tostring(ids[2]) .. ")")
    UnregisterHook(HOOK, ids[1], ids[2])
    S.hooked, S.hookIds = false, nil
    return { ok = true, registered = false, calls = S.calls, note = "run look in a few seconds: calls must stand still now" }
end
function STEP.run(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(STEP.LIST) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = { tab = PROVEN.tab, hook = PROVEN.hook, mark = PROVEN.mark, run = PROVEN.run, hp = PROVEN.hp, under = PROVEN.under },
            note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    if step == "tab" then return STEP.tab(args) end
    if step == "hook_once" then return STEP.hook(args) end
    if step == "listen" then return STEP.listen(args) end
    if step == "look" then return STEP.look(args) end
    if step == "mark_once" then return STEP.mark(args) end
    if step == "unmark_once" then return STEP.unmark(args) end
    if step == "try" then return STEP.try(args) end
    if step == "unhook_once" then return STEP.unhook(args) end
    return { ok = false, error = "no step " .. tostring(step) }
end

-- ---------------------------------------------------------------- house_marks_status
local function cmdStatus()
    local notProven = {}
    for _, k in ipairs({ "tab", "hook", "mark", "run" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local why = "it runs: marks are written while TAB is down"
    if S.broken then why = "stopped for this run: " .. tostring(S.broken)
    elseif setting("ENABLED", true) == false then why = "switched off (the setting ENABLED)"
    elseif S.try == true and not ready() then why = "a watched run is on (the step try)"
    elseif not ready() then why = "not proven in play yet: " .. table.concat(notProven, ", ") .. ". It does nothing by itself; house_marks_step lists the watched tests"
    elseif not S.hooked then why = "waiting for the hook: " .. tostring(S.hookWait or "not tried yet") end
    local live, marked = 0, 0
    for _, e in pairs(S.live) do live = live + 1; if e.text ~= "" then marked = marked + 1 end end
    local kinds = {}
    for _, k in ipairs({ "MARK_FIRE", "MARK_PAUSED", "MARK_SKILL", "MARK_OTHERS" }) do kinds[k] = setting(k, true) ~= false end
    kinds.MARK_DAMAGED = PROVEN.hp == true and setting("MARK_DAMAGED", true) ~= false
    return {
        ok = true, feature = "house_marks", enabled = setting("ENABLED", true) ~= false,
        proven = { tab = PROVEN.tab, hook = PROVEN.hook, mark = PROVEN.mark, run = PROVEN.run, hp = PROVEN.hp, under = PROVEN.under },
        actsByItself = PASS.running() and S.armed == true, why = why, watchedRun = S.try == true,
        wouldDo = "while TAB is held: one quiet text under a building's label, two marks at most (on fire; what other plugins ask; damaged, once hp is proven; paused; the workers' rank from apprentice up), for the player's own buildings; collapsed when TAB is let go",
        kinds = kinds,
        hook = { registered = S.hooked == true, canBeTakenAway = type(S.hookIds) == "table", error = S.hookError or "none", calls = S.calls, handedOver = S.noted, listening = S.listen == true, listeningByHand = S.manual == true },
        tab = { down = S.tab == true, pawnKept = valid(S.pawn), holds = S.stats.holds },
        pass = { labelsThisHold = live, withAMark = marked, looksAtLabels = S.stats.looked, textsMade = S.stats.made, textsWritten = S.stats.written,
            textsCollapsed = S.stats.collapsed, notALabel = S.stats.notLabels or 0, labelsWithoutABuilding = S.stats.noBuilding or 0, failuresInARow = S.errors or 0 },
        service = { marksKept = MARKS.count(), marks = MARKS.list(), day = today() or "no game" },
        tabLooks = S.tabLooks or "none", trial = S.trial or S.trialBefore or "none",
        underTheName = S.underBroken or (PROVEN.under and "the pass puts its marks under the label's name" or "only the step mark_once uses it (not proven in play)"),
        lastStep = S.lastStep or "none", lastWorldChange = S.world or "none", lastError = S.lastError or "none",
        theGameSaysItself = "a house's missing food, fuel, water, clothes, church and tavern; a workplace's families; living space; oxen; building progress (so none of these is a mark of ours)",
    }
end
if Bridge.TESTKIT then S.test = { PROVEN = PROVEN, CFG = CFG, RULES = RULES, MARKS = MARKS, PASS = PASS, W = W, ready = ready } end   -- (for the desk tests of tools\testkit: seen only there)

return {
    name = "house_marks",
    title = "Marks on building labels",
    version = "0.1.0",
    api = "1",
    about = "While you hold TAB, a building's label can say in a word or two what needs your eye: on fire, paused, or how skilled its workers are. Still being tested: it shows nothing yet.",
    author = "Domesday",

    -- Every row stays out of the game (hide: the editor still shows it) until the whole pass is proven in play: a
    -- switch that does nothing is not shown to the player.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not ready(),
            text = "While you hold TAB, building labels carry short marks. Off: the labels are the game's own." },
        MARK_FIRE = { type = "bool", default = true, order = 1, hide = not ready(), group = "Which marks",
            label = "Buildings on fire", text = "The label of a burning building says so." },
        MARK_PAUSED = { type = "bool", default = true, order = 2, hide = not ready(), group = "Which marks",
            label = "Paused buildings", text = "The label of a building whose work you have paused says so." },
        MARK_SKILL = { type = "bool", default = true, order = 3, hide = not ready(), group = "Which marks",
            label = "Skill of the workers", text = "A workplace's label names the rank of its workers, from apprentice up. It needs Worker experience." },
        MARK_DAMAGED = { type = "bool", default = true, order = 4, hide = not (ready() and PROVEN.hp == true), group = "Which marks",
            label = "Damaged buildings", text = "The label of a building that has taken damage says so." },
        MARK_OTHERS = { type = "bool", default = true, order = 5, hide = not ready(), group = "Which marks",
            label = "Marks from other mods", text = "Other mods of this pack may put a word on a building's label for some days." },
    },

    start = function(api)
        API = api
        S.broken, S.errors = nil, 0                       -- (a restart is a fresh try for the pass)
        S.underBroken = nil                               -- (and for the place under the label's name)
        S.armed = false
        api.provide("house_marks.mark", function(req)
            local ok, a, b = pcall(MARKS.mark, req)
            if ok then return a, b end
            return false, tostring(a)
        end)
        api.provide("house_marks.unmark", function(req)
            local ok, a, b = pcall(MARKS.unmark, req)
            if ok then return a, b end
            return false, tostring(a)
        end)
        api.provide("house_marks.marks", function() return MARKS.list() end)
        -- the bus says a building is gone: a mark kept for its place goes with it (plain values, no game call)
        local function gone(d) if type(d) == "table" and d.x ~= nil and d.y ~= nil then MARKS.dropPlace(tostring(d.x) .. "," .. tostring(d.y)) end end
        api.on("building.gone", gone)
        api.on("building.abandoned", gone)
        -- a save was loaded or the date was moved: the marks asked through the service are of another day or another game
        local function other() PASS.worldGone("a save was loaded or the date was moved"); S.marks = {} end
        api.on("game.loaded", other)
        api.on("day.jump", other)
        api.command("status", cmdStatus)
        api.command("step", function(args)
            local ok, r = pcall(STEP.run, args)
            if ok then return r end
            fail("step: " .. tostring(r))
            return { ok = false, error = tostring(r) }
        end)
        -- by itself only when every part is proven in play (or a watched run was started in this run of the game),
        -- and only while it is switched on (a changed setting starts the plugin again)
        if (ready() or S.try == true) and setting("ENABLED", true) ~= false then
            local ok, why = PASS.arm()
            if not ok then fail(why) end
        end
    end,

    -- another save was loaded: nothing kept of the old world is used again (no game call here)
    reloaded = function(api)
        PASS.worldGone("a save was loaded")
        S.marks = {}
    end,

    -- switched off, reloaded, or a setting changed: nothing of ours stays on a label (a test text too), and the hook
    -- only counts from here on
    stop = function(api)
        if S.trial then pcall(STEP.unmark, { go = true }) end
        pcall(PASS.quiet)
        S.manual, S.listen = nil, false
        PASS.clearList()
        S.armed = false
    end,
}
