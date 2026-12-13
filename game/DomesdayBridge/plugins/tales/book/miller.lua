-- The Miller's Thumb: a village tale for the Domesday tales (see ..\..\..\..\research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 28 ale, 172 wheat bread.
--
-- The shape (each line a scene; > an answer):
--   complaint      the cottagers say Simkin keeps more than his due   > weigh the sacks / fix his toll / take a share / let Joan judge
--   joan_judges    the alewife weighs                                > hear the rest / a little over is a little over / fine them both
--   caught         a proven cheat                                    > fine him / the stocks / forgive him before witnesses
--   winter         (a winter later) snow, and flour in Simkin's loft  > buy it / order the old price / ask as a neighbour / fend for themselves
--   sequel         (a year on) Simkin's Hob and Godric's Edith       > bless the match / forbid it / give Hob the mill
--   dowry          the miller's dowry, counted                       > let Godric count it / count it yourself
--   elopement      (months after a refusal) they ran off             > a feast / let the fathers sort it / a fine

return {
    id = "miller",
    title = "The Miller's Thumb",
    kind = "village",
    summary = "The cottagers say the miller keeps more than his due, and the reeve has brought his tallies.",
    answerDays = 20,

    cast = {
        simkin = { name = "Simkin the miller", role = "the miller", regard = 0,
            temper = { warmth = 0.45, greed = 0.8, pride = 0.65 },
            about = "Prosperous, floury, and very sure of his rights. His thumb is said to weigh more than the rest of him." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        joan = { name = "Joan the alewife", role = "the alewife", regard = 2,
            temper = { warmth = 0.6, greed = 0.55, pride = 0.5 },
            about = "Brews the best ale in the valley and says so. Knows everything said in her alehouse, and most of what is thought." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 30 },
            { "any", { "building", 20, ">=", 1 }, { "people", ">=", 60 } } },
        earliestDay = 120,
        weight = 10,
    },

    start = "complaint",

    endings = {
        new_miller = "Simkin handed the mill to his son Hob, who weighs with the scales and not with his thumb. Godric has a son-in-law in all but name.",
        wedding_even = "Hob the miller's son married Edith the reeve's daughter. Godric counted the dowry twice and found it honest, which surprised everyone, Simkin most.",
        wedding_thumb = "Hob and Edith were married. The dowry was a sack short, and both fathers will be arguing about it at the christening.",
        wedding_quiet = "Hob and Edith were married, and you counted the dowry yourself and kept your counsel. Simkin has been almost civil since.",
        eloped_home = "Hob and Edith ran off to be married and were welcomed home with a feast. Both fathers sat at the same table, at opposite ends.",
        eloped_feud = "Hob and Edith ran off to be married. Their fathers still do not speak, except about each other, at length.",
        eloped_fined = "Hob and Edith ran off to be married and were fined for it. They paid in flour, by weight, very exactly.",
        lapsed = "The matter of the miller's thumb was let lie, and the thumb went on as before.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the complaint
        complaint = {
            title = "The miller's thumb",
            herald = "Godric the reeve has brought his tally-sticks.",
            speaker = "godric",
            text = "The cottagers say Simkin the miller keeps more than his due of every sack. Godric the reeve has brought his tally-sticks, which prove, he says, either that Simkin is a thief or that Godric cannot count. He would rather not say which. Simkin, sent for, says custom is custom, and that his thumb has been weighed against before and come out honest.",
            quips = {
                even = { "Godric holds the tallies the way other men hold a sword.",
                         "Simkin's hands are very white. Flour, he says. Everyone looks at his thumb." },
                warm = { "Godric thanks you for hearing him before you have heard him. He is used to the other way round." },
            },
            silent = { effects = { { "regard", "godric", -1 }, { "later", 90, 150, "winter" } },
                say = "Nothing was decided. The cottagers went on grumbling and Simkin went on milling, and both were content in their way." },
            choices = {
                { id = "weigh", label = "Weigh the sacks yourself",
                    chance = { p = 0.5,
                        good = { effects = { { "flag", "mill.caught" }, { "regard", "godric", 3 }, { "regard", "simkin", -6 } },
                            say = "You weigh grain in and flour out. The difference would feed a family. Simkin says the scales are bewitched. Godric says nothing, but his tallies have never looked so pleased.", speaker = "godric", go = "caught" },
                        bad = { effects = { { "flag", "mill.cleared" }, { "regard", "simkin", 4 }, { "regard", "godric", -2 },
                                { "later", 90, 150, "winter" } },
                            say = "Grain in, flour out, toll taken: every sack is honest to the ounce. Simkin is magnanimous about it, which is worse.", speaker = "simkin",
                            remember = "You weighed his sacks yourself and found them honest." } } },
                { id = "decree", label = "Fix his toll by decree, one sack in sixteen",
                    effects = { { "flag", "mill.toll_fixed" }, { "influence", 1 }, { "regard", "simkin", -4 }, { "regard", "godric", 2 },
                        { "later", 90, 150, "winter" } },
                    say = "Simkin bows to the decree as a tree bows to the wind: as little as possible, and with a creak.",
                    speaker = "simkin", remember = "You fixed his toll by decree, in front of the cottagers." },
                { id = "share", label = "Take a share of his toll for the manor",
                    effects = { { "silver", 15 }, { "regard", "simkin", 3 }, { "regard", "godric", -3 }, { "flag", "miller.partner" },
                        { "later", 90, 150, "winter" } },
                    say = "Simkin pays you a share with a smile like a full sack. The cottagers are now paying two thumbs instead of one, and Godric has made a new notch to say so.",
                    speaker = "simkin", remember = "You took a share of his toll and asked no questions." },
                { id = "joan", label = "Let Joan the alewife judge: she weighs malt", go = "joan_judges",
                    say = "Joan rolls up her sleeves. 'I have weighed malt for thirty years,' she says, 'and men for longer.'", speaker = "joan" },
            },
        },

        joan_judges = {
            title = "The alewife's scales",
            herald = "Joan the alewife has weighed the miller's flour.",
            speaker = "joan",
            text = "Joan weighs a sack of Simkin's flour against a sack of her own malt, and then against her own good sense. 'He keeps a little over,' she says. 'Every miller does. The question is whether my lord wants to hear about the rest.' Simkin has meanwhile offered her a year's free milling. She has not yet said no.",
            silent = "tolerate",
            choices = {
                { id = "rest", label = "Hear the rest",
                    effects = { { "flag", "mill.caught" }, { "regard", "simkin", -6 }, { "regard", "joan", 3 }, { "regard", "godric", 2 } },
                    say = "'His thumb, my lord. He weighs with it on the scale. It is a very fine thumb, and he is very proud of it.'",
                    go = "caught" },
                { id = "tolerate", label = "A little over is a little over",
                    effects = { { "flag", "miller.tolerated" }, { "regard", "simkin", 5 }, { "regard", "joan", 1 }, { "regard", "godric", -2 },
                        { "later", 90, 150, "winter" } },
                    say = "Joan gets her free milling and Simkin gets his little over. Godric goes home and breaks a tally-stick over his knee, quietly.",
                    remember = "You let the little over stand." },
                { id = "fine_both", label = "Fine them both, for the free milling",
                    effects = { { "silver", 10 }, { "regard", "simkin", -3 }, { "regard", "joan", -4 }, { "regard", "godric", 3 },
                        { "later", 90, 150, "winter" } },
                    say = "'Bribing the judge,' says Godric happily, notching. Joan pays with the face of a woman who will water your ale until Michaelmas.",
                    speaker = "godric" },
            },
        },

        -- ------------------------------------------------------------ layer 2: a proven cheat
        caught = {
            title = "A thumb on the scale",
            herald = "The miller has been caught short, by weight.",
            speaker = "simkin",
            text = "Simkin stands among his sacks like a man surrounded by witnesses, which he is. He says every miller in the shire does the same, which may be true, and that he did it for the good of the mill, which is not. The cottagers wait to see what their lord thinks a thumb is worth.",
            quips = { cold = { "He will not look at Godric. Godric cannot stop looking at him." } },
            silent = "fine",
            choices = {
                { id = "fine", label = "Fine him, and give it to the cottagers",
                    effects = { { "wealth", 15 }, { "regard", "simkin", -4 }, { "regard", "godric", 2 }, { "later", 90, 150, "winter" } },
                    say = "Simkin pays the fine into the village purse a coin at a time, as if each one were a tooth." },
                { id = "stocks", label = "An afternoon in the stocks",
                    effects = { { "influence", 1 }, { "regard", "simkin", -8 }, { "regard", "joan", 2 }, { "flag", "miller.stocks" },
                        { "later", 90, 150, "winter" } },
                    say = "The village comes to look at him in the stocks, and stays to drink. Joan has her best afternoon since Easter.",
                    speaker = "joan", remember = "You put Simkin in the stocks." },
                { id = "forgive", label = "Forgive him, once, before witnesses",
                    effects = { { "regard", "simkin", 7 }, { "regard", "godric", -3 }, { "honour", 1 }, { "later", 90, 150, "winter" } },
                    say = "Simkin is so surprised he forgets to argue. 'I will not forget this,' he says, and for once he is not counting anything.",
                    remember = "You forgave him his thumb before the whole village." },
            },
        },

        -- ------------------------------------------------------------ layer 3: a hard winter
        winter = {
            title = "Flour in the loft",
            herald = "Snow on the road, and the meal-chests are low.",
            speaker = "simkin",
            await = { "season", "winter" }, awaitDays = 300,
            text = "Snow has closed the road to the town, and the cottagers' meal-chests are running low. Simkin has flour in his loft, as millers do, and a price in his head, as millers also do. He has come up to the manor to mention both.",
            variants = {
                { when = { "flag", "miller.stocks" },
                  text = "Snow has closed the road to the town, and the cottagers' meal-chests are running low. Simkin has flour in his loft and a long memory of the stocks. His price is the town's price, and then some. He says it to the window rather than to you." },
                { when = { "flag", "mill.cleared" },
                  add = "He has not forgotten that you weighed him and found him honest. He mentions it twice before he mentions money." },
                { when = { "flag", "miller.partner" },
                  add = "He calls you 'partner' now, which Godric finds hard to hear." },
            },
            quips = {
                warm = { "He has brought a loaf, as a sample. It is still warm." },
                cold = { "He keeps his hat on." },
            },
            silent = "leave",
            choices = {
                { id = "buy", label = "Buy his flour for the village ({s:20} silver)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 }, { "goods", 172, 15 }, { "regard", "simkin", 2 }, { "regard", "godric", 1 },
                        { "later", 280, 380, "sequel" } },
                    say = "The flour is baked into loaves and the loaves are shared out. Simkin counts the silver, and then, unexpectedly, adds a sack." },
                { id = "order", label = "Order him to sell at the old price",
                    chance = { p = 0.45,
                        mods = { { { "flag", "mill.toll_fixed" }, 0.2 }, { { "regard", "simkin", ">=", 5 }, 0.2 }, { { "flag", "miller.stocks" }, -0.2 } },
                        good = { effects = { { "goods", 172, 10 }, { "wealth", -5 }, { "regard", "simkin", -2 }, { "later", 280, 380, "sequel" } },
                            say = "Simkin sells at the old price, slowly, and complains at every sack. But he sells." },
                        bad = { effects = { { "goods", 172, 4 }, { "regard", "simkin", -4 }, { "regard", "godric", -1 }, { "later", 280, 380, "sequel" } },
                            say = "Simkin sells at the old price. He sells the bran. The flour, he says, has unaccountably gone to the town." } } },
                { id = "neighbour", label = "Ask him to give, as a neighbour",
                    when = { "regard", "simkin", ">=", 5 },
                    effects = { { "goods", 172, 12 }, { "regard", "simkin", 2 }, { "regard", "godric", 2 }, { "honour", 1 },
                        { "chronicle", "In a hard winter Simkin the miller gave flour to the village and asked nothing for it, though he asked to be written down." },
                        { "later", 280, 380, "sequel" } },
                    say = "'I will give it,' says Simkin, 'but I want it written down.' It is written down. He reads it twice and goes home looking taller." },
                { id = "leave", label = "Let the cottagers buy at his price",
                    effects = { { "wealth", -10 }, { "regard", "simkin", 3 }, { "regard", "godric", -3 }, { "later", 280, 380, "sequel" } },
                    say = "The cottagers buy at Simkin's price from the village purse. Godric records each sack, and the price, and a small drawing of a thumb." },
            },
        },

        -- ------------------------------------------------------------ layer 4: the miller's son and the reeve's daughter
        sequel = {
            title = "The miller's son and the reeve's daughter",
            herald = "Two fathers ask to see you, separately.",
            speaker = "godric",
            text = "Simkin's son Hob wishes to marry Godric's daughter Edith. Edith wishes it too. The fathers have come separately, each to ask you to forbid it. Godric says a miller's son will weigh his bride's dowry with his thumb. Simkin says a reeve's daughter will count every loaf. Both, you notice, have brought figures.",
            variants = {
                { when = { "flag", "mill.caught" },
                  add = "Godric, who proved Simkin a cheat before the whole village, would sooner see his daughter married to the mill-wheel." },
                { when = { "thread", "ghost", "begun" },
                  add = "Hob and Edith were, Godric admits stiffly, the ghost in the tithe barn." },
            },
            quips = {
                even = { "Edith waits outside. So does Hob, at a distance precisely judged by both fathers." },
            },
            silent = "forbid",
            choices = {
                { id = "bless", label = "Bless the match ({s:10} silver for the feast)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "simkin", 3 }, { "regard", "godric", 3 }, { "regard", "joan", 2 } },
                    say = "Both fathers bow, both say it will end badly, and both go off to argue about the dowry.",
                    go = "dowry" },
                { id = "forbid", label = "Not until the fathers make peace",
                    effects = { { "regard", "simkin", -2 }, { "regard", "godric", -2 }, { "later", 120, 200, "elopement" } },
                    say = "The fathers thank you, each in the belief that you have sided with him. Edith and Hob thank nobody." },
                { id = "mill", label = "Give Hob the mill, and an honest scale",
                    when = { "any", { "flag", "mill.caught" }, { "flag", "mill.toll_fixed" } },
                    effects = { { "wealth", 10 }, { "regard", "simkin", -3 }, { "regard", "godric", 4 },
                        { "chronicle", "Simkin the miller gave the mill to his son Hob, who keeps an honest scale and married the reeve's daughter." },
                        { "ends", "new_miller" } },
                    say = "Simkin retires to a stool by the mill door, from which he criticises the new miller's every sack. Hob weighs with the scale. The cottagers notice at once.",
                    speaker = "simkin" },
            },
        },

        dowry = {
            title = "The dowry, by weight",
            speaker = "simkin",
            text = "Simkin offers a dowry of six sacks of flour and a pig. Godric asks to count the flour. Simkin asks whether Godric means to count it or to weigh it, because a man may count six sacks and still be robbed, as Simkin knows better than anyone. There is a short silence, in which everyone looks at his thumb.",
            silent = "quiet",
            choices = {
                { id = "godric", label = "Let Godric count it",
                    chance = { p = 0.5,
                        mods = { { { "flag", "mill.caught" }, -0.2 }, { { "flag", "mill.cleared" }, 0.2 } },
                        good = { effects = { { "regard", "godric", 2 }, { "regard", "simkin", 2 }, { "ends", "wedding_even" } },
                            say = "Godric weighs every sack, twice, and finds them full. He is so taken aback he dances at the wedding.", speaker = "godric" },
                        bad = { effects = { { "regard", "godric", -1 }, { "regard", "simkin", -1 }, { "ends", "wedding_thumb" } },
                            say = "The sixth sack is a sack of bran with flour on top. Simkin calls it a family tradition. The wedding goes ahead, loudly.", speaker = "godric" } } },
                { id = "quiet", label = "Count it yourself, and say nothing",
                    effects = { { "regard", "simkin", 3 }, { "regard", "godric", -1 }, { "ends", "wedding_quiet" } },
                    say = "You count it yourself. Whatever you find, you keep to yourself. Simkin watches you do it, and is polite to you ever after." },
            },
        },

        elopement = {
            title = "A wedding without leave",
            herald = "The miller's son and the reeve's daughter are missing.",
            speaker = "godric",
            text = "Hob and Edith have run off to the next village and married at the church door there. Both fathers blame you, which is the first thing they have agreed on in years. The young couple are lodging with a cousin and send word that they are sorry, and married, in that order.",
            silent = "fathers",
            choices = {
                { id = "feast", label = "Welcome them home with a feast ({s:15} silver)",
                    needs = { "silver", ">=", 15 }, why = "You have not {s:15} silver to spare.",
                    effects = { { "silver", -15 }, { "regard", "godric", 2 }, { "regard", "simkin", 2 }, { "regard", "joan", 3 }, { "ends", "eloped_home" } },
                    say = "The feast is a great success. The fathers sit at opposite ends of the table and, by the third cask, at the same one." },
                { id = "fathers", label = "Let the fathers sort it out",
                    effects = { { "regard", "godric", -3 }, { "regard", "simkin", -3 }, { "ends", "eloped_feud" } },
                    say = "The fathers sort it out by not speaking to each other, which they do with great energy." },
                { id = "fine", label = "Fine them for marrying without leave",
                    effects = { { "silver", 10 }, { "influence", 1 }, { "regard", "joan", -2 }, { "ends", "eloped_fined" } },
                    say = "They pay the fine in flour, weighed by the bride. It is exact to the grain. Godric has never been prouder." },
            },
        },
    },
}
