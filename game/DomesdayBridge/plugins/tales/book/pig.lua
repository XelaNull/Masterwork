-- The Trial of the Pig: a village tale for the Domesday tales (see research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 330 small game.
--
-- The shape (each line a scene; > an answer):
--   crime          a sow ate the Easter candles               > a proper trial / fine her owner / the pot / pardon her, it is Easter
--   advocate       who speaks for the sow?                     > Brother Anselm / Godric the reeve / Wat the tinker
--   trial          the court sits in the churchyard            > acquit / banish for a year / the pot / Hodge pays / let the people decide
--   rooting        (months on) the acquitted sow digs up coin  > the manor's / the church's / the finders'
--   luck           (a year on) Gilbert wants the lucky sow      > let Hodge sell / she stays / let the sow decide
--   grudge         (months on) Hodge has not forgotten         > a piglet from the manor / ban the ballad / join the chorus
--   return_sow     (a year on) back from the far pasture       > piglets to the manor / to Hodge / back to the wood

return {
    id = "pig",
    title = "The Trial of the Pig",
    kind = "village",
    summary = "A sow has eaten the Easter candles, and the village wants her tried properly, as is done abroad.",
    answerDays = 20,

    cast = {
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        anselm = { name = "Brother Anselm", role = "a wandering friar", regard = 0,
            temper = { warmth = 0.7, greed = 0.8, pride = 0.45 },
            about = "Silver-tongued, vain, not wicked. Believes about half of what he says, which is more than most." },
        gilbert = { name = "Gilbert the pardoner", role = "a travelling pardoner", regard = 0,
            temper = { warmth = 0.3, greed = 0.9, pride = 0.7 },
            about = "Anselm without the charm." },
        hodge = { name = "Hodge", role = "a cottager, and owner of the sow", regard = 0,
            temper = { warmth = 0.7, greed = 0.4, pride = 0.3 },
            about = "A mild man with one great love, and she weighs more than he does." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 30 },
            { "season", "spring" },
            { "any", { "building", 34, ">=", 1 }, { "building", 77, ">=", 1 }, { "building", 120, ">=", 1 } } },
        earliestDay = 120,
        weight = 10,
    },

    start = "crime",

    endings = {
        sold_to_gilbert = "The Duchess was sold to Gilbert the pardoner, who shows her at fairs as the Sow of Saint Somebody. Hodge visits her when the fair comes near.",
        village_luck = "The Duchess, acquitted at law, is the village's luck. She is touched for luck before every harvest, and puts up with it.",
        satchel = "Gilbert the pardoner tried to buy the Duchess and lost his satchel to her. She is still the village's luck.",
        followed = "The Duchess followed Gilbert out of the village for the bread in his satchel, and came home two days later, fatter, by herself.",
        piglet = "Hodge was given a piglet from the manor's sty. He named it Duchess the Second, and it is already in trouble.",
        ballad_banned = "The ballad of the Duchess was banned in the alehouse. It is sung everywhere else.",
        chorus = "The ballad of the Duchess is sung in the alehouse. You know the chorus. Everyone knows you know the chorus.",
        ballad = "Hodge sings the ballad of the Duchess, twenty verses, every quarter-day. Nobody has stopped him.",
        piglets_manor = "The Duchess came back from the far pasture with eleven piglets, and the manor counted them as its own.",
        piglets_hodge = "The Duchess came back from the far pasture with eleven piglets, all Hodge's. He is a man of property now.",
        piglets_wood = "The Duchess came back from the far pasture with eleven wild piglets, which were returned to the wood. She visits them.",
        lapsed = "Nobody judged the sow, and in time everyone forgot what she had done, except Father Oswy.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the crime
        crime = {
            title = "A sow in the church",
            herald = "Father Oswy asks for justice against a pig.",
            speaker = "oswy",
            text = "A sow called the Duchess got into the church on Easter Saturday and ate the paschal candle, two lesser candles and a hassock. Father Oswy wants justice. The village wants a trial, as they say is done properly abroad, with a judge and an advocate. Hodge, her owner, wants his sow back. The Duchess wants another candle.",
            quips = {
                even = { "Hodge stands at the back, holding a rope with nothing on the end of it." },
                cold = { "Father Oswy has kept the remains of the hassock, as evidence." },
            },
            silent = "fine",
            choices = {
                { id = "trial", label = "Hold a proper trial, and preside yourself", go = "advocate",
                    effects = { { "regard", "wat", 2 } },
                    say = "The village is delighted. Wat says he has not looked forward to anything so much since the bishop fell in the font." },
                { id = "fine", label = "Fine Hodge the price of the candles",
                    effects = { { "regard", "oswy", 2 }, { "regard", "hodge", -4 }, { "later", 150, 250, "grudge" } },
                    say = "Hodge pays in eggs, slowly, over a month. Father Oswy has new candles and a look of a man owed a trial." },
                { id = "pot", label = "The sow goes into the pot",
                    effects = { { "flag", "pig.eaten" }, { "goods", 330, 8 }, { "regard", "oswy", 1 }, { "regard", "hodge", -8 },
                        { "later", 150, 250, "grudge" } },
                    say = "The Duchess goes the way of all pigs, a little sooner than she meant to. Hodge does not come to the feast.",
                    remember = "You sent the Duchess to the pot without a trial." },
                { id = "pardon", label = "It is Easter. Pardon the sow",
                    effects = { { "flag", "pig.acquitted" }, { "regard", "oswy", -3 }, { "regard", "hodge", 5 }, { "later", 120, 200, "rooting" } },
                    say = "'An Easter pardon,' says Father Oswy, 'for a pig.' He says it the way other men say a bad word. Hodge weeps, and so, very nearly, does the Duchess.",
                    speaker = "oswy" },
            },
        },

        advocate = {
            title = "Counsel for the sow",
            herald = "The court needs an advocate for the Duchess.",
            speaker = "oswy",
            text = "Father Oswy will prosecute, with the hassock. The Duchess, by the custom Wat has heard of, must have someone to speak for her, since she will not speak for herself, though she has tried. There are volunteers. Some are more welcome than others.",
            variants = {
                { when = { "flag", "anselm.herbalist" },
                  add = "Brother Anselm has put down his herbs and put on his best habit, which is his only habit, brushed." },
            },
            silent = "godric",
            choices = {
                { id = "anselm", label = "Brother Anselm, who has argued with bishops",
                    when = { "any", { "regard", "anselm", ">=", 5 }, { "flag", "anselm.herbalist" } },
                    effects = { { "set", "advocate", "Brother Anselm" }, { "regard", "anselm", 3 }, { "regard", "oswy", -1 } },
                    say = "'I have defended worse than a pig,' says Anselm, 'and once, in a manner of speaking, I was the pig.'",
                    speaker = "anselm", go = "trial" },
                { id = "godric", label = "Godric the reeve, who knows the customs",
                    effects = { { "set", "advocate", "Godric the reeve" }, { "regard", "godric", 2 } },
                    say = "Godric accepts with dignity and goes home to read up on pigs. He finds very little, and most of it about bacon.",
                    speaker = "godric", go = "trial" },
                { id = "wat", label = "Wat the tinker, who knows everyone",
                    effects = { { "set", "advocate", "Wat the tinker" }, { "regard", "wat", 3 } },
                    say = "'She is a good sow,' says Wat, 'misled by bad company.' He does not say which company. He looks at the church.",
                    speaker = "wat", go = "trial" },
            },
        },

        trial = {
            title = "The court sits",
            herald = "The court is sitting in the churchyard.",
            speaker = "oswy",
            text = "The court sits in the churchyard. Father Oswy holds up the hassock. {advocate} argues that the Duchess was drawn in by the smell of holiness, and that a sow cannot read the notice on the door. The Duchess, in the dock, eats the notice. The whole village is here, and so is a man from the next village, taking notes.",
            variants = {
                { when = { "flag", "goat.returned" },
                  add = "Somebody remarks that the village now has two famous animals, and the other one is a bishop." },
            },
            quips = {
                even = { "Hodge has washed the Duchess for the occasion. She has since rolled in something." },
            },
            silent = "banish",
            choices = {
                { id = "acquit", label = "Acquit her: no sow can read",
                    effects = { { "flag", "pig.acquitted" }, { "regard", "oswy", -3 }, { "regard", "hodge", 5 }, { "regard", "wat", 2 },
                        { "chronicle", "A sow called the Duchess was tried in the churchyard for eating the Easter candles, and acquitted." },
                        { "later", 120, 200, "rooting" } },
                    say = "The court rises. The village cheers. Father Oswy says that if the sow cannot read, neither, it would seem, can the court." },
                { id = "banish", label = "Banish her to the far pasture for a year",
                    effects = { { "flag", "pig.banished" }, { "influence", 1 }, { "regard", "hodge", -1 }, { "regard", "oswy", 1 },
                        { "later", 330, 400, "return_sow" } },
                    say = "The Duchess is led to the far pasture to the sound of a lament Wat has made up on the spot. She does not look back. She has seen the acorns." },
                { id = "pot", label = "Guilty. The pot",
                    effects = { { "flag", "pig.eaten" }, { "goods", 330, 8 }, { "regard", "hodge", -8 }, { "regard", "oswy", 2 },
                        { "later", 150, 250, "grudge" } },
                    say = "Justice is served, and then the Duchess is. Father Oswy says grace over her with a straight face. Hodge eats nothing that night." },
                { id = "hodge", label = "Guilty, and Hodge pays in tallow",
                    effects = { { "regard", "oswy", 3 }, { "regard", "hodge", -3 }, { "later", 150, 250, "grudge" } },
                    say = "Hodge will give the church a year's tallow, to make good the candles. The Duchess goes home with him, unrepentant." },
                { id = "people", label = "Let the people decide, by shouting",
                    chance = { p = 0.5,
                        mods = { { { "chose", "pig", "advocate", "anselm" }, 0.25 }, { { "chose", "pig", "advocate", "wat" }, 0.1 } },
                        good = { effects = { { "flag", "pig.acquitted" }, { "regard", "hodge", 5 }, { "regard", "oswy", -2 }, { "later", 120, 200, "rooting" } },
                            say = "The shout for acquittal could be heard at the mill. The Duchess is carried home, or as near to carried as a sow can be." },
                        bad = { effects = { { "flag", "pig.eaten" }, { "goods", 330, 8 }, { "regard", "hodge", -6 }, { "later", 150, 250, "grudge" } },
                            say = "The village shouts for the pot, and then, being a village, feels badly about it all through supper." } } },
            },
        },

        -- ------------------------------------------------------------ layer 2: after an acquittal
        rooting = {
            title = "What the Duchess found",
            herald = "The acquitted sow has dug something up.",
            speaker = "hodge",
            text = "The Duchess, a free sow, roams the village with the air of a pig who has been to law and won. Today, under the old elm, she rooted up a clay pot. It holds coins of a king nobody can name. Hodge brings it to you, and the Duchess comes too, to keep an eye on her find.",
            silent = "share",
            choices = {
                { id = "manor", label = "Claim the coin for the manor",
                    effects = { { "silver", 20 }, { "regard", "hodge", -2 }, { "later", 280, 380, "luck" } },
                    say = "The coin goes to the manor's chest. The Duchess watches it go with the look of a sow who will remember where she dug." },
                { id = "church", label = "Give it to the church, for candles",
                    effects = { { "regard", "oswy", 6 }, { "regard", "hodge", 2 }, { "later", 280, 380, "luck" } },
                    say = "'For candles,' says Father Oswy. He looks at the Duchess. 'Which I shall keep locked up.'",
                    speaker = "oswy" },
                { id = "share", label = "Share it between Hodge and the village",
                    effects = { { "wealth", 15 }, { "regard", "hodge", 4 }, { "later", 280, 380, "luck" } },
                    say = "Half to the village purse, half to Hodge. Hodge buys the Duchess a collar with a bell on it. She eats the bell." },
            },
        },

        luck = {
            title = "The lucky sow",
            herald = "Gilbert the pardoner has come to see a pig.",
            speaker = "gilbert",
            text = "Gilbert the pardoner has heard of the sow that beat the Church at law and found treasure besides. He offers to buy her, to show at fairs as 'the Sow of Saint Somebody'. Hodge looks at the Duchess. The Duchess looks at Gilbert, and then at his satchel, which has bread in it.",
            silent = "keep",
            choices = {
                { id = "sell", label = "Let Hodge sell her to Gilbert",
                    effects = { { "wealth", 10 }, { "regard", "hodge", 2 }, { "regard", "gilbert", 3 }, { "ends", "sold_to_gilbert" } },
                    say = "Hodge takes the money and gives some to the village. He cries all the way home. The Duchess goes cheerfully, walking behind the bread." },
                { id = "keep", label = "She is the village's luck. She stays",
                    effects = { { "regard", "hodge", 3 }, { "regard", "wat", 2 }, { "regard", "gilbert", -2 },
                        { "chronicle", "The Duchess, the sow who was tried and acquitted, was declared the village's luck." }, { "ends", "village_luck" } },
                    say = "Gilbert leaves, calling her 'that common pig'. The village touches her for luck on the way to the fields. She allows it." },
                { id = "decide", label = "Let the Duchess decide",
                    chance = { p = 0.6,
                        good = { effects = { { "regard", "gilbert", -5 }, { "regard", "hodge", 3 }, { "ends", "satchel" } },
                            say = "The Duchess eats Gilbert's satchel, the bread in it, and two pardons. Gilbert leaves without the sow and with half a strap." },
                        bad = { effects = { { "regard", "hodge", -1 }, { "ends", "followed" } },
                            say = "The Duchess follows the bread, and Gilbert, out of the village. She comes home two days later, alone and fatter. Gilbert does not come back to ask why." } } },
            },
        },

        -- ------------------------------------------------------------ layer 2: after the pot or a fine
        grudge = {
            title = "The ballad of the Duchess",
            herald = "Hodge has made up a song.",
            speaker = "hodge",
            text = "Hodge has not forgotten the Duchess. He has made a ballad about her, twenty verses long, which he sings in the alehouse. It is mostly about her virtues, which were many, and the verdict, which was hard. The chorus is catching. Half the village knows it, and it does not flatter the court.",
            variants = {
                { when = { "not", { "flag", "pig.eaten" } },
                  text = "Hodge has not forgotten the fine. He has made a ballad about the Duchess and her trials, twenty verses long, which he sings in the alehouse. The chorus is catching. Half the village knows it, and it does not flatter the court." },
            },
            silent = { effects = { { "regard", "hodge", 1 }, { "ends", "ballad" } },
                say = "Nobody stopped him. Hodge sings the ballad every quarter-day, and by now so does the man from the next village." },
            choices = {
                { id = "piglet", label = "Give Hodge a piglet from the manor's sty",
                    effects = { { "wealth", -5 }, { "regard", "hodge", 6 }, { "ends", "piglet" } },
                    say = "Hodge holds the piglet as if it were made of glass. He names her the Duchess the Second. By Lammas she has eaten a hat." },
                { id = "ban", label = "Ban the ballad in the alehouse",
                    effects = { { "influence", 1 }, { "regard", "hodge", -3 }, { "ends", "ballad_banned" } },
                    say = "The ballad is banned in the alehouse. It is sung in the fields instead, louder, with two new verses about the ban." },
                { id = "chorus", label = "Go to the alehouse and join the chorus",
                    effects = { { "regard", "hodge", 4 }, { "regard", "wat", 2 }, { "ends", "chorus" } },
                    say = "You sing the chorus. You sing it badly. Hodge shakes your hand afterwards and does not let go for some time." },
            },
        },

        -- ------------------------------------------------------------ layer 2: after a banishment
        return_sow = {
            title = "The Duchess comes home",
            herald = "The Duchess is back from the far pasture.",
            speaker = "hodge",
            text = "The Duchess's year in the far pasture is up. She comes home thinner, wiser, and followed by eleven striped piglets of doubtful family, whose father, by the look of them, lives in your wood and has tusks. Godric is counting them. They will not stand still to be counted.",
            silent = "hodge",
            choices = {
                { id = "manor", label = "Count the piglets for the manor",
                    effects = { { "goods", 330, 6 }, { "regard", "hodge", -3 }, { "regard", "godric", 2 }, { "ends", "piglets_manor" } },
                    say = "Godric counts eleven, then nine, then fourteen, and settles on eleven out of respect for the first count.",
                    speaker = "godric" },
                { id = "hodge", label = "Let Hodge keep them all",
                    effects = { { "wealth", 10 }, { "regard", "hodge", 6 }, { "ends", "piglets_hodge" } },
                    say = "Hodge is a man of property. He walks through the village with eleven piglets behind him like a lord with his retinue." },
                { id = "wood", label = "The wood's piglets go back to the wood",
                    effects = { { "regard", "hodge", 1 }, { "regard", "oswy", 1 }, { "ends", "piglets_wood" } },
                    say = "The piglets go back to their father. The Duchess goes with them as far as the wood's edge, and then comes home for supper, like a sensible sow." },
            },
        },
    },
}
