-- domesday_modsmenu.lua: the Mods page on the game's menu (the title-screen menu and the Escape menu are the same
-- widget, mainMenu_widget_C). Platform part, loaded after the plugin loader. Built 2026-12-05 at the player's word:
-- "if the goal of our mod framework is to allow others to mod this game, then we should have a Mods listing on the
-- main menu that lists any registered mods"; then "a mod selector now instead of just showing us what mods are
-- installed", with a checkbox on each line and a click anywhere on the line to switch it; then mod templates.
--
-- How it is made (each piece tried in play, 2026-12-05):
--   * the button: the game's own W_MainMenuButton_C (WidgetBlueprintLibrary:Create, label by SetButtonText), put in
--     the menu's main_buttons_vb above "Main Menu". A panel has no InsertChildAt here, so the buttons from Main Menu
--     down are taken out, ours added, and they are put back with their own slot layout.
--   * clicks: a hook on W_MaterialButton_C:HandleClicked (every game button) that acts only on buttons we made; a
--     hook on the save row's On_BG_MouseButtonDown (a press anywhere on a row's background) that acts only on rows
--     we made.
--   * the page: a second W_MainMenu_SaveLoadScreenV2_C (the Load Game screen) in the menu's CanvasRoot beside the
--     real one, header "Mods", opened by the menu's own SwitchMenu, so the menu's Back button closes it. The screen
--     looks for saves each time it is shown and fills its ContentVB with them, so ContentVB is hidden and our rows
--     go in a list of our own in the same scroll box. A row is the save row (W_MainMenu_SaveLoadEntry_C): title,
--     about, version and state in its four texts, a game checkbox (MLDefaultCheckbox_C, click-through) in place of
--     the save's picture. Our rows are not tied to the screen, so their own Load and Delete buttons only reach us.
--   * the top strip (the screen's "Create New Save" strip): its search box names a template; the screen's own
--     "Create New Save" button (it would make a real save) is hidden and a fresh button of the same kind, tied to
--     nothing, saves the template.
-- Switching a mod writes plugins.txt and applies it at once (Bridge.Plugins.setOn). No game state is written and
-- no message is added.

local M = Bridge.ModsMenu or {}
Bridge.ModsMenu = M
M.buttons = M.buttons or {}            -- full names of the menu buttons we made
M.pages = M.pages or {}                -- menu full name -> our page's full name
M.rowInfo = M.rowInfo or {}            -- row full name -> { kind = "mod" | "platform" | "template" | "foot", name, index }
M.actions = M.actions or {}            -- button full name -> { kind = "save" | "load" | "delete", index }
M.state = M.state or { clickHooked = false, menuHooked = false, rowHooked = false, opened = 0, made = 0 }

local LIB = "/Script/UMG.Default__WidgetBlueprintLibrary"
local MENU_CLASS = "/Game/UI/Main_Menu/mainMenu_widget.mainMenu_widget_C"
local PAGE_CLASS = "/Game/UI/Main_Menu/W_MainMenu_SaveLoadScreenV2.W_MainMenu_SaveLoadScreenV2_C"
local ROW_CLASS = "/Game/UI/Main_Menu/W_MainMenu_SaveLoadEntry.W_MainMenu_SaveLoadEntry_C"
local CHECK_CLASS = "/Game/UI/Common/MLDefaultCheckbox.MLDefaultCheckbox_C"
local SAVEBTN_CLASS = "/Game/UI/Main_Menu/W_SaveLoadButton_Positive.W_SaveLoadButton_Positive_C"
local BUTTON_BASE = "/Game/UI/W_MaterialButton.W_MaterialButton_C"
local CLICK = BUTTON_BASE .. ":HandleClicked"
local ROW_DOWN = ROW_CLASS .. ":On_BG_MouseButtonDown"
local LABEL = "Mods"
local CHECK_WIDTH = 72                 -- the picture box narrowed to hold the checkbox

-- What of this page is proven in play, and what is not yet. A flag is set true by hand, here, only after its watched
-- test in the live game.
--   navi   The menu's own RebuildNaviGrid() after our button was put in, so that the arrow keys and a gamepad reach
--          "Mods" (the Co-op mod calls it after adding its button: knowledge\mods\manor-lords-coop.md and
--          knowledge\techniques\a-button-and-sub-menu-in-the-game-menu-column.md; we never did). A NEW KIND OF CALL
--          for us: not made once so far. While this is false nothing calls it by itself; the only way to it is the
--          manual step  mods_menu_step { step = "navi", go = true }  (the foot of this file). Once true, M.ensure
--          asks for it each time our button was added (queued, never inside the menu's Construct hook).
local PROVEN = { navi = false }
M.PROVEN = PROVEN

local function valid(x) return x ~= nil and x:IsValid() end
local function pathOf(o) return (o:GetFullName():gsub("^%S+%s+", "")) end
local function note(e) M.state.lastError = tostring(e); Bridge.log("mods menu: " .. tostring(e)) end
local function PL() return Bridge.Plugins end
-- Every text here in the player's language (domesday_i18n.lua; plugins\_platform\lang\<lang>.lua, a mod's own title
-- and about from plugins\<name>\lang\<lang>.lua). Without the language layer: English, placeholders filled.
local function fillIn(s, a)
    if type(a) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end))
end
local function T(s, a, domain)
    if type(s) ~= "string" then return s end
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, domain or "_platform")
        if ok and type(r) == "string" then return r end
    end
    return fillIn(s, a)
end

-- a class that is not loaded (on the title screen the Load Game screen's class is not loaded until Load Game is
-- opened; seen 2026-12-05) is loaded by its full class path (LoadAsset with the package path alone loads nothing)
-- load: only from the ahead-of-time pass (M.preload), and only where loading works: the title screen (no game frame
-- drives the mod). PROVEN 2026-12-05 06:30: LoadAsset while a game level runs hangs the game for good, from any
-- context (the camera pawn ticks on with Escape open, so frameDriven() is true there and nothing is loaded).
local function class(path, load)
    local c = StaticFindObject(path)
    if valid(c) then return c end
    if load and type(LoadAsset) == "function" and not (Bridge.frameDriven and Bridge.frameDriven()) then
        M.state.loaded = (M.state.loaded or 0) + 1
        pcall(LoadAsset, path)
        c = StaticFindObject(path)
        if valid(c) then return c end
    end
    return nil
end
local function create(path)
    local l, pc, cls = StaticFindObject(LIB), FindFirstOf("PlayerController"), class(path)
    if not (valid(l) and valid(pc) and valid(cls)) then return nil end
    local w = l:Create(pc, cls, pc)
    return valid(w) and w or nil
