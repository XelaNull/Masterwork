// Domesday mod catalogue: what each feature of the game mod is called in plain words, and which of its
// settings a player would want to tune. The Mod page (mod.js) draws one card per feature from this list.
//
// The game stays the authority on what exists. A setting listed here that the game no longer reports is
// simply not drawn; a setting (or a whole feature) the game reports and this list does not know still
// appears on the page, under "All settings", with its raw name.
//
// A feature:  { module, title, icon, about, master: { key, help }, settings: [ ... ] }
//   module    the raw name the game uses for the feature (settings_set, settings_reset)
//   master    the on/off switch drawn in the card's heading, if the feature has one
// A setting:  { key, label, help }                                   an on/off switch
//             { key, label, help, min, max, step, unit, scale }      a number
//             { key, label, help, text: true }                       a short piece of text
//             { key, label, help, choices: [{ value, label }] }      a piece of text picked from a drop-down
//             { group: 'Heading' }                                   a sub-heading inside the card
//   say       a fuller name for messages, where the label only makes sense under its heading
//   scale     shown value = raw value x scale (100 turns a share such as 0.25 into 25 %)
//   min, max, step are in shown units; a value can be typed up to two decimals finer than the step
// Values and defaults always come from the game; nothing here says what a setting is set to.
const MOD_CATALOG = [
  {
    module: 'workshop_expertise', title: 'Worker experience', icon: 'users',
    about: 'Every worker earns experience in their trade and rises from Novice to Master. Higher ranks craft faster, walk faster, waste less and produce more.',
    settings: [
      { group: 'Learning' },
      { key: 'ENABLE_WORKED_DAYS', label: 'People earn experience', help: 'Off: nobody earns anything. What was earned is kept.' },
      { key: 'XP_RATE', label: 'Pace of learning', help: 'Multiplies everything anybody earns: 2 doubles the pace, 0.5 halves it.', unit: '×', min: 0, max: 10, step: 0.1 },
      { key: 'POINTS_PER_WORKING_DAY', label: 'Points for a full day of work', help: 'Paid for the time actually spent working; most people work about 40% of the day. A rank is 100 points.', unit: 'points', min: 0, max: 5, step: 0.01 },
      { key: 'POINTS_PER_CRAFT', label: 'Points for a finished craft', help: 'Goes to the worker who made the item.', unit: 'points', min: 0, max: 5, step: 0.05 },
      { key: 'CRAFT_FACTOR_MULTI_INPUT', label: 'Goods made from two or more inputs', say: 'Learning from goods made from two or more inputs', help: 'How much more such a craft teaches than a plain one.', unit: '×', min: 1, max: 5, step: 0.1 },
      { key: 'CRAFT_FACTOR_ARMS', label: 'Arms and armour', say: 'Learning from arms and armour', help: 'How much more such a craft teaches than a plain one.', unit: '×', min: 1, max: 5, step: 0.1 },
      { key: 'POINTS_PER_YARD_DAY', label: 'Points a day for yard trades', help: 'For everybody living on a plot with a garden, an orchard, animals or hives.', unit: 'points', min: 0, max: 5, step: 0.01 },
      { key: 'HEAD_START_SHARE', label: 'Head start in a parent’s trade', help: 'A son or daughter who starts a trade a parent knows begins with this share of the parent’s points.', unit: '%', scale: 100, min: 0, max: 100, step: 5 },
      { key: 'HEAD_START_MAX', label: 'Largest head start', help: 'However much the parent knows.', unit: 'points', min: 0, max: 500, step: 10 },
      { group: 'What a rank gives' },
      { key: 'ENABLE_SPEED_BONUS', label: 'Faster crafting', help: 'Ranked workers in workshops finish a craft with less work.' },
      { key: 'MAX_STROKE_SHARE', label: 'Most work taken off a craft', help: 'The limit on faster crafting, whatever the rank.', unit: '%', scale: 100, min: 0, max: 50, step: 1 },
      { key: 'ENABLE_WALK_BONUS', label: 'Faster walking at work', help: 'Ranked workers at workplaces that do not craft walk faster while on the job.' },
      { key: 'MAX_WALK_BONUS', label: 'Limit on faster walking', help: 'An apprentice walks 3% faster, a master 12%. A lower limit holds every rank to it.', unit: '%', scale: 100, min: 0, max: 12, step: 1 },
      { key: 'ENABLE_THRIFT', label: 'Inputs given back', help: 'A ranked household workshop now and then gets one unit of an input back after a craft.' },
      { key: 'ENABLE_EXTRA_OUTPUT', label: 'Extra items from masters', help: 'A master’s household workshop now and then makes one extra item.' },
      { key: 'EXTRA_OUTPUT_MASTER', label: 'How many extra items', help: 'Extra finished items for every 100 a master makes.', unit: '%', scale: 100, min: 0, max: 20, step: 1 },
      { key: 'ENABLE_YARD_BONUS', label: 'More yard produce', help: 'Ranked gardens, orchards, animal yards and hives give a share more.' },
      { key: 'MAX_HOUSEHOLD_SHARE', label: 'Limit on household benefits', help: 'Holds inputs given back, extra items and extra produce to this share. None goes above 20% in any case.', unit: '%', scale: 100, min: 0, max: 20, step: 1 },
      { group: 'On the building panel' },
      { key: 'PANEL_ENABLED', label: 'Show the rank under the building’s name', help: 'Off: nothing is written on the building panel.' },
      { key: 'ENABLE_PEOPLE_TAB', label: 'Show ranks on the People tab', help: 'Each person’s rank and time in the trade.' },
      { key: 'ENABLE_FIGURES', label: 'Add the bonus to the game’s figures', help: 'Raises the Labor Speed and Efficiency figures to match. Off: the effects stay but the figures do not show them.' },
      { key: 'ENABLE_ROWS', label: 'Explain the bonus in the pop-ups', help: 'Adds a rank row to the Labor Speed and Efficiency pop-ups.' }
    ]
  },
  {
    module: 'animal_handling', title: 'Ox driving', icon: 'field',
    about: 'Driving an ox at the plough is a skill. A novice’s ox balks now and then; a master’s never does and ploughs a little faster.',
    master: { key: 'ENABLED', help: 'Off: every ox goes at the game’s own pace and nobody learns. What was learned is kept.' },
    settings: [
      { key: 'XP_RATE', label: 'Pace of learning', help: 'Plough-days earned for each day spent driving: 2 doubles the pace, 0.5 halves it.', unit: '×', min: 0, max: 10, step: 0.1 },
      { group: 'Ploughing time lost to a balking ox' },
      { key: 'BALK_NOVICE', label: 'Novice', say: 'Time a novice loses to balking', help: 'Raise it and a beginner’s ploughing takes longer. The mod never lets any level lose more than 30%.', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'BALK_APPRENTICE', label: 'Apprentice', say: 'Time an apprentice loses to balking', help: '', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'BALK_JOURNEYMAN', label: 'Journeyman', say: 'Time a journeyman loses to balking', help: '', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'BALK_EXPERT', label: 'Expert', say: 'Time an expert loses to balking', help: '', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'BALK_MASTER', label: 'Master', say: 'Time a master loses to balking', help: '', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { group: 'Faster ploughing' },
      { key: 'BOON_EXPERT', label: 'Expert', say: 'Faster ploughing for an expert', help: 'How much faster the ox walks for an expert driver. The mod never gives more than 15%.', unit: '%', scale: 100, min: 0, max: 15, step: 1 },
      { key: 'BOON_MASTER', label: 'Master', say: 'Faster ploughing for a master', help: 'How much faster the ox walks for a master.', unit: '%', scale: 100, min: 0, max: 15, step: 1 },
      { group: 'Plough-days needed for each level' },
      { key: 'DAYS_APPRENTICE', label: 'Apprentice', say: 'Plough-days to become an apprentice', help: 'Everybody starts as a novice. A regular driver earns roughly 70 to 80 plough-days a year.', unit: 'days', min: 1, max: 3000, step: 5 },
      { key: 'DAYS_JOURNEYMAN', label: 'Journeyman', say: 'Plough-days to become a journeyman', help: '', unit: 'days', min: 1, max: 3000, step: 5 },
      { key: 'DAYS_EXPERT', label: 'Expert', say: 'Plough-days to become an expert', help: '', unit: 'days', min: 1, max: 3000, step: 10 },
      { key: 'DAYS_MASTER', label: 'Master', say: 'Plough-days to become a master', help: '', unit: 'days', min: 1, max: 3000, step: 10 }
    ]
  },
  {
    module: 'stewardship', title: 'Sustainable hunting and fishing', icon: 'fish',
    about: 'Hunting camps and fishing huts rest when the herd or the pond runs low, and go back to work once it has recovered.',
    master: { key: 'ENABLED', help: 'Off: everything the mod put to rest is woken, and nothing more is done.' },
    settings: [
      { key: 'ENFORCE', label: 'Rest workplaces automatically', help: 'Off: the mod only works out when it would rest a workplace and never pauses one.' },
      { group: 'How much must be left' },
      { key: 'FLOOR_SHARE_NOVICE', label: 'Stock a novice must leave', help: 'Share of the full herd or pond. At or below it the workplace rests. Raise it for a safer stock, lower it for a bigger catch.', unit: '%', scale: 100, min: 5, max: 95, step: 5 },
      { key: 'FLOOR_SHARE_MASTER', label: 'Stock a master must leave', help: 'The ranks in between go in equal steps. The rank is that of the people who work there.', unit: '%', scale: 100, min: 5, max: 95, step: 5 },
      { key: 'HARD_MIN_SHARE', label: 'Hard minimum', help: 'The stock is never let below this share of full, even if you wake the workplace yourself.', unit: '%', scale: 100, min: 0, max: 90, step: 5 },
      { key: 'HARD_MIN_ANIMALS', label: 'Fewest animals in a herd', help: 'A herd that reaches zero is gone for good. Not used for fish.', min: 0, max: 30, step: 1 },
      { group: 'Going back to work' },
      { key: 'RESUME_BAND_SHARE', label: 'Recovery before work resumes', help: 'A resting workplace wakes once the stock is this much of full above what it must leave.', unit: '%', scale: 100, min: 0, max: 50, step: 1 },
      { key: 'RESUME_BAND_MIN', label: 'Smallest recovery', help: 'However small the herd or pond, work resumes only this many animals or fish above what must be left.', min: 0, max: 50, step: 1 }
    ]
  },
  {
    module: 'retinue', title: 'Retinue experience', icon: 'shield',
    about: 'Retainers keep the experience they earn in battle, and it gives them a bonus to attack and defence.',
    settings: [
      { key: 'GAIN_SCALE', label: 'Experience kept from each battle', help: '100% is the game’s own pace, about 3 to 6 a fight. Lower it and retainers gain experience more slowly.', unit: '%', scale: 100, min: 0, max: 100, step: 5 },
      { key: 'MAX_BONUS', label: 'Bonus at full experience', help: 'Added to a retainer’s attack and defence once he is fully experienced. Until then he gets a share of it.', unit: '%', scale: 100, min: 0, max: 100, step: 5 },
      { key: 'FULL_XP', label: 'Experience for the full bonus', help: 'Raise it and the bonus takes longer to earn. Every retainer starts with 5. The retinue screen’s bar and its highest rank follow this value.', min: 6, max: 500, step: 1 }
    ]
  },
  {
    module: 'training', title: 'Soldier training', icon: 'swords',
    about: 'Retainers’ melee and archery training grows with time, drill and fighting, and gives a small bonus in combat.',
    master: { key: 'ENABLED', help: 'Off: training stops growing and its bonus is taken away. What was already earned is kept.' },
    settings: [
      { group: 'How fast training grows' },
      { key: 'PER_DAY_IDLE', label: 'In 100 days stood down', say: 'Training gained in 100 days stood down', help: '0.15 is about half a point a year.', unit: 'points', scale: 100, min: 0, max: 5, step: 0.05 },
      { key: 'PER_DAY_RALLIED', label: 'In 100 days rallied', say: 'Training gained in 100 days rallied', help: '0.4 is about a point and a half a year.', unit: 'points', scale: 100, min: 0, max: 10, step: 0.05 },
      { key: 'PER_XP', label: 'For each point of battle experience', say: 'Training gained for each point of battle experience', help: 'On top of the experience itself.', unit: 'points', min: 0, max: 1, step: 0.01 },
      { group: 'How far it goes' },
      { key: 'MELEE_CAP', label: 'Highest melee training', help: 'Training stops growing here. Retainers start at 2, so 2 means no melee training.', min: 2, max: 20, step: 0.5 },
      { key: 'ARCHERY_CAP', label: 'Highest archery training', help: 'Only a retainer with a ranged weapon trains archery. He starts at 0, so 0 means no archery training.', min: 0, max: 20, step: 0.5 },
      { key: 'MELEE_ATT_MAX', label: 'Attack bonus at the highest melee training', help: 'Less training gives a share of it.', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'MELEE_BLOCK_MAX', label: 'Block bonus at the highest melee training', help: 'Less training gives a share of it.', unit: '%', scale: 100, min: 0, max: 30, step: 1 },
      { key: 'ARCHERY_RANGED_MAX', label: 'Ranged attack bonus at the highest archery training', help: 'Less training gives a share of it.', unit: '%', scale: 100, min: 0, max: 30, step: 1 }
    ]
  },
  {
    module: 'quirks', title: 'Retainer quirks', icon: 'person',
    about: 'Most of the quirks the game gives retainers now change their combat stats a little.',
    master: { key: 'enabled', help: 'Off: every quirk effect is removed within a few seconds.' },
    settings: [
      { key: 'scale', label: 'Strength of quirk effects', help: '100% is as designed. 50% halves every effect and 200% doubles it, up to the limit below.', unit: '%', scale: 100, min: 0, max: 300, step: 10 },
      { key: 'maxPerStat', label: 'Largest change to one stat', help: 'Quirks never raise or lower any one stat of a retainer by more than this.', unit: '%', scale: 100, min: 0, max: 50, step: 1 }
    ]
  },
  {
    module: 'service_record', title: 'Service records', icon: 'chronicle',
    about: 'Keeps a record for every retainer (days served, battles, comrades lost) and lets long service change his quirk.',
    master: { key: 'enabled', help: 'Off: nothing is counted, no quirk changes, and no record is shown on the retinue screen.' },
    settings: [
      { key: 'earnQuirks', label: 'Service can change a quirk', help: 'Off: the records are still kept, but nobody’s quirk changes.' },
      { group: 'How a quirk is earned' },
      { key: 'veteranBattles', label: 'Battles survived to become a veteran', help: 'Also the battles a coward must stand firm in to redeem himself.', min: 1, max: 50, step: 1 },
      { key: 'garrisonDays', label: 'Quiet days to become a chess master', help: 'Days served without a battle before a retainer earns this quirk.', unit: 'days', min: 30, max: 3650, step: 30 },
      { key: 'garrisonSpread', label: 'Spread between the men', help: 'Up to this many days more, a different number for each man, so that men who joined together do not all change on the same day.', unit: 'days', min: 0, max: 360, step: 10 },
      { key: 'heavyShare', label: 'Losses that make a heavy defeat', help: 'Share of the retainers in a battle who must fall for the survivors to come out of it scarred.', unit: '%', scale: 100, min: 5, max: 100, step: 5 },
      { key: 'heavyMinDead', label: 'Fewest men fallen in a heavy defeat', help: 'However few fought: a battle with fewer dead is never a heavy defeat.', min: 1, max: 24, step: 1 },
      { key: 'countRouts', label: 'Men can break', help: 'A man has broken when the game shows his retinue squad fleeing in a battle (an ordered retreat does not count). Off: nobody ever breaks.' },
      { key: 'routTicks', label: 'How long the squad must flee', help: 'Looks, 3 seconds apart, on which the squad must be seen fleeing in one battle before its men count as broken.', min: 1, max: 20, step: 1 },
      { key: 'cowardRouts', label: 'Times a man must break to be a coward', help: 'Until then, breaking leaves him scarred.', min: 1, max: 10, step: 1 },
      { group: 'Limits' },
      { key: 'minBattlesBetweenChanges', label: 'Battles between two quirk changes', help: 'Battles a man must survive after one change before service can change him again.', min: 0, max: 20, step: 1 },
      { key: 'maxChangesPerRetainer', label: 'Most quirk changes for one man', help: 'Counted over his whole service.', min: 0, max: 10, step: 1 }
    ]
  },
  {
    module: 'retinue_skills', title: 'Retinue skill tree', icon: 'layers',
    about: 'As the retinue’s combined experience grows, four tiers open on the retinue screen and you pick one small bonus in each.',
    master: { key: 'enabled', help: 'Off: every skill effect is removed. Your choices are kept.' },
    settings: [
      { key: 'maxPerStat', label: 'Largest change to one stat', help: 'All the chosen skills together never change one stat by more than this.', unit: '%', scale: 100, min: 0, max: 50, step: 1 },
      { key: 'lockWhileEngaged', label: 'Lock choices during a fight', help: 'On: skills cannot be swapped while the retinue is fighting.' },
      { group: 'Choosing with the keyboard' },
      { key: 'keyToChoose', label: 'Keyboard shortcuts', help: 'Ctrl with the two letters below, while the retinue screen is open.' },
      { key: 'keyNextTier', label: 'Letter that marks the next open tier', text: true, help: 'One capital letter, pressed with Ctrl. A new letter works from the next start of the game.' },
      { key: 'keyNextSkill', label: 'Letter that switches the marked tier’s skill', text: true, help: 'One capital letter, pressed with Ctrl; after the last skill comes “none”. A new letter works from the next start of the game.' }
    ]
  },
  {
    module: 'retinue_ui', title: 'Retinue screen', icon: 'panel',
    about: 'Shows ranks, the skill tree, service records, quirks and training on the game’s own retinue screen.',
    master: { key: 'enabled', help: 'Off: the game’s own texts are put back on the retinue screen.' },
    settings: [
      { key: 'showSkills', label: 'Show the skill tree', help: 'Fills the four tier rows with the retinue’s skills.' },
      { key: 'clickToChoose', label: 'Click a slot to choose a skill', help: 'Off: skills can only be chosen with the keyboard shortcuts.' },
      { key: 'showFoes', label: 'Fill in “Defeated foes”', help: 'Writes the retinue’s expertise, the chosen skills and the selected retainer’s record under that heading.' },
      { key: 'replaceBar', label: 'Show the selected retainer’s progress', help: 'Replaces the game’s “sum / 1,000” bar with his progress to the full bonus.' },
      { key: 'showHeadingRank', label: 'Show his rank in the heading', help: 'Recruit, Seasoned, Hardened or Champion.' },
      { key: 'noticeSeconds', label: 'How long an answer stays on screen', help: 'The line under “Defeated foes” that answers a click or a key press.', unit: 's', min: 2, max: 60, step: 1 }
    ]
  },
  {
    module: 'buildings_wip', title: 'Unfinished buildings', icon: 'house',
    about: 'Checks the three buildings the game hides as unfinished, and shows one in the build menu only when nothing is missing from it.',
    settings: [
      { key: 'SHOW_IF_COMPLETE', label: 'Show a building once it is complete', help: 'Off: the three stay hidden whatever the check finds.' }
    ]
  },
  {
    module: 'frontier', title: 'Other unfinished systems', icon: 'eye',
    about: 'Reports on the game’s other half-built systems: the best retinue armour, unfinished policies and hidden squad skills. It changes nothing in the game.',
    master: { key: 'enabled', help: 'Off: nothing is reported.' },
    settings: []
  },
  {
    module: 'diplomacy', title: 'Diplomacy', icon: 'chronicle',
    about: 'Lords read your letters, answer a few days later, and now and then write first. The letter screen gains new things to write: compliments and insults, gifts and feasts, loans, oaths of peace, marriage ties. Kept and broken promises make your good name.',
    master: { key: 'ENABLED', help: 'Off: no letter is read and none is answered. Paragraphs already added stay, so letters already written still show their words.' },
    settings: [
      { key: 'BUILD_ROWS', label: 'Add the new paragraphs', help: 'Needed before a lord can answer. Switching it off works from the next start of the game; letters written with the paragraphs then show no words.' },
      { key: 'SEND', label: 'Lords answer letters', help: 'Off: letters lie unread, as in the game itself, and nothing changes hands.' },
      { key: 'LORDS_WRITE', label: 'Lords write first', help: 'Good wishes, gifts, requests for a loan, offers of peace, taunts, demands for an apology.' },
      { key: 'WRITE_EVERY_DAYS', label: 'How often a lord writes first', help: 'About this many game days between a lord’s own letters.', unit: 'days', min: 30, max: 1000, step: 10 },
      { key: 'ANSWER_OLD_LETTERS', label: 'Answer old letters too', help: 'Letters already more than 30 days old when the mod first sees them. Silver named in them is not taken.' },
      { key: 'ANSWER_WITHIN_DAYS', label: 'Days to answer a lord', help: 'A request, offer, gift or demand left unanswered this long lapses, costs friendship, and the lord writes to say so. Good wishes left unanswered cool him too; after two he stops writing as a friend until you write.', unit: 'days', min: 10, max: 365, step: 5 },
      { key: 'SHOW_RELATIONS', label: 'Show the friendship on the letter screen', help: 'Fills the letter screen’s “Current relations” (the game leaves it empty) with the number, a word for it, and a tooltip with what stands between you.' },
      { group: 'How long an answer takes' },
      { key: 'COURIER_DAYS_MIN', label: 'Fastest', say: 'Fastest answer', help: 'Game days before a lord’s answer can arrive.', unit: 'days', min: 0, max: 30, step: 1 },
      { key: 'COURIER_DAYS_MAX', label: 'Slowest', say: 'Slowest answer', help: 'Set below the fastest, every answer takes the fastest time.', unit: 'days', min: 0, max: 60, step: 1 },
      { group: 'What things are worth' },
      { key: 'GIFT_STRENGTH', label: 'Friendship a gift or a feast earns', help: '100% is as designed. A second gift within four months earns half, a third a quarter.', unit: '%', scale: 100, min: 0, max: 300, step: 10 },
      { key: 'PACT_DAYS', label: 'Length of an oath of peace', help: 'The letters go on saying “a year and a day”.', unit: 'days', min: 30, max: 1460, step: 5 },
      { key: 'LOAN_DAYS', label: 'Length of a loan', help: 'The letters go on saying “within the year”.', unit: 'days', min: 30, max: 1460, step: 5 },
      { key: 'LOAN_INTEREST', label: 'Added to a loan when repaid', help: 'The letters go on saying “a tenth more”.', unit: '%', scale: 100, min: 0, max: 100, step: 1 }
    ]
  },
  {
    module: 'events', title: 'Village events', icon: 'flag',
    about: 'Every month or two something happens in the settlement and asks for your decision: a pedlar, pilgrims, a poacher, wolves, a pot of old coin. Each answer says what it costs and what it brings.',
    master: { key: 'ENABLED', help: 'Off: no event comes up and none is settled.' },
    settings: [
      { key: 'BUILD_ROWS', label: 'Add the events to the game', help: 'Needed before an event can happen. Switching it off works from the next start of the game.' },
      { key: 'RAISE', label: 'Events happen', help: 'Off: nothing is shown and nothing in the game changes.' },
      { group: 'How often' },
      { key: 'DAYS_MIN', label: 'Shortest wait', say: 'Shortest wait between events', help: 'Game days between two events, at least.', unit: 'days', min: 5, max: 365, step: 5 },
      { key: 'DAYS_MAX', label: 'Longest wait', say: 'Longest wait between events', help: 'Set below the shortest, every wait is the shortest.', unit: 'days', min: 5, max: 730, step: 5 },
      { key: 'REPEAT_AFTER_DAYS', label: 'Before the same event returns', help: 'An event that has come up does not come again for this long.', unit: 'days', min: 30, max: 3650, step: 30 },
      { key: 'MIN_PEOPLE', label: 'Smallest settlement', help: 'No events while fewer people than this live there.', min: 0, max: 200, step: 5 },
      { key: 'ANSWER_WITHIN_DAYS', label: 'Days to answer', help: 'An event left unanswered this long is settled by silence: a problem left alone happens (the rats eat the stores), a chance simply passes. Each event says in advance what silence will bring.', unit: 'days', min: 5, max: 120, step: 5 },
      { group: 'How much' },
      { key: 'SCALE', label: 'Size of the amounts', help: '100% is as designed for a settlement of 40; amounts also grow with the settlement.', unit: '%', scale: 100, min: 10, max: 500, step: 10 },
      { group: 'A way out of a dead end' },
      { key: 'RESCUE_ENABLED', label: 'Rescue a town with no timber', help: 'When the main region has no logging camp and less timber than a new one needs, so that nothing can ever be built again, the event “Deadwood” comes two days later: every household goes to the woods, or a carter sells logs. Comes before any other event and again every 10 days while the town is stuck. Off: no rescue.' },
      { key: 'RESCUE_WORK_DAYS', label: 'Days in the woods', help: 'Outdoor work stands idle this long when every household goes to the woods; then the timber arrives.', unit: 'days', min: 0, max: 5, step: 1 },
      { key: 'RESCUE_WALK', label: 'Villagers really walk to the woods', help: 'Grown-ups (one per household first) walk to the nearest woodland, move from tree to tree, and come home before the timber arrives.' },
      { key: 'RESCUE_WALKERS', label: 'How many go', help: 'Most villagers sent to the woods. Never children, soldiers, the sick, or anyone carrying goods.', min: 1, max: 40, step: 1 },
      { key: 'RESCUE_LINGER', label: 'They stop and work at each tree', help: 'A short pause at each tree before moving on.' }
    ]
  },
  {
    module: 'keys', title: 'A key for ALT', icon: 'cursor',
    about: 'The game needs ALT to remove a road and offers no way to change that. This gives ALT a second key: hold it wherever the game asks for ALT.',
    master: { key: 'ENABLED', help: 'Off: the extra key is taken away and only ALT itself works.' },
    settings: [
      { key: 'ALT_KEY', label: 'Key that counts as ALT', text: true, help: 'A letter, or a name such as CapsLock, BackSlash or Semicolon. A key the game already uses is refused and B is used instead.' }
    ]
  },
  {
    module: 'farm_fields', title: 'Farmhouse fields', icon: 'grid',
    about: 'Lets a farmhouse work only the fields you pick for it. Shrink its work area and place it on a field to add or remove that field; Reset hands the farmhouse back to the game.',
    master: { key: 'ENABLED', help: 'Off: every farmhouse gets back the work area you had set yourself, and the mod does nothing else.' },
    settings: [
      { key: 'PICK_BY_PLACING', label: 'Pick fields with a small work area', help: 'Off: placing a small work area does nothing special. Lists already made are kept.' },
      { key: 'POINT_MAX_M', label: 'Largest area that counts as a pick', help: 'A work area with this radius or smaller, placed on a field, adds or removes that field. A larger one does too if it reaches the middle of no other field.', unit: 'm', min: 5, max: 100, step: 5 },
      { key: 'PICK_SLACK_M', label: 'Slack around a field’s edge', help: 'A work area placed this close outside a field still counts as placed on it.', unit: 'm', min: 0, max: 20, step: 1 },
      { key: 'SHOW_ON_PANEL', label: 'Show “Own fields” on the farmhouse', help: 'Writes how many fields are the farmhouse’s own beside its work area.' },
      { key: 'IDLE_DAYS', label: 'Days before moving to the next fields', help: 'Own fields that cannot share one work area are taken in turn. The farmhouse moves on when nobody has worked the current ones for this long.', unit: 'days', min: 1, max: 30, step: 1 },
      { key: 'UNWORKED_DAYS', label: 'Days before the limit is eased', help: 'If own fields need work and nobody has been on any of them for this long, the mod widens the area, then lifts the limit until the work is done. 0: never.', unit: 'days', min: 0, max: 30, step: 1 }
    ]
  },
  {
    module: 'villager', title: 'Villager card', icon: 'cursor',
    about: 'Click a villager with the magnifying glass: a card with their name, family, home, work, rank in their trade, how they fare and a line they say; the camera follows them, and a “Stop following” button at the bottom of the screen ends it. The mod also keeps a short life journal of every villager.',
    master: { key: 'CARD_ENABLED', help: 'Off: clicking a villager does what the game does on its own (nothing).' },
    settings: [
      { key: 'FOLLOW_ENABLED', label: 'The camera follows the villager', help: 'Off: the card opens, the camera stays where it is.' },
      { key: 'STOP_ENABLED', label: 'A “Stop following” button', help: 'While following, a button at the bottom centre of the screen ends it (so does moving the camera).' },
      { key: 'CARD_SECONDS', label: 'Card stays open for', help: 'When not following. While following, the card stays until the follow ends.', unit: 's', min: 5, max: 120, step: 5 },
      { key: 'JOURNAL_ENABLED', label: 'Keep a life journal', help: 'Births, marriages, jobs, ranks, illness and storms, per villager; it only reads the game.' }
    ]
  },
  {
    module: 'companies', title: 'Travelling companies', icon: 'flag',
    about: 'Now and then a mercenary company the game offers camps nearby for a week or so (each band stays away a month or two between visits; hiring stays on the game’s own screen, camped or not). They say who they are and what they remember of you, bring camp followers (a barber-surgeon, an armourer, a scout, a cook, a chaplain, a master-at-arms, a fence of stolen goods), sell from their stores, and warn you before they strike camp. Each band remembers how you treated it: hires, pay, fights, the dead, a barred gate.',
    master: { key: 'ENABLED', help: 'Off: nothing is watched or remembered.' },
    settings: [
      { key: 'BUILD_ROWS', label: 'Add the company messages to the game', help: 'Needed before a message can be shown.' },
      { key: 'RAISE', label: 'Companies send word', help: 'Off: the bands are only watched and remembered; nothing is shown and nothing in the game changes.' },
      { key: 'ANNOUNCE', label: 'Which arrivals are announced', text: true, help: 'notable: a band’s first visit, or one with a history with you, at most one a month. all: every band. none: no arrival messages.' },
      { group: 'How often they come' },
      { key: 'STAY_DAYS_MIN', label: 'Days a band stays (fewest)', unit: 'days', min: 3, max: 30, step: 1, help: 'A band camped by you stays between the fewest and the most days, then strikes camp. Hiring is not touched: the game’s mercenary screen offers its bands, camped by you or not.' },
      { key: 'STAY_DAYS_MAX', label: 'Days a band stays (most)', unit: 'days', min: 3, max: 30, step: 1 },
      { key: 'AWAY_DAYS_MIN', label: 'Days a band stays away (fewest)', unit: 'days', min: 10, max: 180, step: 5, help: 'After a visit a band stays away this long before it may camp by you again. With about 3 bands on offer, 7 to 10 days and 45 to 60 away: no camp about 63% of the time, one about 31%, two about 5%.' },
      { key: 'AWAY_DAYS_MAX', label: 'Days a band stays away (most)', unit: 'days', min: 10, max: 180, step: 5 },
      { key: 'MAX_CAMPS', label: 'Most camps at once', min: 0, max: 3, step: 1, help: 'A band that is due while this many are camped waits for room.' },
      { group: 'While they are camped' },
      { key: 'WARN_DAYS', label: 'Warning before they leave', unit: 'days', min: 0, max: 10, step: 1, help: 'How many days before an announced band strikes camp it says so.' },
      { key: 'TRADE', label: 'Their quartermaster sells goods' },
      { key: 'TRADE_EVERY_DAYS', label: 'Between two offers of goods', unit: 'days', min: 3, max: 30, step: 1 },
      { key: 'FOLLOWERS', label: 'Camp followers offer their services' },
      { key: 'CAMP_EVENTS', label: 'Camp life comes to the village', help: 'Brawls, fever, deserters, weddings, thieves, dice.' },
      { key: 'REBATE', label: 'Old friends hand back part of the hire' },
      { key: 'BUY_FROM_YOU', label: 'They buy your provisions', help: 'Leave off until the “take goods” test has been run in your game.' },
      { group: 'Their camp' },
      { key: 'CAMP_VISIBLE', label: 'Their camp can be seen near the village', help: 'A band you welcome pitches tents, a fire and a flag on open ground at the edge of your village, and strikes them when it leaves, is hired or barred. The tents are only scenery: the game never saves, counts or attacks them. Off: every camp is taken down.' },
      { key: 'CAMP_CLICK', label: 'Click their camp to visit them', help: 'A click on the tents opens the camp: buy from their quartermaster, take on a camp follower, and where to hire them. Resting the mouse on the camp shows the band’s name.' },
      { group: 'Crooked companies' },
      { key: 'CROOKED', label: 'Some companies are crooked', help: 'Now and then a band offers a bargain too good to be true. It is honoured, but before they leave, goods go missing from your stores. Off: no such bargain, and no theft.' },
      { key: 'CROOKED_SHARE', label: 'How many bands are crooked', help: 'Outlaw bands more often, disciplined ones less. Fixed per band in each save.', unit: '%', scale: 100, min: 0, max: 100, step: 5 },
      { key: 'CROOKED_THEFT', label: 'How much a crooked band steals', help: 'Against what its bargain gained you: 150% is half as much again. Never more than a quarter of any one good, nor 15% of your regional wealth.', unit: '%', scale: 100, min: 50, max: 300, step: 10 },
      { group: 'How often and how much' },
      { key: 'MIN_GAP_DAYS', label: 'Shortest wait between messages', unit: 'days', min: 1, max: 30, step: 1 },
      { key: 'ANSWER_WITHIN_DAYS', label: 'Days to answer', unit: 'days', min: 3, max: 30, step: 1, help: 'Left unanswered this long, a message is settled by silence; each says what silence brings.' },
      { key: 'MIN_PEOPLE', label: 'Smallest settlement', min: 0, max: 200, step: 5, help: 'No messages while fewer people live there; watching and remembering go on.' },
      { key: 'SCALE', label: 'Size of the amounts', unit: '%', scale: 100, min: 10, max: 500, step: 10 }
    ]
  },
  {
    module: 'popups', title: 'Messages', icon: 'crown',
    about: 'The game’s “Royal Tax increased” message is an empty black box. This gives it words and the amount, and stops it coming back every time the tax rises. It also keeps the “A New Message” scrolls readable: one on show, with the count.',
    master: { key: 'ENABLED', help: 'Off: every message is left exactly as the game shows it.' },
    settings: [
      { key: 'FILL_ROYAL_TAX', label: 'Write the message', help: 'Says what the Crown now expects from your treasury.' },
      { key: 'ROYAL_TAX_MIN_DAYS', label: 'Show it at most once in', say: 'Days between two royal tax messages', help: 'In between, the message is accepted for you. 0 shows it every time the tax rises.', unit: 'days', min: 0, max: 720, step: 30 },
      { key: 'HIDE_ROYAL_TAX', label: 'Never show it', help: 'On: the message is always accepted for you.' },
      { key: 'HIDE_EMPTY_PICTURE', label: 'Remove empty pictures', help: 'Takes the black box out of any message that has no picture.' },
      { key: 'TIDY_MESSAGE_SCROLLS', label: 'One message scroll, with the count', help: 'The game piles one “A New Message” scroll on another, and their numbers become unreadable. On: only the top one shows, with the number of messages waiting.' }
    ]
  },
  {
    module: 'weather', title: 'Weather', icon: 'drop',
    about: 'Harsher weather, and the calamities the game lacks: great thunderstorms, hail, gales, floods, drought and wildfire, the great frost, late frosts, and at the worst whole years of wrath. Each comes with an omen of what to prepare, a toll that depends on how well you prepared, and an aftermath of village events and letters from the other lords.',
    master: { key: 'ENABLED', help: 'Off: every pause, change of pace and spoilage the weather made is put back, and nothing more happens.' },
    settings: [
      { key: 'LEVEL', label: 'How hard the weather is', help: 'Harsh: one or two calamities a year, light. Brutal: three or four, severe, and the weather itself can kill. Extreme: the end times; something every season, one bringing the next, and most years a year of wrath. Off: the game’s own weather only.',
        choices: [{ value: 'off', label: 'Off' }, { value: 'harsh', label: 'Harsh' }, { value: 'brutal', label: 'Brutal' }, { value: 'extreme', label: 'Extreme' }] },
      { key: 'TELL', label: 'Omens and tolls as messages', help: 'Shown through the village events, which must be on. Off: the weather still comes, unannounced.' },
      { key: 'FREQUENCY', label: 'How often', help: 'Multiplies how often calamities come, within the limits of the level.', unit: '×', min: 0.1, max: 5, step: 0.1 },
      { key: 'MIN_PEOPLE', label: 'Smallest settlement', help: 'No new calamity while fewer people than this live there.', min: 0, max: 200, step: 5 },
      { key: 'GRACE_DAYS', label: 'Grace for a new game', help: 'Game days from the start of a game before the first calamity. −1: as the level says (a year, half a year, 30 days).', unit: 'days', min: -1, max: 1460, step: 1 },
      { group: 'The calamities' },
      { key: 'THUNDERSTORM', label: 'Great thunderstorms', help: 'Spring and summer. Lightning, fires (most often where the wells cannot reach), and at brutal and above people struck in the open.' },
      { key: 'HAILSTORM', label: 'Hail', help: 'Summer. Flattens standing crops; what is harvested in time is safe.' },
      { key: 'GALE', label: 'Great gales', help: 'Autumn and winter. Scaffolding and roofs come down; the fallen trees give firewood.' },
      { key: 'FLOOD', label: 'Deluge and flood', help: 'Spring and autumn. Days of rain, damp stores, mud in the lanes, the lowest fields drowned.' },
      { key: 'DROUGHT', label: 'Drought and wildfire', help: 'Summer. The game’s own drought withers crops and shrinks ponds; dry thatch catches fire.' },
      { key: 'GREAT_FROST', label: 'The great frost', help: 'Winter. Snow and bitter cold; firewood burns fast, and houses without it freeze.' },
      { key: 'LATE_FROST', label: 'Late frost', help: 'Spring. Kills the young shoots in fields sown too early; in a year without a summer, grown crops as well.' },
      { key: 'YEARS_OF_WRATH', label: 'Years of wrath', help: 'The Great Rains, the Year Without a Summer, the Long Winter, the Burning Summer. Now and then at brutal, most years at extreme.' },
      { group: 'Most one calamity may cost (−1: as the level says)' },
      { key: 'MAX_BUILDINGS', label: 'Buildings', say: 'Most buildings one calamity may cost', help: 'Set alight or brought down by the calamity. The level’s own: 1, 2, 5. The manor, wells, the church and the last storehouse and granary are never touched. Fire that spreads, or that the game’s own lightning starts, is not held to this; it is named in the toll.', min: -1, max: 20, step: 1 },
      { key: 'MAX_DEATHS', label: 'Lives', say: 'Most lives one calamity may cost', help: 'The level’s own: 1, 3, 8. Those the weather kills and those crushed under a falling roof. The retinue and soldiers are never touched, nor the last adult of a household. The game’s own cold in a great frost is not held to this; its dead are named in the toll.', min: -1, max: 30, step: 1 },
      { key: 'MAX_FIELDS', label: 'Fields', say: 'Most fields one calamity may cost', help: 'The level’s own: 1, 2, 4. Never more than half the sown fields at once (two thirds at extreme).', min: -1, max: 20, step: 1 },
      { key: 'MAX_STORE_PCT', label: 'Share of a store', say: 'Largest share of a store one calamity may take', help: 'Firewood burned in the frost, grain soaked in the flood. The level’s own: 10%, 20%, 40%.', unit: '%', min: -1, max: 100, step: 5 },
      { group: 'What the weather may do' },
      { key: 'USE_PAUSE', label: 'Outdoor work stops', help: 'Workplaces in the open are paused while a storm lasts, and woken after. A pause you made, or one you lift, is left alone.' },
      { key: 'USE_PACE', label: 'Walking pace changes', help: 'People hurry through a thunderstorm and trudge through mud and snow.' },
      { key: 'USE_SKY', label: 'Bring the weather', help: 'The sky is made to match the calamity. Off (or until it is tested): a calamity waits for the game’s own weather to match, and may pass by.' },
      { key: 'USE_THUNDER', label: 'Lightning', help: 'The game’s own lightning strike.' },
      { key: 'USE_FIRE', label: 'Fires', help: 'The game’s own fire, fire fighting and spread.' },
      { key: 'USE_STORES', label: 'Stores lost', help: 'Firewood burned in the cold, grain soaked in the flood.' },
      { key: 'USE_SPOIL', label: 'Damp stores', help: 'Food spoils faster while a deluge lasts.' },
      { key: 'USE_DROUGHT', label: 'The game’s drought', help: 'Sets the game’s own drought, which withers crops and shrinks ponds itself.' },
      { key: 'USE_CROPS', label: 'Crops lost', help: 'A field’s standing crop is lost; the ploughing is kept.' },
      { key: 'USE_DEMOLISH', label: 'Scaffolding blown down', help: 'Unfinished building work, taken down by the game’s own demolish with refund (whether all its goods come back is not yet confirmed in play).' },
      { key: 'USE_COLLAPSE', label: 'Roofs fall in', help: 'Brutal and above. The game’s own collapse, which can crush a worker: a roof falls only where those near it could die without breaking the limits on lives above, and anyone crushed is named in the toll.' },
      { key: 'USE_DEATH', label: 'Deaths', help: 'Brutal and above: people struck by lightning, frozen, drowned, or under a falling tree, named in the toll.' },
      { key: 'USE_LOG', label: 'Lines in the game’s log', help: 'The calamity, and each death with its cause, in the game’s own log.' },
      { key: 'USE_SHELTER', label: 'People run home', help: 'People caught out of doors in a storm of severity 2 or more make for home.' },
      { key: 'USE_GAME_SETTING', label: 'Raise the game’s Weather Events', help: 'At brutal and extreme the game’s own Weather Events setting is set to Difficult, and put back after.' },
      { key: 'USE_WINDFALL', label: 'Windfall wood', help: 'The trees a gale brings down end up as firewood in the storehouse.' }
    ]
  }
];
