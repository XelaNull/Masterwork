-- Retinue screen: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_retinue_ui.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- retinue_ui: makes the retinue customisation screen (retinueEditor_C) tell the truth about the mod.
--
-- What the game does on its own (checked live): updateExpertise() writes "<sum of the retinue's
-- combatExperience> / 1,000" into TextBlock_596 and sum/1000 into ProgressBar_73. "Defeated foes" is a
-- heading with nothing under it. The four skillTier widgets show I..IV in a fixed 48x48 box and the
-- sixteen retinueSkill buttons show a padlock; a retinueSkill has a button and an icon but no text.
--
-- What this module shows instead:
--   Expertise heading : "Expertise: <rank of the selected retainer>"
--   bar text + bar    : "<experience> / 41 experience" for the selected retainer (progress to the bonus cap)
--   Defeated foes     : the retinue-wide expertise out of 1,000 and the tier it has reached, the chosen
--                       skills, how to choose, then the selected retainer: experience and bonus, next rank,
--                       service record, quirk and training lines when those modules are loaded
--   tier rows I..IV   : the RETINUE's skill tiers (mod_retinue_skills.lua). A row is dimmed until the
--                       retinue's expertise reaches its threshold; its tooltip lists the tier's skills.
--   skill slots       : three per row carry a skill: bright = chosen, half = can be chosen, faint = locked;
--                       the tooltip gives name, effect and state in full. The fourth slot of a row is hidden.
--   choosing          : click a slot (the slot's button is bound to the screen's own updateExpertise, which
--                       this module hooks; the slot under the mouse is the one clicked), or Ctrl+M / Ctrl+N.
-- If mod_retinue_skills is not loaded the rows fall back to the selected retainer's experience ranks.
-- It writes text, tooltips, one bar value, render opacity, slot visibility and a click binding on that one
-- screen. It changes no gameplay value itself and saves nothing.

