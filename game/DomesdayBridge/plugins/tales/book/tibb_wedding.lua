-- Tibb's Wedding: a company tale, opened only by the Captain's Goat (goat.lua: the company came back as friends,
-- and Sergeant Tibb asked you to speak for him). Plain values only.
--
-- The shape:
--   suit        Tibb's speech, at attention              > speak to Joan / ask the bride first / do not meddle
--   alys        Alys, Joan's daughter, has her own view  > she should stay / let her follow the company
--   joan        Joan's three conditions                  > accept them all / bargain over the goat (a gamble) / the bride-ale from the manor
--   banns       a man with Tibb's name has a wife in Calais > the captain vouches (a gamble) / ask Wat his source / leave it to Oswy
--   wedding     the day, and the goat                    > a purse / the hall for the feast / dance
--   settled     (a year on, he stayed) Tibb as a villager > the village watch / the brewhouse / a season back with the company
--   road        (a year on, she went) the company returns with Alys > a cask for the camp / ask her home / a letter for Joan

return {
    id = "tibb_wedding",
    title = "Tibb's Wedding",
    kind = "company",
    summary = "Sergeant Tibb, who has never laughed at the goat, wishes to marry the alewife's daughter.",
    answerDays = 15,

    cast = {
        tibb = { name = "Sergeant Tibb", role = "a sergeant of {band}", regard = 0,
            temper = { warmth = 0.2, greed = 0.4, pride = 0.8 },
            about = "The only man in the company who has never laughed at the goat." },
        grice = { name = "{captain}", role = "captain of {band}", regard = 0,
            temper = { warmth = 0.75, greed = 0.4, pride = 0.6 },
            about = "A broad man with a broken nose and a soft spot for the goat that he does not trouble to hide." },
        joan = { name = "Joan the alewife", role = "the alewife", regard = 2,
            temper = { warmth = 0.6, greed = 0.55, pride = 0.5 },
            about = "Brews the best ale in the valley and says so. Knows everything said in her alehouse, and most of what is thought." },
        alys = { name = "Alys", role = "the alewife's daughter", regard = 0,
            temper = { warmth = 0.6, greed = 0.3, pride = 0.6 },
            about = "Can carry four jugs in each hand and a grudge in her head for a twelvemonth. Likes quiet men, having grown up in an alehouse." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
    },

    opens = { onlyWhenUnlocked = true, weight = 10 },

    start = "suit",

    endings = {
        no_meddling = "You would not speak for Sergeant Tibb. He went back to the company and never asked anyone anything again.",
        watchman = "Sergeant Tibb married the alewife's daughter and keeps the village watch. Nobody has laughed at him since, or at the goat.",
        brewer = "Tibb married the alewife's daughter and rolls casks for his mother-in-law, in silence, which suits them both.",
        season_away = "Tibb married Alys, went back to the company for one season, and came home with a scar and a goat's bell.",
        road = "Alys married Sergeant Tibb and went with the company. Joan has a letter from her every year, in somebody else's hand.",
        lapsed = "Sergeant Tibb's suit was never answered, and the company marched on with him.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the suit
        suit = {
            title = "A soldier's suit",
            herald = "Sergeant Tibb would like a word, at attention.",
            speaker = "tibb",
            text = "Sergeant Tibb stands before you at attention, scrubbed raw, and delivers a speech he has plainly learned by heart. He wishes to marry Alys, the alewife's daughter. He has twelve silver saved, two good boots and no bad habits worth the name. He asks you to speak for him to her mother. Then he stops, because the speech has run out.",
            quips = {
                even = { "He does not blink once in the whole speech. Wat, who has been listening at the door, says it is like being proposed to by a gatepost." },
                pleased = { "He has brought you a cheese, like his captain once did. It seems to be the company's custom." },
            },
            silent = { effects = { { "regard", "tibb", -2 } }, go = "joan",
                say = "You did not answer, so Tibb went to the alehouse and asked Joan himself. She has sent for you, as the lord, to explain what kind of man you let into her house." },
            choices = {
                { id = "speak", label = "Speak to Joan for him", go = "joan",
                    effects = { { "regard", "tibb", 3 } },
                    say = "Tibb salutes. It is not clear whom, or what. He marches off to wait outside the alehouse, where he stands for two hours." },
                { id = "ask_alys", label = "Ask the bride what she thinks first", go = "alys",
                    effects = { { "regard", "tibb", 1 } },
                    say = "Tibb considers this. 'That had not occurred to me,' he says, 'as a step.'" },
                { id = "no", label = "It is not your place to meddle",
                    effects = { { "regard", "tibb", -4 }, { "regard", "grice", -2 }, { "band", -1 }, { "ends", "no_meddling" } },
                    say = "'Understood,' says Tibb. He goes back to the company without another word. A note comes from {captain} that says only: 'He will not ask again. He never does.'",
                    remember = "You would not speak for me." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the bride
        alys = {
            title = "The bride's opinion",
            herald = "The alewife's daughter has something to say.",
            speaker = "alys",
            text = "Alys hears you out while carrying eight jugs. 'He is the only man who comes into this house and says nothing,' she says. 'I have had twenty years of men saying things.' She would have him. The question, she says, is whether he stays here, or she goes with the company. She has never seen the sea.",
            silent = "stay",
            choices = {
                { id = "stay", label = "Tell her the road is no life",
                    effects = { { "regard", "alys", -1 }, { "regard", "joan", 2 }, { "flag", "tibb_w.stay" } }, go = "joan",
                    say = "'Mother says the same,' says Alys. 'You may tell her you agree. It will please her, and it will not change anything.'" },
                { id = "go", label = "Tell her to go and see the sea",
                    effects = { { "regard", "alys", 4 }, { "regard", "joan", -3 }, { "flag", "tibb_w.road" } }, go = "joan",
                    say = "Alys puts down four of the jugs, which for her is a great show of feeling. 'Then I shall need you,' she says, 'when Mother hears.'",
                    remember = "You told me to go and see the sea." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the mother
        joan = {
            title = "The alewife's conditions",
            herald = "Joan the alewife has named her conditions.",
            speaker = "joan",
            text = "Joan receives you behind her counter, which is her throne. She has three conditions. Tibb is to give up soldiering. Tibb is to learn to roll a cask without dropping it on her foot. And that goat is never, ever, to set a hoof in her alehouse. 'He knows what he did,' she says. Nobody else does.",
            variants = {
                { when = { "flag", "tibb_w.road" },
                  text = "Joan receives you behind her counter, which is her throne, and has clearly been told about the sea. She has three conditions. Alys is to write every month. Tibb is to bring her home if she wants to come. And that goat is never, ever, to set a hoof in her alehouse. 'He knows what he did,' she says." },
            },
            quips = {
                warm = { "She pours you a cup without asking, which with Joan is a treaty." },
                wary = { "She does not pour you a cup. With Joan that is a declaration of war." },
            },
            silent = "accept",
            choices = {
                { id = "accept", label = "Accept all three on Tibb's behalf",
                    effects = { { "regard", "joan", 2 }, { "regard", "tibb", -1 } }, go = "banns",
                    say = "Tibb, when told, accepts all three without expression. Asked about the goat clause, he says the goat will understand. The goat does not." },
                { id = "goat_clause", label = "Bargain over the goat clause",
                    chance = { p = 0.4,
                        mods = { { { "regard", "joan", ">=", 5 }, 0.2 }, { { "flag", "goat.friends" }, 0.1 } },
                        good = { effects = { { "regard", "joan", 1 }, { "flag", "tibb_w.goat_allowed" } }, go = "banns",
                            say = "Joan agrees the goat may attend the wedding, outside, on a rope, 'and if he so much as looks at my thatch.' You shake on it. Her hand is like a cask hoop." },
                        bad = { effects = { { "regard", "joan", -2 } }, go = "banns",
                            say = "Joan adds a fourth condition: no further discussion of the goat. You withdraw in good order, as the soldiers say." } } },
                { id = "ale", label = "Offer the bride-ale from the manor ({s:10} ale)",
                    needs = { "goods", 28, ">=", 10 }, why = "There is not {s:10} ale in the manor's stores.",
                    effects = { { "goods", 28, -10 }, { "regard", "joan", 5 }, { "regard", "alys", 2 } }, go = "banns",
                    say = "Joan tastes it and says it is not as good as hers, but it will do for the cheaper guests. She drops the condition about the cask, which she says was only for show." },
            },
        },

        -- ------------------------------------------------------------ layer 3: the banns
        banns = {
            title = "An objection",
            herald = "Somebody has objected to the banns.",
            speaker = "oswy",
            text = "Father Oswy reads the banns for Tibb and Alys three Sundays running. On the third, Wat the tinker stands up at the back and says he has heard of a Sergeant Tibb with a wife in Calais. The church goes very quiet. Tibb goes very red. Father Oswy closes his book on one finger and looks at you.",
            quips = {
                even = { "'I would rather not marry a man twice,' says Father Oswy. 'It confuses the registers.'" },
            },
            silent = "oswy",
            choices = {
                { id = "captain", label = "Send to the captain to vouch for him",
                    chance = { p = 0.6,
                        mods = { { { "band", ">=", 10 }, 0.2 }, { { "regard", "grice", ">=", 5 }, 0.15 } },
                        good = { effects = { { "regard", "grice", 2 }, { "regard", "wat", -1 } }, go = "wedding", speaker = "grice",
                            say = "Up from the camp comes {captain} in his best coat, and swears the Calais Tibb is another man altogether, a much shorter one, who owes him money. The banns stand." },
                        bad = { effects = { { "regard", "tibb", 2 }, { "regard", "oswy", -1 } }, go = "wedding", speaker = "tibb",
                            say = "The captain cannot be found. Tibb stands up himself and swears on his sword, his boots and, after a moment, on the goat, that he has never been to Calais. Oswy accepts the first two." } } },
                { id = "wat", label = "Ask Wat where he heard it",
                    effects = { { "regard", "wat", -1 }, { "regard", "tibb", 2 } }, go = "wedding",
                    say = "Wat had it from Long Meg, who had it from a carter, who was talking about a cat called Tib that lives in Calais and has a great many wives. Wat apologises to the whole church, at length." },
                { id = "oswy", label = "Leave it to Father Oswy's judgement",
                    effects = { { "regard", "oswy", 2 } }, go = "wedding",
                    say = "Father Oswy questions Tibb in the vestry for an hour and comes out satisfied. 'He has never been anywhere,' he reports. 'He has merely marched through a great many places.'",
                    speaker = "oswy" },
            },
        },

        -- ------------------------------------------------------------ layer 4: the wedding
        wedding = {
            title = "The wedding",
            herald = "Sergeant Tibb is to be married on Sunday.",
            speaker = "joan",
            text = "The whole company comes up from the camp, scrubbed, and the whole village comes out to look at them. Alys carries her own garland. The Bishop, the company's goat, has been brought on a rope, and is looking at the garland. Joan has been brewing for a week. Somebody has to give the couple something, and everyone is looking at you.",
            variants = {
                { when = { "flag", "goat.eaten" },
                  text = "The whole company comes up from the camp, scrubbed, and the whole village comes out to look at them. Alys carries her own garland. The Archdeacon, the company's new goat, has been brought on a rope and is looking at it. Joan has been brewing for a week. Somebody has to give the couple something, and everyone is looking at you." },
                { when = { "flag", "tibb_w.goat_allowed" },
                  add = "Joan has kept her side of the goat bargain: the goat is outside, on a rope. She keeps her eye on the thatch." },
            },
            quips = {
                warm = { "Joan has put you at the top table, next to the captain and opposite the goat." },
            },
            silent = "dance",
            choices = {
                { id = "purse", label = "Give the couple a purse ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "band", 3 }, { "regard", "tibb", 4 }, { "regard", "alys", 2 }, { "flag", "tibb.married" },
                        { "chronicle", "Sergeant Tibb of the company married Alys, the alewife's daughter." },
                        { "later", 300, 400, "settled" } },
                    say = "Tibb takes the purse in both hands as if it might go off. The goat eats the garland during the vows. Tibb laughs, for the first time anyone can remember: at the goat. Alys laughs too." },
                { id = "hall", label = "Lend the hall for the feast ({s:10} wealth)",
                    needs = { "wealth", ">=", 10 }, why = "The village purse has not {s:10} to spare.",
                    effects = { { "wealth", -10 }, { "regard", "joan", 3 }, { "influence", 1 }, { "band", 2 }, { "flag", "tibb.married" },
                        { "chronicle", "Sergeant Tibb of the company married Alys, the alewife's daughter, and the hall was full till dawn." },
                        { "later", 300, 400, "settled" } },
                    say = "The feast fills the hall till dawn. The soldiers dance with the village wives, the village husbands dance with each other, and the goat dances with nobody but eats the rushes off the floor." },
                { id = "dance", label = "Simply come, and dance",
                    effects = { { "regard", "tibb", 1 }, { "regard", "alys", 1 }, { "flag", "tibb.married" }, { "later", 300, 400, "settled" } },
                    say = "You dance with the bride, badly, and with Joan, worse. The goat eats the garland during the vows, and Tibb laughs aloud for the first time anyone can remember." },
            },
        },

        -- ------------------------------------------------------------ layer 5: a year on
        settled = {
            title = "Tibb, a year on",
            herald = "Tibb the villager would like a word.",
            speaker = "tibb",
            text = "A year married, Tibb has learned to roll a cask, mostly, and to sit still in an alehouse without watching the door, nearly. He asks to see you. He would like to be useful, he says. He is not built for idleness, and Joan is not built for him under her feet.",
            variants = {
                { when = { "flag", "tibb_w.road" },
                  text = "A year ago Alys went off with the company, and Tibb with her. Now they have walked home by themselves. Alys has seen the sea and says it is overrated, 'all water and no ale'. Tibb asks to see you. He would like to be useful, he says, in a place where nobody marches anywhere." },
            },
            silent = "brewhouse",
            choices = {
                { id = "watch", label = "Make him captain of the village watch",
                    effects = { { "regard", "tibb", 4 }, { "influence", 1 }, { "ends", "watchman" } },
                    say = "The village watch has never stood straighter, or been more afraid. Tibb walks the lanes at night with a lantern and says nothing to anyone, which is very effective." },
                { id = "brewhouse", label = "Let him work in the brewhouse",
                    effects = { { "goods", 28, 10 }, { "regard", "joan", 2 }, { "ends", "brewer" } },
                    say = "He rolls casks for his mother-in-law, and she shouts at him, and he says nothing, and they are both perfectly content." },
                { id = "season", label = "Let him serve one more season with the company",
                    chance = { p = 0.7,
                        good = { effects = { { "band", 3 }, { "regard", "tibb", 2 }, { "ends", "season_away" } },
                            say = "He marches off in spring and is home by Martinmas, with a scar on his chin and the Bishop's old bell, which he hangs over the alehouse door. Joan pretends not to have worried." },
                        bad = { effects = { { "regard", "alys", -3 }, { "regard", "joan", -3 }, { "ends", "season_away" } },
                            say = "He comes home late, after Candlemas, with a scar, a limp and the goat's bell. Joan does not speak to you until Easter. Alys speaks to you a great deal." } } },
                { id = "road", label = "Wish them well on the road again",
                    when = { "flag", "tibb_w.road" },
                    effects = { { "regard", "alys", 3 }, { "regard", "joan", -2 }, { "band", 2 }, { "ends", "road" } },
                    say = "They stay a month and go back to the company by the summer road. Joan stands in the lane until they are out of sight, then goes in and shouts at a barrel." },
            },
        },
    },
}