end

-- ---------------------------------------------------------------- the menu button
local function ourButtonIn(vb)
    for i = 0, vb:GetChildrenCount() - 1 do
        local c = vb:GetChildAt(i)
        if valid(c) and M.buttons[c:GetFullName()] then return c, i end
    end
    return nil
end

-- put our button in one menu (does nothing when it is already there)
function M.ensure(m)
    if not valid(m) then return false end
    local vb = m.main_buttons_vb
    if not valid(vb) then return false end
    if ourButtonIn(vb) then return true end
    local l, pc = StaticFindObject(LIB), FindFirstOf("PlayerController")
    local proto = m.menuButton_settings
    if not (valid(l) and valid(pc) and valid(proto)) then return false end
    local b = l:Create(pc, proto:GetClass(), pc)
    if not valid(b) then return false end
    M.buttons[b:GetFullName()] = true
    -- above Main Menu: take out Main Menu and what follows, add ours, put them back as they were laid out
    local at = valid(m.menuButton_mainMenu) and vb:GetChildIndex(m.menuButton_mainMenu) or -1
    local after = {}
    if at >= 0 then
        for i = at, vb:GetChildrenCount() - 1 do
            local w = vb:GetChildAt(i)
            local s = w.Slot
            local p = s.Padding
            after[#after + 1] = { w = w, h = s.HorizontalAlignment, v = s.VerticalAlignment,
                pad = { Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom } }
        end
        for _, e in ipairs(after) do vb:RemoveChild(e.w) end
    end
    local h = 2
    pcall(function() h = proto.Slot.HorizontalAlignment end)
    local s = vb:AddChild(b)
    if valid(s) then s:SetHorizontalAlignment(h) end
    for _, e in ipairs(after) do
        local s2 = vb:AddChild(e.w)
        if valid(s2) then s2:SetHorizontalAlignment(e.h); s2:SetVerticalAlignment(e.v); s2:SetPadding(e.pad) end
    end
    b:SetButtonText(FText(T(LABEL)))
    M.state.made = M.state.made + 1
    -- the arrow keys and a gamepad: only once the call is proven (PROVEN.navi), and only queued here
    if PROVEN.navi and M.queueNavi then pcall(M.queueNavi, m, "our button was added") end
    return true
end

-- a menu was just built or shown again (the game's own event): its button now, only that menu
function M.onMenuBuilt(m)
    if not valid(m) then return end
    local ok, e = pcall(M.ensure, m)
    M.state.builtSeen = (M.state.builtSeen or 0) + 1
    if not ok then note("menu built: " .. tostring(e)) end
end

function M.ensureAll()
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        local ok, e = pcall(M.ensure, m)
        if not ok then note(e) end
    end
end

-- ---------------------------------------------------------------- the page
local function findPage(m)
    local full = M.pages[m:GetFullName()]
    if not full then return nil end
    for _, x in ipairs(FindAllOf("W_MainMenu_SaveLoadScreenV2_C") or {}) do
        if valid(x) and x:GetFullName() == full then return x end
    end
    M.pages[m:GetFullName()] = nil
    return nil
end
local function header(page)
    -- (the page's tree is "WidgetTree" on the title screen but "WidgetTree_<number>" in a game: match either)
    local inner = pathOf(page) .. ".WidgetTree"
    for _, h in ipairs(FindAllOf("W_MenuHeader03_C") or {}) do
        if valid(h) and pathOf(h):sub(1, #inner) == inner then return h end
    end
    return nil
end
local function pageOfMenu()
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        local p = valid(m) and findPage(m)
        if p and valid(m.activeMenu) and m.activeMenu:GetFullName() == p:GetFullName() then return p, m end
    end
    return nil
end

-- the top strip: the search box names the template, a fresh button saves it
local function strip(page)
    local area = page.CreateNewSaveArea
    if not valid(area) then return end
    -- the screen's own "Create New Save" button would make a real save: it is hidden first, and the strip is only
    -- shown when that worked
    local have, hidden = false, false
    for i = 0, area:GetChildrenCount() - 1 do
        local c = area:GetChildAt(i)
        if valid(c) then
            if c:GetFName():ToString() == "NewSaveButton" then c:SetVisibility(1); hidden = c:GetVisibility() == 1 end
            local a = M.actions[c:GetFullName()]
            if a and a.kind == "save" then have = true end
        end
    end
    if not hidden then area:SetVisibility(1); return end
    area:SetVisibility(4)
    pcall(function() page.SlotViewFilterText:SetHintText(FText(T("Template name"))) end)
    if have then return end
    local b = create(SAVEBTN_CLASS)
    if not b then return end
    area:AddChild(b)
    pcall(function() b:SetButtonText(FText(T("Save as template"))) end)
    M.actions[b:GetFullName()] = { kind = "save" }
end

local function makePage(m)
    local page = create(PAGE_CLASS)
    if not page then return nil, "the Load Game screen could not be made" end
    page:SetVisibility(1)
    local s = m.CanvasRoot:AddChild(page)
    if valid(s) then
        s:SetLayout({ Offsets = { Left = 0, Top = 0, Right = 0, Bottom = 0 },
                      Anchors = { Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }, Alignment = { X = 0, Y = 0 } })
    end
    M.pages[m:GetFullName()] = page:GetFullName()
    return page
end
-- The page's title. The screen writes its own ("Load Game") whenever it is shown, so this is written again after
-- every showing, at once and twice more a moment later (the player saw "Load Game" over the mods, 2026-12-05).
local function titleNow(page)
    local h = valid(page) and header(page)
    if h then pcall(function() h.CenteredSlot:GetContent():SetText(FText(T(LABEL))) end) end
end
local function title(page)
    titleNow(page)
    local full = page:GetFullName()
    for _, ms in ipairs({ 50, 300 }) do
        Bridge.after(ms, function()
            for _, x in ipairs(FindAllOf("W_MainMenu_SaveLoadScreenV2_C") or {}) do
                if valid(x) and x:GetFullName() == full then titleNow(x); pcall(M.plainRows, x) end
            end
        end)
    end
end

-- A template is in use when every mod it names (and that is still installed) is on or off as it says.
local function inUse(t, by)
    local any = false
    for name, v in pairs(t.on or {}) do
        local e = by[name]
        if e then
            any = true
            if (e.on == true) ~= (v == true) then return false end
        end
    end
    return any
end
-- How a template's line shows whether it is in use (the player found "In use" alone too quiet, 2026-12-05): a ticked
-- checkbox in the same column as the mods' checkboxes, the title in gold with "in use" after it, and the words on the right.
local GOLD = { SpecifiedColor = { R = 0.95, G = 0.72, B = 0.28, A = 1.0 }, ColorUseRule = 0 }
local PLAIN = { SpecifiedColor = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }, ColorUseRule = 0 }
local checkbox                                  -- (below)
-- a text's own colour, copied into plain numbers the first time (a row's texts all start as the row class made them)
local function ownColour(key, tb)
    M.state.colours = M.state.colours or {}
    if not M.state.colours[key] then
        pcall(function()
            local c = tb.ColorAndOpacity
            local s = c.SpecifiedColor
            M.state.colours[key] = { SpecifiedColor = { R = tonumber(s.R) or 1, G = tonumber(s.G) or 1, B = tonumber(s.B) or 1, A = tonumber(s.A) or 1 },
                ColorUseRule = tonumber(c.ColorUseRule) or 0 }
        end)
    end
    return M.state.colours[key] or PLAIN
end
local function templateLook(r, t, used)
    local tc, dc = ownColour("title", r.SlotTitleText), ownColour("date", r.SlotDateText)
    r.SlotTitleText:SetText(FText(T("Template: {name}", { name = tostring(t.name) }) .. (used and ("   " .. T("(in use)")) or "")))
    pcall(function() r.SlotTitleText:SetColorAndOpacity(used and GOLD or tc) end)
    r.SlotDateText:SetText(FText(used and T("In use") or ""))
    pcall(function() r.SlotDateText:SetColorAndOpacity(used and GOLD or dc) end)
    checkbox(r, used)
end
local function catalogBy()
    local by = {}
    for _, e in ipairs(PL().catalog()) do by[e.name] = e end
    return by
end

-- our own list, beside the screen's save list in the same scroll box (the screen refills its own with the saves)
local function list(page)
    local cv = page.ContentVB
    local sb = cv:GetParent()
    cv:SetVisibility(1)
    if sb:GetChildrenCount() >= 2 then return sb:GetChildAt(1) end
    local vb = StaticConstructObject(StaticFindObject("/Script/UMG.VerticalBox"), page.WidgetTree)
    if not valid(vb) then return nil end
    local s = sb:AddChild(vb)
    if valid(s) then
        local cs = cv.Slot
        local p = cs.Padding
        s:SetPadding({ Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom })
        s:SetHorizontalAlignment(cs.HorizontalAlignment)
    end
    return vb
end

-- The state a mod's line shows is what the mod is really doing (2026-12-06; it used to say "On" for whatever
-- plugins.txt had on). Every mod's settings, read once for the whole list: module -> key -> { value, default, ... }.
function M.settingsBy()
    local by = {}
    local ok, r = pcall(Bridge.commands.settings_list)
    if ok and type(r) == "table" then
        for _, m in ipairs(r.modules or {}) do
            local t = {}
            for _, s in ipairs(m.settings or {}) do t[s.key] = s end
            by[m.module] = t
        end
    end
    return by
