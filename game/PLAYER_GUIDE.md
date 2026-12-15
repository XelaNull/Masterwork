# The Domesday mod: a player's guide

The mod adds a number of small features to Manor Lords while the game runs. It changes none of the game's files. Nearly every feature can be switched off, and most have a few dials, on the **Mod** page of the Domesday editor. Names in "quotes" below are settings and labels as that page or the game shows them. A few settings have no label on that page yet; they are listed under "All settings" by their internal names, written here in capitals (for example `CARD_ENABLED`).

## 1. The settlement and its workers

### Worker experience

**What changes.** Every person earns points in the trade they work at and rises through five ranks. The skill belongs to the person: it goes along to another workplace of the same trade, and a different trade starts its own count. Points stop at 500.

| Rank | Points | Workshops that craft | Other workplaces | Gardens, orchards, animals, hives |
|---|---|---|---|---|
| Novice | 0 | nothing | nothing | nothing |
| Apprentice | 100 | +3 Labor Speed | walk 3% faster | 5% more produce |
| Journeyman | 200 | +6 | 6% | 10% |
| Expert | 300 | +10 | 9% | 15% |
| Master | 400 | +14 | 12% | 20% |

Points come from time spent at work, a little more for each finished craft (more for goods made from two or more inputs, most for arms and armour), and, for everybody who lives on a plot with a garden, orchard, animals or hives, 0.15 a day without having to work.

Each worker's own rank counts. A workshop counts as one that crafts once it has finished its first craft; until then its people get the walking bonus instead. Faster walking applies only while a worker is on a work task.

A household workshop also gets an input back now and then: 4 to 16 for every 100 items it makes, by rank, averaged over the people of the plot. A plot whose people are all masters makes about 5 extra items in 100. A plot is given at most two of these extras (inputs, items or produce) at a time, about once a minute.

**Where to see it.** On a building's panel, on the line under its name, after the region: "Journeyman 245/300, 3 people". That is the average of the people who work there. The game's Labor Speed and Efficiency figures include the bonus (inputs given back are not in Efficiency), and their pop-ups have a "Rank" row. On the People tab each family's line starts with its rank, each name shows the time in the trade, and a row at the foot gives the workplace's rank. The Mod page has a "Workers" block.

**What to do.** Leave families where they are. A son or daughter who takes up a trade a parent knows starts with a fifth of the better parent's points, at most 100. This happens once per trade.

**What not to expect.** Speed: a full-time hand earns about 0.15 a day and needs nearly two game years for a rank. Storehouse and granary hands, who carry all day, rank up in about a year. The game has no item quality, so the benefits above are all there is.

**Settings worth knowing.** "Pace of learning" (2 doubles it); "People earn experience" (off: nobody earns, nothing is lost).

### The royal tax message

The game piles one "A New Message" scroll on another, one for each unread letter or waiting event, and their numbers end up printed over each other. With the mod only the top scroll shows. When more than one is waiting it carries their number, and the next one appears as soon as you open it. The scroll of a village event that no longer waits for an answer, such as one settled by silence, is taken away.

The game's "Royal Tax increased" message is an empty black box that returns every time the tax rises. The mod writes its words, with the amount the Crown will expect when the tax next falls due, and shows it at most once in 180 game days on each map; in between it is accepted for you. If the game gives no amount, the message says the tax was raised, without a figure. Other messages without a picture lose their black box. Besides watching for new messages, the mod looks over the screen every few seconds for one it has not seen yet, so the first message after the game starts is caught too, at worst a few seconds late.

Settings: "Show it at most once in" (0: every time the tax rises), "Never show it", "Remove empty pictures", "One message scroll, with the count". The "Messages" switch turns all of it off.

### A villager's card

**What changes.** Pick the game's magnifying glass and click a villager. A card opens beside them, and the camera follows them with the game's own follow. The card shows:

- the name, and the family: husband or wife of, father or mother of, son or daughter of, with brothers and sisters, or "living alone". A retainer is "a retainer of your household", with the lines of his service record;
- the trade and the workplace, with the person's own rank ("Journeyman, 245 of 300"), and the ox-driving level when there is one;
- home and region; what they are doing now, where, and what they carry;
- whether the household is short of food, firewood or clothes, and any sickness or hurt;
- how long they have been in the village ("in the village since the spring of year 3"), with the storms and winters they have seen;
- while they are followed, "Today:", the last few things they did, with the hour;
- at the foot, a line they say. It speaks of what weighs on them most: someone gone from the household in the last 60 days, sickness, hunger, a cold hearth, ragged clothes, the weather, the latest village event, a new rank, pride in the trade, or else the work in hand or the season. Some lines are the game's own subtitles. The line is written, not spoken.

**Following.** While the camera follows, a button "Stop following <name>" sits at the bottom centre of the screen, in the game's own button style. Click it to end the follow; the card closes with it. Moving the camera ends the follow the game's way, and the card goes too. A card that is not following closes by itself after 25 seconds, on a click that is not on a villager, or when the map, a menu or a cinematic opens. A click on another villager moves the card and the camera to them.

**Ctrl+K** does the same from the keyboard: on a villager under the cursor it opens the card (without following); with a card open and nobody else under the cursor it follows; while following it stops.

**Settings.** The card has no card of its own on the Mod page yet; its switches are under "All settings", in the `villager` group. A fresh install has the card, the follow and the button off. To have them as described, switch on `CARD_ENABLED`, `FOLLOW_ENABLED` and `STOP_ENABLED`, and set `CLICK_SOURCE` to `lmb_key` (a click of the left mouse button). Without a click source only Ctrl+K opens the card. Also `CARD_SECONDS` (25) and `KEY` (the letter for Ctrl, K; a new letter works from the next start of the game). `VOICE_ENABLED` and `SAY_ENABLED` (the villager answers aloud, the line floats above them) are off and have not been tried in play.

### The life journal

