-- The Captain's Goat: a company tale (written out in ..\..\..\..\research\quest_system_design.md, "Tale two").
-- Plain values only. It shares Father Oswy and Wat the tinker with wendreda.lua (one memory of each), and the
-- captain (grice) and Sergeant Tibb with every company tale. If the church has the Toe of Saint Wendreda the goat
-- can eat it, which closes the friar's tale for good. Scenes that need the company back wait for it (`await`).
--
-- The shape (each line a scene; > an answer):
--   churchyard    the goat has eaten the surplice       > return him / hold him for damages / the pot / the toe
--   thanks        (days later) the captain and a cheese > three days' work / drill the retainers / a cask, nothing asked
--   damages       naming a price                        > 10 silver / 30 silver (a gamble) / 60 silver
--   search        (days after the pot) "have you seen a goat?" > confess and pay / blame the wolves / deny it
--   next_camp     (the band camps again) friends        > work / drill / Tibb's wedding
--   across_river  (the band camps again) liars          > a feast to make amends / let it lie
--   archdeacon    (the band camps again) confessed      > welcome the new goat / ban goats by decree
--   gate          (the band camps again) the gate comes home, mended
--   kid           (a season after) the Bishop's son     > take the kid for the parish / for the pot, quietly / decline

return {
    id = "goat",
    title = "The Captain's Goat",
    kind = "company",
    summary = "A company's goat has got into the churchyard, and Father Oswy wants a word.",
    answerDays = 10,

    cast = {
        grice = { name = "{captain}", role = "captain of {band}", regard = 0,
            temper = { warmth = 0.75, greed = 0.4, pride = 0.6 },
            about = "A broad man with a broken nose and a soft spot for the goat that he does not trouble to hide." },
        tibb = { name = "Sergeant Tibb", role = "a sergeant of {band}", regard = 0,
            temper = { warmth = 0.2, greed = 0.4, pride = 0.8 },
            about = "The only man in the company who has never laughed at the goat." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
    },

    -- a company is camped by the village (the companies plugin will say so on the bus; until then a flag), not in winter
    opens = { when = { "all", { "flag", "co.camped" }, { "not", { "season", "winter" } } }, earliestDay = 0, weight = 10 },

    start = "churchyard",

    endings = {
        friends = "The goat was returned with your compliments, and the company has not forgotten it.",
        tibb = "The goat's company came back as friends, and Sergeant Tibb came back as a suitor.",
        eaten = "The goat went into the pot. The company has its suspicions, and so does the parish.",
        amends = "A feast across the river made amends for a lie about a goat. Nobody mentions wolves any more.",
        sore = "The company camps across the river now when it comes, and does not trade.",
        archdeacon = "The company keeps a new goat, the Archdeacon, who has been told about you.",
        decree = "Goats are banned from the churchyard by decree. The Archdeacon ate the decree.",
        gate = "The goat was stolen back by night, and the gate returned, mended, with his compliments.",
        kid_church = "One of the Bishop's kids grazes the churchyard, by licence. Father Oswy keeps the psalter locked up.",
        kid_declined = "The company offered the parish a kid of the Bishop's. The parish declined, with feeling.",
        goat_sanctified = "The goat ate the Toe of Saint Wendreda and is, if anything, holier for it.",
        lapsed = "The company never came back this way, and the goat's story ends there.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the churchyard
        churchyard = {
            title = "A goat in the churchyard",
            herald = "Father Oswy wants a word about a goat.",
            speaker = "oswy",
            text = "The company's goat, a great horned beast the men call the Bishop, has got into the churchyard and eaten Father Oswy's second-best surplice and most of a psalter. 'He is particularly fond of the psalms,' says Father Oswy, through his teeth.",
            quips = {
                even = { "The goat watches the conversation with the calm of a creature that has already eaten the evidence." },
                pleased = { "'I would not ask you to choose between your priest and a goat,' says Father Oswy. 'But I would like to know.'" },
                wary = { "Father Oswy holds what is left of the psalter like a man holding a grudge." },
            },
            silent = { effects = { { "band", 1 }, { "flag", "goat.returned" }, { "later", 120, 400, "next_camp" } },
                say = "Nobody decided anything, so the goat went home by himself, eating a hedge on the way. The company thanked nobody in particular." },
            choices = {
                { id = "return", label = "Return the goat with your compliments",
                    effects = { { "band", 3 }, { "regard", "grice", 4 }, { "regard", "oswy", -1 }, { "flag", "goat.returned" },
                        { "later", 2, 4, "thanks" } },
                    say = "The goat is received by {captain} as a father receives a son back from the wars. Father Oswy says nothing, in a marked way.",
                    speaker = "grice", remember = "You sent the Bishop home unharmed." },
                { id = "hold", label = "Hold the goat until damages are paid", go = "damages",
                    effects = { { "regard", "oswy", 1 } },
                    say = "The goat is shut in the tithe barn, where he eats the door. A message goes to the camp." },
                { id = "pot", label = "The goat goes into the pot",
                    effects = { { "goods", 330, 6 }, { "regard", "oswy", 2 }, { "flag", "goat.eaten" }, { "later", 3, 5, "search" } },
                    say = "'An eye for an eye,' says Father Oswy, 'and a goat for a surplice. Leviticus, more or less.'",
                    remember = "You put the goat in the pot, and I did not stop you." },
                { id = "toe", label = "Lay the Toe of Saint Wendreda upon the beast",
                    when = { "all", { "flag", "wendreda.relic" }, { "not", { "flag", "wendreda.toe_lost" } } },
                    effects = { { "close", "wendreda", "eaten_by_goat" }, { "flag", "wendreda.toe_lost" }, { "unflag", "wendreda.relic" },
                        { "regard", "wat", 3 }, { "flag", "goat.returned" },
                        { "chronicle", "The company's goat ate the Toe of Saint Wendreda in front of the whole parish." },
                        { "ends", "goat_sanctified" } },
                    say = "The goat considers the toe, the priest and the congregation, and eats the toe. Father Oswy says this settles at least one theological question. Wat says he will be dining out on it till Candlemas." },
            },
        },

        -- ------------------------------------------------------------ layer 2: thanks
        thanks = {
            title = "The captain's thanks",
            herald = "The captain of the company has brought a cheese.",
            speaker = "grice",
            text = "Up from the camp comes {captain}, with Sergeant Tibb and a cheese. He tells you how the Bishop got his name: 'We took him from an abbey yard in Burgundy. The abbot chased us a mile in his slippers, cursing. The goat looked back at him the whole way with exactly the same expression.' He would like to repay you.",
            quips = {
                warm = { "Sergeant Tibb stands to attention behind him, as if the cheese might need defending." },
                even = { "He keeps glancing at the church, as a man does who has heard about the psalter." },
            },
            silent = "work",
            choices = {
                { id = "work", label = "Ask for three days' work cutting timber",
                    effects = { { "goods", 16, 20 }, { "band", 1 }, { "later", 120, 400, "next_camp" } },
                    say = "They cut timber for three days and sing the whole time. The songs are mostly about the goat." },
                { id = "drill", label = "Ask him to drill your retainers",
                    needs = { "retinue", ">=", 1 }, why = "You have no retainers to drill.",
                    effects = { { "retinue", 0.3 }, { "band", 2 }, { "later", 120, 400, "next_camp" } },
                    say = "'Your lads hold a shield like a tray of pies,' says {captain}. 'Give me three days.' He takes four, and they are better for it." },
                { id = "cask", label = "Ask nothing; send a cask to the camp ({s:5} ale)",
                    needs = { "goods", 28, ">=", 5 }, why = "There is not {s:5} ale in the stores.",
                    effects = { { "goods", 28, -5 }, { "band", 5 }, { "regard", "grice", 5 }, { "regard", "tibb", 2 }, { "flag", "goat.friends" },
                        { "later", 120, 400, "next_camp" } },
                    say = "'A lord who asks nothing,' says {captain}, turning the cask over as if looking for the trick. 'Tibb, remember this face.' Tibb does. He remembers every face.",
                    remember = "You asked nothing for the goat, and sent a cask besides." },
            },
        },

        -- ------------------------------------------------------------ layer 2: damages
        damages = {
            title = "Damages",
            herald = "The captain has come about his goat.",
            speaker = "grice",
            text = "In your hall stands {captain}, his helmet under his arm, looking at the barn where his goat is eating the door. 'Name your price,' he says, 'and I will tell you whether it is a price or an insult.' Father Oswy has the psalter's remains ready, as evidence.",
            quips = {
                even = { "From the barn comes the sound of a door being reconsidered." },
                warm = { "He seems more amused than angry. The goat has cost him more than this before." },
                wary = { "Sergeant Tibb waits by the barn, his hand near the latch." },
            },
            silent = "small",
            choices = {
                { id = "small", label = "Ask {s:10} silver for the surplice",
                    effects = { { "silver", 10 }, { "band", 1 }, { "regard", "oswy", -1 }, { "flag", "goat.returned" }, { "later", 120, 400, "next_camp" } },
                    say = "He pays at once. 'Cheap at the price. He ate a psalter. Do you know what a psalter costs?' Father Oswy does, and says so all the way home." },
                { id = "fair", label = "Ask {s:30} silver: a surplice and a psalter",
                    chance = { p = 0.5,
                        mods = { { { "band", ">=", 10 }, 0.25 }, { { "regard", "grice", ">=", 5 }, 0.15 }, { { "band", "<", 0 }, -0.2 } },
                        good = { effects = { { "silver", 30 }, { "regard", "oswy", 2 }, { "regard", "grice", -1 }, { "flag", "goat.returned" },
                                { "later", 120, 400, "next_camp" } },
                            say = "He pays, grumbling, a coin at a time, naming each one after a psalm. The goat goes home in disgrace, which he does not notice." },
                        bad = { effects = { { "band", -5 }, { "regard", "tibb", -4 }, { "flag", "goat.stolen_back" }, { "later", 120, 400, "gate" } },
                            say = "'Tibb, fetch the goat,' says {captain}, and goes. You keep the barn barred. In the morning the goat was gone, and so was the gate." } } },
                { id = "dear", label = "Ask {s:60} silver, and his apology",
                    effects = { { "band", -3 }, { "regard", "grice", -3 }, { "regard", "tibb", -5 }, { "flag", "goat.returned" },
                        { "later", 120, 400, "next_camp" } },
                    say = "He laughs until he has to sit down, then takes his goat and pays nothing. Sergeant Tibb does not laugh. Tibb remembers your face.",
                    speaker = "grice", remember = "You asked {s:60} silver for a goat's breakfast." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the search (after the pot)
        search = {
            title = "The search",
            herald = "A man from the camp is asking about a goat.",
            speaker = "grice",
            text = "Up from the camp comes {captain} himself. 'Have you seen a goat,' he says. 'Large. Answers to the Bishop, when he likes.' Behind him Sergeant Tibb is looking very closely at everything, including your kitchen chimney.",
            quips = {
                even = { "There is still a faint smell of rosemary about the hall. Nobody mentions it." },
                warm = { "He looks at you as a man looks at a friend he would very much like not to suspect." },
            },
            silent = "deny",
            choices = {
                { id = "confess", label = "Confess, and pay for him ({s:20} silver)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 }, { "band", -1 }, { "regard", "grice", 1 }, { "flag", "goat.confessed" }, { "later", 120, 400, "archdeacon" } },
                    say = "He looks at the pot for a long while. 'Was he good?' he asks at last. You tell him the truth: he was tough, and he was magnificent.",
                    remember = "You owned up to the goat, and paid for him." },
                { id = "wolves", label = "Blame the wolves",
                    chance = { p = 0.2,
                        mods = { { { "flag", "ev.wolves" }, 0.5 }, { { "season", "winter" }, 0.2 }, { { "season", "autumn" }, 0.1 } },
                        good = { effects = { { "band", -1 }, { "later", 120, 400, "archdeacon" } },
                            say = "'Wolves,' he says. 'Aye. He always did wander.' He leaves a little bent. You find you do not enjoy it." },
                        bad = { effects = { { "band", -8 }, { "honour", -2 }, { "regard", "tibb", -6 }, { "flag", "goat.liar" }, { "later", 120, 400, "across_river" } },
                            speaker = "tibb",
                            say = "Sergeant Tibb finds a horn in your midden. He holds it up without a word. Wolves, as {captain} observes, do not usually trouble with rosemary." } } },
                { id = "deny", label = "Say you have seen no goat",
                    effects = { { "band", -4 }, { "regard", "grice", -2 }, { "later", 120, 400, "across_river" } },
                    say = "'No goat,' he repeats, as a man memorises a thing to be told later. He goes. Tibb goes last, walking backwards." },
            },
        },

        -- ------------------------------------------------------------ layer 3: the company returns (friends)
        next_camp = {
            title = "The company returns",
            herald = "The goat's company has pitched its tents by the ford again.",
            speaker = "grice",
            await = { "flag", "co.camped" },      -- waits until a company is camped by the village again
            awaitDays = 400,
            text = "The company is back by the ford. The Bishop is with them, wearing a garland and an air of ownership. Word comes from {captain} that his men will give you three days' work, for the goat's sake.",
            variants = {
                { when = { "flag", "goat.friends" },
                  add = "Sergeant Tibb comes with the message, scrubbed and combed, and asks if he may say a word about something else afterwards." },
            },
            quips = {
                warm = { "The goat walks up to your door, looks in, and walks off again, satisfied." },
                wary = { "The captain is civil. The goat is less so." },
            },
            silent = "work",
            choices = {
                { id = "work", label = "Set them to cutting timber",
                    effects = { { "goods", 16, 20 }, { "band", 1 }, { "later", 60, 120, "kid" } },
                    say = "They cut timber for three days and sing the whole time. The songs are still mostly about the goat, but there are new verses." },
                { id = "drill", label = "Ask him to drill your retainers again",
                    needs = { "retinue", ">=", 1 }, why = "You have no retainers to drill.",
                    effects = { { "retinue", 0.2 }, { "band", 2 }, { "later", 60, 120, "kid" } },
                    say = "'The pies are gone,' says {captain}, watching your lads. 'Now they hold a shield like a tray of something heavier.' From him, it is praise." },
                { id = "tibb", label = "Hear what Sergeant Tibb has to say",
                    when = { "flag", "goat.friends" },
                    effects = { { "regard", "tibb", 3 }, { "open", "tibb_wedding" }, { "ends", "tibb" } },
                    say = "Sergeant Tibb, red to the ears, wishes to marry the alewife's daughter and asks you to speak for him. It is the longest speech anyone in the company has heard him make.",
                    speaker = "tibb" },
            },
        },

        -- ------------------------------------------------------------ layer 3: the company returns (liars)
        across_river = {
            title = "Across the river",
            herald = "The company has camped on the far bank this time.",
            speaker = "grice",
            await = { "flag", "co.camped" },
            awaitDays = 400,
            text = "The company is back, but it has pitched its tents across the river and will not trade. Sergeant Tibb has told the story of the goat in every alehouse from here to the coast. Wat says the story now has a second goat in it, and a bishop, and you do not come out of it well.",
            variants = {
                { when = { "not", { "flag", "goat.liar" } },
                  text = "The company is back, but it has pitched its tents across the river. Nobody accuses you of anything. Nobody has to. Wat says that in the alehouses the story has grown a pot, and a smell of rosemary." },
            },
            silent = "lie",
            choices = {
                { id = "feast", label = "Make amends with a feast ({s:30} silver)",
                    needs = { "silver", ">=", 30 }, why = "You have not {s:30} silver to spare.",
                    effects = { { "silver", -30 }, { "band", 8 }, { "regard", "grice", 4 }, { "unflag", "goat.liar" },
                        { "chronicle", "A feast by the river made amends for a goat." }, { "ends", "amends" } },
                    say = "They come across the ford for the feast, slowly at first. By the third course {captain} is telling the goat story himself, and you come out of it rather better." },
                { id = "lie", label = "Let it lie",
                    effects = { { "band", -2 }, { "honour", -1 }, { "ends", "sore" } },
                    say = "The company strikes camp without a word. Their fires on the far bank were the only thing they gave the village." },
            },
        },

        -- ------------------------------------------------------------ layer 3: the company returns (confessed)
        archdeacon = {
            title = "The Archdeacon",
            herald = "The company is back, with a new goat.",
            speaker = "grice",
            await = { "flag", "co.camped" },
            awaitDays = 400,
            text = "The company is back. With them is a new goat, smaller, browner and plainly ambitious, called the Archdeacon. 'He has been told about you,' says {captain}. The Archdeacon looks at your pot, then at you, and moves upwind.",
            variants = {
                { when = { "not", { "flag", "goat.confessed" } },
                  text = "The company is back, with a new goat, smaller and browner, called the Archdeacon. 'The wolves took the last one,' says {captain}, and looks at you a moment longer than is comfortable. The Archdeacon looks at your pot, then at you, and moves upwind." },
            },
            silent = "welcome",
            choices = {
                { id = "welcome", label = "Welcome the Archdeacon to the village",
                    effects = { { "band", 2 }, { "regard", "grice", 2 }, { "later", 60, 120, "kid" } },
                    say = "He is welcomed with a cabbage. He eats the cabbage, the basket, and a little of the reeve's sleeve, by way of thanks." },
                { id = "decree", label = "Ban goats from the churchyard by decree",
                    effects = { { "influence", 1 }, { "regard", "oswy", 2 }, { "band", -1 }, { "ends", "decree" } },
                    say = "The decree is nailed to the lych-gate. The Archdeacon reads it, or seems to, and eats it." },
            },
        },

        -- ------------------------------------------------------------ layer 3: the gate (stolen back)
        gate = {
            title = "The gate comes home",
            herald = "Your old gate has come back, by cart.",
            speaker = "tibb",
            await = { "flag", "co.camped" },
            awaitDays = 400,
            text = "The company is back. Sergeant Tibb arrives with a cart, and on the cart is your gate, mended, oiled and hung with a garland. 'With the Bishop's compliments,' he says, without any expression at all. The goat is not with him. The goat is watching from the hill.",
            silent = "accept",
            choices = {
                { id = "accept", label = "Accept the gate, and call it square",
                    effects = { { "band", 2 }, { "regard", "tibb", 2 }, { "ends", "gate" } },
                    say = "Tibb hangs it himself. It swings better than it ever did. He does not smile, but he looks at the hinges as if they had." },
                { id = "laugh", label = "Laugh, and send the goat a cabbage",
                    effects = { { "band", 3 }, { "regard", "grice", 3 }, { "later", 60, 120, "kid" } },
                    say = "The goat eats the cabbage on the hill, in full view, as slowly as a goat can. The whole camp watches. It is agreed to be a draw." },
            },
        },

        -- ------------------------------------------------------------ layer 4: the kid
        kid = {
            title = "A kid for the parish",
            herald = "The captain has a small present for the church.",
            speaker = "grice",
            text = "Before the company leaves, {captain} brings a small white kid with a familiar expression. 'The Bishop's son,' he says. 'We thought the parish should have him. In the circumstances.' The kid has already begun on the bell rope. Father Oswy has been sent for and has not yet said anything, which is worse.",
            variants = {
                { when = { "flag", "goat.eaten" },
                  text = "Before the company leaves, {captain} brings a small brown kid. 'The Archdeacon's,' he says. 'We thought you should have one to keep, this time. Not to eat.' He says the last part slowly. The kid looks at you with an expression you last saw on the Bishop." },
            },
            quips = {
                warm = { "Sergeant Tibb has tied a ribbon round the kid's neck. Nobody asks where he got a ribbon." },
            },
            silent = "decline",
            choices = {
                { id = "church", label = "Take the kid for the churchyard grass",
                    effects = { { "regard", "grice", 3 }, { "band", 2 }, { "regard", "oswy", -3 },
                        { "chronicle", "The parish was given a goat by a company of soldiers, and kept it." }, { "ends", "kid_church" } },
                    say = "The kid keeps the churchyard grass short and the congregation alert. Father Oswy locks the psalter in the chest and wears the key round his neck.",
                    speaker = "oswy", remember = "You let a goat into my churchyard, on purpose." },
                { id = "decline", label = "Thank him, and decline with feeling",
                    effects = { { "regard", "oswy", 2 }, { "ends", "kid_declined" } },
                    say = "The kid is taken back by {captain} without offence. 'The parish has suffered enough,' he agrees. Father Oswy is seen to smile, briefly, at nothing." },
            },
        },
    },
}
