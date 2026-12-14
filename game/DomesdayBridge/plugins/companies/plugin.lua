-- The travelling companies: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_companies.lua,
-- moved here unchanged but for its registrations, which are in start() at the end; the visible camp is camp.lua beside it).
-- Travelling companies: the mercenary bands as visitors with a memory, camp followers and a market.
--
-- What the game has (read live, 0.8.117, 2026-11-30):
--   * DT_MercenaryCompanies (row struct /Script/ManorLords.MercenaryCompany): Name, units (unit templates, one
--     squad each), traits, banner, cost (silver a month, paid up front), colours, emblems, arrivesIn (days to
--     march in once hired), arrivalRegion. 11 rows; hildebolts_army and _large are "questOnly".
--   * The engine (RTSMultiEngineCPP) holds the offer, availableMercs (three companies, each with its own
--     arrivalRegion and a rolled arrivesIn), and hiredMercs (companyID -> company, for every lord). The offer is
--     rolled again on the first day of every month, with the log line "New Mercenary Companies available"
--     (tag mercenaries_available). A company that is hired leaves the offer at once and is not replaced.
--   * A hired company becomes one squad per unit (36 men each in this game), squadType 2 (Mercenaries), carrying
--     companyID; the squad's ownerPawn says which lord hired it. "If one unit is disbanded, the whole company is."
--   * Travelling merchants are 1-man squads of type 6 that the game sends between tradepoints; they cannot be
--     steered from here. Nothing in the game hires single persons.
--   MADE EXACT 2026-12-13, read from the game's decompiled program (research\redundancy_audit_2026-12-13\
--   C_lords_and_war.md section 2), untested in play:
--   * The offer's roll: the list is emptied, then up to three rows are drawn at random from the company table,
--     leaving out rows with the trait wip or questOnly and (as far as the reading could follow) companies hired at
--     the moment. Each offer gets a RANDOM REGION OF THE WHOLE MAP as its arrivalRegion (any lord's land or
--     nobody's: it is not chosen for the player) and arrivesIn = 10 plus a random 0 to 30 days: a number rolled on
--     the offer, not the row's value. The monthly step makes the roll on day 1 of the month; one large set-up
--     routine makes it too (a new game or a load: a guess).
--   * "cost (silver a month, paid up front)" is right but not the whole of it: the hire takes the cost at once, and
--     the same sum falls due every 30 days through the company's pay quest. One price function serves every lord
--     and gives the company's cost unchanged; the game keeps no memory of a company (the regard, the old friend's
--     price and the rebate here are this plugin's own).
--   * The other lords hire from the same three offers by the same routine; an offer one of them takes is gone for
--     the player. A company left unpaid: the game's own path breaks its squads (log mercenary_company_unpaid).
--   * engine:refillMercenaries() is an EMPTY routine in this game build (it can never do anything): the manual
--     step "refill" that called it was removed on 2026-12-13. engine:rerollMercenaries() is the roll above; each
--     call costs the player one "New Mercenary Companies available" notice (step reroll_once, by hand only).
--   THE OFFER OVER THE MONTHS, DECIDED 2026-12-13 (the table Pool, below the camp schedule, tells it in full):
--   another mod rolls the offer again each month because, its author says, a hired company never comes back on
--   offer. By what we read live and in the game's program the game rolls by itself on the first day of every month,
--   and its roll leaves out only the companies somebody has in pay at that moment. Rolling again is that same roll
--   and can bring back nothing the game's own roll leaves out. So NO RULE OF THIS FILE ROLLS THE OFFER. The records
--   count what the months show, and the steps look_offers (read only) and reroll_once (by hand, go = true) are
--   there for a look in play.
--
-- What this adds:
--   * Each company in the offer is a band that has made camp in its arrival region until the offer turns over
--     at the month's end: an arrival message (who, where, how long, what they offer, what they remember of you),
--     a warning a few days before they strike camp, and a note when they go.
--   * A memory per company and per save: visits, times hired, months paid, fights, wins and losses, men lost,
--     how their service ended (dismissed early, left unpaid, destroyed), times you barred them, trade done, and
--     which other lords they marched for. From it comes their regard for you, which sets their prices, a part
--     of the hire returned to you, their readiness to deal, and their mood in camp.
--   * More than one kind of person: the camp's followers (a barber-surgeon, an armourer, a scout, a cook, a
--     chaplain, a master-at-arms, a fence), each offered through a message.
--   * A market: while camped and welcomed they sell goods (weapons, armour, salt, pelts, provisions) for
--     regional wealth at prices shaped by their regard and by what your stores lack. Buying your goods needs a
--     lever that is not proven yet (see companies_step take_goods) and is off until then.
--   * Camp life: brawls, fever, deserters asking to settle, weddings, thefts, dice.
--   * A service for other plugins (2026-12-13, for the Tales): "companies.goodwill"(company, delta [, why]) adds to a
--     band's goodwill, the number h.goodwill of its memory that camp life's answers already move (`regard` in the
--     answers above) and that regardOf counts in. So it leans on everything their regard does, with no new game
--     call: what they ask for their goods and their followers (priceFactor), the part of a hire handed back
--     (rebateShare), whether an old acquaintance walks up unasked (regard 4 and more), their mood in camp, and the
--     words "They are old friends". Records only: no message. It is in start() at the end, where it is told in full.
--
-- How it is built: everything that changes the game goes through calls and writes already proven by the
-- village events module (quest rows copied from the game's own two-answer row, raised by the director; silver,
-- regional wealth, goods into a store, influence, the king's favour, lords' friendship, good name, retinue
-- experience). Native levers that have never been run (the company table's price, the offer list, reroll,
-- merchants, the log, the hire screen) sit behind companies_step, one call per request, for a test after a save.
--
-- The visible camp (Scripts\company_camp.lua, loaded by this file and loaded again whenever it changes): a welcomed
-- band pitches tents, a fire, logs, barrels and a flag on open ground at the village's edge, chosen once per welcome
-- over a few looks and kept in the band's record (cp.site, which follows the save); the camp comes down when the
-- band leaves, is hired or barred, and goes up again after a load when the loaded records say the band is still
-- camped and welcomed. A click on the camp opens its dialog (the game's tooltip card and its own buttons): Trade,
-- Camp followers, Hire, Close. The click comes through mod_villager's left-mouse key bind (Bridge.worldClick).
--
-- Deliveries (deliveries.lua beside this file, setting CART_DELIVERIES, off until its test steps cart_* have passed;
-- research\company_deliveries.md): goods bought, swapped or sold at the camp are carried by the village's own people
-- (GoToLocation walks; the goods leave or enter the stores at the pick-up and the drop), silver and wealth at once.

local CONFIG = {
    ENABLED = true,         -- false: nothing is read or remembered
    BUILD_ROWS = true,      -- add the company messages to the game's quest table and texts (proven path)
    RAISE = true,           -- messages are shown and their answers change things (false: the module only watches and remembers)
    ANNOUNCE = "notable",   -- which arrivals get a message: "all", "notable" (first visit, or one with a history; at most one a month), "none"
    WARN_DAYS = 3,          -- warn this many days before an announced band strikes camp
    -- how often a band camps by you (the user, 2026-12-06: "each only show up for 7 to 10 days every 45-60 days"). A band
    -- the game offers camps only when its time away has run out, stays a few days, then strikes camp even if the game
    -- still offers it, and stays away for a while. Hiring is the game's own and is not touched: any band the game offers
    -- can be hired on its mercenary screen, camped by you or not.
    STAY_DAYS_MIN = 7,      -- a band camped by you stays at least this many days (each visit's length is fixed when it comes)
    STAY_DAYS_MAX = 10,     -- The longest a band stays. A visit always ends before the turn of the month, when the game may stop offering the band.
    AWAY_DAYS_MIN = 45,     -- after a visit a band stays away at least this many days before it may camp by you again
    AWAY_DAYS_MAX = 60,     -- The longest a band stays away before it may camp by you again.
    MAX_CAMPS = 2,          -- never more than this many bands camped by you at once (one that is due waits for room)
    TRADE = true,           -- The quartermaster of a welcomed camp buys, sells and swaps goods.
    TRADE_EVERY_DAYS = 8,   -- After a deal the quartermaster waits this long before he offers that kind again; buying, selling and swapping each have their own wait.
    EARLY_PEOPLE = 60,      -- a settlement smaller than this is a young village: the quartermaster gives it good terms,
                            -- sells spare tools and shoes cheaply, and swaps them for what a young village has (firewood, hides, berries ...)
    SWAP = true,            -- the camp's quartermaster swaps goods for goods (no silver or wealth needed)
    GARDEN_SEEDS = true,    -- the quartermaster sells a few carrots, cabbages or beetroots, seed for the burgage plots' gardens,
                            -- when your stores hold none of that kind (on alternate days, so the band's own goods still come)
    READ_HUNGER = true,     -- the quartermaster sees when your people go hungry: he offers food first, swaps food for your spare goods, and takes no food from you
    FOOD_SHORT_PER_HEAD = 2, -- food in store per person below which the village counts as short of food (below half a head: starving)
    CAMP_OFFERS_BY_MESSAGE = false, -- trade and camp followers also come as messages while their camp stands near the village
                            -- (off: they wait at the camp, a click on the tents)
    BUY_FROM_YOU = true,    -- the camp also buys your provisions (take_goods proven 2026-12-01)
    FOLLOWERS = true,       -- A barber-surgeon, an armourer, a scout, a cook, a chaplain, a master-at-arms or a fence, depending on the band.
    CAMP_EVENTS = true,     -- camp life comes to the village (brawls, fever, deserters ...)
    REBATE = true,          -- A company that thinks well of you hands back part of its first month's hire.
    MIN_GAP_DAYS = 4,       -- At least this many game days pass between two messages from the companies.
    ANSWER_WITHIN_DAYS = 8, -- a message left unanswered this long is settled by silence
    MIN_PEOPLE = 10,        -- no messages in a settlement smaller than this (watching and remembering go on)
    SCALE = 1.0,            -- Makes every sum of silver or regional wealth and every lot of goods at the camp larger or smaller.
    FOOD_SCALE = 0.5,       -- multiplies the food a band offers to sell (the user, 2026-12-05: "too much, by about double")
    -- every deal stays in the rough ballpark of the market (the user, 2026-12-05: "slightly good is fine, but I'm
    -- seeing absurd deals"). Whatever regard, a young village, a fence or a cook make of it, a band never sells
    -- for less than (1 - DEAL_BEST) of the market nor buys for more than (1 + DEAL_BEST), and a swap never gives you
    -- more than (1 + DEAL_BEST) of what you hand over. DEAL_WORST bounds the other way (a band that dislikes you).
    DEAL_BEST = 0.15,
    DEAL_WORST = 0.3,
    -- the visible camp (company_camp.lua): a welcomed band pitches tents near the village (all calls proven 2026-12-01)
    CAMP_VISIBLE = true,    -- off: every camp the mod put up is taken down, and no spot is chosen
    CAMP_CLICK = true,      -- a left click on a camp opens its dialog: trade, camp followers, hire (proven calls only)
    CAMP_HOVER_CARD = true, -- the band's name card while the mouse rests on its camp (the core's hover service asks about 7 times a second)
    CAMP_HIGHLIGHT = false, -- the game's outline on the camp while hovered or in its dialog: off until steps camp_light_* pass
    CAMP_HIGHLIGHT_STENCIL = -1,  -- the stencil number the outline needs (camp_outline_read tells it); -1: custom depth only
    CAMP_HIRE_OPENS = "button",   -- what the dialog's Hire does: "button" opens the game's hire screen as the army panel's Hire Mercenaries does (step camp_open_hire passed 2026-12-01 10:09), "screen" (mercenaryScreen:Open, never run), "none" (says where to hire)
    -- deliveries (deliveries.lua beside this file; research\company_deliveries.md): off until the test steps cart_* have passed with the player
    CART_DELIVERIES = false, -- goods traded at the camp are carried by your own people instead of appearing in your stores: for what you buy or get in a swap, somebody free walks to the camp and carries it back to a storehouse or granary, where it is added when they arrive; what you sell or swap leaves your stores when they pick it up and is carried out to the camp. Silver and regional wealth still change hands at once. Off: goods go into and out of your stores at once
    CART_CARRY_EACH = 20,    -- goods one person carries from or to the camp; a bigger lot sends more people (at most CART_CARRIERS)
    CART_CARRIERS = 3,       -- at most this many people carry one deal's goods
    CART_GIVE_UP_DAYS = 15,  -- game days a delivery may take; after that whatever is left is settled at once (the company log says so)
    CART_LOOK = false,       -- carriers visibly hold the goods they carry (the game's own carrying look); off until steps carry_equip and carry_clear have passed
    CART_HANDCART = false,   -- a carrier with CART_HANDCART_FROM goods or more pulls a handcart; off until steps cart_equip and cart_clear have passed
    CART_HANDCART_FROM = 10, -- goods from which a carrier takes a handcart (only with CART_HANDCART on)
    -- crooked companies (the user, 2026-12-06; research\crooked_companies.md): now and then a band is secretly crooked. Its
    -- quartermaster offers one bargain a visit, too good to be true, at the camp's Trade page; the bargain is given exactly
    -- as offered. Taken, the band later steals from your stores (and the regional wealth) before it leaves; the reeve
    -- finds it out when they have gone, and the band is remembered as thieves.
    CROOKED = true,           -- some companies are crooked: a bargain too good to be true, and goods missing from your stores before they leave. Off: no bargain is offered and no theft planned is carried out
    CROOKED_SHARE = 0.25,     -- how many bands are crooked (0.25: about one in four; outlaw bands more often, disciplined ones less); fixed per band and per save
    CROOKED_THEFT = 1.5,      -- what a crooked band steals, against what its bargain gained you (1.5: half as much again as the gain); never more than a quarter of any one stock, nor CROOKED_WEALTH_SHARE of the regional wealth
    CROOKED_BUY_AT = 0.5,     -- a crooked band's bargain sells its goods at this share of the market price
    CROOKED_SELL_AT = 1.6,    -- ... or buys your goods at this many times the market price
    CROOKED_DAYS_MIN = 2,     -- the theft comes this many game days after the bargain at the soonest ...
    CROOKED_DAYS_MAX = 5,     -- ... and at the latest this many (or the night before they strike camp, or as they go)
    CROOKED_CAP_PER_HEAD = 1.5, -- the most one theft may take, in market value, per person living in the settlement
    CROOKED_STOCK_SHARE = 0.25, -- at most this share of any one good in your stores is taken (at most three kinds of goods)
    CROOKED_WEALTH_SHARE = 0.15, -- what the goods do not cover is taken from the regional wealth, at most this share of it
    CROOKED_HINT = 0.75,      -- the chance that a crooked band shows a tell in its description for a visit
    CROOKED_FALSE_HINT = 0.1, -- the chance that an honest band seems shifty all the same
    CROOKED_NOTE_ALONE = false, -- the theft found out with a note of its own when no "have gone" note comes to carry it (a band hired before it left); off: only the company log and the band's memory say it
}
local NOTE_DAYS = 10
if Bridge.applySettings then Bridge.applySettings("companies", CONFIG) end   -- the player's own values from data/settings.lua

local FILE = Bridge.data .. "companies.lua"
Bridge.G.companies = Bridge.G.companies or {}
local S = Bridge.G.companies
S.steps = S.steps or {}
S.cartSession = S.cartSession or ("run" .. os.time())   -- deliveries: changes whenever the records are put back after a load

local PREFIX = "dd_co_"
local T_CHOICE = "restoring_the_peace_storyonly"   -- two answers, no objectives, no rewards (as mod_events)
local T_NOTE = "weapons_delivery_complete"         -- one answer
local ROW_FORMAT = 1
local KINDS = { "arrive", "trade", "follow", "camp", "leave" }
local NOTE = PREFIX .. "note"
local DONE = PREFIX .. "done"
local WORDS_TEMPLATE = "spoils_of_war"
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
local MONTH_LEN = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

-- goods by the game's numbers (checked in DT_Items, 0.8.117): name and the item table's Value (the market asks about twice that)
local ITEM = {
    [4] = { "Leather", 1.5 }, [6] = { "Tools", 1.5 }, [9] = { "Pelts", 1.0 }, [10] = { "Shoes", 3.5 }, [12] = { "Linen", 1.0 },
    [18] = { "Herbs", 1.0 }, [28] = { "Ale", 3.5 }, [34] = { "Linen Clothes", 3.0 }, [133] = { "Spears", 1.0 }, [141] = { "Honey", 2.0 },
    [142] = { "Wax", 2.0 }, [145] = { "Salt", 2.5 }, [149] = { "Clothes", 1.5 }, [153] = { "Candles", 3.0 }, [163] = { "Gambesons", 5.0 },
    [164] = { "Mail Armor", 4.0 }, [170] = { "Rye Bread", 1.5 }, [172] = { "Wheat Bread", 2.5 }, [177] = { "Sidearms", 3.0 },   -- (the game shows "Wheat Bread" and "Rye Bread"; the user, 2026-12-05)
    [178] = { "Polearms", 2.0 }, [205] = { "Warbows", 1.0 }, [206] = { "Crossbows", 2.5 }, [216] = { "Firewood", 0.5 },
    [270] = { "Small Shields", 1.0 }, [271] = { "Large Shields", 1.5 }, [273] = { "Helmets", 3.0 }, [320] = { "Sausages", 3.5 },
    [323] = { "Smoked Fish", 2.5 }, [325] = { "Mead", 4.0 }, [327] = { "Cider", 3.5 }, [330] = { "Small Game", 1.0 },
    [332] = { "Mutton", 2.0 }, [335] = { "Beef", 2.5 }, [348] = { "Cheese", 2.5 },
    [3] = { "Hides", 1.0 }, [171] = { "Berries", 0.5 }, [279] = { "Mushrooms", 0.5 }, [331] = { "Venison", 1.0 }, [220] = { "Eggs", 1.0 },
    [221] = { "Milk", 1.5 }, [30] = { "Carp", 1.0 }, [32] = { "Eel", 1.5 }, [333] = { "Chevon", 2.0 }, [334] = { "Pork", 2.0 }, [336] = { "Chicken", 2.0 },
    [337] = { "Carrots", 1.5 }, [338] = { "Cabbages", 2.0 }, [339] = { "Beetroots", 0.5 }, [45] = { "Pears", 3.0 }, [46] = { "Quinces", 0.5 },
    [296] = { "Apples", 2.0 }, [326] = { "Lebkuchen", 4.0 },
}
-- A young village (fewer than EARLY_PEOPLE) has these to spare: what a band takes in a swap, after what it wants.
local SPARE = { 216, 3, 171, 279, 331, 330, 220, 9 }
-- and lacks these: a band's baggage always has a few, sold or swapped cheaply to a young village
local EARLY_GOODS = { 6, 10, 145 }               -- tools, shoes, salt
local GARDEN_SEED = { 337, 338, 339 }            -- carrots, cabbages, beetroots: what the burgage plots' gardens grow
-- What people eat (counted to tell a hungry village), and the provisions a band carries and will part with when
-- your people are going hungry (the user, 2026-12-05: "my people are starving and need food more than cider").
local EDIBLE = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 }
local PROVISIONS = { 170, 172, 323, 320, 348, 332, 330, 331 }
local IS_EDIBLE = {}
for _, i in ipairs(EDIBLE) do IS_EDIBLE[i] = true end
local FOOD = { [18] = true, [28] = true, [141] = true, [170] = true, [172] = true, [320] = true, [323] = true, [325] = true,
    [327] = true, [330] = true, [332] = true, [335] = true, [348] = true }       -- granary goods, if the item table cannot be read
local GRANARIES = { [80] = true, [68] = true }
local STOREHOUSES = { [72] = true, [99] = true }

local UNIT_WORDS = {
    mercenary_infantry = "light infantry with sidearms and small shields",
    mercenary_spearmen = "spearmen behind large shields",
    Mercenary_Archers = "archers with warbows",
    mercenary_heavy_archers = "archers in mail",
    mercenary_crossbowmen = "crossbowmen",
    Brigands = "brigands with sidearms",
    retinue_tier1 = "men-at-arms",
    retinue_tier3 = "men-at-arms in plate",
}

-- The bands, by the company's Name as the offer carries it. sells / wants: item numbers. followers: who travels
-- with them. camp: what camp life brings to the village. temper: how they take things.
local BANDS = {
    crazy_goose = { title = "the Flock of Crazy Geese", sells = { 133, 178, 170 }, wants = { 28, 172, 216 },
        followers = { "cook", "surgeon" }, camp = { "brawl", "fever", "deserters", "wedding", "songs", "wrestling", "raven", "payday", "trumpeter", "banner", "duel" }, temper = "rowdy" },
    brotherhood_of_the_forest = { title = "the Brotherhood of the Forest", sells = { 9, 330, 4 }, wants = { 28, 172 },
        followers = { "scout", "fence" }, camp = { "theft", "deserters", "fever", "hunting", "fence_posts", "plunder", "fortune", "slate", "recruiting" }, temper = "outlaw" },
    brigands = { title = "the Brigands for Hire", sells = { 12, 6, 10 }, wants = { 28, 335 },
        followers = { "fence", "cook" }, camp = { "theft", "brawl", "dice", "plunder", "slate", "fence_posts", "payday", "horse", "duel" }, temper = "outlaw" },
    brigands_small = { title = "the Local Thugs", sells = { 6, 12 }, wants = { 28 },
        followers = { "fence" }, camp = { "theft", "dice", "fence_posts", "slate", "horse", "plunder" }, temper = "outlaw" },
    wayward_sons = { title = "the Wayward Sons", sells = { 205, 145, 327 }, wants = { 28, 325, 172 },
        followers = { "scout", "master" }, camp = { "brawl", "dice", "fever", "songs", "recruiting", "drummer_boy", "wrestling", "trumpeter", "mule" }, temper = "rowdy" },
    greencaps = { title = "the Greencaps", sells = { 205, 9, 149 }, wants = { 172, 28 },
        followers = { "scout", "priest" }, camp = { "wedding", "deserters", "fever", "confession", "saints_day", "veteran", "cook_feast", "hunting", "farrier" }, temper = "steady" },
    vultures = { title = "the Ravenous Vultures", sells = { 177, 273, 163, 145 }, wants = { 335, 332, 28 },
        followers = { "smith", "surgeon", "master" }, camp = { "fever", "deserters", "dice", "common", "farrier", "trumpeter", "veteran", "bridge", "mule" }, temper = "disciplined" },
    battle_brothers = { title = "the Battle Brothers", sells = { 270, 177, 325 }, wants = { 28, 325, 172 },
        followers = { "surgeon", "priest", "smith" }, camp = { "brawl", "wedding", "dice", "wrestling", "duel", "songs", "saints_day", "banner", "payday" }, temper = "rowdy" },
    huntsmen = { title = "the Huntsmen", sells = { 206, 9, 330 }, wants = { 216, 172 },
        followers = { "scout", "master" }, camp = { "theft", "fever", "hunting", "raven", "fortune", "horse", "ditch", "drummer_boy" }, temper = "outlaw" },
}
local GENERIC = { title = "a company of sell-swords", sells = { 177, 12 }, wants = { 28, 172 }, followers = { "cook" },
    camp = { "brawl", "fever", "songs", "horse", "mule", "bridge", "ditch", "veteran", "cook_feast", "confession" }, temper = "steady" }

-- Crooked companies (CONFIG.CROOKED). How likely a band of each temper is to be crooked, against CROOKED_SHARE (the
-- weights average about 1 over the nine bands: at 0.25, a sandbox run over 400 seeds gave 0.27 crooked on average).
local CROOK_TEMPER = { outlaw = 1.3, rowdy = 1.0, steady = 0.7, disciplined = 0.5 }
-- What thieves go for: goods worth carrying off (no timber, stone, planks or firewood); food only when the village is fed.
local LOOT = { 28, 325, 327, 6, 10, 149, 34, 145, 153, 141, 142, 9, 4, 12, 177, 178, 133, 205, 206, 163, 164, 273, 270, 271,
    172, 170, 348, 320, 323, 332, 335 }
-- A tell in a crooked band's description (one, now and then, per visit), for an observant player ...
local CROOK_HINTS = {
    "Their quartermaster is very friendly, and asks a great many questions about where you keep your stores.",
    "Their wagons ride low on their axles, though their quartermaster says he has little left to sell.",
    "Men from their camp have been seen strolling past your storehouse after dark, admiring the locks.",
    "Their captain swears they have never been this way before. An old woman in the village swears otherwise.",
}
-- ... and, more rarely, an honest band that seems shifty all the same (so a tell is a suspicion, not a proof)
local FALSE_HINTS = {
    "Their men keep to their own fires and say little to the villagers.",
    "Their captain counts his coin twice, and watches yours.",
}

-- The camp followers. cost: silver (or regional wealth when the treasury is short), for a settlement of 40.
-- effect: what hiring them does (proven levers only). lot: they sell goods instead (items, price factor).
local FOLLOWERS = {
    surgeon = { title = "The barber-surgeon of {band}", who = "a barber-surgeon", label = "Pay him to see to your retainers", cost = 20, needs = "retinue",
        text = "The barber-surgeon of {band} offers his saws and salves. He would see to your retainers' old hurts and teach your folk to clean a wound.",
        effect = { retinue = 0.3, name = 1, flag = "surgeon" }, note = "(His care shows as experience for your retinue, and a fever in the camp goes easier while he is about.)" },
    smith = { title = "The armourer of {band}", who = "an armourer", label = "Buy his work", lot = { items = { 273, 164, 177 }, factor = 0.85 },
        text = "The armourer of {band} has more helms and harness than his company can wear, and would sell some before the road." },
    scout = { title = "A scout of {band}", who = "a scout who knows the roads", label = "Pay for what he knows", cost = 10, effect = { scout = true },
        text = "A scout of {band} has walked every track between here and the border this month. For a little silver he will tell you who is camped where." },
    cook = { title = "The cook of {band}", who = "a cook", label = "Buy his provisions", lot = { items = { 172, 320, 348, 170 }, factor = 0.7 }, regard = 1,
        text = "The cook of {band} has baked and salted more than the company can carry, and would sooner sell it than leave it." },
    priest = { title = "The chaplain of {band}", who = "a chaplain", label = "Ask him to preach in the village", cost = 15, effect = { influence = 3, name = 1 },
        text = "A chaplain travels with {band}, a man of uncertain ordination but great voice. He would preach on your green." },
    master = { title = "The master-at-arms of {band}", who = "a master-at-arms", label = "Pay him to drill your retainers", cost = 30, needs = "retinue", effect = { retinue = 0.5 },
        text = "The master-at-arms of {band} would drill your retainers for a week, for a fee." },
    fence = { title = "A man from the camp of {band}", who = "a fence of stolen goods", label = "Buy the goods", lot = { items = { 34, 10, 6, 12 }, factor = 0.5 }, extra = { lords = -1 },
        -- (was "at half their worth": every deal is kept within DEAL_BEST of the market, so his price is about 87% of it)
        text = "A man from the camp of {band} has goods for sale below their worth, and does not say where they came from. Your neighbours may know." },
}

-- Camp life. {band} is the band's name. Answers as in village events, plus regard (the band's opinion of you).
local CAMP = {
    brawl = { title = "A brawl at the alehouse", silent = "b",
        text = "Men of {band} drank the alehouse dry last night and then broke it.",
        a = { label = "Make their captain pay the damages", wealth = 15, regard = -4 }, b = { label = "Pay for it yourself and keep the peace", wealth = -10, regard = 3 } },
    fever = { title = "Fever in the camp", silent = "b",
        text = "A fever is going through the tents of {band}. Their captain asks for physic and broth.",
        a = { label = "Send them physic and broth", silver = -15, regard = 5, name = 1 },
        b = { label = "Close the road to their camp", regard = -3, hint = "the fever may reach the village", chance = { p = 0.6, good = {}, bad = { wealth = -20 },
            goodText = "The fever stayed in the camp and burned itself out.", badText = "The fever crossed the road. For two weeks half the village lay abed." } } },
    -- (deserters, veteran, drummer_boy, recruiting: nobody can join or leave the village from here, so they stay or go
    -- for a season; what they do is the regional wealth shown on the answer. Rewards audit 2026-12-06.)
    deserters = { title = "Men from the camp ask to stay",
        text = "Three men of {band} have had enough of soldiering. They ask leave to stay behind for the season and work your fields for their keep before they go home.",
        a = { label = "Let them work the season", wealth = 15, regard = -5 }, b = { label = "Send them back to their captain", regard = 4 } },
    wedding = { title = "A wedding at the camp",
        text = "A man of {band} is to marry a girl of the village, and the whole camp is invited.",
        a = { label = "Give them a wedding gift", silver = -10, regard = 4, name = 1 }, b = { label = "Let them marry without you" } },
    theft = { title = "Thieves from the camp", silent = { label = "the thefts go on", wealth = -15, text = "Nobody answered for the thefts, and they went on until the camp was gone." },
        text = "Goods have gone missing from the stores, and the trail leads to the tents of {band}.",
        a = { label = "Hang the thief they hand over", influence = 2, regard = -6 },
        b = { label = "Demand restitution from their captain", hint = "he may pay, or take offence", chance = { p = 0.5, good = { wealth = 20, regard = -1 }, bad = { regard = -3 },
            goodText = "The captain paid for what was taken, with bad grace.", badText = "The captain called you a liar to your face and paid nothing." } } },
    dice = { title = "Dice with the reeve",
        text = "Your reeve has been dicing with the men of {band} and swears he has their measure. He asks leave to play for the village's purse.",
        a = { label = "Let him play", hint = "win or lose", chance = { p = 0.5, good = { wealth = 20 }, bad = { wealth = -20 },
            goodText = "The reeve came home with his hat full of coin.", badText = "The reeve came home without the purse, and without his hat." } },
        b = { label = "Forbid it", regard = -1 } },
    -- (added 2026-12-05: more kinds of camp life, at the same rate: still at most one a visit. In a gamble only the
    -- good and bad sides are made, so its costs live there; goodText and badText are shown as they are, without {band}.)
    songs = { title = "Singing in the night", silent = "b",
        text = "The men of {band} sang until dawn, the same four songs, and the village did not sleep. They are cheerful about it this morning, and want to know if there were any requests.",
        a = { label = "Send them a cask and join in", take = { [28] = 5 }, regard = 3, influence = 1 },
        b = { label = "Ask their captain for quiet after dark", regard = -1 } },
    horse = { title = "A horse in the barley", silent = "b",
        text = "A horse from the lines of {band} has spent the night in the barley, and has eaten a fair part of it. Its owner says it has never done such a thing before. The horse looks as if it has.",
        a = { label = "Make them pay for the barley", wealth = 10, regard = -2 },
        b = { label = "Let it go, horses will be horses", wealth = -5, regard = 2 } },
    wrestling = { title = "A wrestling match on the green",
        text = "A big man of {band} has thrown every soldier in the camp and now offers to throw anyone in the village. Your smith has taken off his apron. The whole village wants to put money on him.",
        a = { label = "Let them wager the village's purse", hint = "the smith may win or lose", chance = { p = 0.5, good = { wealth = 15, regard = -1 }, bad = { wealth = -15, regard = 2 },
            goodText = "The smith threw the soldier twice and then helped him up and bought him a drink. The village purse is heavier and the smith is unbearable.",
            badText = "The soldier threw the smith into the duck pond, apologised, and threw him in again. The village purse is lighter. The ducks are not amused." } },
        b = { label = "A friendly bout, and no wagers", regard = 1, name = 1 } },
    ditch = { title = "A ditch in the wrong place", silent = { label = "the washerwomen settle it themselves", regard = -2, text = "Nobody answered, so the washerwomen went down to the camp with their paddles. The ditch was moved by noon. The company has not forgotten it." },
        text = "The camp of {band} has dug its ditch upstream of the village's washing place. The washerwomen have sent a delegation, and they have brought their paddles.",
        a = { label = "Make the company dig it again downstream", regard = -2 },
        b = { label = "Pay for a new ditch and keep the peace", wealth = -10, regard = 2, name = 1 } },
    drummer_boy = { title = "A boy wants a drum",
        text = "A village boy of fourteen has been hanging about the camp of {band} for a week, and now their drummer offers to take him on for the season. His mother says he will go over her dead body. The boy says he will go round it.",
        a = { label = "Let the boy go with them for the season", wealth = -5, regard = 3 },
        b = { label = "Send the boy home to his mother", regard = -1, name = 1 } },
    fence_posts = { title = "Fence posts on the fire", silent = { label = "the fences go on burning", wealth = -10, text = "Nobody said anything, so the company went on burning the village's fences until it left. The sheep have been everywhere since." },
        text = "The cooking fires of {band} have been burning remarkably well this week, and the village's fences have been getting remarkably shorter.",
        a = { label = "Sell them firewood instead", take = { [216] = 10 }, wealth = 15 },
        b = { label = "Complain to their captain", hint = "he may pay, or he may not care", chance = { p = 0.6, good = { wealth = 10 }, bad = { regard = -2 },
            goodText = "The captain paid for the fences and had two of his men put them back up. They put them up in the wrong place, but the thought was there.",
            badText = "The captain said wood is wood, and fences are only wood that has not been burned yet." } } },
    fortune = { title = "A fortune-teller in the camp",
        text = "A woman travelling with {band} tells fortunes for a penny, and half the young women of the village have been to her. She has promised all of them the same tall stranger. The priest is not pleased.",
        a = { label = "Let her be; it is only pennies", influence = -1, regard = 2 },
        b = { label = "Send her back inside the camp", influence = 1, regard = -2 } },
    plunder = { title = "A silver cup for sale",
        text = "A man of {band} offers you a silver cup, cheap. He does not say where it came from. It bears the arms of one of your neighbours, which he has tried to scratch off with a knife.",
        a = { label = "Buy it, and ask no questions", silver = -10, wealth = 25, lords = -1 },
        b = { label = "Send it back to its owner", regard = -3, lords = 2, name = 1 } },
    veteran = { title = "An old soldier",
        text = "An old soldier of {band}, too stiff now to keep up on the march, asks if he may stay behind for a season and mind your gate for his keep, until his company passes this way again. He says he has minded worse gates for worse lords. He means it as a compliment.",
        a = { label = "Keep him at your gate for the season", wealth = -5, regard = 4, name = 1 },
        b = { label = "Wish him well on the road", regard = -1 } },
    trumpeter = { title = "The trumpeter's practice", silent = "b",
        text = "The trumpeter of {band} practises every morning at first light, on the hill above the village. He is getting better. He was not good to begin with.",
        a = { label = "Pay him to practise further off", silver = -5, regard = 1 },
        b = { label = "Bear it; he is getting better", influence = -1, regard = 1 } },
    duel = { title = "A quarrel of honour",
        text = "Two men of {band} have fallen out over a girl, or a debt, or a dog, depending on whom you ask, and mean to settle it on your green at dawn. The village has already put out benches.",
        a = { label = "Forbid it on your land", influence = 1, regard = -2 },
        b = { label = "Let them fight, with cudgels only", hint = "a show, and ale sold", chance = { p = 0.7, good = { wealth = 10, regard = 2 }, bad = { influence = -1, regard = 1 },
            goodText = "They fought for an hour with cudgels, made it up over the ale the village sold them, and the village did very well out of both.",
            badText = "The fight spread to the benches. Nobody was much hurt, but the priest preached on it for three Sundays." } } },
    mule = { title = "A runaway mule", silent = { label = "the mule goes home by itself", regard = 1, text = "Nobody decided anything, and in the evening the mule walked back to its camp by itself, load and all, looking pleased with the day." },
        text = "The baggage mule of {band} has run away and been found in your orchard, eating windfalls. It has a fine load of firewood on its back and an expression of great contentment.",
        a = { label = "Send the mule back, load and all", regard = 3 },
        b = { label = "Keep the load for the trouble", goods = { [216] = 15 }, regard = -2 } },
    payday = { title = "Pay day in the camp",
        text = "The men of {band} have been paid, and are walking up to the village with their purses out. The alewife has doubled her prices. The reeve asks whether to open the market to them or shut the gate.",
        a = { label = "Open the market to them", wealth = 20, influence = -1 },
        b = { label = "Keep them out of the village", regard = -2, influence = 1 } },
    farrier = { title = "The company's farrier",
        text = "The farrier of {band} has a forge on a cart and nothing to do. He offers to shoe the village's oxen and mend its ploughshares, for a modest sum and his dinner.",
        a = { label = "Set him to work", silver = -10, goods = { [6] = 3 }, regard = 1 },
        b = { label = "Our own smith will see to it" } },
    raven = { title = "The camp's raven", silent = "b",
        text = "The men of {band} keep a tame raven that steals anything bright. It has taken the priest's spoon, two thimbles and the reeve's best buckle, and sits on the church roof with them, looking pleased.",
        a = { label = "Demand the things back", hint = "the raven may not agree", chance = { p = 0.5, good = { regard = -1 }, bad = { regard = -3, wealth = -5 },
            goodText = "The soldiers climbed the church roof and brought everything down, including a ring nobody has ever claimed.",
            badText = "The raven flew off with the buckle before anyone reached the roof. The reeve has not got over it." } },
        b = { label = "Laugh, and let the raven keep them", wealth = -5, regard = 2 } },
    hunting = { title = "Soldiers in your woods",
        text = "Men of {band} have been hunting in your woods without leave, and doing well at it. Your woodward wants them stopped. The men say they will gladly share, if asked nicely.",
        a = { label = "Ask nicely for a share", goods = { [330] = 10 }, regard = -1 },
        b = { label = "Let them hunt, as guests", wealth = -5, regard = 3 } },
    confession = { title = "Soldiers at confession",
        text = "The men of {band} have no chaplain this year and ask if the village priest will hear their confessions. The priest says it will take him three days, and that he would rather not hear some of it.",
        a = { label = "Lend them the priest", influence = 1, regard = 3, name = 1 },
        b = { label = "The priest has his own flock", regard = -2 } },
    common = { title = "Drill on the common", silent = "b",
        text = "The men of {band} drill on the village common every morning: wheel left, wheel right, charge the cows. The grass has become mud. The cows have become very nervous.",
        a = { label = "Charge them for the grazing", wealth = 10, regard = -2 },
        b = { label = "Let them drill, and watch how it is done", regard = 2, influence = -1 } },
    cook_feast = { title = "A foreign feast",
        text = "The cook of {band} comes from far away and has offered to make the village a feast of his own country's dishes. Everything in it is red. Nobody knows what most of it is. Everybody wants to try it.",
        a = { label = "Hold the feast", silver = -10, influence = 2, regard = 3 },
        b = { label = "Thank him, and keep to bread and ale" } },
    slate = { title = "The alehouse slate", silent = { label = "the slate goes unpaid", wealth = -10, text = "The company left at dawn, and the alehouse slate stayed behind, unpaid." },
        text = "The men of {band} have run up a slate at the alehouse as long as the alewife's arm, and they mean to march soon. The alewife has come to you with the slate, and with her arm.",
        a = { label = "Make their captain settle it", hint = "he may pay, or march", chance = { p = 0.6, good = { wealth = 15 }, bad = { regard = -3, wealth = -5 },
            goodText = "The captain paid the slate to the last penny and then ran up a small new one, to keep the custom going.",
            badText = "The captain said his men had paid in good company, and marched before the argument could go further." } },
        b = { label = "Pay it yourself, as a parting gift", wealth = -10, regard = 3 } },
    recruiting = { title = "A recruiting sergeant",
        text = "A sergeant of {band} has set up a barrel of ale on the green and is giving it away to any young man who will listen to him. Several are listening very hard.",
        a = { label = "Send the sergeant back to his camp", regard = -3 },
        b = { label = "Let any lad who wants a season's soldiering go", wealth = -10, regard = 3 } },
    bridge = { title = "A cart through the bridge",
        text = "The baggage cart of {band} has gone through the planks of the village bridge, and now sits in the stream with a sergeant on top of it, giving orders to the water.",
        a = { label = "Make the company mend it", hint = "soldiers are not carpenters", chance = { p = 0.6, good = { regard = -1 }, bad = { wealth = -10, regard = -1 },
            goodText = "The company mended the bridge better than it was before, and painted it, in their own colours.",
            badText = "The company mended the bridge. It fell in again the next week, under a cow, and the village paid for the planks after all." } },
        b = { label = "Mend it at the village's cost", wealth = -15, regard = 2 } },
    banner = { title = "A banner taken",
        text = "Village boys have stolen the banner of {band} as a prank and hung it from the church tower. The company is very angry and also, it must be said, rather impressed.",
        a = { label = "Return it with ceremony", regard = 4, influence = -1 },
        b = { label = "Ask a ransom for it", hint = "they may laugh, or not", chance = { p = 0.4, good = { silver = 15, regard = -1 }, bad = { regard = -6 },
            goodText = "The captain paid the ransom laughing, and said the boys should come and see him in a few years.",
            badText = "The captain did not laugh. His men took the banner back by night, and the church weathercock with it." } } },
    saints_day = { title = "A soldiers' saint's day",
        text = "The men of {band} keep the feast of Saint Maurice, the soldiers' saint, and mean to keep it properly. They ask whether the village will join them, and bring something.",
        a = { label = "Join them, and bring something", wealth = -10, regard = 3, influence = 1 },
        b = { label = "Let them keep it by themselves", regard = -1 } },
}

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function hash(s) local h = 5381; for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end; return h end
local function unit(s) return (hash(s) % 10000) / 9999 end
local function signed(n) return (n > 0 and "+" or "") .. tostring(n) end
local function r5(v)
    if v == 0 then return 0 end
    local a = math.max(5, math.floor(math.abs(v) / 5 + 0.5) * 5)
    return v < 0 and -a or a
end
local function note(text) Bridge.log("companies: " .. tostring(text)) end
local function bandOf(name) return BANDS[name] or GENERIC end
-- the player's language (Scripts\domesday_i18n.lua; plugins\companies\lang\<code>.lua): the English is the key, {name}
-- filled from a; English when the layer or a translation is missing
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "companies"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
-- the first letter as a capital: ASCII, Latin-1, Latin Extended-A and Cyrillic (a translated name may begin with any
-- of them); anything else (CJK) is left as it is
local function cap(s)
    if type(s) ~= "string" or s == "" then return s end
    local b1, b2 = s:byte(1, 2)
    if b1 >= 97 and b1 <= 122 then return string.char(b1 - 32) .. s:sub(2) end
    if not b2 or b1 < 0xC0 or b1 >= 0xE0 then return s end
    local cp, up = (b1 - 0xC0) * 64 + (b2 - 0x80), nil
    if cp >= 0xE0 and cp <= 0xFE and cp ~= 0xF7 then up = cp - 0x20
    elseif cp >= 0x430 and cp <= 0x44F then up = cp - 0x20
    elseif cp >= 0x450 and cp <= 0x45F then up = cp - 0x50
    elseif cp >= 0x100 and cp <= 0x17F then
        local oddLower = (cp <= 0x137) or (cp >= 0x14A and cp <= 0x177)
        if oddLower and cp % 2 == 1 then up = cp - 1
        elseif not oddLower and cp % 2 == 0 and ((cp >= 0x13A and cp <= 0x148) or (cp >= 0x17A and cp <= 0x17E)) then up = cp - 1 end
    end
    if not up then return s end
    return string.char(0xC0 + math.floor(up / 64), 0x80 + up % 64) .. s:sub(3)
end
local function andList(list, word)
    if #list == 0 then return tr("nothing") end
    if #list == 1 then return list[1] end
    local a = { list = table.concat(list, ", ", 1, #list - 1), last = list[#list] }
    return word == "or" and tr("{list} or {last}", a) or tr("{list} and {last}", a)
end

local function ser(v) return Bridge.ser(v) end      -- the core's serializer (commands.lua), looked up when used
local function data()
    if S.data then return S.data end
    local d = nil
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=companies", "t", {})
        if chunk then local ok, t = pcall(chunk); if ok and type(t) == "table" then d = t end end
    end
    d = d or {}
    d.levels = type(d.levels) == "table" and d.levels or {}
    S.data = d
    return d
end
local function save()
    if not S.data then return end
    Bridge.atomicWrite(FILE, "-- travelling companies: what each band remembers of you, who is camped, what waits for an answer, per map (written by mod_companies.lua)\nreturn " .. ser(S.data) .. "\n")
    S.dirty, S.soft = false, false    -- (soft: only what a look refreshed; written with the next real change, at a flush or at stop)
end
local function levelData(level)
    local d = data()
    local L = d.levels[level]
    if type(L) ~= "table" then L = {}; d.levels[level] = L end
    L.bands = type(L.bands) == "table" and L.bands or {}       -- company -> its memory of you
    L.camp = type(L.camp) == "table" and L.camp or {}         -- company -> the visit going on now
    L.service = type(L.service) == "table" and L.service or {} -- companyID (as text) -> a hire going on now
    L.queue = type(L.queue) == "table" and L.queue or {}      -- messages waiting to be raised
    L.notes = type(L.notes) == "table" and L.notes or {}      -- one-answer notes waiting
    L.log = type(L.log) == "table" and L.log or {}
    return L
end
local function logLine(L, day, text)
    L.log[#L.log + 1] = { day = day, text = text }
    while #L.log > 60 do table.remove(L.log, 1) end
    S.dirty = true
end
-- a one-answer note for the player (only while messages are shown: a module that only watches does not pile them up)
local function addNote(L, n)
    if not CONFIG.RAISE then return end
    L.notes[#L.notes + 1] = n
    -- at most 5 waiting: the oldest goes first, but a kept one (n.keep: something paid for, as the scout's report) only
    -- when all of them are kept
    while #L.notes > 5 do
        local drop = 1
        for i, x in ipairs(L.notes) do if not x.keep then drop = i; break end end
        table.remove(L.notes, drop)
    end
    S.dirty = true
end
local function history(L, name)
    local h = L.bands[name]
    if type(h) ~= "table" then
        h = { visits = 0, hired = 0, months = 0, fights = 0, won = 0, lost = 0, menLost = 0, kills = 0, dismissedEarly = 0,
            unpaid = 0, destroyed = 0, barred = 0, welcomed = 0, passedOver = 0, traded = 0, followers = 0, goodwill = 0 }
        L.bands[name] = h
    end
    h.lords = type(h.lords) == "table" and h.lords or {}       -- lord -> { times, last }
    return h
end

-- ---------------------------------------------------------------- what a band thinks of you
-- Regard, -50 .. 50: from what they remember, fading with the years (half after two years without dealings).
local function regardOf(h, day)
    local r = (h.goodwill or 0)
        + 8 * (h.hired or 0) + 2 * math.min(12, h.months or 0) + 3 * (h.won or 0) - 2 * (h.lost or 0)
        - math.min(15, math.floor((h.menLost or 0) / 10))          -- "you spent us like copper"
        - 15 * (h.unpaid or 0) - 8 * (h.dismissedEarly or 0) - 6 * (h.barred or 0) + 2 * (h.welcomed or 0)
        + math.min(10, math.floor((h.traded or 0) / 40))
    local quiet = math.max(0, day - (tonumber(h.lastDealt) or day))
    r = r * (0.5 ^ (quiet / 730))
    return clamp(math.floor(r + 0.5), -50, 50)
end
local function regardWords(r)
    -- (follows "They": "They are old friends.", "They remember you kindly.")
    if r >= 30 then return tr("are old friends") elseif r >= 12 then return tr("remember you kindly") elseif r >= 4 then return tr("are well disposed")
    elseif r > -4 then return tr("are strangers to you") elseif r > -15 then return tr("are wary of you") elseif r > -30 then return tr("bear you a grudge") end
    return tr("will not deal with you")
end
local function priceFactor(r) return 1 - r / 200 end          -- what they ask: up to a quarter less, or more
-- how far from the market a deal may go: m is what the deal gives you per unit of market value (1: a fair trade,
-- above 1: good for you); kept within [1 - DEAL_WORST, 1 + DEAL_BEST]
local function fairish(m)
    local best, worst = tonumber(CONFIG.DEAL_BEST) or 0.15, tonumber(CONFIG.DEAL_WORST) or 0.3
    return math.max(1 - worst, math.min(1 + best, m))
end
local function rebateShare(r) return r > 10 and math.min(0.25, r / 200) or 0 end
-- A lord who had the band in his pay within the year takes it ill if you hire it (ILL_FRIENDSHIP with each, at the
-- hire). The price line says so (offerLine), and the hire gives exactly that.
local ILL_DAYS, ILL_FRIENDSHIP = 365, -2
local function illLords(h, day)
    local out = {}
    for lord, e in pairs(type(h) == "table" and type(h.lords) == "table" and h.lords or {}) do
        if type(e) == "table" and day - (tonumber(e.last) or -9999) < ILL_DAYS then out[#out + 1] = tostring(lord) end
    end
    table.sort(out)
    return out
end
-- whether the player is told a hire's terms (the arrival message, the camp's dialog): the old friend's price and a
-- former lord's ill will are given only then, as they were said
local function hireTermsTold() return CONFIG.RAISE == true or (CONFIG.CAMP_VISIBLE == true and CONFIG.CAMP_CLICK == true) end
local function historyLine(h, day)
    if (h.visits or 0) <= 1 and (h.hired or 0) == 0 and next(h.lords) == nil and (h.stole or 0) == 0 then return tr("You have not dealt with them before.") end
    local bits = {}
    if (h.hired or 0) > 0 then
        -- (h.months counts the turns of the month seen while in your service: "served", not "paid")
        bits[#bits + 1] = (h.hired == 1 and tr("They have served you once") or tr("They have served you {n} times", { n = h.hired })) ..
            ((h.months or 0) > 0 and (h.months == 1 and tr(", 1 month in all") or tr(", {n} months in all", { n = h.months })) or "")
        if (h.fights or 0) > 0 then
            local a = { n = h.fights, won = h.won or 0, lost = h.lost or 0 }
            bits[#bits + 1] = h.fights == 1 and tr("1 fight ({won} won, {lost} lost)", a) or tr("{n} fights ({won} won, {lost} lost)", a)
        end
        if (h.menLost or 0) > 0 then bits[#bits + 1] = tr("{n} of their men died in your service", { n = h.menLost }) end
        if (h.unpaid or 0) > 0 then bits[#bits + 1] = tr("you once left them unpaid") end
        if (h.dismissedEarly or 0) > 0 then bits[#bits + 1] = tr("you sent them away early") end
    elseif (h.visits or 0) > 1 then
        bits[#bits + 1] = tr("They have camped near you {n} times", { n = h.visits })
    end
    if (h.barred or 0) > 0 then bits[#bits + 1] = tr("you have barred them from the village") end
    -- found out as thieves (crooked companies): the village does not forget
    if (h.stole or 0) == 1 then bits[#bits + 1] = tr("goods went missing from your stores when they last camped here")
    elseif (h.stole or 0) > 1 then bits[#bits + 1] = tr("goods have gone missing from your stores {n} times while they camped here", { n = h.stole }) end
    local best, bestN = nil, 0
    for lord, e in pairs(h.lords) do if type(e) == "table" and (e.last or 0) > bestN then best, bestN = lord, e.last end end
    if best then bits[#bits + 1] = (day - bestN) < 400 and tr("they marched for {lord} not long ago", { lord = best }) or tr("they marched for {lord}", { lord = best }) end
    return cap(table.concat(bits, "; ")) .. "."
end

-- ---------------------------------------------------------------- the game's tables (as mod_events)
local function tableNamed(part)
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) then
            local ok, full = pcall(function() return t:GetFullName() end)
            if ok and full:find(part, 1, true) then return t end
        end
    end
    return nil
end
local function questTable()
    local t = nil
    pcall(function()
        local eng = FindFirstOf("RTSMultiEngineCPP")
        local d = valid(eng) and eng.questDirector or nil
        if valid(d) and valid(d.DT_Quests) then t = d.DT_Quests end
    end)
    return t or tableNamed("DT_Quests.DT_Quests")
end
local function wordsTables()
    local list = {}
    for _, part in ipairs({ "DT_Translation_Events_Common.DT_Translation_Events_Common", "CDT_CombinedEvents.CDT_CombinedEvents" }) do
        local t = tableNamed(part)
        if t then list[#list + 1] = t end
    end
    return list
end
local function setEntry(list, index, name)
    local done = false
    list:ForEach(function(i, e) if i == index then e:set(FName(name)); done = true end end)
    return done
end
-- a fixed text in every language ({ [lang] = words }), for a row that should read right whatever the player picks
local function wordsAll(text)
    local D = Bridge.Domesday
    if D and D.tAll then local ok, t = pcall(D.tAll, text, nil, "companies"); if ok and type(t) == "table" then return t end end
    return text
end
-- text: a string (already in the player's language; written into every column) or a table lang -> words (wordsAll).
-- A change in English or in German (standing in for the others) rewrites the row, so a language switch does too.
local function setWords(tt, have, name, text)
    local words = type(text) == "table" and text or nil
    local en = words and (words.en_US or "") or tostring(text)
    local function put(row) for _, lang in ipairs(LANGS) do row[lang] = words and (words[lang] or en) or en end end
    if have[name] then
        local row = tt:FindRow(name)
        if row.en_US:ToString() == en and row.de_DE:ToString() == (words and (words.de_DE or en) or en) then return 0 end
        put(row)
        return 1
    end
    tt:AddRow(name, tt:FindRow(WORDS_TEMPLATE))
    local row = tt:FindRow(name)
    put(row)
    have[name] = true
    return 1
end
local function writeWords(list)
    local n = 0
    for _, tt in ipairs(wordsTables()) do
        local have = {}
        tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, #PREFIX) == PREFIX then have[k] = true end end)
        for _, w in ipairs(list) do n = n + setWords(tt, have, w[1], w[2]) end
    end
    return n
end
local function msgWords(m)
    if m.kind == "note" then return { { NOTE, m.title }, { NOTE .. "_descr", m.text }, { NOTE .. "_ok", wordsAll("So be it") } } end
    return { { m.tag, m.title }, { m.tag .. "_descr", m.text }, { m.tag .. "_a", m.la }, { m.tag .. "_b", m.lb } }
end
local function ensureRows()
    local dt = questTable()
    if not dt then return false, "the quest table is not loaded yet" end
    if #wordsTables() == 0 then return false, "the game's event texts are not loaded yet" end
    local have = {}
    dt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, #PREFIX) == PREFIX then have[k] = true end end)
    local added = 0
    local fresh = S.rowFormat ~= ROW_FORMAT
    for _, kind in ipairs(KINDS) do
        local tag = PREFIX .. kind
        if fresh or not have[tag] then
            dt:AddRow(tag, dt:FindRow(T_CHOICE))
            local row = dt:FindRow(tag)
            row.Name = tag
            row.descr = tag .. "_descr"
            row.hidden = true
            setEntry(row.choices, 1, tag .. "_a")
            setEntry(row.choices, 2, tag .. "_b")
            added = added + 1
        end
    end
    if fresh or not have[NOTE] then
        dt:AddRow(NOTE, dt:FindRow(T_NOTE))
        local row = dt:FindRow(NOTE)
        row.Name = NOTE
        row.descr = NOTE .. "_descr"
        setEntry(row.choices, 1, NOTE .. "_ok")
        added = added + 1
    end
    S.rowFormat = ROW_FORMAT
    local words = 0
    for _, tt in ipairs(wordsTables()) do
        local haveW = {}
        tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, #PREFIX) == PREFIX then haveW[k] = true end end)
        for _, kind in ipairs(KINDS) do
            local tag = PREFIX .. kind
            if not haveW[tag] then
                for _, w in ipairs({ { tag, wordsAll("A travelling company") }, { tag .. "_descr", wordsAll("Word has come from the camp.") }, { tag .. "_a", wordsAll("Yes") }, { tag .. "_b", wordsAll("No") } }) do
                    words = words + setWords(tt, haveW, w[1], w[2])
                end
            end
        end
        if not haveW[NOTE] then for _, w in ipairs({ { NOTE, wordsAll("News from the camp") }, { NOTE .. "_descr", wordsAll("Word has come.") }, { NOTE .. "_ok", wordsAll("So be it") } }) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        words = words + setWords(tt, haveW, DONE, wordsAll("A matter settled"))
    end
    S.rowsOk = true
    if added > 0 or words > 0 then note("added " .. added .. " company messages to the quest table and " .. words .. " entries to its texts") end
    return true
end

-- ---------------------------------------------------------------- the world
local function world()
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local region, people = nil, -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if valid(own) and own:GetFullName() == meName then
                    local n = tonumber(r:getNumTotalPopulation()) or 0
                    if n > people then region, people = r, n end
                end
            end)
        end
    end
    if not region then return nil end
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    return { me = me, meName = meName, region = region, people = people, day = tonumber(tc.daysTotal) or 0,
        month = tonumber(tc.month) or 1, dom = tonumber(tc.dayOfTheMonth) or 1 }
end
local function daysToMonthEnd(w)
    local len = MONTH_LEN[clamp(w.month, 1, 12)] or 30
    return math.max(0, len - w.dom + 1)
end
local function silverOf(w) local ok, v = pcall(function() return w.me.silver end); return ok and tonumber(v) or 0 end
local function wealthOf(w) local ok, v = pcall(function() return w.region.regionalWealth end); return ok and tonumber(v) or 0 end
local function regionName(r) local ok, v = pcall(function() return r.regionName:ToString() end); return ok and v or tr("the next valley") end
local function hasRetinue() return Bridge.retinueUnits ~= nil and #(Bridge.retinueUnits() or {}) > 0 end

-- the company's own name and description from the game's texts (the offer carries only the key)
local function gameWords(key)
    S.wordsCache = S.wordsCache or {}
    -- in the player's language (the row's own column, English when it is empty): cached per language
    local D = Bridge.Domesday
    local lang = (D and D.lang and D.lang()) or "en_US"
    local ck = lang .. "|" .. key
    if S.wordsCache[ck] ~= nil then return S.wordsCache[ck] end
    local function text(r)
        if D and D.rowText then local ok, s = pcall(D.rowText, r); if ok and type(s) == "string" then return s end end
        return r.en_US:ToString()
    end
    local out = false
    pcall(function()
        local t = tableNamed("DT_Translation_MercenaryCompanies.DT_Translation_MercenaryCompanies")
        if not t then return end
        local title, descr = nil, nil
        pcall(function() local r = t:FindRow(key); if r then title = text(r) end end)
        pcall(function() local r = t:FindRow(key .. "_descr"); if r then descr = text(r) end end)
        if title and title ~= "" then out = { title = title, descr = descr } end
    end)
    S.wordsCache[ck] = out
    return out
end
local function bandTitle(name)
    local b = BANDS[name]
    if b then return tr(b.title) end
    local g = gameWords(name)
    return g and tr("the {name}", { name = g.title }) or tr(GENERIC.title)
end

-- The offer as the game holds it now. Read only.
local function readOffer()
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return nil end
    local list = {}
    local arr = eng.availableMercs
    for i = 1, #arr do
        pcall(function()
            local c = arr[i]
            local e = { name = c.Name:ToString(), cost = tonumber(c.cost) or 0, arrivesIn = tonumber(c.arrivesIn) or 0, units = {}, traits = {} }
            pcall(function() local u = c.units; for j = 1, #u do e.units[#e.units + 1] = u[j]:ToString() end end)
            pcall(function() local t = c.traits; for j = 1, #t do e.traits[#e.traits + 1] = t[j]:ToString() end end)
            pcall(function() local r = c.arrivalRegion; if valid(r) then e.region = r.regionName:ToString() end end)
            list[#list + 1] = e
        end)
    end
    return list
end
local function readHired()
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return nil end
    local map = {}
    pcall(function()
        eng.hiredMercs:ForEach(function(k, v)
            pcall(function()
                local c = v:get()
                map[tostring(k:get())] = { name = c.Name:ToString(), cost = tonumber(c.cost) or 0 }
            end)
        end)
    end)
    return map
end
-- Every squad that belongs to a company: companyID -> { squads = { id ... }, owner = "you" | lord's name }.
-- Looks at every person once (about 300): call it seldom.
local function scanCompanySquads(w)
    local sc = FindFirstOf("SquadComponent")
    if not valid(sc) then return {} end
    local ids = {}
    for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
        if valid(u) then pcall(function() local v = tonumber(u.assignedSquadID.Value); if v and v > 0 then ids[v] = true end end) end
    end
    local out = {}
    for id in pairs(ids) do
        pcall(function()
            local q = sc:GetSquad({ Value = id })
            local cid = tonumber(q.companyID) or -1
            if cid < 0 then return end
            local o = out[cid] or { squads = {} }
            out[cid] = o
            o.squads[#o.squads + 1] = id
            if not o.owner then
                local p = q.ownerPawn
                if valid(p) then
                    if p:GetFullName() == w.meName then o.owner = "you"
                    else local ok, n = pcall(function() return p.lordsName:ToString() end); o.owner = ok and n or "another lord" end
                end
            end
        end)
    end
    return out
end
-- How a hired company stands now: men alive, in a fight, kills seen. Squad ids are numbers, looked up afresh.
local function squadState(ids)
    local sc = FindFirstOf("SquadComponent")
    local st = { alive = 0, engaged = false, kills = 0, fleeing = false, found = 0 }
    if not valid(sc) then return st end
    for _, id in ipairs(ids or {}) do
        pcall(function()
            local q = sc:GetSquad({ Value = id })
            if (tonumber(q.companyID) or -1) < 0 then return end
            st.found = st.found + 1
            local arr = q.unitArr
            for j = 1, #arr do
                local u = arr[j]:get()
                if valid(u) and u.dead ~= true then st.alive = st.alive + 1 end
            end
            if q.isEngaged == true then st.engaged = true end
            if tonumber(q.Control) == 3 then st.fleeing = true end
            st.kills = st.kills + #q.killTimes
        end)
    end
    return st
end
-- A short account of the armies in the land, for the scout (read only).
local function scoutReport(w)
    local sc = FindFirstOf("SquadComponent")
    if not valid(sc) then return tr("The scout could make nothing of it.") end
    local ids = {}
    for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
        if valid(u) then pcall(function() local v = tonumber(u.assignedSquadID.Value); if v and v > 0 then ids[v] = (ids[v] or 0) + 1 end end) end
    end
    local groups = {}
    for id in pairs(ids) do
        pcall(function()
            local q = sc:GetSquad({ Value = id })
            local kind = tonumber(q.squadType) or 0
            if kind == 0 or kind == 5 or kind == 6 then return end              -- none, wildlife, merchants
            local who
            if kind == 4 or kind == 7 then who = tr("Bandits")
            else
                local p = q.ownerPawn
                if not valid(p) or p:GetFullName() == w.meName then return end
                local ok, n = pcall(function() return p.lordsName:ToString() end)
                who = ok and n or tr("Another lord")
            end
            local where = tr("the wild country")
            local r = q.currentRegion
            if valid(r) then where = regionName(r) end
            local alive = 0
            local arr = q.unitArr
            for j = 1, #arr do local u = arr[j]:get(); if valid(u) and u.dead ~= true then alive = alive + 1 end end
            if alive == 0 then return end
            local key = who .. "|" .. where
            local g = groups[key] or { who = who, where = where, men = 0, bands = 0 }
            groups[key] = g
            g.men = g.men + alive; g.bands = g.bands + 1
        end)
    end
    local lines = {}
    for _, g in pairs(groups) do lines[#lines + 1] = g end
    table.sort(lines, function(a, b) return a.men > b.men end)
    if #lines == 0 then return tr("The scout has seen no armed men on the roads this month.") end
    local out = {}
    for i = 1, math.min(6, #lines) do
        local g = lines[i]
        out[#out + 1] = g.bands == 1 and tr("{who}: {n} men in 1 band near {where}", { who = g.who, n = g.men, where = g.where })
            or tr("{who}: {n} men in {k} bands near {where}", { who = g.who, n = g.men, k = g.bands, where = g.where })
    end
    return tr("The scout's account:{br}{list}", { list = table.concat(out, "{br}") })
end
local function lordsOf()
    local out = {}
    for _, p in ipairs(FindAllOf("PawnCPP") or {}) do
        if valid(p) and p.isAI == true then
            pcall(function()
                if not p:GetFullName():find("PersistentLevel", 1, true) then return end
                local bandit = false
                local arr = p.traits
                for i = 1, #arr do if arr[i]:ToString() == "bandit" then bandit = true end end
                if not bandit then out[#out + 1] = p end
            end)
        end
    end
    return out
end
local function lordNamed(name)
    for _, p in ipairs(lordsOf()) do
        local ok, n = pcall(function() return p.lordsName:ToString() end)
        if ok and n == name then return p end
    end
    return nil
end

-- ---------------------------------------------------------------- goods and prices
local function itemName(id) return tr(ITEM[id] and ITEM[id][1] or "goods") end
local function inGranary(item)
    S.storeKind = S.storeKind or {}
    local known = S.storeKind[item]
    if known == nil then
        known = FOOD[item] == true
        pcall(function()
            local kind = tonumber(tableNamed("DT_Items.DT_Items"):FindRow(tostring(item)).storageType)
            if kind then known = (kind == 2) end
        end)
        S.storeKind[item] = known
    end
    return known
end
local function storeFor(w, food)
    local kinds, found = food and GRANARIES or STOREHOUSES, nil
    local okr, rn = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if not found and valid(b) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName and kinds[tonumber(b.Data.bType) or -1]) then return end
                if b.Data.constructed == false then return end
                if okr then local reg = b.Region; if valid(reg) and reg:GetFullName() ~= rn then return end end
                found = b
            end)
        end
    end
    return found
end
-- the market's price for one of this item, and what the settlement has of it (both the game's own getters)
local function marketOf(w, item)
    local price, stock = nil, nil
    if w and w.region then
        pcall(function() price = tonumber(w.region:getPriceOfGood(item)) end)
        pcall(function() stock = tonumber(w.region:getStockOfGood(item, false, false)) end)
    end
    if not price or price <= 0 then price = math.max(1, math.floor((ITEM[item] and ITEM[item][2] or 1) * 2 + 0.5)) end
    return price, stock or 0
end
-- Whether goods of this item have somewhere to go: a built storehouse (a granary for food) of yours. Asked once per
-- look (kept on w). A stand-in settlement (companies_dry: no region) counts as having both. Goods with no store are
-- not sold or swapped to you; goods an answer gives you are paid as regional wealth at the market's price, and the
-- answer says so (noStoreGoods).
local function storable(w, item)
    if not (w and w.region) then return true end
    local food = inGranary(item)
    w.storesKnown = w.storesKnown or {}
    local k = food and "granary" or "storehouse"
    if w.storesKnown[k] == nil then w.storesKnown[k] = storeFor(w, food) ~= nil end
    return w.storesKnown[k]
end
local function noStoreGoods(w, o)
    if type(o) ~= "table" or type(o.goods) ~= "table" then return o end
    for id, n in pairs(o.goods) do
        local item = tonumber(id)
        if item and (tonumber(n) or 0) > 0 and not storable(w, item) then
            local price = marketOf(w, item)
            o.goods[id] = nil
            o.asWealth = o.asWealth or {}
            o.asWealth[id] = { n = n, worth = math.max(1, math.floor(n * price + 0.5)), granary = inGranary(item) }
        end
    end
    if next(o.goods) == nil then o.goods = nil end
    return o
end
-- A lot of goods the band would sell: the item your stores lack most, an amount the settlement can pay for.
-- Returns nil when nothing fits (nil, "store": none of the items has a store of yours to go to). pay: "wealth" or "silver".
local function sellLot(w, name, items, factor, r, s, seed, opt)
    opt = opt or {}
    local best, bestScore = nil, -1
    local placed = {}
    for _, item in ipairs(items) do if storable(w, item) then placed[#placed + 1] = item end end
    if #placed == 0 and #items > 0 then return nil, "store" end
    for i, item in ipairs(placed) do
        local price, stock = marketOf(w, item)
        local score = (stock == 0 and 3 or (stock < 10 and 2 or 1)) + unit(seed .. item) * 0.9
        if score > bestScore then best, bestScore = { item = item, price = price, stock = stock }, score end
    end
    if not best then return nil end
    local scarce = best.stock == 0 and 1.15 or 1.0                  -- what you have none of costs more
    local each = best.price * factor * priceFactor(r) * scarce
    -- paying `each` for goods worth `price` gives you price/each per unit paid: keep that near 1
    each = best.price / fairish(best.price / each)
    local qty = opt.qty or math.max(3, math.floor(8 * s + 0.5))
    if not opt.seed and (IS_EDIBLE[best.item] or FOOD[best.item]) then qty = math.max(2, math.floor(qty * (tonumber(CONFIG.FOOD_SCALE) or 1) + 0.5)) end
    local wealth, silver = w and wealthOf(w) or 100, w and silverOf(w) or 100
    local pay, purse = "wealth", wealth
    if wealth < 10 and silver >= 10 then pay, purse = "silver", silver end
    local wanted = qty
    while qty > 2 and qty * each > purse * (opt.share or 0.6) do qty = qty - 1 end
    local total = math.max(1, math.floor(qty * each + 0.5))
    if total > purse then return nil end
    return { item = best.item, qty = qty, total = total, each = each, market = best.price, stock = best.stock, pay = pay,
        trimmed = qty < wanted and wanted or nil }
end
-- A lot of your goods the band would buy. items: what it would take (its wants when not given); skip: an item not to ask for.
local function buyLot(w, name, r, s, seed, items, skip)
    local b = bandOf(name)
    for _, item in ipairs(items or b.wants) do
        local price, stock = marketOf(w, item)
        local qty = math.max(3, math.floor(6 * s + 0.5))
        if item ~= skip and stock >= qty * 2 then
            local winter = (w.month == 12 or w.month <= 2) and 1.2 or 1.0
            local total = math.max(1, math.floor(qty * price * fairish(0.9 * (1 + r / 200) * winter) + 0.5))
            return { item = item, qty = qty, total = total, market = price, stock = stock }
        end
    end
    return nil
end

local function isEarly(w) return w ~= nil and (w.people or 999) < (CONFIG.EARLY_PEOPLE or 0) end
-- How fed the village is: "starving" (food in store for less than half its people, or the game's own food supply
-- empty and no food in store), "short" (less than FOOD_SHORT_PER_HEAD a head), or "fed". Counted from the region's
-- stock of everything people eat; read at most once a game day.
local function hunger(w)
    if not (w and w.region) then return "fed", 0 end
    local c = S.hungerCache
    if c and c.day == w.day and c.key == w.meName then return c.level, c.food end
    local food = 0
    for _, i in ipairs(EDIBLE) do
        local ok, n = pcall(function() return tonumber(w.region:getStockOfGood(i, false, false)) end)
        if ok and n and n > 0 then food = food + n end
    end
    local people = math.max(1, w.people or 1)
    local level = "fed"
    if food < people * 0.5 then level = "starving"
    elseif food < people * (CONFIG.FOOD_SHORT_PER_HEAD or 2) then level = "short" end
    S.hungerCache = { day = w.day, key = w.meName, level = level, food = food }
    return level, food
end
local function hungry(w) return CONFIG.READ_HUNGER ~= false and hunger(w) ~= "fed" end
local function joined(...)
    local out, seen = {}, {}
    for _, list in ipairs({ ... }) do for _, i in ipairs(list or {}) do if not seen[i] then seen[i] = true; out[#out + 1] = i end end end
    return out
end
-- A swap: goods of yours the band would take, for goods of theirs, no purse needed. They take what you have most
-- to spare (keeping at least half your stock, never building stuff: timber, planks and stone are not asked for)
-- and give what your stores lack. A young village gets more for its goods (1.35 against 1.1), and the band's
-- spare tools, shoes and salt are among what it gives. skip: an item the other deals already show.
-- A hungry village (with a granary to put food in) is offered food for its spare goods, and nothing it could eat
-- is asked of it. Outlaw bands drive a harder bargain with a starving village.
local function feedable(w)
    if not hungry(w) then return false end
    w.storesKnown = w.storesKnown or {}                 -- (asked once per look: the same cache as storable)
    if w.storesKnown.granary == nil then w.storesKnown.granary = storeFor(w, true) ~= nil end
    return w.storesKnown.granary
end
local function swapLot(w, name, r, s, seed, skip)
    local b = bandOf(name)
    local early = isEarly(w)
    local need = feedable(w)
    local takes = {}
    for _, i in ipairs(joined(b.wants, SPARE)) do if not (need and IS_EDIBLE[i]) then takes[#takes + 1] = i end end
    local taking = {}
    for _, i in ipairs(takes) do taking[i] = true end
    local best, bestScore = nil, nil
    local gives = need and PROVISIONS or (early and joined(EARLY_GOODS, b.sells) or b.sells)
    local placed = false                                            -- (their goods need a store of yours to go to)
    for _, i in ipairs(gives) do if not taking[i] and i ~= skip and storable(w, i) then placed = true end end
    if not placed then return nil, "store" end
    for _, i in ipairs(gives) do
        if not taking[i] and i ~= skip and storable(w, i) then
            local price, stock = marketOf(w, i)
            local sc = (stock == 0 and 3 or (stock < 10 and 2 or 1)) + unit(seed .. "give" .. i) * 0.9 + ((early and i == 6) and 0.6 or 0)
            if not bestScore or sc > bestScore then best, bestScore = { item = i, price = price, stock = stock }, sc end
        end
    end
    if not best then return nil end
    local t, tWorth = nil, nil
    for _, i in ipairs(takes) do
        if i ~= skip then
            local price, stock = marketOf(w, i)
            local spare = math.floor(stock / 2)
            if spare >= 4 and (not tWorth or spare * price > tWorth) then t, tWorth = { item = i, price = price, stock = stock, spare = spare }, spare * price end
        end
    end
    if not t then return nil end
    local rate = (early and 1.35 or 1.1) * (1 + r / 200)          -- what their goods are worth to you, against yours
    local most = math.max(2, math.floor((early and 5 or 8) * s + 0.5))
    local hard = false
    if need then
        local level = hunger(w)
        most = math.max(most, math.floor((w.people or 10) * (level == "starving" and 0.6 or 0.4) + 0.5))   -- enough to matter
        if level == "starving" and b.temper == "outlaw" then rate = rate * 0.85; hard = true end
    end
    rate = fairish(rate)
    if IS_EDIBLE[best.item] or FOOD[best.item] then most = math.max(2, math.floor(most * (tonumber(CONFIG.FOOD_SCALE) or 1) + 0.5)) end
    local giveQty = math.min(most, math.floor(t.spare * t.price * rate / best.price))
    if giveQty < 1 then return nil end
    local takeQty = math.max(1, math.ceil(giveQty * best.price / (t.price * rate)))
    if takeQty > t.spare then return nil end
    return { take = t.item, takeQty = takeQty, takeStock = t.stock, give = best.item, giveQty = giveQty, giveStock = best.stock,
        early = early, food = need, hard = hard, worthGiven = math.floor(giveQty * best.price + 0.5), worthTaken = math.floor(takeQty * t.price + 0.5) }
end

-- ---------------------------------------------------------------- crooked companies (CONFIG.CROOKED; research\crooked_companies.md)
-- Whether a band is crooked: fixed per band and per save (L.crookSeed is made once and follows the save with the
-- records), a share of CROOKED_SHARE weighted by the band's temper. L.crookForce[name] = true / false overrides it (a
-- test: companies_step crook_force). peek: read only (no seed is made; every band counts as honest until there is one).
-- (mixed: unit() of strings that differ only at the end lie close together, which would make some bands never crooked)
local function mixed(s)
    local h = hash(s)
    for _ = 1, 3 do h = (h * 1103515245 + 12345) % 2147483648 end
    return (math.floor(h / 65536) % 32768) / 32767
end
local function crooked(L, name, peek)
    if not CONFIG.CROOKED or type(L) ~= "table" then return false end
    if type(L.crookForce) == "table" and L.crookForce[name] ~= nil then return L.crookForce[name] == true end
    if not L.crookSeed then
        if peek then return false end
        L.crookSeed = tostring(os.time() % 1000003)
        S.dirty = true
    end
    local share = clamp(tonumber(CONFIG.CROOKED_SHARE) or 0.25, 0, 1)
    if share <= 0 then return false end
    if share >= 1 then return true end
    local p = math.min(0.95, share * (CROOK_TEMPER[bandOf(name).temper] or 1))
    return mixed(L.crookSeed .. "|crook|" .. tostring(name)) < p
end
-- A tell for the band's description this visit (nil: none): a crooked band shows one CROOKED_HINT of its visits, an
-- honest band seems shifty CROOKED_FALSE_HINT of its visits. Stable for a visit (seeded by the day it came).
local function crookHint(L, name, cp, peek)
    if not CONFIG.CROOKED then return nil end
    local bad = crooked(L, name, peek)
    local seed = tostring(name) .. "|hint|" .. tostring(type(cp) == "table" and cp.day or 0) .. "|" .. tostring(L.crookSeed or "")
    local roll, pick = mixed(seed), mixed(seed .. "w")
    if bad then
        if roll < (tonumber(CONFIG.CROOKED_HINT) or 0.75) then return tr(CROOK_HINTS[1 + math.floor(pick * #CROOK_HINTS) % #CROOK_HINTS]) end
    elseif roll < (tonumber(CONFIG.CROOKED_FALSE_HINT) or 0.1) then
        return tr(FALSE_HINTS[1 + math.floor(pick * #FALSE_HINTS) % #FALSE_HINTS])
    end
    return nil
end
-- what a theft took, in words: "-6 Ale, -2 Tools, -15 Regional Wealth"
local function lootWords(took, wealth)
    local bits = {}
    for _, e in ipairs(type(took) == "table" and took or {}) do bits[#bits + 1] = tr("-{n} {item}", { n = e.n, item = itemName(e.item) }) end
    if (tonumber(wealth) or 0) > 0 then bits[#bits + 1] = tr("{n} Regional Wealth", { n = signed(-math.floor(wealth)) }) end
    return table.concat(bits, ", ")
end
-- The bargain was taken (the deal done, exactly as offered): the theft is planned for CROOKED_DAYS_MIN..MAX days on,
-- at the latest the day before the band strikes camp. part: the share of the deal that really happened (a sale whose
-- goods could not all be taken). The band's camp is marked so that it makes no second bargain this visit.
local function markBargain(w, L, name, cp, d, part)
    cp.bargain = { day = w.day, kind = d.kind }
    S.dirty = true
    local gain = math.floor((tonumber(type(d.bargain) == "table" and d.bargain.gain) or 0) * clamp(tonumber(part) or 1, 0, 1) + 0.5)
    if gain <= 0 or not CONFIG.CROOKED then return end
    L.thefts = type(L.thefts) == "table" and L.thefts or {}
    local t = L.thefts[name]
    if type(t) == "table" then
        if not t.done then t.gain = (tonumber(t.gain) or 0) + gain end
        return
    end
    local lo = math.max(1, math.floor(tonumber(CONFIG.CROOKED_DAYS_MIN) or 2))
    local hi = math.max(lo, math.floor(tonumber(CONFIG.CROOKED_DAYS_MAX) or 5))
    local due = w.day + lo + hash(name .. w.day .. "due") % (hi - lo + 1)
    if cp.leave then due = math.min(due, cp.leave - 1) end
    due = math.max(due, w.day + 1)
    L.thefts[name] = { day = w.day, due = due, gain = gain, visit = cp.day }
    note(name .. ": a crooked bargain taken on day " .. w.day .. " (gain about " .. gain .. "); the theft is planned for day " .. due)
end
-- The theft. Goods first: the most valuable stocks in LOOT, at most CROOKED_STOCK_SHARE of one good and at most three
-- kinds, no food while the village is short of it; what they do not cover from the regional wealth, at most
-- CROOKED_WEALTH_SHARE of it. In all CROOKED_THEFT times the bargain's gain, at most CROOKED_CAP_PER_HEAD a person.
-- Only the two writes every deal of this mod makes: region:consumeGood (proven by take_goods, used by every swap and
-- sale) and regionalWealth (every answer); what really went is read back from the stock before and after.
-- dry: nothing is taken, the plan is returned. Returns took ({ item, n } ...), wealth taken, worth in all, the target.
local function steal(w, L, name, t, dry)
    local target = math.floor((tonumber(t.gain) or 0) * clamp(tonumber(CONFIG.CROOKED_THEFT) or 1.5, 0, 5) + 0.5)
    local most = math.max(10, math.floor((w.people or 10) * (tonumber(CONFIG.CROOKED_CAP_PER_HEAD) or 1.5) + 0.5))
    target = math.min(target, most)
    local took, worth, wealthTaken = {}, 0, 0
    if target > 0 then
        local share = clamp(tonumber(CONFIG.CROOKED_STOCK_SHARE) or 0.25, 0, 1)
        local fed = not hungry(w)
        local cands = {}
        for _, i in ipairs(LOOT) do
            if fed or not (IS_EDIBLE[i] or FOOD[i]) then
                local price, stock = marketOf(w, i)
                local can = math.floor((tonumber(stock) or 0) * share)
                if can >= 1 then cands[#cands + 1] = { item = i, price = tonumber(price) or 1, can = can, score = can * (tonumber(price) or 1) } end
            end
        end
        table.sort(cands, function(a, b) return a.score > b.score end)
        for _, c in ipairs(cands) do
            local left = target - worth
            if left <= 0 or #took >= 3 then break end
            local n = math.min(c.can, math.max(1, math.ceil(left / c.price)))
            local gone = 0
            if dry then gone = n
            else
                local store = storeFor(w, inGranary(c.item))           -- (an SMBuildingMaster of yours: a storehouse or granary, built)
                if store and valid(store) then
                    local _, before = marketOf(w, c.item)
                    local ok = pcall(function() w.region:consumeGood(c.item, math.floor(n), store, false, true, false) end)
                    local _, after = marketOf(w, c.item)
                    if ok then gone = math.max(0, math.min(n, (tonumber(before) or 0) - (tonumber(after) or 0))) end
                end
            end
            if gone > 0 then took[#took + 1] = { item = c.item, n = gone }; worth = worth + gone * c.price end
        end
        local left = math.floor(target - worth + 0.5)
        if left > 0 then
            local have = math.floor(tonumber(wealthOf(w)) or 0)
            local n = math.min(left, math.floor(have * clamp(tonumber(CONFIG.CROOKED_WEALTH_SHARE) or 0.15, 0, 1)))
            if n > 0 then
                if dry then wealthTaken = n
                else
                    pcall(function() w.region.regionalWealth = math.floor(have - n) end)
                    wealthTaken = math.max(0, have - math.floor(tonumber(wealthOf(w)) or have))
                end
                worth = worth + wealthTaken
            end
        end
    end
    worth = math.floor(worth + 0.5)
    if not dry then
        t.done, t.doneDay, t.target = true, w.day, target
        t.took, t.wealth, t.worth = took, wealthTaken, worth
        S.dirty = true
        note(name .. ": the crooked band stole " .. (worth > 0 and lootWords(took, wealthTaken) or "nothing (nothing worth taking)") .. " on day " .. w.day ..
            " (worth about " .. worth .. ", target " .. target .. ", the bargain's gain " .. tostring(t.gain) .. ")")
    end
    return took, wealthTaken, worth, target
end
-- Found out: the band has gone. Remembered (h.stole, h.stolen: the history line says it from now on, and the band is
-- announced on its next visit, so that it can be kept out), a line in the company log. Returns what went, in words
-- (nil when nothing could be taken).
local function discover(w, L, name, t)
    if type(L.thefts) == "table" then L.thefts[name] = nil end
    S.dirty = true
    local band = bandTitle(name)
    if (tonumber(t.worth) or 0) <= 0 then
        logLine(L, w.day, tr("{Band} left; nothing of yours went with them", { Band = cap(band) }))
        return nil
    end
    local h = history(L, name)
    h.stole = (h.stole or 0) + 1
    h.stolen = (h.stolen or 0) + t.worth
    h.lastStole = w.day
    local list = lootWords(t.took, t.wealth)
    logLine(L, w.day, tr("{Band} robbed you before they left: {list} (worth about {n}; their bargain gained you about {gain})",
        { Band = cap(band), list = list, n = t.worth, gain = tostring(t.gain) }))
    return list
end
-- The band is leaving (or has been hired): a theft not yet done is done now, and found out. Returns the list in
-- words, or nil (no theft planned, or nothing taken).
local function crookLeaving(w, L, name)
    local t = type(L.thefts) == "table" and L.thefts[name] or nil
    if type(t) ~= "table" or not CONFIG.CROOKED then return nil end
    if not t.done then steal(w, L, name, t, false) end
    return discover(w, L, name, t)
end
-- every full look: a theft whose day has come; one whose band is gone without the leaving above seeing it (records
-- put back by a load ...) is done and found out (the log only). Switched off: every theft planned is forgotten.
local function crookTick(w, L)
    if type(L.thefts) ~= "table" then return end
    if not CONFIG.CROOKED then
        if next(L.thefts) ~= nil then note("crooked companies switched off: the thefts planned are forgotten") end
        L.thefts = nil
        S.dirty = true
        return
    end
    for name, t in pairs(L.thefts) do
        if type(t) ~= "table" then L.thefts[name] = nil
        else
            local cp = L.camp[name]
            if not t.done and (not cp or w.day >= (tonumber(t.due) or 0)) then
                steal(w, L, name, t, false)
                if cp and (tonumber(t.worth) or 0) > 0 then cp.robbed = w.day end
            end
            if not cp then discover(w, L, name, t) end
        end
    end
end

-- ---------------------------------------------------------------- when a band camps by you (STAY_DAYS / AWAY_DAYS / MAX_CAMPS)
-- Each band has its own schedule, kept in the save's records: L.nextVisit[name] is the first day it may camp by you
-- again. Every length is a seeded roll (the band, what is rolled, its visit number, and L.visitSeed made once per save),
-- so a look never rolls again. Only the camp follows this schedule; the game's offer and its hiring are not touched.
-- (one table, not a local each: the chunk is near Lua's 200 locals)
local Visit = {}
function Visit.seed(L)
    if not L.visitSeed then L.visitSeed = tostring(os.time() % 1000003); S.dirty = true end
    return L.visitSeed
end
function Visit.roll(L, name, what, n, lo, hi)
    lo, hi = math.floor(lo), math.floor(hi)
    if hi < lo then hi = lo end
    local r = mixed(Visit.seed(L) .. "|visit|" .. tostring(name) .. "|" .. tostring(what) .. "|" .. tostring(n))
    return math.min(hi, lo + math.floor(r * (hi - lo + 1)))
end
function Visit.stayRange()
    local lo = clamp(math.floor(tonumber(CONFIG.STAY_DAYS_MIN) or 7), 1, 365)
    return lo, math.max(lo, math.floor(tonumber(CONFIG.STAY_DAYS_MAX) or 10))
end
function Visit.awayRange()
    local lo = clamp(math.floor(tonumber(CONFIG.AWAY_DAYS_MIN) or 45), 0, 3650)
    return lo, math.max(lo, math.floor(tonumber(CONFIG.AWAY_DAYS_MAX) or 60))
end
function Visit.most() return math.max(0, math.floor(tonumber(CONFIG.MAX_CAMPS) or 2)) end
function Visit.count(L) local n = 0; for _ in pairs(L.camp) do n = n + 1 end; return n end
-- the first day a band may camp by you: on first sight (no record yet) a staggered day, so that the bands do not all
-- come together
function Visit.next(L, name, day)
    L.nextVisit = type(L.nextVisit) == "table" and L.nextVisit or {}
    if tonumber(L.nextVisit[name]) == nil then
        local _, awayMax = Visit.awayRange()
        L.nextVisit[name] = day + Visit.roll(L, name, "first", 0, 0, awayMax)
        S.dirty = true
    end
    return tonumber(L.nextVisit[name])
end
-- a visit is over (struck camp, left the offer, or hired): away for a seeded AWAY_DAYS before the next
function Visit.over(L, name, day, n)
    L.nextVisit = type(L.nextVisit) == "table" and L.nextVisit or {}
    local lo, hi = Visit.awayRange()
    L.nextVisit[name] = day + Visit.roll(L, name, "away", n or 0, lo, hi)
    S.dirty = true
end
-- whether a band in the offer starts a visit today: its time away is over, there is room, and its stay (rolled now)
-- ends before the turn of the month, when the game may take it out of its offer. Returns the stay in days, or nil and why.
function Visit.starts(w, L, name, n)
    if w.day < Visit.next(L, name, w.day) then return nil, "away" end
    if Visit.count(L) >= Visit.most() then return nil, "no room" end
    local lo, hi = Visit.stayRange()
    local stay = math.min(Visit.roll(L, name, "stay", n, lo, hi), daysToMonthEnd(w) - 1)   -- (shortened to fit, never under the least)
    if stay < lo then return nil, "too near the turn of the month" end
    return stay
end

-- ---------------------------------------------------------------- the offer over the months (2026-12-13)
-- THE QUESTION. Another mod (Mercenary Refresh) rolls the offer again each month because, its author says, in game
-- 0.8.117 a company that was hired and let go never comes back on offer. Should this plugin roll the offer by a rule?
-- WHAT IS KNOWN:
--   * The game rolls the offer itself on the first day of every month. Read live on 2026-11-30 (its notice stood in
--     the log for eleven month starts, and one turn was watched: two bands picked again, one gone, one new), and the
--     monthly step in the game's program calls the roll (read 2026-12-13).
--   * The roll remembers nothing but who is in pay now (read from the program 2026-12-13, untested in play): every
--     row of the company table that is not wip, not questOnly and not in the game's list of hired companies at that
--     moment may be drawn; up to three are, no row twice in one roll. There is no list of "hired once". A company
--     dismissed the game's own way (the army panel's dismissal, an unpaid company that fled, a lord's own "no use
--     for them") leaves the hired list at once, so it may be drawn at the very next turn of the month.
--   * What does stay out, for as long as it lasts: a company a lord keeps in his pay (the other lords draw on the
--     same nine ordinary companies as the player, so a lord with a large army thins the offer for everybody), and
--     a record left in the hired list when a mod sent a company's squads home one by one, which the game itself
--     never does. Either would look like "they never come back".
--   * engine:rerollMercenaries() IS that same roll. Called again it draws another three from the same pool by the
--     same rules: it cannot bring back a company the game's own roll leaves out. And each call puts one more "New
--     Mercenary Companies available" notice in the player's log.
-- SO NO RULE HERE ROLLS THE OFFER: the game does it already, every month, for the player and the other lords alike,
-- and a second roll would add a notice and nothing else. What this part does:
--   * It counts, in the records only (plain Lua on what the look reads anyway: no new game call, no message, nothing
--     the player sees): the turns of the month seen and whether the offer was another one after each; and for each
--     company that left somebody's pay, the day it left and the day it was first seen on offer, or hired, again.
--   * companies_step { step = "look_offers" }: read only, safe at any time. The game's two lists as plain numbers
--     (no name is read from an entry) beside those counts. One look in a long game says whether the reported fault
--     exists there, and whether a hired record with no squad left is the cause.
--   * companies_step { step = "reroll_once", go = true }: the roll by hand, once, for a watched test.
-- PROVEN.REROLL: true once reroll_once has passed with the player watching. Nothing reads it but the status: no rule
-- waits behind it. It is kept so that the status says the call is unwatched.
-- (one table, not a local each: the chunk is near Lua's 200 locals)
local Pool = {
    PROVEN = { REROLL = false },
    ORDINARY = 9,       -- the rows of the company table a roll may draw from: 11 rows, two of them questOnly (read live
                        -- 2026-11-30; a number from our notes, not read again here)
}
-- the counts of one map, in its records. peek: for a read-only look, nothing is made in the records
function Pool.rec(L, peek)
    local p = L.pool
    if type(p) ~= "table" then
        p = {}
        if not peek then L.pool = p end
    end
    p.turns, p.changed, p.same, p.empty = tonumber(p.turns) or 0, tonumber(p.changed) or 0, tonumber(p.same) or 0, tonumber(p.empty) or 0
    p.away = type(p.away) == "table" and p.away or {}
    return p
end
-- One look's counting, from observe before it changes anything. now: name -> the offer; hired: id -> { name, cost };
-- before: the names on offer at the last look (nil at the first look of a map); turned: the month turned since then.
function Pool.watch(L, day, now, hired, before, turned)
    local p = Pool.rec(L)
    if turned and type(before) == "table" then
        local was, same, n = {}, true, 0
        for _, name in ipairs(before) do if type(name) == "string" then was[name] = true end end
        for name in pairs(now) do n = n + 1; if not was[name] then same = false end end
        for name in pairs(was) do if not now[name] then same = false end end
        p.turns = p.turns + 1
        if n == 0 then p.empty = p.empty + 1 elseif same then p.same = p.same + 1 else p.changed = p.changed + 1 end
        p.lastTurn, p.lastCount = day, n
        for _, a in pairs(p.away) do
            if type(a) == "table" and not a.back then a.turns = (tonumber(a.turns) or 0) + 1 end
        end
        S.dirty = true
    end
    -- a company that left somebody's pay and is on offer again, or in pay again (it was on offer in between). Not
    -- on the day it left: a company can only come back through a roll.
    for name, a in pairs(p.away) do
        if type(a) == "table" and not a.back and day > (tonumber(a.left) or day) then
            local how = now[name] and "on offer" or nil
            if not how then
                for _, c in pairs(hired) do if c.name == name then how = "hired again" end end
            end
            if how then
                a.back, a.how = day, how
                p.returned = (tonumber(p.returned) or 0) + 1
                logLine(L, day, bandTitle(name) .. " are " .. how .. ", " .. (day - a.left) .. " days after they left " ..
                    (a.by == "you" and "your service" or "a lord's service"))
            end
        end
    end
end
-- a company's service has ended (observe): from now on it is watched for on the offer
function Pool.left(L, name, day, owner)
    if type(name) ~= "string" or name == "" then return end
    local p = Pool.rec(L)
    local old = p.away[name]
    p.away[name] = { left = day, by = owner == "you" and "you" or "a lord", times = (type(old) == "table" and tonumber(old.times) or 0) + 1 }
    p.let = (tonumber(p.let) or 0) + 1
    S.dirty = true
end

-- ---------------------------------------------------------------- answers and their effects
local function render(spec, s)
    local o = {}
    if spec.silver then o.silver = r5(spec.silver * s) end
    if spec.wealth then o.wealth = r5(spec.wealth * s) end
    for _, k in ipairs({ "influence", "favour", "name", "lords", "retinue", "regard", "flag", "scout", "welcome", "bar" }) do if spec[k] ~= nil then o[k] = spec[k] end end
    if spec.goods then o.goods = {}; for id, n in pairs(spec.goods) do o.goods[tostring(id)] = n end end
    if spec.take then o.take = {}; for id, n in pairs(spec.take) do o.take[tostring(id)] = n end end
    if spec.chance then
        o.chance = { p = spec.chance.p, good = render(spec.chance.good or {}, s), bad = render(spec.chance.bad or {}, s),
            goodText = spec.chance.goodText and tr(spec.chance.goodText), badText = spec.chance.badText and tr(spec.chance.badText) }
    end
    return o
end
local function summary(o)
    local bits = {}
    if o.silver and o.silver ~= 0 then bits[#bits + 1] = tr("{n} Silver", { n = signed(o.silver) }) end
    if o.wealth and o.wealth ~= 0 then bits[#bits + 1] = tr("{n} Regional Wealth", { n = signed(o.wealth) }) end
    for id, n in pairs(o.goods or {}) do bits[#bits + 1] = tr("+{n} {item}", { n = n, item = itemName(tonumber(id)) }) end
    for id, e in pairs(o.asWealth or {}) do
        local a = { n = e.n, item = itemName(tonumber(id)), worth = e.worth }
        bits[#bits + 1] = e.granary and tr("no granary: {n} {item} paid as {worth} Regional Wealth", a) or tr("no storehouse: {n} {item} paid as {worth} Regional Wealth", a)
    end
    for id, n in pairs(o.take or {}) do bits[#bits + 1] = tr("-{n} {item}", { n = n, item = itemName(tonumber(id)) }) end
    if o.influence then bits[#bits + 1] = tr("{n} Influence", { n = signed(o.influence) }) end
    if o.favour then bits[#bits + 1] = tr("{n} King's Favour", { n = signed(o.favour) }) end
    if o.lords then bits[#bits + 1] = o.lords > 0 and tr("the other lords approve") or tr("the other lords disapprove") end
    -- (your good name lives in the diplomacy plugin: without it, nothing would happen, so nothing is said)
    if o.name and Bridge.diplomacyGoodName then bits[#bits + 1] = o.name > 0 and tr("good for your name") or tr("bad for your name") end
    if o.retinue then bits[#bits + 1] = tr("the retinue learns") end
    if o.regard and o.regard ~= 0 then bits[#bits + 1] = o.regard > 0 and tr("the company thinks better of you") or tr("the company thinks worse of you") end
    return bits
end
local function labelOf(label, o, hint)
    local bits = summary(o)
    if hint then bits[#bits + 1] = tr(hint) end
    if #bits == 0 then return tr(label) end
    return tr(label) .. " (" .. table.concat(bits, ", ") .. ")"
end
local function affordable(w, o)
    if o.silver and o.silver < 0 and silverOf(w) < -o.silver then return false end
    if o.wealth and o.wealth < 0 and wealthOf(w) < -o.wealth then return false end
    if o.take and not CONFIG.BUY_FROM_YOU then return false end
    for id, n in pairs(o.take or {}) do local _, stock = marketOf(w, tonumber(id)); if stock < n then return false end end
    return true
end
local function holdings(w, a, b)
    local function touches(k)
        for _, o in ipairs({ a, b }) do
            if o and (o[k] or (o.chance and (o.chance.good[k] or o.chance.bad[k]))) then return true end
        end
        return false
    end
    local bits = {}
    if touches("silver") then bits[#bits + 1] = tr("<h>{n} SILVER</> in your treasury", { n = silverOf(w) }) end
    if touches("wealth") then bits[#bits + 1] = tr("<h>{n} REGIONAL WEALTH</>", { n = wealthOf(w) }) end
    if #bits == 0 then return "" end
    return tr("{br}{br}You have {list}.", { list = table.concat(bits, ", ") })
end

-- o: a rendered answer, name: the company it concerns. opts.here: settled at the camp's dialog (a scout's report is
-- shown there, not sent as a note). Returns what was done, in words (did.report: the scout's report, if any).
local function apply(w, L, o, name, opts)
    local did = {}
    -- goods out of your stores first, measured (region:consumeGood says nothing back: the stock is read before and
    -- after; proven by companies_step take_goods). What the answer pays for them comes in proportion to what really
    -- left the stores, and nothing of the answer happens when nothing could be taken.
    if o.take and CONFIG.BUY_FROM_YOU then
        local part = 1
        for id, n in pairs(o.take) do
            local item, want = tonumber(id), math.floor(tonumber(n) or 0)
            if item and want > 0 then
                local _, before = marketOf(w, item)
                local store = storeFor(w, inGranary(item))
                pcall(function() w.region:consumeGood(item, want, store, false, true, false) end)
                local _, after = marketOf(w, item)
                local taken = math.max(0, math.min(want, (tonumber(before) or 0) - (tonumber(after) or 0)))
                if taken > 0 then did[#did + 1] = tr("-{n} {item}", { n = taken, item = itemName(item) }) end
                part = math.min(part, taken / want)
            end
        end
        if part <= 0 then return did end
        if part < 1 then
            local scaled = {}
            for k, v in pairs(o) do scaled[k] = v end
            if (tonumber(o.silver) or 0) > 0 then scaled.silver = math.floor(o.silver * part + 0.5) end
            if (tonumber(o.wealth) or 0) > 0 then scaled.wealth = math.floor(o.wealth * part + 0.5) end
            o = scaled
        end
    end
    if o.silver and o.silver ~= 0 then
        local n = o.silver
        if n < 0 then n = -math.min(-n, math.max(0, silverOf(w))) end
        if n ~= 0 then pcall(function() w.me:changeSilver(n) end); did[#did + 1] = tr("{n} Silver", { n = signed(n) }) end
    end
    if o.wealth and o.wealth ~= 0 then
        local have = wealthOf(w)
        local now = math.max(0, have + o.wealth)
        if now ~= have then pcall(function() w.region.regionalWealth = math.floor(now) end); did[#did + 1] = tr("{n} Regional Wealth", { n = signed(now - have) }) end
    end
    for id, n in pairs(o.goods or {}) do
        local item = tonumber(id)
        local store = item and storeFor(w, inGranary(item)) or nil
        if store and n > 0 then
            pcall(function() store:addToInventory({ Type = item, amt = math.floor(n) }) end)
            did[#did + 1] = tr("+{n} {item}", { n = n, item = itemName(item) })
        elseif n > 0 then
            -- (the store went between the offer and now: paid as regional wealth at the market's price)
            local have = wealthOf(w)
            local worth = math.max(1, math.floor(n * (item and marketOf(w, item) or 1) + 0.5))
            pcall(function() w.region.regionalWealth = math.floor(have + worth) end)
            did[#did + 1] = tr("+{n} Regional Wealth (no store for the {item})", { n = worth, item = itemName(item) })
        end
    end
    -- goods with no store of yours, already said so on the answer (noStoreGoods): their worth at the market's price
    for id, e in pairs(o.asWealth or {}) do
        local worth = math.floor(tonumber(type(e) == "table" and e.worth) or 0)
        if worth > 0 then
            local have = wealthOf(w)
            pcall(function() w.region.regionalWealth = math.floor(have + worth) end)
            did[#did + 1] = tr("+{n} Regional Wealth (no store for the {item})", { n = worth, item = itemName(tonumber(id)) })
        end
    end
    -- Influence and King's Favour stop at 0: what is said is what really changed
    if o.influence and o.influence ~= 0 then
        local before = 0
        pcall(function() before = math.floor(tonumber(w.me.influence) or 0) end)
        local now = math.max(0, math.floor(before + o.influence))
        pcall(function() w.me.influence = now end)
        if now ~= before then did[#did + 1] = tr("{n} Influence", { n = signed(now - before) }) end
    end
    if o.favour and o.favour ~= 0 then
        local before = 0
        pcall(function() before = math.floor(tonumber(w.me.kingsFavour) or 0) end)
        local now = math.max(0, math.floor(before + o.favour))
        pcall(function() w.me.kingsFavour = now end)
        if now ~= before then did[#did + 1] = tr("{n} King's Favour", { n = signed(now - before) }) end
    end
    if o.lords and o.lords ~= 0 then
        local n = 0
        for _, lord in ipairs(lordsOf()) do pcall(function() w.me:changeRelations(lord, o.lords + 0.0) end); n = n + 1 end
        if n > 0 then did[#did + 1] = n == 1 and tr("{n} friendship with 1 lord", { n = signed(o.lords) }) or tr("{n} friendship with {k} lords", { n = signed(o.lords), k = n }) end
    end
    if o.lord and o.lord.name then
        local lord = lordNamed(o.lord.name)
        if lord then pcall(function() w.me:changeRelations(lord, (o.lord.delta or 0) + 0.0) end); did[#did + 1] = tr("{n} friendship with {lord}", { n = signed(o.lord.delta or 0), lord = o.lord.name }) end
    end
    if o.name and o.name ~= 0 and Bridge.diplomacyGoodName then
        pcall(function() Bridge.diplomacyGoodName(o.name) end)
        did[#did + 1] = tr("{n} to your good name", { n = signed(o.name) })
    end
    if o.retinue and o.retinue ~= 0 and Bridge.retinueGrant then
        local ok, n = pcall(Bridge.retinueGrant, o.retinue)
        if ok and (tonumber(n) or 0) > 0 then did[#did + 1] = n == 1 and tr("+{n} experience for 1 retainer", { n = o.retinue }) or tr("+{n} experience for {k} retainers", { n = o.retinue, k = n }) end
    end
    if name then
        local h = history(L, name)
        h.lastDealt = w.day
        if o.regard and o.regard ~= 0 then h.goodwill = (h.goodwill or 0) + o.regard end
        if o.welcome then h.welcomed = (h.welcomed or 0) + 1; if L.camp[name] then L.camp[name].welcomed = true end end
        if o.bar then h.barred = (h.barred or 0) + 1; if L.camp[name] then L.camp[name].barred = true end end
        if o.tradeValue then h.traded = (h.traded or 0) + o.tradeValue end
        if o.follower then h.followers = (h.followers or 0) + 1 end
        if o.flag and L.camp[name] then L.camp[name][o.flag] = true end
        S.dirty = true
    end
    if o.scout then
        -- a paid report is never lost: shown at once in the camp's dialog, or a note that is kept until it has been shown
        -- (addNote, messages); and always in the company log
        local ok, text = pcall(scoutReport, w)
        text = ok and text or tr("The scout could make nothing of it.")
        did.report = text
        logLine(L, w.day, "the scout's report: " .. tostring(text):gsub("{br}", "; "))
        if not (opts and opts.here) then addNote(L, { title = tr("What the scout saw"), text = text, name = name, keep = true }) end
    end
    return did
end

-- ---------------------------------------------------------------- the messages
-- Each returns a prepared message { kind, tag, name, title, text, a, b, la, lb, silent, silentWords, silentText } or nil.
local function finish(m, w, quietWords)
    m.tag = PREFIX .. m.kind
    m.la = labelOf(m.aLabel, m.a, m.aHint)
    m.lb = labelOf(m.bLabel, m.b, m.bHint)
    m.silentWords = quietWords or tr("the chance passes")
    m.text = m.text .. (w and holdings(w, m.a, m.b) or "") .. tr("{br}{br}Left unanswered for {n} days: {what}.", { n = CONFIG.ANSWER_WITHIN_DAYS, what = m.silentWords })
    return m
end
local function unitsWords(units)
    local counts, order = {}, {}
    for _, u in ipairs(units or {}) do
        local wd = UNIT_WORDS[u] or "men"
        if not counts[wd] then counts[wd] = 0; order[#order + 1] = wd end
        counts[wd] = counts[wd] + 1
    end
    local bits = {}
    for _, wd in ipairs(order) do
        bits[#bits + 1] = counts[wd] == 1 and tr("a unit of {units}", { units = tr(wd) }) or tr("{n} units of {units}", { n = counts[wd], units = tr(wd) })
    end
    if #bits == 0 then return tr("men of every kind") end
    if #bits == 1 then return bits[1] end
    return andList(bits)
end
-- the captain's price (with a leading space, as it follows a sentence; the dialog strips it), and what the hire would
-- bring besides: the old friend's price (returned second: the rebate promised, kept on the camp as cp.backShown and
-- paid at the hire) and the ill will of the lords who had them lately (ill: illLords; ILL_FRIENDSHIP each, at the hire)
local function offerLine(name, cost, r, ill)
    if cost <= 0 then return "", 0 end
    local share = CONFIG.REBATE and rebateShare(r) or 0
    local back = share > 0 and r5(cost * share) or 0
    local line
    if back > 0 then
        line = tr("Their captain asks {n} silver a month; for an old friend he would hand back {back} silver of the first month's pay.", { n = cost, back = back })
    elseif r <= -30 then line = tr("Their captain asks {n} silver a month, and says plainly he would sooner serve anyone else.", { n = cost })
    else line = tr("Their captain asks {n} silver a month.", { n = cost }) end
    if type(ill) == "table" and #ill > 0 then
        line = line .. " " .. (#ill == 1 and tr("If you hire them, {lord} will take it ill ({n} friendship).", { lord = ill[1], n = signed(ILL_FRIENDSHIP) })
            or tr("If you hire them, {lords} will take it ill ({n} friendship with each).", { lords = andList(ill), n = signed(ILL_FRIENDSHIP) }))
    end
    return " " .. line, back
end
local function prepArrive(w, L, c)
    local h = history(L, c.name)
    local r = regardOf(h, w.day)
    local band = bandTitle(c.name)
    local g = gameWords(c.name)
    local cpa = L.camp[c.name]
    local stay = math.max(1, (tonumber(cpa and cpa.leave) or (w.day + daysToMonthEnd(w))) - w.day)   -- (the visit's own end)
    local b = bandOf(c.name)
    local sells, wants = {}, {}
    for _, i in ipairs(b.sells) do sells[#sells + 1] = itemName(i) end
    for _, i in ipairs(b.wants) do wants[#wants + 1] = itemName(i) end
    local folk = {}
    for _, f in ipairs(b.followers) do folk[#folk + 1] = tr(FOLLOWERS[f].who) end
    local a = { Band = cap(band), band = band, where = c.region or tr("the edge of your lands"), units = unitsWords(c.units), n = stay }
    local tell = crookHint(L, c.name, L.camp[c.name])                -- (crooked companies: a tell, now and then)
    local price, back = offerLine(c.name, c.cost, r, illLords(h, w.day))
    if L.camp[c.name] then L.camp[c.name].backShown, L.camp[c.name].termsShown = back, true end   -- (paid as told, at the hire)
    local text = (stay == 1 and tr("{Band} have pitched their tents at {where}: {units}. They mean to stay about 1 day.", a)
            or tr("{Band} have pitched their tents at {where}: {units}. They mean to stay about {n} days.", a)) ..
        price .. (g and g.descr and ("{br}{br}" .. g.descr) or "") .. (tell and (" " .. tell) or "") ..
        "{br}{br}" .. tr("{history} They {regard}.", { history = historyLine(h, w.day), regard = regardWords(r) }) ..
        tr("{br}{br}With them come {folk}. Their quartermaster has {sells} to sell, and is short of {wants}. (They can be hired from the army panel, as ever.)",
            { folk = andList(folk), sells = andList(sells), wants = andList(wants, "or") })
    local m = { kind = "arrive", name = c.name, title = tr("{Band} make camp at {where}", { Band = cap(band), band = band, where = c.region or tr("your border") }), text = text,
        aLabel = "Send for their captain", bLabel = "Keep them out of the village",
        a = { welcome = true, regard = 1 }, b = { bar = true, regard = -3 } }
    if CONFIG.CAMP_VISIBLE then m.aHint = "they move their tents near the village" end
    if r <= -30 then m.a = { welcome = true } ; m.aHint = "they may not deal with you" end
    return finish(m, nil, tr("they keep to their camp, and nobody comes to trade"))
end
local function prepLeave(w, L, name, cp, s)
    local h = history(L, name)
    local band = bandTitle(name)
    -- (the visit's own end; hiring is the game's own, camped or not, so nothing is said of it here)
    local left = math.max(0, (tonumber(cp and cp.leave) or (w.day + daysToMonthEnd(w))) - w.day)
    local a = { Band = cap(band), band = band, n = left }
    local text = (left == 1 and tr("{Band} are mending harness and counting heads: they strike camp in 1 day and take the road.", a)
            or tr("{Band} are mending harness and counting heads: they strike camp in {n} days and take the road.", a)) ..
        "{br}{br}" .. historyLine(h, w.day)
    local m = { kind = "leave", name = name, title = left == 1 and tr("{Band} strike camp in 1 day", a) or tr("{Band} strike camp in {n} days", a), text = text,
        aLabel = "Wish them good speed", bLabel = "Settle their score at the alehouse",
        a = { regard = 1 }, b = { silver = -r5(10 * s), regard = 3 } }
    return finish(m, w, tr("they go without farewell"))
end
local function prepTrade(w, L, name, cp, s)
    local h = history(L, name)
    local r = regardOf(h, w.day)
    if r <= -30 then return nil end
    local band = bandTitle(name)
    local seed = name .. w.day
    local lot = sellLot(w, name, bandOf(name).sells, 0.85, r, s, seed)
    if not lot then return nil end
    local la = { band = band, n = lot.qty, item = itemName(lot.item), total = lot.total, each = string.format("%.1f", lot.each), market = lot.market, stock = lot.stock }
    local text = (lot.pay == "silver" and tr("The quartermaster of {band} has {n} {item} to sell for {total} silver, about {each} each where the market asks {market}.", la)
            or tr("The quartermaster of {band} has {n} {item} to sell for {total} regional wealth, about {each} each where the market asks {market}.", la)) ..
        (lot.stock == 0 and tr(" Your stores have none, and he knows it.") or tr(" Your stores hold {stock}.", la))
    local a = { goods = { [tostring(lot.item)] = lot.qty }, regard = 1, tradeValue = lot.total }
    if lot.pay == "silver" then a.silver = -lot.total else a.wealth = -lot.total end
    local m = { kind = "trade", name = name, title = tr("The quartermaster of {band} sells {item}", la), text = text,
        aLabel = "Buy them", bLabel = "Not today", a = a, b = {} }
    return finish(m, w)
end
-- a follower's offer before it is dressed as a message (the camp's dialog shows it as it is)
local function followerOffer(w, L, name, cp, s, which)
    local h = history(L, name)
    local r = regardOf(h, w.day)
    if r <= -30 then return nil end
    local band = bandTitle(name)
    local f = FOLLOWERS[which]
    if not f then return nil end
    if f.needs == "retinue" and not hasRetinue() then return nil end
    local text = tr(f.text, { band = band, Band = cap(band) })
    local a
    if f.lot then
        local lot, whyNot = sellLot(w, name, f.lot.items, f.lot.factor, r, s, name .. which .. w.day)
        if not lot then return nil, whyNot end
        local la = { text = text, n = lot.qty, item = itemName(lot.item), total = lot.total, market = lot.market }
        if lot.pay == "silver" then
            text = lot.stock == 0 and tr("{text} {n} {item} for {total} silver (the market asks {market} each; your stores have none).", la)
                or tr("{text} {n} {item} for {total} silver (the market asks {market} each).", la)
        else
            text = lot.stock == 0 and tr("{text} {n} {item} for {total} regional wealth (the market asks {market} each; your stores have none).", la)
                or tr("{text} {n} {item} for {total} regional wealth (the market asks {market} each).", la)
        end
        a = { goods = { [tostring(lot.item)] = lot.qty }, regard = f.regard or 1, tradeValue = lot.total, follower = true }
        if lot.pay == "silver" then a.silver = -lot.total else a.wealth = -lot.total end
        if f.extra then for k, v in pairs(f.extra) do a[k] = v end end
    else
        local cost = r5(f.cost * s * priceFactor(r))
        a = { regard = 1, follower = true }
        for k, v in pairs(f.effect or {}) do a[k] = v end
        if silverOf(w) >= cost then a.silver = -cost elseif wealthOf(w) >= cost then a.wealth = -cost else return nil end
        if f.note then text = text .. " " .. tr(f.note) end
    end
    local m = { kind = "follow", name = name, which = which, title = cap(tr(f.title, { band = band, Band = cap(band) })), text = text,
        aLabel = f.label, bLabel = "Send him away", a = a, b = {} }
    -- (the fence's lords = -1 is certain, and the answer already says "the other lords disapprove": no "may" hint)
    return m
end
local function prepFollower(w, L, name, cp, s, which)
    local m = followerOffer(w, L, name, cp, s, which)
    return m and finish(m, w) or nil
end
local function prepCamp(w, L, name, cp, s, which)
    local ev = CAMP[which]
    if not ev then return nil end
    local band = bandTitle(name)
    local m = { kind = "camp", name = name, campEvent = which, title = tr(ev.title), text = tr(ev.text, { band = band, Band = cap(band) }),
        aLabel = ev.a.label, bLabel = ev.b.label, aHint = ev.a.hint, bHint = ev.b.hint, a = noStoreGoods(w, render(ev.a, s)), b = noStoreGoods(w, render(ev.b, s)) }
    if which == "fever" and cp.surgeon then
        -- the barber-surgeon is about: the fever cannot reach the village
        m.b.chance = nil
        m.bHint = "the barber-surgeon keeps it in the camp"
        m.text = m.text .. tr(" Their barber-surgeon, whom you paid, has the sick apart already.")
    end
    local quiet = tr("the chance passes")
    if ev.silent == "b" then m.silent = m.b; quiet = tr("as if you chose \"{label}\"", { label = tr(ev.b.label) })
    elseif type(ev.silent) == "table" then m.silent = noStoreGoods(w, render(ev.silent, s)); m.silentText = ev.silent.text and tr(ev.silent.text)
        local bits = summary(m.silent); quiet = tr(ev.silent.label) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or "") end
    return finish(m, w, quiet)
end
-- ---------------------------------------------------------------- the player's lists (as mod_events)
local function questState(w, tag)
    local shown, accepted = false, false
    pcall(function() local arr = w.me.proposedQuests; for i = 1, #arr do if arr[i].Name:ToString() == tag then shown = true end end end)
    pcall(function() local arr = w.me.quests; for i = 1, #arr do if arr[i].Name:ToString() == tag then shown = true; accepted = true end end end)
    return shown, accepted
end
local function retire(w, tag)
    local n = 0
    for _, list in ipairs({ "quests", "proposedQuests" }) do
        pcall(function()
            local arr = w.me[list]
            for i = 1, #arr do
                local q = arr[i]
                if q.Name:ToString() == tag then
                    if list == "quests" then q.status = 2 end
                    q.Name = DONE
                    n = n + 1
                end
            end
        end)
    end
    return n
end
function Bridge.companiesAnswered(name, which)
    if tostring(name):sub(1, #PREFIX) ~= PREFIX then return end
    S.answers = S.answers or {}
    S.answers[tostring(name)] = which
end
local function registerHooks()
    if S.hooked or S.hookError then return end
    local ok, e = pcall(function()
        RegisterHook("/Script/ManorLords.PawnCPP:acceptQuest", function(self, quest)
            pcall(function() local n = quest:get().Name:ToString(); if Bridge.companiesAnswered then Bridge.companiesAnswered(n, "a") end end)
        end)
        RegisterHook("/Script/ManorLords.PawnCPP:refuseQuest", function(self, quest)
            pcall(function() local n = quest:get().Name:ToString(); if Bridge.companiesAnswered then Bridge.companiesAnswered(n, "b") end end)
        end)
    end)
    if ok then S.hooked = true else S.hookError = tostring(e) end
end
local MSG = "/Game/UI/Elements/MessageFullscreen.MessageFullscreen_C"
local function dress(wd)
    for _, n in ipairs({ "Button_Accept", "Button_Decline", "choiceA", "choiceB", "MD_NaviAutoButton_Accept", "MD_NaviAutoButton_Decline" }) do
        pcall(function() local b = wd[n]; if valid(b) then b:SetToolTipText(FText("")) end end)
    end
    pcall(function() local t = wd.timeLeft_HB; if valid(t) then t:SetVisibility(1) end end)
end
function Bridge.companiesMessageBuilt(wd)
    if not valid(wd) then return end
    local ok, n = pcall(function() return wd.Quest.Name:ToString() end)
    if ok and type(n) == "string" and n:sub(1, #PREFIX) == PREFIX then dress(wd) end
end
local function sweepMessages()
    for _, m in ipairs(FindAllOf("MessageFullscreen_C") or {}) do pcall(Bridge.companiesMessageBuilt, m) end
end
Bridge.companiesSweep = sweepMessages
local function hookMessage()
    if S.msgHooked or S.msgHookError then return end
    if not valid(StaticFindObject(MSG .. ":Construct")) then return end
    local ok, e = pcall(function()
        RegisterHook(MSG .. ":Construct", function(self)
            pcall(function()
                if Bridge.featureOn and not Bridge.featureOn("companies") then return end
                if Bridge.companiesMessageBuilt then Bridge.companiesMessageBuilt(self:get()) end
                Bridge.after(300, function() if Bridge.companiesSweep then Bridge.companiesSweep() end end)   -- game thread
            end)
        end)
    end)
    if ok then S.msgHooked = true else S.msgHookError = tostring(e) end
end
-- For the message scrolls (mod_popups could call this beside Bridge.eventScrollStale): a scroll of ours that no longer waits.
local function companiesScrollStale(name)
    name = tostring(name or "")
    if name:sub(1, #PREFIX) ~= PREFIX then return false end
    local ok, stale = pcall(function()
        local L = levelData(Bridge.levelName())
        return not (L.pending and L.pending.tag == name)
    end)
    return ok and stale == true
end
local function director()
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return nil end
    local d = nil
    pcall(function() d = eng.questDirector end)
    return valid(d) and d or nil
end
local function raise(w, tag)
    local dir = director()
    if not dir then return false end
    local stale = retire(w, tag)
    if stale > 0 then Bridge.log("companies: put away " .. stale .. " old entries named " .. tag .. " first") end
    Bridge.log("companies: asking the director to raise " .. tag)
    local ok, res = pcall(function() return dir:startQuestFromPreset(FName(tag), w.me, {}, w.region, true, -1) end)
    return ok and res ~= false
end
local function eventsBusy(level)
    local busy = false
    pcall(function() local L = Bridge.G.events.data.levels[level]; busy = L.pending ~= nil end)
    return busy
end

-- ---------------------------------------------------------------- watching the offer and the hired companies
local function hiredByName(hired, name)
    for id, c in pairs(hired) do if c.name == name then return id end end
    return nil
end
local function queueHas(L, kind, name)
    for _, q in ipairs(L.queue) do if q.kind == kind and q.name == name then return true end end
    return L.pending ~= nil and L.pending.kind == kind and L.pending.name == name
end
local function enqueue(L, item)
    if not CONFIG.RAISE then return end                         -- watching only: nothing is asked
    if not queueHas(L, item.kind, item.name) then L.queue[#L.queue + 1] = item; S.dirty = true end
end
local function notable(L, name, day)
    if CONFIG.ANNOUNCE == "all" then return true end
    if CONFIG.ANNOUNCE ~= "notable" then return false end
    if L.lastAnnounceMonth == L.monthKey then return false end
    local h = history(L, name)
    if (h.visits or 0) <= 1 then return true end                     -- the first time they come
    if (h.hired or 0) > 0 or (h.barred or 0) > 0 or (h.stole or 0) > 0 or next(h.lords) ~= nil then return true end
    return (day - (tonumber(h.lastAnnounced) or -9999)) > 300       -- or not announced for most of a year
end

local function observe(w, L)
    local offer, hired = readOffer(), readHired()
    if not offer or not hired then return end
    local day = w.day
    local monthKey = tostring(day - w.dom)                        -- the same for every day of a month
    local monthTurn = L.monthKey ~= nil and L.monthKey ~= monthKey
    L.monthKey = monthKey
    local now = {}
    for _, c in ipairs(offer) do now[c.name] = c end
    local first = type(L.lastOffer) ~= "table"                -- the first look at this map: what is already hired is not a new hire
    -- the offer over the months (Pool, above): counted in the records only, on what was read just now
    do
        local okp, ep = pcall(Pool.watch, L, day, now, hired, L.lastOffer, monthTurn)
        S.poolError = (not okp) and tostring(ep) or nil
    end
    -- (the step reroll_once rolled the offer by hand since the last look: the names that are gone from the list now
    -- were not hired away, so this one look does not ask who took them. Never set in ordinary play.)
    local ownRoll = S.ownRoll == true
    S.ownRoll = nil
    -- An offer that is gone BEFORE the month turned (2026-12-13; records only, no message). The game takes an offer
    -- off its list when somebody hires it, and by what was read in the game's code that day (untested) the other
    -- lords hire from this same list. So: which names were on the list at the last look and are not now. A new entry
    -- of that name in the game's list of hired companies is that hire (marked offerTaken on its service below); who
    -- hired it shows as soon as its squads stand (the scan further down: the entry itself is read for its name and
    -- cost only), and the log line then says that it came off your offer list. gone: name -> true, later "taken".
    local gone = nil
    if not first and not monthTurn and not ownRoll then
        for _, name in ipairs(L.lastOffer) do
            if type(name) == "string" and not now[name] then gone = gone or {}; gone[name] = true end
        end
    end

    -- camps from before the visit schedule (they stayed until the turn of the month): kept, but for at most
    -- STAY_DAYS_MAX more days
    for _, cp in pairs(L.camp) do
        if not cp.visit then
            local _, hi = Visit.stayRange()
            cp.visit = true
            cp.leave = math.min(tonumber(cp.leave) or day, day + hi)
            S.dirty = true
        end
    end
    -- a camped company that has stayed its days (cp.leave), or is no longer in the offer (hired by someone, or gone):
    -- it strikes camp. Either way the same departure (the farewell note, a crooked band's theft found out, deliveries
    -- under way settled as the camp is gone), then it stays away for a while (visitOver).
    for name, cp in pairs(L.camp) do
        if not now[name] or day >= (tonumber(cp.leave) or day) then
            local h = history(L, name)
            local id = (not now[name]) and hiredByName(hired, name) or nil
            -- crooked companies: a theft still to come is done as they go, and found out now that they have gone
            local okc, robbed = pcall(crookLeaving, w, L, name)
            if not okc then S.crookError = tostring(robbed); robbed = nil end
            local told = false
            if id and not L.service[id] then
                -- (termsShown / backShown: the hire's terms as the camp's price line last told them, kept for the hire)
                L.service[id] = { name = name, day = day, cost = cp.cost, owner = "?", silverBefore = L.lastSilver, menStart = 0, alive = 0, kills = 0, months = 0,
                    termsShown = cp.termsShown, backShown = cp.backShown }
                if gone and gone[name] then L.service[id].offerTaken = day; gone[name] = "taken" end
                if L.ended then L.ended[id] = nil end
                S.needScan = true
            else
                if not cp.hired then h.passedOver = (h.passedOver or 0) + 1 end
                -- (a band whose "strike camp in N days" message was shown has said its farewell: no second note,
                -- unless there is a theft to tell)
                if cp.announced and CONFIG.RAISE and (robbed or not cp.warned) then
                    -- (the theft is told in this note, which comes anyway: no message of its own)
                    local ga = { Band = cap(bandTitle(name)), where = cp.region or tr("the edge of your lands"), list = robbed }
                    addNote(L, { title = tr("{Band} have gone", ga), text = tr("{Band} struck camp and took the road out of {where}. They may pass this way again another season.", ga) ..
                        (robbed and tr("{br}{br}When their fires were cold, your reeve counted the stores: goods had gone missing while they were camped here ({list}), and the tracks led after them. Their bargain was bait.", ga) or ""), name = name })
                    told = robbed ~= nil
                end
                logLine(L, day, bandTitle(name) .. " struck camp and left")
            end
            if robbed and not told and CONFIG.CROOKED_NOTE_ALONE then
                local ra = { Band = cap(bandTitle(name)), list = robbed }
                addNote(L, { title = tr("{Band} robbed you", ra), text = tr("{Band} have gone from their camp, and goods have gone from your stores with them ({list}). Their bargain was bait.", ra), name = name })
            end
            h.lastLeft = day
            L.camp[name] = nil
            Visit.over(L, name, day, h.visits)
            -- whatever of theirs still waits in the queue is gone with them
            for i = #L.queue, 1, -1 do if L.queue[i].name == name and L.queue[i].kind ~= "note" then table.remove(L.queue, i) end end
            S.dirty = true
        end
    end
    -- a company in the offer, not camped: it makes camp by you only when its time away is over and there is room
    -- (visitStarts); else it is only on the game's own list, where it can be hired as ever. Hiring never makes a camp.
    local due = {}
    for name, c in pairs(now) do
        local quest = false
        for _, t in ipairs(c.traits) do if t == "questOnly" then quest = true end end
        if not quest then
            local cp = L.camp[name]
            if cp then
                -- (the game's price and soldiers as they are now: they may change when the game offers them again)
                if (tonumber(c.cost) or 0) > 0 then cp.cost = c.cost end
                if type(c.units) == "table" and #c.units > 0 then cp.units = c.units end
                cp.region = c.region or cp.region
            else
                due[#due + 1] = { name = name, at = Visit.next(L, name, day) }
            end
        end
    end
    table.sort(due, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.name < b.name end)
    for _, e in ipairs(due) do
        local name, c = e.name, now[e.name]
        local h = history(L, name)
        local stay = Visit.starts(w, L, name, (h.visits or 0) + 1)
        if stay then
            h.visits = (h.visits or 0) + 1
            h.lastSeen = day
            L.camp[name] = { day = day, region = c.region, cost = c.cost, units = c.units, leave = day + stay, visit = true,
                nextTrade = day + 2 }
            local cp = L.camp[name]
            if CONFIG.RAISE and notable(L, name, day) then
                cp.announced = true
                h.lastAnnounced = day
                L.lastAnnounceMonth = monthKey
                enqueue(L, { kind = "arrive", name = name })
            elseif CONFIG.RAISE and CONFIG.CAMP_VISIBLE and (h.welcomed or 0) > 0 and (h.barred or 0) == 0 and (h.stole or 0) == 0 and regardOf(h, day) >= 4 then
                -- an old acquaintance not worth a message comes up to the village as before, without asking (records
                -- only). quiet: a visit that was not announced sends no trade, follower or camp-life messages either
                -- (they are at the tents); the one note saying where the tents stand is all it sends (campTick).
                cp.welcomed, cp.quiet = true, true
            end
            logLine(L, day, bandTitle(name) .. " made camp at " .. tostring(c.region) .. " (" .. c.cost .. " silver a month) for " .. stay .. " days")
            S.dirty = true
        end
    end
    -- companies hired before we were watching
    for id, c in pairs(hired) do
        if not L.service[id] and not (L.ended and L.ended[id] == c.name) then
            L.service[id] = { name = c.name, day = day, cost = c.cost, owner = "?", early = first, menStart = 0, alive = 0, kills = 0, months = 0 }
            if gone and gone[c.name] then L.service[id].offerTaken = day; gone[c.name] = "taken" end
            S.needScan = true
        end
    end
    -- (an offer gone before the month turned with no new hire of that name in the game's list: said once in the
    -- records, so that a look at them shows whether that ever happens. It is in L.lastOffer no longer after this look.)
    if gone then
        for name, v in pairs(gone) do
            if v == true then logLine(L, day, bandTitle(name) .. " are off the offer list before the month turned; no new hire of them shows in the game's list") end
        end
    end
    -- a service no longer in the game's list: it has ended
    for id, sv in pairs(L.service) do
        if not hired[id] then
            local h = history(L, sv.name)
            local how
            if sv.owner == "you" then
                local served = day - (sv.day or day)
                -- unpaid: gone at a turn of the month (or within 3 days of it) when the treasury, as it stood just BEFORE
                -- the turn (the look before it: the game takes the month's pay at the turn), could not pay them. A band
                -- dismissed early in a month that was paid for is not "unpaid".
                local nearTurn = monthTurn or (sv.lastMonthTurn and day - sv.lastMonthTurn <= 3)
                local turnSilver = monthTurn and L.lastSilver or sv.silverAtTurn
                local word = nil
                if (sv.alive or 0) == 0 and (sv.menStart or 0) > 0 then how = tr("destroyed"); h.destroyed = (h.destroyed or 0) + 1
                elseif nearTurn and turnSilver ~= nil and turnSilver < (sv.cost or 0) then how = tr("unpaid"); h.unpaid = (h.unpaid or 0) + 1
                    -- word gets about (said in the note below: only with messages on, as the note is)
                    if CONFIG.RAISE and Bridge.diplomacyGoodName and pcall(Bridge.diplomacyGoodName, -2) then word = -2 end
                elseif served < 25 then how = tr("dismissed early"); h.dismissedEarly = (h.dismissedEarly or 0) + 1
                else how = tr("dismissed") end
                h.lastDealt = day
                local sa = { Band = cap(bandTitle(sv.name)), how = how, days = served, n = sv.months or 0, fights = sv.fights or 0, lost = sv.lost or 0 }
                -- (sv.months: the turns of the month seen while in your service: "served", not "paid")
                local text = sv.months == 1 and tr("{Band} have left your service ({how}) after {days} days: 1 month served, {fights} fights, {lost} men lost.", sa)
                    or tr("{Band} have left your service ({how}) after {days} days: {n} months served, {fights} fights, {lost} men lost.", sa)
                if word then text = text .. " " .. tr("Word gets about: {n} to your good name.", { n = signed(word) }) end
                addNote(L, { title = tr("{Band} leave your service", sa), text = text, name = sv.name })
                logLine(L, day, text)
            else
                logLine(L, day, bandTitle(sv.name) .. " left the service of " .. tostring(sv.owner))
            end
            L.ended = L.ended or {}
            L.ended[id] = sv.name
            pcall(Pool.left, L, sv.name, day, sv.owner)       -- (records only: watched for on the offer from now on)
            L.service[id] = nil
            S.dirty = true
        end
    end
    -- who hired them, and how the player's are faring
    local anyMine = false
    for _, sv in pairs(L.service) do if sv.owner == "?" or sv.owner == "you" then anyMine = true end end
    if S.needScan or (anyMine and (S.ticksSinceScan or 0) >= 20) then
        S.needScan = false
        S.ticksSinceScan = 0
        local found = scanCompanySquads(w)
        for id, sv in pairs(L.service) do
            local f = found[tonumber(id)]
            if f then
                sv.squads = f.squads
                if sv.owner == "?" and f.owner then
                    sv.owner = f.owner
                    local h = history(L, sv.name)
                    if f.owner == "you" then
                        if not sv.early then
                            local rBefore = regardOf(h, day)            -- (before this hire raises it: what the price line showed)
                            h.hired = (h.hired or 0) + 1
                            h.lastDealt = day
                            local cp = L.camp[sv.name]
                            if cp then cp.hired = true end
                            local paid = (sv.silverBefore and (sv.silverBefore - silverOf(w))) or nil
                            if paid and paid > 0 then S.learnedHireCost = { company = sv.name, offer = sv.cost, silverTaken = paid, day = day } end
                            -- The hire's terms as the camp's price line told them (offerLine: the arrival message or the
                            -- camp's dialog; sv.termsShown), and only then: the old friend's price, from the regard as it
                            -- stood BEFORE this hire (the line showed that one) and never less than the line last promised;
                            -- and the ill will of the lords who had them lately, as the line said. A band hired from the
                            -- game's own screen without its terms having been told: neither (the history still learns of it).
                            local back = 0
                            if sv.termsShown and hireTermsTold() then
                                if CONFIG.REBATE and (sv.cost or 0) > 0 then
                                    back = math.max(r5((sv.cost or 0) * rebateShare(rBefore)), math.floor(tonumber(sv.backShown) or 0))
                                end
                                if back > 0 then
                                    pcall(function() w.me:changeSilver(back) end)
                                    addNote(L, { title = tr("An old friend's price"), text = tr("The captain of {band} remembers you, and hands back {n} silver of the first month's hire.", { band = bandTitle(sv.name), n = back }), name = sv.name })
                                end
                                for _, lord in ipairs(illLords(h, day)) do
                                    local p = lordNamed(lord)
                                    if p then pcall(function() w.me:changeRelations(p, ILL_FRIENDSHIP + 0.0) end); logLine(L, day, lord .. " takes it ill that you hired " .. bandTitle(sv.name)) end
                                end
                            end
                            logLine(L, day, "you hired " .. bandTitle(sv.name) .. (back > 0 and (" (" .. back .. " silver handed back)") or ""))
                        end
                    else
                        h.lords[f.owner] = h.lords[f.owner] or { times = 0 }
                        h.lords[f.owner].times = (h.lords[f.owner].times or 0) + 1
                        h.lords[f.owner].last = day
                        -- (offerTaken: this hire took the band off the offer list in the middle of a month; the
                        -- records say who it was. Records only: no note, nothing queued.)
                        if sv.offerTaken then h.lords[f.owner].offTheOffer = (h.lords[f.owner].offTheOffer or 0) + 1 end
                        logLine(L, day, f.owner .. " hired " .. bandTitle(sv.name) ..
                            (sv.offerTaken and (" (they came off your offer list on day " .. tostring(sv.offerTaken) .. ", before the month turned)") or ""))
                    end
                    S.dirty = true
                end
            end
        end
    else
        S.ticksSinceScan = (S.ticksSinceScan or 0) + 1
    end
    for id, sv in pairs(L.service) do
        if sv.owner == "you" and sv.squads then
            local st = squadState(sv.squads)
            if st.found > 0 then
                local h = history(L, sv.name)
                if (sv.menStart or 0) == 0 then sv.menStart = st.alive; sv.alive = st.alive; sv.kills = st.kills end
                if st.alive < (sv.alive or 0) then
                    local d = sv.alive - st.alive
                    h.menLost = (h.menLost or 0) + d
                    sv.lost = (sv.lost or 0) + d
                end
                sv.alive = st.alive
                if st.kills > (sv.kills or 0) then h.kills = (h.kills or 0) + (st.kills - sv.kills) end
                sv.kills = st.kills
                if st.engaged and not sv.fight then
                    sv.fight = { day = day, alive = st.alive }
                elseif sv.fight and not st.engaged then
                    sv.calm = (sv.calm or 0) + 1
                    if sv.calm >= 3 then
                        local fell = (sv.fight.alive or 0) - st.alive
                        local won = st.alive > 0 and fell < (sv.fight.alive or 0) / 2 and not st.fleeing
                        h.fights = (h.fights or 0) + 1
                        sv.fights = (sv.fights or 0) + 1
                        if won then h.won = (h.won or 0) + 1 else h.lost = (h.lost or 0) + 1 end
                        logLine(L, day, bandTitle(sv.name) .. " fought for you: " .. (won and "held the field" or "were beaten") .. ", " .. math.max(0, fell) .. " men lost")
                        sv.fight, sv.calm = nil, nil
                    end
                end
                if st.engaged then sv.calm = 0 end
                S.soft = true      -- (a fight's end is logged, which writes; the running counts wait for the next write)
            end
            if monthTurn then
                sv.months = (sv.months or 0) + 1
                sv.lastMonthTurn = day
                sv.silverAtTurn = L.lastSilver                         -- the treasury just before the turn (for "unpaid")
                local h = history(L, sv.name)
                h.months = (h.months or 0) + 1
                h.lastDealt = day
                S.dirty = true
            end
        end
    end
    -- warnings and offers for the camps
    for name, cp in pairs(L.camp) do
        local left = (cp.leave or day) - day
        -- once per visit
        if cp.announced and not cp.warned and not cp.hired and left <= CONFIG.WARN_DAYS and left >= 1 then
            cp.warned = true
            enqueue(L, { kind = "leave", name = name })
        end
        -- a camp standing by the village keeps its trade and followers there (a click on the tents), not in messages:
        -- the player already has too many messages (2026-12-05)
        local atCamp = CONFIG.CAMP_VISIBLE and CONFIG.CAMP_CLICK and not CONFIG.CAMP_OFFERS_BY_MESSAGE and type(cp.site) == "table" and cp.site.x ~= nil
        if cp.welcomed and not cp.barred and not cp.hired and left > 1 and atCamp then
            cp.followerDone = true
            cp.nextTrade = math.max(cp.nextTrade or day, day + CONFIG.TRADE_EVERY_DAYS)
        end
        if cp.welcomed and not cp.barred and not cp.hired and not cp.quiet and left > 1 then
            if CONFIG.FOLLOWERS and not cp.followerDone and day >= (cp.day or day) + 3 then
                cp.followerDone = true
                local list = bandOf(name).followers
                enqueue(L, { kind = "follow", name = name, which = list[1 + hash(name .. (cp.day or 0)) % #list] })
            end
            if CONFIG.TRADE and day >= (cp.nextTrade or day) then
                cp.nextTrade = day + CONFIG.TRADE_EVERY_DAYS
                enqueue(L, { kind = "trade", name = name })
            end
            if CONFIG.CAMP_EVENTS and not cp.eventDone and day >= (cp.day or day) + 6 then
                cp.eventDone = true
                local h = history(L, name)
                local r = regardOf(h, day)
                local chance = 0.5 + (r < 0 and 0.2 or 0) + (bandOf(name).temper == "rowdy" and 0.15 or 0) - (bandOf(name).temper == "disciplined" and 0.2 or 0)
                if unit(name .. day .. "camp") < chance then
                    local list = bandOf(name).camp
                    enqueue(L, { kind = "camp", name = name, which = list[1 + hash(name .. day) % #list] })
                end
            end
        end
    end
    L.lastSilver = silverOf(w)
    local list = {}
    for name in pairs(now) do list[#list + 1] = name end
    L.lastOffer = list
    -- (what a look only refreshes is written at the turn of the day, with the next real change, before a save of the
    -- game (records.flush) or at stop; it used to write the whole file at every look)
    if L.lastOfferDay ~= day then S.dirty = true else S.soft = true end
    L.lastOfferDay = day
end

-- ---------------------------------------------------------------- the message queue
local ORDER = { leave = 1, arrive = 2, note = 3, follow = 4, trade = 5, camp = 6 }
local prepareOne
local function prepare(w, L, item, s)
    local m = prepareOne(w, L, item, s)
    -- a choice between two things the settlement cannot pay for is no choice: it is not asked
    if m and not affordable(w, m.a) and not affordable(w, m.b) then return nil end
    return m
end
prepareOne = function(w, L, item, s)
    local cp = L.camp[item.name]
    if item.kind == "arrive" then
        if not cp then return nil end
        return prepArrive(w, L, { name = item.name, cost = cp.cost or 0, units = cp.units, region = cp.region })
    elseif item.kind == "leave" then return cp and prepLeave(w, L, item.name, cp, s) or nil
    elseif item.kind == "trade" then return cp and prepTrade(w, L, item.name, cp, s) or nil
    elseif item.kind == "follow" then
        if cp and type(cp.followersUsed) == "table" and cp.followersUsed[item.which] then return nil end   -- hired already at the camp
        return cp and prepFollower(w, L, item.name, cp, s, item.which) or nil
    elseif item.kind == "camp" then return cp and prepCamp(w, L, item.name, cp, s, item.which) or nil end
    return nil
end
-- a gamble's outcome, the same for an answer and for silence: the good or the bad side, with the base answer's
-- regard / welcome / bar. Returns what was done (words), the outcome's text, and whether it went well.
local function gamble(w, L, p, o, level)
    local good = unit(level .. p.tag .. tostring(p.day)) < (tonumber(o.chance.p) or 0.5)
    local res = good and o.chance.good or o.chance.bad
    for _, k in ipairs({ "regard", "welcome", "bar" }) do if o[k] ~= nil and res[k] == nil then res[k] = o[k] end end
    return apply(w, L, res, p.name), good and o.chance.goodText or o.chance.badText, good
end
local function settle(w, L, p, first, level)
    local o = first and p.a or p.b
    local label = first and p.la or p.lb
    if not affordable(w, o) then
        addNote(L, { title = p.title, text = tr("When it came to paying, the means were no longer there. Nothing came of it."), name = p.name })
        logLine(L, w.day, p.title .. ": you chose \"" .. label .. "\", but could no longer pay for it")
        return
    end
    -- (a follower is marked as having done his work only once he is paid: one that could not be paid is still there)
    if p.kind == "follow" and first then
        o.follower = true
        local cp = L.camp[p.name]
        if cp and p.which then cp.followersUsed = type(cp.followersUsed) == "table" and cp.followersUsed or {}; cp.followersUsed[p.which] = true end
    end
    if o.chance then
        local did, said, good = gamble(w, L, p, o, level)
        addNote(L, { title = p.title, text = said, name = p.name })
        logLine(L, w.day, p.title .. ": you chose \"" .. label .. "\". It went " .. (good and "well" or "badly") .. (#did > 0 and (": " .. table.concat(did, ", ")) or ""))
    else
        local did = apply(w, L, o, p.name)
        logLine(L, w.day, p.title .. ": you chose \"" .. label .. "\"" .. (#did > 0 and (": " .. table.concat(did, ", ")) or ""))
    end
    S.settled = (S.settled or 0) + 1
end
local function messages(w, L, level)
    local day = w.day
    local p = L.pending
    if p then
        hookMessage()
        pcall(sweepMessages)
        local shown, accepted = questState(w, p.tag)
        local heard = S.answers and S.answers[p.tag] or nil
        if shown then p.seen = true end
        local gone = p.name and p.kind ~= "note" and p.kind ~= "leave" and not L.camp[p.name]
        if not p.seen then
            if day - (p.day or day) >= 2 then
                L.pending = nil; S.dirty = true; logLine(L, day, "a message could not be shown (" .. tostring(p.title) .. ")")
                -- a kept note (paid for) goes back to wait, a few times at most
                if p.kind == "note" and p.keep and (p.tries or 0) < 3 then
                    table.insert(L.notes, 1, { title = p.title, text = p.text, name = p.name, keep = true, tries = (p.tries or 0) + 1 })
                end
            end
        elseif not (accepted or heard) and (gone or day - (p.day or day) > (p.kind == "note" and NOTE_DAYS or CONFIG.ANSWER_WITHIN_DAYS)) then
            L.pending = nil; S.dirty = true
            retire(w, p.tag)
            if S.answers then S.answers[p.tag] = nil end
            if gone then logLine(L, day, tostring(p.title) .. ": the camp left before you answered")
            elseif p.silent and next(p.silent) ~= nil then
                -- silence "as if you chose" a gamble (fever: "Close the road") rolls it as that answer would
                local did, said
                if p.silent.chance then did, said = gamble(w, L, p, p.silent, level) else did = apply(w, L, p.silent, p.name) end
                local text = tr("No answer was given. {text}", { text = said or p.silentText or "" }) .. (#did > 0 and (" (" .. table.concat(did, ", ") .. ")") or "")
                addNote(L, { title = p.title, text = text, name = p.name })
                logLine(L, day, tostring(p.title) .. ": no answer, " .. tostring(p.silentWords))
            else
                logLine(L, day, tostring(p.title) .. ": no answer; " .. tostring(p.silentWords or "the chance passed"))
            end
        elseif accepted or heard then
            local first = accepted or heard == "a"
            L.pending = nil
            S.dirty = true
            if S.answers then S.answers[p.tag] = nil end
            retire(w, p.tag)
            if p.kind ~= "note" then settle(w, L, p, first, level) end
        end
        return
    end
    if day < (L.nextMsgDay or 0) then return end
    if w.people < CONFIG.MIN_PEOPLE then return end
    if eventsBusy(level) then return end                          -- one message of the mod at a time
    local s = clamp(w.people / 40, 0.5, 3) * CONFIG.SCALE
    -- notes first if nothing more urgent waits
    table.sort(L.queue, function(x, y) return (ORDER[x.kind] or 9) < (ORDER[y.kind] or 9) end)
    local m = nil
    while #L.queue > 0 and not m do
        local item = table.remove(L.queue, 1)
        if item.kind ~= "leave" and #L.notes > 0 and (ORDER[item.kind] or 9) > ORDER.note then
            table.insert(L.queue, 1, item)
            break
        end
        local ok, res = pcall(prepare, w, L, item, s)
        if ok and res then m = res elseif not ok then S.prepError = tostring(res) end
        S.dirty = true
    end
    if not m and #L.notes > 0 then
        local n = table.remove(L.notes, 1)
        m = { kind = "note", tag = NOTE, name = n.name, title = n.title, text = n.text, keep = n.keep, tries = n.tries }
        S.dirty = true
    end
    if not m then return end
    local words = msgWords(m)
    pcall(writeWords, words)
    if S.answers then S.answers[m.tag] = nil end
    if raise(w, m.tag) then
        m.day, m.words = day, words
        L.pending = m
        L.nextMsgDay = day + (m.kind == "note" and 1 or CONFIG.MIN_GAP_DAYS)
        S.raised = (S.raised or 0) + 1
    else
        logLine(L, day, "the director would not raise " .. tostring(m.title))
        L.nextMsgDay = day + 1
    end
    S.dirty = true
end

-- ---------------------------------------------------------------- the visible camp and its dialog
-- company_camp.lua is loaded from here (not a module of its own: it is part of this feature, gated by the same
-- contract and switches, ticked by this tick) and loaded again whenever its text changes.
local CAMP_FILE = Bridge.dir .. "plugins/companies/camp.lua"       -- (Scripts/company_camp.lua until it moved here)
local Camp = nil
local DIALOG_SECONDS = 120          -- a dialog left alone this long closes by itself
local function campLib()
    local text = Bridge.readFile(CAMP_FILE)
    if not text then S.campLoadError = "company_camp.lua is missing"; return Camp end
    if Camp and text == S.campText then return Camp end
    local chunk, err = load(text, "=company_camp", "t", _ENV)
    if not chunk then S.campLoadError = tostring(err); return Camp end
    local ok, lib = pcall(chunk)
    if ok and type(lib) == "table" then Camp, S.campText, S.campLoadError = lib, text, nil
    else S.campLoadError = tostring(lib) end
    return Camp
end
local function scaleOf(w) return clamp(w.people / 40, 0.5, 3) * CONFIG.SCALE end
local function dialogClose()
    S.dlg = nil
    if Camp then pcall(Camp.ui.hide, "dialog") end
end
local function hoverHide()
    S.hoverName = nil
    if Camp then pcall(Camp.ui.hide, "hover") end
end
-- feature or camp switched off: every camp the mod made this session comes down, the widgets go
local function campOff()
    S.dlg, S.hoverName = nil, nil
    if not Camp then campLib() end
    if not (Camp and Camp.any()) then return end
    local n = Camp.strikeAll()
    if n > 0 then note("took down " .. n .. " pieces of company camps (the camp or the feature was switched off)") end
end
local function costWords(a)
    local bits = {}
    if a.silver and a.silver < 0 then bits[#bits + 1] = tr("{n} silver", { n = -a.silver }) end
    if a.wealth and a.wealth < 0 then bits[#bits + 1] = tr("{n} regional wealth", { n = -a.wealth }) end
    return #bits > 0 and table.concat(bits, ", ") or tr("free")
end
-- The quartermaster's deals for the dialog, each at most once in TRADE_EVERY_DAYS: buy (their goods for your purse),
-- swap (your goods for theirs), sell (your goods for regional wealth). Returns the list (may be empty) and lines
-- saying why a kind is not offered now.
local function dealWait(cp, kind, day)
    cp.deals = type(cp.deals) == "table" and cp.deals or {}
    local last = cp.deals[kind]
    if last and day < last + CONFIG.TRADE_EVERY_DAYS then return last + CONFIG.TRADE_EVERY_DAYS - day end
    return 0
end
-- The bargain of a crooked band (CONFIG.CROOKED): one a visit, among the Trade page's deals. Either its goods far under
-- the market (CROOKED_BUY_AT) or yours bought far over it (CROOKED_SELL_AT), whichever the band's seed prefers and the
-- stores allow. It is a deal of kind "buy" or "sell", so it is paid, given (and with CART_DELIVERIES carried) exactly as
-- those are; bargain = { gain = what it gives you over the market } is what the theft is measured against.
local function bargainBuy(w, name, s, seed)
    local b = bandOf(name)
    local items = feedable(w) and joined(PROVISIONS, b.sells) or joined(b.sells, EARLY_GOODS)
    local best, bestScore = nil, nil
    for _, item in ipairs(items) do
        if storable(w, item) then                                   -- (goods need a store of yours to go to)
            local price, stock = marketOf(w, item)
            local sc = (stock == 0 and 3 or (stock < 10 and 2 or 1)) + unit(seed .. "buy" .. item) * 0.9
            if not bestScore or sc > bestScore then best, bestScore = { item = item, price = price, stock = stock }, sc end
        end
    end
    if not best then return nil end
    local each = best.price * clamp(tonumber(CONFIG.CROOKED_BUY_AT) or 0.5, 0.05, 1)
    local qty = math.max(4, math.floor(12 * s + 0.5))
    if IS_EDIBLE[best.item] or FOOD[best.item] then qty = math.max(3, math.floor(qty * (tonumber(CONFIG.FOOD_SCALE) or 1) + 0.5)) end
    local wealth, silver = wealthOf(w), silverOf(w)
    local pay, purse = "wealth", wealth
    if wealth < 10 and silver >= 10 then pay, purse = "silver", silver end
    while qty > 3 and qty * each > purse * 0.6 do qty = qty - 1 end
    local total = math.max(1, math.floor(qty * each + 0.5))
    if total > purse then return nil end
    local gain = math.floor(qty * best.price - total + 0.5)
    if gain < 3 then return nil end
    return { kind = "buy", item = best.item, qty = qty, total = total, each = each, market = best.price, stock = best.stock, pay = pay, gain = gain }
end
local function bargainSell(w, name, s, seed)
    local b = bandOf(name)
    local qty = math.max(4, math.floor(8 * s + 0.5))
    local short = hungry(w)
    for _, item in ipairs(joined(b.wants, SPARE)) do
        if not (short and (IS_EDIBLE[item] or FOOD[item])) then
            local price, stock = marketOf(w, item)
            if stock >= qty * 2 then
                local total = math.max(1, math.floor(qty * price * math.max(1, tonumber(CONFIG.CROOKED_SELL_AT) or 1.6) + 0.5))
                local gain = math.floor(total - qty * price + 0.5)
                if gain >= 3 then return { kind = "sell", item = item, qty = qty, total = total, market = price, stock = stock, gain = gain } end
            end
        end
    end
    return nil
end
local function bargainDeal(w, L, name, cp, s)
    if not (CONFIG.CROOKED and type(cp) == "table" and cp.day) then return nil end   -- (companies_deals' stand-in camps have no day: no bargain)
    if type(cp.bargain) == "table" then return nil end              -- one a visit
    if not crooked(L, name) then return nil end
    local seed = name .. tostring(cp.day) .. "bargain"
    local bl
    if not CONFIG.BUY_FROM_YOU then bl = bargainBuy(w, name, s, seed)
    elseif hash(seed) % 2 == 0 then bl = bargainBuy(w, name, s, seed) or bargainSell(w, name, s, seed)
    else bl = bargainSell(w, name, s, seed) or bargainBuy(w, name, s, seed) end
    if not bl then return nil end
    if bl.kind == "buy" then
        local a = { goods = { [tostring(bl.item)] = bl.qty }, regard = 1, tradeValue = bl.total }
        if bl.pay == "silver" then a.silver = -bl.total else a.wealth = -bl.total end
        local ba = { n = bl.qty, item = itemName(bl.item), cost = costWords(a), each = string.format("%.1f", bl.each), market = bl.market, stock = bl.stock }
        return { kind = "buy", bargain = bl, a = a, label = tr("A bargain: buy {n} {item}  ({cost})", ba),
            text = tr("A bargain: {n} {item} for {cost}, where the market asks {market} each (you have {stock}). The quartermaster says it is a favour to a friend, and that he cannot hold it open for long.", ba) }
    end
    local la = { n = bl.qty, item = itemName(bl.item), total = bl.total, market = bl.market, stock = bl.stock }
    return { kind = "sell", bargain = bl, sell = { item = bl.item, qty = bl.qty, total = bl.total, market = bl.market, stock = bl.stock },
        a = { wealth = bl.total, regard = 1, tradeValue = bl.total },
        label = tr("A bargain: sell {n} {item}  (+{total} regional wealth)", la),
        text = tr("A bargain: he would pay {total} regional wealth for {n} {item} from your stores (the market gives {market} each; you have {stock}). His captain, he says, has a weakness for it.", la) }
end
local function dealsFor(w, L, name, cp, r, s)
    local deals, why = {}, {}
    if not CONFIG.TRADE then return deals, { tr("Their quartermaster is not trading (the setting is off).") } end
    if r <= -30 then return deals, { tr("Their quartermaster will not deal with you.") } end
    local b = bandOf(name)
    local early = isEarly(w)
    local seed = name .. w.day .. "camp"
    local waiting = 0
    -- buy
    local bought = nil
    if dealWait(cp, "buy", w.day) > 0 then waiting = math.max(waiting, dealWait(cp, "buy", w.day))
    else
        -- a young village short of tools, shoes or salt is offered those first, at 0.6 of the market
        local items = b.sells
        local opt = nil
        if early then
            local short = {}
            for _, i in ipairs(EARLY_GOODS) do local _, st = marketOf(w, i); if st < 10 then short[#short + 1] = i end end
            items = #short > 0 and short or joined(EARLY_GOODS, b.sells)
        end
        -- garden seed (the user, 2026-12-05): a vegetable kind the stores hold none of is offered as a small lot,
        -- enough to start the burgage plots' gardens; on alternate days so the band's own goods still come
        if CONFIG.GARDEN_SEEDS and w.day % 2 == 0 then
            local missing = {}
            for _, i in ipairs(GARDEN_SEED) do local _, st = marketOf(w, i); if st < 3 then missing[#missing + 1] = i end end
            if #missing > 0 then items = missing; opt = { qty = 4, seed = true } end
        end
        -- hungry: food before anything else, a bigger lot, and most of the purse may go on it
        if feedable(w) then
            items = PROVISIONS
            opt = { qty = math.max(math.floor(8 * s + 0.5), math.floor((w.people or 10) * 0.3 + 0.5)), share = 0.9 }
        end
        local lot, whyNot = sellLot(w, name, items, early and 0.6 or 0.85, r, s, seed, opt)
        if not lot and whyNot == "store" and items ~= b.sells then
            lot, whyNot = sellLot(w, name, b.sells, early and 0.6 or 0.85, r, s, seed)   -- (seed or early goods with no store: the band's own)
        end
        if not lot and whyNot == "store" then why[#why + 1] = tr("You have no storehouse or granary for their goods.") end
        if lot then
            bought = lot.item
            local a = { goods = { [tostring(lot.item)] = lot.qty }, regard = 1, tradeValue = lot.total }
            if lot.pay == "silver" then a.silver = -lot.total else a.wealth = -lot.total end
            local ba = { n = lot.qty, item = itemName(lot.item), cost = costWords(a), each = string.format("%.1f", lot.each), market = lot.market, stock = lot.stock }
            deals[#deals + 1] = { kind = "buy", a = a, label = tr("Buy {n} {item}  ({cost})", ba),
                text = (lot.stock == 0 and tr("Buy: {n} {item} for {cost} (the market asks {market} each; you have none).", ba)
                        or tr("Buy: {n} {item} for {cost} (the market asks {market} each; you have {stock}).", ba)) ..
                    (lot.trimmed and (lot.pay == "silver" and tr(" He would sell {n}, but this is all your silver will stretch to.", { n = lot.trimmed })
                        or tr(" He would sell {n}, but this is all your regional wealth will stretch to.", { n = lot.trimmed })) or "") }
        elseif whyNot ~= "store" then
            why[#why + 1] = tr("Nothing of theirs your purse can pay for today.")
        end
    end
    -- swap
    local swapped = nil
    if CONFIG.SWAP and CONFIG.BUY_FROM_YOU then
        if dealWait(cp, "swap", w.day) > 0 then waiting = math.max(waiting, dealWait(cp, "swap", w.day))
        else
            local sw, swWhy = swapLot(w, name, r, s, seed, bought)
            if not sw then sw, swWhy = swapLot(w, name, r, s, seed, nil) end
            if not sw and swWhy == "store" then
                local said = tr("You have no storehouse or granary for their goods.")
                local dup = false
                for _, t in ipairs(why) do if t == said then dup = true end end
                if not dup then why[#why + 1] = said end
            elseif sw then
                swapped = sw.take
                local sa = { n = sw.takeQty, item = itemName(sw.take), m = sw.giveQty, item2 = itemName(sw.give), stock = sw.takeStock, stock2 = sw.giveStock,
                    give = sw.worthTaken, get = sw.worthGiven }
                deals[#deals + 1] = { kind = "swap", swap = sw, a = { regard = 1, tradeValue = sw.worthGiven },
                    label = tr("Swap {n} {item} for {m} {item2}", sa),
                    text = tr("Swap: your {n} {item} (you have {stock}) for their {m} {item2} (you have {stock2}). At market prices you give about {give} and get about {get}.", sa) ..
                        (sw.hard and tr(" They know you are desperate, and it shows in the price.") or "") }
            else
                why[#why + 1] = tr("Nothing in your stores they would swap for (they take what you have plenty of).")
            end
        end
    end
    -- sell
    if CONFIG.BUY_FROM_YOU then
        if dealWait(cp, "sell", w.day) > 0 then waiting = math.max(waiting, dealWait(cp, "sell", w.day))
        else
            -- (a hungry village is not asked for anything it could eat)
            local wanted = {}
            for _, i in ipairs(joined(b.wants, SPARE)) do if not (hungry(w) and IS_EDIBLE[i]) then wanted[#wanted + 1] = i end end
            local lot = buyLot(w, name, r, s, seed, wanted, swapped)
            if lot then
                local la = { n = lot.qty, item = itemName(lot.item), total = lot.total, market = lot.market, stock = lot.stock }
                deals[#deals + 1] = { kind = "sell", sell = lot, a = { wealth = lot.total, regard = 1, tradeValue = lot.total },
                    label = tr("Sell {n} {item}  (+{total} regional wealth)", la),
                    text = tr("Sell: {n} {item} from your stores for {total} regional wealth (the market gives {market} each; you have {stock}).", la) }
            end
        end
    end
    -- a crooked band's bargain (one a visit, whatever the waits above)
    local okb, bd = pcall(bargainDeal, w, L, name, cp, s)
    if okb and bd then deals[#deals + 1] = bd elseif not okb then S.crookError = "bargain: " .. tostring(bd) end
    if waiting > 0 then
        -- (a wait longer than the band's stay is not told as a number of days nobody will see)
        local left = (tonumber(cp.leave) or (w.day + waiting + 1)) - w.day
        if waiting >= left then why[#why + 1] = tr("He has dealt with you lately, and will have nothing more before they strike camp.")
        else why[#why + 1] = waiting == 1 and tr("He has dealt with you lately; more in 1 day.") or tr("He has dealt with you lately; more in {n} days.", { n = waiting }) end
    end
    return deals, why
end
-- Goods out of your stores first, then what you get for them, in proportion to what was really taken (the game's
-- consumeGood says nothing back: the stock is read before and after). Returns what was done, in words.
local function takeThenGive(w, L, name, item, qty, give)
    local _, before = marketOf(w, item)
    apply(w, L, { take = { [tostring(item)] = qty } }, nil)
    local _, after = marketOf(w, item)
    local taken = math.max(0, math.min(qty, before - after))
    if taken <= 0 then return nil end
    local did = { tr("-{n} {item}", { n = taken, item = itemName(item) }) }
    local o = give(taken / qty)
    for _, d in ipairs(apply(w, L, o, name)) do did[#did + 1] = d end
    return did
end

-- ---------------------------------------------------------------- deliveries (CART_DELIVERIES; deliveries.lua beside this file)
-- With the setting on, a deal's goods are carried by the village's own people (research\company_deliveries.md). The
-- rules live in deliveries.lua (loaded like camp.lua, again whenever its text changes); this part hands it the
-- module's helpers. Open deliveries are kept in the level's records (L.deliveries, companies.lua, follows the save);
-- with no delivery under way nothing here reads or writes anything, so the setting off behaves exactly as before.
local CART_FILE = Bridge.dir .. "plugins/companies/deliveries.lua"
local Cart = nil
local function cartLib()
    local text = Bridge.readFile(CART_FILE)
    if not text then S.cartLoadError = "deliveries.lua is missing"; return Cart end
    if Cart and text == S.cartText then return Cart end
    local chunk, err = load(text, "=company_deliveries", "t", _ENV)
    if not chunk then S.cartLoadError = tostring(err); return Cart end
    local ok, lib = pcall(chunk)
    if ok and type(lib) == "table" and type(lib.real) == "function" then
        local okg, G = pcall(lib.real)
        if okg and type(G) == "table" then lib.G = G; Cart, S.cartText, S.cartLoadError = lib, text, nil
        else S.cartLoadError = tostring(G) end
    else S.cartLoadError = tostring(lib) end
    return Cart
end
-- A delivery settled at once without deliveries.lua (it cannot be loaded, or its own settling failed): what is still
-- owed moves the old way, from the record's own counts (taken, paid, brought so far), so nothing paid for is lost.
-- Plain Lua and apply() only. Sets D.finished.
local function cartSettlePlain(w, L, D)
    if type(D) ~= "table" or D.finished then return end
    local function num(v) return tonumber(v) or 0 end
    local give = type(D.give) == "table" and D.give or nil
    local get = type(D.get) == "table" and D.get or nil
    if give and tonumber(give.item) and num(give.qty) > num(give.taken) then
        local item, want = tonumber(give.item), math.floor(num(give.qty) - num(give.taken))
        local _, before = marketOf(w, item)
        apply(w, L, { take = { [tostring(item)] = want } }, nil)
        local _, after = marketOf(w, item)
        give.taken = num(give.taken) + math.max(0, math.min(want, num(before) - num(after)))
    end
    if D.kind == "sell" and give and type(D.sell) == "table" then
        local delta = math.floor(num(D.sell.total) * num(give.taken) / math.max(1, num(give.qty)) + 0.5) - num(D.paid)
        if delta > 0 then apply(w, L, { wealth = delta }, nil); D.paid = num(D.paid) + delta end
    end
    if get and tonumber(get.item) then
        local owed = num(get.qty)
        if D.kind == "swap" then
            owed = (give and num(give.taken) > 0) and math.min(num(get.qty), math.max(1, math.floor(num(get.qty) * num(give.taken) / math.max(1, num(give.qty)) + 0.0001))) or 0
        end
        local n = math.floor(owed - num(get.delivered))
        if n > 0 then apply(w, L, { goods = { [tostring(get.item)] = n } }, nil); get.delivered = num(get.delivered) + n end
    end
    D.finished = true
    logLine(L, w.day, "at the camp of " .. bandTitle(D.band) .. ": " .. tostring(D.label) .. ": settled at once (the carrying could not go on)")
end
local function cartEnv()
    return { CONFIG = CONFIG, S = S, G = Cart and Cart.G, apply = apply, marketOf = marketOf, storeFor = storeFor, inGranary = inGranary,
        itemName = itemName, logLine = logLine, bandTitle = bandTitle, cap = cap, settlePlain = cartSettlePlain }
end
-- A deal at the camp as a delivery: the purse at once, the goods on foot. Returns the words for the dialog, or nil
-- (no store to bring them to, deliveries.lua missing ...): then the deal is done the old way, nothing having changed.
local function cartDeal(w, L, name, cp, d)
    local C = cartLib()
    if not C then return nil end
    local E = cartEnv()
    local ok, dl, why = pcall(C.start, E, w, L, name, cp, d)            -- reads only
    if not ok or not dl then S.cartError = "start: " .. tostring(ok and why or dl); return nil end
    -- from here on the deal is made: the purse and the band's memory of it at once (a purse, not a load)
    local purse
    if d.kind == "buy" then purse = { silver = d.a.silver, wealth = d.a.wealth, regard = d.a.regard, tradeValue = d.a.tradeValue }
    elseif d.kind == "swap" then purse = { regard = 1, tradeValue = d.swap.worthGiven }
    else purse = { regard = 1, tradeValue = d.sell.total } end
    local did = apply(w, L, purse, name)
    L.deliveries = type(L.deliveries) == "table" and L.deliveries or {}
    L.deliveries[#L.deliveries + 1] = dl
    S.cartActive, S.dirty = true, true
    local okk, ek = pcall(C.kick, E, w, L, dl)                           -- the first people set off now (else at the next look)
    if not okk then S.cartError = "kick: " .. tostring(ek) end
    local okl, line = pcall(C.line, dl, itemName)
    line = (okl and line) or tr("Your people will fetch the goods.")
    local paid = #did > 0 and (": " .. table.concat(did, ", ")) or ""
    logLine(L, w.day, "at the camp of " .. bandTitle(name) .. ": " .. tostring(d.label) .. " agreed" .. paid .. ". " .. line)
    return #did > 0 and tr("Agreed: {did}.", { did = table.concat(did, ", ") }) or tr("Agreed.")   -- (the "Under way" line below says who carries what)
end
-- the dialog's lines about goods under way for this band (none, and nothing loaded, while there are none)
local function cartLines(L, name)
    if type(L.deliveries) ~= "table" or #L.deliveries == 0 then return {} end
    local C = cartLib()
    if not C then return {} end
    local out = {}
    for _, dl in ipairs(L.deliveries) do
        if type(dl) == "table" and dl.band == name and not dl.finished then
            local ok, s = pcall(C.line, dl, itemName, tr)                -- (in the player's language)
            if ok and s then out[#out + 1] = tr("<h>Under way:</> {line}", { line = s }) end
        end
    end
    return out
end
-- every look while a delivery is open
local function cartTick(w, L)
    if type(L.deliveries) ~= "table" then S.cartActive = false; return end
    local C = cartLib()
    if not C then
        -- deliveries.lua cannot be loaded: after a few looks, what is owed is settled here (the purse is already paid)
        S.cartError = "deliveries.lua: " .. tostring(S.cartLoadError)
        S.cartMissing = (S.cartMissing or 0) + 1
        if S.cartMissing >= 5 then
            S.cartMissing = 0
            for i = #L.deliveries, 1, -1 do
                local D = L.deliveries[i]
                local ok = type(D) ~= "table" or pcall(cartSettlePlain, w, L, D)
                if ok then table.remove(L.deliveries, i) end         -- (one that failed stays, and is tried again)
            end
            if #L.deliveries == 0 then L.deliveries = nil end
            S.cartActive, S.dirty = L.deliveries ~= nil, true
        end
        return
    end
    S.cartMissing = 0
    local changed, open = C.tick(cartEnv(), w, L)
    S.cartActive = open == true
    if changed then S.dirty = true end
end
local function cartPass()
    local w = world()
    if not w then return end
    cartTick(w, levelData(Bridge.levelName()))
    if S.dirty then save() end
end
-- show the dialog of a band's camp in one of its modes: "main", "trade", "follow", "hire"; msg: a line on top;
-- extra: more words under it (a scout's report: {br} as line breaks)
local function dialogShow(w, L, name, mode, msg, extra)
    local cp = L.camp[name]
    if not (cp and Camp) then dialogClose(); return false end
    local h = history(L, name)
    local r = regardOf(h, w.day)
    local s = scaleOf(w)
    local band = bandTitle(name)
    local D = (S.dlg and S.dlg.name == name) and S.dlg or { name = name }
    D.mode, D.at, D.deals, D.offers = mode, os.time(), nil, nil
    D.barAsk = nil                               -- ("Keep them out of the village" asks twice: any other page forgets the first click)
    local lines, buttons = {}, {}
    if msg then lines[#lines + 1] = "<h>" .. msg .. "</>"; lines[#lines + 1] = "" end
    if type(extra) == "string" and extra ~= "" then lines[#lines + 1] = (extra:gsub("{br}", "\n")); lines[#lines + 1] = "" end
    local back = { id = "back", label = tr("Back") }
    local close = { id = "close", label = tr("Close") }
    local purse = tr("You have {silver} silver and {wealth} regional wealth.", { silver = silverOf(w), wealth = wealthOf(w) })
    if mode == "trade" then
        -- every deal at once, one button each (2026-12-05: was one lot at a time)
        local deals, why = dealsFor(w, L, name, cp, r, s)
        D.deals = deals
        -- what this band carries and looks for, as its arrival message said it (a band that came unannounced never said it)
        if CONFIG.TRADE and r > -30 then
            local b, sells, wants = bandOf(name), {}, {}
            for _, i in ipairs(b.sells) do sells[#sells + 1] = itemName(i) end
            for _, i in ipairs(b.wants) do wants[#wants + 1] = itemName(i) end
            lines[#lines + 1] = tr("Their quartermaster has {sells} to sell, and is short of {wants}.", { sells = andList(sells), wants = andList(wants, "or") })
        end
        local hl = hungry(w) and hunger(w) or nil
        if hl then
            if hl == "starving" then
                lines[#lines + 1] = feedable(w) and tr("<h>Your people are starving: the quartermaster offers food first, and asks nothing you could eat.</>")
                    or tr("<h>Your people are starving, but you have no granary to take food into.</>")
            else
                lines[#lines + 1] = feedable(w) and tr("<h>Your granaries are running low: the quartermaster offers food first, and asks nothing you could eat.</>")
                    or tr("<h>Your people are short of food, but you have no granary to take food into.</>")
            end
        end
        if isEarly(w) and #deals > 0 then lines[#lines + 1] = tr("<h>A young village: the quartermaster gives you good terms.</>") end
        for _, d in ipairs(deals) do lines[#lines + 1] = d.text end
        for _, t in ipairs(why) do lines[#lines + 1] = t end
        for _, t in ipairs(cartLines(L, name)) do lines[#lines + 1] = t end
        lines[#lines + 1] = ""
        lines[#lines + 1] = purse
        for i, d in ipairs(deals) do buttons[#buttons + 1] = { id = "deal" .. i, label = d.label } end
        buttons[#buttons + 1] = back
    elseif mode == "follow" then
        -- every follower at once, a button for each one with something to offer (was one at a time with "Next")
        local list = bandOf(name).followers
        if not CONFIG.FOLLOWERS then
            lines[#lines + 1] = tr("The camp followers keep to themselves (the setting is off).")
        else
            D.offers = {}
            for _, which in ipairs(list) do
                local f = FOLLOWERS[which]
                local used = type(cp.followersUsed) == "table" and cp.followersUsed[which]
                local m, whyNot = nil, nil
                if not used then m, whyNot = followerOffer(w, L, name, cp, s, which) end
                if used then
                    lines[#lines + 1] = tr("<h>{who}</>: he has done his work for you this visit.", { who = cap(tr(f.who)) })
                elseif m then
                    -- (the price is on the button and, for goods, in the text: only what else it brings is listed)
                    local extra = {}
                    for k, v in pairs(m.a) do if k ~= "silver" and k ~= "wealth" and k ~= "goods" then extra[k] = v end end
                    local bits = summary(extra)
                    if m.aHint then bits[#bits + 1] = tr(m.aHint) end
                    lines[#lines + 1] = tr("<h>{who}</>: {text}", { who = cap(tr(f.who)), text = m.text .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or "") })
                    D.offers[#D.offers + 1] = { which = which, a = m.a, title = m.title, label = tr(f.label) }
                    buttons[#buttons + 1] = { id = "fol" .. #D.offers, label = tr(f.label) .. "  (" .. costWords(m.a) .. ")" }
                elseif whyNot == "store" then
                    lines[#lines + 1] = tr("<h>{who}</>: nothing for you now (you have no storehouse or granary for his goods).", { who = cap(tr(f.who)) })
                else
                    lines[#lines + 1] = f.needs == "retinue" and tr("<h>{who}</>: nothing for you now (you have no retinue for him to work with).", { who = cap(tr(f.who)) })
                        or tr("<h>{who}</>: nothing for you now.", { who = cap(tr(f.who)) })
                end
                lines[#lines + 1] = ""
            end
            lines[#lines + 1] = purse
        end
        buttons[#buttons + 1] = back
    elseif mode == "hire" then
        -- (hiring is the game's own and does not follow the camp: a band is on its list while the game offers it)
        lines[#lines + 1] = tr("To hire them, open the army panel and press Hire Mercenaries. {Band} stay on that list for as long as they are on offer, camped here or not.", { Band = cap(band) })
        local price, rebate = offerLine(name, cp.cost or 0, r, illLords(h, w.day))
        if price ~= "" then cp.backShown, cp.termsShown = rebate, true end             -- (paid as told, at the hire)
        lines[#lines + 1] = (price:gsub("^ ", ""))
        buttons = { back, close }
    else
        -- the front page: who they are and how they feel, then what waits at the camp today, counted on the buttons
        D.mode = "main"
        local stay = math.max(0, (cp.leave or w.day) - w.day)
        local fa = { regard = regardWords(r), where = Camp.words(cp.site), n = stay }
        lines[#lines + 1] = stay == 1 and tr("<h>They {regard}.</>  Camped {where}, leaving in about 1 day.", fa) or tr("<h>They {regard}.</>  Camped {where}, leaving in about {n} days.", fa)
        lines[#lines + 1] = tr("Soldiers: {units}.", { units = unitsWords(cp.units) })
        local tell = crookHint(L, name, cp)                           -- (crooked companies: a tell, for an observant player)
        if tell then lines[#lines + 1] = tell end
        local price, rebate = offerLine(name, cp.cost or 0, r, illLords(h, w.day))
        price = price:gsub("^ ", "")
        if price ~= "" then lines[#lines + 1] = price; cp.backShown, cp.termsShown = rebate, true end   -- (paid as told, at the hire)
        lines[#lines + 1] = ""
        local deals, why = dealsFor(w, L, name, cp, r, s)
        local nf = 0
        if CONFIG.FOLLOWERS then
            for _, which in ipairs(bandOf(name).followers) do
                local used = type(cp.followersUsed) == "table" and cp.followersUsed[which]
                if not used and followerOffer(w, L, name, cp, s, which) then nf = nf + 1 end
            end
        end
        local hl = hungry(w) and hunger(w) or nil
        if hl and feedable(w) then
            lines[#lines + 1] = hl == "starving" and tr("<h>They can see your people are starving: their quartermaster will sell and swap food first.</>")
                or tr("<h>They can see your granaries are low: their quartermaster will sell and swap food first.</>")
        end
        if isEarly(w) and #deals > 0 then lines[#lines + 1] = tr("<h>Yours is a young village: their quartermaster offers good terms, spare tools and goods for goods.</>") end
        lines[#lines + 1] = tr("Today: {deals} with the quartermaster, {followers}.", {
            deals = #deals == 0 and tr("no deals") or (#deals == 1 and tr("1 deal") or tr("{n} deals", { n = #deals })),
            followers = nf == 0 and tr("nothing from the camp followers") or (nf == 1 and tr("1 camp follower with something to offer")
                or tr("{n} camp followers with something to offer", { n = nf })) })
        -- no deals today: why, here on the front page (the Trade page says it too)
        if #deals == 0 then for _, t in ipairs(why or {}) do lines[#lines + 1] = t end end
        for _, t in ipairs(cartLines(L, name)) do lines[#lines + 1] = t end
        -- crooked companies: goods gone from the stores since the bargain (nobody says by whom yet: found out when they go)
        local th = type(L.thefts) == "table" and L.thefts[name] or nil
        if cp.robbed and type(th) == "table" and (tonumber(th.worth) or 0) > 0 then
            lines[#lines + 1] = tr("<h>Your reeve reports goods missing from the stores ({list}). Nobody saw who took them.</>", { list = lootWords(th.took, th.wealth) })
        end
        lines[#lines + 1] = purse
        lines[#lines + 1] = ""
        lines[#lines + 1] = historyLine(h, w.day)
        local hireLabel = ((cp.cost or 0) > 0) and tr("Hire  ({n} silver a month)", { n = cp.cost }) or tr("Hire")
        buttons = { { id = "trade", label = #deals > 0 and tr("Trade  ({n})", { n = #deals }) or tr("Trade") },
            { id = "follow", label = nf > 0 and tr("Camp followers  ({n})", { n = nf }) or tr("Camp followers") },
            { id = "hire", label = hireLabel }, { id = "bar", label = tr("Keep them out of the village") }, close }
    end
    S.dlg = D
    local ok, why = Camp.ui.show("dialog", { header = cap(band), body = table.concat(lines, "\n"), buttons = buttons, near = cp.site })
    if not ok then S.dlg = nil; S.campError = "dialog: " .. tostring(why) end
    return ok
end
local function dialogOpen(name)
    local w = world()
    if not w then return false, "no settlement" end
    local L = levelData(Bridge.levelName())
    if not L.camp[name] then return false, "no such camp: " .. tostring(name) end
    hoverHide()
    return dialogShow(w, L, name, "main")
end
-- a button of the dialog was clicked
local function dialogAct(id)
    local D = S.dlg
    if not D then return end
    local w = world()
    if not w then dialogClose(); return end
    local L = levelData(Bridge.levelName())
    local cp = L.camp[D.name]
    if not cp then dialogClose(); return end
    D.at = os.time()
    local band = bandTitle(D.name)
    if id == "close" then dialogClose()
    elseif id == "back" then dialogShow(w, L, D.name, "main")
    elseif id == "trade" then dialogShow(w, L, D.name, "trade")
    elseif id == "follow" then dialogShow(w, L, D.name, "follow")
    elseif id == "bar" then
        -- as the arrival message's second answer, from the camp: the first click only says what it does
        if not D.barAsk then
            dialogShow(w, L, D.name, "main", tr("Click again to send them away. They will strike their tents and think the worse of you."))
            if S.dlg then S.dlg.barAsk = true end
            return
        end
        apply(w, L, { bar = true, regard = -3 }, D.name)
        pcall(Camp.strike, D.name)                   -- (the tents go at once; the next look would take them down anyway)
        logLine(L, w.day, band .. " were sent away from the village, at their camp")
        S.dirty = true
        save()
        dialogClose()
    elseif id:sub(1, 4) == "deal" then
        local d = D.deals and D.deals[tonumber(id:sub(5))]
        if not d then dialogShow(w, L, D.name, "trade"); return end
        -- carried, not conjured (CART_DELIVERIES): the purse at once, the goods on foot. If the carrying cannot start
        -- (no store to bring them to ...), nothing has changed and the deal is done the old way below.
        if CONFIG.CART_DELIVERIES then
            if d.kind == "buy" and not affordable(w, d.a) then dialogShow(w, L, D.name, "trade", tr("You cannot pay for that now.")); return end
            local said = cartDeal(w, L, D.name, cp, d)
            if said then
                cp.deals = type(cp.deals) == "table" and cp.deals or {}
                if d.bargain then markBargain(w, L, D.name, cp, d, 1)      -- (a crooked band's bargain: its own once-a-visit, not the kind's wait)
                else cp.deals[d.kind] = w.day end
                cp.nextTrade = math.max(cp.nextTrade or 0, w.day + CONFIG.TRADE_EVERY_DAYS)   -- no second offer by message for a while
                S.dirty = true
                save()
                dialogShow(w, L, D.name, "trade", said)
                return
            end
        end
        local did
        local done = 1                              -- the share of the deal that happened (a sale: what the stores really gave up)
        if d.kind == "buy" then
            if not affordable(w, d.a) then dialogShow(w, L, D.name, "trade", tr("You cannot pay for that now.")); return end
            did = apply(w, L, d.a, D.name)
        elseif d.kind == "swap" then
            local sw = d.swap
            did = takeThenGive(w, L, D.name, sw.take, sw.takeQty, function(part)
                return { goods = { [tostring(sw.give)] = math.max(1, math.floor(sw.giveQty * part + 0.0001)) }, regard = 1, tradeValue = sw.worthGiven }
            end)
        else
            local lot = d.sell
            did = takeThenGive(w, L, D.name, lot.item, lot.qty, function(part)
                done = part
                return { wealth = math.floor(lot.total * part + 0.5), regard = 1, tradeValue = lot.total }
            end)
        end
        if not did then dialogShow(w, L, D.name, "trade", tr("The goods could not be taken from your stores. Nothing changed hands.")); return end
        S.hungerCache = nil                         -- food may have come in: count again
        cp.deals = type(cp.deals) == "table" and cp.deals or {}
        if d.bargain then markBargain(w, L, D.name, cp, d, done)   -- (a crooked band's bargain: once a visit; the theft is planned)
        else cp.deals[d.kind] = w.day end
        cp.nextTrade = math.max(cp.nextTrade or 0, w.day + CONFIG.TRADE_EVERY_DAYS)   -- no second offer by message for a while
        logLine(L, w.day, "at the camp of " .. band .. ": " .. tostring(d.label) .. (#did > 0 and (": " .. table.concat(did, ", ")) or ""))
        S.dirty = true
        save()
        dialogShow(w, L, D.name, "trade", tr("Done: {did}", { did = #did > 0 and table.concat(did, ", ") or tr("nothing came of it") }))
    elseif id:sub(1, 3) == "fol" then
        local o = D.offers and D.offers[tonumber(id:sub(4))]
        if not o then dialogShow(w, L, D.name, "follow"); return end
        if not affordable(w, o.a) then dialogShow(w, L, D.name, "follow", tr("You cannot pay for that now.")); return end
        local did = apply(w, L, o.a, D.name, { here = true })    -- (a scout's report: shown here at once)
        cp.followersUsed = type(cp.followersUsed) == "table" and cp.followersUsed or {}
        cp.followersUsed[o.which] = true
        logLine(L, w.day, tostring(o.title) .. ": \"" .. tostring(o.label) .. "\" at the camp" .. (#did > 0 and (": " .. table.concat(did, ", ")) or ""))
        S.dirty = true
        save()
        dialogShow(w, L, D.name, "follow", tr("Done: {did}", { did = #did > 0 and table.concat(did, ", ") or tr("agreed") }), did.report)
    elseif id == "hire" then
        local how = tostring(CONFIG.CAMP_HIRE_OPENS)
        if how == "button" or how == "screen" then
            dialogClose()
            local ok, res = Camp.openHire(how)
            if not ok then S.campError = "hire screen: " .. tostring(res); dialogShow(w, L, D.name, "hire", tr("The game's hire screen would not open.")) end
        else
            dialogShow(w, L, D.name, "hire")
        end
    end
end
-- a left click in the world (through mod_villager's key bind): true when it was ours
local function onWorldClick()
    if not (CONFIG.ENABLED and CONFIG.CAMP_VISIBLE and CONFIG.CAMP_CLICK and Camp) then return false end
    if Bridge.featureOn and not Bridge.featureOn("companies") then return false end
    if not (S.dlg or Camp.anyPitched()) then return false end            -- nothing of ours: nothing is read
    local mx, my = Camp.ui.mouse()
    if not mx then return false end
    if S.dlg then
        local hit = Camp.ui.hit("dialog", mx, my)
        if hit == "card" then S.dlg.at = os.time(); return true end
        if hit then dialogAct(hit); return true end
    end
    local name = Camp.plainView(true) and Camp.underMouse(mx, my) or nil
    -- (the camp put up to be looked at, the step camp_show, is nobody's visit: there is nothing to open, and the
    -- click is left to the game)
    if name and Camp.isTest and Camp.isTest(name) then name = nil end
    if name then
        S.clicks = (S.clicks or 0) + 1
        local ok, why = dialogOpen(name)
        if not ok then S.campError = "dialog: " .. tostring(why) end
        return ok == true
    end
    if S.dlg then dialogClose() end                                       -- a click elsewhere closes the dialog
    return false
end
local function campClicked()
    local m = Bridge.mods and Bridge.mods.companies
    return m ~= nil and type(m.onWorldClick) == "function" and m.onWorldClick() == true
end
if Bridge.Domesday and Bridge.Domesday.onWorldClick then
    -- on the platform: the core's world click, after the card's button (100), before the card itself (0)
    Bridge.Domesday.onWorldClick("companies", campClicked, 50)
    if type(Bridge.worldClick) == "table" then Bridge.worldClick.companies = nil end
else
    Bridge.worldClick = Bridge.worldClick or {}
    Bridge.worldClick.companies = campClicked
end
-- the hover card's words: how the band feels and how long it stays, then the plain line. From the records and the day
-- of the last look (S.day, S.level: nothing of the game is read here); when they cannot be read, the plain line alone.
function Visit.hoverBody(name)
    -- (the camp of the step camp_show: a developer's look, in plain English, never a visit)
    -- (camp_show { card = "visit" }: the show camp wears the card a real camp has on its first day, for a picture
    -- of the card. Same words, same regard read from the band's own history; the days are a real visit's middle.)
    local asVisit = false
    if Camp and Camp.isTest and Camp.isTest(name) then
        local _, rec = Camp.shown()
        if not (rec and rec.card == "visit") then return "A camp put up to look at. Nobody is here: companies_step camp_hide takes it down." end
        asVisit = true
    end
    local body = tr("Their camp. Click it to visit them.")
    pcall(function()
        if not (S.day and S.level) then return end
        local L = levelData(S.level)
        local cp = L.camp[name]
        if asVisit then cp = { leave = S.day + 7 } end
        if not cp then return end
        local a = { regard = regardWords(regardOf(history(L, name), S.day)), n = math.max(0, (tonumber(cp.leave) or S.day) - S.day) }
        body = (a.n == 1 and tr("<h>They {regard}.</>  Leaving in about 1 day.", a) or tr("<h>They {regard}.</>  Leaving in about {n} days.", a)) .. "\n" .. body
    end)
    return body
end
-- the hover card on its own: true while the mouse rests on a camp and its card shows (the core's hover service
-- asks this about 7 times a second; without the core, campLook below asks it every 3 s)
local function campHover()
    if not (CONFIG.ENABLED and Camp and CONFIG.CAMP_VISIBLE and CONFIG.CAMP_HOVER_CARD and CONFIG.CAMP_CLICK) then return false end
    if Bridge.featureOn and not Bridge.featureOn("companies") then return false end
    if S.dlg or not Camp.anyPitched() then if S.hoverName then hoverHide() end return false end     -- nothing to read
    -- a still mouse: the last answer stands for up to a second (a look projects every piece: ~1.2 ms)
    local mx, my = Camp.ui.mouse()
    if mx and S.hoverMx == mx and S.hoverMy == my and os.clock() - (S.hoverAt or 0) < 1 then return S.hoverName ~= nil end
    S.hoverMx, S.hoverMy, S.hoverAt = mx, my, os.clock()
    local hover = Camp.plainView(false) and Camp.underMouse() or nil
    if not hover then if S.hoverName then hoverHide() end return false end
    if S.hoverName ~= hover then
        local rec = Camp.record(hover)
        local site = rec and rec.site or nil
        local ok = Camp.ui.show("hover", { header = cap(bandTitle(hover)), body = Visit.hoverBody(hover), near = site })
        S.hoverName = ok and hover or nil
    else
        pcall(Camp.ui.place, "hover")
    end
    return S.hoverName ~= nil
end
if Bridge.Domesday and Bridge.Domesday.onHover then
    Bridge.Domesday.onHover("companies", function() return campHover() end, 50, function() if S.hoverName then hoverHide() end end)
end
local HOVER_BY_CORE = Bridge.Domesday and Bridge.Domesday.onHover and true or false
-- every look (3 s, between the module's own looks too): the dialog's upkeep, the hover card, the outline
local function campLook()
    if not (Camp and CONFIG.CAMP_VISIBLE) then return end
    if S.campStale then S.campStale = nil; dialogClose(); hoverHide() end     -- the records were replaced
    -- no camp standing, no dialog, no card: nothing to keep up, so nothing of the game is read (most of the time)
    if not (S.dlg or S.hoverName or Camp.anyPitched()) then return end
    local plain = Camp.plainView(false)
    local D = S.dlg
    if D and (not Camp.isPitched(D.name) or not plain or os.time() - (D.at or 0) > DIALOG_SECONDS) then dialogClose() end
    local hover = nil
    -- (the mouse is looked up here only for what this look still does: the card without the core's hover service, the outline)
    if plain and ((CONFIG.CAMP_HOVER_CARD and not HOVER_BY_CORE) or CONFIG.CAMP_HIGHLIGHT) and Camp.anyPitched() then hover = Camp.underMouse() end
    if HOVER_BY_CORE then
        -- (the hover card is the core's hover service's: nothing more here)
    elseif CONFIG.CAMP_HOVER_CARD and CONFIG.CAMP_CLICK and hover and not S.dlg then
        if S.hoverName ~= hover then
            local rec = Camp.record(hover)
            local site = rec and rec.site or nil
            local ok = Camp.ui.show("hover", { header = cap(bandTitle(hover)), body = Visit.hoverBody(hover), near = site })
            S.hoverName = ok and hover or nil
        else
            pcall(Camp.ui.place, "hover")
        end
    elseif S.hoverName then
        hoverHide()
    end
    if CONFIG.CAMP_HIGHLIGHT then
        Camp.lightOnly(S.dlg and S.dlg.name or hover, CONFIG.CAMP_HIGHLIGHT_STENCIL)
    else
        Camp.lightOnly(nil)
    end
end
-- THE STEPS camp_show AND camp_hide (2026-12-13): ONE camp to look at without waiting for a band, and its way down.
-- Proven calls only: the spot is chosen as for a welcomed band (Camp.pick: the reads of the survey), the camp is
-- pitched by the proven builder (Camp.pitch through Camp.show), under a band's name so that the hover card reads as
-- that band's. It is nobody's visit: no entry in L.camp, so no arrival message, no deal, no leaving day and nothing
-- in the save can follow from it; the camp's own record is marked test = true and the module's look leaves it alone
-- until a real camp is wanted (then it gives way). A click on it opens nothing: the dialog's trade, followers and
-- hire all act on a visit's record, and there is none. Without go each step only says what it would do and where.
function Visit.campShow(step, args)     -- (on the Visit table: the file's main part is near the limit of 200 local names)
    local w = world()
    if not w then return { ok = false, error = "no settlement (no game, or no region of yours)" } end
    local L = levelData(Bridge.levelName())
    local shown, rec = Camp.shown()
    local function whereOf(site) return Camp.words(site) .. " (x " .. tostring(site.x) .. ", y " .. tostring(site.y) .. ")" end
    if step == "camp_hide" then
        if not shown then return { ok = true, standing = "none", note = "no camp of camp_show stands: nothing to take down" } end
        local out = { ok = true, company = shown, band = bandTitle(shown), where = whereOf(rec.site), piecesPut = #(rec.pieces or {}), piecesStanding = Camp.standing(shown) }
        if args.go ~= true then
            out.would = "K2_DestroyActor on the pieces of exactly that camp (each only if it is certainly ours: its mesh and its place), nothing else"
            out.note = "add go = true to do it"
            return out
        end
        if S.hoverName == shown then hoverHide() end
        out.struck = Camp.hide()
        out.note = "the tents, fire, logs, barrels, rack and flag at that spot must be gone, and the ground as before"
        return out
    end
    -- camp_show
    if not CONFIG.CAMP_VISIBLE then return { ok = false, error = "the setting for visible camps is off: every camp the mod puts up is taken down at once" } end
    if shown and args.card ~= nil then        -- which card the standing show camp wears (a session value, nothing saved)
        rec.card = (args.card == "visit") and "visit" or nil
        if S.hoverName == shown then hoverHide() end
        return { ok = true, company = shown, card = rec.card and "a real camp's card (for a picture)" or "the developer's line", where = whereOf(rec.site) }
    end
    if shown then return { ok = false, error = "a camp of camp_show stands already: camp_hide first", company = shown, where = whereOf(rec.site) } end
    local real = Camp.realStanding()
    if not real then for name, cp in pairs(L.camp) do if Camp.wanted(cp, w.day) then real = name; break end end end
    if real then return { ok = false, error = "refused: a real camp stands or is being put up (" .. tostring(bandTitle(real)) .. "). The test camp never stands beside a visit" } end
    -- the band whose name it wears: the one asked for, else the first of the game's offer, else the first band known
    local offer = readOffer() or {}
    table.sort(offer, function(a, b) return a.name < b.name end)
    local name = args.company and tostring(args.company) or nil
    local from = nil
    for _, c in ipairs(offer) do if (name == nil or c.name == name) and not from then from = c end end
    if not name then name = from and from.name or nil end
    if not name then local known = {}; for n in pairs(BANDS) do known[#known + 1] = n end; table.sort(known); name = known[1] end
    if L.camp[name] then return { ok = false, error = "refused: " .. tostring(bandTitle(name)) .. " are on a visit now (their record stands): give another { company = '...' }" } end
    local tents = (from and #from.units or 2) + 1                       -- (a real visit: one tent more than the band has squads)
    local others = {}
    for _, ocp in pairs(L.camp) do if type(ocp.site) == "table" and ocp.site.x then others[#others + 1] = { x = ocp.site.x, y = ocp.site.y } end end
    local site, why = Camp.pick(w, from and from.region or nil, others)   -- (reads only: the survey's line traces)
    if not site then return { ok = false, error = "no spot for a camp was found: " .. tostring(why) } end
    local out = { ok = true, company = name, band = bandTitle(name), tents = math.max(2, math.min(5, tents)), where = whereOf(site),
        towards = from and from.region or "no arrival region known (the band is not in the game's offer): any side of the village",
        tentScale = Camp.SCALE }
    if args.go ~= true then
        out.would = "pitch ONE camp there with the proven builder (SpawnActor, SetMobility, SetStaticMesh, SetActorScale3D on the tents, SetActorEnableCollision(false) for each of about " ..
            (out.tents + 9) .. " pieces), marked as a test camp: no visit, no message, no deals, no leaving day, nothing in the save"
        out.note = "add go = true to do it; camp_hide takes it down"
        return out
    end
    note("step camp_show: a camp to look at, " .. out.tents .. " tents, " .. out.where)
    local n, whyNot = Camp.show(name, site, tents, hash(name), bandTitle(name))
    if n == 0 then return { ok = false, error = "the camp was not put up: " .. tostring(whyNot), company = name, where = out.where } end
    out.pieces, out.skipped = n, whyNot
    out.look = "Go to that spot. To see: " .. out.tents .. " tents on an arc on the far side from the village, each about 1.6 times the hunting camp's tent, their doors to the fire, with a gap between neighbours; " ..
        "the three logs free round the fire; two barrels beside the first two tents, not inside them; the rack, the firewood and the flag (on the village side) where they were. " ..
        "The mouse resting on the camp brings the hover card with the band's name; a click opens nothing. No message came, and no visit is in companies_status. camp_hide takes it down"
    return out
end
-- the module's look: the camps (one piece of heavy work at most), what happened in words, then campLook
local function campTick(w, L)
    if not campLib() then return end
    local ev = Camp.update(w, L, hash, bandTitle)
    for _, e in ipairs(ev) do
        local cp = L.camp[e.name]
        local band = bandTitle(e.name)
        if e.kind == "picked" then
            logLine(L, w.day, band .. " chose their camp " .. Camp.words(e.site))
            if cp and not cp.campTold then
                cp.campTold = true
                -- the welcome's answer in words: where they camp. Told once per map: after that, a band whose arrival
                -- message was just answered needs no second message to say it has moved up (the company log has it).
                -- A band that came up without asking (not announced) is still told.
                if not (cp.announced and L.campTaught) then
                    L.campTaught = true
                    addNote(L, { title = tr("{Band} pitch their tents near the village", { Band = cap(band) }),
                        text = tr("{Band} have moved their camp {where}.", { Band = cap(band), where = Camp.words(e.site) }) ..
                            (CONFIG.CAMP_CLICK and tr(" Click their tents to visit them: their quartermaster, their camp followers, their captain.") or ""), name = e.name })
                end
            end
        elseif e.kind == "failed" then
            logLine(L, w.day, band .. " found no open ground near the village (" .. tostring(e.why) .. "); they stay at " .. tostring(cp and cp.region))
        elseif e.kind == "pitched" then
            note(band .. ": camp up, " .. tostring(e.pieces) .. " pieces" .. (e.why and (" (skipped: " .. e.why .. ")") or ""))
        elseif e.kind == "nopitch" then
            S.campError = "camp of " .. e.name .. " not put up: " .. tostring(e.why)
        elseif e.kind == "moved" then
            logLine(L, w.day, band .. " moved their tents: something was built too close")
        elseif e.kind == "struck" then
            note(band .. ": camp down (" .. tostring(e.why) .. "), " .. tostring(e.pieces or 0) .. " pieces")
            if S.dlg and S.dlg.name == e.name then dialogClose() end
        end
        S.dirty = true
    end
    campLook()
end

-- ---------------------------------------------------------------- every few seconds
local function tick()
    if not CONFIG.ENABLED or not CONFIG.CAMP_VISIBLE then
        local okc, ec = pcall(campOff)
        if not okc then S.campError = "off: " .. tostring(ec) end
    end
    if not CONFIG.ENABLED then return end
    S.ticks = (S.ticks or 0) + 1
    if S.ticks % 2 == 1 then
        if CONFIG.CAMP_VISIBLE and Camp then local okl, el = pcall(campLook); if not okl then S.campError = "look: " .. tostring(el) end end
        -- carriers on the road are looked at every 3 seconds (only while a delivery is open)
        if S.cartActive then local okd, ed = pcall(cartPass); if not okd then S.cartError = "pass: " .. tostring(ed) end end
        return
    end
    local w = world()
    local key = w and w.meName or "no game"
    if CONFIG.RAISE then registerHooks() end
    if CONFIG.BUILD_ROWS and (not S.rowsOk or S.rowsWorld ~= key or S.ticks % 200 == 0) then
        local ok, done, why = pcall(ensureRows)
        if not ok then S.rowsOk = false; S.rowError = tostring(done)
        elseif not done then S.rowsOk = false; S.rowError = why
        else S.rowError = nil; S.rowsWorld = key end
    end
    if not w then return end
    local level = Bridge.levelName()
    local L = levelData(level)
    S.day, S.level = w.day, level                       -- (for the hover card's words, which read nothing of the game)
    if S.obsWorld ~= key then S.obsWorld = key; S.needScan = true end
    local ok, e = pcall(observe, w, L)
    if not ok then S.observeError = tostring(e) else S.observeError = nil end
    -- crooked companies: a theft whose day has come (nothing is read while none is planned)
    if L.thefts ~= nil then
        local okt, et = pcall(crookTick, w, L)
        if not okt then S.crookError = tostring(et) end
    end
    if CONFIG.RAISE and S.rowsOk then
        if S.wordsWorld ~= key then
            S.wordsWorld = key
            if L.pending and L.pending.words then pcall(writeWords, L.pending.words) end
        end
        local ok2, e2 = pcall(messages, w, L, level)
        if not ok2 then S.messageError = tostring(e2) else S.messageError = nil end
    end
    if CONFIG.CAMP_VISIBLE then
        local ok3, e3 = pcall(campTick, w, L)
        if not ok3 then S.campError = tostring(e3) end
    end
    -- deliveries under way (also after a load, and settled at once if the setting has been switched off)
    if L.deliveries ~= nil then
        local ok4, e4 = pcall(cartTick, w, L)
        if not ok4 then S.cartError = tostring(e4) end
    end
    if S.dirty then save() end
end

-- ---------------------------------------------------------------- the offer over the months: the look and the roll by hand
-- (the counting is further up, with the reason why no rule rolls the offer)
function Pool.engine()
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return nil, "no engine" end
    -- (FindFirstOf gives an object of that class or of one made from it; where the class itself can be found it is asked too)
    local ok, is = pcall(function()
        local cls = StaticFindObject("/Script/ManorLords.RTSMultiEngineCPP")
        if cls == nil or not valid(cls) then return true end
        return eng:IsA(cls) == true
    end)
    if ok and is == false then return nil, "the engine found is not the game's engine" end
    return eng
end
-- the calendar alone, for a look where the player has no settlement
function Pool.calendar()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    return { day = tonumber(tc.daysTotal) or 0, month = tonumber(tc.month) or 1, dom = tonumber(tc.dayOfTheMonth) or 1 }
end
-- The game's two lists as plain numbers. NO TEXT IS READ FROM AN ENTRY (a company's Name is a string inside a list
-- entry): cost and days are whole numbers, `mark` is the entry's two colours and two emblems (four whole numbers,
-- which tell one company from another without its name), `squads` is the length of its list of units. Each list's
-- length is taken first and never passed. Nothing is kept of the game's past this call.
function Pool.numbers(eng)
    local offers, paid = {}, {}
    local function plain(c, e)
        e.cost = math.floor(tonumber(c.cost) or 0)
        e.mark = math.floor(tonumber(c.colorA) or 0) .. "." .. math.floor(tonumber(c.colorB) or 0) .. "." ..
            math.floor(tonumber(c.emblemA) or 0) .. "." .. math.floor(tonumber(c.emblemB) or 0)
        e.squads = #c.units
    end
    local okA = pcall(function()
        local arr = eng.availableMercs
        local n = #arr
        for i = 1, n do
            local e = { slot = i }
            pcall(function()
                local c = arr[i]
                plain(c, e)
                e.arrivesInDays = math.floor(tonumber(c.arrivesIn) or 0)
            end)
            offers[#offers + 1] = e
        end
    end)
    local okH = pcall(function()
        eng.hiredMercs:ForEach(function(k, v)
            pcall(function()
                local id = tonumber(k:get())
                if not id then return end
                local e = { id = math.floor(id) }
                plain(v:get(), e)
                paid[#paid + 1] = e
            end)
        end)
    end)
    table.sort(paid, function(a, b) return a.id < b.id end)
    return offers, paid, okA and okH
end
-- how many of a company's squads, as the records know them by number, still stand (IsValidSquad first, then the one
-- number companyID, as everywhere in this file)
function Pool.standing(id, squads)
    local sc = FindFirstOf("SquadComponent")
    if not valid(sc) then return nil end
    local n = 0
    for _, sq in ipairs(squads) do
        pcall(function()
            if sc:IsValidSquad({ Value = sq }) ~= true then return end
            local q = sc:GetSquad({ Value = sq })
            if math.floor(tonumber(q.companyID) or -1) == id then n = n + 1 end
        end)
    end
    return n
end
-- companies_step { step = "look_offers" }: read only. w needs day, month and dom only.
function Pool.look(w, L)
    local eng, why = Pool.engine()
    if not eng then return { ok = false, step = "look_offers", error = why } end
    local offers, paid, okRead = Pool.numbers(eng)
    local p = Pool.rec(L, true)
    local out = { ok = okRead, step = "look_offers", day = w.day, month = w.month, dayOfMonth = w.dom, daysToMonthEnd = daysToMonthEnd(w),
        onOffer = #offers, inPay = #paid, offers = offers, paid = paid, says = {} }
    if not okRead then out.error = "one of the game's two lists could not be read" end
    -- each company in pay beside what the records know of it (its name is the records' own, from the look that
    -- found it; nothing more is read of the entry here)
    local ordinary, other, noSquad, unknown = 0, 0, 0, 0
    for _, e in ipairs(paid) do
        local sv = L.service[tostring(e.id)]
        if type(sv) == "table" then
            e.company, e.sinceDay = sv.name, sv.day
            e.hiredBy = sv.owner == "you" and "you" or (sv.owner == "?" and "not seen yet" or "a lord")
            if BANDS[sv.name] then ordinary = ordinary + 1 else other = other + 1 end
            if type(sv.squads) == "table" and #sv.squads > 0 then
                e.squadsKnown = #sv.squads
                e.squadsStanding = Pool.standing(e.id, sv.squads)
                if e.squadsStanding == 0 then noSquad = noSquad + 1 end
            else
                e.squadsKnown = 0
                unknown = unknown + 1
            end
        else
            e.company = "not in the records yet"
            other, unknown = other + 1, unknown + 1
        end
    end
    out.inPayWithNoSquadLeft, out.inPaySquadsNotKnown = noSquad, unknown
    -- the pool by our notes: nine ordinary companies, less those in pay, are what a roll can draw from
    out.pool = { ordinaryCompanies = Pool.ORDINARY, ordinaryInPay = ordinary, otherInPay = other, leftForARoll = math.max(0, Pool.ORDINARY - ordinary),
        note = "nine ordinary companies is a number from our notes of 2026-11-30, not read now; otherInPay are companies that are never on offer (a lord's own army) or not in the records yet" }
    -- what the records counted (plain Lua; nothing of the game is read for it)
    local rec = { offerAtLastLook = type(L.lastOffer) == "table" and L.lastOffer or {}, monthTurnsSeen = p.turns, turnsWithAnotherOffer = p.changed,
        turnsWithTheSameOffer = p.same, turnsWithNoOffer = p.empty, lastTurnDay = p.lastTurn, offersAfterLastTurn = p.lastCount,
        companiesLetGo = 0, backAgain = 0, notBackYet = 0, back = {}, away = {}, rolledByHand = tonumber(p.ownRolls) or 0 }
    local longest = 0
    for name, a in pairs(p.away) do
        if type(a) == "table" then
            rec.companiesLetGo = rec.companiesLetGo + 1
            local left = tonumber(a.left) or w.day
            if a.back then
                rec.backAgain = rec.backAgain + 1
                rec.back[#rec.back + 1] = { company = name, leftOnDay = left, leftServiceOf = a.by, backOnDay = a.back, daysAway = a.back - left, how = a.how }
            else
                rec.notBackYet = rec.notBackYet + 1
                longest = math.max(longest, w.day - left)
                rec.away[#rec.away + 1] = { company = name, leftOnDay = left, leftServiceOf = a.by, daysAway = w.day - left, monthTurnsSince = tonumber(a.turns) or 0 }
            end
        end
    end
    table.sort(rec.back, function(a, b) return a.company < b.company end)
    table.sort(rec.away, function(a, b) return a.company < b.company end)
    out.records = rec
    -- in plain words
    local says = out.says
    says[#says + 1] = #offers .. " on offer, " .. #paid .. " in pay."
    if p.turns == 0 then says[#says + 1] = "No turn of the month has been watched in this game yet."
    else
        says[#says + 1] = "Turns of the month watched: " .. p.turns .. ". The offer was another one after " .. p.changed .. ", the same after " .. p.same ..
            ", empty after " .. p.empty .. "."
    end
    if rec.companiesLetGo == 0 then says[#says + 1] = "No company has left anybody's pay while the plugin watched."
    else
        says[#says + 1] = "Of " .. rec.companiesLetGo .. " companies that left somebody's pay, " .. rec.backAgain .. " were on offer or hired again" ..
            (rec.notBackYet > 0 and ("; " .. rec.notBackYet .. " not yet, the longest for " .. longest .. " days.") or ".")
    end
    if noSquad > 0 then
        says[#says + 1] = noSquad .. " in pay with no squad left standing: while such a record stays in the game's list, the game's roll leaves that company out."
    end
    if Pool.ORDINARY - ordinary < 3 then
        says[#says + 1] = "Fewer than three ordinary companies are free: the game cannot fill the offer until one leaves somebody's pay."
    end
    return out
end
-- companies_step { step = "reroll_once", go = true }: the game's own roll, once, by hand. Without go = true it only
-- says what it would do and what stands in the way. Refused: in a battle of the player's (or when that cannot be
-- told), while the game's hire screen is open (when that can be told; screen = "ignore" for a watcher who has
-- closed it), and while a band is camped by the player (camps = true to roll all the same: a camped band the roll
-- drops strikes camp by the usual rule). There is no undo: an offer cannot be put back from here.
function Pool.rerollOnce(args, w, L)
    local out = { ok = true, step = "reroll_once", call = "engine:rerollMercenaries()", checks = {},
        does = "The game's own roll, the one it makes by itself on the first day of each month: the offer is emptied and up to three companies are drawn from those nobody has in pay. Companies in pay are not touched, whoever pays them, and the other lords hire from the new offer as from any other. The game puts one 'New Mercenary Companies available' notice in your log.",
        undo = "none: the old offer cannot be put back. The game's own roll on the first day of the next month replaces this one.",
        rides = "What the bands remember of you (goodwill, regard, prices) is kept by name and stays. A camped band the roll drops strikes camp as it would at a turn of the month. The names gone from the list are not taken for offers somebody hired away." }
    local eng, why = Pool.engine()
    if not eng then out.ok, out.error = false, why; return out end
    local no = nil
    -- a battle of the player's: the battle watch's own word (plain Lua), and this file's records of the player's companies
    local watch = Bridge.G and Bridge.G.watch
    local b = type(watch) == "table" and watch.battle or nil
    local fighting = false
    for _, sv in pairs(L.service) do if type(sv) == "table" and sv.owner == "you" and sv.fight then fighting = true end end
    if type(b) == "table" and b.on == true or fighting then
        out.checks.battle = "a battle of yours is on"
        no = no or "not during a battle of yours"
    elseif type(b) ~= "table" then
        out.checks.battle = "cannot be told: the battle watch is not running"
        no = no or "whether a battle is on cannot be told (the battle watch is not running)"
    else
        out.checks.battle = "no battle of yours"
    end
    -- the game's hire screen (the camp file's own read of it; 0 visible, 1 collapsed, 2 hidden, 3 and 4 shown but not clickable)
    out.checks.hireScreen = "could not be told"
    pcall(function()
        local C = campLib()
        if not (C and C.hireRead) then return end
        local r = C.hireRead()
        local v = type(r) == "table" and r.ok == true and tonumber(r.screenVisibility) or nil
        if v == nil then return end
        out.checks.hireScreenVisibility = v
        out.checks.hireScreen = (v == 1 or v == 2) and "closed" or "open"
    end)
    if out.checks.hireScreen == "open" and args.screen ~= "ignore" then
        no = no or "the hire screen reads as open: close it first (or add screen = \"ignore\" when it is closed and still reads so)"
    end
    -- bands camped by the player
    local camped = 0
    for _ in pairs(L.camp) do camped = camped + 1 end
    out.checks.campedByYou = camped
    if camped > 0 and args.camps ~= true then
        no = no or (camped .. " camped by you: a camped band the roll drops strikes camp at once, with its farewell note if it was announced. Wait until they have gone, or add camps = true")
    end
    local offers, paid, okRead = Pool.numbers(eng)
    if not okRead then no = no or "the game's two lists could not be read" end
    out.before = { onOffer = #offers, inPay = #paid, offers = offers }
    if args.go ~= true then
        out.would = out.call
        out.standsInTheWay = no or "nothing"
        out.note = "add go = true to do it"
        return out
    end
    if no then out.ok, out.error = false, no; return out end
    Bridge.log("companies step reroll_once: engine:rerollMercenaries() (on offer " .. #offers .. ", in pay " .. #paid .. ")")
    local ok, e = pcall(function() eng:rerollMercenaries() end)
    if not ok then out.ok, out.error = false, tostring(e); return out end
    S.ownRoll = true
    local p = Pool.rec(L)
    p.ownRolls, p.lastOwnRoll = (tonumber(p.ownRolls) or 0) + 1, w.day
    S.dirty = true
    local offers2, paid2 = Pool.numbers(eng)
    out.after = { onOffer = #offers2, inPay = #paid2, offers = offers2 }
    -- by the numbers: which offers are the same companies as before, and that nobody's company was touched
    local had, kept = {}, 0
    for _, o in ipairs(offers) do if o.mark then had[o.mark .. "|" .. tostring(o.cost)] = true end end
    for _, o in ipairs(offers2) do if o.mark and had[o.mark .. "|" .. tostring(o.cost)] then kept = kept + 1 end end
    out.offersDrawnAgain, out.offersNew = kept, #offers2 - kept
    local same = #paid == #paid2
    for i, a in ipairs(paid) do
        local c = paid2[i]
        if not (c and c.id == a.id and c.cost == a.cost and c.mark == a.mark and c.squads == a.squads) then same = false end
    end
    out.inPayUntouched = same
    out.result = "on offer " .. #offers .. " -> " .. #offers2 .. " (" .. kept .. " drawn again, " .. (#offers2 - kept) .. " new); in pay " .. #paid .. " -> " .. #paid2 ..
        (same and ", untouched" or ", CHANGED")
    out.note = "look at the hire screen: it shows the new offer. Your log has one more 'New Mercenary Companies available' line."
    return out
end
-- for the status: what is proven, what the plugin does about the offer, the last error
function Pool.status(L)
    local out = { rule = "none. The game rolls the offer itself on the first day of each month, for you and the other lords alike, and a company nobody has in pay may be drawn again. This plugin never rolls the offer by itself.",
        proven = { REROLL = Pool.PROVEN.REROLL },
        provenWords = Pool.PROVEN.REROLL and "REROLL: the step reroll_once has passed in play." or "REROLL: the step reroll_once has not been watched in play yet. Nothing waits for it.",
        does = "It counts, in its records only: the turns of the month and whether the offer changed, and for each company that left somebody's pay when it was on offer again. companies_step { step = \"look_offers\" } shows it.",
        lastError = S.poolError or S.poolStepError or "none" }
    if type(L) == "table" then
        local p = Pool.rec(L, true)
        local let, back = 0, 0
        for _, a in pairs(p.away) do if type(a) == "table" then let = let + 1; if a.back then back = back + 1 end end end
        out.monthTurnsSeen, out.turnsWithAnotherOffer, out.companiesLetGo, out.backAgain = p.turns, p.changed, let, back
        out.rolledByHand = tonumber(p.ownRolls) or 0
    end
    return out
end
if Bridge.TESTKIT then S.test = { Pool = Pool } end   -- (for the desk tests of tools\testkit: seen only there)

-- ---------------------------------------------------------------- reports
local function cmdStatus()
    local out = { feature = "companies", enabled = CONFIG.ENABLED, rowsAdded = CONFIG.BUILD_ROWS and S.rowsOk == true, messagesShown = CONFIG.RAISE,
        announce = CONFIG.ANNOUNCE, buyFromYou = CONFIG.BUY_FROM_YOU, rowError = S.rowError or "none", observeError = S.observeError or "none",
        messageError = S.messageError or "none", prepError = S.prepError or "none", hookError = S.hookError or "none",
        raisedThisRun = S.raised or 0, settledThisRun = S.settled or 0, offer = {}, camps = {}, inService = {}, bands = {},
        waitingForYourAnswer = "nothing", queued = {}, notesWaiting = 0, lately = {}, steps = S.steps, learnedHireCost = S.learnedHireCost or "not seen yet" }
    out.offerRule = Pool.status(nil)       -- the offer over the months: what is proven, what is done, the last error
    pcall(function()
        local w = world()
        if not w then out.world = "no settlement"; return end
        local L = levelData(Bridge.levelName())
        out.offerRule = Pool.status(L)
        out.day, out.daysToMonthEnd = w.day, daysToMonthEnd(w)
        for _, c in ipairs(readOffer() or {}) do
            local h = history(L, c.name)
            local r = regardOf(h, w.day)
            out.offer[#out.offer + 1] = { company = c.name, title = bandTitle(c.name), cost = c.cost, arrivesInDays = c.arrivesIn, camp = c.region,
                units = table.concat(c.units, ", "), regard = r, mood = regardWords(r), rebate = CONFIG.REBATE and r5(c.cost * rebateShare(r)) or 0,
                mayCampFromDay = type(L.nextVisit) == "table" and L.nextVisit[c.name] or "not seen yet" }
        end
        local picking = Camp and Camp.picking() or nil
        for name, cp in pairs(L.camp) do
            local e = { company = name, since = cp.day, leavesInDays = math.max(0, (cp.leave or w.day) - w.day), at = cp.region,
                announced = cp.announced == true, welcomed = cp.welcomed == true, barred = cp.barred == true, warned = cp.warned == true, hired = cp.hired == true }
            -- the visible camp: where, and how many pieces stand now
            local where
            if type(cp.site) == "table" and cp.site.failed then where = "no spot: " .. tostring(cp.site.failed) .. " (tried day " .. tostring(cp.site.day) .. ")"
            elseif type(cp.site) == "table" and cp.site.x then where = (Camp and Camp.words(cp.site) or "chosen") .. " (x " .. cp.site.x .. ", y " .. cp.site.y .. ")"
            elseif picking == name then where = "being chosen"
            elseif cp.welcomed and not cp.barred and not cp.hired then where = "not chosen yet"
            else where = "none (not welcomed, or barred or hired)" end
            e.camp = { where = where, piecesStanding = Camp and Camp.standing(name) or 0, piecesPut = Camp and Camp.record(name) and #(Camp.record(name).pieces or {}) or 0,
                outlined = Camp and Camp.record(name) and Camp.record(name).lit == true or false,
                followersUsed = type(cp.followersUsed) == "table" and cp.followersUsed or {} }
            out.camps[#out.camps + 1] = e
        end
        out.campSettings = { visible = CONFIG.CAMP_VISIBLE, click = CONFIG.CAMP_CLICK, hoverCard = CONFIG.CAMP_HOVER_CARD, highlight = CONFIG.CAMP_HIGHLIGHT,
            hireOpens = CONFIG.CAMP_HIRE_OPENS }
        out.campDialog = S.dlg and (S.dlg.name .. " (" .. tostring(S.dlg.mode) .. ")") or "closed"
        out.campHover = S.hoverName or "nothing"
        out.campClicksThisRun = S.clicks or 0
        out.campError = S.campError or "none"
        out.campLoadError = S.campLoadError or "none"
        -- deliveries (CART_DELIVERIES): what is under way, and the switches
        out.cartSettings = { on = CONFIG.CART_DELIVERIES == true, carryEach = CONFIG.CART_CARRY_EACH, carriers = CONFIG.CART_CARRIERS,
            giveUpDays = CONFIG.CART_GIVE_UP_DAYS, look = CONFIG.CART_LOOK == true, handcart = CONFIG.CART_HANDCART == true }
        out.deliveries = "none under way"
        if type(L.deliveries) == "table" and #L.deliveries > 0 and cartLib() then
            local okd, st = pcall(Cart.status, L, itemName)
            out.deliveries = okd and st or ("could not be read: " .. tostring(st))
        end
        out.cartError = S.cartError or "none"
        out.cartLoadError = S.cartLoadError or "none"
        -- crooked companies (read only: no seed is made here; "not decided yet" until a band has been asked about)
        local cr = { on = CONFIG.CROOKED == true, share = CONFIG.CROOKED_SHARE, theft = CONFIG.CROOKED_THEFT, seed = L.crookSeed or "not decided yet",
            forced = type(L.crookForce) == "table" and L.crookForce or {}, error = S.crookError or "none", bands = {}, thefts = {} }
        local seen = {}
        for _, c in ipairs(readOffer() or {}) do seen[c.name] = true end
        for name in pairs(L.camp) do seen[name] = true end
        for name in pairs(seen) do
            local cp = L.camp[name]
            cr.bands[#cr.bands + 1] = { company = name, crooked = crooked(L, name, true), tell = crookHint(L, name, cp, true) or "none",
                bargainTaken = cp and type(cp.bargain) == "table" and cp.bargain.day or nil }
        end
        for name, t in pairs(type(L.thefts) == "table" and L.thefts or {}) do
            if type(t) == "table" then
                cr.thefts[#cr.thefts + 1] = { company = name, bargainDay = t.day, dueDay = t.due, gain = t.gain, done = t.done == true,
                    took = t.done and lootWords(t.took, t.wealth) or nil, worth = t.worth }
            end
        end
        out.crooked = cr
        for id, sv in pairs(L.service) do
            out.inService[#out.inService + 1] = { id = id, company = sv.name, owner = sv.owner, since = sv.day, men = sv.alive, lost = sv.lost or 0,
                fights = sv.fights or 0, months = sv.months or 0, squads = sv.squads and #sv.squads or 0 }
        end
        for name, h in pairs(L.bands) do
            local r = regardOf(h, w.day)
            local lords = {}
            for lord, e in pairs(h.lords or {}) do lords[#lords + 1] = lord .. " x" .. tostring(type(e) == "table" and e.times or 0) end
            -- goodwill: the part of their regard that answers and tales gave (before the years fade it);
            -- goodwillAsked: how much of it other plugins added through the service "companies.goodwill"
            out.bands[#out.bands + 1] = { company = name, regard = r, mood = regardWords(r), goodwill = tonumber(h.goodwill) or 0,
                goodwillAsked = h.goodwillAsked, goodwillAskedOnDay = h.goodwillAskedDay, visits = h.visits, hired = h.hired, months = h.months,
                fights = h.fights, won = h.won, lost = h.lost, menLost = h.menLost, unpaid = h.unpaid, dismissedEarly = h.dismissedEarly,
                barred = h.barred, welcomed = h.welcomed, traded = h.traded, followers = h.followers, servedLords = lords,
                stole = h.stole, stolen = h.stolen }
        end
        if L.pending then out.waitingForYourAnswer = tostring(L.pending.title) end
        for _, q in ipairs(L.queue) do out.queued[#out.queued + 1] = q.kind .. " " .. tostring(q.name) .. (q.which and (" " .. q.which) or "") end
        out.notesWaiting = #L.notes
        out.nextMessageNotBeforeDay = L.nextMsgDay or 0
        for i = #L.log, math.max(1, #L.log - 14), -1 do out.lately[#out.lately + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
    end)
    return out
end

-- Every message as it would read, for each band, with a stand-in settlement and history. Touches nothing in
-- the game (prices come from the item table's values). args: { company = "vultures", regard = 20, people = 40,
-- silver = 200, wealth = 200, hired = 1, menLost = 12, lord = "Hildebolt", retinue = true }
local function cmdDry(args)
    args = args or {}
    local people = tonumber(args.people) or 40
    local s = clamp(people / 40, 0.5, 3) * CONFIG.SCALE
    local stand = { me = { silver = tonumber(args.silver) or 200 }, region = nil, people = people, day = 1000, month = 6, dom = 10, meName = "you" }
    local saved = { silverOf = silverOf, wealthOf = wealthOf, hasRetinue = hasRetinue }
    local wealth = tonumber(args.wealth) or 200
    local L = { bands = {}, camp = {}, service = {}, queue = {}, notes = {}, log = {} }
    local out = {}
    local names = {}
    if args.company then names = { tostring(args.company) } else for n in pairs(BANDS) do names[#names + 1] = n end; table.sort(names) end
    -- stand-ins for the two purses (the real ones read the game)
    silverOf = function() return stand.me.silver end
    wealthOf = function() return wealth end
    if args.retinue ~= nil then hasRetinue = function() return args.retinue == true end end
    local ok, err = pcall(function()
        for _, name in ipairs(names) do
            local h = history(L, name)
            h.visits = 2; h.hired = tonumber(args.hired) or 0; h.menLost = tonumber(args.menLost) or 0
            h.goodwill = tonumber(args.regard) or 0; h.lastDealt = stand.day
            if args.lord then h.lords[tostring(args.lord)] = { times = 1, last = stand.day - 100 } end
            local cp = { day = stand.day, region = "Schwarzholz", cost = 60, units = { "mercenary_infantry", "Mercenary_Archers" }, leave = stand.day + 20 }
            L.camp[name] = cp
            local list = {}
            list[#list + 1] = prepArrive(stand, L, { name = name, cost = 60, units = cp.units, region = cp.region })
            list[#list + 1] = prepTrade(stand, L, name, cp, s)
            for _, f in ipairs(bandOf(name).followers) do list[#list + 1] = prepFollower(stand, L, name, cp, s, f) end
            for _, c in ipairs(bandOf(name).camp) do list[#list + 1] = prepCamp(stand, L, name, cp, s, c) end
            cp.leave = stand.day + 3                          -- three days before they strike camp
            list[#list + 1] = prepLeave(stand, L, name, cp, s)
            cp.leave = stand.day + 20
            local msgs = {}
            for _, m in ipairs(list) do if m then msgs[#msgs + 1] = { kind = m.kind, title = m.title, text = m.text, first = m.la, second = m.lb } end end
            out[#out + 1] = { company = name, regard = regardOf(h, stand.day), mood = regardWords(regardOf(h, stand.day)), messages = msgs }
        end
    end)
    silverOf, wealthOf, hasRetinue = saved.silverOf, saved.wealthOf, saved.hasRetinue
    if not ok then return { ok = false, error = tostring(err) } end
    return { ok = true, bands = out }
end

-- What each camp's quartermaster would offer today, read only. args: { people = 30 } to see a young village's terms
-- (the settlement's real stores and prices; only the size is pretended).
local function cmdDeals(args)
    args = args or {}
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    if args.people then w.people = tonumber(args.people) or w.people end
    local L = levelData(Bridge.levelName())
    S.hungerCache = nil
    local hl, food = hunger(w)
    local out = { ok = true, people = w.people, early = isEarly(w), hunger = hl, foodInStore = food, granary = storeFor(w, true) ~= nil,
        silver = silverOf(w), wealth = wealthOf(w), camps = {} }
    for name, cp in pairs(L.camp) do
        local r = regardOf(history(L, name), w.day)
        local deals, why = dealsFor(w, L, name, cp, r, scaleOf(w))
        local e = { company = name, regard = r, deals = {}, why = why }
        for _, d in ipairs(deals) do e.deals[#e.deals + 1] = d.label .. "  ||  " .. d.text end
        out.camps[#out.camps + 1] = e
    end
    if #out.camps == 0 then
        -- no camp: a stand-in camp of each band in the offer, so the deals can be read anyway
        for _, c in ipairs(readOffer() or {}) do
            local r = regardOf(history(L, c.name), w.day)
            local deals, why = dealsFor(w, L, c.name, { cost = c.cost }, r, scaleOf(w))
            local e = { company = c.name .. " (not camped: a stand-in)", regard = r, deals = {}, why = why }
            for _, d in ipairs(deals) do e.deals[#e.deals + 1] = d.label .. "  ||  " .. d.text end
            out.camps[#out.camps + 1] = e
        end
    end
    return out
end

-- ---------------------------------------------------------------- the untested native levers, one per request
-- Each step makes exactly ONE game call or write that has never been run in this game, after logging it to
-- UE4SS.log. Run them with the player, right after a save, safest first. args: { step = "...", ... }.
--
-- TWO RULES FOR WHOEVER ADDS A STEP OR A LEVER HERE (2026-12-13; nothing in this file breaks them today):
--   * UNIT NAMES. No step here writes a company's list of units: row_cost and offer_cost write `cost` alone, and
--     every `units` this file holds is a plain Lua copy for the records. NEVER write a unit name into a company's
--     `units` (a row of DT_MercenaryCompanies, an entry of availableMercs or of hiredMercs) without first finding
--     its row in the unit table (engine.DT_Units: go through the row names, write only when the name is met). For
--     a unit name with no row the game's squad maker gives back an invalid squad and the hire goes on to use it
--     (knowledge\game\inside-hiremercs.md; knowledge\crash-rules\old-table-paks-on-a-newer-game.md, case 4). The
--     check stands ready in the fair_fight plugin: EQUAL.unitNameOk.
--   * SQUADS. This file makes, orders and removes no squad: it reads them (scanCompanySquads, squadState). Should
--     that change, the rules another mod's author measured on this game version hold (knowledge\techniques\
--     acting-for-another-lords-pawn.md; kept as code in fair_fight: EQUAL.mayMake, gameSendHome): never company
--     number 0 (the game numbers its own hires from 0: use 1000 and up); never an order for a squad with no men;
--     never an empty squad that is not militia; remove a squad only when none of its torches is in the air (halt,
--     wait 4 seconds of running game time); orders for another lord's squad go through that lord's own pawn; and
--     removeSquad on a hired squad leaves the company's record and its pay contract behind (the Disband skill,
--     SquadComponent:SetSkillActive(handle, 0, true, true), ends a company properly).
--   * row_cost has NEVER been run. The fair_fight plugin's step "baron_price" is the same write, guarded (the row
--     by its name, the cost the game is known to have there, read back, put back): prove it there first.
local STEPS = {
    { "visits", "read only: the camp schedule: who is camped and until which day, when each band in the offer may camp by you (away, due, no room), and the odds of 0, 1 or 2 camps" },
    { "row_cost", "write one Int field on a DT_MercenaryCompanies row: { company = 'crazy_goose', cost = 80 } (the price of that company's future offers; read back at once)" },
    { "row_cost_back", "put back the cost row_cost changed" },
    { "mark_log", "SHUT 2026-12-13 (it read the player's log entry by entry, which the crash rules forbid): was pawn:MarkLogIndexAsDisplayed(i) on the newest 'New Mercenary Companies available' log entry" },
    { "card_text", "SetText on traits_txt of the hire screen's first company card (the hire screen must be open): their regard and history" },
    { "offer_cost", "write availableMercs[i].cost in place: { company = 'brigands', cost = 25 } (does the hire screen and the hire itself use it?)" },
    { "offer_cost_back", "put back the cost offer_cost changed" },
    { "take_goods", "region:consumeGood(item, amt, store, false, true, false): { item = 216, amt = 1 } (taking goods, needed for BUY_FROM_YOU)" },
    { "add_log", "pawn:addLog(FName('dd_co'), text, '', 0, location, region): a line in the game's own log instead of a full message" },
    { "spawn_merchant", "SHUT 2026-12-13 (the call is on the list of calls nobody makes): was engine:spawnFreeMerchant(your region): by the reading of the game's code (2026-12-13, untested in play) not 'a merchant set off toward your lands' but one more trade ROUTE merchant for that region; the game calls it itself every day and keeps two travelling merchants a trade point, and on a map with no trade points the call divides by zero. It makes a unit: save first" },
    -- the offer over the months (Pool): the look first, then the one write
    { "look_offers", "read only, safe at any time: how many companies are on offer and how many in pay, each as plain numbers (no name is read from the game's lists), and what the records counted over the months: the turns seen, whether the offer changed, which companies came back on offer after they left somebody's pay" },
    { "reroll_once", "engine:rerollMercenaries(), the game's own roll, ONCE: { go = true }. Without go it says what it would do and what stands in the way (a battle of yours, the hire screen open, a band camped by you). The game logs its notice; there is no undo (the next month's own roll replaces it)" },
    -- deliveries (deliveries.lua; research\company_deliveries.md has the ladder with what to look at). Without go = true each says what it would do.
    { "cart_dry", "no game call: the delivery rules on stand-ins, every scenario (buy, sell, swap, deaths, re-tasking, stuck, a struck camp, a load ...)" },
    { "cart_who", "read only: the camp's meeting point, your storehouses and granaries, who could carry now (idle grown-ups, storehouse folk first), deliveries under way" },
    { "cart_walk", "proven call (GoToLocation), new place: ONE idle villager walks to the camp's meeting point: { go = true } (name = '...' to choose); then cart_watch" },
    { "cart_watch", "read only: the villager of cart_walk / cart_back: task, still our walk?, metres to go, metres moved, pace" },
    { "cart_back", "proven call (GoToLocation), new place: the same villager walks to the door side of the nearest storehouse: { go = true } (granary = true for a granary)" },
    { "carry_equip", "NEVER RUN: unit:equipResource(item, false) on that villager: { go = true, item = 348 } (does the villager hold the goods?)" },
    { "carry_clear", "NEVER RUN: unit:unequip(1), the hands, on that villager: { go = true }" },
    { "cart_equip", "NEVER RUN: unit:equip(218 Handcart, true, false) on that villager: { go = true } (a handcart?)" },
    { "cart_clear", "NEVER RUN: unit:unequip(4), the handcart's slot, on that villager: { go = true }" },
    { "cart_settle", "proven calls: every delivery under way settled at once (goods into and out of the stores as without deliveries): { go = true }" },
    { "cart_test", "records only: { what = 'lose', go = true } a carrier is taken for lost; { what = 'strike', go = true } the camp is taken for struck; the next looks do the rest" },
    -- crooked companies (research\crooked_companies.md has the ladder)
    { "crook_list", "read only (but for the per-save seed, made in the records if missing): which bands are crooked, their tell, the bargain each camp would offer now, the thefts planned" },
    { "crook_force", "records only: { company = 'crazy_goose', crooked = true } makes that band crooked in this save (false: honest; clear = true: back to its seed); welcome = true also welcomes it if camped (as 'Send for their captain')" },
    { "crook_plan", "read only: what a theft would take now: { company = '...' } (its planned theft's gain) or { gain = 60 }" },
    { "crook_due", "records only: the planned theft of { company = '...' } falls due today; the next full look (6 s) carries it out" },
    { "crook_steal", "proven writes (consumeGood, regional wealth): the planned theft of { company = '...' } at once: { go = true } (without go: the plan)" },
}
local function cmdStep(args)
    args = args or {}
    local step = tostring(args.step or "list")
    if step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].result) .. "]") or "") end
        local camp = {}
        if campLib() then
            for _, s in ipairs(Camp.STEPS) do camp[#camp + 1] = s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].ok) .. "]") or "") end
        end
        return { ok = true, steps = list, campSteps = camp, note = "one call per request; save first; hireMercs is deliberately not offered" }
    end
    -- the visible camp's steps (developer tools: company_camp.lua; the dialog's two here, they need this module's words)
    if step:sub(1, 5) == "camp_" then
        if not campLib() then return { ok = false, error = "company_camp.lua could not be loaded: " .. tostring(S.campLoadError) } end
        local res
        if step == "camp_dialog" then
            local name = args.company and tostring(args.company) or nil
            if not name then
                local L = levelData(Bridge.levelName())
                for n in pairs(L.camp) do if Camp.isPitched(n) then name = n; break end end
            end
            if not name then return { ok = false, error = "no camp stands; give { company = '...' }" } end
            local ok, why = dialogOpen(name)
            res = { ok = ok == true, company = name, error = (not ok) and tostring(why) or nil, buttons = (ok and Camp.ui.isOpen("dialog")) and "Trade, Camp followers, Hire, Close" or nil }
        elseif step == "camp_dialog_close" then
            dialogClose(); hoverHide()
            res = { ok = true }
        elseif step == "camp_show" or step == "camp_hide" then
            local oks, r = pcall(Visit.campShow, step, args)
            res = oks and r or { ok = false, error = tostring(r) }
        else
            local okc, r = pcall(Camp.step, args)
            res = okc and r or { ok = false, error = tostring(r) }
        end
        S.steps[step] = { day = (world() or {}).day, ok = type(res) == "table" and res.ok, result = type(res) == "table" and (res.result or res.error) or nil }
        return res
    end
    -- the deliveries' steps (deliveries.lua): cart_dry touches nothing; the others, one call per request
    if step == "cart_dry" then
        if not cartLib() then return { ok = false, error = "deliveries.lua could not be loaded: " .. tostring(S.cartLoadError) } end
        local okd, r = pcall(Cart.dry, args)
        return okd and r or { ok = false, error = tostring(r) }
    end
    -- the offer over the months: the look, read only (it needs the calendar, not a settlement of the player's)
    if step == "look_offers" then
        local lw = world() or Pool.calendar()
        if not lw then return { ok = false, step = step, error = "no running game" } end
        local okl, res = pcall(Pool.look, lw, levelData(Bridge.levelName()))
        if not okl then S.poolStepError = tostring(res); res = { ok = false, step = step, error = tostring(res) } end
        S.steps[step] = { day = lw.day, ok = res.ok, result = res.error or (tostring(res.onOffer) .. " on offer, " .. tostring(res.inPay) .. " in pay") }
        return res
    end
    if step == "reroll" then return { ok = false, error = "this step is reroll_once now: it says what it would do, and rolls only with go = true" } end
    if step == "mark_log" then return { ok = false, error = "shut on 2026-12-13: the step read the player's log entry by entry, which the crash rules forbid. The notice of a roll cannot be made quiet from here" } end
    if step == "spawn_merchant" then return { ok = false, error = "shut on 2026-12-13: engine:spawnFreeMerchant is on the list of calls nobody makes" } end
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    -- the game's own roll by hand, once (Pool.rerollOnce: refused in a battle, with the hire screen open, with a camp standing)
    if step == "reroll_once" then
        local L = levelData(Bridge.levelName())
        local okr, res = pcall(Pool.rerollOnce, args, w, L)
        if not okr then S.poolStepError = tostring(res); res = { ok = false, step = step, error = tostring(res) } end
        if args.go == true then
            S.steps[step] = { day = w.day, ok = res.ok, result = res.result or res.error }
            Bridge.log("companies step reroll_once done: " .. tostring(res.ok) .. " " .. tostring(res.result or res.error))
        end
        if S.dirty then save() end
        return res
    end
    if step:sub(1, 5) == "cart_" or step:sub(1, 6) == "carry_" then
        if not cartLib() then return { ok = false, error = "deliveries.lua could not be loaded: " .. tostring(S.cartLoadError) } end
        local L = levelData(Bridge.levelName())
        local okc, res = pcall(Cart.step, cartEnv(), w, L, args)
        if not okc then res = { ok = false, error = tostring(res) } end
        S.steps[step] = { day = w.day, ok = type(res) == "table" and res.ok, result = type(res) == "table" and (res.result or res.error or res.wouldDo) or nil }
        if type(L.deliveries) == "table" then S.cartActive = true end
        if S.dirty then save() end
        return res
    end
    -- crooked companies: records and reads, and crook_steal's proven writes with go = true
    if step:sub(1, 6) == "crook_" then
        local L = levelData(Bridge.levelName())
        local company = args.company and tostring(args.company) or nil
        local function planWords(gain)
            local took, wealth, worth, target = steal(w, L, company or "?", { gain = gain }, true)
            return { gain = gain, target = target, worth = worth, took = lootWords(took, wealth), people = w.people }
        end
        local res
        if step == "crook_list" then
            res = { ok = true, on = CONFIG.CROOKED == true, share = CONFIG.CROOKED_SHARE, theft = CONFIG.CROOKED_THEFT, bands = {}, thefts = {} }
            local names = {}
            for _, c in ipairs(readOffer() or {}) do names[c.name] = true end
            for n in pairs(L.camp) do names[n] = true end
            for n in pairs(BANDS) do names[n] = true end
            for n in pairs(names) do
                local cp = L.camp[n]
                local e = { company = n, crooked = crooked(L, n), temper = bandOf(n).temper, camped = cp ~= nil, tell = crookHint(L, n, cp) or "none" }
                if cp then
                    local okb, bd = pcall(bargainDeal, w, L, n, cp, scaleOf(w))
                    e.bargain = okb and (bd and (bd.label .. "  ||  " .. bd.text .. "  ||  gain " .. tostring(bd.bargain.gain)) or (type(cp.bargain) == "table" and ("taken on day " .. tostring(cp.bargain.day)) or "none")) or ("error: " .. tostring(bd))
                end
                res.bands[#res.bands + 1] = e
            end
            table.sort(res.bands, function(a, b) return a.company < b.company end)
            for n, t in pairs(type(L.thefts) == "table" and L.thefts or {}) do
                if type(t) == "table" then res.thefts[#res.thefts + 1] = { company = n, bargainDay = t.day, dueDay = t.due, gain = t.gain, done = t.done == true, worth = t.worth } end
            end
            res.seed = L.crookSeed
            if S.dirty then save() end
        elseif step == "crook_force" then
            if not company then return { ok = false, error = "give { company = '...', crooked = true }" } end
            L.crookForce = type(L.crookForce) == "table" and L.crookForce or {}
            if args.clear then L.crookForce[company] = nil else L.crookForce[company] = args.crooked ~= false end
            if next(L.crookForce) == nil then L.crookForce = nil end
            -- welcome = true: the camped band is welcomed as the arrival's "Send for their captain" does (records only;
            -- the camp is then pitched by the village at the next looks), for a test without waiting for an arrival
            local welcomed = nil
            if args.welcome == true and L.camp[company] then
                local cp = L.camp[company]
                if not cp.welcomed then
                    cp.welcomed, cp.barred = true, nil
                    local h = history(L, company)
                    h.welcomed = (h.welcomed or 0) + 1
                    h.lastDealt = w.day
                end
                welcomed = true
            end
            S.dirty = true
            save()
            res = { ok = true, company = company, crooked = crooked(L, company), forced = L.crookForce and L.crookForce[company], welcomed = welcomed,
                result = company .. (crooked(L, company) and " crooked" or " honest") .. (welcomed and ", welcomed" or "") }
        elseif step == "crook_plan" then
            local t = company and type(L.thefts) == "table" and L.thefts[company] or nil
            local gain = tonumber(args.gain) or (type(t) == "table" and tonumber(t.gain)) or nil
            if not gain then return { ok = false, error = "give { company = '...' } with a planned theft, or { gain = 60 }" } end
            res = { ok = true, plan = planWords(gain), note = "nothing was taken" }
        elseif step == "crook_due" or step == "crook_steal" then
            local t = company and type(L.thefts) == "table" and L.thefts[company] or nil
            if type(t) ~= "table" then return { ok = false, error = "no theft planned for " .. tostring(company) .. " (take a crooked band's bargain at its camp first)" } end
            if t.done then return { ok = false, error = "already done on day " .. tostring(t.doneDay) .. ": " .. lootWords(t.took, t.wealth) } end
            if step == "crook_due" then
                t.due = w.day
                S.dirty = true
                save()
                res = { ok = true, result = "due today (day " .. w.day .. "); the next full look carries it out", plan = planWords(tonumber(t.gain) or 0) }
            elseif args.go ~= true then
                res = { ok = true, wouldDo = planWords(tonumber(t.gain) or 0), note = "add go = true to steal it now" }
            else
                Bridge.log("companies step crook_steal: the theft of " .. company .. " now (consumeGood, regional wealth)")
                local took, wealth, worth, target = steal(w, L, company, t, false)
                if L.camp[company] and worth > 0 then L.camp[company].robbed = w.day end
                save()
                res = { ok = true, result = (worth > 0 and lootWords(took, wealth) or "nothing taken") .. " (worth " .. worth .. ", target " .. target .. ")",
                    note = "found out when the band leaves (the 'have gone' note); the camp's front page says goods are missing" }
            end
        end
        if not res then return { ok = false, error = "unknown step" } end
        S.steps[step] = { day = w.day, ok = res.ok, result = res.result or res.error }
        return res
    end
    -- the camp schedule, read only: who is camped and until when, when each band may come again, and the odds
    if step == "visits" then
        local L = levelData(Bridge.levelName())
        local nv = type(L.nextVisit) == "table" and L.nextVisit or {}
        local sLo, sHi = Visit.stayRange()
        local aLo, aHi = Visit.awayRange()
        local res = { ok = true, day = w.day, daysToMonthEnd = daysToMonthEnd(w), maxCamps = Visit.most(), stayDays = sLo .. "-" .. sHi, awayDays = aLo .. "-" .. aHi,
            seed = L.visitSeed or "not made yet", camped = {}, offered = {}, other = {} }
        for name, cp in pairs(L.camp) do
            res.camped[#res.camped + 1] = { company = name, since = cp.day, leavesOnDay = cp.leave, daysLeft = math.max(0, (tonumber(cp.leave) or w.day) - w.day) }
        end
        local inOffer = {}
        for _, c in ipairs(readOffer() or {}) do
            inOffer[c.name] = true
            if not L.camp[c.name] then
                local at = tonumber(nv[c.name])
                local why
                if not at then why = "first sight: its day is fixed at the next look"
                elseif w.day < at then why = "away until day " .. at .. " (" .. (at - w.day) .. " days)"
                elseif Visit.count(L) >= Visit.most() then why = "due, but no room (" .. Visit.count(L) .. " camped)"
                elseif daysToMonthEnd(w) - 1 < sLo then why = "due, but too near the turn of the month"
                else why = "due: camps at the next look" end
                res.offered[#res.offered + 1] = { company = c.name, status = why, hireable = "yes, on the game's mercenary screen" }
            end
        end
        for name, at in pairs(nv) do
            if not inOffer[name] and not L.camp[name] then res.other[#res.other + 1] = { company = name, mayComeFromDay = at, note = "not in the game's offer now" } end
        end
        -- the share of the time a band is camped, and with 3 bands on offer the chance of 0, 1 or 2 camps at once
        local f = ((sLo + sHi) / 2) / ((sLo + sHi) / 2 + (aLo + aHi) / 2)
        local function pct(x) return math.floor(x * 1000 + 0.5) / 10 .. "%" end
        res.odds = { campedShareOfTime = pct(f), withThreeBands = { none = pct((1 - f) ^ 3), one = pct(3 * f * (1 - f) ^ 2), two = pct(3 * f * f * (1 - f)), three = pct(f ^ 3) },
            note = "rough: a due band also has to be in the game's offer, and MAX_CAMPS caps it" }
        S.steps[step] = { day = w.day, ok = true, result = #res.camped .. " camped" }
        return res
    end
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return { ok = false, error = "no engine" } end
    local res, err = nil, nil
    local function record(ok, result)
        S.steps[step] = { day = w.day, ok = ok, result = result }
        Bridge.log("companies step " .. step .. " done: " .. tostring(ok) .. " " .. tostring(result))
        return { ok = ok, step = step, result = result }
    end
    if step == "row_cost" or step == "row_cost_back" then
        local dt = nil
        pcall(function() dt = eng.DT_MercenaryCompanies end)
        if not valid(dt) then return { ok = false, error = "no company table" } end
        local company = tostring(args.company or (S.rowCostOld and S.rowCostOld.company) or "")
        local rowName = nil
        dt:ForEachRow(function(name, row) local ok, n = pcall(function() return row.Name:ToString() end); if ok and n == company then rowName = tostring(name) end end)
        if not rowName then return { ok = false, error = "no row for company " .. company } end
        local row = dt:FindRow(rowName)
        local old = tonumber(row.cost)
        local new = step == "row_cost" and math.floor(tonumber(args.cost) or old) or (S.rowCostOld and S.rowCostOld.cost)
        if not new then return { ok = false, error = "nothing to put back" } end
        Bridge.log("companies step " .. step .. ": writing cost " .. tostring(new) .. " on DT_MercenaryCompanies row " .. rowName .. " (was " .. tostring(old) .. ")")
        local ok, e = pcall(function() row.cost = new end)
        if step == "row_cost" and ok then S.rowCostOld = { company = company, cost = old } elseif ok then S.rowCostOld = nil end
        return record(ok, ok and ("row " .. rowName .. " cost " .. tostring(old) .. " -> " .. tostring(dt:FindRow(rowName).cost)) or tostring(e))
    -- (the step "mark_log" stood here until 2026-12-13: it went through the player's log entry by entry and read a
    -- text in each, which the crash rules forbid. It is refused further up.)
    elseif step == "card_text" then
        local card = nil
        for _, c in ipairs(FindAllOf("mercenaryCompanyCard_C") or {}) do
            if not card and valid(c) then pcall(function() if c:GetFullName():find("/Engine/Transient", 1, true) and c:IsVisible() then card = c end end) end
        end
        if not card then return { ok = false, error = "open the mercenary screen first" } end
        local name = card.MercenaryCompany.Name:ToString()
        local L = levelData(Bridge.levelName())
        local h = history(L, name)
        local line = cap(regardWords(regardOf(h, w.day))) .. ". " .. historyLine(h, w.day)
        local t = card.traits_txt
        if not valid(t) then return { ok = false, error = "the card has no traits text" } end
        Bridge.log("companies step card_text: SetText on " .. name .. "'s card")
        local ok, e = pcall(function() t:SetText(FText(line)) end)
        return record(ok, ok and line or tostring(e))
    elseif step == "offer_cost" or step == "offer_cost_back" then
        local company = tostring(args.company or (S.offerCostOld and S.offerCostOld.company) or "")
        local arr = eng.availableMercs
        local idx = nil
        for i = 1, #arr do pcall(function() if arr[i].Name:ToString() == company then idx = i end end) end
        if not idx then return { ok = false, error = "company not in the offer: " .. company } end
        local old = tonumber(arr[idx].cost)
        local new = step == "offer_cost" and math.floor(tonumber(args.cost) or old) or (S.offerCostOld and S.offerCostOld.cost)
        if not new then return { ok = false, error = "nothing to put back" } end
        Bridge.log("companies step " .. step .. ": writing availableMercs[" .. idx .. "].cost = " .. tostring(new) .. " (was " .. tostring(old) .. ")")
        local ok, e = pcall(function() arr[idx].cost = new end)
        if step == "offer_cost" and ok then S.offerCostOld = { company = company, cost = old } elseif ok then S.offerCostOld = nil end
        return record(ok, ok and (company .. " cost " .. tostring(old) .. " -> " .. tostring(eng.availableMercs[idx].cost)) or tostring(e))
    elseif step == "take_goods" then
        local item = math.floor(tonumber(args.item) or 216)
        local amt = math.max(1, math.floor(tonumber(args.amt) or 1))
        local _, before = marketOf(w, item)
        if before < amt then return { ok = false, error = "not enough " .. itemName(item) .. " (" .. before .. ")" } end
        local store = storeFor(w, inGranary(item))
        if not store then return { ok = false, error = "no store" } end
        Bridge.log("companies step take_goods: region:consumeGood(" .. item .. ", " .. amt .. ", store, false, true, false)")
        local ok, e = pcall(function() w.region:consumeGood(item, amt, store, false, true, false) end)
        local _, after = marketOf(w, item)
        return record(ok, ok and (itemName(item) .. " " .. before .. " -> " .. after) or tostring(e))
    elseif step == "add_log" then
        local pos = { X = 0.0, Y = 0.0, Z = 0.0 }
        pcall(function() local v = w.region:K2_GetActorLocation(); pos = { X = v.X, Y = v.Y, Z = v.Z } end)
        Bridge.log("companies step add_log: pawn:addLog(dd_co, ...)")
        local ok, e = pcall(function() w.me:addLog(FName("dd_co"), "A company of sell-swords has made camp nearby", "", 0, pos, w.region) end)
        return record(ok, ok and "added; look at the log list" or tostring(e))
    end
    -- (the step "spawn_merchant" stood here until 2026-12-13: engine:spawnFreeMerchant is on the list of calls nobody
    -- makes. It is refused further up.)
    -- (the step "refill" stood here until 2026-12-13: engine:refillMercenaries() is an empty routine in this game build.
    -- The step "reroll" is reroll_once now, further up: Pool.rerollOnce.)
    return { ok = false, error = "unknown step; try { step = 'list' }" }
end

-- the stand-in module entry (registered in start() below): the records system copies companies.lua with every save and
-- puts it back on a load; the game-update check (compat.lua's contract "companies") gates it; the Mod page finds its
-- settings; the world click reaches onWorldClick through it. Its tick does nothing: the work is the plugin's timer.
local MODULE_ENTRY = {
    tick = function() end, plugin = "companies",
    onWorldClick = function() local ok, taken = pcall(onWorldClick); if not ok then S.campError = "click: " .. tostring(taken) end; return ok and taken == true end,
    records = {
        files = { "companies.lua" },
        flush = function() pcall(function() if (S.dirty or S.soft) and S.data then save() end end) end,
        -- (plain Lua only: the camps are not touched here. The next look compares the new records with the camps
        -- of this session in this world and takes down what they no longer hold; after a real load the old world's
        -- actors are gone with it and are forgotten, never looked up. The dialog closes at the next look.)
        -- (deliveries: a new session, so that every carrier is looked for again by household and name, never by a
        -- path of the old world; the next full look finds the loaded records' deliveries and goes on with them)
        reload = function() S.data = nil; S.dirty = false; S.soft = false; S.rowsOk = false; S.rowsWorld = nil; S.wordsWorld = nil; S.obsWorld = nil; S.answers = nil
            S.dlg = nil; S.campStale = true
            S.cartLoads = (S.cartLoads or 0) + 1; S.cartSession = "load" .. os.time() .. "." .. S.cartLoads; S.cartActive = nil; S.cartWatch = nil end,
    },
}

-- For the tales ("co.camped"): a band camped by the village with your welcome (not barred, not hired, not gone),
-- as { key, title, regard }; nil when there is none. Reads the records only.
local function companiesCamped()
    local ok, res = pcall(function()
        local w = world()
        if not w then return nil end
        local L = levelData(Bridge.levelName())
        local best = nil
        for name, cp in pairs(L.camp or {}) do
            if cp.welcomed and not cp.barred and not cp.hired and (cp.leave or w.day) >= w.day then
                if not best or (cp.day or 0) > (best.since or 0) then
                    best = { key = name, title = bandTitle(name), regard = regardOf(history(L, name), w.day), since = cp.day or 0 }
                end
            end
        end
        return best
    end)
    return ok and res or nil
end

-- ---------------------------------------------------------------- the plugin
return {
    name = "companies",
    title = "Travelling companies",
    version = "2.0.0",
    api = "1",
    feature = "companies",             -- its settings, records and game-update check keep the feature's old name
    about = "Now and then a mercenary company camps near your village for a week or so and remembers how you treat it: welcome it to trade, meet its camp followers and hire it, or keep it out.",
    author = "Domesday",

    start = function(api)
        Bridge.mods.companies = MODULE_ENTRY
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("companies") then return end      -- the game-update check
            tick()
        end, "tick")
        api.provide("companies.scrollStale", companiesScrollStale, "companiesScrollStale")
        api.provide("companies.camped", companiesCamped)
        -- A band's goodwill, for other plugins (the Tales' { "band", n }): companies.goodwill(company, delta [, why]).
        --   company: the band's name as the offer and the records carry it ("crazy_goose"; what companies.camped
        --            gives as `key`). A name that is neither in the records nor one of the nine bands is refused, so
        --            no record is made for a company that does not exist.
        --   delta:   whole points, as the `regard` of a camp-life answer (the Tales' book: -8 to 8).
        --   why:     a few words for the record (optional).
        -- The number is h.goodwill of the band's memory (L.bands, per map, in companies.lua, which is copied with
        -- every save and put back on a load). Bounded: this service never moves it past -50 or 50 (the range of the
        -- regard it counts in), and never pulls back a number that already lies beyond. A dealing: lastDealt is
        -- today, as after an answer to one of the band's messages.
        -- Returns true and { company, goodwill, change, asked, regard }, or false and why. Never raises.
        -- Records only: a line in the plugin's own log (companies_status: lately) and the band's line there
        -- (goodwill, goodwillAsked). No message, no game write; the only reads are world()'s (the day).
        -- (An inline function and no local: this file's main chunk is near Lua's limit of 200 locals.)
        api.provide("companies.goodwill", function(key, delta, why)
            local ok, done, what = pcall(function()
                if type(key) ~= "string" or key == "" then return false, "no company named" end
                local n = tonumber(delta)
                if not n or n ~= n then return false, "no amount given" end
                n = n >= 0 and math.floor(n + 0.5) or -math.floor(-n + 0.5)
                if not CONFIG.ENABLED then return false, "the travelling companies are switched off" end
                local w = world()
                if not w then return false, "no settlement of yours in a running game" end
                local L = levelData(Bridge.levelName())
                if type(L.bands[key]) ~= "table" and not BANDS[key] then return false, "the companies know no company called " .. key end
                local h = history(L, key)
                local was = tonumber(h.goodwill) or 0
                local now = was
                if n > 0 then now = math.max(was, math.min(50, was + n)) elseif n < 0 then now = math.min(was, math.max(-50, was + n)) end
                local moved = now - was
                if n ~= 0 then h.lastDealt = w.day; S.dirty = true end
                if moved ~= 0 then
                    h.goodwill = now
                    h.goodwillAsked = (tonumber(h.goodwillAsked) or 0) + moved
                    h.goodwillAskedDay = w.day
                    logLine(L, w.day, key .. ": goodwill " .. signed(moved) .. " through companies.goodwill (now " .. now .. ", regard " .. regardOf(h, w.day) .. ")" ..
                        ((type(why) == "string" and why ~= "") and (": " .. why) or ""))
                end
                return true, { company = key, goodwill = now, change = moved, asked = n, regard = regardOf(h, w.day) }
            end)
            if not ok then return false, tostring(done) end
            return done, what
        end)
        -- the same command names as before: companies_status, companies_dry, companies_step
        api.command("status", cmdStatus)
        api.command("dry", cmdDry)
        api.command("deals", cmdDeals)
        api.command("step", cmdStep)
    end,

    -- switched off or reloaded: close the camp's cards, and leave the hooks (which cannot be taken back during a game
    -- run) and the click and hover with nothing to do
    stop = function(api)
        pcall(function() if (S.dirty or S.soft) and S.data then save() end end)
        pcall(dialogClose); pcall(hoverHide)
        -- a restart (a changed setting, a changed file) starts the plugin again at once: the camps stay up, and the new
        -- run finds them in Bridge.G.companyCamp (it used to strike them and pitch them again). Only when the plugin
        -- is still off a few seconds later do they come down.
        if Bridge.after then
            Bridge.after(5000, function() if not (Bridge.mods and Bridge.mods.companies) then pcall(campOff) end end)
        else
            pcall(campOff)
        end
        Bridge.companiesAnswered, Bridge.companiesMessageBuilt, Bridge.companiesSweep = nil, nil, nil
        if Bridge.Domesday then
            pcall(Bridge.Domesday.onWorldClick, "companies", function() return false end, 50)
            pcall(Bridge.Domesday.onHover, "companies", function() return false end, 50, function() end)
        end
        if Bridge.mods.companies == MODULE_ENTRY then Bridge.mods.companies = nil end
    end,
}