The mod keeps a journal for every person in the town, a few families every few seconds, and changes nothing in the game. It notes the day a person was first seen, how they came (with the family, or born, wed or taken in), when the family's work or home changed, when the household went short of food, firewood or clothes, sickness and hurts, a new rank in the trade, and who is gone from the household. For the town it notes thunderstorms, heavy rain, snow, drought, hard frosts, the coming of winter and the village events. It keeps the last 30 lines per person and 120 for the town. The card draws on it; there is no page to read it in full yet. "Journal" is `JOURNAL_ENABLED` under "All settings".

### The end of a game

When a game ends, the game's own summary screen shows eight counts and then the developers' line "Work in progress! Expect more cool data here in the future." The mod puts the story of your game there instead. After a defeat it says how it ended (for example that the village stood empty, the approval at the end, how many families leave each month at that approval, and what weighed on your people, in the game's own words: Cold, Hunger, Homelessness), then the days it turned on (the first household short of firewood or food, sickness, each family that left and how many remained, approval falling past the marks where families stop coming and start leaving, storms, battles, the village events you answered), then the numbers (most people at once, families and approval month by month, the worst day for firewood and food), and last one line on what would have helped. The line under "You have been defeated." gives the reason. After a victory the same screen tells the road there.

The mod keeps the record for this while you play, once a game day, and it follows your saves. A game that was already running before the mod had this feature gets a shorter story, told from the villagers' journal. Nothing in the game is changed, and there is no new message.

### Things the game left unfinished, now finished
- **The end of a game** also tells of your purse, your battles and the other lords: Regional Wealth and Treasury
  from the first day to the last, the days you spent in debt, how many battles you fought and what they cost, your
  Influence and King's Favor, and your good name among the lords.
- **Spoils of war.** A short while after you win a battle against a real force (at least 20 of the enemy fallen,
  and more of theirs than of yours), your men find a stash among the enemy's belongings: send it to your people
  (bread and ale, Influence) or keep it for your treasury (silver). At most once in 45 days.
- **The claim card's two dead buttons.** When another lord presses a claim on one of your regions, the King's
  Favor button refutes the claim for 1 King's Favor, and the coins button pays the claimant (100 Silver, 50 more
  each time you pay the same lord) to withdraw every claim and challenge against you. Hover a button to see the
  cost; a click you cannot pay for does nothing.
