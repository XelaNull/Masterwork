-- Retinue screen: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_retinue_ui.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- retinue_ui: makes the retinue customisation screen (retinueEditor_C) tell the truth about the mod.
--
-- What the game does on its own (checked live): updateExpertise() writes "<sum of the retinue's
-- combatExperience> / 1,000" into TextBlock_596 and sum/1000 into ProgressBar_73. "Defeated foes" is a
-- heading with nothing under it. The four skillTier widgets show I..IV in a fixed 48x48 box and the
-- sixteen retinueSkill buttons show a padlock; a retinueSkill has a button and an icon but no text.
--
-- What this module shows instead (reworked 2026-12-13 after the player called the screen "very confusing": every slot
-- showed a padlock whatever its state, nothing named a skill without hovering, the rows were grey, and the block under
-- the name mixed the man with his retinue):
-- Since the second round that evening ("the right side looks really cramped and not styled", "it says he is highest
-- rank but only rows 1 and 2 opened") the two columns are told apart BY PLACE:
--   LEFT, the retinue's:
--   Expertise heading : "Retinue skills: 2 of 4 tiers open" / "Retinue skills: all 4 tiers open"
--   bar text + bar    : the retinue's way to its NEXT tier, "85 of 150 experience together, to tier III" (the bar fills
--                       from the tier held to the next), or "All tiers open: 320 experience together"; the words stand
--                       on a line of their own above the bar line
--   under the tree    : one line of our own, "Tiers open with your retainers' experience together, won in battle. They
--                       cost nothing."; the answer to a click or key press stands there while it is fresh
--   RIGHT, the man's  : text blocks of our own under his name, where the game's "Defeated foes" row stands (that row
--                       is collapsed as a whole meanwhile): his rank large; "41 experience, the highest rank" or
--                       "14 of 26 experience to Hardened"; "+30% attack and defence from experience"; then gold labels
--                       "Service", "Training" and (only when it touches him) "Quirk", each over its light lines.
--                       Nothing about the retinue. If the blocks cannot stand, the same lines go into the game's one
--                       text field (its label replaced, the skull beside it taken away).
--   tier rows I..IV   : the RETINUE's skill tiers (mod_retinue_skills.lua). The game leaves all four rows disabled,
--                       which is why they drew grey and took no click: an OPEN tier's row is enabled, a locked one
--                       keeps the game's look. Beside the slots, one line of words of our own per row:
--                       "Tactics: opens when your retainers together have 60 experience (now 58)" / "Drill: choose one"
--                       / "Drill: Sword drill, +2% attack". The numeral's tooltip says what opens a tier.
--   skill slots       : three per row carry a skill, skill 1 on the LEFT. Locked tier: the game's padlocks. Open tier:
--                       all three slots show their skills' own pictures, lit, whether or not one is chosen; the chosen
--                       one gold, the others pale. The tooltip gives name, effect and state in full. The fourth slot
--                       is collapsed.
--   choosing          : click a slot (the slot's button is bound to the screen's own updateExpertise, which
--                       this module hooks; the slot under the mouse is the one clicked), or Ctrl+M / Ctrl+N.
-- If mod_retinue_skills is not loaded the rows fall back to the selected retainer's experience ranks, and heading and
-- bar are his too ("Expertise: Champion", "14 of 26 experience to Hardened" / "Highest rank").
-- It writes text, tooltips, one bar value, render opacity, visibility, a row's enabled state, a slot's picture and its
-- colour, text blocks of its own (one per row, one under the tree, the man's lines) and a click binding on that one screen (the calls of a new kind each behind a
-- switch in PROVEN below). It changes no gameplay value itself and saves nothing.

local CONFIG = {
    enabled = true,           -- false: put the game's own texts back and do nothing
    dimOpacity = 0.6,         -- how faint a locked tier row's numeral is drawn (1 = not dimmed)
    showHeadingRank = true,   -- add the selected retainer's rank to the "Expertise" heading
    replaceBar = true,        -- replace the game's "sum / 1,000" bar with the selected retainer's progress to his next rank
    barTextAbove = true,      -- write the bar's words on a line of their own above the bar (false: on the bar line, where the game writes)
    showFoes = true,          -- show the selected retainer's rank, service, training and quirk under his name (in place of the game's "Defeated foes")
    manBlocks = true,         -- ... as lines of our own, with gold labels (false: all in the game's one text field)
    maxFoesLines = 10,        -- most lines written into that one field when it is used
    treeNote = true,          -- a line under the tree on what opens a tier
    noteLineChars = 56,       -- that line is broken into lines of at most this many letters
    maxLineChars = 62,        -- longer lines are wrapped at a space so the panel does not grow sideways
    maxServiceLines = 2,      -- most lines taken from the service record module
    tierTooltips = true,      -- tooltips on the tier numerals
    skillTooltips = true,     -- tooltips on the skill slots
    showSkills = true,        -- show the retinue skill tree in the rows (needs mod_retinue_skills)
    rowTexts = true,          -- a line of words beside each tier row: when it opens, or the skill chosen and what it gives
    rowLineChars = 28,        -- the words beside a tier row are broken into lines of at most this many letters
    clickToChoose = true,     -- clicking a slot chooses its skill
    slotChosenOpacity = 1.0,  -- how a slot is drawn when its skill is the chosen one
    slotOpenOpacity = 1.0,    -- ... when its tier is open and its skill can be chosen
    slotOtherOpacity = 0.7,   -- ... when another skill of its tier is chosen (only used where the pictures cannot be coloured)
    slotLockedOpacity = 0.5,  -- ... when its tier is still locked
    greyLockedRows = true,    -- a locked tier's row keeps the game's grey look, its words too (false: lit like an open row, only its padlocks stay dark)
    hideUnusedSlots = true,   -- hide slots that carry no skill (the fourth of each row)
    hideFoesIcon = true,      -- take the game's skull picture away while our lines stand beside it (it is stretched to the height of the text)
    noticeSeconds = 8,        -- how long the answer to a click or key press stays on screen
    openGraceSeconds = 0.5,   -- clicks are ignored for this long after the screen opens
    otherModulesSeconds = 10, -- how often the quirks/training/service lines are re-read (also whenever the screen opens or the selection changes)
    applyInHook = false,      -- false: a hook only marks the screen for redrawing, which happens within 0.1 s (safest);
                              -- true: redraw inside the game's own call (no brief flash of the game's text, more work in the hook)
}
if Bridge.applySettings then Bridge.applySettings("retinue_ui", CONFIG) end   -- the player's own values from data/settings.lua

