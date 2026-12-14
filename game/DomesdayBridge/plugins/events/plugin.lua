-- Village events: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_events.lua, moved
-- here unchanged but for its registrations, which are in start() at the end).
-- Village events: things that happen in the settlement, each with a choice.
--
-- What the game has (read live, 0.8.117): an event with choices is a row of the quest table DT_Quests, shown by
-- the director with startQuestFromPreset. "Spoils of war" is one: a title, a text, and two answers ("send the
-- goods to town" / "this belongs to my treasury"); the first answer accepts the quest, the second refuses it.
-- The texts are looked up by name in the game's event text tables. There are about five such events in all.
-- (MADE EXACT 2026-12-13, read from the game's decompiled program, research\redundancy_audit_2026-12-13\
-- E_screens_messages_people.md section 7, untested in play: the game has no deck of events. Its director raises by
-- name spoils_of_war, restoring_the_peace, the three victory rows, weapons_delivery_schedule, the raider tracking
-- quest and techQuest_<branch>; other rows come only through a row's trigger lists or from blueprints.)
--
-- What this adds: a deck of village events (a pedlar, pilgrims, a poacher, wolves, a pot of old coin ...).
-- Every month or two one of them comes up, fitted to the season and the size of the settlement. Each has two
-- answers with plain consequences: silver, regional wealth, goods into the stores, influence, the king's
-- favour, the other lords' friendship, the player's good name, the retinue's experience. Some answers are a
-- gamble, and their outcome is told in a second message.
-- And the game's own "Spoils of war", which nothing in the game ever raises: here it comes a few days after a
-- battle you have won against a real force, in the game's own words, sized by the battle (see HQ.prepareSpoils).
-- (CORRECTED 2026-12-13, the same reading, untested in play: "nothing in the game ever raises" is WRONG. The game
-- raises spoils_of_war itself when soldiers dismantle a bandit camp: it asks first, with two extra rewards built from
-- the camp's goods, and the answer runs the row's own triggers spoils_of_war_resources or spoils_of_war_money. What
-- is new here is the occasion: a won field battle, through a row of our own, dd_ev_spoils. A player may so meet
-- the same words twice: the game's after a camp, ours after a battle.)
-- And a service for other plugins, "events.choice" (2026-12-13, for the Tales): a choice of theirs shown on this same
-- card. It takes a turn of the deck's and never adds a message; its answer is told on the bus ("events.answered") and
-- nothing is applied here (see Bridge.eventsChoice and the HQ.choice... functions).
-- And a waiting bar (2026-12-13, written at the desk, NOT PROVEN IN PLAY, so it does nothing by itself yet): while a
-- message of ours waits, a small card at the top left names it and a bar on it shrinks with the days left (see "the
-- waiting bar" before the reports: its PROVEN switches, the events_step command, the setting WAIT_BAR).
--
-- How it is built: each event is a copy of one of the game's own two-answer rows (see T_CHOICE) with its names
-- changed (plain fields set, list entries changed in place, never a list assigned), raised by the game's own director. The
-- answer is read from the player's quest lists. The effects use only calls and writes already proven in
-- this game.

local CONFIG = {
    ENABLED = true,        -- false: no event is raised and none is settled (rows already added stay)
    BUILD_ROWS = true,     -- add the events to the game's quest table and their words to its text tables
    RAISE = true,          -- events really happen (false: nothing is shown and nothing in the game changes)
    DAYS_MIN = 25,         -- at least this many game days between two events
    DAYS_MAX = 55,         -- and at most this many
    REPEAT_AFTER_DAYS = 720, -- the same event does not come again within this many days
    MIN_PEOPLE = 15,       -- no events in a settlement smaller than this
    SCALE = 1.0,           -- multiplies every amount of silver, wealth and goods
    -- guests who stay a while (an answer's `guests`; the user, 2026-12-05: housed pilgrims need a home each for their
    -- whole stay, and lacking one should hurt as homelessness does). This plugin does not make real villagers (see
    -- research\real_pilgrims.md, which found no way. On 2026-12-13 other mods showed two: Region:growPopulation() on
    -- day 1 of a month, and a unit put into a new family. Neither is tested by us yet: see the knowledge store,
    -- techniques\growpopulation-at-month-start.md and creating-villagers.md. NEVER CALL growPopulation: an armed call on
    -- day 1 of a month FROZE THE GAME on 2026-12-13), so the stay is kept by this plugin: each game day it counts the free family places
    -- in your finished homes; every guest family without one costs influence that day; they eat from your stores.
    GUEST_INFLUENCE_PER_FAMILY_DAY = 1,  -- influence lost each day for each guest family without a free home
    GUEST_FOOD_PER_FAMILY_DAY = 0.5,     -- portions each guest family eats a day from your stores
    ANSWER_WITHIN_DAYS = 30, -- an event left unanswered this long is settled by silence: a problem left alone happens, a chance passes
    -- A way out of a dead end ("Deadwood"): no timber and no logging camp, so nothing can ever be built again.
    RESCUE_ENABLED = true,   -- false: no dead end is looked for and no rescue is offered (work already under way still ends)
    RESCUE_WORK_DAYS = 2,    -- game days outdoor work stands idle while every household is in the woods
    RESCUE_PRICE_EACH = 4,   -- silver for one log from the carter when the market has no price for timber (it has none: 0, read 0.8.117)
    RESCUE_FALLBACK = "",    -- with no storehouse, where the logs go: "" (nowhere; the event says so), or, only once rescue_step has
                             -- proven it with the player: "granary", "manor" or "site" (the building site of a logging camp or storehouse)
    -- The walk to the woods: on "Every household to the woods", able grown-ups really go out among the trees, wander
    -- from tree to tree while the work stands idle, and are sent home before the timber comes in.
    RESCUE_WALK = true,      -- villagers really walk to the woods (the GoToLocation order was proven on Cuntz, 2026-12-01)
    RESCUE_WALKERS = 12,     -- at most this many people go (one per household first); never retainers, soldiers, the sick, carters or carriers
    RESCUE_LINGER = false,   -- KEEP OFF: rescue_step linger FAILED 2026-12-06. setTask(Delaying 19) is accepted (task 19 right
                             -- after, no error) but the game drops it within 2 s (queue empty) and gives other work ~10 s
                             -- later; resourceAmt = 20 changed nothing, and FTask has no length field. Walkers go on
                             -- from tree to tree instead (Walk.tick).
    -- Hunger quests (the user's design, 2026-12-05, research\hunger_quests.md): two rare choices for a village short of food.
    FOOD_SHORT_PER_HEAD = 2, -- food in store per person below which the village counts as short of food (below half a head: starving); the companies' rule
    QUEST_GAP_DAYS = 5,      -- a hunger quest comes no sooner than this many game days after another message of the village events was settled
    LEAN_ENABLED = true,     -- "Lean times": when food is short and stewardship rests a hunting camp or fishing hut, the reeve asks whether they may hunt deeper
    LEAN_PCT_STARVING = 25,  -- a starving village is offered "Hunt anyway": the herd or pond may be taken down to this percent of full
    LEAN_PCT_SHORT = 40,     -- a village merely short of food is offered "Hunt a little harder": down to this percent of full
    LEAN_HARD_MIN = 4,       -- under "Hunt anyway" a herd is never hunted below this many animals (under "a little harder" the usual 8 stands)
    LEAN_MAX_DAYS = 90,      -- the deeper hunting lasts until spring but at most this many days, and ends sooner once food is no longer short
    LEAN_EVERY_DAYS = 90,    -- "Lean times" is asked at most once in this many days (a season), answered or not
    PARTY_ENABLED = true,    -- "The hunting party": while food is short, or in the first year before the first harvest, a party may go on a long hunt to the far woods
    PARTY_EVERY_DAYS = 60,   -- the hunting party is offered at most once in this many days
    PARTY_SMALL = 2,         -- hunters in a small party
    PARTY_LARGE = 5,         -- hunters in a large party (sent when the village is starving or has hands to spare)
    PARTY_SMALL_DAYS = 4,    -- game days a small party hunts, counted from when the first hunter reaches the wood (the walks out and home come on top)
    PARTY_LARGE_DAYS = 6,    -- game days a large party hunts, counted the same way
    PARTY_SIZE_BUTTONS = false, -- false: the answers are "send the party" (its size fitted to the need) or "not now"; true: "a large party" or "a small party" (leave it unanswered for not now)
    PARTY_GAME_PER_HUNTER_DAY = 1.5, -- Small Game one hunter brings in per day away, before the season (autumn 1.3, summer 1, spring 0.8, winter 0.4) and luck
    PARTY_HIDES_EACH = 0.5,  -- Hides per hunter of the party, before luck (they go to a storehouse; none without one)
    PARTY_EARLY_PEOPLE = 60, -- a settlement smaller than this is a young village: its party brings a quarter more (the companies' EARLY_PEOPLE)
    PARTY_UNTIL_PEOPLE = 150, -- no hunting party is offered to a settlement this big or bigger, unless it is starving (0: any size)
    PARTY_WALK = true,       -- the party really walks to the wood and back (GoToLocation, as in Deadwood); false: they are away only in the records
    PARTY_WALK_M_PER_DAY = 65, -- metres a villager walks in one game day, until a party has measured it (measured 2026-12-05: about 76 in a straight line; paths make it less)
    PARTY_WALK_SHARE = 0.5,  -- the walk out to the wood may take at most this share of the hunting days (0.5: a 4-day hunt goes to a wood about 2 days' walk away)
    PARTY_WOOD_MIN_M = 250,  -- the wood lies at least this far from the village's middle (metres) when the walking budget reaches that far; in your home region
    PARTY_WOOD_MAX_M = 500,  -- never farther than this (if no wood lies within the walking budget, the nearest beyond it up to here)
    PARTY_MAX_PULLED = 10,   -- a hunter the game calls back to the village this many times ends the walk: the hunt is then settled the simple way
    PARTY_HOME_DAYS = 2,     -- at least this many game days on the way home (more for a far wood) before the catch comes in whether or not everyone has arrived
    PARTY_TRIP_SLACK_DAYS = 3, -- the whole trip may last the hunting days, four times the expected walk, and this many days more; then it is settled at once
    PARTY_NEWS = false,      -- true: a short news message when the party comes home; false: a line in the events' log only
    PARTY_AWAY_COSTS_WORK = true, -- while the party is out, each hunter's own workplace makes less: their share of what it makes each day (one person of those working there) is taken from the stores
    PARTY_AWAY_MAX_SHARE = 0.75, -- at most this share of one workplace's daily output is taken, however many of its people went
    PARTY_FAIR_MAPS = true,  -- fair maps: the hunting party fits how poor the start is (stewardship's start richness: the home region's herds and ponds)
    PARTY_POOR_BONUS = 0.3,  -- the poorest start's party brings this much more (0.3: 30% more); in proportion as the start is richer
    PARTY_RICH_CUT = 0.2,    -- the richest start's party brings this much less
    PARTY_POOR_SOONER = 1.0, -- on the poorest start the party counts food as short this much sooner (1.0: below twice the usual line); in proportion
    PARTY_RICH_FROM = 0.67,  -- from this start richness on, the first year alone is no reason for a party: only real shortage is
    -- "Spoils of war" (the game's own choice, which the game itself raises only for a dismantled bandit camp; corrected 2026-12-13,
    -- read from the game's code, untested in play: the audit of 2026-12-12 said nothing raises it): here after a battle you have won.
    SPOILS_ENABLED = true,   -- "Spoils of war": after a battle you have won against a real force, a stash is found among the enemy's belongings: send it to your people, or keep it for the treasury
    SPOILS_MIN_ENEMY = 20,   -- a real force: at least this many of the enemy fell in the battle (fewer is a skirmish or a handful of bandits: nothing is found)
    SPOILS_AFTER_DAYS = 2,   -- the field is searched this many game days after the last fighting ended (fights that end sooner after one another are counted as one battle)
    SPOILS_KEEP_DAYS = 15,   -- if it could not be shown within this many game days of the battle (another message waited for an answer), nothing more comes of it
    SPOILS_EVERY_DAYS = 45,  -- at most one "Spoils of war" in this many game days, however many battles are won
}
local NOTE_DAYS = 15         -- a message of news (how a gamble fell out) left unopened this long is put away, so the next event can come
if Bridge.applySettings then Bridge.applySettings("events", CONFIG) end   -- the player's own values from data/settings.lua

local FILE = Bridge.data .. "events.lua"
Bridge.G.events = Bridge.G.events or {}
local S = Bridge.G.events
if S.rowsVersion ~= 7 then S.rowsVersion = 7; S.rowsOk = false end     -- 2: the aftermath events and the weather news rows (dd_ev_wx1-3); 3: the rescue row (dd_ev_rescue); 4: the hunger quests (dd_ev_lean, dd_ev_party); 5: seed_corn, bridgewright; 6: "Spoils of war" (dd_ev_spoils); 7: the card another plugin asks for (dd_ev_choice)

-- The row an event is copied from. Two answers, the first accepts and the second refuses, and nothing else:
-- no objectives (a row with one, such as "spoils of war", shows a "New Objectives" tooltip on the first
-- answer), no rewards, no triggers of the game's own.
local T_CHOICE = "restoring_the_peace_storyonly"
local T_NOTE = "weapons_delivery_complete"    -- one answer, no objectives
local ROW_FORMAT = 2                          -- raised when the rows must be made afresh from another template
local NOTE = "dd_ev_note"                     -- the row that tells how a gamble fell out
local DONE = "dd_ev_done"                     -- the spent name an answered event is given in the player's lists
local WORDS_TEMPLATE = "spoils_of_war"        -- a row of the text tables to copy
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
-- the player's language (Scripts\domesday_i18n.lua; plugins\events\lang\<code>.lua): the English is the key, {name}
-- filled from a; English when the layer or a translation is missing. (Named tr: T is a town table in this file.)
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "events"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- goods by the game's numbers: what they are called, and whether they belong in a granary
-- (Checked against the game's item table, 0.8.117: 147 "Meat" and 8 "Woolen Clothes" are leftovers the game no
-- longer trades or stores, so the deck does not use them. Herbs, ale and honey are kept in a granary, like food.)
local ITEM = { [3] = "Hides", [6] = "Tools", [9] = "Pelts", [12] = "Linen", [17] = "Planks", [18] = "Herbs", [28] = "Ale",
    [141] = "Honey", [165] = "Barley", [172] = "Wheat Bread", [177] = "Sidearms", [216] = "Firewood", [330] = "Small Game",
    [331] = "Venison", [332] = "Mutton", [335] = "Beef" }
local FOOD = { [18] = true, [28] = true, [141] = true, [172] = true, [330] = true, [335] = true }   -- used when the item table cannot be read
local GRANARIES = { [80] = true, [68] = true }
local STOREHOUSES = { [72] = true, [99] = true }

-- The deck. Amounts are for a settlement of 40 people and grow with it. In an answer:
--   silver, wealth (regional wealth), influence, favour (the king's), name (the player's good name with the
--   lords), lords (friendship with every lord), retinue (experience for every retainer), goods = { [item] = n };
--   chance = { p = share of good outcomes, good = {...}, bad = {...}, goodText, badText }: a gamble;
--   hint: words for the answer when the outcome cannot be promised.
-- months: when it can happen (1 = January); in its months an event has four tickets in the draw, not one (choose).
-- needs: "retinue", "lords". has = { building types }: only when one of them stands finished in the settlement
-- (34, 77, 120 the church; 37, 116 the tavern), so that no hamlet hears of a church it has not got.
local DECK = {
    { id = "pedlar", title = "A pedlar at the gate",
        text = "A pedlar has come up the road with a mule-load of ironware. His prices are fair, by his own account.",
        a = { label = "Buy his tools", silver = -25, goods = { [6] = 5 } }, b = { label = "Send him on his way" } },
    { id = "brewer", title = "A brewer's broken cart",
        text = "A brewer's cart has lost a wheel outside the village. He will sell his load cheap rather than watch it spoil by the roadside.",
        a = { label = "Buy the ale", wealth = -20, goods = { [28] = 12 } }, b = { label = "Leave him to his troubles" } },
    { id = "carpenter", title = "A journeyman seeks work",
        text = "A journeyman carpenter, good with saw and adze, asks for a season's work before he moves on.",
        a = { label = "Hire him", silver = -30, goods = { [17] = 20 } }, b = { label = "We have hands enough" } },
    { id = "lost_cart", title = "A cart without an owner",
        text = "Your foresters have found a cart abandoned on the road, laden with bolts of good linen, and no sign of whoever drove it.",
        a = { label = "Keep the linen", goods = { [12] = 6 }, name = -2 },
        b = { label = "Seek its owner", hint = "honesty may be rewarded", chance = { p = 0.5, good = { silver = 30, name = 3 }, bad = { name = 1 },
            goodText = "The owner was found: a merchant of the town, set upon by thieves and glad to have his goods again. He has rewarded your honesty.",
            badText = "No owner could be found. The linen went to the parish poor, and your name is the better for it." } } },
    { id = "market_toll", title = "A toll on the market",
        text = "The reeve proposes a toll on every cart that uses the market. It would bring in coin, though the carters will grumble.",
        a = { label = "Levy the toll", wealth = 25, name = -1, hint = "this year's takings" }, b = { label = "Keep the market free", influence = 3 } },
    { id = "pilgrims", title = "Pilgrims on the road", silent = "b",
        text = "A company of pilgrims, footsore and hungry, ask for bread and a roof. Two families among them would rest here ten days before going on to the shrine, and will need a home each for as long as they stay.",
        a = { label = "Feed and lodge them", guests = { families = 2, days = 10 }, influence = 4, favour = 1 }, b = { label = "Turn them away", influence = -2 } },
    { id = "friar", title = "A wandering friar",
        text = "A wandering friar asks leave to preach on the green. He has a carrying voice and a hungry look.",
        a = { label = "Let him preach", hint = "who knows what he will say", chance = { p = 0.7, good = { influence = 3 }, bad = { wealth = -10 },
            goodText = "The friar preached patience and good neighbourliness, and half the village wept. They think the better of you for allowing it.",
            badText = "The friar preached against rents and tithes, took up a collection, and was gone by morning." } },
        b = { label = "Send him on" } },
    { id = "players", title = "Travelling players",
        text = "A troupe of travelling players offers to perform for the village, if their supper and a little silver can be found.",
        a = { label = "Pay for a performance", silver = -15, influence = 3 }, b = { label = "We have no silver for mummery" } },
    { id = "herbwife", title = "A herbwife's wares",
        text = "An old woman with a basket of dried herbs and a great many opinions is selling remedies door to door.",
        a = { label = "Buy her stock", silver = -10, goods = { [18] = 8 } }, b = { label = "Let her pass" } },
    { id = "poacher", title = "A poacher taken", silent = { label = "he sits in the stocks unjudged", name = -1, text = "The poacher sat in the stocks week after week without judgement, and the village talks of it." },
        text = "A man from the village was taken in your woods with a deer across his shoulders. He says his children were hungry.",
        a = { label = "Fine him", silver = 15 }, b = { label = "Let him go with a warning", name = 2 } },
    { id = "cutpurse", title = "A cutpurse at the market", silent = { label = "he slips away", wealth = -5, text = "With nobody to judge him, the cutpurse slipped his bonds and was gone, and the merchants trust your market the less for it." },
        text = "A cutpurse was caught with his hand in a merchant's scrip. The crowd wants a hanging; the reeve suggests the quarry.",
        a = { label = "Hang him", influence = 2, name = -1 }, b = { label = "Put him to work", wealth = 10 } },
    { id = "boundary", title = "A quarrel over a boundary stone", silent = { label = "the quarrel festers", wealth = -10, text = "The quarrel over the boundary stone was left to fester, and both families lost a season's work to it." },
        text = "Two families have come to blows over a boundary stone that one swears the other moved in the night.",
        a = { label = "Rule for the older family", influence = 2 }, b = { label = "Split the strip between them", wealth = -5, name = 1 } },
    { id = "deserter", title = "A soldier asks for a place", needs = "retinue",
        text = "A hard-faced man who has left another lord's service asks for a place among your retainers. He knows his trade.",
        a = { label = "Take him in", retinue = 0.5, lords = -2, hint = "he drills your retainers; he does not join their ranks" }, b = { label = "Hand him back", lords = 3, favour = 1 } },
    { id = "knight_errant", title = "A knight on the road", needs = "retinue",
        text = "A knight travelling to a tourney asks for a week's hospitality. In return he offers to school your retainers.",
        a = { label = "Host him", silver = -30, retinue = 1.0 }, b = { label = "Wish him good speed" } },
    { id = "stray_cattle", title = "A neighbour's cattle", needs = "lords", silent = { label = "their owner finds them on your land", lords = -3, text = "The neighbour's herdsmen found their cattle on your pasture, and their lord takes it ill that nobody sent word." },
        text = "A neighbouring lord's cattle have strayed onto your pasture. Nobody has yet come looking for them.",
        a = { label = "Drive them home", lords = 4 }, b = { label = "Keep them for the pot", goods = { [335] = 10 }, lords = -6 } },
    { id = "royal_levy", title = "The king's clerk", silent = { label = "the clerk reports you unwilling", favour = -2, text = "The clerk waited for an answer that never came, then rode on and reported you as unwilling." },
        text = "A royal clerk is riding from hall to hall, asking every lord for a contribution to the king's works.",
        a = { label = "Contribute", silver = -40, favour = 3 }, b = { label = "Plead poverty", favour = -1 } },
    { id = "road_toll", title = "Rough men on the road", silent = "b",
        text = "Rough men have set themselves on the road and demand a toll from your carters.",
        a = { label = "Pay them off", wealth = -15 },
        b = { label = "Refuse", hint = "they may take it ill", chance = { p = 0.55, good = {}, bad = { wealth = -35 },
            goodText = "The men on the road slunk off when your carters showed their cudgels. Nothing was lost.",
            badText = "The men on the road fell on the next cart through, and took the lot." } } },
    { id = "stag", title = "A great stag", months = { 9, 10, 11, 12, 1 },
        text = "Your hunters have brought down a great stag, the finest seen in these woods for years.",
        a = { label = "Feast the village", influence = 2, name = 1 }, b = { label = "Salt it for winter", goods = { [331] = 12 } } },
    { id = "swarm", title = "A swarm of bees", months = { 4, 5, 6, 7 },
        text = "A swarm of bees has settled in an old oak at the edge of the common.",
        a = { label = "Take the swarm", goods = { [141] = 8 } }, b = { label = "Leave it be" } },
    { id = "windfall", title = "Fallen trees in the lane", months = { 10, 11, 12, 1, 2, 3 },
        text = "A night of hard wind has brought down a stand of old trees along the lane. There is good wood for whoever gathers it.",
        a = { label = "Gather it for the stores", goods = { [216] = 25 } }, b = { label = "Let the cottagers have it", name = 1 } },
    { id = "wolves", title = "Wolves in the hills", months = { 11, 12, 1, 2 }, silent = "b",
        text = "The shepherds report wolves in the hills, bolder than usual with the cold.",
        a = { label = "Hire hunters", silver = -20, goods = { [9] = 4 } },
        b = { label = "Trust to the shepherds", hint = "the flocks are at risk", chance = { p = 0.5, good = {}, bad = { wealth = -25 },
            goodText = "The wolves kept to the high woods, and the flocks came through the cold untouched.",
            badText = "The wolves took a dozen sheep before the snow melted." } } },
    { id = "rats", title = "Rats in the stores", silent = "b",
        text = "Rats have got into the stores. The children are making a game of it, but the losses will mount.",
        a = { label = "Send for a ratcatcher", silver = -15 }, b = { label = "Let it be", wealth = -20, hint = "that is what the rats spoil" } },
    { id = "fire", title = "A fire in the night", silent = "b",
        text = "A fire broke out in a workshop in the night. It was put out before it spread, but the roof is gone.",
        a = { label = "Rebuild from the treasury", silver = -25, name = 1 }, b = { label = "Let the village bear it", wealth = -25 } },
    { id = "fever", title = "A fever in the cottages", silent = "b",
        text = "A fever is going from cottage to cottage. A physician in the town would come, for a price.",
        a = { label = "Send for the physician", silver = -30, name = 2 },
        b = { label = "Wait and pray", hint = "it may pass, or it may not", chance = { p = 0.5, good = {}, bad = { wealth = -30, name = -1 },
            goodText = "The fever burned itself out within the week, and no one was the worse.",
            badText = "The fever lingered a month. Work stood still, and the village remembers who would not pay for a physician." } } },
    { id = "bumper", title = "A heavy harvest", months = { 8, 9, 10 },
        text = "The harvest has come in heavier than anyone dared hope. The barns will not hold it all.",
        a = { label = "Sell the surplus", wealth = 30 }, b = { label = "Bake and store it", goods = { [172] = 20 } } },
    { id = "may_feast", title = "The May feast", months = { 4, 5 }, silent = { label = "the young folk grumble", influence = -1, text = "The May feast went unkept, for nobody gave leave, and the young folk grumble." },
        text = "The young folk ask leave, and a little from the common purse, to keep the May feast as it was kept in their grandfathers' time.",
        a = { label = "Give them their feast", wealth = -10, influence = 3 }, b = { label = "There is work to be done" } },
    { id = "masterwork", title = "A smith's best work", needs = "retinue",
        text = "Your smith has made a blade finer than any that has left his forge before, and asks what should be done with it.",
        a = { label = "Send it to the king", favour = 2 }, b = { label = "Give it to the retinue", goods = { [177] = 1 }, retinue = 0.3 } },
    { id = "dowry", title = "A dowry wanted",
        text = "A cottager's daughter is to marry, and her father has not the means for a dowry. He asks your help, cap in hand.",
        a = { label = "Give the dowry", silver = -15, name = 2 }, b = { label = "It is no concern of mine" } },
    { id = "hoard", title = "A pot of old coin",
        text = "A ploughman has turned up a pot of old coin in the long field. By custom, treasure belongs to the lord.",
        a = { label = "Claim it all", silver = 40, name = -1 }, b = { label = "Share it with the finders", silver = 15, wealth = 25, name = 2 } },
    { id = "tinker", title = "A tinker's fire",
        text = "A tinker has set up his fire by the well and offers to mend every pot and blade in the village.",
        a = { label = "Set him to work", wealth = -10, goods = { [6] = 3 } }, b = { label = "Move him along" } },
    { id = "miller", title = "The miller's measure",
        text = "The cottagers complain that the miller keeps more than his due of every sack. The miller says custom is custom.",
        a = { label = "Fix the miller's due by decree", wealth = -5, name = 2 }, b = { label = "Leave custom as it is", wealth = 10 } },
    { id = "minstrel", title = "A minstrel bound for other halls", needs = "lords",
        text = "A minstrel is passing through on his way to your neighbours' halls. For a consideration, he says, he sings well of his hosts.",
        a = { label = "Pay him to sing your praises", silver = -20, lords = 3 }, b = { label = "Let him sing what he likes" } },
    -- Only after a calamity (the weather feature tells of one: Bridge.eventsCalamity). after: which calamities;
    -- burned / dead: only when something burned or somebody died; severe: severity 2 or more; again: days before it
    -- may come again. {what} is the calamity ("the great gale"), {What} the same with a capital, {dead} the names.
    { id = "wx_burned_out", title = "Burned out", needs = "calamity", after = { "thunder", "drought" }, burned = true, again = 90, silent = "b",
        text = "A family lost everything when {what} set their roof alight. They are sleeping in the lee of the church wall and ask what is to become of them.",
        a = { label = "Give them silver to rebuild", silver = -30, name = 2, influence = 2, hint = "the house itself is still yours to order rebuilt" }, b = { label = "Let them shift for themselves", influence = -3 } },
    { id = "wx_relief", title = "A petition to the Crown", needs = "calamity", severe = true, again = 180,
        text = "The reeve says that after {what} the Crown might be moved to remit something of what is owed, if the case were put well. A clerk would have to ride to court.",
        a = { label = "Send the petition", silver = -10, hint = "the Crown may or may not be moved", chance = { p = 0.5, good = { silver = 60, favour = 1 }, bad = { favour = -1 },
            goodText = "The Crown's clerks were moved by the petition. A purse came back with the messenger, and a letter of sympathy under the royal seal.",
            badText = "The Crown's clerks replied that every shire has its troubles, and that the king does not care to be pestered with weather." } },
        b = { label = "We will bear it ourselves", name = 1 } },
    { id = "wx_homeless", title = "Without a roof", needs = "calamity", after = { "flood", "gale", "frost" }, again = 90, silent = "b",
        text = "{What} has driven the poorest cottagers from their homes. They crowd the church porch and the barns, and the priest asks who is to feed them.",
        a = { label = "Open the stores to them", eat = 20, influence = 3 }, b = { label = "Every family must fend for itself", influence = -2, name = -1 } },
    { id = "wx_bury", title = "Bury the dead", needs = "calamity", dead = true, again = 60,
        silent = { label = "they are buried without rites", influence = -2, text = "The dead were put in the ground with no priest and no candle, and the village has not forgiven it." },
        text = "{dead} must be laid to rest. The priest asks whether they are to have a proper burial, with candles and a mass said, or the common grave.",
        a = { label = "A proper burial", silver = -15, influence = 2, name = 1 }, b = { label = "The common grave", influence = -1 } },
    { id = "wx_salvage", title = "Salvage", needs = "calamity", after = { "gale", "flood" }, again = 90,
        text = "{What} has left wreckage strewn along the lanes: beams, thatch, a cart without wheels, whole trees across the road. There is good wood in it for whoever takes the trouble.",
        a = { label = "Set the village to salvage", wealth = -5, goods = { [17] = 10 } }, b = { label = "Let the cottagers have it", name = 1 } },
    -- ---------------------------------------------------------------- 126 more (research\more_events.lua, merged 2026-12-05)
    -- ------------------------------------------------------------ people and petitions (any time of year)
    { id = "widow_rent", title = "A widow behind with her rent",
        text = "A widow who has farmed her late husband's strip alone since Lady Day is a quarter behind with her rent. She says she will have it after harvest. The reeve says they all say that.",
        a = { label = "Forgive the quarter", wealth = -10, name = 2 }, b = { label = "Take it in days of work instead", wealth = 5 } },
    { id = "apprentice", title = "A smith's boy with ideas",
        text = "The smith's apprentice can read, which nobody taught him, and wants to go to the cathedral school to become a clerk. The smith says a boy who can read is wasted on books.",
        a = { label = "Pay for his schooling", silver = -15, influence = 2 }, b = { label = "Keep him at the anvil", goods = { [6] = 3 } } },
    { id = "runaway", title = "A runaway from another manor", needs = "lords",
        text = "A bondman has fled a neighbour's manor and is working in your fields under another name. By custom, a year and a day on your land makes him free. His lord has not yet come looking.",
        a = { label = "Let him stay out his year", wealth = 10, lords = -3 }, b = { label = "Send word to his lord", lords = 3, name = -1 } },
    { id = "brothers", title = "Two brothers and one strip",
        text = "Two brothers both claim their father's strip in the long field. The elder says he is the elder. The younger says he did all the work. Their mother says she would like some peace.",
        a = { label = "Divide the strip between them", wealth = -5, name = 1 }, b = { label = "Give it to the elder, by custom", influence = 1 } },
    { id = "ale_taster", title = "The ale-taster's report",
        text = "The ale-taster reports that the alewife's last brew was thin, and that she sold it at the full price. The alewife says the ale-taster has been tasting a great deal of it for something so thin.",
        a = { label = "Fine her for thin ale", wealth = 10, influence = -1 }, b = { label = "A warning this time", name = 1 } },
    { id = "scold", title = "A scold",
        text = "Several men of the village ask for a ducking stool for a woman they call a scold. On inquiry, everything she has been scolding them about turns out to be true.",
        a = { label = "Hear her complaints instead", name = 2, influence = -1 }, b = { label = "Give them their ducking stool", influence = 1, name = -1 } },
    { id = "hen_quarrel", title = "Whose hen?", silent = "b",
        text = "Two goodwives both claim the same speckled hen. Each says the hen knows her. The hen, set down between them in the lane, walked off to the alehouse.",
        a = { label = "Buy each of them a hen", silver = -5, name = 1 }, b = { label = "The hen belongs to the alehouse now", influence = 1 } },
    { id = "cottage_overnight", title = "A cottage raised by night",
        text = "A young couple raised a cottage on the edge of the common between dusk and dawn, with smoke from the chimney by sunrise. By old custom such a house may stand. The reeve says the custom is older than it is wise.",
        a = { label = "Let it stand, by custom", wealth = -5, name = 2 }, b = { label = "Have it pulled down", influence = 1, name = -1 } },
    { id = "bride_ale", title = "A bride-ale", silent = "b",
        text = "A cottager's daughter is to marry, and by custom the family brews a bride-ale and sells it to the neighbours for the couple's start in life. The family has the barley but not the barrel.",
        a = { label = "Lend them a barrel of the manor's", wealth = -5, name = 1, influence = 1 }, b = { label = "Let them find their own" } },
    { id = "wages", title = "The ploughmen ask for more",
        text = "The ploughmen say that after the hard year every man's labour is dear, and they want a penny more a day. The reeve says custom is custom. The ploughmen say custom never ploughed a field.",
        a = { label = "Grant the penny", wealth = -15, name = 1, influence = 1, hint = "this year's wages" }, b = { label = "Hold to custom", influence = 1, name = -1 } },
    { id = "midwife", title = "The midwife's cottage",
        text = "The midwife lives at the far end of the parish, and is called out at all hours along a bad lane. She asks for the empty cottage by the church, which is nearer to everyone.",
        a = { label = "Give her the cottage", wealth = -10, name = 2 }, b = { label = "She has managed so far" } },
    { id = "letters", title = "A school for the children",
        text = "The parish priest offers to teach the village children their letters in the winter evenings, if someone will pay for candles and slates. The parents are divided. The children are not.",
        a = { label = "Pay for the candles and slates", silver = -10, influence = 2 }, b = { label = "Children are needed in the fields", wealth = 5 } },
    { id = "found_ring", title = "A ring in a fish",
        text = "The cook has found a gold ring inside a carp from the mill pond. It is engraved, but nobody in the village can read the words. Everyone has a theory about whose it was.",
        a = { label = "Keep it for the manor", silver = 15 },
        b = { label = "Cry it at the market", hint = "its owner may be found", chance = { p = 0.4, good = { silver = 10, name = 2 }, bad = { name = 1 },
            goodText = "The ring belonged to a merchant's wife who lost it crossing the bridge three years ago. The merchant paid handsomely, and told the story everywhere.",
            badText = "Nobody claimed the ring. It now hangs in the church, and the carp in the mill pond are treated with new respect." } } },
    { id = "will", title = "A disputed will",
        text = "An old cottager has died and left his cow to the church and his debts to his son. The son says his father was not in his right mind. The priest says he was never more so.",
        a = { label = "The will stands", influence = 2, name = -1 }, b = { label = "Let the son keep the cow", name = 1, influence = -1 } },
    { id = "lazy_reeve", title = "Complaints about the hayward",
        text = "The cottagers say the hayward sleeps under the hedge while the cattle get into the corn. The hayward says he was watching the cattle with his eyes shut, which is a skill.",
        a = { label = "Appoint a new hayward", wealth = 10, influence = -1 }, b = { label = "Give him one more chance", name = 1 } },
    { id = "giant_turnip", title = "A very large turnip",
        text = "A cottager has grown a turnip the size of a calf and wants to take it to the market in the next town, where there is a prize. He needs a cart. The turnip needs two.",
        a = { label = "Lend him the manor's cart", wealth = -5, influence = 2 }, b = { label = "Claim it as part of his rent", wealth = 5, name = -1 } },
    { id = "goose_feud", title = "A goose of two families", silent = "b",
        text = "Two families have shared a goose for three years, each feeding it half the time, and now both want to eat it at Martinmas. They have asked you to decide. The goose has not been consulted.",
        a = { label = "Buy them a second goose", silver = -5, name = 1 }, b = { label = "The goose lives, and stays shared", influence = 1 } },
    { id = "wise_woman", title = "A complaint against a wise woman",
        text = "A cottager complains that the wise woman at the wood's edge sold him a charm for his cow, and the cow went on as before. The wise woman says the charm was for the cow's peace of mind, and the cow is very calm.",
        a = { label = "Make her give back the penny", influence = 1 }, b = { label = "Send him away laughing", name = 1 } },
    { id = "lost_sheep", title = "A shepherd's error",
        text = "The shepherd counted the flock in and found one too many. He has counted three times. There is a sheep in the fold that nobody owns and nobody can remember seeing before.",
        a = { label = "Keep it for the manor", goods = { [332] = 3 }, name = -1, hint = "it goes to the manor's table" }, b = { label = "Cry it at the market", name = 1 } },
    { id = "weathercock", title = "The weathercock", has = { 34, 77, 120 },
        text = "The church weathercock has pointed due north for a month, whatever the wind does. The old women say it is a sign. The smith says it is rust. Both sides want you to settle it.",
        a = { label = "Pay the smith to free it", silver = -10, influence = 1 }, b = { label = "Leave it, and let them argue", influence = -1, name = 1 } },
    { id = "stone_field", title = "A stone in the field",
        text = "There is a great stone in the middle of the long field that the ploughs have gone round for a hundred years. A young ploughman wants to drag it out with six oxen. The old men say it was there before the field.",
        a = { label = "Drag it out", wealth = 10, influence = -1 }, b = { label = "Plough round it, as always", name = 1 } },
    { id = "two_suitors", title = "Two suitors",
        text = "The reeve's daughter has two suitors, the smith's son and the miller's son, and cannot choose. Her father asks you to choose for her. She asks you not to.",
        a = { label = "Leave the choice to her", name = 2 }, b = { label = "Favour the miller's son", wealth = 10, name = -1 } },
    { id = "hayward_horn", title = "The hayward's horn",
        text = "The hayward has lost his horn, and without it the cattle will not come in at dusk. He has been trying to imitate it himself. The cattle are not convinced, and the whole village has heard him try.",
        a = { label = "Buy him a new horn", silver = -5, influence = 1 }, b = { label = "Let him practise", name = 1 } },

    -- ------------------------------------------------------------ travellers
    { id = "pardoner", title = "A pardoner with paper", silent = "b",
        text = "A pardoner is selling pardons from a bundle with a great many seals on it, some of them upside down. He offers a pardon for the whole village at a special price.",
        a = { label = "Buy a pardon for the village", silver = -15, influence = 1 }, b = { label = "Send him on his way", influence = 1 } },
    { id = "glazier", title = "A glazier with coloured glass", has = { 34, 77, 120 },
        text = "A glazier on the road from the cathedral has panes of coloured glass left from a great window. He could put a saint in the church's east window, or most of one.",
        a = { label = "Commission the window", silver = -30, influence = 3, name = 1 }, b = { label = "Plain glass is good enough" } },
    { id = "scholar", title = "A wandering scholar",
        text = "A thin young scholar from the university asks for a bed and his supper. In return he offers to teach anyone who wants it the art of argument. Nobody in the village thinks they need it.",
        a = { label = "Lodge and feed him", wealth = -5, influence = 2 }, b = { label = "Point him to the next village" } },
    { id = "falconer", title = "A falconer's hawk", needs = "lords",
        text = "A falconer on his way to a great lord's mews offers to sell you a trained hawk. Your neighbours, he says, would think a great deal more of a lord with a hawk on his wrist.",
        a = { label = "Buy the hawk", silver = -25, lords = 2, influence = 1, hint = "shown off on your wrist at your neighbours' halls" }, b = { label = "Hawks are for richer men" } },
    { id = "spicer", title = "A spice merchant",
        text = "A merchant from the south has pepper, cinnamon and ginger, at prices that make the reeve sit down. A lord who serves pepper, he says, is a lord who is spoken of.",
        a = { label = "Buy spices for the hall", silver = -20, influence = 2, lords = 1 }, b = { label = "Salt is spice enough" } },
    { id = "wool_buyer", title = "A Flemish wool buyer",
        text = "A wool buyer from Flanders offers to pay now for next year's fleeces, at this year's price. The reeve says that is either very good or very bad, and he cannot tell which.",
        a = { label = "Sell next year's wool now", hint = "prices may rise or fall", chance = { p = 0.5, good = { wealth = 25 }, bad = { wealth = 10, name = -1 },
            goodText = "Wool prices fell that winter. The Fleming paid what he promised, and went away looking thoughtful.",
            badText = "Wool prices rose. The Fleming made a fortune on your fleeces, and the shearers grumble that they sheared for his profit." } },
        b = { label = "Wait for next year's price" } },
    { id = "mason", title = "A master mason passing",
        text = "A master mason between two great works has a month with nothing to do. He offers to look over the church and the manor and mend whatever is cracked, which he says is everything.",
        a = { label = "Hire him for the month", silver = -25, influence = 2, name = 1 }, b = { label = "The walls have stood this long" } },
    { id = "refugees", title = "People from a burned village", silent = "b",
        text = "Families from a village burned in some lord's quarrel far to the south are on the road with what they could carry. They ask for nothing but a barn to sleep in.",
        a = { label = "Give them the barn and bread", eat = 15, name = 2, influence = 1 }, b = { label = "Give them bread for the road", eat = 5 } },
    { id = "nuns", title = "Two nuns collecting",
        text = "Two nuns are collecting for their priory, whose roof fell in at Candlemas. The elder does the talking. The younger does the counting, and has very sharp eyes.",
        a = { label = "Give to the priory", silver = -10, name = 1, influence = 1 }, b = { label = "Wish them well" } },
    { id = "messenger", title = "A king's messenger, lost",
        text = "A royal messenger with a sealed bag has lost his way and his horse, in that order. He must reach the coast by Sunday. He would be grateful, he says, and so would the king.",
        a = { label = "Lend him a horse and a guide", wealth = -10, favour = 2 }, b = { label = "Point him the way", favour = -1 } },
    { id = "tooth_drawer", title = "A tooth-drawer at the market",
        text = "A tooth-drawer has set up at the market with a chair, a pair of pincers and a drum, which his boy beats to cover the noise. He asks for a licence to stay the week.",
        a = { label = "License him for a fee", wealth = 10, influence = -1 }, b = { label = "Send him to the next market", influence = 1 } },
    { id = "relic_bones", title = "Bones for sale", silent = "b",
        text = "A man with a cart says he has the bones of a saint, bought from a monastery that has fallen on hard times. Nobody has heard of the saint. He says that is because she was very humble.",
        a = { label = "Buy the bones for the church", silver = -20, influence = 1, name = -1 }, b = { label = "Send him and the saint away", name = 1 } },
    { id = "bellfounder", title = "A bellfounder on the road", has = { 34, 77, 120 },
        text = "A bellfounder with a cart of moulds offers to recast the church's old cracked handbell into a proper bell for the tower, if the village gives its broken pots. Every house has a broken pot.",
        a = { label = "Pay for the casting", silver = -20, influence = 2 }, b = { label = "The handbell will do" } },
    { id = "dog_seller", title = "A mastiff for the manor",
        text = "A drover has a mastiff the size of a pony that he will sell for less than it eats in a month. It is, he says, wonderful with thieves, and nearly as good with children.",
        a = { label = "Buy the dog", silver = -10, wealth = 10, hint = "that is what it saves from thieves" }, b = { label = "The manor has geese for that" } },
    { id = "wine", title = "A wine merchant's cart",
        text = "A wine merchant's cart has stopped at the gate on the way to the bishop. He would sell you a cask before the bishop drinks it all. He says the bishop would never notice; he does not sound sure.",
        a = { label = "Buy a cask for the hall", silver = -20, influence = 2, lords = 1 }, b = { label = "Ale is good enough" } },
    { id = "puppeteer", title = "A puppet show",
        text = "A man with a box of puppets wants to put on a show on the green: Saint George, a dragon, and a very rude Turk. The children have already heard about the dragon.",
        a = { label = "Pay for a show", silver = -5, influence = 2 }, b = { label = "Not on the green" } },
    { id = "charcoal", title = "Charcoal burners",
        text = "A family of charcoal burners asks to work the coppice in your far wood for the summer. They will pay rent, and smoke the whole valley like a ham.",
        a = { label = "Let them burn, for rent", wealth = 15, influence = -1, hint = "this year's rent" }, b = { label = "Keep the wood for firewood", goods = { [216] = 15 } } },

    -- ------------------------------------------------------------ the year's work and its feasts
    { id = "plough_monday", title = "Plough Monday", months = { 1 },
        text = "The ploughboys are dragging a plough from door to door asking pennies for the plough-light in the church. Custom says a house that refuses gets its doorstep ploughed.",
        a = { label = "Give them pennies and ale", wealth = -5, influence = 2 }, b = { label = "Refuse them", hint = "they may plough the step", chance = { p = 0.5, good = { influence = -1 }, bad = { wealth = -5, influence = -1 },
            goodText = "The ploughboys went away grumbling, and ploughed the reeve's step instead, on principle.",
            badText = "Your doorstep was ploughed in the night, and very straight. The village says it is the best furrow of the year." } } },
    { id = "candlemas", title = "Candles for Candlemas", months = { 2 },
        text = "The priest asks for wax for the Candlemas candles. Last year there were not enough, and the procession had to share, which led to an argument and a small fire in a hat.",
        a = { label = "Pay for the wax", silver = -10, influence = 2 }, b = { label = "They can share again", influence = -1 } },
    { id = "shrove_ball", title = "Football at Shrovetide", months = { 2, 3 },
        text = "The two ends of the village want to play their Shrovetide football, a game with a pig's bladder, no rules and goals a mile apart. Last year it went through the church and the mill.",
        a = { label = "Let the game go on", wealth = -5, influence = 2 }, b = { label = "Forbid it this year", influence = -1, name = 1 } },
    { id = "lambing", title = "A good lambing", months = { 3, 4 },
        text = "The ewes have done well this spring, with twins all round. The shepherd has more lambs than he has ever had, and more opinions about what to do with them.",
        a = { label = "Sell the spare lambs", wealth = 20 }, b = { label = "Give a lamb to each poor family", name = 2, influence = 1 } },
    { id = "hares", title = "Hares in the cabbages", months = { 5, 6, 7 },
        text = "The hares have found the cottage gardens. They are fat, bold, and eat only the best cabbages. The cottagers ask leave to set snares, which in your woods would be poaching.",
        a = { label = "Give them leave to snare", goods = { [330] = 8 }, name = 1 }, b = { label = "Pay for fences instead", wealth = -5 } },
    { id = "hay_rain", title = "Rain on the hay", months = { 6, 7 },
        text = "The hay is cut and lying, and the sky in the west is the colour of a bruise. The reeve wants every hand in the meadow on Sunday. The priest says Sunday is the Lord's, and so, he adds, is the weather.",
        a = { label = "Everyone to the hay, Sunday or not", wealth = 15, influence = -2 }, b = { label = "Keep the Sabbath", hint = "the rain may hold off", chance = { p = 0.5, good = { influence = 1 }, bad = { wealth = -15 },
            goodText = "The rain held off until Monday afternoon, when the last load was in. The priest has preached on it twice.",
            badText = "It rained on Sunday afternoon. The hay is black and the reeve is not speaking to the priest." } } },
    { id = "shearing", title = "Shearing day", months = { 5, 6 },
        text = "The sheep are shorn, and the shearers want their shearing feast, as their fathers had. The reeve would rather sell the fleeces and keep the feast for a better year.",
        a = { label = "Give them their feast", wealth = -10, influence = 2 }, b = { label = "Sell the fleeces", wealth = 20, name = -1 } },
    { id = "midsummer", title = "Midsummer fires", months = { 6 },
        text = "On Saint John's Eve the young people want to light bonfires on the hill and jump through them, as is the custom. Their mothers would like the custom to have a lower fire.",
        a = { label = "Let the fires burn", influence = 2 }, b = { label = "One fire, and the priest to bless it", wealth = -5, name = 1 } },
    { id = "whitsun_ale", title = "The Whitsun church-ale", has = { 34, 77, 120 }, months = { 5, 6 },
        text = "The churchwardens want to hold a Whitsun ale in your barn: a feast with games, to raise money for the church roof. They would need the barn for three days, and would leave it very cheerful.",
        a = { label = "Lend them the barn", wealth = -5, influence = 2, name = 1 }, b = { label = "The barn is needed" } },
    { id = "first_loaf", title = "The Lammas loaf", months = { 8 },
        text = "The first loaf of the new wheat has been baked, as custom asks, and the reeve brings it to you. By custom it goes to the church; by appetite, it goes to the hall.",
        a = { label = "Send it to the church", influence = 1, name = 1 }, b = { label = "Eat it, and bake another for the church", goods = { [172] = 5 }, hint = "the rest of the baking goes to your stores" } },
    { id = "nutting", title = "A nutting day", months = { 9, 10 },
        text = "The hazels in your wood are heavy with nuts. The children want a nutting day, as is the custom. The reeve wants the nuts gathered and sold.",
        a = { label = "A nutting day for the children", influence = 2 }, b = { label = "Gather them for the market", wealth = 10 } },
    { id = "pannage", title = "Pigs in the oak wood", months = { 9, 10, 11 },
        text = "The acorns are down, and the cottagers want to turn their pigs into your oak wood for the autumn. By custom they pay pannage, a penny a pig. This year there are a great many pigs.",
        a = { label = "Charge the pannage", wealth = 15 }, b = { label = "Let the pigs in free this year", name = 2 } },
    { id = "michaelmas_rent", title = "Michaelmas rents", months = { 9, 10 },
        text = "Rents fall due at Michaelmas. Most are paid. A few cottagers, whose barley did badly in the low field, ask to pay at Christmas instead.",
        a = { label = "Take the rents in full now", wealth = 15, name = -1 }, b = { label = "Let them pay at Christmas", name = 2, later = { days = 80, wealth = 15 } } },
    { id = "martinmas", title = "Martinmas killing", months = { 11 },
        text = "At Martinmas the beasts that cannot be fed through the winter are killed. The cook wants the meat salted for the hall. The village remembers that the old lord used to give a feast.",
        a = { label = "Salt it for the winter", goods = { [335] = 15 } }, b = { label = "Give the Martinmas feast", influence = 2, name = 1 } },
    { id = "christmas_dinner", title = "The Christmas dinner", months = { 12 },
        text = "By custom the lord gives his tenants a Christmas dinner, and they bring their own plates and their own appetites. Last year the appetites were larger than the plates.",
        a = { label = "Give a good dinner", wealth = -15, influence = 3 }, b = { label = "A loaf and a cup each", wealth = -5, influence = 1 } },
    { id = "wassail", title = "Wassailing the orchard", months = { 1 },
        text = "On Twelfth Night the village wants to wassail the old orchard: toast the trees, beat them with sticks, and shout at them to bear. The trees have not been asked.",
        a = { label = "Join them with a jug of ale", wealth = -5, influence = 2 }, b = { label = "Let them shout without you" } },
    { id = "ice_fair", title = "The pond freezes", months = { 12, 1, 2 },
        text = "The mill pond has frozen hard enough to bear a horse, which a horse has proved. The young people want a day of sliding and a fire on the ice. The miller wants his pond back.",
        a = { label = "A day on the ice", wealth = -5, influence = 2 }, b = { label = "Work as usual", wealth = 5 } },
    { id = "snowbound", title = "A pedlar snowed in", has = { 37, 116 }, months = { 12, 1, 2 },
        text = "A pedlar has been snowed in at the village with his pack. He is eating his way through the alehouse's stores and asks who is to pay for his keep until the roads open.",
        a = { label = "Lodge him at the manor", wealth = -5, goods = { [12] = 4 }, name = 1, hint = "he pays for his keep from his pack" }, b = { label = "He can pay the alehouse in pins" } },
    { id = "firewood_right", title = "Fallen wood", months = { 11, 12, 1, 2 },
        text = "The cottagers ask leave to gather fallen wood in your forest, by hook or by crook as the old saying goes: whatever they can reach with a hook or a shepherd's crook, and no axe.",
        a = { label = "Grant it, by hook or by crook", name = 1, influence = 1 }, b = { label = "Gather it for the manor", goods = { [216] = 20 } } },
    { id = "early_frost", title = "An early frost", months = { 9, 10 },
        text = "There was frost on the stubble this morning, and the late barley is still in the low field. The reeve wants every hand on it today, including the ones mending your roof.",
        a = { label = "Every hand to the barley", goods = { [165] = 10 }, influence = -1 }, b = { label = "Let it ripen and hope", hint = "the frost may come back", chance = { p = 0.5, good = { wealth = 15 }, bad = { wealth = -10 },
            goodText = "The frost did not come back. The barley ripened for another week and came in heavy.",
            badText = "The frost came back two nights later. Half the late barley was lost." } } },
    { id = "honey_take", title = "Taking the honey", months = { 7, 8, 9 },
        text = "The hives are heavy. The bee-keeper says to take it all now, while the price is good; his wife says to leave the bees enough for winter, or there will be no bees next year.",
        a = { label = "Take it all", goods = { [141] = 12 } }, b = { label = "Leave the bees their winter share", goods = { [141] = 5 }, name = 1 } },
    { id = "rogation", title = "Beating the bounds", months = { 4, 5 },
        text = "At Rogationtide the parish walks its boundaries with the boys, who are bumped on every boundary stone so they will remember where it is. The boys would rather remember it some other way.",
        a = { label = "Pay for the procession's ale", wealth = -5, name = 1, influence = 1 }, b = { label = "Let the priest manage it" } },
    { id = "harvest_moon", title = "Working by the harvest moon", months = { 8, 9 },
        text = "The moon is full and the corn is ripe. The reeve proposes that the reapers work through the night while the weather holds. The reapers propose that the reeve reap.",
        a = { label = "Reap by moonlight, with ale", wealth = 10, goods = { [172] = 5 } }, b = { label = "Night is for sleeping", name = 1 } },

    -- ------------------------------------------------------------ trades and money
    { id = "quarry_stone", title = "A carved stone",
        text = "The quarrymen have turned up a carved stone with a face on it and letters nobody can read. The priest says it is a heathen idol. A travelling scholar says it is a Roman milestone, and would buy it.",
        a = { label = "Sell it to the scholar", silver = 15 }, b = { label = "Set it in the church wall", influence = 2 } },
    { id = "tanner", title = "The tanner's pits",
        text = "The tanner's pits are beside the market, and on a warm day the smell reaches the church. The tanner says it is the smell of honest work. The priest says honest work could stand further off.",
        a = { label = "Pay to move the pits", wealth = -10, influence = 1, name = 1 }, b = { label = "Leave them where they are", goods = { [9] = 3 }, influence = -1, hint = "the tanner sends pelts in thanks" } },
    { id = "new_plough", title = "A better plough",
        text = "The smith has made a heavier plough with a new kind of share, and swears it will turn the clay in the low field that has beaten every plough since the flood. He needs iron to make more.",
        a = { label = "Pay for the iron", silver = -20, wealth = 15 }, b = { label = "The old ploughs will do" } },
    { id = "second_market", title = "A second market day", needs = "lords",
        text = "The merchants want a second market day each week. It would bring trade, and take it from your neighbours' markets, which your neighbours will notice.",
        a = { label = "Grant the second day", wealth = 20, lords = -2, hint = "this year's takings" }, b = { label = "One market is enough", lords = 1 } },
    { id = "false_weights", title = "False weights",
        text = "A merchant at your market has been caught with a pound weight that weighs fourteen ounces. He says it shrank in the rain.",
        a = { label = "Fine him heavily", silver = 15, influence = 1 }, b = { label = "Break his weights in public", name = 2, influence = 1 } },
    { id = "clipped_coin", title = "Clipped coin", silent = "b",
        text = "Clipped silver is going round the market: good coins with their edges shaved. The reeve thinks it comes from the next town. The market is starting to weigh every penny.",
        a = { label = "Call in clipped coin at a loss", wealth = -15, favour = 1, name = 1 }, b = { label = "Let the market sort it out", hint = "the Crown may hear of it", chance = { p = 0.6, good = {}, bad = { favour = -2 },
            goodText = "The clipped coin went the way of all bad money, into somebody else's purse.",
            badText = "The king's moneyers traced clipped coin to your market, and the Crown takes a poor view of markets that look the other way." } } },
    { id = "fuller", title = "A fulling mill",
        text = "A cloth-worker wants to build a fulling mill on the stream below the village, to beat the cloth with hammers driven by water. The miller says the stream is his. The stream has no opinion.",
        a = { label = "Grant him the stream", wealth = 15, goods = { [12] = 5 } }, b = { label = "The stream is the miller's", name = 1 } },
    { id = "carters", title = "The carters' price",
        text = "The carters who take your goods to market have all raised their price together, on the same day, by the same amount. They say it is a coincidence.",
        a = { label = "Pay their price", wealth = -10 }, b = { label = "Lend the manor's carts instead", influence = 1, wealth = -5 } },
    { id = "beekeeper", title = "A bee-keeper wants land",
        text = "A bee-keeper from the next valley wants to set his hives on your heath. He would pay in honey. The cottagers who graze the heath are worried about the bees. The bees are worried about nothing.",
        a = { label = "Let him set his hives", goods = { [141] = 8 }, hint = "this year's share of the honey" }, b = { label = "The heath is for grazing", name = 1 } },
    { id = "linen_weavers", title = "Weavers seek a home",
        text = "Two families of linen weavers, driven out of a town by its guild, ask to settle and set up their looms. The town says they are troublemakers. The weavers say they only made too much cloth.",
        a = { label = "Let them settle", goods = { [12] = 8 }, lords = -1, hint = "they weave for you a season, then move on to a town" }, b = { label = "Send them on", lords = 1 } },
    { id = "salt_pedlar", title = "Salt in short supply",
        text = "The salt cart has not come this month, and the cook says he cannot salt the meat without it. A pedlar has a little, at a price that he calls fair and the cook calls something else.",
        a = { label = "Pay the pedlar's price", silver = -10, goods = { [335] = 5 }, hint = "the meat is salted and kept" }, b = { label = "Wait for the salt cart", wealth = -5 } },
    { id = "smith_sword", title = "A sword at the smithy", needs = "retinue",
        text = "The smith has been asked by a passing knight to make a sword, and wants to know if he may use the manor's forge and charcoal. He offers to make a second sword for your retinue, in return for the use of them.",
        a = { label = "Lend him the forge", goods = { [177] = 1 }, retinue = 0.3 }, b = { label = "The forge is for ploughshares", goods = { [6] = 2 } } },

    -- ------------------------------------------------------------ the lords and the Crown
    { id = "neighbour_wedding", title = "A wedding in a neighbour's hall", needs = "lords",
        text = "A neighbouring lord's daughter is to be married, and every hall for twenty miles is sending a gift. Yours will be noticed whether it comes or not.",
        a = { label = "Send a handsome gift", silver = -20, lords = 4 }, b = { label = "Send good wishes only", lords = -1 } },
    { id = "hunting_party", title = "A neighbour asks to hunt", needs = "lords",
        text = "A neighbouring lord asks leave to hunt in your woods with his friends. They will be loud, eat everything, and trample the young corn, but it would be a courtesy.",
        a = { label = "Grant him leave", lords = 3, wealth = -10 }, b = { label = "Refuse him politely", lords = -2, influence = 1 } },
    { id = "shared_mill", title = "A mill for two manors", needs = "lords",
        text = "A neighbour proposes that your two manors share the cost of a new mill on the stream between them, and the toll. His steward has drawn up terms in great detail, all of them his.",
        a = { label = "Share the mill", wealth = -10, lords = 3, goods = { [172] = 10 }, hint = "for this year" }, b = { label = "Keep to your own mill", lords = -1 } },
    { id = "tithe_arrears", title = "The bishop's tithe",
        text = "The bishop's man has found in an old roll that your manor owes a tithe of hay that nobody has paid in forty years. He would like it now, with the forty years.",
        a = { label = "Pay what he asks", silver = -25, influence = 1 }, b = { label = "Dispute the roll", hint = "rolls can be read two ways", chance = { p = 0.5, good = { influence = 2 }, bad = { silver = -30, influence = -1 },
            goodText = "Your clerk found that the hay meadow was flooded and tithe-free in the old bishop's day. The bishop's man went away with nothing but his roll.",
            badText = "The roll was clear, and the bishop's court clearer. You paid the forty years and the costs of the court." } } },
    { id = "highway", title = "The king's highway",
        text = "A royal writ orders every manor to mend the king's highway where it crosses its land. Yours crosses for a mile, most of it bog.",
        a = { label = "Send men to mend it", wealth = -15, favour = 2 }, b = { label = "Plead poverty", favour = -1 } },
    { id = "sheriff", title = "The sheriff comes to dinner",
        text = "The sheriff is riding through with twelve men and expects the hospitality of the manor for a night. He expects it in the sense that a storm expects rain.",
        a = { label = "Feast him properly", silver = -25, favour = 2, influence = 1 }, b = { label = "Plain fare and a hard bed", favour = -1 } },
    { id = "purveyor", title = "The king's purveyor", silent = { label = "the purveyor takes what he finds", wealth = -20, text = "Nobody answered the purveyor, so he took what he found in the barns, at his own price, and gave a tally stick for it." },
        text = "The king's purveyor has come to buy grain for the royal household at the king's price, which is lower than any other price. He has a tally stick, a cart, and a great deal of confidence.",
        a = { label = "Sell him the grain", wealth = -10, favour = 2 }, b = { label = "Show him an empty barn", hint = "he may look in the other one", chance = { p = 0.5, good = { influence = 1 }, bad = { wealth = -20, favour = -2 },
            goodText = "The purveyor looked in the empty barn, sighed, and rode on to try his luck elsewhere.",
            badText = "The purveyor looked in the other barn as well, and reported you. The king's price became the king's fine." } } },
    { id = "herald", title = "A herald proclaims a tourney", needs = "retinue",
        text = "A herald rides in to proclaim a tourney at the great castle at Whitsun, open to any lord's men. The prizes are a gold chain and a great deal of talk.",
        a = { label = "Send your retainers", silver = -20, retinue = 0.5, influence = 1 }, b = { label = "Your men are needed at home" } },
    { id = "squire", title = "A squire seeks a master", needs = "retinue",
        text = "A squire whose knight has gone on crusade without him asks for a place in your household until his master returns, or does not.",
        a = { label = "Take him into the household", silver = -10, retinue = 0.3, hint = "he trains beside your retainers; he does not join their ranks" }, b = { label = "Send him to a richer house" } },
    { id = "river_sword", title = "A sword in the river", needs = "retinue",
        text = "A fisherman has pulled an old sword out of the river, black with age but still sharp. He says a hand came out of the water and gave it to him. He has been at the alehouse since.",
        a = { label = "Give it to the retinue", goods = { [177] = 1 }, retinue = 0.2 }, b = { label = "Send it to the king, with the story", favour = 1 } },
    { id = "kings_deer", title = "The king's deer", needs = "lords",
        text = "Deer from the royal forest have broken into your corn, as they do every year. By forest law nobody may harm the king's deer. By farming law, the corn is gone.",
        a = { label = "Petition the forest court", silver = -10, favour = 1 }, b = { label = "Let the cottagers drive them off", wealth = 10, favour = -1 } },
    { id = "court_summons", title = "A summons to the shire court", needs = "lords",
        text = "You are summoned to the shire court to give witness in a quarrel between two neighbours. Whichever way you speak, one of them will remember it.",
        a = { label = "Go and speak plainly", influence = 2, lords = -1 }, b = { label = "Send your steward, and an excuse", favour = -1 } },
    { id = "royal_progress", title = "The king passes by",
        text = "The king's progress will pass along the high road at the edge of your land. The reeve asks whether the village should line the road, and what it should wave.",
        a = { label = "Turn out with banners and bread", wealth = -10, favour = 2 }, b = { label = "Let them watch from the fields", favour = -1 } },

    -- ------------------------------------------------------------ the manor's customs and courts
    { id = "heriot", title = "The heriot",
        text = "An old tenant has died, and by custom the lord takes his best beast as a heriot. His best beast is the family's only ox. His widow has brought it to the gate herself.",
        a = { label = "Take the ox, by custom", wealth = 10, name = -1, hint = "the reeve sells the ox for you" }, b = { label = "Take a token, and send the ox home", name = 2 } },
    { id = "merchet", title = "The marriage fine",
        text = "A bondwoman of the manor is to marry a free man of the next parish. By custom her father owes the lord a fine for the marriage. Her father has counted out the coins, slowly.",
        a = { label = "Take the fine", silver = 5 }, b = { label = "Give it back as a wedding gift", name = 1, influence = 1 } },
    { id = "hue_and_cry", title = "No hue and cry",
        text = "A thief took a pig in broad daylight and walked off with it down the high road, and nobody raised the hue and cry. The village says everyone thought somebody else would. The pig has not been seen since.",
        a = { label = "Fine the tithing for its silence", wealth = 10, influence = -1 }, b = { label = "A warning, and a lesson in shouting", name = 1 } },
    { id = "pinfold", title = "A full pinfold",
        text = "The pinfold is full of stray beasts the hayward has rounded up from the corn: four cows, a goat, nine geese and a donkey nobody admits to. By custom their owners pay to have them back.",
        a = { label = "Charge the custom", wealth = 10 }, b = { label = "Let them go with a warning", name = 1 } },
    { id = "orchard_boys", title = "Boys in the orchard", silent = "b",
        text = "Boys from the village have been at the manor orchard every evening. The cook wants the dog set on them. The steward points out that most of them are the cook's own nephews.",
        a = { label = "Set a watch on the orchard", influence = 1 }, b = { label = "Let them have the windfalls", name = 1 } },
    { id = "butts_practice", title = "Archery on Sundays",
        text = "The king's law says every man must practise at the butts on Sunday after mass. The men of the village have been practising at the alehouse instead, which they say is nearer.",
        a = { label = "Enforce the law", influence = 1, favour = 1, name = -1 }, b = { label = "Let it slide", favour = -1, name = 1 } },
    { id = "priests_cow", title = "The priest's cow", has = { 34, 77, 120 },
        text = "The priest grazes his cow in the churchyard, which he says is his right. The villagers say she grazes their grandparents. The cow says nothing and goes on grazing.",
        a = { label = "Let the priest keep his right", influence = 1 }, b = { label = "Pay for a fence round the graves", wealth = -5, name = 1 } },
    { id = "wardens_accounts", title = "The churchwardens' accounts", has = { 34, 77, 120 },
        text = "The churchwardens' accounts do not add up. They are short by a little, and the wardens are long on explanations. One of them involves a goose.",
        a = { label = "Have the accounts gone through", wealth = 5, influence = 1, name = -1 }, b = { label = "Trust them, and say so", name = 1 } },
    { id = "dovecote", title = "The manor's doves",
        text = "The cottagers complain that the doves from the manor dovecote eat their seed as fast as they sow it. Only a lord may keep doves, and only a lord's doves may eat everyone's seed.",
        a = { label = "Keep the dovecote full", goods = { [330] = 5 }, name = -1 }, b = { label = "Thin the doves", name = 2 } },
    { id = "stocks", title = "Rotten stocks",
        text = "The village stocks have rotted through. The last man put in them simply stood up and went home, taking the top half with him as firewood.",
        a = { label = "Have new stocks made", wealth = -5, influence = 1 }, b = { label = "Do without them", influence = -1, name = 1 } },
    { id = "light_bread", title = "Light loaves",
        text = "The baker's loaves have been coming in light. By the assize of bread a baker who gives short weight may be fined, or pulled through the streets on a hurdle with the loaf round his neck.",
        a = { label = "Fine the baker", wealth = 10 }, b = { label = "The hurdle, and the loaf", influence = 1, name = -1 } },
    { id = "hoarder", title = "Grain held back",
        text = "A well-off tenant has filled his loft with grain and is holding it to sell dear in the spring, when the poor will have to buy. It is his grain. The reeve asks whether that settles it.",
        a = { label = "Make him sell at a fair price", name = 2, influence = -1 }, b = { label = "His grain, his price", wealth = 10, name = -1 } },
    { id = "new_reeve", title = "A new reeve",
        text = "The reeve is old and wants to hand on his tally sticks. He would like his son to have the office. The village would like to choose, as the custom of the manor allows, and has views on the son.",
        a = { label = "Give the office to his son", influence = 1, name = -1 }, b = { label = "Let the village choose", name = 2 } },
    { id = "hiring_fair", title = "The hiring fair", months = { 9, 10 },
        text = "At the Michaelmas hiring fair, labourers stand in the square with the signs of their trade: a crook, a whip, a mop. Hands are short on the manor this year. Hands are not cheap.",
        a = { label = "Hire extra hands for the year", silver = -15, wealth = 20, hint = "that is their year's work; they do not move in" }, b = { label = "Make do with the hands you have" } },
    { id = "dyer", title = "A blue stream",
        text = "The dyer's vats have turned the stream blue for a mile. The cattle will not drink it, the washerwomen will not wash in it, and the miller says his flour has a tinge.",
        a = { label = "Move the dyer below the mill", wealth = -10, name = 1 }, b = { label = "Leave him; the cloth is good", goods = { [12] = 4 }, name = -1 } },
    { id = "cooper", title = "A cooper's barrels",
        text = "A cooper has more barrels than buyers, and offers them cheap. The alewife says with good barrels she could brew twice as much. The steward says that is what he is afraid of.",
        a = { label = "Buy barrels for the brewhouse", silver = -10, goods = { [28] = 8 } }, b = { label = "The old barrels will do" } },
    { id = "dowser", title = "A dowser with a hazel stick",
        text = "A dowser has walked the green with his hazel stick, which jumped in his hands by the old cross. He swears there is sweet water ten feet down. He asks only for his dinner and the honour.",
        a = { label = "Dig where the stick jumped", hint = "there may be water", chance = { p = 0.5, good = { wealth = 10, name = 1 }, bad = { wealth = -10 },
            goodText = "At nine feet the diggers struck sweet water. The dowser had his dinner, and his honour, and a second dinner.",
            badText = "At twenty feet the diggers struck rock. The dowser said the water must have moved. So, by morning, had the dowser." } },
        b = { label = "Give him his dinner only" } },
    { id = "comet", title = "A star with a tail",
        text = "A star with a long tail has appeared over the church tower. The old men say it means war, or a king's death, or a hard winter. The children say it is very pretty. The priest is asked daily what it means.",
        a = { label = "Ask the priest to say a special mass", silver = -5, influence = 2 }, b = { label = "Tell them it is only a star", influence = -1, name = 1 } },
    { id = "musicians", title = "Musicians for the feast days",
        text = "A piper, a fiddler and a man with a drum offer to play at the church door on feast days, for their dinners and a penny. The fiddler is very good. The drummer is very loud.",
        a = { label = "Engage them for the year", silver = -5, influence = 2 }, b = { label = "We have the choir" } },
    { id = "letter_home", title = "A letter from abroad",
        text = "A cottager's son, a soldier in some far war, has sent a letter home. Nobody in the family can read. The priest has read it to them twice, and now they want to send a reply, which means a scribe.",
        a = { label = "Pay the scribe", silver = -5, name = 1 }, b = { label = "The priest can write it" } },
    { id = "veiled_lady", title = "A lady in a plain cloak", needs = "lords",
        text = "A lady in a plain cloak, travelling with one servant and a great deal of gold, asks for a night's lodging and for nobody to say she was here. Next morning two riders come asking after a lady.",
        a = { label = "Say nothing", silver = 15, lords = -1 }, b = { label = "Tell the riders the truth", lords = 2, name = -1 } },
    { id = "twin_calves", title = "Twin calves",
        text = "A cow on the manor farm has dropped twin calves, a bull and a heifer, both healthy. The cowman says it is the first time in forty years. He would like to tell everyone, and has.",
        a = { label = "Keep them for the manor herd", wealth = 10, hint = "raised and sold on as yearlings" }, b = { label = "Give the heifer to a poor family", name = 2 } },
    { id = "maypole_stolen", title = "The maypole stolen", months = { 4, 5 },
        text = "The young men of the next village have stolen your maypole in the night, as the young men of the next village always try to do. The young men of this village want to steal it back.",
        a = { label = "Let them steal it back", hint = "they may get it, or a black eye", chance = { p = 0.6, good = { influence = 2 }, bad = { influence = -1, wealth = -5 },
            goodText = "They came back at dawn with the maypole, and the other village's maypole as well, out of thoroughness.",
            badText = "They came back at dawn without the maypole and with a great many bruises. A new pole had to be bought." } },
        b = { label = "Buy a new pole", wealth = -5 } },
    { id = "mummers", title = "The mummers", months = { 12, 1 },
        text = "The mummers have come to the hall to play Saint George, the Turkish knight and the doctor who brings everyone back to life. It is the same play as last year. It is the same play as every year.",
        a = { label = "Let them play, and pay them", silver = -5, influence = 2 }, b = { label = "Give them ale at the door" } },
    { id = "soul_cakes", title = "Soul cakes", months = { 11 },
        text = "At Allhallowtide the children go from door to door singing for soul cakes, small loaves with a cross on the top. They have been to every door but the manor's. They are working up to it.",
        a = { label = "Bake soul cakes for them all", wealth = -5, influence = 1, name = 1 }, b = { label = "A penny each instead", silver = -5 } },
    { id = "pilgrim_home", title = "Home from Compostela",
        text = "A villager has come home from the shrine at Compostela with a scallop shell on his hat, sore feet, and enough stories to last the village until Easter. He would like a feast to tell them at.",
        a = { label = "Give him his feast", wealth = -5, influence = 2 }, b = { label = "He can tell them at the alehouse" } },
    { id = "carver", title = "A wood-carver", has = { 34, 77, 120 },
        text = "A wood-carver has offered to carve a screen for the church, with saints, vines and a few faces from the village. He has already sketched the reeve, unkindly.",
        a = { label = "Commission the screen", silver = -20, influence = 2, name = 1 }, b = { label = "Not this year" } },
    { id = "strayed_horse", title = "A fine horse straying", needs = "lords",
        text = "A fine grey horse with a rich saddle has been found grazing in the water meadow. The saddle bears a neighbour's arms. The horse bears no grudge.",
        a = { label = "Send it home to its owner", lords = 3 }, b = { label = "Keep it until someone asks", wealth = 15, lords = -2, hint = "it earns its keep hired out" } },
    { id = "crow_boys", title = "The crow-scarers",
        text = "The boys hired to scare crows from the new-sown corn want two pennies a day instead of one. They say the crows have become braver. The crows, watching from the elms, do look braver.",
        a = { label = "Pay the second penny", wealth = -5 }, b = { label = "One penny is the custom", hint = "the crows may win", chance = { p = 0.5, good = { influence = 1 }, bad = { wealth = -10 },
            goodText = "The boys grumbled and went back to work. The crows grumbled and went elsewhere.",
            badText = "The boys stopped work. The crows did not. The new-sown corn had to be sown again." } } },
    { id = "weir", title = "A weir across the river", needs = "lords",
        text = "A neighbour has built a fish weir across the river below your water, and your mill wheel turns slower for it. His steward says the river has always run that way. Your miller says the river has never run that way.",
        a = { label = "Have the weir broken", wealth = 10, lords = -3 }, b = { label = "Write to the neighbour about it", lords = 1 } },
    { id = "bell_ringer", title = "The bell at midnight", has = { 34, 77, 120 },
        text = "The sexton rang the church bell at midnight on Saturday, believing it was Sunday morning. He had been to a christening. The whole parish got up for mass and stood in the dark.",
        a = { label = "Find a new sexton", influence = 1 }, b = { label = "Forgive him; it was a good christening", name = 1 } },
    { id = "stray_bees", title = "Bees in the church roof", has = { 34, 77, 120 }, months = { 5, 6, 7 },
        text = "Bees have settled in the church roof and the services are accompanied by humming. The priest says the bees are better at the psalms than the choir. The choir has not taken this well.",
        a = { label = "Have the bees taken", goods = { [141] = 6 } }, b = { label = "Leave them to the psalms", influence = 1 } },
    { id = "seed_corn", title = "Seed corn on credit", months = { 3, 4 },
        text = "Three cottagers ate their seed corn in the winter, which they call a misfortune and the reeve calls something else. They ask the manor for seed now, and promise it back after harvest with half as much again.",
        a = { label = "Lend them the seed", wealth = -10, name = 1, later = { days = 150, wealth = 15 } }, b = { label = "Let them glean what they can", influence = -1 } },
    { id = "bridgewright", title = "A bridgewright with a family",
        text = "The plank bridge on the road to market has lost another plank, and a carter with it, though the carter was got out. A travelling bridgewright offers to set it right. He asks no silver: only a roof for his family for a fortnight, and a place at somebody's table.",
        a = { label = "Lodge them while he works", guests = { families = 1, days = 14 }, wealth = 15, hint = "the carters will keep to your road" },
        b = { label = "The bridge has stood this long", wealth = -5, hint = "the carters go round by the ford" } },

    -- ------------------------------------------------------------ after a calamity (the weather feature's)
    { id = "wx_gravel", title = "Mud in the lanes", needs = "calamity", after = { "flood" }, again = 90, silent = "b",
        text = "{What} has left the lanes a foot deep in mud. Carts stick, cattle stick, and the priest lost a shoe on the way to mass and has preached on it.",
        a = { label = "Pay for gravel", wealth = -10, name = 1 }, b = { label = "It will dry", influence = -1 } },
    { id = "wx_thatchers", title = "The thatchers' price", needs = "calamity", after = { "gale" }, again = 90,
        text = "After {what}, every thatcher in the valley is busy, and their price has doubled. The cottagers whose roofs are still open to the sky ask whether the manor will help.",
        a = { label = "Pay the thatchers for them", silver = -15, name = 2 }, b = { label = "Lend straw, and let them thatch", wealth = -5, influence = 1 } },
    { id = "wx_ice_well", title = "A frozen well", needs = "calamity", after = { "frost" }, again = 90, silent = "b",
        text = "{What} has frozen the well solid. The village is melting snow in its pots, and the alewife says she cannot brew with snow, though she has been seen trying.",
        a = { label = "Pay men to break the ice each day", wealth = -10, name = 1 }, b = { label = "Melt snow until the thaw", influence = -1 } },
    { id = "wx_water_carts", title = "Water carts", needs = "calamity", after = { "drought" }, again = 90,
        text = "{What} has left the stream a trickle. Carts could fetch water from the river, a long morning away. The reeve has worked out the cost on his fingers, twice, and does not like it either time.",
        a = { label = "Hire the carts", silver = -15, name = 1, influence = 1 }, b = { label = "Ration what there is", influence = -1 } },
    { id = "wx_struck_oak", title = "The struck oak", has = { 34, 77, 120 }, needs = "calamity", after = { "thunder" }, again = 120,
        text = "The great oak by the church was split by lightning in {what}. Half of it still stands. The carpenter wants the timber; the old women say a tree that the sky has struck should be left alone.",
        a = { label = "Give the timber to the carpenter", goods = { [17] = 10 } }, b = { label = "Leave it standing, as a sign", influence = 2 } },
    { id = "wx_procession", title = "A procession for better weather", has = { 34, 77, 120 }, needs = "calamity", again = 120,
        text = "After {what}, the priest wants to carry the church's banner round the fields with the whole parish, to pray for kinder weather. He would like candles, and someone to carry the heavy end.",
        a = { label = "Pay for the candles and walk with them", silver = -5, influence = 2, name = 1 }, b = { label = "Let the priest manage it" } },
}
local CALAMITY_DAYS = 60       -- an aftermath event can come this many days after a calamity, no later
local WX = { "dd_ev_wx1", "dd_ev_wx2", "dd_ev_wx3" }    -- the rows weather news is shown with, in turn

-- A way out of a dead end. A good is at a dead end when no finished building of the player's main region makes it
-- and the stock is below what the building that makes it needs of that same good to be rebuilt. The costs are read
-- live from buildingStats constructionGoods; in 0.8.117 (read 2026-12-01): logging camp (4) 2 timber, storehouse (72)
-- 2 timber, sawpit (18) 2 timber, quarry (35) 2 timber + 6 planks, stone gatherer camp (42) 1 timber, stonemason's
-- station (117) 8 planks. Only timber is needed to rebuild its own maker, so it is the only entry: stone and planks
-- come back once timber does. Another entry would be found by the same rule (a maker whose own cost wants nothing of
-- its good is never a dead end). Timber (item 16, storage kind 1) is kept in a storehouse; the large storehouse held it.
local RESCUE_TAG = "dd_ev_rescue"
-- the hunger quests' rows (two answers, made like the deck's); their parts are in HQ, further down
local LEAN_TAG, PARTY_TAG = "dd_ev_lean", "dd_ev_party"
local HQ = {}
HQ.SPOILS_TAG = "dd_ev_spoils"  -- the row of "Spoils of war" (two answers, made like the deck's; its parts are in HQ too, further down)
HQ.CHOICE_TAG = "dd_ev_choice"  -- the row of a two-answer card another plugin asks for (made like the deck's; "events.choice", further down)
local RESCUE_GOODS = { { item = 16, name = "Timber", producers = { 4 }, producerName = "logging camp", fallbackCost = 2 } }
local RESCUE_DEADEND_DAYS = 2   -- a dead end must last this many game days before the rescue is offered
local RESCUE_AGAIN_DAYS = 10    -- after an answer or a lapse, the offer comes again this many days later while the dead end lasts
local RESCUE_ANSWER_DAYS = 10   -- left unanswered this long, the offer lapses (nothing is lost)
local RESCUE_STORE_TYPE = 72    -- the storehouse, for its cost
local RESCUE_OUTDOOR = {}       -- workplaces whose work is done out of doors: the weather feature's list (mod_weather.lua OUTDOOR)
for _, t in ipairs({ 4, 14, 18, 31, 32, 35, 36, 42, 51, 59, 69, 76, 86, 89, 117, 118, 485 }) do RESCUE_OUTDOOR[t] = true end
local RESCUE_NAMES = { [4] = "logging camp", [72] = "storehouse", [99] = "large storehouse", [80] = "granary", [68] = "granary", [98] = "manor" }
-- The walk to the woods. ETaskType (0.8.117): 17 GoToLocation, 19 Delaying, 53 Garrison ("Going Home"). A live
-- GoToLocation (read 2026-12-01, three people) is TargetLocation = finalLocation = targetEntityLocation = the point,
-- floor 0, rotation 0, every building/unit/resource empty, ID -1. The woods are the region's own foliage
-- (ARegion.regionalFoliage: instanced oaks and firs, about 22,000 trees in the player's region), sampled read-only.
local RESCUE_LODGES = { [4] = true, [86] = true, [89] = true }        -- logging camp, forester's lodge, woodcutter's lodge: woods near by
local T_GOTO, T_DELAY, T_HOME = 17, 19, 53
local WALK_FROM_M, WALK_TO_M = 150, 300   -- the wood sought lies this far from the village's middle (metres); wider if none
local WALK_SAMPLES = 500                  -- trees read from the foliage (evenly spaced through the lists)
local WALK_NEAR_M = 40                    -- a sampled tree's neighbours within this radius make it woodland
local WALK_ARRIVED_M = 12                 -- this close to their tree, a walker has arrived
local WALK_SENDS = 10                     -- at most this many walk orders per person in one rescue
local WALK_GAP_S = 20                     -- seconds between two orders to the same person
local WALK_HOME_S = 90                    -- after the work ends, try this long (seconds) to send the walkers home
-- tasks a person may be taken from: none, idle, delaying, the game's own walk, and outdoor work that the pause stops
local WALK_FROM_TASK = {}
for _, t in ipairs({ 0, 30, 19, 17, 3, 23, 31, 56, 57, 62, 66, 67 }) do WALK_FROM_TASK[t] = true end
-- tasks never interrupted on a later look: fleeing, fighting, fire, rallying, eating and warming at home, going home
local WALK_LEAVE_TASK = {}
for _, t in ipairs({ 13, 14, 24, 36, 37, 38, 39, 45, 49, 50, 53, 54, 55 }) do WALK_LEAVE_TASK[t] = true end
local WALK_BAD_STANCE = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [10] = true, [13] = true }  -- armed, handcart, banner
local MANOR = 98
local T_STATS = "/Game/NotStronghold/Data/buildingStats.buildingStats"

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function hash(s) local h = 5381; for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end; return h end
local function unit(s) return (hash(s) % 10000) / 9999 end                              -- 0..1, the same for the same words
local function note(text) Bridge.log("events: " .. tostring(text)) end
local function tagOf(id) return "dd_ev_" .. id end

local function ser(v) return Bridge.ser(v) end      -- the core's serializer (commands.lua), looked up when used
local function data()
    if S.data then return S.data end
    local d = nil
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=events", "t", {})
        if chunk then local ok, t = pcall(chunk); if ok and type(t) == "table" then d = t end end
    end
    d = d or {}
    d.levels = type(d.levels) == "table" and d.levels or {}
    S.data = d
    return d
end
local function save()
    if not S.data then return end
    Bridge.atomicWrite(FILE, "-- village events: what has happened and what is waiting for an answer, per map (written by mod_events.lua)\nreturn " .. ser(S.data) .. "\n")
    S.dirty = false
end
local function levelData(level)
    local d = data()
    local L = d.levels[level]
    if type(L) ~= "table" then L = {}; d.levels[level] = L end
    L.last = type(L.last) == "table" and L.last or {}        -- event -> the day it last came up
    L.notes = type(L.notes) == "table" and L.notes or {}     -- outcomes still to be told
    L.log = type(L.log) == "table" and L.log or {}
    return L
end
local function logEvent(L, day, text)
    L.log[#L.log + 1] = { day = day, text = text }
    while #L.log > 40 do table.remove(L.log, 1) end
    S.dirty = true
end

-- ---------------------------------------------------------------- amounts and words
local function r5(v)
    if v == 0 then return 0 end
    local a = math.max(5, math.floor(math.abs(v) / 5 + 0.5) * 5)
    return v < 0 and -a or a
end
-- an answer of the deck with its amounts worked out for this settlement
local function render(spec, s)
    local o = {}
    if spec.silver then o.silver = r5(spec.silver * s) end
    if spec.wealth then o.wealth = r5(spec.wealth * s) end
    for _, k in ipairs({ "influence", "favour", "name", "lords", "retinue" }) do if spec[k] then o[k] = spec[k] end end
    if spec.goods then
        o.goods = {}
        for id, n in pairs(spec.goods) do o.goods[tostring(id)] = math.max(1, math.floor(n * s + 0.5)) end
    end
    -- guests fed from your stores (the user, 2026-12-05: housed pilgrims eat real food). Not scaled: a band of
    -- pilgrims is the same size whatever the size of the village
    if spec.eat then o.eat = math.max(1, math.floor(spec.eat + 0.5)) end
    if type(spec.guests) == "table" then
        o.guests = { families = math.max(1, math.floor(tonumber(spec.guests.families) or 1)), days = math.max(1, math.floor(tonumber(spec.guests.days) or 7)) }
    end
    -- paid later (michaelmas_rent: "pay at Christmas"): kept in L.later and given on its day
    if type(spec.later) == "table" then o.later = { days = math.max(1, math.floor(tonumber(spec.later.days) or 30)), wealth = r5((tonumber(spec.later.wealth) or 0) * s) } end
    if spec.chance then
        o.chance = { p = spec.chance.p, good = render(spec.chance.good or {}, s), bad = render(spec.chance.bad or {}, s),
            goodText = spec.chance.goodText and tr(spec.chance.goodText), badText = spec.chance.badText and tr(spec.chance.badText) }
    end
    return o
end
local function signed(n) return (n > 0 and "+" or "") .. tostring(n) end
local function itemWords(id) return tr(ITEM[tonumber(id)] or "goods") end
local function summary(o)
    local bits = {}
    if o.silver then bits[#bits + 1] = tr("{n} Silver", { n = signed(o.silver) }) end
    if o.wealth then bits[#bits + 1] = tr("{n} Regional Wealth", { n = signed(o.wealth) }) end
    if o.goods then
        local ids = {}
        for id in pairs(o.goods) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            -- no granary or storehouse for it when the event was raised: apply() pays it as Regional Wealth, so say so
            if type(o.noStore) == "table" and o.noStore[id] and o.goods[id] > 0 then
                bits[#bits + 1] = tr("+{n} Regional Wealth (no store for the {item})", { n = o.goods[id], item = itemWords(id) })
            else
                bits[#bits + 1] = tr("{n} {item}", { n = signed(o.goods[id]), item = itemWords(id) })
            end
        end
    end
    if o.later and (o.later.wealth or 0) ~= 0 then bits[#bits + 1] = tr("{n} Regional Wealth in {d} days", { n = signed(o.later.wealth), d = o.later.days }) end
    if o.eat then bits[#bits + 1] = tr("-{n} food from your stores", { n = o.eat }) end
    if o.guests then
        bits[#bits + 1] = o.guests.families == 1 and tr("1 family stays {d} days and needs a free home", { d = o.guests.days })
            or tr("{f} families stay {d} days and each needs a free home", { f = o.guests.families, d = o.guests.days })
        -- what guestsDaily takes: food every day, and Influence for every night a family has no home
        local food = math.ceil(o.guests.families * o.guests.days * (tonumber(CONFIG.GUEST_FOOD_PER_FAMILY_DAY) or 0.5))
        if food > 0 then bits[#bits + 1] = tr("they eat about {n} food from your stores", { n = food }) end
        local inf = tonumber(CONFIG.GUEST_INFLUENCE_PER_FAMILY_DAY) or 1
        if inf > 0 then bits[#bits + 1] = tr("-{n} Influence a night for each family left without a home", { n = inf }) end
    end
    if o.influence then bits[#bits + 1] = tr("{n} Influence", { n = signed(o.influence) }) end
    if o.favour then bits[#bits + 1] = tr("{n} King's Favor", { n = signed(o.favour) }) end
    if o.lords then bits[#bits + 1] = o.lords > 0 and tr("the other lords approve") or tr("the other lords disapprove") end
    -- a good name is kept by the diplomacy plugin: without it nothing would happen, so nothing is promised
    if o.name and Bridge.diplomacyGoodName then bits[#bits + 1] = o.name > 0 and tr("good for your name") or tr("bad for your name") end
    if o.retinue then bits[#bits + 1] = tr("the retinue gains experience") end
    -- a gamble: what each outcome brings, so the stake is known before choosing
    if o.chance then
        local good, bad = summary(o.chance.good or {}), summary(o.chance.bad or {})
        -- how likely it is to go well, in words and before the two outcomes (the deck's shares run from 0.4 to 0.7)
        local p = tonumber(o.chance.p) or 0.5
        bits[#bits + 1] = p >= 0.6 and tr("likely to go well") or (p <= 0.45 and tr("more likely to go badly") or tr("an even chance"))
        if #good > 0 then bits[#bits + 1] = tr("if it goes well: {list}", { list = table.concat(good, ", ") }) end
        if #bad > 0 then bits[#bits + 1] = tr("if not: {list}", { list = table.concat(bad, ", ") }) end
    end
    return bits
end
local function labelOf(choice, o)
    local bits = summary(o)
    if choice.hint then bits[#bits + 1] = tr(choice.hint) end
    if #bits == 0 then return tr(choice.label) end
    return tr(choice.label) .. " (" .. table.concat(bits, ", ") .. ")"
end
-- What the player has of whatever the answers touch, as a closing line of the event's text, so that an answer
-- that costs 25 of something can be judged. have: { silver, wealth, influence, favour } as they are now.
local function holdings(have, a, b)
    local function touches(k)
        for _, o in ipairs({ a, b }) do
            if o[k] then return true end
            if o.chance and (o.chance.good[k] or o.chance.bad[k]) then return true end
        end
        return false
    end
    local bits = {}
    if touches("silver") then bits[#bits + 1] = tr("<h>{n} SILVER</> in your treasury", { n = tostring(have.silver) }) end
    if touches("wealth") then bits[#bits + 1] = tr("<h>{n} REGIONAL WEALTH</>", { n = tostring(have.wealth) }) end
    if touches("influence") then bits[#bits + 1] = tr("<h>{n} INFLUENCE</>", { n = tostring(have.influence) }) end
    if touches("favour") then bits[#bits + 1] = tr("<h>{n} KING'S FAVOR</>", { n = tostring(have.favour) }) end
    if touches("eat") and have.food then bits[#bits + 1] = tr("<h>{n} FOOD</> in your stores", { n = tostring(have.food) }) end
    if touches("guests") and have.homes then bits[#bits + 1] = tr("<h>{n} FREE HOMES</> for a family", { n = tostring(have.homes) }) end
    if touches("guests") and have.food and not touches("eat") then bits[#bits + 1] = tr("<h>{n} FOOD</> in your stores", { n = tostring(have.food) }) end
    if #bits == 0 then return "" end
    return tr("{br}{br}You have {list}.", { list = table.concat(bits, ", ") })
end
-- What silence brings: the second answer when that is the one of letting things be ("b"), an outcome of its own,
-- or nothing (the chance passes). Returns the rendered outcome (or nil), its words for the event's text, and the
-- words for the news afterwards.
local function silenceOf(ev, s)
    if ev.silent == "b" then
        local o = render(ev.b, s)
        return o, tr("as if you chose \"{label}\"", { label = tr(ev.b.label) }), nil
    elseif type(ev.silent) == "table" then
        local o = render(ev.silent, s)
        local bits = summary(o)
        return o, tr(ev.silent.label) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or ""), ev.silent.text and tr(ev.silent.text)
    end
    return nil, tr("the chance passes"), nil
end
-- the first letter as a capital: ASCII, Latin-1, Latin Extended-A, Greek-free Cyrillic (a translated name may begin
-- with any of them); anything else (CJK) is left as it is
local function capFirst(s)
    if type(s) ~= "string" or s == "" then return s end
    local b1, b2 = s:byte(1, 2)
    if b1 >= 97 and b1 <= 122 then return string.char(b1 - 32) .. s:sub(2) end
    if not b2 then return s end
    local cp = (b1 >= 0xC0 and b1 < 0xE0) and ((b1 - 0xC0) * 64 + (b2 - 0x80)) or nil
    if not cp then return s end
    local up = nil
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
-- an event's text; an aftermath event names its calamity and its dead
local function textOf(ev, cal)
    if ev.needs ~= "calamity" then return tr(ev.text) end
    local what = tr((type(cal) == "table" and type(cal.what) == "string") and cal.what or "the storm")
    local dead = (type(cal) == "table" and type(cal.deadNames) == "string") and cal.deadNames or tr("Those who died")
    return tr(ev.text, { what = what, What = capFirst(what), dead = dead })
end
-- an event of the deck made ready: its words and both answers with their amounts
local function prepare(ev, s, have, cal)
    local a, b = render(ev.a, s), render(ev.b, s)
    -- goods with no granary or storehouse to go to are paid as Regional Wealth (apply): marked so the button says so
    if have and type(have.fits) == "function" then
        local function mark(o)
            if type(o) ~= "table" then return end
            if o.goods then
                for id in pairs(o.goods) do
                    local okF, fits = pcall(have.fits, tonumber(id))
                    if okF and not fits then o.noStore = o.noStore or {}; o.noStore[id] = true end
                end
            end
            if o.chance then mark(o.chance.good); mark(o.chance.bad) end
        end
        mark(a); mark(b)
    end
    local quiet, quietWords, quietText = silenceOf(ev, s)
    local text = textOf(ev, cal) .. (have and holdings(have, a, b) or "") ..
        tr("{br}{br}Left unanswered for {n} days: {what}.", { n = CONFIG.ANSWER_WITHIN_DAYS, what = quietWords })
    return { id = ev.id, tag = tagOf(ev.id), title = tr(ev.title), text = text, a = a, b = b,
        la = labelOf(ev.a, a), lb = labelOf(ev.b, b), silent = quiet, silentWords = quietWords, silentText = quietText }
end

-- The rescue ("Deadwood"), made ready from plain values (no game calls, so events_dry can show it):
-- i = { name, item, stock, cost, producerName, n (goods it brings), price (silver the carter asks), silver (in the
-- treasury), place (there is somewhere to put the goods), placeWords (where, when it is not a storehouse),
-- storeCost (what a storehouse needs of the good), days (outdoor work stands idle) }
local function rescueAmount(cost) return math.max(5, (tonumber(cost) or 2) + 3) end
local function prepareRescue(i)
    -- the good in the running text ("timber") and as a stock line ("Timber"), and the building that makes it, translated
    local good, maker, Good = tr(i.name:lower()), tr(i.producerName), tr(i.name)
    local days = math.max(0, math.floor(tonumber(i.days) or 0))
    local have = (i.stock or 0) <= 0 and tr("not a single log of {good} in the stores", { good = good }) or tr("only {n} {good} in the stores", { n = i.stock, good = good })
    local text = tr("The reeve has come to you with bad news. There is no {maker} left in the settlement, and {have}. A new {maker} needs {cost} {good}, so it cannot be built, and without {good} nothing else can be built either: no house, no storehouse, not so much as a fence.",
        { maker = maker, have = have, cost = i.cost, good = good })
    local canPay = (i.silver or 0) >= (i.price or 0)
    local la, lb
    if i.place then
        text = text .. tr("{br}{br}But the woods are full of deadfall, and every cottage has a hand-axe. If every household went out together, says the reeve, they could drag in enough to make a start: lying trunks, storm-felled limbs, whatever can be hacked down by hand. Or there is a carter on the high road with a load of seasoned logs, who would sell.")
        if i.placeWords then text = text .. tr("{br}{br}There is no storehouse left either, so the logs would be stacked {where}.", { where = i.placeWords }) end
        text = text .. tr("{br}{br}You have {list}.", { list = tr("<h>{n} SILVER</> in your treasury", { n = tostring(i.silver or 0) }) }) ..
            tr("{br}{br}Left unanswered for {n} days: nothing is lost, and the reeve will ask again while the settlement has no {good}.", { n = RESCUE_ANSWER_DAYS, good = good })
        if days <= 0 then la = tr("Every household to the woods (+{n} {item})", { n = i.n, item = Good })
        elseif days == 1 then la = tr("Every household to the woods (outdoor work stops for 1 day, then +{n} {item})", { n = i.n, item = Good })
        else la = tr("Every household to the woods (outdoor work stops for {days} days, then +{n} {item})", { days = days, n = i.n, item = Good }) end
        if canPay then
            lb = tr("Buy logs from a passing carter (-{price} Silver, +{n} {item})", { price = i.price, n = i.n, item = Good })
        else
            lb = tr("Buy logs from a passing carter (he asks {price} Silver, more than the treasury holds: nothing happens)", { price = i.price })
        end
    else
        text = text .. tr("{br}{br}Worse, there is no storehouse left either, and a storehouse needs {n} {good} too. The village could cut logs, but there is nowhere to stack them where the builders would look for them.",
                { n = tostring(i.storeCost or 2), good = good }) ..
            (((i.stock or 0) >= (i.storeCost or 2)) and tr(" There is timber enough for a storehouse, though: build one first, and the reeve will ask again.") or "") ..
            tr("{br}{br}(Until a storehouse stands there is nowhere the logs could be brought, so nothing can be done yet. The reeve will not come to you with this again until one does.)") ..
            tr("{br}{br}Left unanswered for {n} days: nothing is lost.", { n = RESCUE_ANSWER_DAYS })
        la = tr("Every household to the woods (nowhere to put the logs: nothing happens)")
        lb = tr("Wait for better counsel (nothing happens)")
    end
    return { id = "rescue", tag = RESCUE_TAG, title = tr("Deadwood"), text = text, la = la, lb = lb, item = i.item, name = i.name, n = i.n,
        price = i.price, canPay = canPay, place = i.place == true, silentWords = tr("nothing is lost; the offer comes again") }
end
-- a stand-in for the words the rescue row carries until one is raised
local RESCUE_STANDIN = { name = "Timber", item = 16, stock = 1, cost = 2, producerName = "logging camp", n = 5, price = 20, silver = 0, place = true, storeCost = 2, days = 2 }

-- ---------------------------------------------------------------- the game's tables
-- An object found once is kept by its path (S.paths[slot], this game run only): StaticFindObject is a hashed lookup,
-- while FindAllOf / FindFirstOf walk every object there is. find() is the old search, used the first time and
-- whenever the path no longer leads to a live object (another save was loaded). Never the object itself: a path only.
-- (A field of HQ and not a local of its own: this file is near Lua's limit of 200 locals.)
function HQ.kept(slot, find)
    S.paths = S.paths or {}
    local p = S.paths[slot]
    if p then
        local ok, o = pcall(StaticFindObject, p)
        if ok and valid(o) then return o end
        S.paths[slot] = nil
    end
    local o = find()
    if valid(o) then pcall(function() S.paths[slot] = o:GetFullName():match("^%S+%s+(.+)$") end) end
    return o
end
local function tableNamed(part)
    return HQ.kept("dt:" .. part, function()
        for _, t in ipairs(FindAllOf("DataTable") or {}) do
            if valid(t) then
                local ok, full = pcall(function() return t:GetFullName() end)
                if ok and full:find(part, 1, true) then return t end
            end
        end
        return nil
    end)
end
local function wordsTables()
    local list = {}
    for _, part in ipairs({ "DT_Translation_Events_Common.DT_Translation_Events_Common", "CDT_CombinedEvents.CDT_CombinedEvents" }) do
        local t = tableNamed(part)
        if t then list[#list + 1] = t end
    end
    return list
end
-- Change one entry that is already in a list (never add one).
local function setEntry(list, index, name)
    local done = false
    list:ForEach(function(i, e) if i == index then e:set(FName(name)); done = true end end)
    return done
end
-- a fixed text in every language ({ [lang] = words }), for a row that should read right whatever the player picks
local function wordsAll(text)
    local D = Bridge.Domesday
    if D and D.tAll then local ok, t = pcall(D.tAll, text, nil, "events"); if ok and type(t) == "table" then return t end end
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
-- the words of one prepared event (or of the outcome note), wherever the game looks for them
local function writeWords(list)
    local n = 0
    for _, tt in ipairs(wordsTables()) do
        local have = {}
        tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 6) == "dd_ev_" then have[k] = true end end)
        for _, w in ipairs(list) do n = n + setWords(tt, have, w[1], w[2]) end
    end
    return n
end
local function eventWords(p)
    return { { p.tag, p.title }, { p.tag .. "_descr", p.text }, { p.tag .. "_a", p.la }, { p.tag .. "_b", p.lb } }
end
local function noteWords(title, text)
    return { { NOTE, title }, { NOTE .. "_descr", text }, { NOTE .. "_ok", wordsAll("So be it") } }
end
-- every event's row in the quest table, and words for all of them (amounts for a settlement of 40 until one is raised)
local function ensureRows()
    local dt = tableNamed("DT_Quests.DT_Quests")
    if not dt then return false, "the quest table is not loaded yet" end
    if #wordsTables() == 0 then return false, "the game's event texts are not loaded yet" end
    local have = {}
    dt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 6) == "dd_ev_" then have[k] = true end end)
    local added = 0
    local fresh = S.rowFormat ~= ROW_FORMAT                      -- rows from an earlier copy of this file are made again
    local tags = {}
    for _, ev in ipairs(DECK) do tags[#tags + 1] = tagOf(ev.id) end
    tags[#tags + 1] = RESCUE_TAG                                 -- the rescue is a two-answer row like the deck's
    tags[#tags + 1] = LEAN_TAG                                   -- and so are the two hunger quests
    tags[#tags + 1] = PARTY_TAG
    tags[#tags + 1] = HQ.SPOILS_TAG                              -- and "Spoils of war" (raised after a battle won)
    tags[#tags + 1] = HQ.CHOICE_TAG                              -- and the card another plugin asks for ("events.choice")
    for _, tag in ipairs(tags) do
        if fresh or not have[tag] then
            dt:AddRow(tag, dt:FindRow(T_CHOICE))                 -- (adding under a name already there replaces that row)
            local row = dt:FindRow(tag)
            row.Name = tag
            row.descr = tag .. "_descr"
            row.hidden = true                                    -- never listed among the player's missions
            setEntry(row.choices, 1, tag .. "_a")
            setEntry(row.choices, 2, tag .. "_b")
            setEntry(row.customAcceptTriggers, 1, "None")        -- (nothing to change in this template: its lists are empty)
            setEntry(row.customRefuseTriggers, 1, "None")
            added = added + 1
        end
    end
    S.rowFormat = ROW_FORMAT
    if not have[NOTE] then
        dt:AddRow(NOTE, dt:FindRow(T_NOTE))
        local row = dt:FindRow(NOTE)
        row.Name = NOTE
        row.descr = NOTE .. "_descr"
        setEntry(row.choices, 1, NOTE .. "_ok")
        added = added + 1
    end
    for _, tag in ipairs(WX) do                                  -- weather news, made like the news row
        if not have[tag] then
            dt:AddRow(tag, dt:FindRow(T_NOTE))
            local row = dt:FindRow(tag)
            row.Name = tag
            row.descr = tag .. "_descr"
            setEntry(row.choices, 1, tag .. "_ok")
            added = added + 1
        end
    end
    -- words: the standing ones only where an event has none yet (a raised event carries amounts of its own)
    local words = 0
    for _, tt in ipairs(wordsTables()) do
        local haveW = {}
        tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 6) == "dd_ev_" then haveW[k] = true end end)
        for _, ev in ipairs(DECK) do
            if not haveW[tagOf(ev.id)] then for _, w in ipairs(eventWords(prepare(ev, 1))) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        end
        if not haveW[RESCUE_TAG] then for _, w in ipairs(eventWords(prepareRescue(RESCUE_STANDIN))) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        if not haveW[LEAN_TAG] then for _, w in ipairs(eventWords(HQ.prepareLean(HQ.LEAN_STANDIN))) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        if not haveW[PARTY_TAG] then for _, w in ipairs(eventWords(HQ.prepareParty(HQ.PARTY_STANDIN))) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        if not haveW[HQ.SPOILS_TAG] then
            -- (guarded on its own: its words are read from the game's rows, and a failure there must not stop the deck)
            local okS, prS = pcall(HQ.prepareSpoils, HQ.SPOILS_STANDIN)
            if okS then for _, w in ipairs(eventWords(prS)) do words = words + setWords(tt, haveW, w[1], w[2]) end
            else S.spoilsError = tostring(prS) end
        end
        -- (the card another plugin asks for carries its asker's words once raised; until then the news row's own)
        if not haveW[HQ.CHOICE_TAG] then
            for _, w in ipairs(eventWords({ tag = HQ.CHOICE_TAG, title = wordsAll("News"), text = wordsAll("Word has come."), la = wordsAll("So be it"), lb = wordsAll("So be it") })) do words = words + setWords(tt, haveW, w[1], w[2]) end
        end
        if not haveW[NOTE] then for _, w in ipairs(noteWords(wordsAll("News"), wordsAll("Word has come."))) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        for _, tag in ipairs(WX) do
            if not haveW[tag] then for _, w in ipairs({ { tag, wordsAll("The weather") }, { tag .. "_descr", wordsAll("Word has come of the weather.") }, { tag .. "_ok", wordsAll("So be it") } }) do words = words + setWords(tt, haveW, w[1], w[2]) end end
        end
        words = words + setWords(tt, haveW, DONE, wordsAll("A matter settled"))        -- the spent name of an answered event
    end
    S.rowsOk = true
    if added > 0 or words > 0 then note("added " .. added .. " events to the game's quest table and " .. words .. " entries to its texts") end
    return true
end

-- ---------------------------------------------------------------- the settlement
local function world()
    -- the pawn, the region and the calendar are kept by path between looks (HQ.kept): three whole-object searches less
    -- on every working tick. Who owns the region and how many live there are still read every time.
    local me = HQ.kept("me", function() return Bridge.playerPawn(true) end)   -- the player's own pawn in the map, or nil (no controller's pawn)
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local region, people = nil, -1
    local function look(r)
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
    -- nine looks in ten: the region kept from the last full look; a full look when it is gone or no longer yours, and
    -- every tenth time (a larger region newly won is then found)
    S.regionLooks = (S.regionLooks or 0) + 1
    if S.regionLooks % 10 ~= 0 and S.paths and S.paths.region then look(HQ.kept("region", function() return nil end)) end
    if not region then
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do look(r) end
        if S.paths then S.paths.region = nil end
        if region then HQ.kept("region", function() return region end) end
    end
    if not region then return nil end
    local tc = HQ.kept("tc", function() return FindFirstOf("TemporalComponent") end)
    if not valid(tc) then return nil end
    return { me = me, meName = meName, region = region, people = people, day = tonumber(tc.daysTotal) or 0, month = tonumber(tc.month) or 1 }
end
local function lordsOf(w)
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
local function silverOf(w) local ok, v = pcall(function() return w.me.silver end); return ok and tonumber(v) or 0 end
local function wealthOf(w) local ok, v = pcall(function() return w.region.regionalWealth end); return ok and tonumber(v) or 0 end
-- does this item belong in a granary (the game's own item table says: storage kind 2) or in a storehouse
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
-- A finished building of the event's own region that stores this kind of thing. (A player with two regions
-- used to get the goods wherever the first store happened to stand, and a store still being built could be picked.)
local function storeFor(w, food)
    local kinds, found = food and GRANARIES or STOREHOUSES, nil
    local okr, regionName = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if not found and valid(b) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName and kinds[tonumber(b.Data.bType) or -1]) then return end
                if b.Data.constructed == false then return end
                if okr then
                    local reg = b.Region
                    if valid(reg) and reg:GetFullName() ~= regionName then return end
                end
                found = b
            end)
        end
    end
    return found
end
-- Where an event stands in the player's lists (seen 2026-11-30): once shown it is in "proposedQuests" and stays
-- there; the first answer (accept) also puts it among "quests"; the second (refuse) does not.
-- Returns shown (it is in either list), accepted (it is among the quests).
local function questState(w, tag)
    local shown, accepted = false, false
    pcall(function()
        local arr = w.me.proposedQuests
        for i = 1, #arr do if arr[i].Name:ToString() == tag then shown = true end end
    end)
    pcall(function()
        local arr = w.me.quests
        for i = 1, #arr do if arr[i].Name:ToString() == tag then shown = true; accepted = true end end
    end)
    return shown, accepted
end
-- The player's answer, heard from the game's own accept and refuse calls (the lists alone cannot tell a
-- refusal from an event still waiting).
function Bridge.eventAnswered(name, which)
    if tostring(name):sub(1, 6) ~= "dd_ev_" then return end
    S.answers = S.answers or {}
    S.answers[tostring(name)] = which
end
local function registerHooks()
    if S.hooked or S.hookError then return end
    local ok, e = pcall(function()
        RegisterHook("/Script/ManorLords.PawnCPP:acceptQuest", function(self, quest)
            pcall(function()                                  -- nothing in a hook may ever throw into the game
                local name = quest:get().Name:ToString()
                if Bridge.eventAnswered then Bridge.eventAnswered(name, "a") end
            end)
        end)
        RegisterHook("/Script/ManorLords.PawnCPP:refuseQuest", function(self, quest)
            pcall(function()
                local name = quest:get().Name:ToString()
                if Bridge.eventAnswered then Bridge.eventAnswered(name, "b") end
            end)
        end)
    end)
    if ok then S.hooked = true else S.hookError = tostring(e) end
end
-- The message itself. The game hangs its "New Objectives" tooltip (with a count of days) on the accepting
-- answer of every message of this kind, even when there is nothing to list (reported by the player,
-- 2026-11-30). On our events that tooltip is cleared and the clock is taken away.
local MSG = "/Game/UI/Elements/MessageFullscreen.MessageFullscreen_C"
local function dress(wd)
    for _, name in ipairs({ "Button_Accept", "Button_Decline", "choiceA", "choiceB", "MD_NaviAutoButton_Accept", "MD_NaviAutoButton_Decline" }) do
        pcall(function() local b = wd[name]; if valid(b) then b:SetToolTipText(FText("")) end end)
    end
    pcall(function() local t = wd.timeLeft_HB; if valid(t) then t:SetVisibility(1) end end)      -- collapsed
end
function Bridge.eventMessageBuilt(wd)
    if not valid(wd) then return end
    local ok, name = pcall(function() return wd.Quest.Name:ToString() end)
    if ok and type(name) == "string" and name:sub(1, 6) == "dd_ev_" then dress(wd) end
end
local function sweepMessages()
    for _, m in ipairs(FindAllOf("MessageFullscreen_C") or {}) do pcall(Bridge.eventMessageBuilt, m) end
end
local function hookMessage()
    if S.msgHooked or S.msgHookError then return end
    local fn = StaticFindObject(MSG .. ":Construct")
    if not valid(fn) then return end                                  -- the class is loaded once the game has shown such a message
    local ok, e = pcall(function()
        RegisterHook(MSG .. ":Construct", function(self)
            pcall(function()                                          -- nothing in a hook may ever throw into the game
                if Bridge.featureOn and not Bridge.featureOn("events") then return end   -- switched off (a game update): hooks stay registered
                if Bridge.eventMessageBuilt then Bridge.eventMessageBuilt(self:get()) end
                -- once more a moment later: the message fills itself in after it is built
                Bridge.after(300, function() if Bridge.eventSweep then Bridge.eventSweep() end end)   -- game thread
            end)
        end)
    end)
    if ok then S.msgHooked = true else S.msgHookError = tostring(e) end
end
Bridge.eventSweep = sweepMessages
-- For the message scrolls (mod_popups): is this the scroll of an event of ours that no longer waits for an answer?
function Bridge.eventScrollStale(name)
    name = tostring(name or "")
    if name:sub(1, 6) ~= "dd_ev_" then return false end
    local ok, stale = pcall(function()
        local L = levelData(Bridge.levelName())
        return not ((L.pending and L.pending.tag == name) or (type(L.wx) == "table" and L.wx.tag == name))
    end)
    return ok and stale == true
end

-- An answered event stays in the game's lists for good, and an accepted one stays "active". Mark it done and
-- give it a spent name, so that it is out of the way and the same event can come again another year.
local function retire(w, tag)
    local n = 0
    for _, list in ipairs({ "quests", "proposedQuests" }) do
        pcall(function()
            local arr = w.me[list]
            for i = 1, #arr do
                local q = arr[i]
                if q.Name:ToString() == tag then
                    if list == "quests" then q.status = 2 end   -- completed
                    q.Name = DONE
                    n = n + 1
                end
            end
        end)
    end
    return n
end

-- ---------------------------------------------------------------- guests at the table (o.eat)
-- What people eat (the companies' list, as EDIBLE further down), and the region's stock of each.
local GUEST_FOOD = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 }
local function stockOf(w, item)
    local ok, n = pcall(function() return tonumber(w.region:getStockOfGood(item, false, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
local function foodInStore(w)
    local t = 0
    for _, i in ipairs(GUEST_FOOD) do t = t + stockOf(w, i) end
    return t
end
-- Guests eat n portions from the stores: the kinds you hold most of first, no more than half the meal from one kind
-- while others remain, and only what is there. region:consumeGood is the companies' proven call (take_goods,
-- 2026-12-01); it says nothing back, so the stock is read before and after. Returns portions eaten.
local function eatFrom(w, n)
    local kinds = {}
    for _, i in ipairs(GUEST_FOOD) do local k = stockOf(w, i); if k > 0 then kinds[#kinds + 1] = { i = i, k = k } end end
    table.sort(kinds, function(x, y) return x.k > y.k end)
    local left, eaten = n, 0
    for pass = 1, 2 do
        for _, f in ipairs(kinds) do
            if left <= 0 then break end
            local want = math.min(left, f.k)
            if pass == 1 and #kinds > 1 then want = math.min(want, math.max(1, math.ceil(n / 2))) end
            if want > 0 then
                local store = storeFor(w, inGranary(f.i))
                if store then
                    local before = stockOf(w, f.i)
                    pcall(function() w.region:consumeGood(f.i, want, store, false, true, false) end)
                    local took = math.max(0, before - stockOf(w, f.i))
                    f.k = f.k - took; left = left - took; eaten = eaten + took
                end
            end
        end
    end
    return eaten
end

-- ---------------------------------------------------------------- guests who stay (o.guests; L.guests)
-- Free family places in your finished homes of the event's region (homeless tents not counted). Reads only, all
-- read live 2026-12-05: isResidentialBuilding, getMaxResidingFamilies, getNumResidingFamilies, isHomelessTent.
local function freeHomes(w)
    local free = 0
    local okr, regionName = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(b) then
            pcall(function()
                if b.ownerPawn:GetFullName() ~= w.meName or b.Data.constructed == false then return end
                if okr and b.Region:GetFullName() ~= regionName then return end
                if not b:isResidentialBuilding() or b:isHomelessTent() then return end
                local m, n = tonumber(b:getMaxResidingFamilies()) or 0, tonumber(b:getNumResidingFamilies()) or 0
                if m > n then free = free + (m - n) end
            end)
        end
    end
    return free
end
-- an answer with guests was chosen: they arrive today (a second party while one stays joins it)
local function startGuests(w, L, day, g, title)
    local cur = L.guests
    if type(cur) == "table" then
        cur.families = cur.families + g.families
        cur.untilDay = math.max(cur.untilDay, day + g.days)
    else
        L.guests = { title = title, families = g.families, startDay = day, untilDay = day + g.days, lastDay = day,
            nights = 0, shortNights = 0, shortFamilyNights = 0, influenceLost = 0, owed = 0, eaten = 0, hungry = 0 }
    end
    S.dirty = true
end
-- once a game day while guests stay: a home each or influence lost, their meals, and their going
local function guestsDaily(w, L, day)
    local g = L.guests
    if type(g) ~= "table" then return end
    local last = tonumber(g.lastDay) or day
    if day <= last then return end
    local n = math.min(day, g.untilDay) - last                       -- game days since the last look (a load may skip some)
    g.lastDay = day
    if n > 0 then
        g.nights = g.nights + n
        local short = math.max(0, g.families - freeHomes(w))
        g.short = short
        if short > 0 then
            g.shortNights = g.shortNights + n
            g.shortFamilyNights = g.shortFamilyNights + short * n
            local loss = short * n * (tonumber(CONFIG.GUEST_INFLUENCE_PER_FAMILY_DAY) or 1)
            local have = tonumber(w.me.influence) or 0
            local now = math.max(0, math.floor(have - loss + 0.5))
            pcall(function() w.me.influence = now end)
            g.influenceLost = g.influenceLost + (have - now)
        end
        g.owed = g.owed + g.families * n * (tonumber(CONFIG.GUEST_FOOD_PER_FAMILY_DAY) or 0.5)
        local whole = math.floor(g.owed)
        if whole >= 1 then
            local eaten = eatFrom(w, whole)
            g.owed = g.owed - whole
            g.eaten = g.eaten + eaten
            g.hungry = g.hungry + (whole - eaten)
        end
        S.dirty = true
    end
    if day >= g.untilDay then
        local roof = g.shortFamilyNights > 0
            and tr("On {s} of those nights there were not homes enough for them all, and it cost you {i} Influence.", { s = g.shortNights, i = g.influenceLost })
            or tr("Every family of them had a roof every night.")
        local food = g.hungry > 0
            and tr("They ate {e} food from your stores, and went without {h} more when the stores ran short.", { e = g.eaten, h = g.hungry })
            or tr("They ate {e} food from your stores.", { e = g.eaten })
        L.notes[#L.notes + 1] = { title = g.title, text = tr("Your guests have gone on their way after {d} days.", { d = g.nights }) .. " " .. roof .. " " .. food }
        logEvent(L, day, tostring(g.title) .. ": the guests left after " .. g.nights .. " days (" .. g.shortNights .. " short of homes, -" .. g.influenceLost .. " Influence, " .. g.eaten .. " food eaten).")
        L.guests = nil
        S.dirty = true
    end
end

-- ---------------------------------------------------------------- consequences
-- o: a rendered answer. Returns what was done, in words.
local function apply(w, o)
    local did = {}
    if o.eat and o.eat > 0 then
        local eaten = eatFrom(w, o.eat)
        did[#did + 1] = eaten > 0 and tr("-{n} food from your stores", { n = eaten }) or tr("nothing in your stores to eat")
    end
    if o.silver and o.silver ~= 0 then
        local n = o.silver
        if n < 0 then n = -math.min(-n, math.max(0, silverOf(w))) end       -- never more than is there
        if n ~= 0 then pcall(function() w.me:changeSilver(n) end); did[#did + 1] = tr("{n} Silver", { n = signed(n) }) end
    end
    if o.wealth and o.wealth ~= 0 then
        local have = wealthOf(w)
        local now = math.max(0, have + o.wealth)
        if now ~= have then pcall(function() w.region.regionalWealth = math.floor(now) end); did[#did + 1] = tr("{n} Regional Wealth", { n = signed(now - have) }) end
    end
    if o.goods then
        for id, n in pairs(o.goods) do
            local item = tonumber(id)
            local store = item and storeFor(w, inGranary(item)) or nil
            if store and n > 0 then
                pcall(function() store:addToInventory({ Type = item, amt = math.floor(n) }) end)
                did[#did + 1] = tr("{n} {item}", { n = "+" .. n, item = itemWords(item) })
            elseif n > 0 then
                -- nowhere to put it: its worth goes to the settlement instead
                local have = wealthOf(w)
                pcall(function() w.region.regionalWealth = math.floor(have + n) end)
                did[#did + 1] = tr("+{n} Regional Wealth (no store for the {item})", { n = n, item = itemWords(item) })
            end
        end
    end
    -- (what really changed is reported: a loss stops at 0)
    if o.influence and o.influence ~= 0 then
        local have = tonumber(w.me.influence) or 0
        local now = math.max(0, math.floor(have + o.influence))
        pcall(function() w.me.influence = now end)
        local got = math.floor(tonumber(w.me.influence) or now) - math.floor(have)
        if got ~= 0 then did[#did + 1] = tr("{n} Influence", { n = signed(got) }) end
    end
    if o.favour and o.favour ~= 0 then
        local have = tonumber(w.me.kingsFavour) or 0
        local now = math.max(0, math.floor(have + o.favour))
        pcall(function() w.me.kingsFavour = now end)
        local got = math.floor(tonumber(w.me.kingsFavour) or now) - math.floor(have)
        if got ~= 0 then did[#did + 1] = tr("{n} King's Favor", { n = signed(got) }) end
    end
    if o.lords and o.lords ~= 0 then
        local n = 0
        for _, lord in ipairs(lordsOf(w)) do pcall(function() w.me:changeRelations(lord, o.lords + 0.0) end); n = n + 1 end
        if n > 0 then did[#did + 1] = n == 1 and tr("{n} friendship with 1 lord", { n = signed(o.lords) }) or tr("{n} friendship with {k} lords", { n = signed(o.lords), k = n }) end
    end
    if o.name and o.name ~= 0 and Bridge.diplomacyGoodName then
        pcall(function() Bridge.diplomacyGoodName(o.name) end)
        did[#did + 1] = tr("{n} to your good name", { n = signed(o.name) })
    end
    if o.retinue and o.retinue ~= 0 and Bridge.retinueGrant then
        -- through the core's own record of the retinue, so that it is kept in full and follows the save
        local ok, n = pcall(Bridge.retinueGrant, o.retinue)
        if ok and (tonumber(n) or 0) > 0 then did[#did + 1] = n == 1 and tr("+{n} experience for 1 retainer", { n = o.retinue }) or tr("+{n} experience for {k} retainers", { n = o.retinue, k = n }) end
    end
    return did
end
-- can the costs of this answer be met?
local function affordable(w, o)
    if o.silver and o.silver < 0 and silverOf(w) < -o.silver then return false end
    if o.wealth and o.wealth < 0 and wealthOf(w) < -o.wealth then return false end
    return true
end

-- ---------------------------------------------------------------- which event, and when
-- cal: the latest calamity (L.calamity), for the events only a calamity brings
local function fits(ev, month, hasRetinue, hasLords, cal, day)
    if ev.months then
        local ok = false
        for _, m in ipairs(ev.months) do if m == month then ok = true end end
        if not ok then return false end
    end
    if ev.needs == "retinue" and not hasRetinue then return false end
    if ev.needs == "lords" and not hasLords then return false end
    if ev.needs == "calamity" then
        if type(cal) ~= "table" or not tonumber(cal.day) or (day or 0) - cal.day > CALAMITY_DAYS or (tonumber(cal.spent) or 0) >= 2 then return false end
        if ev.after then
            local ok = false
            for _, k in ipairs(ev.after) do if k == cal.kind then ok = true end end
            if not ok then return false end
        end
        if ev.dead and (tonumber(cal.dead) or 0) <= 0 then return false end
        if ev.burned and (tonumber(cal.burned) or 0) <= 0 then return false end
        if ev.severe and (tonumber(cal.sev) or 1) < 2 then return false end
    end
    return true
end
local function choose(L, seed, day, month, hasRetinue, hasLords, canPay, cal)
    local pool, after = {}, {}
    for _, ev in ipairs(DECK) do
        local last = tonumber(L.last[ev.id])
        if fits(ev, month, hasRetinue, hasLords, cal, day) and (not last or day - last >= (ev.again or CONFIG.REPEAT_AFTER_DAYS)) and canPay(ev) then
            if ev.needs == "calamity" then after[#after + 1] = ev else
                pool[#pool + 1] = ev
                -- in season now: four tickets, not one (else the year's feasts and customs all but never come up)
                if ev.months then for _ = 1, 3 do pool[#pool + 1] = ev end end
            end
        end
    end
    if #after > 0 then pool = after end            -- the aftermath of a calamity comes first
    if #pool == 0 then return nil end
    return pool[1 + hash(seed) % #pool]
end
local function nextDay(seed, day)
    local span = math.max(0, CONFIG.DAYS_MAX - CONFIG.DAYS_MIN)
    return day + CONFIG.DAYS_MIN + hash(seed .. "next") % (span + 1)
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
    -- an entry left under this name from an earlier time would be taken for the answer to the new one
    local stale = retire(w, tag)
    if stale > 0 then Bridge.log("events: put away " .. stale .. " old entries named " .. tag .. " first") end
    Bridge.log("events: asking the director to raise " .. tag)
    local ok, res = pcall(function() return dir:startQuestFromPreset(FName(tag), w.me, {}, w.region, true, -1) end)
    return ok and res ~= false
end

-- ---------------------------------------------------------------- a way out of a dead end ("Deadwood")
-- Checked once a game day: in the main region (the most populous one, where the events' goods go), a good of
-- RESCUE_GOODS whose maker is not standing finished and whose stock is below what a new maker needs of it. Once that
-- has lasted RESCUE_DEADEND_DAYS, the rescue is raised as soon as no other message waits (no spacing, season, size
-- or repeat rule), and again RESCUE_AGAIN_DAYS after an answer or a lapse while the dead end lasts.
-- Its calls are the proven ones: setSleep/canSleep on a workplace (stewardship's lever, the weather's stand-down, with
-- a registry of its own pauses, L.rescue.work.paused), addToInventory on a storehouse, changeSilver, and the region's
-- getStockOfGood / getPriceOfGood getters (companies). Anything new waits behind the rescue_step command.
local function statsTable()
    local t = nil
    pcall(function() t = StaticFindObject(T_STATS) end)
    if valid(t) then return t end
    return tableNamed("buildingStats.buildingStats")
end
-- how many of this item a building type needs to be built (the game's own row); nil when it cannot be read
local function costIn(btype, item)
    S.rescueCost = S.rescueCost or {}
    local k = btype .. ":" .. item
    if S.rescueCost[k] ~= nil then return S.rescueCost[k] end
    local n = nil
    pcall(function()
        local r = statsTable():FindRow(tostring(btype))
        if not r then return end
        local arr = r.constructionGoods
        local sum = 0
        for i = 1, #arr do local g = arr[i]; if tonumber(g.Type) == item then sum = sum + (tonumber(g.amt) or 0) end end
        n = math.floor(sum)
    end)
    if n then S.rescueCost[k] = n end
    return n
end
local function stockOf(w, item)
    local ok, v = pcall(function() return w.region:getStockOfGood(item, false, false) end)
    if ok and tonumber(v) then return math.floor(tonumber(v)) end
    return nil
end
local function rkey(t, x, y) return t .. "@" .. math.floor(x / 100 + 0.5) .. "," .. math.floor(y / 100 + 0.5) end
-- The player's buildings of the main region as plain values plus the object (for this tick only, never kept).
-- FindAllOf("SMBuildingMaster") hands out only buildings, so their fields may be read. A building whose region
-- cannot be read is counted (as storeFor does), so that a logging camp is never missed.
local function townOf(w)
    local T = { built = {}, stores = {}, granaries = {}, sites = {}, outdoor = {}, byKey = {}, sx = 0, sy = 0, sn = 0, lodges = {} }
    local okr, regionName = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not valid(b) then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == w.meName) then return end
            if okr then local reg = b.Region; if valid(reg) and reg:GetFullName() ~= regionName then return end end
            local t = math.floor(tonumber(b.Data.bType) or -1)
            local e = { obj = b, t = t, built = b.Data.constructed ~= false, asleep = b.sleep == true,
                workers = math.floor(tonumber(b.numActiveWorkerFamilies) or 0) }
            if e.built then
                T.built[t] = (T.built[t] or 0) + 1
                if STOREHOUSES[t] then T.stores[#T.stores + 1] = e end
                if GRANARIES[t] then T.granaries[#T.granaries + 1] = e end
                if t == MANOR then T.manor = e end
                -- where it stands (plain numbers): the village's middle, and the woodmen's lodges, for the walk to the woods
                local okl, loc = pcall(function() return b:K2_GetActorLocation() end)
                if okl and loc then
                    e.x, e.y, e.z = tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0
                    T.sx, T.sy, T.sn = T.sx + e.x, T.sy + e.y, T.sn + 1
                    if RESCUE_LODGES[t] then T.lodges[#T.lodges + 1] = { t = t, x = e.x, y = e.y, z = e.z } end
                end
                if RESCUE_OUTDOOR[t] then
                    local loc = b:K2_GetActorLocation()
                    e.key = rkey(t, loc.X, loc.Y)
                    T.byKey[e.key] = e
                    T.outdoor[#T.outdoor + 1] = e
                end
            else
                T.sites[#T.sites + 1] = e
            end
        end)
    end
    return T
end
-- today's dead ends: { item, name, stock, cost, producerName } (a good whose stock cannot be read is never one)
local function deadEnds(w, T)
    local out = {}
    for _, g in ipairs(RESCUE_GOODS) do
        local standing = false
        for _, t in ipairs(g.producers) do if (T.built[t] or 0) > 0 then standing = true end end
        if not standing then
            local cost = nil
            for _, t in ipairs(g.producers) do local c = costIn(t, g.item); if c and (not cost or c < cost) then cost = c end end
            cost = cost or g.fallbackCost
            local stock = stockOf(w, g.item)
            if cost > 0 and stock and stock < cost then
                out[#out + 1] = { item = g.item, name = g.name, stock = stock, cost = cost, producerName = g.producerName }
            end
        end
    end
    return out
end
-- R.since[item]: the first day of the dead end; R.dead: the one that has lasted long enough (or nil); R.seen: today's first
local function rescueUpdate(R, found, day)
    R.since = type(R.since) == "table" and R.since or {}
    local now = {}
    for _, f in ipairs(found) do
        local k = tostring(f.item)
        now[k] = true
        R.since[k] = tonumber(R.since[k]) or day
    end
    for k in pairs(R.since) do if not now[k] then R.since[k] = nil end end
    R.seen, R.dead = found[1], nil
    for _, f in ipairs(found) do
        if day - R.since[tostring(f.item)] >= RESCUE_DEADEND_DAYS then R.dead = f; break end
    end
    return R.dead
end
local function rescueOf(L)
    L.rescue = type(L.rescue) == "table" and L.rescue or {}
    return L.rescue
end
local function rescueDue(L, day)
    local R = rescueOf(L)
    return CONFIG.RESCUE_ENABLED and type(R.dead) == "table" and R.work == nil and day >= (tonumber(R.next) or 0)
end
local function holds(e, item)
    local n = 0
    pcall(function() local inv = e.obj.Inventory; for i = 1, #inv do if tonumber(inv[i].Type) == item then n = n + (tonumber(inv[i].amt) or 0) end end end)
    return math.floor(n)
end
local function siteFor(T, item)
    local makers = {}
    for _, g in ipairs(RESCUE_GOODS) do if g.item == item then for _, t in ipairs(g.producers) do makers[t] = true end end end
    for _, e in ipairs(T.sites) do if makers[e.t] then return e end end
    for _, e in ipairs(T.sites) do if STOREHOUSES[e.t] then return e end end
    return nil
end
-- Where rescued goods go: a finished storehouse of the main region (one that already holds the good first). With
-- none, the place the lead has proven with rescue_step (CONFIG.RESCUE_FALLBACK); else nil. Returns the building,
-- words for where it is when it is not a storehouse.
local function placeFor(T, item)
    local best, most = nil, -1
    for _, e in ipairs(T.stores) do local n = holds(e, item); if n > most then best, most = e, n end end
    if best then return best, nil end
    local kind = tostring(CONFIG.RESCUE_FALLBACK or "")
    if kind == "granary" and T.granaries[1] then return T.granaries[1], tr("by the granary") end
    if kind == "manor" and T.manor then return T.manor, tr("at the manor") end
    if kind == "site" then
        local e = siteFor(T, item)
        if e then return e, tr("at the building site of the new {what}", { what = tr(RESCUE_NAMES[e.t] or "building") }) end
    end
    return nil
end
-- Put n of the item where placeFor says. Returns true and what it did, or false when there is nowhere.
-- (Counted as given once the call returns, so a store that is slow to show it is never given it twice.)
local function deliver(w, T, item, n, name)
    local e, words = placeFor(T, item)
    if not e then return false end
    local before = holds(e, item)
    local ok = pcall(function() e.obj:addToInventory({ Type = item, amt = math.floor(n) }) end)
    if not ok then return false end
    local after = holds(e, item)
    return true, "+" .. n .. " " .. name .. " " .. (words or ("in the " .. (RESCUE_NAMES[e.t] or "storehouse"))) ..
        (after > before and "" or " (not yet seen in its stock)")
end
-- outdoor work stands down: only awake workplaces with people, only those that may sleep; each is remembered
local function standDown(T, W)
    W.paused = type(W.paused) == "table" and W.paused or {}
    local n = 0
    for _, e in ipairs(T.outdoor) do
        if not e.asleep and e.workers > 0 and W.paused[e.key] == nil then
            local okc, cs = pcall(function() return e.obj:canSleep() end)
            if okc and cs == true and pcall(function() e.obj:setSleep(true) end) then W.paused[e.key] = e.t; n = n + 1 end
        end
    end
    return n
end
-- wake this feature's own pauses (one the player has woken already is left alone; one that is gone is forgotten)
local function wakeOwn(T, W)
    local n = 0
    for key in pairs(type(W.paused) == "table" and W.paused or {}) do
        local e = T.byKey[key]
        if e and e.asleep and pcall(function() e.obj:setSleep(false) end) then n = n + 1 end
        W.paused[key] = nil
    end
    return n
end
-- ---------------------------------------------------------------- the walk to the woods (CONFIG.RESCUE_WALK)
-- What the player sees on "Every household to the woods": up to RESCUE_WALKERS grown-ups (one per household first)
-- walk to a wood near the village, go from tree to tree while outdoor work stands idle, and are sent home (the
-- proven Going Home copy, mod_weather.lua RUN.SHELTER) when the work is over, just before the timber is stacked.
-- Record: W.walk = { session, forest, spots = { {x,y,z} }, people = { { key (the unit's full name), name, fam,
-- spot, sends, at } } }. Only plain values are kept. A walker is acted on only in the same game session
-- (S.walkSession changes whenever the records are put back after a load) and only while full name, given name and
-- household all still match, so a load acts on nobody. Every failure falls back to the plain rescue, silently.
-- New calls (setTask with GoToLocation or Delaying) stay behind rescue_step until the lead has run them with the player.
local Walk = {}
S.walkLoads = S.walkLoads or 0
S.walkSession = S.walkSession or ("run" .. os.time())
local function num(v) return tonumber(v) or 0 end

-- Pure parts (plain numbers, no game calls: events_dry runs them on stand-ins).
function Walk.isTree(m)
    m = tostring(m or ""):lower()
    for _, bad in ipairs({ "shrub", "bush", "fallen", "stump", "baby", "stone", "rock" }) do if m:find(bad, 1, true) then return false end end
    for _, good in ipairs({ "oak", "fir", "pine", "birch", "beech", "spruce", "tree" }) do if m:find(good, 1, true) then return true end end
    return false
end
-- pts = sampled trees { {x, y, z} } (centimetres); (cx, cy) the village's middle. The wood: the sampled tree with the
-- most sampled neighbours within WALK_NEAR_M, WALK_FROM_M..WALK_TO_M from the middle (wider bands when there is none).
-- Its spots: up to 32 trees of that wood, the nearest to the village first, each 2.5 m out of its trunk towards it.
function Walk.pickForest(pts, cx, cy)
    if type(pts) ~= "table" or #pts == 0 then return nil end
    for _, p in ipairs(pts) do p.d = math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2) / 100 end
    local near2 = (WALK_NEAR_M * 100) ^ 2
    for _, band in ipairs({ { WALK_FROM_M, WALK_TO_M }, { 80, 450 }, { 40, 800 } }) do
        local best = nil
        for _, p in ipairs(pts) do
            if p.d >= band[1] and p.d <= band[2] then
                local nb = 0
                for _, q in ipairs(pts) do if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < near2 then nb = nb + 1 end end
                p.nb = nb
                if nb >= 3 and (not best or nb > best.nb or (nb == best.nb and p.d < best.d)) then best = p end
            end
        end
        if best then
            local wood = {}
            for _, q in ipairs(pts) do if (q.x - best.x) ^ 2 + (q.y - best.y) ^ 2 < near2 then wood[#wood + 1] = q end end
            table.sort(wood, function(a, b) return a.d < b.d end)
            local spots = {}
            for i = 1, math.min(32, #wood) do
                local q = wood[i]
                local dx, dy = cx - q.x, cy - q.y
                local len = math.max(1, math.sqrt(dx * dx + dy * dy))
                spots[#spots + 1] = { x = math.floor(q.x + 250 * dx / len), y = math.floor(q.y + 250 * dy / len), z = math.floor(q.z) }
            end
            -- a small wood: a second spot 4 m to the side of each tree, so that walkers do not stand in one another
            local n0 = #spots
            if n0 < 16 then
                for i = 1, n0 do
                    local s = spots[i]
                    local dx, dy = cx - s.x, cy - s.y
                    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
                    spots[#spots + 1] = { x = math.floor(s.x - 400 * dy / len), y = math.floor(s.y + 400 * dx / len), z = s.z }
                end
            end
            return { kind = "woods", x = math.floor(best.x), y = math.floor(best.y), z = math.floor(best.z), d = math.floor(best.d),
                bearing = math.floor(math.deg(math.atan(best.y - cy, best.x - cx))), nb = best.nb, band = band[1] .. "-" .. band[2] .. " m", spots = spots }
        end
    end
    return nil
end
-- no foliage to read: beside the woodmen's lodge nearest the middle, 15 m on the far side from the village
function Walk.lodgeForest(lodges, cx, cy)
    local best, bd = nil, nil
    for _, l in ipairs(lodges or {}) do local d = (l.x - cx) ^ 2 + (l.y - cy) ^ 2; if not bd or d < bd then best, bd = l, d end end
    if not best then return nil end
    local dx, dy = best.x - cx, best.y - cy
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local ox, oy = best.x + 1500 * dx / len, best.y + 1500 * dy / len
    local spots = {}
    for i = 0, 7 do local a = i * math.pi / 4; spots[#spots + 1] = { x = math.floor(ox + 600 * math.cos(a)), y = math.floor(oy + 600 * math.sin(a)), z = math.floor(best.z) } end
    return { kind = "lodge", lodge = RESCUE_NAMES[best.t] or (best.t == 86 and "forester's lodge") or "woodcutter's lodge", x = math.floor(ox), y = math.floor(oy), z = math.floor(best.z),
        d = math.floor(math.sqrt(bd) / 100), bearing = math.floor(math.deg(math.atan(best.y - cy, best.x - cx))), spots = spots }
end
-- cands in order of preference; up to n, one per household first, then the rest
function Walk.pick(cands, n)
    local out, used, fams = {}, {}, {}
    for i, c in ipairs(cands) do if #out < n and not fams[c.fam] then fams[c.fam] = true; used[i] = true; out[#out + 1] = c end end
    for i, c in ipairs(cands) do if #out < n and not used[i] then used[i] = true; out[#out + 1] = c end end
    return out
end
-- the next tree for one who has arrived: as far along the list as there are walkers, so two seldom share a tree
function Walk.nextSpot(spot, walkers, nspots)
    if nspots <= 0 then return 1 end
    local step = math.max(1, walkers) % nspots
    if step == 0 then step = 1 end
    return ((tonumber(spot) or 1) - 1 + step) % nspots + 1
end
local function pathTarget(x, y, z) return { Pos = { X = x, Y = y, Z = z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } } end
-- a task to a point, built like the game's own GoToLocation (and, untested, Delaying) seen live
-- Read from the decompiled game code on 2026-12-13 (knowledge/game/inside-settask.md, untested live), and kept to
-- here: ID is -1 (it is a work-slot number, for field work only); executed and bPaidInAdvance stay false; a task to
-- (0, 0, 0) is ended by the game at once, so none is ever given to a place that reads as zeros (Walk.nowhere). The
-- walks of this plugin set no label on a villager; should one ever be wanted, it must be set AFTER setTask (a
-- setTask over a task the person already has clears taskLabelOverride).
function Walk.pointTask(kind, x, y, z)
    return { Type = kind, TargetLocation = pathTarget(x, y, z), finalLocation = pathTarget(x, y, z), targetEntityLocation = { X = x, Y = y, Z = z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
end
-- no place at all (a position that could not be read comes out as zeros)
function Walk.nowhere(x, y, z) return type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0 and (tonumber(z) or 0) == 0) end

-- Game parts. Every object is looked up afresh and its class checked before a field is read.
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function findPath(p) if type(p) ~= "string" then return nil end local ok, o = pcall(StaticFindObject, p); if ok and valid(o) then return o end return nil end
function Walk.classes() return classOf("/Script/ManorLords.SMUnit"), classOf("/Script/ManorLords.SMBuildingMaster") end
-- the proven going-home copy (mod_weather.lua copyTask): the Going Home task somebody of the same house is on
function Walk.homeCopy(t, BM)
    local function pt(p) return { Pos = { X = p.Pos.X, Y = p.Pos.Y, Z = p.Pos.Z }, floor = math.floor(num(p.floor)), Rotation = { Pitch = p.Rotation.Pitch, Yaw = p.Rotation.Yaw, Roll = p.Rotation.Roll } } end
    local e = t.targetEntityLocation
    local task = { Type = T_HOME, TargetLocation = pt(t.TargetLocation), finalLocation = pt(t.finalLocation), targetEntityLocation = { X = e.X, Y = e.Y, Z = e.Z },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
    if isA(t.targetBuilding, BM) then task.targetBuilding = t.targetBuilding end
    if isA(t.finalBuilding, BM) then task.finalBuilding = t.finalBuilding end
    return task
end
-- read the region's trees (read only: GetInstanceCount / GetInstanceTransform on its foliage, about 12 ms once)
function Walk.sampleTrees(w)
    local ISM = classOf("/Script/Engine.InstancedStaticMeshComponent")
    if not ISM then return {}, "no instanced-mesh class" end
    local comps, total, pts = {}, 0, {}
    local rf = w.region.regionalFoliage
    for i = 1, #rf do
        local c = rf[i]
        if isA(c, ISM) then
            local m = ""
            pcall(function() local sm = c.StaticMesh; if valid(sm) then m = sm:GetFName():ToString() end end)
            if Walk.isTree(m) then
                local okn, n = pcall(function() return c:GetInstanceCount() end)
                n = okn and math.floor(num(n)) or 0
                if n > 0 then comps[#comps + 1] = { c = c, n = n }; total = total + n end
            end
        end
    end
    if total == 0 then return pts, "no trees in the region's foliage", 0, 0 end
    local stride = math.max(1, math.ceil(total / WALK_SAMPLES))
    for _, e in ipairs(comps) do
        for k = 0, e.n - 1, stride do
            local out = {}
            local ok, got = pcall(function() return e.c:GetInstanceTransform(k, out, true) end)
            if ok and got then
                pcall(function() local tr = out.Translation; pts[#pts + 1] = { x = num(tr.X), y = num(tr.Y), z = num(tr.Z) } end)
            end
        end
    end
    return pts, nil, total, stride
end
-- the wood for this village: { kind, x, y, z, d (m), bearing, spots, ... } or nil and why
function Walk.forest(w, T)
    if (T.sn or 0) == 0 then return nil, "no buildings to find the village by" end
    local cx, cy = T.sx / T.sn, T.sy / T.sn
    local t0 = os.clock()
    local ok, pts, why, total, stride = pcall(Walk.sampleTrees, w)
    local F = ok and Walk.pickForest(pts or {}, cx, cy) or nil
    if F then F.trees, F.samples, F.stride = total, #pts, stride
    else
        F = Walk.lodgeForest(T.lodges, cx, cy)
        if not F then return nil, ok and (why or "no wood found near the village") or tostring(pts) end
        F.why = ok and (why or "no woodland near the village") or tostring(pts)
    end
    F.cx, F.cy, F.ms = math.floor(cx), math.floor(cy), math.floor((os.clock() - t0) * 1000)
    return F
end
local function heldElsewhere(key, u)
    -- (a person another feature has marked as taken, e.g. sheltering from a storm, 2026-12-13)
    local tk = Bridge.G.taken
    if type(tk) == "table" and tk[key] ~= nil then return true end
    if type(S.partyHeld) == "table" and S.partyHeld[key] then return true end      -- out with the hunting party (HQ below)
    local ah = Bridge.G.animal_handling
    if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[key] then return true end
    local we = Bridge.G.workshop_expertise
    if type(we) == "table" and type(we.walk) == "table" then
        local ok, uid = pcall(function() return u.UniqueID end)
        if ok and uid ~= nil and we.walk[uid] then return true end
    end
    return false
end
-- one person as plain values (plus the object, for this call only), or nil and why they may not go
function Walk.person(u, UNIT, sickHouse)
    if not isA(u, UNIT) then return nil, "not a person" end
    if u.dead == true then return nil, "dead" end
    local role = math.floor(num(u.currentUnitRole))
    if role ~= 0 and role ~= 1 then return nil, "not a grown-up" end
    local ar = math.floor(num(u.assignedUnitRole))
    if ar == 4 or ar == 5 then return nil, "retainer or soldier" end
    -- a militia man at his everyday work may go (2026-12-06: every man of a 77-person village carried a squad number
    -- with nobody called up; a herds hunting trip by one of them went fine). Called to arms: kept out here and by his role.
    if u.isBeingRallied == true then return nil, "being called to arms" end
    if WALK_BAD_STANCE[math.floor(num(u.locomotionStance))] then return nil, "armed, or with a cart" end
    if #u.Inventory > 0 then return nil, "carrying goods" end
    if sickHouse then return nil, "sick or injured in the household" end
    local tasks = u.Tasks
    local task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0
    local key = pathOf(u)
    if not key then return nil, "no name" end
    if heldElsewhere(key, u) then return nil, "held by another feature" end
    local p = u.realPos
    return { obj = u, key = key, name = tostring(u.DisplayName:ToString()), fam = math.floor(num(u.workerFamilyID)), task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
end
-- who could go now: grown-ups of the main region at no work or at outdoor work, the nearest to the wood first
function Walk.candidates(w, F, UNIT)
    local out = {}
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local sick = false
            pcall(function() local cs = f.ConsumptionStatus; sick = num(cs.sickness) > 0 or num(cs.injured) > 0 end)
            local m = f.familyMembers
            for j = 1, #m do
                local okp, p = pcall(Walk.person, m[j], UNIT, sick)
                if okp and p and WALK_FROM_TASK[p.task] then
                    p.d = F and math.floor(math.sqrt((p.x - F.x) ^ 2 + (p.y - F.y) ^ 2) / 100) or 0
                    p.idle = (p.task == 0 or p.task == 30) and 0 or 1
                    out[#out + 1] = p
                end
            end
        end)
    end
    table.sort(out, function(a, b) if a.idle ~= b.idle then return a.idle < b.idle end return a.d < b.d end)
    return out
end
-- the recorded walker, if still the same person in this session (full name, given name and household all match)
function Walk.now(rec, UNIT, session)
    if rec.gone or session ~= S.walkSession then return nil end
    local u = findPath(rec.key)
    if not isA(u, UNIT) then rec.gone = true; return nil end
    local ok, same = pcall(function() return u.dead ~= true and u.DisplayName:ToString() == rec.name and math.floor(num(u.workerFamilyID)) == rec.fam end)
    if ok and same then return u end
    rec.gone = true
    return nil
end
function Walk.send(u, rec, s)
    rec.sends, rec.at = (tonumber(rec.sends) or 0) + 1, os.time()
    -- (never to a place that reads as (0, 0, 0): counted as an order that failed, so the caps on orders still end it)
    local ok = type(s) == "table" and not Walk.nowhere(s.x, s.y, s.z) and pcall(function() u:setTask(Walk.pointTask(T_GOTO, s.x, s.y, s.z)) end)
    if not ok then rec.failed = (tonumber(rec.failed) or 0) + 1 end
    return ok == true
end
-- On "Every household to the woods": find the wood, choose the walkers, send each to a tree. Returns how many went.
function Walk.start(w, T, W)
    local F, why = Walk.forest(w, T)
    if not F or #F.spots == 0 then W.walk = { off = why or "no wood" }; return 0 end
    local UNIT = Walk.classes()
    if not UNIT then W.walk = { off = "no unit class" }; return 0 end
    local chosen = Walk.pick(Walk.candidates(w, F, UNIT), math.max(0, math.floor(num(CONFIG.RESCUE_WALKERS))))
    local walk = { session = S.walkSession, forest = { kind = F.kind, x = F.x, y = F.y, z = F.z, d = F.d, bearing = F.bearing, lodge = F.lodge },
        spots = F.spots, people = {}, sent = 0 }
    if #chosen > 0 then Bridge.log("events: rescue walk: setTask(GoToLocation) on " .. #chosen .. " villagers, wood " .. F.d .. " m away") end
    for i, c in ipairs(chosen) do
        local rec = { key = c.key, name = c.name, fam = c.fam, spot = ((i - 1) % #F.spots) + 1, sends = 0 }
        if Walk.send(c.obj, rec, F.spots[rec.spot]) then walk.sent = walk.sent + 1 end
        walk.people[#walk.people + 1] = rec
    end
    W.walk = walk
    return walk.sent
end
-- While the work stands idle (each events tick): one who has arrived goes on to another tree (or, with RESCUE_LINGER,
-- first waits there); one the game has taken back to idling elsewhere is sent out again. Capped per person.
function Walk.tick(W)
    local walk = W.walk
    if type(walk) ~= "table" or walk.session ~= S.walkSession or type(walk.people) ~= "table" or type(walk.spots) ~= "table" or #walk.spots == 0 then return end
    local UNIT = Walk.classes()
    if not UNIT then return end
    local now, ns, nw = os.time(), #walk.spots, #walk.people
    for _, rec in ipairs(walk.people) do
        if not rec.gone and (tonumber(rec.sends) or 0) < WALK_SENDS and now - (tonumber(rec.at) or 0) >= WALK_GAP_S then
            local u = Walk.now(rec, UNIT, walk.session)
            if u then
                local ok, task, x, y, z, free = pcall(function()
                    local ts = u.Tasks
                    local p = u.realPos
                    return #ts > 0 and math.floor(num(ts[1].Type)) or 0, num(p.X), num(p.Y), num(p.Z),
                        #u.Inventory == 0 and not WALK_BAD_STANCE[math.floor(num(u.locomotionStance))]
                end)
                if ok and free and task ~= T_GOTO and WALK_FROM_TASK[task] and not WALK_LEAVE_TASK[task] then
                    rec.spot = ((tonumber(rec.spot) or 1) - 1) % ns + 1
                    local s = walk.spots[rec.spot]
                    local dist = math.sqrt((x - s.x) ^ 2 + (y - s.y) ^ 2) / 100
                    if dist <= WALK_ARRIVED_M then
                        rec.arrived = (tonumber(rec.arrived) or 0) + 1
                        if CONFIG.RESCUE_LINGER and rec.lingerSpot ~= rec.spot then
                            rec.lingerSpot, rec.sends, rec.at = rec.spot, (tonumber(rec.sends) or 0) + 1, now
                            if not Walk.nowhere(x, y, z) then pcall(function() u:setTask(Walk.pointTask(T_DELAY, x, y, z)) end) end
                        else
                            rec.spot = Walk.nextSpot(rec.spot, nw, ns)
                            Walk.send(u, rec, walk.spots[rec.spot])
                        end
                    elseif task ~= T_DELAY then
                        rec.resent = (tonumber(rec.resent) or 0) + 1
                        Walk.send(u, rec, s)
                    end
                end
            end
        end
    end
end
-- When the work is over: send the walkers home with the proven copy of a housemate's Going Home task. Tried each
-- events tick for WALK_HOME_S seconds (a housemate must be on the way home at that moment). True when finished.
function Walk.home(w, H)
    if type(H) ~= "table" or H.session ~= S.walkSession or os.time() > (tonumber(H.untilT) or 0) or type(H.people) ~= "table" then return true end
    local UNIT, BM = Walk.classes()
    if not (UNIT and BM) then return true end
    local byHome, left = {}, 0
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local m = wf[i].familyMembers
            for j = 1, #m do
                local u = m[j]
                if isA(u, UNIT) then
                    local ts = u.Tasks
                    if #ts > 0 and math.floor(num(ts[1].Type)) == T_HOME then
                        local t = ts[1]
                        local hb = t.targetBuilding
                        if isA(hb, BM) then local k = pathOf(hb); if k then byHome[k] = t end end
                    end
                end
            end
        end)
    end
    for _, rec in ipairs(H.people) do
        if not rec.gone and not rec.homed then
            local u = Walk.now(rec, UNIT, H.session)
            if u then
                local okt, task = pcall(function() local ts = u.Tasks; return #ts > 0 and math.floor(num(ts[1].Type)) or 0 end)
                if not okt then rec.homed = "unread"
                elseif task == T_HOME then rec.homed = "on the way"
                elseif task == T_GOTO or task == T_DELAY or task == 0 or task == 30 then
                    local home = u.Home
                    local t = isA(home, BM) and byHome[pathOf(home) or ""] or nil
                    if t then
                        local okc, task2 = pcall(Walk.homeCopy, t, BM)
                        local tp = okc and task2.TargetLocation.Pos or nil
                        if tp and not Walk.nowhere(tp.X, tp.Y, tp.Z) and pcall(function() u:setTask(task2) end) then rec.homed = "sent"; H.sent = (tonumber(H.sent) or 0) + 1 else left = left + 1 end
                    else left = left + 1 end
                else rec.homed = "back at work" end
            end
        end
    end
    return left == 0
end
function Walk.words(W, R)
    local bits = {}
    local walk = type(W) == "table" and W.walk or nil
    if type(walk) == "table" then
        if walk.off then bits[#bits + 1] = "nobody walked: " .. tostring(walk.off)
        elseif type(walk.people) == "table" then
            local here, gone = 0, 0
            for _, r in ipairs(walk.people) do if r.gone then gone = gone + 1 elseif (tonumber(r.arrived) or 0) > 0 then here = here + 1 end end
            bits[#bits + 1] = (walk.sent or 0) .. " sent to the " .. (walk.forest and walk.forest.kind == "lodge" and ("woods by the " .. tostring(walk.forest.lodge)) or "woods") ..
                (walk.forest and (" " .. tostring(walk.forest.d) .. " m away") or "") .. ", " .. here .. " have reached them" .. (gone > 0 and (", " .. gone .. " no longer found") or "") ..
                (walk.session ~= S.walkSession and " (from before a load: left alone)" or "")
        end
    end
    local H = type(R) == "table" and R.homeward or nil
    if type(H) == "table" then bits[#bits + 1] = "walkers sent home: " .. tostring(H.sent or 0) .. " of " .. (type(H.people) == "table" and #H.people or 0) end
    return table.concat(bits, "; ")
end

local function rescueRaise(w, L, day)
    local R = rescueOf(L)
    local f = R.dead
    local T = townOf(w)
    local place, placeWords = placeFor(T, f.item)
    -- with nowhere to put the logs both answers do nothing: said once (the text says so), then quiet until a place stands
    if not place and R.toldNoPlace then R.next = day + 1; return end
    local n = rescueAmount(f.cost)
    local each = nil
    pcall(function() each = tonumber(w.region:getPriceOfGood(f.item)) end)
    if not each or each <= 0 then each = tonumber(CONFIG.RESCUE_PRICE_EACH) or 4 end
    local price = math.max(1, math.floor(each * n + 0.5))
    local pr = prepareRescue({ name = f.name, item = f.item, stock = f.stock, cost = f.cost, producerName = f.producerName, n = n, price = price,
        silver = silverOf(w), place = place ~= nil, placeWords = placeWords, storeCost = costIn(RESCUE_STORE_TYPE, f.item) or 2, days = CONFIG.RESCUE_WORK_DAYS })
    local words = eventWords(pr)
    pcall(writeWords, words)
    if S.answers then S.answers[pr.tag] = nil end
    if raise(w, pr.tag) then
        pr.kind, pr.day, pr.words = "rescue", day, words
        L.pending = pr
        R.offers = (R.offers or 0) + 1
        R.toldNoPlace = (place == nil) or nil
        R.last = "offered on day " .. day .. (place and (" (" .. n .. " " .. f.name:lower() .. "; the carter asks " .. price .. " silver" .. (pr.canPay and "" or ", more than you have") .. ")")
            or " (no storehouse: nothing it can do yet)")
        S.raised = (S.raised or 0) + 1
    else
        R.next = day + 1
        logEvent(L, day, "the director would not raise " .. pr.title)
    end
    S.dirty = true
end
local function rescueAnswer(w, L, p, first, day)
    local R = rescueOf(L)
    R.next = day + RESCUE_AGAIN_DAYS
    local label = first and p.la or p.lb
    if not p.place then
        R.last = "day " .. day .. ": answered, but with no storehouse nothing could be done"
        logEvent(L, day, p.title .. ": you chose \"" .. label .. "\". There is no storehouse for the timber; nothing happened.")
    elseif first then
        local W = { item = p.item, name = p.name, n = p.n, kind = "gather", due = day + math.max(0, math.floor(tonumber(CONFIG.RESCUE_WORK_DAYS) or 0)), paused = {} }
        local T = townOf(w)
        local n = standDown(T, W)
        -- the walk to the woods (off until proven): any failure leaves the plain rescue as it was
        local walked = 0
        if CONFIG.RESCUE_WALK and W.due > day then
            local okw, sent = pcall(Walk.start, w, T, W)
            if okw then walked = tonumber(sent) or 0 else W.walk = { off = "error: " .. tostring(sent) } end
        end
        R.work = W
        R.walkSummary = nil
        R.last = "day " .. day .. ": every household to the woods until day " .. W.due
        logEvent(L, day, p.title .. ": you chose \"" .. label .. "\". " .. n .. (n == 1 and " outdoor workplace stands" or " outdoor workplaces stand") .. " idle until day " .. W.due ..
            (walked > 0 and (", and " .. walked .. (walked == 1 and " villager sets" or " villagers set") .. " out for the woods") or "") .. ".")
    elseif not p.canPay then
        R.last = "day " .. day .. ": the carter could not be paid"
        logEvent(L, day, p.title .. ": you chose \"" .. label .. "\". The treasury could not pay; nothing happened.")
    elseif silverOf(w) < (p.price or 0) then
        R.last = "day " .. day .. ": the carter could no longer be paid"
        L.notes[#L.notes + 1] = { title = p.title, text = tr("When it came to paying, the treasury no longer held the {n} silver the carter asked. He drove on with his logs.", { n = p.price }) }
        logEvent(L, day, p.title .. ": you chose \"" .. label .. "\", but could no longer pay for it. Nothing happened.")
    else
        pcall(function() w.me:changeSilver(-p.price) end)
        R.work = { item = p.item, name = p.name, n = p.n, kind = "bought", due = day, paused = {} }
        R.last = "day " .. day .. ": bought " .. p.n .. " " .. tostring(p.name):lower() .. " for " .. p.price .. " silver"
        logEvent(L, day, p.title .. ": you chose \"" .. label .. "\": -" .. p.price .. " Silver.")
    end
    S.dirty = true
end
local function rescueLapsed(L, day, p)
    local R = rescueOf(L)
    R.next = day + RESCUE_AGAIN_DAYS
    R.last = "day " .. day .. ": left unanswered, offered again from day " .. R.next .. " if still stuck"
    logEvent(L, day, tostring(p.title) .. ": no answer was given. Nothing is lost; the offer comes again while the dead end lasts.")
end
-- Every tick: finish work that is due (wake the workplaces, bring in the goods); once a game day: look for a dead end.
local function rescueTick(w, L, day)
    local R = rescueOf(L)
    local W = R.work
    -- the walk to the woods: tree to tree while the work stands idle; when it is over, home before the timber comes
    if type(W) == "table" and W.kind == "gather" and type(W.walk) == "table" and not W.walk.off and not W.walk.homeStarted then
        if day < (tonumber(W.due) or day) and CONFIG.RESCUE_ENABLED then
            if CONFIG.RESCUE_WALK then local okw, ew = pcall(Walk.tick, W); if not okw then W.walk.err = tostring(ew) end end
        else
            W.walk.homeStarted = true
            R.homeward = { session = W.walk.session, untilT = os.time() + WALK_HOME_S, people = W.walk.people, sent = 0 }
            R.walkSummary = Walk.words(W, nil)
        end
        S.dirty = true
    end
    if type(R.homeward) == "table" then
        local okh, fin = pcall(Walk.home, w, R.homeward)
        if not okh or fin then
            R.walkSummary = tostring(R.walkSummary or "walked") .. "; sent home " .. tostring(R.homeward.sent or 0) .. (okh and "" or (" (stopped: " .. tostring(fin) .. ")"))
            R.homeward = nil
        end
        S.dirty = true
    end
    if type(W) == "table" and (day >= (tonumber(W.due) or day) or not CONFIG.RESCUE_ENABLED) and day >= (tonumber(W.retry) or 0) then
        local T = townOf(w)
        local woke = wakeOwn(T, W)
        local ok, did = deliver(w, T, tonumber(W.item) or 16, tonumber(W.n) or 5, tostring(W.name or "Timber"))
        if ok then
            R.work = nil
            R.last = "day " .. day .. ": " .. did
            logEvent(L, day, "Deadwood: " .. did .. (woke > 0 and ("; " .. woke .. (woke == 1 and " workplace is" or " workplaces are") .. " back at work") or "") .. ".")
            if W.kind == "gather" then
                L.notes[#L.notes + 1] = { title = tr("Deadwood"), text = tr("The village is back from the woods, scratched, weary and pleased with itself. They dragged in every fallen trunk they could find and hacked down what they could not find lying, and there are {n} logs of timber stacked and ready: enough to raise a logging camp, and a little over. Work has started again everywhere.",
                    { n = W.n }) }
            end
        else
            W.retry = day + 1
            if not W.waiting then
                W.waiting = true
                logEvent(L, day, "Deadwood: the " .. tostring(W.name or "timber"):lower() .. " is ready, but there is no storehouse to put it in. It will be brought in as soon as one stands.")
            end
        end
        S.dirty = true
    end
    if not CONFIG.RESCUE_ENABLED or R.day == day then return end
    R.day = day
    local had = type(R.since) == "table" and next(R.since) ~= nil
    -- deadEnds' own rule from the stock alone, before the walk through every building (townOf): with enough of every
    -- good in store there is no dead end today. A stock that cannot be read takes the long way, as before.
    local short = false
    for _, g in ipairs(RESCUE_GOODS) do
        local cost = nil
        for _, t in ipairs(g.producers) do local c = costIn(t, g.item); if c and (not cost or c < cost) then cost = c end end
        local stock = stockOf(w, g.item)
        if not stock or stock < (cost or g.fallbackCost) then short = true end
    end
    if not short then
        rescueUpdate(R, {}, day)
        R.toldNoPlace = nil
        if had then S.dirty = true end
        return
    end
    local T = townOf(w)
    local found = deadEnds(w, T)
    rescueUpdate(R, found, day)
    if #found == 0 then R.toldNoPlace = nil end
    R.store = #T.stores > 0
    if had or #found > 0 then S.dirty = true end
end
-- With the feature switched off: wake this feature's own pauses (nothing else is done)
local function rescueRelease()
    local L = levelData(Bridge.levelName())
    local W = type(L.rescue) == "table" and L.rescue.work or nil
    if type(W) ~= "table" or type(W.paused) ~= "table" or next(W.paused) == nil then return end
    local w = world()
    if not w then return end
    wakeOwn(townOf(w), W)
    S.dirty = true
    save()
end
local function rescueWords(L, day)
    if not CONFIG.RESCUE_ENABLED then return "switched off" end
    local R = type(L.rescue) == "table" and L.rescue or nil
    if not R or not R.day then return "not looked yet (once a game day)" end
    local bits = {}
    local f = R.dead or R.seen
    if f then
        local since = type(R.since) == "table" and tonumber(R.since[tostring(f.item)]) or day
        bits[#bits + 1] = "DEAD END: " .. f.stock .. " " .. tostring(f.name):lower() .. " in stock, a " .. f.producerName .. " needs " .. f.cost ..
            ", and there is no " .. f.producerName .. " (since day " .. since .. ")" .. (R.dead and "" or ("; offered once it has lasted " .. RESCUE_DEADEND_DAYS .. " days"))
        if R.store == false then bits[#bits + 1] = "no storehouse either" .. ((tostring(CONFIG.RESCUE_FALLBACK or "") ~= "") and (": logs go to " .. CONFIG.RESCUE_FALLBACK) or ": the rescue cannot deliver yet") end
    else
        bits[#bits + 1] = "no dead end"
    end
    local W = R.work
    if type(W) == "table" then
        if W.waiting then bits[#bits + 1] = W.n .. " " .. tostring(W.name):lower() .. " waiting for a storehouse"
        elseif W.kind == "gather" then bits[#bits + 1] = "every household in the woods until day " .. tostring(W.due) .. ", then " .. W.n .. " " .. tostring(W.name):lower()
        else bits[#bits + 1] = W.n .. " bought " .. tostring(W.name):lower() .. " on its way" end
    elseif R.dead and tonumber(R.next) and day < R.next then
        bits[#bits + 1] = "offered again in " .. (R.next - day) .. " days"
    end
    local ww = Walk.words(W, R)
    if ww ~= "" then bits[#bits + 1] = ww end
    if R.walkSummary and type(W) ~= "table" then bits[#bits + 1] = "the walk to the woods: " .. tostring(R.walkSummary) end
    if R.last then bits[#bits + 1] = "last: " .. R.last end
    if (R.offers or 0) > 0 then bits[#bits + 1] = "offered " .. R.offers .. (R.offers == 1 and " time" or " times") .. " in all" end
    return table.concat(bits, "; ")
end
-- for a sandbox test of the walk with stand-in objects (a stand-in Bridge and stand-in game calls; never the real game)
Walk.test = { answer = rescueAnswer, tick = rescueTick, words = rescueWords, config = CONFIG, state = S }
Bridge.eventsWalk = Walk

-- ---------------------------------------------------------------- news of the weather
-- For the weather feature: a message of news (an omen, a storm breaking, its toll), shown with the news row's path
-- but in a lane of its own, so that it never waits behind an event that waits for an answer, nor holds one up.
-- One weather message is up at a time: an urgent one replaces an unread one at once, any other after three days.
-- Returns true when it will be shown, and a reason when not.
function Bridge.eventsTell(title, text, urgent)
    if not CONFIG.ENABLED then return false, "village events are switched off" end
    local ok, err = pcall(function()
        local L = levelData(Bridge.levelName())
        L.wxq = type(L.wxq) == "table" and L.wxq or {}
        local n = { title = tostring(title or tr("The weather")), text = tostring(text or ""), urgent = urgent == true }
        if n.urgent then table.insert(L.wxq, 1, n) else L.wxq[#L.wxq + 1] = n end
        while #L.wxq > 6 do table.remove(L.wxq) end
        S.dirty = true
    end)
    if not ok then return false, tostring(err) end
    if not (CONFIG.RAISE and CONFIG.BUILD_ROWS) then return false, "kept, but village events are not shown (\"Add the events\" or \"Events happen\" is off)" end
    return true
end
-- For another plugin (the Tales): a choice of its own on the village events' card ("events.choice"; its parts are
-- HQ.choice..., further down, where the whole of it is told).
--   req = { id = who asks, key = which card, title, text, a = the first button's words, b = the second's (none: a card
--           of news with one button, a its words or the news row's own), follows = true (it continues the matter the
--           player has just answered: shown as soon as nothing waits; otherwise it waits for the deck's next turn and
--           takes it), days = left unanswered this long it is put away }
--   { id, key, cancel = true } takes it back.
-- Returns true, "queued" | true, "shown" (it is the message that waits now, and the game has it on the player's
-- screen) | false, why. Asked again with the same id and key it changes nothing and tells how it stands. One card per
-- asker at a time.
-- Nothing in the game is touched from here: the request is written down, and the tick does the rest.
function Bridge.eventsChoice(req)
    if type(req) ~= "table" or req.id == nil or req.key == nil then return false, "no id or key" end
    local ok, yes, state = pcall(HQ.choiceAsk, req)
    if not ok then return false, tostring(yes) end
    return yes, state
end
HQ.choice = Bridge.eventsChoice      -- the real answer, for start() to provide
-- For the weather feature: a calamity has struck. info: { kind, what, day, sev, dead, deadNames, burned }. The
-- events only a calamity brings may come for CALAMITY_DAYS, and the next event comes within a few days.
function Bridge.eventsCalamity(info)
    if type(info) ~= "table" then return false end
    return pcall(function()
        local L = levelData(Bridge.levelName())
        local day = tonumber(info.day) or 0
        L.calamity = { kind = tostring(info.kind or ""), what = tostring(info.what or "the storm"), day = day, sev = tonumber(info.sev) or 1,
            dead = tonumber(info.dead) or 0, deadNames = info.deadNames and tostring(info.deadNames) or nil, burned = tonumber(info.burned) or 0, spent = 0 }
        local soon = day + 3 + hash(tostring(info.kind) .. day) % 6
        if not L.next or L.next > soon then L.next = soon end
        S.dirty = true
    end)
end
-- on the platform: listen for the weather's calamity on the bus (the weather no longer calls this directly)
if Bridge.Domesday and Bridge.Domesday.on then
    Bridge.Domesday.on("weather.calamity", "events", function(info) Bridge.eventsCalamity(info) end)
end
local function weatherLane(w, L, day)
    L.wxq = type(L.wxq) == "table" and L.wxq or {}
    local p = L.wx
    if type(p) == "table" then
        local shown, accepted = questState(w, p.tag)
        local heard = S.answers and S.answers[p.tag] or nil
        if shown then p.seen = true end
        local age, nextUp = day - (p.day or day), L.wxq[1]
        local done = accepted or heard
        if not p.seen and age >= 2 then done = true; logEvent(L, day, "weather news could not be shown (" .. tostring(p.title) .. ")")
        elseif not done and (age > NOTE_DAYS or (nextUp and (nextUp.urgent or age >= 3))) then done = true end   -- unread: newer news replaces it
        if done then
            retire(w, p.tag)
            if S.answers then S.answers[p.tag] = nil end
            L.wx = nil
            S.dirty = true
        end
    end
    if L.wx == nil and #L.wxq > 0 then
        local n = table.remove(L.wxq, 1)
        L.wxRow = ((tonumber(L.wxRow) or 0) % #WX) + 1
        local tag = WX[L.wxRow]
        local words = { { tag, n.title }, { tag .. "_descr", n.text }, { tag .. "_ok", wordsAll("So be it") } }
        pcall(writeWords, words)
        if S.answers then S.answers[tag] = nil end
        if raise(w, tag) then L.wx = { tag = tag, day = day, title = n.title, words = words } else logEvent(L, day, "the director would not raise weather news: " .. n.title) end
        S.dirty = true
    end
    if L.wx then hookMessage(); pcall(sweepMessages) end          -- the game's tooltip taken off this message too
end

-- ---------------------------------------------------------------- hunger quests: "Lean times" and "The hunting party"
-- The user's design (2026-12-05; research\hunger_quests.md) for FIRST-YEAR FOOD: two choice events, popups by the
-- user's own wish (an exception to "no new popups"), kept rare. Both are raised, answered and settled exactly like the
-- deck's events: one message at a time, the director's raise, the accept/refuse hooks, retire. Their state is in this
-- feature's records per map (L.hq, L.party in events.lua, which the core copies with every save and puts back on a
-- load). Game calls: reads (stocks, buildings, people, the region's trees); stewardship's services (whose only write
-- is its proven setSleep on a workplace); unit:setTask(GoToLocation) built as Deadwood builds it (Walk.send), with the
-- Z of a tree of the region's foliage or of a building; addToInventory through apply(). Nothing else.
-- The game's message has two answers (the first accepts, the second refuses), so each quest has two:
--   Lean times: "Hunt anyway until spring" (a starving village) or "Hunt a little harder" (a village short of food),
--               against "Keep the herd safe".
--   The hunting party: "Send N hunters" (N fitted to the need) against "Not now"; with PARTY_SIZE_BUTTONS a large
--               party against a small one (leaving it unanswered is "not now").
local API = nil                      -- the plugin's api (start() sets it): services, the calendar, the log
local EDIBLE = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 }  -- the companies' list
local SMALL_GAME, HIDES, HUNTING_CAMP = 330, 3, 14
local MONTH_NAMES = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local MONTH_START = { 1, 32, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335 }      -- day of the year each month begins (a 365-day year)
local SEASON_NAMES = { [0] = "winter", [1] = "spring", [2] = "summer", [3] = "autumn" }
local SEASON_GAME = { [0] = 0.4, [1] = 0.8, [2] = 1.0, [3] = 1.3 }
local HQ_DIRS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
local LEAN_ANSWER_DAYS, PARTY_ANSWER_DAYS = 10, 8   -- left unanswered this long: nothing changes / nobody goes
local PARTY_FREE = { [0] = true, [30] = true, [19] = true }    -- not busy: no task, waiting, the game's own delaying
local PK = {
    ARRIVE_M = 12,        -- this close to a tree of the wood: there (then on to the next tree, as in Deadwood)
    TOOK = 2.5,           -- the game gave them other work within this many times the nearness: arrived
    RESEND_S = 15,        -- real seconds between two orders to someone the game has given other work
    STUCK_S = 60,         -- real seconds without coming 3 m nearer on our own walk: sent again
    MAX_STUCK = 4,        -- sent again this often for standing still: given up
    HOME_NEAR_M = 15,     -- this close to the camp (or granary) on the way home: back
    HOME_PULLS = 2,       -- on the way home, called away more often than this: let go (the catch still comes in)
    CAMP_SIDE_CM = 1200,  -- the walk home ends this far from the camp's middle, on the wood's side
    WOOD_EVERY_DAYS = 30, -- the far wood is looked for again after this many game days
}

local function hqAsk(name, ...) if API and API.ask then return API.ask(name, ...) end return nil end
local function hqPeek(L) return type(L.hq) == "table" and L.hq or {} end
function HQ.rec(L) L.hq = type(L.hq) == "table" and L.hq or {}; return L.hq end

-- How fed the village is (the companies' rule, the same reads): "starving" (food in store for less than half its
-- people), "short" (less than FOOD_SHORT_PER_HEAD a head) or "fed". Read at most once a game day.
function HQ.hunger(w)
    if not (w and w.region) then return "fed", 0 end
    local c = S.hungerCache
    if c and c.day == w.day and c.key == w.meName then return c.level, c.food end
    local food = 0
    for _, i in ipairs(EDIBLE) do
        local ok, n = pcall(function() return tonumber(w.region:getStockOfGood(i, false, false)) end)
        if ok and n and n > 0 then food = food + n end
    end
    food = math.floor(food)
    local people = math.max(1, tonumber(w.people) or 1)
    local level = "fed"
    if food < people * 0.5 then level = "starving"
    elseif food < people * (tonumber(CONFIG.FOOD_SHORT_PER_HEAD) or 2) then level = "short" end
    S.hungerCache = { day = w.day, key = w.meName, level = level, food = food }
    return level, food
end

-- the calendar: day of the year, season (0 winter .. 3 autumn), year
function HQ.cal(w)
    local cal = nil
    pcall(function() if API and API.view then cal = API.view.calendar() end end)
    local month = math.floor(tonumber(w and w.month) or 1)
    if month < 1 or month > 12 then month = 1 end
    local c = { month = month, doy = MONTH_START[month], year = 0 }
    if type(cal) == "table" then
        c.doy = math.floor(tonumber(cal.day) or c.doy)
        c.year = math.floor(tonumber(cal.year) or 0)
        c.season = tonumber(cal.season)
    end
    if c.doy < 1 or c.doy > 366 then c.doy = MONTH_START[month] end
    c.season = c.season or ((month == 12 or month <= 2) and 0 or (month <= 5 and 1 or (month <= 8 and 2 or 3)))
    return c
end
-- words for the date some days after a day of the year: "early May", "mid May", "late May"
function HQ.dateIn(doy, days)
    local d = ((math.floor(doy) - 1 + math.floor(days)) % 365) + 1
    local m = 1
    for i = 1, 12 do if d >= MONTH_START[i] then m = i end end
    local into = d - MONTH_START[m]
    local month = tr(MONTH_NAMES[m])
    if into < 10 then return tr("early {month}", { month = month }) elseif into < 20 then return tr("mid {month}", { month = month }) end
    return tr("late {month}", { month = month })
end
-- the first year, before the first harvest: from the game's start (daysTotal 0) until the first September that is at
-- least 60 days away from the start (a village founded in August has no harvest of its own that year)
function HQ.beforeFirstHarvest(daysTotal, doy)
    if daysTotal >= 430 then return false end
    local startDoy = ((doy - 1 - daysTotal) % 365) + 1
    local toSep = (MONTH_START[9] - startDoy) % 365
    if toSep < 60 then toSep = toSep + 365 end
    return daysTotal < toSep
end
function HQ.compass(fx, fy, tx, ty)      -- as the editor's map shows it (top = -Y); the herds plugin's guess, not yet confirmed in play
    local ang = math.deg(math.atan(tx - fx, -(ty - fy)))
    return HQ_DIRS[(math.floor((ang + 22.5) / 45) % 8) + 1]
end

-- ---------------------------------------- Lean times
-- How deep: a starving village is offered "Hunt anyway" (LEAN_PCT_STARVING, herds down to LEAN_HARD_MIN animals), a
-- village merely short "Hunt a little harder" (LEAN_PCT_SHORT, the usual hard minimum). Until spring (1 March), at most
-- LEAN_MAX_DAYS; with spring under 15 days away, a month.
function HQ.leanPlan(level, doy)
    local deep = level == "starving"
    local pct = math.floor(tonumber(deep and CONFIG.LEAN_PCT_STARVING or CONFIG.LEAN_PCT_SHORT) or 40)
    local maxDays = math.max(10, math.floor(tonumber(CONFIG.LEAN_MAX_DAYS) or 90))
    local days, untilSpring = (MONTH_START[3] - doy) % 365, true
    if days > maxDays then days, untilSpring = maxDays, false end
    if days < 15 then days, untilSpring = math.min(30, maxDays), false end
    return { deep = deep, pct = pct, hardMin = deep and math.max(1, math.floor(tonumber(CONFIG.LEAN_HARD_MIN) or 4)) or nil, days = days, untilSpring = untilSpring }
end
-- the rested workplaces that lean times would wake (stewardship.rested with pct gives wouldWake)
function HQ.wakeable(rested)
    local out = {}
    for _, r in ipairs(type(rested) == "table" and rested or {}) do if r.wouldWake then out[#out + 1] = r end end
    return out
end
-- The message, from plain values: i = { level, food, people, rested = { { kind, hunter, region, stock, max, resumeAt,
-- leanFloor } }, plan = HQ.leanPlan(...) }
function HQ.prepareLean(i)
    local plan = i.plan or {}
    local herds, ponds, idle, deeper = 0, 0, {}, {}
    for _, r in ipairs(i.rested or {}) do
        if r.hunter then herds = herds + 1 else ponds = ponds + 1 end
        local a = { kind = tr(tostring(r.kind)), region = tostring(r.region), stock = tostring(r.stock), max = tostring(r.max),
            resumeAt = r.resumeAt and tostring(r.resumeAt) or tr("more"), floor = tostring(r.leanFloor or "?") }
        idle[#idle + 1] = r.hunter and tr("the {kind} in {region} ({stock} of {max} hares, idle until there are {resumeAt})", a)
            or tr("the {kind} in {region} ({stock} of {max} fish, idle until there are {resumeAt})", a)
        if #(i.rested) > 1 then
            deeper[#deeper + 1] = r.hunter and tr("down to {floor} of {max} hares in {region}", a) or tr("down to {floor} of {max} fish in {region}", a)
        else
            deeper[#deeper + 1] = r.hunter and tr("down to {floor} of {max} hares", a) or tr("down to {floor} of {max} fish", a)
        end
    end
    local who = herds > 0 and (ponds > 0 and tr("hunters and fishers") or tr("hunters")) or tr("fishers")
    local what = herds > 0 and (ponds > 0 and tr("the game and the fish") or tr("the herd")) or tr("the pond")
    local span = plan.untilSpring and tr("until spring") or tr("for {n} days", { n = tostring(plan.days) })
    local text = tr("The reeve has come to you cap in hand. The {who} sit idle by your own rule, to spare {what}, while the children go hungry.", { who = who, what = what }) ..
        (#idle > 0 and tr("{br}{br}Idle now: {list}.", { list = table.concat(idle, "; ") }) or "") ..
        tr("{br}{br}\"Let them out,\" he says, \"and we eat. The game will come back, or it will not.\"") ..
        tr("{br}{br}The stores hold <h>{food} FOOD</> for {people} people.", { food = tostring(i.food or 0), people = tostring(i.people or 0) }) ..
        tr("{br}{br}Whatever you choose, the usual rule comes back {span}, or as soon as there is food enough.", { span = span }) ..
        tr("{br}{br}Left unanswered for {n} days: {what} stays safe and nothing changes.", { n = LEAN_ANSWER_DAYS, what = what })
    local la
    if plan.deep then
        la = tr("Hunt anyway {span} ({list}. A risk: a herd hunted to nothing is gone for good)", { span = span, list = table.concat(deeper, ", ") })
    else
        la = tr("Hunt a little harder {span} ({list}. The game regrows slower, and a herd hunted to nothing is gone for good)", { span = span, list = table.concat(deeper, ", ") })
    end
    local lb = tr("Keep {what} safe (the {who} stay idle; nothing changes)", { what = what, who = who })
    return { id = "lean", tag = LEAN_TAG, title = tr("Lean times"), text = text, la = la, lb = lb, pct = plan.pct, hardMin = plan.hardMin, days = plan.days,
        untilSpring = plan.untilSpring == true, deep = plan.deep == true, silentWords = tr("{what} stays safe; nothing changes", { what = what }) }
end
HQ.LEAN_STANDIN = { level = "short", food = 30, people = 40, plan = { deep = false, pct = 40, days = 60, untilSpring = true },
    rested = { { kind = "hunting camp", hunter = true, region = "your region", stock = 12, max = 18, resumeAt = 13, leanFloor = 8 } } }

-- Every check of one quest, in words ("yes: ..." / "no: ..."). full = false: stop at the first "no" (the daily look);
-- full = true: every check (the dry command). Returns ok, why (list), info.
local function checker(full)
    local why, ok = {}, true
    local function need(cond, yes, no)
        why[#why + 1] = cond and ("yes: " .. yes) or ("no: " .. no)
        if not cond then ok = false end
        return cond or full
    end
    return why, function() return ok end, need
end
local function sharedChecks(L, day, need)
    local H = hqPeek(L)
    if not need(not L.pending, "no message of the village events waits for an answer", "a message waits for an answer: " .. tostring(L.pending and L.pending.title)) then return false end
    local calm, gap = tonumber(H.calm), math.floor(tonumber(CONFIG.QUEST_GAP_DAYS) or 5)
    if not need(not calm or day - calm >= gap, "the last message was settled " .. (calm and ((day - calm) .. " days ago") or "long ago"),
        "the last message was settled " .. tostring(calm and (day - calm)) .. " days ago (a hunger quest waits " .. gap .. ")") then return false end
    return true
end
function HQ.leanCheck(w, L, day, full)
    local why, okNow, need = checker(full)
    local info = {}
    local H = hqPeek(L)
    if not need(CONFIG.LEAN_ENABLED, "switched on", "switched off (LEAN_ENABLED)") then return false, why, info end
    local every = math.floor(tonumber(CONFIG.LEAN_EVERY_DAYS) or 90)
    if not need(not tonumber(H.leanOffered) or day - H.leanOffered >= every, "not asked in the last " .. every .. " days",
        "asked on day " .. tostring(H.leanOffered) .. ", again from day " .. tostring((tonumber(H.leanOffered) or 0) + every)) then return false, why, info end
    if not sharedChecks(L, day, need) then return false, why, info end
    local level, food = HQ.hunger(w)
    info.level, info.food = level, food
    if not need(level ~= "fed", "the village is " .. level .. " of food (" .. food .. " for " .. w.people .. " people)",
        "the village is fed (" .. food .. " food for " .. w.people .. " people; short below " .. (tonumber(CONFIG.FOOD_SHORT_PER_HEAD) or 2) .. " a head)") then return false, why, info end
    local st = hqAsk("stewardship.leanState")
    if not need(type(st) == "table" and st.known, "stewardship answers", "stewardship is not running, or has not looked at the town yet") then return false, why, info end
    if not need(not (type(st) == "table" and st.active), "no lean times in force",
        "lean times are in force until day " .. tostring(type(st) == "table" and st.untilDay)) then return false, why, info end
    local plan = HQ.leanPlan(level, HQ.cal(w).doy)
    info.plan = plan
    local rested = hqAsk("stewardship.rested", { pct = plan.pct, hardMin = plan.hardMin })
    local wake = HQ.wakeable(rested)
    info.rested, info.wake = type(rested) == "table" and rested or {}, wake
    need(#wake > 0, #wake .. " rested camp(s) or hut(s) would go back to work at " .. plan.pct .. "%",
        (type(rested) == "table" and #rested > 0) and ("stewardship rests " .. #rested .. " workplace(s), but even at " .. plan.pct .. "% none would wake (the stock is too low)")
            or "stewardship rests no hunting camp or fishing hut")
    return okNow(), why, info
end

-- ---------------------------------------- The hunting party
-- luck: one roll per party (15% bad, 70% fair, 15% good), the same roll for the same day and map
function HQ.luck(seed)
    local u = unit(seed)
    if u < 0.15 then return 0.3, "bad" elseif u >= 0.85 then return 1.35, "good" end
    return 0.75 + (u - 0.15) * (0.4 / 0.7), "fair"
end
-- Fair maps: stewardship's start richness (0 poor .. 1 rich: the home region's herds and ponds) and what it does to
-- the party. Not known (stewardship off, or not read yet): as a fair start, 0.5.
function HQ.richness()
    local r = hqAsk("stewardship.richness")
    if type(r) == "table" and r.known and tonumber(r.score) then return math.max(0, math.min(1, tonumber(r.score))), r end
    return 0.5, r
end
function HQ.fair(score)
    if not CONFIG.PARTY_FAIR_MAPS then return { catch = 1, every = 1, sooner = 1, firstYear = true } end
    local s = math.max(0, math.min(1, tonumber(score) or 0.5))
    return { catch = math.max(0.1, 1 + (tonumber(CONFIG.PARTY_POOR_BONUS) or 0) * (1 - s) - (tonumber(CONFIG.PARTY_RICH_CUT) or 0) * s),
        every = 0.5 + 0.5 * s,                                        -- a poor start: offered twice as often
        sooner = 1 + (tonumber(CONFIG.PARTY_POOR_SOONER) or 0) * (1 - s),   -- and counted short of food sooner
        firstYear = s < (tonumber(CONFIG.PARTY_RICH_FROM) or 0.67) }        -- a rich start: the first year alone is no reason
end
function HQ.partyYield(n, days, season, early, luck, fairCatch)
    local g = (tonumber(n) or 0) * (tonumber(days) or 0) * (tonumber(CONFIG.PARTY_GAME_PER_HUNTER_DAY) or 1.5) * (SEASON_GAME[season] or 1) * (early and 1.25 or 1) * (luck or 1) * (fairCatch or 1)
    local h = (tonumber(n) or 0) * (tonumber(CONFIG.PARTY_HIDES_EACH) or 0) * (luck or 1)
    return math.max(0, math.floor(g + 0.5)), math.max(0, math.floor(h + 0.5))
end
-- The far wood: of the sampled trees of the home region's own foliage (so inside the region) that stand PARTY_WOOD_MIN_M
-- to PARTY_WOOD_MAX_M from the village's middle and have at least 4 sampled neighbours within WALK_NEAR_M (a real wood),
-- the farthest. Its spots: up to 24 of its trees, nearest to the village first, each 2.5 m out of its trunk towards
-- the village (the tree's own Z: ground). Plain numbers only; the dry run calls it on stand-ins.
function HQ.farWood(pts, cx, cy, minM, maxM)
    if type(pts) ~= "table" or #pts == 0 then return nil end
    for _, p in ipairs(pts) do p.d = math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2) / 100 end
    local near2 = (WALK_NEAR_M * 100) ^ 2
    local best = nil
    for _, p in ipairs(pts) do
        if p.d >= minM and p.d <= maxM then
            if p.nb == nil then                                      -- counted once per reading of the trees (woodFor tries several bands)
                local nb = 0
                for _, q in ipairs(pts) do if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < near2 then nb = nb + 1 end end
                p.nb = nb
            end
            if p.nb >= 4 and (not best or p.d > best.d) then best = p end
        end
    end
    if not best then return nil end
    local wood = {}
    for _, q in ipairs(pts) do if (q.x - best.x) ^ 2 + (q.y - best.y) ^ 2 < near2 then wood[#wood + 1] = q end end
    table.sort(wood, function(a, b) return a.d < b.d end)
    local spots = {}
    for i = 1, math.min(24, #wood) do
        local q = wood[i]
        local dx, dy = cx - q.x, cy - q.y
        local len = math.max(1, math.sqrt(dx * dx + dy * dy))
        spots[#spots + 1] = { x = math.floor(q.x + 250 * dx / len), y = math.floor(q.y + 250 * dy / len), z = math.floor(q.z) }
    end
    local n0 = #spots
    if n0 < 12 then      -- a small wood: a second spot 4 m to the side of each tree
        for i = 1, n0 do
            local s = spots[i]
            local dx, dy = cx - s.x, cy - s.y
            local len = math.max(1, math.sqrt(dx * dx + dy * dy))
            spots[#spots + 1] = { x = math.floor(s.x - 400 * dy / len), y = math.floor(s.y + 400 * dx / len), z = s.z }
        end
    end
    return { kind = "far woods", x = math.floor(best.x), y = math.floor(best.y), z = math.floor(best.z), d = math.floor(best.d), nb = best.nb,
        dir = HQ.compass(cx, cy, best.x, best.y), spots = spots }
end
-- walking pace: metres (straight line) a villager covers in one game day. Measured live 2026-12-05: about 1.9 m/s and
-- about 40 s a game day at speed 1 (the pace is in game time, so the game speed does not change it): about 76 m, less
-- along paths. A party learns it from its own walkers (H.walkMPerDay, kept with the save) and uses that from then on.
function HQ.walkPace(L)
    local H = L and hqPeek(L) or {}
    local learned = tonumber(H.walkMPerDay)
    if learned and learned > 0 then return learned, "learned from earlier parties" end
    return math.max(10, tonumber(CONFIG.PARTY_WALK_M_PER_DAY) or 65), "the setting PARTY_WALK_M_PER_DAY (not measured yet)"
end
function HQ.walkDaysFor(m, pace) return math.max(1, math.ceil((tonumber(m) or 0) / math.max(10, tonumber(pace) or 65))) end
-- how far a wood may lie for a party that stays `days` at the wood: the walk out takes at most PARTY_WALK_SHARE of them
function HQ.woodReach(days, pace)
    local cap = tonumber(CONFIG.PARTY_WOOD_MAX_M) or 500
    local want = clamp(pace * math.max(1, (tonumber(days) or 4) * (tonumber(CONFIG.PARTY_WALK_SHARE) or 0.5)), 60, cap)
    return want, math.min(tonumber(CONFIG.PARTY_WOOD_MIN_M) or 250, want * 0.6), cap
end
-- the wood for this village (kept for PK.WOOD_EVERY_DAYS; reading the trees costs about 12 ms): the farthest wood within
-- a day's-walk budget (HQ.woodReach), else the nearest beyond it (wider bands up to PARTY_WOOD_MAX_M), else Deadwood's
-- nearer wood, else nil and why. days: the days at the wood; pace: metres a game day (HQ.walkPace).
function HQ.woodFor(w, T, days, pace)
    pace = tonumber(pace) or HQ.walkPace()
    local want, lo, cap = HQ.woodReach(days or tonumber(CONFIG.PARTY_SMALL_DAYS) or 4, pace)
    local key = tostring(Bridge.levelName()) .. "|" .. tostring(w.meName) .. "|" .. math.floor(want / 20)
    local c = S.partyWood
    if type(c) == "table" and c.key == key then
        local age = math.abs(w.day - (tonumber(c.day) or -1e9))
        if c.F and age < PK.WOOD_EVERY_DAYS then return c.F end
        if c.miss and age < 5 then return nil, c.miss end          -- none found lately: not read again every day
    end
    if (T.sn or 0) == 0 then return nil, "no buildings to find the village by" end
    local cx, cy = T.sx / T.sn, T.sy / T.sn
    local ok, pts, why = pcall(Walk.sampleTrees, w)
    if not ok then return nil, "the trees could not be read: " .. tostring(pts) end
    local F = HQ.farWood(pts or {}, cx, cy, lo, want)
    if not F then                                                    -- none in the budget: the nearest farther out, step by step
        for _, f in ipairs({ 1.5, 2, 3, 5, 8 }) do
            local mx = math.min(cap, want * f)
            F = HQ.farWood(pts or {}, cx, cy, 0, mx)
            if F or mx >= cap then break end
        end
    end
    if not F then
        F = Walk.pickForest(pts or {}, cx, cy)
        if F then F.kind, F.near, F.dir = "woods", true, HQ.compass(cx, cy, F.x, F.y) end
    end
    if not F then
        local miss = why or "no wood in your home region"
        S.partyWood = { key = key, day = w.day, miss = miss }
        return nil, miss
    end
    F.cx, F.cy = math.floor(cx), math.floor(cy)
    F.walkDays, F.pace = HQ.walkDaysFor(F.d, pace), math.floor(pace + 0.5)
    if not F.near and F.d < lo then F.kind = "woods" end              -- not far: no "far woods"
    S.partyWood = { key = key, day = w.day, F = F }
    return F
end
function HQ.woodWords(F)
    if type(F) ~= "table" then return tr("the woods") end
    -- (no metres: "420 m, about 6 days' walk" reads as a mistake; the days' walk says how far)
    return tr("the {kind} {dir} of the village", { kind = tr(tostring(F.kind or "woods")), dir = tr(tostring(F.dir or "away")) }) ..
        (F.walkDays and (F.walkDays == 1 and tr(" (about 1 day's walk)") or tr(" (about {n} days' walk)", { n = F.walkDays })) or "")
end
-- where the walk home ends: by the hunting camp nearest the wood (12 m out on the wood's side), else by a granary
function HQ.homePoint(T, F)
    local best, bd, what = nil, nil, "hunting camp"
    for _, e in ipairs(T.outdoor or {}) do
        if e.t == HUNTING_CAMP and e.x then
            local dd = F and ((e.x - F.x) ^ 2 + (e.y - F.y) ^ 2) or 0
            if not bd or dd < bd then best, bd = e, dd end
        end
    end
    if not best then
        what = "granary"
        for _, e in ipairs(T.granaries or {}) do if e.x then best = e; break end end
    end
    if not best then return nil end
    local tx, ty = F and F.x or best.x, F and F.y or best.y
    local len = math.max(1, math.sqrt((tx - best.x) ^ 2 + (ty - best.y) ^ 2))
    local side = len > 1 and PK.CAMP_SIDE_CM or 0
    return { x = math.floor(best.x + (tx - best.x) * side / len), y = math.floor(best.y + (ty - best.y) * side / len), z = math.floor(best.z or 0), what = what }
end
-- grown-ups of the home region who are not busy (no task, waiting, delaying), the hunting camp's families first, then
-- the nearest to the wood. Walk.person's rules: never children, retainers, soldiers, the sick, the armed, carriers, or
-- anyone another feature holds.
function HQ.candidates(w, F, UNIT, BM)
    local out = {}
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local sick = false
            pcall(function() local cs = f.ConsumptionStatus; sick = num(cs.sickness) > 0 or num(cs.injured) > 0 end)
            local hunter = false
            pcall(function() local a = f.assignedTo; hunter = isA(a, BM) and math.floor(num(a.Data.bType)) == HUNTING_CAMP end)
            local m = f.familyMembers
            for j = 1, #m do
                local okp, p = pcall(Walk.person, m[j], UNIT, sick)
                if okp and p and PARTY_FREE[p.task] then
                    p.hunter = hunter and 0 or 1
                    p.d = F and math.floor(math.sqrt((p.x - F.x) ^ 2 + (p.y - F.y) ^ 2) / 100) or 0
                    out[#out + 1] = p
                end
            end
        end)
    end
    table.sort(out, function(a, b) if a.hunter ~= b.hunter then return a.hunter < b.hunter end return a.d < b.d end)
    return out
end
-- the two sizes, and which the single "send" answer uses: large when starving or when hands are many
function HQ.sizes(level, free, season, early, fairCatch)
    local small = { n = math.max(1, math.floor(tonumber(CONFIG.PARTY_SMALL) or 2)), days = math.max(1, math.floor(tonumber(CONFIG.PARTY_SMALL_DAYS) or 4)) }
    local large = { n = math.max(small.n, math.floor(tonumber(CONFIG.PARTY_LARGE) or 5)), days = math.max(1, math.floor(tonumber(CONFIG.PARTY_LARGE_DAYS) or 6)) }
    small.game, small.hides = HQ.partyYield(small.n, small.days, season, early, 1, fairCatch)
    large.game, large.hides = HQ.partyYield(large.n, large.days, season, early, 1, fairCatch)
    local pick = (level == "starving" or (tonumber(free) or 0) >= large.n + 2) and large or small
    return small, large, pick
end
-- The message, from plain values: i = { level, food, people, firstYear, season, doy, wood = { kind, d, dir }, small,
-- large, pick, buttons (PARTY_SIZE_BUTTONS) }
function HQ.prepareParty(i)
    local function label(o, verb)
        -- with no granary (Small Game) or storehouse (Hides) the catch is paid as Regional Wealth, one per piece
        local game = i.noGranary and tr("{n} Regional Wealth for the Small Game (no granary)", { n = o.game }) or tr("{game} Small Game", { game = o.game })
        local catch = game
        if o.hides > 0 then
            local hides = i.noStorehouse and tr("{n} Regional Wealth for the Hides (no storehouse)", { n = o.hides }) or tr("{hides} Hides", { hides = o.hides })
            catch = tr("{a} and {b}", { a = game, b = hides })
        end
        local walk = math.max(0, math.floor(tonumber(i.walk) or 0))
        local args = { verb = verb, n = o.n, walk = walk, days = o.days, date = HQ.dateIn(i.doy or 1, o.days + 2 * walk), catch = catch }
        if walk == 1 then      -- (a text of its own: "1 days' walk" is wrong, and other languages want their own singular)
            return tr("{verb} {n} hunters (about 1 day's walk each way and {days} days at the wood, back around {date}; about {catch}, less with bad luck)", args)
        end
        return tr("{verb} {n} hunters (about {walk} days' walk each way and {days} days at the wood, back around {date}; about {catch}, less with bad luck)", args)
    end
    local woods = HQ.woodWords(i.wood)
    local text = tr("The men of the hunting camp say the near woods are hunted bare, but there is game in {woods}. A party could go out for some days, sleep rough, and come home with what they can carry.", { woods = woods }) ..
        (i.firstYear and tr("{br}{br}It is the village's first year, and the first harvest is still to come.") or "") ..
        tr("{br}{br}The stores hold <h>{food} FOOD</> for {people} people.", { food = tostring(i.food or 0), people = tostring(i.people or 0) }) ..
        tr(" The hunt is best in autumn and poor in winter (now: {season}).", { season = SEASON_NAMES[i.season] and tr(SEASON_NAMES[i.season]) or "?" }) ..
        tr("{br}{br}While they are away their work at home goes undone, and each hunter's workplace makes less for it.")
    local la, lb, a, b, silent
    if i.buttons then
        a, b = i.large, i.small
        la, lb = label(i.large, tr("A large party:")), label(i.small, tr("A small party:"))
        silent = tr("nobody goes")
    else
        a, b = i.pick, nil
        la, lb = label(i.pick, tr("Send")), tr("Not now (nobody goes)")
        silent = tr("nobody goes")
    end
    text = text .. tr("{br}{br}Left unanswered for {n} days: {what}.", { n = PARTY_ANSWER_DAYS, what = silent })
    return { id = "party", tag = PARTY_TAG, title = tr("The hunting party"), text = text, la = la, lb = lb,
        a = { n = a.n, days = a.days }, b = b and { n = b.n, days = b.days } or nil, silentWords = silent }
end
HQ.PARTY_STANDIN = { level = "short", food = 30, people = 40, firstYear = true, season = 1, doy = 100, buttons = false, walk = 7,
    wood = { kind = "far woods", d = 420, dir = "north-east" },
    small = { n = 2, days = 4, game = 10, hides = 1 }, large = { n = 5, days = 6, game = 36, hides = 3 }, pick = { n = 5, days = 6, game = 36, hides = 3 } }

function HQ.partyCheck(w, L, day, full)
    local why, okNow, need = checker(full)
    local info = {}
    local H = hqPeek(L)
    if not need(CONFIG.PARTY_ENABLED, "switched on", "switched off (PARTY_ENABLED)") then return false, why, info end
    if not need(type(L.party) ~= "table", "no party is out", "a party is out (since day " .. tostring(type(L.party) == "table" and L.party.startDay) .. ")") then return false, why, info end
    -- fair maps: how poor the start is changes how often, how soon and how much
    local score, R = HQ.richness()
    local fair = HQ.fair(score)
    info.score, info.fair = score, fair
    info.richness = (type(R) == "table" and R.known) and (tostring(R.level) .. " start, score " .. tostring(R.score) .. " (" .. tostring(R.herds) .. " herds, " .. tostring(R.hares) ..
        " hares when full; " .. tostring(R.fish) .. " fish when full)") or "start richness not known (stewardship not running or not read yet): taken as fair, 0.5"
    local every = math.floor((tonumber(CONFIG.PARTY_EVERY_DAYS) or 60) * fair.every + 0.5)
    if not need(not tonumber(H.partyOffered) or day - H.partyOffered >= every, "not offered in the last " .. every .. " days",
        "offered on day " .. tostring(H.partyOffered) .. ", again from day " .. tostring((tonumber(H.partyOffered) or 0) + every)) then return false, why, info end
    if not sharedChecks(L, day, need) then return false, why, info end
    local level, food = HQ.hunger(w)
    local cal = HQ.cal(w)
    local first = HQ.beforeFirstHarvest(w.day, cal.doy) and fair.firstYear
    -- a poor start counts as short of food sooner (for the party only)
    local shortLine = math.floor(w.people * (tonumber(CONFIG.FOOD_SHORT_PER_HEAD) or 2) * fair.sooner + 0.5)
    if level == "fed" and food < shortLine then level = "short" end
    info.level, info.food, info.cal, info.firstYear = level, food, cal, first
    if not need(level ~= "fed" or first, level ~= "fed" and ("the village is " .. level .. " of food (" .. food .. " for " .. w.people .. " people; short for the party below " .. shortLine .. ")") or "the first year, before the first harvest",
        "the village is fed (" .. food .. " food for " .. w.people .. " people; short for the party below " .. shortLine .. ") and " ..
        (HQ.beforeFirstHarvest(w.day, cal.doy) and "on a rich start the first year alone is no reason" or "past its first harvest")) then return false, why, info end
    if not need(cal.season ~= 0 or level == "starving", "not winter" .. (cal.season == 0 and " (but starving)" or ""), "it is winter: a party goes out then only from a starving village") then return false, why, info end
    local cap = math.floor(tonumber(CONFIG.PARTY_UNTIL_PEOPLE) or 0)
    if not need(cap <= 0 or w.people < cap or level == "starving", "a settlement of " .. w.people .. " people", "the settlement has " .. w.people .. " people (no party from " .. cap .. ", unless starving)") then return false, why, info end
    -- the costlier looks last: the wood (the region's trees) and who could go
    local T = townOf(w)
    local F, fwhy = HQ.woodFor(w, T, tonumber(CONFIG.PARTY_SMALL_DAYS) or 4, HQ.walkPace(L))
    info.wood = F
    if not need(F ~= nil, "a wood: " .. HQ.woodWords(F) .. ((F and F.near) and " (no far wood: a nearer one)" or ""), "no wood found: " .. tostring(fwhy)) then return false, why, info end
    local UNIT, BM = Walk.classes()
    local c = (F and UNIT) and HQ.candidates(w, F, UNIT, BM) or {}
    info.free = #c
    info.names = {}
    for k = 1, math.min(8, #c) do info.names[k] = c[k].name .. (c[k].hunter == 0 and " (hunting camp)" or "") .. ", " .. c[k].d .. " m from the wood" end
    need(#c > 0 or not CONFIG.PARTY_WALK, #c .. " grown-ups free to go now", "nobody is free to go just now")
    return okNow(), why, info
end
function HQ.partyInputs(w, info)
    local cal = info.cal or HQ.cal(w)
    local early = w.people < (tonumber(CONFIG.PARTY_EARLY_PEOPLE) or 60)
    local small, large, pick = HQ.sizes(info.level, info.free, cal.season, early, info.fair and info.fair.catch or HQ.fair(HQ.richness()).catch)
    local F = info.wood
    -- the walk each way (the return date counts both), and whether the catch has stores to go to (apply() pays it as
    -- Regional Wealth when not: the button says so)
    local walk = F and HQ.walkDaysFor(F.d, info.pace or HQ.walkPace(info.L)) or 0
    local noGranary, noStorehouse = false, false
    pcall(function() noGranary = storeFor(w, inGranary(SMALL_GAME)) == nil; noStorehouse = storeFor(w, inGranary(HIDES)) == nil end)
    return { level = info.level, food = info.food, people = w.people, firstYear = info.firstYear, season = cal.season, doy = cal.doy,
        wood = F and { kind = F.kind, d = F.d, dir = F.dir } or nil, small = small, large = large, pick = pick, buttons = CONFIG.PARTY_SIZE_BUTTONS == true,
        walk = walk, noGranary = noGranary, noStorehouse = noStorehouse }
end

-- ---------------------------------------- raising and answering (the deck's way)
function HQ.raiseQuest(w, L, day, pr, kind)
    local H = HQ.rec(L)
    local words = eventWords(pr)
    pcall(writeWords, words)
    if S.answers then S.answers[pr.tag] = nil end
    S.dirty = true
    if raise(w, pr.tag) then
        pr.kind, pr.day, pr.words = kind, day, words
        L.pending = pr
        if kind == "lean" then H.leanOffered = day else H.partyOffered = day end
        if not L.next or L.next < day + 10 then L.next = day + 10 end      -- the deck waits a little after a hunger quest
        S.raised = (S.raised or 0) + 1
        return true
    end
    logEvent(L, day, "the director would not raise " .. pr.title)
    return false
end
function HQ.raiseLean(w, L, day, info)
    local pr = HQ.prepareLean({ level = info.level, food = info.food, people = w.people, rested = info.wake, plan = info.plan })
    return HQ.raiseQuest(w, L, day, pr, "lean")
end
function HQ.raiseParty(w, L, day, info)
    info.L = info.L or L
    return HQ.raiseQuest(w, L, day, HQ.prepareParty(HQ.partyInputs(w, info)), "party")
end
-- once a game day, while nothing waits: is a hunger quest due? (true when one was raised)
function HQ.tryRaise(w, L, day)
    local H = HQ.rec(L)
    if H.checked == day then return false end
    H.checked = day
    local okL, _, infoL = HQ.leanCheck(w, L, day, false)
    if okL then return HQ.raiseLean(w, L, day, infoL) end
    local okP, _, infoP = HQ.partyCheck(w, L, day, false)
    if okP then return HQ.raiseParty(w, L, day, infoP) end
    return false
end
function HQ.leanAnswer(w, L, p, first, day)
    local H = HQ.rec(L)
    if not first then
        H.leanLast = "day " .. day .. ": kept them safe"
        logEvent(L, day, p.title .. ": you chose \"" .. tostring(p.lb) .. "\". Nothing changed.")
        return
    end
    local res = hqAsk("stewardship.leanFloor", { pct = p.pct, hardMin = p.hardMin, untilDay = day + math.max(1, math.floor(tonumber(p.days) or 30)), by = "events",
        why = p.deep and "hunt anyway" or "hunt a little harder" })
    if type(res) ~= "table" or not res.ok then
        H.leanLast = "day " .. day .. ": chosen, but stewardship could not be told"
        logEvent(L, day, p.title .. ": you chose \"" .. tostring(p.la) .. "\", but stewardship could not be told (" ..
            tostring(type(res) == "table" and res.error or "it is not running") .. "). Nothing changed.")
        -- the player believes the hunters were let out: say plainly that they were not (in the news, not a popup)
        L.notes[#L.notes + 1] = { title = p.title, text = tr("Your word could not be carried out: the hunters' limit was not changed, and they hunt as before.") }
        return
    end
    H.leanBy, H.fedSince = "events", nil
    local woke = math.floor(tonumber(res.woke) or 0)
    H.leanLast = "day " .. day .. ": " .. (p.deep and "hunt anyway" or "a little harder") .. ", " .. tostring(p.pct) .. "% until day " .. tostring(res.untilDay)
    logEvent(L, day, p.title .. ": you chose \"" .. (p.deep and "Hunt anyway" or "Hunt a little harder") .. "\": the floor is " .. tostring(p.pct) .. "% until day " ..
        tostring(res.untilDay) .. " or until food is no longer short" ..
        (woke > 0 and ("; " .. woke .. (woke == 1 and " workplace is" or " workplaces are") .. " back at work") or "; nothing could go back to work yet") .. ".")
end
-- once a game day while lean times set by these events are in force: food enough on two looks in a row ends them
function HQ.leanDaily(w, L, day)
    local H = hqPeek(L)
    if H.leanBy ~= "events" or H.leanLooked == day then return end
    H = HQ.rec(L)
    H.leanLooked = day
    local st = hqAsk("stewardship.leanState")
    if type(st) ~= "table" or not st.known then return end
    if not st.active or st.by ~= "events" then H.leanBy, H.fedSince = nil, nil; S.dirty = true; return end   -- over on its own day, or replaced
    if HQ.hunger(w) ~= "fed" then H.fedSince = nil; return end
    if not tonumber(H.fedSince) then H.fedSince = day; S.dirty = true; return end
    if day - H.fedSince < 1 then return end
    local res = hqAsk("stewardship.leanFloor", { off = true, why = "food is no longer short" })
    if type(res) == "table" and res.ok then
        H.leanBy, H.fedSince = nil, nil
        H.leanLast = "day " .. day .. ": over, food is no longer short"
        logEvent(L, day, "Lean times are over: there is food enough again, and the usual floor is back.")
    end
end

-- ---------------------------------------- the party on its way (every events tick)
-- L.party = { n, days, startDay, dueDay, homeDay, game, hides, luck, season, session, phase ("out" | "home"), mode
-- ("walk" | "simple"), why, wood = { x, y, z, d, dir, kind }, spots = { {x,y,z} }, home = { x, y, z, what }, given,
-- people = { { key (this session only), name, fam, session, spot, state ("out" | "home"), sends, at, pulled, stuck,
-- arrived, best, progD, progT, gone, free } }, test, noGoods }. Plain values only; the catch is worked out when they
-- set off (luck included), so a load can neither change it nor add it twice (given is set before the goods go in).
function HQ.held(L)
    local P = L.party
    local set = nil
    if type(P) == "table" and P.mode == "walk" then
        for _, rec in ipairs(P.people or {}) do
            if not rec.gone and not rec.free and rec.session == S.walkSession and rec.key then set = set or {}; set[rec.key] = true end
        end
    end
    S.partyHeld = set
end
function HQ.simple(P, why)
    if P.mode == "simple" then return end
    P.mode, P.why, P.changed = "simple", tostring(why), true
    for _, rec in ipairs(P.people or {}) do if not rec.gone and not rec.free then rec.free = "let go" end end
    Bridge.log("events: the hunting party is settled the simple way: " .. P.why)
end
function HQ.giveUp(P, rec, why)
    rec.free = "gave up: " .. why
    P.trouble = tostring(rec.name) .. " " .. why
    HQ.simple(P, tostring(rec.name) .. " " .. why)
end
-- the walker as a game object: in this session by the path kept; after a load looked for once by household and name
function HQ.unitOf(w, rec, UNIT)
    if rec.session == S.walkSession then
        local u = findPath(rec.key)
        if not isA(u, UNIT) then return nil end
        local ok, same = pcall(function() return u.dead ~= true and u.DisplayName:ToString() == rec.name and math.floor(num(u.workerFamilyID)) == rec.fam end)
        return (ok and same) and u or nil
    end
    if rec.looked == S.walkSession then return nil end
    rec.looked = S.walkSession
    local found = nil
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local m = wf[i].familyMembers
            for j = 1, #m do
                local u = m[j]
                if not found and isA(u, UNIT) and math.floor(num(u.workerFamilyID)) == rec.fam and u.dead ~= true and u.DisplayName:ToString() == rec.name then found = u end
            end
        end)
    end
    if not found then return nil end
    local key = pathOf(found)
    if not key then return nil end
    rec.key, rec.session, rec.at, rec.best, rec.progD, rec.refound = key, S.walkSession, 0, nil, nil, true
    return found
end
function HQ.read(u)
    local out = nil
    pcall(function()
        local ts = u.Tasks
        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
        local p = u.realPos
        out = { task = task, x = num(p.X), y = num(p.Y), hands = #u.Inventory == 0 and not WALK_BAD_STANCE[math.floor(num(u.locomotionStance))] }
        if task == T_GOTO then local f = ts[1].finalLocation.Pos; out.gx, out.gy = num(f.X), num(f.Y) end
    end)
    return out
end
-- one walker, one look (the shape of Deadwood's Walk.tick and the companies' stepCarrier)
function HQ.stepWalker(P, rec, u, r, now, ns)
    local home = rec.state == "home"
    local t
    if home then t = P.home
    else rec.spot = ((math.floor(num(rec.spot)) - 1) % ns) + 1; t = P.spots[rec.spot] end
    if type(t) ~= "table" then rec.free = "nowhere to walk"; P.changed = true; return end
    local near = home and PK.HOME_NEAR_M or PK.ARRIVE_M
    local d = math.sqrt((r.x - t.x) ^ 2 + (r.y - t.y) ^ 2) / 100
    if rec.best == nil or d < rec.best then rec.best = d end
    local ours = r.task == T_GOTO and r.gx ~= nil and math.sqrt((r.gx - t.x) ^ 2 + (r.gy - t.y) ^ 2) < 150
    if d <= near or (not ours and d <= near * PK.TOOK) then
        if rec.pace then P.paceSeen, rec.pace = rec.pace, nil end         -- a whole day or more walked: their pace is learned
        rec.m0 = nil
        if home then rec.free, P.changed = "home", true; return end
        rec.arrived = num(rec.arrived) + 1
        if now - num(rec.at) >= 4 then                               -- on to another tree: they range through the wood while away
            rec.spot = Walk.nextSpot(rec.spot, #P.people, ns)
            rec.best, rec.progD = nil, nil
            Walk.send(u, rec, P.spots[rec.spot])
            P.changed = true
        end
        return
    end
    if ours then
        -- the pace, from whole game days only: the metres to go at the first look of each new day, for one target
        local day, mt = num(P.today), home and "home" or tostring(rec.spot)
        if rec.lastDay == nil then rec.lastDay = day
        elseif rec.lastDay ~= day then
            rec.lastDay = day
            if rec.m0 and rec.mt == mt and day > num(rec.day0) and rec.m0 - d > 3 then rec.pace = math.floor((rec.m0 - d) / (day - num(rec.day0)) + 0.5) end
            if not rec.m0 or rec.mt ~= mt then rec.m0, rec.day0, rec.mt, rec.pace = d, day, mt, nil end
        end
        if rec.progD == nil or d < num(rec.progD) - 3 then rec.progD, rec.progT = d, now
        elseif now - num(rec.progT) > PK.STUCK_S then
            rec.stuck = num(rec.stuck) + 1
            if rec.stuck > PK.MAX_STUCK then return HQ.giveUp(P, rec, "was stuck on the way") end
            rec.progD, rec.progT = d, now
            Walk.send(u, rec, t)
            P.changed = true
        end
        return
    end
    rec.m0, rec.pace = nil, nil                                      -- not walking our way: the pace is measured afresh
    if WALK_LEAVE_TASK[r.task] then rec.busy = r.task; return end   -- eating, warming up, fleeing, a fire, going home: not pulled out
    if now - num(rec.at) < PK.RESEND_S then return end
    rec.pulled, rec.at, P.changed = num(rec.pulled) + 1, now, true
    if home then
        if rec.pulled > PK.HOME_PULLS then rec.free = "let go on the way home (back at work)"; return end
    elseif rec.pulled > math.floor(tonumber(CONFIG.PARTY_MAX_PULLED) or 10) then
        return HQ.giveUp(P, rec, "kept being called back to the village")
    end
    if r.hands and WALK_FROM_TASK[r.task] then rec.progD = nil; Walk.send(u, rec, t) end
end
function HQ.partyWalk(w, L, P, day)
    local UNIT = Walk.classes()
    if not UNIT then return end
    P.today = day
    -- still walking out: nobody at the wood by arriveBy settles it the simple way (the catch on the forecast day)
    if P.phase ~= "home" and P.arriveBy and not P.atWoodDay and day >= num(P.arriveBy) then
        return HQ.simple(P, "nobody reached the wood by day " .. tostring(P.arriveBy) .. " (" .. tostring(P.walkDays) .. " days' walk expected)")
    end
    -- the days away count from the first arrival; a party from before 2026-12-05 (no arriveBy) keeps its old due day
    if day >= num(P.dueDay) and P.phase ~= "home" and (P.atWoodDay or not P.arriveBy) then
        P.phase, P.homeDay, P.changed = "home", day, true
        for _, rec in ipairs(P.people) do
            if not rec.gone and not rec.free then
                if P.home then rec.state, rec.at, rec.best, rec.progD, rec.pulled, rec.stuck = "home", 0, nil, nil, 0, 0
                else rec.free = "let go at the wood (no camp or granary to walk to)" end
            end
        end
    end
    local now, ns, left = os.time(), #(P.spots or {}), 0
    if ns == 0 then return HQ.simple(P, "the wood has no spots") end
    for _, rec in ipairs(P.people) do
        if not rec.gone and not rec.free then
            local u = HQ.unitOf(w, rec, UNIT)
            if not u then rec.gone, P.changed = true, true
            else
                left = left + 1
                local r = HQ.read(u)
                if r then HQ.stepWalker(P, rec, u, r, now, ns) end
                if P.mode ~= "walk" then return end                -- one gave up: the whole party is settled the simple way
            end
        end
    end
    if P.phase ~= "home" and not P.atWoodDay then
        for _, rec in ipairs(P.people) do
            if num(rec.arrived) > 0 then
                P.atWoodDay, P.dueDay, P.changed = day, day + num(P.days), true
                Bridge.log("events: the hunting party reached the wood on day " .. day .. " (set off on day " .. tostring(P.startDay) .. "); home from day " .. P.dueDay)
                break
            end
        end
    end
    if P.paceSeen then                                               -- a walker's measured pace: kept for the next parties
        local H = HQ.rec(L)
        local old = tonumber(H.walkMPerDay)
        local new = clamp(P.paceSeen, 15, 400)
        H.walkMPerDay = math.floor(((old and old > 0) and (old + new) / 2 or new) + 0.5)
        P.paceSeen, P.changed = nil, true
    end
    if left == 0 and P.phase ~= "home" then
        HQ.simple(P, "the party could no longer be followed (a save was loaded and they were not found, or someone died)")
    end
end
function HQ.allBack(P)
    for _, rec in ipairs(P.people or {}) do if not rec.gone and not rec.free then return false end end
    return true
end
-- home: the catch goes in (Small Game to a granary, Hides to a storehouse: apply(), the deck's proven way), one line
function HQ.partyReturn(w, L, P, day)
    local H = HQ.rec(L)
    local did = {}
    if not P.given then
        P.given = true                                               -- first: whatever happens next, never given twice
        if not P.noGoods then
            local goods = {}
            if num(P.game) > 0 then goods[tostring(SMALL_GAME)] = math.floor(P.game) end
            -- (no storehouse: apply() pays the Hides as Regional Wealth, as the button said; they were dropped before)
            if num(P.hides) > 0 then goods[tostring(HIDES)] = math.floor(P.hides) end
            if next(goods) then did = apply(w, { goods = goods }) end
        end
    end
    local back = 0
    for _, rec in ipairs(P.people or {}) do if rec.free == "home" then back = back + 1 end end
    local luckWords = P.luck == "bad" and "Bad luck: the game was thin. " or (P.luck == "good" and "Good luck: the woods were full of game. " or "")
    local text = (P.test and "(test) " or "") .. "The hunting party of " .. P.n .. " is home from " .. HQ.woodWords(P.wood) .. " after " .. (day - num(P.startDay)) .. " days. " .. luckWords ..
        (P.noGoods and "A test walk: no goods." or (#did > 0 and (table.concat(did, ", ") .. ".") or "They brought nothing home.")) ..
        (P.mode == "simple" and (" (Settled the simple way: " .. tostring(P.why) .. ".)") or (" (" .. back .. " of " .. #(P.people or {}) .. " walked back to the " .. tostring(P.home and P.home.what or "village") .. ".)"))
    local lost = HQ.lostWords(P)
    if lost then text = text .. " " .. tr("Their work at home went undone while they were away: {list}.", { list = lost }) end
    logEvent(L, day, text)
    if API and API.log then pcall(API.log, text) end
    H.partyLast = "day " .. day .. ": " .. text
    if not P.test then
        local luck = P.luck == "bad" and tr("Bad luck: the game was thin.") or (P.luck == "good" and tr("Good luck: the woods were full of game.") or nil)
        local catch = #did > 0 and ("(" .. table.concat(did, ", ") .. ")") or tr("They brought nothing home.")
        local note = luck and tr("The hunting party is home. {luck} {catch}", { luck = luck, catch = catch })
            or tr("The hunting party is home. {catch}", { catch = catch })
        if lost then note = note .. " " .. tr("Their work at home went undone while they were away: {list}.", { list = lost }) end
        if CONFIG.PARTY_NEWS then
            L.notes[#L.notes + 1] = { title = tr("The hunting party"), text = note }
        else
            -- no message of its own: told in passing by the next event the village brings ("Meanwhile: ...")
            L.passing = type(L.passing) == "table" and L.passing or {}
            if #L.passing < 3 then L.passing[#L.passing + 1] = note end
        end
    end
    L.party = nil
    S.partyHeld = nil
    S.dirty = true
end
function HQ.partyTick(w, L, day)
    local P = L.party
    if type(P) ~= "table" then S.partyHeld = nil; return end
    if P.mode == "walk" and not CONFIG.PARTY_ENABLED then HQ.simple(P, "the hunting party was switched off") end
    if P.capDay and day >= num(P.capDay) and not P.given then       -- the whole trip's limit: settled now, the catch in now
        HQ.simple(P, "the trip ran past its limit (day " .. tostring(P.capDay) .. ")")
        P.dueDay = math.min(num(P.dueDay), day)
    end
    if P.mode == "walk" then
        local ok, err = pcall(HQ.partyWalk, w, L, P, day)
        if not ok then
            P.errors, P.err, P.changed = num(P.errors) + 1, tostring(err), true
            if P.errors >= 5 then HQ.simple(P, "the walk kept failing: " .. P.err) end
        end
    end
    if not P.given then
        if P.away == nil then                                       -- a party sent before this was added: named now
            local okN, errN = pcall(HQ.awayPick, w, P, num(P.n))
            if not okN then P.away, P.awayError = {}, tostring(errN) end
            P.changed = true
        end
        local okA, errA = pcall(HQ.awayDaily, w, L, P, day)
        if not okA then P.awayError, P.changed = tostring(errA), true end
    end
    local due = false
    if P.mode == "simple" then due = day >= num(P.dueDay)
    elseif P.phase == "home" then due = HQ.allBack(P) or day >= num(P.homeDay) + math.floor(tonumber(P.homeAllow) or tonumber(CONFIG.PARTY_HOME_DAYS) or 2) end
    if due then HQ.partyReturn(w, L, P, day); return end
    HQ.held(L)
    if P.changed then P.changed = nil; S.dirty = true end
end
-- set off: the catch is worked out now; up to n free grown-ups walk to the wood, and the whole party of n is named
-- (HQ.awayPick: their workplaces make less while they are away). opt = { test, noGoods }
function HQ.partyStart(w, L, day, n, days, opt)
    local P = HQ.partyStartWalk(w, L, day, n, days, opt)
    local ok, err = pcall(HQ.awayPick, w, P, n)
    if not ok then P.awayError = tostring(err) end
    return P
end
function HQ.partyStartWalk(w, L, day, n, days, opt)
    opt = opt or {}
    local cal = HQ.cal(w)
    local luck, luckWord = HQ.luck(tostring(Bridge.levelName()) .. "|party|" .. day .. "|" .. n)
    local early = w.people < (tonumber(CONFIG.PARTY_EARLY_PEOPLE) or 60)
    local score = HQ.richness()
    local fairCatch = HQ.fair(score).catch
    local game, hides = HQ.partyYield(n, days, cal.season, early, luck, fairCatch)
    local P = { n = n, days = days, startDay = day, dueDay = day + days, game = game, hides = hides, luck = luckWord, season = cal.season,
        richness = score, fairCatch = math.floor(fairCatch * 100 + 0.5) / 100,
        session = S.walkSession, people = {}, phase = "out", mode = "walk", sent = 0, test = opt.test or nil, noGoods = opt.noGoods or nil }
    L.party = P
    S.dirty = true
    local T = townOf(w)
    local pace = HQ.walkPace(L)
    local F, why = HQ.woodFor(w, T, days, pace)
    if F then P.wood, P.spots = { x = F.x, y = F.y, z = F.z, d = F.d, dir = F.dir, kind = F.kind, walkDays = F.walkDays }, F.spots end
    -- the days at the wood count from the first hunter's arrival (P.atWoodDay); until then dueDay is only a forecast.
    -- arriveBy: nobody at the wood by then (twice the expected walk, and a day) settles the hunt the simple way;
    -- capDay: the whole trip's limit; homeAllow: days on the way home before the catch comes in regardless.
    local wd = HQ.walkDaysFor(F and F.d or 0, pace)
    P.pace, P.walkDays = math.floor(pace + 0.5), wd
    P.dueDay = day + wd + days
    P.arriveBy = day + 2 * wd + 1
    P.homeAllow = math.max(math.floor(tonumber(CONFIG.PARTY_HOME_DAYS) or 2), math.ceil(wd * 1.5) + 1)
    P.capDay = day + days + 4 * wd + math.max(0, math.floor(tonumber(CONFIG.PARTY_TRIP_SLACK_DAYS) or 3))
    P.home = HQ.homePoint(T, F)
    if not CONFIG.PARTY_WALK then HQ.simple(P, "the walk is switched off (PARTY_WALK)"); return P end
    if not F or type(P.spots) ~= "table" or #P.spots == 0 then HQ.simple(P, "no wood to walk to: " .. tostring(why)); return P end
    local UNIT, BM = Walk.classes()
    if not UNIT then HQ.simple(P, "the game's person class was not found"); return P end
    local cands = HQ.candidates(w, F, UNIT, BM)
    if #cands > 0 then Bridge.log("events: hunting party: setTask(GoToLocation) on up to " .. n .. " villagers, wood " .. tostring(F.d) .. " m away") end
    for _, c in ipairs(cands) do
        if #P.people >= n then break end
        local rec = { key = c.key, name = c.name, fam = c.fam, session = S.walkSession, spot = (#P.people % #P.spots) + 1, sends = 0, state = "out",
            hunter = c.hunter == 0 or nil }
        if Walk.send(c.obj, rec, P.spots[rec.spot]) then P.sent = P.sent + 1; P.people[#P.people + 1] = rec end
    end
    if P.sent == 0 then HQ.simple(P, #cands == 0 and "nobody was free to walk" or "the walk orders failed") end
    HQ.held(L)
    return P
end
-- ---------------------------------------- the work left undone at home while the party is out
-- The game cannot be made to lose people, so they are missed in the work instead. P.away names the whole party of n:
-- the walkers first, then (when fewer could walk) others, the hunting camp's people first, then people with no
-- workplace, then the rest. Each has a workplace ({ bt, x, y }: found again by kind and place, so a load keeps it).
-- Every game day each workplace's own production record (ProductionTrackerComponent:getGoodsProducedOver, read as
-- workshop_expertise does) says what it made; the missing people's share of that (missing / people working there,
-- at most PARTY_AWAY_MAX_SHARE) is taken from the stores (region:consumeGood, the proven call). A walker still on
-- the walk is really away (not working), so he counts only once he is let go or lost.
function HQ.wpOf(f, BM)
    local out = nil
    pcall(function()
        local a = f.assignedTo
        if not isA(a, BM) then return end
        local bt = math.floor(num(a.Data.bType))
        local l = a:K2_GetActorLocation()
        out = { bt = bt, x = math.floor(num(l.X)), y = math.floor(num(l.Y)) }
    end)
    return out
end
function HQ.wpKey(wp) return wp and (wp.bt .. "@" .. math.floor(wp.x / 100 + 0.5) .. "," .. math.floor(wp.y / 100 + 0.5)) or nil end
function HQ.awayPick(w, P, n)
    P.away = {}
    if not CONFIG.PARTY_AWAY_COSTS_WORK or P.noGoods then return end
    local UNIT, BM = Walk.classes()
    if not (UNIT and BM) then return end
    local byPerson = {}                                     -- fam|name -> the family's workplace
    local cands = {}
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local wp = HQ.wpOf(f, BM)
            local m = f.familyMembers
            for j = 1, #m do
                pcall(function()
                    local u = m[j]
                    if not isA(u, UNIT) or u.dead == true then return end
                    local role = math.floor(num(u.currentUnitRole))
                    if role ~= 0 and role ~= 1 then return end
                    local ar = math.floor(num(u.assignedUnitRole))
                    if ar == 4 or ar == 5 then return end
                    if u.isBeingRallied == true then return end          -- militia men at their everyday work count (see Walk.person)
                    local name, fam = tostring(u.DisplayName:ToString()), math.floor(num(u.workerFamilyID))
                    byPerson[fam .. "|" .. name] = wp or false
                    local rank = (wp and wp.bt == HUNTING_CAMP) and 0 or (wp and 2 or 1)
                    cands[#cands + 1] = { name = name, fam = fam, wp = wp, rank = rank }
                end)
            end
        end)
    end
    local taken = {}
    for _, rec in ipairs(P.people or {}) do                 -- the walkers, with their own workplaces
        local k = tostring(rec.fam) .. "|" .. tostring(rec.name)
        taken[k] = true
        P.away[#P.away + 1] = { name = rec.name, fam = rec.fam, wp = byPerson[k] or nil, walker = true }
    end
    table.sort(cands, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
    for _, c in ipairs(cands) do
        if #P.away >= n then break end
        local k = c.fam .. "|" .. c.name
        if not taken[k] then taken[k] = true; P.away[#P.away + 1] = { name = c.name, fam = c.fam, wp = c.wp } end
    end
    P.loss = {}
end
-- is this away-entry missed in the work now? (a walker still walking is really away, so not counted twice)
function HQ.awayMissed(P, a)
    if not a.walker or P.mode ~= "walk" then return true end
    for _, rec in ipairs(P.people or {}) do
        if rec.fam == a.fam and rec.name == a.name then return rec.gone or rec.free ~= nil end
    end
    return true
end
-- the player's building of that kind nearest that place (within 3 m), this session's object cached by key
function HQ.wpFind(w, wp, key)
    S.wpObj = S.wpObj or {}
    local b = S.wpObj[key]
    if b and valid(b) then return b end
    local best, bd = nil, 300 * 300
    for _, x in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(x) then
            pcall(function()
                if math.floor(num(x.Data.bType)) ~= wp.bt then return end
                local own = x.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                local l = x:K2_GetActorLocation()
                local d = (num(l.X) - wp.x) ^ 2 + (num(l.Y) - wp.y) ^ 2
                if d < bd then best, bd = x, d end
            end)
        end
    end
    S.wpObj[key] = best
    return best
end
-- people working at that building now (grown-ups of the families assigned to it)
function HQ.wpWorkers(w, b, BM, UNIT)
    local full = b:GetFullName()
    local n = 0
    local wf = w.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local a = f.assignedTo
            if not (isA(a, BM) and a:GetFullName() == full) then return end
            local m = f.familyMembers
            for j = 1, #m do
                pcall(function()
                    local u = m[j]
                    if isA(u, UNIT) and u.dead ~= true then
                        local role = math.floor(num(u.currentUnitRole))
                        if role == 0 or role == 1 then n = n + 1 end
                    end
                end)
            end
        end)
    end
    return n
end
-- what the building made since we last looked: { [item] = n }, or nil the first time (the workshop_expertise way)
function HQ.wpMade(b, mem)
    local ptc = b.ProductionTrackerComponent
    if not valid(ptc) then return nil end
    local today = num(ptc.DateCreated) + num(ptc:ageOfBuildingInDays())
    local function over(days)
        local r = ptc:getGoodsProducedOver(days)
        if type(r) ~= "table" then return nil end
        local out = {}
        for k, v in pairs(r) do
            if type(k) == "userdata" then k = k:get() end
            if type(v) == "userdata" then v = v:get() end
            if type(k) == "number" and type(v) == "number" then out[k] = v end
        end
        return out
    end
    local fresh = nil
    if mem.day and today >= mem.day and today - mem.day <= 30 then
        local span = over(today - mem.day)
        if span then
            fresh = {}
            for item, q in pairs(span) do
                local new = q - (tonumber(mem.q and mem.q[tostring(item)]) or 0)
                if new > 0 then fresh[item] = math.min(new, 200) end
            end
        end
    end
    local now = over(0)
    if now then
        mem.day, mem.q = today, {}
        for item, q in pairs(now) do mem.q[tostring(item)] = q end
    end
    return fresh
end
-- once a game day while the party is out
function HQ.awayDaily(w, L, P, day)
    if type(P.away) ~= "table" or #P.away == 0 or not CONFIG.PARTY_AWAY_COSTS_WORK then return end
    if P.awayDay == day then return end
    P.awayDay, P.changed = day, true
    local UNIT, BM = Walk.classes()
    if not (UNIT and BM) then return end
    P.loss = type(P.loss) == "table" and P.loss or {}
    P.lost = type(P.lost) == "table" and P.lost or {}
    local missing, where = {}, {}
    for _, a in ipairs(P.away) do
        if type(a.wp) == "table" and HQ.awayMissed(P, a) then
            local k = HQ.wpKey(a.wp)
            missing[k] = (missing[k] or 0) + 1
            where[k] = a.wp
        end
    end
    for k, wp in pairs(where) do
        local b = HQ.wpFind(w, wp, k)
        local mem = P.loss[k]
        if type(mem) ~= "table" then mem = { acc = {} }; P.loss[k] = mem end
        if b then
            local made = HQ.wpMade(b, mem)
            local workers = HQ.wpWorkers(w, b, BM, UNIT)
            mem.workers, mem.missing = workers, missing[k]
            if made and workers > 0 then
                local share = math.min(missing[k] / workers, tonumber(CONFIG.PARTY_AWAY_MAX_SHARE) or 0.75)
                for item, q in pairs(made) do
                    local ik = tostring(item)
                    mem.acc[ik] = (tonumber(mem.acc[ik]) or 0) + q * share
                    local want = math.floor(mem.acc[ik])
                    if want >= 1 then
                        -- from the workplace's own store first (where it is made, and where it stays with no
                        -- granary or storehouse; the region's stock counts it), then a granary or storehouse
                        local took = 0
                        for _, store in ipairs({ b, storeFor(w, inGranary(item)) }) do
                            local before = stockOf(w, item) or 0
                            if took < want and before > 0 and store then
                                pcall(function() w.region:consumeGood(item, math.min(want - took, before), store, false, true, false) end)
                                took = took + math.max(0, before - (stockOf(w, item) or before))
                            end
                        end
                        mem.acc[ik] = mem.acc[ik] - want          -- what was not there to take is forgiven
                        if took > 0 then P.lost[ik] = (tonumber(P.lost[ik]) or 0) + took end
                        if took < want then mem.forgiven = (tonumber(mem.forgiven) or 0) + (want - took) end
                    end
                end
            end
        end
    end
end
-- "-3 Planks, -2 Small Game" or nil
function HQ.lostWords(P)
    local bits = {}
    for ik, n in pairs(type(P.lost) == "table" and P.lost or {}) do
        local item = tonumber(ik)
        if item and n > 0 then bits[#bits + 1] = tr("{n} {item}", { n = "-" .. math.floor(n), item = itemWords(item) }) end
    end
    table.sort(bits)
    return #bits > 0 and table.concat(bits, ", ") or nil
end
function HQ.startWords(P)
    return P.n .. " hunters set off for " .. HQ.woodWords(P.wood) .. ", to hunt " .. tostring(P.days) .. " days once there (home about day " .. tostring(P.dueDay) .. ")" ..
        (P.mode == "walk" and (" (" .. P.sent .. " walking)") or (" (" .. tostring(P.why) .. ": they are away only in the records)"))
end
function HQ.partyAnswer(w, L, p, first, day)
    local H = HQ.rec(L)
    local o = first and p.a or p.b
    local label = first and p.la or p.lb
    if type(o) ~= "table" or (tonumber(o.n) or 0) <= 0 then
        H.partyLast = "day " .. day .. ": not now"
        logEvent(L, day, p.title .. ": you chose \"" .. tostring(label) .. "\". Nobody goes.")
        return
    end
    if type(L.party) == "table" then logEvent(L, day, p.title .. ": you chose \"" .. tostring(label) .. "\", but a party is out already."); return end
    local P = HQ.partyStart(w, L, day, math.floor(o.n), math.floor(tonumber(o.days) or 4), {})
    logEvent(L, day, p.title .. ": you chose \"" .. tostring(label) .. "\". " .. HQ.startWords(P) .. ".")
end
function HQ.answer(w, L, p, first, day)
    if p.kind == "lean" then HQ.leanAnswer(w, L, p, first, day) else HQ.partyAnswer(w, L, p, first, day) end
end
-- for the status: plain words
function HQ.words(L, day)
    local H = hqPeek(L)
    local out = {}
    local st = hqAsk("stewardship.leanState")
    if type(st) == "table" and st.active then
        out.leanTimes = "in force: floor " .. tostring(st.pct) .. "% until day " .. tostring(st.untilDay) .. " (set by " .. tostring(st.by) .. ")" ..
            ((tonumber(st.warnings) or 0) > 0 and (", " .. st.warnings .. " stock(s) fell to the hard minimum (stewardship_status)") or "")
    else out.leanTimes = type(st) == "table" and "not in force" or "stewardship not running" end
    out.leanLast, out.leanAskedOnDay = H.leanLast, H.leanOffered
    local P = L.party
    if type(P) == "table" then
        local walking, reached, back, gone = 0, 0, 0, 0
        for _, rec in ipairs(P.people or {}) do
            if rec.gone then gone = gone + 1 elseif rec.free == "home" then back = back + 1 elseif not rec.free then walking = walking + 1 end
            if num(rec.arrived) > 0 then reached = reached + 1 end
        end
        out.party = (P.test and "TEST: " or "") .. P.n .. " hunters out since day " .. tostring(P.startDay) .. " to " .. HQ.woodWords(P.wood) .. "; " ..
            (P.phase == "home" and ("on the way home to the " .. tostring(P.home and P.home.what or "village") .. " since day " .. tostring(P.homeDay) ..
                    (P.homeAllow and (", the catch comes in by day " .. (num(P.homeDay) + num(P.homeAllow))) or ""))
                or (P.atWoodDay and ("at the wood since day " .. P.atWoodDay .. "; they turn for home on day " .. tostring(P.dueDay))
                or ("walking out (about " .. tostring(P.walkDays or "?") .. " days at " .. tostring(P.pace or "?") .. " m a day); " .. tostring(P.days) ..
                    " days' hunting from the first arrival" .. (P.arriveBy and ("; nobody there by day " .. P.arriveBy .. " settles it the simple way") or "")))) ..
            (P.capDay and ("; the whole trip ends by day " .. P.capDay) or "") ..
            "; " .. (P.mode == "walk" and (walking .. " walking, " .. reached .. " reached the wood, " .. back .. " back" .. (gone > 0 and (", " .. gone .. " not found") or ""))
                or ("settled the simple way: " .. tostring(P.why))) ..
            "; the catch when they are back: " .. (P.noGoods and "none (a test)" or (tostring(P.game) .. " Small Game, " .. tostring(P.hides) .. " Hides (" .. tostring(P.luck) .. " luck)")) ..
            (P.err and ("; last error: " .. tostring(P.err)) or "")
        -- who is missed at work, and what their workplaces lost so far
        local aw = {}
        for _, a in ipairs(type(P.away) == "table" and P.away or {}) do
            local mem = type(P.loss) == "table" and type(a.wp) == "table" and P.loss[HQ.wpKey(a.wp)] or nil
            aw[#aw + 1] = tostring(a.name) .. (a.walker and " (walker)" or "") .. ": " ..
                (type(a.wp) == "table" and ("works at building kind " .. a.wp.bt .. (mem and mem.workers and (" (" .. tostring(mem.missing) .. " of " .. mem.workers .. " missed)") or ""))
                    or "no workplace") .. (HQ.awayMissed(P, a) and "" or ", still walking (really away)")
        end
        out.partyAway = #aw > 0 and aw or (P.awayError and ("error: " .. P.awayError) or "nobody named (made before this change, or PARTY_AWAY_COSTS_WORK off)")
        out.partyLostSoFar = HQ.lostWords(P) or "nothing yet"
        if P.awayError then out.partyAwayError = P.awayError end
    else out.party = "none out" end
    out.partyLast, out.partyOfferedOnDay = H.partyLast, H.partyOffered
    return out
end
Bridge.eventsHunger = HQ

-- ---------------------------------------------------------------- "Spoils of war" (the game's own choice, on a new occasion)
-- What the game has (the audit of 2026-12-12, research\audit): the quest rows spoils_of_war, spoils_of_war_resources
-- and spoils_of_war_money, hidden, which nothing ever raises (CORRECTED 2026-12-13, read from the game's code,
-- untested in play: a dismantled bandit camp raises spoils_of_war, and its answer runs the other two as the row's own
-- triggers, handled in native code); and their words in every language in its event texts
-- (rows spoils_of_war, spoils_of_war_descr, return_resources_to_town, keep_spoils_for_yourself).
-- What this does: a few game days after a battle you have won against a real force, the event comes up as one more
-- event of this plugin: a row of its own (dd_ev_spoils), made, raised, answered and settled exactly like the deck's
-- (the game's three rows are left as they are). Its title, text and answers are the game's own words in the player's
-- language, each answer with its effects in brackets after it, as on every event here:
--   first answer  "Send resources to the nearest town": bread and ale into the stores, Influence, good for your name
--   second answer "This belongs to my Treasury now": silver into the treasury
-- Sized by the battle: the amounts in HQ.SPOILS are for 30 of the enemy fallen and grow with that number (from half
-- to twice), times SCALE: 20 to 80 Silver, 8 to 30 Wheat Bread, 4 to 16 Ale.
-- The battle is the watchers' bus event "battle.ended" (Scripts\domesday_watch.lua): { began, day, seconds, mine,
-- enemy, named, unnamed }, where mine and enemy are the FALLEN on each side. It names no winner, so here a battle is
-- won when more of the enemy fell than of your own men, and it was a real force when at least SPOILS_MIN_ENEMY of
-- the enemy fell. The watchers end a "battle" after 20 seconds without fighting, so one battle may come as several
-- events: fights that end before the field is searched are counted together, and the field is searched only once
-- no fight has been going on for SPOILS_AFTER_DAYS (a game day is about 40 seconds at speed 1), never during one.
-- Rarity: one message at a time, as ever (it waits behind a message that waits for an answer, and QUEST_GAP_DAYS
-- after one was settled); at most once in SPOILS_EVERY_DAYS; not in a settlement below MIN_PEOPLE; given up after
-- SPOILS_KEEP_DAYS; and the deck's next event comes no sooner than DAYS_MIN days after it.
-- Records (per map, they follow the save): L.battle (the fighting not yet searched), L.last.spoils (the day it last
-- came), L.hq.spoilsLast (what came of the last battle, in words), and L.pending while it waits for an answer.
-- Game calls: none of a new kind. The game's text rows are read (FindRow and a language column, as setWords does);
-- the rest is the deck's own raise and apply (addToInventory, changeSilver, influence, the good name).
HQ.SPOILS = { a = { goods = { [172] = 15, [28] = 8 }, influence = 2, name = 2 }, b = { silver = 40 } }
HQ.SPOILS_STANDIN = { enemy = 30, mine = 10 }

-- The game's own words for a row of its event texts, in the player's language (English where that column is empty);
-- nil when no table has such a row. (Named gameWords, not tr: the translation layer's source scan takes the first
-- text of a tr call for a text of this mod's own.)
function HQ.gameWords(key)
    local okT, tables = pcall(wordsTables)
    if not okT or type(tables) ~= "table" then return nil end
    local D = Bridge.Domesday
    for _, tt in ipairs(tables) do
        local s = nil
        pcall(function()
            local row = tt:FindRow(key)
            if not row then return end
            if D and type(D.rowText) == "function" then s = D.rowText(row) else s = row.en_US:ToString() end
        end)
        if type(s) == "string" and s ~= "" then return s end
    end
    return nil
end
-- what the player holds and where goods can go, as the deck gathers it for prepare()
function HQ.spoilsHave(w)
    return { silver = silverOf(w), wealth = wealthOf(w), influence = tonumber(w.me.influence) or 0, favour = tonumber(w.me.kingsFavour) or 0,
        fits = function(item) return item ~= nil and storeFor(w, inGranary(item)) ~= nil end }
end
-- The message. i = { enemy, mine (the fallen on each side), have (HQ.spoilsHave; optional) }. The answers are
-- outcomes of the deck's kinds, worked out by the deck's render() and put into words by its summary(), so they are
-- shown, applied and logged like any other event's.
function HQ.prepareSpoils(i)
    i = type(i) == "table" and i or {}
    local enemy, mine = math.max(0, math.floor(num(i.enemy))), math.max(0, math.floor(num(i.mine)))
    local k = clamp(enemy / 30, 0.5, 2) * (tonumber(CONFIG.SCALE) or 1)
    local a, b = render(HQ.SPOILS.a, k), render(HQ.SPOILS.b, k)
    local have = type(i.have) == "table" and i.have or nil
    -- goods with no granary to go to are paid as Regional Wealth (apply): marked, so that the answer says so
    if have and type(have.fits) == "function" and a.goods then
        for id in pairs(a.goods) do
            local okF, fits = pcall(have.fits, tonumber(id))
            if okF and not fits then a.noStore = a.noStore or {}; a.noStore[id] = true end
        end
    end
    -- the game's own words; the same English sentences (through this mod's language files) only where a row is gone
    local title, body = HQ.gameWords("spoils_of_war"), HQ.gameWords("spoils_of_war_descr")
    local share, keep = HQ.gameWords("return_resources_to_town"), HQ.gameWords("keep_spoils_for_yourself")
    local fromGame = (title and 1 or 0) + (body and 1 or 0) + (share and 1 or 0) + (keep and 1 or 0)
    title = title or tr("Spoils of war")
    body = body or tr("When searching through the enemy belongings, you find a stash of goods. They could be send to your people who surely need them, though, it is your right to keep it.")
    share = share or tr("Send resources to the nearest town")
    keep = keep or tr("This belongs to my Treasury now")
    local function withEffects(said, o)
        local bits = summary(o)
        if #bits == 0 then return said end
        return said .. " (" .. table.concat(bits, ", ") .. ")"
    end
    local quiet = tr("the chance passes")
    local text = body .. (have and holdings(have, a, b) or "") ..
        tr("{br}{br}Left unanswered for {n} days: {what}.", { n = CONFIG.ANSWER_WITHIN_DAYS, what = quiet })
    return { id = "spoils", tag = HQ.SPOILS_TAG, title = title, text = text, a = a, b = b, la = withEffects(share, a), lb = withEffects(keep, b),
        silentWords = quiet, enemy = enemy, mine = mine, gameTexts = fromGame }
end
-- One more fight's fallen added to the battle remembered. Pure: plain values in, a new record out.
function HQ.battleJoin(B, day, mine, enemy)
    mine, enemy = math.max(0, math.floor(num(mine))), math.max(0, math.floor(num(enemy)))
    if type(B) == "table" and day >= num(B.day) then
        return { day = day, first = B.first or B.day, mine = num(B.mine) + mine, enemy = num(B.enemy) + enemy, fights = num(B.fights) + 1 }
    end
    return { day = day, first = day, mine = mine, enemy = enemy, fights = 1 }
end
-- The bus event "battle.ended". Only remembers the fight (plain numbers, no game calls); the events' own tick judges
-- it once the fighting has been over for SPOILS_AFTER_DAYS. Returns true when it was remembered, or false and why.
function HQ.battleEnded(e)
    if type(e) ~= "table" then return false, "no battle was given" end
    if not (CONFIG.ENABLED and CONFIG.SPOILS_ENABLED) then return false, "switched off (ENABLED or SPOILS_ENABLED)" end
    local day = tonumber(e.day)
    if not day then
        local cal = nil
        pcall(function() if API and API.view then cal = API.view.calendar() end end)
        day = type(cal) == "table" and tonumber(cal.daysTotal) or nil
    end
    if not day then return false, "the day is not known" end
    local L = levelData(Bridge.levelName())
    L.battle = HQ.battleJoin(L.battle, math.floor(day), e.mine, e.enemy)
    S.dirty = true
    return true
end
-- Is a fight of the player's going on now? The watchers' own plain record of it (Scripts\domesday_watch.lua keeps
-- Bridge.G.watch.battle.on between "battle.begun" and "battle.ended"): a Lua value, no game call.
function HQ.fighting()
    local W = Bridge.G and Bridge.G.watch
    return type(W) == "table" and type(W.battle) == "table" and W.battle.on == true
end
-- What is to become of the battle remembered, as of this day: "none", "wait", "drop" or "raise", and why in words.
-- fighting: a fight is going on now (HQ.fighting). Pure: plain values only (so the test step can judge a trial record).
function HQ.spoilsDue(L, day, people, fighting)
    local B = L.battle
    if type(B) ~= "table" then return "none", "no battle is remembered" end
    local enemy, mine, ended = num(B.enemy), num(B.mine), num(B.day)
    local least = math.max(1, math.floor(tonumber(CONFIG.SPOILS_MIN_ENEMY) or 20))
    local after = math.max(0, math.floor(tonumber(CONFIG.SPOILS_AFTER_DAYS) or 2))
    local keep = math.max(after, math.floor(tonumber(CONFIG.SPOILS_KEEP_DAYS) or 15))
    local every = math.max(0, math.floor(tonumber(CONFIG.SPOILS_EVERY_DAYS) or 45))
    local small = math.floor(tonumber(CONFIG.MIN_PEOPLE) or 0)
    if not CONFIG.SPOILS_ENABLED then return "drop", "switched off (SPOILS_ENABLED)" end
    if day < ended then return "drop", "it ended on day " .. ended .. ", which is later than today (the calendar went back)" end
    if fighting then return "wait", "a fight is going on now" end
    if day - ended < after then return "wait", "the field is searched on day " .. (ended + after) .. ", " .. after .. " days after the last fighting" end
    if enemy < least then return "drop", "only " .. enemy .. " of the enemy fell (a real force: at least " .. least .. ")" end
    if enemy <= mine then return "drop", "not won: " .. mine .. " of yours fell and " .. enemy .. " of the enemy (won: more of theirs than of yours)" end
    local last = tonumber(type(L.last) == "table" and L.last.spoils or nil)
    if last and ended - last < every then return "drop", "it last came on day " .. last .. " (at most once in " .. every .. " days)" end
    if day - ended > keep then return "drop", "it could not be shown within " .. keep .. " days of the battle" end
    if (tonumber(people) or 0) < small then return "drop", "the settlement has fewer than " .. small .. " people (MIN_PEOPLE)" end
    local calm, gap = tonumber(hqPeek(L).calm), math.floor(tonumber(CONFIG.QUEST_GAP_DAYS) or 5)
    if calm and day >= calm and day - calm < gap then return "wait", "another message was settled " .. (day - calm) .. " days ago (it waits " .. gap .. ")" end
    return "raise", "won: " .. enemy .. " of the enemy fell and " .. mine .. " of yours"
end
-- Raised the deck's way (the event's words written, the director's raise, L.pending). test = true: its turn is not
-- used up and the deck's next event stays where it was (the test step).
function HQ.spoilsRaise(w, L, day, pr, test)
    local words = eventWords(pr)
    pcall(writeWords, words)
    if S.answers then S.answers[pr.tag] = nil end
    S.dirty = true
    if raise(w, pr.tag) then
        pr.kind, pr.day, pr.words = "event", day, words          -- an event like the deck's: the tick settles it as one
        L.pending = pr
        if not test then
            L.last.spoils = day
            local soonest = day + (tonumber(CONFIG.DAYS_MIN) or 25)
            if not L.next or L.next < soonest then L.next = soonest end      -- it takes a turn of the deck's
        end
        S.raised = (S.raised or 0) + 1
        return true
    end
    logEvent(L, day, "the director would not raise " .. tostring(pr.title))
    return false
end
-- From the tick, while no message waits and none is due before it: is the battle remembered to be searched now?
-- True when the event was raised.
function HQ.spoilsTry(w, L, day)
    local B = L.battle
    if type(B) ~= "table" then return false end
    local verdict, why = HQ.spoilsDue(L, day, w.people, HQ.fighting())
    if verdict == "wait" then return false end
    L.battle = nil
    S.dirty = true
    local H = HQ.rec(L)
    if verdict ~= "raise" then
        H.spoilsLast = "day " .. day .. ": nothing came of the battle that ended on day " .. tostring(B.day) .. ": " .. tostring(why)
        return false
    end
    local pr = HQ.prepareSpoils({ enemy = B.enemy, mine = B.mine, have = HQ.spoilsHave(w) })
    local ok = HQ.spoilsRaise(w, L, day, pr, false)
    H.spoilsLast = "day " .. day .. ": " .. (ok and "raised" or "the director would not raise it") .. " for the battle that ended on day " .. tostring(B.day) .. " (" .. tostring(why) .. ")"
    return ok
end
-- for the status: plain words
function HQ.spoilsWords(L, day, people)
    local out = {}
    local B = L.battle
    if type(B) == "table" then
        local verdict, why = HQ.spoilsDue(L, day, people, HQ.fighting())
        out.battle = "fighting ended on day " .. tostring(B.day) .. ": " .. num(B.enemy) .. " of the enemy and " .. num(B.mine) .. " of yours fell in " .. num(B.fights) .. " fight(s); " ..
            verdict .. " (" .. why .. ")" .. ((verdict == "raise" and L.pending) and ", once the message that waits now is settled" or "")
    else out.battle = "none remembered" end
    out.last = hqPeek(L).spoilsLast
    out.lastCameOnDay = type(L.last) == "table" and L.last.spoils or nil
    return out
end

-- ---------------------------------------------------------------- a card another plugin asks for ("events.choice")
-- Another plugin (the Tales) has a choice of its own shown on the village events' card: the same message of the game,
-- raised the same way, one at a time with everything else here. No new kind of message: two answers go on a row made
-- like the deck's (HQ.CHOICE_TAG), one answer goes on the news row (NOTE). What an answer means is the asker's
-- business: NOTHING IS APPLIED HERE. The tick tells it on the bus (never the accept/refuse hook, which only notes the
-- click in S.answers as for every other message):
--   "events.answered" { id, key, choice = "a" | "b" | "silent" | "unshown", day }
--   "a", "b": the buttons (a card of news: always "a"); "silent": left unanswered for its days; "unshown": the game
--   would not show it (the director refused, or it was not in the player's lists two days later).
-- The owner's rule (2026-12-13): the player already gets too many messages, so a card asked for REPLACES a village
-- event and never adds one. It waits for the deck's own next turn and takes it: L.next moves on exactly as when the
-- deck draws, and no event of the deck is drawn that turn (a settlement too small for the deck has no turns, so the
-- card waits there too). Only a card that follows the player's own click (follows = true: the next page of the matter
-- they have just answered) comes at once, as soon as nothing waits for an answer.
-- Records (events.lua, per map, copied with every save like the rest): L.asked = the requests not yet shown, one per
-- asker, absent while there are none; L.pending = { kind = "choice", asker, key, days, one } while one is shown.
-- A card taken back while it is shown is marked (back) and put away by the next tick.
-- (Fields of HQ and not locals: this file is near Lua's limit of 200 locals.)
function HQ.choiceQueued(L, id)
    if type(L.asked) ~= "table" then return nil end
    for i, q in ipairs(L.asked) do if type(q) == "table" and tostring(q.id) == id then return q, i end end
    return nil
end
function HQ.choiceDrop(L, i)
    table.remove(L.asked, i)
    if #L.asked == 0 then L.asked = nil end
    S.dirty = true
end
function HQ.choiceAsk(req)
    local ti, tk = type(req.id), type(req.key)
    if (ti ~= "string" and ti ~= "number") or (tk ~= "string" and tk ~= "number") then return false, "no id or key" end
    local id, key = tostring(req.id), tostring(req.key)
    local L = levelData(Bridge.levelName())
    local p = L.pending
    local up = type(p) == "table" and p.kind == "choice" and not p.back and tostring(p.asker) == id     -- this asker's card is the message that waits
    local q, at = HQ.choiceQueued(L, id)
    if req.cancel then
        local n = 0
        if q and tostring(q.key) == key then HQ.choiceDrop(L, at); n = n + 1 end
        if up and tostring(p.key) == key then p.back = true; S.dirty = true; n = n + 1 end     -- put away by the next tick
        return true, n > 0 and "taken back" or "nothing to take back"
    end
    -- ("shown" only once the game has it in the player's lists: an asker that counts days from then loses none on a card the
    -- director took and the game never showed, which is told "unshown" two days later)
    if up and tostring(p.key) == key then return true, p.seen and "shown" or "queued" end
    if q and tostring(q.key) == key then return true, "queued" end
    if up or q then return false, "one at a time" end
    if not CONFIG.ENABLED then return false, "village events are switched off" end
    if not (CONFIG.RAISE and CONFIG.BUILD_ROWS) then return false, "village events are not shown (\"Add the events\" or \"Events happen\" is off)" end
    if not S.rowsOk then return false, "the village events are not ready (" .. tostring(S.rowError or "their rows are not in the game's tables yet") .. ")" end
    if type(req.title) ~= "string" or req.title == "" or type(req.text) ~= "string" or req.text == "" then return false, "no title or text" end
    local two = type(req.b) == "string" and req.b ~= ""
    local a = (type(req.a) == "string" and req.a ~= "") and req.a or nil
    if two and not a then return false, "no words for the first button" end
    local days = math.max(1, math.floor(tonumber(req.days) or (two and CONFIG.ANSWER_WITHIN_DAYS or NOTE_DAYS)))
    L.asked = type(L.asked) == "table" and L.asked or {}
    L.asked[#L.asked + 1] = { id = req.id, key = req.key, title = req.title, text = req.text, a = a, b = two and req.b or nil, follows = req.follows == true, days = days }
    S.dirty = true
    return true, "queued"
end
-- told to the asker, from the tick only
function HQ.choiceTold(id, key, choice, day)
    S.dirty = true
    if API and API.emit then pcall(API.emit, "events.answered", { id = id, key = key, choice = choice, day = day }) end
end
-- one request raised the deck's way (its words written, the director's raise, L.pending). The asker's words are
-- already in the player's language, so they go into every column, as a raised event's do.
function HQ.choiceRaise(w, L, day, q)
    local two = type(q.b) == "string" and q.b ~= ""
    local tag = two and HQ.CHOICE_TAG or NOTE
    local title, text = tostring(q.title), tostring(q.text)
    local words = nil
    if two then words = eventWords({ tag = tag, title = title, text = text, la = tostring(q.a), lb = q.b })
    else words = { { NOTE, title }, { NOTE .. "_descr", text }, { NOTE .. "_ok", (type(q.a) == "string" and q.a ~= "") and q.a or wordsAll("So be it") } } end
    pcall(writeWords, words)
    if S.answers then S.answers[tag] = nil end
    S.dirty = true
    if raise(w, tag) then
        L.pending = { kind = "choice", tag = tag, day = day, title = title, words = words, asker = q.id, key = q.key,
            days = math.max(1, math.floor(tonumber(q.days) or (two and CONFIG.ANSWER_WITHIN_DAYS or NOTE_DAYS))), one = (not two) or nil }
        S.raised = (S.raised or 0) + 1
        return true
    end
    logEvent(L, day, "the director would not raise the card " .. tostring(q.id) .. " asked for (" .. title .. ")")
    HQ.choiceTold(q.id, q.key, "unshown", day)
    return false
end
-- The first request that waits of the kind wanted (one that follows a click, or one that waits for a turn), taken out
-- of the list. An entry that is no request (a damaged record) is thrown out on the way and never shown.
function HQ.choiceTake(L, follows)
    local i = 1
    while type(L.asked) == "table" and i <= #L.asked do
        local q = L.asked[i]
        if not (type(q) == "table" and q.id ~= nil and q.key ~= nil and type(q.title) == "string" and type(q.text) == "string") then HQ.choiceDrop(L, i)
        elseif (q.follows == true) == follows then HQ.choiceDrop(L, i); return q
        else i = i + 1 end
    end
    return nil
end
-- From the tick, while no message waits: the first request that follows the player's own click. True when raised.
function HQ.choiceFollow(w, L, day)
    local q = HQ.choiceTake(L, true)
    if not q then return false end
    return HQ.choiceRaise(w, L, day, q)
end
-- From the tick, when the deck's own turn has come: the first request that waits for it takes the turn. The deck's
-- next day is set as the deck sets it, and the deck draws nothing. True when the turn was taken (raised or not: a
-- card the director would not raise has had the turn, as an event of the deck has).
function HQ.choiceTurn(w, L, day, level)
    local q = HQ.choiceTake(L, false)
    if not q then return false end
    L.next = nextDay(level .. day, day)
    S.dirty = true
    HQ.choiceRaise(w, L, day, q)
    return true
end
-- From the tick, before anything else is settled: a card its asker took back while it was shown is put away (nothing
-- is told: the asker knows).
function HQ.choiceBack(w, L, day)
    local p = L.pending
    if not (type(p) == "table" and p.kind == "choice" and p.back) then return end
    L.pending = nil
    HQ.rec(L).calm = day
    retire(w, p.tag)
    if S.answers then S.answers[p.tag] = nil end
    S.dirty = true
end
-- The three above as the tick calls them: guarded, as the hunger quests are, because a failure here must never stop
-- the village events' own tick. Whatever was asked for is then dropped (never tried again every tick; an asker that
-- still wants its card asks again) and the failure is kept in words for the status.
function HQ.choiceTry(what, w, L, day, level)
    local ok, r = pcall(HQ[what], w, L, day, level)
    if ok then return r end
    S.choiceError = "day " .. tostring(day) .. ": " .. tostring(r)
    L.asked = nil
    S.dirty = true
    return false
end
-- for the status: plain words
function HQ.choiceWords(L)
    local bits = {}
    local p = L.pending
    if type(p) == "table" and p.kind == "choice" then
        bits[#bits + 1] = tostring(p.asker) .. " (" .. tostring(p.key) .. "): " .. (p.back and "taken back, put away at the next look" or ((p.seen and "shown since day " or "raised, not on the screen yet, on day ") .. tostring(p.day)))
    end
    for _, q in ipairs(type(L.asked) == "table" and L.asked or {}) do
        if type(q) == "table" then
            bits[#bits + 1] = tostring(q.id) .. " (" .. tostring(q.key) .. "): " .. (q.follows and "follows your answer, shown as soon as nothing waits" or "waits for the events' next turn and takes it")
        end
    end
    if S.choiceError then bits[#bits + 1] = "last failure: " .. tostring(S.choiceError) end
    return #bits > 0 and table.concat(bits, "; ") or "none"
end

-- ---------------------------------------------------------------- every few seconds
local function windowOf(p)
    if p.kind == "note" then return NOTE_DAYS elseif p.kind == "rescue" then return RESCUE_ANSWER_DAYS
    elseif p.kind == "lean" then return LEAN_ANSWER_DAYS elseif p.kind == "party" then return PARTY_ANSWER_DAYS
    elseif p.kind == "choice" then return math.max(1, tonumber(p.days) or (p.one and NOTE_DAYS or CONFIG.ANSWER_WITHIN_DAYS)) end
    return CONFIG.ANSWER_WITHIN_DAYS
end
local function tick()
    if not CONFIG.ENABLED then
        S.offTicks = (S.offTicks or 0) + 1
        if S.offTicks % 10 == 1 then pcall(rescueRelease) end      -- workplaces the rescue paused are woken
        return
    end
    S.ticks = (S.ticks or 0) + 1
    registerHooks()
    if S.ticks % 2 == 1 then return end
    local w = world()
    local key = w and w.meName or "no game"
    if CONFIG.BUILD_ROWS and (not S.rowsOk or S.rowsWorld ~= key or S.ticks % 200 == 0) then
        local ok, done, why = pcall(ensureRows)
        if not ok then S.rowsOk = false; S.rowError = tostring(done)
        elseif not done then S.rowsOk = false; S.rowError = why
        else S.rowError = nil; S.rowsWorld = key end
    end
    if not w or not (CONFIG.RAISE and S.rowsOk) then return end
    local level = Bridge.levelName()
    local L = levelData(level)
    local day = w.day

    -- a newly loaded game: put back the words of whatever is waiting for an answer
    if S.wordsWorld ~= key then
        S.wordsWorld = key
        if L.pending and L.pending.words then pcall(writeWords, L.pending.words) end
        if type(L.wx) == "table" and L.wx.words then pcall(writeWords, L.wx.words) end
    end
    pcall(weatherLane, w, L, day)
    local okr, er = pcall(rescueTick, w, L, day)
    if not okr then S.rescueError = tostring(er) end
    -- the hunger quests' work under way: the hunting party's walk, and the end of lean times once food is back
    local okh, eh = pcall(HQ.partyTick, w, L, day)
    if not okh then S.hungerError = tostring(eh) end
    local okd, ed = pcall(HQ.leanDaily, w, L, day)
    if not okd then S.hungerError = tostring(ed) end
    local okg, eg = pcall(guestsDaily, w, L, day)
    if not okg then S.guestError = tostring(eg) end
    HQ.choiceTry("choiceBack", w, L, day)     -- a card another plugin asked for and took back while it was shown: put away

    local p = L.pending
    if p then
        hookMessage()                   -- while a message of ours is up: clear the game's tooltip on it
        pcall(sweepMessages)
        local shown, accepted = questState(w, p.tag)
        local heard = S.answers and S.answers[p.tag] or nil
        if shown and p.kind == "choice" and not p.seen then S.dirty = true end     -- (written down at once: its asker is told "shown" from this, also after a load)
        if shown then p.seen = true end
        if not p.seen then
            if day - (p.day or day) >= 2 then
                L.pending = nil; HQ.rec(L).calm = day; S.dirty = true; logEvent(L, day, "an event could not be shown (" .. tostring(p.tag) .. ")")
                if p.kind == "choice" then HQ.choiceTold(p.asker, p.key, "unshown", day) end     -- its asker is told (it may ask again)
            end
        elseif not (accepted or heard) and day - (p.day or day) > windowOf(p) then
            -- never answered: silence settles it (its text said what silence would bring)
            L.pending = nil; S.dirty = true
            HQ.rec(L).calm = day
            retire(w, p.tag)
            if S.answers then S.answers[p.tag] = nil end
            if p.kind == "note" then
                logEvent(L, day, tostring(p.title) .. ": the news was never read.")
            elseif p.kind == "rescue" then
                rescueLapsed(L, day, p)
            elseif p.kind == "lean" or p.kind == "party" then
                logEvent(L, day, tostring(p.title) .. ": no answer was given; " .. tostring(p.silentWords) .. ".")
            elseif p.kind == "choice" then
                HQ.choiceTold(p.asker, p.key, "silent", day)      -- another plugin's card: what silence brings is its asker's to settle
            elseif type(p.silent) == "table" and next(p.silent) ~= nil then
                local o, text, how = p.silent, p.silentText, ""
                if o.chance then
                    local good = unit(level .. p.tag .. tostring(p.day) .. "silent") < (tonumber(o.chance.p) or 0.5)
                    text = good and o.chance.goodText or o.chance.badText
                    how = good and " It went well" or " It went badly"
                    o = good and o.chance.good or o.chance.bad
                end
                local did = apply(w, o)
                -- an event settled "as if you chose the second answer" has no text of its own: say which answer it was
                local said = (type(text) == "string" and text ~= "") and text or (capFirst(tostring(p.silentWords or "")) .. ".")
                text = tr("No answer was given. {text}", { text = said }) .. (#did > 0 and (" (" .. table.concat(did, ", ") .. ")") or "")
                L.notes[#L.notes + 1] = { title = p.title, text = text }
                logEvent(L, day, tostring(p.title) .. ": no answer was given, " .. tostring(p.silentWords) .. "." .. how .. (#did > 0 and (": " .. table.concat(did, ", ")) or "") .. ".")
                S.silenced = (S.silenced or 0) + 1
            else
                logEvent(L, day, tostring(p.title) .. ": no answer was given; the chance passed.")
            end
        elseif accepted or heard then
            -- answered: the first answer accepts (the event is then among the quests), the second refuses
            local first = accepted or heard == "a"
            L.pending = nil
            S.dirty = true
            HQ.rec(L).calm = day
            if S.answers then S.answers[p.tag] = nil end
            retire(w, p.tag)
            if p.kind == "note" then
                -- nothing more: the outcome was already applied when the gamble was settled
            elseif p.kind == "rescue" then
                rescueAnswer(w, L, p, first, day)
                S.settled = (S.settled or 0) + 1
            elseif p.kind == "lean" or p.kind == "party" then
                local okq, eq = pcall(HQ.answer, w, L, p, first, day)
                if not okq then S.hungerError = tostring(eq); logEvent(L, day, tostring(p.title) .. ": your answer could not be carried out (" .. tostring(eq) .. ").") end
                S.settled = (S.settled or 0) + 1
            elseif p.kind == "choice" then
                -- another plugin's card: nothing is applied here, its asker is told which button it was (news: the one)
                HQ.choiceTold(p.asker, p.key, (p.one or first) and "a" or "b", day)
                S.settled = (S.settled or 0) + 1
            else
                local o = first and p.a or p.b
                local label = first and p.la or p.lb
                if not affordable(w, o) then
                    -- the silver (or the wealth) went elsewhere between the asking and the answer: nothing is
                    -- taken and nothing given, and the player is told so
                    L.notes[#L.notes + 1] = { title = p.title, text = tr("When it came to paying, the means were no longer there. Nothing came of it.") }
                    logEvent(L, day, p.title .. ": you chose \"" .. label .. "\", but could no longer pay for it. Nothing happened.")
                elseif o.chance then
                    local good = unit(level .. p.tag .. tostring(p.day)) < (tonumber(o.chance.p) or 0.5)
                    local did = apply(w, o)          -- what the answer costs whatever comes of it (wx_relief's -10 Silver)
                    for _, d in ipairs(apply(w, good and o.chance.good or o.chance.bad)) do did[#did + 1] = d end
                    -- the outcome with what it really did (a cost cut down to what the treasury held shows as such)
                    L.notes[#L.notes + 1] = { title = p.title, text = tostring(good and o.chance.goodText or o.chance.badText or "") .. (#did > 0 and (" (" .. table.concat(did, ", ") .. ")") or "") }
                    logEvent(L, day, p.title .. ": you chose \"" .. label .. "\". It went " .. (good and "well" or "badly") .. (#did > 0 and (": " .. table.concat(did, ", ")) or "") .. ".")
                else
                    local did = apply(w, o)
                    if o.guests then startGuests(w, L, day, o.guests, p.title) end
                    if o.later and (o.later.wealth or 0) ~= 0 then
                        L.later = type(L.later) == "table" and L.later or {}
                        L.later[#L.later + 1] = { day = day + o.later.days, wealth = o.later.wealth, title = p.title }
                        did[#did + 1] = tr("{n} Regional Wealth in {d} days", { n = signed(o.later.wealth), d = o.later.days })
                    end
                    logEvent(L, day, p.title .. ": you chose \"" .. label .. "\"" .. (#did > 0 and (": " .. table.concat(did, ", ")) or "") .. ".")
                end
                S.settled = (S.settled or 0) + 1
            end
        end
    elseif HQ.choiceTry("choiceFollow", w, L, day) then
        -- a card another plugin asked for, the next page of the matter the player has just answered: shown at once
    elseif rescueDue(L, day) then
        -- a dead end: the rescue comes before anything else, whatever the spacing, season or size
        local ok, er = pcall(rescueRaise, w, L, day)
        if not ok then S.rescueError = tostring(er); rescueOf(L).next = day + 1; S.dirty = true end
    elseif #L.notes > 0 then
        -- tell how a gamble fell out
        local n = table.remove(L.notes, 1)
        local words = noteWords(n.title, n.text)
        pcall(writeWords, words)
        if S.answers then S.answers[NOTE] = nil end
        if raise(w, NOTE) then L.pending = { kind = "note", tag = NOTE, day = day, title = n.title, words = words } end
        S.dirty = true
    elseif (function()
            if type(L.battle) ~= "table" then return false end           -- nearly always: no battle is remembered
            local oks, raised = pcall(HQ.spoilsTry, w, L, day)
            if not oks then S.spoilsError = tostring(raised); L.battle = nil; S.dirty = true end   -- never tried again every tick
            return oks and raised
        end)() then
        -- "Spoils of war" was raised: a battle won a few days ago, searched before the hunger quests and the deck
    elseif (function() local okq, raised = pcall(HQ.tryRaise, w, L, day); if not okq then S.hungerError = tostring(raised) end; return okq and raised end)() then
        -- a hunger quest ("Lean times" or "The hunting party") was raised: checked once a game day, before the deck
    else
        if not L.next then L.next = nextDay(level .. "first", day); S.dirty = true end
        -- (a card another plugin asked for takes the deck's turn when one waits: HQ.choiceTurn; the deck then draws nothing)
        if day >= L.next and w.people >= CONFIG.MIN_PEOPLE and not HQ.choiceTry("choiceTurn", w, L, day, level) then
            local s = clamp(w.people / 40, 0.5, 4) * CONFIG.SCALE
            local hasRetinue = Bridge.retinueUnits ~= nil and #(Bridge.retinueUnits() or {}) > 0
            local hasLords = #lordsOf(w) > 0
            local cal = type(L.calamity) == "table" and L.calamity or nil
            -- has = { building types }: the event is about a building, and comes only where one stands finished
            -- (the buildings are looked through once, and only when such an event is in the draw)
            local built = nil
            local function standing(e)
                if type(e.has) ~= "table" then return true end
                if not built then
                    local okT, T = pcall(townOf, w)
                    built = okT and type(T) == "table" and T.built or {}
                end
                for _, t in ipairs(e.has) do if (built[t] or 0) > 0 then return true end end
                return false
            end
            local ev = choose(L, level .. day, day, w.month, hasRetinue, hasLords, function(e) return standing(e) and affordable(w, render(e.a, s)) and affordable(w, render(e.b, s)) end, cal)
            L.next = nextDay(level .. day, day)
            S.dirty = true
            if ev and ev.needs == "calamity" and cal then cal.spent = (tonumber(cal.spent) or 0) + 1 end
            if ev then
                local pr = prepare(ev, s, { silver = silverOf(w), wealth = wealthOf(w), influence = tonumber(w.me.influence) or 0, favour = tonumber(w.me.kingsFavour) or 0, food = foodInStore(w), homes = freeHomes(w),
                    fits = function(item) return item ~= nil and storeFor(w, inGranary(item)) ~= nil end }, cal)
                -- news that has no message of its own (the hunting party home, a payment come in) is told here, in passing
                local passing = type(L.passing) == "table" and #L.passing > 0
                if passing then pr.text = pr.text .. tr("{br}{br}Meanwhile: {news}", { news = table.concat(L.passing, " ") }) end
                local words = eventWords(pr)
                pcall(writeWords, words)
                L.last[ev.id] = day                           -- raised or not: this one has had its turn
                if S.answers then S.answers[pr.tag] = nil end
                if raise(w, pr.tag) then
                    pr.kind, pr.day, pr.words = "event", day, words
                    L.pending = pr
                    if passing then L.passing = nil end          -- told
                    S.raised = (S.raised or 0) + 1
                else logEvent(L, day, "the director would not raise " .. pr.title) end
            end
        end
    end
    -- payments promised for later (michaelmas_rent b): paid on their day, into the log (no message of their own)
    if type(L.later) == "table" and #L.later > 0 then
        for i = #L.later, 1, -1 do
            local due = L.later[i]
            if type(due) ~= "table" then table.remove(L.later, i)
            elseif day >= (tonumber(due.day) or 0) then
                table.remove(L.later, i)
                local did = apply(w, { wealth = tonumber(due.wealth) or 0 })
                logEvent(L, day, tostring(due.title) .. ": the payment promised for this day came in" .. (#did > 0 and (": " .. table.concat(did, ", ")) or "") .. ".")
                if #did > 0 then                              -- and told in passing by the next event (no message of its own)
                    L.passing = type(L.passing) == "table" and L.passing or {}
                    if #L.passing < 3 then
                        L.passing[#L.passing + 1] = tr("The payment put off earlier ({title}) has come in: {list}.", { title = tostring(due.title), list = table.concat(did, ", ") })
                    end
                end
                S.dirty = true
            end
        end
    end
    if S.dirty then save() end
end

-- ---------------------------------------------------------------- the waiting bar
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below; while a
-- part is not proven it runs only from a manual step (events_step, one step a request), never by itself.
--
-- The owner's game, 2026-12-13: two village events lapsed unanswered in one afternoon, because nothing showed them
-- running out. A message of ours waits as a closed scroll and is settled by silence after its days (windowOf).
-- What this adds: while a message of the village events waits, a small card in the list at the top left of the
-- screen names it and carries a bar that shrinks with the days it has left. No popup, no letter, no scroll, no line in
-- the player's log, and no click: it is only looked at.
--
-- How (another mod's way, knowledge\techniques\progress-bar-in-the-claims-list.md; our own code): the card is the one
-- the game itself shows while a region is being claimed, currentClaimingWidget_C, made with
-- WidgetBlueprintLibrary:Create (the traders' and the claims plugin's call, new for this class) and hung into the
-- main screen's claimsAndChallenges_VB. Its title block takes the event's name, the line under it the days left, its
-- ProgressBar_118 the share of the waiting time that is left. Its claim parts are put away.
--
-- What waits comes from this plugin's own records and nothing else: L.pending (the deck's events, the rescue, the
-- hunger quests, "Spoils of war", a card another plugin asked for with "events.choice": the Tales come that way) and
-- L.wx (the weather news, a lane of its own). So at most two bars, and after a load they are made again from the
-- records of the save that was loaded. A card is never kept in a variable: its path is, and it is looked up each time.
--
-- The game empties its list of claims regularly (the other mod's finding; it re-adds its card every frame). Here a
-- look every 3 seconds, on the plugin's own timer, does one hashed lookup and one GetParent for each bar; a card that
-- hangs nowhere is hung in again (the same card: nothing is made anew unless the game has thrown it away). The texts
-- and the fill are written again only when the day, the name or the fill changed, or the game wrote its own. No work
-- in a frame. The price: a bar the game took out can be missing for up to 3 seconds.
--
-- NOT A CLAIM, for the claims plugin and for the player:
--   * It hangs only in claimsAndChallenges_VB, the outer list. The claims plugin reads the children of
--     currentClaims_VB and nothing else (its look), so it never meets our card. There is no fallback to the inner list.
--   * It names no Region. Should it ever stand among real claims, the claims plugin finds "the card names no region",
--     so no lord, and it neither dresses nor asks a card without a lord. BAR.card takes a card for ours only while its
--     Region is empty, so a real claim's card is never touched, moved or removed from here.
--   * Any plugin can ask: the service "events.isWaitBar"(path) answers true for a card of ours.
--   * For the player: no flag, no buttons, the event's name where a region's name would stand, and "days left to
--     answer" under it.
-- A CLICK DOES NOTHING: the card is set HitTestInvisible (SetVisibility(3): neither it nor anything in it takes the
-- mouse, a click goes through to the map), its row of claim options and its three buttons are collapsed, and the
-- three buttons are disabled as well. The card's one bound click (the challenge button, which would act on a Region
-- the card does not have) can so not be reached. Each look checks that the card is still deaf and the row still
-- collapsed and puts both back if the game changed them; a card that cannot be made deaf is taken out at once.
--
-- What is not known until somebody looks in the game (each line is one switch of PROVEN):
--   make    WidgetBlueprintLibrary:Create of a claim card that names no region: does its own Construct mind? And the
--           writes that make it quiet: SetVisibility on the card and its parts, SetIsEnabled(false) on its buttons.
--   hang    claimsAndChallenges_VB:AddChildToVerticalBox(card): where it stands, how it looks; and hanging the same
--           card in again after the game took it out (how often does the game empty that list?).
--   fill    SetText on regionName_txt and Claiming_txt, SetPercent on ProgressBar_118: do they stay, or does the
--           card's own updateProgress / UpdateContent write its own back (the look step and the status say)?
--   box     SetVisibility(4) on claimsAndChallenges_VB when the game has it collapsed (it may, while no claim is up),
--           and putting its old value back once our last bar is gone and no real claim is up.
--   remove  RemoveFromParent() on our card.
-- (2026-12-13 18:00, watched in play and SEEN ON THE SCREEN, save Foothills: bar_once made the card and hung it; it
-- stands at the top LEFT of the screen, under the top bar, in the game's own lettering, with no flag and no buttons.
-- bar_set changed its name, line and fill; after 45 seconds the game had neither taken it out nor written over it.
-- bar_undo took it out and the list read as before. So: make, hang, fill, remove = true. box was not met: with no
-- claim up the game had the list on show (it read 4), so there was nothing to show. 18:27 and 18:34: two real bars
-- seen on the screen, "Midsummer fires, 26 days left to answer" and "Lammas, 2 days left to answer". It no longer holds the bars
-- back: should the list ever read collapsed, showBox does its one SetVisibility and says so in the log.)
local PROVEN = { make = true, hang = true, fill = true, box = false, remove = true }
local BAR = {
    SWITCHES = { "make", "hang", "fill", "box", "remove" },
    MAX = 2,                    -- at most this many bars at a time
    NEWS = true,                -- a bar also for news with one button (how a gamble fell out, weather news, a card of
                                -- news another plugin asked for): it lapses unread after its days. false: choices only
    TITLE_MAX = 48,             -- a longer name is cut (bytes; never inside a letter)
    MAX_FAILS = 3,              -- making or hanging a card is given up for this run after so many failures
    SAY_MAX = 30,               -- lines the bars write to the log by themselves in one run (a step always writes its lines)
    LOOK_MAX = 12,              -- children of a list the look step reads
    MAIN = "MainUICPP_C",       -- the game's main screen (CXXHeaderDump\MainUICPP.hpp)
    BOX = "claimsAndChallenges_VB", INNER = "currentClaims_VB", BOX_CLASS = "VerticalBox",
    CARD = "/Game/UI/HUD/currentClaimingWidget.currentClaimingWidget_C", CARD_CLASS = "currentClaimingWidget_C",
    CARD_KIND = "WidgetBlueprintGeneratedClass",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary", LIB_CLASS = "WidgetBlueprintLibrary",
    TITLE = "regionName_txt", LINE = "Claiming_txt", FILL = "ProgressBar_118", FLAG = "claim_Flag",
    OPTIONS = "claimResolveOptions",
    -- the card's claim parts, collapsed: the row of options first, then what stands in it
    OFF = { { "claimResolveOptions", "HorizontalBox" }, { "Button_InitChallenge", "Button" }, { "Button_KingFavour", "Button" },
        { "Button_Negotiate", "Button" }, { "naviBtn_InitChallenge", "MD_NaviAutoButton_C" }, { "naviBtn_kingfavour", "MD_NaviAutoButton_C" },
        { "naviBtn_negotiate", "MD_NaviAutoButton_C" } },
    BUTTONS = { "Button_InitChallenge", "Button_KingFavour", "Button_Negotiate" },
    -- the claimant's flag: "collapsed" (gone, the texts move up to its place), "hidden" (gone, its place stays empty),
    -- "keep" (left as the game draws it). The watched test may try each: events_step { step = "bar_once", flag = ... }
    FLAG_HOW = "collapsed", FLAG_VIS = { collapsed = 1, hidden = 2 },
    DEAF = 3, SHOWN = 4, COLLAPSED = 1, HIDDEN = 2,     -- ESlateVisibility (CXXHeaderDump\UMG_enums.hpp)
    set = {},                   -- the plugin's own settings (WAIT_BAR): given when the plugin starts
}
-- plain values only, this game run: cards = { pending = { path, tag, since, title, line, pct, hung, wrote }, wx = ... },
-- test (the manual steps' bar), mainPath, boxWas (the list's visibility before we showed it), counters, lastError
S.bar = type(S.bar) == "table" and S.bar or {}
S.bar.cards = type(S.bar.cards) == "table" and S.bar.cards or {}

function BAR.proven()
    for _, k in ipairs(BAR.SWITCHES) do if k ~= "box" and PROVEN[k] ~= true then return false end end
    return true
end
-- (S.bar.try: the step bars_try, a watched run of the bars before they are marked proven; until the game is closed)
function BAR.ready() return BAR.proven() or S.bar.try == true end
function BAR.acting() return CONFIG.ENABLED == true and BAR.set.WAIT_BAR ~= false and BAR.ready() end
function BAR.say(text)
    local B = S.bar
    B.lastCall = os.date("%H:%M:%S ") .. tostring(text)
    if B.loud or (B.said or 0) < BAR.SAY_MAX then
        if not B.loud then B.said = (B.said or 0) + 1 end
        note("waiting bar: " .. tostring(text))
    end
end
function BAR.fail(where, e)
    S.bar.lastError = os.date("%H:%M:%S ") .. where .. ": " .. tostring(e)
end

-- ---- what waits, from the records alone (no game object comes in here)
function BAR.cut(s)
    if #s <= BAR.TITLE_MAX then return s end
    local i = BAR.TITLE_MAX
    while i > 1 do
        local b = s:byte(i + 1)
        if not (b and b >= 128 and b < 192) then break end       -- (the next byte begins a letter: cut here)
        i = i - 1
    end
    return s:sub(1, i) .. "..."
end
function BAR.line(n, news)
    if news then
        if n <= 0 then return tr("Last day to read") elseif n == 1 then return tr("1 day left to read") end
        return tr("{n} days left to read", { n = n })
    end
    if n <= 0 then return tr("Last day to answer") elseif n == 1 then return tr("1 day left to answer") end
    return tr("{n} days left to answer", { n = n })
end
-- L: this map's records; day: today; answers: the clicks heard and not yet settled (S.answers). Gives, top to bottom,
--   { slot = "pending" | "wx", tag, since (the day it was raised), title, left (whole days), window, pct (0..1), line, news }
-- A message is listed once the game shows it (seen) and until it is answered, taken back, or its days are over: the
-- same days windowOf gives the tick, so the bar is empty on the last day and gone when the tick settles it by silence.
function BAR.waiting(L, day, answers)
    local out = {}
    if type(L) ~= "table" or not tonumber(day) then return out end
    answers = type(answers) == "table" and answers or {}
    local function add(slot, p, window, news)
        if type(p) ~= "table" or p.seen ~= true or p.back or answers[p.tag] ~= nil then return end
        if (news and not BAR.NEWS) or #out >= BAR.MAX then return end
        window = math.max(1, tonumber(window) or 1)
        local since = tonumber(p.day) or day
        local left = window - (day - since)
        if left < 0 then return end
        local title = tostring(p.title or "")
        if title == "" then title = tr("A village matter") end
        out[#out + 1] = { slot = slot, tag = tostring(p.tag), since = since, title = BAR.cut(title), left = math.floor(left), window = window,
            pct = math.floor(clamp(left / window, 0, 1) * 1000 + 0.5) / 1000, line = BAR.line(math.floor(left), news), news = news }
    end
    local p = L.pending
    if type(p) == "table" then add("pending", p, windowOf(p), p.kind == "note" or (p.kind == "choice" and p.one == true)) end
    add("wx", L.wx, NOTE_DAYS, true)
    return out
end
-- this map's records, read only (nothing is made for a map that has none)
function BAR.record()
    local d = data()
    local L = d.levels[Bridge.levelName()]
    return type(L) == "table" and L or nil
end

-- ---- what touches the game (each call guards itself; a class is checked by the object's own full name first)
function BAR.nameOf(o)
    local ok, full = pcall(function() return o:GetFullName() end)
    if not ok or type(full) ~= "string" then return nil, nil end
    return full:match("^(%S+)"), full:match("^%S+%s+(.+)$")
end
-- a field of a game object that holds another object (of that class, when one is named), or nil
function BAR.part(o, field, class)
    local x = nil
    pcall(function() local v = o[field]; if valid(v) then x = v end end)
    if x and class and BAR.nameOf(x) ~= class then return nil end
    return x
end
function BAR.vis(w)
    if not w then return nil end
    local ok, v = pcall(function() return w:GetVisibility() end)
    return ok and tonumber(v) or nil
end
function BAR.parentOf(w)
    local p = nil
    pcall(function() local x = w:GetParent(); if valid(x) then p = x end end)
    return p
end
-- the main screen: by its remembered path, else the first one found (the claims plugin's way)
function BAR.main()
    local B = S.bar
    local m = findPath(B.mainPath)
    if m then return m end
    B.mainPath = nil
    local ok, f = pcall(FindFirstOf, BAR.MAIN)
    if not (ok and valid(f)) then return nil end
    local cls, path = BAR.nameOf(f)
    if cls ~= BAR.MAIN or not path or path:find("Default__", 1, true) then return nil end
    B.mainPath = path
    return f
end
-- the list our cards hang in: the outer one, and only as a VerticalBox. Never the inner list of real claims.
function BAR.box(main) return main and BAR.part(main, BAR.BOX, BAR.BOX_CLASS) or nil end
-- the card a record names, or nil: found by its path, of the card's class, and naming no region (a card with a
-- Region is a claim of the game's and is never ours)
function BAR.card(rec)
    local w = type(rec) == "table" and findPath(rec.path) or nil
    if not w or BAR.nameOf(w) ~= BAR.CARD_CLASS then return nil end
    if BAR.part(w, "Region") then return nil end
    return w
end
-- for other plugins ("events.isWaitBar"): is the widget at this path a waiting bar of ours?
function BAR.isOurs(path)
    if type(path) ~= "string" then return false end
    for _, rec in pairs(S.bar.cards) do if rec.path == path then return true end end
    return type(S.bar.test) == "table" and S.bar.test.path == path
end
-- The card made quiet: deaf to the mouse, its claim parts collapsed, its buttons disabled, its flag put away.
-- Returns true when it cannot be clicked (the card deaf, the row of options collapsed, every button there is
-- disabled), and what failed, in words.
function BAR.quiet(w, flag)
    local failed, safe = {}, true
    local function try(what, must, fn)
        local ok, e = pcall(fn)
        if not ok then failed[#failed + 1] = what .. ": " .. tostring(e); if must then safe = false end end
    end
    BAR.say("SetVisibility(3) on the card, SetVisibility(1) on its claim parts, SetIsEnabled(false) on its buttons")
    try("card", true, function() w:SetVisibility(BAR.DEAF) end)
    for _, f in ipairs(BAR.OFF) do
        local x = BAR.part(w, f[1], f[2])
        if x then try(f[1], f[1] == BAR.OPTIONS, function() x:SetVisibility(BAR.COLLAPSED) end)
        else failed[#failed + 1] = f[1] .. ": not there as a " .. f[2]; if f[1] == BAR.OPTIONS then safe = false end end
    end
    for _, f in ipairs(BAR.BUTTONS) do
        local x = BAR.part(w, f, "Button")
        if x then try(f .. " disabled", true, function() x:SetIsEnabled(false) end) end
    end
    local fv = BAR.FLAG_VIS[flag or BAR.FLAG_HOW]
    if fv then
        local x = BAR.part(w, BAR.FLAG, "Image")
        if x then try(BAR.FLAG, false, function() x:SetVisibility(fv) end) end
    end
    if BAR.vis(w) ~= BAR.DEAF then safe = false; failed[#failed + 1] = "the card does not read as deaf after the call" end
    return safe, failed
end
-- a new card: WidgetBlueprintLibrary:Create(pc, currentClaimingWidget_C, pc), made quiet before it hangs anywhere.
-- Returns the card and its path, or nil and why. The class is only looked up: it is never loaded from here.
function BAR.make(flag)
    local lib, cls = findPath(BAR.LIB), findPath(BAR.CARD)
    if not (cls and BAR.nameOf(cls) == BAR.CARD_KIND) then return nil, "the game's claim card class is not in memory (" .. BAR.CARD .. ")" end
    if not (lib and BAR.nameOf(lib) == BAR.LIB_CLASS) then return nil, "no widget library" end
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (okp and valid(pc)) then return nil, "no player controller" end
    BAR.say("WidgetBlueprintLibrary:Create(pc, currentClaimingWidget_C, pc)")
    local ok, w = pcall(function() return lib:Create(pc, cls, pc) end)
    if not (ok and valid(w)) then return nil, "Create gave nothing" .. (ok and "" or (": " .. tostring(w))) end
    local cn, path = BAR.nameOf(w)
    if cn ~= BAR.CARD_CLASS or not path then return nil, "Create gave a " .. tostring(cn) end
    S.bar.made = (S.bar.made or 0) + 1
    local safe, failed = BAR.quiet(w, flag)
    if not safe then return nil, "the new card could not be made quiet (" .. table.concat(failed, "; ") .. "): it is not hung anywhere" end
    return w, path
end
function BAR.hang(box, w, again)
    BAR.say(BAR.BOX .. ":AddChildToVerticalBox(card)" .. (again and " again (the card hung nowhere)" or ""))
    local ok, e = pcall(function() box:AddChildToVerticalBox(w) end)
    if not (ok and BAR.parentOf(w)) then return false, ok and "AddChildToVerticalBox left the card hanging nowhere" or ("AddChildToVerticalBox failed: " .. tostring(e)) end
    S.bar.hung = (S.bar.hung or 0) + 1
    return true
end
-- the name, the line under it and the fill. Each text only on a field whose object says it is a TextBlock.
function BAR.write(w, title, line, pct)
    local t, l, f = BAR.part(w, BAR.TITLE, "TextBlock"), BAR.part(w, BAR.LINE, "TextBlock"), BAR.part(w, BAR.FILL, "ProgressBar")
    if not (t and l and f) then return false, "the card lacks " .. (not t and BAR.TITLE or (not l and BAR.LINE or BAR.FILL)) end
    BAR.say("SetText(\"" .. title .. "\") on " .. BAR.TITLE .. ", SetText(\"" .. line .. "\") on " .. BAR.LINE .. ", SetPercent(" .. pct .. ") on " .. BAR.FILL)
    local ok, e = pcall(function()
        t:SetText(FText(title))
        l:SetText(FText(line))
        f:SetPercent(pct + 0.0)
    end)
    if not ok then return false, tostring(e) end
    S.bar.written = (S.bar.written or 0) + 1
    return true
end
-- what a card of ours shows now, as plain values
function BAR.read(w)
    local r = { visibility = BAR.vis(w), hangs = BAR.parentOf(w) ~= nil, options = BAR.vis(BAR.part(w, BAR.OPTIONS)) }
    pcall(function() r.title = BAR.part(w, BAR.TITLE, "TextBlock"):GetText():ToString() end)
    pcall(function() r.line = BAR.part(w, BAR.LINE, "TextBlock"):GetText():ToString() end)
    pcall(function() r.fill = tonumber(BAR.part(w, BAR.FILL, "ProgressBar").Percent) end)
    return r
end
-- the list on show while a bar of ours hangs in it: only when the game has it collapsed or hidden
function BAR.showBox(box)
    local v = BAR.vis(box)
    if v ~= BAR.COLLAPSED and v ~= BAR.HIDDEN then return false end
    local B = S.bar
    if B.boxWas == nil then B.boxWas = v end
    BAR.say(BAR.BOX .. ":SetVisibility(4) (it read " .. v .. ")")
    local ok, e = pcall(function() box:SetVisibility(BAR.SHOWN) end)
    if not ok then BAR.fail("show the list", e); return false end
    B.boxShown = (B.boxShown or 0) + 1
    return true
end
-- our last bar is gone: the list as it was, but only if it still reads as we set it and no real claim is up
function BAR.boxBack(main)
    local B = S.bar
    local was = B.boxWas
    B.boxWas = nil
    local box = BAR.box(main)
    if was == nil or not box or BAR.vis(box) ~= BAR.SHOWN then return false end
    local inner, n = BAR.part(main, BAR.INNER, BAR.BOX_CLASS), nil
    if inner then pcall(function() n = tonumber(inner:GetChildrenCount()) end) end
    if n ~= 0 then return false end
    BAR.say(BAR.BOX .. ":SetVisibility(" .. was .. ") (as it was before the first bar)")
    return pcall(function() box:SetVisibility(was) end) == true
end
-- a card of ours out of the list (only ours: BAR.card; only when it hangs somewhere)
function BAR.take(rec, why)
    local w = BAR.card(rec)
    if not (w and BAR.parentOf(w)) then return false end
    BAR.say("RemoveFromParent() on the card of \"" .. tostring(rec.title) .. "\" (" .. tostring(why) .. ")")
    local ok, e = pcall(function() w:RemoveFromParent() end)
    if not ok then BAR.fail("remove", e); return false end
    S.bar.removed = (S.bar.removed or 0) + 1
    return true
end
-- every card of ours out and forgotten (the plugin stops; a save was loaded)
function BAR.dropAll(why)
    local B = S.bar
    local had = next(B.cards) ~= nil or B.test ~= nil
    for slot, rec in pairs(B.cards) do BAR.take(rec, why); B.cards[slot] = nil end
    if B.test then BAR.take(B.test, why); B.testBefore, B.test = B.test, nil end
    if had and B.boxWas ~= nil then
        local main = BAR.main()
        if main then BAR.boxBack(main) else B.boxWas = nil end
    end
end

-- ---- the look, every 3 seconds on the plugin's own timer. Does nothing at all unless the bars are proven and
-- switched on, a card of ours is still up, or a manual step's test bar is watched.
function BAR.watchTest()          -- reads only: what became of the manual steps' bar since it was hung
    local t = S.bar.test
    local w, after = BAR.card(t), os.time() - (tonumber(t.at) or os.time())
    t.looks = (t.looks or 0) + 1
    if not w then
        if not t.goneAfter then t.goneAfter = after end          -- thrown away by the game, or a save was loaded
        return
    end
    local r = BAR.read(w)
    t.now = r
    if r.hangs then t.hungFor = after
    elseif not t.leftAfter then t.leftAfter = after end          -- the game took it out of its list (between two looks)
    if r.hangs and not t.overwrittenAfter and ((r.title ~= nil and r.title ~= t.title) or (r.fill ~= nil and math.abs(r.fill - t.pct) > 0.004)) then
        t.overwrittenAfter = after                               -- the game wrote its own name or fill
    end
    if r.hangs and not t.clickableAfter and (r.visibility ~= BAR.DEAF or r.options ~= BAR.COLLAPSED) then
        t.clickableAfter = after                                 -- the game showed the card's own parts again
    end
end
function BAR.pass()
    local B = S.bar
    if B.stale then
        -- a save was loaded: whatever still hangs is taken out, and the bars are made again from the loaded records
        B.stale = nil
        BAR.dropAll("a save was loaded")
        B.boxWas = nil
    end
    if B.test then BAR.watchTest() end
    local acting = BAR.acting()
    if not acting and next(B.cards) == nil then return end
    -- what waits, from the records: while nothing does and no bar is up, nothing of the game is looked for at all
    local want = {}
    local L = acting and BAR.record() or nil
    if L and (type(L.pending) == "table" or type(L.wx) == "table") then
        local tc = HQ.kept("tc", function() return FindFirstOf("TemporalComponent") end)
        local day = valid(tc) and tonumber(tc.daysTotal) or nil
        if day then want = BAR.waiting(L, day, S.answers) end
    end
    if #want == 0 and next(B.cards) == nil and B.boxWas == nil then return end
    B.passes = (B.passes or 0) + 1
    local main = BAR.main()
    if not main then want = {} end
    local bySlot = {}
    for _, x in ipairs(want) do bySlot[x.slot] = x end
    for slot, rec in pairs(B.cards) do
        local x = bySlot[slot]
        if not x or x.tag ~= rec.tag or x.since ~= rec.since then
            BAR.take(rec, x and "another message waits now" or "it no longer waits")
            B.cards[slot] = nil
        end
    end
    local box = #want > 0 and BAR.box(main) or nil
    if #want > 0 and not box then BAR.fail("the list", "the main screen's " .. BAR.BOX .. " was not found as a " .. BAR.BOX_CLASS) end
    local up = 0
    for _, x in ipairs(box and want or {}) do
        local rec = B.cards[x.slot]
        local w = rec and BAR.card(rec) or nil
        if rec and not w then B.cards[x.slot], rec = nil, nil; B.lost = (B.lost or 0) + 1 end     -- thrown away by the game
        if not rec and (B.failures or 0) < BAR.MAX_FAILS then
            local nw, path = BAR.make()
            if nw then
                rec = { path = path, tag = x.tag, since = x.since }
                B.cards[x.slot], w = rec, nw
            else
                B.failures = (B.failures or 0) + 1
                BAR.fail("make", path)
            end
        end
        if w then
            local fresh = false
            if not BAR.parentOf(w) and (B.failures or 0) >= BAR.MAX_FAILS then
                w = nil                                             -- given up for this run
            elseif not BAR.parentOf(w) then
                local ok, why = BAR.hang(box, w, rec.hung == true)
                if ok then
                    if rec.hung then B.hungAgain = (B.hungAgain or 0) + 1 end
                    rec.hung, fresh = true, true
                else
                    B.failures = (B.failures or 0) + 1
                    BAR.fail("hang", why)
                    w = nil
                end
            end
            local now = (w and not fresh) and BAR.read(w) or nil
            if w and (fresh or now.visibility ~= BAR.DEAF or now.options ~= BAR.COLLAPSED) then
                -- hung in (its own Construct may have run again), or the game showed its parts: quiet again; a card
                -- that cannot be made quiet does not stay
                if not fresh then B.quietedAgain = (B.quietedAgain or 0) + 1 end
                local safe, failed = BAR.quiet(w)
                if not safe then
                    BAR.fail("quiet", table.concat(failed, "; "))
                    B.failures = (B.failures or 0) + 1
                    BAR.take(rec, "it could not be made quiet")
                    B.cards[x.slot], w = nil, nil
                end
            end
            if w then
                up = up + 1
                local fought = now ~= nil and rec.wrote == true and ((now.title ~= nil and now.title ~= rec.title) or (now.fill ~= nil and math.abs(now.fill - rec.pct) > 0.004))
                if fought then B.overwritten = (B.overwritten or 0) + 1 end
                if fresh or fought or not rec.wrote or rec.title ~= x.title or rec.line ~= x.line or rec.pct ~= x.pct then
                    local ok, why = BAR.write(w, x.title, x.line, x.pct)
                    if ok then rec.title, rec.line, rec.pct, rec.wrote = x.title, x.line, x.pct, true
                    else
                        -- a card that does not carry our words would read as a claim of the game's: it does not stay
                        BAR.fail("write", why)
                        B.failures = (B.failures or 0) + 1
                        BAR.take(rec, "its name could not be written")
                        B.cards[x.slot] = nil
                        up = up - 1
                    end
                end
            end
        end
    end
    B.up = up
    if up > 0 then BAR.showBox(box)
    elseif next(B.cards) == nil and B.boxWas ~= nil then
        if main then BAR.boxBack(main) else B.boxWas = nil end
    end
end

-- ---- the manual steps (events_step), for the lead with the player: one step a request
BAR.STEPS = {
    { "look", "reads only: the main screen's two lists of claims (claimsAndChallenges_VB and, inside it, currentClaims_VB): how many children, their classes and visibility; for a claim card whether it names a region, its fill, its texts, and whether it is ours; whether the card's class and the widget library are in memory" },
    { "bar_once", "(go) ONE test bar: Create a claim card, make it quiet, AddChildToVerticalBox on claimsAndChallenges_VB, show that list if the game has it collapsed, write the name \"Test\" and half fill. Args: title, pct (0..1), line, flag (collapsed | hidden | keep). again = true: hang the same test card in again after the game took it out. The 3-second timer then only WATCHES the test bar (reads): how long it hung, whether the game wrote its own texts" },
    { "bar_set", "(go) the test bar's fill and texts written again: pct, title, line (SetPercent, SetText)" },
    { "bar_undo", "(go) the test bar out (RemoveFromParent) and forgotten; the list's visibility as it was, if nothing else hangs in it" },
    { "bars_try", "(go, on = true | false) a watched run: the bars act by themselves for this game run though not marked proven (needs the setting WAIT_BAR on). Only after the four steps above were watched" },
}
function BAR.look()
    local B = S.bar
    local out = { ok = true, step = "look", note = "reads only", cardClassInMemory = findPath(BAR.CARD) ~= nil, widgetLibrary = findPath(BAR.LIB) ~= nil }
    local main = BAR.main()
    if not main then out.ok, out.error = false, "the main screen was not found: is a game running?"; return out end
    local ours = {}
    for slot, rec in pairs(B.cards) do ours[tostring(rec.path)] = slot end
    if B.test then ours[tostring(B.test.path)] = "test" end
    local function list(field)
        local box = BAR.part(main, field)
        if not box then return { found = false } end
        local cls = BAR.nameOf(box)
        local r = { found = true, class = cls, visibility = BAR.vis(box), children = 0, claimCards = 0, ours = 0, list = {} }
        if cls ~= BAR.BOX_CLASS then return r end
        local n = 0
        pcall(function() n = math.floor(tonumber(box:GetChildrenCount()) or 0) end)
        r.children = n
        for i = 0, math.min(n, BAR.LOOK_MAX) - 1 do
            local row = { index = i }
            pcall(function()
                local c = box:GetChildAt(i)
                if not valid(c) then row.class = "(nothing)"; return end
                local cc, cp = BAR.nameOf(c)
                row.class, row.visibility = cc, BAR.vis(c)
                row.name = cp and cp:match("([^%.:]+)$") or nil
                if cc == BAR.CARD_CLASS then
                    r.claimCards = r.claimCards + 1
                    row.namesRegion = BAR.part(c, "Region") ~= nil
                    row.ours = ours[cp or ""] or false
                    if row.ours then r.ours = r.ours + 1 end
                    local now = BAR.read(c)
                    row.title, row.line, row.fill, row.options = now.title, now.line, now.fill, now.options
                elseif cc == BAR.BOX_CLASS then
                    row.children = math.floor(tonumber(c:GetChildrenCount()) or 0)
                end
            end)
            r.list[#r.list + 1] = row
        end
        return r
    end
    out[BAR.BOX], out[BAR.INNER] = list(BAR.BOX), list(BAR.INNER)
    out.visibilityNumbers = "0 visible, 1 collapsed, 2 hidden, 3 deaf to the mouse with all in it, 4 shown and itself deaf"
    out.test = B.test or B.testBefore or "none"
    out.barsUp = {}
    for slot, rec in pairs(B.cards) do out.barsUp[#out.barsUp + 1] = slot .. ": " .. tostring(rec.title) .. " (" .. tostring(rec.line) .. ")" end
    return out
end
function BAR.stepOnce(args)
    local B = S.bar
    local title = BAR.cut(tostring(args.title or "Test"))
    local pct = clamp(tonumber(args.pct) or 0.5, 0, 1)
    local line = tostring(args.line or BAR.line(15, false))
    local t = B.test
    local w = t and BAR.card(t) or nil
    if args.go ~= true then
        return { ok = true, would = (t and w and not BAR.parentOf(w)) and "with again = true: AddChildToVerticalBox of the same test card on " .. BAR.BOX .. ", then its name and fill written again"
                or ("WidgetBlueprintLibrary:Create(pc, currentClaimingWidget_C, pc); SetVisibility(3) on the card, SetVisibility(1) on its claim parts, SetIsEnabled(false) on its buttons; " ..
                    BAR.BOX .. ":AddChildToVerticalBox(card); SetVisibility(4) on that list if it reads collapsed or hidden; SetText(\"" .. title .. "\"), SetText(\"" .. line .. "\"), SetPercent(" .. pct .. ")"),
            test = t or "none", note = "add go = true to do it; a line goes to the log before each call" }
    end
    if t and w and BAR.parentOf(w) then return { ok = false, error = "a test bar is up: bar_undo first", test = t } end
    local main = BAR.main()
    local box = BAR.box(main)
    if not box then return { ok = false, error = main and ("the main screen's " .. BAR.BOX .. " was not found as a " .. BAR.BOX_CLASS) or "the main screen was not found: is a game running?" } end
    local again = false
    if t and w then
        if args.again ~= true then
            return { ok = false, error = "the test card hangs nowhere (the game took it out of its list): again = true hangs the same card in again, bar_undo forgets it", test = t }
        end
        again = true
    else
        if t then B.testBefore, B.test = t, nil end              -- its card is gone: a new one
        local path
        w, path = BAR.make(args.flag)
        if not w then return { ok = false, error = tostring(path) } end
        t = { path = path, name = path:match("([^%.:]+)$"), flag = args.flag or BAR.FLAG_HOW, hangs = 0 }
        B.test = t
    end
    local boxBefore = BAR.vis(box)
    local ok, why = BAR.hang(box, w, again)
    if not ok then return { ok = false, error = why, test = t } end
    local safe, failed = BAR.quiet(w, t.flag)
    if not safe then
        BAR.take(t, "it could not be made quiet")
        B.testBefore, B.test = t, nil
        return { ok = false, error = "the card could not be made quiet and was taken out again", failed = failed }
    end
    local shown = BAR.showBox(box)
    local wrote, whyNot = BAR.write(w, title, line, pct)
    t.title, t.line, t.pct, t.at, t.hangs = title, line, pct, os.time(), (t.hangs or 0) + 1
    t.leftAfter, t.goneAfter, t.overwrittenAfter, t.clickableAfter, t.hungFor, t.looks, t.now = nil, nil, nil, nil, nil, nil, nil
    return { ok = wrote == true, error = (not wrote) and tostring(whyNot) or nil, hungAgain = again, quietFailures = failed, readBack = BAR.read(w),
        list = { visibilityBefore = boxBefore, visibilityNow = BAR.vis(box), shownByUs = shown }, test = t,
        note = wrote and ("look at the top left of the screen: a card named \"" .. title .. "\" with its bar at " .. math.floor(pct * 100 + 0.5) ..
            "%, no flag, no buttons; a click on it must do nothing. Then the look step, now and after half a minute: does it still hang, did the game write its own name or fill. events_status (waitingBar.test) holds what the timer saw. bar_undo takes it out")
            or "the card hangs, quiet, with the game's own words on it: its name and fill could not be written. bar_undo takes it out" }
end
function BAR.stepSet(args)
    local t = S.bar.test
    local w = t and BAR.card(t) or nil
    local title = BAR.cut(tostring(args.title or (t and t.title) or "Test"))
    local pct = clamp(tonumber(args.pct) or 0.25, 0, 1)
    local line = tostring(args.line or (t and t.line) or BAR.line(7, false))
    if args.go ~= true then
        return { ok = true, would = w and ("SetText(\"" .. title .. "\"), SetText(\"" .. line .. "\"), SetPercent(" .. pct .. ") on the test card") or "nothing: no test bar is up (bar_once first)",
            test = t or "none", note = "add go = true to do it" }
    end
    if not w then return { ok = false, error = "no test bar is up (bar_once first)" } end
    local ok, why = BAR.write(w, title, line, pct)
    if ok then t.title, t.line, t.pct, t.overwrittenAfter = title, line, pct, nil end
    return { ok = ok, error = (not ok) and tostring(why) or nil, readBack = BAR.read(w), test = t }
end
function BAR.stepUndo(args)
    local B = S.bar
    local t = B.test
    if args.go ~= true then
        return { ok = true, would = t and ("RemoveFromParent() on the test card " .. tostring(t.name) .. "; " .. BAR.BOX .. ":SetVisibility(" .. tostring(B.boxWas) ..
            ") if we showed that list, it still reads 4 and no real claim is up") or "nothing: no test bar is on", test = t or "none", note = "add go = true to do it" }
    end
    if not t then return { ok = false, error = "no test bar is on" } end
    local removed = BAR.take(t, "bar_undo")
    B.testBefore, B.test = t, nil
    local main, back = BAR.main(), false
    if next(B.cards) == nil and B.boxWas ~= nil then
        if main then back = BAR.boxBack(main) else B.boxWas = nil end
    end
    return { ok = true, removed = removed, listPutBack = back, listVisibilityNow = BAR.vis(BAR.box(main)),
        note = removed and "the card is out of the list" or "the card hung nowhere, or was gone: nothing to take out; it is forgotten" }
end
-- events_step {}: the list. events_step { step = "look" }. A write step without go = true only says what it would do.
function BAR.step(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(BAR.STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = { make = PROVEN.make, hang = PROVEN.hang, fill = PROVEN.fill, box = PROVEN.box, remove = PROVEN.remove },
            note = "one step per request, in this order; without go = true a write step only says what it would do" }
    end
    local B = S.bar
    B.lastStep = os.date("%H:%M:%S ") .. tostring(step) .. (args.go == true and " (go)" or "")
    if step == "look" then return BAR.look() end
    if step == "bars_try" then
        local now = B.try == true
        if args.go ~= true then
            return { ok = true, tryBars = now, would = "set the watched run of the bars " .. (args.on == true and "on" or "off") .. " (it is " .. (now and "on" or "off") .. "); nothing is written to the game by this step itself",
                note = "add go = true to do it" }
        end
        B.try = (args.on == true) or nil
        B.failures = 0
        note("waiting bar: the watched run of the bars is " .. (B.try and "on (until the game is closed)" or "off"))
        return { ok = true, tryBars = B.try == true, setting = BAR.set.WAIT_BAR ~= false, acting = BAR.acting(),
            note = B.try and (BAR.acting() and "the bars act from the next look (3 seconds): one for each message of the village events that waits"
                or "nothing acts: the setting WAIT_BAR or the village events are switched off") or "off: the next look takes every bar out" }
    end
    local fn = (step == "bar_once" and BAR.stepOnce) or (step == "bar_set" and BAR.stepSet) or (step == "bar_undo" and BAR.stepUndo) or nil
    if not fn then return { ok = false, error = "no step " .. tostring(step) .. " (events_step {} lists them)" } end
    B.loud = args.go == true                 -- a step's calls are always written to the log
    local ok, r = pcall(fn, args)
    B.loud = nil
    if ok then return r end
    BAR.fail(tostring(step), r)
    return { ok = false, error = tostring(r) }
end
-- for events_status: what is proven, what the bars would show now, what is up, what ran last. L and day: this map's
-- records and today, when there is a settlement.
function BAR.status(L, day)
    local B = S.bar
    local notProven, would, up = {}, {}, {}
    for _, k in ipairs(BAR.SWITCHES) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local why = "it runs: one bar for each waiting message, at most " .. BAR.MAX
    if not BAR.acting() then
        if not CONFIG.ENABLED then why = "the village events are switched off"
        elseif BAR.set.WAIT_BAR == false then why = "the setting WAIT_BAR is off"
        else why = "not proven in play yet: " .. table.concat(notProven, ", ") .. " (the steps: events_step {})" end
    elseif (B.failures or 0) >= BAR.MAX_FAILS then
        why = "given up for this run after " .. B.failures .. " failures (see lastError)"
    end
    for _, x in ipairs(BAR.waiting(L, day, S.answers)) do
        would[#would + 1] = "\"" .. x.title .. "\": " .. x.line .. " (the bar at " .. math.floor(x.pct * 100 + 0.5) .. "% of " .. x.window .. " days)"
    end
    for slot, rec in pairs(B.cards) do up[#up + 1] = slot .. ": \"" .. tostring(rec.title) .. "\", " .. tostring(rec.line) .. ", the bar at " .. math.floor((tonumber(rec.pct) or 0) * 100 + 0.5) .. "%" end
    table.sort(up)
    return {
        setting = BAR.set.WAIT_BAR ~= false, proven = { make = PROVEN.make, hang = PROVEN.hang, fill = PROVEN.fill, box = PROVEN.box, remove = PROVEN.remove },
        actsByItself = BAR.acting(), why = why, tryBars = B.try == true, newsToo = BAR.NEWS,
        wouldShowNow = #would > 0 and would or "nothing: no message of the village events waits on the screen",
        barsUp = #up > 0 and up or "none",
        cardsMade = B.made or 0, hungIn = B.hung or 0, hungInAgainAfterTheGameTookThemOut = B.hungAgain or 0, thrownAwayByTheGame = B.lost or 0,
        textsWritten = B.written or 0, overwrittenByTheGame = B.overwritten or 0, madeQuietAgain = B.quietedAgain or 0, takenOut = B.removed or 0,
        listShownByUs = B.boxShown or 0, failures = B.failures or 0, lastError = B.lastError or "none",
        lastCall = B.lastCall or "none", lastStep = B.lastStep or "none", test = B.test or B.testBefore or "none",
    }
end
if Bridge.TESTKIT then S.test = { BAR = BAR, PROVEN = PROVEN } end     -- (for the desk tests of tools\testkit: seen only there)

-- ---------------------------------------------------------------- reports
local function cmd_status()
    local out = { feature = "events", enabled = CONFIG.ENABLED, eventsAdded = CONFIG.BUILD_ROWS and S.rowsOk == true, eventsHappen = CONFIG.RAISE,
        rowError = S.rowError or "none", eventsInTheDeck = #DECK, raisedThisRun = S.raised or 0, settledThisRun = S.settled or 0,
        daysBetween = CONFIG.DAYS_MIN .. " to " .. CONFIG.DAYS_MAX, waitingForYourAnswer = "nothing", nextInDays = "unknown", lately = {},
        settledBySilenceAfterDays = CONFIG.ANSWER_WITHIN_DAYS, settledBySilenceThisRun = S.silenced or 0,
        hookError = S.hookError or "none", messageHookError = S.msgHookError or "none",
        rescue = CONFIG.RESCUE_ENABLED and "no settlement" or "switched off", rescueError = S.rescueError or "none" }
    pcall(function() out.waitingBar = BAR.status(nil, nil) end)       -- (no settlement: what is proven, and the last error)
    pcall(function()
        local w = world()
        if not w then return end
        local L = levelData(Bridge.levelName())
        out.waitingBar = BAR.status(L, w.day)
        out.people = w.people
        out.settlementTooSmall = w.people < CONFIG.MIN_PEOPLE
        out.rescue = rescueWords(L, w.day)
        local g = L.guests
        out.guests = type(g) == "table" and string.format("%s: %d families, %d days left, %d short of a home now; so far %d nights, %d short, -%d Influence, %d food eaten",
            tostring(g.title), g.families, math.max(0, g.untilDay - w.day), g.short or 0, g.nights, g.shortNights, g.influenceLost, g.eaten) or "none"
        out.freeHomes = freeHomes(w)
        out.guestError = S.guestError or "none"
        local okh, hw = pcall(HQ.words, L, w.day)
        out.hungerQuests = okh and hw or ("error: " .. tostring(hw))
        out.hungerError = S.hungerError or "none"
        local oks, sw = pcall(HQ.spoilsWords, L, w.day, w.people)
        out.spoilsOfWar = oks and sw or ("error: " .. tostring(sw))
        out.spoilsError = S.spoilsError or "none"
        if L.pending then
            local left = math.max(0, windowOf(L.pending) - (w.day - (L.pending.day or w.day)))
            out.waitingForYourAnswer = tostring(L.pending.title) .. (L.pending.kind == "note" and " (news)" or "") ..
                ", settled by silence in " .. left .. " days" .. (L.pending.silentWords and (": " .. L.pending.silentWords) or "")
        end
        if L.next then out.nextInDays = math.max(0, L.next - w.day) end
        out.cardsAskedForByOthers = HQ.choiceWords(L)
        out.weatherNews = type(L.wx) == "table" and tostring(L.wx.title) or "nothing"
        out.weatherNewsWaiting = type(L.wxq) == "table" and #L.wxq or 0
        if type(L.calamity) == "table" and w.day - (tonumber(L.calamity.day) or 0) <= CALAMITY_DAYS then
            out.afterCalamity = tostring(L.calamity.what) .. " on day " .. tostring(L.calamity.day) .. ", aftermath events so far " .. tostring(L.calamity.spent or 0)
        end
        for i = #L.log, math.max(1, #L.log - 11), -1 do out.lately[#out.lately + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
    end)
    return out
end

-- Bring the next event forward (or push it back). args: { days = 2 }: it comes in that many game days.
local function cmd_soon(args)
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local L = levelData(Bridge.levelName())
    local days = math.max(0, math.floor(tonumber((args or {}).days) or 2))
    L.next = w.day + days
    S.dirty = true
    save()
    return { ok = true, nextInDays = days, waitingForYourAnswer = L.pending and tostring(L.pending.title) or "nothing" }
end

-- The deck as it would read in a settlement of a given size, and a trial run of some years. Touches nothing.
-- args: { people = 40, years = 3, show = true (list every event with its words) }
local function cmd_dry(args)
    args = args or {}
    local people = tonumber(args.people) or 40
    local s = clamp(people / 40, 0.5, 4) * CONFIG.SCALE
    local out = { people = people, events = {}, trial = {} }
    if args.show ~= false then
        for _, ev in ipairs(DECK) do
            local p = prepare(ev, s, nil, args.calamity)
            out.events[#out.events + 1] = { title = p.title, when = ev.needs == "calamity" and ("after " .. (ev.after and table.concat(ev.after, ", ") or "any calamity")) or ev.months and ("months " .. table.concat(ev.months, ",")) or "any time",
                needs = ev.needs or "", text = p.text, first = p.la, second = p.lb }
        end
    end
    local L = { last = {}, notes = {}, log = {} }
    local day, last = 0, tonumber(args.years) or 3
    local due = nextDay("dry", 0)
    -- calamity = { kind = "thunder", what = "the great thunderstorm", sev = 2, dead = 1, deadNames = "Anna", burned = 1 }: one struck on day 1
    local cal = type(args.calamity) == "table" and args.calamity or nil
    if cal then cal.day = tonumber(cal.day) or 1; cal.spent = 0; due = cal.day + 3 end
    local totals = { silver = 0, wealth = 0, influence = 0, favour = 0, name = 0 }
    while day < last * 365 do
        day = day + 1
        if day >= due then
            local month = 1 + math.floor((day % 365) / 30.5) % 12
            local ev = choose(L, "dry" .. day, day, month, true, true, function() return true end, cal)
            due = nextDay("dry" .. day, day)
            if ev and ev.needs == "calamity" and cal then cal.spent = cal.spent + 1 end
            if ev then
                L.last[ev.id] = day
                local p = prepare(ev, s, nil, cal)
                local first = hash("pick" .. day) % 2 == 0
                local o = first and p.a or p.b
                local result = ""
                for k in pairs(totals) do totals[k] = totals[k] + (tonumber(o[k]) or 0) end
                if o.chance then
                    local good = unit("dry" .. p.tag .. day) < o.chance.p
                    result = good and " -> went well" or " -> went badly"
                    o = good and o.chance.good or o.chance.bad
                    for k in pairs(totals) do totals[k] = totals[k] + (tonumber(o[k]) or 0) end
                end
                out.trial[#out.trial + 1] = "day " .. day .. " (month " .. month .. "): " .. p.title .. " | " .. (first and p.la or p.lb) .. result
            end
        end
    end
    out.trialTotals = totals
    out.trialEvents = #out.trial
    -- rescue = true (or { stock = 1, cost = 2, silver = 30 }): the "Deadwood" rescue's words in its three forms, and
    -- when the detector would offer it over a run of days with stand-in dead ends
    if args.rescue then
        local r = type(args.rescue) == "table" and args.rescue or {}
        local cost = tonumber(r.cost) or 2
        local n = rescueAmount(cost)
        local price = math.max(1, math.floor((tonumber(r.each) or tonumber(CONFIG.RESCUE_PRICE_EACH) or 4) * n + 0.5))
        local base = { name = "Timber", item = 16, stock = tonumber(r.stock) or 1, cost = cost, producerName = "logging camp", n = n, price = price,
            silver = tonumber(r.silver) or 30, place = true, storeCost = 2, days = CONFIG.RESCUE_WORK_DAYS }
        local function show(i)
            local p = prepareRescue(i)
            return { title = p.title, text = p.text, first = p.la, second = p.lb, ifSilent = p.silentWords }
        end
        local poor, nostore, fallback = {}, {}, {}
        for k, v in pairs(base) do poor[k] = v; nostore[k] = v; fallback[k] = v end
        poor.silver = 0
        nostore.place = false
        fallback.placeWords = "at the building site of the new logging camp"
        out.rescue = { canPay = show(base), cannotPay = show(poor), noStorehouse = show(nostore), noStorehouseWithFallback = show(fallback), detector = {} }
        -- days 3-40 a dead end, gone from day 41; an answer on the day it is shown, except the first time (it lapses)
        local R, nextOk, waiting, lines = {}, 0, nil, out.rescue.detector
        for d = 1, 45 do
            rescueUpdate(R, (d >= 3 and d <= 40) and { { item = 16, name = "Timber", stock = 1, cost = 2, producerName = "logging camp" } } or {}, d)
            if waiting and d - waiting.day > RESCUE_ANSWER_DAYS then
                lines[#lines + 1] = "day " .. d .. ": lapsed, nothing lost"; nextOk = d + RESCUE_AGAIN_DAYS; waiting = nil
            elseif waiting and waiting.answer then
                lines[#lines + 1] = "day " .. d .. ": answered"; nextOk = d + RESCUE_AGAIN_DAYS; waiting = nil
            end
            if not waiting and R.dead and d >= nextOk then
                waiting = { day = d, answer = #lines > 0 }
                lines[#lines + 1] = "day " .. d .. ": offered (dead end since day " .. R.since["16"] .. ")"
            end
        end
        -- the walk to the woods on stand-ins: a village at 0,0, a thin scatter of trees all round, a thick wood 200 m
        -- to the east and a thicker one 600 m north (too far), and 14 people of 9 households
        local pts, seed = {}, 7
        local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
        for _ = 1, 120 do local a, r = rnd() * 2 * math.pi, 3000 + rnd() * 70000; pts[#pts + 1] = { x = r * math.cos(a), y = r * math.sin(a), z = 0 } end
        for _ = 1, 60 do pts[#pts + 1] = { x = 20000 + (rnd() - 0.5) * 6000, y = (rnd() - 0.5) * 6000, z = 150 } end
        for _ = 1, 90 do pts[#pts + 1] = { x = (rnd() - 0.5) * 6000, y = 60000 + (rnd() - 0.5) * 6000, z = 300 } end
        local F = Walk.pickForest(pts, 0, 0)
        local people = {}
        for i = 1, 14 do people[i] = { name = "P" .. i, fam = math.floor((i - 1) / 1.6) } end
        local chosen = Walk.pick(people, 12)
        local names = {}
        for _, c in ipairs(chosen) do names[#names + 1] = c.name .. "/" .. c.fam end
        local t = Walk.pointTask(T_GOTO, 1, 2, 3)
        local L2 = Walk.lodgeForest({ { t = 86, x = 5000, y = 0, z = 10 }, { t = 89, x = -30000, y = 0, z = 0 } }, 0, 0)
        out.walk = { wood = F and (F.kind .. " " .. F.d .. " m, bearing " .. F.bearing .. ", " .. F.nb .. " neighbours, " .. #F.spots .. " spots, band " .. F.band) or "none",
            firstSpot = F and (F.spots[1].x .. ", " .. F.spots[1].y .. ", " .. F.spots[1].z) or "none",
            noTrees = Walk.pickForest({}, 0, 0) == nil and "nil (falls back to a lodge)" or "a wood?!",
            lodge = L2 and (L2.kind .. " by the " .. L2.lodge .. ", " .. L2.d .. " m, " .. #L2.spots .. " spots") or "none",
            walkers = #chosen .. ": " .. table.concat(names, " "),
            nextSpots = Walk.nextSpot(1, 12, 32) .. ", " .. Walk.nextSpot(30, 12, 32) .. ", " .. Walk.nextSpot(3, 12, 12) .. ", " .. Walk.nextSpot(1, 1, 1),
            task = "Type " .. t.Type .. ", TL " .. t.TargetLocation.Pos.X .. "/" .. t.TargetLocation.Pos.Y .. "/" .. t.TargetLocation.Pos.Z .. " floor " .. t.TargetLocation.floor ..
                ", FL " .. t.finalLocation.Pos.Z .. ", TE " .. t.targetEntityLocation.Z .. ", ID " .. t.ID,
            isTree = tostring(Walk.isTree("stc_oak_tall_02")) .. " " .. tostring(Walk.isTree("OakYoungShrubReduced")) .. " " .. tostring(Walk.isTree("fir_stc_Small_01")) .. " " ..
                tostring(Walk.isTree("parez_02_stump_ATT_3dhdscan")) .. " " .. tostring(Walk.isTree("stc_oak_photog_babyA")) }
    end
    return out
end

-- The hunger quests, dry (events_quests): would each be raised now, and why (every check in words); the words each
-- would show now; the catch a party brings by season; the far wood and who could go. Reads only: nothing is raised
-- and nothing in the game or the records changes (the region's trees are read once, about 12 ms).
-- args: { as = "short" | "starving" }: the words as for that hunger (the checks stay live).
local function cmd_quests(args)
    args = args or {}
    local out = { ok = true, note = "reads only: nothing is raised and nothing in the game changes" }
    local function show(p) return { title = p.title, text = p.text, first = p.la, second = p.lb, ifUnanswered = p.silentWords } end
    out.catchAtFairLuck = {}
    for s = 0, 3 do
        local small, large = HQ.sizes("short", 0, s, false)
        out.catchAtFairLuck[#out.catchAtFairLuck + 1] = SEASON_NAMES[s] .. ": small party " .. small.n .. " for " .. small.days .. " days = " .. small.game .. " Small Game and " ..
            small.hides .. " Hides; large " .. large.n .. " for " .. large.days .. " days = " .. large.game .. " and " .. large.hides .. " (bad luck x0.3, good x1.35; a young village x1.25; fair maps x1.3 poorest start to x0.8 richest)"
    end
    local w = world()
    if not w then
        out.now = "no settlement: the words below are on stand-ins"
        out.leanWords = show(HQ.prepareLean(HQ.LEAN_STANDIN))
        out.partyWords = show(HQ.prepareParty(HQ.PARTY_STANDIN))
        return out
    end
    local L = levelData(Bridge.levelName())
    local day = w.day
    local level, food = HQ.hunger(w)
    local cal = HQ.cal(w)
    local lvl = (args.as == "starving" or args.as == "short") and args.as or (level ~= "fed" and level or "short")
    out.today = "day " .. day .. " (" .. HQ.dateIn(cal.doy, 0) .. ", " .. tostring(SEASON_NAMES[cal.season]) .. ")"
    out.hunger = level .. ": " .. food .. " food for " .. w.people .. " people (short below " .. (tonumber(CONFIG.FOOD_SHORT_PER_HEAD) or 2) .. " a head, starving below half a head)"
    out.firstYearBeforeHarvest = HQ.beforeFirstHarvest(day, cal.doy)
    out.lookedToday = hqPeek(L).checked == day
    -- Lean times
    local okL, whyL = HQ.leanCheck(w, L, day, true)
    local plan = HQ.leanPlan(lvl, cal.doy)
    local rested = hqAsk("stewardship.rested", { pct = plan.pct, hardMin = plan.hardMin })
    local wake = HQ.wakeable(rested)
    out.lean = { wouldRaiseNow = okL, checks = whyL, rested = type(rested) == "table" and rested or "stewardship not running",
        words = show(HQ.prepareLean({ level = lvl, food = food, people = w.people, rested = #wake > 0 and wake or HQ.LEAN_STANDIN.rested, plan = plan })),
        wordsNote = #wake > 0 and ("as for a village " .. lvl .. " of food") or "nothing rested would wake: the words use a stand-in camp" }
    -- The hunting party
    local okP, whyP, info = HQ.partyCheck(w, L, day, true)
    out.party = { wouldRaiseNow = okP, checks = whyP, couldGo = info.names }
    -- fair maps: the start richness (stewardship's read of the home region) and what it does to the party
    local score, R = HQ.richness()
    local fair = HQ.fair(score)
    out.startRichness = {
        score = score, level = type(R) == "table" and R.level or "not known (taken as fair)", region = type(R) == "table" and R.region or nil,
        herds = type(R) == "table" and (tostring(R.herds) .. " herds, " .. tostring(R.hares) .. " hares when full, " .. tostring(R.haresNow) .. " now") or nil,
        ponds = type(R) == "table" and (tostring(R.clumps) .. " fish clumps, " .. tostring(R.fish) .. " fish when full, " .. tostring(R.fishNow) .. " now") or nil,
        soil = "not read (no cheap live read)", readOnDay = type(R) == "table" and R.day or nil,
        formula = "RICH_HERD_WEIGHT x min(1, hares / RICH_HARES_FULL) + (1 - RICH_HERD_WEIGHT) x min(1, fish / RICH_FISH_FULL) (stewardship's settings: 0.55, 32, 400); poor below 0.34, rich from 0.67",
        partyEffect = CONFIG.PARTY_FAIR_MAPS and string.format("catch x%.2f, offered every %d days, short of food for the party below %.1f a head, first year alone a reason: %s",
            fair.catch, math.floor((tonumber(CONFIG.PARTY_EVERY_DAYS) or 60) * fair.every + 0.5), (tonumber(CONFIG.FOOD_SHORT_PER_HEAD) or 2) * fair.sooner, tostring(fair.firstYear))
            or "switched off (PARTY_FAIR_MAPS)",
        firstYearEasing = type(R) == "table" and (R.young and ("on: hunting rests at " .. tostring(R.youngFloorPct) .. "% (" .. tostring(R.youngWhy) .. ")") or ("off: " .. tostring(R.youngWhy))) or "stewardship not running",
    }
    if info.wood then
        local F = info.wood
        local pace, paceWhy = HQ.walkPace(L)
        out.party.wood = { words = HQ.woodWords(F), at = F.x .. ", " .. F.y .. ", " .. F.z, spots = #(F.spots or {}), nearerWood = F.near == true,
            walking = math.floor(pace + 0.5) .. " m a game day (" .. paceWhy .. ")" }
        local inputs = HQ.partyInputs(w, info)
        if args.as then inputs.level = lvl; inputs.small, inputs.large, inputs.pick = HQ.sizes(lvl, info.free, cal.season, w.people < (tonumber(CONFIG.PARTY_EARLY_PEOPLE) or 60), info.fair and info.fair.catch) end
        out.party.words = show(HQ.prepareParty(inputs))
        local hp = HQ.homePoint(townOf(w), F)
        out.party.walkHomeTo = hp and (hp.what .. " at " .. hp.x .. ", " .. hp.y .. ", " .. hp.z) or "nowhere (no hunting camp or granary): they are let go at the wood"
    else
        out.party.words = show(HQ.prepareParty(HQ.PARTY_STANDIN))
        out.party.wordsNote = "no wood found: the words use a stand-in"
    end
    out.state = HQ.words(L, day)
    return out
end

-- The hunger quests one step at a time, for the lead with the player (events_quest_step). Without go = true each
-- step says what it would do and does nothing. One new kind of call per step.
--   { step = "wood" }                        reads only: the far wood, its first spots, where the walk home ends, who would go
--   { step = "lean_floor", pct = 40, days = 1, go = true }
--                                            stewardship.leanFloor: a rested camp or hut above the new floor wakes
--                                            (setSleep(false), the proven lever); { step = "lean_floor", off = true, go = true } ends it
--   { step = "raise_lean", go = true }       raises "Lean times" now with today's numbers (the deck's raise); the answer takes
--                                            effect as in play. Needs a rested camp that would wake (force = true: anyway)
--   { step = "raise_party", go = true }      raises "The hunting party" now; answering "send" starts the real party
--   { step = "party_walk", n = 1, days = 1, go = true }
--                                            a test party: n villagers walk to the far wood (setTask GoToLocation as Deadwood
--                                            builds it), range through it for days, then walk back; no goods unless goods = true
--   { step = "party_return", go = true }     the party out turns for home now (GoToLocation to the camp, a building's Z)
--   { step = "party_settle", go = true }     the simple way at once: everyone let go, the catch in now (addToInventory)
--   { step = "watch" }                       reads only: each walker's state, task and metres to where they are going
-- (raise_lean and raise_party use up the quest's turn: LEAN_EVERY_DAYS / PARTY_EVERY_DAYS count from them.)
-- "Spoils of war" (the same command; enemy and mine are the fallen on each side, 30 and 10 when left out):
--   { step = "spoils", enemy = 40, mine = 8 }            reads only: its words and amounts as after such a battle
--   { step = "spoils", enemy = 40, mine = 8, go = true } raises it now, as if that battle had just been won (the deck's
--                                            raise; the floor, the wait and the once-in-SPOILS_EVERY_DAYS rule are passed
--                                            over, and its turn is not used up); the answer takes effect as in play
--   { step = "spoils_battle", enemy = 40, mine = 8 }     says what the tick would make of such a fight ended today
--   { step = "spoils_battle", enemy = 40, mine = 8, go = true }
--                                            remembers the fight as the bus event battle.ended would; the tick then
--                                            judges it by every rule and raises the event SPOILS_AFTER_DAYS later
local function cmd_quest_step(args)
    args = args or {}
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local L = levelData(Bridge.levelName())
    local day = w.day
    local step = tostring(args.step or "wood")
    local go = args.go == true
    local level, food = HQ.hunger(w)
    local lvl = (args.as == "starving" or args.as == "short") and args.as or (level ~= "fed" and level or "short")
    if step == "wood" then
        local T = townOf(w)
        S.partyWood = nil                                          -- look afresh
        local pace, paceWhy = HQ.walkPace(L)
        local wdays = math.max(1, math.floor(tonumber(args.days) or tonumber(CONFIG.PARTY_SMALL_DAYS) or 4))
        local reach, lo = HQ.woodReach(wdays, pace)
        local F, why = HQ.woodFor(w, T, wdays, pace)
        local UNIT, BM = Walk.classes()
        local c = (F and UNIT) and HQ.candidates(w, F, UNIT, BM) or {}
        local hp = HQ.homePoint(T, F)
        local out = { ok = F ~= nil, step = step, village = (T.sn or 0) > 0 and (math.floor(T.sx / T.sn) .. ", " .. math.floor(T.sy / T.sn)) or "?",
            wood = F and { words = HQ.woodWords(F), at = F.x .. ", " .. F.y .. ", " .. F.z, neighbours = F.nb, spots = #(F.spots or {}), nearerWood = F.near == true } or tostring(why),
            firstSpots = {}, walkHomeTo = hp and (hp.what .. " at " .. hp.x .. ", " .. hp.y .. ", " .. hp.z) or "nowhere: let go at the wood", couldGo = {},
            walking = math.floor(pace + 0.5) .. " m a game day (" .. paceWhy .. "); for " .. wdays .. " day(s) at the wood the walk out should take at most " ..
                (tonumber(CONFIG.PARTY_WALK_SHARE) or 0.5) .. " of them: a wood " .. math.floor(lo) .. "-" .. math.floor(reach) .. " m away, else the nearest farther out" }
        if F then for k = 1, math.min(4, #F.spots) do local s = F.spots[k]; out.firstSpots[k] = s.x .. ", " .. s.y .. ", " .. s.z end end
        for k = 1, math.min(12, #c) do out.couldGo[k] = c[k].name .. " (task " .. c[k].task .. (c[k].hunter == 0 and ", hunting camp" or "") .. ", " .. c[k].d .. " m from the wood)" end
        return out
    elseif step == "lean_floor" then
        if args.off then
            if not go then return { ok = true, wouldDo = "stewardship.leanFloor { off = true }: the usual floor back now", done = "nothing: pass go = true" } end
            local res = hqAsk("stewardship.leanFloor", { off = true, why = "ended by hand (events_quest_step)" })
            HQ.rec(L).leanBy = nil
            S.dirty = true
            save()
            return { ok = type(res) == "table" and res.ok == true, result = res or "stewardship is not running" }
        end
        local pct = clamp(math.floor(tonumber(args.pct) or 40), 5, 95)
        local days = math.max(1, math.floor(tonumber(args.days) or 1))
        local hardMin = tonumber(args.hardMin)
        local rested = hqAsk("stewardship.rested", { pct = pct, hardMin = hardMin })
        local plan = "stewardship.leanFloor { pct = " .. pct .. ", hardMin = " .. tostring(hardMin or "the usual") .. ", untilDay = " .. (day + days) .. " }"
        if not go then return { ok = true, wouldDo = plan, rested = rested or "stewardship is not running", done = "nothing: pass go = true (its only write is setSleep(false) on a rested camp or hut, the proven lever)" } end
        Bridge.log("events: quest_step lean_floor: " .. plan)
        local res = hqAsk("stewardship.leanFloor", { pct = pct, hardMin = hardMin, untilDay = day + days, by = "test", why = "a test (events_quest_step)" })
        return { ok = type(res) == "table" and res.ok == true, did = plan, result = res or "stewardship is not running",
            next = "stewardship_status shows the camp; events_quest_step { step = \"lean_floor\", off = true, go = true } ends it (or it ends on day " .. (day + days) .. ")" }
    elseif step == "raise_lean" or step == "raise_party" then
        if L.pending then return { ok = false, error = "a message waits for an answer: " .. tostring(L.pending.title) .. " (nothing was raised)" } end
        if not S.rowsOk then return { ok = false, error = "the events' rows are not in the quest table yet (nothing was raised)" } end
        local pr, kind
        if step == "raise_lean" then
            local plan = HQ.leanPlan(lvl, HQ.cal(w).doy)
            local rested = hqAsk("stewardship.rested", { pct = plan.pct, hardMin = plan.hardMin })
            local wake = HQ.wakeable(rested)
            if #wake == 0 and args.force ~= true then
                return { ok = false, error = "stewardship rests no camp or hut that " .. plan.pct .. "% would wake, so the answer would change nothing (force = true raises it anyway)", rested = rested }
            end
            pr, kind = HQ.prepareLean({ level = lvl, food = food, people = w.people, rested = #wake > 0 and wake or (type(rested) == "table" and rested or {}), plan = plan }), "lean"
        else
            local _, whyP, info = HQ.partyCheck(w, L, day, true)
            if not info.wood then return { ok = false, error = "no wood found (nothing was raised)", checks = whyP } end
            info.level = lvl
            pr, kind = HQ.prepareParty(HQ.partyInputs(w, info)), "party"
        end
        if not go then return { ok = true, wouldDo = "raise \"" .. pr.title .. "\" now (the deck's raise)", words = { text = pr.text, first = pr.la, second = pr.lb }, done = "nothing: pass go = true" } end
        local ok = HQ.raiseQuest(w, L, day, pr, kind)
        save()
        return { ok = ok, did = ok and ("raised " .. pr.title) or "the director would not raise it",
            next = "answer it in the game; then events_status (hungerQuests)" .. (kind == "lean" and " and stewardship_status" or " and events_quest_step { step = \"watch\" }") }
    elseif step == "party_walk" then
        if type(L.party) == "table" then return { ok = false, error = "a party is out already (party_settle ends it)" } end
        local n = clamp(math.floor(tonumber(args.n) or 1), 1, 6)
        local days = clamp(math.floor(tonumber(args.days) or 1), 1, 10)
        local F, why = HQ.woodFor(w, townOf(w), days, HQ.walkPace(L))
        if not F then return { ok = false, error = "no wood: " .. tostring(why) } end
        local plan = "a test party: setTask(GoToLocation) on " .. n .. " villager(s) to " .. HQ.woodWords(F) .. " for " .. days .. " day(s), then home" ..
            (args.goods == true and ", with the catch" or ", no goods")
        if not go then return { ok = true, wouldDo = plan, done = "nothing: pass go = true" } end
        local P = HQ.partyStart(w, L, day, n, days, { test = true, noGoods = args.goods ~= true })
        save()
        return { ok = P.mode == "walk", did = HQ.startWords(P), next = "events_quest_step { step = \"watch\" } every 10-20 s" }
    elseif step == "party_return" or step == "party_settle" then
        local P = L.party
        if type(P) ~= "table" then return { ok = false, error = "no party is out" } end
        local plan = step == "party_settle" and "settle the simple way now: everyone let go, the catch in now" or
            ("the party turns for home now" .. (P.mode == "walk" and (P.home and (" (GoToLocation to the " .. P.home.what .. ")") or " (no camp or granary: let go at the wood)") or " (simple: the catch comes in now)"))
        if not go then return { ok = true, wouldDo = plan, catch = P.noGoods and "none (a test)" or (tostring(P.game) .. " Small Game, " .. tostring(P.hides) .. " Hides"), done = "nothing: pass go = true" } end
        if step == "party_settle" then HQ.simple(P, "settled by hand") end
        P.dueDay = math.min(num(P.dueDay), day)
        P.atWoodDay = P.atWoodDay or day                           -- by hand: home now even if nobody reached the wood
        S.dirty = true
        local okt, et = pcall(HQ.partyTick, w, L, day)
        save()
        return { ok = okt, did = plan, error = (not okt) and tostring(et) or nil, state = HQ.words(L, day).party, last = hqPeek(L).partyLast }
    elseif step == "watch" then
        local P = L.party
        if type(P) ~= "table" then return { ok = true, party = "none out", last = hqPeek(L).partyLast } end
        local UNIT = Walk.classes()
        local rows = {}
        for _, rec in ipairs(P.people or {}) do
            local row = tostring(rec.name) .. ": " .. (rec.gone and "not found" or (rec.free and tostring(rec.free) or tostring(rec.state))) ..
                ", sends " .. num(rec.sends) .. ", called back " .. num(rec.pulled) .. ", at a tree " .. num(rec.arrived) .. " times"
            if not rec.gone and rec.session == S.walkSession and UNIT then
                local u = findPath(rec.key)
                local r = isA(u, UNIT) and HQ.read(u) or nil
                if r then
                    local t = (rec.state == "home") and P.home or (P.spots and P.spots[math.floor(num(rec.spot))])
                    row = row .. "; task " .. r.task .. (t and (", " .. math.floor(math.sqrt((r.x - t.x) ^ 2 + (r.y - t.y) ^ 2) / 100) .. " m to go") or "")
                end
            end
            rows[#rows + 1] = row
        end
        return { ok = true, party = HQ.words(L, day).party, walkers = rows }
    elseif step == "spoils" or step == "spoils_battle" then
        -- "Spoils of war" without a real battle: enemy and mine are the fallen on each side
        local enemy = math.max(0, math.floor(tonumber(args.enemy) or 30))
        local mine = math.max(0, math.floor(tonumber(args.mine) or 10))
        if step == "spoils_battle" then
            -- the whole way but the bus: the fight is remembered as HQ.battleEnded remembers one, and the tick judges it
            local after = math.max(0, math.floor(tonumber(CONFIG.SPOILS_AFTER_DAYS) or 2))
            local joined = HQ.battleJoin(L.battle, day, mine, enemy)
            local verdict, why = HQ.spoilsDue({ battle = joined, last = L.last, hq = L.hq }, day + after, w.people, false)
            local plan = "remember a fight that ended today (day " .. day .. ") with " .. enemy .. " of the enemy and " .. mine .. " of yours fallen, as the bus event battle.ended would" ..
                (joined.fights > 1 and ("; with the fighting already remembered that makes " .. joined.enemy .. " and " .. joined.mine .. " in " .. joined.fights .. " fights") or "")
            local forecast = "on day " .. (day + after) .. ": " .. verdict .. " (" .. why .. ")" .. (L.pending and "; a message waits for an answer now, and this waits behind it" or "")
            if not go then return { ok = true, wouldDo = plan, forecast = forecast, done = "nothing: pass go = true" } end
            local okb, eb = HQ.battleEnded({ day = day, mine = mine, enemy = enemy })
            save()
            return { ok = okb == true, did = okb and plan or ("nothing: " .. tostring(eb)), forecast = forecast,
                next = "events_status (spoilsOfWar) now, and again after day " .. (day + after) .. "; if it is raised, answer it in the game" }
        end
        local pr = HQ.prepareSpoils({ enemy = enemy, mine = mine, have = HQ.spoilsHave(w) })
        local shown = { title = pr.title, text = pr.text, first = pr.la, second = pr.lb, ifUnanswered = pr.silentWords,
            fromTheGame = tostring(pr.gameTexts) .. " of its 4 texts are the game's own rows" }
        if not go then
            return { ok = true, wouldDo = "raise \"" .. pr.title .. "\" now, as after a battle with " .. enemy .. " of the enemy and " .. mine ..
                " of yours fallen (the deck's raise; the floor, the days of waiting and the once-in-" .. tostring(CONFIG.SPOILS_EVERY_DAYS) ..
                "-days rule are passed over, and its turn is not used up)", shown = shown, done = "nothing: pass go = true" }
        end
        if L.pending then return { ok = false, error = "a message waits for an answer: " .. tostring(L.pending.title) .. " (nothing was raised)" } end
        if not S.rowsOk then return { ok = false, error = "the events' rows are not in the quest table yet (nothing was raised)" } end
        local ok = HQ.spoilsRaise(w, L, day, pr, true)
        save()
        return { ok = ok, did = ok and ("raised " .. pr.title) or "the director would not raise it", shown = shown,
            next = "answer it in the game; a few seconds later events_status tells under lately what the answer gave" }
    end
    return { ok = false, error = "steps: wood, lean_floor, raise_lean, raise_party, party_walk, party_return, party_settle, watch, spoils, spoils_battle" }
end

-- For the lead, with the player: the parts of the rescue that are not proven. Reads only, unless go = true.
--   { step = "where" }  what a storehouse and a logging camp cost, where the timber is, where it could go
--   { step = "deliver", to = "store" | "granary" | "manor" | "site", n = 1, go = true }
--       one addToInventory of timber (item 16) on that building; "store" is the call the rescue makes, the others
--       are new writes (do one per request, right after a save). Then watch whether builders take the timber from
--       there; if they do, the events setting RESCUE_FALLBACK = "<to>" lets the rescue use it when no storehouse stands.
function Bridge.commands.rescue_step(args)
    args = args or {}
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local item = math.floor(tonumber(args.item) or 16)
    local T = townOf(w)
    local function describe(e)
        if not e then return "none" end
        local inv = {}
        pcall(function() local a = e.obj.Inventory; for i = 1, #a do inv[#inv + 1] = tostring(a[i].Type) .. "x" .. tostring(a[i].amt) end end)
        return (RESCUE_NAMES[e.t] or ("building type " .. e.t)) .. (e.built and "" or " (building site)") .. ", holds " .. holds(e, item) ..
            " of item " .. item .. (#inv > 0 and (" [" .. table.concat(inv, " ") .. "]") or " [empty]")
    end
    local step = tostring(args.step or "where")
    if step == "where" then
        local out = { ok = true, step = "where", stock = stockOf(w, item), loggingCampNeeds = costIn(4, item), storehouseNeeds = costIn(RESCUE_STORE_TYPE, item),
            deadEnds = {}, storehouses = {}, granaries = {}, manor = describe(T.manor), sites = {}, fallback = tostring(CONFIG.RESCUE_FALLBACK or ""),
            rescueWouldUse = "nowhere" }
        for _, f in ipairs(deadEnds(w, T)) do out.deadEnds[#out.deadEnds + 1] = f.stock .. " " .. f.name .. " of " .. f.cost .. ", no " .. f.producerName end
        for _, e in ipairs(T.stores) do out.storehouses[#out.storehouses + 1] = describe(e) end
        for _, e in ipairs(T.granaries) do out.granaries[#out.granaries + 1] = describe(e) end
        for _, e in ipairs(T.sites) do out.sites[#out.sites + 1] = describe(e) end
        local e, words = placeFor(T, item)
        if e then out.rescueWouldUse = words or describe(e) end
        return out
    elseif step == "deliver" then
        local to = tostring(args.to or "store")
        local n = clamp(math.floor(tonumber(args.n) or 1), 1, 10)
        local e = nil
        if to == "store" then e = T.stores[1]
        elseif to == "granary" then e = T.granaries[1]
        elseif to == "manor" then e = T.manor
        elseif to == "site" then e = siteFor(T, item) end
        if not e then return { ok = false, error = "no " .. to .. " in the main region" } end
        local plan = "addToInventory({ Type = " .. item .. ", amt = " .. n .. " }) on the " .. describe(e)
        if args.go ~= true then return { ok = true, wouldDo = plan, done = "nothing: pass go = true to do it (a new kind of write unless to = \"store\"; do it right after a save)" } end
        local before, heldBefore = stockOf(w, item), holds(e, item)
        Bridge.log("events: rescue_step about to " .. plan)
        local ok, err = pcall(function() e.obj:addToInventory({ Type = item, amt = n }) end)
        Bridge.log("events: rescue_step returned " .. tostring(ok))
        return { ok = ok, error = ok and "none" or tostring(err), did = plan, stockBefore = before, stockAfter = stockOf(w, item),
            heldBefore = heldBefore, heldAfter = holds(e, item),
            next = "watch for a few game days whether builders take the timber from there; if they do, the events setting RESCUE_FALLBACK = \"" .. to .. "\" lets the rescue use it" }
    elseif step == "forest" or step == "walk" or step == "linger" or step == "home" then
        return Walk.step(w, T, step, args)
    elseif step == "watch" then
        return { ok = true, step = "watch", watch = S.rwatch or "nothing watched yet" }
    end
    return { ok = false, error = "steps: where, deliver, forest, walk, linger, home, watch" }
end

-- The walk to the woods, one villager at a time, for the lead with the player (see rescue_step above):
--   { step = "forest" }             reads only: the village's middle, the wood found (how far, which way), its
--                                   first spots, and who could walk (name, task, metres to the wood)
--   { step = "walk", go = true }    NEW CALL: setTask(GoToLocation to the first spot) on ONE able villager (name = "..."
--                                   to choose), the nearest idle one otherwise. Watched about 2 s and 10 s later.
--   { step = "linger", go = true }  NEW CALL: setTask(Delaying, where they stand) on the villager of the last walk
--                                   (or name = "..."). Watched the same way.
--   { step = "home", go = true }    proven call: the villager of the last walk sent home with a copy of a housemate's
--                                   Going Home task (needs a housemate on the way home at that moment)
--   { step = "watch" }              what the watch saw: task type, queue, metres moved, metres to the target, speed
-- Without go = true each says what it would do and does nothing. Do one per request, right after a save.
function Walk.watch(kind, p, target)
    local before = { task = p.task, x = math.floor(p.x), y = math.floor(p.y) }
    local Wt = { kind = kind, who = p.name, key = p.key, target = target, before = before, readings = {}, startedAt = os.date("%H:%M:%S") }
    S.rwatch = Wt
    if not Bridge.startTask then Wt.note = "no task loop: run step watch by hand"; return end
    local calls, marks = 0, { 20, 100 }      -- the task loop runs every 100 ms: about 2 s and 10 s
    Bridge.startTask("events_rescue_watch", function()
        calls = calls + 1
        if calls < marks[#Wt.readings + 1] then return false end
        local r = { after_s = math.floor(marks[#Wt.readings + 1] / 10) }
        pcall(function()
            local UNIT = Walk.classes()
            local u = findPath(Wt.key)
            if not isA(u, UNIT) then r.gone = true; return end
            local ts = u.Tasks
            r.task, r.queue = #ts > 0 and math.floor(num(ts[1].Type)) or 0, #ts
            local q = u.realPos
            r.moved_m = math.floor(math.sqrt((num(q.X) - before.x) ^ 2 + (num(q.Y) - before.y) ^ 2) / 10) / 10
            if target then r.toTarget_m = math.floor(math.sqrt((num(q.X) - target.x) ^ 2 + (num(q.Y) - target.y) ^ 2) / 10) / 10 end
            r.realSpeed = math.floor(num(u.realSpeed))
        end)
        Wt.readings[#Wt.readings + 1] = r
        return #Wt.readings >= #marks
    end)
end
function Walk.step(w, T, step, args)
    local UNIT, BM = Walk.classes()
    if not UNIT then return { ok = false, error = "no unit class" } end
    local F, why = Walk.forest(w, T)
    if step == "forest" then
        local out = { ok = F ~= nil, step = "forest", walkSwitch = CONFIG.RESCUE_WALK, lingerSwitch = CONFIG.RESCUE_LINGER, walkers = CONFIG.RESCUE_WALKERS,
            wood = F and { kind = F.kind, lodge = F.lodge, at = F.x .. ", " .. F.y .. ", " .. F.z, metres = F.d, bearing = F.bearing, neighbours = F.nb, band = F.band,
                trees = F.trees, samples = F.samples, ms = F.ms, village = (F.cx or "?") .. ", " .. (F.cy or "?"), spots = #F.spots, why = F.why } or why,
            firstSpots = {}, couldWalk = {}, wouldGo = {} }
        if F then for i = 1, math.min(4, #F.spots) do local s = F.spots[i]; out.firstSpots[i] = s.x .. ", " .. s.y .. ", " .. s.z end end
        local c = Walk.candidates(w, F, UNIT)
        for i = 1, math.min(20, #c) do out.couldWalk[i] = c[i].name .. " (task " .. c[i].task .. ", " .. c[i].d .. " m)" end
        for _, p in ipairs(Walk.pick(c, math.max(0, math.floor(num(CONFIG.RESCUE_WALKERS))))) do out.wouldGo[#out.wouldGo + 1] = p.name end
        return out
    end
    -- one villager: by name, the last walked, or the nearest idle one
    local who = nil
    local cands = Walk.candidates(w, F, UNIT)
    local want = args.name and tostring(args.name) or ((step ~= "walk" and type(S.rwatch) == "table") and S.rwatch.who or nil)
    local wantKey = (not args.name and step ~= "walk" and type(S.rwatch) == "table") and S.rwatch.key or nil
    for _, c in ipairs(cands) do
        if (wantKey and c.key == wantKey) or (not wantKey and want and c.name == want) or (not want and c.idle == 0) then who = c; break end
    end
    if not who and step ~= "walk" and want then
        -- the last walker may be on our own walk (task 17), which candidates() still lists; else not found
        return { ok = false, error = want .. " is not free to be sent now (or not found): nothing was called" }
    end
    if not who then return { ok = false, error = "nobody idle and able right now: try again in a moment (nothing was called)" } end
    if step == "walk" then
        if not F or #F.spots == 0 then return { ok = false, error = "no wood found: " .. tostring(why) } end
        local s = F.spots[1]
        if Walk.nowhere(s.x, s.y, s.z) then return { ok = false, error = "the wood's first spot reads as (0, 0, 0), where the game ends a walk at once: nothing was called" } end
        local plan = "setTask(GoToLocation " .. s.x .. ", " .. s.y .. ", " .. s.z .. ") on " .. who.name .. " (task " .. who.task .. ", " .. who.d .. " m from the wood)"
        if args.go ~= true then return { ok = true, wouldDo = plan, done = "nothing: pass go = true (a NEW call; right after a save)" } end
        Bridge.log("events: rescue_step walk about to " .. plan)
        local ok, err = pcall(function() who.obj:setTask(Walk.pointTask(T_GOTO, s.x, s.y, s.z)) end)
        Bridge.log("events: rescue_step walk returned " .. tostring(ok))
        local now = nil
        pcall(function() local ts = who.obj.Tasks; now = #ts > 0 and math.floor(num(ts[1].Type)) or 0 end)
        Walk.watch("walk", who, s)
        return { ok = ok, error = ok and "none" or tostring(err), did = plan, taskRightAfter = now, next = "rescue_step { step = \"watch\" } in 10 s (task 17 and metres to target falling = walking)" }
    elseif step == "linger" then
        if Walk.nowhere(who.x, who.y, who.z) then return { ok = false, error = "where " .. who.name .. " stands could not be read: nothing was called" } end
        local plan = "setTask(Delaying where " .. who.name .. " stands) (task " .. who.task .. ")"
        if args.go ~= true then return { ok = true, wouldDo = plan, done = "nothing: pass go = true (a NEW call; right after a save)" } end
        Bridge.log("events: rescue_step linger about to " .. plan)
        local ok, err = pcall(function() who.obj:setTask(Walk.pointTask(T_DELAY, who.x, who.y, who.z)) end)
        Bridge.log("events: rescue_step linger returned " .. tostring(ok))
        local now = nil
        pcall(function() local ts = who.obj.Tasks; now = #ts > 0 and math.floor(num(ts[1].Type)) or 0 end)
        Walk.watch("linger", who, { x = who.x, y = who.y })
        return { ok = ok, error = ok and "none" or tostring(err), did = plan, taskRightAfter = now, next = "rescue_step { step = \"watch\" } in 10 s (task 19 and moved about 0 = holding)" }
    elseif step == "home" then
        local H = { session = S.walkSession, untilT = os.time() + 1, people = { { key = who.key, name = who.name, fam = who.fam } }, sent = 0 }
        local home = who.obj.Home
        if not isA(home, BM) then return { ok = false, error = who.name .. " has no home: nothing was called" } end
        if args.go ~= true then return { ok = true, wouldDo = "send " .. who.name .. " home with a housemate's Going Home task (proven call)", done = "nothing: pass go = true" } end
        Bridge.log("events: rescue_step home on " .. who.name)
        local okh, fin = pcall(Walk.home, w, H)
        local hp = { x = 0, y = 0 }
        pcall(function() local l = home:K2_GetActorLocation(); hp = { x = num(l.X), y = num(l.Y) } end)
        if (H.sent or 0) > 0 then Walk.watch("home", who, hp) end
        return { ok = okh and (H.sent or 0) > 0, did = (H.sent or 0) > 0 and ("sent " .. who.name .. " home") or "nothing: nobody of that house is on the way home right now (try again in a moment)",
            how = H.people[1].homed or "not sent", error = okh and "none" or tostring(fin) }
    end
end

-- the stand-in module entry (registered in start() below): the records system copies events.lua with every save and
-- puts it back on a load; the game-update check (compat.lua's contract "events") gates it; the Mod page finds its
-- settings. Its tick does nothing: the work is the plugin's timer.
local MODULE_ENTRY = {
    tick = function() end, plugin = "events",
    records = {
        files = { "events.lua" },
        flush = function() pcall(function() if S.dirty and S.data then save() end end) end,
        -- a new walk session too: walkers recorded before the load are never acted on again
        reload = function() S.data = nil; S.dirty = false; S.rowsOk = false; S.rowsWorld = nil; S.wordsWorld = nil
            S.partyHeld, S.hungerCache, S.partyWood = nil, nil, nil
            S.answers = nil               -- an answer heard just before the load belongs to the game that was left
            S.paths = nil                 -- the objects kept by path (HQ.kept) are looked for afresh
            if type(S.bar) == "table" then S.bar.stale = true end     -- the waiting bars: out, and made again from the loaded records (BAR.pass)
            S.walkLoads = (S.walkLoads or 0) + 1; S.walkSession = "load" .. os.time() .. "." .. S.walkLoads end,
    },
}

-- ---------------------------------------------------------------- the plugin
-- (the real answers, kept before start() puts the platform's stand-ins in their old Bridge.* places)
local realTell, realScrollStale = Bridge.eventsTell, Bridge.eventScrollStale
return {
    name = "events",
    title = "Village events",
    version = "2.3.0",
    api = "1",
    feature = "events",               -- its settings, records and game-update check keep the feature's old name
    about = "Every month or two the village brings you a choice (a pedlar, wolves, a fever, a pot of old coin) that costs or brings silver, goods or goodwill; some are gambles, some follow a storm.",
    author = "Domesday",

    -- The waiting bar's own row on the game's Settings > Mods tab (PLUGINS.md, "A setting's row in the game"). The older
    -- settings of this feature (CONFIG at the top) keep their hand-written rows in the platform's list. The row stays
    -- out of the game (hide: the editor still shows it) until every part of the bar is proven in play: a switch that
    -- does nothing is not shown to the player.
    settings = {
        WAIT_BAR = { type = "bool", default = true, order = 1, since = "2.3.0", hide = not BAR.proven(),
            label = "Show how long a waiting choice still has",
            text = "On: while a message of the village waits unopened, a small bar at the top left of the screen names it and shrinks as its days run out. It goes when you answer. Off: no bar." },
    },

    start = function(api)
        Bridge.mods.events = MODULE_ENTRY
        BAR.set = api.settings or {}
        S.bar.failures = 0                    -- (a restart is a fresh try for the bars)
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("events") then return end        -- the game-update check
            tick()
        end, "tick")
        -- the waiting bars: a timer of their own, so that a failure there never costs the events their tick. It
        -- returns at once unless the bars are proven and switched on, a bar is up, or a manual step's bar is watched
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("events") then return end
            local okb, eb = pcall(BAR.pass)
            if not okb then BAR.fail("look", eb) end
        end, "bar")
        api.provide("events.isWaitBar", BAR.isOurs)   -- for a plugin that reads the game's claim cards: is this one a bar of ours?
        api.command("step", function(args)            -- events_step: the waiting bar's manual steps
            local oks, r = pcall(BAR.step, args)
            if oks then return r end
            return { ok = false, error = tostring(r) }
        end)
        -- the answers others ask for, under the platform's names and the old Bridge.* names; the shared walk helper
        api.provide("news.tell", realTell, "eventsTell")
        api.provide("events.scrollStale", realScrollStale, "eventScrollStale")
        api.provide("events.choice", HQ.choice)       -- a choice of another plugin's on the events' card (Bridge.eventsChoice)
        if Bridge.Domesday then Bridge.Domesday.share("walk", "events", Walk) end
        -- "Spoils of war": the watchers tell of a battle of the player's that is over (this plugin's only handler of
        -- that event; it remembers plain numbers and calls nothing in the game)
        api.on("battle.ended", function(e)
            local okb, eb = pcall(HQ.battleEnded, e)
            if not okb then S.spoilsError = tostring(eb) end
        end)
        -- the same command names as before: events_status, events_soon, events_dry (rescue_step keeps its own name)
        api.command("status", cmd_status)
        api.command("soon", cmd_soon)
        api.command("dry", cmd_dry)
        -- the hunger quests (research\hunger_quests.md): events_quests (dry: would each come now, and why) and
        -- events_quest_step (the test ladder, one step per request)
        API = api
        api.command("quests", cmd_quests)
        api.command("quest_step", cmd_quest_step)
        -- a test stay, as if a guests answer had been chosen: { families = 2, days = 3 } (costs real influence and food)
        api.command("guests_test", function(args)
            args = args or {}
            local w = world()
            if not w then return { ok = false, error = "no settlement" } end
            local L = levelData(Bridge.levelName())
            startGuests(w, L, w.day, { families = math.max(1, math.floor(tonumber(args.families) or 2)), days = math.max(1, math.floor(tonumber(args.days) or 3)) }, tostring(args.title or "Test guests"))
            save()
            return { ok = true, freeHomes = freeHomes(w), influence = tonumber(w.me.influence), food = foodInStore(w), guests = L.guests }
        end)
    end,

    -- switched off or reloaded: the hooks registered once per game run (acceptQuest, refuseQuest, the message box)
    -- are left with nothing to do; the storm listener and the developer command go
    stop = function(api)
        pcall(function() if S.dirty and S.data then save() end end)
        pcall(BAR.dropAll, "the plugin stops")        -- the waiting bars go with the plugin (a manual step's test bar too)
        if Bridge.Domesday and Bridge.Domesday.off then Bridge.Domesday.off("events") end
        Bridge.eventAnswered, Bridge.eventMessageBuilt, Bridge.eventSweep, Bridge.eventsCalamity = nil, nil, nil, nil
        Bridge.commands.rescue_step = nil
        S.partyHeld = nil                  -- nobody is held for the hunting party while the feature is off
        API = nil
        if Bridge.mods.events == MODULE_ENTRY then Bridge.mods.events = nil end
    end,
}
