-- A fair fight: a built-in Domesday plugin (the user, 2026-12-12: the other lord "has three or four times as many
-- [troops] as me". Read in their game that evening: Hildebolt held 3 of 7 regions, and his whole army, 594 men and
-- an hour later 900, was hired companies; the player had 7 silver. The user, 2026-12-13: "Seek to make AI player
-- fair.. AI should play on equal footing to player": ONE rule book for every lord's whole army, the rules and the
-- numbers the player's own army lives under in the provisions plugin. That is lever 4 since 0.2.0.)
--
-- What the game does: a lord's army may be all hired companies (engine.hiredMercs: company id -> the company, with
-- its cost in silver a month; a company is some squads of squadType 2 that carry its companyID, and a squad's
-- ownerPawn is the lord who hired it). The game takes silver from a lord who hires, but far less than from the
-- player (about 166 silver for three companies, where one costs the player 250), and he hires whenever he has
-- some. Nothing ties what he keeps to what his lands earn or feed. In a fight every soldier is an ASMUnit with att,
-- def and block of his own (ManorLords.hpp), whatever his squad.
--
-- CORRECTED 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
-- C_lords_and_war.md section 1; untested in play). Statements above and below that are wrong or half right:
--   * "far less than from the player (about 166 silver for three companies, where one costs the player 250)": that
--     compared different companies. The game has ONE price function for every lord and it gives the company's cost
--     unchanged; the hire takes exactly that from the lord's silver. No lord gets a cheaper hire.
--   * "Nothing ties what he keeps to what his lands earn": wrong for every lord WITHOUT the trait off_map_lord.
--     The game itself makes him pay each company every 30 days (a pay quest: silver below the price fails it,
--     "mercenary_company_unpaid"), and a company he cannot pay breaks: its squads flee and are disbanded, and the
--     company is dismissed with its last squad. His silver is real income (land tax and trade tax, through the
--     same routine as the player's). So for a village lord lever 3 (the purse, the clamp, "unpaid", the sending
--     home) is a second book beside a true one.
--   * Only the baron is let off (the trait off_map_lord; which pawns carry it is data and was not read): he pays 1
--     silver a month for any company whatever its cost, at each month's start his silver below 0 is set to 0, and
--     he is given 10, 30 or 50 silver (and 10, 25 or 100 Influence) by the game set-up's AI aggressiveness. That
--     is the true inequality: numbers inside the program, out of Lua's reach (the list of wishes,
--     research\feature_requests_from_descriptions_2026-12-13.md). For him alone this file's book is the right tool.
--   * "he hires whenever he has some": he hires only under a threat (he holds a claim, a lord is his enemy, bandits
--     stand against his region, an enemy is near) and stops when his strength leads the enemy's by 1.0; an army he
--     has no use for he dismisses himself, one thing a pass: a militia squad first, else a whole company, else the
--     retinue.
--   * Lever 1 meets a rule of the game's own that works AGAINST the outnumbered side: every squad's morale carries a
--     term for the strength of its owner's squads against the enemy's (times 0.15, kept within -0.75 and +0.75;
--     two to one against is about -0.30), and a squad at 0.01 morale breaks. Nothing in it touches attack, defence
--     or block. So the game makes the outnumbered side break sooner, and this lever makes it hit harder.
--   * BARON_OWN_PRICE: the row's cost is charged once at the hire; monthly he pays 1. The lever can raise that one
--     charge, not his monthly pay. Kept as it is, off, with its manual step.
--   * Sending a company home squad by squad (homeTick with HOME_CALLS; starveTick for one starving squad): the game
--     never ends a company that way. Its own doors end the whole company at once (the dismissal by company number;
--     the Disband skill on ONE squad of a hired company is routed to it). A squad-by-squad disband leaves the
--     company's record in the hired list, and its full pay, while any squad is left. That code is unchanged here.
--   Left as they are until the owner decides: what the levers do, every number, every switch.
--
-- TRIMMED TO THE BARON, 0.4.0 (2026-12-13; the owner decided: "trim Fair fight to the baron, and make him pay
-- through the native helper"). What follows from the correction above, and where it stands in this file:
--   * WHO THE BARON IS: one function, EQUAL.isBaron. Before 0.4.0 this file never told the baron from a village
--     lord: every lord with regions or companies got a purse. Now: by the game's own mark, the trait off_map_lord
--     in his pawn's list of traits, once EQUAL.TRAITS_PROVEN is true (the manual step "traits" reads it; the
--     diplomacy and companies plugins make the same read in play already); until then, and whenever that read
--     fails, by his name (lordsName contains "Hildebolt": the test the game's own hire step uses for him).
--   * VILLAGE LORDS: the purse, the treasury clamp, "unpaid" and the sending home no longer apply to them
--     (EQUAL.purseFor): the game already makes them pay. EQUAL.VILLAGE_LORDS_TOO = true brings the old behaviour
--     back. Their records of earlier versions stay in the store and are shown (the step "look"), not charged.
--     The manual step "month_watch" is the proof that the game does it: each lord's silver and companies now, and
--     again 31 game days later.
--   * THE BARON: this file's own book as before (the purse, the clamp, unpaid, the steps baron_price, coming,
--     raise). NEW, PREFERRED WHERE IT IS READY: the framework's native service changes the game's own numbers for
--     him (what he pays a month for a company, what he is given a month): native\data\baron_26185246.lua, the
--     settings under "The baron pays for his army" (off by default), EQUAL.nativeTick. While the monthly sum is
--     applied through the service, this file's book stands aside for him (the game charges him in real silver);
--     when the service is not there, is switched off or refuses, the book stands in. Everything asked of the
--     service is undone when the plugin stops.
--   * SENDING A COMPANY HOME: 0.4.0 stopped the squad-by-squad way on the reading alone; 0.5.0 (2026-12-13, the
--     user's word) has it in force again (EQUAL.SQUAD_BY_SQUAD = true), because it was watched in play on
--     2026-12-12. The game's own way is the Disband skill on ONE squad, which dismisses the whole company and
--     closes its record. On another lord's hired squad that call is a NEW TARGET for us: the manual step
--     "dismiss_company", and EQUAL.DISMISS_PROVEN = false until it has passed; then it takes over (EQUAL.hiredVia).
--     Militia and retinue are as before (OWN_HOME_PROVEN).
--   What is NOT redundant and stays for every lord: lever 1 (outnumbered), lever 2 (the buy-off), lever 4 (food).
--
-- What this does (each lever with its own setting):
--   1. OUTNUMBERED. When a battle of the player's begins (the battle watch, domesday_watch.lua), the living men on
--      both sides are counted once: the player's rallied squads in the fight's region, and the squads they fight
--      plus every squad of the same foe standing in that region. From 3 enemies to the player's 2 on, every
--      soldier of the player's in the fight gets ODDS_STEP (15%) more attack, defence and block for each whole
--      multiple the enemy has more (2 to 1: +15%, 3 to 1: +30%), at most OUTNUMBERED_MAX. Fixed for the battle,
--      taken off when it ends, when the plugin stops and after a load.
--   2. BUY_OFF. One button on the game's region view, beside the game's own claim buttons and after the claims
--      plugin's "By the sword": "Buy off his hired men". On a region of another lord it pays that lord's strongest
--      company that does not hold back yet (its monthly price times PRICE_FACTOR, less for a company that thinks
--      well of the player; in silver, or in Influence when the treasury cannot cover it), and that company holds
--      back for BOUGHT_DAYS: in a battle of the player's its men fight with HOLD_BACK percent less attack, defence
--      and block. The button's tooltip is the whole account: the price, the lord's coin, his companies, his men's
--      food, the odds. No popup, no letter, no message.
--   3. HONEST_COIN. (0.6.0, 2026-12-14: as shipped the baron EARNS WHAT THE PLAYER EARNS a month, at least
--      INCOME_FLOOR: see incomeOf. The rule by regions described next holds with INCOME_AS_YOURS off.)
--      Each other lord has a purse kept by the mod, per save: INCOME_PER_REGION silver a month for
--      each region he holds. He pays what the PLAYER would pay: a company's price is its own cost in the game's
--      list of hired companies, or PRICE_PER_MAN for each living man where the game gives none. At first sight of
--      a lord (purse: START_MONTHS of income), when a new company of his appears, and at each month's start his
--      companies are paid from the purse, the strongest first. One the purse cannot pay is unpaid.
--      CLAMP_TREASURY: at every look his silver in the game is brought down to the purse when it is above it
--      (changeSilver(-n) on a lord: proven 2026-12-12 21:29), so that he hires the companies ON OFFER only with coin
--      he earned (by the game's code, read 2026-12-13 and untested, he skips an offer he cannot pay).
--      WHAT THE CLAMP CANNOT STOP (0.3.0, 2026-12-13; "equal footing" below): the baron's own two armies, rows of
--      the company table that are never on offer. For a lord who stands in a challenge the game hires them with NO
--      test of his silver, 5 and 7 squads at 90 silver a month. Such a company is then booked against the purse
--      like any other, at the cost it carries, and is unpaid, holds back and is sent home if the purse cannot pay
--      it: after the fact. BARON_OWN_PRICE (off by default; its write was watched in play on 2026-12-13) prices those two rows as the player's
--      own squads are priced (by the reading of 2026-12-13 the row's cost is charged once at the hire; monthly he
--      pays 1: so in the game's books it raises the first charge only; on this file's book it is the monthly price); the status says what is coming where the step "coming" has read the challenges.
--   4. FEED_HIS_ARMY: every other lord's army eats by the PLAYER's rules (0.2.0). Once a game day every squad of
--      another lord that is CALLED TO ARMS (FSquad.rallyingStatus == 2) or HIRED (squadType 2: always in the field)
--      needs ceil(men / menPerFood) food, at least 1. His own militia and retinue stood down eat nothing here, as
--      the player's do not. The numbers (menPerFood, hungryDays, hungryMalus, starveDays, whether a starving squad
--      goes home) are asked of the provisions plugin every day (its service "provisions.rules"); when that plugin
--      is not running they are its own defaults (K.RULES: 20, 2, 25, 5, true). There is NO second set of numbers
--      for the other lords.
--      Where his food comes from. A region of his WITH people is a real village: its real stores count (the edible
--      goods provisions counts, region:getStockOfGood(item, false, false)). While TAKE_HIS_FOOD is false the day is
--      only reckoned against them; when it is true the rations are taken out (region:consumeGood with a finished
--      granary or storehouse of HIS in that region; no such store: reckoned only). A region of his WITHOUT people
--      gives FOOD_PER_EMPTY_REGION food a day (the one number the mod made up); what is not eaten of that on the
--      day is gone. His squads are fed in this order: his own first, then his hired companies, the dearest last.
--      A squad's day is eaten whole or not at all. Not fed: a hungry day; one fed day clears them. After hungryDays
--      in a row the squad's men fight hungryMalus percent worse in a battle of the player's (the source "hungry"
--      below); after starveDays it goes home: a hired squad through the proven disbanding (starveTick: one call a
--      look, never in a battle, never a squad engaged or fleeing), an OWN squad of his only once OWN_HOME_PROVEN is
--      true (the step "own_home"); until then a starving own squad only keeps its malus. Unlike the player's
--      squads, another lord's have no pack and no carriers: wherever they stand they eat from his stores and land.
--   An unpaid company holds back by UNPAID_HOLD_BACK percent, and (SEND_HOME_UNPAID, with SEND_HOME_PROVEN) it is
--   sent home through the game's own disbanding of one of its squads. (0.1.0's "a company the land does not feed
--   leaves at once" and its MEN_FED_PER_REGION are gone: hunger now comes in the player's own stages.)
--   5. MILITIA_SQUADS: ONE limit of militia squads for every lord (written at the desk 2026-12-13; NOTHING OF IT HAS
--      RUN IN THE GAME: MIL.PROVEN, three switches, all false, and the setting is hidden until all three are true).
--      The limit is one whole number on each lord's pawn, PawnCPP.maxNumOfMilitiaToSpawn. The player's army panel
--      asks pawn:canAddNewMilitiaSquad() before it offers a new squad; an AI lord's own militia step reads the same
--      number straight off his pawn and stops when he has that many (read from the game's decompiled program,
--      untested in play: knowledge\game\ai-lord-army-step-recruit-and-dismiss.md). So one rule for all CAN be made
--      by writing that number, and the game makes none: its own number is fixed (6 for the player by another mod's
--      notes; what a lord's pawn holds is what the step "look_limits" shows).
--      What it does once proven: the setting's number (3 to 12; 6 = the game's own, and then nothing is read or
--      written) is written on the player's pawn and on every other lord's by ONE function (MIL.hold), found again
--      at every look by one whole-number read a pawn and written again only where the number is no longer the one
--      written (a loaded game has new pawns). What the game had is remembered with the save and put back when the
--      setting returns to 6 or the plugin stops, only where the pawn still holds what this file wrote. No hook: the
--      mod that does this for the player alone writes inside a hook on the game's own question; here the look does it.
--      WHAT THE NUMBER DOES NOT DO: it bounds squads, not men. A squad is filled from the men of the village (up to
--      36), a lord's AI wants about one squad for every 18 families and needs weapons in stock from its second
--      squad on, and a squad called to arms eats (provisions for the player, lever 4 here for a lord: the same
--      numbers). Militia costs no silver on either side. So a bigger limit lets a big village field more squads and
--      feed more mouths; it gives a small village nothing.
--   6. FIELD_RULE: THE SIDE THAT HOLDS THE FIELD WINS A BATTLE FOR A REGION (0.7.0, 2026-12-14; the user: "why am I
--      losing if there are no enmemies to be seen?", "if he never shows up.. I should win...", "this time he did show
--      up and I beat hgim down but somehow it still shows I'm Losing"). What the game does (read from its program,
--      and it fitted the user's game twice): only a circle of 200 m round the battlefield counts; the record's status
--      is kept from the challenger's side (0 Winning, 1 Losing, 2 Combat, 3 Paused); when DaysLeft runs out with
--      status 0, which is also the status when NOBODY is in the circle, the challenger keeps or gets the region. So
--      a lord who never comes, or whose army was beaten outside the circle, still wins.
--      The rule, the same for both sides (EQUAL.fieldDay, on the bus event day.begin): for every entry of
--      engine.challenges, a side's men in the field are the living men of its squads that stand in the contested
--      region, are called to arms or hired, and are not fleeing. A day on which the game has the battle in Combat, or
--      a squad of either side is engaged in the region, is not counted and resets nothing. The side that alone has
--      men there holds the field for the day; both or neither: the count starts anew. The holder wins after
--      FIELD_HOLD_DAYS days in a row, once FIELD_GRACE_DAYS have passed since the challenge was first seen, or at
--      once when the other side was seen with men there earlier (its army came and is gone). NEVER when the loser
--      is the human player and the region is the player's last (the game's defeat routine would end the game).
--      The count is kept per save (the book's field) and written to the plugin's log once per change; no popup, no
--      letter, no message. The battle is ended by the game's own day step (EQUAL.fieldEnd): see the writes below.
--
-- Bridge.soldierMod(unit, source, mods) -> true / false: the ONE applier for soldiers that are NOT retainers, set
-- while this plugin runs (nil when stopped). mods = { att = f, def = f, block = f } as fractions (0.15 = +15%,
-- -0.3 = -30%), nil takes the source off; false = refused (no soldier, or a retainer: he goes through
-- Bridge.setStatMod). Keyed by the unit's full name and the source ("outnumbered", "holds_back" and, on other
-- lords' men, "hungry" are this file's; the provisions plugin registers a "hungry" of its own on the player's men,
-- and this file takes off only the ones it set itself: S.hungryMen);
-- summed per stat, kept within -0.9 .. +1.0, written every 3 seconds ONLY while a battle of the player's is on and
-- put back when it ends; an entry stays until its source is taken off or the unit is gone. LIVE_WRITES false: no write.
-- A RETAINER of another lord's goes through Bridge.setStatMod, not through this applier: the core lists every
-- region's retinue squad, other lords' too (commands.lua retinueUnits), and writes those men's stats itself every
-- 3 seconds; two appliers on one man would undo each other.
--
-- How: one look every 3 seconds. With no battle on, nothing due and the region view closed it reads one Lua flag of
-- the watch, each other lord's silver (his pawn found again by its path: one number a lord), one path and one
-- visibility, as the claims plugin does. Soldiers are read only while a battle of the player's is on. The heavy
-- read (every person's squad number, once: the companies plugin's scanCompanySquads) is made at a battle's start,
-- at the plugin's start and after a load, at a month's start, when a lord's silver fell or the game's list of hired
-- companies shows one not yet seen (a hire; at most every HIRE_CHECK_S seconds, never during a battle), and when
-- the region view opens on another lord's region (kept for ROSTER_S seconds). Nothing is kept across looks but paths, ids and numbers.
-- The armies' food is reckoned on the bus event day.begin, not in the look (at most K.CATCH_UP_DAYS missed days are
-- made up): it uses the survey when that is no older than K.DAY_SURVEY_S seconds, and reads per squad of another
-- lord a handful of fields (its men are counted man by man only when the squad's list changed, it fought, or
-- K.RECOUNT_DAYS passed), per region of his one call, and per peopled region of a lord with men who eat the
-- stocks of the edible goods. The look only puts the hungry malus on and off while a battle of the player's is on
-- and, when a squad is starving, sends at most one home (plain Lua checks when nobody is).
--
-- Reads, all of kinds proven in play (named where they stand): PlayerSquadUIOrder, IsValidSquad, GetSquad and a
-- squad's fields (claims, domesday_watch, companies); every person's assignedSquadID and dead (companies);
-- engine.hiredMercs:ForEach for a company's id and cost (companies' readHired, WITHOUT its Name: that is a string
-- inside a container entry); regions' ownerPawn (companies, chronicle); a lord's silver, influence, lordsName
-- (claims, diplomacy); the region view and its button, by the claims plugin's recipe of 2026-12-12 21:01.
-- For the armies' food, provisions' reads with another lord in the player's place: a squad's rallyingStatus; a
-- region's getNumTotalPopulation and getStockOfGood (measured on other lords' regions 2026-12-13); buildings'
-- Data.bType, Data.constructed, ownerPawn and Region (only when food is to be taken).
-- A company's name is never read from the game here: its key is taken from the companies plugin's own records
-- (plain Lua, Bridge.G.companies.data) and looked up in the game's text table as that plugin does (COMPANY_NAMES).
--
-- Writes of proven kinds: changeSilver on the player's and on a lord's pawn (diplomacy; negative on a lord proven
-- 2026-12-12 21:29), pawn.influence = n on the player's pawn (events), the button's widgets (claims),
-- Bridge.setStatMod for the player's RETAINERS (the core applies it; this file never writes a retainer's stats).
-- NEW FOR THE MOD, each behind its own step of fair_fight_step and all of them idle while LIVE_WRITES is false:
--   * att / def / block written on soldiers that are NOT retainers: the player's militia and hired men (applyOne,
--     step "bonus") and the men of another lord's company (step "malus"). The core's technique for retainers
--     (commands.lua applyBonus): remember what was written per man, tell from it whether the game has set the
--     value anew, never stack, put the game's value back when the reason ends.
--   * disbanding one squad of another lord's unpaid company (gameSendHome: the step "send_home"; from the look
--     only while LIVE_WRITES, SEND_HOME_PROVEN and the setting SEND_HOME_UNPAID are all true). PROVEN on hired
--     squads 2026-12-12 (lord:disbandSquad({ Value = id }): the squad is invalid about 3 s later; one call, one
--     squad). 0.2.0 uses the same call on a STARVING hired squad (starveTick).
--   * PROVEN CALLS ON NEW TARGETS (0.2.0), each behind its own step and its own constant:
--       - region:consumeGood(item, n, store, false, true, false) on ANOTHER lord's region with a store of his
--         (takeFood from takeHis: the step "take_food"; from the day's reckoning only while LIVE_WRITES and
--         TAKE_HIS_FOOD are both true);
--       - lord:disbandSquad({ Value = id }) on another lord's OWN squad (militia, retinue), or, as the step's
--         other way, SquadComponent:SetSkillActive({ Value = id }, 0, true, false), proven on the player's own
--         retinue only (gameSendHome: the step "own_home"; from the look only while OWN_HOME_PROVEN is true);
--       - the hungry malus on another lord's MILITIA men (applyOne: the write proven on the player's militia
--         and on hired men) and on his RETAINERS (Bridge.setStatMod: the core writes it, as for any retainer).
--   * NEVER RUN (0.3.0), each one manual step, see "equal footing":
--       - an Int written on a row of the company table (cost on the baron's two rows: EQUAL.priceWrite, the step
--         "baron_price"; from the look only while LIVE_WRITES, EQUAL.PRICE_PROVEN and the setting BARON_OWN_PRICE
--         are all true). The same kind of write is proven on other tables (the weather plugin's spoilage rate, a
--         unit row's maxSize), not on this one, and what the baron is then charged has not been watched;
--       - engine.challenges read entry by entry (EQUAL.readChallenges, the step "coming"; once a game day only
--         while EQUAL.COMING_PROVEN is true). 0.7.0: IT RAN CLEAN IN PLAY on 2026-12-14 15:58, so it is read every
--         game day now, for what is coming and for the field rule;
--       - engine:spawnCompleteUnit and lord:addMilitiaSquad for another lord (the step "raise"): SHUT behind
--         EQUAL.RAISE_OPEN and never called from the look.
--   * ENDING A BATTLE FOR A REGION (0.7.0, EQUAL.fieldEnd; the step "field_once", and the day's look while
--     LIVE_WRITES, EQUAL.FIELD_PROVEN and the setting FIELD_RULE are all true). In ONE Lua run: one number on the
--     battle's own entry of engine.challenges (status, read back through a fresh element of the list), one number
--     on every other entry (the day the call brings is cancelled), DaysLeft = 0 on the battle's entry (read back),
--     then at once engine:updateChallengeDay(), the game's own day step, which finalises the entry by its status,
--     hands the region over, removes the record and makes peace. SEEN IN PLAY ONCE, by hand, on 2026-12-14 18:31
--     (see EQUAL.FIELD_PROVEN for what was seen and what was not).
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups, letters, the player's log, FStrings inside list or
-- map entries, the region view's own functions, hireMercs, finalizeChallenge, updateChallengeStatus (those two take
-- a record by reference: unsafe from Lua here; and no Lua table is ever handed over as a record). Nothing that makes
-- soldiers is ever called from the look
-- or while its switch is shut (the steps "hire" and "raise" are both shut; "hire" is on the never-call list).

-- ---------------------------------------------------------------- the switches at the top
local LIVE_WRITES = true        -- false: everything is read, kept and shown, the button works as a button, but no
                                -- soldier's stat is written, no lord's treasury is clamped, nothing leaves the player
                                -- and no company is sent home. The steps of fair_fight_step still do their one write.
local SEND_HOME_PROVEN = true   -- true once the step "send_home" has passed in the live game: only then (and with
                                -- LIVE_WRITES and the setting SEND_HOME_UNPAID) are companies sent home by the look.
                                -- (0.4.0: it passed for ONE squad through lord:disbandSquad. A hired company goes from
                                -- the look only by EQUAL.hiredVia now: see EQUAL.DISMISS_PROVEN and EQUAL.SQUAD_BY_SQUAD)
local SEND_HOME_VIA = "pawn"    -- the game call that sends ONE squad home: "pawn" = lord:disbandSquad({ Value = id })
                                -- on the lord who hired it; "component" = SquadComponent:RequestDisbandSquad({ Value = id }).
                                -- (0.4.0: the step "send_home", and the look only with EQUAL.SQUAD_BY_SQUAD)
local TAKE_HIS_FOOD = false     -- true: the rations of another lord's army are TAKEN out of his village's stores
                                -- (region:consumeGood on HIS region with a store of HIS: provisions' proven call on a new
                                -- target; first the step "take_food"), with LIVE_WRITES. false: his men's day is only
                                -- reckoned against what his stores hold, and nothing is taken
local OWN_HOME_PROVEN = false   -- true once the step "own_home" has passed in the live game: only then (and with
                                -- LIVE_WRITES and SEND_HOME_PROVEN) does the look send another lord's OWN starving squad
                                -- (militia, retinue) home. false: such a squad only keeps its malus
local OWN_HOME_VIA = "pawn"     -- the call that sends an own squad of another lord's home: "pawn" = lord:disbandSquad(
                                -- { Value = id }) on his pawn; "skill" = SquadComponent:SetSkillActive({ Value = id }, 0,
                                -- true, false), the call that stands the player's own squad down (provisions)
local COMPANY_NAMES = true      -- name a company on the tooltip (from the companies plugin's records and the game's texts)
local START_MONTHS = 2          -- a lord's purse at first sight: this many months of his income
local INCOME_LANDLESS = 0       -- silver a month for a lord who holds no region
local CATCH_UP = 3              -- months of accounting made up at most (a plugin that was off for a while)
local ODDS_FROM = 1.5           -- no help below this many enemies to one of the player's men
local ODDS_STEP = 0.15          -- help for each whole multiple above even: min(max, ODDS_STEP * (odds - 1))
local MOD_MIN, MOD_MAX = -0.9, 1.0   -- what all sources together may take off or add to a soldier's stat
local ROSTER_S = 20             -- the lords' armies are read again after this many seconds while the region view is open
local HIRE_CHECK_S = 30         -- after a sign of a hire the lords' armies are read again, at most this often
local HIRED_LOOK_TICKS = 20     -- every so many looks (a minute) the game's list of hired companies is compared with the one last seen
local HOME_CALLS = 6            -- disband calls tried on one company (one squad each) before it "would not leave"
                                -- (2026-12-13, read from the game's code, untested in play: the game never ends a company
                                -- squad by squad; while any squad is left the company stays in the hired list at full
                                -- pay. See the note at gameSendHome. 0.4.0: used only with EQUAL.SQUAD_BY_SQUAD)
local STATS = { "att", "def", "block" }
local DOMAIN = "fair_fight"
local UNIT, REGION, PAWN = "/Script/ManorLords.SMUnit", "/Script/ManorLords.Region", "/Script/ManorLords.PawnCPP"
local MAIN_UI = "MainUICPP_C"
local NAMES_TABLE = "DT_Translation_MercenaryCompanies.DT_Translation_MercenaryCompanies"
-- ESquadType: 1 militia, 2 mercenaries, 3 retinue, 4 bandits, 7 raiders (0 none, 5 wildlife, 6 merchants are no soldiers)
local ARMED = { [1] = true, [2] = true, [3] = true, [4] = true, [7] = true }
local FLEEING = 3               -- ESquadControl
-- The armies' food (lever 4). The lists are the provisions plugin's own, copied (that plugin's file is never loaded
-- here); the rule numbers are asked of it every day, and RULES is what stands in when it is not running: its defaults.
local K = {
    RULES = { menPerFood = 20, hungryDays = 2, hungryMalus = 25, starveDays = 5, standDown = true },
    -- what people eat (provisions' K.EDIBLE: DT_Items numbers)
    EDIBLE = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 },
    GRANARY = { [80] = true, [68] = true },     -- building numbers of the granaries (provisions, companies, events)
    STOREHOUSE = { [72] = true, [99] = true },  -- and of the storehouses, which serve where there is no granary
    BUILDING = "/Script/ManorLords.SMBuildingMaster",
    SOURCE = "hungry",          -- the malus's name in Bridge.soldierMod's table and in Bridge.setStatMod (provisions' too)
    CATCH_UP_DAYS = 3,          -- missed days of rations made up at most (the plugin was off, or the calendar jumped)
    DAY_SURVEY_S = 300,         -- the day's reckoning uses the survey of the lords' squads while it is no older than this
    RECOUNT_DAYS = 5,           -- a squad whose list of men did not change is counted man by man again after so many days
    STORE_GAP_S = 120,          -- seconds before a region with no store of its lord's is looked through again
    TAKE_FAILS = 3,             -- takes in a row that fell short before the taking rests for this run (reckoned only then)
    STARVE_CALLS = 2,           -- disband calls tried on one starving squad before it "would not go home"
    STARVE_WAIT_S = 9,          -- seconds after a call before the squad is looked at again (the game acts after 3 to 5)
    KIND = { [1] = "militia", [2] = "hired company", [3] = "retinue" },
}
-- Equal footing, 0.3.0 (2026-12-13): the baron's own army, what a challenge will bring, and a company for a lord
-- without hireMercs. One table for its switches, numbers and functions (the functions are filled in further down,
-- under "equal footing"). Its three switches are safety switches like the ones at the top: each is turned only
-- after its own step has passed in the live game with the player watching.
local EQUAL = {
    -- (2026-12-13, save Foothills, day 2151, watched: the step wrote 150 on hildebolts_army and 210 on
    -- hildebolts_army_large where the game held 90; both read back at once and again after 8 s; no error. NOT SEEN
    -- YET: the baron's next own hire carrying the new cost. Until that is seen the setting stays off by default.)
    PRICE_PROVEN = true,    -- true once the step "baron_price" has passed in the live game (the cost written on a
                            -- company table row held, the baron's next own hire was charged it, and it was put back):
                            -- only then, with LIVE_WRITES and the setting BARON_OWN_PRICE, does the look write it by
                            -- itself. The write is the companies plugin's step "row_cost", which has never been run
                            -- (research\companies.md, 5: "Not proven: every step above")
    -- (PASSED IN PLAY 2026-12-14 15:58 to 15:59, the user's game, alive afterwards: the step "coming" with go ran
    -- clean: 1 challenge, Gabelbachau, Hildebolt von Berenreute the challenger, 64 days left, status 0. By hand on the
    -- same entry status, DaysLeft and DaysInBattle read as plain numbers. `contested` gave an error: never read here.
    -- NOT READ IN PLAY YET: the entry's ID, a whole number like the others, which the field rule reads for its key.)
    COMING_PROVEN = true,   -- true once the step "coming" has passed in the live game (engine.challenges read entry by
                            -- entry: a list of records nobody of ours has read before): only then is it read once a
                            -- game day by itself (what is coming, and the field rule's count). false: only the steps read it
    -- ---- 0.7.0 (2026-12-14): the side that holds the field wins a battle for a region (EQUAL.fieldDay, EQUAL.fieldEnd)
    -- (SEEN 2026-12-14 18:31:45, by hand, on the user's word, the user's game: day 2825, 8x speed, ONE entry in
    -- engine.challenges: the player challenged, Hildebolt the challenger and owner of Gabelbachau, status 0, DaysLeft
    -- 51, four squads of the player's in the region, none of his. In one Lua run: c = eng.challenges[1]; c.status = 1
    -- (read back 1 through a fresh eng.challenges[1]); c.DaysLeft = 0 (read back 0); c = nil;
    -- eng:updateChallengeDay(). It returned at once; the list then held 0 entries and the region's ownerPawn was the
    -- player. 35 seconds later the game ran on (day 2829), the region was the player's, the battle notice was gone,
    -- the borders showed the player's colour, 46 plugins without error. The game showed its ordinary "A New Message"
    -- scroll and no battle notice, as the static reading said for status 1.
    -- STILL UNSEEN: the winner being the CHALLENGER (status 0: the game's BATTLE WON / BATTLE LOST notices); MORE THAN
    -- ONE battle in the list (the other entries' DaysLeft + 1, or DaysInBattle - 1 in Combat); a battle ended while
    -- the game is PAUSED; a SAVE AND LOAD afterwards; the entry's ID read as a number.)
    FIELD_PROVEN = true,    -- true: with LIVE_WRITES and the setting FIELD_RULE the day's look ends a battle for the side
                            -- that holds the field, at most one a day. false: the count is kept and written to the
                            -- plugin's log, and NO write and NO call is made by itself (the step "field_once" still
                            -- makes its one by hand)
    ENGINE = "/Script/ManorLords.RTSMultiEngineCPP",
    WINNING = 0,            -- EChallengeStatus::Winning (kept from the challenger's side: challengedBy)
    LOSING = 1,             -- EChallengeStatus::Losing
    COMBAT = 2,             -- EChallengeStatus::Combat
    MERCENARIES = 2,        -- ESquadType::Mercenaries
    RAISE_OPEN = false,     -- the go of the step "raise" (a company for a lord without hireMercs: spawnCompleteUnit,
                            -- addMilitiaSquad). SHUT: both are calls of a new kind for us, every call that makes
                            -- soldiers is suspect here (our hangs share one unit-making routine), and the one author
                            -- who ships them used them only where the lords' AI was switched off and never for a lord
                            -- without a village. Open it for one watched test, never for good, and NEVER from the look
    COMPANIES = "/Game/NotStronghold/Data/DT_MercenaryCompanies.DT_MercenaryCompanies",   -- (the engine's DT_MercenaryCompanies first)
    UNITS = "/Game/NotStronghold/Data/DT_UnitTemplates.DT_UnitTemplates",                 -- (the engine's DT_Units first: one table, two names)
    DATATABLE = "/Script/Engine.DataTable",
    -- The baron's own two rows of the company table as the game 0.8.117 has them (read live 2026-11-30 and
    -- 2026-12-12; knowledge\game\the-barons-own-army-rows.md): the row's name, the cost a write expects to find, and
    -- the squads it holds unmodded (only told apart in the status: a table mod may have rewritten the list)
    ROWS = {
        { row = "hildebolts_army", cost = 90, squads = 5 },
        { row = "hildebolts_army_large", cost = 90, squads = 7 },
    },
    MAX_PRICE = 5000,       -- no price above this is ever written on a row
    LANDS_IN_DAYS = 10,     -- the game sets arrivesIn 10 on the copy it hires for him (read from decompiled code, untested)
    AGAIN_DAYS = 60,        -- and may hire the first row again once its marker is more than 60 days old (the same)
    MAX_CHALLENGES = 20,    -- entries of engine.challenges read at most
    FIRST_ID = 1000,        -- company numbers of squads this mod makes: 1000 and up. The game numbers its own hires
                            -- from 0 (the lowest free number), and a squad made with company 0 is dismissed together
                            -- with the player's first company (the Co-op mod's measurement, coop.lua 2288 to 2305)
    -- ---- 0.4.0 (2026-12-13): trimmed to the baron (the note "TRIMMED TO THE BARON" at the top)
    VILLAGE_LORDS_TOO = false,  -- true: the purse, the clamp, "unpaid" and the sending home apply to EVERY other lord
                            -- again, as before 0.4.0. false: to the baron alone (the game makes the others pay)
    BARON_TRAIT = "off_map_lord",   -- the game's own mark of the baron, in his pawn's list of traits
    BARON_NAME = "Hildebolt",   -- the fallback: his lordsName contains this (the game's own hire step tests the same)
    TRAITS_PROVEN = true,   -- PASSED IN PLAY 2026-12-13, in a loaded save (day 1902): three other lords' lists read, none
                            -- unread; Hildebolt alone carried off_map_lord (with illegitimate, cant_build, villain), a
                            -- village lord had no traits, the outlaws "bandit". So EQUAL.isBaron reads the list by
                            -- itself, and the name stands in only where a list cannot be read. Not yet run in a
                            -- freshly started game (there the game's own set-up code gives the trait)
    MAX_TRAITS = 40,        -- entries of a pawn's list of traits read at most
    -- (2026-12-13, the user: "we already tested out removing his armies and it worked". They are right: on
    -- 2026-12-12 21:50 lord:disbandSquad on the hiring lord's pawn was watched in play: the squad is gone within
    -- 3 s, 24 calls, 7 companies left in 90 s, none "would not leave". 0.4.0 had switched that way off on a reading
    -- of the game's code alone. It is the way in force again. What the reading warns of stays true until seen
    -- otherwise: the company's record may stay in the game's hired list after its squads are gone. The Disband
    -- skill would close the record too; it takes over once the step dismiss_company has passed.)
    SQUAD_BY_SQUAD = true,  -- true: a HIRED company is sent home one squad a look through lord:disbandSquad, as before
                            -- 0.4.0 (it leaves the company in the game's hired list at full pay while a squad is left).
                            -- false: only by the Disband skill on one squad, and only once that is proven
    DISMISS_PROVEN = false, -- true once the step "dismiss_company" has passed in the live game (the Disband skill on one
                            -- squad of another lord's hired company: no squad stands and the company is gone from the
                            -- game's hired list): only then does the look send a company home. false: an unpaid
                            -- company only holds back (UNPAID_HOLD_BACK), a starving hired squad only keeps its malus
    DISMISS_SKIP = false,   -- the fourth argument of SetSkillActive from the look (bSkipAvailabilityCheck). false is what
                            -- is proven on the player's own squads; the Co-op mod passes true. Settled by the same step
    DISMISS_CALLS = 2,      -- Disband skill calls tried on one company (each on another squad) before it "would not leave"
    WATCH_DAYS = 31,        -- the step "month_watch" reads a second time once the game's day count has moved this far
    -- The native path for the baron: the data file (read by this plugin itself, for the loader reads a file name
    -- only from the plugin's own folder), and the four numbers the player may set. `id` is the patch's name in that
    -- file; `game` the number the game has there (nothing is asked for it); `least` and `top` the smallest and the
    -- largest this plugin offers (the monthly sum never below the game's own 1: 0 would let him off altogether).
    NATIVE_FILE = "native/data/baron_26185246.lua",
    NATIVE_EVERY_S = 60,    -- the service is asked at most this often (and at a start)
    NATIVE = {
        { id = "baron_monthly_pay", setting = "BARON_MONTHLY_PAY", game = 1, default = 90, least = 1, top = 255, what = "silver he pays a month for each hired company" },
        { id = "baron_stipend_silver_low", setting = "BARON_STIPEND_LOW", game = 10, default = 10, least = 0, top = 255, what = "silver he is given a month at AI aggressiveness 0" },
        { id = "baron_stipend_silver_mid", setting = "BARON_STIPEND_MID", game = 30, default = 30, least = 0, top = 255, what = "silver he is given a month at AI aggressiveness 1" },
        { id = "baron_stipend_silver_high", setting = "BARON_STIPEND_HIGH", game = 50, default = 50, least = 0, top = 128, what = "silver he is given a month at AI aggressiveness 2" },
    },
    nativeInfo = {},        -- patch id -> { expect, min, max, bias } from the data file (EQUAL.nativeDecl); .problem: why there is none
}
-- One militia limit for every lord (lever 5, 2026-12-13). One table for its switches, numbers and functions (the
-- functions are filled in further down, under "one militia limit for every lord").
local MIL = {
    -- NOTHING HERE HAS RUN IN THE GAME. Each switch is turned only after its own steps of fair_fight_step have
    -- passed in the live game with the player watching. With any of them false the look does nothing of this part:
    -- no read, no write, and the setting MILITIA_SQUADS is hidden.
    PROVEN = {
        -- (2026-12-13 17:51, watched in play: look_limits read 6 on the player's pawn, on both other lords' and on
        -- the outlaws', none unread. So: read = true. 17:53: limit_once wrote 7 on the player's pawn, it read back,
        -- limit_undo put 6 back. NOT SEEN: the army panel obeying the number, so player stays false.)
        read = true,        -- PawnCPP.maxNumOfMilitiaToSpawn read on the player's pawn and on every other lord's (the
                            -- step "look_limits"): a whole number comes back for each, and nothing else happens
        -- (19:03, the army panel open with 4 militia squads: with 4 written, every card of "Form Militia" held
        -- bCanAddUnit = false; limit_undo put 6 back and within 15 seconds the same five cards held true. The game's
        -- own cards obey the number. So: player = true. A click on a refused card was not tried.)
        player = true,      -- the same number WRITTEN on the player's pawn (the steps "limit_once" and "limit_undo"):
                            -- it reads back, the army panel obeys it, and the undo puts the old number back
        -- (19:04-19:05: lord_limit_once wrote 7 on the pawn of the lord Cristoff, it read back and stood over four
        -- game days (four looks, notRead 0), lord_limit_undo put 6 back; the other pawns kept 6. So: lord = true.
        -- NOT SEEN: his own AI keeping to the number: he had no militia squad at all.)
        lord = true,        -- the same number WRITTEN on ANOTHER lord's pawn (the steps "lord_limit_once" and
                            -- "lord_limit_undo", which refuse their write until `player` is true)
    },
    GAME_OWN = 6,           -- the game's own limit, by the notes of the mod that raises it for the player alone (never
                            -- measured by us; the step "look_limits" says whether each pawn holds it). It is the
                            -- setting's default, and at the default nothing is read or written
    MIN = 3, MAX = 12,      -- what the setting offers. 3: what a village lord was seen to keep (three squads of 36). 12:
                            -- 432 men, more than any village musters; a larger number would be no limit at all
    HARD_MAX = 99,          -- no number above this is ever written (a number put back is one the game had)
    LORDS_EVERY_S = 60,     -- the list of lords' pawns is made anew after this many seconds (and at a start and a load)
    YIELD_AFTER = 3,        -- another writer set the number this many times on the same pawn in one run: this file
                            -- steps aside for that pawn until the next start or load
    EVENTS = 20,            -- how many "the number was not the one written" findings are kept for the status
    OUTLAW_TRAIT = "bandit",    -- the outlaws' pawn carries this trait (read in play 2026-12-13): no lord, left alone
    PLAYER = "(you)",       -- the player's key in the records (a lord's key is his name)
    MILITIA = 1,            -- ESquadType::Militia
    SQUAD_MEN = 36,         -- a militia squad's full size
    STEPS = { look_limits = true, limit_once = true, limit_undo = true, lord_limit_once = true, lord_limit_undo = true },
}

Bridge.G.fair_fight = Bridge.G.fair_fight or {}
local S = Bridge.G.fair_fight
S.mods = S.mods or {}           -- soldier's full name -> { source -> { att, def, block } }: what Bridge.soldierMod was told
S.applied = S.applied or {}     -- soldier's full name -> { path, base = { att, def, block }, wrote = { ... } }: what this file wrote
S.retainers = S.retainers or {} -- retainer's full name -> true: he carries the core's stat source "outnumbered"
S.fight = S.fight or { on = false }   -- the battle now: plain values only
S.btn = S.btn or {}             -- the button: ovPath, path, open / region / confirm, shown, ready, pressed, clicks, last ...
S.acct = S.acct or {}           -- the month's accounting: check (due), last (what the last run did)
S.home = S.home or {}           -- sending companies home: queue, stuck, rested, sentRun, state
S.home.queue = S.home.queue or {}
S.home.stuck = S.home.stuck or {}
S.fails = S.fails or {}         -- part -> failures in a row
S.rested = S.rested or {}       -- part -> why it rests for this run
S.broken = S.broken or {}       -- "buy" -> why the payment failed in this run
S.hunger = S.hunger or {}       -- the armies' food: rules (as last asked), lords (lord's name -> the last day's sums), count
                                -- (squad id -> its men as last counted), stores (region path -> a store of its lord's), rev
                                -- (goes up whenever the hunger records changed), lastDay, home (starving squads sent home)
S.hunger.rev = S.hunger.rev or 0
S.hunger.lords = S.hunger.lords or {}
S.hunger.count = S.hunger.count or {}
S.hunger.stores = S.hunger.stores or {}
S.hunger.home = S.hunger.home or {}     -- queue, stuck, rested, due (the queue is built anew), state, calls, sentRun, lastCall
S.hunger.home.queue = S.hunger.home.queue or {}
S.hunger.home.stuck = S.hunger.home.stuck or {}
S.hungryMen = S.hungryMen or {} -- soldier's full name -> squad id: another lord's man who carries THIS file's source "hungry"
S.hungryRet = S.hungryRet or {} -- retainer's full name -> squad id: another lord's retainer with the core's stat source "hungry"
S.baron = S.baron or {}         -- the baron's own army: wrote (row name -> { old, new, by, at }: a cost THIS file wrote on the
                                -- company table and has not put back), rows (the two rows as last read), state, due
S.baron.wrote = S.baron.wrote or {}
S.native = S.native or {}       -- the native path for the baron: held (patch id of the data file -> the id asked for and applied),
                                -- answers (the same -> what was asked and what the service said), service, state, at, due
S.native.held = S.native.held or {}
S.native.answers = S.native.answers or {}
S.militia = S.militia or {}     -- one militia limit for every lord: list (the pawns: { key, who, path, addr }), listAt, wroteAt
                                -- (key -> the pawn's address this run wrote on), lost (key -> times another writer set it),
                                -- aside (key -> why this run leaves that pawn alone), events (findings), reads, writes,
                                -- putBack, setAnew, state. What was written and what the game had is in the store (MIL.rec)
S.field = S.field or {}         -- the side that holds the field: lines (each challenge as the last count judged it), day, at,
                                -- challenges, state, last (the last battle ended or tried: plain values). The count itself
                                -- is in the store (the book's field)
-- S.barons: lord's name -> "trait" / "name": the lords the last survey took for the baron, and how
-- S.watchCheck: the step month_watch's second reading may be due (set at a start, a load and each game day)
-- S.coming: what a challenge will bring an AI lord, as last read: { at, day, by, challenges, lines, note }
-- S.lordSeen: the other lords as the last survey found them: { key, path, addr, silver, purse, over, clamps, clamped }

local API = nil

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
-- a percent setting as a fraction, kept within lo .. hi percent
local function pct(k, d, lo, hi)
    local v = tonumber(setting(k, d)) or d
    if v < lo then v = lo elseif v > hi then v = hi end
    return v / 100
end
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
local function hexList(set)
    local out = {}
    for a in pairs(set or {}) do out[#out + 1] = hex(a) end
    table.sort(out)
    return out
end
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function round(v, places) local m = 10 ^ (places or 0); return math.floor(num(v) * m + 0.5) / m end
-- an object's path (what lookup finds it by again) and its class's name, from its full name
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

-- ---------------------------------------------------------------- reading the game (plain reads, proven kinds)
local function player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if isPawn(p) then return p end
    return nil
end
local function silverOf(p) local ok, v = pcall(function() return p.silver end); return ok and int(v) or 0 end
local function influenceOf(p) local ok, v = pcall(function() return p.influence end); return ok and int(v) or 0 end
local function squadComp()
    local ok, sc = pcall(FindFirstOf, "SquadComponent")
    if ok and valid(sc) then return sc end
    return nil
end
-- the day and the month as numbers (nil in the menu and on loading screens)
local function calendar()
    if not API then return nil end
    local ok, c = pcall(function() return API.view.calendar() end)
    if ok and type(c) == "table" and tonumber(c.daysTotal) and tonumber(c.month) then
        return { day = math.floor(tonumber(c.daysTotal)), idx = math.floor(num(c.year)) * 12 + math.floor(num(c.month)) }
    end
    return nil
end
-- the player's squads: plain numbers, as a list and as a set (the claims plugin's read of PlayerSquadUIOrder)
local function playerSquadIds(sc)
    local ids, set = {}, {}
    pcall(function()
        local order = sc.PlayerSquadUIOrder
        for i = 1, #order do
            local h, v = order[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 and not set[v] then ids[#ids + 1] = v; set[v] = true end
        end
    end)
    return ids, set
end
-- Is this squad called to arms? (provisions' calledUp. Measured live 2026-12-13: a rallied retinue read rallied =
-- false with rallyingStatus = 2. ERallyingStatus: 0 Disbanded, 1 Rallying, 2 Rallied. The status is the truth; the
-- flag is only asked when the status cannot be read.) q: a squad of this call.
local function calledUp(q)
    local st = nil
    pcall(function() st = tonumber(q.rallyingStatus) end)
    if st ~= nil then return st == 2, st end
    return q.rallied == true, nil
end
-- the squads a squad fights: its target and the squads engaged with it (domesday_watch's enemyIdsOf)
local function targetsOf(q)
    local ids = {}
    pcall(function() local v = tonumber(q.targetSquad.Value); if v and v > 0 then ids[#ids + 1] = v end end)
    pcall(function()
        local es = q.engagedSquads
        for i = 1, #es do
            local h, v = es[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 then ids[#ids + 1] = v end
        end
    end)
    return ids
end
-- the hired companies as the game holds them: company id -> silver a month (the companies plugin's readHired; the
-- company's Name, a string inside the map's entry, is NOT read). nil when the engine is not there.
local function readHired()
    local ok, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
    if not (ok and valid(eng)) then return nil, 0 end
    local map, n = {}, 0
    pcall(function()
        eng.hiredMercs:ForEach(function(k, v)
            pcall(function()
                local id = tonumber(k:get())
                local c = v:get()
                local cost = tonumber(c.cost) or 0
                if id then map[id] = math.floor(cost); n = n + 1 end
            end)
        end)
    end)
    return map, n
end
-- Every squad of soldiers in the land, as plain values: id -> { id, type, cid, owner (pawn's address), region
-- (address), rallied, engaged, men (living, in the squad's own list), tagged (living people who carry the squad's
-- number), mine, targets (the player's engaged squads only), paths (its men by path, only when its own list is
-- empty) }. The companies plugin's way (scanCompanySquads, scoutReport): every person once, then each squad once.
-- HEAVY (every person on the map): never per look.
local function scanSquads(sc, mineSet, mine)
    local members, squads = {}, {}
    local ok, all = pcall(FindAllOf, "VAMP_DefaultUnit_C")
    if not ok or type(all) ~= "table" then return squads, false end
    for _, u in ipairs(all) do
        if valid(u) then
            pcall(function()
                local v = tonumber(u.assignedSquadID.Value)
                if v and v > 0 and u.dead ~= true then
                    local m = members[v]
                    if not m then m = {}; members[v] = m end
                    m[#m + 1] = u                        -- (objects of this call only)
                end
            end)
        end
    end
    for id, m in pairs(members) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            local kind = math.floor(num(q.squadType))
            if not ARMED[kind] then return end
            local rec = { id = id, type = kind, tagged = #m, men = 0 }
            rec.cid = math.floor(tonumber(q.companyID) or -1)
            rec.rallied = (calledUp(q))            -- (the status, not the flag: 2026-12-13)
            rec.engaged = q.isEngaged == true
            local p = q.ownerPawn
            if valid(p) then rec.owner = addr(p) end
            local r = q.currentRegion
            if isRegion(r) then rec.region = addr(r) end
            local arr = q.unitArr
            for j = 1, #arr do
                local x = arr[j]:get()
                if valid(x) and x.dead ~= true then rec.men = rec.men + 1 end
            end
            rec.mine = mineSet[id] == true or (mine ~= nil and rec.owner == mine)
            if rec.mine and rec.engaged then rec.targets = targetsOf(q) end
            if rec.men == 0 then
                -- the squad's own list is empty though people carry its number: they are remembered by path
                rec.paths = {}
                for _, x in ipairs(m) do
                    if #rec.paths >= 200 then break end
                    local path = valid(x) and pathOf(x) or nil
                    if path then rec.paths[#rec.paths + 1] = path end
                end
            end
            squads[id] = rec
        end)
    end
    return squads, true
end
-- the other lords in the map: every AI lord's pawn in the level (diplomacy's pawns())
local function otherLords(mine)
    local out = {}
    local ok, all = pcall(FindAllOf, "PawnCPP")
    if not ok or type(all) ~= "table" then return out end
    for _, p in ipairs(all) do
        if valid(p) and addr(p) ~= mine then
            pcall(function()
                if p.isAI ~= true then return end
                local full = p:GetFullName()
                if type(full) == "string" and full:find("PersistentLevel", 1, true) then out[#out + 1] = p end
            end)
        end
    end
    return out
end
local function lordPawn(mine, a)
    if not a then return nil end
    for _, p in ipairs(otherLords(mine)) do if addr(p) == a then return p end end
    return nil
end
-- a lord's name: the key of his purse in the plugin's store (the claims plugin's lordKey)
local function lordKey(lord)
    local ok, s = pcall(function() return lord.lordsName:ToString() end)
    if ok and type(s) == "string" and s ~= "" then return s end
    return "lord"
end
-- fn(unit) for every living man of a squad: the squad's own list, or, when that is empty, the men remembered by
-- path. Returns how many. A failing fn is counted and does not stop the others.
local function eachMan(sc, id, paths, fn)
    local n = 0
    local function call(u)
        n = n + 1
        local ok, e = pcall(fn, u)
        if not ok then S.unitErrors = (S.unitErrors or 0) + 1; S.unitError = tostring(e) end
    end
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local arr = sc:GetSquad({ Value = id }).unitArr
        for j = 1, #arr do
            local u = arr[j]:get()
            if valid(u) and u.dead ~= true then call(u) end
        end
    end)
    if n == 0 and type(paths) == "table" then
        for _, p in ipairs(paths) do
            local u = lookup(p)
            if u and isA(u, UNIT) then
                local dead = true
                pcall(function() dead = u.dead == true end)
                if not dead then call(u) end
            end
        end
    end
    return n
end
-- the core's retainers (the men whose stats the core itself sets every 3 seconds), as a set of full names
local function retinueSet()
    local set, known = {}, false
    if type(Bridge.retinueUnits) == "function" then
        local ok, list = pcall(Bridge.retinueUnits)
        if ok and type(list) == "table" then
            known = true
            for _, u in ipairs(list) do pcall(function() if valid(u) then set[u:GetFullName()] = true end end) end
        end
    end
    return set, known
end

-- ---------------------------------------------------------------- the plugin's records (per save and per map)
local function book()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local name = (Bridge.levelName and Bridge.levelName()) or "?"
    if type(d.levels[name]) ~= "table" then d.levels[name] = {} end
    local L = d.levels[name]
    if type(L.lords) ~= "table" then L.lords = {} end           -- lord's name -> { purse, since, earned, spent, clamped, gifts, regions, month }
    if type(L.companies) ~= "table" then L.companies = {} end   -- company id as text -> { lord, since, price }: the hires known
    if type(L.unpaid) ~= "table" then L.unpaid = {} end         -- company id as text -> { lord, since }
    if type(L.bought) ~= "table" then L.bought = {} end         -- company id as text -> { lord, till, on, paid, with }
    if type(L.log) ~= "table" then L.log = {} end               -- the last lines of what was done: { day, text }
    -- the armies' food: { day (the last day reckoned), squads = { ["s<id>"] = { id, mark (squadType:companyID), lord,
    -- hungry (days in a row), men, need, last (what it ate), day, weak, starving } }, totals, left = { month, by } }
    if type(L.hunger) ~= "table" then L.hunger = {} end
    if type(L.hunger.squads) ~= "table" then L.hunger.squads = {} end
    if type(L.hunger.totals) ~= "table" then L.hunger.totals = {} end
    -- the side that holds the field (0.7.0): "<challenged>|<challenger>|<region>|<the challenge's ID>" -> { first (the
    -- day first seen), day (the last day looked at), holder ("A" the challenged, "B" the challenger, nil nobody), days
    -- (in a row the holder held alone), seenA, seenB (that side was seen with men in the region), said (the last line
    -- written to the log) }
    if type(L.field) ~= "table" then L.field = {} end
    L.unfed = nil                                               -- (0.1.0's unfed companies: that rule is gone)
    return L
end
local function logLine(L, day, text)
    L.log[#L.log + 1] = { day = day or 0, text = tostring(text) }
    while #L.log > 40 do table.remove(L.log, 1) end
end
-- (2026-12-13, the user: "the baron should earn no silver from regions that have no people") A region with a
-- village earns INCOME_PER_REGION, a region without one INCOME_PER_EMPTY_REGION (0 as shipped). peopled: how many
-- of his regions have people (buildSurvey); nil where that was not counted: every region then counts as peopled.
-- THE BARON EARNS WHAT YOU EARN (0.6.0, 2026-12-14, the user: "Give him the same amount as the player", then "your
-- call" on what that means). With INCOME_AS_YOURS on his month is the game's own figure of the player's Treasury
-- income (the pawn's predictedIncome: the +N beside the coins; read in play 2026-12-14 16:12, it was 0 and the screen
-- said +0), but never less than INCOME_FLOOR: the price of his one army, so that a battle for a region brings one.
-- Why: with five regions and no village he earned 0, this file sent his challenge army home unpaid the day the game
-- hired it (day 2535 of the user's game), and the game still gives a challenger the region when nobody stands on the
-- field. A lord without land earns nothing, as before. Off: the rule by regions below.
local function yourIncome()
    local v = 0
    pcall(function() local p = Bridge.playerPawn and Bridge.playerPawn(true); if isPawn(p) then v = tonumber(p.predictedIncome) or 0 end end)
    return math.max(0, math.floor(v + 0.5))
end
local function incomeOf(regions, peopled)
    if regions > 0 and setting("INCOME_AS_YOURS", true) ~= false then
        return math.max(yourIncome(), math.max(0, math.floor(num(setting("INCOME_FLOOR", 150)) + 0.5)))
    end
    if regions > 0 then
        local with = math.max(0, math.min(regions, peopled or regions))
        return math.max(0, math.floor(num(setting("INCOME_PER_REGION", 60)) * with
            + num(setting("INCOME_PER_EMPTY_REGION", 0)) * (regions - with) + 0.5))
    end
    return INCOME_LANDLESS
end
-- what a company costs a month: what the PLAYER would pay, never what the game took from the lord. Its own cost in
-- the game's list of hired companies (the read the companies plugin shows hire prices from); where the game gives
-- none, PRICE_PER_MAN for each living man. Returns the price and whether it is the per-man one.
local function priceFor(cost, men)
    if cost and cost > 0 then return cost, false end
    return math.max(0, math.floor(num(setting("PRICE_PER_MAN", 3)) * num(men) + 0.5)), true
end
-- how a company of a lord's stands: { unpaid, out (unpaid: it holds back, or is sent home), bought, hold (the share
-- its men hold back, 0 .. 0.9), daysLeft (bought) }. (Hunger is not a company's state: it is kept per squad.)
local function stateOf(L, cid, lord, day)
    local k = tostring(cid)
    local u, b = L.unpaid[k], L.bought[k]
    local st = {}
    -- (0.4.0: only a lord this file's purse applies to can have an unpaid company: the baron, see EQUAL.purseFor.
    -- A village lord's record of an earlier version stays in the store and counts for nothing)
    st.unpaid = setting("HONEST_COIN", true) ~= false and type(u) == "table" and u.lord == lord and EQUAL.purseFor(lord)
    st.bought = type(b) == "table" and b.lord == lord and (day == nil or num(b.till) >= day)
    st.out = st.unpaid
    local hold = 0
    if st.out then hold = pct("UNPAID_HOLD_BACK", 75, 0, 90) end
    if st.bought then hold = math.max(hold, pct("HOLD_BACK", 75, 0, 90)) end   -- several reasons: the largest, not the sum
    if hold > -MOD_MIN then hold = -MOD_MIN end
    st.hold = hold
    if st.bought and day then st.daysLeft = math.floor(num(b.till)) - day end
    return st
end
local function stateWords(st)
    local w = {}
    if st.unpaid then w[#w + 1] = "unpaid" end
    if st.bought then w[#w + 1] = "bought" end
    if #w == 0 then return "paid" end
    return table.concat(w, ", ")
end

-- ---------------------------------------------------------------- a company's name and goodwill (no game string read)
-- From the companies plugin's own records (plain Lua tables it filled itself): the company's key and its goodwill
-- toward the player. nil, nil when that plugin has no record of this hire.
local function companyRecord(c)
    local name, goodwill = nil, nil
    pcall(function()
        local G = Bridge.G.companies
        local d = G and G.data
        local L = d and d.levels and d.levels[Bridge.levelName()]
        local sv = L and L.service and L.service[tostring(c.id)]
        if type(sv) ~= "table" or type(sv.name) ~= "string" or sv.name == "" then return end
        if c.cost and tonumber(sv.cost) and math.floor(tonumber(sv.cost)) ~= c.cost then return end   -- another hire's record
        name = sv.name
        local h = L.bands and L.bands[name]
        if type(h) == "table" then goodwill = tonumber(h.goodwill) end
    end)
    return name, goodwill
end
-- the company's name in the player's language, from the game's own text table (the companies plugin's gameWords:
-- a table found by name, FindRow, the row's text). Kept per language; nil when there is none.
local function companyTitle(key)
    if not COMPANY_NAMES or type(key) ~= "string" or key == "" then return nil end
    S.names = S.names or {}
    local D = Bridge.Domesday
    local lang = "en_US"
    if D and D.lang then local ok, l = pcall(D.lang); if ok and type(l) == "string" then lang = l end end
    local ck = lang .. "|" .. key
    local have = S.names[ck]
    if have ~= nil then return have or nil end
    if (S.namesTries or 0) >= 5 then return nil end
    local out, found = false, false
    pcall(function()
        local t = lookup(S.namesTable)
        if not t then
            S.namesTable = nil
            for _, x in ipairs(FindAllOf("DataTable") or {}) do
                if valid(x) then
                    local full = x:GetFullName()
                    if type(full) == "string" and full:find(NAMES_TABLE, 1, true) then
                        t = x
                        S.namesTable = full:match("^%S+%s+(.+)$")
                        break
                    end
                end
            end
        end
        if not t then return end
        found = true
        local r = t:FindRow(key)
        if not r then return end
        local s = nil
        if D and D.rowText then local ok, v = pcall(D.rowText, r); if ok and type(v) == "string" then s = v end end
        if not s then s = r.en_US:ToString() end
        if type(s) == "string" and s ~= "" then out = s end
    end)
    if found then S.names[ck] = out else S.namesTries = (S.namesTries or 0) + 1 end
    return out or nil
end

-- ---------------------------------------------------------------- the honest purse
-- One lord's accounting: at first sight his purse is START_MONTHS of income and nothing is earned; otherwise it
-- earns `months` of income. Each month his companies are paid their full price from it, the strongest first
-- (lord.companies is sorted so); one the purse cannot pay is unpaid. Nothing is written: returns what would be.
local function lordMonth(L, lord, months)
    local rec = L.lords[lord.key]
    local income = incomeOf(lord.regions, lord.peopled)
    local first = type(rec) ~= "table"
    local purse = first and (START_MONTHS * income) or math.max(0, num(rec.purse))
    local e = { lord = lord.key, addr = lord.addr, regions = lord.regions, peopled = lord.peopled, income = income, first = first, purseBefore = purse,
        earned = 0, spent = 0, paid = {}, unpaid = {}, silver = lord.silver }
    -- the order he pays in: the strongest first (lord.companies is sorted so)
    local order = lord.companies
    local state = {}
    for _ = 1, (first and 1 or math.max(1, months)) do
        if not first then purse = purse + income; e.earned = e.earned + income end
        for _, c in ipairs(order) do
            local price = c.price
            if price and price > 0 then
                if purse >= price then purse = purse - price; e.spent = e.spent + price; state[c.id] = "paid"
                else state[c.id] = "unpaid" end
            end
        end
    end
    for _, c in ipairs(lord.companies) do
        if state[c.id] == "paid" then e.paid[#e.paid + 1] = c.id
        elseif state[c.id] == "unpaid" then e.unpaid[#e.unpaid + 1] = c.id end
    end
    e.purseAfter = purse
    e.over = math.max(0, lord.silver - math.floor(purse))
    return e
end
local function lordCommit(L, e, idx)
    local rec = L.lords[e.lord]
    if type(rec) ~= "table" then rec = { since = idx, earned = 0, spent = 0, clamped = 0 }; L.lords[e.lord] = rec end
    rec.purse, rec.regions, rec.month = e.purseAfter, e.regions, idx
    rec.earned, rec.spent = num(rec.earned) + e.earned, num(rec.spent) + e.spent
    for _, id in ipairs(e.paid) do L.unpaid[tostring(id)] = nil end
    for _, id in ipairs(e.unpaid) do
        local k = tostring(id)
        local u = L.unpaid[k]
        if type(u) ~= "table" or u.lord ~= e.lord then L.unpaid[k] = { lord = e.lord, since = idx } end
    end
end

-- ---------------------------------------------------------------- the survey: every lord, his lands, men and companies
-- Plain values only: { at, mine, day, idx, playerMen, playerRegions, squads (count), squadList (scanSquads), hired
-- (id -> cost), hiredKnown, lords (pawn's address -> lord), order (the lords by name) }; a lord: { addr, path,
-- key, silver, regions, lands = { { path, addr } of each region he holds }, men, ownMen, companies = { { id, cost,
-- price, perMan, men, squads = { ids } } ... strongest first } }.
-- men and ownMen count every living person who carries the number of a squad of his (assignedSquadID), whether the
-- squad is called to arms or stood down: ownMen is the men on the rolls of his militia and retinue (for a village
-- lord with three militia squads of 36 and a retinue of 5, all at home: 113), NOT the men in the field. The
-- armies' food does not use it: who eats is read squad by squad on the day (lordPlan).
local function buildSurvey(pl)
    local sc, mine = squadComp(), addr(pl)
    local cal = calendar()
    local sv = { at = os.clock(), mine = mine, day = cal and cal.day or nil, idx = cal and cal.idx or nil, lords = {}, order = {},
        playerMen = 0, playerRegions = 0, squads = 0, squadList = {} }
    local hired, nHired = readHired()
    sv.hiredKnown, sv.hired, sv.hiredCount = hired ~= nil, hired or {}, nHired or 0
    EQUAL.raisedInto(sv.hired)                           -- (the price of a company this mod made, where the game has no record: nothing while none was made)
    if sc then
        local _, set = playerSquadIds(sc)
        sv.squadList, sv.scanned = scanSquads(sc, set, mine)
    end
    -- the regions each pawn holds (ownerPawn: the companies and chronicle plugins' read)
    -- peopled: how many of them have people (one call a region of another lord, the read the armies food makes each
    -- day in lordPlan; a region whose people cannot be read counts as peopled: the rule before 2026-12-13)
    local regions, lands, peopled = {}, {}, {}
    local okr, all = pcall(FindAllOf, "BP_Region_C")
    if okr and type(all) == "table" then
        for _, r in ipairs(all) do
            if valid(r) then
                pcall(function()
                    local own = r.ownerPawn
                    if not valid(own) then return end
                    local a = addr(own)
                    if not a then return end
                    regions[a] = (regions[a] or 0) + 1
                    if a ~= mine then
                        local people = nil
                        pcall(function() people = tonumber(r:getNumTotalPopulation()) end)
                        if people == nil or people > 0 then peopled[a] = (peopled[a] or 0) + 1 end
                    end
                    -- the region itself, by its path: the armies' food reads its people and its stores on the day
                    local path, ra = pathOf(r), addr(r)
                    if path and ra then
                        local t = lands[a]
                        if not t then t = {}; lands[a] = t end
                        t[#t + 1] = { path = path, addr = ra }
                    end
                end)
            end
        end
    end
    sv.playerRegions = regions[mine] or 0
    -- the squads by their lord: men under arms, and the hired companies
    local byOwner = {}
    for id, q in pairs(sv.squadList) do
        sv.squads = sv.squads + 1
        local men = math.max(q.men, q.tagged)
        if q.mine then
            if q.type <= 3 then sv.playerMen = sv.playerMen + men end
        elseif q.owner and q.type <= 3 then
            local o = byOwner[q.owner]
            if not o then o = { men = 0, hiredMen = 0, companies = {} }; byOwner[q.owner] = o end
            o.men = o.men + men
            if q.type == 2 and q.cid >= 0 then
                local c = o.companies[q.cid]
                if not c then c = { id = q.cid, men = 0, squads = {}, cost = sv.hired[q.cid] }; o.companies[q.cid] = c end
                c.men = c.men + men
                c.squads[#c.squads + 1] = id
                o.hiredMen = o.hiredMen + men
            end
        end
    end
    local seen = {}
    for _, p in ipairs(otherLords(mine)) do
        local a = addr(p)
        local o = a and byOwner[a] or nil
        local held = a and regions[a] or 0
        if a and (held > 0 or (o and next(o.companies) ~= nil)) then
            local key = lordKey(p)
            if seen[key] then seen[key] = seen[key] + 1; key = key .. " #" .. seen[key] else seen[key] = 1 end
            local rec = { addr = a, path = pathOf(p), key = key, silver = silverOf(p), regions = held, peopled = peopled[a] or 0, lands = lands[a] or {},
                men = o and o.men or 0, ownMen = o and math.max(0, o.men - o.hiredMen) or 0, companies = {} }
            rec.baron, rec.baronBy = EQUAL.isBaron(p)    -- (0.4.0: the one lord this file's purse is for)
            if o then
                for _, c in pairs(o.companies) do
                    table.sort(c.squads)
                    c.price, c.perMan = priceFor(c.cost, c.men)
                    rec.companies[#rec.companies + 1] = c
                end
            end
            table.sort(rec.companies, function(x, y) if x.men ~= y.men then return x.men > y.men end return x.id < y.id end)
            sv.lords[a] = rec
            sv.order[#sv.order + 1] = rec
        end
    end
    table.sort(sv.order, function(x, y) return x.key < y.key end)
    -- who was taken for the baron, by name: what EQUAL.purseFor asks when it is given a lord's name only
    S.barons = {}
    for _, rec in ipairs(sv.order) do if rec.baron then S.barons[rec.key] = rec.baronBy or "name" end end
    return sv
end
-- The mod's records brought up to what a survey saw. Lords seen for the first time get their purse and pay their
-- companies from it at once. A company not known before is a new hire: its full price comes out of the purse at
-- once, or it is unpaid at once. Companies that are gone are forgotten, and buy-offs that have run out. Returns
-- whether anything changed.
-- 0.4.0: a purse only for a lord EQUAL.purseFor names (the baron; every lord with EQUAL.VILLAGE_LORDS_TOO). The
-- records of other lords, kept by earlier versions, are left as they are: readable, not charged.
local function bookkeeping(L, sv)
    local changed = false
    local coin = setting("HONEST_COIN", true) ~= false
    local live = {}
    for _, lord in ipairs(sv.order) do
        for _, c in ipairs(lord.companies) do live[tostring(c.id)] = lord.key end
    end
    if coin then
        for _, lord in ipairs(sv.order) do
            local rec = L.lords[lord.key]
            if not EQUAL.purseFor(lord.key) then
                -- (not this file's to charge: the game makes him pay, or the native service does for the baron)
            elseif type(rec) ~= "table" then
                local e = lordMonth(L, lord, 1)
                lordCommit(L, e, sv.idx)
                for _, c in ipairs(lord.companies) do L.companies[tostring(c.id)] = { lord = lord.key, since = sv.day or 0, price = c.price } end
                logLine(L, sv.day, "first sight of " .. lord.key .. ": " .. lord.regions .. " regions, purse " .. e.purseBefore .. ", paid " ..
                    #e.paid .. " companies, unpaid " .. #e.unpaid .. ", purse now " .. e.purseAfter)
                changed = true
            else
                for _, c in ipairs(lord.companies) do
                    local k = tostring(c.id)
                    local known = L.companies[k]
                    if type(known) ~= "table" or known.lord ~= lord.key then
                        L.companies[k] = { lord = lord.key, since = sv.day or 0, price = c.price }
                        L.bought[k] = nil                -- (an older company's with the same number)
                        if c.price > 0 and num(rec.purse) >= c.price then
                            rec.purse, rec.spent = num(rec.purse) - c.price, num(rec.spent) + c.price
                            L.unpaid[k] = nil
                            logLine(L, sv.day, lord.key .. " hired company " .. c.id .. " (" .. c.men .. " men): " .. c.price .. " from his purse, now " .. rec.purse)
                        elseif c.price > 0 then
                            L.unpaid[k] = { lord = lord.key, since = sv.idx }
                            logLine(L, sv.day, lord.key .. " hired company " .. c.id .. " (" .. c.men .. " men) for " .. c.price ..
                                " with " .. math.floor(num(rec.purse)) .. " in his purse: unpaid at once")
                        end
                        changed = true
                    end
                end
            end
        end
    end
    for _, name in ipairs({ "companies", "unpaid", "bought" }) do
        for k, v in pairs(L[name]) do
            local gone = live[k] == nil and sv.hiredKnown and sv.hired[tonumber(k) or -1] == nil
            local over = name == "bought" and (type(v) ~= "table" or (sv.day ~= nil and num(v.till) < sv.day))
            if gone or over then L[name][k] = nil; changed = true end
        end
    end
    if changed then S.home.rebuild = true end
    return changed
end
-- each remembered lord's purse as a whole number, from the records (the look's clamp compares his silver with it)
local function syncPurses()
    if not API or not S.lordSeen then return end
    pcall(function()
        local L = book()
        local coin = setting("HONEST_COIN", true) ~= false
        for _, e in ipairs(S.lordSeen) do
            local rec = L.lords[e.key]
            -- (no purse here means no clamp in the look: so for every lord this file's purse is not for)
            e.purse = (coin and type(rec) == "table" and EQUAL.purseFor(e.key)) and math.max(0, math.floor(num(rec.purse))) or nil
            e.baron = S.barons and S.barons[e.key] or nil
        end
    end)
end
-- the lords of a survey remembered for the look: path, name, silver (what this run clamped is kept)
local function seeLords(sv)
    local old = {}
    for _, e in ipairs(S.lordSeen or {}) do old[e.key] = e end
    local list = {}
    for _, lord in ipairs(sv.order) do
        local o = old[lord.key]
        list[#list + 1] = { key = lord.key, path = lord.path, addr = lord.addr, silver = lord.silver, over = 0,
            clamps = o and o.clamps or 0, clamped = o and o.clamped or 0 }
    end
    S.lordSeen = list
    S.hiredSeen = {}
    for id in pairs(sv.hired) do S.hiredSeen[id] = true end
    syncPurses()
end
-- the survey, read again when older than maxAge seconds (0: now), and the records brought up to it
local function takeSurvey(pl, maxAge)
    local sv = S.survey
    if sv and (maxAge or 0) > 0 and sv.mine == addr(pl) and os.clock() - sv.at <= maxAge then return sv end
    sv = buildSurvey(pl)
    S.survey = sv
    S.surveys = (S.surveys or 0) + 1
    if sv.idx and sv.scanned then
        local ok, e = pcall(function()
            local L = book()
            if bookkeeping(L, sv) then API.store.save() end
        end)
        if not ok then fail("bookkeeping", e) end
    end
    seeLords(sv)
    return sv
end

-- ---------------------------------------------------------------- lever 4: every lord's army eats by the player's rules
-- The rule numbers in force: the provisions plugin's own, asked through its service "provisions.rules" (plain Lua, no
-- game call); when that plugin is not running, the same numbers as its defaults (K.RULES). There is no other set.
-- from: "provisions" or "defaults". landFood: the one number of this file's own (FOOD_PER_EMPTY_REGION).
local function rules()
    local r, from = nil, "defaults"
    if API then
        local ok, v = pcall(API.ask, "provisions.rules")
        if ok and type(v) == "table" then r, from = v, "provisions" end
    end
    r = r or K.RULES
    local D = K.RULES
    local out = { from = from, enabled = r.enabled ~= false, standDown = r.standDown ~= false, live = r.live }
    out.menPerFood = math.max(1, int(tonumber(r.menPerFood) or D.menPerFood))
    out.hungryDays = math.max(1, int(tonumber(r.hungryDays) or D.hungryDays))
    out.hungryMalus = math.min(90, math.max(0, int(tonumber(r.hungryMalus) or D.hungryMalus)))
    out.starveDays = math.max(1, int(tonumber(r.starveDays) or D.starveDays))
    out.landFood = math.max(0, num(setting("FOOD_PER_EMPTY_REGION", 2)))
    return out
end
local function rulesOut(R)
    return { from = R.from, enabled = R.enabled, menPerFood = R.menPerFood, hungryDays = R.hungryDays, hungryMalusPct = R.hungryMalus,
        starveDays = R.starveDays, starvingSquadsGoHome = R.standDown, foodADayFromARegionWithoutPeople = R.landFood,
        yourOwnSideIsLive = R.live }
end
-- do the other lords' armies eat at all? Not when the setting is off, and not when the player's own squads need no
-- rations (provisions runs with its ENABLED off): one rule book. Returns on, and why not.
local function eatingOn(R)
    if setting("FEED_HIS_ARMY", true) == false then return false, "the setting FEED_HIS_ARMY is off" end
    if R and R.enabled == false then return false, "your own squads need no rations (the Provisions setting ENABLED is off), so nobody's do" end
    return true, "on"
end
-- units of food a squad of so many men eats in a day (provisions' rations())
local function ration(men, R)
    men = int(men)
    if men <= 0 then return 0 end
    return math.max(1, math.ceil(men / R.menPerFood))
end
-- the player's stages, as a word
local function hungerWord(days, R)
    if days <= 0 then return "fed" end
    if days >= R.starveDays then return "starving" end
    if days >= R.hungryDays then return "weak" end
    return "hungry"
end
-- what a region holds of one good (the game's own getter; provisions' read)
local function stockOf(region, item)
    local ok, n = pcall(function() return tonumber(region:getStockOfGood(item, false, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
-- a region's food by kind, the most plentiful first: { { item, n } }, and the total (provisions' foodIn)
local function foodIn(region)
    local kinds, total = {}, 0
    for _, i in ipairs(K.EDIBLE) do
        local n = stockOf(region, i)
        if n > 0 then kinds[#kinds + 1] = { item = i, n = n }; total = total + n end
    end
    table.sort(kinds, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.item < b.item end)
    return kinds, total
end
-- n units of food out of a region's stores, the kinds in the order given. Provisions' proven call,
-- region:consumeGood(item, n, store, false, true, false); it says nothing back, so the stock is read before and
-- after. A NEW TARGET here: the region and the store are another lord's. Called from two places only: the step
-- "take_food" and takeHis below. Returns what was taken (each kind's share is left in its entry as took) and the
-- error if the call threw.
local function takeFood(region, store, n, kinds)
    local left, threw = math.floor(num(n)), nil
    for _, f in ipairs(kinds) do
        if left <= 0 or threw then break end
        local want = math.min(left, f.n)
        if want > 0 then
            local before = stockOf(region, f.item)
            local ok, e = pcall(function() region:consumeGood(f.item, want, store, false, true, false) end)
            if not ok then threw = tostring(e) end
            local got = math.max(0, math.min(want, before - stockOf(region, f.item)))
            if got > 0 then
                left = left - got
                f.n = f.n - got
                f.took = (f.took or 0) + got
            end
        end
    end
    return math.floor(num(n)) - left, threw
end
-- A finished granary (else a finished storehouse) of that lord's in his region, by its path; nil when there is none.
-- Provisions' granary() with the lord in the player's place: one pass over the buildings, then remembered by its
-- path; a region without one is looked through again after K.STORE_GAP_S seconds. Only asked when food is to be
-- TAKEN (TAKE_HIS_FOOD, or the step "take_food"), never for a day that is only reckoned.
local function hisStore(land, lordAddr)
    local W = S.hunger.stores
    local g = W[land.path]
    if g and g.owner == lordAddr then
        if g.path then
            local b = lookup(g.path)
            if b and isA(b, K.BUILDING) then return g.path end
        elseif os.clock() - num(g.at) < K.STORE_GAP_S then
            return nil
        end
    end
    W[land.path] = nil
    local found, second = nil, nil
    local ok, all = pcall(FindAllOf, "SMBuildingMaster")
    if ok and type(all) == "table" then
        for _, b in ipairs(all) do
            if not found and valid(b) and isA(b, K.BUILDING) then
                pcall(function()
                    local kind = int(b.Data.bType)
                    local isGranary = K.GRANARY[kind] == true
                    if not isGranary and not K.STOREHOUSE[kind] then return end
                    if not isGranary and second then return end
                    local own = b.ownerPawn
                    if not (valid(own) and addr(own) == lordAddr) then return end
                    if b.Data.constructed == false then return end
                    local r = b.Region
                    if not (valid(r) and addr(r) == land.addr) then return end
                    local path = pathOf(b)
                    if not path then return end
                    if isGranary then found = path else second = path end
                end)
            end
        end
    end
    found = found or second
    W[land.path] = { path = found, owner = lordAddr, at = os.clock() }
    return found
end
-- One squad as the armies' food needs it, read afresh (plain values; nil when it is no squad of militia, hired men
-- or retinue): { id, type, cid, mark (squadType:companyID, as the records keep it), owner (pawn's address), called
-- (to arms), status, engaged, control, len (its list's length), men }. With today its living men are counted, man
-- by man only when the list's length changed, the squad is or was engaged, or K.RECOUNT_DAYS passed since the last
-- count (S.hunger.count); without today men is the list's length. seen: the survey's entry for it (a hired
-- squad whose own list is empty eats for the people the survey found carrying its number).
local function squadToday(sc, id, seen, today)
    local e = nil
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local q = sc:GetSquad({ Value = id })
        local kind = math.floor(num(q.squadType))
        if kind < 1 or kind > 3 then return end
        local p = q.ownerPawn
        if not valid(p) then return end
        local r = { id = id, type = kind, cid = math.floor(tonumber(q.companyID) or -1), owner = addr(p) }
        r.mark = kind .. ":" .. r.cid
        r.called, r.status = calledUp(q)
        r.engaged = q.isEngaged == true
        r.control = math.floor(num(q.Control))
        local arr = q.unitArr
        local len = #arr
        r.len, r.men = len, len
        if today then
            local C = S.hunger.count
            local c = C[id]
            if len == 0 then
                C[id] = nil
                if kind == 2 and type(seen) == "table" then r.men = math.max(num(seen.men), num(seen.tagged)) end
            elseif c and c.len == len and c.mark == r.mark and not r.engaged and not c.engaged and math.abs(today - c.day) < K.RECOUNT_DAYS then
                r.men = c.men
            else
                local men = 0
                for j = 1, len do
                    local x = arr[j]:get()
                    if valid(x) and x.dead ~= true then men = men + 1 end
                end
                r.men = men
                C[id] = { len = len, men = men, mark = r.mark, day = today, engaged = r.engaged }
            end
        end
        e = r
    end)
    return e
end
-- the survey's squads of each other lord (militia, hired, retinue), by his pawn's address: { address -> { ids } }
local function squadsByLord(sv)
    local by = {}
    for id, q in pairs(sv.squadList) do
        if not q.mine and q.owner and q.type <= 3 then
            local t = by[q.owner]
            if not t then t = {}; by[q.owner] = t end
            t[#t + 1] = id
        end
    end
    for _, t in pairs(by) do table.sort(t) end
    return by
end
-- One lord's army and larder today, as plain values (reads only): { lord, addr, eaters (his squads that eat: called
-- to arms, or hired, with living men; in the order they are fed: his own first, then his hired companies, the
-- dearest last), need (their food a day), atHome (own squads not called to arms: they eat nothing here), peopled
-- (his regions with people: { path, addr, people, food, kinds, left, name, store }, the fullest first), stock (their
-- food together), empty (his regions without people), yield (their food a day) }.
-- ids: his squads' numbers from the survey. full: read the stores and the regions' names though nobody eats (the
-- step "look"). stores: look for a store of his in each peopled region (only when food is to be taken).
local function lordPlan(sc, sv, lord, ids, R, today, full, stores)
    local plan = { lord = lord.key, addr = lord.addr, eaters = {}, peopled = {}, empty = 0, atHome = 0, need = 0, stock = 0, yield = 0 }
    local price = {}
    for _, c in ipairs(lord.companies) do price[c.id] = c.price or 0 end
    for _, id in ipairs(ids or {}) do
        local q = squadToday(sc, id, sv.squadList[id], today)
        if q and q.owner == lord.addr then
            if q.type == 2 or q.called then
                if q.men > 0 then
                    q.need = ration(q.men, R)
                    q.price = q.type == 2 and (price[q.cid] or 0) or -1
                    plan.eaters[#plan.eaters + 1] = q
                    plan.need = plan.need + q.need
                end
            else
                plan.atHome = plan.atHome + 1
            end
        end
    end
    table.sort(plan.eaters, function(a, b)
        local ha, hb = a.type == 2, b.type == 2
        if ha ~= hb then return hb end                   -- his own men first
        if ha then
            if a.price ~= b.price then return a.price < b.price end   -- the cheapest company first, the dearest last
            if a.cid ~= b.cid then return a.cid < b.cid end
        end
        return a.id < b.id
    end)
    for _, land in ipairs(lord.lands or {}) do
        local r = lookup(land.path)
        if r and isA(r, REGION) then
            local his, people = false, 0
            pcall(function() local own = r.ownerPawn; his = valid(own) and addr(own) == lord.addr end)
            if his then
                pcall(function() people = int(r:getNumTotalPopulation()) end)
                if people > 0 then
                    local e = { path = land.path, addr = land.addr, people = people, food = 0, kinds = {} }
                    if full or plan.need > 0 then e.kinds, e.food = foodIn(r) end
                    if full then pcall(function() e.name = r.regionName:ToString() end) end
                    if stores then e.store = hisStore(land, lord.addr) end
                    e.left = e.food
                    plan.peopled[#plan.peopled + 1] = e
                    plan.stock = plan.stock + e.food
                else
                    plan.empty = plan.empty + 1
                end
            end
        end
    end
    table.sort(plan.peopled, function(a, b) if a.food ~= b.food then return a.food > b.food end return a.path < b.path end)
    plan.yield = math.floor(plan.empty * R.landFood + 1e-6)
    return plan
end
-- n units of food really taken out of a lord's village stores, the fullest region first (takeFood: the NEW TARGET).
-- A region with no store of his is only reckoned. A take that falls short of what the stock said was there is the
-- mod's failing, not his men's hunger: the squad stays fed; K.TAKE_FAILS of them in a row and the taking rests for
-- this run (the days are only reckoned then; the step "retry" lets it try again). Returns what was taken.
local function takeHis(plan, n)
    local left, took = math.floor(num(n)), 0
    for _, e in ipairs(plan.peopled) do
        if left <= 0 then break end
        local part = math.min(left, num(e.left))
        if part > 0 then
            e.left, left = e.left - part, left - part
            if e.store and not S.rested.take then
                local r, b = lookup(e.path), lookup(e.store)
                if r and isA(r, REGION) and b and isA(b, K.BUILDING) then
                    local got, threw = takeFood(r, b, part, e.kinds)
                    took = took + got
                    if threw or got < part then
                        S.hunger.takeFails = (S.hunger.takeFails or 0) + 1
                        S.hunger.takeError = threw or ("consumeGood took " .. got .. " of " .. part .. " food")
                        if S.hunger.takeFails >= K.TAKE_FAILS then
                            S.rested.take = S.hunger.takeError
                            note("his food: the taking rests for this run after " .. K.TAKE_FAILS .. " takes in a row that fell short (" ..
                                tostring(S.hunger.takeError) .. "); the days are only reckoned")
                        end
                    else
                        S.hunger.takeFails = 0
                    end
                end
            end
        end
    end
    return took
end
-- `days` days of rations for one lord's army, from a plan. Each squad's day is eaten whole or not at all, in the
-- plan's order: first from the day's yield of his land without people (never kept for the next day), then from
-- his villages' stores. Fed: its hungry days are over. Not fed: one more. commit false: nothing is kept and nothing
-- taken; the answer says what would be. take: the stores' share is taken out of the game (takeHis); else each day
-- is only reckoned against what the stores hold. Returns plain values.
local function lordEat(L, plan, R, today, days, commit, take)
    local H = L.hunger
    local res = { lord = plan.lord, regionsWithPeople = #plan.peopled, regionsWithoutPeople = plan.empty, foodInStores = plan.stock,
        foodADayFromLand = plan.yield, foodNeededADay = plan.need, ownSquadsNotCalledToArms = plan.atHome,
        fed = 0, hungry = 0, weak = 0, starving = 0, taken = 0, squads = {} }
    local state = {}
    for i, q in ipairs(plan.eaters) do
        local rec = H.squads["s" .. q.id]
        local was = (type(rec) == "table" and rec.mark == q.mark and rec.lord == plan.lord) and math.max(0, int(rec.hungry)) or 0
        state[i] = { was = was, hungry = was, ate = "nothing yet" }
    end
    local left = plan.stock
    for _ = 1, days do
        local yield = plan.yield
        if not take then left = plan.stock end           -- only reckoned: nothing left the stores the day before
        for i, q in ipairs(plan.eaters) do
            local st = state[i]
            local fromLand = math.min(q.need, yield)
            local rest = q.need - fromLand
            if rest <= left then
                yield, left = yield - fromLand, left - rest
                if take and rest > 0 then res.taken = res.taken + takeHis(plan, rest) end
                st.hungry = 0
                st.ate = (rest == 0 and "the land") or (fromLand == 0 and "the stores") or "the land and the stores"
            else
                st.hungry, st.ate = st.hungry + 1, "nothing"
            end
        end
    end
    for i, q in ipairs(plan.eaters) do
        local st = state[i]
        if st.hungry == 0 then res.fed = res.fed + 1 else res.hungry = res.hungry + 1 end
        if st.hungry >= R.hungryDays then res.weak = res.weak + 1 end
        if st.hungry >= R.starveDays then res.starving = res.starving + 1 end
        res.squads[i] = { squad = q.id, kind = K.KIND[q.type], company = q.cid >= 0 and q.cid or nil, men = q.men, ration = q.need,
            hungryDaysBefore = st.was, hungryDays = st.hungry, state = hungerWord(st.hungry, R), ate = st.ate, engaged = q.engaged or nil }
        if commit then
            local key = "s" .. q.id
            local rec = H.squads[key]
            if type(rec) ~= "table" or rec.mark ~= q.mark or rec.lord ~= plan.lord then
                rec = { id = q.id, mark = q.mark, lord = plan.lord }
                H.squads[key] = rec
            end
            rec.hungry, rec.men, rec.need, rec.last, rec.day = st.hungry, q.men, q.need, st.ate, today
            rec.weak = st.hungry >= R.hungryDays or nil
            rec.starving = st.hungry >= R.starveDays or nil
            local who = plan.lord .. ": squad " .. q.id .. " (" .. tostring(K.KIND[q.type]) .. ", " .. q.men .. " men)"
            if st.was > 0 and st.hungry == 0 then logLine(L, today, who .. " ate again after " .. st.was .. " hungry day(s)")
            elseif st.was < R.starveDays and st.hungry >= R.starveDays then logLine(L, today, who .. " is starving: hungry day " .. st.hungry)
            elseif st.was < R.hungryDays and st.hungry >= R.hungryDays then logLine(L, today, who .. " is weak with hunger: hungry day " .. st.hungry)
            elseif st.was == 0 and st.hungry > 0 then logLine(L, today, who .. " went without food") end
        end
    end
    return res
end
-- The day's reckoning for every other lord's army: from the bus event day.begin, and from the step "day" (forced:
-- one day more than the calendar brings; the day is not marked as reckoned). commit false: reads only, the answer
-- says what a day would do. Squads that no longer eat (stood down, gone, another lord's now) lose their record:
-- their hunger is over. Returns the answer (plain values), or nil and why not.
local function dayRun(today, forced, commit)
    local R = rules()
    S.hunger.rules = R
    local on, why = eatingOn(R)
    local L = book()
    local H = L.hunger
    local out = { at = os.date("%H:%M:%S"), day = today, forced = forced == true, committed = commit == true, lords = {} }
    if not on then
        out.off = why
        if commit and (next(H.squads) ~= nil or H.day ~= nil) then
            H.squads, H.day = {}, nil                    -- nobody eats: nobody is hungry, and no day is owed later
            S.hunger.lords = {}
            S.hunger.rev = (S.hunger.rev or 0) + 1
            S.hunger.home.due = true
            API.store.save()
        end
        return out
    end
    local days = 1
    if not forced then
        local last = tonumber(H.day)
        if last then days = today - math.floor(last) end
        if days < 0 then days = 1 end                    -- (the calendar went back: an older game was loaded)
        if days == 0 then out.days, out.note = 0, "this day is reckoned already"; return out end
        if days > K.CATCH_UP_DAYS then days = K.CATCH_UP_DAYS end
        if S.fight.on and not S.survey then
            -- no heavy read during a battle of the player's: the day stays owed and is made up after it
            out.days, out.note = 0, "a battle of yours is on and the lords' squads have not been read yet: this day is made up after it"
            return out
        end
    end
    out.days = days
    local pl, sc = player(), squadComp()
    if not (pl and sc) then return nil, "the player's pawn or the squad component was not found" end
    -- the lords' squads: the survey as it stands while it is fresh enough, and whatever there is while a battle of
    -- the player's is on (the heavy read is never made during a battle); the step reads anew
    local sv = takeSurvey(pl, forced and 0 or ((S.fight.on and S.survey) and 1e9 or K.DAY_SURVEY_S))
    if not sv.scanned then return nil, "the squads could not be read" end
    local take = commit and LIVE_WRITES and TAKE_HIS_FOOD and not S.rested.take
    out.foodIsTaken = take == true
    local by = squadsByLord(sv)
    local seen, sums, taken = {}, {}, 0
    for _, lord in ipairs(sv.order) do
        local plan = lordPlan(sc, sv, lord, by[lord.addr], R, today, false, take)
        local res = lordEat(L, plan, R, today, days, commit, take)
        for _, q in ipairs(plan.eaters) do seen["s" .. q.id] = true end
        out.lords[#out.lords + 1] = res
        taken = taken + res.taken
        sums[lord.key] = { day = today, need = plan.need, stock = plan.stock, yield = plan.yield, peopled = #plan.peopled, empty = plan.empty,
            eating = #plan.eaters, atHome = plan.atHome, fed = res.fed, hungry = res.hungry, weak = res.weak, starving = res.starving,
            taken = res.taken }
    end
    if commit then
        for key in pairs(H.squads) do
            if not seen[key] then H.squads[key] = nil end
        end
        if not forced then H.day = today end
        H.totals.days = num(H.totals.days) + days
        if taken > 0 then H.totals.taken = num(H.totals.taken) + taken end
        API.store.save()
        S.hunger.lords = sums
        S.hunger.rev = (S.hunger.rev or 0) + 1
        S.hunger.home.due = true
    end
    return out
end
-- for the step "look": each lord's larder and eating squads now, with each squad's hungry days on record and what
-- a day's reckoning now would give it. Reads only; nothing is kept. Returns { lord's name -> block }.
local function hungerLook(sv, R, today)
    local out = {}
    local sc = squadComp()
    if not sc then return out end
    local L = book()
    local by = squadsByLord(sv)
    for _, lord in ipairs(sv.order) do
        local plan = lordPlan(sc, sv, lord, by[lord.addr], R, today, true, TAKE_HIS_FOOD)
        local res = lordEat(L, plan, R, today, 1, false, false)
        local e = { regionsWithPeople = {}, regionsWithoutPeople = plan.empty, foodInStores = plan.stock, foodADayFromLand = plan.yield,
            foodNeededADay = plan.need, ownSquadsNotCalledToArms = plan.atHome, squadsThatEat = {} }
        for i, p in ipairs(plan.peopled) do
            e.regionsWithPeople[i] = { region = p.name or p.path, people = p.people, food = p.food,
                store = TAKE_HIS_FOOD and (p.store and "found" or "none found: this region's food is only reckoned") or nil }
        end
        for i, s in ipairs(res.squads) do
            e.squadsThatEat[i] = { squad = s.squad, kind = s.kind, company = s.company, men = s.men, ration = s.ration,
                hungryDays = s.hungryDaysBefore, state = hungerWord(s.hungryDaysBefore, R), aDayNowWouldGiveIt = s.ate, engaged = s.engaged }
        end
        out[lord.key] = e
    end
    return out
end

-- ---------------------------------------------------------------- the applier (soldiers that are NOT retainers)
-- is this man one of the core's (a retainer, whose stats the core sets itself)? By the core's own tables, which
-- hold every man it applies to, and by the retinue as last listed.
local function coreMan(key)
    local G = Bridge.G
    if (type(G.statMods) == "table" and G.statMods[key] ~= nil) or (type(G.bonus) == "table" and G.bonus[key] ~= nil) then return true end
    return S.retinueKeys ~= nil and S.retinueKeys[key] == true
end
-- a source's share for a man, by his full name: kept (true) or refused (false). mods nil takes the source off.
local function setMod(key, source, mods)
    local t = S.mods[key]
    if mods == nil then
        if t then
            t[source] = nil
            if next(t) == nil then S.mods[key] = nil end -- (what was written comes off at the next pass)
        end
        return true
    end
    if type(mods) ~= "table" then return false end
    local m = {}
    for _, f in ipairs(STATS) do
        local v = tonumber(mods[f])
        if v and v == v then m[f] = v end
    end
    if not t then t = {}; S.mods[key] = t end
    t[source] = m
    return true
end
local function modTotal(key, f)
    local total = 0
    for _, m in pairs(S.mods[key] or {}) do
        if type(m) == "table" and tonumber(m[f]) then total = total + m[f] end
    end
    if total > MOD_MAX then total = MOD_MAX elseif total < MOD_MIN then total = MOD_MIN end
    return total
end
-- Bridge.soldierMod (see the head of this file)
local function soldierMod(unit, source, mods)
    if type(source) ~= "string" or source == "" then return false end
    if not (valid(unit) and isA(unit, UNIT)) then return false end
    local ok, key = pcall(function() return unit:GetFullName() end)
    if not ok or type(key) ~= "string" then return false end
    if mods ~= nil then
        if coreMan(key) then return false end
        -- a retainer by his role (the core's own read in retinueUnits: role 4), whether or not the core lists him yet
        local retainer = false
        pcall(function() retainer = tonumber(unit.assignedUnitRole) == 4 or tonumber(unit.currentUnitRole) == 4 end)
        if retainer then return false end
    end
    return setMod(key, source, mods)
end
-- NEW FOR THE MOD on these soldiers (the player's militia and hired men, the men of another lord's company): the
-- three stats written on top of the game's own value, by the core's technique for retainers (commands.lua
-- applyBonus). Per man it is remembered what the game's value was (base) and what was written (wrote). At each
-- pass: a value that is still what was written is this file's own, and the base stands; any other value is the
-- game's (it set the stat anew), and becomes the base. So nothing ever stacks, whatever the game does between
-- passes. The share written is the sum of the man's sources (modTotal).
local function applyOne(u, key)
    local st = S.applied[key]
    if not st then
        if not isA(u, UNIT) then return false end        -- the class is checked when a man is first seen
        st = { path = key:match("^%S+%s+(.+)$"), base = {}, wrote = {} }
        S.applied[key] = st
    end
    for _, f in ipairs(STATS) do
        local cur = num(u[f])
        local w = st.wrote[f]
        local ours = w ~= nil and math.abs(cur - w) < 1e-4 * math.max(1, math.abs(w))
        if w ~= nil and not ours then S.resets = (S.resets or 0) + 1 end   -- the game set the stat anew in between
        local base = ours and st.base[f] or cur
        local want = base * (1 + modTotal(key, f))
        st.base[f], st.wrote[f] = base, want
        if math.abs(cur - want) > 1e-6 * math.max(1, math.abs(want)) then
            u[f] = want
            S.writes = (S.writes or 0) + 1
        end
    end
    return true
end
-- the game's own value back, where this file's value still stands (a value the game has set since is left alone)
local function restoreOne(u, st)
    for _, f in ipairs(STATS) do
        local w, base = st.wrote[f], st.base[f]
        if w ~= nil and base ~= nil then
            local cur = num(u[f])
            if math.abs(cur - w) < 1e-4 * math.max(1, math.abs(w)) and math.abs(cur - base) > 1e-6 * math.max(1, math.abs(base)) then
                u[f] = base
                S.writes = (S.writes or 0) + 1
            end
        end
    end
end
-- a source of this file's off a man the core applies to, by his key: plain Lua on the core's own table, which is
-- all Bridge.setStatMod(unit, source, nil) does (provisions' malusOff: the unit itself may be dead or gone)
local function coreModOff(key, source)
    pcall(function()
        local t = Bridge.G.statMods and Bridge.G.statMods[key]
        if type(t) == "table" then t[source] = nil end
    end)
end
-- Everything off: each man this file wrote on is found again by his path and given the game's value back; this
-- plugin's own sources are taken off every man, and entries of men who are gone are dropped (other plugins'
-- sources on men still there stay for the next battle: "hungry" comes off only the men this file set it on, never
-- the player's, whose "hungry" is the provisions plugin's); the retainers lose the core's source "outnumbered"
-- (Bridge.setStatMod(unit, "outnumbered", nil)), and other lords' retainers the core's source "hungry".
local function restoreAll()
    local back, gone = 0, 0
    for key, st in pairs(S.applied) do
        local u = lookup(st.path)
        if u and isA(u, UNIT) then
            local ok = pcall(function() if u.dead ~= true then restoreOne(u, st) end end)
            if ok then back = back + 1 else gone = gone + 1 end
        else
            gone = gone + 1
            S.mods[key] = nil
        end
        S.applied[key] = nil
    end
    for key, t in pairs(S.mods) do
        t.outnumbered, t.holds_back, t.step = nil, nil, nil
        if S.hungryMen[key] then t[K.SOURCE] = nil end
        if next(t) == nil then S.mods[key] = nil end
    end
    S.hungryMen = {}
    for key in pairs(S.hungryRet) do coreModOff(key, K.SOURCE) end
    S.hungryRet = {}
    if next(S.retainers) ~= nil then
        if type(Bridge.retinueUnits) == "function" and type(Bridge.setStatMod) == "function" then
            local ok, list = pcall(Bridge.retinueUnits)
            if ok and type(list) == "table" then
                for _, u in ipairs(list) do
                    pcall(function() if valid(u) and S.retainers[u:GetFullName()] then Bridge.setStatMod(u, "outnumbered", nil) end end)
                end
            end
        end
        S.retainers = {}
    end
    return back, gone
end

-- ---------------------------------------------------------------- lever 1: the battle
-- the help for odds of enemy to own men: nothing below ODDS_FROM to 1, then ODDS_STEP for each multiple above even
local function oddsBonus(enemy, own)
    if own <= 0 or enemy <= 0 then return 0, 0 end
    local odds = enemy / own
    if odds < ODDS_FROM then return 0, odds end
    return math.min(pct("OUTNUMBERED_MAX", 40, 0, 100), ODDS_STEP * (odds - 1)), odds
end
-- Both sides of the player's fight, from one scan (plain values): the fight's regions are where the player's
-- engaged squads stand; the player's side is every rallied squad of the player's there (and every engaged one);
-- the enemy's is every squad the engaged ones fight, and every squad standing in those regions that belongs to
-- the same lord (or is of the same kind: bandits, raiders) as one of them. Should the engaged squads name no foe
-- at this moment, every squad of soldiers there that is not the player's counts.
local function fightCount(squads)
    local c = { regions = {}, mine = {}, own = 0, enemy = 0, ownSquads = 0, enemySquads = 0, engaged = 0 }
    local targets, hostile, anyTarget = {}, {}, false
    for _, q in pairs(squads) do
        if q.mine and q.engaged then
            c.engaged = c.engaged + 1
            if q.region then c.regions[q.region] = true end
            for _, t in ipairs(q.targets or {}) do targets[t] = true end
        end
    end
    for id in pairs(targets) do
        local q = squads[id]
        if q and not q.mine then anyTarget = true; hostile[q.owner or ("type " .. q.type)] = true end
    end
    for id, q in pairs(squads) do
        local here = q.region ~= nil and c.regions[q.region] == true
        if q.mine then
            if q.type <= 3 and q.men > 0 and (q.engaged or (q.rallied and here)) then
                c.mine[id] = q.type
                c.own, c.ownSquads = c.own + q.men, c.ownSquads + 1
            end
        elseif targets[id] or (here and (not anyTarget or hostile[q.owner or ("type " .. q.type)] == true)) then
            c.enemy, c.enemySquads = c.enemy + math.max(q.men, q.tagged), c.enemySquads + 1
        end
    end
    return c
end
-- is a battle of the player's on? The battle watch's own state (plain Lua, Bridge.G.watch.battle.on); nil when
-- the watch is not there
local function watchOn()
    local w = Bridge.G and Bridge.G.watch
    local b = type(w) == "table" and w.battle or nil
    if type(b) ~= "table" then return nil end
    return b.on == true
end
-- Seen live 2026-12-12 21:51: after an autosave made in a battle was loaded, the player's three militia squads stood
-- down (rallied false, unitArr empty) and one still read isEngaged = true, so the watch said "a battle is on"
-- for good. So the watch's word is checked: a battle is on only while a squad of the player's is engaged AND is
-- really in the field (called to arms, or with men in its own list, as hired men have).
-- (Checked 2026-12-13 against the measured fact that the flag `rallied` reads FALSE on a rallied retinue: the test
-- below still holds for it, because a squad in the field has its men in its own list (a stood-down squad's list is
-- empty), and that is the second half of the test. The squad's rallyingStatus is NOT asked here on purpose: after
-- the load described above nobody has measured what it reads, and a status left at "rallied" on an empty squad
-- would bring the stuck battle back.)
local function reallyFighting()
    local sc = squadComp()
    if not sc then return false end
    local any = false
    for _, id in ipairs((playerSquadIds(sc))) do
        if any then break end
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            if q.isEngaged ~= true then return end
            if q.rallied == true or #q.unitArr > 0 then any = true end
        end)
    end
    return any
end
local function battleOn()
    local on = watchOn()
    if on == nil then on = S.busBattle == true end       -- no watch state: the bus events battle.begun / battle.ended alone
    if on then on = reallyFighting() end
    return on
end
-- The squads of other lords that are weak with hunger now, from the records of the day's reckoning (plain Lua, no
-- game read): F.hungry = squad id -> { mods, paths, kind }, for the squads this battle's scan saw (F.foes). Asked
-- at a battle's start and whenever the records changed since (S.hunger.rev: a day passed during the battle). Men
-- who carry this file's "hungry" for a squad that is weak no longer lose it here; the pass's own last loops then
-- put the game's value back on them, or write their other sources alone.
local function hungryRefresh(F)
    F.hungerRev = S.hunger.rev
    F.hungry = {}
    local n = 0
    local R = S.hunger.rules or rules()
    if F.foes and eatingOn(R) and R.hungryMalus > 0 then
        local m = math.min(-MOD_MIN, R.hungryMalus / 100)
        for _, rec in pairs(book().hunger.squads) do
            if type(rec) == "table" and rec.weak == true then
                local id = math.floor(num(rec.id))
                local f = F.foes[id]
                if f and f.mark == rec.mark and f.lord == rec.lord then
                    F.hungry[id] = { mods = { att = -m, def = -m, block = -m }, paths = f.paths, kind = f.kind }
                    n = n + 1
                end
            end
        end
    end
    F.hungrySquads = n
    for key, sid in pairs(S.hungryMen) do
        if not F.hungry[sid] then
            local t = S.mods[key]
            if t then
                t[K.SOURCE] = nil
                if next(t) == nil then S.mods[key] = nil end
            end
            S.hungryMen[key] = nil
        end
    end
    for key, sid in pairs(S.hungryRet) do
        if not F.hungry[sid] then coreModOff(key, K.SOURCE); S.hungryRet[key] = nil end
    end
    if n > 0 then F.idle = false end
end
-- One pass over the fight's soldiers (at its start, then every 3 seconds while it lasts). The player's men in the
-- fight: retainers through the core (Bridge.setStatMod), every other man through the source "outnumbered". The
-- men of the companies that hold back: the source "holds_back". The men of other lords' squads that are weak
-- with hunger: the source "hungry" (a man the core applies to, another lord's retainer, through the core). Then
-- every man another plugin registered (Bridge.soldierMod), and every man whose last source has gone. While
-- LIVE_WRITES is false the men are counted once and nothing is written.
local function fightPass(F)
    if F.hungerRev ~= S.hunger.rev then hungryRefresh(F) end
    if F.idle and next(S.mods) == nil and next(S.applied) == nil then return end
    if not LIVE_WRITES and F.counted then return end
    local sc = squadComp()
    if not sc then return end
    F.passes = (F.passes or 0) + 1
    if not F.retinue or F.passes % 10 == 0 then
        F.retinue, F.retinueKnown = retinueSet()
        S.retinueKeys = F.retinue
    end
    local c = { own = 0, retainers = 0, heldBack = 0, hungry = 0, hungryRetainers = 0, others = 0, skipped = 0 }
    local touched = {}
    if F.bonus > 0 then
        -- the player's squads that have come into the fight since (the list grows, it never shrinks)
        for _, id in ipairs((playerSquadIds(sc))) do
            if not F.mine[id] then
                pcall(function()
                    if sc:IsValidSquad({ Value = id }) ~= true then return end
                    local q = sc:GetSquad({ Value = id })
                    if not (calledUp(q)) then return end
                    local kind = math.floor(num(q.squadType))
                    if kind < 1 or kind > 3 then return end
                    local engaged = q.isEngaged == true
                    local r = q.currentRegion
                    local ra = isRegion(r) and addr(r) or nil
                    if engaged and ra then F.regions[ra] = true end
                    if engaged or (ra and F.regions[ra]) then F.mine[id] = kind end
                end)
            end
        end
        local mods = { att = F.bonus, def = F.bonus, block = F.bonus }
        for id, kind in pairs(F.mine) do
            eachMan(sc, id, nil, function(u)
                local key = u:GetFullName()
                if F.retinue[key] then
                    -- a retainer: only ever through the core's shared applier
                    if LIVE_WRITES and type(Bridge.setStatMod) == "function" then
                        Bridge.setStatMod(u, "outnumbered", mods)
                        S.retainers[key] = true
                    end
                    c.retainers = c.retainers + 1
                elseif kind == 3 or not F.retinueKnown or coreMan(key) then
                    c.skipped = c.skipped + 1            -- a retinue squad's man the core does not list: left alone
                else
                    if LIVE_WRITES then
                        setMod(key, "outnumbered", mods)
                        applyOne(u, key)
                        touched[key] = true
                    end
                    c.own = c.own + 1
                end
            end)
        end
    end
    for id, m in pairs(F.malus) do
        eachMan(sc, id, m.paths, function(u)
            local key = u:GetFullName()
            if F.retinue[key] or not F.retinueKnown or coreMan(key) then c.skipped = c.skipped + 1; return end
            if LIVE_WRITES then
                setMod(key, "holds_back", m.mods)
                applyOne(u, key)
                touched[key] = true
            end
            c.heldBack = c.heldBack + 1
        end)
    end
    -- the men of other lords' squads that are weak with hunger. A man the core applies to (it lists every
    -- region's retinue, other lords' too, and writes those men's stats itself): only ever through the core. A
    -- retinue squad's man the core does not list: left alone. Every other man: this file's applier, where
    -- "hungry" and "holds_back" add up (modTotal) and come off each on its own.
    for id, m in pairs(F.hungry or {}) do
        eachMan(sc, id, m.paths, function(u)
            local key = u:GetFullName()
            if F.retinue[key] or (type(Bridge.G.bonus) == "table" and Bridge.G.bonus[key] ~= nil) then
                if LIVE_WRITES and type(Bridge.setStatMod) == "function" then
                    Bridge.setStatMod(u, K.SOURCE, m.mods)
                    S.hungryRet[key] = id
                end
                c.hungryRetainers = c.hungryRetainers + 1
            elseif m.kind == 3 or not F.retinueKnown or coreMan(key) then
                c.skipped = c.skipped + 1
            else
                if LIVE_WRITES then
                    setMod(key, K.SOURCE, m.mods)
                    S.hungryMen[key] = id
                    applyOne(u, key)
                    touched[key] = true
                end
                c.hungry = c.hungry + 1
            end
        end)
    end
    if LIVE_WRITES then
        -- the men other plugins registered, found again by their paths; entries of men who are gone are dropped
        for key in pairs(S.mods) do
            if not touched[key] then
                local u = lookup(key:match("^%S+%s+(.+)$"))
                if u and isA(u, UNIT) then
                    local dead = true
                    pcall(function() dead = u.dead == true end)
                    if not dead and not coreMan(key) then
                        local ok = pcall(applyOne, u, key)
                        if ok then c.others = c.others + 1 end
                    end
                else
                    S.mods[key] = nil
                    S.applied[key] = nil
                end
            end
        end
        -- a man whose last source was taken off: the game's value back
        for key, st in pairs(S.applied) do
            if S.mods[key] == nil then
                local u = lookup(st.path)
                if u and isA(u, UNIT) then pcall(function() if u.dead ~= true then restoreOne(u, st) end end) end
                S.applied[key] = nil
            end
        end
    end
    F.counted = c
end
local function fightBegin()
    local F = { on = true, began = os.date("%H:%M:%S"), at = os.clock(), regions = {}, mine = {}, malus = {}, bonus = 0, odds = 0,
        own = 0, enemy = 0, passes = 0, idle = true, heldBackSquads = 0, hungrySquads = 0 }
    S.fight = F
    local pl, sc = player(), squadComp()
    if not (pl and sc) then F.problem = "the player's pawn or the squad component was not found"; return end
    local L = book()
    local wantBonus = setting("OUTNUMBERED", true) ~= false
    local anyWeak = false
    if eatingOn(S.hunger.rules) then
        for _, rec in pairs(L.hunger.squads) do
            if type(rec) == "table" and rec.weak == true then anyWeak = true; break end
        end
    end
    if not wantBonus and next(L.unpaid) == nil and next(L.bought) == nil and not anyWeak then
        F.problem = "nothing of this plugin's to do: OUTNUMBERED is off, no company is unpaid or bought and no squad is weak with hunger"
        fightPass(F)                                     -- (other plugins' sources, if any)
        return
    end
    local mine = addr(pl)
    local _, set = playerSquadIds(sc)
    local squads = scanSquads(sc, set, mine)
    local c = fightCount(squads)
    F.regions, F.mine, F.own, F.enemy, F.ownSquads, F.enemySquads = c.regions, c.mine, c.own, c.enemy, c.ownSquads, c.enemySquads
    if wantBonus then F.bonus, F.odds = oddsBonus(c.enemy, c.own) end
    -- the companies of other lords that hold back (unpaid or bought), wherever they stand
    local cal = calendar()
    local keys = {}
    for _, p in ipairs(otherLords(mine)) do local a = addr(p); if a then keys[a] = lordKey(p) end end
    local held = 0
    for id, q in pairs(squads) do
        if not q.mine and q.type == 2 and q.cid >= 0 and q.owner and keys[q.owner] then
            local hold = stateOf(L, q.cid, keys[q.owner], cal and cal.day or nil).hold
            if hold > 0 then
                F.malus[id] = { mods = { att = -hold, def = -hold, block = -hold }, paths = q.paths, company = q.cid }
                held = held + 1
            end
        end
    end
    F.heldBackSquads = held
    -- every squad of another lord's that this scan saw (militia, hired, retinue), for the hunger malus: who is weak
    -- with hunger is asked of the day's records now and again whenever they change while the battle lasts. A lord's
    -- name is the survey's (the records are kept under it), else his pawn's.
    local known = S.survey and S.survey.lords or {}
    F.foes = {}
    for id, q in pairs(squads) do
        if not q.mine and q.type <= 3 and q.owner and keys[q.owner] then
            local lord = known[q.owner]
            F.foes[id] = { mark = q.type .. ":" .. q.cid, lord = lord and lord.key or keys[q.owner], paths = q.paths, kind = q.type }
        end
    end
    hungryRefresh(F)
    F.idle = F.bonus <= 0 and held == 0 and F.hungrySquads == 0
    note("battle: your " .. F.own .. " men in " .. tostring(F.ownSquads) .. " squads against " .. F.enemy .. " in " .. tostring(F.enemySquads) ..
        "; odds " .. round(F.odds, 2) .. ", bonus " .. round(F.bonus * 100) .. "%; " .. held .. " squads of companies hold back; " ..
        F.hungrySquads .. " squads are weak with hunger" .. (LIVE_WRITES and "" or " (LIVE_WRITES is false: nothing is written)"))
    fightPass(F)
end
local function fightEnd(why)
    local F = S.fight
    local back, gone = restoreAll()
    S.lastFight = { began = F.began, ended = os.date("%H:%M:%S"), why = why, own = F.own, enemy = F.enemy, odds = round(F.odds, 2),
        bonusPct = round(num(F.bonus) * 100), heldBackSquads = F.heldBackSquads, hungrySquads = F.hungrySquads, passes = F.passes,
        soldiers = F.counted, restored = back, goneBeforeRestore = gone }
    S.fight = { on = false }
    if back + gone > 0 then note("battle over (" .. tostring(why) .. "): the game's values back on " .. back .. " men, " .. gone .. " were gone") end
end
local function battleTick()
    local on = battleOn()
    if on and not S.fight.on then fightBegin()
    elseif not on and S.fight.on then fightEnd("the battle is over")
    elseif S.fight.on then fightPass(S.fight) end
end

-- ---------------------------------------------------------------- lever 3: the purse's month, the clamp, the hires
-- A lord's silver in the game down to his purse: changeSilver(-n) on his pawn (diplomacy's call; with a negative
-- amount on a lord proven 2026-12-12 21:29). Only downward. go false: only says what it would do.
local function clampLord(p, purse, go)
    local have, to = silverOf(p), math.max(0, math.floor(num(purse)))
    local what = { silverBefore = have, purse = to, by = math.max(0, have - to), done = false }
    if what.by <= 0 then what.why = "his silver is not above his purse"; return what end
    what.call = "lord:changeSilver(" .. (-what.by) .. ")"
    if not go then return what end
    note("clamp: calling " .. what.call .. " (silver " .. have .. ", purse " .. to .. ")")
    local ok, e = pcall(function() p:changeSilver(-what.by) end)
    if not ok then what.error = tostring(e) end
    what.silverAfter = isPawn(p) and silverOf(p) or nil
    what.done = ok and what.silverAfter ~= nil and what.silverAfter < have
    return what
end
-- The month's accounting for every lord with a purse of this file's (0.4.0: the baron; see EQUAL.purseFor): his
-- purse earns, and every company of his is paid its full price again.
-- commit false: nothing is written, the answer says what would be. forced: run from the step, not at a month's
-- turn (the month is not marked as done).
local function monthRun(idx, months, commit, forced)
    local pl = player()
    if not pl then return nil, "the player's pawn was not found" end
    local sv = takeSurvey(pl, 0)                         -- (lords and hires never seen are booked here first)
    if not sv.scanned then return nil, "the squads could not be read" end
    local L = book()
    local out = { at = os.date("%H:%M:%S"), month = idx, months = months, forced = forced == true, committed = commit == true, lords = {} }
    for _, lord in ipairs(sv.order) do
        local rec = L.lords[lord.key]
        -- (a lord first seen in this very month has paid from his starting purse: not charged again at its turn)
        local fresh = type(rec) == "table" and rec.month == idx and not forced
        if not EQUAL.purseFor(lord.key) then
            -- (0.4.0: no purse of this file's for him. Said in the answer, charged nothing)
            out.notCharged = out.notCharged or {}
            out.notCharged[#out.notCharged + 1] = lord.key
        elseif not fresh then
            local e = lordMonth(L, lord, months)
            if commit then lordCommit(L, e, idx) end
            out.lords[#out.lords + 1] = { lord = e.lord, regions = e.regions, peopled = e.peopled, income = e.income, purseBefore = e.purseBefore, purseAfter = e.purseAfter,
                paid = #e.paid, unpaid = #e.unpaid, unpaidCompanies = e.unpaid, silver = e.silver, silverAbovePurse = e.over }
        end
    end
    if commit then
        if not forced then
            L.lastMonth = idx
            L.left = { month = idx, by = {} }            -- "left this month" starts anew
            pcall(EQUAL.raisedMonth, L, sv, idx)         -- (the pay of companies this mod made: nothing while none was made)
        end
        for _, o in ipairs(out.lords) do
            logLine(L, sv.day, o.lord .. ": purse " .. o.purseBefore .. " -> " .. o.purseAfter .. " (" .. o.regions .. " regions, " .. tostring(o.peopled or o.regions) .. " with a village, " .. o.income ..
                " a month), paid " .. o.paid .. ", unpaid " .. o.unpaid)
        end
        API.store.save()
        S.home.rebuild = true
        syncPurses()                                     -- (the look's clamp brings his silver down to the new purse)
    end
    return out
end
-- from the look, when a month may have turned (flagged by month.begin, day.jump, a load, the plugin's start)
local function monthCheck()
    local coin = setting("HONEST_COIN", true) ~= false
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    if not coin and not feed then S.acct.check = false; return end
    local cal = calendar()
    local pl = cal and player() or nil
    if not pl then return end                            -- the menu or a loading screen: asked again at the next look
    S.acct.check = false
    local L = book()
    local idx = cal.idx
    if coin and L.lastMonth == nil then
        -- the first look at this game: every lord is seen for the first time (takeSurvey gives each his purse and
        -- pays his companies from it); no month's income yet
        takeSurvey(pl, 0)
        L.lastMonth = idx
        API.store.save()
        S.acct.last = { at = os.date("%H:%M:%S"), month = idx, firstLook = true }
        note("honest coin: first look at this game's lords (month " .. idx .. ")")
    elseif coin and idx > num(L.lastMonth) then
        local months = math.min(CATCH_UP, idx - math.floor(num(L.lastMonth)))
        local out, why = monthRun(idx, months, true, false)
        if not out then S.acct.check = true; error(why or "the month's accounting could not run") end   -- (asked again at the next look)
        S.acct.last = out
        note("honest coin: the accounting for month " .. idx .. " (" .. months .. " month(s)) for " .. #out.lords .. " lords")
    elseif not S.lordSeen or S.fedMonth ~= idx then
        takeSurvey(pl, 0)                                -- after a start or a load, and once a month: the lords, their lands, squads and men
    end
    S.fedMonth = idx
end
-- a buy-off the claims plugin made since the last look, from its own record of its last click (plain Lua,
-- Bridge.G.claims.lastResult): the silver its payment added to the claimant's treasury. nil when there is none.
local function claimsPayment()
    local r = nil
    pcall(function()
        local c = Bridge.G.claims and Bridge.G.claims.lastResult
        if type(c) ~= "table" or c == S.claimsSeen then return end
        S.claimsSeen = c
        local w = c.what
        if c.kind == "buy_off" and c.ok == true and type(w) == "table" and type(w.silver) == "table" and type(w.silver.lord) == "table" then
            local b, a = tonumber(w.silver.lord.before), tonumber(w.silver.lord.after)
            if b and a and a > b then r = { amount = a - b } end
        end
    end)
    return r
end
-- Every look: each other lord's silver (his pawn by its remembered path: one number a lord). Silver that reached
-- him from the player through the claims plugin is his: into the purse first. Silver above the purse is brought
-- down to it at once (CLAMP_TREASURY and LIVE_WRITES; at most one clamp a lord a look). A fall in his silver, or a
-- company in the game's list not seen before, is a sign that he hired: the lords' armies are read again (at most
-- every HIRE_CHECK_S seconds, never during a battle) and the new company is booked at its full price.
local function coinTick()
    local coin = setting("HONEST_COIN", true) ~= false
    local feed = setting("FEED_HIS_ARMY", true) ~= false
    if not coin and not feed then return end
    local list = S.lordSeen
    if not list then return end
    if coin then
        local pay = claimsPayment()
        local clampOn = LIVE_WRITES and setting("CLAMP_TREASURY", true) ~= false and not S.rested.clamp
        for _, e in ipairs(list) do
            local p = lookup(e.path)
            if p and isA(p, PAWN) then
                local s, prev = silverOf(p), e.silver
                if prev ~= nil and s ~= prev then
                    if pay and not pay.used and s - prev == pay.amount then
                        pay.used = true
                        local L = book()
                        local rec = L.lords[e.key]
                        if type(rec) == "table" and EQUAL.purseFor(e.key) then   -- (a lord without a purse of this file's keeps it anyway: nothing clamps him)
                            rec.purse, rec.gifts = num(rec.purse) + pay.amount, num(rec.gifts) + pay.amount
                            e.purse = math.max(0, math.floor(rec.purse))
                            local cal = calendar()
                            logLine(L, cal and cal.day or nil, e.key .. ": " .. pay.amount .. " silver from you (the claims plugin's buy-off) counted into his purse")
                            API.store.save()
                            note("honest coin: " .. pay.amount .. " silver you paid " .. e.key .. " is counted into his purse")
                        end
                    elseif s < prev then
                        S.hireCheck = true               -- (only a sign that he may have hired, never a measure of what it cost)
                    end
                end
                e.over = (e.purse ~= nil and s > e.purse) and (s - e.purse) or 0
                if e.over > 0 and clampOn then
                    local w = clampLord(p, e.purse, true)
                    if w.done then
                        e.clamps, e.clamped = e.clamps + 1, e.clamped + w.by
                        s = w.silverAfter
                        e.over = math.max(0, s - e.purse)
                        e.clampError, S.clampFails = nil, 0
                        local rec = book().lords[e.key]
                        if type(rec) == "table" then rec.clamped = num(rec.clamped) + w.by end   -- (on disk with the next save)
                    else
                        e.clampError = w.error or "his silver stood unchanged after changeSilver"
                        S.clampFails = (S.clampFails or 0) + 1
                        if S.clampFails >= 5 then
                            S.rested.clamp = e.clampError
                            note("clamp: rested for this run after 5 failures in a row (" .. tostring(e.clampError) .. ")")
                        end
                    end
                end
                e.silver = s
            else
                e.silver = nil                           -- his pawn is not found by its path: the lords are read again
                S.hireCheck = true
            end
        end
        if pay and not pay.used then
            note("honest coin: a buy-off by the claims plugin (" .. pay.amount .. " silver) could not be matched to a lord's treasury: it is in no purse")
        end
    end
    if (S.ticks or 0) % HIRED_LOOK_TICKS == 0 then
        local hired = readHired()
        if hired then
            for id in pairs(hired) do
                if not (S.hiredSeen and S.hiredSeen[id]) then S.hireCheck = true end
            end
        end
    end
    if S.hireCheck and not S.fight.on and not battleOn() and os.clock() - (S.hireAt or 0) >= HIRE_CHECK_S then
        local pl = player()
        if pl then
            S.hireCheck, S.hireAt = false, os.clock()
            takeSurvey(pl, 0)
        end
    end
end

-- ---------------------------------------------------------------- unpaid companies and starving squads are sent home
-- ONE game call that asks the game to disband ONE squad of another lord's ("If one of the unit is disbanded, the
-- whole company gets disbanded": the game's own help text; measured 2026-12-12 on hired squads: one call removes
-- one squad, which is invalid about 3 s later). The handle is passed as { Value = id }, as IsValidSquad and
-- GetSquad take it. The ways, from ManorLords.hpp:
--   via "pawn":      APawnCPP:disbandSquad(FSquadHandle squadID), called on the pawn of the lord whose squad it is
--                    (PROVEN on hired squads; on a lord's OWN militia or retinue it is a NEW TARGET: the step "own_home")
--   via "component": USquadComponent:RequestDisbandSquad(FSquadHandle Squad) (never run)
--   via "skill":     USquadComponent:SetSkillActive(FSquadHandle squadID, ESkillType Disband = 0, true, false): the
--                    call that stands the player's own squad down (provisions; PROVEN on the player's retinue only).
--                    Offered by the step "own_home" alone, for another lord's own squad (a NEW TARGET)
-- Called from four places only: the steps "send_home" and "own_home", homeTick and starveTick below. Returns ok
-- (the call returned), what.
--
-- WHAT THE GAME'S OWN CODE SAYS (2026-12-13, read from the decompiled program, C_lords_and_war.md section 1 and
-- its second reading; untested in play; NOTHING BELOW WAS CHANGED ON THE STRENGTH OF IT):
--   * The game's help text quoted above is true of the game's own door, not of the via "pawn": for a company the
--     game uses the dismissal by company number (from the lord's own step when he has no use for his army; from
--     the Disband skill, skill 0, on ONE squad whose companyID is in the hired list; and when the last squad of a
--     company has fled). lord:disbandSquad it uses for militia and retinue only, never for a company.
--   * So a company must be sent home by the Disband skill on one squad, never squad by squad: a squad-by-squad
--     disband leaves the company's record in engine.hiredMercs, and its full pay, while any squad is left. (The
--     pay quest's repeat is cleared by the game once no squad of the company stands.)
--   * UNTIL 0.3.0 THIS FILE DISBANDED SINGLE SQUADS OF A HIRED COMPANY, in two places: homeTick (an unpaid
--     company: one squad a look through SEND_HOME_VIA = "pawn", the next squad at the next look, up to HOME_CALLS
--     calls) and starveTick (one starving hired squad through the same call).
--   * 0.4.0: NO LONGER (EQUAL.SQUAD_BY_SQUAD = false; true brings it back). From the look a hired company now goes
--     home only by the game's own door, the Disband skill on ONE squad (the via "skill" below), which dismisses the
--     whole company: its record, its pay and every squad. For us that is a proven call on a NEW TARGET (proven on
--     the player's own retinue only), so the look uses it only once EQUAL.DISMISS_PROVEN is true, after the manual
--     step "dismiss_company" has passed with the player watching. Until then: an unpaid company only holds back,
--     a starving hired squad only keeps its malus. EQUAL.hiredVia says which of the three it is.
--     The steps "send_home" (one squad, lord:disbandSquad) and "own_home" are as they were: manual, one call each.
--
-- WHAT ANOTHER MOD MEASURED (2026-12-13, Manor Lords Co-op 0.2.9, made for this game version; knowledge\mods\
-- manor-lords-coop.md "dangerous, slow or useless", knowledge\techniques\squad-orders-from-lua.md). Nothing here was
-- changed on the strength of it: what the calls below do in the live game is as it was proven on 2026-12-12.
--   * Ending a whole hired company: pawn:removeSquad(handle) on a hired squad left the company's record and its pay
--     contract behind (coop.lua 1413 to 1418); the Disband skill ended it properly:
--     SquadComponent:SetSkillActive(handle, 0, true, TRUE). Their fourth argument is TRUE; the via "skill" below
--     passes FALSE (with false the game applies its own "is this allowed" test first, by their notes). Which of the
--     two the lords' squads need is NOT known: do not change it without a watched test (the live look "disband
--     skill, fourth argument", in research and in the report of 2026-12-13).
--   * This file never calls removeSquad or RequestRemoveSquad, the two calls those findings are about. Whether
--     lord:disbandSquad, our proven way, leaves the company in engine.hiredMercs with its pay contract after its
--     last squad is gone has not been looked at (the same live look): homeTick takes "no squad stands" for gone.
--   * A squad taken away while a torch one of its men threw is still in the air crashed the game; men setting fires
--     show nothing on the squad (not engaged, no target), and under a pause the torch hangs in the air. That was
--     RequestRemoveSquad. No field says "a torch is in the air", so no test for it stands here; what stands is
--     what was there: never a squad engaged or fleeing, never during a battle of the player's. Should a removal
--     ever be added to this file: halt first, 4 seconds of RUNNING game time, then only if it is not fighting.
--   * Never an order for a squad with no men (a move order to one crashed, coop.lua 609 to 610): adopted below
--     for the disbanding too (what.empty; refused before any call).
--   * Orders for another lord's squad go through that lord's own pawn: the via "pawn" does, and every caller has
--     checked that the squad's ownerPawn is that lord.
local function gameSendHome(sc, lord, squad, via, info)
    info = info or {}
    local what = { via = via, squad = squad, company = info.company, lord = info.lord, men = info.men }
    -- (never a call on a squad with no men: nothing to send home, and an order to an empty squad is a known crash of
    -- the game's. "No men" is: its own list is empty AND the last survey found nobody carrying its number; a hired
    -- squad whose list is empty while people carry its number is NOT empty, and a squad that cannot be read, or with
    -- no survey to ask, is not refused. So this guard only ever adds a no where there is nobody to send.)
    if valid(sc) and EQUAL.men(sc, squad) == 0 then
        what.refused, what.empty = "the squad has no men: no call is made on an empty squad", true
        return false, what
    end
    if via == "pawn" then
        if not isPawn(lord) then return false, { refused = "the pawn of the lord whose squad it is was not found" } end
        what.call = "lord:disbandSquad({ Value = " .. squad .. " })"
    else
        if not valid(sc) then return false, { refused = "the squad component was not found" } end
        -- (info.skip: the fourth argument, bSkipAvailabilityCheck. false unless the caller says true: the step
        -- "dismiss_company" with { skip = true }, or the look with EQUAL.DISMISS_SKIP)
        if via == "skill" then what.call = "SquadComponent:SetSkillActive({ Value = " .. squad .. " }, 0 (Disband), true, " .. tostring(info.skip == true) .. ")"
        else what.call = "SquadComponent:RequestDisbandSquad({ Value = " .. squad .. " })" end
    end
    note("send home: calling " .. what.call .. " (company " .. tostring(what.company) .. ", squad " .. squad .. ", lord " ..
        tostring(what.lord) .. ", men " .. tostring(what.men) .. ")")
    local ok, e = pcall(function()
        if via == "pawn" then lord:disbandSquad({ Value = squad })
        elseif via == "skill" then sc:SetSkillActive({ Value = squad }, 0, true, info.skip == true)
        else sc:RequestDisbandSquad({ Value = squad }) end
    end)
    if not ok then what.error = tostring(e) end
    pcall(function() what.squadStillThere = sc:IsValidSquad({ Value = squad }) == true end)
    note("send home: " .. (ok and "the call returned" or ("the call failed: " .. tostring(e))) .. "; right after it the squad is " ..
        (what.squadStillThere and "still there" or "gone"))
    return ok, what
end
-- how a company's squads stand now (ids looked up afresh): the squads of this company that are still there and
-- still the lord's, whether one of them is engaged or fleeing, the living men in their lists
local function companyStanding(sc, cid, lordAddr, ids)
    local standing, busy, men = {}, false, 0
    for _, id in ipairs(ids or {}) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            if math.floor(tonumber(q.companyID) or -1) ~= cid or math.floor(num(q.squadType)) ~= 2 then return end
            local p = q.ownerPawn
            if not (valid(p) and addr(p) == lordAddr) then return end     -- never a squad that is not that lord's
            if q.isEngaged == true or math.floor(num(q.Control)) == FLEEING then busy = true end
            local arr = q.unitArr
            for j = 1, #arr do local x = arr[j]:get(); if valid(x) and x.dead ~= true then men = men + 1 end end
            standing[#standing + 1] = id
        end)
    end
    return standing, busy, men
end
-- is the automatic path on? Returns on, and its state in words (for fair_fight_status)
local function homeState()
    if not LIVE_WRITES then return false, "off: LIVE_WRITES is false" end
    if not SEND_HOME_PROVEN then return false, "off: SEND_HOME_PROVEN is false (the step send_home has not passed in the game yet)" end
    if setting("SEND_HOME_UNPAID", true) == false then return false, "off: the setting SEND_HOME_UNPAID" end
    if setting("HONEST_COIN", true) == false then return false, "off: the setting HONEST_COIN is off (no company counts as unpaid)" end
    local via, why = EQUAL.hiredVia()
    if not via then return false, "off: " .. tostring(why) end
    if S.home.rested then return false, "rested for this run: " .. tostring(S.home.rested) end
    return true, "on"
end
-- a company has left after a call of this file's: counted for the run and for the month, and forgotten
local function homeGone(item)
    local H = S.home
    H.sentRun = (H.sentRun or 0) + 1
    local cal = calendar()
    local L = book()
    if cal then
        if type(L.left) ~= "table" or L.left.month ~= cal.idx or type(L.left.by) ~= "table" then L.left = { month = cal.idx, by = {} } end
        L.left.by[item.lord] = int(L.left.by[item.lord]) + 1
    end
    local k = tostring(item.id)
    L.unpaid[k], L.companies[k], L.bought[k] = nil, nil, nil
    logLine(L, cal and cal.day or nil, item.lord .. ": company " .. item.id .. " (" .. tostring(item.men) .. " men, " .. tostring(item.why) ..
        ") left after " .. item.calls .. " call(s)")
    API.store.save()
    S.survey = nil
    note("send home: company " .. item.id .. " of " .. item.lord .. " (" .. tostring(item.why) .. ") has left")
end
-- From the look: at most ONE company a look, never while a battle of the player's is on, never a company with a
-- squad engaged or fleeing. One call on one squad; at the next look, if squads of the company still stand, its
-- next squad, at most HOME_CALLS calls; then the company "would not leave" for this run and holds back instead.
-- A call that throws rests the whole path for the run (the step "retry" clears it).
local function homeTick()
    local H = S.home
    local on, state = homeState()
    H.state = state
    if not on then return end
    if S.fight.on or battleOn() then H.state = "waiting for a battle of yours to end"; return end
    if H.rebuild then
        local L = book()
        H.queue = {}
        if next(L.unpaid) == nil then H.rebuild = false; H.state = "on: no company is unpaid"; return end
        local pl = player()
        local cal = calendar()
        if not (pl and cal) then return end
        H.rebuild = false
        local sv = takeSurvey(pl, ROSTER_S)
        H.rebuild = false                                -- (the survey's own bookkeeping may have asked again: this is that rebuild)
        for _, lord in ipairs(sv.order) do
            for _, c in ipairs(lord.companies) do
                local st = stateOf(L, c.id, lord.key, cal.day)
                -- (a company this mod made itself, numbers from EQUAL.FIRST_ID: never sent home by the look. Disbanding
                -- a made squad is a new target; unpaid, it only holds back)
                if st.out and not H.stuck[c.id] and c.id < EQUAL.FIRST_ID then
                    local ids = {}
                    for i, id in ipairs(c.squads) do ids[i] = id end
                    H.queue[#H.queue + 1] = { id = c.id, lord = lord.key, lordAddr = lord.addr, squads = ids, men = c.men, calls = 0, tried = {},
                        why = "unpaid" }
                end
            end
        end
    end
    local item = H.queue[1]
    if not item then H.state = "on: nothing to do"; return end
    H.state = "on: " .. #H.queue .. " companies to send home"
    local sc = squadComp()
    if not sc then return end
    local standing, busy, men = companyStanding(sc, item.id, item.lordAddr, item.squads)
    local hired = readHired()
    if #standing == 0 or (hired ~= nil and hired[item.id] == nil) then
        table.remove(H.queue, 1)
        if item.calls > 0 then homeGone(item) end        -- (gone with no call of ours: the game's own doing, not counted)
        return
    end
    if busy then                                         -- engaged or fleeing: not now; the next company gets its turn
        table.remove(H.queue, 1)
        H.queue[#H.queue + 1] = item
        return
    end
    -- 0.4.0: the way. "skill": the Disband skill on ONE squad, which dismisses the whole company (the game acts some
    -- seconds after the call, so the company is looked at again only K.STARVE_WAIT_S later; at most
    -- EQUAL.DISMISS_CALLS calls, each on another squad). "pawn" (only with EQUAL.SQUAD_BY_SQUAD): one squad a look.
    local via = EQUAL.hiredVia()
    if not via then return end                           -- (homeState has said why)
    local whole = via == "skill"
    if whole and item.calls > 0 and os.clock() - num(item.at) < K.STARVE_WAIT_S then return end
    local squad = nil
    for _, id in ipairs(standing) do if not item.tried[id] then squad = id; break end end
    if item.calls >= (whole and EQUAL.DISMISS_CALLS or HOME_CALLS) or not squad then
        H.stuck[item.id] = true
        table.remove(H.queue, 1)
        note("send home: company " .. item.id .. " of " .. item.lord .. " would not leave after " .. item.calls .. " call(s): it holds back instead")
        return
    end
    local pl = player()
    local lord = pl and lordPawn(addr(pl), item.lordAddr) or nil
    item.calls, item.tried[squad], item.men, item.at = item.calls + 1, true, men, os.clock()
    H.calls = (H.calls or 0) + 1
    H.calledTick = S.ticks                               -- (one disband call a look: starveTick waits for the next)
    local ok, what = gameSendHome(sc, lord, squad, via, { company = item.id, lord = item.lord, men = men, skip = whole and EQUAL.DISMISS_SKIP == true })
    H.lastCall = { at = os.date("%H:%M:%S"), ok = ok == true, what = what }
    if what.error then
        H.rested = what.error
        note("send home: rested for this run (the call failed: " .. tostring(what.error) .. ")")
    elseif what.empty then
        -- an empty squad: no call was made. It counts as tried, so the next look takes the company's next squad
        item.calls, H.calls = item.calls - 1, H.calls - 1
    elseif what.refused then
        H.stuck[item.id] = true
        table.remove(H.queue, 1)
    end
end
-- Starving squads go home (the player's rule: after starveDays hungry days in a row, when provisions'
-- STAND_DOWN_WHEN_STARVING is on). Is that path on? Returns on, and its state in words.
local function starveState()
    if not LIVE_WRITES then return false, "off: LIVE_WRITES is false" end
    if not SEND_HOME_PROVEN then return false, "off: SEND_HOME_PROVEN is false" end
    local R = S.hunger.rules or rules()
    local on, why = eatingOn(R)
    if not on then return false, "off: " .. tostring(why) end
    if not R.standDown then return false, "off: starving squads stay in the field (the Provisions setting STAND_DOWN_WHEN_STARVING is off)" end
    if S.hunger.home.rested then return false, "rested for this run: " .. tostring(S.hunger.home.rested) end
    return true, "on"
end
-- a starving squad has gone home after a call of this file's: counted for the run and the month, its record dropped
local function starveGone(item)
    local Q = S.hunger.home
    Q.sentRun = (Q.sentRun or 0) + 1
    local cal = calendar()
    local L = book()
    local H = L.hunger
    if cal then
        if type(H.left) ~= "table" or H.left.month ~= cal.idx or type(H.left.by) ~= "table" then H.left = { month = cal.idx, by = {} } end
        H.left.by[item.lord] = int(H.left.by[item.lord]) + 1
    end
    H.totals.wentHome = num(H.totals.wentHome) + 1
    H.squads["s" .. item.id] = nil
    logLine(L, cal and cal.day or nil, item.lord .. ": squad " .. item.id .. " (" .. tostring(K.KIND[item.kind]) .. ") went home starving after " ..
        item.calls .. " call(s)")
    API.store.save()
    S.hireCheck = true                                   -- (the lords' armies are read again soon, never during a battle)
    note("hunger: squad " .. item.id .. " of " .. item.lord .. " (" .. tostring(K.KIND[item.kind]) .. ") has gone home starving")
end
-- From the look. With no squad starving: two plain Lua checks, nothing else. Else at most ONE call a look (and none
-- in a look in which homeTick made one), never while a battle of the player's is on, never a squad engaged or
-- fleeing, never a squad that is not that lord's or is no longer the squad the record means. A HIRED squad (0.4.0):
-- queued only while EQUAL.hiredVia names a way (the Disband skill once EQUAL.DISMISS_PROVEN is true: its whole
-- company leaves with it; lord:disbandSquad only with EQUAL.SQUAD_BY_SQUAD); until then it only keeps its malus.
-- An OWN squad (militia, retinue) is queued only while OWN_HOME_PROVEN is true (OWN_HOME_VIA); the same. After a call the squad is looked at again
-- K.STARVE_WAIT_S seconds later: gone (a hired squad) or no longer called to arms (an own squad) counts as gone
-- home; still there after K.STARVE_CALLS calls, it "would not go home" for this run and keeps its malus. A call
-- that throws rests the whole path for the run (the step "retry" clears it).
local function starveTick()
    local Q = S.hunger.home
    if Q.due then
        Q.due = false
        local old = {}
        for _, it in ipairs(Q.queue) do old[it.id] = it end
        Q.queue = {}
        for _, rec in pairs(book().hunger.squads) do
            local id = type(rec) == "table" and math.floor(num(rec.id)) or 0
            if id > 0 and rec.starving == true and not Q.stuck[id] then
                local kind = tonumber(tostring(rec.mark):match("^(%d+):"))
                local made = (tonumber(tostring(rec.mark):match(":(%-?%d+)$")) or -1) >= EQUAL.FIRST_ID   -- (a squad this mod made: never by the look)
                -- (0.4.0: a hired squad only while EQUAL.hiredVia names a way; else it only keeps its malus)
                if not made and ((kind == 2 and EQUAL.hiredVia() ~= nil) or ((kind == 1 or kind == 3) and OWN_HOME_PROVEN)) then
                    local o = old[id]
                    if o and o.mark == rec.mark and o.lord == rec.lord then Q.queue[#Q.queue + 1] = o
                    else Q.queue[#Q.queue + 1] = { id = id, mark = rec.mark, lord = rec.lord, kind = kind, calls = 0 } end
                    old[id] = nil
                end
            end
        end
        -- a squad this file called home whose record the day's reckoning has dropped since: it is looked at once more
        for _, o in pairs(old) do
            if o.calls > 0 then Q.queue[#Q.queue + 1] = o end
        end
        table.sort(Q.queue, function(a, b) return a.id < b.id end)
    end
    if #Q.queue == 0 then Q.state = "nobody is starving"; return end
    local on, state = starveState()
    Q.state = state
    if not on then return end
    if S.home.calledTick == S.ticks then return end
    if S.fight.on or battleOn() then Q.state = "waiting for a battle of yours to end"; return end
    Q.state = "on: " .. #Q.queue .. " starving squads to send home"
    local item = Q.queue[1]
    local function later()                               -- this squad again after the others
        if #Q.queue > 1 then table.remove(Q.queue, 1); Q.queue[#Q.queue + 1] = item end
    end
    if item.calls > 0 and os.clock() - num(item.at) < K.STARVE_WAIT_S then later(); return end
    local sc = squadComp()
    if not sc then return end
    local q = squadToday(sc, item.id, nil, nil)
    local own = item.kind ~= 2
    if not q or q.mark ~= item.mark or (own and not q.called) then
        table.remove(Q.queue, 1)
        if item.calls > 0 then starveGone(item) end      -- (gone with no call of ours: the game's own doing, not counted)
        return
    end
    -- the lord, by his pawn's remembered path; never a squad that is not his
    local lord = nil
    for _, e in ipairs(S.lordSeen or {}) do
        if e.key == item.lord then
            local p = lookup(e.path)
            if p and isA(p, PAWN) and addr(p) == q.owner then lord = p end
        end
    end
    local rec = book().hunger.squads["s" .. item.id]
    if not lord or not (type(rec) == "table" and rec.starving == true and rec.mark == item.mark and rec.lord == item.lord) then
        table.remove(Q.queue, 1)                         -- another lord's now, or fed again since
        return
    end
    if q.engaged or q.control == FLEEING then later(); return end
    if item.calls >= K.STARVE_CALLS then
        Q.stuck[item.id] = true
        table.remove(Q.queue, 1)
        note("hunger: squad " .. item.id .. " of " .. item.lord .. " would not go home after " .. item.calls .. " call(s): it keeps its malus")
        return
    end
    -- (0.4.0: a hired squad goes by EQUAL.hiredVia. With the Disband skill its whole company leaves with it: the
    -- game's own rule, "If one of the unit is disbanded, the whole company gets disbanded")
    local via = own and OWN_HOME_VIA or EQUAL.hiredVia()
    if not via then table.remove(Q.queue, 1); return end -- (no way for a hired squad now: it only keeps its malus)
    item.calls, item.at = item.calls + 1, os.clock()
    Q.calls = (Q.calls or 0) + 1
    local ok, what = gameSendHome(sc, lord, item.id, via, { company = q.cid, lord = item.lord, men = q.len,
        skip = (not own) and via == "skill" and EQUAL.DISMISS_SKIP == true })
    Q.lastCall = { at = os.date("%H:%M:%S"), ok = ok == true, what = what }
    if what.error then
        Q.rested = what.error
        note("hunger: sending starving squads home rests for this run (the call failed: " .. tostring(what.error) .. ")")
    elseif what.refused then
        Q.stuck[item.id] = true
        table.remove(Q.queue, 1)
    end
end

-- ---------------------------------------------------------------- lever 2: the account and the buy-off
-- a company's price to the player who buys it off: its monthly price times PRICE_FACTOR, less a tenth for each
-- point of its goodwill toward the player (at most half off). Returns the price in silver, the share taken off,
-- the company's key (or nil).
local function priceOf(c)
    local name, goodwill = companyRecord(c)
    local off = 0
    if goodwill and goodwill > 0 then off = math.min(0.5, 0.1 * goodwill) end
    local factor = math.max(0, num(setting("PRICE_FACTOR", 1.0)))
    return math.max(1, math.floor(num(c.price) * factor * (1 - off) + 0.5)), off, name
end
-- what the price is taken in: silver when the treasury covers it, else Influence at INFLUENCE_PER_SILVER when
-- that covers it. Returns "silver" / "influence" / nil, the amount taken, the price in Influence (nil: not offered)
local function payWith(price, silver, influence)
    local rate = math.max(0, num(setting("INFLUENCE_PER_SILVER", 3)))
    local inf = rate > 0 and math.ceil(price * rate) or nil
    if silver >= price then return "silver", price, inf end
    if inf and influence >= inf then return "influence", inf, inf end
    return nil, price, inf
end
-- Everything the button and its tooltip say about one lord, as plain values. maxAge: how old the survey may be.
local function account(pl, oa, maxAge)
    local sv = takeSurvey(pl, maxAge)
    local cal = calendar()
    local day = cal and cal.day or nil
    local acc = { silver = silverOf(pl), influence = influenceOf(pl), playerMen = sv.playerMen, day = day }
    local lord = oa and sv.lords[oa] or nil
    if not lord then acc.problem = "the region's lord is not among the lords read (pawn " .. hex(oa) .. ")"; return acc end
    local L = book()
    local coin = setting("HONEST_COIN", true) ~= false
    acc.lord, acc.lordAddr, acc.regions, acc.lordSilver, acc.men = lord.key, oa, lord.regions, lord.silver, lord.men
    acc.income = incomeOf(lord.regions, lord.peopled)
    local rec = L.lords[lord.key]
    -- (0.4.0: a purse only where this file keeps one for him: the baron. For a village lord the tooltip says that
    -- the game makes him pay, and nothing of a purse)
    acc.baron = lord.baron == true
    acc.booked = coin and EQUAL.purseFor(lord.key)
    acc.purse = (acc.booked and type(rec) == "table") and math.floor(num(rec.purse)) or nil
    acc.companies, acc.cost, acc.unpaid, acc.out, acc.bought, acc.payable, acc.stuck = #lord.companies, 0, 0, 0, 0, 0, 0
    local left, offer, unpriced = acc.income, nil, 0
    for _, c in ipairs(lord.companies) do
        local price = c.price or 0
        acc.cost = acc.cost + price
        if left >= price then left = left - price; acc.payable = acc.payable + 1 end   -- what one month's earnings pay for, strongest first
        local st = stateOf(L, c.id, lord.key, day)
        if st.unpaid then acc.unpaid = acc.unpaid + 1 end
        if st.out then
            acc.out = acc.out + 1
            if S.home.stuck[c.id] then acc.stuck = acc.stuck + 1 end
        end
        if st.bought then acc.bought = acc.bought + 1 end
        -- the offer: the strongest company that holds back for no reason yet (they are sorted strongest first)
        if not st.out and not st.bought then
            if price > 0 then offer = offer or c else unpriced = unpriced + 1 end
        end
    end
    acc.unpriced = unpriced
    acc.left = 0
    if cal and type(L.left) == "table" and L.left.month == cal.idx and type(L.left.by) == "table" then acc.left = int(L.left.by[lord.key]) end
    acc.sendHome = (homeState()) == true
    -- his men's food, as the last day's reckoning found it (plain Lua: no game read here), and the squads of his
    -- that went home starving since the month began
    local R = S.hunger.rules
    if eatingOn(R) then
        local f = S.hunger.lords[lord.key]
        if type(f) == "table" and num(f.eating) > 0 then
            acc.food = { need = int(f.need), stock = int(f.stock), yield = int(f.yield), peopled = int(f.peopled), empty = int(f.empty),
                hungry = int(f.hungry), weak = int(f.weak), malusPct = R and R.hungryMalus or K.RULES.hungryMalus }
        end
    end
    acc.wentHome = 0
    local gone = L.hunger.left
    if cal and type(gone) == "table" and gone.month == cal.idx and type(gone.by) == "table" then acc.wentHome = int(gone.by[lord.key]) end
    if offer then
        local price, off, name = priceOf(offer)
        local pay, amount, inf = payWith(price, acc.silver, acc.influence)
        acc.offer = { id = offer.id, men = offer.men, monthly = offer.price, price = price, off = off, title = companyTitle(name),
            pay = pay, amount = amount, influence = inf }
    end
    acc.bonus, acc.odds = 0, 0
    if setting("OUTNUMBERED", true) ~= false then acc.bonus, acc.odds = oddsBonus(lord.men, sv.playerMen) end
    acc.ready = acc.offer ~= nil and acc.offer.pay ~= nil and S.broken.buy == nil and day ~= nil
    return acc
end
-- The buy-off. go false: only what it would do. The price leaves the player (changeSilver(-n): diplomacy's call;
-- or pawn.influence = n: the events plugin's write); it goes to the company, not to the lord. Then the company is
-- bought for BOUGHT_DAYS in the plugin's records. Returns ok, what.
local function buy(pl, acc, go)
    local o = acc.offer
    if S.broken.buy then return false, { refused = "not tried again in this run (" .. tostring(S.broken.buy) .. ")" } end
    if not o then return false, { refused = "this lord has no hired company that does not hold back already (or its price is not known)" } end
    if not o.pay then return false, { refused = "neither your treasury nor your Influence covers the price (" .. o.price .. " silver)" } end
    if not acc.day then return false, { refused = "the calendar could not be read" } end
    local days = math.max(1, int(setting("BOUGHT_DAYS", 30)))
    local what = { lord = acc.lord, company = o.id, men = o.men, payWith = o.pay, amount = o.amount, priceInSilver = o.price, days = days }
    if not go then
        what.would = (o.pay == "silver") and ("player:changeSilver(" .. (-o.amount) .. ")") or ("player.influence = " .. math.max(0, acc.influence - o.amount))
        return true, what
    end
    if o.pay == "silver" then
        what.before = silverOf(pl)
        note("buy off: calling player:changeSilver(" .. (-o.amount) .. ") for company " .. o.id .. " of " .. tostring(acc.lord))
        local ok, e = pcall(function() pl:changeSilver(-o.amount) end)
        what.after = isPawn(pl) and silverOf(pl) or nil
        if not ok or what.after == nil or what.after >= what.before then
            what.error = ok and "the treasury stood unchanged after changeSilver" or tostring(e)
            S.broken.buy = what.error
            return false, what
        end
    else
        what.before = influenceOf(pl)
        local now = math.max(0, math.floor(what.before - o.amount))
        note("buy off: writing player.influence = " .. now .. " (was " .. what.before .. ") for company " .. o.id .. " of " .. tostring(acc.lord))
        local ok, e = pcall(function() pl.influence = now end)
        what.after = isPawn(pl) and influenceOf(pl) or nil
        if not ok or what.after == nil or what.after >= what.before then
            what.error = ok and "your Influence stood unchanged after the write" or tostring(e)
            S.broken.buy = what.error
            return false, what
        end
    end
    local L = book()
    L.bought[tostring(o.id)] = { lord = acc.lord, till = acc.day + days, on = acc.day, paid = o.amount, with = o.pay }
    logLine(L, acc.day, "bought off company " .. o.id .. " of " .. tostring(acc.lord) .. " (" .. o.men .. " men) for " .. o.amount .. " " .. o.pay ..
        ", until day " .. (acc.day + days))
    API.store.save()
    what.boughtTillDay = acc.day + days
    note("buy off: company " .. o.id .. " of " .. tostring(acc.lord) .. " is bought for " .. days .. " days (" .. o.amount .. " " .. o.pay .. ")")
    return true, what
end
-- The tooltip: the whole account, short lines; each only when it has something to say.
local function btnTip(acc)
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    if not LIVE_WRITES then add(T("Not switched on yet.")) end
    local boughtPct = 100 - int(pct("HOLD_BACK", 75, 0, 90) * 100)
    local outPct = 100 - int(pct("UNPAID_HOLD_BACK", 75, 0, 90) * 100)
    if S.broken.buy then
        add(T("The mod could not do this in the game. Nothing was taken from you."))
    else
        local o = acc.offer
        add(T("Pay the strongest hired company of this lord that does not hold back yet, so that it holds back in battle against you."))
        add(T("Its men then fight with {p}% of their attack, defence and block. Days it lasts: {d}.",
            { p = boughtPct, d = math.max(1, int(setting("BOUGHT_DAYS", 30))) }))
        if o then
            if o.title then add(T("Company: {name}. Men in it: {m}.", { name = o.title, m = o.men }))
            else add(T("Men in the company: {m}.", { m = o.men })) end
            if o.off > 0 then add(T("The company thinks well of you: {pct}% off its price.", { pct = int(o.off * 100) })) end
            if o.pay == "silver" then
                add(T("Cost: {price} silver from your treasury. You have: {n}.", { price = o.amount, n = acc.silver }))
            elseif o.pay == "influence" then
                add(T("Your treasury cannot cover the {s} silver, so the cost is {price} Influence. You have: {n}.",
                    { s = o.price, price = o.amount, n = acc.influence }))
            elseif o.influence then
                add(T("Cost: {s} silver, or {price} Influence. You have {a} silver and {b} Influence: a click does nothing.",
                    { s = o.price, price = o.influence, a = acc.silver, b = acc.influence }))
            else
                add(T("Cost: {price} silver from your treasury. You have only {n}: a click does nothing.", { price = o.price, n = acc.silver }))
            end
        elseif acc.companies == 0 then
            add(T("This lord has no hired company: a click does nothing."))
        elseif (acc.unpriced or 0) > 0 then
            add(T("The price of this lord's hired companies is not known: a click does nothing."))
        else
            add(T("Every hired company of this lord holds back already: a click does nothing."))
        end
    end
    if acc.purse then
        add(T("This lord's coin: {p} silver in hand, {n} silver earned a month (regions held: {k}).", { p = acc.purse, n = acc.income, k = acc.regions }))
    end
    if acc.companies > 0 then
        -- (0.4.0: who makes him pay. The mod's own book: the baron, or every lord with EQUAL.VILLAGE_LORDS_TOO; the
        -- game's own number, set through the native service: the baron; else the game as it is)
        local np = acc.baron and EQUAL.nativePays() or nil
        if acc.booked then
            add(T("Hired companies: {c}, costing {m} silver a month: this lord pays what you would pay.", { c = acc.companies, m = acc.cost }))
        elseif np then
            add(T("Hired companies: {c}. The baron pays {n} silver a month for each: the mod has set that number in the game itself, where the game has 1.",
                { c = acc.companies, n = np }))
        elseif acc.baron then
            add(T("Hired companies: {c}, costing {m} silver a month. The game lets the baron off: he pays 1 silver a month for each.",
                { c = acc.companies, m = acc.cost }))
        else
            add(T("Hired companies: {c}, costing {m} silver a month. The game makes this lord pay them from his own silver.",
                { c = acc.companies, m = acc.cost }))
        end
        if acc.purse then
            add(T("Companies a month's earnings pay for: {a} of {c}.", { a = acc.payable, c = acc.companies }))
            if acc.unpaid > 0 then add(T("Unpaid now: {u}.", { u = acc.unpaid })) end
        end
        if acc.out > 0 then
            if acc.sendHome and acc.stuck == 0 then
                add(T("Unpaid companies leave this lord's service."))
            else
                add(T("In battle against you the men of unpaid companies fight with {p}% of their attack, defence and block.", { p = outPct }))
            end
        end
        if acc.bought > 0 then
            add(T("Bought by you: {b}. In battle against you their men fight with {p}% of their attack, defence and block.", { b = acc.bought, p = boughtPct }))
        end
    end
    if acc.left > 0 then add(T("Companies that left this lord's service this month, unpaid: {n}.", { n = acc.left })) end
    -- his men's food, by the player's own rules: only while squads of his are called to arms or hired
    local f = acc.food
    if f then
        add(T("This lord's squads called to arms and hired squads eat as yours do. Food they need a day: {n}.", { n = f.need }))
        if f.peopled > 0 then add(T("Food in this lord's village stores: {s}.", { s = f.stock })) end
        if f.empty > 0 then add(T("Food a day from this lord's regions without a village: {y}.", { y = f.yield })) end
        if f.hungry > 0 then
            add(T("Squads that went without food: {h}. Of these, weak with hunger and fighting with {p}% less attack, defence and block: {w}.",
                { h = f.hungry, p = f.malusPct, w = f.weak }))
        end
    end
    if (acc.wentHome or 0) > 0 then add(T("Squads that went home starving this month: {n}.", { n = acc.wentHome })) end
    if acc.bonus > 0 then
        add(T("Men under arms: this lord {e}, you {o}.", { e = acc.men, o = acc.playerMen }) .. " " ..
            T("Outnumbered like this, your men fight harder: +{x}% attack, defence and block.", { x = int(acc.bonus * 100) }))
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------- the button on the game's region view
-- The claims plugin's recipe for "By the sword", proven in the live game 2026-12-12 21:01, copied call for call:
-- the region view is MainUICPP_C.regionViewOverlay (regionViewOverlay_C), found again by its remembered path; the
-- button is the game's own text button menuButton_C, made by WidgetBlueprintLibrary:Create(pc, menuButton_C, pc)
-- and hung in claimOptions_HB with AddChildToHorizontalBox; its TextBlock is the label, the SizeBox inside its
-- Button_35 is let go to the label's width, Button_35 carries the tooltip and is asked IsPressed / IsHovered by
-- the platform's frame service. Not ready, it is dimmed (SetRenderOpacity), never disabled, so the tooltip shows.
-- This button is this plugin's own whether or not the claims plugin runs: it is remembered by its path; with the
-- path forgotten, only a menuButton_C that wears THIS label is taken for it (never "By the sword"); and it is the
-- only widget this file ever takes out of a box. Should another text button hang after it in the box (By the
-- sword, made later), ours is taken out and added again, so that it stands last (at most MAX_MOVES times a run).
--
-- SEEN ON THE SCREEN 2026-12-13 (3840x2160): with the game's two claim buttons, By the sword and this button in one
-- row, the row ran past the right end of its pale band and this button stood over the dark table; and NO TOOLTIP
-- came up on it in two seconds of hovering. Since then:
--   * THE SECOND LINE (UI.SECOND_LINE, UI.line): the mod's buttons stand on a line of their own under the game's
--     row: one HorizontalBox, made by whichever of the two plugins (this one, claims) needs it first and found again
--     by the other through Bridge.G.regionViewRow. The same code stands in both files, so each works alone.
--     Calls proven in play on other panels (the traders plugin's line on the Trade tab), NEW ON THE REGION VIEW,
--     not seen yet. With no VerticalBox above the game's row the button hangs in the game's row as before.
--   * THE TOOLTIP (UI.PROVEN.tip_card, UI.tipOn): every tooltip of this mod that did not show was plain text
--     (SetToolTipText: the words are on the button, the game draws nothing); the one that was seen (the hunting
--     camp's breeding pens) is the game's own tooltip card. Why plain text is not drawn cannot be told from the
--     desk. So the card is tried: see the claims plugin's file for the whole finding.
local UI = {
    -- NEW KIND OF GAME CALL, false until its step has been watched in play: a tooltip that is one of the game's own
    -- cards: WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc) and the card's two texts (the villager
    -- card's proven calls), then THE NEW CALL Button_35:SetToolTip(card). While false the button keeps its
    -- plain-text tooltip. The step: fair_fight_step { step = "tip_once", go = true } with the region view open on
    -- another lord's region (the button showing); undone by { step = "tip_undo", go = true }.
    -- BEFORE IT MAY BE SET, SEEN: the mouse rests on "Buy off his hired men" and within a second the game's
    -- tooltip card comes up beside the cursor, headed with the button's words, the account under it (several
    -- lines), in the game's own lettering; it goes when the mouse leaves; the button still takes its click.
    PROVEN = { tip_card = false },
    TIP_CLASS = "/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C", TIP_CLASS_NAME = "BigTooltipGeneric_C",
    -- The second line. To look at: on a lord's region the game's two claim buttons stand as in the unmodded game,
    -- and the mod's buttons on one line under them, starting where the game's row starts, all inside the pale band;
    -- on your own region and with the view closed nothing of ours shows and no gap is left.
    -- fair_fight_step { step = "button" } says where the line hangs. false: the game's row, as before.
    SECOND_LINE = true,
    LINE_KEY = "regionViewRow",         -- Bridge.G[LINE_KEY] = { path, host, by }: the line, shared with the claims plugin
    LINE_UP = 4,                        -- boxes looked at above the game's row for a VerticalBox to hang the line in
    -- round each button on the line. BOTTOM 18, SEEN 2026-12-14 18:11 by screenshot (the user's game, Gabelbachau):
    -- with 0 the line stood UNDER the panel's dark band, pale words on the pale map just above the black bar; the
    -- panel sizes itself, so room below the buttons pulls the band down round them. It is on the buttons' own
    -- slots, not on the line's, so that a line with every button collapsed still takes no room.
    LINE_PAD = { Left = 0.0, Top = 4.0, Right = 8.0, Bottom = 18.0 },
    OVERLAY_FIELD = "regionViewOverlay", OVERLAY_CLASS = "regionViewOverlay_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    BUTTON = "/Game/UI/Common/menuButton.menuButton_C", BUTTON_CLASS = "menuButton_C",
    PLACE = "claimOptions_HB", PLACE_CLASS = "HorizontalBox",
    CONFIRM = "confirm_canvas",         -- the game's "are you sure" window on the view: ours is collapsed while it is up
    FONT = 15,                          -- the label's size (the claims plugin's)
    DIM = 0.45,                         -- the button's opacity while not ready
    WATCH_S = 0.5,                      -- the frame service asks this often whether the view opened, closed or shows another region
    CLICK_GAP_S = 0.6,                  -- two releases closer than this are one click
    MAX_FAILS = 3,                      -- making or hanging the button is given up for this run after so many failures
    MAX_MOVES = 3,
    VISIBLE = 0, COLLAPSED = 1,         -- ESlateVisibility
}
local function btnFail(where, e) S.btn.error = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e) end
-- the tooltip card kept for the button (found again by its path, its class checked by name), else a new one
function UI.tipCard(rec)
    local c = lookup(rec.card)
    if c and select(2, pathOf(c)) == UI.TIP_CLASS_NAME then return c, false end
    local lib, cls = lookup(UI.LIB), lookup(UI.TIP_CLASS)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, tooltip card class or player controller" end
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave no tooltip card" .. (ok and "" or (": " .. tostring(w))) end
    return w, true
end
function UI.tipFill(card, header, body)
    pcall(function() if card.HeaderTextBlock:GetText():ToString() ~= header then card.HeaderTextBlock:SetText(FText(header)) end end)
    pcall(function() if card.descr_RichTxt:GetText():ToString() ~= body then card.descr_RichTxt:SetText(FText(body)) end end)
end
-- The tooltip of the button's Button_35 (x) says body: plain text (SetToolTipText, as ever) unless
-- UI.PROVEN.tip_card is true or force (the step tip_once): then the game's card, made once, hung with SetToolTip
-- once per button, its words set before and after. Returns "text" or "card", or nil and why.
function UI.tipOn(x, header, body, force)
    if not (UI.PROVEN.tip_card == true or force == true) then
        x:SetToolTipText(FText(body))
        return "text"
    end
    local rec = S.btn.card or {}
    local card, fresh = UI.tipCard(rec)
    if not card then return nil, fresh end
    local xp = pathOf(x)
    UI.tipFill(card, header, body)
    if fresh or rec.on ~= xp then
        if fresh then note("tooltip: SetToolTip(BigTooltipGeneric_C) on " .. tostring(xp)) end
        x:SetToolTip(card)
        UI.tipFill(card, header, body)
    end
    rec.card, rec.on, rec.header, rec.body = pathOf(card), xp, header, body
    S.btn.card = rec
    return "card"
end
-- The VerticalBox the game's row stands in: the row's own parents on the live view (an instance's GetParent, LINE_UP
-- at most). Returns it, how many boxes up it is, and its child that leads to the row.
function UI.host(box)
    local w = box
    for level = 1, UI.LINE_UP do
        local p = nil
        pcall(function() local x = w:GetParent(); if valid(x) then p = x end end)
        if not p then return nil end
        if select(2, pathOf(p)) == "VerticalBox" then return p, level, w end
        w = p
    end
    return nil
end
-- THE SECOND LINE (the claims plugin's swordLine, the same code): one HorizontalBox of the mod's own under the
-- game's claim row, found again by its path in Bridge.G[LINE_KEY], else made (StaticConstructObject of the engine's
-- HorizontalBox into the region view's own WidgetTree, the traders plugin's way) and hung as the LAST child of the
-- VerticalBox the game's row stands in, with the side padding and alignment of the game's row's own slot. Empty, or
-- with every button collapsed, it takes no room. Returns it, or nil and why (then: the game's row).
function UI.line(ov, box)
    Bridge.G[UI.LINE_KEY] = Bridge.G[UI.LINE_KEY] or {}
    local R = Bridge.G[UI.LINE_KEY]
    local row = lookup(R.path)
    if row and select(2, pathOf(row)) == "HorizontalBox" then
        local hangs = false
        pcall(function() hangs = valid(row:GetParent()) end)
        if hangs then return row end
    end
    R.path = nil
    if R.broken then return nil, R.broken end
    local host, level, under = UI.host(box)
    if not host then return nil, "no VerticalBox was found above the game's claim row (" .. UI.LINE_UP .. " boxes looked at)" end
    local tree, cls = part(ov, "WidgetTree"), lookup("/Script/UMG.HorizontalBox")
    if not (tree and cls) then return nil, "the region view's WidgetTree or the engine's HorizontalBox class was not found" end
    note("button: a second line for the mod's buttons: StaticConstructObject(HorizontalBox, the region view's WidgetTree), then " ..
        tostring(select(1, pathOf(host)) or "?"):match("[^.:]+$") .. ":AddChildToVerticalBox(line)")
    local ok, made = pcall(StaticConstructObject, cls, tree)
    if not (ok and valid(made)) then return nil, "the line could not be made" .. (ok and "" or (": " .. tostring(made))) end
    local slot = nil
    local oka, e = pcall(function() slot = host:AddChildToVerticalBox(made) end)
    local hangs = false
    pcall(function() hangs = valid(made:GetParent()) end)
    if not (oka and hangs) then return nil, "AddChildToVerticalBox " .. (oka and "left the line hanging nowhere" or ("failed: " .. tostring(e))) end
    pcall(function()
        local gs = under.Slot
        local l, r, h = num(gs.Padding.Left), num(gs.Padding.Right), int(gs.HorizontalAlignment)
        slot:SetHorizontalAlignment(h)
        slot:SetPadding({ Left = l, Top = 0.0, Right = r, Bottom = 0.0 })
    end)
    -- (it must be found again by its path, or a new line would be made at every look: see the claims plugin)
    local path = pathOf(made)
    if not (path and lookup(path)) then
        pcall(function() made:RemoveFromParent() end)
        R.broken = "the second line was made but is not found again by its path: it was taken out, and is not tried again in this run"
        note("button: " .. R.broken)
        return nil, R.broken
    end
    R.path, R.host, R.level, R.by, R.at = path, pathOf(host), level, "fair_fight", os.date("%H:%M:%S")
    return made
end
local function mainUi()
    local m = lookup(S.mainPath)
    if m then return m end
    S.mainPath = nil
    local ok, f = pcall(FindFirstOf, MAIN_UI)
    if ok and valid(f) then
        S.mainPath = pathOf(f)
        return f
    end
    return nil
end
-- the region view, by its remembered path; else (main: the main screen if the caller has it, false: do not search)
-- as the main screen's field regionViewOverlay, its class checked by name
local function btnOverlay(main)
    local W = S.btn
    local ov = lookup(W.ovPath)
    if ov then return ov end
    W.ovPath = nil
    if main == false then return nil end
    main = main or mainUi()
    if not main then return nil end
    ov = part(main, UI.OVERLAY_FIELD)
    if not ov then return nil end
    local path, cls = pathOf(ov)
    if not (path and cls == UI.OVERLAY_CLASS) then return nil end
    W.ovPath = path
    return ov
end
local function viewUp(ov)
    local ok, v = pcall(function() return ov:IsVisible() end)
    return ok and v == true
end
local function viewRegion(ov)
    local r = part(ov, "selectedRegion")
    if r and isA(r, REGION) then return r end
    return nil
end
local function confirmUp(ov)
    if not UI.CONFIRM then return false end
    local c = part(ov, UI.CONFIRM)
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
local function btnHide()
    local W = S.btn
    W.shown, W.ready, W.pressed = false, false, nil
    local w = lookup(W.path)
    if not w then return end
    pcall(function() if w:GetVisibility() ~= UI.COLLAPSED then w:SetVisibility(UI.COLLAPSED) end end)
end
local function btnMake()
    local lib, cls = lookup(UI.LIB), lookup(UI.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    note("button: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc)")
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave nothing" .. (ok and "" or (": " .. tostring(w))) end
    pcall(function() w.FontSize = UI.FONT end)
    return w
end
-- one of ours already hanging in the box (its path was forgotten): a menuButton_C that wears OUR label
local function btnAdopt(box)
    local found = nil
    pcall(function()
        for i = 0, math.min(int(box:GetChildrenCount()), 40) - 1 do
            local c = box:GetChildAt(i)
            if valid(c) and select(2, pathOf(c)) == UI.BUTTON_CLASS then
                local words = c.TextBlock:GetText():ToString()
                if words == T("Buy off his hired men") or words == "Buy off his hired men" then found = c; return end
            end
        end
    end)
    return found
end
-- does another text button hang after ours in the box?
local function btnBehind(box, myPath)
    local mine, other = nil, nil
    pcall(function()
        for i = 0, math.min(int(box:GetChildrenCount()), 40) - 1 do
            local c = box:GetChildAt(i)
            if valid(c) then
                local path, cls = pathOf(c)
                if path == myPath then mine = i elseif cls == UI.BUTTON_CLASS then other = i end
            end
        end
    end)
    return mine ~= nil and other ~= nil and other > mine
end
-- Our button, hanging in its box as the last text button: the remembered one, else one found in the box by our
-- label, else, with make, a new one. Returns it, or nil and why.
local function btnHang(ov, make)
    local W = S.btn
    local box = part(ov, UI.PLACE)
    local boxPath, boxClass = nil, nil
    if box then boxPath, boxClass = pathOf(box) end
    if not (boxPath and boxClass == UI.PLACE_CLASS) then
        return nil, "the region view's " .. UI.PLACE .. " is not there as a " .. UI.PLACE_CLASS .. " (found: " .. tostring(boxClass) .. ")"
    end
    -- the second line under the game's row, when there is one to be had; else the game's row itself, as before
    local gameRow, onLine = box, false
    if UI.SECOND_LINE then
        local line, whyNot = UI.line(ov, box)
        local lp = line and pathOf(line) or nil
        if lp then box, boxPath, onLine, W.lineWhy = line, lp, true, nil else W.lineWhy = whyNot end
    end
    W.onLine = onLine
    local w = lookup(W.path)
    if w and select(2, pathOf(w)) ~= UI.BUTTON_CLASS then w = nil end
    if not w then
        W.path = nil
        w = btnAdopt(box) or (onLine and btnAdopt(gameRow)) or nil
        local path = w and pathOf(w) or nil
        if path then W.path, W.tip = path, nil else w = nil end
    end
    if not w then
        if not make then return nil, "not made yet" end
        if (W.failures or 0) >= UI.MAX_FAILS then
            return nil, "not tried again in this run after " .. W.failures .. " failures (fair_fight_step { step = \"retry\", go = true } lets it try again)"
        end
        local why
        w, why = btnMake()
        local path = w and pathOf(w) or nil
        if not path then W.failures = (W.failures or 0) + 1; return nil, why or "the new button has no path" end
        W.path, W.tip, W.made, W.again = path, nil, (W.made or 0) + 1, true
        if not lookup(path) then note("button: the new button is not found again by its path: clicks on it cannot be seen") end
    end
    local parent = nil
    pcall(function() local p = w:GetParent(); if valid(p) then parent = p end end)
    if parent and pathOf(parent) ~= boxPath then
        note("button: ours hangs in another box: RemoveFromParent()")
        pcall(function() w:RemoveFromParent() end)
        parent = nil
    elseif parent and (W.moves or 0) < UI.MAX_MOVES and btnBehind(box, W.path) then
        note("button: another text button hangs after ours: ours is taken out and added again as the last")
        W.moves = (W.moves or 0) + 1
        pcall(function() w:RemoveFromParent() end)
        parent = nil
        pcall(function() local p = w:GetParent(); if valid(p) then parent = p end end)
    end
    if not parent then
        if (W.attached or 0) < 5 then note("button: " .. (onLine and "the second line" or UI.PLACE) .. ":AddChildToHorizontalBox(button)") end
        local ok, e = pcall(function()
            local slot = box:AddChildToHorizontalBox(w)
            if valid(slot) then
                local pad = onLine and UI.LINE_PAD or { Left = 8.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }
                pcall(function() slot:SetPadding(pad); slot:SetVerticalAlignment(2) end)
            end
        end)
        local hangs = false
        pcall(function() hangs = valid(w:GetParent()) end)
        if not (ok and hangs) then
            W.failures = (W.failures or 0) + 1
            return nil, "AddChildToHorizontalBox" .. (ok and " left the button hanging nowhere" or (" failed: " .. tostring(e)))
        end
        W.attached = (W.attached or 0) + 1
    end
    return w
end
-- the button's label, size, tooltip and looks: each written only when it differs, each on its own
local function btnDress(w, acc)
    local W = S.btn
    local function try(what, fn) local ok, e = pcall(fn); if not ok then btnFail(what, e) end end
    local tb, b = part(w, "TextBlock"), part(w, "Button_35")
    if tb then
        try("label", function()
            local label = T("Buy off his hired men")
            if tb:GetText():ToString() ~= label then tb:SetText(FText(label)) end
        end)
        try("font", function()
            local f = tb.Font
            if int(f.Size) ~= UI.FONT then f.Size = UI.FONT; tb:SetFont(f) end
        end)
    end
    if b then
        try("width", function()
            local sb = b:GetChildAt(0)
            if valid(sb) and select(2, pathOf(sb)) == "SizeBox" and num(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
        end)
        try("tooltip", function()
            local text = btnTip(acc)
            if W.tip ~= text or W.tipOn ~= W.path or W.tipCard ~= UI.PROVEN.tip_card then
                -- (plain text, or the game's card once UI.PROVEN.tip_card is set, or after the step tip_once: UI.tipOn)
                local how, whyNot = UI.tipOn(b, T("Buy off his hired men"), text, W.tipTrial == true)
                if not how then error(whyNot) end
                W.tip, W.tipOn, W.tipCard, W.tipHow = text, W.path, UI.PROVEN.tip_card, how
            end
        end)
    end
    try("enabled", function() if w:GetIsEnabled() == false then w:SetIsEnabled(true); W.enabled = (W.enabled or 0) + 1 end end)
    try("dimmed", function()
        local want = acc.ready and 1 or UI.DIM
        if math.abs(num(w:GetRenderOpacity()) - want) > 0.01 then w:SetRenderOpacity(want) end
    end)
    try("shown", function() if w:GetVisibility() ~= UI.VISIBLE then w:SetVisibility(UI.VISIBLE) end end)
end
-- The look (every 3 seconds; at once from the frame's watch when the view or the region changed, and after a
-- click). Closed view: one path lookup and one visibility read, nothing else.
local function btnLook(main)
    local W = S.btn
    W.looks = (W.looks or 0) + 1
    if setting("BUY_OFF", true) == false or S.frameOn ~= true or S.rested.button then
        if W.shown then btnHide() end
        W.off, W.open, W.region, W.confirm = true, false, nil, false
        return
    end
    W.off = false
    local ov = btnOverlay(main)
    if not (ov and viewUp(ov)) then
        if W.shown then btnHide() end
        W.open, W.region, W.confirm, W.ready = false, nil, false, false
        return
    end
    local region = viewRegion(ov)
    local ra = region and addr(region) or nil
    local confirm = confirmUp(ov)
    W.open, W.region, W.confirm = true, ra, confirm
    local pl = (ra and not confirm) and player() or nil
    local who, oa = nil, nil
    if pl then who, oa = ownerOf(region, pl) end
    if who ~= "lord" then btnHide(); return end          -- no region, the confirm window, the player's own or nobody's
    local acc = account(pl, oa, ROSTER_S)
    if acc.problem then btnFail("account", acc.problem); btnHide(); return end
    -- On a line of its own the button no longer goes out of sight with the game's row: it shows only while that row
    -- itself is on show, as it did when it hung in it.
    W.rowDown = nil
    if UI.SECOND_LINE then
        local row = part(ov, UI.PLACE)
        local okv, up = false, nil
        if row then okv, up = pcall(function() return row:IsVisible() end) end
        if okv and up == false then btnHide(); W.rowDown = true; return end
    end
    local w, why = btnHang(ov, true)
    if not w then
        btnFail("button", why)
        W.shown, W.ready = false, false
        return
    end
    btnDress(w, acc)
    W.shown, W.ready, W.lord = true, acc.ready == true, acc.lord
end
-- the one way a click buys a company off: everything read afresh (the view, the region, the lords, the treasury)
local function btnPress()
    local ov = btnOverlay(false)
    if not (ov and viewUp(ov)) then return false, { refused = "the region view is not open" } end
    if confirmUp(ov) then return false, { refused = "the game's confirm window is up" } end
    local region, pl = viewRegion(ov), player()
    if not (region and pl) then return false, { refused = "no region is picked, or the player's pawn was not found" } end
    local who, oa = ownerOf(region, pl)
    if who ~= "lord" then return false, { refused = "the region does not belong to another lord" } end
    local acc = account(pl, oa, 0)
    if acc.problem then return false, { refused = acc.problem } end
    return buy(pl, acc, LIVE_WRITES)                     -- not switched on: only what it would have done
end
local function btnClick()
    local W = S.btn
    local now = os.clock()
    if now - (W.clickAt or 0) < UI.CLICK_GAP_S then return end
    W.clickAt = now
    W.clicks = (W.clicks or 0) + 1
    local ok, what = btnPress()
    W.last = { at = os.date("%H:%M:%S"), ok = ok == true, live = LIVE_WRITES, what = what }
    if what and what.refused then note("buy off: nothing done, " .. tostring(what.refused))
    elseif what and what.would then note("buy off: not switched on; a click would have done: " .. tostring(what.would)) end
    local okl, e = pcall(btnLook, false)
    if not okl then btnFail("look after the click", e) end
end
local function btnPoll(W)
    local w = lookup(W.path)
    local b = w and part(w, "Button_35") or nil
    if not b then W.pressed = nil; return end
    local down, over = b:IsPressed() == true, b:IsHovered() == true
    local was = W.pressed
    W.pressed = down or nil
    -- (a card on the button: its words are put right while the mouse rests on it, should the game have rebuilt it)
    if over and W.tipHow == "card" and W.card and W.card.body then
        local card = lookup(W.card.card)
        if card then UI.tipFill(card, W.card.header or "", W.card.body) end
    end
    if was and not down and over then btnClick() end
end
local function btnWatch(W)
    local ov = lookup(W.ovPath)
    if not ov then return end
    local up = viewUp(ov)
    local ra, confirm = nil, false
    if up then
        local r = viewRegion(ov)
        ra = r and addr(r) or nil
        confirm = confirmUp(ov)
    end
    if W.again or up ~= (W.open == true) or ra ~= W.region or confirm ~= (W.confirm == true) then
        W.again = nil
        btnLook(false)
    end
end

-- ---------------------------------------------------------------- equal footing: the baron's own army, what is coming, a company without hireMercs
-- What was found on 2026-12-13 (knowledge\game\the-barons-own-army-rows.md, inside-hiremercs.md; READ FROM
-- DECOMPILED GAME CODE, quick pass, UNTESTED, and from another mod's table pak):
--   * An AI lord hires ordinary companies from the SAME three monthly offers the player sees, and skips one he
--     cannot pay. That is what the honest purse and the treasury clamp (lever 3) act on.
--   * The baron also has two rows of the company table that are never on offer (trait questOnly): hildebolts_army
--     and hildebolts_army_large, cost 90 each, 5 and 7 squads where 90 silver buys the player 3. For a lord who
--     stands in a challenge the game hires them straight from the table, WITH NO TEST OF HIS SILVER, arriving in 10
--     days at the challenged region; the first again after 60 days. NO CLAMP OF HIS TREASURY CAN STOP THAT.
--   * The row is copied when it is hired, so the cost that stands on the row then is what the game takes from him
--     at the hire and what the company carries in engine.hiredMercs (where this file reads a company's price).
--   * THE FULL READING OF 2026-12-13 (C_lords_and_war.md section 1; untested in play): the row's cost is charged
--     once at the hire; monthly he pays 1 (a lord with the trait off_map_lord pays 1 silver a month for any
--     company; his silver below 0 is set to 0 at each month's start and he is given 10, 30 or 50). So THE PRICE
--     below can raise that one charge and nothing else: it cannot make him pay monthly. The first row is hired for
--     a lord with that trait who stands in a challenge; the large row only when he holds exactly one region and the
--     challenged region is his.
-- What stands here:
--   1. THE PRICE (EQUAL.priceWrite): cost on those two rows = the player's price per squad x the row's squads.
--      A WRITE NEVER MADE IN THE LIVE GAME, so: one manual step ("baron_price", go = true), and the setting
--      BARON_OWN_PRICE is off by default and waits for EQUAL.PRICE_PROVEN. Guarded by the row's name and by the
--      cost the game is known to have there; put back when the plugin stops or the setting goes off (only on a
--      row that still holds what was written); looked at again at every start, load and turn of the month,
--      because a table edit lives only as long as the game's run.
--   2. WHAT IS COMING (EQUAL.comingRead): a lord in engine.challenges, the row, its squads, where and when. Reads
--      only, but engine.challenges is A LIST NOBODY OF OURS HAS READ, so: one manual step ("coming", go = true),
--      out of the look until EQUAL.COMING_PROVEN. Shown in the status and written to the plugin's log; no message.
--   3. A COMPANY FOR A LORD WITHOUT hireMercs (the step "raise"; knowledge\techniques\acting-for-another-lords-
--      pawn.md): his silver is tested and taken, engine:spawnCompleteUnit makes the squad where a squad of his
--      stands, under a company number of this mod's own; militia through addMilitiaSquad on his own pawn; the
--      monthly pay is taken by this file. SHUT (EQUAL.RAISE_OPEN), never from the look.
--   4. THE GUARDS for anything that makes, orders or removes squads, as the Co-op mod's author measured them
--      (EQUAL.mayMake, EQUAL.unitNameOk, EQUAL.men; the rest as comments at gameSendHome).

EQUAL.COMING_NOTE = "read from decompiled game code (quick pass), untested: which of the two rows the game hires first is a conclusion, and whether it does this for every AI lord or for the baron alone is not known"
-- (2026-12-13) what the game itself does with the baron's two rows and with every lord's companies, for the status
-- and the step baron_price: read from the game's decompiled program, untested in play
EQUAL.PRICE_MEANS = "the row's cost is charged once at the hire; monthly he pays 1"
EQUAL.GAME_DOES = "read from the game's code on 2026-12-13, untested in play: the game itself makes every lord without the trait off_map_lord pay each company every 30 days and breaks a company he cannot pay; only the baron is let off (1 silver a month for any company, his debt wiped and 10, 30 or 50 silver given each month). The hire costs every lord the same. The game's own outnumbered rule lowers the morale of the outnumbered side; this plugin's raises its attack, defence and block"
EQUAL.CLAMP_STOPS = "for the baron alone since 0.4.0: hires from the three monthly offers: by what was read in the game's code an AI lord skips an offer he cannot pay, so with his silver down at his purse he hires only with coin he earned"
-- (0.4.0) what the plugin does about village lords, and why, for the status and the steps
EQUAL.VILLAGE_SAYS = "the game already makes them pay: every lord but the baron pays each hired company its cost every 30 days from his own silver, skips an offer he cannot pay, and loses a company he cannot pay (read from the game's code, untested in play; the step month_watch is the proof). So this plugin keeps no purse for a village lord, never touches his silver and sends none of his companies home. What it still does for every lord: the outnumbered rule, the buy-off, and food for his army"
EQUAL.NATIVE_SAYS = "read from the game's code, untested in play: the baron's only income is the gift at each month's start, 10, 30 or 50 silver by the game set-up's AI aggressiveness. So with the real cost of his own army (90 silver a month) he cannot keep an army long: a company he cannot pay breaks at its pay day, 30 days after the hire. What no number can do: when he stands in a challenge the game hires his own army for him with no test of his silver, and may hire it again once the last hire is more than 60 days old"
EQUAL.CLAMP_CANNOT = "the baron's own army (the company table's rows hildebolts_army and hildebolts_army_large): in a challenge the game hires those for him with no test of his silver, and his silver may go below nothing. Such a company is then booked against his purse like any other, at the cost it carries (90 a month unless the row was priced), and is unpaid if the purse cannot pay it. In the game's own books " .. EQUAL.PRICE_MEANS

-- a name as text: a row's name as ForEachRow hands it over, or an FName
function EQUAL.nameOf(x)
    if type(x) == "string" then return x end
    local s = nil
    pcall(function() local v = x:ToString(); if type(v) == "string" then s = v end end)
    return s or tostring(x)
end
-- a data table: the engine's own field first (the table the game's hire reads), then by its path. An object is
-- taken for a table only when its class says so.
function EQUAL.tableOf(field, path)
    local dt = nil
    pcall(function()
        local eng = FindFirstOf("RTSMultiEngineCPP")
        if not valid(eng) then return end
        local t = eng[field]
        if valid(t) and isA(t, EQUAL.DATATABLE) then dt = t end
    end)
    if not dt then
        local t = lookup(path)
        if t and isA(t, EQUAL.DATATABLE) then dt = t end
    end
    return dt
end
-- an object out of a list of objects (the list's entry opened with :get(), as a squad's unitArr is read; else the
-- entry itself); nil when there is none. The caller has asked the list's length first: a game list is never read
-- past its end (that grows it by an empty entry: the Co-op mod's finding).
function EQUAL.objAt(list, i)
    local o = nil
    pcall(function() local v = list[i]:get(); if valid(v) then o = v end end)
    if not o then pcall(function() local v = list[i]; if valid(v) then o = v end end) end
    return o
end
-- The men of a squad, for the guard in gameSendHome: its own list's length; when that is empty, what the last
-- survey found carrying its number (0 when the survey knows of nobody). nil when it cannot be told.
function EQUAL.men(sc, id)
    local len = nil
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        len = #sc:GetSquad({ Value = id }).unitArr
    end)
    if len == nil then return nil end
    if len > 0 then return len end
    local sv = S.survey
    if not (sv and sv.scanned and type(sv.squadList) == "table") then return nil end
    local q = sv.squadList[id]
    if q then return math.max(num(q.men), num(q.tagged)) end
    return 0
end
-- a line in the plugin's own log (the records that follow the save); only while a game is running
function EQUAL.log(text)
    pcall(function()
        local cal = calendar()
        if not (API and cal) then return end
        logLine(book(), cal.day, text)
        API.store.save()
    end)
end

-- -------- 0. (0.4.0) who the baron is, and whom this file's purse is for
-- A pawn's list of traits as plain texts, each turned to text at once (PawnCPP.traits: a list of names. The
-- diplomacy plugin's traitsOf and the companies plugin's lordsOf make the same read in play). The list's length is
-- asked first and never read past; at most EQUAL.MAX_TRAITS entries. nil and why when it cannot be read.
function EQUAL.traitsOf(p)
    if not isPawn(p) then return nil, "not a lord's pawn" end
    local list = nil
    local ok, e = pcall(function()
        local arr = p.traits
        local n = #arr
        local t = {}
        for i = 1, math.min(n, EQUAL.MAX_TRAITS) do
            local s = "?"
            pcall(function() local v = arr[i]:ToString(); if type(v) == "string" then s = v end end)
            t[i] = s
        end
        list = t
    end)
    if not ok or not list then return nil, tostring(e or "the list could not be read") end
    return list
end
-- IS THIS LORD THE BARON? The one place that says so. Returns yes / no, and how it was told:
--   "trait"  his list of traits holds off_map_lord: the game's own mark, and what its code tests. Only once
--            EQUAL.TRAITS_PROVEN is true (the step "traits"), and only when the list could be read;
--   "name"   his lordsName contains "Hildebolt" (the test the game's own hire step uses for him). The fallback.
-- Before 0.4.0 this file did not tell the baron at all.
function EQUAL.isBaron(p)
    if not isPawn(p) then return false, "no pawn" end
    if EQUAL.TRAITS_PROVEN then
        local t = EQUAL.traitsOf(p)
        if t then
            for _, s in ipairs(t) do if s:lower() == EQUAL.BARON_TRAIT then return true, "trait" end end
            return false, "trait"
        end
    end
    return lordKey(p):find(EQUAL.BARON_NAME, 1, true) ~= nil, "name"
end
-- The monthly sum the game itself takes from the baron for each company now, where this plugin has set it through
-- the native service; nil while the game's own 1 stands.
function EQUAL.nativePays()
    local h = S.native.held.baron_monthly_pay
    return type(h) == "table" and h.value or nil
end
-- DOES THIS FILE'S PURSE APPLY TO THE LORD OF THIS NAME? And with it the treasury clamp, "unpaid" and the sending
-- home. The baron: yes, unless the game itself charges him now (the native path: the book stands aside, it would be
-- a second charge). Any other lord: no, the game already makes him pay; yes only with EQUAL.VILLAGE_LORDS_TOO.
-- Asked by the lord's name, as the last survey took it (S.barons).
function EQUAL.purseFor(key)
    local baron = type(S.barons) == "table" and S.barons[key] ~= nil
    if baron and EQUAL.nativePays() then return false end
    if EQUAL.VILLAGE_LORDS_TOO then return true end
    return baron
end
-- The way a HIRED squad is sent home from the look, or nil and why there is none yet. "skill": the Disband skill on
-- one squad, the whole company leaves (the game's own door). "pawn": one squad, lord:disbandSquad (before 0.4.0).
function EQUAL.hiredVia()
    if EQUAL.DISMISS_PROVEN then return "skill" end       -- (the game's own door, once proven, before the squad-by-squad way)
    if EQUAL.SQUAD_BY_SQUAD then return SEND_HOME_VIA end
    return nil, "a hired company is not sent home yet: the Disband skill on another lord's squad has not passed its step (dismiss_company; EQUAL.DISMISS_PROVEN is false). Until then an unpaid company holds back and a starving hired squad keeps its malus"
end
-- fair_fight_step { step = "traits" }: READS ONLY. Every other lord's list of traits, and whether the trait and the
-- name tell the same lord for the baron.
function EQUAL.traitsStep(args, pl)
    local lords = otherLords(addr(pl))
    local out = { proven = EQUAL.TRAITS_PROVEN, trait = EQUAL.BARON_TRAIT, nameTest = "lordsName contains \"" .. EQUAL.BARON_NAME .. "\"", lords = {} }
    local withTrait, agree, unread = 0, true, 0
    for i, p in ipairs(lords) do
        local key = lordKey(p)
        local e = { lord = key, baronByName = key:find(EQUAL.BARON_NAME, 1, true) ~= nil }
        if args.go == true then
            local t, why = EQUAL.traitsOf(p)
            if t then
                e.traits, e.baronByTrait = t, false
                for _, s in ipairs(t) do if s:lower() == EQUAL.BARON_TRAIT then e.baronByTrait = true end end
                if e.baronByTrait then withTrait = withTrait + 1 end
                if e.baronByTrait ~= e.baronByName then agree = false end
            else
                e.traits, unread = "not read: " .. tostring(why), unread + 1
            end
        end
        out.lords[i] = e
    end
    if args.go ~= true then
        out.ok = true
        out.would = "read PawnCPP.traits (a list of names) of each of these " .. #lords .. " lords: its length, then at most " .. EQUAL.MAX_TRAITS ..
            " entries, each turned to text at once. Reads only; nothing is kept"
        out.note = "the diplomacy and companies plugins make the same read in play already. Add go = true to read"
        return out
    end
    out.ok = unread == 0
    out.lordsWithTheTrait, out.listsNotRead, out.traitAndNameAgree = withTrait, unread, agree and unread == 0
    out.passes = unread == 0 and agree and withTrait <= 1
    out.note = "it passes when every list was read and the trait names the same lord as the name does (one baron, or none in a game without him). Then EQUAL.TRAITS_PROVEN may be set to true in the plugin's file, and the baron is told by the game's own mark. Run it once in a new game and once after loading a save: the game gives the trait in code when a new game is set up, and whether a loaded save carries it has not been looked at"
    note("step traits: " .. #lords .. " lords read, " .. withTrait .. " with " .. EQUAL.BARON_TRAIT .. ", " .. unread .. " lists not read, trait and name " ..
        (out.traitAndNameAgree and "agree" or "do NOT agree"))
    return out
end

-- -------- 0b. (0.4.0) the month watch: does the game make a village lord pay?
-- Every other lord with a hired company, as plain values that can go into the plugin's records: his silver and
-- each company (its number, its cost in the game's hired list, its men and squads).
function EQUAL.watchRead(sv)
    local list = {}
    for _, lord in ipairs(sv.order) do
        if #lord.companies > 0 then
            local e = { lord = lord.key, baron = lord.baron == true, silver = lord.silver, companies = {} }
            for i, c in ipairs(lord.companies) do e.companies[i] = { id = c.id, cost = c.cost, men = c.men, squads = #c.squads } end
            list[#list + 1] = e
        end
    end
    return list
end
-- The second reading against the first (W: the open watch; sv: a survey taken now). Plain values. What it can
-- say: whether each company is still that lord's ("kept"), is another company under the same number ("replaced"),
-- or is gone ("lost"), and what his silver was and is. What it CANNOT see is a payment itself: "paid" is the
-- game's rule applied to "kept" (an unpaid company breaks at its pay day, and 31 days hold one pay day).
function EQUAL.watchCompare(W, sv, by)
    local now = {}
    for _, lord in ipairs(sv.order) do now[lord.key] = lord end
    local res = { firstDay = W.day, day = sv.day, days = (sv.day or 0) - num(W.day), by = by, at = os.date("%H:%M:%S"), lords = {} }
    for i, e in ipairs(W.lords) do
        local lord = now[e.lord]
        local o = { lord = e.lord, baron = e.baron == true, silverThen = e.silver,
            silverNow = lord and lord.silver or "he was not found (no region and no hired company any more)", kept = 0, lost = 0, costAMonthThen = 0, companies = {} }
        local have = {}
        for _, c in ipairs(lord and lord.companies or {}) do have[c.id] = c end
        for j, c in ipairs(type(e.companies) == "table" and e.companies or {}) do
            local n = have[c.id]
            local v = { company = c.id, cost = c.cost or "not in the game's hired list then", menThen = c.men, squadsThen = c.squads }
            o.costAMonthThen = o.costAMonthThen + num(c.cost)
            if n and c.cost and n.cost and n.cost ~= c.cost then
                o.lost = o.lost + 1
                v.verdict, v.menNow, v.squadsNow = "replaced", n.men, #n.squads
                v.says = "lost: another company stands under the same number now (cost " .. n.cost .. ", was " .. c.cost .. ")"
            elseif n then
                o.kept = o.kept + 1
                v.verdict, v.menNow, v.squadsNow = "kept", n.men, #n.squads
                v.says = e.baron and "kept: the baron pays 1 silver a month for it by the game's rule (or the sum set through the native service)"
                    or "kept through a pay day: by the game's rule an unpaid company breaks, so he paid its cost"
            else
                o.lost = o.lost + 1
                v.verdict = "lost"
                v.stillInTheGamesHiredList = sv.hiredKnown and sv.hired[c.id] ~= nil or false
                local s = lord and lord.silver or nil
                if s and c.cost and s < c.cost then
                    v.says = "lost, and his silver now (" .. s .. ") is below its cost (" .. c.cost .. "): that fits 'he could not pay, so it broke'"
                else
                    v.says = "lost, though his silver would pay its cost: dismissed by himself, beaten, or gone for another reason; these numbers cannot tell which"
                end
            end
            if v.verdict == "kept" then have[c.id] = nil end
            o.companies[j] = v
        end
        local since = {}
        for id in pairs(have) do since[#since + 1] = id end
        table.sort(since)
        if #since > 0 then o.companiesNotThereAtTheFirstReading = since end
        res.lords[i] = o
    end
    return res
end
-- From the look, only when flagged (a start, a load, a new game day): with a watch open and the day count moved
-- EQUAL.WATCH_DAYS on, the second reading (one survey; never during a battle of the player's). The result is kept
-- in the plugin's records (it follows the save), shown by fair_fight_status and by the step; no message.
function EQUAL.watchTick()
    S.watchCheck = false
    if not API then return end
    local cal = calendar()
    local pl = cal and player() or nil
    if not pl then S.watchCheck = true; return end       -- the menu or a loading screen: asked again at the next look
    local L = book()
    local W = L.watch
    if type(W) ~= "table" or W.result ~= nil or type(W.lords) ~= "table" then return end
    if cal.day < num(W.day) + EQUAL.WATCH_DAYS then return end
    if S.fight.on or battleOn() then S.watchCheck = true; return end
    local sv = takeSurvey(pl, 0)
    if not sv.scanned then S.watchCheck = true; return end
    W.result = EQUAL.watchCompare(W, sv, "the look")
    local kept, lost = 0, 0
    for _, o in ipairs(W.result.lords) do kept, lost = kept + o.kept, lost + o.lost end
    logLine(L, cal.day, "month watch: " .. W.result.days .. " days after the first reading " .. #W.result.lords .. " lords kept " .. kept ..
        " and lost " .. lost .. " hired companies (fair_fight_status, monthWatch)")
    API.store.save()
    note("month watch: the second reading was taken on day " .. cal.day .. " (kept " .. kept .. ", lost " .. lost .. ")")
end
-- fair_fight_step { step = "month_watch" }: READS ONLY (one survey of the lords and their squads, as the look
-- makes it). go: the first reading, kept in the plugin's records; the second is taken by the look once the day
-- count has moved EQUAL.WATCH_DAYS on. { now = true, go = true }: the second reading today. { forget = true,
-- go = true }: the watch is dropped.
function EQUAL.watchStep(args, pl, cal)
    local L = book()
    local W = type(L.watch) == "table" and L.watch or nil
    local open = W ~= nil and W.result == nil
    local out = { today = cal.day, watchDays = EQUAL.WATCH_DAYS, lastResult = W and W.result or "none",
        open = open and { firstReadingOnDay = W.day, secondReadingFromDay = num(W.day) + EQUAL.WATCH_DAYS, lords = W.lords } or "none" }
    if args.go ~= true then
        out.ok = true
        out.would = open and "nothing new: a watch is open. With { now = true, go = true } the second reading is taken today; with { forget = true, go = true } it is dropped"
            or "read every other lord who has a hired company (one survey: his silver, each company's number, cost, men and squads) and keep that in the plugin's records. The look reads again by itself once the game's day count has moved " ..
                EQUAL.WATCH_DAYS .. " days, and says for each company whether he kept it or lost it. Reads only"
        return out
    end
    if args.forget == true then
        L.watch = nil
        API.store.save()
        out.ok, out.open, out.lastResult, out.note = true, "none", "none", "the watch and its result were dropped"
        return out
    end
    if open and args.now ~= true then
        out.ok = true
        out.note = "a watch is open: the look takes the second reading by itself from day " .. (num(W.day) + EQUAL.WATCH_DAYS) ..
            " on. { now = true, go = true } takes it today; { forget = true, go = true } drops it"
        return out
    end
    local sv = takeSurvey(pl, 0)
    if not sv.scanned then out.ok, out.error = false, "the squads could not be read"; return out end
    if open then
        W.result = EQUAL.watchCompare(W, sv, "the step, on day " .. cal.day)
        API.store.save()
        out.ok, out.open, out.result = true, "none", W.result
        return out
    end
    local lords = EQUAL.watchRead(sv)
    if #lords == 0 then
        out.ok, out.note = true, "no other lord has a hired company now, so there is nothing to watch: run the step again when one has (the step look lists them)"
        return out
    end
    L.watch = { day = cal.day, at = os.date("%H:%M:%S"), lords = lords }
    API.store.save()
    S.watchCheck = true
    out.ok, out.firstReading, out.lastResult = true, L.watch, "none"
    out.note = "kept. Play on: from day " .. (cal.day + EQUAL.WATCH_DAYS) .. " the look takes the second reading by itself (never during a battle of yours); fair_fight_status shows it under monthWatch. It proves the game's own rule when a village lord with silver kept his company and one without lost it"
    return out
end

-- -------- 0c. (0.4.0) the whole company home by the game's own door
-- fair_fight_step { step = "dismiss_company", lord = n, company = id }: A PROVEN CALL ON A NEW TARGET.
-- SquadComponent:SetSkillActive({ Value = squad }, 0 (Disband), true, false) on ONE squad of another lord's hired
-- company: the call that stands the player's own squad down (provisions, proven on the player's retinue only). By
-- the game's code the Disband skill on a squad whose company is in the hired list dismisses the whole company:
-- record, pay and every squad. Any hired company of another lord may be named (the player's word), paid or unpaid;
-- never one this mod made. Without lord and company: the list.
function EQUAL.dismissStep(args, pl, cal, sv, L)
    local out = { proven = EQUAL.DISMISS_PROVEN, squadBySquad = EQUAL.SQUAD_BY_SQUAD, theLooksWay = (EQUAL.hiredVia()) or "none yet" }
    local lord = args.lord ~= nil and sv.order[math.max(1, int(args.lord))] or nil
    local cid = tonumber(args.company)
    if not lord or not cid then
        local list, carried = {}, {}
        for i, l in ipairs(sv.order) do
            for _, c in ipairs(l.companies) do
                carried[c.id] = true
                list[#list + 1] = { lord = i, name = l.key, company = c.id, men = c.men, squads = #c.squads, cost = c.cost or "not in the game's hired list",
                    inTheGamesHiredList = sv.hired[c.id] ~= nil }
            end
        end
        local bare = {}
        for id in pairs(sv.hired) do if not carried[id] then bare[#bare + 1] = id end end
        table.sort(bare)
        out.ok = args.lord == nil and args.company == nil
        out.error = (not out.ok) and "no such lord or company: give { lord = n, company = id } from this list" or nil
        out.hiredCompaniesOfOtherLords = list
        out.inTheGamesHiredListWithNoSquadOfAnotherLord = bare
        out.note = "give { lord = n, company = id } from this list. (The last list also holds your own companies: this step never names them.)"
        return out
    end
    cid = math.floor(cid)
    local comp = nil
    for _, c in ipairs(lord.companies) do if c.id == cid then comp = c end end
    if not comp then out.ok, out.error = false, lord.key .. " has no hired company with the id " .. cid; return out end
    if cid >= EQUAL.FIRST_ID then out.ok, out.error = false, "company " .. cid .. " was made by this mod: not a company of the game's hired list"; return out end
    local sc = squadComp()
    if not sc then out.ok, out.error = false, "the squad component was not found"; return out end
    local standing, busy, men = companyStanding(sc, cid, lord.addr, comp.squads)
    if #standing == 0 then out.ok, out.error = false, "no squad of that company stands (as that lord's) now"; return out end
    local skip = args.skip == true
    local hired = readHired()
    out.lord, out.company, out.squads, out.men, out.squad, out.engagedOrFleeing = lord.key, cid, standing, men, standing[1], busy
    out.inTheGamesHiredListBefore = hired ~= nil and hired[cid] ~= nil
    out.lordsSilverBefore = lord.silver
    out.battleOn = S.fight.on == true or battleOn() == true
    out.call = "SquadComponent:SetSkillActive({ Value = " .. standing[1] .. " }, 0 (Disband), true, " .. tostring(skip) .. ")"
    if busy or out.battleOn then
        out.ok, out.error = false, "not now: a squad of the company is engaged or fleeing, or a battle of yours is on"
        return out
    end
    if args.go ~= true then
        out.ok, out.would = true, out.call
        out.note = "a proven call on a NEW TARGET (another lord's hired squad), never run: only with the player's word, and the whole company should leave. Add go = true to call it. { skip = true } passes true as the fourth argument, as the Co-op mod does (the game's own 'is this allowed' test is then left out); the default false is what is proven on the player's own squads"
        return out
    end
    local ok, what = gameSendHome(sc, nil, standing[1], "skill", { company = cid, lord = lord.key, men = men, skip = skip })
    out.ok, out.result = ok == true, what
    out.squadsStillThereRightAfter = (companyStanding(sc, cid, lord.addr, comp.squads))
    local after = readHired()
    out.inTheGamesHiredListRightAfter = after ~= nil and after[cid] ~= nil
    out.note = "the game acts some seconds after the call. Run { step = \"dismiss_company\" } with no lord after 5 to 10 seconds. It PASSES when company " .. cid ..
        " is in neither list there: no squad of it stands AND it is gone from the game's hired list. Squads gone while the company is still in the hired list is NOT a pass. After a pass: EQUAL.DISMISS_PROVEN = true in the plugin's file, and EQUAL.DISMISS_SKIP = the fourth argument that worked"
    S.survey = nil
    return out
end

-- -------- 0d. (0.4.0) the native path: the game's own numbers for the baron, through the framework's service
-- The plugin's `native` declaration, built when this file is read: the data file's block for each game build, with
-- ONE PATCH FOR EACH NUMBER the player may choose at each of the four places of EQUAL.NATIVE. The service takes no
-- number at the moment of asking (a patch's bytes are fixed when it is declared, before the plugin is started),
-- so the choice is made by name: <the place's id>_<the byte as two hex digits>. The service allows the same place
-- wanted another way; one plugin may hold a place one way only, so EQUAL.nativeTick puts the old one back first.
-- No group is declared: a group is applied whole, and these are alternatives.
-- Nothing here touches the game or the service: it reads one file of the mod's own and runs it with nothing in
-- reach. Returns the table, or nil when there is no usable data (EQUAL.nativeInfo.problem says why): the plugin
-- then declares nothing and works as it does without the service.
function EQUAL.nativeDecl()
    local info = EQUAL.nativeInfo
    local text = nil
    pcall(function() text = Bridge.readFile(Bridge.dir .. EQUAL.NATIVE_FILE) end)
    if type(text) ~= "string" or text == "" then info.problem = "the data file " .. EQUAL.NATIVE_FILE .. " was not found"; return nil end
    local chunk, err = load(text, "=" .. EQUAL.NATIVE_FILE, "t", {})
    if not chunk then info.problem = "the data file could not be read: " .. tostring(err); return nil end
    local ok, data = pcall(chunk)
    if not ok or type(data) ~= "table" then info.problem = "the data file did not return a table"; return nil end
    local decl, blocks = {}, 0
    for build, b in pairs(data) do
        if type(b) == "table" and type(b.patches) == "table" and type(b.routines) == "table" then
            local byId = {}
            for _, p in ipairs(b.patches) do if type(p) == "table" and type(p.id) == "string" then byId[p.id] = p end end
            local patches, routines = {}, {}
            for _, want in ipairs(EQUAL.NATIVE) do
                local p = byId[want.id]
                local t = p and p.tune
                if type(t) == "table" and math.type(t.min) == "integer" and math.type(t.max) == "integer" and type(p.expect) == "string" then
                    local bias = math.type(t.bias) == "integer" and t.bias or 0
                    local lo, hi = math.max(t.min, want.least), math.min(t.max, want.top)
                    local expect = p.expect:upper()
                    info[want.id] = { expect = expect, min = lo, max = hi, bias = bias }
                    routines[p.inside] = b.routines[p.inside]
                    for v = lo, hi do
                        local byte = string.format("%02X", (v - bias) & 0xFF)
                        if byte ~= expect then
                            patches[#patches + 1] = { id = want.id .. "_" .. byte, about = "the baron: " .. v .. " " .. want.what .. " (the game has " .. want.game .. ")",
                                at = p.at, expect = p.expect, write = byte, window = p.window, inside = p.inside, class = p.class, undo = p.undo }
                        end
                    end
                end
            end
            if #patches > 0 then
                decl[build] = { program = b.program, routines = routines, patches = patches }
                blocks = blocks + 1
            end
        end
    end
    if blocks == 0 then info.problem = "the data file " .. EQUAL.NATIVE_FILE .. " holds none of this plugin's four places"; return nil end
    return decl
end
-- The name of the patch that puts the number v at the place `want` (an entry of EQUAL.NATIVE). Returns the name
-- (nil: v is the game's own number there, nothing to ask), why it cannot be asked (or nil), and v as it is used
-- (a whole number within what the place can hold).
function EQUAL.nativeId(want, v)
    local i = EQUAL.nativeInfo[want.id]
    v = math.floor(num(v) + 0.5)
    if not i then return nil, EQUAL.nativeInfo.problem or "the data file has no such place", v end
    if v < i.min then v = i.min elseif v > i.max then v = i.max end
    local byte = string.format("%02X", (v - i.bias) & 0xFF)
    if byte == i.expect then return nil, nil, v end
    return want.id .. "_" .. byte, nil, v
end
-- The four numbers as the settings give them now: place id -> { id (the patch to ask for; nil: nothing to ask),
-- value, why (it cannot be asked), from }. The monthly sum left at its default is what his own army's row costs in
-- the company table, where this plugin has read that row in this run (the steps baron_price and coming, and the
-- look when BARON_OWN_PRICE is at work), at most 255; else the default itself, 90, the unmodded game's cost.
function EQUAL.nativeWant()
    local out = {}
    for _, want in ipairs(EQUAL.NATIVE) do
        local v, from = tonumber(setting(want.setting, want.default)) or want.default, "the setting " .. want.setting
        if want.id == "baron_monthly_pay" and v == want.default then
            local r = type(S.baron.rows) == "table" and S.baron.rows[1] or nil
            local c = type(r) == "table" and tonumber(r.costNow) or nil
            if c and c > 0 and math.floor(c) ~= v then
                v, from = math.min(want.top, math.floor(c)), "the cost on the company table's row " .. tostring(r.row) .. " as read in this run (the setting stands at its default)"
            end
        end
        local id, why, used = EQUAL.nativeId(want, v)
        out[want.id] = { id = id, value = used, why = why, from = from }
    end
    return out
end
-- Everything this plugin holds through the service goes back (the plugin stops). nat: the plugin's api.native.
function EQUAL.nativeBack(nat, why)
    local N = S.native
    for base, h in pairs(N.held) do
        local ok, e = false, "no native service"
        if nat then ok, e = nat.undo(h.id) end
        N.answers[base] = { asked = "undo " .. tostring(h.id) .. " (" .. tostring(why) .. ")", ok = ok == true, answer = ok == true and "put back" or tostring(e),
            at = os.date("%H:%M:%S") }
        N.held[base] = nil
    end
    N.state = "put back: " .. tostring(why)
end
-- From the look: at a start, and then at most every EQUAL.NATIVE_EVERY_S seconds. Plain Lua and the service's own
-- verbs: no game object is touched here. The order:
--   1. what this plugin holds and no longer wants goes back (also while the service is off: undo works then too);
--   2. off (the setting BARON_PAYS, LIVE_WRITES) or no service: nothing is asked, and this file's own book stands in;
--   3. the service is asked whether it is available (status); only then, for each number that is not the game's
--      own: ready(id), then apply(id). What it answered is kept for fair_fight_status.
-- When the monthly sum goes on or off through the service, this file's book for the baron stands aside or comes
-- back (EQUAL.purseFor): the purses and the queue of unpaid companies are looked at again.
function EQUAL.nativeTick()
    local N = S.native
    N.at, N.due = os.clock(), false
    local nat = API and API.native or nil
    local on = setting("BARON_PAYS", false) == true
    local before = EQUAL.nativePays()
    local function answer(base, asked, ok, why)
        N.answers[base] = { asked = asked, ok = ok == true, answer = ok == true and "done" or tostring(why), at = os.date("%H:%M:%S") }
    end
    local want = (on and LIVE_WRITES and nat) and EQUAL.nativeWant() or {}
    for base, h in pairs(N.held) do
        local w = want[base]
        if not (w and w.id == h.id) then
            local ok, why = false, "no native service"
            if nat then ok, why = nat.undo(h.id) end
            N.held[base] = nil
            answer(base, "undo " .. tostring(h.id), ok, why)
        end
    end
    -- The service is not available: is what this plugin holds still in force? apply on what is applied already asks
    -- nobody anything: it answers yes while the service still counts this plugin as that place's user (so also while
    -- no helper runs: the byte then stays until the game is closed), and no once the service has let go (switched
    -- off, the kill switch, a fault: it has put the byte back or will). What is no longer in force is forgotten
    -- here, so that this file's own book comes back for the baron. Returns how many are still in force.
    local function stillHeld()
        local n = 0
        for base, h in pairs(N.held) do
            local ok, why = nat.apply(h.id)
            -- (asked from the wrong thread the service answers nothing about the place: what is held stays held)
            if ok or tostring(why):find("game thread", 1, true) then n = n + 1
            else N.held[base] = nil; answer(base, "apply " .. tostring(h.id) .. " (is it still in force?)", false, why) end
        end
        return n
    end
    if not on then N.state = "off: the setting BARON_PAYS"
    elseif not LIVE_WRITES then N.state = "off: LIVE_WRITES is false"
    elseif not nat then N.state = "no native service in this framework (api.native is missing): this plugin's own book stands in for the baron"
    else
        local st = nat.status()
        if type(st) ~= "table" then st = { available = false, why = "no answer" } end
        N.service = { available = st.available == true, why = st.why, helper = st.helper, build = st.build, dataForThisBuild = st.declared, placesHeld = st.applied }
        if EQUAL.nativeInfo.problem then N.state = "nothing to ask: " .. EQUAL.nativeInfo.problem
        elseif st.available ~= true then
            local n = stillHeld()
            N.state = "waiting: the native service answers \"" .. tostring(st.why) .. "\"; nothing new is asked. Still in force from before: " .. n ..
                " number(s)" .. (EQUAL.nativePays() and "" or "; this plugin's own book stands in for the baron")
        elseif st.declared ~= true then
            stillHeld()
            N.state = "not available: this plugin has no data for this game build (" .. tostring(st.build) .. "); its own book stands in for the baron"
        else
            local inForce, refused = 0, 0
            for _, def in ipairs(EQUAL.NATIVE) do
                local w = want[def.id]
                if w and w.id then
                    local h = N.held[def.id]
                    local ok, why = true, nil
                    if not (h and h.id == w.id) then ok, why = nat.ready(w.id) end
                    if ok then ok, why = nat.apply(w.id) end
                    if ok then N.held[def.id] = { id = w.id, value = w.value }; inForce = inForce + 1
                    else N.held[def.id] = nil; refused = refused + 1 end
                    answer(def.id, "apply " .. w.id .. " (" .. tostring(w.value) .. ")", ok, why)
                elseif w and w.why then
                    answer(def.id, "nothing", false, w.why)
                end
            end
            N.state = "asked: " .. inForce .. " number(s) in force through the service, " .. refused .. " refused"
        end
    end
    local after = EQUAL.nativePays()
    if after ~= before then
        S.home.rebuild = true
        syncPurses()
        note("the baron pays: " .. (after and ("the game itself now takes " .. after .. " silver a month from him for each company (the native service); this plugin's own book stands aside for him")
            or "the game's own 1 silver a month stands again; this plugin's own book is back for him"))
    end
end
-- What the baron can afford, in plain words: his monthly gift at each AI aggressiveness against the monthly sum.
function EQUAL.afford(pay, gifts)
    local lines, most = {}, 0
    for i, g in ipairs(gifts) do
        most = math.max(most, g)
        lines[i] = "AI aggressiveness " .. (i - 1) .. ": given " .. g .. " silver a month, pays " .. pay .. " a month for each company: the gift pays for " ..
            (pay > 0 and math.floor(g / pay) or "any number of") .. " companies" .. (g < pay and (", short by " .. (pay - g) .. " a month for the first") or "")
    end
    if most < pay then
        lines[#lines + 1] = "at every aggressiveness the gift is below the monthly sum: he can pay only from silver he holds already, and a company he cannot pay breaks at its pay day, 30 days after the hire (the game's own rule, read from its code, untested in play)"
    end
    return lines
end
-- for fair_fight_status: what is asked of the native service, what it answered, what is in force, what he can afford
function EQUAL.nativeOut()
    local N = S.native
    local on = setting("BARON_PAYS", false) == true
    local want = EQUAL.nativeWant()
    local out = { setting = on, state = N.state or "not asked yet in this run", service = N.service or "not asked in this run",
        dataFile = EQUAL.NATIVE_FILE, dataProblem = EQUAL.nativeInfo.problem, numbers = {} }
    local now = {}
    for i, def in ipairs(EQUAL.NATIVE) do
        local w, h, a = want[def.id], N.held[def.id], N.answers[def.id]
        now[i] = on and w.value or def.game
        out.numbers[i] = { what = def.what, setting = def.setting, wanted = w.value, from = w.from, theGamesOwn = def.game,
            asksFor = (not on) and "nothing: the setting BARON_PAYS is off" or w.id or (w.why and ("nothing: " .. w.why)) or "nothing: this is the game's own number",
            inForceNow = h and h.value or def.game, lastAsked = a and a.asked or "nothing", theServiceAnswered = a and (a.at .. " " .. a.answer) or "nothing asked" }
    end
    local coin = setting("HONEST_COIN", true) ~= false
    out.whoChargesTheBaron = EQUAL.nativePays() and "the game itself, at the number set through the native service; this plugin's own book stands aside for him"
        or (coin and "the game takes its own 1 silver a month; this plugin's own book charges him the full cost (the purse, the clamp, unpaid)"
            or "the game takes its own 1 silver a month; the setting HONEST_COIN is off, so this plugin keeps no book either")
    out.whatHeCanAfford = EQUAL.afford(now[1], { now[2], now[3], now[4] })
    out.whatHeCanAffordIsFor = on and "the numbers wanted now" or "the game's own numbers (the setting is off)"
    out.note = EQUAL.NATIVE_SAYS
    return out
end

-- -------- 1. the price of the baron's own army
-- The player's price for one of the baron's rows: what the PLAYER pays for one squad, times the row's squads.
-- "What the player pays for one squad" is read off the same table: the ordinary company whose monthly cost is
-- nearest the game's cost of the baron's row (90), its cost divided by its squads. Among companies equally near,
-- the one that brings the most squads (the player's best bargain at that price, so the baron is never charged
-- more a squad than the player can get), then the first by row name. In 0.8.117: crazy_goose and greencaps, 90
-- silver for 3 squads, 30 a squad: 150 for the 5 squads of hildebolts_army, 210 for the 7 of hildebolts_army_large.
-- r.todo is "write" only when the row holds the game's own cost and the price is above it.
function EQUAL.priceRow(r, ordinary)
    r.price, r.perSquad, r.like, r.todo = nil, nil, nil, nil
    if not r.found then r.state = "refused: the row was not found in the company table (a table mod, or a game update)"; return end
    if not r.cost then r.state = "refused: the row's cost could not be read"; return end
    if not r.squads or r.squads < 1 then r.state = "refused: the row's list of units is empty or could not be read"; return end
    if r.squads ~= r.gameSquads then r.squadsNote = "the row holds " .. r.squads .. " squads, not the game's " .. r.gameSquads .. ": another mod's table?" end
    local best = nil
    for _, o in ipairs(ordinary) do                      -- (sorted by row name)
        local d = math.abs(o.cost - r.gameCost)
        if not best or d < best.d or (d == best.d and o.squads > best.o.squads) then best = { d = d, o = o } end
    end
    if not best then r.state = "refused: the table holds no ordinary company to take the player's price from"; return end
    r.perSquad = best.o.cost / best.o.squads
    r.like = best.o.row .. " (" .. best.o.cost .. " silver for " .. best.o.squads .. " squads)"
    r.price = math.floor(r.perSquad * r.squads + 0.5)
    local W = S.baron.wrote
    if W[r.row] and r.cost ~= W[r.row].new then W[r.row] = nil end     -- (the row no longer holds what was written: not ours any more)
    if r.price > EQUAL.MAX_PRICE then
        r.state = "refused: the price " .. r.price .. " is above " .. EQUAL.MAX_PRICE
    elseif W[r.row] then
        r.state = "written: this plugin wrote " .. W[r.row].new .. " (the game's " .. W[r.row].old .. " is put back when the plugin stops or the setting goes off)"
    elseif r.cost == r.gameCost then
        if r.price > r.cost then r.todo, r.state = "write", "the game's own cost: " .. r.price .. " would be written"
        else r.state = "nothing to write: the player's price (" .. r.price .. ") is not above the row's cost" end
    elseif r.cost == r.price then
        -- (this file's write of an earlier run whose record was lost: taken back as its own, so that it is put back)
        W[r.row] = { old = r.gameCost, new = r.cost, by = "found", at = os.date("%H:%M:%S") }
        r.state = "at the player's price already, with no record of the write: taken for this plugin's own of an earlier run"
    else
        r.state = "refused: the row's cost is " .. r.cost .. ", not the game's " .. r.gameCost .. " (another mod, or a game update): nothing is written"
    end
end
-- The company table as the price rule needs it, in plain values. NO TEXT of the game is read: a row is known by its
-- row name, and gives its cost (a number) and the length of its list of units. Returns { ok, why, rows = { one for
-- each of EQUAL.ROWS: row, found, cost, squads, gameCost, gameSquads, perSquad, like, price, todo, state },
-- ordinary = { { row, cost, squads } of every other row with a cost and units } }.
function EQUAL.readRows()
    local out = { ok = false, rows = {}, ordinary = {} }
    local own = {}
    for i, def in ipairs(EQUAL.ROWS) do
        own[def.row] = i
        out.rows[i] = { row = def.row, found = false, gameCost = def.cost, gameSquads = def.squads }
    end
    local dt = EQUAL.tableOf("DT_MercenaryCompanies", EQUAL.COMPANIES)
    if not dt then out.why = "the company table was not found"; return out end
    local ok, e = pcall(function()
        dt:ForEachRow(function(name, row)
            local key = EQUAL.nameOf(name)
            local cost, squads = nil, nil
            pcall(function() cost = tonumber(row.cost) end)
            pcall(function() squads = #row.units end)
            local i = own[key]
            if i then
                local r = out.rows[i]
                r.found, r.cost, r.squads = true, cost and math.floor(cost) or nil, squads
            elseif cost and cost > 0 and squads and squads > 0 then
                out.ordinary[#out.ordinary + 1] = { row = key, cost = math.floor(cost), squads = squads }
            end
        end)
    end)
    if not ok then out.why = "the company table could not be read: " .. tostring(e); return out end
    table.sort(out.ordinary, function(a, b) return a.row < b.row end)
    out.ok = true
    for _, r in ipairs(out.rows) do EQUAL.priceRow(r, out.ordinary) end
    return out
end
-- the two rows of a reading, for the status and the steps (plain values), kept as S.baron.rows
function EQUAL.rowsOut(R)
    local list = { at = os.date("%H:%M:%S"), problem = (not R.ok) and R.why or nil }
    for i, r in ipairs(R.rows) do
        list[i] = { row = r.row, found = r.found, costNow = r.cost, squads = r.squads, gamesCost = r.gameCost, gamesSquads = r.gameSquads,
            playersPriceASquad = r.perSquad and round(r.perSquad, 2) or nil, takenFrom = r.like, playersPrice = r.price, state = r.state,
            squadsNote = r.squadsNote }
    end
    S.baron.rows = list
    return list
end
function EQUAL.wroteOut()
    local list = {}
    for name, w in pairs(S.baron.wrote) do list[#list + 1] = { row = name, gamesCost = w.old, written = w.new, by = w.by, at = w.at, putBackError = w.backError } end
    table.sort(list, function(a, b) return a.row < b.row end)
    return list
end
-- ONE write: the cost on row i (1 or 2) of the baron's own. An Int on a data table row: the companies plugin's
-- step "row_cost", which has never been run in the live game. Guarded: the row is found by its name; its cost is
-- read again just before and must be the game's own; the price comes from the table. Read back at once. by:
-- "step" or "auto". Returns { ok, row, costBefore, price, costAfter, call, error, refused }.
function EQUAL.priceWrite(i, by)
    local def = EQUAL.ROWS[i]
    local res = { ok = false, row = def and def.row or nil }
    if not def then res.error, res.refused = "no such row: 1 or 2", true; return res end
    local R = EQUAL.readRows()
    EQUAL.rowsOut(R)
    if not R.ok then res.error = R.why; return res end
    local r = R.rows[i]
    res.costBefore, res.squads, res.price, res.takenFrom = r.cost, r.squads, r.price, r.like
    if r.todo ~= "write" then res.error, res.refused = r.state, true; return res end
    local dt = EQUAL.tableOf("DT_MercenaryCompanies", EQUAL.COMPANIES)
    local row = nil
    pcall(function() row = dt:FindRow(def.row) end)
    if not row then res.error = "the row was not found again: nothing was written"; return res end
    local cur = nil
    pcall(function() cur = tonumber(row.cost) end)
    if cur ~= def.cost then
        res.error, res.refused = "the row's cost is " .. tostring(cur) .. ", not the game's " .. def.cost .. ": nothing was written", true
        return res
    end
    res.call = "DT_MercenaryCompanies row " .. def.row .. ": cost = " .. r.price .. " (it is " .. cur .. ")"
    note("the baron's own army (" .. by .. "): writing " .. res.call)
    local ok, e = pcall(function() row.cost = r.price end)
    pcall(function() res.costAfter = tonumber(dt:FindRow(def.row).cost) end)
    if ok and res.costAfter == r.price then
        S.baron.wrote[def.row] = { old = cur, new = r.price, by = by, at = os.date("%H:%M:%S") }
        res.ok = true
        EQUAL.log("the baron's own army: " .. def.row .. " (" .. r.squads .. " squads) now costs him " .. r.price .. " silver a month, as " ..
            r.squads .. " squads would cost you (the game's " .. cur .. "; " .. by .. ")")
    else
        res.error = (not ok) and ("the write failed: " .. tostring(e)) or ("the row read " .. tostring(res.costAfter) .. " after the write")
        -- (a write that took another value than asked: the game's own goes back on, if it will)
        if res.costAfter ~= nil and res.costAfter ~= cur then
            pcall(function() row.cost = cur end)
            pcall(function() res.costPutRight = tonumber(dt:FindRow(def.row).cost) end)
        end
    end
    note("the baron's own army: " .. (res.ok and ("written and read back: " .. def.row .. " costs " .. r.price) or res.error))
    EQUAL.rowsOut(EQUAL.readRows())
    return res
end
-- The costs this file wrote are put back: only on a row that still holds what was written (anything else on it is
-- not this file's to touch; the record is then dropped). only = "auto": what the look wrote (and what was taken
-- back as an earlier run's) goes back, a step's write stays. With no table to be found (no game) the records are
-- kept for the next start. Returns how many rows were put back.
function EQUAL.priceBack(why, only)
    local W = S.baron.wrote
    if next(W) == nil then return 0 end
    local dt = EQUAL.tableOf("DT_MercenaryCompanies", EQUAL.COMPANIES)
    if not dt then return 0 end
    local names = {}
    for name, w in pairs(W) do
        if not only or w.by ~= "step" then names[#names + 1] = name end
    end
    table.sort(names)
    local n = 0
    for _, name in ipairs(names) do
        local w = W[name]
        local row = nil
        pcall(function() row = dt:FindRow(name) end)
        if row then
            local cur = nil
            pcall(function() cur = tonumber(row.cost) end)
            if cur == w.new then
                note("the baron's own army: putting cost " .. w.old .. " back on row " .. name .. " (" .. tostring(why) .. ")")
                local ok, e = pcall(function() row.cost = w.old end)
                local back = nil
                pcall(function() back = tonumber(dt:FindRow(name).cost) end)
                if ok and back == w.old then
                    n = n + 1
                    W[name] = nil
                    EQUAL.log("the baron's own army: " .. name .. " costs the game's " .. w.old .. " again (" .. tostring(why) .. ")")
                else
                    w.backError = (not ok) and tostring(e) or ("the row read " .. tostring(back) .. " after the write")
                    note("the baron's own army: " .. name .. " could not be put back: " .. w.backError)
                end
            else
                W[name] = nil                            -- (it holds something else now: left alone and forgotten)
            end
        end
    end
    return n
end
-- is the look's own writing on? Returns on, and its state in words (live: LIVE_WRITES, handed in by the look)
function EQUAL.priceState(live)
    if setting("BARON_OWN_PRICE", false) ~= true then return false, "off: the setting BARON_OWN_PRICE" end
    if not live then return false, "off: LIVE_WRITES is false" end
    if not EQUAL.PRICE_PROVEN then
        return false, "waiting: the setting is on, but the write has not been proven in the live game yet (the step baron_price); nothing is written by the look"
    end
    if S.rested.baron then return false, "rested for this run: " .. tostring(S.rested.baron) end
    return true, "on"
end
-- From the look, only when due: the plugin's start, a load, a month's turn, a jump of the calendar (a table edit
-- lives as long as the game's run and no longer, and nothing says when another mod rewrites the row). Off: what the
-- look itself wrote earlier goes back. On: each of the two rows is written if it holds the game's own cost; a row
-- that holds anything else is left alone (its state says why). A write that fails rests the path for the run.
function EQUAL.priceTick(live)
    local B = S.baron
    if not B.due then return end
    if not player() then return end                      -- the menu or a loading screen: asked again at the next look
    B.due = false
    local on, state = EQUAL.priceState(live)
    B.state = state
    if not on then
        EQUAL.priceBack(state, "auto")
        return
    end
    local wrote = 0
    for i in ipairs(EQUAL.ROWS) do
        local res = EQUAL.priceWrite(i, "auto")
        if res.ok then wrote = wrote + 1
        elseif not res.refused then
            S.rested.baron = tostring(res.error)
            B.state = "rested for this run: " .. S.rested.baron
            note("the baron's own army: the look's writing rests for this run (" .. S.rested.baron .. ")")
            return
        end
    end
    B.state = "on: " .. wrote .. " row(s) written at this look, " .. count(B.wrote) .. " held at the player's price"
end

-- -------- 2. what a challenge will bring
-- engine.challenges, entry by entry, as plain values: A READ NOBODY OF OURS HAS MADE (2026-12-13; other mods read
-- the list). By the house rules: an object is asked for its class before anything of it is read (isPawn,
-- isRegion); what is kept is addresses, numbers and a region's own name (a field of the region, not of the
-- entry); NO text inside an entry is read; an entry is the list's element itself (never :get() on a record in a
-- list); no list is read past its end. The field names are FChallenge's as our pages give them from the header
-- dump (challengedPawn, challengedBy, inRegardsTo, DaysLeft, status); whether inRegardsTo is a list of regions or
-- one region was not looked up: both are taken. Returns the entries and how many the list holds; or nil and why.
function EQUAL.readChallenges()
    local okE, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
    if not (okE and valid(eng)) then return nil, "the engine was not found" end
    local list, n = {}, nil
    local ok, e = pcall(function()
        local arr = eng.challenges
        n = #arr
        for i = 1, math.min(n, EQUAL.MAX_CHALLENGES) do
            local c = arr[i]
            local rec = { i = i }
            -- (0.7.0: each lord's name too, for the field rule's records: a field of his pawn, not of the entry)
            pcall(function() local p = c.challengedPawn; if isPawn(p) then rec.challenged = addr(p); rec.challengedName = lordKey(p) end end)
            pcall(function() local p = c.challengedBy; if isPawn(p) then rec.by = addr(p); rec.byName = lordKey(p) end end)
            pcall(function()
                local rs = c.inRegardsTo
                local r = nil
                if isRegion(rs) then r = rs
                else
                    local k = #rs
                    rec.regions = k
                    if k >= 1 then r = EQUAL.objAt(rs, 1) end
                    if not isRegion(r) then r = nil end
                end
                if not r then return end
                rec.region = addr(r)
                pcall(function() rec.regionName = r.regionName:ToString() end)
                pcall(function() local own = r.ownerPawn; if isPawn(own) then rec.regionOwner = addr(own) end end)
            end)
            pcall(function() rec.daysLeft = tonumber(c.DaysLeft) end)
            pcall(function() rec.status = tonumber(c.status) end)
            -- (0.7.0, for the field rule: two more whole numbers of the entry. FChallenge in the header dump: ID,
            -- challengedPawn, challengedBy, inRegardsTo (a list of regions), DaysLeft, status, DaysInBattle)
            pcall(function() rec.id = tonumber(c.ID) end)
            pcall(function() rec.daysInBattle = tonumber(c.DaysInBattle) end)
            list[#list + 1] = rec
        end
    end)
    if not ok or n == nil then return nil, "engine.challenges could not be read: " .. tostring(e) end
    return list, n
end
-- What the game will hire for each other lord who stands in a challenge (plain Lua; the reading above, the survey's
-- lords and the two rows). The game takes the FIRST entry a lord stands in, as challenged or as challenger, and
-- the first region of that entry. Its second own row comes on top only when that region is his own and his last
-- ("his last" by this file's count of the regions he owns: the game asks a list of his that Lua cannot read).
function EQUAL.comingLines(sv, entries, R)
    local lines, done = {}, {}
    local first, large = R.rows[1], R.rows[2]
    for _, c in ipairs(entries) do
        for _, side in ipairs({ "challenged", "by" }) do
            local a = c[side]
            local lord = a and sv.lords[a] or nil
            if lord and not done[a] then
                done[a] = true
                local where = c.regionName or (c.region and ("the region " .. hex(c.region))) or "a region that could not be read"
                local e = { lord = lord.key, standsAs = side == "challenged" and "the challenged" or "the challenger", region = where,
                    challengeDaysLeft = c.daysLeft, row = first.row, squads = first.squads or "not read", costAMonth = first.cost or "not read",
                    landsAfterTheHire = EQUAL.LANDS_IN_DAYS .. " days", mayBeHiredAgainAfter = EQUAL.AGAIN_DAYS .. " days", silverTest = "none" }
                -- (has he one already? The companies plugin's own records know a hired company's key: plain Lua)
                local have = 0
                for _, co in ipairs(lord.companies) do if companyRecord(co) == first.row then have = have + 1 end end
                e.ofThisRowInHisServiceNow = have
                e.text = lord.key .. " stands in a challenge over " .. where .. " (" .. e.standsAs .. (c.daysLeft and (", " .. int(c.daysLeft) .. " days left") or "") ..
                    "): the game's " .. first.row .. ", " .. tostring(e.squads) .. " squads at " .. tostring(e.costAMonth) ..
                    " silver a month, lands at " .. where .. " about " .. EQUAL.LANDS_IN_DAYS .. " days after the game hires it, whatever is in his purse"
                if c.region and c.regionOwner == a and lord.regions == 1 then
                    e.lastStand = { row = large.row, squads = large.squads or "not read", costAMonth = large.cost or "not read" }
                    e.text = e.text .. "; it is his last region, so " .. large.row .. " (" .. tostring(e.lastStand.squads) .. " squads) comes too"
                end
                lines[#lines + 1] = e
            end
        end
    end
    table.sort(lines, function(x, y) return x.lord < y.lord end)
    return lines
end
-- The reading and its lines, kept for the status (S.coming) and written once per lord and region to the plugin's
-- log (L.coming, per save: which were said already). No message, no popup, no letter. sv: a survey to use (the
-- step's); else one no older than K.DAY_SURVEY_S. Returns S.coming, or nil and why.
function EQUAL.comingRead(by, sv)
    local pl = player()
    local cal = calendar()
    if not (pl and cal) then return nil, "no game is running" end
    note("coming (" .. by .. "): reading engine.challenges")
    local entries, n = EQUAL.readChallenges()
    if not entries then return nil, n end
    sv = sv or takeSurvey(pl, K.DAY_SURVEY_S)
    local R = EQUAL.readRows()
    EQUAL.rowsOut(R)
    local lines = EQUAL.comingLines(sv, entries, R)
    local plain = {}
    for i, c in ipairs(entries) do
        plain[i] = { entry = c.i, challenged = hex(c.challenged), challengedBy = hex(c.by), regionsNamed = c.regions, region = c.regionName or hex(c.region),
            regionOwner = hex(c.regionOwner), daysLeft = c.daysLeft, status = c.status }
    end
    S.coming = { at = os.date("%H:%M:%S"), day = cal.day, by = by, challenges = n, entries = plain, lines = lines, note = EQUAL.COMING_NOTE,
        rowsProblem = (not R.ok) and R.why or nil }
    pcall(function()
        local L = book()
        if type(L.coming) ~= "table" then L.coming = {} end
        local live, changed = {}, false
        for _, e in ipairs(lines) do
            local k = e.lord .. "|" .. tostring(e.region)
            live[k] = true
            if L.coming[k] == nil then
                L.coming[k] = cal.day
                logLine(L, cal.day, "coming: " .. e.text)
                changed = true
            end
        end
        for k in pairs(L.coming) do
            if not live[k] then L.coming[k] = nil; changed = true end
        end
        if changed then API.store.save() end
    end)
    note("coming: " .. n .. " challenge(s), " .. #lines .. " of them with another lord in it")
    return S.coming
end

-- -------- 2b. (0.7.0, 2026-12-14) the side that holds the field wins a battle for a region
-- The rule is at the top of this file (lever 6); what was seen in play and what was not stands at EQUAL.FIELD_PROVEN.
-- A = the challenged (challengedPawn), B = the challenger (challengedBy), R = the first region of inRegardsTo.
-- Read from the game's program (private notes, 2026-12-14): the game's day step counts DaysLeft down (DaysInBattle
-- up in Combat) and, below 0, ends the challenge BY ITS STATUS: status 0 gives the region to the challenger, any
-- other status to the challenged; it removes the record and makes peace. The status is rewritten by a 2-second timer,
-- so "write the status and wait for the day" does not hold: the writes and the call are made in one Lua run.
EQUAL.FIELD_STATUS = { [0] = "0 (Winning, from the challenger's side)", [1] = "1 (Losing, from the challenger's side)", [2] = "2 (Combat)", [3] = "3 (Paused)" }
EQUAL.FIELD_WARNING = "WARNING, read this before go = true: it writes numbers into a record of the engine's own list of challenges and calls engine:updateChallengeDay(). That route ran clean ONCE in play (2026-12-14 18:31, by hand: one battle in the list, the challenged side winning). NOT SEEN YET: the challenger winning, more than one battle in the list, the game paused, a save and load afterwards. The game may hang or crash: SAVE FIRST. The battle ends at once and cannot be put back"
-- the three settings as plain values: on, and whole days within what the settings offer
function EQUAL.fieldRules()
    local function whole(k, d, lo, hi)
        local v = math.floor((tonumber(setting(k, d)) or d) + 0.5)
        if v < lo then v = lo elseif v > hi then v = hi end
        return v
    end
    return { on = setting("FIELD_RULE", true) ~= false, hold = whole("FIELD_HOLD_DAYS", 5, 1, 30), grace = whole("FIELD_GRACE_DAYS", 20, 0, 60) }
end
-- why the day's look ends no battle by itself; nil when it does
function EQUAL.fieldNotDone(R)
    if not R.on then return "the setting FIELD_RULE is off" end
    if not EQUAL.FIELD_PROVEN then return "FIELD_PROVEN is false" end
    if not LIVE_WRITES then return "LIVE_WRITES is false" end
    if S.rested.fieldEnd then return "rested for this run: " .. tostring(S.rested.fieldEnd) end
    return nil
end
-- a side by its pawn's address: "you", or the lord's name (as read with the challenge; else his pawn is looked for)
function EQUAL.sideName(a, mine, name)
    if a == nil then return "nobody" end
    if a == mine then return "you" end
    if type(name) == "string" then return name end
    local p = lordPawn(mine, a)
    return p and lordKey(p) or ("the lord at " .. hex(a))
end
-- how many regions the pawn at this address owns, counted now (ownerPawn: the survey's read); nil when no region
-- could be read at all
function EQUAL.regionsOf(a)
    local ok, all = pcall(FindAllOf, "BP_Region_C")
    if not ok or type(all) ~= "table" then return nil end
    local n = 0
    for _, r in ipairs(all) do
        if valid(r) then
            pcall(function() local own = r.ownerPawn; if valid(own) and addr(own) == a then n = n + 1 end end)
        end
    end
    return n
end
-- One squad as the field rule needs it, read afresh (the survey gives the squads' numbers and may be minutes, that
-- is game days, old): { id, type, owner (pawn's address), region (address), called (to arms), engaged, control, men
-- (living, in the squad's own list) }. nil when it is no squad of militia, hired men or retinue, or stands in none
-- of the regions asked for (its men are then not counted at all).
function EQUAL.fieldSquad(sc, id, regions)
    local e = nil
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local q = sc:GetSquad({ Value = id })
        local kind = math.floor(num(q.squadType))
        if kind < 1 or kind > 3 then return end
        local reg = q.currentRegion
        if not isRegion(reg) then return end
        local ra = addr(reg)
        if not (ra and regions[ra]) then return end
        local p = q.ownerPawn
        if not valid(p) then return end
        local r = { id = id, type = kind, owner = addr(p), region = ra, men = 0 }
        r.called = (calledUp(q))
        r.engaged = q.isEngaged == true
        r.control = math.floor(num(q.Control))
        local arr = q.unitArr
        for j = 1, #arr do
            local x = arr[j]:get()
            if valid(x) and x.dead ~= true then r.men = r.men + 1 end
        end
        e = r
    end)
    return e
end
-- What the rule sees now (READS ONLY, of kinds this file makes every day): the challenges, and for each one that
-- could be read both sides' men in the field, whether a squad of either side is engaged there, and the sides'
-- names. maxAge: how old, in seconds, the survey that gives the squads' numbers may be (0: read anew; never read
-- anew during a battle of the player's). Returns { entries, n, mine, men = { [k] = { A, B, engaged } }, names =
-- { [k] = { A, B, key } }, myRegions, surveyAge }; or nil and why.
function EQUAL.fieldSee(pl, sc, maxAge)
    local entries, n = EQUAL.readChallenges()
    if not entries then return nil, n end
    local mine = addr(pl)
    local see = { entries = entries, n = n, mine = mine, men = {}, names = {} }
    if #entries == 0 then return see end                 -- (no battle for a region: no squad is read)
    if S.fight.on and not S.survey then return nil, "a battle of yours is on and the squads have not been read yet" end
    local sv = takeSurvey(pl, (S.fight.on and S.survey) and 1e9 or maxAge)
    if not sv.scanned then return nil, "the squads could not be read" end
    see.surveyAge = os.clock() - sv.at
    local regions = {}
    for _, c in ipairs(entries) do if c.region then regions[c.region] = true end end
    local squads = {}
    for id, q in pairs(sv.squadList) do
        local s = EQUAL.fieldSquad(sc, id, regions)
        if s then
            if q.mine then s.owner = mine end            -- (a squad in the player's own list of squads is the player's)
            squads[#squads + 1] = s
        end
    end
    see.myRegions = EQUAL.regionsOf(mine)
    for k, c in ipairs(entries) do
        if c.challenged and c.by and c.region and c.challenged ~= c.by then
            local m = { A = 0, B = 0, engaged = false }
            for _, s in ipairs(squads) do
                local side = s.region == c.region and ((s.owner == c.challenged and "A") or (s.owner == c.by and "B")) or nil
                if side then
                    if s.engaged then m.engaged = true end
                    if s.men > 0 and s.control ~= FLEEING and (s.called or s.type == EQUAL.MERCENARIES) then m[side] = m[side] + s.men end
                end
            end
            see.men[k] = m
            local A, B = EQUAL.sideName(c.challenged, mine, c.challengedName), EQUAL.sideName(c.by, mine, c.byName)
            see.names[k] = { A = A, B = B, key = (A == "you" and MIL.PLAYER or A) .. "|" .. (B == "you" and MIL.PLAYER or B) .. "|" ..
                tostring(c.regionName or "?") .. "|" .. tostring(c.id or "?") }
        end
    end
    return see
end
-- ONE CHALLENGE'S DAY (plain Lua: no game read, no write). c: the entry as read; rec: its record, CHANGED here (the
-- caller hands a copy when nothing is to be kept); men: { A, B, engaged }; g: { mine, myRegions, nameA, nameB,
-- notDone }. A day is counted once (rec.day). Returns the line: plain values, .text the sentence for the log and the
-- status, .wins "challenged" / "challenger" only when the rule gives the battle to that side today.
function EQUAL.fieldJudge(c, rec, men, today, R, g)
    local function who(side)
        local a = side == "A" and c.challenged or c.by
        if a == g.mine then return "you" end
        return side == "A" and g.nameA or g.nameB
    end
    local function has(name) return name == "you" and "you have" or (name .. " has") end
    local where = c.regionName or "a region"
    if men.A > 0 then rec.seenA = true end
    if men.B > 0 then rec.seenB = true end
    if not tonumber(rec.first) or today < rec.first then rec.first = today end
    local skip = (c.status == EQUAL.COMBAT and "the game has the battle in combat") or (men.engaged and "a squad is fighting there") or nil
    local now = (men.A > 0 and men.B == 0 and "A") or (men.B > 0 and men.A == 0 and "B") or nil
    if rec.day ~= today then
        rec.day = today
        if skip then                                     -- (the day is not counted, and nothing starts anew)
        elseif not now then rec.holder, rec.days = nil, 0
        elseif rec.holder == now then rec.days = int(rec.days) + 1
        else rec.holder, rec.days = now, 1 end
    end
    local h = rec.holder
    local days = int(rec.days)
    local since = today - rec.first
    local e = { challenge = c.i, id = c.id, challenged = who("A"), challenger = who("B"), region = where,
        status = EQUAL.FIELD_STATUS[c.status] or tostring(c.status), daysLeft = c.daysLeft,
        menOfTheChallenged = men.A, menOfTheChallenger = men.B, holder = h and who(h) or "nobody",
        daysHeld = days, holdDays = R.hold, firstSeenOnDay = rec.first, graceDaysLeft = math.max(0, R.grace - since) }
    if skip then
        e.text = "the field at " .. where .. ": " .. skip .. ", so the day is not counted (the count stands: " ..
            (h and (who(h) .. " alone, day " .. days .. " of " .. R.hold) or "nobody holds it alone") .. ")"
    elseif not h or now ~= h then
        e.text = "the field at " .. where .. ": " .. ((men.A > 0 and men.B > 0) and "both sides have men there, so nobody holds it alone"
            or (now and (who(now) .. " alone now, not counted yet") or "neither side has men there"))
    else
        local o = h == "A" and "B" or "A"
        local X, Y = who(h), who(o)
        local came = rec["seen" .. o] == true
        if came then e.graceDaysLeft, e.theOtherSideCameAndIsGone = 0, true end
        if days < R.hold then
            e.text = "the field at " .. where .. " is held by " .. X .. " alone, day " .. days .. " of " .. R.hold
        elseif not came and since < R.grace then
            e.text = has(X) .. " held the field at " .. where .. " for " .. R.hold .. " days; the battle is not ended before day " ..
                (rec.first + R.grace) .. ": " .. has(Y) .. " not had men there yet, and may still come until then"
        else
            local head = has(X) .. " held the field at " .. where .. " for " .. R.hold .. " days" ..
                (came and (" (" .. has(Y) .. " been there and has no men left there)") or "")
            local loser = o == "A" and c.challenged or c.by
            if loser == g.mine and (c.regionOwner == g.mine or c.regionOwner == nil) and (g.myRegions == nil or g.myRegions <= 1) then
                e.yourLastRegion = true
                e.text = head .. ": the battle is NOT ended by this rule, because " .. where .. " is your last region and losing it would end your game"
            else
                local favour = X == "you" and "your" or "his"
                e.wins = h == "A" and "challenged" or "challenger"
                e.text = head .. ": the battle " .. (g.notDone and ("would be ended in " .. favour .. " favour (not done: " .. g.notDone .. ")")
                    or ("is ended in " .. favour .. " favour"))
            end
        end
    end
    return e
end
-- Every challenge judged for the day. commit false: on copies of the records, nothing kept (the step "field", and
-- the day's first look). commit true: the records are the book's, a line that changed is written to the plugin's
-- log once, records of challenges that are gone are dropped, the store is saved. Returns the lines.
function EQUAL.fieldPass(L, see, today, R, commit, notDone)
    if type(L.field) ~= "table" then L.field = {} end
    local lines, live, changed = {}, {}, false
    for k, c in ipairs(see.entries) do
        local nm, e = see.names[k], nil
        if not nm then
            e = { challenge = c.i, text = "challenge " .. tostring(c.i) .. ": a lord or the region could not be read, so it is left alone" }
        else
            live[nm.key] = true
            local rec = type(L.field[nm.key]) == "table" and L.field[nm.key] or {}
            if not commit then
                local copy = {}
                for f, v in pairs(rec) do copy[f] = v end
                rec = copy
            end
            e = EQUAL.fieldJudge(c, rec, see.men[k], today, R, { mine = see.mine, myRegions = see.myRegions, nameA = nm.A, nameB = nm.B, notDone = notDone })
            e.isNew = e.text ~= rec.said
            if commit then
                L.field[nm.key], changed = rec, true
                if e.isNew then rec.said = e.text; logLine(L, today, e.text) end
            end
        end
        lines[#lines + 1] = e
    end
    if commit then
        for key in pairs(L.field) do
            if not live[key] then L.field[key] = nil; changed = true end
        end
        if changed then API.store.save() end
    end
    return lines
end
-- ENDING ONE BATTLE: the only way this file does it, for the day's look and for the step "field_once".
-- spec: { i (the entry's place in the list), winner = "challenged" / "challenger", go, by, expect (the entry as the
-- look read it: the two pawns' and the region's addresses and the ID must still be the ones at that place), id (the
-- step's: the entry's ID must be this number) }.
-- Before anything is written: the engine, both pawns and the region are asked for their class; the status is not
-- Combat; the loser is not the human player in the player's last region; every number that will be changed was
-- read. Without go the answer says what would be written and called (res.dry). With go, IN ONE LUA RUN:
--   1. status on the battle's entry (1: the challenged wins, 0: the challenger wins), read back through a FRESH
--      element of the list; if it did not hold: put back, stop.
--   2. on every OTHER entry the day the call brings is cancelled (DaysLeft + 1; DaysInBattle - 1 in Combat, not
--      below 0), each read back; if one did not hold: all put back, stop.
--   3. DaysLeft = 0 on the battle's entry, LAST, read back; if it is not 0: all put back, stop. Then at once
--      engine:updateChallengeDay(). DaysLeft is never left at 0 without that call in the same run: with the status
--      rewritten by the game's timer, the game's next day would hand the region to the challenger. For the same
--      reason: when after the call the list is as long as before and the entry still holds DaysLeft 0 (the call
--      failed or did nothing), DaysLeft and the status are put back.
-- (The brief's order was status, DaysLeft, the other entries, the call. DaysLeft is written LAST here so that no
-- failure of another write can leave it at 0; for the game the order of writes inside one run is all the same.)
-- An entry is always the list's element itself, fetched anew for every read and write and never kept: after the call
-- no wrapper of an entry exists. Read back afterwards: the list's length and the region's ownerPawn (the region
-- found again by its path). ok ONLY when the list is one shorter and the region is the winner's.
function EQUAL.fieldEnd(spec)
    local res = { ok = false, challenge = spec.i, winner = spec.winner, by = spec.by }
    local function refuse(why) res.refused, res.error = true, tostring(why) .. ": nothing was written and nothing called"; return res end
    if spec.winner ~= "challenged" and spec.winner ~= "challenger" then return refuse("the winner must be \"challenged\" or \"challenger\"") end
    local okE, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
    if not (okE and valid(eng) and isA(eng, EQUAL.ENGINE)) then return refuse("the engine was not found, or it is not of the engine's class") end
    local pl = player()
    if not pl then return refuse("the player's pawn was not found") end
    local mine = addr(pl)
    local i = tonumber(spec.i)
    -- one number of the entry at place k, through a fresh element of the list (k is never past the list's end)
    local function get(k, field) local v = nil; pcall(function() v = tonumber(eng.challenges[k][field]) end); return v end
    local function put(k, field, v) pcall(function() eng.challenges[k][field] = v end) end
    local plan = nil
    local ok, why = pcall(function()
        local n = #eng.challenges
        res.challengesBefore = n
        if not i or i ~= math.floor(i) or i < 1 or i > n then error("challenge " .. tostring(spec.i) .. " names no entry (the list holds " .. n .. ")", 0) end
        if n > EQUAL.MAX_CHALLENGES then error("the list holds " .. n .. " challenges, more than the " .. EQUAL.MAX_CHALLENGES .. " this file reads", 0) end
        local c = eng.challenges[i]
        local pA, pB = c.challengedPawn, c.challengedBy
        if not (isPawn(pA) and isPawn(pB)) then error("a lord of challenge " .. i .. " is not valid, or is no lord's pawn", 0) end
        local rs, r = c.inRegardsTo, nil
        if isRegion(rs) then r = rs elseif #rs >= 1 then r = EQUAL.objAt(rs, 1) end
        if not isRegion(r) then error("the region of challenge " .. i .. " is not valid, or is no region", 0) end
        local st, left, cid = tonumber(c.status), tonumber(c.DaysLeft), tonumber(c.ID)
        if st == nil or left == nil then error("the status or DaysLeft of challenge " .. i .. " could not be read as a number", 0) end
        local A, B, ra = addr(pA), addr(pB), addr(r)
        local x = spec.expect
        if x and (x.challenged ~= A or x.by ~= B or x.region ~= ra or (x.id ~= nil and x.id ~= cid)) then
            error("challenge " .. i .. " is not the one that was judged (the list has changed)", 0)
        end
        if spec.id ~= nil and tonumber(spec.id) ~= cid then error("challenge " .. i .. " has the ID " .. tostring(cid) .. ", not " .. tostring(spec.id), 0) end
        local where = "the region"
        pcall(function() local s = r.regionName:ToString(); if type(s) == "string" and s ~= "" then where = s end end)
        res.id, res.region = cid, where
        res.challenged, res.challenger = A == mine and "you" or lordKey(pA), B == mine and "you" or lordKey(pB)
        res.statusNow, res.daysLeftNow = EQUAL.FIELD_STATUS[st] or tostring(st), left
        if st == EQUAL.COMBAT then error("the game has this battle in combat (status 2)", 0) end
        local winA = spec.winner == "challenged"
        local own, ownA = r.ownerPawn, nil
        if valid(own) then ownA = addr(own) end
        if (winA and B or A) == mine and (ownA == mine or ownA == nil) then
            local k = EQUAL.regionsOf(mine)
            if k == nil or k <= 1 then error(where .. " is your last region: losing it would end your game (the game's defeat routine)", 0) end
        end
        local others = {}
        for j = 1, n do
            if j ~= i then
                local s2 = get(j, "status")
                if s2 == nil then error("the status of challenge " .. j .. " could not be read", 0) end
                local field = s2 == EQUAL.COMBAT and "DaysInBattle" or "DaysLeft"
                local old = get(j, field)
                if old == nil then error(field .. " of challenge " .. j .. " could not be read", 0) end
                local new = s2 == EQUAL.COMBAT and math.max(0, old - 1) or old + 1
                if new ~= old then others[#others + 1] = { j = j, field = field, old = old, new = new } end
            end
        end
        plan = { n = n, st = st, left = left, want = winA and EQUAL.LOSING or EQUAL.WINNING, others = others, winner = winA and A or B,
            winnerName = winA and res.challenged or res.challenger, where = where, regionPath = pathOf(r), regionAddr = ra }
    end)
    if not ok or not plan then return refuse(why or "the challenge could not be read") end
    -- (nothing of the entry is held from here on: plain numbers, addresses and one path)
    local writes = { "challenges[" .. i .. "].status: " .. plan.st .. " -> " .. plan.want .. " (" .. (plan.want == EQUAL.LOSING and "the challenged wins" or "the challenger wins") .. ")" }
    for _, o in ipairs(plan.others) do
        writes[#writes + 1] = "challenges[" .. o.j .. "]." .. o.field .. ": " .. o.old .. " -> " .. o.new .. " (another battle: the day the call brings is cancelled)"
    end
    writes[#writes + 1] = "challenges[" .. i .. "].DaysLeft: " .. plan.left .. " -> 0"
    local call = "engine:updateChallengeDay()"
    if spec.go ~= true then
        res.ok, res.dry = true, true
        res.would = { writes = writes, call = call, afterwards = "the game's own day step ends the battle by its status: " .. plan.where .. " goes to (or stays with) " ..
            plan.winnerName .. ", the record leaves the list and the two lords are at peace. Counted as ok only when the list is one shorter and the region is the winner's" }
        return res
    end
    if not LIVE_WRITES then return refuse("LIVE_WRITES is false") end
    note("the field (" .. tostring(spec.by or "?") .. "): ending challenge " .. i .. " over " .. plan.where .. " for " .. plan.winnerName .. ": status " ..
        plan.st .. " -> " .. plan.want .. ", DaysLeft " .. plan.left .. " -> 0, then " .. call)
    res.wrote = {}
    -- 1. the status
    put(i, "status", plan.want)
    local got = get(i, "status")
    if got ~= plan.want then
        if got ~= plan.st then put(i, "status", plan.st) end
        res.statusNow = get(i, "status")
        res.error = "the status did not hold (written " .. plan.want .. ", read back " .. tostring(got) .. "): DaysLeft was not written and nothing was called"
        return res
    end
    res.wrote[1] = writes[1]
    -- 2. the other battles' day
    local done = {}
    local function undo()
        for k = #done, 1, -1 do put(done[k].j, done[k].field, done[k].old) end
        put(i, "status", plan.st)
        res.putBack, res.wrote = true, {}
        res.statusNow, res.daysLeftNow = get(i, "status"), get(i, "DaysLeft")
    end
    for k, o in ipairs(plan.others) do
        put(o.j, o.field, o.new)
        done[#done + 1] = o
        local back = get(o.j, o.field)
        if back ~= o.new then
            undo()
            res.error = o.field .. " of challenge " .. o.j .. " did not hold (written " .. o.new .. ", read back " .. tostring(back) ..
                "): everything written was put back, DaysLeft was not written and nothing was called"
            return res
        end
        res.wrote[#res.wrote + 1] = writes[1 + k]
    end
    -- 3. DaysLeft = 0, and the call at once
    put(i, "DaysLeft", 0)
    local d = get(i, "DaysLeft")
    if d ~= 0 then
        if d ~= plan.left then put(i, "DaysLeft", plan.left) end
        undo()
        res.error = "DaysLeft did not hold (written 0, read back " .. tostring(d) .. "): the status and the other battles were put back and nothing was called"
        return res
    end
    res.wrote[#res.wrote + 1] = writes[#writes]
    local okC, eC = pcall(function() eng:updateChallengeDay() end)
    res.called = call
    local n2 = nil
    pcall(function() n2 = #eng.challenges end)
    if not okC then res.error = call .. " failed: " .. tostring(eC) end
    -- The list is as long as before and the entry still holds DaysLeft 0: the game's day step did not end the battle
    -- (the call failed, or did nothing). It is never left like that: with a status the game's timer may rewrite, the
    -- game's next day would hand the region to the challenger. DaysLeft and the status go back, and another battle's
    -- day where the call did not take it.
    if n2 == plan.n and get(i, "DaysLeft") == 0 then
        put(i, "DaysLeft", plan.left)
        for k = #done, 1, -1 do
            if get(done[k].j, done[k].field) == done[k].new then put(done[k].j, done[k].field, done[k].old) end
        end
        put(i, "status", plan.st)
        res.putBack = true
        res.statusNow, res.daysLeftNow = get(i, "status"), get(i, "DaysLeft")
        res.error = (res.error or (call .. " returned, but the battle was not ended")) .. "; the status and DaysLeft were put back"
    end
    local owner = nil
    local r = lookup(plan.regionPath)
    if r and isRegion(r) and addr(r) == plan.regionAddr then
        pcall(function() local own = r.ownerPawn; if isPawn(own) then owner = addr(own) end end)
    end
    res.readBack = { challengesBefore = plan.n, challengesAfter = n2 == nil and "not read" or n2, theListIsOneShorter = n2 == plan.n - 1,
        regionOwner = owner == nil and "not read" or EQUAL.sideName(owner, mine), theRegionIsTheWinners = owner == plan.winner }
    res.ok = okC and n2 == plan.n - 1 and owner == plan.winner
    res.verdict = res.ok and ("ok: the list is one shorter and " .. plan.where .. " is " .. (plan.winnerName == "you" and "yours" or (plan.winnerName .. "'s")))
        or ("NOT ok: the list held " .. plan.n .. " and holds " .. tostring(n2) .. ", " .. plan.where .. " belongs to " .. tostring(res.readBack.regionOwner) ..
            ", the winner was to be " .. plan.winnerName)
    S.survey = nil                                       -- (a region may have changed hands: the lords are read anew)
    return res
end
-- what an ending did, kept for the status and written to the plugin's log; an ending of the day's look that did
-- not count as ok rests that part for this run (the count goes on; the step "retry" lets it try again)
function EQUAL.fieldDone(res, today, L)
    local text = "challenge " .. tostring(res.challenge) .. " over " .. tostring(res.region or "?") .. " (" .. tostring(res.by) .. ", the " .. tostring(res.winner) .. " to win): " ..
        (res.ok and tostring(res.verdict) or (res.error or tostring(res.verdict)))
    S.field.last = { at = os.date("%H:%M:%S"), day = today, by = res.by, challenge = res.challenge, region = res.region, challenged = res.challenged,
        challenger = res.challenger, winner = res.winner, ok = res.ok, error = res.error, wrote = res.wrote, called = res.called,
        readBack = res.readBack, verdict = res.verdict, putBack = res.putBack, text = text }
    pcall(function() logLine(L or book(), today, text); API.store.save() end)
    note("the field: " .. text)
    if not res.ok and res.by == "the day" then
        S.rested.fieldEnd = tostring(res.error or res.verdict)
        note("the field: the day's look ends no more battles in this run (" .. S.rested.fieldEnd .. "); the count goes on")
    end
end
-- THE DAY (the bus event day.begin; only while EQUAL.COMING_PROVEN): every challenge counted once, the lines kept
-- for the status and written to the plugin's log once per change. With FIELD_PROVEN, LIVE_WRITES and the setting:
-- the first challenge the rule gives to a side is ended, at most one a day. A verdict that is new is never given
-- on a list of squads older than this look: the heavy read is made once more first (never during a battle of the
-- player's: then nothing is ended that day).
function EQUAL.fieldDay(today)
    local F = S.field
    local R = EQUAL.fieldRules()
    if not R.on then F.state, F.lines = "off: the setting FIELD_RULE is off", nil; return end
    local pl, sc = player(), squadComp()
    if not (pl and sc) then F.state = "no game is running"; return end
    local see, why = EQUAL.fieldSee(pl, sc, K.DAY_SURVEY_S)
    if not see then
        if tostring(why):find("a battle of yours", 1, true) then F.state = "day " .. today .. " was not counted: " .. why; return end
        error(why or "the field could not be read", 0)
    end
    local L = book()
    local notDone = EQUAL.fieldNotDone(R)
    if (see.surveyAge or 0) > 1 then
        local again = false
        for _, e in ipairs(EQUAL.fieldPass(L, see, today, R, false, notDone)) do
            if e.wins and e.isNew then again = true end
        end
        if again and S.fight.on then
            notDone = "a battle of yours is on, and the squads are not read anew during it"
        elseif again then
            see, why = EQUAL.fieldSee(pl, sc, 0)
            if not see then error(why or "the field could not be read", 0) end
        end
    end
    local lines = EQUAL.fieldPass(L, see, today, R, true, notDone)
    F.lines, F.day, F.at, F.challenges = lines, today, os.date("%H:%M:%S"), see.n
    F.state = "counted on day " .. today
    if notDone then return end
    for k, e in ipairs(lines) do
        if e.wins then
            local res = EQUAL.fieldEnd({ i = see.entries[k].i, winner = e.wins, go = true, by = "the day", expect = see.entries[k] })
            EQUAL.fieldDone(res, today, L)
            return
        end
    end
end
-- fair_fight_step { step = "field" }: READS ONLY, nothing kept. Every challenge as the rule sees it now.
function EQUAL.fieldStep(_, pl, cal)
    local sc = squadComp()
    if not sc then return { ok = false, error = "the squad component was not found" } end
    local R = EQUAL.fieldRules()
    local see, why = EQUAL.fieldSee(pl, sc, 0)
    if not see then return { ok = false, error = why } end
    local notDone = EQUAL.fieldNotDone(R)
    local out = { ok = true, setting = R.on, proven = EQUAL.FIELD_PROVEN, liveWrites = LIVE_WRITES, holdDays = R.hold, graceDays = R.grace,
        today = cal.day, countedOnDay = S.field.day or "not counted in this run", challengesInTheList = see.n,
        theDaysLookEndsBattles = notDone == nil, whyNot = notDone, last = S.field.last or "no battle ended or tried in this run" }
    out.challenges = EQUAL.fieldPass(book(), see, cal.day, R, false, notDone)
    for _, e in ipairs(out.challenges) do e.today, e.isNew = e.text, nil end
    out.whatCounts = "a side's men in the field: living men of its squads that stand in the region, are called to arms or hired, and are not fleeing. The count is kept once a game day by the day's look; this step keeps nothing"
    out.note = "to end one battle by hand: { step = \"field_once\", challenge = <its number here>, winner = \"challenged\" or \"challenger\" }, first without go"
    return out
end
-- fair_fight_step { step = "field_once", challenge = i, winner = "challenged" / "challenger", go = true }: ONE battle
-- ended by hand through EQUAL.fieldEnd, whatever the count says. { id = n }: the challenge's ID must be this one.
function EQUAL.fieldOnceStep(args, _, cal)
    local i = tonumber(args.challenge)
    if not i or (args.winner ~= "challenged" and args.winner ~= "challenger") then
        return { ok = false, error = "give { challenge = <its number in the step field>, winner = \"challenged\" or \"challenger\" }: one battle a request",
            warning = EQUAL.FIELD_WARNING }
    end
    local res = EQUAL.fieldEnd({ i = i, winner = args.winner, go = args.go == true, by = "the step field_once", id = args.id })
    res.proven, res.warning = EQUAL.FIELD_PROVEN, EQUAL.FIELD_WARNING
    if res.dry then
        res.note = "nothing was written and nothing called. Add go = true to do exactly this, once"
        return res
    end
    if not res.refused then EQUAL.fieldDone(res, cal.day, nil) end
    res.note = res.ok and "the battle is over. Look at the map: the region's colour, the battle notice gone, and that the game runs on. Run { step = \"field\" } again: the challenge is no longer listed"
        or (res.refused and nil or "it did NOT count as ok: read wrote, readBack and error, and look at the game before anything else is tried")
    return res
end
-- for the status: the setting, the switch, each challenge's line as the last count judged it, the last thing done
function EQUAL.fieldOut()
    local R, F = EQUAL.fieldRules(), S.field
    local notDone = EQUAL.fieldNotDone(R)
    local out = { setting = R.on, holdDays = R.hold, graceDays = R.grace, proven = EQUAL.FIELD_PROVEN, liveWrites = LIVE_WRITES,
        theDaysLookEndsBattles = notDone == nil, whyNot = notDone,
        state = (not R.on and "off: the setting FIELD_RULE is off") or (not EQUAL.COMING_PROVEN and "not counted by itself: COMING_PROVEN is false")
            or (S.rested.field and ("the count rests for this run: " .. tostring(S.rested.field))) or F.state or "not counted yet in this run",
        countedOnDay = F.day, challengesInTheList = F.challenges, last = F.last or "no battle ended or tried in this run" }
    local list = {}
    for i, e in ipairs(R.on and F.lines or {}) do
        list[i] = { challenge = e.challenge, line = e.text, challenged = e.challenged, challenger = e.challenger, region = e.region,
            menOfTheChallenged = e.menOfTheChallenged, menOfTheChallenger = e.menOfTheChallenger, holder = e.holder, daysHeld = e.daysHeld,
            graceDaysLeft = e.graceDaysLeft, wins = e.wins }
    end
    out.challenges = list
    return out
end

-- -------- 3. the guards for making squads, and a company for a lord without hireMercs
-- one row of the unit table: { found, militia, maxSize }; nil and why when the table is not there. The row is
-- looked for by going through the row names (a name with no row is then simply not met), and read only when found.
function EQUAL.unitRow(name)
    local dt = EQUAL.tableOf("DT_Units", EQUAL.UNITS)
    if not dt then return nil, "the unit table was not found" end
    local r = { found = false }
    local ok, e = pcall(function() dt:ForEachRow(function(n) if EQUAL.nameOf(n) == name then r.found = true end end) end)
    if not ok then return nil, "the unit table could not be read: " .. tostring(e) end
    if r.found then
        pcall(function()
            local row = dt:FindRow(name)
            -- (isMilitia: other mods' code treats it as a yes or no; our own notes never read it. Only a plain true
            -- counts as militia here, and the step shows what the field read as, so that a look tells its kind.)
            local v = row.isMilitia
            r.militia, r.militiaRead = v == true, (type(v) == "boolean") and tostring(v) or type(v)
            r.maxSize = tonumber(row.maxSize)
        end)
    end
    return r
end
-- THE RULE FOR UNIT NAMES (knowledge\crash-rules\old-table-paks-on-a-newer-game.md, case 4; knowledge\game\inside-
-- hiremercs.md: for a unit name with no row the game's squad maker gives back an invalid squad, and the hire goes
-- on to use it): NEVER write a unit name into a company's list of units (a table row's `units`, an offer's, a hired
-- company's), and never hand one to a call that makes a squad, without first finding its row in the unit table.
-- NOTHING IN THIS FILE WRITES A `units` LIST TODAY (the price write above touches `cost` alone). Whoever adds such
-- a write calls this first and writes only on true. The step "raise" below asks it for the squad it would make.
function EQUAL.unitNameOk(name)
    if type(name) ~= "string" or name == "" or name == "None" then return false, "no unit name was given" end
    local r, why = EQUAL.unitRow(name)
    if not r then return false, why end
    if not r.found then return false, "the unit table has no row \"" .. name .. "\": a squad of it is never made, and the name is never written into a company" end
    return true, r
end
-- THE GUARDS FOR MAKING A SQUAD (the Co-op mod's measurements, knowledge\techniques\acting-for-another-lords-
-- pawn.md). m = { lord (the pawn that will own it), mine (the player's pawn's address), unit, company, militia
-- (true: an empty militia unit through addMilitiaSquad) }:
--   * the owner is another lord's own pawn, never the player's and never something that is not a pawn;
--   * the unit name has a row in the unit table;
--   * never company number 0, and none below EQUAL.FIRST_ID: the game numbers its own hires from 0, and squads
--     made with company 0 were dismissed together with the player's first company;
--   * never an EMPTY squad that is not militia: an empty unit is made only from a militia row.
-- Returns true and the unit's row, or false and why.
function EQUAL.mayMake(m)
    if not isPawn(m.lord) or addr(m.lord) == m.mine then return false, "the owner must be another lord's own pawn" end
    local ok, r = EQUAL.unitNameOk(m.unit)
    if not ok then return false, r end
    if m.militia then
        if not r.militia then return false, "an empty squad that is not militia is never made: \"" .. m.unit .. "\" is not a militia row" end
    elseif type(m.company) ~= "number" or m.company % 1 ~= 0 or m.company < EQUAL.FIRST_ID then
        return false, "the company number must be " .. EQUAL.FIRST_ID .. " or more, never 0 (the game numbers its own hires from 0)"
    end
    return true, r
end
-- a place where a squad of this lord's stands: where a living man of one of his squads that is not fighting is
-- (his realPos, plain numbers; never 0, 0). Returns { X, Y, Z } and the squad's number, or nil.
function EQUAL.standPoint(sc, sv, lordAddr)
    local ids = {}
    for id, q in pairs(sv.squadList) do
        if not q.mine and q.owner == lordAddr and q.type <= 3 and not q.engaged then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local pos = nil
        eachMan(sc, id, sv.squadList[id].paths, function(u)
            if pos then return end
            local p = u.realPos
            local x, y, z = tonumber(p.X), tonumber(p.Y), tonumber(p.Z)
            if x and y and z and not (x == 0 and y == 0) then pos = { X = x, Y = y, Z = z } end
        end)
        if pos then return pos, id end
    end
    return nil
end
-- the companies this mod made (L.raised: company number as text -> { lord, unit, price, day, month, seen, unpaid })
function EQUAL.raised(L)
    if type(L.raised) ~= "table" then L.raised = {} end
    return L.raised
end
-- For the survey: a made company has no record in engine.hiredMercs, so its price is put where the survey looks a
-- company's cost up. With nothing made (always, while the step "raise" is shut) this does nothing.
function EQUAL.raisedInto(hired)
    pcall(function()
        if not API then return end
        local d = API.store.get()
        local L = type(d.levels) == "table" and d.levels[(Bridge.levelName and Bridge.levelName()) or "?"] or nil
        if type(L) ~= "table" or type(L.raised) ~= "table" then return end
        for k, r in pairs(L.raised) do
            local id = tonumber(k)
            if id and type(r) == "table" and hired[id] == nil then hired[id] = math.floor(num(r.price)) end
        end
    end)
end
-- The monthly pay of a made company, taken by this file (a made squad has no pay contract in the game). Where the
-- survey sees it as a hired company of that lord's, the purse's own accounting pays it (lordMonth) and this only
-- notes that it was seen; seen before and gone now, its record is dropped. Where the survey does not see it (what
-- kind of squad the call makes has not been seen yet), the price leaves his purse here, by the records alone, or
-- the record says unpaid. Nothing in the game is touched. With nothing made this does nothing.
function EQUAL.raisedMonth(L, sv, idx)
    if type(L.raised) ~= "table" then return end
    local keys = {}
    for k in pairs(L.raised) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local r, id, seen = L.raised[k], tonumber(k), false
        for _, lord in ipairs(sv.order) do
            if lord.key == r.lord then
                for _, c in ipairs(lord.companies) do if c.id == id then seen = true end end
            end
        end
        if seen then
            r.seen = sv.day or 0
        elseif r.seen then
            L.raised[k] = nil
            logLine(L, sv.day, r.lord .. ": the company " .. k .. " made for him (" .. tostring(r.unit) .. ") is gone")
        elseif r.month ~= idx then
            local rec = L.lords[r.lord]
            local price = math.floor(num(r.price))
            if type(rec) == "table" and num(rec.purse) >= price then
                rec.purse, rec.spent, r.unpaid = num(rec.purse) - price, num(rec.spent) + price, nil
                logLine(L, sv.day, r.lord .. ": " .. price .. " from his purse for the company " .. k .. " made for him, now " .. rec.purse)
            else
                r.unpaid = true
                logLine(L, sv.day, r.lord .. ": his purse cannot pay the company " .. k .. " made for him (" .. price .. "): unpaid")
            end
            r.month = idx
        end
    end
end
-- fair_fight_step { step = "raise" }: A COMPANY FOR A LORD WITHOUT hireMercs. One squad a request.
--   { lord = n, unit = "<a row of the unit table>" } and, to call, go = true (SHUT while EQUAL.RAISE_OPEN is false).
--   A row that is not militia: his silver and his purse must cover the price (the player's price a squad, from the
--   company table, or { price = n }); ONE NEW CALL engine:spawnCompleteUnit(FName(unit), place, rotation, his pawn,
--   company number, 0) at the place where a squad of his stands; then, only if the call returned, the proven
--   lord:changeSilver(-price), and the company is written into the records with its price (the first month paid).
--   A militia row: ONE NEW CALL lord:addMilitiaSquad(a region of his with people, FName(unit)) on HIS OWN pawn: an
--   empty unit that the game's own rallying fills; nothing is charged.
--   The squad the call gives back is NOT read (another mod calls reading it unsafe): the next step "look" shows it.
--   Never for a lord without a region with people; never while a battle of the player's is on.
--   Without lord: the companies made so far. { forget = id, go = true }: drop a record (no game call).
function EQUAL.raiseStep(args, pl, cal, sv, L)
    local raised = EQUAL.raised(L)
    local list = {}
    for k, r in pairs(raised) do
        list[#list + 1] = { company = tonumber(k), lord = r.lord, unit = r.unit, priceAMonth = r.price, sinceDay = r.day, paidMonth = r.month,
            seenByTheSurvey = r.seen or "not yet", unpaid = r.unpaid }
    end
    table.sort(list, function(a, b) return (a.company or 0) < (b.company or 0) end)
    local out = { open = EQUAL.RAISE_OPEN, made = list }
    if args.forget ~= nil then
        local k = tostring(math.floor(num(args.forget)))
        if not raised[k] then out.ok, out.error = false, "no made company has the number " .. k; return out end
        if args.go ~= true then out.ok, out.would = true, "drop the record of company " .. k .. " (no game call)"; return out end
        raised[k] = nil
        logLine(L, cal.day, "the record of the made company " .. k .. " was dropped (the step raise)")
        API.store.save()
        out.ok = true
        return out
    end
    if args.lord == nil then
        out.ok = true
        out.note = "give { lord = n, unit = \"<a row of the unit table>\" }: n as in the look's list"
        return out
    end
    local lord = sv.order[math.max(1, int(args.lord))]
    if not lord then out.ok, out.error = false, "no such lord: the look lists " .. #sv.order; return out end
    local sc = squadComp()
    if not sc then out.ok, out.error = false, "the squad component was not found"; return out end
    local p = lordPawn(addr(pl), lord.addr)
    local rec = L.lords[lord.key]
    -- (0.4.0: a purse only where this file keeps one, the baron; a village lord's record of an earlier version is not one)
    local purse = (type(rec) == "table" and EQUAL.purseFor(lord.key)) and math.floor(num(rec.purse)) or nil
    out.lord, out.silverNow, out.unit = lord.key, p and silverOf(p) or lord.silver, args.unit
    out.purse = purse or "none (since 0.4.0 this plugin keeps a purse for the baron alone; is HONEST_COIN on?)"
    -- his regions with people (the rations' read): a made squad is never tried for a lord without a village
    local plan = lordPlan(sc, sv, lord, {}, rules(), cal.day, false, false)
    out.regionsWithPeople = #plan.peopled
    -- the company number: the lowest from EQUAL.FIRST_ID that no squad carries and no record holds
    local used = {}
    for _, q in pairs(sv.squadList) do if q.cid and q.cid >= EQUAL.FIRST_ID then used[q.cid] = true end end
    for k in pairs(raised) do used[tonumber(k) or -1] = true end
    local cid = EQUAL.FIRST_ID
    while used[cid] do cid = cid + 1 end
    -- the guards, first for a squad of its own company; a militia row goes the militia way
    local okm, row = EQUAL.mayMake({ lord = p, mine = addr(pl), unit = args.unit, company = cid })
    if not okm then out.ok, out.error = false, "refused: " .. tostring(row); return out end
    local militia = row.militia == true
    out.unitRow = { militia = militia, isMilitiaReadAs = row.militiaRead, maxSize = row.maxSize }
    if #plan.peopled == 0 then
        out.ok, out.error = false, "refused: this lord holds no region with people. No call that makes soldiers has been seen to work for a lord without a village (hireMercs for such a lord hung the game on 2026-12-13)"
        return out
    end
    if S.fight.on or battleOn() then out.ok, out.error = false, "not while a battle of yours is on"; return out end
    if militia then
        local region = lookup(plan.peopled[1].path)
        if not (region and isA(region, REGION)) then out.ok, out.error = false, "his region was not found again by its path"; return out end
        out.region = plan.peopled[1].path
        out.call = "lord:addMilitiaSquad(his region with " .. plan.peopled[1].people .. " people, FName(\"" .. args.unit .. "\")) on his own pawn"
        if args.go ~= true then out.ok, out.would = true, out.call; out.note = "SHUT: a call of a new kind for this mod, never run. Nothing is charged for militia"; return out end
        if not EQUAL.RAISE_OPEN then out.ok, out.error = false, "shut (EQUAL.RAISE_OPEN is false): nothing was called"; return out end
        logLine(L, cal.day, "step raise: about to call " .. out.call .. " for " .. lord.key)
        API.store.save()                                 -- (the line is on disk before the call)
        note("step raise: calling " .. out.call .. " for " .. lord.key)
        local ok, e = pcall(function() p:addMilitiaSquad(region, FName(args.unit)) end)
        out.ok, out.error = ok, (not ok) and tostring(e) or nil
        logLine(L, cal.day, "step raise: " .. (ok and "the call returned" or ("the call failed: " .. tostring(e))))
        API.store.save()
        note("step raise: " .. (ok and "the call returned" or ("the call failed: " .. tostring(e))))
        S.hireCheck = true
        out.note = "run { step = \"own_home\" } without a squad in a few seconds: his own squads are listed there, a new empty one among them"
        return out
    end
    -- a squad of a company of its own: the price, his silver, the place
    local price = tonumber(args.price)
    if not price then
        local R = EQUAL.readRows()
        local r = R.ok and R.rows[1] or nil
        if not (r and r.perSquad) then out.ok, out.error = false, "the player's price a squad could not be read from the company table: give { price = n }"; return out end
        price, out.priceTakenFrom = math.floor(r.perSquad + 0.5), r.like
    end
    price = math.floor(price)
    out.company, out.price = cid, price
    if price < 1 or price > EQUAL.MAX_PRICE then out.ok, out.error = false, "the price must be 1 to " .. EQUAL.MAX_PRICE; return out end
    if not purse then out.ok, out.error = false, "this lord has no purse of this plugin's: the fair rule has nothing to test (since 0.4.0 only the baron has one; is HONEST_COIN on?)"; return out end
    if purse < price or out.silverNow < price then
        out.ok, out.error = false, "refused by the fair rule: his purse (" .. purse .. ") or his silver (" .. tostring(out.silverNow) .. ") does not cover the price (" .. price .. ")"
        return out
    end
    local pos, at = EQUAL.standPoint(sc, sv, lord.addr)
    if not pos then out.ok, out.error = false, "no squad of his that is not fighting was found to stand the new one beside: no place is made up"; return out end
    out.place, out.besideHisSquad = { x = round(pos.X), y = round(pos.Y), z = round(pos.Z) }, at
    out.call = "engine:spawnCompleteUnit(FName(\"" .. args.unit .. "\"), where his squad " .. at .. " stands, no rotation, his pawn, company " .. cid .. ", 0)"
    if args.go ~= true then
        out.ok, out.would = true, out.call .. "; then lord:changeSilver(" .. (-price) .. ") and the records"
        out.note = "SHUT: a call of a new kind for this mod, never run, and every call that makes soldiers is suspect here"
        return out
    end
    if not EQUAL.RAISE_OPEN then out.ok, out.error = false, "shut (EQUAL.RAISE_OPEN is false): nothing was called"; return out end
    local okE, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
    if not (okE and valid(eng)) then out.ok, out.error = false, "the engine was not found"; return out end
    logLine(L, cal.day, "step raise: about to call " .. out.call .. " for " .. lord.key)
    API.store.save()                                     -- (the line is on disk before the call)
    note("step raise: calling " .. out.call .. " for " .. lord.key)
    local ok, e = pcall(function() eng:spawnCompleteUnit(FName(args.unit), pos, { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 }, p, cid, 0) end)
    if not ok then
        out.ok, out.error = false, "the call failed: " .. tostring(e)
        logLine(L, cal.day, "step raise: the call failed: " .. tostring(e) .. " (nothing was charged)")
        API.store.save()
        note("step raise: " .. out.error)
        return out
    end
    -- the call returned: he pays the first month (the proven call), and the company is on record with its price
    local before = silverOf(p)
    local okc, ec = pcall(function() p:changeSilver(-price) end)
    out.silverBefore, out.silverAfter = before, isPawn(p) and silverOf(p) or nil
    out.charged = okc and out.silverAfter ~= nil and out.silverAfter < before
    out.chargeError = (not okc) and tostring(ec) or nil
    raised[tostring(cid)] = { lord = lord.key, unit = args.unit, price = price, day = cal.day, month = cal.idx }
    rec.purse, rec.spent = num(rec.purse) - price, num(rec.spent) + price
    L.companies[tostring(cid)] = { lord = lord.key, since = cal.day, price = price }   -- (known: the survey does not book it a second time)
    logLine(L, cal.day, "step raise: the call returned. " .. lord.key .. " paid " .. price .. " for company " .. cid .. " (" .. args.unit .. "); purse now " .. rec.purse)
    API.store.save()
    syncPurses()
    S.survey, S.hireCheck = nil, true
    note("step raise: the call returned; company " .. cid .. " for " .. lord.key .. ", " .. price .. " silver")
    out.ok = true
    out.note = "run { step = \"look\" } in a few seconds: does a squad with company " .. cid .. " stand under this lord, of what kind, with how many men? Do not order it; if it must be ordered, through his own pawn"
    return out
end

-- ---------------------------------------------------------------- one militia limit for every lord (lever 5)
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME (MIL.PROVEN at the top: three switches, false).
-- What is known, and from where (knowledge\game\militia-squad-limit.md, ai-lord-army-step-recruit-and-dismiss.md,
-- inside-spawncompleteunit-and-addmilitiasquad.md, families-corpses-militia-gear.md; the header dump):
--   * WHERE THE LIMIT LIVES: PawnCPP.maxNumOfMilitiaToSpawn, a whole number on each lord's pawn.
--   * WHO OBEYS IT: the player's recruit card asks pawn:canAddNewMilitiaSquad() (the card's own two functions call
--     it); an AI lord's militia step reads the number straight off his pawn and raises nothing once he has that
--     many (read from the game's decompiled program, untested in play). addMilitiaSquad itself tests nothing: a
--     mod that calls it is bound by no limit. This file never calls it from here.
--   * THE GAME'S OWN NUMBER: 6 for the player, by the notes of the mod that raises it (never measured by us). What
--     another lord's pawn holds nobody has read: the step "look_limits" is that read.
--   * WHEN THE GAME SETS IT ANEW: not known. The two mods that write it write again and again (one before each
--     question of the recruit card, one at each of its passes), which would hide any reset. A loaded game has new
--     pawns; whether a save keeps the number is not known either. So this file assumes nothing: it looks at the
--     number at each look and writes only where it is not the one written, and every such finding is kept with its
--     day for the status (MIL.event): that record is how "when" gets answered in play.
--   * WHAT REALLY BOUNDS A MILITIA: men. A squad is made from the men of the village (husbands and sons) and holds
--     36 at most; three squads of 10, 6 and 4 men were seen in a village of 15 to 24 people. An AI lord's step wants
--     for each of his villages twice its families divided by 36 squads, one more when 12 or more are left over, at
--     least one (the same reading), and from the second squad on 12 of each of the two goods its men carry. So for a
--     small village the number is never reached; it binds a village of more than about a hundred families.
--   * THE PRICE: no silver on either side. A squad called to arms eats: the player's by the provisions plugin, a
--     lord's by lever 4 of this file, with the same numbers (one food for every 20 men, at least one a squad).
-- What stands here:
--   MIL.hold      ONE function for the player's pawn and every other lord's: the wanted number written where the
--                 pawn does not hold it, or the game's own put back where the pawn still holds what was written.
--   MIL.tick      from the look, only with all three switches: at the default with nothing held it reads nothing.
--   MIL.backAll   when the plugin stops: everything written goes back, a step's write too.
--   the steps     look_limits (reads), limit_once / limit_undo (the player's pawn), lord_limit_once /
--                 lord_limit_undo (ONE other lord's; its write is refused until MIL.PROVEN.player is true).
-- Held values after the Advanced Gameplay Settings pattern (knowledge\techniques\held-values-that-yield-to-a-later-
-- writer.md): per pawn what the game had and what the field held right after the write; put back only where the
-- field still holds the written number; a foreign number is left to whoever wrote it. The records are in the
-- plugin's store, so they follow the save: a save that kept a written number can still be put right after a load.

MIL.RULE_SAYS = "one number for every lord: the player's pawn and every other lord's get the setting's number by the same function; the outlaws' pawn is left alone"
MIL.BOUND_SAYS = "the number bounds squads, not men: a squad is filled from the men of the village, 36 at most. By a reading of the game's code (untested in play) a lord's own AI wants about one squad for every 18 families of a village, at least one, and needs 12 of each of the two goods its men carry from the second squad on. A small village never reaches the limit"
MIL.PRICE_SAYS = "militia costs no silver on either side. A squad called to arms eats by its men: yours through the provisions plugin, another lord's through FEED_HIS_ARMY here, with the same numbers. Stood down it eats nothing, on either side"
MIL.RESET_SAYS = "when the game sets the number anew is not known: every finding of a number that was not the one written is kept below with its day"

function MIL.ready() return MIL.PROVEN.read == true and MIL.PROVEN.player == true and MIL.PROVEN.lord == true end
-- What this run remembers, at a start and after a load (not the records: those are in the store). The findings
-- (events) are kept: the one a load brings comes right after it.
function MIL.fresh()
    local M = S.militia
    M.list, M.listAt, M.state = nil, nil, nil
    M.lost, M.aside, M.wroteAt = {}, {}, {}
    if type(M.events) ~= "table" then M.events = {} end
    M.reads, M.writes, M.putBack, M.setAnew = M.reads or 0, M.writes or 0, M.putBack or 0, M.setAnew or 0
end
-- the wanted number: nil at the game's own (the setting's default: nothing is written), else within MIN .. MAX
function MIL.want()
    local v = tonumber(setting("MILITIA_SQUADS", MIL.GAME_OWN))
    if not v then return nil end
    v = math.floor(v + 0.5)
    if v == MIL.GAME_OWN then return nil end
    if v < MIL.MIN then v = MIL.MIN elseif v > MIL.MAX then v = MIL.MAX end
    return v
end
-- this save's records: held (key -> { base = what the game had, wrote = what the field held after this file's
-- write, day }) for the setting, step (the same for a step's one write). L: book().
function MIL.rec(L)
    if type(L.militia) ~= "table" then L.militia = {} end
    local R = L.militia
    if type(R.held) ~= "table" then R.held = {} end
    if type(R.step) ~= "table" then R.step = {} end
    return R
end
-- a record of the store is taken only when both its numbers are whole numbers
function MIL.sound(rec)
    if type(rec) ~= "table" then return nil end
    local b, w = tonumber(rec.base), tonumber(rec.wrote)
    if not b or not w then return nil end
    rec.base, rec.wrote = math.floor(b), math.floor(w)
    return rec
end
-- a line in the mod's own log file BEFORE a write, and on the plugin's card
function MIL.say(text)
    pcall(function() if Bridge.log then Bridge.log("fair_fight: " .. tostring(text)) end end)
    note(text)
end
function MIL.event(ev)
    local M = S.militia
    if type(M.events) ~= "table" then M.events = {} end
    ev.at = os.date("%H:%M:%S")
    M.events[#M.events + 1] = ev
    while #M.events > MIL.EVENTS do table.remove(M.events, 1) end
end
-- THE READ: a pawn's limit as a whole number, nil when it cannot be read. The pawn's class is asked first.
function MIL.read(p)
    if not isPawn(p) then return nil end
    local v = nil
    pcall(function() v = tonumber(p.maxNumOfMilitiaToSpawn) end)
    if v == nil then return nil end
    S.militia.reads = (S.militia.reads or 0) + 1
    return math.floor(v)
end
-- THE WRITE: one whole number on one pawn, read back at once. Returns ok, why not, what the field holds now.
-- Every caller has made its log line before.
function MIL.write(p, n)
    if not isPawn(p) then return false, "not a lord's pawn", nil end
    n = tonumber(n)
    if not n or n ~= math.floor(n) or n < 0 or n > MIL.HARD_MAX then return false, "refused: " .. tostring(n) .. " is no limit this file writes", MIL.read(p) end
    n = math.floor(n)
    local ok, e = pcall(function() p.maxNumOfMilitiaToSpawn = n end)
    S.militia.writes = (S.militia.writes or 0) + 1
    local back = MIL.read(p)
    if not ok then return false, tostring(e), back end
    if back ~= n then return false, "the pawn holds " .. tostring(back) .. " after " .. n .. " was written", back end
    return true, nil, back
end
-- Is this the outlaws' pawn? By the trait the game gives it (the proven read of a pawn's traits). A pawn whose
-- traits cannot be read is taken for a lord.
function MIL.outlaw(p)
    local t = EQUAL.traitsOf(p)
    if not t then return false end
    for _, s in ipairs(t) do if s:lower() == MIL.OUTLAW_TRAIT then return true end end
    return false
end
-- The pawns the rule is for, the player's first, then the other lords by name: { key, who ("player", "lord",
-- "outlaws"), path, addr }. Kept for MIL.LORDS_EVERY_S seconds; fresh: made anew now. nil in the menu.
function MIL.pawns(fresh)
    local M = S.militia
    if not fresh and M.list and os.clock() - (M.listAt or 0) < MIL.LORDS_EVERY_S then return M.list end
    local pl = player()
    if not pl then return nil end
    local mine = addr(pl)
    local list = { { key = MIL.PLAYER, who = "player", path = (pathOf(pl)), addr = mine } }
    local lords = {}
    for _, p in ipairs(otherLords(mine)) do
        lords[#lords + 1] = { key = lordKey(p), who = MIL.outlaw(p) and "outlaws" or "lord", path = (pathOf(p)), addr = addr(p) }
    end
    table.sort(lords, function(a, b) if a.key ~= b.key then return a.key < b.key end return tostring(a.path) < tostring(b.path) end)
    local seen = {}
    for _, e in ipairs(lords) do
        if seen[e.key] then seen[e.key] = seen[e.key] + 1; e.key = e.key .. " #" .. seen[e.key] else seen[e.key] = 1 end
        list[#list + 1] = e
    end
    M.list, M.listAt = list, os.clock()
    return list
end
-- Back to the remembered number, only where the pawn still holds what this file wrote. Returns { now, done (it
-- holds the game's own again), left (it held another number: left to whoever wrote it), error }.
function MIL.putBack(p, key, rec, why)
    local cur = MIL.read(p)
    local out = { now = cur, wrote = rec.wrote, gameOwn = rec.base }
    if cur == nil then out.error = "the pawn's number could not be read"; return out end
    if cur ~= rec.wrote then
        out.left = true
        out.note = "it holds " .. cur .. ", not the " .. rec.wrote .. " this file wrote: the game or another writer has set it since, and it is left as it is"
        return out
    end
    if cur == rec.base then out.done = true; return out end
    MIL.say("militia limit: putting " .. rec.base .. " back on " .. key .. " (it holds " .. cur .. "; " .. tostring(why) .. ")")
    local ok, e, back = MIL.write(p, rec.base)
    out.now = back
    if not ok then out.error = e; return out end
    S.militia.putBack = (S.militia.putBack or 0) + 1
    out.done = true
    return out
end
-- ONE PAWN, the player's or a lord's, by the same steps. want: the number every lord shall have, or nil: the
-- game's own again. e: its entry of MIL.pawns (e.now and e.problem are set). R: MIL.rec. Returns whether the
-- records changed.
function MIL.hold(p, e, want, R, today)
    local M = S.militia
    local cur = MIL.read(p)
    e.problem = nil
    if cur == nil then e.problem = "the number could not be read"; return false end
    e.now = cur
    local a = addr(p)
    local changed = false
    local rec = MIL.sound(R.held[e.key])
    if R.held[e.key] ~= nil and not rec then R.held[e.key] = nil; changed = true end
    if want == nil then
        if not rec then return changed end
        local r = MIL.putBack(p, e.key, rec, "the setting stands at the game's own, or the plugin stops")
        if r.error then e.problem = r.error; return changed end
        e.now = r.now
        R.held[e.key], M.wroteAt[e.key] = nil, nil
        return true
    end
    if M.aside[e.key] then return changed end
    if rec and cur == rec.wrote then
        if M.wroteAt[e.key] ~= a then
            -- written, but not on this object in this run: a save that kept the number, or the mod's files were read anew
            MIL.event({ lord = e.key, day = today, found = cur, wrote = rec.wrote, what = "a pawn this run had not written on already held the written number (a loaded save that kept it, or the mod was started anew)" })
            M.wroteAt[e.key] = a
        end
        if cur == want then return changed end           -- (the usual look ends here: one read)
        -- this file's own number, and the setting has moved: what the game had stays as remembered
    elseif rec then
        local ev = { lord = e.key, day = today, found = cur, wrote = rec.wrote }
        if M.wroteAt[e.key] ~= a then
            ev.what = "a new pawn (a load or a new game) holds another number: taken for the game's own"
            rec.base = cur
        elseif cur == rec.base then
            ev.what = "the same pawn holds the game's own number again: the game set it anew"
            M.setAnew = (M.setAnew or 0) + 1
        else
            ev.what = "the same pawn holds a number that is neither the game's own nor the one written: another writer"
            M.lost[e.key] = (M.lost[e.key] or 0) + 1
        end
        MIL.event(ev)
        if (M.lost[e.key] or 0) >= MIL.YIELD_AFTER then
            M.aside[e.key] = "another writer set it " .. M.lost[e.key] .. " times (last to " .. cur .. "): left alone until the next start or load"
            R.held[e.key], M.wroteAt[e.key] = nil, nil
            note("militia limit: " .. e.key .. ": " .. M.aside[e.key])
            return true
        end
    else
        rec = { base = cur }
    end
    if cur == want then
        -- (the pawn holds the wanted number and it is not this file's: nothing to hold, nothing to put back later)
        if R.held[e.key] ~= nil then R.held[e.key], M.wroteAt[e.key] = nil, nil; return true end
        return changed
    end
    MIL.say("militia limit: writing " .. want .. " on " .. e.key .. " (it holds " .. cur .. ", the game's own is " .. rec.base .. ")")
    local ok, why, back = MIL.write(p, want)
    if not ok then
        e.problem = why
        if back ~= nil and back ~= cur then
            -- (the write took in part: what the field holds now is remembered as written, so that it can be put back)
            rec.wrote, rec.day = back, today
            R.held[e.key], M.wroteAt[e.key] = rec, a
            e.now = back
            return true
        end
        return changed
    end
    rec.wrote, rec.day = want, today
    R.held[e.key], M.wroteAt[e.key] = rec, a
    e.now = want
    return true
end
-- why the look does nothing of this part, or nil when it is at work
function MIL.notYet()
    if not MIL.ready() then
        return "not proven in play yet (read = " .. tostring(MIL.PROVEN.read) .. ", player = " .. tostring(MIL.PROVEN.player) .. ", lord = " ..
            tostring(MIL.PROVEN.lord) .. "): the look reads and writes nothing of it; only the steps do"
    end
    if not LIVE_WRITES then return "LIVE_WRITES is false: nothing is written" end
    return nil
end
-- From the look. With any switch false: nothing at all. At the game's own number with nothing held: plain Lua only.
function MIL.tick()
    local M = S.militia
    local why = MIL.notYet()
    if why then M.state = why; return end
    if not API then return end
    local cal = calendar()
    if not cal then return end                           -- the menu or a loading screen: asked again at the next look
    local want = MIL.want()
    local L = book()
    if want == nil and (type(L.militia) ~= "table" or type(L.militia.held) ~= "table" or next(L.militia.held) == nil) then
        M.state = "the setting stands at the game's own number: nothing is held, nothing is read"
        return                                           -- (and nothing is put into the store)
    end
    local R = MIL.rec(L)
    local old = M.list
    local list = MIL.pawns(false)
    if not list then return end
    local anew = list ~= old                             -- (the list was made in this very look)
    local changed, problems, held, lords, there = false, nil, 0, 0, {}
    for _, e in ipairs(list) do
        there[e.key] = true
        if e.who ~= "outlaws" then lords = lords + 1 end
        -- (the outlaws: never. A step's write open on that pawn: the step's undo first. At the game's own number
        -- only a pawn with a record is read at all.)
        if e.who ~= "outlaws" and not R.step[e.key] and (want ~= nil or R.held[e.key] ~= nil) then
            local p = lookup(e.path)
            if p and isPawn(p) then
                if MIL.hold(p, e, want, R, cal.day) then changed = true end
                if e.problem then problems = (problems and (problems .. "; ") or "") .. e.key .. ": " .. e.problem end
                if want ~= nil and e.now == want then held = held + 1 end
            else
                M.list = nil                             -- (his pawn is gone: the list is made anew at the next look)
            end
        end
    end
    -- a record of a lord who is no longer in the map: nobody to put it back on
    if anew then
        for key in pairs(R.held) do
            if not there[key] then R.held[key] = nil; changed = true end
        end
    end
    if changed then API.store.save() end
    M.state = want and (held .. " of " .. lords .. " pawns hold " .. want) or "the game's own number is being put back"
    M.at = os.date("%H:%M:%S")
    if problems then error(problems, 0) end
end
-- The plugin stops (or a setting changed and it starts again): every number this file wrote goes back, a step's
-- one write too, where the pawn still holds it. In the menu nothing can be put back: the records stay with the
-- save, and the next look after a load deals with them.
function MIL.backAll(why)
    if not API then return end
    local cal = calendar()
    if not cal then return end
    local L = book()
    if type(L.militia) ~= "table" then return end
    local R = MIL.rec(L)
    if next(R.held) == nil and next(R.step) == nil then return end
    local list = MIL.pawns(true)
    if not list then return end
    for _, e in ipairs(list) do
        if R.held[e.key] ~= nil or R.step[e.key] ~= nil then     -- (only a pawn with a record is read at all)
            local p = lookup(e.path)
            if p and isPawn(p) then
                if R.held[e.key] ~= nil then pcall(MIL.hold, p, e, nil, R, cal.day) end
                local st = MIL.sound(R.step[e.key])
                if st then
                    local r = MIL.putBack(p, e.key, st, why)
                    if not r.error then R.step[e.key] = nil end
                elseif R.step[e.key] ~= nil then
                    R.step[e.key] = nil
                end
            end
        end
    end
    API.store.save()
end
-- the squads a lord's own AI would want of a village with this many families (a reading of the game's code,
-- untested in play): twice the families divided by 36, one more when 12 or more are left over, at least one
function MIL.aiWants(families)
    local twice = 2 * math.max(0, math.floor(num(families)))
    local n = math.floor(twice / MIL.SQUAD_MEN)
    if twice % MIL.SQUAD_MEN >= 12 then n = n + 1 end
    return math.max(1, n)
end
-- Every region with an owner, by its owner's address: { regions, peopled, people } and, only when asked for,
-- families and aiWants (the length of each peopled region's list of families: a read proven on the player's own
-- regions, new on another lord's). Reads only, for the step "look_limits".
function MIL.lands(withFamilies)
    local by = {}
    local ok, all = pcall(FindAllOf, "BP_Region_C")
    if not ok or type(all) ~= "table" then return by, false end
    for _, r in ipairs(all) do
        if isRegion(r) then
            pcall(function()
                local own = r.ownerPawn
                if not isPawn(own) then return end
                local a = addr(own)
                if not a then return end
                local t = by[a]
                if not t then t = { regions = 0, peopled = 0, people = 0 }; by[a] = t end
                t.regions = t.regions + 1
                local people = math.floor(num(r:getNumTotalPopulation()))
                if people <= 0 then return end
                t.peopled, t.people = t.peopled + 1, t.people + people
                if withFamilies then
                    local f = #r.workerFamilies
                    t.families = (t.families or 0) + f
                    t.aiWants = (t.aiWants or 0) + MIL.aiWants(f)
                end
            end)
        end
    end
    return by, true
end
-- the player's militia squads now (the squads of his own list whose kind is militia), nil when it cannot be told
function MIL.playerSquads(sc)
    if not sc then return nil end
    local n = 0
    for _, id in ipairs((playerSquadIds(sc))) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            if math.floor(num(sc:GetSquad({ Value = id }).squadType)) == MIL.MILITIA then n = n + 1 end
        end)
    end
    return n
end
-- another lord's militia squads as the last heavy read saw them (squads with at least one living man on the rolls)
function MIL.lordSquads(a)
    local sv = S.survey
    if not (sv and sv.scanned and type(sv.squadList) == "table") then return nil end
    local n = 0
    for _, q in pairs(sv.squadList) do
        if q.owner == a and q.type == MIL.MILITIA and not q.mine then n = n + 1 end
    end
    return n
end
-- fair_fight_step { step = "look_limits" }: READS ONLY. Each lord's number as a plain number, the player first.
-- { families = true }: also the families of each lord's villages and what his own AI would want of them.
function MIL.lookStep(args)
    local list = MIL.pawns(true)
    if not list then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local L = book()
    local R = type(L.militia) == "table" and L.militia or {}
    local lands = MIL.lands(args.families == true)
    local sc = squadComp()
    local sv = S.survey
    local out = { ok = true, field = "PawnCPP.maxNumOfMilitiaToSpawn (a whole number on each lord's pawn)",
        proven = { read = MIL.PROVEN.read, player = MIL.PROVEN.player, lord = MIL.PROVEN.lord },
        setting = tonumber(setting("MILITIA_SQUADS", MIL.GAME_OWN)), settingHidden = not MIL.ready(),
        theLookWrites = MIL.want() and MIL.notYet() == nil and MIL.want() or "nothing",
        theGamesOwnByOurNotes = MIL.GAME_OWN, lords = {} }
    local same, unread, first = true, 0, nil
    for _, e in ipairs(list) do
        local p = lookup(e.path)
        local cur = p and MIL.read(p) or nil
        local row = { name = e.key, who = e.who, limit = cur or "not read", pawn = hex(e.addr) }
        if cur == nil then unread = unread + 1
        elseif e.who ~= "outlaws" then
            if first == nil then first = cur elseif cur ~= first then same = false end
        end
        local land = lands[e.addr or 0]
        row.regions, row.villages, row.people = land and land.regions or 0, land and land.peopled or 0, land and land.people or 0
        if land and land.families then row.families, row.squadsHisOwnAiWouldWant = land.families, land.aiWants end
        if e.who == "player" then
            row.militiaSquadsNow = MIL.playerSquads(sc) or "not counted (the squad component was not found)"
            row.squadsHisOwnAiWouldWant = nil
        else
            row.militiaSquadsNow = MIL.lordSquads(e.addr) or "not counted: the step look makes the heavy read first"
        end
        if type(cur) == "number" and type(row.militiaSquadsNow) == "number" then row.atHisLimit = row.militiaSquadsNow >= cur end
        local h, st = MIL.sound(R.held and R.held[e.key]), MIL.sound(R.step and R.step[e.key])
        if h then row.heldByTheSetting = { theGameHad = h.base, written = h.wrote, sinceDay = h.day } end
        if st then row.aStepsWriteIsOpen = { theGameHad = st.base, written = st.wrote, sinceDay = st.day } end
        if S.militia.aside[e.key] then row.leftAlone = S.militia.aside[e.key] end
        if e.who == "outlaws" then row.note = "the outlaws: no lord, never written" end
        if e.who == "player" then out.player = row else out.lords[#out.lords + 1] = row; row.lord = #out.lords end
    end
    out.ok = unread == 0
    out.notRead = unread
    out.everyLordHoldsTheSameNumber = unread == 0 and same
    out.thatNumber = (unread == 0 and same) and first or nil
    out.itIsTheNumberOfOurNotes = (unread == 0 and same) and first == MIL.GAME_OWN or false
    out.militiaSquadsOfOtherLordsReadSecondsAgo = (sv and sv.scanned) and math.floor(os.clock() - sv.at) or nil
    out.whatBoundsAMilitia = MIL.BOUND_SAYS
    out.note = "reads only. It passes when every number was read (notRead 0). Then MIL.PROVEN.read may be set. Run it in a new game and after loading a save, and again after limit_once to see the written number"
    note("step look_limits: " .. #list .. " pawns, " .. unread .. " not read" .. ((unread == 0 and same) and (", all hold " .. tostring(first)) or ", not all the same"))
    return out
end
-- The pawn a write step is for: the player's, or the lord { lord = n } of look_limits' list. Returns its entry and
-- the pawn, or nil and an answer.
function MIL.target(args, who)
    local list = MIL.pawns(true)
    if not list then return nil, { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local e = nil
    if who == "player" then
        e = list[1]
    else
        local names, lords = {}, {}
        for _, x in ipairs(list) do
            if x.who ~= "player" then
                lords[#lords + 1] = x
                names[#names + 1] = #lords .. ": " .. x.key .. (x.who == "outlaws" and " (the outlaws: refused)" or "")
            end
        end
        local n = tonumber(args.lord)
        e = n and lords[math.floor(n)] or nil
        if not e then return nil, { ok = false, error = "give { lord = n }: ONE other lord, by his number in the list of look_limits", lords = names } end
        if e.who == "outlaws" then return nil, { ok = false, error = "that is the outlaws' pawn: no lord, never written", lords = names } end
    end
    local p = lookup(e.path)
    if not (p and isPawn(p)) then return nil, { ok = false, error = "the pawn of " .. e.key .. " was not found" } end
    return e, p
end
-- fair_fight_step { step = "limit_once" } and { step = "lord_limit_once", lord = n }: ONE write of ONE whole number
-- on ONE pawn, read back; what the game had is kept in the save's records for the undo. Default: the number it
-- holds plus one. { to = n }: that number instead (1 to 13).
function MIL.onceStep(args, cal, who, name)
    local e, p = MIL.target(args, who)
    if not e then return p end
    local R = MIL.rec(book())
    local cur = MIL.read(p)
    if cur == nil then return { ok = false, error = "the number on the pawn of " .. e.key .. " could not be read" } end
    local out = { lord = e.key, who = e.who, holdsNow = cur, proven = { read = MIL.PROVEN.read, player = MIL.PROVEN.player, lord = MIL.PROVEN.lord } }
    local open = MIL.sound(R.step[e.key])
    if open then
        out.ok, out.error = false, "a step's write is still open on this pawn (the game had " .. open.base .. ", " .. open.wrote .. " was written): run the undo step first"
        return out
    end
    if MIL.sound(R.held[e.key]) then
        out.ok, out.error = false, "the look holds this pawn's number already (the setting MILITIA_SQUADS): there is nothing to try by hand"
        return out
    end
    local to = cur + 1
    if args.to ~= nil then
        to = tonumber(args.to)
        if not to or to ~= math.floor(to) or to < 1 or to > MIL.MAX + 1 then
            out.ok, out.error = false, "{ to = n }: a whole number from 1 to " .. (MIL.MAX + 1)
            return out
        end
    end
    if cur < 0 or cur > MIL.HARD_MAX or to > MIL.HARD_MAX then
        out.ok, out.error = false, "the pawn holds " .. cur .. ": not a number this step works from"
        return out
    end
    if to == cur then out.ok, out.error = false, "the pawn holds " .. cur .. " already: nothing to write"; return out end
    out.wouldWrite, out.call = to, "pawn.maxNumOfMilitiaToSpawn = " .. to
    if who == "lord" then
        local squads = MIL.lordSquads(e.addr)
        out.hisMilitiaSquadsAtTheLastHeavyRead = squads or "not counted: the step look makes the heavy read first"
        out.mind = "between this step and its undo his own AI may raise one more militia squad, if his number was what held him back (as many squads as his number, a village of enough families, weapons in stock). Such a squad stays after the undo"
    end
    if args.go ~= true then
        out.ok = true
        out.note = "ONE write of one whole number on one pawn, read back at once. Add go = true to make it; " .. (who == "player" and "limit_undo" or "lord_limit_undo") .. " puts the old number back"
        return out
    end
    if not LIVE_WRITES then out.ok, out.error = false, "LIVE_WRITES is false: nothing is written"; return out end
    if who == "lord" and not MIL.PROVEN.player then
        out.ok, out.error = false, "refused: the player's own pair (limit_once, limit_undo) has not passed in a watched game yet (MIL.PROVEN.player is false). Another lord's pawn is written only after that"
        return out
    end
    MIL.say("step " .. name .. ": writing " .. to .. " on " .. e.key .. " (it holds " .. cur .. ")")
    local ok, why, back = MIL.write(p, to)
    out.readBack = back
    if ok or (back ~= nil and back ~= cur) then
        R.step[e.key] = { base = cur, wrote = back, day = cal.day }
        API.store.save()
    end
    out.ok, out.error = ok, (not ok) and why or nil
    if who == "player" then
        out.note = "look at the army panel: with as many militia squads as the number you write, the card for a new squad should refuse; with fewer it should offer one ({ to = n } writes the number of your choice, for instance the squads you have now). Then run look_limits after a game day, after a month's turn and after a save and a load: does the number still stand? Then limit_undo"
    else
        out.note = "run look_limits now and after a game day: does his number still stand, and did he raise a squad? Then lord_limit_undo with the same lord"
    end
    return out
end
-- fair_fight_step { step = "limit_undo" } and { step = "lord_limit_undo", lord = n }: the step's one write put back,
-- only where the pawn still holds it. Never refused for want of a switch: an undo is always allowed.
function MIL.undoStep(args, who, name)
    local e, p = MIL.target(args, who)
    if not e then return p end
    local R = MIL.rec(book())
    local cur = MIL.read(p)
    local rec = MIL.sound(R.step[e.key])
    local out = { lord = e.key, who = e.who, holdsNow = cur or "not read" }
    if not rec then
        out.ok, out.nothingOpen = true, true
        out.note = "no step's write is open on this pawn: nothing to put back"
        return out
    end
    out.theGameHad, out.theStepWrote, out.onDay = rec.base, rec.wrote, rec.day
    out.stillAsWritten = cur == rec.wrote
    if args.go ~= true then
        out.ok = true
        out.would = out.stillAsWritten and ("pawn.maxNumOfMilitiaToSpawn = " .. rec.base)
            or ("nothing is written: the pawn holds " .. tostring(cur) .. ", not the " .. rec.wrote .. " the step wrote (the game or another writer has set it since); the step's record is dropped")
        out.note = "add go = true to do it"
        return out
    end
    local r = MIL.putBack(p, e.key, rec, "step " .. name)
    out.result = r
    if not r.error then
        R.step[e.key] = nil
        API.store.save()
        if r.left then MIL.event({ lord = e.key, found = r.now, wrote = rec.wrote, what = "at the step's undo the pawn held another number than the step wrote: the game or another writer set it anew" }) end
    end
    out.ok = r.error == nil
    out.holdsNow = r.now
    return out
end
function MIL.step(step, args, cal)
    if step == "look_limits" then return MIL.lookStep(args) end
    if step == "limit_once" then return MIL.onceStep(args, cal, "player", step) end
    if step == "limit_undo" then return MIL.undoStep(args, "player", step) end
    if step == "lord_limit_once" then return MIL.onceStep(args, cal, "lord", step) end
    return MIL.undoStep(args, "lord", step)
end
-- for fair_fight_status: plain words and numbers, no game read
function MIL.out()
    local M = S.militia
    local why = MIL.notYet()
    local want = MIL.want()
    local out = { proven = { read = MIL.PROVEN.read, player = MIL.PROVEN.player, lord = MIL.PROVEN.lord },
        setting = tonumber(setting("MILITIA_SQUADS", MIL.GAME_OWN)), settingShownToThePlayer = MIL.ready(),
        theGamesOwnByOurNotes = MIL.GAME_OWN, offers = MIL.MIN .. " to " .. MIL.MAX,
        atWork = why == nil and want ~= nil,
        whatItWouldDo = why and ("nothing: " .. why)
            or (want and ("the number " .. want .. " on the player's pawn and on every other lord's, written again wherever a pawn no longer holds it")
            or "nothing: the setting stands at the game's own number (" .. MIL.GAME_OWN .. "); whatever was written before is put back"),
        state = M.state or "the look has not come to it in this run",
        readsThisRun = M.reads or 0, writesThisRun = M.writes or 0, putBackThisRun = M.putBack or 0, setAnewByTheGameThisRun = M.setAnew or 0,
        leftToAnotherWriter = M.aside, numberWasNotTheOneWritten = M.events,
        rule = MIL.RULE_SAYS, whatBoundsAMilitia = MIL.BOUND_SAYS, thePrice = MIL.PRICE_SAYS, whenTheGameSetsItAnew = MIL.RESET_SAYS,
        steps = "look_limits (reads), then limit_once and limit_undo (your own pawn), then, only after those were watched, lord_limit_once and lord_limit_undo with { lord = n }" }
    if API then
        pcall(function()
            local L = book()
            local R = type(L.militia) == "table" and L.militia or nil
            out.heldInThisSave = R and R.held or {}
            out.stepWritesOpen = R and R.step or {}
        end)
    end
    return out
end

-- ---------------------------------------------------------------- the look and the frame
-- a part of the work ran: a failure is kept; five in a row and that part rests for the run (retry lets it try again)
local function ran(what, ok, e)
    if ok then S.fails[what] = nil; return end
    fail(what, e)
    S.fails[what] = (S.fails[what] or 0) + 1
    if S.fails[what] >= 5 and not S.rested[what] then
        S.rested[what] = tostring(e)
        if what == "battle" then pcall(restoreAll); S.fight = { on = false } end
        if what == "button" then S.btn.pressed = nil; pcall(btnHide); S.btn.off = true end
        note(what .. ": rested for this run after 5 failures in a row (" .. tostring(e) .. ")")
    end
end
local function tick()
    local t0 = os.clock()
    S.ticks = (S.ticks or 0) + 1
    -- (0.4.0) the native path for the baron: at a start, then at most every EQUAL.NATIVE_EVERY_S seconds. Before the
    -- month's and the coin's look, so that this file's book knows at once whether the game itself charges him
    if not S.rested.native and (S.native.due or os.clock() - (S.native.at or 0) >= EQUAL.NATIVE_EVERY_S) then
        local ok, e = pcall(EQUAL.nativeTick)
        ran("native", ok, e)
    end
    if S.acct.check and not S.rested.month then
        local ok, e = pcall(monthCheck)
        ran("month", ok, e)
    end
    if not S.rested.coin then
        local ok, e = pcall(coinTick)
        ran("coin", ok, e)
    end
    if S.baron.due and not S.rested.baron then           -- (the baron's own army: only at a start, a load, a month's turn)
        local ok, e = pcall(EQUAL.priceTick, LIVE_WRITES)
        ran("baron", ok, e)
    end
    -- (0.4.0) the step month_watch's second reading, when one may be due (flagged at a start, a load, a new day)
    if S.watchCheck and not S.rested.watch then
        local ok, e = pcall(EQUAL.watchTick)
        ran("watch", ok, e)
    end
    if not S.rested.battle then
        local ok, e = pcall(battleTick)
        ran("battle", ok, e)
    end
    if not S.rested.home then
        local ok, e = pcall(homeTick)
        ran("home", ok, e)
    end
    if not S.rested.starve then
        local ok, e = pcall(starveTick)
        ran("starve", ok, e)
    end
    -- (lever 5) one militia limit for every lord: nothing at all until its three switches are true (MIL.PROVEN)
    if not S.rested.militia then
        local ok, e = pcall(MIL.tick)
        ran("militia", ok, e)
    end
    if not S.rested.button then
        local okm, main = pcall(mainUi)
        if not (okm and main) then main = nil end
        local ok, e = pcall(btnLook, main or false)
        ran("button", ok, e)
    end
    S.tickMs = (os.clock() - t0) * 1000
end
-- the bus event day.begin: the armies' food for the day (dayRun), not in the look. Five failures in a row and the
-- day's reckoning rests for this run (the step "retry" lets it try again); hunger then stands as it was.
local function onDay(cal)
    S.watchCheck = true                                  -- (a flag only: the look sees whether the month watch's second reading is due)
    local today = type(cal) == "table" and tonumber(cal.daysTotal) or nil
    if not today then return end
    -- (0.7.0) the side that holds the field: the day's count and, with FIELD_PROVEN, at most one battle ended. Its
    -- read of the challenges is the proven one of the step "coming". It does not wait on the armies' food: a day's
    -- reckoning that rests does not stop the count
    if EQUAL.COMING_PROVEN and not S.rested.field then
        local okf, ef = pcall(EQUAL.fieldDay, math.floor(today))
        ran("field", okf, ef)
    end
    if S.rested.day then return end
    local t0 = os.clock()
    local ok, e = pcall(function()
        local out, why = dayRun(math.floor(today), false, true)
        if not out then error(why or "the day's reckoning could not run", 0) end
        S.hunger.lastDay = { at = out.at, day = out.day, daysReckoned = out.days, off = out.off, note = out.note, foodIsTaken = out.foodIsTaken,
            lords = #out.lords }
    end)
    ran("day", ok, e)
    S.hunger.dayMs = (os.clock() - t0) * 1000
    if S.hunger.lastDay then S.hunger.lastDay.ms = round(S.hunger.dayMs, 2) end
    -- what a challenge will bring: once a game day, and only once the step "coming" has passed in the live game
    if EQUAL.COMING_PROVEN and not S.rested.coming then
        local okc, ec = pcall(function()
            local c, why = EQUAL.comingRead("the day")
            if not c and why ~= "no game is running" then error(why or "the challenges could not be read", 0) end
        end)
        ran("coming", okc, ec)
    end
end
local function frame()
    local W = S.btn
    if not API or W.off ~= false or S.rested.button then return end
    if W.shown then
        local ok, e = pcall(btnPoll, W)
        if not ok then W.pressed = nil end
        ran("button", ok, e)
    end
    if UI.WATCH_S <= 0 then return end
    local now = os.clock()
    if now - (W.watchAt or 0) < UI.WATCH_S then return end
    W.watchAt = now
    local ok, e = pcall(btnWatch, W)
    ran("button", ok, e)
end

-- ---------------------------------------------------------------- commands
local function fightOut(F)
    if not F.on then return { on = false, last = S.lastFight or "none in this run" } end
    return { on = true, began = F.began, regions = hexList(F.regions), yourMen = F.own, yourSquads = count(F.mine), enemyMen = F.enemy,
        enemySquads = F.enemySquads, odds = round(F.odds, 2), bonusPct = round(num(F.bonus) * 100), heldBackSquads = F.heldBackSquads,
        hungrySquads = F.hungrySquads, idle = F.idle == true, passes = F.passes, soldiers = F.counted, problem = F.problem }
end
-- what the look knows of each lord's silver: the last read, his purse, what this run clamped
local function seenOut()
    local list = {}
    for i, e in ipairs(S.lordSeen or {}) do
        list[i] = { lord = e.key, silverNow = e.silver or "his pawn was not found at the last look",
            baron = e.baron and ("yes (told by his " .. e.baron .. ")") or "no",
            purse = e.purse or (e.baron and "none" or "none: the game makes him pay"),
            silverAbovePurse = e.over or 0, clampsThisRun = e.clamps or 0, clampedThisRun = e.clamped or 0, clampError = e.clampError }
    end
    return list
end
local function lordsOut(sv, L, day)
    local seen = {}
    for _, e in ipairs(S.lordSeen or {}) do seen[e.key] = e end
    local list = {}
    for i, lord in ipairs(sv.order) do
        local rec = L.lords[lord.key]
        local s = seen[lord.key]
        -- (0.4.0: is this file's purse for him? A record without it is an earlier version's: shown, not charged)
        local booked = setting("HONEST_COIN", true) ~= false and EQUAL.purseFor(lord.key)
        local e = { lord = i, name = lord.key, pawn = hex(lord.addr), regions = lord.regions, silverNow = lord.silver,
            baron = lord.baron == true, baronToldBy = lord.baronBy,
            pursedByThisPlugin = booked,
            whoMakesHimPay = booked and "this plugin's own book" or (lord.baron and EQUAL.nativePays() and "the game, at the number set through the native service")
                or (lord.baron and "the game, at 1 silver a month for each company") or "the game, at each company's cost (no purse, no clamp, nothing sent home)",
            purse = type(rec) == "table" and math.floor(num(rec.purse)) or "none yet",
            purseNote = (type(rec) == "table" and not booked) and "a record kept by an earlier version: shown, not charged, not clamped" or nil,
            income = incomeOf(lord.regions, lord.peopled), regionsWithAVillage = lord.peopled,
            clampsThisRun = s and s.clamps or 0, clampedThisRun = s and s.clamped or 0,
            clampedInAll = type(rec) == "table" and num(rec.clamped) or 0, yourSilverCountedIn = type(rec) == "table" and num(rec.gifts) or 0,
            -- (both count every living person on a squad's rolls, called to arms or at home: see buildSurvey)
            menUnderArms = lord.men, ownMen = lord.ownMen,
            menCountNote = "menUnderArms and ownMen count the men on his squads' rolls, called to arms or at home; who eats is under food",
            companies = {} }
        local left = e.income
        for _, c in ipairs(lord.companies) do
            local st = stateOf(L, c.id, lord.key, day)
            local key = companyRecord(c)
            local covered = left >= (c.price or 0)
            if covered then left = left - (c.price or 0) end
            e.companies[#e.companies + 1] = { company = c.id, men = c.men, squads = c.squads,
                gameCost = c.cost or "not in the game's list of hired companies", price = c.price, pricedPerMan = c.perMan or nil,
                state = stateWords(st), unpaid = st.unpaid, bought = st.bought,
                holdsBackPct = int(st.hold * 100), boughtDaysLeft = st.daysLeft, aMonthsEarningsPayIt = covered,
                wouldNotLeave = S.home.stuck[c.id] or nil, name = key }
        end
        list[i] = e
    end
    return list
end
local function buttonOut()
    local W = S.btn
    local w = lookup(W.path)
    if not w then return "not made" end
    local r = { path = W.path }
    pcall(function() r.isVisible = w:IsVisible() == true end)
    pcall(function() r.visibility = int(w:GetVisibility()) end)
    pcall(function() r.opacity = num(w:GetRenderOpacity()) end)
    pcall(function() local p = w:GetParent(); r.parent = valid(p) and pathOf(p) or "none" end)
    pcall(function() r.label = w.TextBlock:GetText():ToString() end)
    r.onTheSecondLine, r.secondLineWhyNot, r.gameRowDown = W.onLine == true, W.lineWhy, W.rowDown
    r.tooltip, r.tooltipCardProven = W.tipHow or "not set yet", UI.PROVEN.tip_card
    local R = Bridge.G[UI.LINE_KEY]
    if type(R) == "table" and R.path then r.secondLine = { path = R.path, madeBy = R.by, at = R.at, hangsIn = R.host } end
    return r
end
-- a squad's flags as the step "own_home" shows them before and after its call (plain reads; assignedRecruits and
-- equippedRecruits are where a stood-down squad's men are: measured 2026-12-13, militia 36 / 36, retinue 5 / 5)
local function ownFlags(sc, id)
    local o = { valid = false }
    pcall(function()
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local q = sc:GetSquad({ Value = id })
        o.valid = true
        o.squadType = math.floor(num(q.squadType))
        pcall(function() o.rallyingStatus = math.floor(num(q.rallyingStatus)) end)
        o.ralliedFlag = q.rallied == true
        o.engaged = q.isEngaged == true
        o.control = math.floor(num(q.Control))
        o.menInItsList = #q.unitArr
        pcall(function() o.assignedRecruits = #q.assignedRecruits end)
        pcall(function() o.equippedRecruits = #q.equippedRecruits end)
        pcall(function() o.maxSize = math.floor(num(q.maxSize)) end)
    end)
    return o
end
-- fair_fight_step { step = "look" }: reads of the game only (the heavy read once). The mod's own records learn of
-- lords and hires it had not seen.
local function lookRead()
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cal = calendar()
    local sv = takeSurvey(pl, 0)
    local L = book()
    local W = S.btn
    local out = { ok = true, liveWrites = LIVE_WRITES, sendHomeProven = SEND_HOME_PROVEN, sendHomeVia = SEND_HOME_VIA,
        takeHisFood = TAKE_HIS_FOOD, ownHomeProven = OWN_HOME_PROVEN, ownHomeVia = OWN_HOME_VIA,
        day = cal and cal.day, month = cal and cal.idx, lastMonthAccounted = L.lastMonth or "none yet",
        squadsOfSoldiersSeen = sv.squads, unitsRead = sv.scanned == true, hiredCompaniesInTheGame = sv.hiredKnown and sv.hiredCount or "not readable" }
    out.player = { silver = silverOf(pl), influence = influenceOf(pl), menUnderArms = sv.playerMen, regions = sv.playerRegions }
    local c = fightCount(sv.squadList)
    local bonus, odds = oddsBonus(c.enemy, c.own)
    local w = watchOn()
    out.battle = { watch = w == nil and "the battle watch is not running" or (w and "a battle is on" or "no battle"), fight = fightOut(S.fight),
        ifItBeganNow = { yourSquadsEngaged = c.engaged, regions = hexList(c.regions), yourMen = c.own, yourSquads = c.ownSquads,
            enemyMen = c.enemy, enemySquads = c.enemySquads, odds = round(odds, 2), bonusPct = round(bonus * 100) },
        soldiersWithSources = count(S.mods), underTheApplierNow = count(S.applied), retainersWithTheBonus = count(S.retainers) }
    out.lords = lordsOut(sv, L, cal and cal.day or nil)
    out.villageLords = EQUAL.VILLAGE_LORDS_TOO and "as before 0.4.0: purse, clamp and sending home for every lord (EQUAL.VILLAGE_LORDS_TOO is true)" or EQUAL.VILLAGE_SAYS
    -- the armies' food: the rule numbers in force and where they came from, then per lord his lands, larder and the
    -- squads that eat (read now; nothing is kept)
    local R = rules()
    local eats, whyNot = eatingOn(R)
    out.rules = rulesOut(R)
    out.rules.otherLordsArmiesEat = eats
    out.rules.whyNot = (not eats) and whyNot or nil
    out.rules.lastDayReckoned = L.hunger.day or "none yet"
    local food = hungerLook(sv, R, cal and cal.day or 0)
    for _, e in ipairs(out.lords) do e.food = food[e.name] or "not read" end
    -- the region view and the button
    local v = { settingOn = setting("BUY_OFF", true) ~= false, frame = S.frame, place = UI.PLACE }
    local ov = btnOverlay(nil)
    if not ov then
        v.overlay = "not found (MainUICPP_C." .. UI.OVERLAY_FIELD .. ")"
    else
        v.overlay, v.viewUp, v.confirmWindowUp = W.ovPath, viewUp(ov), confirmUp(ov)
        local box = part(ov, UI.PLACE)
        if box then
            local b = { class = select(2, pathOf(box)) }
            pcall(function() b.children = int(box:GetChildrenCount()) end)
            pcall(function() b.isVisible = box:IsVisible() == true end)
            v.box = b
        else
            v.box = "not found"
        end
        local region = viewRegion(ov)
        v.region = hex(region and addr(region) or nil)
        if region then
            local who, oa = ownerOf(region, pl)
            v.owner = who == "yours" and "yours" or who == "lord" and ("another lord's (pawn " .. hex(oa) .. ")") or "nobody's"
            v.wouldShow = v.settingOn and v.viewUp and who == "lord" and not v.confirmWindowUp
            if who == "lord" then
                local acc = account(pl, oa, ROSTER_S)
                v.account = acc
                if not acc.problem then v.wouldBeReady = acc.ready == true; v.tooltip = btnTip(acc) end
            end
        end
    end
    v.button = buttonOut()
    v.lookState = { off = W.off, open = W.open, shown = W.shown, ready = W.ready, looks = W.looks }
    out.view = v
    -- what a challenge will bring (no game read here: the last reading of the step "coming", or of the day once proven)
    out.coming = S.coming and { readAt = S.coming.at, onDay = S.coming.day, lines = S.coming.lines, note = S.coming.note }
        or "not read in this run (the step coming)"
    return out
end
local function cmdStatus()
    local F, W, H = S.fight, S.btn, S.home
    local out = { ok = true, liveWrites = LIVE_WRITES, sendHomeProven = SEND_HOME_PROVEN, sendHomeVia = SEND_HOME_VIA,
        takeHisFood = TAKE_HIS_FOOD, ownHomeProven = OWN_HOME_PROVEN, ownHomeVia = OWN_HOME_VIA,
        outnumbered = setting("OUTNUMBERED", true) ~= false, buyOff = setting("BUY_OFF", true) ~= false,
        honestCoin = setting("HONEST_COIN", true) ~= false, clampTreasury = setting("CLAMP_TREASURY", true) ~= false,
        feedHisArmy = setting("FEED_HIS_ARMY", true) ~= false, sendHomeUnpaid = setting("SEND_HOME_UNPAID", true) ~= false,
        soldierModPublished = Bridge.soldierMod ~= nil,
        frame = S.frame or "not started", tickMs = S.tickMs and round(S.tickMs, 2) or nil, heavyReads = S.surveys or 0,
        lastAction = S.last or "none", error = S.error or "none", rested = S.rested, broken = S.broken }
    local w = watchOn()
    out.battle = { watch = w == nil and "the battle watch is not running" or (w and "a battle is on" or "no battle"), fight = fightOut(F),
        soldiersWithSources = count(S.mods), underTheApplierNow = count(S.applied), retainersWithTheBonus = count(S.retainers),
        statWrites = S.writes or 0, statsTheGameSetAnew = S.resets or 0, soldierErrors = S.unitErrors or 0, lastSoldierError = S.unitError }
    out.lords = seenOut()
    out.hireCheckDue = S.hireCheck == true
    -- 0.4.0 said plainly: whom the purse is for, how the baron is told, what the native service was asked
    out.whatThisPluginDoes = { forEveryLord = "the outnumbered rule (OUTNUMBERED), the buy-off (BUY_OFF), food for his army (FEED_HIS_ARMY)",
        forTheBaronAlone = "the purse, the treasury clamp and unpaid companies (HONEST_COIN, CLAMP_TREASURY, UNPAID_HOLD_BACK, SEND_HOME_UNPAID), and his pay in the game itself (BARON_PAYS)",
        villageLords = EQUAL.VILLAGE_LORDS_TOO and "as before 0.4.0: purse, clamp and sending home for every lord (EQUAL.VILLAGE_LORDS_TOO is true)" or EQUAL.VILLAGE_SAYS }
    out.theBaron = { toldBy = EQUAL.TRAITS_PROVEN and ("his trait " .. EQUAL.BARON_TRAIT .. "; by his name when the list of traits cannot be read")
            or ("his name (lordsName contains \"" .. EQUAL.BARON_NAME .. "\"); by his trait " .. EQUAL.BARON_TRAIT .. " once the step traits has passed (TRAITS_PROVEN is false)"),
        inThisGame = S.barons or "no survey yet in this run" }
    out.baronPays = EQUAL.nativeOut()
    out.monthWatch = "none: the step month_watch takes the first reading"
    -- lever 3 said plainly: what the clamp stops and what it cannot (no game read: what the look and the steps last read)
    out.treasuryClamp = { on = LIVE_WRITES and setting("HONEST_COIN", true) ~= false and setting("CLAMP_TREASURY", true) ~= false and not S.rested.clamp,
        forWhom = EQUAL.VILLAGE_LORDS_TOO and "every other lord (EQUAL.VILLAGE_LORDS_TOO is true)" or "the baron alone, and only while this plugin's own book charges him",
        stops = EQUAL.CLAMP_STOPS, cannotStop = EQUAL.CLAMP_CANNOT }
    local bOn, bState = EQUAL.priceState(LIVE_WRITES)
    out.theGameItself = EQUAL.GAME_DOES
    out.baronsOwnArmy = { setting = setting("BARON_OWN_PRICE", false) == true, writeProven = EQUAL.PRICE_PROVEN, theLookWrites = bOn, means = EQUAL.PRICE_MEANS,
        state = (bOn and S.baron.state) or bState, writtenNow = EQUAL.wroteOut(),
        rows = S.baron.rows or "not read in this run: the step baron_price reads them (without go it only reads)" }
    out.coming = S.coming or ("not read in this run: the game's list of challenges is read by the step coming alone, until that read has passed in the live game (COMING_PROVEN is " ..
        tostring(EQUAL.COMING_PROVEN) .. ")")
    out.field = EQUAL.fieldOut()                         -- (0.7.0: the side that holds the field; no game read here)
    out.raiseStepOpen = EQUAL.RAISE_OPEN
    out.militiaLimit = MIL.out()                         -- (lever 5: what is proven, what it would do, what it found)
    local stuck = {}
    for id in pairs(H.stuck) do stuck[#stuck + 1] = id end
    table.sort(stuck)
    local on, state = homeState()
    local via, viaWhy = EQUAL.hiredVia()
    out.sendHome = { on = on, state = (on and H.state) or state, queued = #H.queue, callsThisRun = H.calls or 0,
        -- (0.4.0) how a hired company would go: never squad by squad unless EQUAL.SQUAD_BY_SQUAD
        way = via == "skill" and "the Disband skill on one squad: the whole company leaves (the game's own door)"
            or via and "squad by squad through lord:disbandSquad (EQUAL.SQUAD_BY_SQUAD is true: as before 0.4.0)" or viaWhy,
        dismissProven = EQUAL.DISMISS_PROVEN, squadBySquad = EQUAL.SQUAD_BY_SQUAD,
        sentHome = { run = H.sentRun or 0, month = 0 }, wouldNotLeave = stuck, lastCall = H.lastCall or "none" }
    out.month = { due = S.acct.check == true, last = S.acct.last or "none in this run" }
    -- the armies' food: the rule numbers in force (as the last day's reckoning asked them; asked now when no day has
    -- been reckoned in this run), and how hunger stands
    local R = S.hunger.rules or rules()
    local eats, whyNot = eatingOn(R)
    out.rules = rulesOut(R)
    local Q = S.hunger.home
    local wont = {}
    for id in pairs(Q.stuck) do wont[#wont + 1] = id end
    table.sort(wont)
    local son, sstate = starveState()
    out.hunger = { on = eats, whyNot = (not eats) and whyNot or nil, lastDay = S.hunger.lastDay or "none in this run",
        lords = S.hunger.lords, foodIsTaken = LIVE_WRITES and TAKE_HIS_FOOD and not S.rested.take, takeError = S.hunger.takeError,
        soldiersWithTheMalus = count(S.hungryMen), retainersWithTheMalus = count(S.hungryRet),
        goingHome = { on = son, state = (son and Q.state) or sstate, queued = #Q.queue, callsThisRun = Q.calls or 0,
            wentHomeThisRun = Q.sentRun or 0, wouldNotGoHome = wont, lastCall = Q.lastCall or "none" } }
    out.button = { on = W.off == false, made = lookup(W.path) ~= nil, viewOpen = W.open == true, region = hex(W.region), shown = W.shown == true,
        ready = W.ready == true, lord = W.lord, clicks = W.clicks or 0, last = W.last or "none", madeCount = W.made or 0,
        attached = W.attached or 0, moved = W.moves or 0, enabledByMod = W.enabled or 0, error = W.error or "none" }
    if API then
        pcall(function()
            local L = book()
            local cal = calendar()
            out.month.lastMonthAccounted = L.lastMonth or "none yet"
            out.month.now = cal and cal.idx or nil
            out.records = { lords = count(L.lords), companiesKnown = count(L.companies), unpaidCompanies = count(L.unpaid),
                boughtCompanies = count(L.bought),
                note = "records of lords this plugin keeps no purse for any more (village lords, since 0.4.0) stay here and are shown by the step look; they are not charged" }
            local Wt = L.watch
            if type(Wt) == "table" then
                out.monthWatch = Wt.result or { open = true, firstReadingOnDay = Wt.day, secondReadingFromDay = num(Wt.day) + EQUAL.WATCH_DAYS,
                    today = cal and cal.day or nil, lords = Wt.lords }
            end
            local H2 = L.hunger
            local hungry, weak, starving = 0, 0, 0
            for _, rec in pairs(H2.squads) do
                if type(rec) == "table" then
                    if int(rec.hungry) > 0 then hungry = hungry + 1 end
                    if rec.weak then weak = weak + 1 end
                    if rec.starving then starving = starving + 1 end
                end
            end
            out.hunger.lastDayReckoned = H2.day or "none yet"
            out.hunger.squadsOnRecord, out.hunger.hungry, out.hunger.weak, out.hunger.starving = count(H2.squads), hungry, weak, starving
            out.hunger.totals = H2.totals
            if cal and type(H2.left) == "table" and H2.left.month == cal.idx and type(H2.left.by) == "table" then
                out.hunger.wentHomeThisMonth = H2.left.by
            end
            if cal and type(L.left) == "table" and L.left.month == cal.idx and type(L.left.by) == "table" then
                local n = 0
                for _, k in pairs(L.left.by) do n = n + int(k) end
                out.sendHome.sentHome.month = n
            end
            local log = {}
            for i = math.max(1, #L.log - 9), #L.log do log[#log + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
            out.log = log
        end)
    end
    return out
end

local STEPS = {
    { "look", "reads of the game only (no go needed; the heavy read of every person once): the battle (the watch, the fight, both sides' men, odds and bonus as if it began now), every lord with regions or companies (silver now, purse, income, clamps, men, each company's men, squads, price, paid / unpaid / bought; under food: his regions with people and their food stock, his regions without and their food a day, each squad of his called to arms or hired with its men, ration, hungry days and state fed / hungry / weak / starving), the rule numbers in force and whether they came from provisions or are the defaults, the region view, the button and its tooltip. The mod's own records learn of lords and hires not seen before" },
    { "button", "(go) make the button and hang it on the region view, nothing else: WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then AddChildToHorizontalBox(button) on the mod's second line under the game's claim row (made if it is not there: a HorizontalBox added to the VerticalBox that row stands in), or in claimOptions_HB itself where no such box is found" },
    { "tip_once", "NEW KIND OF GAME CALL (go): the button gets a tooltip that is one of the game's own cards: WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc), the card's header and text set, then Button_35:SetToolTip(card), once. Needs the button on show (the region view open on another lord's region). Proves: tip_card. To see: rest the mouse on the button: the card comes up beside the cursor with the button's words" },
    { "tip_undo", "(go) puts the plain-text tooltip back on the button (SetToolTipText, as before): no card comes up any more" },
    { "bonus", "(go) WRITE att, def, block on ONE living soldier of yours who is not a retainer (rally a militia or hired squad first): +15% (or { pct = n }), read back, then the game's values put back. Not while a battle is on" },
    { "malus", "(go) the same on ONE man of another lord's hired company: the HOLD_BACK percent off (or { pct = n }), read back, then put back" },
    { "traits", "(go) READS ONLY: every other lord's list of traits (PawnCPP.traits, a list of names: its length, then each entry turned to text), and whether the trait off_map_lord names the same lord as the name Hildebolt does. Once it has passed, EQUAL.TRAITS_PROVEN may be set and the baron is told by the game's own mark; until then by his name. Without go: the lords and what the name says" },
    { "month_watch", "(go) READS ONLY: the proof that the game itself makes a village lord pay. The first reading: every other lord with a hired company, his silver and each company's number, cost, men and squads, kept in the plugin's records. The look takes the second reading by itself once the game's day count has moved 31 days (never during a battle of yours) and says for each company whether he kept it or lost it, with his silver then and now; fair_fight_status shows it under monthWatch. { now = true, go = true }: the second reading today. { forget = true, go = true }: drop the watch. Without go: the open watch and the last result" },
    { "dismiss_company", "(go) PROVEN CALL ON A NEW TARGET, only with the player's word: SquadComponent:SetSkillActive({ Value = squad }, 0 (Disband), true, false) on ONE squad of the hired company { company = id } of the lord { lord = n } (both from this step's own list). It is the call that stands your own squad down; on a hired squad the game's code sends the whole company away: record, pay and every squad. { skip = true }: the fourth argument true, as another mod calls it. No squad of the company may be engaged or fleeing, and no battle of yours on. It passes when a few seconds later no squad of the company stands and the company is gone from the game's hired list; only then may EQUAL.DISMISS_PROVEN be set, and until then the look sends no hired company home. Without lord and company: every other lord's hired companies, and what is in the game's hired list without a squad" },
    { "clamp", "(go) GAME CALL lord:changeSilver(-n) for { lord = n } of the look's list: his silver down to his purse, once, only if it is above it. Since 0.4.0 only for a lord this plugin keeps a purse for: the baron" },
    { "buy", "(go) the buy-off as a click does it when switched on: the price leaves you (changeSilver, or the Influence write), the company is bought. For the lord of the region view's region, or { lord = n }" },
    { "purse_recount", "(go) the mod's records only: the purse of each lord this plugin keeps one for is counted again as if today's income rule had always held (land without a village earns INCOME_PER_EMPTY_REGION). What he spent stays spent; the purse never rises. Without go: what it would take back" },
    { "month", "(go) run the month's accounting now, once more than the calendar would: every purse earns a month and pays its companies (only the mod's records change; since 0.4.0 the baron's purse alone, the other lords are named under notCharged). Without go: what it would do" },
    { "send_home", "(go) only with the player's word: ask the game to disband ONE squad of the unpaid company { company = id } (the id in the look's list) of another lord. One squad only: the company stays in the game's hired list at full pay while a squad is left; the whole company is the step dismiss_company. { via = \"pawn\" } lord:disbandSquad({ Value = id }) (proven 2026-12-12) or { via = \"component\" } SquadComponent:RequestDisbandSquad({ Value = id }) (never run); default: SEND_HOME_VIA" },
    { "day", "(go) run one day's reckoning of the other lords' food now, one day more than the calendar brings: every squad of theirs called to arms or hired eats or goes hungry, the hunger records change (and, only with LIVE_WRITES and TAKE_HIS_FOOD, food leaves their stores). Without go: reads only, what one day would do" },
    { "take_food", "(go) PROVEN CALL ON A NEW TARGET: region:consumeGood(item, n, store, false, true, false) once, on the region { region = k } (default 1, the fullest) with people of the lord { lord = n } of the look's list, with a finished granary or storehouse of HIS there, for { food = n } units (default 1, at most 10) of his most plentiful food; the stock is read before and after. Without go: the region, its food, the store found and the call" },
    { "own_home", "(go) PROVEN CALL ON A NEW TARGET, only with the player's word: send ONE own squad (militia or retinue) { squad = id } of another lord home. { via = \"pawn\" } lord:disbandSquad({ Value = id }) on his pawn (proven on hired squads only) or { via = \"skill\" } SquadComponent:SetSkillActive({ Value = id }, 0, true, false) (proven on the player's own retinue only); default: OWN_HOME_VIA. The squad must be called to arms, not engaged, not fleeing, and no battle of yours on. Without { squad }: the own squads of other lords and whether each is called to arms" },
    { "baron_price", "(go) A WRITE NEVER MADE IN THE LIVE GAME: ONE number, the cost on the company table's row { row = 1 } hildebolts_army or { row = 2 } hildebolts_army_large (the two armies the game hires for the baron in a challenge with no test of his silver): the player's price a squad times the row's squads (today 150 and 210 for the game's 90). What it can change: the row's cost is charged once at the hire; monthly he pays 1 (read from the game's code, untested in play). Only if the row holds the game's own cost; read back at once; it stays until { back = true, go = true } puts it back or the plugin stops. Without go: both rows as they stand (cost, squads), the player's price a squad and the company it is taken from, and what would be written (reads only)" },
    { "coming", "(go) A READ NEVER MADE BY THIS MOD: the engine's list of challenges, entry by entry (the two lords and the first region, each checked for its class; days left and status as numbers; no text inside an entry). For each other lord who stands in one: which of the baron's own rows the game would hire for him, how many squads, where, and that it lands about 10 days after the hire. Kept for the status and written once to the plugin's log; no message. Without go: what it would read, the two rows, and the last reading" },
    { "field", "READS ONLY (no go needed): every battle for a region in the engine's list of challenges as the rule \"the side that holds the field wins\" sees it now: the two sides, the region, each side's men in the field (living men of its squads that stand in the region, are called to arms or hired, and are not fleeing), who holds the field alone and for how many days in a row, the days of grace left, and what the rule would do today, or why not. Nothing is kept: the count itself is made once a game day by the day's look" },
    { "field_once", EQUAL.FIELD_WARNING .. ". (go) ONE battle for a region ended by hand, whatever the count says: { challenge = <its number in the step field>, winner = \"challenged\" or \"challenger\" } ({ id = n }: only if the challenge's ID is n). In one Lua run: status on that entry of engine.challenges (1: the challenged wins, 0: the challenger wins), read back; on every other entry DaysLeft + 1 (DaysInBattle - 1 where the game has it in combat) so that the day the call brings is cancelled; DaysLeft = 0 on that entry, read back; then engine:updateChallengeDay(), the game's own day step, which hands the region over, removes the record and makes peace. Refused: a number that names no entry; a battle the game has in combat (status 2); you as the loser in your last region; a lord or region that is not valid; the engine not found. The answer names what was written, what was read back (the list's length, the region's owner) and whether that counts as ok: only when the list is one shorter and the region is the winner's. Without go: exactly what it would write and call" },
    { "raise", "SHUT (go refuses while EQUAL.RAISE_OPEN is false; calls of a new kind, never run, and every call that makes soldiers is suspect here). A company for a lord WITHOUT hireMercs, one squad a request: { lord = n, unit = \"<a row of the unit table>\" }. A row that is not militia: his purse and silver must cover the player's price a squad (or { price = n }); engine:spawnCompleteUnit(unit, where a squad of his stands, no rotation, his pawn, a company number from 1000, 0); then lord:changeSilver(-price), and the company goes on record with its monthly pay, which this mod takes from his purse. A militia row: lord:addMilitiaSquad(a region of his with people, unit) on his own pawn, an empty unit, nothing charged. Never for a lord without a region with people; never a unit with no row in the unit table; never company number 0. Without lord: the companies made so far. { forget = id, go = true }: drop a record" },
    { "hire", "SHUT (it hung the game on 2026-12-13 for a lord without a village; reads only now). It was: engine:hireMercs(offer, pawn), the game's own hire, for the lord { lord = n } of the look's list and the company { offer = i } now on offer. Without offer: the offers (place, cost, squads) and his purse. Reads back his silver, the hired companies and the offers" },
    { "look_limits", "READS ONLY (no go needed), a read new to this mod: the limit of militia squads on each lord's pawn (PawnCPP.maxNumOfMilitiaToSpawn, one whole number a pawn), the player first, then every other lord by name with his number in this list. Beside each: his regions, villages and people, his militia squads now (yours counted now; another lord's as the last heavy read of the step look saw them), and what this plugin holds or a step has open on his pawn. { families = true }: also the families of each lord's villages (the length of each village's list of families: proven on your own regions, new on another lord's) and how many squads his own AI would want of them" },
    { "limit_once", "(go) A WRITE NEVER MADE BY THIS MOD: ONE whole number on YOUR OWN pawn, pawn.maxNumOfMilitiaToSpawn = the number it holds plus one ({ to = n }: that number instead, 1 to 13), read back at once. What the game had is kept in the save's records. It stays until limit_undo, or until the plugin stops. Without go: what it holds and what would be written" },
    { "limit_undo", "(go) the number the game had goes back on your own pawn, only if the pawn still holds what limit_once wrote; if it holds another number, the game or another writer has set it since: nothing is written and the answer says what it holds. Without go: what it would do" },
    { "lord_limit_once", "(go) THE SAME WRITE ON A NEW TARGET, only after limit_once and limit_undo were watched (it refuses its write while MIL.PROVEN.player is false): ONE whole number on the pawn of ONE other lord { lord = n } (his number in the list of look_limits): the number it holds plus one, or { to = n }. Mind: until the undo his own AI may raise one more militia squad. Without go: what it holds and what would be written" },
    { "lord_limit_undo", "(go) the number the game had goes back on the pawn of the lord { lord = n }, only if it still holds what lord_limit_once wrote. Never refused for want of a switch. Without go: what it would do" },
    { "retry", "(go) let every rested part, a failed payment and a failed making of the button try again in this run; companies that would not leave and starving squads that would not go home may be tried again, and so may the day's reckoning and the taking of food (no game call)" },
}
-- the steps "bonus" and "malus": the source "step" on one man, applyOne, read back, restoreOne. All in one call.
local function stepStat(kind, args)
    if S.fight.on then return { ok = false, error = "not while a battle of yours is on: the applier is at work" } end
    local pl, sc = player(), squadComp()
    if not (pl and sc) then return { ok = false, error = "no game is running (the player's pawn or the squad component was not found)" } end
    local R, known = retinueSet()
    if not known then return { ok = false, error = "the core's list of retainers could not be read: no man can be told from a retainer" } end
    S.retinueKeys = R
    local frac
    if kind == "bonus" then frac = math.min(MOD_MAX, math.max(0.01, num(args.pct or 15) / 100))
    else frac = -math.min(-MOD_MIN, math.max(0.01, args.pct and num(args.pct) / 100 or pct("HOLD_BACK", 75, 0, 90))) end
    -- the squads to look for the man in
    local mine = addr(pl)
    local list = {}
    if kind == "bonus" then
        for _, id in ipairs((playerSquadIds(sc))) do
            pcall(function()
                if sc:IsValidSquad({ Value = id }) ~= true then return end
                local k = math.floor(num(sc:GetSquad({ Value = id }).squadType))
                if k == 1 or k == 2 then list[#list + 1] = { id = id } end
            end)
        end
    else
        local _, set = playerSquadIds(sc)
        for id, q in pairs((scanSquads(sc, set, mine))) do
            if not q.mine and q.type == 2 and q.cid >= 0 and q.owner then list[#list + 1] = { id = id, paths = q.paths, company = q.cid } end
        end
        table.sort(list, function(a, b) return a.id < b.id end)
    end
    local out = nil
    local function read3(u) local r = {}; for _, f in ipairs(STATS) do r[f] = num(u[f]) end; return r end
    local function same(a, b) for _, f in ipairs(STATS) do if math.abs(a[f] - b[f]) > 1e-4 * math.max(1, math.abs(b[f])) then return false end end return true end
    for _, s in ipairs(list) do
        if out then break end
        eachMan(sc, s.id, s.paths, function(u)
            if out then return end
            local key = u:GetFullName()
            if coreMan(key) or S.applied[key] or not isA(u, UNIT) then return end
            local r = { squad = s.id, company = s.company, pct = round(frac * 100, 1), unit = key }
            pcall(function() r.man = u.DisplayName:ToString() end)
            r.before = read3(u)
            out = r
            if args.go ~= true then r.ok = true; r.note = "add go = true to write, read back and put back"; return end
            note("step " .. kind .. ": writing att, def, block on " .. key .. " (" .. r.pct .. "%)")
            setMod(key, "step", { att = frac, def = frac, block = frac })
            local okw, ew = pcall(applyOne, u, key)
            local st = S.applied[key]
            r.written = st and { att = st.wrote.att, def = st.wrote.def, block = st.wrote.block } or nil
            r.readBack = read3(u)
            setMod(key, "step", nil)
            if st then pcall(restoreOne, u, st) end
            S.applied[key] = nil
            r.putBack = read3(u)
            r.writeError = (not okw) and tostring(ew) or nil
            r.ok = okw and r.written ~= nil and same(r.readBack, r.written) and same(r.putBack, r.before)
            note("step " .. kind .. ": " .. (r.ok and "written, read back and put back" or "the values read do not match: see the answer"))
        end)
    end
    if not out then
        return { ok = false, error = kind == "bonus" and "no living soldier of yours who is not a retainer was found in a rallied militia or hired squad"
            or "no living man of another lord's hired company was found" }
    end
    return out
end
-- (2026-12-13, the user: "take it back") THE PURSE RECOUNTED BY TODAY'S INCOME RULE. The mod's records only: no game
-- call here (the clamp then brings his silver down to the purse as it always does, where CLAMP_TREASURY is on).
-- A purse filled before land without a village stopped earning holds silver today's rule would never have given.
-- For each lord this file keeps a purse for: the book keeps sums, not months, so what came from income (his first
-- purse and all he earned) is counted again at today's income over the income all his regions gave at
-- INCOME_PER_REGION, the rule before. What he spent stays spent, silver the player gave him stays his. The purse
-- is what is left: never below 0, never above what it holds now. Without go it only says what it would do.
local function purseRecount(args, sv, L, cal)
    if setting("HONEST_COIN", true) == false then return { ok = false, error = "the setting HONEST_COIN is off: no purse is kept" } end
    local out = { ok = true, lords = {}, tookBack = 0 }
    for _, lord in ipairs(sv.order or {}) do
        local rec = L.lords[lord.key]
        if type(rec) == "table" and EQUAL.purseFor(lord.key) then
            local before = math.max(0, math.floor(num(setting("INCOME_PER_REGION", 60)) * num(lord.regions) + 0.5))
            local now = incomeOf(num(lord.regions), lord.peopled)
            local purse, spent, gifts = math.max(0, math.floor(num(rec.purse))), num(rec.spent), num(rec.gifts)
            local e = { lord = lord.key, regions = lord.regions, regionsWithAVillage = lord.peopled, incomeByTheEarlierRule = before,
                incomeNow = now, purse = purse, earned = num(rec.earned), spent = spent, givenByYou = gifts }
            if before <= 0 or now >= before then
                e.state = "nothing to take back: today's rule gives him no less than the earlier one"
            else
                local fromIncome = math.max(0, purse + spent - gifts)
                local left = math.floor(fromIncome * now / before + 0.5) - spent + gifts
                left = math.max(0, math.min(purse, left))
                e.purseAfter, e.takenBack = left, purse - left
                if e.takenBack <= 0 then
                    e.state = "nothing to take back: the purse holds no more than today's rule would have given"
                elseif args.go ~= true then
                    e.state = "would take back " .. e.takenBack .. " silver: the purse " .. purse .. " -> " .. left
                else
                    rec.purse = left
                    rec.earned = math.floor(num(rec.earned) * now / before + 0.5)
                    rec.takenBack = num(rec.takenBack) + e.takenBack
                    out.tookBack = out.tookBack + e.takenBack
                    e.state = "taken back: " .. e.takenBack .. " silver, the purse " .. purse .. " -> " .. left
                    logLine(L, cal and cal.day, lord.key .. ": purse " .. purse .. " -> " .. left .. " (recounted: " .. tostring(lord.peopled or 0) ..
                        " of " .. tostring(lord.regions) .. " regions with a village, " .. e.takenBack .. " taken back)")
                    note("the purse recounted: " .. lord.key .. " " .. purse .. " -> " .. left)
                end
            end
            out.lords[#out.lords + 1] = e
        end
    end
    if #out.lords == 0 then out.note = "this plugin keeps a purse for no lord in this game" end
    if args.go == true and out.tookBack > 0 then
        pcall(function() API.store.save() end)
        syncPurses()                                     -- (the status and the look's clamp go by the new purse at once)
    end
    if args.go ~= true then out.would = "with go = true: the purses above are set in the mod's records (no game call)" end
    return out
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step == "look" then return lookRead() end
    if step == "retry" then
        if args.go ~= true then return { ok = true, would = "forget what failed in this run", rested = S.rested, broken = S.broken, sendHomeRested = S.home.rested } end
        S.rested, S.fails, S.broken = {}, {}, {}
        S.clampFails = 0
        S.native.due, S.watchCheck = true, true          -- (the native service is asked again at the next look)
        S.home.rested, S.home.stuck, S.home.rebuild = nil, {}, true
        local Q = S.hunger.home
        Q.rested, Q.stuck, Q.due = nil, {}, true
        S.hunger.takeFails, S.hunger.takeError = 0, nil
        local W = S.btn
        W.failures, W.moves, W.tip, W.error = 0, 0, nil, nil
        S.error, S.namesTries = nil, 0
        S.militia.lost, S.militia.aside = {}, {}         -- (a pawn left to another writer may be tried again)
        return { ok = true }
    end
    if step == "button" then
        local W = S.btn
        local ov = btnOverlay(nil)
        if not ov then return { ok = false, error = "the region view was not found (MainUICPP_C." .. UI.OVERLAY_FIELD .. ")" } end
        if args.go ~= true then
            local have = lookup(W.path) ~= nil
            return { ok = true, viewUp = viewUp(ov), buttonMade = have,
                would = have and "no new button (one is made); AddChildToHorizontalBox only if it hangs nowhere"
                    or "WidgetBlueprintLibrary:Create(pc, menuButton_C, pc), then AddChildToHorizontalBox(button) on the second line under claimOptions_HB (or in claimOptions_HB itself where no VerticalBox stands above it)",
                secondLine = UI.SECOND_LINE, button = buttonOut(),
                note = "add go = true to do it" }
        end
        local before = W.made or 0
        local w, why = btnHang(ov, true)
        if not w then btnFail("button", why); return { ok = false, error = why, failures = W.failures } end
        W.again = nil
        return { ok = true, newlyMade = (W.made or 0) > before, made = W.made or 0, attached = W.attached or 0, viewUp = viewUp(ov), button = buttonOut() }
    end
    if step == "tip_once" or step == "tip_undo" then
        local W = S.btn
        local w = lookup(W.path)
        local b = w and part(w, "Button_35") or nil
        local words = W.tip
        if step == "tip_once" then
            if args.go ~= true then
                return { ok = true, proven = UI.PROVEN.tip_card, buttonMade = b ~= nil, shown = W.shown == true, words = words,
                    would = "WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc); HeaderTextBlock:SetText(\"Buy off his hired men\") and descr_RichTxt:SetText(the button's words); Button_35:SetToolTip(card) on the button",
                    note = "add go = true to do it; the region view must be open on another lord's region, with the button on show" }
            end
            if not (b and W.shown and words) then return { ok = false, error = "the button is not on show: open the map, click a region of another lord, and try again" } end
            note("step tip_once: about to hang a tooltip card on the Buy off his hired men button")
            local ok, how, whyNot = pcall(UI.tipOn, b, T("Buy off his hired men"), words, true)
            if not (ok and how == "card") then return { ok = false, error = ok and tostring(whyNot) or tostring(how) } end
            W.tipHow, W.tipCard, W.tipTrial = "card", UI.PROVEN.tip_card, true
            local out = { ok = true, did = "SetToolTip(card)", card = W.card and W.card.card, on = W.path, words = words }
            pcall(function() out.readBack = valid(b.ToolTipWidget) end)
            out.note = "rest the mouse on Buy off his hired men: does the game's tooltip card come up beside the cursor within a second, headed with the button's words, the account under it? Does it go when the mouse leaves, and does the button still take its click? tip_undo puts the plain text back. Only after a yes: UI.PROVEN.tip_card = true in the plugin's file"
            return out
        end
        if args.go ~= true then
            return { ok = true, cardOnTheButton = W.tipHow == "card", would = "Button_35:SetToolTipText(the button's words): the plain-text tooltip in the card's place", note = "add go = true to do it" }
        end
        W.card, W.tipTrial = nil, nil
        if not (b and words) then W.tipHow = nil; return { ok = true, note = "the button is not there: nothing to put back" } end
        local ok, e = pcall(function() b:SetToolTipText(FText(words)) end)
        W.tipHow = "text"
        return { ok = ok, error = (not ok) and tostring(e) or nil, did = "SetToolTipText(the button's words)", note = "rest the mouse on the button: no card may come up now" }
    end
    if step == "bonus" or step == "malus" then return stepStat(step, args) end
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cal = calendar()
    if not cal then return { ok = false, error = "the calendar could not be read" } end
    if MIL.STEPS[step] then return MIL.step(step, args, cal) end                -- (lever 5: one militia limit for every lord)
    if step == "traits" then return EQUAL.traitsStep(args, pl) end              -- (0.4.0: reads only)
    if step == "month_watch" then return EQUAL.watchStep(args, pl, cal) end      -- (0.4.0: reads only)
    if step == "field" then return EQUAL.fieldStep(args, pl, cal) end           -- (0.7.0: reads only)
    if step == "field_once" then return EQUAL.fieldOnceStep(args, pl, cal) end  -- (0.7.0: one battle ended, by hand)
    if step == "baron_price" then
        -- ONE WRITE NEVER MADE IN THE LIVE GAME (see "equal footing", 1). Without go: reads of the company table only.
        local out = { proven = EQUAL.PRICE_PROVEN, liveWrites = LIVE_WRITES, setting = setting("BARON_OWN_PRICE", false) == true, means = EQUAL.PRICE_MEANS }
        if args.back == true then
            out.writtenNow = EQUAL.wroteOut()
            if args.go ~= true then
                out.ok, out.would = true, "put the game's own cost back on every row this plugin wrote (only where the row still holds what was written)"
                return out
            end
            out.putBack = EQUAL.priceBack("the step baron_price", nil)
            out.stillWritten = EQUAL.wroteOut()
            out.rows = EQUAL.rowsOut(EQUAL.readRows())
            out.ok = #out.stillWritten == 0
            return out
        end
        if args.go ~= true then
            local R = EQUAL.readRows()
            out.rows, out.writtenNow = EQUAL.rowsOut(R), EQUAL.wroteOut()
            out.ok, out.error = R.ok, (not R.ok) and R.why or nil
            out.would = "with { row = 1 } or { row = 2 } and go = true: ONE write, the cost on that row (see each row's state); { back = true, go = true } puts it back"
            out.note = "the row is copied when the game hires it: the price counts for hires made after the write, and a table edit is gone when the game is closed. " .. EQUAL.PRICE_MEANS
            return out
        end
        if not LIVE_WRITES then return { ok = false, error = "LIVE_WRITES is false: nothing is written" } end
        local i = tonumber(args.row)
        if i ~= 1 and i ~= 2 then return { ok = false, error = "give { row = 1 } (hildebolts_army) or { row = 2 } (hildebolts_army_large): one row a request" } end
        local res = EQUAL.priceWrite(i, "step")
        res.rows, res.writtenNow = S.baron.rows, EQUAL.wroteOut()
        res.means = EQUAL.PRICE_MEANS
        if res.ok then
            res.note = "written and read back. It stays until { step = \"baron_price\", back = true, go = true } or until the plugin stops. " .. EQUAL.PRICE_MEANS .. ". To prove it: the baron's next own hire should carry this cost in the list of hired companies (the step look shows a company's price), and his silver should fall by it once"
        end
        return res
    end
    if step == "coming" then
        -- A READ NEVER MADE BY THIS MOD (see "equal footing", 2): the engine's list of challenges, entry by entry.
        if args.go ~= true then
            return { ok = true, proven = EQUAL.COMING_PROVEN, lastReading = S.coming or "none in this run",
                rows = EQUAL.rowsOut(EQUAL.readRows()),
                would = "read engine.challenges: its length, then of at most " .. EQUAL.MAX_CHALLENGES ..
                    " entries challengedPawn, challengedBy and the first region of inRegardsTo (each asked for its class first; kept as addresses, the region's own name), DaysLeft and status as numbers. No text inside an entry is read. Then one survey of the lords",
                note = "a list of records this mod has never read: add go = true to read it once, with the game saved first" }
        end
        local c, why = EQUAL.comingRead("step", nil)
        if not c then return { ok = false, error = why } end
        return { ok = true, coming = c }
    end
    if step == "month" then
        if setting("HONEST_COIN", true) == false then return { ok = false, error = "the setting HONEST_COIN is off: no purse is kept" } end
        local out, why = monthRun(cal.idx, 1, args.go == true, true)
        if not out then return { ok = false, error = why } end
        out.ok = true
        if args.go ~= true then out.note = "the month was not run (no purse earned or paid); add go = true to run it" else S.acct.last = out end
        return out
    end
    if step == "day" then
        local out, why = dayRun(cal.day, true, args.go == true)
        if not out then return { ok = false, error = why } end
        out.ok = true
        out.rules = rulesOut(S.hunger.rules)
        if args.go ~= true then
            out.note = "nothing was kept and nothing taken: this is what one day's reckoning would do now. Add go = true to run it (one day more than the calendar brings)"
        end
        return out
    end
    local sv = takeSurvey(pl, 0)
    local L = book()
    if step == "purse_recount" then return purseRecount(args, sv, L, cal) end   -- (2026-12-13: records only)
    if step == "raise" then return EQUAL.raiseStep(args, pl, cal, sv, L) end   -- (SHUT: EQUAL.RAISE_OPEN)
    if step == "dismiss_company" then return EQUAL.dismissStep(args, pl, cal, sv, L) end   -- (0.4.0: one call, by hand)
    if step == "take_food" then
        local sc = squadComp()
        if not sc then return { ok = false, error = "the squad component was not found" } end
        local lord = sv.order[math.max(1, int(args.lord or 1))]
        if not lord then return { ok = false, error = "no such lord: the look lists " .. #sv.order } end
        local plan = lordPlan(sc, sv, lord, squadsByLord(sv)[lord.addr], rules(), cal.day, true, true)
        if #plan.peopled == 0 then
            return { ok = false, lord = lord.key, error = "this lord holds no region with people: his army eats what his land gives (" .. plan.yield ..
                " food a day), and there are no stores to take from" }
        end
        local e = plan.peopled[math.max(1, int(args.region or 1))]
        if not e then return { ok = false, lord = lord.key, error = "no such region: this lord has " .. #plan.peopled .. " with people" } end
        local n = math.max(1, math.min(10, int(args.food or 1)))
        local first = {}
        for i = 1, math.min(3, #e.kinds) do first[i] = "item " .. e.kinds[i].item .. ": " .. e.kinds[i].n end
        local out = { lord = lord.key, region = e.name or e.path, people = e.people, foodThere = e.food, mostPlentiful = first, food = n,
            store = e.store or "none found", takeHisFood = TAKE_HIS_FOOD }
        if not e.store then
            out.ok, out.error = false, "no finished granary or storehouse of this lord's was found in that region: nothing can be taken there (its food is only reckoned)"
            return out
        end
        if e.food < n then
            out.ok, out.error = false, "the stores there hold " .. e.food .. " food, less than the " .. n .. " asked for: nothing was called"
            return out
        end
        out.call = "region:consumeGood(item " .. e.kinds[1].item .. ", " .. math.min(n, e.kinds[1].n) .. ", store, false, true, false)"
        if args.go ~= true then
            out.ok, out.would = true, out.call
            out.note = "a proven call on a NEW TARGET (another lord's region and store), never run: only with the player's word. Add go = true to call it"
            return out
        end
        local r, b = lookup(e.path), lookup(e.store)
        if not (r and isA(r, REGION) and b and isA(b, K.BUILDING)) then
            out.ok, out.error = false, "the region or the store was not found again by its path: nothing was called"
            return out
        end
        note("step take_food: " .. out.call .. " in " .. tostring(out.region) .. " of " .. lord.key .. " (store " .. tostring(e.store) .. ")")
        local took, threw = takeFood(r, b, n, e.kinds)
        local _, after = foodIn(r)
        out.taken, out.foodAfter, out.error = took, after, threw
        out.byItem = {}
        for _, f in ipairs(e.kinds) do
            if f.took then out.byItem[#out.byItem + 1] = "item " .. f.item .. ": " .. f.took end
        end
        out.ok = threw == nil and took >= n
        note("step take_food: " .. (threw and ("the call failed: " .. threw) or ("taken " .. took .. " of " .. n .. "; food there " .. e.food .. " -> " .. after)))
        return out
    end
    if step == "hire" then
        -- A NEW KIND (2026-12-13, never run here): engine:hireMercs(offer, pawn), the game's own hire, for ANOTHER
        -- lord: it should make the company's squads for him, charge his silver and take the offer away. Read in the
        -- Manor Lords Co-op mod's code, which calls it for a player's pawn (knowledge/techniques/creating-soldiers.md).
        -- The fair rule it would serve: a lord hires only what his purse can pay, at the price the player would pay.
        -- The offer's Name (a string inside a list entry) is not read: an offer is known by its place and its cost.
        local lord = sv.order[math.max(1, int(args.lord or 1))]
        if not lord then return { ok = false, error = "no such lord: the look lists " .. #sv.order } end
        local okE, eng = pcall(FindFirstOf, "RTSMultiEngineCPP")
        if not (okE and valid(eng)) then return { ok = false, error = "the engine was not found" } end
        local offers = {}
        pcall(function()
            local arr = eng.availableMercs
            for i = 1, #arr do
                local e = { offer = i }
                pcall(function() local c = arr[i]; e.cost = int(c.cost); e.squads = #c.units; e.arrivesInDays = int(c.arrivesIn) end)
                offers[i] = e
            end
        end)
        local rec = L.lords[lord.key]
        local purse = type(rec) == "table" and math.floor(num(rec.purse)) or nil
        local out = { lord = lord.key, silverNow = lord.silver, purse = purse, companiesNow = #lord.companies, offers = offers }
        if #offers == 0 then out.ok, out.error = false, "no company is on offer now"; return out end
        local i = int(args.offer or 0)
        if i < 1 then
            out.ok, out.note = true, "choose one with { offer = i }; without go = true nothing is called"
            return out
        end
        local o = offers[i]
        if not (o and o.cost) then out.ok, out.error = false, "no such offer, or its cost could not be read"; return out end
        out.offer, out.cost = i, o.cost
        out.call = "engine:hireMercs(availableMercs[" .. i .. "], the pawn of " .. lord.key .. ")"
        if purse and o.cost > purse then
            out.purseNote = "his purse (" .. purse .. ") does not cover the cost (" .. o.cost .. "): by the fair rule he could not hire this company"
        end
        if args.go ~= true then
            out.ok, out.would = true, out.call
            out.note = "THE GO IS SHUT: on 2026-12-13 this call hung the game (see the comment in the code)"
            return out
        end
        -- MEASURED 2026-12-13 08:12:25, saveGame_8 day 1547: engine:hireMercs(availableMercs[1], pawn) for Hildebolt von
        -- Berenreute (an AI lord with 5 regions and no people in any of them; offer 1: cost 45, 2 squads) NEVER RETURNED.
        -- The game stopped answering at once and one processor core ran at full load (30.7 s of processor time in 30 s,
        -- memory steady) until the game was closed. NEVER call hireMercs for a lord who holds no region with people.
        -- Whether it works for a lord with a village of his own is not known, and one hang is enough: the go stays
        -- shut until somebody finds out, in another mod's code or in the game's, what the call needs.
        do
            out.ok, out.error = false, "shut: on 2026-12-13 this call for a lord without a village hung the game and it had to be closed; nothing was called"
            return out
        end
        if S.fight.on then out.ok, out.error = false, "not while a battle of yours is on"; return out end
        local p = lookup(lord.path)
        if not (p and isA(p, PAWN) and addr(p) == lord.addr) then
            out.ok, out.error = false, "the lord's pawn was not found again by its path: nothing was called"
            return out
        end
        local _, hiredBefore = readHired()
        note("step hire: " .. out.call .. " (cost " .. o.cost .. ", his silver " .. tostring(lord.silver) .. ")")
        local ok, e = pcall(function()
            local arr = eng.availableMercs
            if #arr ~= #offers then error("the offer changed since it was read") end
            eng:hireMercs(arr[i], p)
        end)
        out.error = (not ok) and tostring(e) or nil
        local offersAfter = nil
        pcall(function() offersAfter = #eng.availableMercs end)
        local _, hiredAfter = readHired()
        out.offersBefore, out.offersAfter = #offers, offersAfter
        out.hiredBefore, out.hiredAfter = hiredBefore, hiredAfter
        out.silverAfter = silverOf(p)
        out.ok = ok and hiredAfter > hiredBefore
        S.hireCheck = true
        note("step hire: " .. (ok and ("returned; hired companies " .. tostring(hiredBefore) .. " -> " .. tostring(hiredAfter) .. ", his silver " ..
            tostring(lord.silver) .. " -> " .. tostring(out.silverAfter) .. ", offers " .. #offers .. " -> " .. tostring(offersAfter))
            or ("the call failed: " .. tostring(e))))
        out.note = "look again in a minute: the company should show under this lord in the step look"
        return out
    end
    if step == "own_home" then
        local sc = squadComp()
        if not sc then return { ok = false, error = "the squad component was not found" } end
        local id = tonumber(args.squad)
        if not id then
            local list = {}
            for sid, s in pairs(sv.squadList) do
                if not s.mine and (s.type == 1 or s.type == 3) and s.owner and sv.lords[s.owner] then
                    local now = squadToday(sc, sid, nil, nil)
                    if now then
                        list[#list + 1] = { squad = sid, lord = sv.lords[s.owner].key, kind = K.KIND[now.type], calledToArms = now.called,
                            rallyingStatus = now.status, menInItsList = now.len }
                    end
                end
            end
            table.sort(list, function(a, b) return a.squad < b.squad end)
            return { ok = false, error = "give { squad = id }: a militia or retinue squad of another lord that is called to arms", ownSquadsOfOtherLords = list }
        end
        id = math.floor(id)
        local q = squadToday(sc, id, nil, nil)
        if not q then return { ok = false, error = "there is no squad of militia, hired men or retinue with the number " .. id } end
        local lord = q.owner and sv.lords[q.owner] or nil
        if not lord then return { ok = false, error = "squad " .. id .. " does not belong to another lord" } end
        if q.type == 2 then return { ok = false, error = "squad " .. id .. " is a hired squad: that is the step send_home" } end
        local via = (args.via == "pawn" or args.via == "skill") and args.via or OWN_HOME_VIA
        local rec = L.hunger.squads["s" .. id]
        local out = { squad = id, lord = lord.key, kind = K.KIND[q.type], via = via, before = ownFlags(sc, id),
            hungryDaysOnRecord = (type(rec) == "table" and rec.mark == q.mark) and int(rec.hungry) or 0,
            battleOn = S.fight.on == true or battleOn() == true }
        -- (the via "skill": our fourth argument is FALSE, as proven on the player's own squads. The Co-op mod's author
        -- dismisses with SetSkillActive(handle, 0, true, TRUE) and notes that false lets the game apply its own "is
        -- this allowed" test first. Which one another lord's squad needs is not known and is NOT changed here without a
        -- watched test: the live look "disband skill, fourth argument". See the notes above gameSendHome.)
        out.call = via == "pawn" and ("lord:disbandSquad({ Value = " .. id .. " })") or ("SquadComponent:SetSkillActive({ Value = " .. id .. " }, 0 (Disband), true, false)")
        local no = nil
        if not q.called then no = "it is not called to arms (rallyingStatus " .. tostring(q.status) .. ")"
        elseif q.engaged or q.control == FLEEING then no = "it is engaged or fleeing"
        elseif out.battleOn then no = "a battle of yours is on" end
        if no then
            out.ok, out.error = false, "not now: " .. no
            return out
        end
        if args.go ~= true then
            out.ok, out.would = true, out.call
            out.note = "a proven call on a NEW TARGET (another lord's own squad), never run: only with the player's word. Add go = true to call it"
            return out
        end
        local p = lordPawn(addr(pl), lord.addr)
        local ok, what = gameSendHome(sc, p, id, via, { company = q.cid, lord = lord.key, men = q.len })
        out.ok, out.result = ok == true, what
        out.rightAfter = ownFlags(sc, id)
        out.note = "run { step = \"own_home\" } without a squad after 5 to 10 seconds: is the squad still listed, is it still called to arms (rallyingStatus 0 = stood down), and are its men back in assignedRecruits? A squad that is gone altogether is NOT a pass"
        return out
    end
    if step == "clamp" then
        local lord = sv.order[math.max(1, int(args.lord or 1))]
        if not lord then return { ok = false, error = "no such lord: the look lists " .. #sv.order } end
        local rec = L.lords[lord.key]
        if not EQUAL.purseFor(lord.key) then
            return { ok = false, lord = lord.key, error = lord.baron and "the game itself charges the baron now (the native service): this plugin's purse stands aside and his silver is not clamped"
                or "this plugin keeps no purse for a village lord since 0.4.0, and never brings his silver down: " .. EQUAL.VILLAGE_SAYS }
        end
        if type(rec) ~= "table" then return { ok = false, error = "this lord has no purse yet (is HONEST_COIN on?)" } end
        local p = lordPawn(addr(pl), lord.addr)
        if not p then return { ok = false, error = "the lord's pawn was not found" } end
        local w = clampLord(p, rec.purse, args.go == true)
        if w.done then
            rec.clamped = num(rec.clamped) + w.by
            logLine(L, cal.day, lord.key .. ": silver " .. w.silverBefore .. " brought down to his purse " .. w.purse .. " (by " .. w.by .. ", the step)")
            API.store.save()
            for _, e in ipairs(S.lordSeen or {}) do
                if e.key == lord.key then e.silver, e.clamps, e.clamped = w.silverAfter, e.clamps + 1, e.clamped + w.by end
            end
        end
        return { ok = w.error == nil, lord = lord.key, result = w, note = (args.go ~= true and w.by > 0) and "add go = true to call it" or nil }
    end
    if step == "buy" then
        local oa = nil
        if args.lord then
            local lord = sv.order[math.max(1, int(args.lord))]
            oa = lord and lord.addr or nil
        else
            local ov = btnOverlay(nil)
            local region = ov and viewUp(ov) and viewRegion(ov) or nil
            if region then local who, a = ownerOf(region, pl); if who == "lord" then oa = a end end
        end
        if not oa then return { ok = false, error = "no lord: open the region view on a region of another lord, or give { lord = n } of the look's list" } end
        local acc = account(pl, oa, ROSTER_S)
        if acc.problem then return { ok = false, error = acc.problem } end
        local ok, what = buy(pl, acc, args.go == true)
        return { ok = ok == true, result = what, note = (ok and args.go ~= true) and "add go = true to do it" or nil }
    end
    if step == "send_home" then
        local cid = tonumber(args.company)
        if not cid then return { ok = false, error = "give { company = id }: the id of an unpaid company in the look's list" } end
        cid = math.floor(cid)
        local via = (args.via == "pawn" or args.via == "component") and args.via or SEND_HOME_VIA
        local lord, comp = nil, nil
        for _, l in ipairs(sv.order) do
            for _, c in ipairs(l.companies) do if c.id == cid then lord, comp = l, c end end
        end
        if not comp then return { ok = false, error = "no other lord has a hired company with the id " .. cid } end
        local st = stateOf(L, cid, lord.key, cal.day)
        if not st.out then return { ok = false, error = "company " .. cid .. " of " .. lord.key .. " is not unpaid: only an unpaid company is sent home by this step" } end
        local sc = squadComp()
        if not sc then return { ok = false, error = "the squad component was not found" } end
        local standing, busy, men = companyStanding(sc, cid, lord.addr, comp.squads)
        if #standing == 0 then return { ok = false, error = "no squad of that company stands (as that lord's) now" } end
        local out = { lord = lord.key, company = cid, state = stateWords(st), squads = standing, men = men, engagedOrFleeing = busy, via = via,
            squad = standing[1], battleOn = S.fight.on == true or battleOn() == true }
        if busy or out.battleOn then
            out.ok, out.error = false, "not now: a squad of the company is engaged or fleeing, or a battle of yours is on"
            return out
        end
        if args.go ~= true then
            out.ok = true
            out.would = via == "pawn" and ("lord:disbandSquad({ Value = " .. standing[1] .. " })") or ("SquadComponent:RequestDisbandSquad({ Value = " .. standing[1] .. " })")
            out.note = "only with the player's word. Add go = true to call it"
            return out
        end
        local p = lordPawn(addr(pl), lord.addr)
        local ok, what = gameSendHome(sc, p, standing[1], via, { company = cid, lord = lord.key, men = men })
        out.ok, out.result = ok == true, what
        out.squadsStillThereRightAfter = (companyStanding(sc, cid, lord.addr, comp.squads))
        out.note = "run { step = \"look\" } after a few seconds: is the company still in the lord's list, with how many men? And look at the player's silver and log"
        S.survey = nil
        return out
    end
    return { ok = false, error = "no step " .. tostring(step) }
end
-- fair_fight.credit(lordName, silver): for a plugin that pays a lord silver (a gift in diplomacy): the silver is
-- counted into his honest purse, so that the clamp leaves it with him. Returns true when it was counted.
local function credit(lordName, amount)
    amount = math.floor(num(amount))
    if not API or type(lordName) ~= "string" or amount <= 0 or amount > 100000 then return false end
    local L = book()
    local rec = L.lords[lordName]
    if type(rec) ~= "table" then return false end
    -- (0.4.0: a lord this file keeps no purse for has nothing to count it into, and nothing clamps him: not counted)
    if not EQUAL.purseFor(lordName) then return false end
    rec.purse, rec.gifts = num(rec.purse) + amount, num(rec.gifts) + amount
    local cal = calendar()
    logLine(L, cal and cal.day or nil, lordName .. ": " .. amount .. " silver from you counted into his purse")
    API.store.save()
    syncPurses()
    return true
end

-- For the test kit (tools/testkit), which runs this file without the game: the food rules as plain functions.
-- Nothing in the game reads this, and it is only set where the kit says it is running.
if Bridge.TESTKIT then S.test = { rules = rules, ration = ration, hungerWord = hungerWord, lordEat = lordEat, book = book, K = K, EQUAL = EQUAL, tick = tick,
    gameSendHome = gameSendHome, MIL = MIL } end

return {
    name = "fair_fight",
    title = "A fair fight",
    version = "0.7.0",
    api = "1",
    about = "A fairer war. Your men fight harder when outnumbered, other lords' armies need food as yours do, and you can pay a lord's hired men to hold back. The baron, the one lord the game lets off paying for his army, pays on this mod's own books, and in the game itself if you switch that on. Village lords are left alone here: the game already makes them pay. One thing it cannot stop: the army the game itself hires for the baron when he stands in a challenge comes whatever is in his purse.",
    author = "Domesday",

    -- (0.4.0) what this plugin would like of the framework's native service: the baron's four numbers, from
    -- native\data\baron_26185246.lua (EQUAL.nativeDecl). nil when that file is not there: nothing is declared then.
    native = EQUAL.nativeDecl(),

    -- (0.4.0: every setting has its label here. The rows of the game's Settings screen for this plugin come from the
    -- platform's hand-written list, Scripts\domesday_settingsmenu.lua, which still carries the labels of 0.3.0 and
    -- none of the five settings under "The baron pays for his army": that list wants the labels below.)
    settings = {
        OUTNUMBERED = { type = "bool", default = true, label = "Your men fight harder when outnumbered", text = "When a battle of yours begins against more men than you have in it, every soldier of yours in it gets more attack, defence and block until it ends: nothing below 3 men to your 2, then 15% at 2 to 1, 30% at 3 to 1. The game's own rule for the outnumbered side is not changed by this: outnumbered squads lose heart and break sooner. Off: no such help." },
        OUTNUMBERED_MAX = { type = "number", default = 40, min = 0, max = 100, label = "Most that being outnumbered adds (percent)", text = "The most that being outnumbered adds to your soldiers' attack, defence and block, in percent." },
        BUY_OFF = { type = "bool", default = true, label = "A \"Buy off his hired men\" button on the map", text = "Show the Buy off his hired men button on the region panel on the map, on a region of another lord. It pays one of his hired companies to hold back in battle against you. Off: no such button; a company already bought stays bought until its days run out." },
        PRICE_FACTOR = { type = "number", default = 1.0, min = 0.25, max = 5, label = "Price of buying a company off (times its monthly hire)", text = "The price of buying a company off: its own hire for a month, in silver, times this number." },
        INFLUENCE_PER_SILVER = { type = "number", default = 3, min = 0, max = 20, label = "Influence taken instead, for each silver of the price", text = "When your treasury cannot cover that price, it is taken in Influence instead: this many Influence for each silver. 0: silver only." },
        BOUGHT_DAYS = { type = "number", default = 30, min = 5, max = 120, label = "Days a bought company holds back", text = "Game days a bought company holds back." },
        HOLD_BACK = { type = "number", default = 75, min = 0, max = 90, label = "How much a bought company holds back (percent)", text = "How much a bought company holds back in battle against you: this many percent off its men's attack, defence and block." },
        HONEST_COIN = { type = "bool", default = true, label = "The baron pays his companies from coin he earned", text = "The baron is the one lord the game lets off: he pays 1 silver a month for any hired company and is given silver each month. So he has a purse on this mod's books: every month he earns silver for each region he holds, and he pays his hired companies from it, the strongest first, what you would pay for them. A company he cannot pay is unpaid. That goes for the baron's own army too, which the game hires for him in a challenge: it is on this purse's books at the cost the game's list gives it, 90 silver a month for five or seven squads, where 90 buys you three (or at your own price, with the setting for his own army on). The game itself takes that cost from him once, at the hire, and 1 silver a month after that. Village lords have no purse here: the game already makes them pay each company its cost every month, and a company they cannot pay leaves them. Off: no purse is kept and no company counts as unpaid." },
        INCOME_AS_YOURS = { type = "bool", default = true, since = "0.6.0", label = "The baron earns what you earn", text = "Each month the baron earns on this mod's books what the game shows as your own Treasury income (the number beside your coins), but never less than the least set below. Off: he earns by the regions he holds, with the two numbers below that." },
        INCOME_FLOOR = { type = "number", default = 150, min = 0, max = 600, since = "0.6.0", label = "The least the baron earns a month (silver)", text = "The least the baron earns a month while he earns what you earn. 150 pays the one army of five squads the game hires him for a battle over a region, at the price you would pay. At 0 a baron facing a player without income can keep no army: the game then gives him a challenged region when nobody stands on the battlefield." },
        INCOME_PER_REGION = { type = "number", default = 60, min = 0, max = 300, label = "Silver the baron earns a month for each region with a village", text = "Silver the baron earns a month on this mod's books for each region of his that has people." },
        -- (2026-12-13, the user: none. Before, every region earned INCOME_PER_REGION, and a baron with five empty regions earned 300 a month.)
        INCOME_PER_EMPTY_REGION = { type = "number", default = 0, min = 0, max = 300, since = "0.5.0", label = "Silver the baron earns a month for each region without a village", text = "Silver the baron earns a month on this mod's books for each region of his that has no people. At 0 land without a village earns him nothing, as it earns you nothing." },
        PRICE_PER_MAN = { type = "number", default = 3, min = 0, max = 20, label = "A company's hire where the game gives none (silver a man)", text = "Where the game gives no price for a hired company of another lord, it counts as this much silver a month for each of its living men: on the baron's books, and as the price of buying it off." },
        CLAMP_TREASURY = { type = "bool", default = true, label = "The baron's silver never exceeds what he earned", text = "The baron's silver in the game is brought down to the coin he earned on this mod's books whenever he has more than that, so that he hires the companies on offer only with coin he earned. It cannot stop the baron's own army: when he stands in a challenge the game hires that for him without asking what is in his purse. A village lord's silver is never touched: it is his own income, and the game already makes him pay. Off: the baron's silver is left alone." },
        -- (0.3.0. OFF and hidden: its write has never been made in the live game. On, it still changes nothing until
        -- EQUAL.PRICE_PROVEN is true; the step "baron_price" makes the one write by hand. Its row in the game's Settings
        -- screen is in the platform's hand-written list, Scripts\domesday_settingsmenu.lua: add it there when it is proven.)
        -- (2026-12-13: label and text say what the write can do, by the reading of the game's code. The old ones
        -- promised "150 or 210 silver a month": the wish is on the list of wishes, it needs the framework's native service.)
        -- (2026-12-13: the write passed its watched step, so the row is shown. Default off until a hire was seen
        -- charged the new cost.)
        BARON_OWN_PRICE = { type = "bool", default = false, since = "0.3.0", label = "The baron's own army: its hire costs what yours would",
            text = "The army the game hires for the baron when he stands in a challenge gets the price yours would have: for each of its squads what one squad of a hired company costs you, 150 or 210 silver where the game's list says 90. By the game's own code the row's cost is charged once at the hire; monthly he pays 1. So this raises that one charge and not what he pays each month. It counts for armies hired after it is switched on. Off: the game's own price." },
        FEED_HIS_ARMY = { type = "bool", default = true, label = "Other lords' armies need food", text = "Other lords' armies eat by your rules. Every squad of another lord that is called to arms, and every squad of a company he hired, needs food each day: as much as a squad of yours of that size, by the Provisions settings (without Provisions: one food for every 20 men). The food is in the stores of his villages; a region of his without a village gives a little each day. His own men eat first, then his hired companies, the dearest last. A squad that goes without fights worse, after as many hungry days in a row as a squad of yours (without Provisions: after 2). A hired squad that starves goes home, as yours go home; his own militia and retinue only fight worse. Off: other lords' armies need no food." },
        FOOD_PER_EMPTY_REGION = { type = "number", default = 2, min = 0, max = 20, label = "Food a day from a region without a village", text = "Food a day that each region without a village gives the army of the lord who holds it; what is not eaten that day is gone. This is the one number here that the mod made up: every other number of the food rule is your own. At 20 men to one food, 2 food a day feed 40 men." },
        UNPAID_HOLD_BACK = { type = "number", default = 75, min = 0, max = 90, label = "How much a company the baron cannot pay holds back (percent)", text = "How much a company the baron cannot pay holds back in battle against you: this many percent off its men's attack, defence and block. It holds back until it has left him." },
        SEND_HOME_UNPAID = { type = "bool", default = true, label = "A company the baron cannot pay leaves him", text = "A company the baron cannot pay from the coin he earned leaves his service, one squad after another; until the last has gone it holds back. A village lord's company is never sent away by this mod: the game does that itself when he cannot pay. Off: an unpaid company stays and holds back." },
        -- (0.7.0, 2026-12-14) LEVER 6: the side that holds the field wins a battle for a region. Hidden while
        -- EQUAL.FIELD_PROVEN is false (the count is then only kept and logged). Their rows in the game's Settings
        -- screen are in the platform's hand-written list, Scripts\domesday_settingsmenu.lua: that list wants them.
        FIELD_RULE = { type = "bool", default = true, hide = not EQUAL.FIELD_PROVEN, since = "0.7.0", label = "A battle for a region goes to the side that holds the field",
            text = "In a battle for a region the game itself only looks at a small circle round the battlefield, and when the days run out with nobody in that circle the challenger gets the region, even if he never came or his army was beaten somewhere else. With this on, the battle goes to the side that holds the field. What counts are living men of squads that stand in the contested region, are called to arms or hired, and are not fleeing. The side that alone has such men there, for the days set below in a row, wins, once the other side has had its days to come, or at once if the other side's men were there and are gone. A day with fighting in the region is not counted. It is the same for you and for the other lords: a lord who holds the field alone against you wins too. It never takes your last region from you. No message is shown beyond the game's own. Off: the game's own rule." },
        FIELD_HOLD_DAYS = { type = "number", default = 5, min = 1, max = 30, step = 1, hide = not EQUAL.FIELD_PROVEN, since = "0.7.0", label = "Days a side must hold the field alone",
            text = "Game days in a row that one side must be the only one with men in the contested region before the battle goes to it. A day on which both sides, or neither, have men there starts the count anew." },
        FIELD_GRACE_DAYS = { type = "number", default = 20, min = 0, max = 60, step = 1, hide = not EQUAL.FIELD_PROVEN, since = "0.7.0", label = "Days the other side has to come",
            text = "Game days, from the day this mod first saw the battle, that a side which has not shown up yet has to bring men to the region; before they have passed nobody wins by holding the field alone. The army the game hires for the baron lands about 10 days after he hires it. A side whose men were in the region and are gone gets no such days. 0: no waiting." },
        -- (2026-12-13) LEVER 5, HIDDEN until its three switches are true (MIL.PROVEN: nothing of it has run in the
        -- game). At the default, the game's own number, nothing is read or written. Its row in the game's Settings
        -- screen is in the platform's hand-written list, Scripts\domesday_settingsmenu.lua: add it there when it is
        -- proven ({ key = "MILITIA_SQUADS", label = "Militia squads a lord may raise", min = 3, max = 12, step = 1 }).
        -- (default, min and max are MIL.GAME_OWN, MIL.MIN and MIL.MAX written out: a desk test holds them together)
        MILITIA_SQUADS = { type = "number", default = 6, min = 3, max = 12, step = 1, hide = not MIL.ready(), since = "0.5.0",
            label = "Militia squads a lord may raise",
            text = "The most militia squads any lord may raise, the same number for you and for every other lord; 6 is the game's own, and every squad still needs men from the village, weapons and, when called to arms, food." },
        -- (0.4.0) THE NATIVE PATH, off by default. Asked of the framework's native service (api.native) only when that
        -- service says it is available; EQUAL.nativeTick. The four numbers are the game's own, inside its program:
        -- native\data\baron_26185246.lua. Left at the game's own value a number is not asked for at all.
        BARON_PAYS = { type = "bool", default = false, group = "The baron pays for his army", order = 20, since = "0.4.0", label = "The baron pays for his army",
            text = "Changes the game's own numbers for the baron through the mod's native helper: what he pays each month for a hired company, and the silver the game gives him each month. It needs the native helper switched on and running (Settings, Native helper); without it nothing is changed and this mod's own book for the baron stands in. While it is at work the game itself takes the monthly sum from the baron's silver, and this mod's own purse for him rests. In plain words: that monthly gift of 10 to 50 silver is his only income, so with the real cost of 90 a month he cannot keep an army for long, and a company he cannot pay breaks at its pay day, 30 days after he hired it. It cannot stop the army the game hires for him when he stands in a challenge: that comes whatever he has, and may come again after 60 days. Everything is put back when this is switched off or the mod stops. Off: the game's own numbers." },
        BARON_MONTHLY_PAY = { type = "number", default = 90, min = 1, max = 255, step = 1, unit = "silver", group = "The baron pays for his army", order = 21, since = "0.4.0",
            label = "Silver the baron pays a month for each company",
            text = "What the game takes from the baron each month for each hired company: one sum for every company, dear or cheap. The game's own number is 1. 90 is what his own army costs in the game's list of companies; if another mod has changed that cost and this stands at 90, the changed cost is used. At most 255." },
        BARON_STIPEND_LOW = { type = "number", default = 10, min = 0, max = 255, step = 1, unit = "silver", group = "The baron pays for his army", order = 22, since = "0.4.0",
            label = "Silver the baron is given a month (lowest AI aggressiveness)",
            text = "The silver the game gives the baron at each month's start in a game set up with the lowest of the three AI aggressiveness choices. The game's own number is 10. 0: nothing. This gift is his only income." },
        BARON_STIPEND_MID = { type = "number", default = 30, min = 0, max = 255, step = 1, unit = "silver", group = "The baron pays for his army", order = 23, since = "0.4.0",
            label = "Silver the baron is given a month (middle AI aggressiveness)",
            text = "The same for the middle AI aggressiveness choice. The game's own number is 30. 0: nothing." },
        BARON_STIPEND_HIGH = { type = "number", default = 50, min = 0, max = 128, step = 1, unit = "silver", group = "The baron pays for his army", order = 24, since = "0.4.0",
            label = "Silver the baron is given a month (highest AI aggressiveness)",
            text = "The same for the highest AI aggressiveness choice. The game's own number is 50. 0: nothing. At most 128: the place in the game's program holds no larger number." },
    },

    start = function(api)
        API = api
        -- whatever an earlier run left on soldiers (a stop that could not finish) comes off first
        pcall(restoreAll)
        S.fight, S.busBattle = { on = false }, false
        S.fails, S.rested, S.broken, S.clampFails = {}, {}, {}, 0
        S.survey, S.lordSeen, S.hiredSeen, S.hireCheck, S.fedMonth = nil, nil, nil, false, nil
        S.acct.check = true
        S.baron.due, S.baron.state, S.coming = true, nil, nil     -- (the baron's own army: looked at once at the first look in a game)
        S.field = { last = S.field and S.field.last or nil }      -- (the field: counted anew at the next day; the count itself is in the store)
        -- (0.4.0) who the baron is is read anew; the native service is asked at the first look (what an earlier run
        -- still holds, S.native.held, is kept so that it is put back or kept as the settings now say); the month
        -- watch is looked at once
        S.barons, S.watchCheck = nil, true
        S.native.due, S.native.state, S.native.service, S.native.answers = true, nil, nil, {}
        MIL.fresh()                                      -- (lever 5: the list of pawns is made anew; the records are in the store)
        pcall(function() S.claimsSeen = Bridge.G.claims and Bridge.G.claims.lastResult or nil end)
        local H = S.home
        H.queue, H.stuck, H.rested, H.rebuild, H.state = {}, {}, nil, true, nil
        -- the armies' food: the rules are asked anew, the men counted anew; the hunger itself is in the store
        local G = S.hunger
        G.rules, G.lords, G.count, G.stores, G.lastDay, G.takeFails, G.takeError = nil, {}, {}, {}, nil, 0, nil
        G.rev = (G.rev or 0) + 1
        G.home.queue, G.home.stuck, G.home.rested, G.home.due, G.home.state = {}, {}, nil, true, nil
        -- the button: what is remembered of the game's widgets (ovPath, path) stays, so that a restart never makes a
        -- second button; what the last run saw and counted against it goes
        local W = S.btn
        W.off, W.open, W.region, W.confirm, W.shown, W.ready, W.pressed, W.again = nil, false, nil, false, false, false, nil, nil
        W.failures, W.moves, W.tip, W.error = 0, 0, nil, nil
        W.tipHow, W.tipCard, W.tipTrial, W.onLine, W.lineWhy, W.rowDown = nil, nil, nil, nil, nil, nil
        if type(Bridge.G[UI.LINE_KEY]) == "table" then Bridge.G[UI.LINE_KEY].broken = nil end   -- (the second line may be tried again)
        Bridge.soldierMod = soldierMod
        api.every(3, tick, "tick")
        -- the bus: only flags are set here; the look does the work
        api.on("battle.begun", function() S.busBattle = true end)
        api.on("battle.ended", function() S.busBattle = false end)
        api.on("month.begin", function() S.acct.check = true; S.baron.due = true end)
        api.on("day.begin", onDay)                       -- (the one handler that works itself: the armies' food for the day)
        api.on("day.jump", function() S.acct.check = true; S.baron.due = true; S.watchCheck = true end)
        api.on("game.loaded", function() S.acct.check = true; S.busBattle = false; S.baron.due = true; S.watchCheck = true end)
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        api.provide("fair_fight.credit", credit)
        local Dm = Bridge.Domesday
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, frame); S.frame, S.frameOn = "watching", true
        else S.frame, S.frameOn = "no frame service: clicks on the button cannot be seen", false end
    end,

    -- switched off, a setting changed, or the file changed: every bonus and malus comes off the soldiers, the one
    -- applier is no longer offered, and the button goes out of sight (the next start's look shows it again)
    stop = function(api)
        pcall(restoreAll)
        pcall(EQUAL.priceBack, "the plugin stopped", nil)   -- (every cost this file wrote on the company table goes back: the look's and a step's)
        -- (0.4.0) every number asked of the native service goes back through the service (undo, by name). The loader
        -- lets go of this plugin's uses after this function as well; this is the plugin's own doing, and on record
        pcall(EQUAL.nativeBack, api and api.native or nil, "the plugin stopped")
        -- (lever 5) every militia limit this file wrote goes back, the setting's and a step's (nothing while none was written)
        pcall(MIL.backAll, "the plugin stopped")
        Bridge.soldierMod = nil
        S.fight = { on = false }
        pcall(btnHide)
        S.btn.off = nil
        if API == api then API = nil end
    end,

    -- a save was loaded: the store holds that save's purses and buy-offs now. The old game's soldiers are gone
    -- (whatever of them is still found gets the game's values back); the lords are read afresh.
    reloaded = function(api)
        pcall(restoreAll)
        S.mods, S.applied, S.retainers, S.retinueKeys = {}, {}, {}, nil
        S.fight, S.busBattle = { on = false }, false
        S.survey, S.lordSeen, S.hiredSeen, S.hireCheck, S.fedMonth = nil, nil, nil, false, nil
        S.broken = {}
        S.acct.check = true
        S.baron.due, S.coming = true, nil                -- (the table is the game run's, not the save's: looked at again; the challenges are another game's)
        S.field = {}                                     -- (that save's battles and its count, which is in the store now)
        S.barons, S.watchCheck = nil, true               -- (0.4.0: that save's lords, and that save's month watch)
        MIL.fresh()                                      -- (lever 5: that save's pawns are new objects; its records are in the store now)
        pcall(function() S.claimsSeen = Bridge.G.claims and Bridge.G.claims.lastResult or nil end)
        local H = S.home
        H.queue, H.stuck, H.rebuild = {}, {}, true
        -- the armies' food: that save's hunger records are in the store now; what this run counted is another game's
        local G = S.hunger
        G.lords, G.count, G.stores, G.lastDay = {}, {}, {}, nil
        G.rev = (G.rev or 0) + 1
        G.home.queue, G.home.stuck, G.home.due = {}, {}, true
        local W = S.btn
        W.region, W.pressed, W.tip, W.again, W.lord = nil, nil, nil, nil, nil
    end,
}