-- The starting and the full experience are the core's (commands.lua BASE_XP and the retinue setting FULL_XP,
-- read through Bridge.XP each time they are needed), so the bar, the "bonus stops at" line and the ranks
-- always agree with the bonus really given.
local function baseXp() return tonumber(Bridge.XP and Bridge.XP.base) or 5.0 end
local function fullXp() return tonumber(Bridge.XP and Bridge.XP.full) or 41.0 end
-- a retainer's own rank by experience (shown in the heading): the first starts at the starting experience,
-- the last at the full experience
local RANKS = {
    { name = "Recruit",  numeral = "I" },
    { name = "Seasoned", numeral = "II",  xp = 14.0 },
    { name = "Hardened", numeral = "III", xp = 26.0 },   -- not "Veteran": that word is a quirk in this game
    { name = "Champion", numeral = "IV" },
}
local function ranks()
    RANKS[1].xp, RANKS[#RANKS].xp = baseXp(), fullXp()
    return RANKS
end

Bridge.G.retinue_ui = Bridge.G.retinue_ui or {}
local S = Bridge.G.retinue_ui
S.hooked = S.hooked or {}        -- function name -> true (hooks are registered once per game run)
S.hookCalls = S.hookCalls or {}  -- function name -> how many times the game called it
S.wrote = S.wrote or {}          -- text block -> the last text we put there
S.base = S.base or {}            -- text block -> the game's own text (what we restore)
S.shown = S.shown or {}

-- Game calls of a new kind on this screen, each behind its own switch. true: the call was watched in play on this
-- screen, or the same call on the same kind of widget is in use elsewhere in this mod (named). false: never run; the
-- screen then shows what stands after "off:". A test flips them through Bridge.mods.retinue_ui.proven.
local PROVEN = {
    -- 2026-12-13 19:41, watched: icon_img:SetBrushFromTexture(texture, false) on a retinueSkill slot showed the sword
    -- picture, no error. off: every slot keeps the game's padlock.
    slotIcon = true,
    -- 2026-12-13 19:41-19:47, watched: icon_img:SetBrushTintColor({ SpecifiedColor, ColorUseRule = 0 }) turned the
    -- picture pale gold (the game's own tint reads 0.12, 0.12, 0.12: near black). off: the states differ by render
    -- opacity only (slotOtherOpacity, slotLockedOpacity).
    iconTint = true,
    -- 2026-12-13 19:47, watched: skills_hb_tier1:SetIsEnabled(true); the numeral, the rings and the picture all drew
    -- clearly brighter (the game leaves the four rows disabled). off: the rows stay grey and may take no click.
    rowEnable = true,
    -- 2026-12-13 20:02, seen on the new screen: the four rows did not stand under each other (the game centres each
    -- row in the column, so a row moved with the length of our words beside it). The row's slot in the column is set
    -- to the left: slot:SetHorizontalAlignment(1), the call workshop_expertise makes on its label's slot. off: centred.
    rowLeft = true,
    -- 2026-12-13, in play all day in workshop_expertise (setTimeLabel): StaticConstructObject(a text block's class, the
    -- screen's WidgetTree), SetFont, SetRenderOpacity, AddChildTo...Box, slot:SetPadding, SetText, and RemoveChild to
    -- take it out; found again as the only text block among the box's direct children (GetChildrenCount, GetChildAt).
    -- off: no words beside the rows; the block under the name lists the chosen skills instead.
    rowText = true,
    -- 2026-12-13: slot:SetVerticalAlignment(2) on the HorizontalBoxSlot that AddChildToHorizontalBox returned is in use in
    -- fair_fight (its button, line 2903) and claims (line 846). off: the words stand at the top of the row.
    rowTextCentre = true,
    -- 2026-12-13: SetColorAndOpacity({ SpecifiedColor, ColorUseRule }) on a text block of our own, with the colour read
    -- from one of the screen's, is in use in game_texts (line 486), contracts (839) and the Mods page (279).
    -- off: the words keep a new text block's own white.
    rowTextColour = true,
    -- 2026-12-13: SetVisibility(1) (collapsed) on a user widget that is a box's child is in use in popups (the scrolls
    -- put away, line 706); this plugin already set 2 (hidden) on these very slots. off: the fourth slot is hidden as
    -- before and keeps its room, so the words begin one slot further right.
    collapseSpareSlot = true,
    -- 2026-12-13: SetVisibility(1) on a UImage is in use in breed_release (the tooltip's ruled lines, line 878) and
    -- popups (a message's picture, line 137). off: the skull picture stays, stretched to the height of our lines.
    foesIconHide = true,
    -- 2026-12-13: the man's own lines as text blocks of ours under his name, in the column that holds the game's
    -- "Defeated foes" row: the rowText recipe with AddChildToVerticalBox and slot:SetHorizontalAlignment exactly as
    -- workshop_expertise's setTimeLabel makes them, and SetVisibility(1) on a HorizontalBox (the game's row, collapsed
    -- as a whole meanwhile) as companies (line 1846) and events (1317) do on timeLeft_HB. off: the man's lines stand
    -- in the game's one text field, as on the first rework.
    manBlocks = true,
    -- 2026-12-13: SetJustification(the number read from the game's own line under the name) on a text block of ours
    -- is in use in traders (line 1228). off: our lines keep a new block's own justification (left).
    manJustify = true,
    -- 2026-12-13: one text block of ours appended to the column the four rows stand in (skill_vb), the same recipe.
    -- off: the sentence on what opens a tier is in the tooltips only, and the answer to a click stands under the man.
    treeNote = true,
}

local TIER_FIELDS = { "skillTier", "skillTier_1", "skillTier_2", "skillTier_3" }
local ROW_FIELDS = { "skills_hb_tier1", "skills_hb_tier1_1", "skills_hb_tier1_2", "skills_hb_tier1_3" }
-- The slots of each row as they stand ON SCREEN, left to right (the live tree, read 2026-12-13): skill 1 of a tier is
-- the left slot. In the first row the field without a number is the MIDDLE one. (Until that day the slots were taken
-- in the order of their numbers, retinueSkill, _1, _2 ..., which put tier I's first skill in the middle and its second
-- on the left; the other three rows came out right.) The fourth of each row carries no skill.
local SLOT_FIELDS = {
    { "retinueSkill_1",  "retinueSkill",    "retinueSkill_2",  "retinueSkill_3" },
    { "retinueSkill_4",  "retinueSkill_5",  "retinueSkill_6",  "retinueSkill_7" },
    { "retinueSkill_8",  "retinueSkill_9",  "retinueSkill_10", "retinueSkill_11" },
    { "retinueSkill_12", "retinueSkill_13", "retinueSkill_14", "retinueSkill_15" },
}
local SLOTS_PER_TIER = 4
local CLICK_FN = "updateExpertise"   -- the screen's own function the slot buttons are bound to (no parameters, only redraws the bar)
local VIS_SHOWN, VIS_HIDDEN, VIS_COLLAPSED = 4, 2, 1   -- ESlateVisibility: the slots' own value (SelfHitTestInvisible), Hidden, Collapsed

-- The pictures on the slots: textures of the game's that are loaded while the screen is open, looked up by path and
-- never loaded by us. One table, by the skill's id in retinue_skills; an id it does not know gets OTHER_ICON; a
-- picture that is not found leaves that slot its padlock.
local ICON_DIR = "/Game/ManorLords/UI/Icons/Flat/"
local PADLOCK = "padlock"            -- what the game draws on every slot (put back by restore)
local OTHER_ICON = "round-star"
local SKILL_ICON = {
    sword_drill = "sword-brandish", shield_drill = "shield",         even_drill = "scales",
    press = "axe-swing",            hold = "defensive-wall",         close_order = "shield-echoes",
    shock = "charging-bull",        guard = "checked-shield",        breakers = "flat-hammer",
    champions = "laurel-crown",     iron_guard = "visored-helm",     campaigners = "sands-of-time",
}
-- The colour of a slot's picture (its brush tint), by the slot's state. The game's own is the last, near black.
local TINT = {
    chosen = { 1.0, 0.80, 0.40 },    -- gold: the skill chosen for its tier
    open   = { 0.75, 0.72, 0.65 },   -- parchment: the tier is open and nothing is chosen in it yet
    other  = { 0.75, 0.72, 0.65 },   -- the same parchment: another skill of this tier is the chosen one. (The player, 2026-12-13:
                                     -- "if a row is unlocked the entire set of icons should show": lit, not dimmed away.)
    locked = { 0.12, 0.12, 0.12 },   -- the game's own (read live 2026-12-13); what restore puts back
}
local function tintOf(c) return { SpecifiedColor = { R = c[1], G = c[2], B = c[3], A = 1.0 }, ColorUseRule = 0 } end
-- the screen's text blocks our row words take their lettering from (the first that is there): the small lines under
-- the retainer's name, else the bar's text
local ROW_FONT_FROM = { "txt_foesDefeated", "TextBlock_596" }
-- the stats a quirk or a training line names (the words are keys of the quirks and retinue_skills language files too)
local STAT_ORDER = { "att", "def", "block", "charge", "rangedAtt" }
local STAT_WORD = { att = "attack", def = "defence", block = "block", charge = "charge", rangedAtt = "ranged attack" }

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- A text in the player's language (the English is the key in lang/<language>.lua); English when there is none.
-- The rank names of RANKS are keys too. What the other modules hand over (skill names, effects, service and
-- training lines) is already in the player's language.
local function tr(s, a)
    if type(s) ~= "string" then return s end
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, "retinue_ui")
        if ok and type(r) == "string" then return r end
    end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end))
end

-- a new screen object: forget what we wrote on the old one
local function forgetScreen()
    S.wrote, S.base, S.tipsDone, S.tierBase, S.tierTip = {}, {}, nil, nil, nil
    S.slotTip, S.slotLook, S.slotIcon, S.rowWords, S.bound = nil, nil, nil, nil, nil
    S.foesIconVis, S.foesIconNote = nil, nil   -- a new screen object has the game's own picture, as the game shows it
    S.blocks, S.blockShape, S.foesRowVis, S.barTip = nil, nil, nil, nil
    S.manBlocksNote, S.treeNoteOff, S.manCleared, S.noteCleared = nil, nil, nil, nil
    S.other = nil   -- the lines read from the other modules (kept by unit key) may be from the game before
end

local function addressOf(o)
    local ok, a = pcall(function() return o:GetAddress() end)
    if ok and type(a) == "number" then return a end
    return nil
end

-- The live screen: the instance under /Engine/Transient (the other one is the blueprint's template).
-- No game object is kept between calls. Only the screen's full name (a string) and its address (a number,
-- to notice a new object under the old name) are remembered; the object is looked up again every time.
local function findWidget()
    if S.widgetPath then
        local o = nil
        pcall(function() o = StaticFindObject(S.widgetPath) end)
        if valid(o) and o:GetFullName() == S.widgetFull then
            local a = addressOf(o)
            if a ~= S.widgetAddr then S.widgetAddr = a; forgetScreen() end
            return o
        end
        S.widgetPath, S.widgetFull, S.widgetAddr = nil, nil, nil
    end
    for _, w in ipairs(FindAllOf("retinueEditor_C") or {}) do
        if valid(w) then
            local full = w:GetFullName()
            local path = full:match("^%S+%s+(.+)$")
            if path and full:find("/Engine/Transient", 1, true) then
                S.widgetPath, S.widgetFull, S.widgetAddr = path, full, addressOf(w)
                forgetScreen()
                return w
            end
        end
    end
    return nil
end

local function getText(tb)
    local ok, s = pcall(function() return tb:GetText():ToString() end)
    if ok and type(s) == "string" then return s end
    return nil
end

-- What the block under the retainer's name held until 2026-12-13: the game's label "Defeated foes" with this mark after
-- it, then our lines. The label is no longer kept (the block begins with the man's own line); the mark is still looked
-- for, so that a text of the old kind left on the screen is told from the game's.
local FOES_MARK = "(the game keeps no tally)"
-- the game's own label of that block, in English: written back only when the game's text was never seen (see gameText)
local GAME_LABEL = { txt_foesDefeated = "Defeated foes", txt_expertise = "Expertise" }

-- If the module's memory was lost while our text is still on the screen (Lua state reset), the text we
-- read back is our own, not the game's. For the heading, our addition is stripped so it is never appended twice
-- (looked for in the player's language and in English). For the block under the name, a text of ours (several lines, or
-- one that begins with a rank word, or the old kind with its mark) says nothing of the game's label: nil, and the
-- label already known is kept.
local function gameText(field, cur)
    if field == "txt_foesDefeated" then
        for _, mark in ipairs({ " " .. tr(FOES_MARK), " " .. FOES_MARK }) do
            local at = cur:find(mark, 1, true)
            if at then return cur:sub(1, at - 1) end
        end
        if cur:find("\n", 1, true) then return nil end
        for _, rank in ipairs(RANKS) do
            for _, word in ipairs({ tr(rank.name), rank.name }) do
                if cur:find(word .. ":", 1, true) == 1 then return nil end
            end
        end
    elseif field == "txt_expertise" then
        for _, rank in ipairs(RANKS) do
            for _, word in ipairs({ tr(rank.name), rank.name }) do
                local at = cur:find(": " .. word, 1, true)
                if at then return cur:sub(1, at - 1) end
            end
        end
        if cur:find(":", 1, true) then return nil end   -- "Retinue skills: 2 of 4 tiers open": ours, the game's word has no colon
    end
    return cur
end

-- Write `text` into a text block, remembering the game's own text so it can be restored.
-- If the block holds something we did not write, the game has rewritten it: that is the new base.
local function setManaged(w, field, makeText)
    local tb = w[field]
    if not valid(tb) then return end
    local cur = getText(tb)
    if cur == nil then return end
    if cur ~= S.wrote[field] then
        local own = gameText(field, cur)
        if own ~= nil then S.base[field] = own end
    end
    local text = makeText(S.base[field] or "")
    if text == nil then text = S.base[field] or cur end
    if cur ~= text then tb:SetText(FText(text)) end
    S.wrote[field] = text
end

local function restoreManaged(w, field)
    local tb = w[field]
    if not valid(tb) then return end
    local base = S.base[field]
    -- our lines are on the screen and the game's label was never seen (our memory was lost with them on it): the
    -- label as the game has it in English, in the player's language where the mod's files know it
    if base == nil and GAME_LABEL[field] and S.wrote[field] ~= nil then base = tr(GAME_LABEL[field]) end
    if base == nil then return end
    local cur = getText(tb)
    if cur ~= nil and cur == S.wrote[field] and cur ~= base then tb:SetText(FText(base)) end
    S.wrote[field] = nil
end

-- Add `s` to `out`, broken at spaces into lines of at most `max` letters (CONFIG.maxLineChars when not given; nothing
-- is cut off). A line is ended after a comma or a semicolon rather than in the middle of a clause, when one stands in
-- the last two fifths of the line. Counted in characters, not bytes: a translated line has letters of several bytes
-- (a space is always one byte).
local function chars(x)
    if utf8 then local ok, n = pcall(utf8.len, x); if ok and n then return n end end
    return #x
end
local function addWrapped(out, s, max)
    s = tostring(s):gsub("[\r\n]+", " ")
    max = tonumber(max) or CONFIG.maxLineChars
    while max > 0 and chars(s) > max do
        local at, clause = nil, nil
        local from = max + 1                    -- the byte where character number max + 1 begins
        if utf8 then local ok, b = pcall(utf8.offset, s, max + 1); if ok and b then from = b end end
        for i = from, 2, -1 do
            if s:sub(i, i) == " " then
                at = at or i
                if i * 5 < from * 3 then break end
                local before = s:sub(i - 1, i - 1)
                if before == "," or before == ";" then clause = i; break end
            end
        end
        at = clause or at
        if not at then break end   -- one very long word: leave it whole
        out[#out + 1] = s:sub(1, at - 1)
        s = s:sub(at + 1)
    end
    if #s > 0 then out[#out + 1] = s end
end

-- `head`, then the parts of `list` after it with ", " between, on as few lines of at most `max` letters as they need:
-- a line ends at a comma, never inside a part ("Tactics: Close order," / "+1% attack, +1% defence," / "+3% block").
local function packList(head, list, max)
    local out, line = {}, head
    for _, part in ipairs(list) do
        if line == "" then line = part
        elseif max > 0 and chars(line) + 2 + chars(part) > max then out[#out + 1] = line .. ","; line = part
        else line = line .. ", " .. part end
    end
    if line ~= "" then out[#out + 1] = line end
    local lines = {}
    for _, l in ipairs(out) do addWrapped(lines, l, max) end   -- (a part longer than a line is still broken at a space)
    return lines
end

-- Numbers as the player reads them: whole (the fractions are kept in full, not shown).
local function fmt(v) return string.format("%.1f", v) end
local function whole(v) if v == math.floor(v) then return string.format("%d", v) end return fmt(v) end
-- experience gathered: rounded DOWN, so that "13 of 14" is never shown as 14 before the rank is reached
local function wholeDown(v) return string.format("%d", math.floor(v + 0.0001)) end
-- a share or a distance: to the nearest whole number
local function wholeNear(v) return string.format("%d", math.floor(v + 0.5)) end

local function bonusPct(xp)
    if type(Bridge.xpBonus) ~= "function" then return nil end
    local ok, b = pcall(Bridge.xpBonus, xp)
    if ok and type(b) == "number" then return b * 100 end
    return nil
end

-- index of the highest rank reached (0 if none)
local function rankOf(xp)
    local r = 0
    for i, rank in ipairs(ranks()) do if xp >= rank.xp - 0.001 then r = i end end
    return r
end

-- The entry about this one man in a status list. Two retainers can share a first name, so the entry is
-- matched by the unit's key (its GetFullName(), stable for the session) when the list carries keys; by
-- name only for a list without keys, and then only when exactly one entry has that name.
local function entryFor(list, name, key)
    local keyed, byName, count = false, nil, 0
    for _, e in ipairs(list) do
        if type(e) == "table" then
            if e.key ~= nil then
                keyed = true
                if key ~= nil and e.key == key then return e end
            elseif e.name == name then
                byName = e; count = count + 1
            end
        end
    end
    if keyed or count ~= 1 then return nil end   -- a keyed list with no entry for him, or namesakes: say nothing
    return byName
end

-- this retainer's entry in another module's status command, if that module is loaded: the entry, the whole status
local function otherEntry(command, name, key)
    local f = Bridge.commands[command]
    if type(f) ~= "function" then return nil end
    local ok, st = pcall(f)
    if not ok or type(st) ~= "table" then return nil end
    for _, listKey in ipairs({ "retainers", "units", "soldiers", "list" }) do
        local list = st[listKey]
        if type(list) == "table" then
            local e = entryFor(list, name, key)
            if e then return e, st end
        end
    end
    return nil
end

-- a line about this retainer from another module's status command, if that module is loaded
local function otherLine(command, name, key)
    local e, st = otherEntry(command, name, key)
    if not e then return nil end
    local s = e.effect or e.summary or e.line or e.text or e.status
    if type(s) == "string" and s ~= "" then return s end
    -- no ready-made sentence: build one from the numbers the training module lists
    local parts = {}
    local caps = type(st.caps) == "table" and st.caps or {}
    for _, k in ipairs({ "melee", "archery" }) do
        local v = tonumber(e[k])
        if v and (k == "melee" or v >= 0.05) then   -- archery is left out for a man who has none
            parts[#parts + 1] = k .. " " .. string.format("%.1f", v) ..
                (tonumber(caps[k]) and (" of " .. string.format("%g", tonumber(caps[k]))) or "")
        end
    end
    for _, p in ipairs({ { "attPct", "attack" }, { "blockPct", "block" }, { "rangedPct", "ranged attack" } }) do
        local v = tonumber(e[p[1]])
        if v and math.abs(v) >= 0.05 then parts[#parts + 1] = string.format("%+.1f%% %s", v, p[2]) end
    end
    if #parts > 0 then return table.concat(parts, ", ") end
    return nil
end

-- What this man's quirk does TO HIM, for the block under his name: only the shares of a stat the game gives him (a
-- share of a stat he has at zero, a melee man's ranged attack, changes nothing), and nothing in brackets. The quirks
-- module lists every share as whole per cent by stat (`pct`); a stat it does not tell the player of (armour piercing,
-- effect unproven) is not in STAT_ORDER and so is not named here either. Returns the words after "Quirk: ", or nil.
-- Reads the man's own stat numbers (as the quirks and the skills modules do on every look of theirs).
local function quirkLine(name, key, u)
    local e = otherEntry("quirks_status", name, key)
    if not e then return nil end
    local pct = type(e.pct) == "table" and e.pct or nil
    if not pct then return nil end                    -- a quirk with no share at all: nothing to say
    local parts = {}
    for _, f in ipairs(STAT_ORDER) do
        local p = tonumber(pct[f])
        if p and p ~= 0 then
            local has = nil
            if valid(u) then pcall(function() has = u[f] end) end
            if not (type(has) == "number" and math.abs(has) <= 0.0001) then   -- (a stat that cannot be read is taken as his)
                local n = math.floor(math.abs(p) + 0.5)
                parts[#parts + 1] = (p > 0 and "+" or "-") .. string.format("%d%% %s", n, tr(STAT_WORD[f]))
            end
        end
    end
    if #parts > 0 then return table.concat(parts, ", ") end
    return nil                                        -- nothing of it touches him: no line at all
end

-- the selected retainer's service record, if the service record module offers one (a list of sentences)
local function serviceLines(u)
    local out = {}
    if type(Bridge.serviceRecordLines) ~= "function" or not valid(u) then return out end
    local ok, res = pcall(Bridge.serviceRecordLines, u)
    if not ok then return out end
    if type(res) == "string" then res = { res } end
    if type(res) ~= "table" then return out end
    for _, line in ipairs(res) do
        if type(line) == "string" and line ~= "" and #out < CONFIG.maxServiceLines then out[#out + 1] = line end
    end
    return out
end

-- the unit's key as the other modules list it (a string; nil if it cannot be read)
local function unitKey(u)
    local key = nil
    if valid(u) then pcall(function() key = u:GetFullName() end) end
    if type(key) == "string" and key ~= "" then return key end
    return nil
end

-- the lines kept per man by his unit key (two namesakes have two keys), by name only if the key is unreadable
local function otherLines(name, u)
    local now = os.time()
    local key = unitKey(u)
    local slot = key or ("name:" .. name)
    S.other = S.other or {}
    local c = S.other[slot]
    if not c or now - c.at >= CONFIG.otherModulesSeconds then
        c = { at = now, quirk = quirkLine(name, key, u), training = otherLine("training_status", name, key), service = serviceLines(u) }
        S.other[slot] = c
    end
    S.otherSlot = slot
    return c
end
-- (The squad's kill count is no longer shown: the game's killTimes list was empty for every squad and in
-- every battle recorded, so "kills by the whole squad" was never more than 0. The service record lines
-- carry the foes that fell in the man's battles when the game's records give them.)

local function setTip(obj, text)
    if valid(obj) then pcall(function() obj:SetToolTipText(FText(text)) end) end
end

-- the game's own function puts its total and bar back; the flag keeps our click detection out of it
local function gameUpdateExpertise(w)
    S.selfCall = true
    pcall(function() w:updateExpertise() end)
    S.selfCall = false
end

-- ---------------------------------------------------------------- the retinue skill tree
local function skillsModule()
    if not CONFIG.showSkills then return nil end
    local m = Bridge.mods and Bridge.mods.retinue_skills
    if type(m) == "table" and type(m.view) == "function" then return m end
    return nil
end

local function squadIdOf(w)
    local id = nil
    pcall(function() id = w.squadID.Value end)
    if type(id) == "number" and id > 0 then return id end
    return nil
end

local function skillsView(w)
    local m = skillsModule()
    if not m then return nil end
    local ok, v = pcall(m.view, squadIdOf(w))
    if ok and type(v) == "table" and type(v.tiers) == "table" then return v end
    return nil
end

-- Is one of our bindings already on this button? (binding twice would call the function twice per click)
local function hasBinding(d, w)
    local found = false
    pcall(function()
        for _, e in ipairs(d:GetBindings() or {}) do
            if type(e) == "table" and e.FunctionName and e.FunctionName:ToString() == CLICK_FN then found = true end
        end
    end)
    return found
end

-- the slot that carries skill `i` of `tier` (1 = the left one on screen; 4 = the spare one)
local function slotAt(w, tier, i)
    local fields = SLOT_FIELDS[tier]
    local field = fields and fields[i]
    if not field then return nil, nil end
    return w[field], field
end

local function bindClicks(w, sv)
    if S.bound or not CONFIG.clickToChoose then return end
    local n = 0
    for tier, tv in ipairs(sv.tiers) do
        for i = 1, #tv.skills do
            local k = slotAt(w, tier, i)
            if valid(k) and valid(k.Button_0) then
                pcall(function()
                    local d = k.Button_0.OnClicked
                    if not hasBinding(d, w) then d:Add(w, FName(CLICK_FN)) end
                    n = n + 1
                end)
            end
        end
    end
    S.bound = n
end

local function unbindClicks(w)
    if not S.bound then return end
    for _, fields in ipairs(SLOT_FIELDS) do
        for _, field in ipairs(fields) do
            local k = w[field]
            if valid(k) and valid(k.Button_0) then
                pcall(function()
                    local d = k.Button_0.OnClicked
                    if hasBinding(d, w) then d:Remove(w, FName(CLICK_FN)) end
                end)
            end
        end
    end
    S.bound = nil
end

local function note(text)
    if type(text) == "string" and text ~= "" then S.notice = { text = text, at = os.time() } end
end

-- The game (or a click on a slot, through our binding) has just run updateExpertise. If the mouse is on a
-- slot that carries a skill, that slot was clicked.
local function detectClick()
    if not CONFIG.enabled or not CONFIG.clickToChoose or not S.bound then return end
    local m = skillsModule()
    if not m or type(m.chooseSlot) ~= "function" then return end
    local w = findWidget()
    if not w then return end
    local vis = false
    pcall(function() vis = w:IsVisible() == true end)
    if not vis then return end
    local now = os.clock()
    if now - (S.openedAt or -100) < CONFIG.openGraceSeconds then return end
    if now - (S.lastClickAt or -100) < 0.25 then return end
    local sv = skillsView(w)
    if not sv then return end
    for tier, tv in ipairs(sv.tiers) do
        for i = 1, #tv.skills do
            local k = slotAt(w, tier, i)
            local hovered = false
            if valid(k) and valid(k.Button_0) then pcall(function() hovered = k.Button_0:IsHovered() == true end) end
            if hovered then
                S.lastClickAt = now
                S.clicks = (S.clicks or 0) + 1
                local ok, _, msg = pcall(m.chooseSlot, squadIdOf(w), tier, i)
                if ok then note(msg) end
                return
            end
        end
    end
end

-- ---------------------------------------------------------------- what is drawn on the rows
-- Is this object (an instance on the screen, never a class) of a class whose name holds `name`?
local function isClass(o, name)
    if not valid(o) then return false end
    local ok, yes = pcall(function()
        local c = o:GetClass()
        return valid(c) and c:GetFullName():find(name, 1, true) ~= nil
    end)
    return ok and yes == true
end

-- one of the game's flat pictures by its name, if it is loaded (StaticFindObject only: nothing is loaded by us)
local function texture(name)
    local t = nil
    pcall(function() t = StaticFindObject(ICON_DIR .. name .. "." .. name) end)
    if valid(t) then return t end
    return nil
end

-- Draw one slot in its state: "hidden" (carries no skill), "locked", "open" (may be chosen, nothing chosen in its tier),
-- "other" (another skill of its tier is chosen) or "chosen". `icon` is the picture's name (the padlock for a locked
-- slot). Only what differs from the last time is written.
local function paintSlot(k, field, mode, icon)
    S.slotLook, S.slotIcon = S.slotLook or {}, S.slotIcon or {}
    local look = mode .. "|" .. tostring(icon)
    if S.slotLook[field] == look then return end
    S.slotLook[field] = look
    local vis = VIS_SHOWN
    if mode == "hidden" then vis = PROVEN.collapseSpareSlot and VIS_COLLAPSED or VIS_HIDDEN end
    local opacity = CONFIG.slotLockedOpacity
    if mode == "chosen" then opacity = CONFIG.slotChosenOpacity
    elseif mode == "open" then opacity = CONFIG.slotOpenOpacity
    elseif mode == "other" then opacity = PROVEN.iconTint and CONFIG.slotOpenOpacity or CONFIG.slotOtherOpacity end   -- (told apart by colour, or drawn a little fainter)
    pcall(function() k:SetVisibility(vis); k:SetRenderOpacity(opacity) end)
    if mode == "hidden" then return end
    local img = k.icon_img
    if not valid(img) then return end
    if PROVEN.slotIcon and icon then
        -- a picture that is not loaded: the padlock stays on (or comes back to) that slot
        local shown = icon
        local tex = texture(icon)
        if not tex and icon ~= PADLOCK then shown, tex = PADLOCK, texture(PADLOCK) end
        if tex and S.slotIcon[field] ~= shown then
            local ok = pcall(function() img:SetBrushFromTexture(tex, false) end)
            if ok then S.slotIcon[field] = shown end
        end
    end
    if PROVEN.iconTint then pcall(function() img:SetBrushTintColor(tintOf(TINT[mode] or TINT.locked)) end) end
end

-- the game leaves the four rows disabled (grey, no clicks): an open tier's row is enabled
local function setRowEnabled(w, tier, on)
    if not PROVEN.rowEnable then return end
    local row = w[ROW_FIELDS[tier]]
    if not valid(row) then return end
    pcall(function() if (row:GetIsEnabled() == true) ~= on then row:SetIsEnabled(on) end end)
end

-- the rows under each other: each row's slot in the column to the left while our words stand beside it; put back to
-- what it was (read once, a plain number; the game's is centre = 2) when the screen is given back
local function setRowLeft(w, tier, on)
    if not PROVEN.rowLeft then return end
    local row = w[ROW_FIELDS[tier]]
    if not valid(row) then return end
    S.rowAlignWas = S.rowAlignWas or {}
    pcall(function()
        local slot = row.Slot
        if not valid(slot) then return end
        if on then
            if S.rowAlignWas[tier] == nil then S.rowAlignWas[tier] = tonumber(slot.HorizontalAlignment) or 2 end
            if S.rowLeftOn ~= nil and S.rowLeftOn[tier] then return end
            slot:SetHorizontalAlignment(1)
            S.rowLeftOn = S.rowLeftOn or {}; S.rowLeftOn[tier] = true
        elseif S.rowLeftOn and S.rowLeftOn[tier] then
            slot:SetHorizontalAlignment(S.rowAlignWas[tier] or 2)
            S.rowLeftOn[tier] = nil
        end
    end)
end

-- our words on a tier row: the only text block among the row box's direct children (the game's are the numeral and the
-- four slots, all widgets of their own kinds). That is how it is found again, so it is never added twice.
local function rowLabel(row)
    for i = 0, (tonumber(row:GetChildrenCount()) or 0) - 1 do
        local c = row:GetChildAt(i)
        if valid(c) and isClass(c, "TextBlock") then return c end
    end
    return nil
end

-- a text block's colour as plain numbers (never the game's own struct handed on)
local function colourOf(tb)
    local c = nil
    pcall(function()
        local col = tb.ColorAndOpacity
        local s = col.SpecifiedColor
        c = { SpecifiedColor = { R = tonumber(s.R) or 1, G = tonumber(s.G) or 1, B = tonumber(s.B) or 1, A = tonumber(s.A) or 1 },
            ColorUseRule = tonumber(col.ColorUseRule) or 0 }
    end)
    return c
end

-- The words beside a tier row. words nil: ours is taken out. Returns "made", "set", "same", "removed" or nil.
-- (The recipe of workshop_expertise's setTimeLabel: a text block of the class of one of the screen's own, made in the
-- screen's widget tree, with that one's lettering, added at the end of the row's box.)
local function setRowText(w, tier, words)
    if not PROVEN.rowText then return nil end
    S.rowWords = S.rowWords or {}
    if words ~= nil and S.rowWords[tier] == words then return "same" end
    local row = w[ROW_FIELDS[tier]]
    if not valid(row) or not isClass(row, "HorizontalBox") then return nil end
    local lab = rowLabel(row)
    if not words then
        S.rowWords[tier] = nil
        if lab then row:RemoveChild(lab); return "removed" end
        return "same"
    end
    local did = "same"
    if not lab then
        local src = nil
        for _, f in ipairs(ROW_FONT_FROM) do
            if valid(w[f]) then src = w[f]; break end
        end
        local wt = w.WidgetTree
        if not (src and valid(wt)) then return nil end
        local cls = src:GetClass()
        if not valid(cls) then return nil end
        lab = StaticConstructObject(cls, wt)
        if not valid(lab) then return nil end
        lab:SetFont(src.Font)
        lab:SetRenderOpacity(1.0)
        if PROVEN.rowTextColour then
            local colour = colourOf(src)
            if colour then pcall(function() lab:SetColorAndOpacity(colour) end) end
        end
        local slot = row:AddChildToHorizontalBox(lab)
        if valid(slot) then
            slot:SetPadding({ Left = 10.0, Top = 0.0, Right = 0.0, Bottom = 0.0 })
            if PROVEN.rowTextCentre then pcall(function() slot:SetVerticalAlignment(2) end) end
        end
        did = "made"
    end
    if lab:GetText():ToString() ~= words then
        lab:SetText(FText(words))
        if did == "same" then did = "set" end
    end
    S.rowWords[tier] = words
    return did
end

-- what stands beside a tier's row (lines of at most CONFIG.rowLineChars letters, joined)
local function rowWordsFor(sv, tier, tv, pool)
    local max = math.floor(tonumber(CONFIG.rowLineChars) or 0)
    local lines = {}
    if not tv.open then
        addWrapped(lines, tr("{name}: opens at {need} experience (now {have})",
            { name = tv.name, need = whole(tv.need), have = pool }), max)
    elseif tv.chosen and tv.skills[tv.chosen] then
        local sk = tv.skills[tv.chosen]
        local parts = {}
        for part in tostring(sk.effect or ""):gmatch("[^,]+") do
            part = part:gsub("^%s+", ""):gsub("%s+$", "")
            if part ~= "" then parts[#parts + 1] = part end
        end
        lines = packList(tr("{name}: {skill}", { name = tv.name, skill = sk.name }), parts, max)
    else
        addWrapped(lines, tr("{name}: choose one", { name = tv.name }), max)
    end
    -- the tier marked for the keys (Ctrl+letter) is pointed at on its own row
    if sv.cursor == tier and lines[1] then lines[1] = "> " .. lines[1] end
    return table.concat(lines, "\n")
end

-- tiers and slots when the skill tree is shown
local function showTree(w, sv)
    local pool = math.floor(sv.pool + 0.0001)
    S.tierTip = S.tierTip or {}
    S.slotTip = S.slotTip or {}
    for tier, field in ipairs(TIER_FIELDS) do
        local t = w[field]
        local tv = sv.tiers[tier]
        if tv then setRowEnabled(w, tier, tv.open or not CONFIG.greyLockedRows) end
        setRowLeft(w, tier, PROVEN.rowText and CONFIG.rowTexts ~= false)
        if valid(t) and tv then
            local want = tv.open and S.tierBase[tier] or (S.tierBase[tier] * CONFIG.dimOpacity)
            local ok, cur = pcall(function() return t:GetRenderOpacity() end)
            if not ok or type(cur) ~= "number" or math.abs(cur - want) > 0.001 then pcall(function() t:SetRenderOpacity(want) end) end
            if CONFIG.tierTooltips then
                -- whole sentences, one after the other (the names and effects come translated from the skills module).
                -- The first two say what the player asked on seeing the screen: what opens a tier, and what it costs.
                local names = {}
                for _, sk in ipairs(tv.skills) do names[#names + 1] = sk.name .. " (" .. sk.effect .. ")" end
                local at = { n = tv.numeral, name = tv.name, need = whole(tv.need), have = pool }
                local bits = {
                    tv.open and tr("Tier {n}, {name}: open. It needed {need} experience; your retainers have {have} together.", at)
                        or tr("Tier {n}, {name}: locked. It opens when your retainers' experience, added together, reaches {need} (now {have}).", at),
                    tr("A tier costs nothing. Retainers gain experience in battle."),
                    tr("One of: {skills}.", { skills = table.concat(names, "; ") }),
                }
                -- what every chosen skill of the open tiers adds up to (the skills module holds it under its limit)
                if type(sv.total) == "string" and sv.total ~= "" then
                    bits[#bits + 1] = tr("Together your skills give {total} (at most {max}% a stat).",
                        { total = sv.total, max = string.format("%g", tonumber(sv.maxPerStatPct) or 0) })
                end
                bits[#bits + 1] = tv.chosen and tr("Chosen: {skill}.", { skill = tv.skills[tv.chosen].name }) or tr("Chosen: none.")
                bits[#bits + 1] = tr("You may change a choice whenever the retinue is not fighting.")
                local tip = table.concat(bits, " ")
                if S.tierTip[tier] ~= tip then
                    S.tierTip[tier] = tip
                    setTip(t.TextBlock_495, tip); setTip(t.Image_262, tip)
                end
            end
        end
        for i = 1, SLOTS_PER_TIER do
            local k, slotName = slotAt(w, tier, i)
            local sk = tv and tv.skills[i]
            if valid(k) then
                local mode, tip, icon
                if not sk then
                    mode = CONFIG.hideUnusedSlots and "hidden" or "locked"
                    icon = PADLOCK
                    tip = tr("No skill in this slot.")
                else
                    -- whole sentences, one after the other
                    local bits = { tr("{skill}: {effect} for every retainer of this retinue.", { skill = sk.name, effect = sk.effect }) }
                    if not tv.open then
                        mode, icon = "locked", PADLOCK
                        bits[#bits + 1] = tr("Locked: tier {n} ({name}) opens when your retainers together have {need} experience (now {have}). It costs nothing.",
                            { n = tv.numeral, name = tv.name, need = whole(tv.need), have = pool })
                        -- a tier that closed again (a veteran died) keeps its choice
                        if sk.chosen then bits[#bits + 1] = tr("Your choice is kept and wakes when the tier opens again.") end
                    elseif sk.chosen then
                        mode = "chosen"
                        bits[#bits + 1] = tr("Chosen for tier {n} ({name}).", { n = tv.numeral, name = tv.name })
                        if CONFIG.clickToChoose then bits[#bits + 1] = tr("Click to drop it.") end
                    else
                        mode = tv.chosen and "other" or "open"
                        bits[#bits + 1] = tr("Tier {n} ({name}) is open: one skill per tier.", { n = tv.numeral, name = tv.name })
                        if CONFIG.clickToChoose then
                            bits[#bits + 1] = tv.chosen and tr("Click to choose it instead of {skill}.", { skill = tv.skills[tv.chosen].name })
                                or tr("Click to choose it.")
                        end
                    end
                    icon = icon or SKILL_ICON[sk.id] or OTHER_ICON
                    if sk.idle then
                        bits[#bits + 1] = tr("Your men have no {stat} at present, so that part of the skill does nothing yet.", { stat = sk.idle })
                    end
                    if sv.engaged then bits[#bits + 1] = tr("Skills cannot be changed while the retinue is fighting.") end
                    if sv.keyHint then bits[#bits + 1] = tr("Keys: {keys}.", { keys = sv.keyHint }) end
                    tip = table.concat(bits, " ")
                end
                paintSlot(k, slotName, mode, icon)
                if CONFIG.skillTooltips and S.slotTip[slotName] ~= tip then
                    S.slotTip[slotName] = tip
                    setTip(k.Button_0, tip)
                end
            end
        end
        local ok, e = pcall(setRowText, w, tier, (tv and CONFIG.rowTexts) and rowWordsFor(sv, tier, tv, pool) or nil)
        if not ok then S.lastError = "row words: " .. tostring(e) end
    end
    bindClicks(w, sv)
end

-- Put the rows and slots back the way the game draws them: every slot shown, at full strength, with the padlock in the
-- game's near-black; every row disabled; our words taken out; our click binding off.
local function resetTree(w, tip)
    local padlock = PROVEN.slotIcon and texture(PADLOCK) or nil
    for tier, fields in ipairs(SLOT_FIELDS) do
        for _, field in ipairs(fields) do
            local k = w[field]
            if valid(k) then
                pcall(function() k:SetVisibility(VIS_SHOWN); k:SetRenderOpacity(1.0) end)
                local img = k.icon_img
                if valid(img) then
                    if padlock then pcall(function() img:SetBrushFromTexture(padlock, false) end) end
                    if PROVEN.iconTint then pcall(function() img:SetBrushTintColor(tintOf(TINT.locked)) end) end
                end
                setTip(k.Button_0, tip or "")
            end
        end
        setRowEnabled(w, tier, false)
        setRowLeft(w, tier, false)
        pcall(setRowText, w, tier, nil)
    end
    S.slotLook, S.slotIcon, S.slotTip, S.rowWords = nil, nil, nil, nil
    unbindClicks(w)
end

-- The game's picture beside the block under the retainer's name (a skull, for "Defeated foes"): it fills the height of
-- the text, so with our lines beside it it is drawn stretched. It is the image among the direct children of the
-- horizontal box the text stands in (looked for up to two boxes up).
local function foesIcon(w)
    local at = w.txt_foesDefeated
    for _ = 1, 2 do
        if not valid(at) then return nil end
        local box = at:GetParent()
        if valid(box) and isClass(box, "HorizontalBox") then
            for i = 0, (tonumber(box:GetChildrenCount()) or 0) - 1 do
                local c = box:GetChildAt(i)
                if valid(c) and isClass(c, "Image") then return c end
            end
            return nil
        end
        at = box
    end
    return nil
end

-- hide = true: collapse that picture (its own visibility is remembered); false: put it back as the game had it
local function hideFoesIcon(w, hide)
    if hide then
        if S.foesIconVis ~= nil or S.foesIconNote then return end       -- hidden already, or looked for and not there
        if not (PROVEN.foesIconHide and CONFIG.hideFoesIcon) then return end
        local ok, e = pcall(function()
            local icon = foesIcon(w)
            if not icon then S.foesIconNote = "no picture found beside the text"; return end
            local vis = tonumber(icon:GetVisibility()) or VIS_SHOWN
            -- (collapsed already: by us, before our memory was lost; the game shows it)
            S.foesIconVis = (vis == VIS_COLLAPSED) and VIS_SHOWN or vis
            if vis ~= VIS_COLLAPSED then icon:SetVisibility(VIS_COLLAPSED) end
        end)
        if not ok then S.foesIconNote = tostring(e) end
    elseif S.foesIconVis ~= nil then
        local was = S.foesIconVis
        S.foesIconVis = nil
        pcall(function()
            local icon = foesIcon(w)
            if icon and tonumber(icon:GetVisibility()) == VIS_COLLAPSED then icon:SetVisibility(was) end
        end)
    end
end

-- ---------------------------------------------------------------- text blocks of our own in a column
-- (2026-12-13 20:20, the player on the first rework: the right side "looks really cramped and not styled", and "it says
-- he is highest rank but only rows 1 and 2 opened". So the columns are told apart BY PLACE: the left one, headed
-- "Retinue", is the retinue's (heading, bar, tree, one line under the tree); the right one, headed with the man's
-- name, is the man's, and is built from text blocks of our own instead of eight lines in one field.)
local GOLD_TEXT = { 1.0, 0.80, 0.40 }      -- a label ("Service", "Training", "Quirk")
local LIGHT_TEXT = { 0.86, 0.83, 0.76 }    -- a line under a label
-- How a block of each kind is made: the screen's text block it takes its lettering from, its colour (nil: a new text
-- block's own white; "own": the colour of the block the lettering is from), and the room above it.
local BLOCK_STYLE = {
    rank  = { from = "txt_expertise",    colour = nil,        top = 4.0 },    -- the man's rank, large
    body  = { from = "txt_foesDefeated", colour = LIGHT_TEXT, top = 2.0 },
    more  = { from = "txt_foesDefeated", colour = LIGHT_TEXT, top = 0.0 },    -- the rest of a line too long for one
    label = { from = "txt_foesDefeated", colour = GOLD_TEXT,  top = 10.0 },
    note  = { from = "txt_foesDefeated", colour = "own",      top = 18.0 },    -- the line under the tree
}

-- Our text blocks in a vertical box: the text blocks among its direct children that stand after the child `after` of
-- the game's (nil: every text block among them). That is how they are found again, so none is ever added twice.
local function ownBlocks(box, after)
    local out = {}
    local key = nil
    if after then key = after:GetFullName() end
    local seen = key == nil
    for i = 0, (tonumber(box:GetChildrenCount()) or 0) - 1 do
        local c = box:GetChildAt(i)
        if valid(c) then
            if not seen then
                if c:GetFullName() == key then seen = true end
            elseif isClass(c, "TextBlock") then
                out[#out + 1] = c
            end
        end
    end
    return out
end

-- one text block of ours at the end of a vertical box (the recipe of setRowText, with AddChildToVerticalBox as in
-- workshop_expertise); `look` = { align = the slot's horizontal alignment, justify = the text's, or nil }
local function makeBlock(w, box, kind, look)
    local style = BLOCK_STYLE[kind] or BLOCK_STYLE.body
    local src = w[style.from]
    if not valid(src) then src = w.txt_foesDefeated end
    local wt = w.WidgetTree
    if not (valid(src) and valid(wt)) then return nil end
    local cls = src:GetClass()
    if not valid(cls) then return nil end
    local lab = StaticConstructObject(cls, wt)
    if not valid(lab) then return nil end
    lab:SetFont(src.Font)
    lab:SetRenderOpacity(1.0)
    if PROVEN.rowTextColour and style.colour then
        local colour = style.colour == "own" and colourOf(src) or (type(style.colour) == "table" and tintOf(style.colour)) or nil
        if colour then pcall(function() lab:SetColorAndOpacity(colour) end) end
    end
    if PROVEN.manJustify and look.justify ~= nil then pcall(function() lab:SetJustification(look.justify) end) end
    local slot = box:AddChildToVerticalBox(lab)
    if valid(slot) then
        slot:SetPadding({ Left = 0.0, Top = style.top, Right = 0.0, Bottom = 0.0 })
        slot:SetHorizontalAlignment(look.align or 1)
    end
    return lab
end

-- Make the blocks of ours in `box` say `specs` ({ { kind, text } ... }; none: ours are taken out). Their texts are set
-- where they differ; the blocks are made anew only when their kinds or number change (another man, with or without a
-- quirk). Returns true when the blocks stand as asked.
local function setBlocks(w, key, box, after, specs, look)
    S.blocks, S.blockShape = S.blocks or {}, S.blockShape or {}
    local shape, all = { tostring(look.align), tostring(look.justify) }, {}
    for i, sp in ipairs(specs) do shape[#shape + 1] = sp[1]; all[i] = sp[1] .. "=" .. sp[2] end
    shape, all = table.concat(shape, ","), table.concat(shape, ",") .. "\n" .. table.concat(all, "\n")
    if #specs == 0 then
        local own = ownBlocks(box, after)
        for i = #own, 1, -1 do box:RemoveChild(own[i]) end
        S.blocks[key], S.blockShape[key] = nil, nil
        return true
    end
    if S.blocks[key] == all then return true end
    local own = ownBlocks(box, after)
    if S.blockShape[key] ~= shape or #own ~= #specs then
        for i = #own, 1, -1 do box:RemoveChild(own[i]) end
        own, S.blocks[key], S.blockShape[key] = {}, nil, nil
        for i, sp in ipairs(specs) do
            own[i] = makeBlock(w, box, sp[1], look)
            if not own[i] then
                for j = #own, 1, -1 do box:RemoveChild(own[j]) end
                return false
            end
        end
        S.blockShape[key] = shape
    end
    for i, sp in ipairs(specs) do
        if own[i]:GetText():ToString() ~= sp[2] then own[i]:SetText(FText(sp[2])) end
    end
    S.blocks[key] = all
    return true
end

-- The column the man's own lines stand in: the vertical box that holds the game's "Defeated foes" row (a horizontal box
-- with the skull and the text; the last child of the column, so blocks added to the column land right under it).
local function manColumn(w)
    local tb = w.txt_foesDefeated
    if not valid(tb) then return nil end
    local row = tb:GetParent()
    if not (valid(row) and isClass(row, "HorizontalBox")) then return nil end
    local col = row:GetParent()
    if not (valid(col) and isClass(col, "VerticalBox")) then return nil end
    return col, row
end

-- the game's "Defeated foes" row as a whole: collapsed while our blocks stand under it, put back as the game had it
local function hideFoesRow(row, hide)
    if hide then
        if S.foesRowVis ~= nil then return end
        local vis = tonumber(row:GetVisibility()) or VIS_SHOWN
        S.foesRowVis = (vis == VIS_COLLAPSED) and VIS_SHOWN or vis   -- (collapsed already: by us, before our memory was lost)
        if vis ~= VIS_COLLAPSED then row:SetVisibility(VIS_COLLAPSED) end
    elseif S.foesRowVis ~= nil then
        local was = S.foesRowVis
        S.foesRowVis = nil
        if tonumber(row:GetVisibility()) == VIS_COLLAPSED then row:SetVisibility(was) end
    end
end

-- Our blocks in the man's column: specs as for setBlocks; nil: taken out and the game's row shown again. Returns true
-- when our blocks stand there.
local function setManBlocks(w, specs)
    if not PROVEN.manBlocks then return false end
    if S.manBlocksNote and specs then return false end                  -- could not be built on this screen: not tried again
    local done = false
    local ok, e = pcall(function()
        local col, row = manColumn(w)
        if not col then
            if specs then S.manBlocksNote = "the retainer's column was not found" end
            return
        end
        if not specs or #specs == 0 then
            if S.blocks and S.blocks.man or S.foesRowVis ~= nil or not S.manCleared then
                setBlocks(w, "man", col, row, {}, {})
                hideFoesRow(row, false)
                S.manCleared = true
            end
            return
        end
        -- as the game's own line under the name stands (its slot's alignment and the text's own), so do ours
        local look = { align = 2 }
        pcall(function()
            local q = w.quirks_text
            if not valid(q) then return end
            local a = tonumber(q.Slot.HorizontalAlignment)
            if a then look.align = a end
            look.justify = tonumber(q.Justification)
        end)
        if setBlocks(w, "man", col, row, specs, look) then
            hideFoesRow(row, true)
            S.manCleared = nil
            done = true
        else
            S.manBlocksNote = "a text block could not be made"
            hideFoesRow(row, false)
        end
    end)
    if not ok then S.manBlocksNote = tostring(e); return false end
    return done
end

-- The one line of ours under the tree, in the column the four rows stand in. text nil: taken out. True when it stands.
local function setTreeNote(w, text)
    if not PROVEN.treeNote then return false end
    if S.treeNoteOff and text then return false end
    local done = false
    local ok, e = pcall(function()
        local box = w.skill_vb
        if not (valid(box) and isClass(box, "VerticalBox")) then
            if text then S.treeNoteOff = "the tree's column was not found" end
            return
        end
        if not text then
            if (S.blocks and S.blocks.note) or not S.noteCleared then setBlocks(w, "note", box, nil, {}, {}); S.noteCleared = true end
            return
        end
        done = setBlocks(w, "note", box, nil, { { "note", text } }, { align = 1 })
        if done then S.noteCleared = nil else S.treeNoteOff = "a text block could not be made" end
    end)
    if not ok then S.treeNoteOff = tostring(e); return false end
    return done
end

-- ---------------------------------------------------------------- what the lines say
-- 2089 -> "2,089" (numbers of four digits and more, in a line of the service record)
local function withThousands(s)
    return (s:gsub("%d%d%d%d+", function(d)
        local out = d
        while true do
            local n
            out, n = out:gsub("^(%d+)(%d%d%d)", "%1,%2")
            if n == 0 then break end
        end
        return out
    end))
end
-- the parts of a line that another module joined with ", "
local function partsOf(s)
    local parts = {}
    for part in (s .. ", "):gmatch("(.-), ") do
        if part ~= "" then parts[#parts + 1] = part end
    end
    return parts
end
-- The service record's lines, reshaped for the column (a label "Service" stands over them): the first loses its lead
-- ("Service: ") and gets its parts set apart with dots, "2,089 days · 2 battles survived · 1 heavy defeat"; the English
-- "In his battles: 118 foes fell, 5 comrades lost" becomes "118 foes fell in his battles · 5 comrades lost" (the foes
-- fell in his battles, not by his hand: the words must stay). A line that is not of these shapes is shown as it is.
local function shapedService(i, line)
    if i == 1 then
        local lead, rest = line:match("^([^:%d]+): (.+)$")
        if lead and rest then return withThousands(table.concat(partsOf(rest), " · ")) end
        return line
    end
    local rest = line:match("^In his battles: (.+)$")
    if rest then
        local parts = partsOf(rest)
        if #parts > 0 then
            parts[1] = parts[1] .. " in his battles"
            return withThousands(table.concat(parts, " · "))
        end
    end
    return line
end
-- The training line, reshaped: parts set apart with dots, a number with nothing after its point shown whole ("5.0" ->
-- "5", "+10.0%" -> "+10%"; "4.3" stays), the first letter a capital.
local function shapedTraining(line)
    local s = table.concat(partsOf(line), " · ")
    s = s:gsub("(%d)%.0(%D)", "%1%2"):gsub("(%d)%.0$", "%1")
    return (s:gsub("^%l", string.upper))
end

-- where the retinue stands in its tree: tiers open, all of them, the tier held and the next one
local function treeState(sv)
    local st = { pool = math.floor(sv.pool + 0.0001), open = 0, all = #sv.tiers }
    for _, tv in ipairs(sv.tiers) do
        if tv.open then
            st.open = st.open + 1
            if not st.next then st.held = tv end
        elseif not st.next then st.next = tv end
    end
    return st
end

-- Without the words beside the rows (switched off): the chosen skills and the tier marked for the keys, as lines.
local function treeFallbackLines(sv)
    local out = {}
    if PROVEN.rowText and CONFIG.rowTexts then return out end
    local parts = {}
    for _, tv in ipairs(sv.tiers) do
        -- a tier that closed again (a veteran died) keeps its choice: it is shown, as asleep
        local what = tv.chosen and tr("{skill} (asleep)", { skill = tv.skills[tv.chosen].name }) or tr("locked")
        if tv.open then what = tv.chosen and tv.skills[tv.chosen].name or tr("none") end
        parts[#parts + 1] = tv.numeral .. " " .. what
    end
    out[#out + 1] = tr("Skills: {list}", { list = table.concat(parts, ", ") })
    if sv.cursor and sv.keyHint and type(sv.keys) == "table" and sv.tiers[sv.cursor] then
        -- the keyboard marker cannot be drawn on the row itself, so it is said here
        out[#out + 1] = tr("Tier {n} marked: Ctrl+{skill} switches its skill, Ctrl+{tier} next tier.",
            { n = sv.tiers[sv.cursor].numeral, skill = tostring(sv.keys.skill), tier = tostring(sv.keys.tier) })
    end
    return out
end

local function restore(w)
    for _, field in ipairs({ "txt_expertise", "txt_foesDefeated" }) do restoreManaged(w, field) end
    hideFoesIcon(w, false)
    S.manCleared, S.noteCleared = nil, nil   -- (always: our blocks are looked for and taken out even if we lost track of them)
    setManBlocks(w, nil)
    setTreeNote(w, nil)
    if S.wrote.TextBlock_596 then
        S.wrote.TextBlock_596 = nil
        gameUpdateExpertise(w)
    end
    for i, field in ipairs(TIER_FIELDS) do
        local t = w[field]
        if valid(t) then
            pcall(function() t:SetRenderOpacity((S.tierBase and S.tierBase[i]) or 1.0) end)
            setTip(t.TextBlock_495, ""); setTip(t.Image_262, "")
        end
    end
    S.tierTip = nil   -- the tooltips are gone, so they must be written again when switched back on
    resetTree(w, "")  -- (always: the slots and rows are put back even if we lost track of them)
    setTip(w.TextBlock_596, "")
    S.tipsDone, S.barTip = nil, nil
    S.shown = { restored = true }
end

-- The one function that writes to the screen. Safe to call any number of times: it writes only what differs.
local function apply(why)
    local w = findWidget()
    if not w then S.shown = { note = "screen object not found" }; return false end
    if not CONFIG.enabled then
        if not (S.shown and S.shown.restored) then restore(w) end
        return false
    end
    S.applies = (S.applies or 0) + 1
    S.lastWhy = why
    -- the screen was opened again: draw the rows afresh, whatever we remember of them
    if S.redraw then
        S.redraw = nil
        S.slotLook, S.slotIcon, S.slotTip, S.tierTip, S.rowWords, S.blocks = nil, nil, nil, nil, nil, nil
    end

    local u = w.selectedRetainer
    local name, xp
    if valid(u) then
        pcall(function() name = u.DisplayName:ToString(); xp = u.combatExperience end)
    end
    if type(xp) ~= "number" or type(name) ~= "string" or xp ~= xp then name, xp = nil, nil end

    if not S.tierBase then
        S.tierBase = {}
        for i, field in ipairs(TIER_FIELDS) do
            local ok, o = pcall(function() return w[field]:GetRenderOpacity() end)
            S.tierBase[i] = (ok and type(o) == "number") and o or 1.0
            -- a row we dimmed ourselves before losing our memory is not the game's own opacity
            if math.abs(S.tierBase[i] - CONFIG.dimOpacity) < 0.001 then S.tierBase[i] = 1.0 end
        end
    end

    -- the retinue's skill tree does not depend on which retainer is selected
    local sv = skillsView(w)
    if sv then
        showTree(w, sv)
    elseif S.slotLook or S.slotTip then
        resetTree(w, nil)
        setTreeNote(w, nil)
        S.tierTip, S.tipsDone, S.barTip = nil, nil, nil
    end

    local pct, r, rank, nextRank, earned, heading, barText, barPct, barTip
    if name then
        pct = bonusPct(xp)
        r = math.max(1, rankOf(xp))
        rank, nextRank = ranks()[r], ranks()[r + 1]
        earned = math.max(0, xp - baseXp())
    end

    -- ---- THE LEFT COLUMN: the retinue's. Heading, bar and its words are about the tree that stands under them.
    -- (With no skill tree the rows show the selected man's ranks, so heading and bar are his, as they were.)
    local leftover = {}                                       -- what found no place on the left (a switch is off)
    if sv then
        local st = treeState(sv)
        local at = { open = st.open, all = st.all, have = st.pool, need = st.next and whole(st.next.need) or "", n = st.next and st.next.numeral or "" }
        heading = st.next and tr("Retinue skills: {open} of {all} tiers open", at) or tr("Retinue skills: all {all} tiers open", at)
        if st.next then
            local from = st.held and st.held.need or 0
            barText = tr("{have} of {need} experience together, to tier {n}", at)
            barPct = (sv.pool - from) / math.max(0.001, st.next.need - from)
        else
            barText = tr("All tiers open: {have} experience together", at)
            barPct = 1
        end
        barTip = barText .. ". " .. tr("Every retainer's experience counts: the bar fills from the tier you hold to the next as they gain it in battle. A tier costs nothing (Domesday mod).")
        -- under the tree: what opens a tier; the answer to a click or a key press stands there while it is fresh
        local note = {}
        for _, l in ipairs(treeFallbackLines(sv)) do addWrapped(note, l, CONFIG.noteLineChars) end
        local notice = S.notice
        if notice and os.time() - notice.at <= CONFIG.noticeSeconds then
            addWrapped(note, notice.text, CONFIG.noteLineChars)
        else
            addWrapped(note, tr("Tiers open with your retainers' experience together, won in battle. They cost nothing."), CONFIG.noteLineChars)
        end
        if not (CONFIG.treeNote and setTreeNote(w, table.concat(note, "\n"))) then
            setTreeNote(w, nil)
            leftover = note
        end
    elseif name then
        heading = rank.name                                   -- (written below as the game's own word with his rank after it)
        if nextRank then
            barText = tr("{have} of {need} experience to {rank}", { have = wholeDown(xp), need = whole(nextRank.xp), rank = tr(nextRank.name) })
            barPct = (xp - rank.xp) / math.max(0.001, nextRank.xp - rank.xp)
        else
            barText = tr("Highest rank")
            barPct = 1
        end
        barTip = tr("The selected retainer's experience: the bar fills from the rank he holds to the next. His bonus to attack and defence grows from {from} to {to} experience and stops there. Retainers gain experience in battle (Domesday mod).",
            { from = whole(baseXp()), to = whole(fullXp()) })
    end

    if heading and CONFIG.showHeadingRank then
        if sv then
            setManaged(w, "txt_expertise", function() return heading end)
        else
            -- (the game's own word, in the player's language, with the man's rank after it)
            setManaged(w, "txt_expertise", function(base) return base .. ": " .. tr(rank.name) end)
        end
    else
        restoreManaged(w, "txt_expertise")
    end

    if barText and CONFIG.replaceBar then
        if barPct < 0 then barPct = 0 elseif barPct > 1 then barPct = 1 end
        -- The game lays the words ON the bar line (a full bar struck them through). With a second, empty line under
        -- them the block of text is centred on the bar line as before, so the words stand above the line.
        local shownText = CONFIG.barTextAbove and (barText .. "\n ") or barText
        local tb = w.TextBlock_596
        if valid(tb) then
            local cur = getText(tb)
            -- the game's own text is figures and signs only; ours has a word in it, in whatever language
            if cur and cur ~= S.wrote.TextBlock_596 and cur:find("^[%d%s%p]+$") then
                S.base.TextBlock_596 = cur   -- the game's "37 / 1,000" (never our own text)
            end
            if cur ~= shownText then tb:SetText(FText(shownText)) end
            S.wrote.TextBlock_596 = shownText
            if S.barTip ~= barTip then S.barTip = barTip; setTip(tb, barTip) end
        end
        local pb = w.ProgressBar_73
        if valid(pb) and math.abs((pb.Percent or 0) - barPct) > 0.0005 then pb:SetPercent(barPct) end
    elseif S.wrote.TextBlock_596 then
        S.wrote.TextBlock_596 = nil
        if S.barTip then S.barTip = nil; setTip(w.TextBlock_596, "") end
        gameUpdateExpertise(w)
    end

    -- ---- THE RIGHT COLUMN: the man's, and nothing about the retinue. Blocks of our own under his name: his rank
    -- large, what his experience is and gives, then "Service", "Training" and "Quirk", each a gold label over its lines.
    local specs, plain = {}, {}
    if CONFIG.showFoes and name then
        local other = otherLines(name, u)
        local function add(kind, text)
            if type(text) ~= "string" or text == "" then return end
            local lines = {}
            addWrapped(lines, text)
            for i, l in ipairs(lines) do specs[#specs + 1] = { (i > 1 and kind == "body") and "more" or kind, l } end
        end
        add("rank", tr(rank.name))
        local where = nextRank and tr("{have} of {need} experience to {rank}", { have = wholeDown(xp), need = whole(nextRank.xp), rank = tr(nextRank.name) })
            or tr("{xp} experience, the highest rank", { xp = wholeDown(xp) })
        add("body", where)
        -- what the experience gives him: the core raises attack and defence, both by the same share
        -- (commands.lua applyBonus), and nothing else
        local gives = (pct and pct >= 0.5) and tr("+{pct}% attack and defence from experience", { pct = wholeNear(pct) }) or nil
        add("body", gives)
        local service = other.service or {}
        if #service > 0 then
            add("label", tr("Service"))
            for i, s in ipairs(service) do add("body", shapedService(i, s)) end
        end
        if other.training then
            add("label", tr("Training"))
            add("body", shapedTraining(other.training))
        end
        if other.quirk then                                   -- only when it touches him
            add("label", tr("Quirk"))
            add("body", other.quirk)
        end
        -- the same in one field, for a screen where our blocks cannot stand
        addWrapped(plain, tr(rank.name) .. ": " .. where .. (gives and (", " .. gives) or ""))
        for i, s in ipairs(service) do addWrapped(plain, tr("Service") .. ": " .. shapedService(i, s)) end
        if other.training then addWrapped(plain, tr("Training: {text}", { text = shapedTraining(other.training) })) end
        if other.quirk then addWrapped(plain, tr("Quirk: {text}", { text = other.quirk })) end
    end
    if CONFIG.showFoes and #leftover > 0 then
        for _, l in ipairs(leftover) do specs[#specs + 1] = { "body", l } end
        if #plain > 0 then plain[#plain + 1] = "" end
        for _, l in ipairs(leftover) do addWrapped(plain, l) end
    end

    local blocks = false
    if #specs > 0 and CONFIG.manBlocks then blocks = setManBlocks(w, specs) end
    if blocks then
        -- the game's row is collapsed as a whole: its own label and picture are put back inside it
        restoreManaged(w, "txt_foesDefeated")
        hideFoesIcon(w, false)
    else
        setManBlocks(w, nil)
        if CONFIG.showFoes and #plain > 0 then
            while #plain > CONFIG.maxFoesLines do table.remove(plain) end
            setManaged(w, "txt_foesDefeated", function() return table.concat(plain, "\n") end)
            hideFoesIcon(w, (PROVEN.foesIconHide and CONFIG.hideFoesIcon) and true or false)
        else
            restoreManaged(w, "txt_foesDefeated")
            hideFoesIcon(w, false)
        end
    end

    local reached = {}
    if sv then
        for i, tv in ipairs(sv.tiers) do reached[i] = tv.open and true or false end
    else
        -- no skill tree: the rows show the selected retainer's experience ranks, as before
        for i, field in ipairs(TIER_FIELDS) do
            local t = w[field]
            local rk = ranks()[i]
            if valid(t) and rk then
                local got = name ~= nil and xp >= rk.xp - 0.001
                reached[i] = got
                local want = (got or not name) and S.tierBase[i] or (S.tierBase[i] * CONFIG.dimOpacity)
                local ok, cur = pcall(function() return t:GetRenderOpacity() end)
                if not ok or type(cur) ~= "number" or math.abs(cur - want) > 0.001 then pcall(function() t:SetRenderOpacity(want) end) end
                if CONFIG.tierTooltips and name then
                    -- two whole sentences; a bonus of nothing (the first rank) is left out
                    local bp = bonusPct(rk.xp)
                    local of = { rank = tr(rk.name), numeral = rk.numeral, xp = whole(rk.xp), pct = wholeNear(bp or 0),
                        name = name, more = string.format("%d", math.max(1, math.ceil(rk.xp - xp - 0.0001))) }
                    local tip = ((bp and bp >= 0.5) and tr("{rank} ({numeral}): from {xp} experience, +{pct}% attack and defence.", of)
                            or tr("{rank} ({numeral}): from {xp} experience.", of)) .. " " ..
                        (got and tr("{name} has reached it.", of) or tr("{name} needs {more} more.", of))
                    S.tierTip = S.tierTip or {}
                    if S.tierTip[i] ~= tip then
                        S.tierTip[i] = tip
                        setTip(t.TextBlock_495, tip); setTip(t.Image_262, tip)
                    end
                end
            end
        end
    end

    if not S.tipsDone then
        S.tipsDone = true
        if CONFIG.skillTooltips and not sv then
            for _, fields in ipairs(SLOT_FIELDS) do
                for _, field in ipairs(fields) do
                    local k = w[field]
                    if valid(k) then setTip(k.Button_0, tr("Locked: the game has no retinue skills yet. The rows I to IV show experience ranks.")) end
                end
            end
        end
    end

    local rows, man = {}, {}
    for tier = 1, #ROW_FIELDS do rows[tier] = (S.rowWords and S.rowWords[tier]) or "none" end
    for i, sp in ipairs(specs) do man[i] = sp[1] .. ": " .. sp[2] end
    S.shown = {
        retainer = name or "none", experience = xp, bonusPct = pct, rank = rank and rank.name or "none",
        nextRank = nextRank and nextRank.name or "none", earned = earned,
        heading = S.wrote.txt_expertise, bar = barText, barFill = barPct, foes = S.wrote.txt_foesDefeated,
        gameBarText = S.base.TextBlock_596, tiersReached = reached,
        skillTree = sv and true or false, retinuePool = sv and sv.pool or nil, rowWords = rows,
        -- the right column: our own blocks ("label: Service", "body: ..."), or why they are not there and one field is used
        manBlocks = blocks and man or (S.manBlocksNote or "not used: the man's lines stand in the game's one field"),
        treeNote = (S.blocks and S.blocks.note and "under the tree") or S.treeNoteOff or "none",
        foesIcon = (S.foesRowVis ~= nil and "its whole row is collapsed while our blocks stand") or (S.foesIconVis ~= nil and "taken away while our lines stand there")
            or S.foesIconNote or "as the game shows it",
    }
    if name then
        local oc = S.other and S.otherSlot and S.other[S.otherSlot] or nil   -- the selected man's own lines (by unit key)
        S.shown.quirkLine = (oc and oc.quirk) or "none"
        S.shown.trainingLine = (oc and oc.training) or "none"
        S.shown.serviceLines = (oc and #(oc.service or {})) or 0
    end
    return true
end

-- Runs about ten times a second while the screen is open: redraws when asked to and takes Ctrl+letter
-- presses for the skill tree. Returns true when it has nothing more to do (the screen is closed).
local function step()
    local w = findWidget()
    if not w then return true end
    local vis = false
    pcall(function() vis = w:IsVisible() == true end)
    local reason = S.dirty
    S.dirty = nil
    -- a hook noted that the screen's updateExpertise ran: if the mouse is on a slot, that slot was clicked
    local clickAt = S.clickAt
    S.clickAt = nil
    if clickAt and vis and CONFIG.enabled and os.clock() - clickAt < 0.5 then
        local ok, e = pcall(detectClick)
        if not ok then S.lastError = tostring(e) end
        reason = reason or CLICK_FN
    end
    if vis and CONFIG.enabled then
        local m = skillsModule()
        if m and type(m.takeKeys) == "function" then
            local ok, msg = pcall(m.takeKeys, squadIdOf(w))
            if ok and msg then note(msg); reason = "key" end
        end
        -- a notice that has run out must come off the screen
        if S.notice and os.time() - S.notice.at > CONFIG.noticeSeconds then S.notice = nil; reason = reason or "notice" end
    end
    if reason then
        local ok, e = pcall(apply, reason)
        if not ok then S.lastError = tostring(e) end
    end
    return not vis
end

local function ensureTask()
    if Bridge.tasks and not Bridge.tasks.retinue_ui then
        -- set directly instead of Bridge.startTask: that writes a progress file on every start
        Bridge.tasks.retinue_ui = function()
            local m = Bridge.mods.retinue_ui
            if not (m and m.step) then return true end
            local ok, done = pcall(m.step)
            if not ok then Bridge.G.retinue_ui.lastError = tostring(done); return true end
            return done
        end
    end
end

-- Called from the hooks, inside the game's own call. By default it touches no game object at all: it
-- notes what happened in plain Lua values and the task loop (step, within 0.1 s) does the work.
-- With CONFIG.applyInHook the work is done here instead (checked live earlier: the Lua hook runs AFTER
-- the blueprint function has done its own writing, so the text is corrected with no flicker), at most
-- 20 times a second.
local function requestApply(why)
    if S.selfCall then return end   -- our own call of the game's updateExpertise: nothing to do
    local now = os.clock()
    if why == "Open" then
        S.openedAt = now
        S.redraw = true   -- the rows are drawn afresh on the screen that opens (a plain flag: apply acts on it)
        -- a Ctrl+letter press made before the screen opened must not act on it now (plain Lua, no game object)
        local m = Bridge.mods and Bridge.mods.retinue_skills
        if type(m) == "table" and type(m.dropKeys) == "function" then pcall(m.dropKeys) end
    end
    -- The lines read from the other modules are kept by unit key for a few seconds. Read them afresh
    -- when the screen opens (after a load they are another game's) and when the selection changes (a
    -- namesake must not be shown the first man's service record). Plain Lua: no game object is touched.
    if why == "Open" or why == "setSelectedRetainer" or why == "resetSelectedRetainer" then S.other = nil end
    if not CONFIG.applyInHook then
        if why == CLICK_FN then S.clickAt = now end
        S.dirty = why
        ensureTask()
        return
    end
    if why == CLICK_FN then
        local ok, e = pcall(detectClick)
        if not ok then S.lastError = tostring(e) end
    end
    if now - (S.lastHookApply or -1) > 0.05 then
        S.lastHookApply = now
        local ok, e = pcall(apply, why)
        if not ok then S.lastError = tostring(e) end
    else
        S.dirty = why
    end
    ensureTask()
end

local HOOKS = { "updateExpertise", "setSelectedRetainer", "populateRetainerGrid", "resetSelectedRetainer", "TranslateText", "Open" }
local function registerHooks(w)
    local missing = false
    for _, fnName in ipairs(HOOKS) do if not S.hooked[fnName] then missing = true end end
    if not missing then return end   -- all registered (once per game run): do not touch the class again
    local classPath = nil
    pcall(function()
        local c = w:GetClass()
        if valid(c) then classPath = c:GetFullName():match("^%S+%s+(.+)$") end
    end)
    if not classPath then return end
    for _, fnName in ipairs(HOOKS) do
        if not S.hooked[fnName] then
            local ok, e = pcall(function()
                RegisterHook(classPath .. ":" .. fnName, function(self)
                    pcall(function()
                        if Bridge.featureOn and not Bridge.featureOn("retinue_ui") then return end   -- switched off (a game update): hooks stay registered
                        local st = Bridge.G.retinue_ui
                        st.hookCalls[fnName] = (st.hookCalls[fnName] or 0) + 1
                        local m = Bridge.mods.retinue_ui
                        if m and m.requestApply then m.requestApply(fnName) end
                    end)
                end)
            end)
            if ok then S.hooked[fnName] = true else S.hookError = fnName .. ": " .. tostring(e) end
        end
    end
end

local function tick()
    local w = findWidget()
    if not w then return end
    registerHooks(w)
    local vis = false
    pcall(function() vis = w:IsVisible() == true end)
    if vis and not S.visible then
        S.openedAt = S.openedAt or os.clock()
        S.other = nil   -- in case the "Open" hook was missed: the lines kept per retainer are read afresh
        S.redraw = true -- ... and the rows are drawn afresh
    end
    S.visible = vis
    -- while the screen is open, re-check every tick in case a hook was missed; when it is closed do nothing
    if vis or (not CONFIG.enabled and not (S.shown and S.shown.restored)) then apply("tick") end
    if vis and CONFIG.enabled then ensureTask() end
end

Bridge.mods["retinue_ui"] = { tick = tick, apply = apply, requestApply = requestApply, step = step, config = CONFIG, proven = PROVEN }

-- Write the texts now even if the screen is closed (used for testing; harmless).
Bridge.commands.retinue_ui_refresh = function()
    local ok, e = pcall(apply, "command")
    return { ok = ok, result = tostring(e) }
end

Bridge.commands.retinue_ui_status = function()
    local w = findWidget()
    local vis = false
    if w then pcall(function() vis = w:IsVisible() == true end) end
    local hooks = {}
    for _, n in ipairs(HOOKS) do hooks[n] = { hooked = S.hooked[n] == true, calls = S.hookCalls[n] or 0 } end
    -- every slot as it stands on screen, row by row from the left: its field, how it is drawn ("chosen|sword-brandish"),
    -- and the picture really put on it
    local modes, switches = {}, {}
    for tier, fields in ipairs(SLOT_FIELDS) do
        for i, field in ipairs(fields) do
            modes[#modes + 1] = { tier = tier, place = i, field = field, look = (S.slotLook and S.slotLook[field]) or "untouched",
                picture = (S.slotIcon and S.slotIcon[field]) or "the game's" }
        end
    end
    for k, v in pairs(PROVEN) do switches[k] = v end
    return {
        module = "retinue_ui", enabled = CONFIG.enabled,
        state = (not CONFIG.enabled and "switched off") or (not w and "retinue screen not found") or (vis and "screen open") or "screen closed",
        screenFound = w ~= nil, screenOpen = vis, redrawInHook = CONFIG.applyInHook == true,
        showing = S.shown or {}, applies = S.applies or 0, lastReason = S.lastWhy or "none",
        hooks = hooks, hookError = S.hookError or "none", lastError = S.lastError or "none",
        ranks = ranks(), savesData = false,
        slots = modes, slotsBoundToClick = S.bound or 0, clicksTaken = S.clicks or 0, switches = switches,
        notice = S.notice and S.notice.text or "none",
        otherModules = { quirks = type(Bridge.commands.quirks_status) == "function", training = type(Bridge.commands.training_status) == "function",
            retinueSkills = skillsModule() ~= nil, serviceRecord = type(Bridge.serviceRecordLines) == "function" },
    }
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_retinue_ui.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.retinue_ui stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "retinue_ui"
return {
    name = PLUGIN_FEATURE,
    title = "Retinue screen",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "The retinue screen shows each retainer's rank, experience and progress to the next, with his quirk, training and service record, and lets you pick retinue skills by clicking the slots.",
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
        -- the game's own texts, bar, tier rows and slots come back (the same writes as when switched off in the settings);
        -- after a reload the next tick writes ours again
        pcall(function()
            local w = findWidget()
            if w and not (S.shown and S.shown.restored) then restore(w) end
        end)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}