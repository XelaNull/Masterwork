-- Claims: a built-in Domesday plugin (the user, 2026-12-12: two of the three buttons on the "enemy presses claim"
-- card do nothing when clicked; and a wish for an easier way to "just march over to another area and try to take it").
--
-- What the game does: when another lord presses a claim on one of the player's regions, a card comes up at the top
-- right (currentClaimingWidget_C, a child of MainUICPP_C.currentClaims_VB) with three buttons: Button_InitChallenge
-- (crossed swords: starts the challenge battle), Button_KingFavour and Button_Negotiate (coins). The card's class has
-- ONE bound click handler (CXXHeaderDump\currentClaimingWidget.hpp), so two of the three buttons do nothing. The
-- game's own functions for them exist on a lord's pawn (ManorLords.hpp, APawnCPP): refuteClaim(FClaim&, useFavour)
-- and withdrawAllClaimsAndChallengesTowards(Pawn), the call behind the letter effect "withdraw_claims_challenges".
-- A claim of the player's own is only made on the map (click a region, "Claim with Influence" or "Claim with King's
-- Favor"); the function behind those is layClaim(Region, useFavour, consumeInfluence).
--
-- CORRECTED 2026-12-13, from two readings of the game's decompiled program (research\redundancy_audit_2026-12-13\
-- C_lords_and_war.md, section 3, and a second reading the same day). All of it is read from code and untested in
-- play, except where a line says "seen":
--   * refuteClaim works on the pawn IT IS CALLED ON: it removes from that pawn's claims list every entry whose
--     Region is the given claim's Region, and when its second argument is true it takes 1 King's Favor from that
--     same pawn, even if nothing was removed. It asks for no redraw, writes no log line, gives no notice, and no
--     native code of the game calls it at all (whether the card's blueprint does cannot be read).
--   * A lord's claim on the player's land sits in the claims list of the CLAIMANT, the lord. So the call this
--     plugin made until today, player:refuteClaim(<the lord's entry>, true), removed nothing from the lord and cost
--     the player a favour for nothing; the plugin saw "the claim stood unchanged" and rested the button (seen in
--     the plugin's own result; the reason is the reading). The corrected path, the default since today
--     (REFUTE_ON_CLAIMANT = true, the owner's decision): lord:refuteClaim(<his own entry>, false), then the
--     player's King's Favor is lowered by this plugin, then player.shouldUpdateClaimUI = true so that the card is
--     redrawn. The old call stays reachable by setting the constant false. claims_status says which path is set
--     and which ran last. One live look that shows which pawn's list holds each claim on the player's land:
--     claims_step { step = "who_holds", go = true } (reads only).
--   * "Two of the three buttons do nothing": seen by the user. From the program it cannot be told (the card is a
--     blueprint); what the program shows is that no native code calls refuteClaim.
--   * withdrawAllClaimsAndChallengesTowards is the same routine the letter effect
--     "withdraw_claims_challenges_sender" runs: it removes every challenge between the two and every claim of the
--     caller on a region the other owns, and redraws the claim cards. It cannot fail half way, so "withdraw, then
--     pay" is the right order. It does not make peace: after a challenge the two are still at war.
--   * layClaim tests nothing (no owner, no claim already held, no cost): it appends a claim of 14 days. This
--     plugin's own test "no claim held yet" is therefore needed. With (false, false) nothing is taken.
--   * What follows a claim By the sword: another lord (not a bandit) answers a claim on a region he owns with a
--     challenge at the next pass of his strategy timer once the claim has fewer than 14 days left, that is after
--     its first day; he never refutes with favour and never pays. On a region nobody owns the claim loses a day
--     each day and the region is the claimant's at 0. The two tooltip lines of the button say this.
--
-- What this does:
--   1. While a claim card is up, the two dead buttons work (setting WIRE_BUTTONS, on):
--        Button_KingFavour: refutes the claim with King's Favor through the game's refuteClaim, called on the
--                           claiming lord's pawn; the favour is taken by this plugin (gameRefute, doRefute below).
--        Button_Negotiate:  buys the claimant off with silver from the treasury: the lord withdraws every claim and
--                           challenge against the player (the game's own call), then the silver moves. The price is
--                           PRICE, plus PRICE_STEP for every earlier buy-off from the same lord in this game.
--      What each button does and costs, and why a click would do nothing (no favour, too little silver), stands on
--      the BUTTON'S OWN TOOLTIP (SetToolTipText, as the diplomacy and retinue plugins set theirs). No popup, no
--      letter, no card, and the card's own texts are left alone.
--   2. "By the sword" (the user, 2026-12-12: "add the by the sword button to the region view"; every region cost
--      2,000 Influence in their game and they held about 600). On the game's region view (regionViewOverlay_C, reached
--      as MainUICPP_C.regionViewOverlay; CXXHeaderDump\regionViewOverlay.hpp), where the game's own two claim buttons
--      stand in claimOptions_HB, the mod hangs one button of its own as the last child (setting MARCH_CLAIM, on). It
--      shows only while the view is up on a region that is not the player's and that the player holds no claim on. It
--      is READY when one of the player's rallied squads with MARCH_MEN living men or more stands in that very region;
--      otherwise it is dimmed and a click does nothing. A click when ready presses a claim through the game's
--      layClaim(region, false, false): no Influence, no King's Favor, no popup of the mod's. What it does, what it
--      needs and what follows stand on its tooltip.
--      The button is the game's own text button (menuButton_C), made and worn exactly as the traders plugin's Sell /
--      Buy button on the Trade tab (proven in play 2026-12-06): WidgetBlueprintLibrary:Create, its TextBlock for the
--      label, the SizeBox inside it let go to the label's width, its inner Button_35 asked IsPressed / IsHovered.
--   3. claims_march { }: the same claim from a command, on the region where the player's strongest rallied squad
--      stands (also under MARCH_CLAIM).
--
-- How: a look every 3 seconds that does nothing unless currentClaims_VB has children; while a card is up, the
-- platform's frame service asks its two buttons whether they are pressed (the hunting camp's proven way: no hook).
-- The same look finds the region view by its remembered path and reads whether it is visible: closed, that is all it
-- does. Open on another's region, it reads the player's squads once (standing) and dresses the button. Twice a second
-- (SWORD.WATCH_S) the frame service makes the same one read, so that the button follows the view and the region
-- picked without a wait of three seconds; while the button shows, the frame service asks it whether it is pressed.
-- Reads, all of kinds proven on this game build: widget children (GetChildrenCount, GetChildAt), the card's Region,
-- each lord's claims list (Region, DaysLeft, blocked, Score: numbers copied out at once), kingsFavour, silver,
-- influence, lordsName, the squad component (PlayerSquadUIOrder, GetSquad: rallied, unitArr, currentRegion).
-- Writes of proven kinds: SetToolTipText, SetIsEnabled on the two buttons, changeSilver on both pawns (diplomacy's
-- way of paying a lord), pawn.kingsFavour = n (the events plugin's write).
-- One write that is NEW since 2026-12-13 and never run: player.shouldUpdateClaimUI = true (a plain yes/no field of
-- the pawn, header listing APawnCPP; the game's own layClaim sets the same field). Only on the corrected refute
-- path, only after the claim is gone.
-- NEW KINDS of game call, never run before 2026-12-12, each alone in its own small function below and behind its own
-- step of claims_step: gameRefute (refuteClaim), gameWithdraw (withdrawAllClaimsAndChallengesTowards), gameLayClaim
-- (layClaim). A claim is always handed to the game as the lord's own list entry, never as a Lua table.
-- The "By the sword" button's calls are no new kinds for the mod (each is the traders, breed_release or
-- workshop_expertise plugin's, named where it stands below), but all are NEW FOR THIS PLUGIN AND THESE OBJECTS and
-- never run here: making the widget (swordMake), adding it to the game's box and taking it out of another
-- (swordButton), its label, font, width, tooltip, enabling, dimming and showing (swordDress), collapsing (swordHide),
-- IsPressed / IsHovered on its inner button (swordPoll), and the reads of the region view (swordOverlay, viewUp,
-- swordRegion, confirmUp). Steps: claims_step { step = "sword_look" } (reads only), { step = "sword_button" } (make
-- and attach, nothing else), { step = "lay_claim" } (the game call alone).
-- SEEN ON THE SCREEN 2026-12-13 (3840x2160, the paper map, another lord's region picked), two flaws:
--   (1) The game's row reads "Claim with Influence | Claim with King's Favor"; with "By the sword" and the fair_fight
--       plugin's "Buy off his hired men" hung in the same row (claimOptions_HB) the row ran past the right end of its
--       pale band: the fourth button stood over the dark table. Since then the mod's buttons stand on A SECOND LINE
--       of their own under the game's row (SWORD.SECOND_LINE, swordLine below): one HorizontalBox, made by whichever
--       of the two plugins needs it first and found again by the other through Bridge.G.regionViewRow. Made of calls
--       proven in play on other panels (the traders plugin's StaticConstructObject of a HorizontalBox into a panel's
--       WidgetTree, AddChildToVerticalBox, AddChildToHorizontalBox, GetParent), NEW ON THE REGION VIEW and not seen
--       yet. Where no VerticalBox is found above the game's row the button hangs in the game's row as before.
--   (2) NO TOOLTIP came up on a mod button of that row in two seconds of hovering, as the owner had said of the claim
--       card's two buttons the same day. What is known: the words ARE on the buttons (ToolTipText was read back
--       live, ours on Button_KingFavour and Button_Negotiate); every tooltip of this mod that has not shown was
--       plain text (SetToolTipText); two other mods' notes say the same of this game (knowledge\techniques\
--       reusing-native-widgets.md, check-boxes-and-icons-in-a-message.md); and the one tooltip of ours that WAS seen
--       (the hunting camp's breeding pens, the same day) is not plain text: it is the game's own tooltip CARD
--       (BigTooltipUpgrade_C, which the game's upgrade button brings itself), whose words the mod only rewrites.
--       WHY the game draws no plain-text tooltip cannot be told from the desk (it is not in the header listing).
--       The fix is the way that works there: a tooltip that is a game card. PROVEN.tip_card below.
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups, letters, the player's log, FStrings inside list
-- entries, the card's own functions (getClaimForTheRegion, UpdateContent), the region view's own functions
-- (updateOptionVisibility, ShowConfirmWindow ...), its claim buttons' handlers.

Bridge.G.claims = Bridge.G.claims or {}
local S = Bridge.G.claims
S.cards = S.cards or {}       -- the claim cards now up, plain values only: { path, region, lord, daysLeft, blocked, price, bought, problem }
S.tips = S.tips or {}         -- card path | button -> { text, at }: the tooltip this plugin last set there
S.pressed = S.pressed or {}   -- card path | button -> held down at the last frame
S.broken = S.broken or {}     -- "refute_favour" / "buy_off" / "lay_claim" -> why its game call failed in this run (the button rests)
-- the "By the sword" button, plain values only: ovPath (the region view), btn (our button's path), place (the box it
-- hangs in), open / region / confirm (what the last look saw: the view up, the picked region's address, the confirm
-- window up), shown, ready, men, need, pressed, clicks, last (the last click's result), failed (region address ->
-- when the game left a claim unlaid there), made, attached, enabled, failures, error
S.sword = S.sword or {}
S.sword.failed = S.sword.failed or {}
S.tipCards = S.tipCards or {} -- tooltip key -> { card (the path of the game card made for it), on (the path of the widget that wears it) }

local API = nil
local DOMAIN = "claims"
local MAIN_UI, CARD_CLASS = "MainUICPP_C", "currentClaimingWidget_C"
local REGION, PAWN = "/Script/ManorLords.Region", "/Script/ManorLords.PawnCPP"
local BUTTONS = { { field = "Button_KingFavour", kind = "refute_favour" }, { field = "Button_Negotiate", kind = "buy_off" } }
local FAVOUR_COST = 1         -- King's Favor a refuted claim costs (the tooltip says so; the favour is put right after the call)
-- Which pawn the King's Favor button calls refuteClaim on (the note of 2026-12-13 at the top of this file).
--   true  (the default, the owner's decision of 2026-12-13): the corrected path. lord:refuteClaim(<his entry>, false)
--         on the CLAIMANT; this plugin then takes the player's favour and asks for the card's redraw.
--   false: the call as it was until then, player:refuteClaim(<the lord's entry>, true). By the code reading it
--         removes nothing and takes a favour; kept so that one live look can compare the two.
local REFUTE_ON_CLAIMANT = true
-- SEEN IN PLAY on 2026-12-13 (the owner's game, a claim card up, the King's Favor button clicked): refuteClaim CANNOT
-- BE CALLED from Lua with a claims entry. It takes its claim by reference, the loader wants a Lua table for such a
-- parameter ("Tried storing reference to a Lua table for an 'Out' parameter ... but no table was on the stack"), and
-- a table would not carry the lord's entry into the call. The call never reached the game, on any pawn. So the
-- button's own way is now the call the coins button uses, which takes a pawn and nothing else:
-- lord:withdrawAllClaimsAndChallengesTowards(player), with the player's favour taken by the mod. It is WIDER than one
-- claim: the lord drops every claim and challenge against the player. The tooltip says so.
-- PROVEN IN PLAY 2026-12-13 14:02 (by hand, the owner's game): the call returned, the lord's claims went 1 -> 0, the
-- claim card left the screen by itself. The button's own click on this path has not been watched yet.
--   true  (the default): the path "withdraw".
--   false: the path REFUTE_ON_CLAIMANT names (kept for the day the loader can hand a struct over by reference).
local REFUTE_BY_WITHDRAW = true
local REFUTE_PATHS = {
    withdraw = "lord:withdrawAllClaimsAndChallengesTowards(player), then the player's favour taken by the mod (the way that can be called from Lua; the game takes the card away itself)",
    claimant = "lord:refuteClaim(entry, false), then the player's favour taken by the mod and the card's redraw asked for (the corrected path)",
    player = "player:refuteClaim(entry, true) (the call as it was until 2026-12-13)",
    lord_favour = "lord:refuteClaim(entry, true) (the test variant on = \"lord\": the favour is the lord's)",
}
-- NEW KINDS OF GAME CALL, each false until its step of claims_step has been watched in play.
local PROVEN = {
    -- A tooltip that is one of the game's own cards: WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc) and
    -- the card's two texts (the villager card's proven calls), then THE NEW CALL widget:SetToolTip(card) on the
    -- button (the engine's own; another mod, Shelter Seekers, hangs the game's ChoiceTooltip_C on its answer buttons
    -- with it). While false every button keeps its plain-text tooltip (SetToolTipText), which has never been seen
    -- to show. The step: claims_step { step = "tip_once", go = true } with the region view open on another lord's
    -- region (By the sword showing); it is undone by { step = "tip_undo", go = true }.
    -- BEFORE IT MAY BE SET, SEEN: the mouse rests on By the sword and within a second the game's tooltip card
    -- comes up beside the cursor, headed "By the sword", with the three lines of swordTip under it, in the game's
    -- own lettering; it goes when the mouse leaves; the button still takes its click; nothing else on the region
    -- view changed. After tip_undo no card comes any more.
    tip_card = false,
}
local TIP = { CLASS = "/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C", CLASS_NAME = "BigTooltipGeneric_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary" }
local CLICK_GAP_S = 0.6       -- two releases closer than this are one click
local TIP_REFRESH_S = 30      -- a tooltip is set again after this long (the game may have rebuilt the card's own)
local MAX_CARDS = 12

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, DOMAIN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. tostring(text)
    if API then API.log(text) end
end
local function fail(where, e) S.error = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e) end
local function lookup(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local CLS = {}
local function isA(o, clsPath)
    local c = CLS[clsPath]
    if not valid(c) then c = lookup(clsPath); CLS[clsPath] = c end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function isPawn(p) return valid(p) and isA(p, PAWN) end
local function isRegion(r) return valid(r) and isA(r, REGION) end
local function addr(o) local ok, a = pcall(function() return o:GetAddress() end); return ok and tonumber(a) or nil end
local function hex(a)
    if not a then return "none" end
    local ok, s = pcall(string.format, "0x%X", a)
    return ok and s or tostring(a)
end
-- an object's path (what lookup finds it by again) and its class's name, from its full name; nil when it has none
local function pathOf(o)
    local ok, full = pcall(function() return o:GetFullName() end)
    if not ok or type(full) ~= "string" then return nil, nil end
    return full:match("^%S+%s+(.+)$"), full:match("^(%S+)")
end
-- a field of a game object that holds another object: that object, or nil when it is empty or gone
local function part(o, name)
    local x = nil
    pcall(function() local v = o[name]; if valid(v) then x = v end end)
    return x
end

-- ---------------------------------------------------------------- reading the game (plain reads only)
local function player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if isPawn(p) then return p end
    return nil
end
local function favourOf(p) local ok, v = pcall(function() return p.kingsFavour end); return ok and int(v) or 0 end
local function silverOf(p) local ok, v = pcall(function() return p.silver end); return ok and int(v) or 0 end
local function influenceOf(p) local ok, v = pcall(function() return p.influence end); return ok and int(v) or 0 end
local function claimCount(p) local ok, n = pcall(function() return #p.claims end); return ok and num(n) or 0 end
-- which entry of a lord's claims is on this region (nil: none)
local function claimIndex(pawn, regionAddr)
    local found = nil
    if not regionAddr then return nil end
    pcall(function()
        local arr = pawn.claims
        for i = 1, #arr do
            local r = arr[i].Region
            if valid(r) and addr(r) == regionAddr then found = i; return end
        end
    end)
    return found
end
local function claimNumbers(pawn, idx)
    local out = nil
    pcall(function() local e = pawn.claims[idx]; out = { daysLeft = int(e.DaysLeft), blocked = e.blocked == true, score = num(e.Score) } end)
    return out
end
-- the other lords in the map (every lord's pawn but the player's)
local function otherLords(mine)
    local out = {}
    local ok, all = pcall(FindAllOf, "PawnCPP")
    if not ok or type(all) ~= "table" then return out end
    for _, p in ipairs(all) do
        if valid(p) and addr(p) ~= mine then
            local okn, full = pcall(function() return p:GetFullName() end)
            if okn and type(full) == "string" and full:find("PersistentLevel", 1, true) then out[#out + 1] = p end
        end
    end
    return out
end
-- every claim another lord holds on a region of the player's, its numbers copied out at once. The pawn in `lord` is
-- for use inside the same call only (never kept).
local function claimsOnPlayer(pl)
    local out, mine = {}, addr(pl)
    for _, lord in ipairs(otherLords(mine)) do
        local ok, e = pcall(function()
            local arr = lord.claims
            for i = 1, math.min(#arr, 40) do
                local c = arr[i]
                local r = c.Region
                if isRegion(r) then
                    local own = r.ownerPawn
                    if valid(own) and addr(own) == mine then
                        out[#out + 1] = { lord = lord, lordAddr = addr(lord), index = i, regionAddr = addr(r),
                            daysLeft = int(c.DaysLeft), blocked = c.blocked == true, score = num(c.Score) }
                    end
                end
            end
        end)
        if not ok then fail("claims", e) end
    end
    return out
end
-- a lord's name: only the key of the buy-off count in the plugin's store, never shown
local function lordKey(lord)
    local ok, s = pcall(function() return lord.lordsName:ToString() end)
    if ok and type(s) == "string" and s ~= "" then return s end
    return "lord"
end

-- ---------------------------------------------------------------- the buy-off count (per map, in the plugin's store)
local function bought()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local name = (Bridge.levelName and Bridge.levelName()) or "?"
    if type(d.levels[name]) ~= "table" then d.levels[name] = {} end
    local L = d.levels[name]
    if type(L.bought) ~= "table" then L.bought = {} end
    return L.bought                                      -- lord's name -> buy-offs so far
end
local function boughtFrom(key) local ok, b = pcall(bought); return ok and int(b[key]) or 0 end
local function priceFor(key) return math.max(0, int(setting("PRICE", 100)) + math.max(0, int(setting("PRICE_STEP", 50))) * boughtFrom(key)) end

-- ---------------------------------------------------------------- the three game calls (each a NEW KIND, 2026-12-12)
-- Each returns ok, what: `what` holds plain values (the call, the numbers before and after); what.refused is set
-- when a guard stopped it before the game was called.

-- NEW KIND 1: APawnCPP:refuteClaim(FClaim& claimToRefute, bool useFavour), always with the lord's own claims entry.
-- how (nil: the path REFUTE_ON_CLAIMANT names):
--   "claimant"     lord:refuteClaim(entry, false): on the CLAIMANT's pawn, where the claim sits, and without the game's
--                  favour (it would take the lord's). The corrected path; the caller takes the player's favour.
--   "player"       player:refuteClaim(entry, true): the call as it was until 2026-12-13.
--   "lord_favour"  lord:refuteClaim(entry, true): the test step's on = "lord" (the favour taken is the lord's).
-- None of the three has been run with the game since the correction. To watch at the first live run of "claimant":
-- the entry handed over is an entry of the very list the game then removes it from.
local function refuteHow(how)
    if how == "claimant" or how == "player" or how == "lord_favour" or how == "withdraw" then return how end
    if REFUTE_BY_WITHDRAW then return "withdraw" end
    return REFUTE_ON_CLAIMANT and "claimant" or "player"
end
local gameWithdraw                                       -- written below (NEW KIND 2); the path "withdraw" needs it here
local function gameRefute(pl, lord, regionAddr, how)
    if not (isPawn(pl) and isPawn(lord)) then return false, { refused = "not two lords' pawns" } end
    local idx = claimIndex(lord, regionAddr)
    if not idx then return false, { refused = "the claim is no longer there" } end
    how = refuteHow(how)
    if how == "withdraw" then                            -- the way that can be called: the lord withdraws, no favour of the game's
        local before = { favour = favourOf(pl), lordFavour = favourOf(lord), lordClaims = claimCount(lord), claim = claimNumbers(lord, idx) }
        S.refuteRan = { path = how, at = os.date("%H:%M:%S"), call = "lord:withdrawAllClaimsAndChallengesTowards(player)" }
        local okw, what = gameWithdraw(lord, pl, regionAddr)
        what.path, what.pathMeans, what.claimChanged = how, REFUTE_PATHS[how], false
        what.before = what.before or {}
        what.before.favour, what.before.lordFavour, what.before.claim = before.favour, before.lordFavour, before.claim
        what.after = what.after or {}
        what.after.favour, what.after.lordFavour = isPawn(pl) and favourOf(pl) or nil, isPawn(lord) and favourOf(lord) or nil
        S.refuteRan.claimGone, S.refuteRan.error = what.claimGone, what.error
        return okw, what
    end
    local useFavour = how ~= "claimant"
    local what = { path = how, pathMeans = REFUTE_PATHS[how],
        call = (how == "player" and "player" or "lord") .. ":refuteClaim(lord.claims[" .. idx .. "], " .. tostring(useFavour) .. ")",
        before = { favour = favourOf(pl), lordFavour = favourOf(lord), lordClaims = claimCount(lord), claim = claimNumbers(lord, idx) } }
    S.refuteRan = { path = how, at = os.date("%H:%M:%S"), call = what.call }
    note("calling " .. what.call .. " (lord " .. hex(addr(lord)) .. ", region " .. hex(regionAddr) .. ")")
    local ok, e = pcall(function()
        local entry = lord.claims[idx]                   -- the game's own struct entry, never a Lua table
        if how == "player" then pl:refuteClaim(entry, true)
        elseif how == "lord_favour" then lord:refuteClaim(entry, true)
        else lord:refuteClaim(entry, false) end
    end)
    if not ok then what.error = tostring(e) end
    local idx2 = isPawn(lord) and claimIndex(lord, regionAddr) or nil
    what.after = { favour = isPawn(pl) and favourOf(pl) or nil, lordFavour = isPawn(lord) and favourOf(lord) or nil,
        lordClaims = isPawn(lord) and claimCount(lord) or nil, claim = idx2 and claimNumbers(lord, idx2) or nil }
    what.claimGone = idx2 == nil
    S.refuteRan.claimGone, S.refuteRan.error = what.claimGone, what.error
    local b, a = what.before.claim, what.after.claim
    what.claimChanged = (b ~= nil and a ~= nil and (a.daysLeft ~= b.daysLeft or a.blocked ~= b.blocked or a.score ~= b.score)) or false
    note("refuteClaim " .. (ok and "returned" or ("failed: " .. tostring(e))) .. "; the claim is " ..
        (what.claimGone and "gone" or what.claimChanged and "changed" or "unchanged") .. "; King's Favor " ..
        tostring(what.before.favour) .. " -> " .. tostring(what.after.favour))
    return ok and (what.claimGone or what.claimChanged), what
end

-- NEW KIND 2: APawnCPP:withdrawAllClaimsAndChallengesTowards(APawnCPP* Pawn), called on the claiming lord's pawn
-- with the player's pawn.
gameWithdraw = function(lord, pl, regionAddr)
    if not (isPawn(pl) and isPawn(lord)) then return false, { refused = "not two lords' pawns" } end
    if not claimIndex(lord, regionAddr) then return false, { refused = "the claim is no longer there" } end
    local what = { call = "lord:withdrawAllClaimsAndChallengesTowards(player)", before = { lordClaims = claimCount(lord) } }
    note("calling " .. what.call .. " (lord " .. hex(addr(lord)) .. ")")
    local ok, e = pcall(function() lord:withdrawAllClaimsAndChallengesTowards(pl) end)
    if not ok then what.error = tostring(e) end
    local there = isPawn(lord) and claimIndex(lord, regionAddr) ~= nil
    what.after = { lordClaims = isPawn(lord) and claimCount(lord) or nil }
    what.claimGone = not there
    note("withdrawAllClaimsAndChallengesTowards " .. (ok and "returned" or ("failed: " .. tostring(e))) .. "; the lord's claims " ..
        tostring(what.before.lordClaims) .. " -> " .. tostring(what.after.lordClaims) .. "; the claim is " .. (there and "still there" or "gone"))
    return ok and what.claimGone, what
end

-- NEW KIND 3: APawnCPP:layClaim(ARegion* Region, bool useFavour, bool consumeInfluence), called on the player's pawn
-- with both flags false: a claim that takes neither King's Favor nor Influence.
local function gameLayClaim(pl, region)
    if not (isPawn(pl) and isRegion(region)) then return false, { refused = "not the player's pawn and a region" } end
    local ra, owned = addr(region), false
    if claimIndex(pl, ra) then return false, { refused = "you already hold a claim on this region" } end
    pcall(function() local own = region.ownerPawn; owned = valid(own) and addr(own) == addr(pl) end)
    if owned then return false, { refused = "the region is yours" } end
    local function numbers() return { claims = claimCount(pl), influence = influenceOf(pl), favour = favourOf(pl) } end
    local what = { call = "player:layClaim(region " .. hex(ra) .. ", false, false)", before = numbers() }
    note("calling " .. what.call)
    local ok, e = pcall(function() pl:layClaim(region, false, false) end)
    if not ok then what.error = tostring(e) end
    local there = isPawn(pl)
    what.after = there and numbers() or nil
    what.claimLaid = there and claimIndex(pl, ra) ~= nil
    note("layClaim " .. (ok and "returned" or ("failed: " .. tostring(e))) .. "; your claims " .. tostring(what.before.claims) ..
        " -> " .. tostring(what.after and what.after.claims) .. "; the claim is " .. (what.claimLaid and "there" or "not there"))
    return ok and what.claimLaid, what
end

-- silver from the player to a lord: changeSilver on both pawns, the diplomacy plugin's way of paying a lord (proven)
local function paySilver(pl, lord, amount)
    local what = { player = { before = silverOf(pl) }, lord = { before = silverOf(lord) } }
    pcall(function() pl:changeSilver(-amount) end)
    pcall(function() lord:changeSilver(amount) end)
    what.player.after, what.lord.after = silverOf(pl), silverOf(lord)
    return what
end

-- ---------------------------------------------------------------- what the two buttons do
-- c: one entry of claimsOnPlayer, with the player's pawn in c.pl (objects of this call only)
local function doRefute(c)
    local pl = c.pl
    local have = favourOf(pl)
    if have < FAVOUR_COST then return false, { refused = "no King's Favor (" .. have .. ")" } end
    local ok, what = gameRefute(pl, c.lord, c.regionAddr, c.how)
    if not what.call then return false, what end
    -- the price is the tooltip's: after a refuted claim the favour stands FAVOUR_COST lower, otherwise as it was
    -- (pawn.kingsFavour = n: the events plugin's proven write, used only when the game left another number). On the
    -- corrected path the game takes no favour at all (its second argument is false), so this write IS the price; on
    -- the old path it gives back the favour the game took for a claim that stood.
    local want = ok and (have - FAVOUR_COST) or have
    if isPawn(pl) and favourOf(pl) ~= want then
        pcall(function() pl.kingsFavour = want end)
        what.favourSetTo = want
        note("King's Favor set to " .. want .. " (the game left " .. tostring(what.after.favour) .. ")")
    end
    -- the corrected path: refuteClaim asks for no redraw, so the card would stay up for a claim that is gone. The
    -- game's own mark for "draw the claim cards again" (a plain yes/no field of the player's pawn; NEW write, see
    -- the head of this file)
    -- (not on the path "withdraw": SEEN IN PLAY 2026-12-13, after the withdraw call the game took the card off the
    -- screen by itself, so no redraw is asked for there)
    if ok and what.path == "claimant" and what.claimGone and isPawn(pl) then
        local okr, er = pcall(function() pl.shouldUpdateClaimUI = true end)
        what.redrawAsked = okr or ("failed: " .. tostring(er))
    end
    if not ok then S.broken.refute_favour = what.error or "the claim stood unchanged after refuteClaim" end
    return ok, what
end
local function doBuyOff(c)
    local pl, key = c.pl, lordKey(c.lord)
    local price, have = priceFor(key), silverOf(pl)
    if have < price then return false, { refused = "the treasury holds " .. have .. " silver, the price is " .. price } end
    -- the lord withdraws first; the silver moves only once the claim is gone
    local ok, what = gameWithdraw(c.lord, pl, c.regionAddr)
    if not what.call then return false, what end
    if not ok then S.broken.buy_off = what.error or "the claim stood after withdrawAllClaimsAndChallengesTowards"; return false, what end
    what.price = price
    if price > 0 and isPawn(pl) and isPawn(c.lord) then what.silver = paySilver(pl, c.lord, price) end
    local b = bought()
    b[key] = int(b[key]) + 1
    API.store.save()
    note("bought off for " .. price .. " silver (buy-off number " .. b[key] .. " from this lord)")
    return true, what
end

-- ---------------------------------------------------------------- a tooltip that shows: the game's own card
-- the card kept for a tooltip (found again by its path, its class checked by name), else a new one
local function tipCard(rec)
    local c = lookup(rec.card)
    if c and select(2, pathOf(c)) == TIP.CLASS_NAME then return c, false end
    local lib, cls = lookup(TIP.LIB), lookup(TIP.CLASS)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, tooltip card class or player controller" end
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave no tooltip card" .. (ok and "" or (": " .. tostring(w))) end
    return w, true
end
local function tipFill(card, header, body)
    pcall(function() if card.HeaderTextBlock:GetText():ToString() ~= header then card.HeaderTextBlock:SetText(FText(header)) end end)
    pcall(function() if card.descr_RichTxt:GetText():ToString() ~= body then card.descr_RichTxt:SetText(FText(body)) end end)
end
-- The tooltip of the widget x says body (under header, on a card; header nil: the body's first line). key names the tooltip in S.tipCards.
-- Plain text (SetToolTipText, as ever) unless PROVEN.tip_card is true or force (the step tip_once): then the game's
-- card, made once per key, hung on x with SetToolTip once per widget, its words set before and after (a card builds
-- itself when it is first hung, and may empty its texts then). Returns "text" or "card", or nil and why.
local function tipOn(x, key, header, body, force)
    if not (PROVEN.tip_card == true or force == true) then
        x:SetToolTipText(FText(body))
        return "text"
    end
    local rec = S.tipCards[key] or {}
    local card, fresh = tipCard(rec)
    if not card then return nil, fresh end
    -- (no header given: the words' own first line heads the card, the rest stands under it)
    if header == nil then
        local first, rest = tostring(body):match("^([^\n]*)\n(.*)$")
        if first then header, body = first, rest else header, body = tostring(body), "" end
    end
    local xp = pathOf(x)
    tipFill(card, header, body)
    if fresh or rec.on ~= xp then
        if fresh then note("tooltip: SetToolTip(BigTooltipGeneric_C) on " .. tostring(xp)) end
        x:SetToolTip(card)
        tipFill(card, header, body)
    end
    rec.card, rec.on, rec.header, rec.body = pathOf(card), xp, header, body
    S.tipCards[key] = rec
    return "card"
end
-- while the mouse rests on a widget that wears a card: its words are put right should the game have rebuilt it
-- (the breeding pens' way: the texts are looked at only while hovered)
local function tipHover(key)
    local rec = S.tipCards[key]
    if not (rec and rec.card and rec.body) then return end
    local card = lookup(rec.card)
    if card then tipFill(card, rec.header or "", rec.body) end
end

-- ---------------------------------------------------------------- the words on the two buttons (their tooltips)
local function tipFor(kind, pl, rec)
    if S.broken[kind] then return T("The mod could not do this in the game. Nothing was taken from you.") end
    if kind == "refute_favour" then
        local have = favourOf(pl)
        return T(refuteHow(nil) == "withdraw" and "Use King's Favor: the claimant withdraws every claim and challenge against you." or "Refute this claim with King's Favor.") .. "\n" ..
            (have >= FAVOUR_COST and T("Cost: {cost} King's Favor. You have: {n}.", { cost = FAVOUR_COST, n = have })
                or T("Cost: {cost} King's Favor. You have none: a click does nothing.", { cost = FAVOUR_COST }))
    end
    local have, price, step = silverOf(pl), rec.price or 0, math.max(0, int(setting("PRICE_STEP", 50)))
    local text = T("Pay the claimant to withdraw every claim and challenge against you.") .. "\n" ..
        (have >= price and T("Cost: {price} Silver from your treasury. You have: {n}.", { price = price, n = have })
            or T("Cost: {price} Silver from your treasury. You have only {n}: a click does nothing.", { price = price, n = have }))
    if step > 0 then text = text .. "\n" .. T("Each time you pay the same lord, the price rises by {step} Silver.", { step = step }) end
    return text
end
local CARD_DIM = 0.45         -- a card button's opacity while a click on it would do nothing
-- would a click on this button do something now: the favour or the silver is there and its game call has not failed
local function canAct(kind, pl, rec)
    if S.broken[kind] then return false end
    if kind == "refute_favour" then return favourOf(pl) >= FAVOUR_COST end
    return silverOf(pl) >= (rec.price or 0)
end
-- one card's two buttons: clickable while they can act, and saying what they do (set only when the words changed, or
-- after a while)
local function dress(w, rec, pl)
    local now = os.clock()
    for _, b in ipairs(BUTTONS) do
        local x = w[b.field]
        if valid(x) then
            if x:GetIsEnabled() == false then x:SetIsEnabled(true); S.enabled = (S.enabled or 0) + 1 end
            -- a button whose click would do nothing now (too little favour or silver, or a game call that failed in
            -- this run) is dimmed, the "By the sword" button's way: SetRenderOpacity, not disabled, so that its
            -- tooltip can still say why
            local want = canAct(b.kind, pl, rec) and 1 or CARD_DIM
            if math.abs(num(x:GetRenderOpacity()) - want) > 0.01 then
                x:SetRenderOpacity(want)
                if want < 1 then S.dimmed = (S.dimmed or 0) + 1 end
            end
            local key, text = rec.path .. "|" .. b.field, tipFor(b.kind, pl, rec)
            local t = S.tips[key]
            if not t or t.text ~= text or (now - t.at > TIP_REFRESH_S and x:IsHovered() ~= true) then
                -- (plain text, or the game's card once PROVEN.tip_card is set: tipOn)
                tipOn(x, key, nil, text)
                S.tips[key] = { text = text, at = now }
            end
        end
    end
end
local function undress()
    for key in pairs(S.tips) do
        local path, field = key:match("^(.*)|([^|]+)$")
        local w = lookup(path)
        if w then pcall(function() local x = w[field]; if valid(x) then x:SetToolTipText(FText("")); x:SetRenderOpacity(1) end end) end
        S.tipCards[key] = nil
    end
end

-- ---------------------------------------------------------------- the look (every 3 s)
local function mainUi()
    local m = lookup(S.mainPath)
    if m then return m end
    S.mainPath = nil
    local ok, f = pcall(FindFirstOf, MAIN_UI)
    if ok and valid(f) then
        local okn, full = pcall(function() return f:GetFullName() end)
        S.mainPath = okn and type(full) == "string" and full:match("^%S+%s+(.+)$") or nil
        return f
    end
    return nil
end
-- the "By the sword" button's look and its part of the frame: written further down (they need standing), named here
-- so that tick and frame can call them
local swordLook, swordFrame
local function look(main)
    local box, n = nil, 0
    if main then pcall(function() local b = main.currentClaims_VB; if valid(b) then box = b end end) end
    if box then pcall(function() n = int(box:GetChildrenCount()) end) end
    if n <= 0 then                                       -- the gate: no card, nothing to do
        if #S.cards > 0 or next(S.tips) ~= nil then S.cards, S.tips, S.pressed = {}, {}, {} end
        return
    end
    local pl = player()
    local wired = setting("WIRE_BUTTONS", true) ~= false
    local claims = pl and claimsOnPlayer(pl) or {}
    local cards, seen = {}, {}
    for i = 0, math.min(n, MAX_CARDS) - 1 do
        local ok, e = pcall(function()
            local w = box:GetChildAt(i)
            if not valid(w) then return end
            local full = w:GetFullName()
            if type(full) ~= "string" or full:match("^(%S+)") ~= CARD_CLASS then return end
            local rec = { path = full:match("^%S+%s+(.+)$") }
            if not rec.path then return end
            local r = w.Region
            if isRegion(r) then rec.region = addr(r) end
            for _, c in ipairs(claims) do
                if rec.region and c.regionAddr == rec.region then
                    local key = lordKey(c.lord)
                    rec.lord, rec.daysLeft, rec.blocked = c.lordAddr, c.daysLeft, c.blocked
                    rec.bought, rec.price = boughtFrom(key), priceFor(key)
                    break
                end
            end
            if not rec.lord then rec.problem = rec.region and "no other lord holds a claim on this region (a claim of your own?)" or "the card names no region"
            elseif not lookup(rec.path) then rec.problem = "the card is not found again by its path: clicks on it cannot be seen" end
            cards[#cards + 1] = rec
            seen[rec.path] = true
            if wired and rec.lord and pl then dress(w, rec, pl) end
        end)
        if not ok then fail("card", e) end
    end
    for key in pairs(S.tips) do if not seen[key:match("^(.*)|") or ""] then S.tips[key] = nil end end
    for key in pairs(S.pressed) do if not seen[key:match("^(.*)|") or ""] then S.pressed[key] = nil end end
    S.cards = cards
end
local function tick()
    local t0 = os.clock()
    local okm, main = pcall(mainUi)                      -- the game's main screen, found once for both looks
    if not (okm and main) then main = nil end
    local ok, e = pcall(look, main)
    if not ok then fail("look", e) end
    -- main or false: in the menu (no main screen) the region view is not searched for a second time
    ok, e = pcall(swordLook, main or false)
    if not ok then fail("sword look", e) end
    S.tickMs = (os.clock() - t0) * 1000
end

-- ---------------------------------------------------------------- the click (every frame, only while a card is up)
local function claimOfCard(w, pl)
    local ra = nil
    pcall(function() local r = w.Region; if isRegion(r) then ra = addr(r) end end)
    if not ra then return nil, "the card names no region" end
    for _, c in ipairs(claimsOnPlayer(pl)) do
        if c.regionAddr == ra then c.pl = pl; return c end
    end
    return nil, "no other lord holds a claim on the card's region"
end
local function click(hit)
    local now = os.clock()
    if now - (S.clickAt or 0) < CLICK_GAP_S then return end
    S.clickAt = now
    S.clicks = (S.clicks or 0) + 1
    if S.broken[hit.kind] then note(hit.kind .. ": not tried again in this run (" .. tostring(S.broken[hit.kind]) .. ")"); return end
    local w, pl = lookup(hit.card), player()
    if not (w and pl) then return end
    local c, why = claimOfCard(w, pl)
    if not c then note(hit.kind .. ": " .. tostring(why)); return end
    local ok, what
    if hit.kind == "refute_favour" then ok, what = doRefute(c) else ok, what = doBuyOff(c) end
    S.lastResult = { kind = hit.kind, at = os.date("%H:%M:%S"), ok = ok == true, what = what }
    if what and what.refused then note(hit.kind .. ": nothing done, " .. tostring(what.refused)) end
end
local function cardFrame()
    local cards = S.cards
    if not API or not cards or #cards == 0 then return end
    if setting("WIRE_BUTTONS", true) == false then return end
    local hit = nil
    for _, c in ipairs(cards) do
        local w = c.lord and lookup(c.path) or nil
        if w then
            for _, b in ipairs(BUTTONS) do
                local key = c.path .. "|" .. b.field
                local ok, down, over = pcall(function()
                    local x = w[b.field]
                    if not valid(x) then return false, false end
                    return x:IsPressed() == true, x:IsHovered() == true
                end)
                if ok then
                    -- pressed at the last frame, let go now with the mouse still on it: a click
                    if S.pressed[key] and not down and over and not hit then hit = { kind = b.kind, card = c.path } end
                    S.pressed[key] = down or nil
                else
                    fail("frame", down)
                end
            end
        end
    end
    if hit then
        local ok, e = pcall(click, hit)
        if not ok then fail("click", e); note("click failed: " .. tostring(e)) end
    end
end
-- the one function the frame service calls: the "By the sword" button (it guards itself and never throws), then the
-- claim cards' buttons, as before. Each returns at once when it has nothing up.
local function frame()
    swordFrame()
    cardFrame()
end

-- ---------------------------------------------------------------- pressing a claim where the army stands
-- the player's rallied squads that stand in a region: { squad, men (alive), region (object, this call only), regionAddr }
local function standing(pl)
    local out, mine = {}, addr(pl)
    local okf, sc = pcall(FindFirstOf, "SquadComponent")
    if not (okf and valid(sc)) then return out end
    local ids = {}
    pcall(function()
        local order = sc.PlayerSquadUIOrder              -- the player's squads: plain numbers (domesday_watch's read)
        for i = 1, #order do
            local h, v = order[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 then ids[#ids + 1] = v end
        end
    end)
    for _, id in ipairs(ids) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            -- (2026-12-14, read in play: FSquad.rallied was FALSE on every one of the player's squads standing in the
            -- field, rallyingStatus 2 = Rallied. So "By the sword" never found a squad and a click did nothing. The
            -- status is the truth, as fair_fight, provisions and retinue_skills already read it; the flag still counts.)
            local called = q.rallied == true
            if not called then pcall(function() called = tonumber(q.rallyingStatus) == 2 end) end
            if not called then return end
            local own = q.ownerPawn
            if valid(own) and addr(own) ~= mine then return end
            local men, arr = 0, q.unitArr
            for j = 1, #arr do local u = arr[j]:get(); if valid(u) and u.dead ~= true then men = men + 1 end end
            local r = q.currentRegion
            if not isRegion(r) then return end
            out[#out + 1] = { squad = id, men = men, region = r, regionAddr = addr(r) }
        end)
    end
    return out
end
-- the squad that may press a claim: the strongest with MARCH_MEN men or more, in a region that is not the player's
-- and has no claim of the player's yet. Returns it (or nil), every squad as plain values, and the floor of men.
local function marchTarget(pl)
    local need, mine = math.max(1, int(setting("MARCH_MEN", 12))), addr(pl)
    local best, plain = nil, {}
    for _, s in ipairs(standing(pl)) do
        local yours = false
        pcall(function() local own = s.region.ownerPawn; yours = valid(own) and addr(own) == mine end)
        local claimed = claimIndex(pl, s.regionAddr) ~= nil
        plain[#plain + 1] = { squad = s.squad, men = s.men, region = hex(s.regionAddr), yours = yours, claimedByYou = claimed }
        if s.men >= need and not yours and not claimed and (not best or s.men > best.men) then best = s end
    end
    return best, plain, need
end

-- ---------------------------------------------------------------- "By the sword": a button on the game's region view
-- Where: the region view (regionViewOverlay_C) keeps its own two claim buttons, claim_inf and claim_favour, in the
-- HorizontalBox claimOptions_HB; ours hangs there as the last child. Should the game hide or grey that box in a case
-- where ours is wanted (claims_step { step = "sword_look" } shows the box's and the two buttons' state), set PLACE
-- to the one alternative, "RegionDetails_VB": at the next look the button is taken out of the one box and put into
-- the other, as its last child too.
-- The button: the game's own text button, menuButton_C, the widget of the traders plugin's Sell / Buy on the Trade
-- tab. It is the one proven recipe whose widget is made for a few words: a label of its own (TextBlock), the game's
-- lettering, hover and click sound. (The hunting camp's upgradeWidget_C is a picture button without words; the
-- farm and workshop rows are not buttons; a bare Button with a TextBlock put in would need a style and a font
-- borrowed from somewhere.) Its inner Button_35 is asked IsPressed / IsHovered and carries the tooltip.
-- One button only: it is remembered by its path; taken out of its box by the game it is put back, the same widget;
-- with its path forgotten it is found again in the box by its class and label; only then is a new one made.
-- Not ready, it is dimmed (SetRenderOpacity, the hunting camp's way: not disabled, so that the tooltip still says
-- why) and a click does nothing.
local SWORD = {
    OVERLAY_FIELD = "regionViewOverlay", OVERLAY_CLASS = "regionViewOverlay_C",   -- MainUICPP_C.regionViewOverlay
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    BUTTON = "/Game/UI/Common/menuButton.menuButton_C", BUTTON_CLASS = "menuButton_C",
    PLACE = "claimOptions_HB",          -- the box the button hangs in, as its last child. The alternative: "RegionDetails_VB"
    PLACES = { claimOptions_HB = "HorizontalBox", RegionDetails_VB = "VerticalBox" },   -- the two places and their classes
    -- (2026-12-13) With PLACE = "claimOptions_HB": the button does not hang in the game's row itself but on a second
    -- line under it (swordLine). BUILT AT THE DESK, NOT SEEN YET. To look at: on a lord's region the game's two
    -- claim buttons stand as in the unmodded game, and By the sword (and Buy off his hired men, if fair_fight is on)
    -- stand on one line under them, starting where the game's row starts, all inside the pale band, nothing over
    -- the dark table; on your own region and with the region view closed nothing of ours shows and no gap is left.
    -- claims_step { step = "sword_look" } says where the line hangs (secondLine). false: the game's row, as before.
    SECOND_LINE = true,
    LINE_KEY = "regionViewRow",         -- Bridge.G[LINE_KEY] = { path, host, by }: the line, shared with the fair_fight plugin
    LINE_UP = 4,                        -- boxes looked at above the game's row for a VerticalBox to hang the line in
    -- round each button on the line. BOTTOM 18, SEEN 2026-12-14 18:11 by screenshot (the user's game, Gabelbachau):
    -- with 0 the line stood UNDER the panel's dark band, pale words on the pale map just above the black bar; the
    -- panel sizes itself, so room below the buttons pulls the band down round them. It is on the buttons' own
    -- slots, not on the line's, so that a line with every button collapsed still takes no room.
    LINE_PAD = { Left = 0.0, Top = 4.0, Right = 8.0, Bottom = 18.0 },
    CONFIRM = "confirm_canvas",         -- the game's "are you sure" window on the view: ours is collapsed while it is up
                                        -- (should it prove wrong: "confirm_border", or false for "never collapse for it")
    FONT = 15,                          -- the label's size (the game's default, 26, is the main menu's; 15 is the Trade tab's)
    DIM = 0.45,                         -- the button's opacity while not ready
    WATCH_S = 0.5,                      -- the frame service asks this often whether the view opened, closed or shows another
                                        -- region, and has the look run at once if so (0: only the look every 3 seconds)
    REFUSED_S = 60,                     -- a region where the game left the claim unlaid says so for this long, then may be tried again
    MAX_FAILS = 3,                      -- making or attaching the button is given up for this run after so many failures
    VISIBLE = 0, COLLAPSED = 1,         -- ESlateVisibility
}
local function swordFail(where, e) S.sword.error = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e) end
-- the region view, by its remembered path; else (main: the main screen if the caller has it, false: do not search)
-- as the main screen's field regionViewOverlay, its class checked by name
local function swordOverlay(main)
    local W = S.sword
    local ov = lookup(W.ovPath)
    if ov then return ov end
    W.ovPath = nil
    if main == false then return nil end
    main = main or mainUi()
    if not main then return nil end
    ov = part(main, SWORD.OVERLAY_FIELD)
    if not ov then return nil end
    local path, cls = pathOf(ov)
    if not (path and cls == SWORD.OVERLAY_CLASS) then return nil end
    W.ovPath = path
    return ov
end
-- is the region view up? One read: the view's own IsVisible (the read the traders and breed_release plugins gate on)
local function viewUp(ov)
    local ok, v = pcall(function() return ov:IsVisible() end)
    return ok and v == true
end
-- the region picked on the view (object of this call only), or nil
local function swordRegion(ov)
    local r = part(ov, "selectedRegion")
    if r and isA(r, REGION) then return r end
    return nil
end
-- is the game's confirm window up on the view?
local function confirmUp(ov)
    if not SWORD.CONFIRM then return false end
    local c = part(ov, SWORD.CONFIRM)
    if not c then return false end
    local ok, v = pcall(function() return c:IsVisible() end)
    return ok and v == true
end
-- whose a region is: "yours", "lord" (another lord's, with his pawn's address) or "nobody"
local function ownerOf(region, pl)
    local who, oa, mine = "nobody", nil, addr(pl)
    pcall(function()
        local own = region.ownerPawn
        if valid(own) then oa = addr(own); who = (mine ~= nil and oa == mine) and "yours" or "lord" end
    end)
    return who, oa
end
-- the player's rallied squads (one call of standing): the most living men one of them has in the region ra, the
-- squads there, and all of them with their regions (plain values)
local function swordSquads(pl, ra)
    local best, there, all = 0, {}, {}
    for _, s in ipairs(standing(pl)) do
        all[#all + 1] = { squad = s.squad, men = s.men, region = hex(s.regionAddr) }
        if ra and s.regionAddr == ra then
            there[#there + 1] = { squad = s.squad, men = s.men }
            if s.men > best then best = s.men end
        end
    end
    return best, there, all
end
-- the tooltip. st = { need, men, ready, broken, lorded }
local function swordTip(st)
    if st.broken then return T("The mod could not do this in the game. Nothing was taken from you.") end
    local now
    if st.ready then now = T("One stands there now.")
    elseif st.men > 0 then now = T("Your strongest squad there now has only {m}: a click does nothing.", { m = st.men })
    else now = T("None stands there now: a click does nothing.") end
    return T("Press a claim on this region without spending Influence.") .. "\n" ..
        T("Needs one of your rallied squads standing in this region, with {n} or more men.", { n = st.need }) .. " " .. now .. "\n" ..
        (st.lorded and T("The lord of this region will meet you in battle for it.")
            or T("This region belongs to no lord: it is yours after the usual wait."))
end
-- our button out of sight (collapsed; it stays where it hangs)
local function swordHide()
    local W = S.sword
    W.shown, W.ready, W.pressed = false, false, nil
    local w = lookup(W.btn)
    if not w then return end
    pcall(function() if w:GetVisibility() ~= SWORD.COLLAPSED then w:SetVisibility(SWORD.COLLAPSED) end end)
end
-- a new button: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), the traders plugin's call (tabMakeLine)
local function swordMake()
    local lib, cls = lookup(SWORD.LIB), lookup(SWORD.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    note("by the sword: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc)")
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave nothing" .. (ok and "" or (": " .. tostring(w))) end
    pcall(function() w.FontSize = SWORD.FONT end)      -- before it is built (the traders plugin's write)
    return w
end
-- one of ours already hanging in the box (its path was forgotten): a menuButton_C that wears our label
local function swordAdopt(box)
    local found = nil
    pcall(function()
        for i = 0, math.min(int(box:GetChildrenCount()), 40) - 1 do
            local c = box:GetChildAt(i)
            if valid(c) and select(2, pathOf(c)) == SWORD.BUTTON_CLASS then
                local words = c.TextBlock:GetText():ToString()
                if words == T("By the sword") or words == "By the sword" then found = c; return end
            end
        end
    end)
    return found
end
-- The VerticalBox the game's row stands in: the row's own parents on the live view (an instance's GetParent, LINE_UP
-- at most; the header names no such box). Returns it, how many boxes up it is, and its child that leads to the row.
local function swordHost(box)
    local w = box
    for level = 1, SWORD.LINE_UP do
        local p = nil
        pcall(function() local x = w:GetParent(); if valid(x) then p = x end end)
        if not p then return nil end
        if select(2, pathOf(p)) == "VerticalBox" then return p, level, w end
        w = p
    end
    return nil
end
-- THE SECOND LINE: one HorizontalBox of the mod's own under the game's claim row, for the mod's buttons of both
-- plugins. Found again by its path in Bridge.G[LINE_KEY] (the fair_fight plugin reads and writes the same record:
-- whichever needs the line first makes it); made as the traders plugin makes its line on the Trade tab
-- (StaticConstructObject of the engine's HorizontalBox into the panel's own WidgetTree), hung as the LAST child of
-- the VerticalBox the game's row stands in, with the side padding and alignment of the game's row's own slot.
-- Empty, or with every button collapsed, it takes no room. Returns it, or nil and why (then: the game's row).
local function swordLine(ov, box)
    Bridge.G[SWORD.LINE_KEY] = Bridge.G[SWORD.LINE_KEY] or {}
    local R = Bridge.G[SWORD.LINE_KEY]
    local row = lookup(R.path)
    if row and select(2, pathOf(row)) == "HorizontalBox" then
        local hangs = false
        pcall(function() hangs = valid(row:GetParent()) end)
        if hangs then return row end
    end
    R.path = nil
    if R.broken then return nil, R.broken end
    local host, level, under = swordHost(box)
    if not host then return nil, "no VerticalBox was found above the game's claim row (" .. SWORD.LINE_UP .. " boxes looked at)" end
    local tree, cls = part(ov, "WidgetTree"), lookup("/Script/UMG.HorizontalBox")
    if not (tree and cls) then return nil, "the region view's WidgetTree or the engine's HorizontalBox class was not found" end
    note("by the sword: a second line for the mod's buttons: StaticConstructObject(HorizontalBox, the region view's WidgetTree), then " ..
        tostring(select(1, pathOf(host)) or "?"):match("[^.:]+$") .. ":AddChildToVerticalBox(line)")
    local ok, made = pcall(StaticConstructObject, cls, tree)
    if not (ok and valid(made)) then return nil, "the line could not be made" .. (ok and "" or (": " .. tostring(made))) end
    local slot = nil
    local oka, e = pcall(function() slot = host:AddChildToVerticalBox(made) end)
    local hangs = false
    pcall(function() hangs = valid(made:GetParent()) end)
    if not (oka and hangs) then return nil, "AddChildToVerticalBox " .. (oka and "left the line hanging nowhere" or ("failed: " .. tostring(e))) end
    -- it stands as the game's row stands: that row's slot gives its side padding and its alignment (numbers copied at once)
    pcall(function()
        local gs = under.Slot
        local l, r, h = num(gs.Padding.Left), num(gs.Padding.Right), int(gs.HorizontalAlignment)
        slot:SetHorizontalAlignment(h)
        slot:SetPadding({ Left = l, Top = 0.0, Right = r, Bottom = 0.0 })
    end)
    -- It must be found again by its path (a widget made by Create is; one made by StaticConstructObject has not been
    -- asked here before). If it is not, a new line would be made at every look: so it is taken out again, and the
    -- mod's buttons hang in the game's row for this run.
    local path = pathOf(made)
    if not (path and lookup(path)) then
        pcall(function() made:RemoveFromParent() end)
        R.broken = "the second line was made but is not found again by its path: it was taken out, and is not tried again in this run"
        note("by the sword: " .. R.broken)
        return nil, R.broken
    end
    R.path, R.host, R.level, R.by, R.at = path, pathOf(host), level, "claims", os.date("%H:%M:%S")
    return made
end
-- Our button, hanging in its place: the remembered one (put back when it hangs nowhere, moved when it hangs in
-- another box), else one found in the box, else, with make, a new one. Returns it, or nil and why.
local function swordButton(ov, make)
    local W = S.sword
    local kind = SWORD.PLACES[SWORD.PLACE]
    local box = part(ov, SWORD.PLACE)
    local boxPath, boxClass = nil, nil
    if box then boxPath, boxClass = pathOf(box) end
    if not (boxPath and kind and boxClass == kind) then
        return nil, "the region view's " .. tostring(SWORD.PLACE) .. " is not there as a " .. tostring(kind) .. " (found: " .. tostring(boxClass) .. ")"
    end
    -- the second line under the game's row, when there is one to be had; else the game's row itself, as before
    local gameRow, onLine = box, false
    if SWORD.SECOND_LINE and SWORD.PLACE == "claimOptions_HB" then
        local line, whyNot = swordLine(ov, box)
        local lp = line and pathOf(line) or nil
        if lp then box, boxPath, onLine, W.lineWhy = line, lp, true, nil else W.lineWhy = whyNot end
    end
    W.onLine = onLine
    local w = lookup(W.btn)
    if w and select(2, pathOf(w)) ~= SWORD.BUTTON_CLASS then w = nil end
    if not w then
        W.btn = nil
        w = swordAdopt(box) or (onLine and swordAdopt(gameRow)) or nil
        local path = w and pathOf(w) or nil
        if path then W.btn, W.tip = path, nil else w = nil end
    end
    if not w then
        if not make then return nil, "not made yet" end
        if (W.failures or 0) >= SWORD.MAX_FAILS then
            return nil, "not tried again in this run after " .. W.failures .. " failures (claims_step { step = \"retry\", go = true } lets it try again)"
        end
        local why
        w, why = swordMake()
        local path = w and pathOf(w) or nil
        if not path then W.failures = (W.failures or 0) + 1; return nil, why or "the new button has no path" end
        W.btn, W.tip, W.made, W.again = path, nil, (W.made or 0) + 1, true
        if not lookup(path) then note("by the sword: the new button is not found again by its path: clicks on it cannot be seen") end
    end
    local parent = nil
    pcall(function() local p = w:GetParent(); if valid(p) then parent = p end end)
    if parent and pathOf(parent) ~= boxPath then           -- it hangs in another box (PLACE was changed): out of there
        note("by the sword: the button hangs in another box: RemoveFromParent()")
        pcall(function() w:RemoveFromParent() end)
        parent = nil
    end
    if not parent then
        local fn = kind == "HorizontalBox" and "AddChildToHorizontalBox" or "AddChild"
        if (W.attached or 0) < 5 then note("by the sword: " .. (onLine and "the second line" or SWORD.PLACE) .. ":" .. fn .. "(button)") end
        local ok, e = pcall(function()
            if kind == "HorizontalBox" then
                local slot = box:AddChildToHorizontalBox(w)   -- the workshop_expertise plugin's call (setTimeLabel)
                if valid(slot) then
                    local pad = onLine and SWORD.LINE_PAD or { Left = 8.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }
                    pcall(function() slot:SetPadding(pad); slot:SetVerticalAlignment(2) end)
                end
            else
                local slot = box:AddChild(w)                  -- the traders plugin's call on a VerticalBox (tabMakeLine)
                if valid(slot) then
                    pcall(function() slot:SetPadding({ Left = 0.0, Top = 6.0, Right = 0.0, Bottom = 0.0 }); slot:SetHorizontalAlignment(2) end)
                end
            end
        end)
        local hangs = false
        pcall(function() hangs = valid(w:GetParent()) end)
        if not (ok and hangs) then
            W.failures = (W.failures or 0) + 1
            return nil, fn .. (ok and " left the button hanging nowhere" or (" failed: " .. tostring(e)))
        end
        W.attached, W.place = (W.attached or 0) + 1, onLine and "a second line under claimOptions_HB" or SWORD.PLACE
    end
    return w
end
-- The button's label, size, tooltip, and how it looks: each written only when it differs, each on its own, so that
-- one that fails does not cost the others (the failure is kept for claims_status). All are the traders plugin's
-- writes on its menuButton_C (tabFill), but for the tooltip (this plugin's own SetToolTipText), the enabling
-- (this plugin's dress) and the dimming (breed_release's uiLook).
local function swordDress(w, st)
    local W = S.sword
    local function try(what, fn) local ok, e = pcall(fn); if not ok then swordFail(what, e) end end
    local tb, b = part(w, "TextBlock"), part(w, "Button_35")
    if tb then
        -- the button fills its label from its own text key when it is built: ours goes in after that, and back in
        -- whenever a look finds another
        try("label", function()
            local label = T("By the sword")
            if tb:GetText():ToString() ~= label then tb:SetText(FText(label)) end
        end)
        try("font", function()
            local f = tb.Font
            if int(f.Size) ~= SWORD.FONT then f.Size = SWORD.FONT; tb:SetFont(f) end
        end)
    end
    if b then
        -- the game's text button is never narrower than 300 (a SizeBox inside it): too wide for three words
        try("width", function()
            local sb = b:GetChildAt(0)
            if valid(sb) and select(2, pathOf(sb)) == "SizeBox" and num(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
        end)
        try("tooltip", function()
            local text = swordTip(st)
            if W.tip ~= text or W.tipOn ~= W.btn or W.tipCard ~= PROVEN.tip_card then
                -- (plain text, or the game's card once PROVEN.tip_card is set: tipOn)
                local how, whyNot = tipOn(b, "sword", T("By the sword"), text, W.tipTrial == true)   -- (tipTrial: the step tip_once put a card there)
                if not how then error(whyNot) end
                W.tip, W.tipOn, W.tipCard, W.tipHow = text, W.btn, PROVEN.tip_card, how
            end
        end)
    end
    -- should the game grey ours with its own (the count is in claims_status: then PLACE wants changing)
    try("enabled", function() if w:GetIsEnabled() == false then w:SetIsEnabled(true); W.enabled = (W.enabled or 0) + 1 end end)
    try("dimmed", function()
        local want = st.ready and 1 or SWORD.DIM
        if math.abs(num(w:GetRenderOpacity()) - want) > 0.01 then w:SetRenderOpacity(want) end
    end)
    try("shown", function() if w:GetVisibility() ~= SWORD.VISIBLE then w:SetVisibility(SWORD.VISIBLE) end end)
end
-- The look (every 3 seconds from tick; at once from the frame's watch when the view or the region changed, and
-- after a click). main: see swordOverlay. Closed view: one path lookup and one visibility read, nothing else.
function swordLook(main)
    local W = S.sword
    W.looks = (W.looks or 0) + 1
    if setting("MARCH_CLAIM", true) == false or S.frameOn ~= true or W.rested then
        if W.shown then swordHide() end
        W.off, W.open, W.region, W.confirm = true, false, nil, false
        return
    end
    W.off = false
    local ov = swordOverlay(main)
    if not (ov and viewUp(ov)) then                      -- the gate: the region view is closed
        if W.shown then swordHide() end
        W.open, W.region, W.confirm, W.ready = false, nil, false, false
        return
    end
    local region = swordRegion(ov)
    local ra = region and addr(region) or nil
    local confirm = confirmUp(ov)
    W.open, W.region, W.confirm = true, ra, confirm      -- what the frame's watch compares with
    local pl = ra and not confirm and player() or nil
    local who = pl and ownerOf(region, pl) or nil
    -- no region picked, the confirm window up, the player's own region, or one the player already holds a claim on
    if not pl or who == "yours" or claimIndex(pl, ra) then swordHide(); return end
    local need = math.max(1, int(setting("MARCH_MEN", 12)))
    local failedAt = W.failed[ra]
    local broken = S.broken.lay_claim ~= nil or (failedAt ~= nil and os.clock() - failedAt < SWORD.REFUSED_S)
    local men = 0
    if not broken then men = swordSquads(pl, ra) end     -- the look's one call of standing
    -- On a line of its own the button no longer goes out of sight with the game's row: it shows only while that row
    -- itself is on show, as it did when it hung in it.
    if SWORD.SECOND_LINE and SWORD.PLACE == "claimOptions_HB" then
        local row = part(ov, SWORD.PLACE)
        local okv, up = false, nil
        if row then okv, up = pcall(function() return row:IsVisible() end) end
        if okv and up == false then swordHide(); W.rowDown = true; return end
    end
    W.rowDown = nil
    local w, why = swordButton(ov, true)
    if not w then
        swordFail("button", why)
        W.shown, W.ready = false, false
        return
    end
    local st = { need = need, men = men, ready = not broken and men >= need, broken = broken, lorded = who == "lord" }
    swordDress(w, st)
    W.shown, W.ready, W.men, W.need = true, st.ready, men, need
end
-- The one way the button presses a claim. Everything is read afresh (the view, the picked region, the squads:
-- the button's looks may be up to 3 seconds old), then the game's layClaim through gameLayClaim, which itself
-- refuses a region of the player's and one the player already holds a claim on. Returns ok, what.
local function swordPress()
    local W = S.sword
    if S.broken.lay_claim then return false, { refused = "not tried again in this run (" .. tostring(S.broken.lay_claim) .. ")" } end
    local ov = swordOverlay(false)
    if not (ov and viewUp(ov)) then return false, { refused = "the region view is not open" } end
    if confirmUp(ov) then return false, { refused = "the game's confirm window is up" } end
    local region, pl = swordRegion(ov), player()
    local ra = region and addr(region) or nil
    if not (ra and pl) then return false, { refused = "no region is picked, or the player's pawn was not found" } end
    local failedAt = W.failed[ra]
    if failedAt and os.clock() - failedAt < SWORD.REFUSED_S then return false, { refused = "the game left the claim unlaid here a moment ago" } end
    local need = math.max(1, int(setting("MARCH_MEN", 12)))
    local men = swordSquads(pl, ra)
    if men < need then
        return false, { refused = "no rallied squad of yours with " .. need .. " men or more stands in the region (the most there: " .. men .. ")" }
    end
    local ok, what = gameLayClaim(pl, region)
    what.men, what.menNeeded = men, need
    if what.call and not ok then
        -- the call itself failed: the button rests for this run. It returned and no claim stands: only this region rests a while
        if what.error then S.broken.lay_claim = what.error else W.failed[ra] = os.clock() end
    end
    return ok, what
end
local function swordClick()
    local W = S.sword
    local now = os.clock()
    if now - (W.clickAt or 0) < CLICK_GAP_S then return end
    W.clickAt = now
    W.clicks = (W.clicks or 0) + 1
    local ok, what = swordPress()
    W.last = { at = os.date("%H:%M:%S"), ok = ok == true, what = what }
    if what and what.refused then note("by the sword: nothing done, " .. tostring(what.refused)) end
    -- the button as it stands now: gone when the claim is the player's, saying so when the game refused
    local okl, e = pcall(swordLook, false)
    if not okl then swordFail("look after the click", e) end
end
-- every frame while the button shows: pressed at the last frame, let go now with the mouse still on it: a click
-- (IsPressed / IsHovered on the inner Button_35: the traders plugin's tabPress)
local function swordPoll(W)
    local w = lookup(W.btn)
    local b = w and part(w, "Button_35") or nil
    if not b then W.pressed = nil; return end
    local down, over = b:IsPressed() == true, b:IsHovered() == true
    local was = W.pressed
    W.pressed = down or nil
    if over and W.tipHow == "card" then tipHover("sword") end
    if was and not down and over then swordClick() end
end
-- every WATCH_S: the reads the look's gate makes; when they differ from what the last look saw, the look runs now
local function swordWatch(W)
    local ov = lookup(W.ovPath)
    if not ov then return end                            -- not found yet: the look every 3 seconds searches for it
    local up = viewUp(ov)
    local ra, confirm = nil, false
    if up then
        local r = swordRegion(ov)
        ra = r and addr(r) or nil
        confirm = confirmUp(ov)
    end
    if W.again or up ~= (W.open == true) or ra ~= W.region or confirm ~= (W.confirm == true) then
        W.again = nil                                    -- (again: a button was just made; it is dressed once more when built)
        swordLook(false)
    end
end
-- a piece of the frame's work ran: a failure is kept; five in a row and the button rests until the plugin starts again
local function swordRan(W, what, ok, e)
    W.fails = W.fails or {}
    if ok then W.fails[what] = nil; return end
    swordFail(what, e)
    W.pressed = nil
    W.fails[what] = (W.fails[what] or 0) + 1
    if W.fails[what] >= 5 then
        W.rested, W.off = true, true
        pcall(swordHide)
        note("by the sword: rested until the plugin starts again, after 5 failures in a row (" .. what .. ": " .. tostring(e) .. ")")
    end
end
function swordFrame()
    local W = S.sword
    if not API or W.off ~= false then return end         -- switched off, rested, or no look has run yet
    if W.shown then
        local ok, e = pcall(swordPoll, W)
        swordRan(W, "press", ok, e)
    end
    if SWORD.WATCH_S <= 0 then return end
    local now = os.clock()
    if now - (W.watchAt or 0) < SWORD.WATCH_S then return end
    W.watchAt = now
    local ok, e = pcall(swordWatch, W)
    swordRan(W, "watch", ok, e)
end
-- claims_step { step = "sword_look" }: reads only. What the look would see and do, as plain values.
local function swordRead()
    local W = S.sword
    local need = math.max(1, int(setting("MARCH_MEN", 12)))
    local out = { ok = true, settingOn = setting("MARCH_CLAIM", true) ~= false, frame = S.frame, place = SWORD.PLACE, menNeeded = need }
    local ov = swordOverlay(nil)
    if not ov then
        out.ok, out.overlay, out.error = false, "not found", "the region view was not found (MainUICPP_C." .. SWORD.OVERLAY_FIELD .. ")"
        return out
    end
    -- a widget's own state: is it visible itself, its ESlateVisibility number (0 visible, 1 collapsed, 2 hidden,
    -- 3 and 4 shown but not clickable), is it enabled
    local function seen(x)
        if not x then return "not found" end
        local r = {}
        pcall(function() r.isVisible = x:IsVisible() == true end)
        pcall(function() r.visibility = int(x:GetVisibility()) end)
        pcall(function() r.enabled = x:GetIsEnabled() == true end)
        return r
    end
    out.overlay = W.ovPath
    out.view = seen(ov)
    out.viewUp = viewUp(ov)
    pcall(function() out.lerp = num(ov.smoothLerpValue) end)
    local says = {}
    for _, k in ipairs({ "selectedRegionIsClaimable", "canDeclareWar", "isBeingClaimed", "isOwned", "canAffordClaimWithInfluence", "enemiesPresentInSelectedRegion" }) do
        pcall(function() says[k] = ov[k] == true end)
    end
    out.gameSays = says
    local confirm = confirmUp(ov)
    out.confirmWindow = { up = confirm, confirm_canvas = seen(part(ov, "confirm_canvas")), confirm_border = seen(part(ov, "confirm_border")) }
    out.boxes = {}
    for name, kind in pairs(SWORD.PLACES) do
        local box = part(ov, name)
        local r = seen(box)
        if box then
            r.class = select(2, pathOf(box))
            r.asExpected = r.class == kind
            pcall(function() r.children = int(box:GetChildrenCount()) end)
        end
        out.boxes[name] = r
    end
    out.gameButtons = { claim_inf = seen(part(ov, "claim_inf")), claim_favour = seen(part(ov, "claim_favour")), war_button = seen(part(ov, "war_button")) }
    local region, pl = swordRegion(ov), player()
    local ra = region and addr(region) or nil
    out.region = hex(ra)
    out.wouldShow, out.wouldBeReady = false, false
    if not pl then
        out.player = "not found"
    elseif ra then
        pcall(function() out.mapViewMode = pl.mapViewMode == true end)
        local who, oa = ownerOf(region, pl)
        out.owner = who == "yours" and "yours" or who == "lord" and ("another lord's (pawn " .. hex(oa) .. ")") or "nobody's"
        out.yourClaimOnIt = claimIndex(pl, ra) ~= nil
        local men, there, all = swordSquads(pl, ra)
        out.squadsThere, out.mostMenThere, out.yourRalliedSquads = there, men, all
        local failedAt = W.failed[ra]
        out.restingHere = (failedAt ~= nil and os.clock() - failedAt < SWORD.REFUSED_S) or nil
        out.wouldShow = out.settingOn and out.viewUp and who ~= "yours" and not out.yourClaimOnIt and not confirm
        out.wouldBeReady = out.wouldShow and men >= need and not S.broken.lay_claim and not out.restingHere
    end
    local w = lookup(W.btn)
    if w then
        local r = seen(w)
        r.path = W.btn
        pcall(function() local p = w:GetParent(); r.parent = valid(p) and pathOf(p) or "none" end)
        pcall(function() r.opacity = num(w:GetRenderOpacity()) end)
        pcall(function() r.label = w.TextBlock:GetText():ToString() end)
        out.button = r
    else
        out.button = "not made"
    end
    out.lookState = { off = W.off, open = W.open, shown = W.shown, ready = W.ready, looks = W.looks, gameRowDown = W.rowDown }
    -- the second line: whether it is used, where it hangs, and the boxes above the game's row (class, name, how many
    -- children, which of them leads to the row): what swordLine would choose, or why it finds no place
    local sl = { wanted = SWORD.SECOND_LINE and SWORD.PLACE == "claimOptions_HB", buttonOnIt = W.onLine == true, whyNot = W.lineWhy, above = {} }
    local R = Bridge.G[SWORD.LINE_KEY]
    if type(R) == "table" then
        local line = lookup(R.path)
        sl.line = { path = R.path or "none", madeBy = R.by, at = R.at, hangsIn = R.host, state = line and seen(line) or "not there" }
        if line then pcall(function() sl.line.children = int(line:GetChildrenCount()) end) end
    end
    local gbox = part(ov, "claimOptions_HB")
    if gbox then
        local wdg = gbox
        for level = 1, SWORD.LINE_UP do
            local p = nil
            pcall(function() local x = wdg:GetParent(); if valid(x) then p = x end end)
            if not p then break end
            local e = { level = level, class = select(2, pathOf(p)), name = tostring(pathOf(p) or "?"):match("[^.:]+$") }
            pcall(function()
                e.children = int(p:GetChildrenCount())
                for k = 0, math.min(e.children, 30) - 1 do
                    local c = p:GetChildAt(k)
                    if valid(c) and addr(c) == addr(wdg) then e.theRowIsChild = k + 1 end
                end
            end)
            sl.above[#sl.above + 1] = e
            if e.class == "VerticalBox" then sl.wouldHangIn = e.name .. " (as its last child; the game's row is child " .. tostring(e.theRowIsChild) .. " of " .. tostring(e.children) .. ")"; break end
            wdg = p
        end
    end
    out.secondLine = sl
    out.tooltip = { card = PROVEN.tip_card, how = W.tipHow or "not set yet", note = "plain text has never been seen to show in this game; the card is tried by the step tip_once" }
    return out
end

-- ---------------------------------------------------------------- who holds a claim (claims_step who_holds: reads only)
-- For each open claim on the player's land: which pawn's claims list holds it. Every lord's list AND the player's own
-- are read (the reads claimsOnPlayer makes: each entry's Region, DaysLeft, blocked, Score, numbers copied out at once;
-- the region's ownerPawn; a lord's lordsName), and each region's name (regionName, the stewardship plugin's read).
-- No game function is called and nothing is written. Why: by the reading of the game's code refuteClaim removes a
-- claim only from the list of the pawn it is called on (the head of this file); one look at this list in a game where
-- a lord has pressed a claim shows whether that pawn is the claimant, as the reading says.
local function whoHolds()
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local mine = addr(pl)
    local function regionName(r)
        local ok, s = pcall(function() return r.regionName:ToString() end)
        return ok and type(s) == "string" and s or "?"
    end
    local pawns = otherLords(nil)                          -- every lord's pawn in the map, the player's among them
    local out = { ok = true, player = hex(mine), pawnsRead = 0, claimsOnYourLand = {}, yourOwnList = {}, cardsUp = {},
        pathSet = refuteHow(nil), ranLast = S.refuteRan or "none in this run" }
    local byRegion = {}                                    -- region address -> { "the claimant ...", ... }
    for _, p in ipairs(pawns) do
        if isPawn(p) then
            out.pawnsRead = out.pawnsRead + 1
            local pa = addr(p)
            local isMe = pa == mine
            local who = isMe and "you (the player's pawn)" or ("lord " .. lordKey(p) .. " (pawn " .. hex(pa) .. ")")
            local ok, e = pcall(function()
                local arr = p.claims
                for i = 1, math.min(#arr, 40) do
                    local c = arr[i]
                    local r = c.Region
                    if isRegion(r) then
                        local ra = addr(r)
                        local line = { region = regionName(r), regionAt = hex(ra), heldBy = who, index = i,
                            daysLeft = int(c.DaysLeft), blocked = c.blocked == true, score = num(c.Score) }
                        local own = r.ownerPawn
                        local yours = valid(own) and addr(own) == mine
                        if isMe then
                            line.heldBy = nil
                            line.regionIs = yours and "yours" or (valid(own) and "another lord's" or "nobody's")
                            out.yourOwnList[#out.yourOwnList + 1] = line
                        end
                        if yours then
                            line = { region = line.region, regionAt = line.regionAt, heldBy = who, index = i, daysLeft = line.daysLeft,
                                blocked = line.blocked, score = line.score, onTheClaimant = not isMe }
                            out.claimsOnYourLand[#out.claimsOnYourLand + 1] = line
                        end
                        if ra then
                            byRegion[ra] = byRegion[ra] or {}
                            byRegion[ra][#byRegion[ra] + 1] = who .. ", entry " .. i
                        end
                    end
                end
            end)
            if not ok then out.readError = tostring(e) end
        end
    end
    -- the claim cards up now (plain values the last look left): which lists hold a claim on each card's region
    for i, c in ipairs(S.cards) do
        out.cardsUp[i] = { card = i, regionAt = hex(c.region), heldIn = (c.region and byRegion[c.region]) or "no pawn's list holds a claim on this region" }
    end
    local onClaimant, onPlayer = 0, 0
    for _, l in ipairs(out.claimsOnYourLand) do if l.onTheClaimant then onClaimant = onClaimant + 1 else onPlayer = onPlayer + 1 end end
    out.summary = #out.claimsOnYourLand == 0 and "no pawn holds a claim on a region of yours now: read again while a lord's claim card is up"
        or (onClaimant .. " claim(s) on your land sit in the claimant's own list, " .. onPlayer .. " in yours. refuteClaim must be called on the pawn whose list holds the claim (" ..
            (onPlayer == 0 and "the claimant: REFUTE_ON_CLAIMANT = true is right" or "look at the lines: not all are on the claimant") .. ")")
    out.note = "read only: no game function was called and nothing was written"
    return out
end

-- ---------------------------------------------------------------- commands
local NO_TARGET = "no rallied squad of yours with enough men stands in a region that is not yours and not yet claimed by you"
local function cmdStatus()
    local W = S.sword
    local out = { ok = true, wireButtons = setting("WIRE_BUTTONS", true) ~= false, marchClaim = setting("MARCH_CLAIM", true) ~= false,
        frame = S.frame or "not started", cardsUp = #S.cards, cards = {}, claimsOnYou = {}, clicks = S.clicks or 0,
        buttonsEnabledByMod = S.enabled or 0, buttonsDimmedByMod = S.dimmed or 0, broken = S.broken, tickMs = S.tickMs and (math.floor(S.tickMs * 100 + 0.5) / 100) or nil,
        lastAction = S.last or "none", lastClick = S.lastResult, error = S.error or "none",
        -- which pawn the King's Favor button calls refuteClaim on, and which path ran last in this run
        refute = { pathSet = refuteHow(nil), means = REFUTE_PATHS[refuteHow(nil)], constant = "REFUTE_BY_WITHDRAW = " .. tostring(REFUTE_BY_WITHDRAW) .. ", REFUTE_ON_CLAIMANT = " .. tostring(REFUTE_ON_CLAIMANT),
            ranLast = S.refuteRan or "none in this run",
            note = "read from the game's code, untested in play: refuteClaim removes the claim from the pawn it is called on, and the claim sits on the claimant. claims_step { step = \"who_holds\", go = true } shows which pawn's list holds each claim" } }
    for i, c in ipairs(S.cards) do
        out.cards[i] = { card = i, region = hex(c.region), lord = hex(c.lord), daysLeft = c.daysLeft, blocked = c.blocked,
            price = c.price, buyOffsFromThisLord = c.bought, problem = c.problem }
    end
    local pl = player()
    if pl then
        out.favour, out.silver, out.influence, out.yourClaims = favourOf(pl), silverOf(pl), influenceOf(pl), claimCount(pl)
        for i, c in ipairs(claimsOnPlayer(pl)) do
            out.claimsOnYou[i] = { claim = i, lord = hex(c.lordAddr), region = hex(c.regionAddr), daysLeft = c.daysLeft, blocked = c.blocked, score = c.score }
        end
    end
    local total, lords = 0, 0
    local okb, b = pcall(bought)
    if okb then for _, k in pairs(b) do total = total + int(k); lords = lords + 1 end end
    out.buyOffs = { total = total, lords = lords, price = int(setting("PRICE", 100)), priceStep = int(setting("PRICE_STEP", 50)) }
    -- the "By the sword" button: from what the last look left (one path lookup, no other read of the game)
    out.sword = { on = W.off == false, buttonMade = lookup(W.btn) ~= nil, where = W.place or "nowhere yet", viewOpen = W.open == true,
        region = hex(W.region), shown = W.shown == true, ready = W.ready == true, mostMenThere = W.men, menNeeded = W.need,
        clicks = W.clicks or 0, last = W.last or "none", made = W.made or 0, attached = W.attached or 0,
        enabledByMod = W.enabled or 0, rested = W.rested == true or nil, error = W.error or "none",
        onTheSecondLine = W.onLine == true, secondLineWhyNot = W.lineWhy, tooltip = W.tipHow or "not set yet" }
    out.proven = { tip_card = PROVEN.tip_card }
    return out
end

local STEPS = {
    { "refute_favour", "GAME CALL (go): for { claim = n } of claims_status().claimsOnYou (default 1). The default since 2026-12-13 (REFUTE_BY_WITHDRAW = true): lord:withdrawAllClaimsAndChallengesTowards(player), because refuteClaim cannot be called from Lua with a claims entry (seen in play: the loader refuses it). The older paths, each of which fails the same way until the loader changes, stay reachable with on = \"claimant\", \"player\" or \"lord\": lord:refuteClaim(<his own claims entry>, false) while it is true (the default), player:refuteClaim(<the lord's entry>, true) while it is false. on = \"claimant\" or on = \"player\" names the path for this one call; on = \"lord\": lord:refuteClaim(entry, true), which takes the LORD's favour. Without full the game call alone: no favour of yours is touched by the mod and no redraw is asked for. full = true: as the card's button does it (needs King's Favor; the favour is put right afterwards)" },
    { "who_holds", "reads only (go): for each open claim on your land, which pawn's claims list holds it (every lord's list and your own are read: Region, DaysLeft, blocked, Score; each region's owner), and for each claim card that is up, the same. Settles on which pawn refuteClaim has to be called" },
    { "buy_off", "GAME CALL (go): lord:withdrawAllClaimsAndChallengesTowards(player) for { claim = n }. No silver moves unless full = true: then as the card's button does it (only if the treasury can pay; the silver moves once the claim is gone; the buy-off is counted)" },
    { "lay_claim", "GAME CALL (go): player:layClaim(region, false, false) on the region where your strongest rallied squad stands (not yours, not claimed by you). The setting MARCH_CLAIM is not needed" },
    { "sword_look", "reads only (no go needed): the region view (found, visible), the region picked on it (address, whose it is, your claim on it), the game's own boxes and claim buttons, your rallied squads there, and whether the By the sword button would show and be ready" },
    { "sword_button", "(go) make the By the sword button and hang it in its box on the region view, nothing else: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then claimOptions_HB:AddChildToHorizontalBox(button). No label, no tooltip; the next look dresses it when it is due (not while MARCH_CLAIM is off)" },
    { "tip_once", "NEW KIND OF GAME CALL (go): the By the sword button gets a tooltip that is one of the game's own cards: WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc), the card's header and text set, then Button_35:SetToolTip(card), once. Needs the button on show (the region view open on another lord's region). Proves: tip_card. To see: rest the mouse on By the sword: the card comes up beside the cursor with the button's words" },
    { "tip_undo", "(go) puts the plain-text tooltip back on the By the sword button (SetToolTipText, as before): no card comes up any more. The card itself stays in memory, unused, until the game is closed" },
    { "retry", "(go) let the card's buttons and the By the sword button try a failed game call, and a failed making of the button, again in this run (no game call)" },
}
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step == "retry" then
        if args.go ~= true then return { ok = true, would = "forget the failed game calls of this run", broken = S.broken } end
        S.broken, S.tips = {}, {}
        local W = S.sword
        W.failed, W.failures, W.fails, W.rested, W.tip, W.error = {}, 0, {}, nil, nil, nil
        return { ok = true, broken = S.broken }
    end
    if step == "sword_look" then return swordRead() end
    if step == "tip_once" or step == "tip_undo" then
        local W = S.sword
        local w = lookup(W.btn)
        local b = w and part(w, "Button_35") or nil
        local words = W.tip
        if step == "tip_once" then
            if args.go ~= true then
                return { ok = true, proven = PROVEN.tip_card, buttonMade = b ~= nil, shown = W.shown == true, words = words,
                    would = "WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc); HeaderTextBlock:SetText(\"By the sword\") and descr_RichTxt:SetText(the button's words); Button_35:SetToolTip(card) on the By the sword button",
                    note = "add go = true to do it; the region view must be open on another lord's region, with By the sword on show" }
            end
            if not (b and W.shown and words) then return { ok = false, error = "By the sword is not on show: open the map, click a region of another lord, and try again" } end
            note("step tip_once: about to hang a tooltip card on the By the sword button")
            local ok, how, whyNot = pcall(tipOn, b, "sword", T("By the sword"), words, true)
            if not (ok and how == "card") then return { ok = false, error = ok and tostring(whyNot) or tostring(how) } end
            W.tipHow, W.tipCard, W.tipTrial = "card", PROVEN.tip_card, true
            local out = { ok = true, did = "SetToolTip(card)", card = S.tipCards.sword and S.tipCards.sword.card, on = W.btn, words = words }
            pcall(function() out.readBack = valid(b.ToolTipWidget) end)
            out.note = "rest the mouse on By the sword: does the game's tooltip card come up beside the cursor within a second, headed \"By the sword\", with the words under it? Does it go when the mouse leaves, and does the button still take its click? tip_undo puts the plain text back. Only after a yes: PROVEN.tip_card = true in the plugin's file"
            return out
        end
        if args.go ~= true then
            return { ok = true, cardOnTheButton = W.tipHow == "card", would = "Button_35:SetToolTipText(the button's words): the plain-text tooltip in the card's place", note = "add go = true to do it" }
        end
        if not (b and words) then S.tipCards.sword, W.tipHow, W.tipTrial = nil, nil, nil; return { ok = true, note = "the button is not there: nothing to put back" } end
        local ok, e = pcall(function() b:SetToolTipText(FText(words)) end)
        S.tipCards.sword, W.tipTrial = nil, nil
        W.tipHow = "text"
        return { ok = ok, error = (not ok) and tostring(e) or nil, did = "SetToolTipText(the button's words)", note = "rest the mouse on By the sword: no card may come up now" }
    end
    if step == "who_holds" then
        if args.go ~= true then
            return { ok = true, would = "read every lord's claims list and your own (each entry's Region, DaysLeft, blocked, Score), each such region's owner and the lords' names, and list for each open claim on your land which pawn's list holds it. Reads this plugin already makes at every look; no game function is called",
                why = "by the code reading refuteClaim removes a claim only from the list of the pawn it is called on: this shows which pawn that has to be",
                pathSet = refuteHow(nil), note = "add go = true to read" }
        end
        return whoHolds()
    end
    if step == "sword_button" then
        local W = S.sword
        local ov = swordOverlay(nil)
        if not ov then return { ok = false, error = "the region view was not found (MainUICPP_C." .. SWORD.OVERLAY_FIELD .. ")" } end
        local kind = SWORD.PLACES[SWORD.PLACE]
        local add = SWORD.PLACE .. ":" .. (kind == "HorizontalBox" and "AddChildToHorizontalBox" or "AddChild") .. "(button)"
        if args.go ~= true then
            local have = lookup(W.btn) ~= nil
            return { ok = true, viewUp = viewUp(ov), buttonMade = have,
                would = have and ("no new button (one is made); " .. add .. " only if it hangs nowhere")
                    or ("WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then " .. add),
                note = "add go = true to do it" }
        end
        local before = W.made or 0
        local w, why = swordButton(ov, true)
        if not w then swordFail("button", why); return { ok = false, error = why, failures = W.failures } end
        W.again = nil                                    -- nothing else: the frame's watch is not asked to dress it
        local out = { ok = true, button = W.btn, place = W.place, newlyMade = (W.made or 0) > before, made = W.made or 0,
            attached = W.attached or 0, viewUp = viewUp(ov) }
        pcall(function() local p = w:GetParent(); out.parent = valid(p) and pathOf(p) or "none" end)
        return out
    end
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    if step == "lay_claim" then
        local best, squads, need = marchTarget(pl)
        if not best then return { ok = false, error = NO_TARGET, menNeeded = need, squads = squads } end
        if args.go ~= true then
            return { ok = true, would = "player:layClaim(region " .. hex(best.regionAddr) .. ", false, false)", squad = best.squad, men = best.men,
                squads = squads, note = "add go = true to call it" }
        end
        local ok, what = gameLayClaim(pl, best.region)
        return { ok = ok == true, squad = best.squad, men = best.men, result = what }
    end
    if step ~= "refute_favour" and step ~= "buy_off" then return { ok = false, error = "no step " .. tostring(step) } end
    local list = claimsOnPlayer(pl)
    local c = list[math.max(1, int(args.claim or 1))]
    if not c then return { ok = false, error = "no such claim: other lords hold " .. #list .. " claim(s) on your regions (claims_status lists them)" } end
    c.pl = pl
    local target = { lord = hex(c.lordAddr), region = hex(c.regionAddr), daysLeft = c.daysLeft, blocked = c.blocked, score = c.score }
    local ok, what
    if step == "refute_favour" then
        -- which path: the one named for this call, else the one the constant names (full: always the constant's)
        local how = refuteHow(args.full ~= true and (args.on == "lord" and "lord_favour" or args.on) or nil)
        if args.go ~= true then
            return { ok = true, would = how == "withdraw" and "lord:withdrawAllClaimsAndChallengesTowards(player)"
                    or ((how == "player" and "player" or "lord") .. ":refuteClaim(lord.claims[" .. c.index .. "], " .. tostring(how ~= "claimant") .. ")"),
                path = how, pathMeans = REFUTE_PATHS[how], claim = target,
                favour = favourOf(pl), full = args.full == true, note = "add go = true to call it" }
        end
        if args.full == true then ok, what = doRefute(c) else ok, what = gameRefute(pl, c.lord, c.regionAddr, how) end
        return { ok = ok == true, claim = target, result = what }
    end
    if args.go ~= true then
        return { ok = true, would = "lord:withdrawAllClaimsAndChallengesTowards(player)", claim = target, price = priceFor(lordKey(c.lord)),
            silver = silverOf(pl), lordClaims = claimCount(c.lord), full = args.full == true, note = "add go = true to call it" }
    end
    if args.full == true then ok, what = doBuyOff(c) else ok, what = gameWithdraw(c.lord, pl, c.regionAddr) end
    return { ok = ok == true, claim = target, result = what }
end

-- claims_march { }: press a claim, without Influence or King's Favor, on the region where the army stands (the
-- strongest rallied squad in a region that is not the player's; the button on the region view takes the region
-- picked there instead). { dry = true } only says what it would do. Refused while the setting MARCH_CLAIM is off.
local function cmdMarch(args)
    args = type(args) == "table" and args or {}
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local best, squads, need = marchTarget(pl)
    local out = { ok = false, menNeeded = need, squads = squads }
    if not best then out.error = NO_TARGET; return out end
    out.squad, out.men, out.region = best.squad, best.men, hex(best.regionAddr)
    if setting("MARCH_CLAIM", true) == false then
        out.error = "switched off (the setting MARCH_CLAIM); claims_step { step = \"lay_claim\" } tests the game call alone"
        return out
    end
    if args.dry == true then out.ok = true; out.would = "player:layClaim(region " .. out.region .. ", false, false)"; return out end
    local ok, what = gameLayClaim(pl, best.region)
    out.ok, out.result = ok == true, what
    return out
end

return {
    name = "claims",
    title = "Claims",
    version = "0.2.0",
    api = "1",
    about = "Answer another lord's claim with King's Favor or silver, and claim a region yourself by the sword where your rallied squad stands.",
    author = "Domesday",

    settings = {
        WIRE_BUTTONS = { type = "bool", default = true, text = "On the card for another lord's claim, the King's Favor button refutes the claim and the coins button pays the claimant to withdraw it. Off: both buttons do nothing, as in the game." },
        PRICE = { type = "number", default = 100, min = 0, max = 1000, text = "Silver from your treasury that the coins button pays a lord to withdraw every claim and challenge against you." },
        PRICE_STEP = { type = "number", default = 50, min = 0, max = 500, text = "Silver added to that price for every time you have already paid the same lord in this game." },
        MARCH_CLAIM = { type = "bool", default = true, text = "Show the By the sword button on the region panel on the map (the panel of a region you have clicked there). It presses a claim on that region without spending Influence or King's Favor, if one of your rallied squads stands in the region. Off: no such button." },
        MARCH_MEN = { type = "number", default = 12, min = 1, max = 200, text = "Men one rallied squad needs in a region before By the sword can press a claim on it." },
    },

    start = function(api)
        API = api
        S.cards, S.tips, S.pressed, S.broken = {}, {}, {}, {}
        -- the By the sword button: what is remembered of the game's widgets (ovPath, btn, place) stays, so that a
        -- restart never makes a second button; what the last run saw and counted against it goes
        local W = S.sword
        W.off, W.open, W.region, W.confirm, W.shown, W.ready, W.pressed, W.again = nil, false, nil, false, false, false, nil, nil
        W.failed, W.fails, W.failures, W.rested, W.tip, W.error = {}, {}, 0, nil, nil, nil
        W.tipHow, W.tipCard, W.tipTrial, W.onLine, W.lineWhy, W.rowDown = nil, nil, nil, nil, nil, nil
        if type(Bridge.G[SWORD.LINE_KEY]) == "table" then Bridge.G[SWORD.LINE_KEY].broken = nil end   -- (the second line may be tried again)
        api.every(3, tick, "tick")
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        api.command("march", cmdMarch)
        -- the buttons are asked whether they are pressed from the frame service (as the hunting camp's button is)
        local Dm = Bridge.Domesday
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, frame); S.frame, S.frameOn = "watching", true
        else S.frame, S.frameOn = "no frame service: clicks on the card and on By the sword cannot be seen", false end
    end,

    -- switched off, a setting changed, or the file changed: this plugin's words leave the card's buttons (the next
    -- start puts them back within 3 seconds while a card is up), and the By the sword button goes out of sight (the
    -- next start's look shows it again when it is due)
    stop = function(api)
        pcall(undress)
        pcall(swordHide)
        S.sword.off = nil
        S.cards, S.tips, S.pressed = {}, {}, {}
        if API == api then API = nil end
    end,

    -- a save was loaded: the store holds that save's buy-offs now; the cards of the old game are gone, and so is
    -- what the By the sword button knew of the old game's regions (the next look reads the view afresh)
    reloaded = function(api)
        S.cards, S.tips, S.pressed, S.broken = {}, {}, {}, {}
        local W = S.sword
        W.failed, W.region, W.pressed, W.tip, W.again = {}, nil, nil, nil, nil
    end,
}