end
-- why a mod that is switched on and loaded does nothing just now (nil: it runs): the platform stopped it (it no
-- longer fits the game after an update, or it failed again and again; Bridge.featureOn), or its own "Active" setting
-- is off (the keys the Settings tab's list labels "Active")
function M.quietWhy(e, vals)
    local rec = Bridge.G.plug and Bridge.G.plug.list and Bridge.G.plug.list[e.name]
    local feature = (rec and rec.def and rec.def.feature) or e.name
    if Bridge.featureOn then
        local ok, on, why = pcall(Bridge.featureOn, feature)
        if ok and on == false then
            if tostring(why):find("^paused") then return T("Stopped after errors") end
            return T("Stopped: does not fit this game version")
        end
    end
    local m = vals and (vals[feature] or vals["plugin_" .. e.name])
    if m then
        for _, k in ipairs({ "ENABLED", "enabled", "CARD_ENABLED" }) do
            if m[k] and m[k].value == false then return T("On, but set to inactive in Settings") end
        end
    end
    return nil
end
local function stateText(e, vals)
    if not e.on then return T("Off") end
    if e.state == "running" then return M.quietWhy(e, vals) or T("On") end
    if e.state == "failed" or e.state == "refused" then return T("Failed to start") end     -- (the error: M.aboutText)
    return T("On ({state})", { state = T(tostring(e.state)) })
end
-- the line under the title: what the mod does; for a mod that failed to start, the error instead (it is too long
-- for the state's small slot, where it stood before).
-- A mod with native parts (PLUGINS.md, "Native needs") has one quiet line for each of its groups after that, such as
-- "Roads matter more in snow: not available (the helper is not running).": the words the Settings tab shows
-- (Bridge.Plugins.nativeText, in the player's language), in the row's own plain lettering, as the state of a mod
-- whose contract switched it off is. No colour, no popup. A mod that declares nothing gets no line.
function M.aboutText(e)
    if e.on and (e.state == "failed" or e.state == "refused") and e.error then return tostring(e.error) end
    local s = T(e.about or "", nil, e.name)
    if type(s) ~= "string" then s = "" end
    local ok, lines = pcall(function() return PL().nativeText(e.name) end)
    if ok and type(lines) == "table" then
        for _, line in ipairs(lines) do
            if type(line) == "string" and line ~= "" then s = s .. (s ~= "" and "  " or "") .. line end
        end
    end
    return s
end
-- The foot of the page: one quiet line of versions, for a bug report and for "which game is this": the framework's
-- version, and the game's version and Steam build as the update check already holds them (Bridge.G.compat.version,
-- read once per game run by commands.lua through compat.lua's gameVersion; nothing of the game is read here). A part
-- that is not known is left out. The loader's version is not in it: UE4SS hands nothing of it to a mod but through a
-- function of its own (UE4SS.GetVersion), which this mod has never called.
function M.versionLine()
    local parts = {}
    local D = Bridge.Domesday
    if D and D.version ~= nil then parts[#parts + 1] = T("Domesday {version}", { version = tostring(D.version) }) end
    local v = Bridge.G and Bridge.G.compat and Bridge.G.compat.version
    if type(v) == "table" then
        if type(v.project) == "string" and v.project ~= "" then parts[#parts + 1] = T("Manor Lords {version}", { version = v.project }) end
        if v.build ~= nil and tostring(v.build) ~= "" then parts[#parts + 1] = T("Steam build {build}", { build = tostring(v.build) }) end
    end
    return table.concat(parts, "  ·  ")
end
-- (group: the mod's themed group, shown for a built-in mod in place of "built in")
local function versionText(e, group)
    local who = e.builtin and (group and T(group) or T("built in")) or (e.author and T("by {author}", { author = e.author }) or T("added"))
    return T("Version {version}  ·  {who}", { version = tostring(e.version or "?"), who = who })
end
local function pictureBox(r) return r.SlotImage:GetParent():GetParent() end   -- SizeBox_0, the save's picture

-- What a save row shows that means nothing on a mod's row (seen on the screen 2026-12-13: a red warning triangle on
-- EVERY line, which read as "every mod has a problem", a quill that renames a save, and the map name's bar lying
-- across the description): the row's DeprecatedImage, its RenameButton, and the Images beside SlotMapText.
-- Each part is looked at before it is called on (a name the row does not have comes back as an empty object, and a
-- call on an empty object is not caught by pcall: BRIDGE_GUIDE.md); a row without one of them keeps the rest.
-- Every row of the page is made by addRow, which ends here: the templates' rows, the platform's, each mod's and the
-- foot line. The page also goes over its rows again a moment after it is filled (M.plainRows), as it does with its
-- title: a row's own start-up runs when the row is first drawn and may put a part back on show.
function M.plainRow(r)
    if not valid(r) then return 0 end
    local n = 0
    local function hide(w)
        if valid(w) then w:SetVisibility(1); n = n + 1 end
    end
    pcall(function() hide(r.DeprecatedImage) end)
    pcall(function() hide(r.RenameButton) end)
    pcall(function()
        local text = r.SlotMapText
        local ov = valid(text) and text:GetParent() or nil
        if not valid(ov) then return end
        for i = 0, ov:GetChildrenCount() - 1 do
            local c = ov:GetChildAt(i)
            if valid(c) then
                local cls = c:GetClass()
                if valid(cls) and cls:GetFullName():find("Image", 1, true) then hide(c) end
            end
        end
    end)
    return n
end
-- every row of ours on one page, again (the list is only looked for, never made here)
function M.plainRows(page)
    if not valid(page) then return 0 end
    local cv = page.ContentVB
    local sb = valid(cv) and cv:GetParent() or nil
    if not valid(sb) or sb:GetChildrenCount() < 2 then return 0 end
    local vb = sb:GetChildAt(1)
    if not valid(vb) then return 0 end
    local n = 0
    for i = 0, vb:GetChildrenCount() - 1 do
        local r = vb:GetChildAt(i)
        if valid(r) and M.rowInfo[r:GetFullName()] then M.plainRow(r); n = n + 1 end
    end
    return n
end

local function addRow(vb, margin)
    local r = create(ROW_CLASS)
    if not r then return nil end
    local rs = vb:AddChild(r)
    if valid(rs) then rs:SetPadding(margin) end
    pcall(function() r.DeleteButton:SetVisibility(1) end)
    pcall(function() r.LoadOrOverwriteButton:SetVisibility(1) end)
    M.plainRow(r)
    return r
end
-- The checkbox goes in the picture's overlay (beside the save's two images, which are hidden), so the row's own
-- widgets stay where they were: SizeBox_0 > Overlay_17 > SlotImage, SlotBorderImage, our checkbox.
-- (Put in as the size box's content instead, it took SlotImage out of the row and the next look-up failed.)
local function checkboxOf(r)
    local ov = r.SlotImage:GetParent()
    for i = 0, ov:GetChildrenCount() - 1 do
        local c = ov:GetChildAt(i)
        if valid(c) and c:GetClass():GetFName():ToString() == "MLDefaultCheckbox_C" then return c end
    end
    return nil
end
checkbox = function(r, on)
    local box = pictureBox(r)
    local cb = checkboxOf(r)
    if not cb then
        cb = create(CHECK_CLASS)
        if not cb then box:SetVisibility(1); return end
        local s = r.SlotImage:GetParent():AddChild(cb)
        if valid(s) then pcall(function() s:SetHorizontalAlignment(2); s:SetVerticalAlignment(2) end) end
        r.SlotImage:SetVisibility(1)
        pcall(function() r.SlotBorderImage:SetVisibility(1) end)
        pcall(function() box:SetWidthOverride(CHECK_WIDTH) end)
        -- the picture column fills half the row (Fill 0.5 against the text's 0.55): made its own width, so the text
        -- column gets the rest (the player saw the mod text squeezed into half the row, 2026-12-05)
        pcall(function()
            local bs = box.Slot
            bs:SetSize({ SizeRule = 0, Value = 1 })
            bs:SetPadding({ Left = 12, Top = 0, Right = 12, Bottom = 0 })
            bs:SetVerticalAlignment(2)
        end)
        cb:SetVisibility(3)                    -- click-through: a press anywhere on the row switches it
    end
    box:SetVisibility(4)
    cb:ExternalSetValue(on == true, false)
end

local function fill(page)
    local vb = list(page)
    if not valid(vb) then return 0 end
    for i = 0, vb:GetChildrenCount() - 1 do
        local c = vb:GetChildAt(i)
        if valid(c) then
            M.rowInfo[c:GetFullName()] = nil
            pcall(function() M.actions[c.LoadOrOverwriteButton:GetFullName()] = nil end)
            pcall(function() M.actions[c.DeleteButton:GetFullName()] = nil end)
        end
    end
    vb:ClearChildren()
    local mg = page.SaveGameSlotMargin
    local margin = { Left = mg.Left, Top = mg.Top, Right = mg.Right, Bottom = mg.Bottom }
    local n = 0
    -- the templates
    local tl, terr = PL().templates()
    if not tl then
        local r = addRow(vb, margin)
        if r then
            r.SlotTitleText:SetText(FText(T("Templates"))); r.SlotMapText:SetText(FText(T(terr or "")))
            r.SlotVersionText:SetText(FText("")); r.SlotDateText:SetText(FText(""))
            pcall(function() pictureBox(r):SetVisibility(1) end)
            M.rowInfo[r:GetFullName()] = { kind = "note" }       -- (ours, so the page's second look knows it; a press does nothing)
        end
    else
        local by = catalogBy()
        for i, t in ipairs(tl) do
            local r = addRow(vb, margin)
            if r then
                local on, total = 0, 0
                for _, v in pairs(t.on or {}) do total = total + 1; if v then on = on + 1 end end
                r.SlotMapText:SetText(FText(T("{on} of {total} mods on", { on = on, total = total })))
                r.SlotVersionText:SetText(FText(T("Saved {date}", { date = tostring(t.saved or "") })))
                templateLook(r, t, inUse(t, by))
                r.LoadOrOverwriteButton:SetVisibility(4)
                r.DeleteButton:SetVisibility(4)
                pcall(function() r.LoadOrOverwriteButton:SetButtonText(FText(T("Use"))) end)
                pcall(function() r.DeleteButton:SetButtonText(FText(T("Delete"))) end)
                M.actions[r.LoadOrOverwriteButton:GetFullName()] = { kind = "load", index = i }
                M.actions[r.DeleteButton:GetFullName()] = { kind = "delete", index = i }
                M.rowInfo[r:GetFullName()] = { kind = "template", index = i }
                n = n + 1
            end
        end
    end
    -- the platform (always on)
    local L = PL().modsListing()
    local r = addRow(vb, margin)
    if r then
        r.SlotTitleText:SetText(FText(T(L.platform.title)))
        r.SlotMapText:SetText(FText(T(L.platform.about)))
        r.SlotVersionText:SetText(FText(T("Version {version}  ·  the platform", { version = tostring(L.platform.version) })))
        r.SlotDateText:SetText(FText(T("Always on")))
        checkbox(r, true)
        M.rowInfo[r:GetFullName()] = { kind = "platform" }
        n = n + 1
    end
    -- the mods: by themed group (Bridge.Plugins.groupOf; a mod in none comes last), and within a group in the order
    -- of their titles in the player's language. Built-in and added mods are one list (they were two runs, each from
    -- A to Z, which read as a sorting mistake); a built-in mod's group stands in its version line.
    local mods = {}
    for _, e in ipairs(PL().catalog()) do
        local g, rank = nil, 99
        pcall(function() g, rank = PL().groupOf(e.name) end)
        mods[#mods + 1] = { e = e, title = T(e.title or e.name, nil, e.name), group = g, rank = tonumber(rank) or 99 }
    end
    table.sort(mods, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.title:lower() < b.title:lower()
    end)
    local vals = M.settingsBy()
    for _, it in ipairs(mods) do
        local e = it.e
        local row = addRow(vb, margin)
        if row then
            row.SlotTitleText:SetText(FText(it.title))
            row.SlotMapText:SetText(FText(M.aboutText(e)))
            row.SlotVersionText:SetText(FText(versionText(e, it.group)))
            row.SlotDateText:SetText(FText(stateText(e, vals)))
            checkbox(row, e.on)
            M.rowInfo[row:GetFullName()] = { kind = "mod", name = e.name }
            n = n + 1
        end
    end
    -- the foot: the versions (M.versionLine), in the lettering of a mod's "about" line. A row of the page's own kind
    -- with only that line in it: no checkbox, no buttons, its other texts collapsed; a press on it does nothing
    -- (M.onRowDown acts on a mod's row only). Not counted in the page's rows.
    local foot = M.versionLine()
    if foot ~= "" then
        local fr = addRow(vb, margin)
        if fr then
            fr.SlotTitleText:SetText(FText("")); fr.SlotMapText:SetText(FText(foot))
            fr.SlotVersionText:SetText(FText("")); fr.SlotDateText:SetText(FText(""))
            pcall(function() pictureBox(fr):SetVisibility(1) end)
            pcall(function() fr.SlotTitleText:SetVisibility(1); fr.SlotVersionText:SetVisibility(1); fr.SlotDateText:SetVisibility(1) end)
            M.rowInfo[fr:GetFullName()] = { kind = "foot" }
        end
    end
    return n
end

-- after a switch: the checkboxes and state texts again, from the plugin list (no rows made)
local function refresh(page)
    local vb = list(page)
    if not valid(vb) then return end
    local by = catalogBy()
    local tl = PL().templates() or {}
    local vals = M.settingsBy()
    for i = 0, vb:GetChildrenCount() - 1 do
        local r = vb:GetChildAt(i)
        local info = valid(r) and M.rowInfo[r:GetFullName()]
        local e = info and info.kind == "mod" and by[info.name]
        if e then
            pcall(function() checkboxOf(r):ExternalSetValue(e.on == true, false) end)
            r.SlotDateText:SetText(FText(stateText(e, vals)))
            r.SlotMapText:SetText(FText(M.aboutText(e)))        -- (the error of a mod that just failed to start)
        elseif info and info.kind == "template" and tl[info.index] then
            pcall(templateLook, r, tl[info.index], inUse(tl[info.index], by))
        end
    end
end

-- open the Mods page in one menu (built the first time, its rows made again each time)
function M.open(m)
    if not valid(m) then return false, "no menu" end
    M.state.openAsked = (M.state.openAsked or 0) + 1
    local page = findPage(m)
    -- a page of ours that hangs in nothing any more (taken out of the menu's canvas by the game) would be filled
    -- and "shown" without ever being seen: it is forgotten and a new one made. (A page the game moved elsewhere
    -- still hangs in something and is used as before.)
    if page and not valid(page:GetParent()) then
        M.pages[m:GetFullName()] = nil
        M.state.pagesLost = (M.state.pagesLost or 0) + 1
        page = nil
    end
    if not page and not valid(StaticFindObject(PAGE_CLASS)) then
        -- In a game the Load Game screen's class is unloaded until Load Game is opened, and loading it ourselves
        -- hangs the game. The menu's own Load Game path loads it in the background: ask for that, and our task pass
        -- opens the Mods page over it once it is there (M.pending).
        M.pending = { menu = m:GetFullName(), at = os.clock() }
        M.state.viaLoadGame = (M.state.viaLoadGame or 0) + 1
        M.state.lastOpen = "waiting for the game to load its Load Game screen"
        m:SwitchToLoadScreen(false)
        return true, "waiting for the game to load its Load Game screen"
    end
    if not page then
        local err
        page, err = makePage(m)
        if not page then M.state.lastOpen = "failed: " .. tostring(err); return false, err end
    end
    M.state.lastOpen = "filling the page"                    -- (stays so if a step below fails: the error is in lastError)
    strip(page)
    local n = fill(page)
    m:SwitchMenu(page)
    pcall(function() page.ContentVB:SetVisibility(1) end)    -- (in case showing the screen shows its save list again)
    title(page)
    M.state.opened = M.state.opened + 1
    M.state.rows = n
    M.state.lastOpen = "opened, " .. tostring(n) .. " rows"
    -- half a second on: is the page the menu's active screen, and on show? (read only; for mods_menu_status)
    local pf, mf = page:GetFullName(), m:GetFullName()
    M.state.lastOpenSeen = nil
    Bridge.after(500, function()
        local mm = M.menuByName and M.menuByName(mf)
        local seen = false
        if mm then
            local am = mm.activeMenu
            seen = valid(am) and am:GetFullName() == pf and am:IsVisible() == true
        end
        M.state.lastOpenSeen = seen
    end)
    return true, n
end

-- ---------------------------------------------------------------- what a click does
local function reopen(m)
    local page = findPage(m)
    if page then strip(page); fill(page); page.ContentVB:SetVisibility(1); title(page) end
end
local function act(a, m)
    if a.kind == "save" then
        local page = findPage(m)
        local name = ""
        pcall(function() name = page.SlotViewFilterText:GetText():ToString() end)
        local ok, r = PL().saveTemplate(name)
        if not ok then note(r) end
        pcall(function() page.SlotViewFilterText:SetText(FText("")) end)
        reopen(m)
    elseif a.kind == "load" then
        local ok, r = PL().applyTemplate(a.index)
        if not ok then note(r) end
        reopen(m)
    elseif a.kind == "delete" then
        M.askDelete(a.index, m)
    end
end

-- ---------------------------------------------------------------- "Delete the template?" (the player asked for a
-- confirmation, 2026-12-05): the game's own Yes/No dialog, fullscreenConfirmationGeneric_C. Its button events are
-- named the other way round: pressing Yes fires "dontKeep" (tried in play, 2026-12-05). The dialog hides itself
-- but stays in the viewport, so it is taken out after the answer.
local CONFIRM_CLASS = "/Game/UI/Elements/fullscreenConfirmationGeneric.fullscreenConfirmationGeneric_C"
local CONFIRM_YES = CONFIRM_CLASS .. ":BndEvt__fullscreenConfirmationGeneric_dontKeep_K2Node_ComponentBoundEvent_2_onReleased__DelegateSignature"
local CONFIRM_NO = CONFIRM_CLASS .. ":BndEvt__fullscreenConfirmationGeneric_keep_K2Node_ComponentBoundEvent_3_onReleased__DelegateSignature"
local hook                                      -- (below)
local later                                     -- (below; declared here so onConfirm sees it, not a nil global)
function M.askDelete(index, m)
    local list = PL().templates()
    local t = list and list[index]
    if not t then return end
    local w = create(CONFIRM_CLASS)
    if not w then note("the confirmation dialog could not be made"); return end
    hook()                                      -- (its class is loaded ahead of time; hooked here too, before any answer)
    w:AddToViewport(2000)
    w.TextBlock_0:SetText(FText(T("Delete the template \"{name}\"? This cannot be undone.", { name = tostring(t.name) })))
    M.confirm = { full = w:GetFullName(), index = index, name = t.name, menu = m:GetFullName() }
end
function M.onConfirm(w, yes)
    local c = M.confirm
    if not (c and valid(w) and w:GetFullName() == c.full) then return end
    M.confirm = nil
    later("confirm", function() M.confirmed(c, yes) end)
end
function M.confirmed(c, yes)
    for _, d in ipairs(FindAllOf("fullscreenConfirmationGeneric_C") or {}) do
        if valid(d) and d:GetFullName() == c.full then pcall(function() d:RemoveFromParent() end) end
    end
    if not yes then return end
    local list = PL().templates()
    -- the same template still (by name: the list could have changed meanwhile)
    if list and list[c.index] and list[c.index].name == c.name then
        local ok, r = PL().deleteTemplate(c.index)
        if not ok then note(r) end
    end
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        if valid(m) and m:GetFullName() == c.menu then reopen(m) end
    end
end

local function menuHolding(w)
    local full = pathOf(w)
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        if valid(m) then
            local page = findPage(m)
            if page and full:sub(1, #pathOf(page)) == pathOf(page) then return m end
        end
    end
    -- (our rows and buttons are made with the game instance as their outer, not inside the page: ask the open page)
    local p, m = pageOfMenu()
    return m
end

-- NOTHING IS DONE INSIDE A CLICK. The game froze for good (one thread spinning) on 2026-12-05 when Mods was clicked
-- in a game's Escape menu: most likely the Load Game screen's class had been unloaded with the level change and was
-- loaded (LoadAsset, a blocking load) inside the button's click handler. Since then a click only queues its work,
-- which runs a moment later from the mod's own pass (Bridge.after), and the classes are loaded ahead of time there.
later = function(what, fn)
    M.state.queued = what
    if Bridge.after then
        Bridge.after(0, function()
            M.state.queued = nil
            local ok, e = pcall(fn)
            if not ok then note(what .. ": " .. tostring(e)) end
        end)
    end
end
local function menuByName(full)
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        if valid(m) and m:GetFullName() == full then return m end
    end
    return nil
end
M.menuByName = menuByName

-- Ask one menu to build its navigation grid again (PROVEN.navi, the head of this file). The call is never made where
-- it is asked for: it is queued (later), so it runs from the mod's own pass, outside any hook and any click. There
-- the menu is looked up again by its name among the live mainMenu_widget_C objects (so it is valid, and of the class
-- that has the function: mainMenu_widget.hpp in the header dump lists "RebuildNaviGrid()" with no parameters; the
-- header prints every function as void, so whether it gives something back is not known, and nothing it gives back
-- is used), a line goes to the log BEFORE the call, and the call sits in a pcall. What came of it: mods_menu_status
-- (navi...).
function M.queueNavi(m, why)
    if not valid(m) then return false end
    local full = m:GetFullName()
    M.state.naviQueued = (M.state.naviQueued or 0) + 1
    later("navi", function()
        local mm = menuByName(full)
        if not mm then M.state.naviLast = "not called: the menu was gone"; return end
        Bridge.log("mods menu: calling RebuildNaviGrid on " .. full .. " (" .. tostring(why) .. ")")
        local ok, e = pcall(function() mm:RebuildNaviGrid() end)
        M.state.naviCalls = (M.state.naviCalls or 0) + 1
        M.state.naviLast = ok and "called, no error" or ("failed: " .. tostring(e))
        Bridge.log("mods menu: RebuildNaviGrid " .. M.state.naviLast)
    end)
    return true
end

-- one press is one action, even if a hook was made twice (a class reloaded under a live hook, a file reloaded)
local lastPress = { full = nil, at = -1 }
local function repeated(full)
    local now = os.clock()
    if lastPress.full == full and now - lastPress.at < 0.15 then return true end
    lastPress.full, lastPress.at = full, now
    return false
end

function M.onClick(b)
    if not valid(b) then return end
    local full = b:GetFullName()
    if (M.buttons[full] or M.actions[full]) and repeated(full) then return end
    if M.buttons[full] then
        -- What became of each press of "Mods" is kept for mods_menu_status (clicks, lastClick, openAsked, lastOpen,
        -- lastOpenSeen), since 2026-12-13: after the Settings screen had been opened and left, presses of "Mods" no
        -- longer opened the page and nothing told whether the press had arrived at all.
        M.state.clicks = (M.state.clicks or 0) + 1
        local holder, shown, nShown = nil, nil, 0
        for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
            if valid(m) and valid(m.main_buttons_vb) then
                if not holder and m.main_buttons_vb:GetChildIndex(b) >= 0 then holder = m end
                if ourButtonIn(m.main_buttons_vb) and m:IsVisible() then shown, nShown = m, nShown + 1 end
            end
        end
        -- (the button is in no menu's column, yet it was pressed: the one menu on show that has a Mods button is meant)
        local m = holder or (nShown == 1 and shown) or nil
        if not m then M.state.lastClick = "no menu holds the pressed button"; note("a press of Mods found no menu"); return end
        M.state.lastClick = holder and "queued" or "queued for the menu on show (the button was in no menu's column)"
        local mf = m:GetFullName()
        later("open", function()
            local mm = menuByName(mf)
            if not mm then M.state.lastClick = "the menu was gone before the page could open"; return end
            local ok, r = M.open(mm)
            if not ok then note("open: " .. tostring(r)) end
        end)
        return
    end
    local a = M.actions[full]
    if a then
        local m = menuHolding(b)
        if m then
            local mf = m:GetFullName()
            later(a.kind, function() local mm = menuByName(mf); if mm then act(a, mm) end end)
        end
    end
end

function M.onRowDown(r)
    if not valid(r) then return end
    local info = M.rowInfo[r:GetFullName()]
    if not (info and info.kind == "mod") then return end
    if repeated(r:GetFullName()) then return end
    later("switch " .. tostring(info.name), function()
        local now
        for _, e in ipairs(PL().catalog()) do if e.name == info.name then now = e.on end end
        if now == nil then return end
        PL().setOn({ [info.name] = not now })
        local page = pageOfMenu()
        if page then refresh(page) end
        M.state.switched = (M.state.switched or 0) + 1
    end)
end

-- ---------------------------------------------------------------- hooks (registered once their classes are loaded;
-- the callbacks look M up each time, so a reload of this file takes effect without a second hook)
-- A class can be unloaded and loaded again (between the title screen and a game: seen with the Load Game screen),
-- and a hook made on the old copy goes quiet: each hook remembers the class's address and is made again on a new one.
local function fresh(key, path)
    local c = StaticFindObject(path)
    if not valid(c) then return false end
    local addr = 0
    pcall(function() addr = c:GetAddress() end)
    local was = M.state[key .. "At"]
    if M.state[key] and was and was ~= addr then M.state[key] = false end
    M.state[key .. "At"] = addr
    return not M.state[key]
end
hook = function()
    fresh("rowHooked", ROW_CLASS); fresh("menuHooked", MENU_CLASS)
    if fresh("confirmHooked", CONFIRM_CLASS) then
        local ok, e = pcall(function()
            RegisterHook(CONFIRM_YES, function(ctx)
                local MM = Bridge.ModsMenu
                if MM and MM.onConfirm then pcall(MM.onConfirm, ctx:get(), true) end
            end)
            RegisterHook(CONFIRM_NO, function(ctx)
                local MM = Bridge.ModsMenu
                if MM and MM.onConfirm then pcall(MM.onConfirm, ctx:get(), false) end
            end)
        end)
        M.state.confirmHooked = ok
        if not ok then note(e) end
    end
    if fresh("clickHooked", BUTTON_BASE) then
        local ok, e = pcall(RegisterHook, CLICK, function(ctx)
            local MM = Bridge.ModsMenu
            if MM and MM.onClick then local ok2, e2 = pcall(MM.onClick, ctx:get()); if not ok2 then MM.state.lastError = tostring(e2) end end
        end)
        M.state.clickHooked = ok
        if not ok then note(e) end
    end
    if not M.state.rowHooked and valid(StaticFindObject(ROW_CLASS)) then
        local ok, e = pcall(RegisterHook, ROW_DOWN, function(ctx)
            local MM = Bridge.ModsMenu
            if MM and MM.onRowDown then local ok2, e2 = pcall(MM.onRowDown, ctx:get()); if not ok2 then MM.state.lastError = tostring(e2) end end
        end)
        M.state.rowHooked = ok
        if not ok then note(e) end
    end
    if M.state.menuHookVersion ~= 3 then M.state.menuHooked = false end     -- (older versions never fired: re-hook)
    if not M.state.menuHooked and valid(StaticFindObject(MENU_CLASS)) then
        -- The game builds a new menu every time Escape is pressed (seen 2026-12-05: Construct on each). The button is
        -- put in as the menu is built, inside its Construct, so it is there when the menu shows. The callback is the
        -- hook's first (before the game's own Construct): the after-callback of these blueprint events never ran
        -- (seen 2026-12-05), and the button only came from the 3 s pass. Safe: the button's class is the menu's own,
        -- always loaded; nothing is loaded here.
        local ok, e = pcall(function()
            RegisterHook(MENU_CLASS .. ":OnPauseMenuReopen", function(ctx)
                local MM = Bridge.ModsMenu
                if MM and MM.onMenuBuilt then pcall(MM.onMenuBuilt, ctx:get()) end
            end)
            RegisterHook(MENU_CLASS .. ":Construct", function(ctx)
                local MM = Bridge.ModsMenu
                if MM and MM.onMenuBuilt then pcall(MM.onMenuBuilt, ctx:get()) end
            end)
        end)
        M.state.menuHooked = ok
        if ok then M.state.menuHookVersion = 3 end
        if not ok then note(e) end
    end
end

-- the classes the page needs, loaded ahead of time while a menu shows (see class())
local NEEDED = { PAGE_CLASS, ROW_CLASS, CHECK_CLASS, SAVEBTN_CLASS, CONFIRM_CLASS }
function M.preload()
    for _, p in ipairs(NEEDED) do class(p, true) end
end
local function menuShowing()
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        if valid(m) and m:IsVisible() then return true end
    end
    return false
end

-- A new menu is being made: if its class was loaded anew (going from a game to the title screen, or back), the
-- hooks above sit on the old copy; hook the new one now, before the menu's Construct runs. Told by the game's native
-- parent class of the menu (never unloaded), so this one notice outlives every reload.
function M.onMenuMade()
    M.state.menusMade = (M.state.menusMade or 0) + 1
    hook()
end
local MENU_NATIVE = "/Script/ManorLords.MLMainMenuScreen"

-- A Mods click waiting for the game to load its Load Game screen (M.open): open ours once it is there. Looked at
-- ten times a second by the task below, and by the 3-second pass as well, so the click is finished even if the task
-- is gone.
function M.pendingPass()
    local pend = M.pending
    if not pend or os.clock() - (pend.looked or 0) < 0.25 then return end      -- (a failed StaticFindObject costs ~20 ms)
    pend.looked = os.clock()
    if os.clock() - pend.at > 10 then
        M.pending = nil
        M.state.lastOpen = "gave up: the game did not load its Load Game screen within 10 s"
        note("the game did not load its Load Game screen within 10 s")
    elseif valid(StaticFindObject(PAGE_CLASS)) and valid(StaticFindObject(ROW_CLASS)) then
        M.pending = nil
        local m = menuByName(pend.menu)
        if m then local ok, e = pcall(M.open, m); if not ok then note("open: " .. tostring(e)) end
        else M.state.lastOpen = "the menu was gone when its Load Game screen had loaded" end
    end
end

-- every 3 seconds from the core's periodic pass (it runs in menus too)
function M.tick()
    hook()
    pcall(M.pendingPass)
    if not M.state.notifyOn and type(NotifyOnNewObject) == "function" and valid(StaticFindObject(MENU_NATIVE)) then
        local ok, e = pcall(NotifyOnNewObject, MENU_NATIVE, function()
            local MM = Bridge.ModsMenu
            if MM and MM.onMenuMade then pcall(MM.onMenuMade) end
        end)
        M.state.notifyOn = ok
        if not ok then note("notify: " .. tostring(e)) end
    end
    M.ensureAll()
end
-- and twice a second from the task pass, so the button is there as the Escape menu opens (the periodic pass alone
-- took seconds) and the classes are loaded before anyone clicks
local quickAt = 0
if Bridge.startTask then
    Bridge.startTask("mods_menu", function()
        local MM = Bridge.ModsMenu
        if not MM then return false end
        -- (all of it in a pcall: Bridge.runTasks drops for good a task whose step fails once, and a Mods click that
        -- waits for the Load Game screen is finished here)
        local okt, et = pcall(function()
            MM.state.taskAt = os.clock()
            if MM.pendingPass then MM.pendingPass() end
            if os.clock() - quickAt < 0.5 then return end
            if Bridge.frameDriven and Bridge.frameDriven() then return end   -- in play: nothing (the hooks and the 3 s pass do it)
            quickAt = os.clock()
            if menuShowing() then
                pcall(MM.ensureAll)
                local ok, e = pcall(MM.preload)
                if not ok then note("preload: " .. tostring(e)) end
            end
        end)
        if not okt then note("task: " .. tostring(et)) end
        return false
    end)
end

function Bridge.commands.mods_menu_status()
    local s = {}
    for k, v in pairs(M.state) do s[k] = v end
    local n = 0
    for _ in pairs(M.buttons) do n = n + 1 end
    s.buttonsMade = n
    -- Each live menu and its Mods button, read only (fields named in mainMenu_widget.hpp and W_MaterialButton.hpp of
    -- the header dump): is the menu on show, has it hidden its buttons, which screen is its active one; is our
    -- button there, on show, and switched inactive. For a press of Mods that does nothing: if clicks does not rise,
    -- the press never arrived, and this says what the button looked like to the game.
    s.menus = {}
    pcall(function()
        local function flag(v) if type(v) == "boolean" then return v end return nil end
        for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
            if valid(m) and not m:GetFullName():find("Default__", 1, true) then
                local e = { menu = m:GetFullName():match("[^.:]+$"), onShow = m:IsVisible(), buttonsHidden = flag(m.MenuButtonsHidden) }
                local am = m.activeMenu
                if valid(am) then
                    e.active = am:GetFullName():match("[^.:]+$")
                    e.activeIsOurs = M.pages[m:GetFullName()] == am:GetFullName()
                end
                local vb = m.main_buttons_vb
                local b, at = nil, nil
                if valid(vb) then b, at = ourButtonIn(vb) end
                if b then
                    e.button = { place = at, of = vb:GetChildrenCount(), vis = tonumber(b:GetVisibility()), onShow = b:IsVisible(), inactive = flag(b.bInactive) }
                end
                s.menus[#s.menus + 1] = e
            end
        end
    end)
    return s
end
function Bridge.commands.mods_menu_open()
    local m = FindFirstOf("mainMenu_widget_C")
    local ok, r = M.open(m)
    return { ok = ok, result = r }
end
-- The manual steps of this page. One step per request; without go = true a step only says what it would do.
--   navi   one call of the menu's own RebuildNaviGrid() on the menu that is on show and holds our button (M.queueNavi:
--          queued, the menu looked up again and checked, a log line before, inside pcall). A NEW KIND OF CALL: OFF
--          unless go = true is given by hand, with the game's menu open, for a watched test. If it does no harm and
--          the arrow keys then reach "Mods", PROVEN.navi at the head of this file is set true.
--          "On show" is the menu's own IsVisible, which is also true of a menu the game has closed and not yet thrown
--          away (it builds a new one at every press of Escape). So with more than one such menu the step does not
--          choose: it lists them, and wants menu = <number in that list>. On the title screen there is one.
function Bridge.commands.mods_menu_step(args)
    args = args or {}
    local step = tostring(args.step or "")
    if step == "" then
        return { ok = true, steps = { "navi" }, proven = { navi = PROVEN.navi == true },
                 note = "one step per request; without go = true a step only says what it would do" }
    end
    if step ~= "navi" then return { ok = false, error = "no step " .. step } end
    local found = {}
    for _, m in ipairs(FindAllOf("mainMenu_widget_C") or {}) do
        if valid(m) then
            local vb = m.main_buttons_vb
            if valid(vb) and ourButtonIn(vb) and m:IsVisible() then found[#found + 1] = m end
        end
    end
    if #found == 0 then return { ok = false, error = "no menu on show holds the Mods button: open the game's menu first" } end
    local pick = found[1]
    if #found > 1 then
        local listed = {}
        for i, m in ipairs(found) do listed[i] = m:GetFullName() end
        pick = found[math.tointeger(tonumber(args.menu) or 0) or 0]
        if not pick then
            return { ok = false, menus = listed, error = #found .. " menus hold the Mods button and count as on show (the game keeps closed ones for a while): "
                .. "give menu = 1 to " .. #found .. ", or try on the title screen, where there is one" }
        end
    end
    local full = pick:GetFullName()
    if args.go ~= true then
        return { ok = true, would = "queue ONE call of RebuildNaviGrid() on " .. full .. ": looked up again and checked, a log line before, inside pcall",
                 menus = #found, proven = PROVEN.navi == true,
                 note = "a new kind of call: this mod has never called RebuildNaviGrid. Save first; add go = true to do it" }
    end
    local queued = M.queueNavi(pick, "the manual step")
    return { ok = queued == true, queued = queued == true, menu = full, menus = #found,
             note = "it runs a moment from now; what came of it is in mods_menu_status (naviCalls, naviLast)" }
end
