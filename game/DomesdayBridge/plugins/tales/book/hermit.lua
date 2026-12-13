-- The Hermit of the Wood: a village tale for the Domesday tales (see research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 12 linen, 330 small game.
--
-- The shape (each line a scene; > an answer):
--   arrival        a hermit in the hollow oak                    > grant him the oak / pannage like a pig / test him / send him on
--   test           how does one test a hermit?                   > a question of doctrine / count the rabbits / a pie on a stump
--   poacher        (if the rabbits tell against him)             > fine him in acorns / make him woodward / send him on
--   oracle         (months on) the village consults him          > let them / a sermon a month in the church / ask about the harvest
--   seekers        (months on) riders seek a runaway son         > tell them / say nothing / ask a reward / (if sent away) which road
--   family         his mother's steward                          > accept an endowment / persuade him home / let him decide
--   stricter       (months on) he goes to find a stricter wood   > a blessing / a cloak / leave the oak to the village

return {
    id = "hermit",
    title = "The Hermit of the Wood",
    kind = "village",
    summary = "A hermit has moved into a hollow oak in your wood, and the village has started visiting.",
    answerDays = 20,

    cast = {
        ailric = { name = "Ailric the hermit", role = "a hermit in your wood", regard = 0,
            temper = { warmth = 0.55, greed = 0.1, pride = 0.5 },
            about = "Wears a sack, eats acorns, and blesses people whether they want it or not. Speaks remarkably good French for a man in a tree." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        meg = { name = "Long Meg", role = "a pedlar of pins and ribbons", regard = 0,
            temper = { warmth = 0.65, greed = 0.6, pride = 0.4 },
            about = "A head taller than most men and quicker of tongue than any. Sells pins, ribbons and news, and undercuts Wat in all three." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 30 },
            { "not", { "season", "winter" } } },
        earliestDay = 150,
        weight = 8,
    },

    start = "arrival",

    endings = {
        sent_on = "The hermit was sent on from your wood. His family came looking for him later, and were told which road he took.",
        riders_left = "Riders came seeking a runaway son and found nobody willing to talk. The wood keeps its secrets.",
        went_home = "The hermit of the wood went home to his mother's hall. He sends a cask of wine every Christmas, labelled 'for the oak'.",
        stricter_wood = "The hermit left for a stricter wood in the north, with your blessing. The village still leaves an apple in the hollow oak, in case.",
        stricter_cloak = "The hermit left for a stricter wood in the north in a good linen cloak, which he says he will give away at the first opportunity.",
        oak_shrine = "The hermit left the hollow oak to the village. People go there to think, and some of them do.",
        lapsed = "The hermit stayed in his oak and the village forgot to ask him anything, which suited him.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: a man in a tree
        arrival = {
            title = "A man in a tree",
            herald = "There is a hermit in your wood.",
            speaker = "godric",
            text = "A hermit has moved into the hollow oak at the edge of your wood. He wears a sack, eats acorns, and blesses anyone who comes near, whether they want it or not. Half the village has been to see him. Godric reports that the acorns are yours, and so, he suspects, were two of your rabbits.",
            quips = {
                even = { "Father Oswy, Godric adds, has said nothing about the hermit. Nothing at all. Several times." },
                warm = { "Godric has been to see the hermit too. Purely to count the acorns, he says." },
            },
            silent = { effects = { { "flag", "hermit.settled" }, { "later", 60, 120, "oracle" } },
                say = "Nobody moved him, so he stayed. By midsummer he had a path worn to his door." },
            choices = {
                { id = "grant", label = "Grant him the oak, and the wood's peace",
                    effects = { { "flag", "hermit.settled" }, { "regard", "ailric", 5 }, { "regard", "oswy", -3 }, { "later", 60, 120, "oracle" } },
                    say = "The hermit blesses you, your wood, your horse and, after a pause, Godric. Father Oswy is heard to remark that blessings are not acorns, to be had for the picking.",
                    speaker = "ailric", remember = "You gave him the oak." },
                { id = "pannage", label = "He may stay, for pannage like any pig",
                    effects = { { "flag", "hermit.settled" }, { "flag", "hermit.tenant" }, { "silver", 5 }, { "regard", "ailric", -1 }, { "regard", "godric", 2 },
                        { "later", 60, 120, "oracle" } },
                    say = "He pays the pannage without a word, in a silver coin of a mint nobody in the village has ever seen. Godric bites it, looks at it, and bites it again.",
                    speaker = "godric" },
                { id = "test", label = "Test his holiness first", go = "test",
                    say = "Godric asks how one tests a hermit. Nobody knows, but everybody has an idea." },
                { id = "send", label = "Send him on his way",
                    effects = { { "regard", "ailric", -5 }, { "regard", "oswy", 2 }, { "later", 300, 400, "seekers" } },
                    say = "He goes without complaint, blessing the road. Father Oswy's congregation recovers at once." },
            },
        },

        test = {
            title = "Testing a hermit",
            herald = "The village means to test the hermit.",
            speaker = "godric",
            text = "Father Oswy suggests a question of doctrine. Godric suggests counting the rabbits. Wat suggests leaving a pie on a stump and watching it. Long Meg, passing with her pack, says she can tell a holy man by his feet, and offers to look, for a small fee.",
            silent = "doctrine",
            choices = {
                { id = "doctrine", label = "Let Father Oswy put a question of doctrine",
                    chance = { p = 0.5,
                        good = { effects = { { "flag", "hermit.settled" }, { "regard", "oswy", -3 }, { "regard", "ailric", 3 }, { "later", 60, 120, "oracle" } },
                            say = "The hermit answers in Latin better than Father Oswy's, and then, kindly, in English. Oswy goes home and reads until midnight.", speaker = "oswy" },
                        bad = { effects = { { "flag", "hermit.settled" }, { "regard", "oswy", 3 }, { "regard", "ailric", 2 }, { "later", 60, 120, "oracle" } },
                            say = "The hermit says, 'I do not know.' Father Oswy admits it is the wisest answer he has heard in thirty years, and comes back the next day to ask another.", speaker = "oswy" } } },
                { id = "rabbits", label = "Let Godric count the rabbits",
                    chance = { p = 0.5,
                        good = { effects = { { "flag", "hermit.settled" }, { "regard", "godric", -1 }, { "regard", "ailric", 2 }, { "later", 60, 120, "oracle" } },
                            say = "Godric finds a fox's earth with the missing rabbits in it, or what is left of them. He apologises to the hermit, who blesses the fox.", speaker = "godric" },
                        bad = { effects = { { "regard", "ailric", -3 }, { "regard", "godric", 3 } },
                            say = "Godric finds rabbit bones in the oak, neatly stacked. The hermit says the rabbits offered themselves. Godric says they did not.", speaker = "godric", go = "poacher" } } },
                { id = "pie", label = "Leave a pie on a stump and watch",
                    effects = { { "regard", "wat", 2 } },
                    chance = { p = 0.5,
                        good = { effects = { { "flag", "hermit.settled" }, { "regard", "ailric", 2 }, { "later", 60, 120, "oracle" } },
                            say = "The pie sits on the stump all day. The hermit walks round it twice and leaves it for the birds. Wat eats it, to save it going to waste.", speaker = "wat" },
                        bad = { effects = { { "flag", "hermit.settled" }, { "regard", "ailric", 4 }, { "later", 60, 120, "oracle" } },
                            say = "The hermit eats the pie, blesses the stump, and thanks the watchers in the hedge by name. Nobody can think what to say. He is let stay for his honesty.", speaker = "wat" } } },
            },
        },

        poacher = {
            title = "A holy poacher",
            herald = "The hermit has been eating your rabbits.",
            speaker = "ailric",
            text = "The hermit does not deny the rabbits. He says a man may fast on acorns in summer, but in March the acorns are gone and the rabbits are not, and he has prayed about it, and been answered, and the answer was rabbit. He is willing to pay, but he has nothing. He offers to say a great many prayers instead.",
            silent = "acorns",
            choices = {
                { id = "acorns", label = "Fine him in acorns, at Michaelmas",
                    effects = { { "flag", "hermit.settled" }, { "regard", "ailric", -1 }, { "regard", "godric", 1 }, { "later", 60, 120, "oracle" } },
                    say = "He agrees to pay in acorns at Michaelmas. Godric makes a tally for it, the first tally ever made in acorns. He is proud of it." },
                { id = "woodward", label = "Make him woodward. He knows every rabbit",
                    effects = { { "flag", "hermit.settled" }, { "flag", "hermit.woodward" }, { "goods", 330, 4 }, { "regard", "ailric", 5 }, { "regard", "godric", -2 },
                        { "later", 60, 120, "oracle" } },
                    say = "A poacher is the best woodward, they say. He takes the post, blesses the wood, and catches two real poachers in his first week. He blesses them too.",
                    remember = "You made a woodward of him instead of a prisoner." },
                { id = "send", label = "Send him on his way",
                    effects = { { "regard", "ailric", -4 }, { "later", 300, 400, "seekers" } },
                    say = "He goes, with a blessing for the rabbits, who he says have been very understanding." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the oracle of the oak
        oracle = {
            title = "The oracle of the oak",
            herald = "The village is consulting the hermit about everything.",
            speaker = "oswy",
            text = "The village now asks the hermit about everything: the weather, marriages, a lost goat, whether to plant beans. He is right about half the time, which is better than the almanac. Father Oswy's congregation has grown thin. Oswy has noticed, and come to mention it, in passing, for some time.",
            variants = {
                { when = { "calamity", "any", 60 },
                  add = "The hermit foretold the storm a week before it came, and the village has not stopped saying so." },
                { when = { "flag", "hermit.woodward" },
                  add = "He keeps the wood as well as anyone ever has, and blesses every tree he marks for felling." },
            },
            quips = {
                cold = { "Father Oswy says he does not object to the hermit. He objects to the tree." },
                even = { "He has preached three sermons this month to eleven people, and the hermit has preached none to forty." },
            },
            silent = "let",
            choices = {
                { id = "let", label = "Let the village go where it likes",
                    effects = { { "regard", "oswy", -4 }, { "regard", "ailric", 3 }, { "later", 150, 250, "seekers" } },
                    say = "'Where it likes,' says Father Oswy. 'Up a tree.' He goes home and writes a very long sermon about Zacchaeus." },
                { id = "preach", label = "Ask him to preach in the church, once a month",
                    effects = { { "regard", "oswy", 2 }, { "regard", "ailric", 2 }, { "influence", 1 }, { "later", 150, 250, "seekers" } },
                    say = "The hermit preaches in the church once a month, briefly and well. The village comes to hear him and stays for Oswy, out of politeness at first." },
                { id = "harvest", label = "Ask him about the harvest yourself",
                    chance = { p = 0.5,
                        mods = { { { "regard", "ailric", ">=", 5 }, 0.1 } },
                        good = { effects = { { "wealth", 15 }, { "regard", "ailric", 2 }, { "later", 150, 250, "seekers" } },
                            say = "'Plant early,' he says. You plant early. The rain comes late and the barns are full. The village says the hermit did it. The hermit says the rain did it." },
                        bad = { effects = { { "wealth", -10 }, { "regard", "oswy", 2 }, { "later", 150, 250, "seekers" } },
                            say = "'Plant late,' he says. You plant late. The frost comes late too. The hermit is sorry, and says so. Father Oswy is not sorry, and does not say so, loudly." } } },
            },
        },

        -- ------------------------------------------------------------ layer 3: his family
        seekers = {
            title = "Riders from the south",
            herald = "Riders are asking after a man in a sack.",
            speaker = "godric",
            text = "Riders have come from a great house in the south, seeking a son who left home two years ago 'to find God in a wood'. Their description fits the hermit to the sack. Their steward is civil and tired. He says the young man's mother has not slept since, and asks plainly whether he is here.",
            variants = {
                { when = { "not", { "flag", "hermit.settled" } },
                  text = "Riders have come from a great house in the south, seeking a son who left home two years ago 'to find God in a wood'. Their description fits the hermit you sent on from your oak. Their steward is civil and tired, and asks plainly whether you have seen him." },
            },
            silent = { effects = { { "ends", "riders_left" } }, say = "The riders found nobody willing to speak, and rode on south." },
            choices = {
                { id = "tell", label = "Tell them where he is",
                    when = { "flag", "hermit.settled" },
                    effects = { { "regard", "ailric", -2 }, { "honour", 1 } },
                    say = "The steward bows very low. 'He was always fond of trees,' he says. 'We should have known.'", go = "family" },
                { id = "deny", label = "Say you know of no such man",
                    effects = { { "regard", "ailric", 6 }, { "honour", -1 }, { "flag", "hermit.shielded" }, { "later", 150, 250, "stricter" } },
                    say = "The riders go. Some time later an apple is left on your doorstep, with a blessing scratched into it.",
                    remember = "You kept his secret from his family." },
                { id = "reward", label = "Ask what news of him is worth",
                    when = { "flag", "hermit.settled" },
                    effects = { { "silver", 20 }, { "regard", "ailric", -6 }, { "regard", "oswy", -1 } },
                    say = "The steward pays without haggling, which tells you how rich the house is. Godric counts it, and does not look at the wood.", go = "family" },
                { id = "road", label = "Tell them which road he took",
                    when = { "not", { "flag", "hermit.settled" } },
                    effects = { { "honour", 1 }, { "ends", "sent_on" } },
                    say = "The steward thanks you and rides north after him, slowly, like a man who has been riding after him for two years." },
            },
        },

        family = {
            title = "The hermit's mother's steward",
            herald = "The hermit and his family's steward are talking.",
            speaker = "ailric",
            text = "The steward and the hermit talk for an afternoon under the oak. The hermit will not go home. His mother, says the steward, will not have him live on acorns and rabbits. A compromise is offered: a yearly sum for the keeping of the wood and the man in it, paid to the lord of the wood. The hermit looks at you.",
            silent = "decide",
            choices = {
                { id = "endow", label = "Accept his mother's money for the wood",
                    effects = { { "wealth", 15 }, { "regard", "ailric", 2 }, { "regard", "godric", 2 }, { "later", 150, 250, "stricter" } },
                    say = "The money is paid into the village purse. The hermit says it is the first time anyone has been paid to leave him alone, and that he approves." },
                { id = "persuade", label = "Persuade him to go home",
                    chance = { p = 0.4,
                        mods = { { { "regard", "ailric", ">=", 5 }, 0.2 } },
                        good = { effects = { { "regard", "ailric", 2 }, { "honour", 1 }, { "chronicle", "The hermit of the wood went home to his mother's hall at the lord's persuasion." }, { "ends", "went_home" } },
                            say = "He goes home. He leaves his sack in the oak, folded, 'for the next one'." },
                        bad = { effects = { { "regard", "ailric", -3 }, { "later", 150, 250, "stricter" } },
                            say = "He listens, thanks you, and climbs back into his oak. The steward rides home alone. The hermit does not speak to you until Lammas." } } },
                { id = "decide", label = "Let him decide, alone",
                    effects = { { "regard", "ailric", 3 }, { "later", 150, 250, "stricter" } },
                    say = "He sits in the oak for three days and decides to stay. The steward leaves a purse for him. He gives it to the poor box, all of it, on the first Sunday." },
            },
        },

        -- ------------------------------------------------------------ layer 4: a stricter wood
        stricter = {
            title = "A stricter wood",
            herald = "The hermit has come to say goodbye.",
            speaker = "ailric",
            text = "The hermit has come to say goodbye. Your wood, he says, has grown too comfortable: people bring him pies, and ask his advice about beans, and he has begun to enjoy it. He is going north, to find a stricter wood with worse weather and fewer visitors. He asks your blessing, which he says is a strange thing for a hermit to ask.",
            variants = {
                { when = { "not", { "flag", "hermit.settled" } },
                  text = "The hermit you once sent on from your oak has walked back two days out of his way. He heard that you kept his secret from his family, and has come to thank you, and to say goodbye. He is going north, to find a stricter wood with worse weather and fewer visitors. He asks your blessing." },
                { when = { "flag", "hermit.woodward" },
                  add = "He hands back the woodward's staff. The rabbits, he says, are in good order." },
            },
            silent = "bless",
            choices = {
                { id = "bless", label = "Give him your blessing",
                    effects = { { "influence", 1 }, { "regard", "ailric", 3 }, { "ends", "stricter_wood" } },
                    say = "You bless him, badly, not having done it before. He thanks you as though it were done well, and walks north with nothing at all." },
                { id = "cloak", label = "Give him a good linen cloak",
                    needs = { "goods", 12, ">=", 3 }, why = "There is not enough linen in the stores ({s:3} wanted).",
                    effects = { { "goods", 12, -3 }, { "regard", "ailric", 5 }, { "regard", "meg", 1 }, { "ends", "stricter_cloak" } },
                    say = "He takes the cloak, and says he will give it away at the first chance. Long Meg says she will follow him to see who gets it." },
                { id = "shrine", label = "Ask him to leave the oak to the village",
                    when = { "flag", "hermit.settled" },
                    effects = { { "wealth", 5 }, { "regard", "oswy", -2 }, { "regard", "wat", 2 },
                        { "chronicle", "The hermit of the wood left the hollow oak to the village when he went north." }, { "ends", "oak_shrine" } },
                    say = "He leaves the oak to the village, by a deed scratched on its bark. Father Oswy says the church has a door, and is warmer." },
            },
        },
    },
}
