-- The Toe of Saint Wendreda: a village tale for the Domesday tales (prototype data; see ..\quest_system_design.md).
-- Plain values only (no code), so the game can load it with load(text, name, "t", {}) and the editor can read it
-- with its Lua-literal reader. Amounts of silver, regional wealth and goods are for a village of 40 and are scaled.
-- Goods by the game's numbers: 18 herbs, 28 ale. Buildings: 34, 77, 120 the church (EBuildingType).
--
-- The shape (each line a scene; > an answer):
--   offer          a friar sells the saint's toe         > buy / haggle / let the priest look / send him off
--   haggle1        haggling over the toe                 > offers, counter-offers, walking away
--   examined       'not altogether a pig's'              > expose him / buy at a pig's price / spare him quietly
--   haggle2        haggling at a pig's price
--   pilgrims       (some weeks after a purchase)         > a penny at the door / sell them ale / a sermon
--   curse          (days after exposing him)             > laugh it off / a mass / send after him to lift it
--   second_toe     (months after the pilgrims)           > buy a matched pair / compare them / send for Anselm / run him off
--   return         (a year after sparing or recalling)   > keep him as herbalist / what is in the box? / farewell
--   feather        the very holy goose                   > buy it / make him herbalist / stand him a supper

return {
    id = "wendreda",
    title = "The Toe of Saint Wendreda",
    kind = "village",
    summary = "A wandering friar has a relic for sale, and the village has opinions.",
    answerDays = 20,

    cast = {
        anselm = { name = "Brother Anselm", role = "a wandering friar", regard = 0,
            temper = { warmth = 0.7, greed = 0.8, pride = 0.45 },
            about = "Silver-tongued, vain, not wicked. Believes about half of what he says, which is more than most." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        gilbert = { name = "Gilbert the pardoner", role = "a travelling pardoner", regard = 0,
            temper = { warmth = 0.3, greed = 0.9, pride = 0.7 },
            about = "Anselm without the charm." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 25 },
            { "any", { "building", 34, ">=", 1 }, { "building", 77, ">=", 1 }, { "building", 120, ">=", 1 } },
            { "not", { "season", "winter" } } },
        earliestDay = 90,
        weight = 10,
    },

    start = "offer",

    endings = {
        declined = "Brother Anselm went on his way with his toe. The village has had to do without a saint.",
        haggled_away = "The haggling over the toe came to nothing. Anselm left with his relic and a poor opinion of your purse.",
        pair = "The church holds two toes of Saint Wendreda, side by side. Pilgrims are told she had a very fine left foot.",
        kept_one = "Father Oswy found the second toe to be a goose's. The church keeps one toe, and one opinion of pardoners.",
        two_pigs = "Both toes were found to be pigs'. The church keeps them anyway; the pilgrims have not been told.",
        feud_of_toes = "Brother Anselm preached the rival pardoner out of the valley, and stayed for supper.",
        one_toe = "The second pardoner was run out of the village. One toe, the right one, or at any rate the first.",
        cursed_nothing = "Brother Anselm cursed the ale, and the ale was the better for it.",
        cursed_ale = "Brother Anselm cursed the ale, and the ale turned. The brewer has not forgiven either of you.",
        mass_said = "A mass was said against the friar's curse. Whether it was needed nobody knows; the ale held.",
        herbalist = "Brother Anselm keeps a herb garden behind the church, and an uneasy peace with Father Oswy.",
        farewell = "Brother Anselm went on his way. He was heard of next in the next valley, selling a toe.",
        feather = "A goose feather of great holiness hangs in the church.",
        supper = "Brother Anselm came back, ate a good supper, told a great many lies, and went on his way.",
        eaten_by_goat = "The Toe of Saint Wendreda was eaten by a mercenary's goat. Father Oswy considers the matter closed.",
        lapsed = "Nobody answered the friar, and in time he went away.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the offer
        offer = {
            title = "A relic for sale",
            herald = "A friar with a box under his arm asks to see you.",
            speaker = "anselm",
            text = "Brother Anselm has walked up from the coast with a reliquary the size of a salt box. Inside, on a bed of faded silk, lies the toe of Saint Wendreda, who cured the murrain in her day. He asks {s:40} silver for it, 'for the upkeep of the poor brothers, and because I have always been fond of this village.' He has never been here before.",
            quips = {
                even = { "He keeps one hand on the box at all times, as a man does with a holy thing, or a stolen one.",
                         "Wat the tinker, passing, says he has seen that box before. He cannot remember where. He is trying very hard." },
            },
            silent = "send",
            choices = {
                { id = "buy", label = "Buy it for the church ({s:40} silver)",
                    needs = { "silver", ">=", 40 }, why = "You have not {s:40} silver to spare.",
                    effects = { { "silver", -40 }, { "regard", "anselm", 6 }, { "flag", "wendreda.relic" },
                        { "later", 20, 35, "pilgrims" } },
                    say = "'You have a generous hand, my lord, and the saint has a long memory.' He counts the coin twice, the second time in Latin.",
                    remember = "You bought his toe without haggling." },
                { id = "haggle", label = "Haggle with him", go = "haggle1",
                    say = "Brother Anselm sighs the sigh of a man who has been haggled with by bishops." },
                { id = "examine", label = "Let Father Oswy look at it first", go = "examined",
                    effects = { { "regard", "anselm", -2 } },
                    say = "Brother Anselm smiles the smile of a man adding up an evening's losses. 'By all means. Truth fears no candle.'" },
                { id = "send", label = "Send him on his way",
                    effects = { { "regard", "anselm", -4 }, { "flag", "anselm.sent_away" }, { "ends", "declined" } },
                    say = "He goes, blessing you loudly, and the gatepost more quietly.",
                    remember = "You sent him away from your gate." },
            },
        },

        -- ------------------------------------------------------------ layer 2: haggling over the toe
        haggle1 = {
            title = "Haggling over a saint",
            speaker = "anselm",
            text = "'{s:40} is what the brothers asked,' says Anselm, 'and the brothers are very holy, and very poor. But I am a reasonable man. Make me an offer, and the saint will hear it.'",
            haggle = {
                with = "anselm", ask = 40, floor = 20, rounds = 3, pay = "silver",
                dealEffects = { { "flag", "wendreda.relic" }, { "later", 20, 35, "pilgrims" } },
                walkEffects = { { "regard", "anselm", -2 }, { "flag", "anselm.sent_away" }, { "ends", "haggled_away" } },
                lines = {
                    counter = { "'{ask}, and I throw in a blessing for your cattle.'",
                                "'Holy things are not turnips, my lord. {ask}.'",
                                "'{ask}. I am robbing myself, but the saint wishes it.'" },
                    insulted = { "'For {offer} I could sell you the box. Not the toe.'",
                                 "Anselm looks at the ceiling as if consulting someone. 'She says {ask}. She is very firm about it.'" },
                    deal = { "'Done, and may she keep your wells sweet.' The coin vanishes into his habit with no sound at all." },
                    walk = { "'Then the toe and I will try the next village, where they know a saint when they see one.'" },
                    left = { "You leave him with his toe. He calls after you that the price has gone up." },
                },
            },
        },

        -- ------------------------------------------------------------ layer 2: the priest's opinion
        examined = {
            title = "The priest's opinion",
            herald = "Father Oswy has finished looking at the friar's relic.",
            speaker = "oswy",
            text = "Father Oswy turns the toe over with his pen-knife for a long while. 'It is a toe, my lord,' he says at last. 'I would not swear to whose. I would not swear it was a Christian's. I would not altogether swear it was not a pig's.' Brother Anselm studies the rafters.",
            silent = "spare",
            choices = {
                { id = "expose", label = "Expose him before the village",
                    effects = { { "honour", 2 }, { "influence", 2 }, { "regard", "anselm", -13 }, { "regard", "oswy", 3 },
                        { "flag", "anselm.exposed" }, { "later", 3, 6, "curse" } },
                    say = "Father Oswy preaches on false relics that Sunday, with the toe on the altar for his text. It is the best-attended sermon in years.",
                    speaker = "oswy" },
                { id = "cheap", label = "Buy it anyway, at a pig's price", go = "haggle2",
                    say = "'A toe is a toe, my lord,' says Anselm, with great dignity.", speaker = "anselm" },
                { id = "spare", label = "Send him off quietly, and say nothing of it",
                    effects = { { "regard", "anselm", 6 }, { "regard", "oswy", -2 }, { "flag", "anselm.owes_you" },
                        { "later", 300, 400, "return" } },
                    say = "'You are a discreet man, my lord. I shall remember it,' he says, and for once seems to mean it.",
                    speaker = "anselm", remember = "You kept quiet about the pig's toe." },
            },
        },

        haggle2 = {
            title = "A pig's price",
            speaker = "anselm",
            text = "'{s:15},' says Anselm, 'and not because of anything the good father said, but because I like your face.'",
            haggle = {
                with = "anselm", ask = 15, floor = 6, rounds = 2, pay = "silver",
                dealEffects = { { "flag", "wendreda.relic" }, { "flag", "wendreda.doubtful" }, { "regard", "anselm", 2 },
                    { "later", 25, 40, "pilgrims" } },
                walkEffects = { { "regard", "anselm", -1 }, { "flag", "anselm.sent_away" }, { "ends", "declined" } },
                lines = {
                    counter = { "'{ask}. I have to eat, my lord, and so does the saint, in a manner of speaking.'" },
                    insulted = { "'{offer}? For {offer} you may have a pig, and welcome. A whole one.'" },
                    deal = { "He hands over the box with the air of a man parting from an old friend he never much liked." },
                    walk = { "He packs the toe away. 'Some other village,' he says, 'with less learning in the pulpit.'" },
                    left = { "You leave it there. Father Oswy looks quietly pleased." },
                },
            },
        },

        -- ------------------------------------------------------------ layer 3 (the purchase): pilgrims
        pilgrims = {
            title = "Pilgrims at the gate",
            herald = "Pilgrims are asking the way to your church.",
            speaker = "wat",
            text = "Word of the toe has gone round the valley, carried by Wat the tinker, who tells it better each time. By the time it reached the next village it was the saint's whole foot. Now there are pilgrims on the road, and they want to see it.",
            variants = {
                { when = { "flag", "wendreda.doubtful" },
                  text = "Word of the toe has gone round the valley, carried by Wat the tinker, who has left out the part about the pig. Now there are pilgrims on the road, and they want to see it." },
            },
            silent = { effects = { { "wealth", 5 }, { "later", 60, 90, "second_toe" } },
                say = "Nobody decided anything, so the pilgrims came and went as they pleased, and left a few coins in the poor box." },
            choices = {
                { id = "toll", label = "Charge a penny at the church door",
                    effects = { { "wealth", 15 }, { "honour", -1 }, { "regard", "oswy", -3 }, { "flag", "wendreda.toll" },
                        { "later", 60, 90, "second_toe" } },
                    say = "'A penny for a toe,' says Wat. 'Cheap. I'd have charged for the other nine.'" },
                { id = "ale", label = "Let them pray for nothing, and sell them ale",
                    needs = { "goods", 28, ">=", 10 }, why = "There is not enough ale in the stores ({s:10} wanted).",
                    effects = { { "goods", 28, -10 }, { "wealth", 12 }, { "regard", "wat", 2 }, { "later", 60, 90, "second_toe" } },
                    say = "The pilgrims pray, drink, and pray again with more feeling." },
                { id = "sermon", label = "Ask Father Oswy to preach on the saint",
                    when = { "regard", "oswy", ">=", 5 },
                    effects = { { "influence", 3 }, { "regard", "oswy", 2 }, { "later", 60, 90, "second_toe" } },
                    say = "'I shall preach on her,' says Father Oswy, 'and on credulity. Both are well represented in the congregation.'",
                    speaker = "oswy" },
            },
        },

        -- ------------------------------------------------------------ layer 4 (the purchase): a second toe
        second_toe = {
            title = "A second toe",
            herald = "A pardoner at the gate has something to sell.",
            speaker = "gilbert",
            text = "A pardoner named Gilbert has come with a reliquary of his own. Inside lies the toe of Saint Wendreda. He is very sorry to hear you have one already. Perhaps, he says, she was a generous woman. Or perhaps one of the two is not what it seems, and he for one would not wish to say which.",
            variants = {
                { when = { "flag", "wendreda.toll" },
                  add = "The villagers, who have paid a penny a prayer all summer, would like to know which toe they have been paying for." },
                { when = { "flag", "wendreda.doubtful" },
                  add = "Father Oswy, at the back, has the look of a man whose patience is being tested by Providence." },
            },
            quips = {
                even = { "Gilbert's reliquary is larger than Anselm's. He mentions this twice." },
                cold = { "Gilbert has heard how you dealt with the last man who sold you a saint. He keeps the gate at his back." },
            },
            silent = "drive",
            choices = {
                { id = "pair", label = "Buy it too. A saint should have a matched pair ({s:25} silver)",
                    needs = { "silver", ">=", 25 }, why = "You have not {s:25} silver to spare.",
                    effects = { { "silver", -25 }, { "honour", -1 }, { "flag", "wendreda.pair" },
                        { "chronicle", "The church now holds two toes of Saint Wendreda." }, { "ends", "pair" } },
                    say = "The two toes lie side by side on the altar. Wat says the saint must have had a very fine left foot. The village has never been prouder, or more confused.",
                    speaker = "wat" },
                { id = "compare", label = "Have Father Oswy compare the two",
                    chance = { p = 0.5,
                        mods = { { { "flag", "wendreda.doubtful" }, -0.3 } },
                        good = { effects = { { "influence", 2 }, { "regard", "oswy", 2 }, { "regard", "gilbert", -5 }, { "ends", "kept_one" } },
                            say = "Father Oswy pronounces Gilbert's toe a goose's. Gilbert leaves without it, and without his dignity.", speaker = "oswy" },
                        bad = { effects = { { "honour", -1 }, { "regard", "oswy", 3 }, { "flag", "wendreda.both_pigs" }, { "ends", "two_pigs" } },
                            say = "Father Oswy compares the toes for an afternoon and declares, with some satisfaction, that they are both pigs'.", speaker = "oswy" } } },
                { id = "anselm", label = "Send word to Brother Anselm",
                    when = { "regard", "anselm", ">=", 5 },
                    effects = { { "regard", "anselm", 3 }, { "influence", 3 }, { "regard", "gilbert", -8 },
                        { "chronicle", "Brother Anselm preached against a rival pardoner for three days running." }, { "ends", "feud_of_toes" } },
                    say = "Brother Anselm arrives within the week, red to the tonsure, and preaches against 'that thief Gilbert and his goose's foot' for three days running, free of charge. Gilbert leaves by night. Anselm stays for supper and is surprisingly good company.",
                    speaker = "anselm" },
                { id = "drive", label = "Run him out of the village",
                    effects = { { "regard", "gilbert", -10 }, { "ends", "one_toe" } },
                    say = "Gilbert leaves, cursing your toe, which he calls 'the other toe'." },
            },
        },

        -- ------------------------------------------------------------ layer 3 (the exposure): a curse
        curse = {
            title = "A friar's curse",
            herald = "Brother Anselm has something to say before he goes.",
            speaker = "anselm",
            text = "Exposed, Brother Anselm packed his box and his dignity. At the gate he turned and cursed your ale: 'May it sour in the barrel, and your brewer's wife find out.' The village is uneasy. The brewer's wife would like to know what there is to find out.",
            quips = { cold = { "He does not look at you. He looks at your ale." } },
            silent = "laugh",
            choices = {
                { id = "laugh", label = "Laugh it off",
                    chance = { p = 0.5,
                        mods = { { { "regard", "oswy", ">=", 8 }, 0.2 } },
                        good = { effects = { { "influence", 1 }, { "ends", "cursed_nothing" } },
                            say = "The ale was, if anything, better that year. The brewer took the credit." },
                        bad = { effects = { { "goods", 28, -10 }, { "ends", "cursed_ale" } },
                            say = "Whether by curse or by August, the ale turned. The brewer blames the friar; the brewer's wife blames the brewer." } } },
                { id = "mass", label = "Pay Father Oswy to say a mass against it ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "oswy", 3 }, { "ends", "mass_said" } },
                    say = "'Curses from friars,' says Father Oswy, counting the coin, 'are mostly wind. But a mass is never wasted.'",
                    speaker = "oswy" },
                { id = "recall", label = "Send after him to lift it ({s:5} silver and an apology)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "regard", "anselm", 8 }, { "flag", "anselm.owes_you" }, { "later", 300, 400, "return" } },
                    say = "He lifts it for {s:5} silver and an apology. The apology costs nothing and pains you more.",
                    remember = "You sent after him to make peace." },
            },
        },

        -- ------------------------------------------------------------ layer 3/4 (the sparing): he comes back
        ["return"] = {
            title = "Brother Anselm returns",
            herald = "An old acquaintance is at the gate.",
            speaker = "anselm",
            text = "Brother Anselm is back, a year older, with a new reliquary and, to his credit, the same face. He has not forgotten that you kept your counsel. 'I have brought you something better than a toe,' he says.",
            variants = {
                { when = { "flag", "anselm.exposed" },
                  text = "Brother Anselm is back, a year older, thinner, and carrying a herb satchel instead of a reliquary. 'I have given up saints,' he says. 'They were never grateful.' He spent the winter with the Cistercians and learnt their physic." },
            },
            quips = {
                warm = { "He asks after Father Oswy's health, which is how you know he has been rehearsing." },
                even = { "He has brought Wat the tinker with him, for company, or for witnesses." },
            },
            silent = "farewell",
            choices = {
                { id = "herbalist", label = "Keep him as the village's herbalist ({s:20} silver for his garden)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 }, { "goods", 18, 8 }, { "regard", "anselm", 5 }, { "regard", "oswy", -1 },
                        { "flag", "anselm.herbalist" }, { "chronicle", "Brother Anselm settled in the village as its herbalist." },
                        { "ends", "herbalist" } },
                    say = "'I shall need a garden,' he says, 'and a stool, and to be left alone by the priest.' He gets two of the three." },
                { id = "box", label = "Ask what is in the box", go = "feather",
                    when = { "not", { "flag", "anselm.exposed" } } },
                { id = "farewell", label = "Wish him well and send him on",
                    effects = { { "regard", "anselm", -1 }, { "ends", "farewell" } },
                    say = "He goes without complaint. You hear later that he sold a toe in the next valley." },
            },
        },

        feather = {
            title = "A very holy goose",
            speaker = "anselm",
            text = "He opens the box with ceremony. Inside lies a long grey feather. 'From the wing of the Archangel Gabriel.' Father Oswy, who has come to watch, says it is a goose feather. 'It is a goose feather,' Anselm agrees serenely. 'But it was a very holy goose.'",
            silent = "supper",
            choices = {
                { id = "buy", label = "Buy the holy goose's feather ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "influence", 1 }, { "regard", "anselm", 2 }, { "flag", "wendreda.feather" },
                        { "ends", "feather" } },
                    say = "It hangs in the church. Nobody has yet complained, though the geese on the common look at it oddly." },
                { id = "herbalist", label = "Offer him a place as herbalist instead ({s:20} silver for his garden)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 }, { "goods", 18, 8 }, { "regard", "anselm", 5 }, { "flag", "anselm.herbalist" },
                        { "chronicle", "Brother Anselm settled in the village as its herbalist." }, { "ends", "herbalist" } },
                    say = "'Herbs,' he says thoughtfully. 'Nobody ever asks a herb where it came from.'" },
                { id = "supper", label = "Laugh, and stand him a supper",
                    effects = { { "wealth", -3 }, { "regard", "anselm", 3 }, { "ends", "supper" } },
                    say = "Over supper he tells you how he once sold the same toe to the same abbot twice. You are not entirely sure he is joking." },
            },
        },
    },
}