local CONFIG = {
    enabled = true,           -- false: put the game's own texts back and do nothing
    dimOpacity = 0.35,        -- how faint a locked tier row's numeral is drawn (1 = not dimmed)
    showHeadingRank = true,   -- add the selected retainer's rank to the "Expertise" heading
    replaceBar = true,        -- replace the game's "sum / 1,000" bar with the selected retainer's progress
    showFoes = true,          -- fill the area under "Defeated foes"
    maxFoesLines = 8,         -- most lines written under "Defeated foes"; the least important are dropped first
    maxLineChars = 62,        -- longer lines are wrapped at a space so the panel does not grow sideways
    maxServiceLines = 2,      -- most lines taken from the service record module
    tierTooltips = true,      -- tooltips on the tier numerals
    skillTooltips = true,     -- tooltips on the skill slots
    showSkills = true,        -- show the retinue skill tree in the rows (needs mod_retinue_skills)
    clickToChoose = true,     -- clicking a slot chooses its skill
    slotChosenOpacity = 1.0,  -- how a slot is drawn when its skill is the chosen one
    slotOpenOpacity = 0.6,    -- ... when its tier is open but another (or no) skill is chosen
    slotLockedOpacity = 0.3,  -- ... when its tier is still locked
    hideUnusedSlots = true,   -- hide slots that carry no skill (the fourth of each row)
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

local TIER_FIELDS = { "skillTier", "skillTier_1", "skillTier_2", "skillTier_3" }
local SLOTS_PER_TIER = 4
local CLICK_FN = "updateExpertise"   -- the screen's own function the slot buttons are bound to (no parameters, only redraws the bar)
local VIS_SHOWN, VIS_HIDDEN = 4, 2   -- ESlateVisibility: the slots' own value (SelfHitTestInvisible) and Hidden

local function slotField(n) return n == 0 and "retinueSkill" or ("retinueSkill_" .. n) end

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
    S.slotTip, S.slotMode, S.bound = nil, nil, nil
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

-- what we add to the game's "Defeated foes" heading, after a space (the English is the key for the translation)
local FOES_MARK = "(the game keeps no tally)"

-- If the module's memory was lost while our text is still on the screen (Lua state reset), the text we
-- read back is our own, not the game's. Strip our additions so they are never appended twice (looked for in
-- the player's language and in English).
local function gameText(field, cur)
    if field == "txt_foesDefeated" then
        for _, mark in ipairs({ " " .. tr(FOES_MARK), " " .. FOES_MARK }) do
            local at = cur:find(mark, 1, true)
            if at then return cur:sub(1, at - 1) end
        end
    elseif field == "txt_expertise" then
        for _, rank in ipairs(RANKS) do
            for _, word in ipairs({ tr(rank.name), rank.name }) do
                local at = cur:find(": " .. word, 1, true)
                if at then return cur:sub(1, at - 1) end
            end
        end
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
    if cur ~= S.wrote[field] then S.base[field] = gameText(field, cur) end
    local text = makeText(S.base[field] or "")
    if text == nil then text = S.base[field] or cur end
    if cur ~= text then tb:SetText(FText(text)) end
    S.wrote[field] = text
end

local function restoreManaged(w, field)
    local tb = w[field]
    if not valid(tb) or S.base[field] == nil then return end
    local cur = getText(tb)
    if cur ~= nil and cur == S.wrote[field] and cur ~= S.base[field] then tb:SetText(FText(S.base[field])) end
    S.wrote[field] = nil
end

-- Add `s` to `out`, broken at spaces into lines of at most CONFIG.maxLineChars (nothing is cut off).
-- Counted in characters, not bytes: a translated line has letters of several bytes (a space is always one byte).
local function chars(x)
    if utf8 then local ok, n = pcall(utf8.len, x); if ok and n then return n end end
    return #x
end
local function addWrapped(out, s)
    s = tostring(s):gsub("[\r\n]+", " ")
    local max = CONFIG.maxLineChars
    while chars(s) > max do
        local at = nil
        local from = max + 1                    -- the byte where character number max + 1 begins
        if utf8 then local ok, b = pcall(utf8.offset, s, max + 1); if ok and b then from = b end end
        for i = from, 2, -1 do
            if s:sub(i, i) == " " then at = i; break end
        end
        if not at then break end   -- one very long word: leave it whole
        out[#out + 1] = s:sub(1, at - 1)
        s = s:sub(at + 1)
    end
    if #s > 0 then out[#out + 1] = s end
end

local function fmt(v) return string.format("%.1f", v) end
local function whole(v) if v == math.floor(v) then return string.format("%d", v) end return fmt(v) end
local function thousands(n)
    local s = string.format("%d", n)
    if #s > 3 then s = s:sub(1, #s - 3) .. "," .. s:sub(#s - 2) end
    return s
end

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

-- a line about this retainer from another module's status command, if that module is loaded
local function otherLine(command, name, key)
    local f = Bridge.commands[command]
    if type(f) ~= "function" then return nil end
    local ok, st = pcall(f)
    if not ok or type(st) ~= "table" then return nil end
    for _, listKey in ipairs({ "retainers", "units", "soldiers", "list" }) do
        local list = st[listKey]
        if type(list) == "table" then
            local e = entryFor(list, name, key)
            if e then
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
        end
    end
    return nil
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
        c = { at = now, quirk = otherLine("quirks_status", name, key), training = otherLine("training_status", name, key), service = serviceLines(u) }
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

local function bindClicks(w, sv)
    if S.bound or not CONFIG.clickToChoose then return end
    local n = 0
    for tier, tv in ipairs(sv.tiers) do
        for i = 1, #tv.skills do
            local k = w[slotField((tier - 1) * SLOTS_PER_TIER + i - 1)]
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
    for n = 0, 15 do
        local k = w[slotField(n)]
        if valid(k) and valid(k.Button_0) then
            pcall(function()
                local d = k.Button_0.OnClicked
                if hasBinding(d, w) then d:Remove(w, FName(CLICK_FN)) end
            end)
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
            local k = w[slotField((tier - 1) * SLOTS_PER_TIER + i - 1)]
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

-- tiers and slots when the skill tree is shown
local function showTree(w, sv)
    local pool = math.floor(sv.pool + 0.0001)
    S.tierTip = S.tierTip or {}
    S.slotTip = S.slotTip or {}
    S.slotMode = S.slotMode or {}
    for tier, field in ipairs(TIER_FIELDS) do
        local t = w[field]
        local tv = sv.tiers[tier]
        if valid(t) and tv then
            local want = tv.open and S.tierBase[tier] or (S.tierBase[tier] * CONFIG.dimOpacity)
            local ok, cur = pcall(function() return t:GetRenderOpacity() end)
            if not ok or type(cur) ~= "number" or math.abs(cur - want) > 0.001 then pcall(function() t:SetRenderOpacity(want) end) end
            if CONFIG.tierTooltips then
                -- whole sentences, one after the other (the names and effects come translated from the skills module)
                local names = {}
                for _, sk in ipairs(tv.skills) do names[#names + 1] = sk.name .. " (" .. sk.effect .. ")" end
                local at = { n = tv.numeral, name = tv.name, need = whole(tv.need), have = pool }
                local bits = {
                    tv.open and tr("Tier {n}, {name}: open (needs {need} retinue experience, the retinue has {have}).", at)
                        or tr("Tier {n}, {name}: locked until the retinue's experience reaches {need} (now {have}).", at),
                    tr("One of: {skills}.", { skills = table.concat(names, "; ") }),
                }
                -- what every chosen skill of the open tiers adds up to (the skills module holds it under its limit)
                if type(sv.total) == "string" and sv.total ~= "" then
                    bits[#bits + 1] = tr("Together your skills give {total} (at most {max}% a stat).",
                        { total = sv.total, max = string.format("%g", tonumber(sv.maxPerStatPct) or 0) })
                end
                bits[#bits + 1] = tv.chosen and tr("Chosen: {skill}.", { skill = tv.skills[tv.chosen].name }) or tr("Chosen: none.")
                local tip = table.concat(bits, " ")
                if S.tierTip[tier] ~= tip then
                    S.tierTip[tier] = tip
                    setTip(t.TextBlock_495, tip); setTip(t.Image_262, tip)
                end
            end
        end
        for i = 1, SLOTS_PER_TIER do
            local n = (tier - 1) * SLOTS_PER_TIER + i - 1
            local k = w[slotField(n)]
            local sk = tv and tv.skills[i]
            if valid(k) then
                local mode, tip
                if not sk then
                    mode = CONFIG.hideUnusedSlots and "hidden" or "locked"
                    tip = tr("No skill in this slot.")
                else
                    -- whole sentences, one after the other
                    local bits = { tr("{skill}: {effect} for every retainer of this retinue.", { skill = sk.name, effect = sk.effect }) }
                    if not tv.open then
                        mode = "locked"
                        bits[#bits + 1] = tr("Locked: tier {n} opens at {need} retinue experience (now {have}).",
                            { n = tv.numeral, need = whole(tv.need), have = pool })
                        -- a tier that closed again (a veteran died) keeps its choice
                        if sk.chosen then bits[#bits + 1] = tr("Your choice is kept and wakes when the tier opens again.") end
                    elseif sk.chosen then
                        mode = "chosen"
                        bits[#bits + 1] = tr("Chosen for tier {n} ({name}).", { n = tv.numeral, name = tv.name })
                        if CONFIG.clickToChoose then bits[#bits + 1] = tr("Click to drop it.") end
                    else
                        mode = "open"
                        bits[#bits + 1] = tr("Tier {n} ({name}) is open: one skill per tier.", { n = tv.numeral, name = tv.name })
                        if CONFIG.clickToChoose then
                            bits[#bits + 1] = tv.chosen and tr("Click to choose it instead of {skill}.", { skill = tv.skills[tv.chosen].name })
                                or tr("Click to choose it.")
                        end
                    end
                    if sk.idle then
                        bits[#bits + 1] = tr("Your men have no {stat} at present, so that part of the skill does nothing yet.", { stat = sk.idle })
                    end
                    if sv.engaged then bits[#bits + 1] = tr("Skills cannot be changed while the retinue is fighting.") end
                    if sv.keyHint then bits[#bits + 1] = tr("Keys: {keys}.", { keys = sv.keyHint }) end
                    tip = table.concat(bits, " ")
                end
                if S.slotMode[n] ~= mode then
                    S.slotMode[n] = mode
                    pcall(function()
                        k:SetVisibility(mode == "hidden" and VIS_HIDDEN or VIS_SHOWN)
                        k:SetRenderOpacity(mode == "chosen" and CONFIG.slotChosenOpacity or mode == "open" and CONFIG.slotOpenOpacity
                            or CONFIG.slotLockedOpacity)
                    end)
                end
                if CONFIG.skillTooltips and S.slotTip[n] ~= tip then
                    S.slotTip[n] = tip
                    setTip(k.Button_0, tip)
                end
            end
        end
    end
    bindClicks(w, sv)
end

-- put the slots back the way the game draws them
local function resetSlots(w, tip)
    if S.slotMode or S.slotTip then
        for n = 0, 15 do
            local k = w[slotField(n)]
            if valid(k) then
                pcall(function() k:SetVisibility(VIS_SHOWN); k:SetRenderOpacity(1.0) end)
                setTip(k.Button_0, tip or "")
            end
        end
    end
    S.slotMode, S.slotTip = nil, nil
    unbindClicks(w)
end

-- the lines about the retinue as a whole (most important first)
local function treeLines(sv, lines)
    local pool = math.floor(sv.pool + 0.0001)
    local top, nextTier = nil, nil
    for _, tv in ipairs(sv.tiers) do
        if tv.open then top = tv elseif not nextTier then nextTier = tv end
    end
    local head = { have = pool, scale = thousands(sv.scale or 1000), top = top and top.numeral or "",
        next = nextTier and nextTier.numeral or "", need = nextTier and whole(nextTier.need) or "" }
    if not nextTier then
        addWrapped(lines, tr("Retinue experience {have} / {scale}: all tiers open", head))
    elseif top then
        addWrapped(lines, tr("Retinue experience {have} / {scale}: tier {top} open, tier {next} at {need}", head))
    else
        addWrapped(lines, tr("Retinue experience {have} / {scale}: no tier open, tier {next} at {need}", head))
    end
    local parts, missing = {}, false
    for _, tv in ipairs(sv.tiers) do
        -- a tier that closed again (a veteran died) keeps its choice: it is shown, as asleep
        local what = tv.chosen and tr("{skill} (asleep)", { skill = tv.skills[tv.chosen].name }) or tr("locked")
        if tv.open then
            what = tv.chosen and tv.skills[tv.chosen].name or tr("none")
            if not tv.chosen then missing = true end
        end
        parts[#parts + 1] = tv.numeral .. " " .. what
    end
    local half = math.ceil(#parts / 2)
    local one = tr("Skills: {list}", { list = table.concat(parts, ", ") })
    if chars(one) <= CONFIG.maxLineChars then
        lines[#lines + 1] = one
    else
        lines[#lines + 1] = tr("Skills: {list}", { list = table.concat(parts, ", ", 1, half) .. "," })
        lines[#lines + 1] = table.concat(parts, ", ", half + 1)
    end
    -- (both hints are worded to fit one line of 62 in English with the keys named in full)
    local hint = sv.keyHint and tr("Click a slot, or {keys}.", { keys = sv.keyHint }) or tr("Click a slot to choose a skill.")
    if not CONFIG.clickToChoose then hint = sv.keyHint and tr("Choose with {keys}.", { keys = sv.keyHint }) or nil end
    local marked = false
    if sv.cursor and sv.keyHint and type(sv.keys) == "table" then
        -- the keyboard marker cannot be drawn on the row itself, so it is said here
        hint = tr("Tier {n} marked: Ctrl+{skill} switches its skill, Ctrl+{tier} next tier.",
            { n = sv.tiers[sv.cursor].numeral, skill = tostring(sv.keys.skill), tier = tostring(sv.keys.tier) })
        marked = true
    end
    local notice = S.notice
    if notice and os.time() - notice.at <= CONFIG.noticeSeconds then
        addWrapped(lines, notice.text)
        return nil
    end
    -- shown up here while a skill is still to be chosen, and while a tier is marked (at the end of the list
    -- the marker's line would be the first to be dropped, and it is the only sign of which tier is marked)
    if hint and top and (missing or marked) then addWrapped(lines, hint); return nil end
    return top and hint or nil   -- nothing left to choose: the hint goes last, if there is room
end

local function restore(w)
    for _, field in ipairs({ "txt_expertise", "txt_foesDefeated" }) do restoreManaged(w, field) end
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
    S.slotMode = S.slotMode or {}   -- make sure the slots are reset even if we lost track of them
    resetSlots(w, "")
    setTip(w.TextBlock_596, "")
    S.tipsDone = nil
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
    elseif S.slotMode then
        resetSlots(w, nil)
        S.tierTip, S.tipsDone = nil, nil
    end

    local lines, lastHint = {}, nil
    if sv and CONFIG.showFoes then lastHint = treeLines(sv, lines) end

    local pct, r, rank, nextRank, earned, barText, barPct
    if name then
        pct = bonusPct(xp)
        r = rankOf(xp)
        rank, nextRank = ranks()[r], ranks()[r + 1]
        earned = math.max(0, xp - baseXp())

        if CONFIG.showHeadingRank and rank then
            setManaged(w, "txt_expertise", function(base) return base .. ": " .. tr(rank.name) end)
        else
            restoreManaged(w, "txt_expertise")
        end

        if CONFIG.replaceBar then
            -- the game's own text is "<total> / 1,000"; ours has the same shape but is about this man and a real cap
            barText = tr("{have} / {full} experience", { have = fmt(xp), full = whole(fullXp()) })
            barPct = (xp - baseXp()) / (fullXp() - baseXp())
            if barPct < 0 then barPct = 0 elseif barPct > 1 then barPct = 1 end
            local tb = w.TextBlock_596
            if valid(tb) then
                local cur = getText(tb)
                -- the game's own text is figures and signs only; ours has a word in it, in whatever language
                if cur and cur ~= S.wrote.TextBlock_596 and not cur:find(" experience", 1, true) and cur:find("^[%d%s%p]+$") then
                    S.base.TextBlock_596 = cur   -- the game's "37 / 1,000" (never our own text)
                end
                if cur ~= barText then tb:SetText(FText(barText)) end
                S.wrote.TextBlock_596 = barText
            end
            local pb = w.ProgressBar_73
            if valid(pb) and math.abs((pb.Percent or 0) - barPct) > 0.0005 then pb:SetPercent(barPct) end
        elseif S.wrote.TextBlock_596 then
            S.wrote.TextBlock_596 = nil
            gameUpdateExpertise(w)
        end
    else
        -- nobody selected (empty retinue): the game's own heading and bar
        restoreManaged(w, "txt_expertise")
        if S.wrote.TextBlock_596 then S.wrote.TextBlock_596 = nil; gameUpdateExpertise(w) end
    end

    if CONFIG.showFoes and name then
        local other = otherLines(name, u)
        -- One line about the man (it used to be two, and the eight lines of this area then had no room left for
        -- the training line): his experience, his bonus to attack and defence, and the next rank. The rest is in
        -- the bar's tooltip. {bonus} is " (+4.1%)" or nothing.
        local man = { name = name, xp = fmt(xp), bonus = pct and string.format(" (+%.1f%%)", pct) or "",
            rank = nextRank and tr(nextRank.name) or "", at = nextRank and whole(nextRank.xp) or "" }
        if nextRank then
            addWrapped(lines, tr("{name}: {xp} experience{bonus}, {rank} at {at}", man))
        elseif rank then
            addWrapped(lines, tr("{name}: {xp} experience{bonus}, highest rank", man))
        else
            addWrapped(lines, tr("{name}: {xp} experience{bonus}", man))
        end
        for _, s in ipairs(other.service or {}) do addWrapped(lines, s) end
        if other.quirk then addWrapped(lines, tr("Quirk: {text}", { text = other.quirk })) end
        if other.training then addWrapped(lines, tr("Training: {text}", { text = other.training })) end
        if lastHint then addWrapped(lines, lastHint) end
    end

    if CONFIG.showFoes and #lines > 0 then
        while #lines > CONFIG.maxFoesLines do table.remove(lines) end
        setManaged(w, "txt_foesDefeated", function(base)
            -- the game counts no kills per man, so the heading says so and experience stands in for it
            return base .. " " .. tr(FOES_MARK) .. "\n" .. table.concat(lines, "\n")
        end)
    else
        restoreManaged(w, "txt_foesDefeated")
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
                    local of = { rank = tr(rk.name), numeral = rk.numeral, xp = whole(rk.xp), pct = string.format("%.1f", bp or 0),
                        name = name, more = fmt(rk.xp - xp) }
                    local tip = ((bp and bp >= 0.05) and tr("{rank} ({numeral}): from {xp} experience, +{pct}% attack and defence.", of)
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
            for n = 0, 15 do
                local k = w[slotField(n)]
                if valid(k) then setTip(k.Button_0, tr("Locked: the game has no retinue skills yet. The rows I to IV show experience ranks.")) end
            end
        end
        setTip(w.TextBlock_596, tr("Experience of the selected retainer. The bonus to attack and defence grows from {from} to {to} experience and stops there. The retinue's total is under Defeated foes (Domesday mod).",
            { from = whole(baseXp()), to = whole(fullXp()) }))
    end

    S.shown = {
        retainer = name or "none", experience = xp, bonusPct = pct, rank = rank and rank.name or "none",
        nextRank = nextRank and nextRank.name or "none", earned = earned,
        heading = S.wrote.txt_expertise, bar = barText, barFill = barPct, foes = S.wrote.txt_foesDefeated,
        foesLines = #lines, gameBarText = S.base.TextBlock_596, tiersReached = reached,
        skillTree = sv and true or false, retinuePool = sv and sv.pool or nil,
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
    end
    S.visible = vis
    -- while the screen is open, re-check every tick in case a hook was missed; when it is closed do nothing
    if vis or (not CONFIG.enabled and not (S.shown and S.shown.restored)) then apply("tick") end
    if vis and CONFIG.enabled then ensureTask() end
end

Bridge.mods["retinue_ui"] = { tick = tick, apply = apply, requestApply = requestApply, step = step, config = CONFIG }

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
    local modes = {}
    for n = 0, 15 do modes[n + 1] = (S.slotMode and S.slotMode[n]) or "untouched" end
    return {
        module = "retinue_ui", enabled = CONFIG.enabled,
        state = (not CONFIG.enabled and "switched off") or (not w and "retinue screen not found") or (vis and "screen open") or "screen closed",
        screenFound = w ~= nil, screenOpen = vis, redrawInHook = CONFIG.applyInHook == true,
        showing = S.shown or {}, applies = S.applies or 0, lastReason = S.lastWhy or "none",
        hooks = hooks, hookError = S.hookError or "none", lastError = S.lastError or "none",
        ranks = ranks(), savesData = false,
        slots = modes, slotsBoundToClick = S.bound or 0, clicksTaken = S.clicks or 0,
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