- **A third way to claim a region: By the sword.** On the map, the panel of a region you click has the game's two
  claim buttons (Influence, King's Favor). The mod adds a third, By the sword. It presses a claim without spending
  Influence or King's Favor, but only while one of your rallied squads with at least 12 men stands in that region;
  otherwise it is dimmed and its tooltip says what is missing. Settings, Claims: the switch for the button and the
  number of men. (The button shows; a click that lays a claim has not been tried yet.)
- **A fair fight.** The game makes a lord with a village pay for his army as you do; the baron is the one lord it
  lets off (he pays 1 silver a month for any hired company and is given silver every month). Here the baron has a
  purse of coin he earned and pays his hired companies from it what you would pay; his silver in the game is kept
  down to that purse. Each month he earns what you earn: the number the game shows beside your own coins, but
  never less than 150, which pays the one army the game hires him for a battle over a region ("The baron earns what
  you earn", "The least the baron earns a month"). With that switched off he earns by his land instead: 60 a
  month for every region with a village and nothing for one without. A company he cannot pay
  holds back in battle against you (75% off its attack, defence and block) and leaves him one squad after another;
  it holds back until the last has gone. A company sent home this way may still stand in the game's list of hired
  companies, though none of its men are left. One thing this cannot stop: the army the game itself hires for the
  baron when he stands in a challenge comes whatever is in his purse, because the game does not check his silver
  for it. You can at least have it priced as yours would be: with "The baron's own army: its hire costs what yours
  would" on (off on a fresh install), that army costs for each of its squads what a squad of a hired company costs
  you, 150 or 210 silver where the game's list says 90. The price counts for armies hired after you switch it on.
  The game takes it from him once, at the hire; on the mod's books it is what the army costs him each month, like
  any other company, so an army his purse cannot pay holds back and goes home. A purse filled before empty land
  stopped earning can be counted again by today's rule; that is a developer step (`fair_fight_step`, step
  `purse_recount`), not a setting, and it only ever lowers the purse: what he spent stays spent, and silver you
  gave him stays his. Every other lord's army eats as
  yours does: every squad he has called to arms, and every squad of a company he hired, needs one food a day for
  every 20 men, at least one. The numbers are your own Provisions settings. The food
  comes from the stores of his villages; a region of his with no village gives 2 food a day, enough for 40 men, and
  what is not eaten that day is gone. His own men eat first, then his hired companies, the dearest last. A squad that
  goes without for 2 days in a row fights 25% worse against you; after 5 days his hired squads go home. Squads of
  his that are stood down eat nothing, just like yours. When you are outnumbered in battle your men fight harder:
  nothing below 3 to 2, +15% at 2 to 1, +30% at 3 to 1, at most 40%. On another lord's region the region panel has
  a "Buy off his hired men" button: it pays his strongest company to hold back for 30 days, and its tooltip shows
  his coin, his companies and his food. A battle for a region goes to the side that holds the field: the side that
  alone has men in the contested region (squads called to arms or hired, not fleeing) for 5 days in a row wins it,
  once the other side has had 20 days to come, or at once if its men were there and are gone. The game by itself
  only looks at a small circle round the battlefield and gives the region to the challenger when nobody stands in
  it, even if he never came. The rule is the same for you and for the other lords, a day of fighting in the region
  is not counted, and it never takes your last region. Not yet: food really leaving his stores (his villages' stock is only counted
  each day), and his own militia going home when starving (they only fight worse).
- **Missing words.** Three approval factors that had no name (Starvation, Freezing, Not enough Leather at the
  Marketplace) and the tick box "Skip all future Tutorials", which showed a code name.
- **The life journal** follows each household when another family leaves the village: the families that stay keep
  their history, and only the people who really left get "Left the household".

### Unfinished buildings

Report only. The mod checks the three buildings the game hides as unfinished (Firewood Cart, Food Cart, Dyer's Workshop) and would add one to the build menu if nothing were missing from it. In this version of the game none passes. It also reports on the best retinue armour, unfinished policies and hidden squad skills, and changes none of them. The report is in the Mod page's "Unfinished parts of the game" block.

## 2. The land

### Farmhouse fields

**What changes.** A farmhouse can be told to work only the fields you pick. The mod then keeps the farmhouse's work area on exactly those fields, a little clear of the middles of other fields.

**What to do.** Use the game's own work-area tool on the farmhouse.

1. Make the work area small (30 m radius or less) and place it on a field. Up to 4 m outside the field's edge still counts. That field is now the farmhouse's own. A larger area counts the same way if it reaches the middle of no other field. If the farmhouse's work area was already limited, the first pick also keeps the fields that area held.
2. Place it on an own field again to take that field off. When the last one goes, the farmhouse gets back the work area it had before.
3. Reset the work area to forget the list and hand the farmhouse back to the game.

A pick is noticed within a few seconds. A field counts as inside a work area when its middle is. Once a farmhouse has own fields, a larger area drawn over several fields makes exactly those its list. A farmhouse without own fields keeps such an area as an ordinary one, and the mod leaves it alone.

**Where to see it.** Beside the farmhouse's work area: "Own fields: 3 of 9" (9 is the number of your fields in that region). The People tab lists them by crop and size ("oats 0.6"). The Mod page has a "Farmhouse fields" block.

**What not to expect.** Own fields that cannot share one work area without taking in a field that is not the farmhouse's own are worked in turn, harvest before sowing before ploughing. The farmhouse moves on to the next ones when nobody has worked the current ones for 2 days.

If own fields need work and nobody has been on any of them for 3 days, the mod widens the area to the fields' whole outline. If still nobody comes within 3 more days, it lifts the limit until that work is done. This only happens for a farmhouse that is built, not paused, and has families.

Ploughing and sowing have been seen to follow the rule; harvest has not been seen yet and is assumed to.

**Settings.** "Farmhouse fields" (off: every farmhouse gets back the work area you had set yourself); "Pick fields with a small work area"; "Largest area that counts as a pick"; "Slack around a field's edge"; "Days before moving to the next fields"; "Days before the limit is eased".

### Ox driving

**What changes.** Driving an ox at the plough is a skill. The driver earns a plough-day for every game day he or she is seen driving. A beginner's ox balks now and then: it stops dead for 3 seconds, and the driver waits behind it. The table gives the share of ploughing time lost to balking. An expert's or master's ox walks a little faster.

| Level | Plough-days | Ploughing time lost | Pace |
|---|---|---|---|
| Novice | 0 | 12% | |
| Apprentice | 75 | 8% | |
| Journeyman | 190 | 4% | |
| Expert | 330 | 2% | 2% faster |
| Master | 500 | none | 5% faster |

**Where to see it.** The farmhouse's People tab ("Apprentice ox driver"), from the first plough-day on, and the Mod page's "Ox driving" block, which lists every driver.

**What not to expect.** A regular driver earns some 70 to 80 plough-days a year, so a master takes about seven years. People ploughing by hand, and oxen carting the harvest or hauling timber, are not touched. Whatever the settings, no level loses more than 30% of its time, and no ox goes more than 15% faster.

**Settings.** "Ox driving"; "Pace of learning"; the lost time, the faster ploughing and the plough-days for each level.

### Hunting and fishing

**What changes.** The game has a reserve of its own for every herd and pond: the number on the limits tab of a hunting camp or fishing hut, below which nobody hunts or fishes. The mod keeps that number sensible. It raises a reserve that is too low to the share of the full herd or pond that should stay: 60% where novices work and 50% where masters do, with the ranks between in equal steps (the least practised staffed workplace of that kind in the region counts). The reserve is never set under 25% of full, nor under 8 animals in a herd. It also mends a reserve that no longer fits: the game's default for a herd or pond of a size it no longer has, or a number higher than the full herd, at which nothing could be hunted at all. Such a number is set to the game's own default for the present size: lowered at once where it was too high, raised step by step where the herd or pond is depleted, so that a workplace is not left idle for a year.

Nobody is paused. Hunters and fishers stop at the reserve by themselves, as the game has them do, and start again when the herd or pond has grown.

Any other reserve at or above the mod's share stands, whoever set it. The game's own defaults (90% of a herd, 70% of a pond) are stricter than the mod's, so in a game where they fit and you have not lowered them the mod changes nothing. A young village on a poor start gets a gentler reserve in its first year, and the village events' "lean times" lower it for a while.

**Where to see it.** The workplace's limits tab shows the reserve, as it always did. Its People tab has a "Pond" or "Herd" row with the stock and the reserve ("Herd: 11 of 18 animals. Hunting stops at 11 (the game's reserve)"), and says so when the mod has set the number or would set it. That row is drawn by Worker experience and needs its "Show ranks on the People tab". The Mod page has a "Hunting and fishing" block.

**What to do.** Nothing. You can still set the reserve yourself on the limits tab; a number at or above the mod's own is left alone. A workplace paused by an earlier version of this mod stays paused until you resume it with the game's own pause button; the row says so.

**What not to expect.** No animal or fish is ever added. A reserve you set high stays high, as long as it is not more than the full herd or pond. Hunting has been watched in play; the fishing reserve has been read but not yet watched at a pond. During a drought a pond's reserve is left alone until it has passed.

**Settings.** "Sustainable hunting and fishing" (off: nothing is read, shown or set; reserves already set stay as they are); "Set the game's reserve automatically" (off: the mod only shows the reserve it would set).

## 3. The retinue

**Experience.** The game gives retainers experience in battle but neither saves nor uses it. The mod keeps it and turns it into a bonus to attack and defence: nothing at the starting 5, up to +30% at 41. A fallen man's experience is gone. Settings: "Experience kept from each battle", "Bonus at full experience", "Experience for the full bonus".

**Training.** Melee training grows from 2 to at most 5: about half a point a year stood down, a point and a half rallied, and a little with every fight. Archery (to 3) grows only for a man with a ranged weapon. Full training gives +10% attack and block, or ranged attack.

**Quirks.** Thirty of the game's 53 quirks now change a stat a little, never by more than 10%. A berserker hits harder and guards worse.

**Service records.** Each retainer has a record: days served, battles survived, comrades lost. Service can change his quirk:

- veteran, after surviving 5 battles;
- scarred, after a heavy defeat (a third of the retainers in the battle fell, and at least 2) or after his squad broke and fled;
- coward, after breaking a second time;
- chess master, after 360 days of service with no battle in the last 360 days (plus up to 90 days, different for each man, so that men who joined together do not all change on one day).

Service only replaces a quirk that has no effect, or one that service itself gave him. A man who came with a quirk that has an effect, a born coward included, keeps it. A coward made by service becomes a veteran after 5 battles in which he stood firm. After a change a man must survive 3 battles before service can change him again, and no man changes more than three times. Settings: "Service can change a quirk", "Battles survived to become a veteran", "Battles between two quirk changes".

A man breaks when the game shows his retinue squad fleeing on at least two looks, 3 seconds apart, in one battle (an ordered retreat does not count). The game's morale number never moved in any recorded battle, so the mod watches the squad's own fleeing state instead. This is untested in a real rout; the Mod page keeps each recent battle's readings so it can be checked. Settings: "Men can break", "How long the squad must flee", "Times a man must break to be a coward".

A record also shows how many foes fell in his battles (deaths in the enemy squads his squad fought), only for battles where the mod could read them. The squad kill count the game never filled in is gone from the retinue screen. Two men of the same name each see their own record, quirk and training, and a new recruit never takes over an absent or fallen namesake's record, nor a renamed man's training.

**The skill tree.** The retinue's expertise is the sum of its living retainers' experience. Four tiers open as it grows, and you choose one skill in each. All skills together never move one stat by more than 10%.

| Tier | Opens at | Choose one |
|---|---|---|
| I Drill | 25 | Sword drill, Shield drill, Even drill |
| II Tactics | 60 | Press the attack, Hold the line, Close order |
| III Arms | 150 | Shock, Guard, Armour breakers |
| IV Household | 300 | Lord's champions, Iron guard, Old campaigners |

**Where to see it.** On the game's retinue screen. The heading shows the selected retainer's rank: Recruit at 5 experience, Seasoned at 14, Hardened at 26, Champion at 41. The bar shows his progress to 41. Under "Defeated foes" are the retinue's expertise, the chosen skills, and the man's record, quirk and training. The four rows are the tiers: a bright slot is chosen, a half-bright one can be chosen, a faint one is locked. Hover a slot for its effect.

**What to do.** Click a slot, or press Ctrl+M to mark the next open tier and Ctrl+N to switch its skill.

**What not to expect.** Skills cannot be changed during a fight ("Lock choices during a fight"). If a veteran dies and the expertise falls below a tier, that tier sleeps; your choice is kept. No squad ability, morale or stamina is changed.

## 4. Letters and other lords

**What changes.** In the game the other lords never read their letters. With the mod they answer 2 to 4 game days later. The letter screen gains new paragraphs: compliments, insults and apologies, asking for news, a word for or against another lord; gifts, feasts, loans and their repayment, silver for a lord's voice at court or your own voice for silver; oaths of peace, warnings, marriage ties, and renouncing an oath. A plain request for silver can be haggled over. The game's own threat, war, peace for a price and claims are untouched.

Lords also write first now and then: the first time some 20 to 80 days after you have become acquainted, then every 90 to 210 days, and only when nothing else is open between you. A lord at war with you does not write first, and neither do bandits.

After a calamity of the weather that cost you something (section 6), each lord you know writes about it once, within 40 days, when nothing else is open between you. A good friend (friendship 30 or more) sends silver toward the rebuilding, or his sympathy. A lord who is merely friendly sends his sympathy; after a severe calamity he may instead ask to borrow, because the same weather struck his lands. A rival, or a proud lord who does not like you, mocks you. This needs "Lords write first".

**How an answer is decided.** By friendship, by the lord's character (pride, greed, warmth), by what has passed between you, and by your good name. Kept oaths and repaid loans raise your good name; broken ones lower it with every lord.

**What to do.** Greet a lord first, with the game's own greeting. A paragraph shows only when it makes sense: an apology when there is something to mend, "I accept" only after an offer.

One matter at a time. From the moment you send one of the new paragraphs until he has answered, and while a matter he raised waits on your answer, most of the new paragraphs are held back, and so is the game's own request for silver. The feast, the loan, the oath of peace, the marriage tie, renouncing an oath and a word about another lord have rules of their own and stay on offer. A matter he raises is a request for a loan, an oath of peace, a demand for an apology, or the terms or offer of silver he answers you with; your answers to it are on the letter screen until you have answered. A gift he sends can be thanked for, but holds nothing back.

Silver you name in a gift, a feast, for a lord's voice or as a dowry leaves the treasury as soon as the mod sees the letter, within seconds of sending it. So does influence you offer for silver. What he declines comes back with his answer. A letter more than 30 days old when the mod first sees it is still answered ("Answer old letters too"), but nothing is taken for it.

**Where to see it.** The game's letter screen. Its "Current relations" (left empty by the game) shows the friendship, from -100 to 100, with a word for it; hover it for the lord's character, your good name, what is waiting on your answer, and any debt or oath between you. The Mod page shows the same for every lord, and when an answer is due.

**Silence has a cost.** A lord's request, offer, terms, gift or demand left unanswered for more than 45 days lapses, unless your answer is already on its way. He loses friendship and writes to say so: 8 for an ignored request for a loan, 5 for an oath offered, 4 for a gift never thanked, 3 for his terms (a price to forgive an insult, or a surety for an oath), 2 for an offer of silver, and 10 for a demand for an apology, which also counts as a fresh insult and reaches his friends. Good wishes left unanswered cool him by 2 each time he writes again, and after two he stops writing as a friend until you write to him again. Any letter you send him counts as an answer to his courtesies.

**What not to expect.** A loan a lord gives you is repaid with a tenth more within the year. He reminds you a month before it falls due and demands it on the day. 45 days after that he calls you a defaulter: 25 friendship and 25 good name are lost, and his friends hear of it. An oath of peace lasts a year and a day. A feast works once a year and needs at least 20 silver. A second gift within four months earns half, a third a quarter.

- A surety paid for an oath of peace comes back when the oath has run its course. It is lost if you renounce the oath.
- A lord pays less for your voice at court than he charges for his own, so buying and selling influence is never a way to make silver. What he cannot use of a sum you sent is returned.
- Repaying a debt raises your good name properly only for a real debt: 50 silver or more, held for two months or more.
- At war with a lord nothing is sworn, gifts and feasts come back, and no days are counted against a debt to him.

**Settings.** The "Diplomacy" switch, "Add the new paragraphs" and "Lords answer letters" must all be on. A fresh install has the last two off. "Lords write first" works only while "Lords answer letters" is on. Switching "Add the new paragraphs" off takes effect at the next start of the game. Also "Days to answer a lord" and "Show the friendship on the letter screen".

## 5. Village events

**What changes.** Every 25 to 55 game days something happens: a pedlar at the gate, pilgrims, a poacher, wolves, a pot of old coin. Nothing new comes while an event still waits for your answer. There are 32 events, and five more that only follow a calamity of the weather (section 6). Six belong to a season and come only then (a great stag, a swarm of bees, a storm, wolves, a heavy harvest, the May feast); five need a retinue or neighbouring lords. Each has two answers, and each answer says what it costs and brings: silver, regional wealth, goods, influence, the king's favour, the lords' friendship, your good name, retinue experience. The amounts grow with the settlement. Five are a gamble: the answer gives a hint instead, and a second message tells how it fell out. Where the answers touch your silver, regional wealth, influence or the king's favour, the message says how much you have.

**After a calamity.** When the weather has cost the village something, the next event comes 3 to 8 days later, and it is one of these five if one fits: "Burned out" (a family whose roof burned in a storm or a drought), "A petition to the Crown" (after a severe calamity; a gamble), "Without a roof" (after a flood, a gale or a frost), "Bury the dead" (when somebody died) and "Salvage" (wreckage after a gale or a flood). At most two of them follow one calamity, within 60 days of it.

**Where to see it.** As one of the game's own event messages. The Mod page shows what waits for an answer, when silence will settle it, and when the next is due.

**Silence has a cost.** An event left unanswered for more than 30 days, counted from the day it came up, is settled by silence, and its text says in advance what that means. A problem left alone happens: the rats eat the stores, the fire's cost falls on the village, the wolves and the fever take their chance. A man left in the stocks, a quarrel left to fester, a neighbour's cattle kept without word, the king's clerk kept waiting: each costs a little. An opportunity simply passes. A message of news left unopened is put away after 15 days.

**What not to expect.** No events while your most populous region has fewer than 15 people. The people are counted there, and goods go to that region's stores. Only silver and regional wealth are checked before an event comes: it comes only if you could pay either answer. If the silver or wealth is gone by the time you answer, nothing is taken and nothing given, and a message says so. The same event does not return within 720 days (about two years). Goods go into a finished storehouse or granary of the region (food, ale, herbs and honey into a granary); with no such building their worth is added to the regional wealth instead.

**Settings.** The "Village events" switch, "Add the events to the game" and "Events happen" must all be on; a fresh install has the last two off. "Size of the amounts"; "Days to answer"; "Smallest settlement".

### If your town runs out of timber

**The trap.** A logging camp costs 2 timber, and so does a storehouse. Lose your last logging camp (to a fire, say) while you have fewer than 2 timber, and nothing can ever be built again: the game has no way out of that.

**The way out.** Once a game day the mod looks at your most populous region. If it has no finished logging camp and less timber than a new one needs, and that has lasted two game days, the event "Deadwood" comes: the reeve tells you plainly that there is no timber and no logging camp, so nothing can be built. It comes as soon as no other event waits for an answer, whatever the season, the size of the town or the wait between events. Two answers:

- **Every household to the woods.** Outdoor work (fields, flocks, hunting, fishing, quarries and the like) stops for 2 game days while the village drags in deadfall and hacks down what it can by hand. Then 5 timber (what a logging camp needs, and 3 over) arrive in your storehouse, and a message says so.
- **Buy logs from a passing carter.** The same 5 timber at once, for silver: 4 a log (20 silver), since the market sets no price on timber. When the treasury cannot pay, the answer says so and nothing happens.

Left unanswered for 10 days, nothing is lost. While the town is still stuck, the event comes again 10 days after it was answered or left.

**What not to expect.** The timber goes into a finished storehouse of that region. With no storehouse at all (it needs timber too), the event says that it cannot help yet: a way to bring the logs straight to a building site is still being tested. Timber anywhere in the region counts, including logs waiting at a sawpit. Only timber is watched: every other building material (stone, planks) is made by a building that costs timber, so it comes back once timber does.

**Settings.** Under "Village events": "Rescue a town with no timber" and "Days in the woods". The events report (`events_status`, its "rescue" line) says whether a dead end is seen and what was offered; the Mod page does not show that line yet.

## 6. Extreme weather

**What changes.** The game's own weather has rain, snow, wind, a summer drought and, with its "Weather Events" option, fires from thunder and goods ruined by rain. The mod adds the calamities it lacks, fitted to the season, and at the harder levels whole bad years. A fresh install has it on, at Harsh.

| Level | Calamities a year | Days between two | First one after | Most one calamity may cost: buildings, lives, fields, share of a store | Warning | Years of wrath |
|---|---|---|---|---|---|---|
| Harsh | about 1.5 | 90 to 300 | a year | 1, none, 1, 10% | 3 days | never |
| Brutal | about 3.5 | 45 to 140 | half a year | 2, 3, 2, 20% | 2 days | about 1 year in 5 |
| Extreme | about 7 | 15 to 75 | 30 days | 5, 8, 4, 40% | 1 day | about 4 years in 5 |

"First one after" counts from the start of a game. At Harsh the weather itself kills nobody, and no house, storehouse or granary is touched. At Brutal and Extreme the game's own "Weather Events" option is set to Difficult while the level lasts, and put back after (once that has been tried: see "Effects not yet tried" below). One calamity can bring another a few days after it: 1 time in 10 at Harsh, 3 in 10 at Brutal, 6 in 10 at Extreme, where the second can bring a third. Each calamity has a strength from 1 to 3: mostly 1 at Harsh, mostly 2 at Brutal, 2 or 3 at Extreme. No new calamity comes while fewer than 20 people live in the settlement.

**The seven calamities.**

| Calamity | When | Lasts (by strength) | Outdoor work | What it does |
|---|---|---|---|---|
| A great thunderstorm | April to September, most in summer | half a day to a day and a half | stops; people hurry | 2, 4 or 6 lightning strikes. A strike can set a building on fire, less often where a well is within reach (80 m). At Brutal and above someone out in the open can be struck dead. May bring a flood or hail. |
| Hail | May to August | a few hours to most of a day | stops; people hurry | Flattens standing crops, about one field per strength. A crop brought in before it comes cannot be lost. May bring a flood. |
| A great gale | October to March | 1 to 2 days | stops; people walk slower | Blows down the scaffolding of unfinished buildings (their goods are refunded); at Brutal and above, where there is none, the roof of a workplace falls in, an empty one first. At Brutal and above a falling tree can kill. The fallen trees give firewood to a storehouse. May bring a flood or a frost. |
| The deluge | March to May, September to November | 2 to 5 days | stops; mud in the lanes | Food spoils faster while it lasts (less with a granary). Grain and flour in the stores are soaked. At strength 2 and 3 the lowest sown fields drown. At Brutal and above someone can drown. May bring hail. |
| Drought and wildfire | June to August | 10 to 24 days | goes on; people walk slower | The game's own drought, which withers crops, spoils food and shrinks ponds. Dry thatch catches fire, less often near a well. May bring a thunderstorm. |
| The great frost | December to February | 2 to 6 days | stops; people trudge through the snow | Firewood burns fast: each day about half a firewood a house for each step of strength, less with a dozen a house in store. At Brutal and above someone can be found frozen; the game's own cold may take more. May bring another frost or a gale. |
| A late frost | April and May | half a day to a day and a half | goes on | Kills the young shoots on fields sown early, about one field per strength. |

Never more than half the sown fields are lost to one calamity (two thirds at Extreme), and never more than the level allows in all.

**Years of wrath** (Brutal and Extreme). A whole year bent one way, announced at the start of its season, and never the same kind two years running. Calamities come more often in it, and those it favours come one step stronger.

- **The Great Rains** (April to September): floods, hail and storms; rain on most days; food spoils faster from June. No drought.
- **The Year Without a Summer** (May to August): late frosts into August, hail, even a hard frost in June or July; grey skies and snow showers in summer.
- **The Long Winter** (January to April): hard frosts into April, more gales, late frosts into June; snow in March and April.
- **The Burning Summer** (May to September): long droughts and storms; clear skies, and the game's own drought in July and August. No floods.

**Warnings and tolls.** Each calamity comes with three messages: a warning one to three days ahead that says what to prepare ("2 of the 9 thatched buildings stand within reach of a well", "There are 30 firewood in store for 6 houses"), its arrival, and when it is over, the toll: what burned or fell, which fields were lost, the goods spoiled, where work stood still, the windfall wood, and the dead by name and cause ("Anna was struck down by lightning in the open"). A year of wrath is announced the same way. How well the village was prepared sets the toll: wells near the thatch against fire, firewood against the frost, a granary against the flood, the harvest brought in against hail. The messages come as the village events' news, one at a time, so "Village events", "Add the events to the game" and "Events happen" must be on; without them the weather still comes, unannounced. Once tried, calamities, deaths and the end of each are also written in the game's own log.

**Afterwards.** A calamity that cost something brings its own village events (section 5) and letters from the other lords (section 4). One that only stopped the work for a day brings neither.

**What is never touched.** The manor, wells, the church and the shrine; the last storehouse and the last granary; at Harsh every house, storehouse and granary. No roof falls on a house, a store or a well, and an empty workplace is chosen before one with people in it (the game's own collapse can crush a worker inside). The retinue and soldiers are never hurt by the mod, and it kills nobody who is the last grown-up of their household; only people out in the open are struck, drowned or frozen. Work you paused yourself is left alone, and a workplace you wake during a storm stays awake.

**Effects not yet tried.** Every kind of effect the mod has never made in this game stays locked until it has been tried once, by hand, right after a save (a developer step; the Mod page cannot do it). The record is kept for the whole installation, in the mod's `data\weather_proven.lua`, so a new install starts with all of them locked. In the game the mod was tested in, these have been tried: bringing the weather, lightning, damp stores, the game's drought, raising the game's Weather Events, lines in the game's log, roofs falling in, and deaths. Not yet tried: fires, crops lost, scaffolding blown down, stores lost, and people running home (that one is also off). Outdoor work stopping, the walking pace and windfall wood work from the start.

A locked effect is simply left out of the toll. As things stand in the tested game, a thunderstorm brings lightning but the mod sets no fire (the game's own lightning may, at Difficult); hail and late frosts take no crops; a flood brings the damp, and at Brutal and above may drown someone, but takes no grain and drowns no field; a drought brings the game's drought but no wildfire; a frost burns no firewood from the stores; a gale brings down no scaffolding, though at Brutal and above a roof may still fall in. On a new install, until "Bring the weather" has been tried, a calamity waits after its warning for the game's own weather to match (rain for a storm, snow or hard cold for a frost, the game's drought for a drought), for up to 12 days at Harsh, 10 at Brutal or 8 at Extreme, and passes by if it never does ("Spared"). Until then a calamity stops the outdoor work, changes the walking pace, gives windfall wood and sends its messages, and that is all.

**Where to see it.** The messages and the sky. The Mod page has a "Weather" card; what the weather is doing now (the year, the next calamity, the one under way and its toll so far, which effects are tried) is under "Other reports from the mod".

**Settings.** The "Weather" switch: off puts back everything the weather holds for a while (pauses, pace, spoilage, the sky, the drought, the game's Weather Events), and nothing more happens. "How hard the weather is" (Off, Harsh, Brutal, Extreme); "Omens and tolls as messages"; "How often"; "Smallest settlement"; "Grace for a new game"; a switch for each calamity and for "Years of wrath"; "Most one calamity may cost" (Buildings, Lives, Fields, Share of a store; -1 keeps the level's own); and under "What the weather may do" a switch for each kind of effect.

## 7. Travelling companies

**What changes.** The mod watches the mercenary companies the game offers each month and remembers them, for each map and with the save. Nothing is shown in the game and nothing in it changes. It remembers how often each company came (a company in the offer counts as camped nearby until the month turns), how often you passed it over or hired it, the months you paid, its fights for you, won or lost, the men it lost, how its service ended (destroyed, left unpaid, sent away within 25 days, or dismissed), and which other lords hired it. From that comes what the company thinks of you, from "old friends" to "will not deal with you", fading by half after two years without dealings.

**What they do.** On by default (each kind of change they make was tested in play on 2026-12-01). A company that makes camp sends word: who they are, where, how long they stay, their soldiers and price, what they remember of you and what they think of you, the camp followers with them and the goods their quartermaster has. You can send for their captain or keep them out of the village. A welcomed company's quartermaster offers goods every 8 days, at prices set by their regard and by what your stores lack; camp followers offer their services (a barber-surgeon, an armourer, a scout, a cook, a chaplain, a master-at-arms, a fence of stolen goods); camp life spills into the village (a brawl, fever, deserters who want to settle, a wedding, a theft, dice). They warn you 3 days before they strike camp. Old friends hand back part of the first month's hire, a lord they last marched for takes it ill when you hire them, and leaving a company unpaid costs your good name. Hiring itself stays on the game's own mercenary screen, where each company's card also shows what it thinks of you. A camped company also buys your spare provisions ("They buy your provisions").

**Their camp.** A company you welcome moves its tents near your village: within a minute or so of your answer it picks open ground at the village's edge (clear of buildings, plot yards, roads, rivers, trees and the border, on the side it came from) and pitches two to five tents round a campfire, with sitting logs, barrels, firewood, a rack and a flag, the same pieces as your hunting camp. A note tells you where ("on open ground about 140 m from the village's middle, out past the houses, beside the road"). Rest the mouse on the tents and the band's name shows; click them and their camp opens: what they think of you, their soldiers and price, how long they stay, and four buttons. "Trade" shows what their quartermaster has for you today and buys it with a second click (once every 8 days); "Camp followers" goes through the followers who travel with them, one at a time, and takes one on; "Hire" tells you where to hire them (the army panel's Hire Mercenaries button: hiring stays the game's own); "Close", or a click anywhere else, closes it. The tents are only scenery: the game never saves, counts, taxes or attacks them, and you can walk and build through them (if you build too close, the band moves). They come down when the band leaves, is hired or is barred, and go up again at the same spot when you load a save in which the band is still camped and welcomed. The camp needs the hunting camp's tents to be loaded in your game; without them the note still says where the band camps. Settings: "Their camp can be seen near the village" (off takes every camp down) and "Click their camp to visit them".

**Where to see it.** What the companies remember is under "Other reports from the mod" on the Mod page. The Mod page has a "Travelling companies" card.

**Settings.** The "Travelling companies" switch (off: nothing is watched or remembered); "Add the company messages to the game"; "Companies send word"; "Which arrivals are announced"; "Warning before they leave"; "Their quartermaster sells goods"; "Between two offers of goods"; "Camp followers offer their services"; "Camp life comes to the village"; "Old friends hand back part of the hire"; "They buy your provisions"; "Their camp can be seen near the village"; "Click their camp to visit them"; "Shortest wait between messages"; "Days to answer"; "Smallest settlement"; "Size of the amounts".

## 8. Saves and records

The game knows nothing about experience, service records, chosen skills, own fields, what the lords remember of your letters, the village events, the weather's year and its next calamity, the villagers' journal, or what the companies remember; the mod keeps them in its own files. Each time the game saves, autosaves included, the mod stores a copy for that save, and puts it back when that save is loaded. An older save gets its older records. A save the mod has no copy for (one made before the mod, or written by the editor) gets the nearest copy of the same town, and a new town starts with none. What was in use before a load is kept aside (the last six), so nothing is lost. When you delete a save, its copy is forgotten.

Saving, quitting and loading the same save again has been proven in play. Loading an older save has had less testing: afterwards, look at "Records and saves" on the Mod page, which says where the records came from.

Which effects of the weather have been tried (section 6) is not a record of one save: it holds for every save and town of the installation.

## 9. Keys

| Key | Where | What it does |
|---|---|---|
| B (held) | anywhere | counts as ALT; with the road tool open, hold B and click a road to remove it |
| Ctrl+M | retinue screen | marks the next open tier |
| Ctrl+N | retinue screen | switches the marked tier to its next skill; after the last comes "none" |
| Ctrl+K | in the town | opens the card of the villager under the cursor; with a card open, follows them; while following, stops (section 1) |
| left click | in the town | with the magnifying glass, on a villager: their card, and the camera follows them; on the "Stop following" button: ends the follow. Needs the card's switches (section 1) |

The key that counts as ALT is chosen in the game itself: Settings, Mods, "ALT on another key", "The key that stands in for ALT" (B, N, J, L, Y or Caps Lock: keys the game has no use for). In the editor, "Key that counts as ALT" takes any letter, or a name such as CapsLock. Either way it works at once. A key the game already uses, Ctrl, Shift and the like, or ALT itself is refused, and B is used instead. The two letters under "Retinue skill tree", and the card's `KEY` under "All settings", take effect at the next start of the game. They are not checked against the game's own keys; only a Ctrl letter another mod has already taken is refused (Ctrl+J and Ctrl+H belong to UE4SS). Pick letters the game does not use with Ctrl.

## 10. The Mod page

Open Domesday and choose **Mod**. "Connection", at the top, says whether Manor Lords was found, whether the mod is installed and whether the game is running. The rest of the page appears only while the game runs with the mod.

- **Tuning** has one card per feature, with its switch and main dials. A change takes effect at once and is kept for next time; the Ctrl letters, and switching off "Add the new paragraphs" or "Add the events to the game", wait for the next start of the game. The arrow beside a setting puts it back to its default; "Reset all" does a whole feature, after asking. "All settings" lists the rest under their internal names; those are best left alone. The villager's card, the start-up window and the game-update check have no card of their own yet; their settings are only there.
- **In the game right now** shows what each feature is doing, block by block, starting with "Game updates" (section 11). The weather, the travelling companies, the villagers' journal and the start-up window have no block of their own yet: their reports are under "Other reports from the mod", as the mod writes them. It is read again every 10 seconds while the page is on screen; "Refresh every 10 seconds" switches that off. Each block's "Details" holds the mod's raw report, for troubleshooting.

Nothing on the page touches the save open in the editor.

## 11. Game updates

Each feature has a list of what it needs from the game: screens, fields, data tables and the like. When the game starts, and again for parts that only appear later, the mod checks that list against the running game. It only looks; it changes nothing.

- If a game update has taken away something a feature needs, that feature is switched off instead of misbehaving. The "Game updates" block on the Mod page names it and gives the reason. It is checked again the next time the game starts.
- A feature switched off this way simply stops. What it had already done stays: a hunting reserve it set stays as set until you change it on the limits tab. If "Retinue experience" is the one switched off, quirks, training and skills stop changing stats too, because they share its way of writing them.
- Something only an extra relies on, such as a line of text or a pop-up row, is listed under "Extras the game no longer has". The feature keeps working without it.
- A feature that fails 5 times in a row is paused, so that its errors do not pile up. It starts again when you load a game, start the game again, or the mod is updated.
- The records that follow the save (section 8) are never switched off. If they are affected, the block says their report may be out of date.
- The block also shows the game's version, and when it last changed.
- The villager's card and journal have no such list yet: after an update they may simply stop working, without a word in the block.

A feature can be forced on anyway: under Tuning, in "All settings", in the `compat` group, switch on FORCE_ON_ followed by the feature's name. Only do that if you know the update did not touch it.

## 12. The editor and the start-up window

**Starting with the game.** Once the editor's switch "Start with the game" is on (its Game link panel), the game opens a "Domesday" window each time it starts: the editor's address and a list of what the mod adds. It stays on top of the game while it counts down: 15 seconds the first time, then 12, 10 and 8, and 6 seconds every time after that. Any key, or a click on the window, stops the countdown and the window stays to be read.

| | |
|---|---|
| "Close" (or the window's X) | the window closes and the editor starts as planned |
| "Open editor", or O | the editor opens in your browser now |
| "Don't start the editor", or Esc | the editor is not started this time |
| the countdown runs out | the window closes and the editor starts in the background |

The editor then runs hidden while the game runs and stops when the game closes, unless a save in it has unsaved edits. An editor you started yourself is left alone; the window says when one is already running. A command window may flash for a moment before the window: the game can only start a program that way. Settings, under "All settings" in the `editor` group: `SHOW_WINDOW` (off: no window, the editor starts hidden), `COUNTDOWN_SEC` (0: the shortening countdown; 1 to 60: always this long), `RESTART_COUNTDOWN` (the next start counts from 15 again), `OPEN_BROWSER`, `STOP_WITH_GAME`, and `ENABLED` (off: the game does not start the editor). `Start Save Editor.cmd`, in the `editor` folder, starts the editor by hand.

**The installer.** Double-click `Install.cmd`. It finds the game (the running game, Steam, Epic or GOG); puts in the tested UE4SS (4.0.0), which comes in the release folder, if the game has none, after explaining and asking (a UE4SS you already have is kept); and copies the mod and switches it on. It installs the mod only. The editor is a program of its own: `Start Save Editor.cmd`, in the `editor` folder, builds it on your own computer with the C# compiler that comes with Windows, and the editor's switch "Start with the game" tells the game where the editor is. Your records and settings are never touched. `Install.cmd -WhatIf` shows what it would do.

**Opening saves.** The editor reads saves with its own decoder, so nothing else has to be installed. If an Oodle runtime (`oo2core_*_win64.dll`) is found in your Steam library, the editor still uses it, and saves it writes are compressed as the game writes them. Without one, it writes them uncompressed: larger files, which the game reads and compresses again the next time it saves.
