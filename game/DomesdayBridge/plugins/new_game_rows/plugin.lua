-- Rules on the New Game screen: a Domesday plugin (it runs once it is named in Scripts\plugins_builtin.txt or in
-- plugins\plugins.txt; it is in neither yet).
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below, all of
-- it false: until a part was watched in play the plugin does nothing but answer its two commands, and the manual
-- steps of new_game_rows_step make the live looks, one a request.
--
-- The wish: today a player sets the mod's rules only on the Mods tab of the game's Settings screen, which many never
-- open. So the three or four rules that change a whole game stand, as a short block "Masterwork", at the end of the
-- settings list of the game's own New Game screen, each with the game's own arrow selector.
--
-- The method is another mod's (Starting Resources; knowledge\techniques\rows-on-the-new-game-setup-screen.md), in
-- our own code: no pak, no widget class of our own. The block is a VerticalBox added as the LAST child of the
-- screen's SettingsScrollBox: the game's header bar (W_Menu_HeaderBar_C), one row for each rule (a caption and the
-- game's arrow selector, W_MenuSpinner_C), and one quiet line of text. No click is bound and nothing is hooked on a
-- selector: the choice is read by looking (GetCurrentIndex, a whole number; never the option's text).
--
-- WHAT A CHOICE DOES, AND WHEN. Nothing, until the player starts the game. Then each rule whose row differs from the
-- setting is written through Bridge.commands.settings_set, the very road the Mods tab takes (data\settings, then
-- that feature restarts). Leaving the screen without starting writes nothing, and the rows show the settings again.
--
-- THE SETTINGS ARE THE INSTALLATION'S, NOT A SAVE'S. A rule chosen here for a new game is the mod's setting from
-- then on: it also holds for every other game the player has, the saved ones too, until it is changed again here or
-- in Settings, Mods. The block says so in its own line (HINT); no text of this plugin may pretend otherwise.
--
-- WHICH RULES (each an existing setting, with the label and the choice labels it already has on the Mods tab):
--   weather.LEVEL                       "How hard the weather is": Off, Harsh, Brutal, Extreme
--   plugin_fair_fight.FEED_HIS_ARMY     "Other lords' armies need food": Off, On
--   plugin_fair_fight.HONEST_COIN       "The baron pays his companies from coin he earned": Off, On
--   plugin_herds.ENABLED                "Hidden herds": Off, On
-- Provisions is left out on purpose: its own description says it is not in force yet, and a row here would be a
-- switch that does nothing. A row is also left out while its mod is switched off (see NG.offer).
--
-- THE MENU'S RULES KEPT HERE:
--   * LoadAsset is never called. The classes used are in memory whenever a New Game screen exists (the screen holds
--     a header bar, selectors and the game's text box itself), and each is looked up with StaticFindObject and
--     checked before the first widget is made. A class that is not found: nothing is built, and the status says so.
--   * No delegate is bound, to a new widget or to an old one (knowledge\crash-rules\binding-a-delegate-to-a-new-widget.md).
--   * The one hook (the menu's startNewGame) does nothing but count and put work on the mod's own queue.
--   * A widget is never kept in a variable past the call: screens and blocks are remembered by full name and looked
--     up again; an object's class is checked before a field of it is read; a child is asked for only below the count.
--   * Nothing runs on a timer of the loader: the 3-second pass is the platform's, the quick look is Bridge.after.
--     Settings are written only from that queue, never from inside the platform's own pass over its timers.
--
-- WHAT IS NOT KNOWN UNTIL SOMEBODY LOOKS (each line is one switch of PROVEN):
--   look   what the open screen holds: that SettingsScrollBox is a scroll box whose children are the game's rows and
--          headers, that the Play button is not inside it, and that "is it on screen" (the walk up through the
--          parents, knowledge\techniques\is-a-widget-really-on-screen.md) says yes when the player sees it.
--   rows   that the block can be made and removed: Create of the two game classes outside their own screen's
--          making, the boxes, the texts, UpdateOptions with a list of ours, SelectIndex; that it stands under the
--          game's last row and moves nothing; that the arrows turn. Where it stands at 1920x1080 and 1280x720.
--   style  that the lettering copied from the game's own row (SetFont with the font of entry_aggressiveness.Text,
--          its colours) is safe and looks right. Without it a caption is the game's own text box, as on the Mods tab.
--   read   that GetCurrentIndex of a selector of ours follows the arrows.
--   flag   that the menu's StartingNewGame turns true where the quick look can see it before the map loads.
--   hook   that a hook on mainMenu_widget_C:startNewGame is safe and comes when Play is pressed, and only then.
-- The automatic part needs look, rows, read and one of flag and hook.

local NAME = "new_game_rows"
local PROVEN = { look = false, rows = false, style = false, read = false, flag = false, hook = false }

Bridge.G[NAME] = type(Bridge.G[NAME]) == "table" and Bridge.G[NAME] or {}
local S = Bridge.G[NAME]
S.blocks = type(S.blocks) == "table" and S.blocks or {}      -- full name of a New Game screen -> our block on it (plain values)
S.gen = tonumber(S.gen) or 0
local SET, API = {}, nil
local NG = {}

local SETUP = "mainMenu_GameSetup_C"
local MENU = "mainMenu_widget_C"
local START_FN = "/Game/UI/Main_Menu/mainMenu_widget.mainMenu_widget_C:startNewGame"
local HEADER_PATH = "/Game/UI/Game_Setup/W_Menu_HeaderBar.W_Menu_HeaderBar_C"
local SPINNER_PATH = "/Game/UI/Game_Setup/W_MenuSpinner.W_MenuSpinner_C"
local TEXT_PATH = "/Game/Translation/localizedTextBox.localizedTextBox_C"
local LIB = "/Script/UMG.Default__WidgetBlueprintLibrary"
local TEXTBLOCK = "/Script/UMG.TextBlock"                 -- the engine's text block, and what is made from it
local GAMETEXT = "/Script/ManorLords.MLTextBlock"         -- the game's own text block (a selector's label, a row's caption)
local HEADER_CLASS, SPINNER_CLASS, TEXT_CLASS, ENTRY_CLASS = "W_Menu_HeaderBar_C", "W_MenuSpinner_C", "localizedTextBox_C", "W_Menu_GameSetupSettingEntry_C"
local LIST_CLASSES = { CommonHierarchicalScrollBox = true, ScrollBox = true }
local FAST_MS = 250            -- the quick look while the title menu is up (the mod's own queue runs every 0.25 s there)
local SLOW_S = 2               -- how often the rows of a screen that is out of sight are set to the present settings
local GRACE_S = 2              -- a choice is kept this long after its screen went out of sight, for a start seen late
local DIM = { SpecifiedColor = { R = 0.78, G = 0.74, B = 0.66, A = 1.0 }, ColorUseRule = 0 }

-- Sizes in the screen's own units, from the other mod's rows (its author looked at them at 1536 x 864): a header 40
-- high with 12 above and 5 below, rows 36 high with 14 at each side, the caption on 0.48 of the width and the
-- selector on 0.52. A row may grow (a least height, not a fixed one), so a long caption wraps instead of being cut.
local LAYOUT = { headerTop = 12.0, headerBottom = 5.0, headerHeight = 40.0, rowHeight = 36.0, rowSide = 14.0,
    captionShare = 0.48, selectorShare = 0.52, captionLeft = 48.0, captionRight = 8.0, selectorLeft = 6.0, selectorRight = 8.0,
    hintLeft = 62.0, hintRight = 12.0, hintTop = 4.0, hintBottom = 6.0, captionSize = 16, hintSize = 13 }

local HEADER = "Masterwork"
local HINT = "Set when you start the game. These are the mod's own settings: they then hold for all your games, saved ones too. Change them at any time in Settings, Mods."
local OFF_ON = { { false, "Off" }, { true, "On" } }
-- THE ONE PLACE TO EXTEND. id: our name for the row; plugin: the mod's folder; module, key: the setting, as the Mods
-- tab writes it; label and the choice labels: the words the Mods tab already shows (already in the language files);
-- needs: a setting that must be true for the rule to do anything.
local ROWS = {
    { id = "weather", plugin = "weather", module = "weather", key = "LEVEL", label = "How hard the weather is",
        options = { { "off", "Off" }, { "harsh", "Harsh" }, { "brutal", "Brutal" }, { "extreme", "Extreme" } },
        needs = { "weather", "ENABLED" } },
    { id = "food", plugin = "fair_fight", module = "plugin_fair_fight", key = "FEED_HIS_ARMY", label = "Other lords' armies need food", options = OFF_ON },
    { id = "coin", plugin = "fair_fight", module = "plugin_fair_fight", key = "HONEST_COIN", label = "The baron pays his companies from coin he earned", options = OFF_ON },
    { id = "herds", plugin = "herds", module = "plugin_herds", key = "ENABLED", label = "Hidden herds", options = OFF_ON },
}
local ROW_BY_ID = {}
for _, r in ipairs(ROWS) do ROW_BY_ID[r.id] = r end

-- ---------------------------------------------------------------- small helpers
local function valid(x)
    if x == nil or x == false then return false end
    local ok, v = pcall(function() return x:IsValid() end)
    return ok and v == true
end
-- a text in the player's language (this plugin's own words from plugins\new_game_rows\lang\<lang>.lua once a
-- translation round has made them; the labels borrowed from the Mods tab are found in the files that hold them)
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, NAME); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function language()
    local D = Bridge.Domesday
    if D and D.lang then local ok, l = pcall(D.lang); if ok and type(l) == "string" then return l end end
    return "en_US"
end
function NG.classOf(x)
    local ok, n = pcall(function() return x:GetFullName() end)
    return ok and type(n) == "string" and (n:match("^(%S+)") or "") or ""
end
function NG.is(x, class) return valid(x) and NG.classOf(x) == class end
-- is it of this engine or game class, or of one made from it? (path: the class, as "/Script/UMG.TextBlock")
function NG.kind(x, path)
    if not valid(x) then return false end
    local c = StaticFindObject(path)
    if not valid(c) then return false end
    local ok, r = pcall(function() return x:IsA(c) end)
    return ok and r == true
end
function NG.short(full) return tostring(full):match("[^.:]+$") or tostring(full) end
-- child number i (from 0) of a box, or nil: never asked for at or past the count; class: what it must be
function NG.child(w, i, class)
    if not valid(w) then return nil end
    local n = tonumber(w:GetChildrenCount()) or 0
    if i < 0 or i >= n then return nil end
    local c = w:GetChildAt(i)
    if not valid(c) then return nil end
    if class and NG.classOf(c) ~= class then return nil end
    return c
end
function NG.note(step, text)
    S.lastStep = step .. ": " .. text
    S.lastStepAt = os.time()
    Bridge.log(NAME .. ": " .. step .. ": " .. text)              -- the mod's own log file; nothing the player sees
end
function NG.fail(what, e)
    S.errors = (S.errors or 0) + 1
    S.lastError = what .. ": " .. tostring(e)
end
local function atTheMenu() return API ~= nil and API.view.calendar() == nil end

function NG.ready() return PROVEN.look == true and PROVEN.rows == true and PROVEN.read == true and (PROVEN.flag == true or PROVEN.hook == true) end
-- the automatic part: proven, or a watched run of it (the step watch_try; it lasts until the game is closed)
function NG.auto() return (NG.ready() or S.try == true) and SET.ENABLED ~= false and not S.broken end

-- ---------------------------------------------------------------- the settings, as the Mods tab reads and writes them
-- module -> key -> { value, default, kind }: the same answer the Mods tab and the editor read
function NG.settingsNow()
    local by = {}
    local fn = Bridge.commands and Bridge.commands.settings_list
    if type(fn) ~= "function" then return by end
    local ok, r = pcall(fn)
    if ok and type(r) == "table" then
        for _, m in ipairs(r.modules or {}) do
            local t = {}
            for _, s in ipairs(m.settings or {}) do t[s.key] = s end
            by[m.module] = t
        end
    end
    return by
end
-- a mod the player has switched off, or that failed: its rule would be a switch that does nothing
function NG.pluginOff(name)
    local P = Bridge.G and Bridge.G.plug
    local rec = type(P) == "table" and type(P.list) == "table" and P.list[name] or nil
    if type(rec) ~= "table" then return false end                  -- (not known here: whether the setting is there decides)
    return rec.state ~= "running" and rec.state ~= "reloading" and rec.state ~= "starting"
end
-- The rules that can be offered now, in their order: { row, value, index (the value's place among its choices,
-- from 1), default }; and the ones left out, each with the reason. only: one row's id (a manual step's small try).
function NG.offer(only, by)
    by = by or NG.settingsNow()
    local list, out = {}, {}
    for _, r in ipairs(ROWS) do
        local s = by[r.module] and by[r.module][r.key]
        local why, index = nil, nil
        if only and r.id ~= only then why = "not asked for"
        elseif NG.pluginOff(r.plugin) then why = "its mod is switched off"
        elseif type(s) ~= "table" then why = "its setting was not found (" .. r.module .. "." .. r.key .. ")"
        elseif r.needs then
            local need = by[r.needs[1]] and by[r.needs[1]][r.needs[2]]
            if not (type(need) == "table" and need.value == true) then why = "its mod is not active (" .. r.needs[1] .. "." .. r.needs[2] .. " is off)" end
        end
        if not why then
            for i, o in ipairs(r.options) do if o[1] == s.value then index = i end end
            if not index then why = "its value (" .. tostring(s.value) .. ") is not one of the choices here" end
        end
        if why then out[#out + 1] = r.id .. ": " .. why
        else list[#list + 1] = { row = r, value = s.value, index = index, default = s.default } end
    end
    return list, out
end
function NG.offerKey(list)
    local ids = {}
    for i, o in ipairs(list) do ids[i] = o.row.id end
    return table.concat(ids, ",")
end
-- Write the choices that differ from the settings: values = { id = value }. Each through settings_set, the Mods
-- tab's own road; a value equal to the default is sent as a reset, as the Mods tab does, so the settings file keeps
-- only real changes. Answers what it did: { at, why, changes = { { id, setting, from, to, ok, error } } }.
function NG.commit(values, why)
    local by = NG.settingsNow()
    local done = { at = os.time(), why = why, changes = {} }
    for _, r in ipairs(ROWS) do
        local v = values[r.id]
        local s = by[r.module] and by[r.module][r.key]
        if v ~= nil and type(s) == "table" and type(v) == type(s.value) and s.value ~= v then
            local args = { module = r.module, key = r.key, value = v }
            if s.default ~= nil and s.default == v then args = { module = r.module, key = r.key, reset = true } end
            local c = { id = r.id, setting = r.module .. "." .. r.key, from = s.value, to = v, ok = false }
            Bridge.log(NAME .. ": " .. tostring(why) .. ": " .. c.setting .. " " .. tostring(c.from) .. " -> " .. tostring(v))
            local ok, res = pcall(Bridge.commands.settings_set, args)
            if ok and type(res) == "table" and res.ok then c.ok = true; S.sets = (S.sets or 0) + 1
            else c.error = tostring(ok and type(res) == "table" and res.error or res); NG.fail("settings_set " .. c.setting, c.error) end
            done.changes[#done.changes + 1] = c
        end
    end
    return done
end

-- ---------------------------------------------------------------- finding the screen (nothing is kept)
-- every live New Game screen: { { w, full } }
function NG.screens()
    local out = {}
    for _, w in ipairs(FindAllOf(SETUP) or {}) do
        if valid(w) then
            local full = w:GetFullName()
            if full:find("^" .. SETUP .. " ") and not full:find("Default__", 1, true) then out[#out + 1] = { w = w, full = full } end
        end
    end
    return out
end
-- the settings list of a screen, or nil and why
function NG.listOf(setup)
    local sb = setup.SettingsScrollBox
    if not valid(sb) then return nil, "the screen has no SettingsScrollBox" end
    local c = NG.classOf(sb)
    if not LIST_CLASSES[c] then return nil, "SettingsScrollBox is a " .. c .. ", not a scroll box" end
    return sb
end
-- Is this widget really on screen? The walk up through its parents (IsVisible alone answers for the widget alone).
-- true, false, or nil when it cannot tell; and a word on why. Every handle is checked before the next call on it.
function NG.onScreen(w)
    for _ = 1, 40 do
        if not valid(w) then return false, "a handle to nothing" end
        local full = w:GetFullName()
        local cls = full:match("^(%S+)") or ""
        local okV, vis = pcall(function() return w:IsVisible() end)
        if not okV then return nil, "IsVisible failed on a " .. cls end
        if vis ~= true then return false, "a " .. cls .. " is not visible" end
        local user = cls:find("_C$") ~= nil                             -- only a blueprint widget can be in the viewport itself
        if user then
            local okI, inV = pcall(function() return w:IsInViewport() end)
            if okI and inV == true then return true, "a " .. cls .. " is in the viewport" end
        end
        local parent = nil
        pcall(function() parent = w:GetParent() end)
        if valid(parent) then
            if NG.classOf(parent) == "WidgetSwitcher" then
                local act = nil
                pcall(function() act = parent:GetActiveWidget() end)
                if not (valid(act) and act:GetFullName() == full) then return false, "a switcher shows another page" end
            end
            w = parent
        else
            -- the root of some widget's own tree: the tree's owner is the next one up
            local tree = nil
            pcall(function() tree = w:GetOuter() end)
            if not (valid(tree) and NG.classOf(tree) == "WidgetTree") then return false, "a " .. cls .. " hangs in nothing" end
            local owner = nil
            pcall(function() owner = tree:GetOuter() end)
            if not (valid(owner) and NG.classOf(owner):find("_C$")) then return false, "a tree without a live owner" end
            w = owner
        end
    end
    return false, "more than 40 steps up"
end
function NG.open(setup)
    local on, why = NG.onScreen(setup)
    if on == nil then                                                   -- cannot tell: the widget's own word
        local ok, v = pcall(function() return setup:IsVisible() end)
        on = ok and v == true
    end
    return on, why
end
-- the live title menus (one, as seen in the header listing): for the StartingNewGame look
function NG.menus()
    local out = {}
    for _, m in ipairs(FindAllOf(MENU) or {}) do
        if valid(m) then
            local full = m:GetFullName()
            if full:find("^" .. MENU .. " ") and not full:find("Default__", 1, true) then out[#out + 1] = m end
        end
    end
    return out
end
function NG.startFlag()
    for _, m in ipairs(NG.menus()) do
        if m.StartingNewGame == true then return true end
    end
    return false
end

-- ---------------------------------------------------------------- our block: finding its parts again
-- our block's root among the list's children, by the name it was made with, or nil
function NG.rootOf(sb, B)
    local n = tonumber(sb:GetChildrenCount()) or 0
    for i = 0, n - 1 do
        local c = sb:GetChildAt(i)
        if valid(c) and c:GetFullName() == B.root then return (NG.classOf(c) == "VerticalBox") and c or nil, i, n end
    end
    return nil
end
-- row i (from 1): its caption and its selector, each checked; child 0 of the block is the header
function NG.rowAt(root, B, i)
    local size = NG.child(root, i, "SizeBox")
    local line = size and NG.child(size, 0, "HorizontalBox")
    if not line then return nil end
    local cap, sp = NG.child(line, 0), NG.child(line, 1, SPINNER_CLASS)
    if sp and B.rows[i] and sp:GetFullName() ~= B.rows[i].selector then sp = nil end
    return cap, sp
end
-- the text block a text of ours is written on: the game's text box holds one, a plain text block is one
function NG.textBlockOf(w)
    if not valid(w) then return nil end
    if NG.classOf(w) ~= TEXT_CLASS then return NG.kind(w, TEXTBLOCK) and w or nil end
    local tb = w.TextBlock_16
    return NG.kind(tb, TEXTBLOCK) and tb or nil
end
-- Our texts, written where they do not stand (at the making, and again whenever the game's text box has put its
-- own back: it translates a key of its own when it is first drawn). Answers how many were written.
function NG.texts(root, B)
    local n = 0
    local function put(w, s, wrap, colour)
        local tb = NG.textBlockOf(w)
        if not tb or tb:GetText():ToString() == s then return end
        tb:SetText(FText(s))
        if wrap then pcall(function() tb:SetAutoWrapText(true) end) end
        if colour then pcall(function() tb:SetColorAndOpacity(colour) end) end
        n = n + 1
    end
    local head = NG.child(root, 0, HEADER_CLASS)
    if head then put(head.localizedTextBox, B.texts.header, false, nil) end
    for i = 1, #B.rows do
        local cap = NG.rowAt(root, B, i)
        if cap then put(cap, B.texts.captions[i], true, nil) end
    end
    local hint = NG.child(root, #B.rows + 1, TEXT_CLASS)
    if hint then put(hint, B.texts.hint, true, DIM) end
    if n > 0 then S.textsWritten = (S.textsWritten or 0) + n end
    return n
end
-- what the selectors of a block show: { id = value }, or nil and why (one that cannot be read spoils the answer:
-- half a choice is never written)
function NG.read(root, B)
    local values = {}
    for i, r in ipairs(B.rows) do
        local row = ROW_BY_ID[r.id]
        local _, sp = NG.rowAt(root, B, i)
        if not (row and sp) then return nil, "the selector of " .. tostring(r.id) .. " was not found" end
        local n, idx = tonumber(sp:GetNumOptions()), tonumber(sp:GetCurrentIndex())
        if n ~= #row.options or not idx or idx ~= math.floor(idx) or idx < 0 or idx >= n then
            return nil, "the selector of " .. r.id .. " says index " .. tostring(idx) .. " of " .. tostring(n)
        end
        values[r.id] = row.options[idx + 1][1]
    end
    return values
end
-- the selectors set to the present settings (a screen out of sight, or one that has just come up)
function NG.show(root, B, by)
    by = by or NG.settingsNow()
    for i, r in ipairs(B.rows) do
        local row = ROW_BY_ID[r.id]
        local s = row and by[row.module] and by[row.module][row.key]
        local _, sp = NG.rowAt(root, B, i)
        if type(s) == "table" and sp then
            for k, o in ipairs(row.options) do
                if o[1] == s.value and tonumber(sp:GetCurrentIndex()) ~= k - 1 then
                    sp:SelectIndex(k - 1)
                    S.shown = (S.shown or 0) + 1
                end
            end
        end
    end
end

-- ---------------------------------------------------------------- our block: making and removing
local function engine(class, tree)
    local c = StaticFindObject("/Script/UMG." .. class)
    if not valid(c) then error("the engine's " .. class .. " class was not found") end
    local w = StaticConstructObject(c, tree)
    if not valid(w) then error("no " .. class .. " could be made") end
    return w
end
local function game(path, what)
    local lib, pc, cls = StaticFindObject(LIB), FindFirstOf("PlayerController"), StaticFindObject(path)     -- never LoadAsset
    if not (valid(lib) and valid(pc) and valid(cls)) then error(what .. " could not be made: its class, the widget library or the player controller is missing") end
    local w = lib:Create(pc, cls, pc)
    if not valid(w) then error(what .. " could not be made") end
    return w
end
local function slot(s, fn) if valid(s) then pcall(fn, s) end end
-- a colour of the game's, copied to plain numbers at once
local function colourOf(c)
    local sc = c.SpecifiedColor
    return { SpecifiedColor = { R = tonumber(sc.R) or 1.0, G = tonumber(sc.G) or 1.0, B = tonumber(sc.B) or 1.0, A = tonumber(sc.A) or 1.0 },
        ColorUseRule = tonumber(c.ColorUseRule) or 0 }
end
-- the game's own row whose lettering is copied (style): its caption and its selector, each checked, or nil
function NG.sample(setup)
    local e = setup.entry_aggressiveness
    if not NG.is(e, ENTRY_CLASS) then return nil end
    local text, sp = e.Text, e.Spinner
    if not (NG.kind(text, GAMETEXT) and NG.is(sp, SPINNER_CLASS)) then return nil end
    return { text = text, selector = sp }
end
-- What is not in memory of what a block needs (an empty list: all there). Reads only.
function NG.missing()
    local out = {}
    for _, p in ipairs({ HEADER_PATH, SPINNER_PATH, TEXT_PATH, LIB, "/Script/UMG.VerticalBox", "/Script/UMG.HorizontalBox", "/Script/UMG.SizeBox", TEXTBLOCK, GAMETEXT }) do
        if not valid(StaticFindObject(p)) then out[#out + 1] = p end
    end
    if not valid(FindFirstOf("PlayerController")) then out[#out + 1] = "a player controller" end
    return out
end
-- The block, made on one screen. opts: style (copy the lettering of the game's own row), only (one row's id).
-- Answers the block's record (plain values), or nil and why; on any failure what was made is taken out again.
function NG.build(setup, full, opts)
    opts = opts or {}
    local tree = setup.WidgetTree
    if not NG.is(tree, "WidgetTree") then return nil, "the screen has no widget tree" end
    local sb, why = NG.listOf(setup)
    if not sb then return nil, why end
    local list, out = NG.offer(opts.only)
    if #list == 0 then return nil, "no rule can be offered (" .. table.concat(out, "; ") .. ")" end
    local missing = NG.missing()
    if #missing > 0 then return nil, "not in memory, and never loaded by this mod: " .. table.concat(missing, ", ") end
    local sample = opts.style and NG.sample(setup) or nil
    if opts.style and not sample then return nil, "the game's own row to copy the lettering from was not found (entry_aggressiveness)" end
    local B = { screen = full, lang = language(), offer = NG.offerKey(list), style = opts.style == true, rows = {},
        texts = { header = T(HEADER), captions = {}, hint = T(HINT) }, builtAt = os.time(), childrenBefore = tonumber(sb:GetChildrenCount()) or 0 }
    local root = nil
    local ok, e = pcall(function()
        root = engine("VerticalBox", tree)
        sb:AddChild(root)                              -- in the list before anything else is made: a widget with a parent is kept alive
        B.root = root:GetFullName()
        local head = game(HEADER_PATH, "the header bar")
        slot(root:AddChild(head), function(s) s:SetPadding({ Left = 0.0, Top = LAYOUT.headerTop, Right = 0.0, Bottom = LAYOUT.headerBottom }) end)
        pcall(function() head:adjustHeight(LAYOUT.headerHeight) end)
        for i, o in ipairs(list) do
            local r = o.row
            local size = engine("SizeBox", tree)
            slot(root:AddChild(size), function(s) s:SetPadding({ Left = LAYOUT.rowSide, Top = 0.0, Right = LAYOUT.rowSide, Bottom = 0.0 }) end)
            size:SetMinDesiredHeight(LAYOUT.rowHeight)
            local line = engine("HorizontalBox", tree)
            size:AddChild(line)
            -- the caption: the game's own text box, as the rows of the Mods tab; with style, a plain text block that
            -- takes the font and the colour of the game's own row
            local cap = nil
            if sample then
                cap = engine("TextBlock", tree)
                cap:SetFont(sample.text.Font)
                cap:SetColorAndOpacity(colourOf(sample.text.ColorAndOpacity))
            else
                cap = game(TEXT_PATH, "a caption")
                pcall(function() cap.FontSize = LAYOUT.captionSize end)
            end
            slot(line:AddChild(cap), function(s)
                s:SetSize({ SizeRule = 1, Value = LAYOUT.captionShare }); s:SetVerticalAlignment(2)
                s:SetPadding({ Left = LAYOUT.captionLeft, Top = 0.0, Right = LAYOUT.captionRight, Bottom = 0.0 })
            end)
            B.texts.captions[i] = T(r.label)
            local sp = game(SPINNER_PATH, "an arrow selector")
            slot(line:AddChild(sp), function(s)
                s:SetSize({ SizeRule = 1, Value = LAYOUT.selectorShare }); s:SetVerticalAlignment(2)
                s:SetPadding({ Left = LAYOUT.selectorLeft, Top = 0.0, Right = LAYOUT.selectorRight, Bottom = 0.0 })
            end)
            sp.bAllowWrapping = true
            -- (the choice labels are in the player's language already: the selector's label must not translate them again)
            local lab = sp.Label
            local ours = NG.kind(lab, GAMETEXT)
            if ours then lab.bLocalizedText = false end
            if sample then
                sp.TextColor = colourOf(sample.selector.TextColor)
                local from = sample.selector.Label
                if ours and NG.kind(from, GAMETEXT) then lab:SetColorAndOpacity(colourOf(from.ColorAndOpacity)) end
            end
            local choices = {}
            for k, c in ipairs(r.options) do choices[k] = { Label = FText(T(c[2])), Value = tostring(c[1]) } end
            sp:UpdateOptions(choices, false)
            sp:SelectIndex(o.index - 1)
            B.rows[i] = { id = r.id, selector = sp:GetFullName(), shown = o.value }
        end
        local hint = game(TEXT_PATH, "the line under the rows")
        pcall(function() hint.FontSize = LAYOUT.hintSize end)
        pcall(function() hint.Italic = true end)
        slot(root:AddChild(hint), function(s) s:SetPadding({ Left = LAYOUT.hintLeft, Top = LAYOUT.hintTop, Right = LAYOUT.hintRight, Bottom = LAYOUT.hintBottom }) end)
        NG.texts(root, B)
    end)
    if not ok then
        if valid(root) then pcall(function() root:RemoveFromParent() end) end
        return nil, tostring(e)
    end
    S.built = (S.built or 0) + 1
    return B
end
-- our block taken out of a screen's list (true when it was there)
function NG.remove(sb, B)
    local root = NG.rootOf(sb, B)
    if not root then return false end
    root:RemoveFromParent()
    S.removed = (S.removed or 0) + 1
    return true
end
function NG.removeAll()
    if next(S.blocks) == nil then S.pending = nil; return end          -- (none of ours anywhere: nothing is looked for)
    for _, e in ipairs(NG.screens()) do
        local B = S.blocks[e.full]
        if B then
            local sb = NG.listOf(e.w)
            if sb then pcall(NG.remove, sb, B) end
        end
    end
    S.blocks, S.pending = {}, nil
end

-- ---------------------------------------------------------------- the automatic part
-- The player started the game (seen by the flag or told by the hook): the choice that waits is written, once.
function NG.started(why)
    local p = S.pending
    S.lastStart = { at = os.time(), why = why, choiceWaited = p ~= nil }
    S.startSeen = true                       -- (what the screen shows from now until the map is up is no unwritten choice)
    if not p then return end
    S.pending = nil
    -- one last look when the screen is still up: the choice may be younger than the last quick look
    pcall(function()
        for _, e in ipairs(NG.screens()) do
            local B = e.full == p.screen and S.blocks[e.full] or nil
            local sb = B and NG.listOf(e.w)
            local root = sb and NG.rootOf(sb, B)
            if root and NG.open(e.w) then
                local values = NG.read(root, B)
                if values then p.values = values end
            end
        end
    end)
    S.lastCommit = NG.commit(p.values, "the game was started (" .. why .. ")")
end
-- one screen looked after: our block made where it is missing, its texts kept, its choice read while it is on show
function NG.tend(setup, full, slow)
    local sb = NG.listOf(setup)
    if not sb then return end
    local B = S.blocks[full]
    local root = B and NG.rootOf(sb, B) or nil
    if B and not root then S.blocks[full], B = nil, nil end              -- (our block is gone: the game made its list anew)
    local open = NG.open(setup)
    local by = nil
    if B and not open and slow then
        -- out of sight: made anew when the language changed or another set of rules can be offered now
        by = NG.settingsNow()
        if B.lang ~= language() or B.offer ~= NG.offerKey((NG.offer(nil, by))) then
            NG.remove(sb, B)
            S.blocks[full], B, root = nil, nil, nil
        end
    end
    if not B then
        if (S.buildFails or 0) >= 3 then return end                      -- (three failures: no more tries in this run of the game)
        local made, why = NG.build(setup, full, { style = PROVEN.style == true or S.tryStyle == true })
        if not made then
            S.buildFails = (S.buildFails or 0) + 1
            NG.fail("the block", why)
            return
        end
        B = made
        S.blocks[full] = B
        root = NG.rootOf(sb, B)
        if not root then return end
    end
    NG.texts(root, B)
    if open then
        if not B.wasOpen then
            B.wasOpen = true
            NG.show(root, B, by)                                         -- it has just come up: the rows show the present settings
        end
        local values = NG.read(root, B)
        if values then S.pending = { values = values, at = os.clock(), screen = full, open = true, afterStart = S.startSeen or nil } end
    else
        -- out of sight: the choice made on it waits a moment longer for a start seen late (GRACE_S), no more
        local p = S.pending
        if p and p.screen == full and p.open ~= false then p.open, p.closedAt = false, os.clock() end
        if B.wasOpen then
            B.wasOpen = false
            NG.show(root, B, by)                                         -- left: the rows show the settings again
        elseif slow then
            NG.show(root, B, by)
        end
    end
end
function NG.tick()
    -- was the game started? Asked first: the screen may already be out of sight. Only a change from false to true
    -- counts, so a flag that stays set can never write a choice the moment it is made.
    if PROVEN.flag == true or S.try == true then
        local flag = NG.startFlag()
        if flag and S.flagWas == false then S.flagSeen = (S.flagSeen or 0) + 1; NG.started("flag") end
        S.flagWas = flag
    end
    local now = os.clock()
    local slow = now - (S.slowAt or -100) >= SLOW_S
    if slow then S.slowAt = now end
    local seen = {}
    for _, e in ipairs(NG.screens()) do
        seen[e.full] = true
        NG.tend(e.w, e.full, slow)
    end
    for full in pairs(S.blocks) do if not seen[full] then S.blocks[full] = nil end end       -- (its screen is gone)
    local p = S.pending
    if p and not seen[p.screen] then p.open, p.closedAt = false, p.closedAt or now end
    if p and p.open == false and now - (p.closedAt or now) > GRACE_S then NG.drop() end      -- left without starting: nothing is written
end
-- a choice that waited is forgotten unwritten (counted, unless it was only what the screen showed after a start)
function NG.drop()
    local p = S.pending
    S.pending = nil
    if p and not p.afterStart then S.dropped = (S.dropped or 0) + 1 end
end
function NG.hook()
    if S.hooked or S.hookError then return S.hooked == true end
    if not valid(StaticFindObject(START_FN)) then return false end       -- (the title menu's class is not in memory)
    local ok, e = pcall(RegisterHook, START_FN, function()
        pcall(function()                                                  -- nothing in a hook may ever throw into the game
            local m = Bridge.G[NAME]
            if type(m) ~= "table" then return end
            m.hookFired = (m.hookFired or 0) + 1
            m.hookAt = os.time()
            if m.onStart then Bridge.after(0, m.onStart) end              -- the work itself: later, on the mod's own queue
        end)
    end)
    if ok then S.hooked = true else S.hookError = tostring(e) end
    return ok
end
-- the quick look: one link of a chain on the mod's own queue, alive only while the title menu is up
local function fast(gen)
    if S.gen ~= gen then return end                                       -- (an older copy of this file, or the plugin stopped)
    S.chainAt = os.clock()
    if not (NG.auto() and atTheMenu()) then S.chain = false; return end
    if (PROVEN.hook == true or S.try == true) and not S.hooked then pcall(NG.hook) end
    local ok, e = pcall(NG.tick)
    if ok then S.tickFails = 0
    else
        S.tickFails = (S.tickFails or 0) + 1
        NG.fail("the quick look", e)
        if S.tickFails >= 5 then S.broken = "the quick look failed five times in a row: " .. tostring(e); S.chain = false; return end
    end
    Bridge.after(FAST_MS, function() fast(gen) end)
end
function NG.startChain()
    S.chain = true
    S.chainAt = os.clock()
    local gen = S.gen
    Bridge.after(0, function() fast(gen) end)
end
-- the platform's 3-second pass: it only starts the quick look where that is wanted and not running
local function pass()
    if not NG.auto() then
        if next(S.blocks) ~= nil and SET.ENABLED == false and atTheMenu() then pcall(NG.removeAll) end      -- switched off: our block goes
        return
    end
    if not atTheMenu() then
        -- A game runs. A choice still waiting gets one more pass (the hook's work may still lie on the queue, which
        -- runs a moment after the first frames), then it is forgotten: no start was seen.
        S.startSeen = nil
        local p = S.pending
        if p then
            p.passesInGame = (p.passesInGame or 0) + 1
            if p.passesInGame >= 2 then NG.drop() end
        end
        return
    end
    if S.chain ~= true or os.clock() - (S.chainAt or -100) > 3 then NG.startChain() end
end

-- ---------------------------------------------------------------- the manual steps (new_game_rows_step { step = "...", go = true })
NG.STEPS = {
    { "look", "READS ONLY. Is a New Game screen there and on show; the children of its settings list (class names, counts), how many setting rows and header bars the list holds, whether the Play button is inside the list, the list's sizes; the game's own selector of entry_aggressiveness (GetNumOptions, GetCurrentIndex); our block and what its selectors show; the title menu's StartingNewGame. Proves: look, and read once our block is there." },
    { "rows_once", "Adds the block to the open screen: a VerticalBox as the LAST child of SettingsScrollBox, the game's header bar, a row with the game's arrow selector for each rule, one line of text. only = \"weather\" makes one row for a first small try; style = true also copies the lettering of the game's own row (SetFont, colours). A line goes to the log first. Proves: rows (and style)." },
    { "rows_undo", "Takes the block out again (RemoveFromParent on our VerticalBox)." },
    { "commit_once", "Writes what the block's selectors show now, as a start of the game would: each rule that differs from its setting, through settings_set. The old values are kept for commit_undo. No game call beyond reading the selectors." },
    { "commit_undo", "Writes the old values back through settings_set." },
    { "hook_once", "Registers the hook on the title menu's startNewGame. It cannot be taken back in this run of the game; while the automatic part is off it only counts (new_game_rows_status: hook). Proves: hook, when a game is then started and the count is 1." },
    { "watch_try", "For a watched run of the whole thing before it is marked proven: on = true lets the automatic part run until the game is closed (style = true: with the copied lettering), on = false ends that and takes our block out. The step itself writes nothing to the game." },
}
-- the screen a step works on: the one on show, else the first
function NG.target()
    local list = NG.screens()
    for _, e in ipairs(list) do if NG.open(e.w) then return e, true, #list end end
    return list[1], false, #list
end
local PANELS = { VerticalBox = true, HorizontalBox = true, GridPanel = true, UniformGridPanel = true, Overlay = true, CanvasPanel = true, SizeBox = true,
    ScaleBox = true, Border = true, ScrollBox = true, CommonHierarchicalScrollBox = true, WrapBox = true }
-- what a box holds, by class, some levels down. Only the engine's own boxes are opened, never a game widget's tree.
function NG.tally(w, depth, t)
    if depth > 6 or t.n >= 400 then return end
    local cls = NG.classOf(w)
    t.n = t.n + 1
    t.by[cls] = (t.by[cls] or 0) + 1
    if not PANELS[cls] then return end
    local n = tonumber(w:GetChildrenCount()) or 0
    for i = 0, n - 1 do
        local c = w:GetChildAt(i)
        if valid(c) then NG.tally(c, depth + 1, t) end
    end
end
function NG.stepLook(go)
    if not go then
        return { ok = true, would = "read, of every live mainMenu_GameSetup_C: IsVisible, IsInViewport and the walk up through its parents (GetParent, WidgetSwitcher:GetActiveWidget, GetOuter); "
            .. "of its SettingsScrollBox: class, GetChildrenCount, each child's class, name and visibility, the classes some levels down (only through the engine's own boxes), GetDesiredSize, GetScrollOffsetOfEnd; "
            .. "the classes of entry_aggressiveness, its Text and its Spinner, that selector's GetNumOptions and GetCurrentIndex; whether PlayButton hangs inside the list; "
            .. "of our block: where it stands, its size, each selector's index and whether our texts still stand; of each mainMenu_widget_C: StartingNewGame and whether activeMenu is the screen. Reads only.",
            note = "add go = true to read" }
    end
    local failed = {}
    local function try(what, fn) local ok, e = pcall(fn); if not ok then failed[#failed + 1] = what .. ": " .. tostring(e) end end
    local out = { ok = true, aGameRuns = not atTheMenu(), screens = 0, open = false, classesInMemory = {}, menus = {} }
    for _, p in ipairs({ HEADER_PATH, SPINNER_PATH, TEXT_PATH, LIB }) do out.classesInMemory[NG.short(p)] = valid(StaticFindObject(p)) end
    out.startFunctionFound = valid(StaticFindObject(START_FN))
    local list, offOut = NG.offer()
    out.wouldOffer, out.leftOut = {}, offOut
    for i, o in ipairs(list) do out.wouldOffer[i] = o.row.id .. " = " .. tostring(o.value) end
    local e, open, count = NG.target()
    out.screens, out.open = count, open
    if e then
        local setup = e.w
        local sc = { name = NG.short(e.full) }
        out.screen = sc
        try("IsVisible", function() sc.visible = setup:IsVisible() == true end)
        try("IsInViewport", function() sc.inViewport = setup:IsInViewport() == true end)
        try("the walk up", function() local on, why = NG.onScreen(setup); sc.onScreen = (on == nil) and "cannot tell" or on; sc.onScreenWhy = why end)
        local sb, why = NG.listOf(setup)
        if not sb then sc.list = why
        else
            local n = tonumber(sb:GetChildrenCount()) or 0
            sc.list = { class = NG.classOf(sb), children = n, each = {} }
            for i = 0, math.min(n, 40) - 1 do
                local c = sb:GetChildAt(i)
                if valid(c) then
                    local row = { index = i, class = NG.classOf(c), name = NG.short(c:GetFullName()) }
                    try("child " .. i, function() row.visibility = tonumber(c:GetVisibility()) end)
                    if PANELS[row.class] then try("child " .. i .. " count", function() row.children = tonumber(c:GetChildrenCount()) end) end
                    sc.list.each[#sc.list.each + 1] = row
                end
            end
            local t = { n = 0, by = {} }
            try("the classes in the list", function() NG.tally(sb, 0, t) end)
            sc.list.holds, sc.list.settingRows, sc.list.headerBars = t.by, t.by[ENTRY_CLASS] or 0, t.by[HEADER_CLASS] or 0
            try("GetDesiredSize", function() local d = sb:GetDesiredSize(); sc.list.desiredWidth, sc.list.desiredHeight = tonumber(d.X), tonumber(d.Y) end)
            try("GetScrollOffsetOfEnd", function() sc.list.scrollsBy = tonumber(sb:GetScrollOffsetOfEnd()) end)
            -- is the Play button inside the list? Up from the button, at most 12 parents
            try("PlayButton", function()
                local b = setup.PlayButton
                if not valid(b) then sc.playButton = "not found"; return end
                sc.playButton, sc.playButtonInsideTheList = NG.classOf(b), false
                local w, listName = b, sb:GetFullName()
                for _ = 1, 12 do
                    local p = w:GetParent()
                    if not valid(p) then break end
                    if p:GetFullName() == listName then sc.playButtonInsideTheList = true; break end
                    w = p
                end
            end)
            local B = S.blocks[e.full]
            if not B then sc.ours = "none"
            else
                local ours = { rows = {}, style = B.style, offered = B.offer }
                sc.ours = ours
                try("our block", function()
                    local root, at, of = NG.rootOf(sb, B)
                    if not root then ours.found = false; return end
                    ours.found, ours.childIndex, ours.isTheLastChild = true, at, at == of - 1
                    local d = root:GetDesiredSize()
                    ours.desiredWidth, ours.desiredHeight = tonumber(d.X), tonumber(d.Y)
                    for i, r in ipairs(B.rows) do
                        local row, cap, sp = ROW_BY_ID[r.id], NG.rowAt(root, B, i)
                        local line = { id = r.id }
                        if sp then
                            line.options, line.index = tonumber(sp:GetNumOptions()), tonumber(sp:GetCurrentIndex())
                            local o = row and line.index and row.options[line.index + 1]
                            if o then line.shows = tostring(o[1]) end
                        else line.selector = "not found" end
                        local tb = NG.textBlockOf(cap)
                        if tb then line.caption = tb:GetText():ToString(); line.captionStands = line.caption == B.texts.captions[i] end
                        ours.rows[i] = line
                    end
                    local head = NG.child(root, 0, HEADER_CLASS)
                    local htb = head and NG.textBlockOf(head.localizedTextBox)
                    if htb then ours.header = htb:GetText():ToString(); ours.headerStands = ours.header == B.texts.header end
                    local hint = NG.textBlockOf(NG.child(root, #B.rows + 1, TEXT_CLASS))
                    if hint then ours.hintStands = hint:GetText():ToString() == B.texts.hint end
                end)
            end
        end
        try("the game's own row", function()
            local en = setup.entry_aggressiveness
            local sm = { entry = valid(en) and NG.classOf(en) or "not found" }
            sc.sample = sm
            if sm.entry ~= ENTRY_CLASS then return end
            sm.text = valid(en.Text) and NG.classOf(en.Text) or "not found"
            local sp = en.Spinner
            sm.selector = valid(sp) and NG.classOf(sp) or "not found"
            if sm.selector == SPINNER_CLASS then sm.options, sm.index = tonumber(sp:GetNumOptions()), tonumber(sp:GetCurrentIndex()) end
        end)
    end
    try("the title menu", function()
        for i, m in ipairs(NG.menus()) do
            local row = { name = NG.short(m:GetFullName()), startingNewGame = m.StartingNewGame == true }
            local act = m.activeMenu
            row.activeMenu = valid(act) and NG.short(act:GetFullName()) or "none"
            row.activeMenuIsTheScreen = e ~= nil and valid(act) and act:GetFullName() == e.full
            out.menus[i] = row
        end
    end)
    if #failed > 0 then out.failed = failed end
    out.visibilityMeans = "0 visible, 1 collapsed, 2 hidden, 3 seen but deaf to clicks, 4 seen, itself deaf to clicks"
    NG.note("look", count .. " screen(s), " .. (open and "one on show" or "none on show"))
    return out
end
function NG.stepRows(args)
    local style, only = args.style == true, args.only ~= nil and tostring(args.only) or nil
    if args.go ~= true then
        local list, out = NG.offer(only)
        local ids = {}
        for i, o in ipairs(list) do ids[i] = o.row.id .. " (shows " .. tostring(o.value) .. ")" end
        return { ok = true, would = "on the New Game screen that is on show: StaticConstructObject of a VerticalBox into the screen's WidgetTree and SettingsScrollBox:AddChild of it (the last child); "
            .. "WidgetBlueprintLibrary:Create of W_Menu_HeaderBar_C (its text set, adjustHeight(40)); for each rule a SizeBox (SetMinDesiredHeight(36)) holding a HorizontalBox with a caption ("
            .. (style and "a TextBlock with SetFont and SetColorAndOpacity from entry_aggressiveness.Text" or "the game's localizedTextBox_C") .. ") and a W_MenuSpinner_C (bAllowWrapping, Label.bLocalizedText = false, "
            .. (style and "TextColor and the label's colour from the game's own selector, " or "") .. "UpdateOptions, SelectIndex); one localizedTextBox_C under them. Nothing is loaded, bound or hooked.",
            rows = ids, leftOut = out, about = "about " .. NG.height(#list) .. " units high", block = next(S.blocks) ~= nil and "one is there already: rows_undo first" or "none yet",
            note = "add go = true to do it" }
    end
    local e, open = NG.target()
    if not e then return { ok = false, error = "no New Game screen was found (mainMenu_GameSetup_C): open New Game at the title menu first" } end
    if not open then return { ok = false, error = "the New Game screen is not on show: open it first" } end
    if S.blocks[e.full] then return { ok = false, error = "our block is on that screen already: rows_undo first", block = S.blocks[e.full] } end
    NG.note("rows_once", "about to add a VerticalBox to SettingsScrollBox of " .. NG.short(e.full) .. " and fill it (header bar, " .. (only and ("the row " .. only) or "a row for each rule")
        .. ", one line of text" .. (style and ", lettering copied from the game's own row" or "") .. ")")
    local B, why = NG.build(e.w, e.full, { style = style, only = only })
    if not B then
        NG.fail("rows_once", why)
        return { ok = false, error = tostring(why), note = "what was made was taken out again" }
    end
    S.blocks[e.full] = B
    local back = { childrenBefore = B.childrenBefore }
    pcall(function()
        local sb = NG.listOf(e.w)
        local root, at, of = NG.rootOf(sb, B)
        back.childrenNow, back.childIndex, back.isTheLastChild = of, at, root ~= nil and at == of - 1
    end)
    -- the game's text box writes its own text when it is first drawn: ours are written again a moment later
    local full = e.full
    for _, ms in ipairs({ 100, 500 }) do Bridge.after(ms, function() pcall(NG.retext, full) end) end
    local ids = {}
    for i, r in ipairs(B.rows) do ids[i] = r.id .. " shows " .. tostring(r.shown) end
    return { ok = true, rows = ids, header = B.texts.header, hint = B.texts.hint, style = B.style, readBack = back,
        note = "look at the screen: the block under the game's last row, nothing of the game's moved, the Play button free; turn an arrow; then the look step (what the selectors say, whether our texts stand). rows_undo takes it out" }
end
function NG.retext(full)
    local B = S.blocks[full]
    if not B then return end
    for _, e in ipairs(NG.screens()) do
        if e.full == full then
            local sb = NG.listOf(e.w)
            local root = sb and NG.rootOf(sb, B)
            if root then NG.texts(root, B) end
        end
    end
end
function NG.stepRowsUndo(args)
    local n = 0
    for _ in pairs(S.blocks) do n = n + 1 end
    if args.go ~= true then
        return { ok = true, would = n > 0 and "RemoveFromParent on our VerticalBox (" .. n .. " block(s))" or "nothing: no block of ours is on a screen", note = "add go = true to do it" }
    end
    if n == 0 then return { ok = false, error = "no block of ours is on a screen" } end
    NG.note("rows_undo", "about to call RemoveFromParent on our VerticalBox (" .. n .. " block(s))")
    local taken = 0
    for _, e in ipairs(NG.screens()) do
        local B = S.blocks[e.full]
        local sb = B and NG.listOf(e.w)
        if sb and NG.remove(sb, B) then taken = taken + 1 end
    end
    S.blocks, S.pending = {}, nil
    return { ok = true, takenOut = taken, note = taken < n and "a block's screen was gone already; nothing to take out there" or nil }
end
function NG.stepCommit(args)
    if args.go ~= true then
        return { ok = true, would = "read GetCurrentIndex of each selector of our block and write every rule that differs from its setting through settings_set (that feature restarts, as after a change on the Mods tab); the old values are kept for commit_undo",
            test = S.commitTest, note = "add go = true to do it" }
    end
    if S.commitTest then return { ok = false, error = "a commit test is still on: commit_undo first", test = S.commitTest } end
    local e = NG.target()
    local B = e and S.blocks[e.full]
    if not B then return { ok = false, error = "no block of ours is on a New Game screen: rows_once first" } end
    local sb = NG.listOf(e.w)
    local root = sb and NG.rootOf(sb, B)
    if not root then return { ok = false, error = "our block was not found in the list any more" } end
    local values, why = NG.read(root, B)
    if not values then return { ok = false, error = tostring(why) } end
    NG.note("commit_once", "about to write the rules that differ from their settings through settings_set")
    local done = NG.commit(values, "commit_once")
    if #done.changes > 0 then S.commitTest = done end
    return { ok = true, read = values, wrote = done.changes, note = #done.changes == 0 and "the rows say what the settings say: nothing was written" or "the Mods tab and the editor show the new values now; commit_undo writes the old ones back" }
end
function NG.stepCommitUndo(args)
    local t = S.commitTest
    if args.go ~= true then
        return { ok = true, would = t and ("write back through settings_set: " .. #t.changes .. " setting(s)") or "nothing: no commit test is on", test = t, note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no commit test is on" } end
    local values = {}
    for _, c in ipairs(t.changes) do if c.ok then values[c.id] = c.from end end
    NG.note("commit_undo", "about to write the old values back through settings_set")
    local done = NG.commit(values, "commit_undo")
    S.commitTest, S.commitTestBefore = nil, t
    return { ok = true, wrote = done.changes, note = "the rows on the screen still show what was chosen; rows_undo and rows_once show the settings again" }
end
function NG.stepHook(args)
    if args.go ~= true then
        return { ok = true, would = "RegisterHook on " .. START_FN .. " (the look step says whether it was found). The hook counts, notes the time, and puts the start's work on the mod's own queue only while the automatic part is on. It stays for this run of the game.",
            hooked = S.hooked == true, fired = S.hookFired or 0, note = "add go = true to do it" }
    end
    if S.hooked then return { ok = false, error = "the hook is registered already in this run of the game", fired = S.hookFired or 0 } end
    if not valid(StaticFindObject(START_FN)) then return { ok = false, error = "the title menu's startNewGame was not found: is the title menu up?" } end
    NG.note("hook_once", "about to call RegisterHook on " .. START_FN)
    S.hookError = nil
    local ok = NG.hook()
    if not ok then return { ok = false, error = tostring(S.hookError or "the hook could not be registered") } end
    return { ok = true, hooked = true, note = "start a new game, then ask new_game_rows_status in the game: hook.fired should be 1, and stay 1 after a Continue or a loaded game" }
end
function NG.stepTry(args)
    local now = S.try == true
    if args.go ~= true then
        return { ok = true, tryOn = now, would = "set the watched run of the automatic part " .. (args.on == true and "on" or "off") .. " (it is " .. (now and "on" or "off") .. "); nothing is written to the game by this step",
            note = "add go = true to do it" }
    end
    if args.on == true then
        S.try, S.tryStyle = true, args.style == true
        S.broken, S.buildFails, S.tickFails, S.hookError = nil, 0, 0, nil
        NG.note("watch_try", "the watched run of the automatic part is on until the game is closed" .. (S.tryStyle and " (with the copied lettering)" or ""))
        if NG.auto() and atTheMenu() then NG.startChain() end
        return { ok = true, tryOn = true, setting = SET.ENABLED ~= false,
            note = SET.ENABLED == false and "the setting ENABLED is off: nothing runs until it is on"
                or "at the title menu the block comes by itself within a second of the New Game screen; choose, start the game, and ask new_game_rows_status in the game" }
    end
    S.try, S.tryStyle = nil, nil
    NG.note("watch_try", "the watched run is off; our block is taken out")
    pcall(NG.removeAll)
    return { ok = true, tryOn = false }
end
function NG.step(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(NG.STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = NG.proven(), note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    if step == "look" then return NG.stepLook(args.go == true) end
    if step == "rows_once" then return NG.stepRows(args) end
    if step == "rows_undo" then return NG.stepRowsUndo(args) end
    if step == "commit_once" then return NG.stepCommit(args) end
    if step == "commit_undo" then return NG.stepCommitUndo(args) end
    if step == "hook_once" then return NG.stepHook(args) end
    if step == "watch_try" then return NG.stepTry(args) end
    return { ok = false, error = "no step " .. tostring(step) }
end

-- ---------------------------------------------------------------- status
function NG.proven()
    return { look = PROVEN.look, rows = PROVEN.rows, style = PROVEN.style, read = PROVEN.read, flag = PROVEN.flag, hook = PROVEN.hook }
end
-- how high the block is, about, in the screen's own units (the line of text taken as two lines of 18)
function NG.height(rows)
    return LAYOUT.headerTop + LAYOUT.headerHeight + LAYOUT.headerBottom + rows * LAYOUT.rowHeight + LAYOUT.hintTop + 36 + LAYOUT.hintBottom
end
function NG.status()
    local notProven = {}
    for _, k in ipairs({ "look", "rows", "style", "read", "flag", "hook" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local list, out = NG.offer()
    local rows = {}
    for i, o in ipairs(list) do rows[i] = o.row.id .. ": " .. o.row.label .. " = " .. tostring(o.value) .. " (" .. o.row.module .. "." .. o.row.key .. ")" end
    local blocks = {}
    for full, B in pairs(S.blocks) do blocks[#blocks + 1] = NG.short(full) .. ": " .. #B.rows .. " row(s) [" .. B.offer .. "]" .. (B.wasOpen and ", on show" or "") end
    table.sort(blocks)
    local why = "it runs"
    if not NG.auto() then
        if S.broken then why = "stopped for this run of the game: " .. tostring(S.broken)
        elseif SET.ENABLED == false then why = "the setting ENABLED is off"
        else why = "not proven in play yet: " .. table.concat(notProven, ", ") .. " (it needs look, rows, read and one of flag and hook)" end
    elseif not atTheMenu() then why = "a game runs: the New Game screen belongs to the title menu" end
    local p = S.pending
    return {
        feature = NAME, enabled = SET.ENABLED ~= false, proven = NG.proven(), ready = NG.ready(), tryOn = S.try == true,
        actsByItself = NG.auto() and atTheMenu(), why = why,
        inPlainWords = "Proven so far: " .. (#notProven == 6 and "nothing" or (6 - #notProven) .. " of 6 parts") .. ". Once it runs: a block Masterwork with " .. #list
            .. " rule(s) is added at the end of the New Game screen's settings list, about " .. NG.height(#list) .. " units high; what the player chooses there is written to the mod's settings when the game is started and not before. "
            .. "The settings are the installation's: a rule set for a new game also holds for every other game, saved ones too.",
        wouldOffer = rows, leftOut = out,
        blocks = blocks, built = S.built or 0, removed = S.removed or 0, buildFailures = S.buildFails or 0, textsWritten = S.textsWritten or 0, selectorsSet = S.shown or 0,
        choiceWaiting = p and { values = p.values, onShow = p.open == true, secondsOld = math.floor((os.clock() - p.at) * 10 + 0.5) / 10 } or "none",
        choicesDroppedUnwritten = S.dropped or 0, settingsWritten = S.sets or 0,
        lastStart = S.lastStart or "none", lastCommit = S.lastCommit or "none", commitTest = S.commitTest or S.commitTestBefore or "none",
        hook = { registered = S.hooked == true, fired = S.hookFired or 0, lastFiredAt = S.hookAt and os.date("%H:%M:%S", S.hookAt) or "never", error = S.hookError or "none" },
        startFlagSeen = S.flagSeen or 0,
        quickLook = S.chain == true and "running" or "not running",
        lastStep = S.lastStep or "none", errors = S.errors or 0, lastError = S.lastError or "none",
    }
end
if Bridge.TESTKIT then S.test = { NG = NG, PROVEN = PROVEN, ROWS = ROWS, LAYOUT = LAYOUT, HINT = HINT, HEADER = HEADER } end   -- (for the desk tests of tools\testkit: seen only there)

-- ---------------------------------------------------------------- the plugin
return {
    name = NAME,
    title = "Rules on the New Game screen",
    version = "0.1.0",
    api = "1",
    about = "Not at work yet. A short block, Masterwork, at the end of the New Game screen's settings: the mod's main rules, each with the game's own arrow selector, set when you start the game. They are the mod's settings, so they hold for all your games.",
    author = "Domesday",

    -- (the row stays out of the game's Settings screen until the parts are proven in play: a switch that does nothing
    -- is not shown to the player)
    settings = {
        ENABLED = { type = "bool", default = true, hide = not NG.ready(), label = "Masterwork rules on the New Game screen",
            text = "A short block at the end of the New Game screen's settings with the mod's main rules. What you choose there is set when you start the game. These are the mod's own settings: they hold for all your games, saved ones too. Off: no such block." },
    },

    start = function(api)
        API, SET = api, api.settings or {}
        S.gen = S.gen + 1                                   -- (a quick look of an older copy of this file ends itself)
        S.chain, S.tickFails, S.buildFails, S.broken = false, 0, 0, nil      -- a restart is a fresh try
        S.onStart = function()                              -- what the hook puts on the queue
            if not NG.auto() then return end
            local ok, e = pcall(NG.started, "hook")
            if not ok then NG.fail("the start", e) end
        end
        api.command("step", function(args)                  -- new_game_rows_step: the manual steps
            local ok, r = pcall(NG.step, args)
            if ok then return r end
            NG.fail("step " .. tostring(type(args) == "table" and args.step or nil), r)
            return { ok = false, error = tostring(r) }
        end)
        api.command("status", function() return NG.status() end)
        api.every(3, pass, "pass")
    end,

    -- switched off or reloaded: the quick look ends and the hook goes quiet. Switched off for good (the loader marks
    -- that in Bridge.G.plug.off before it calls stop; not so on a reload): our block is taken out of the screen.
    stop = function(api)
        S.gen = S.gen + 1
        S.chain, S.onStart = false, nil
        local P = Bridge.G and Bridge.G.plug
        if type(P) == "table" and type(P.off) == "table" and P.off[NAME] then
            S.try, S.tryStyle = nil, nil
            pcall(NG.removeAll)
        end
    end,
}
