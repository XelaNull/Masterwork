-- The Tinker and the Pedlar: a village tale that only begins when another opens it (the Lammas fair).
-- Plain data; amounts for a village of 40, scaled. Wat and Long Meg sell the same news to the same people.
--
--   complaint        each says the other's wares are rubbish; you are to judge
--   alehouse         Joan reports: they argued till closing, then he walked her home the long way
--   stolen_customer  the miller's wife bought pins from the wrong one
--   proposal         Father Oswy has been asked to read the banns, and asked not to, in the same hour
--   banns            three Sundays, three objections, the third about a hat
--   wedding          Joan's ale, a stall by the well, or simply joy
--   road             a handcart at the gate: they would sooner marry on the road
--   year_on          a year later: whose cart is it?

return {
    id = "wat_meg",
    title = "The Tinker and the Pedlar",
    kind = "village",
    summary = "Wat the tinker and Long Meg the pedlar cannot stand each other, and cannot keep away from each other either.",
    answerDays = 20,

    cast = {
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        meg = { name = "Long Meg", role = "a pedlar of pins and ribbons", regard = 0,
            temper = { warmth = 0.65, greed = 0.6, pride = 0.4 },
            about = "A head taller than most men and quicker of tongue than any. Sells pins, ribbons and news, and undercuts Wat in all three." },
        joan = { name = "Joan the alewife", role = "the alewife", regard = 2,
            temper = { warmth = 0.6, greed = 0.55, pride = 0.5 },
            about = "Brews the best ale in the valley and says so. Knows everything said in her alehouse, and most of what is thought." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        simkin = { name = "Simkin the miller", role = "the miller", regard = 0,
            temper = { warmth = 0.45, greed = 0.8, pride = 0.65 },
            about = "Prosperous, floury, and very sure of his rights. His thumb is said to weigh more than the rest of him." },
    },

    opens = { onlyWhenUnlocked = true, weight = 10 },

    start = "complaint",

    endings = {
        married_happily = "Wat and Meg are married, and quarrel daily, happily, over a cart they own together.",
        carriers = "Wat and Meg carry the village's goods and news up and down the valley, and both arrive improved.",
        late_wedding = "Wat and Meg were put in the stocks together until they talked. They talked for a year, and then they married.",
        parted = "Wat and Meg went their separate ways, and sell the same pins to the same people, on alternate days.",
        on_the_road = "Wat and Meg took to the road together. News of them comes back now and then, always from both, never the same.",
        as_they_are = "Wat and Meg are as they are. Nobody quite knows what that is, least of all them.",
        lapsed = "Whatever was between Wat and Meg, nobody asked you to judge it.",
    },

    nodes = {
        complaint = {
            title = "Pins and pots",
            herald = "The tinker and the pedlar both want a word.",
            speaker = "meg",
            text = "Long Meg says Wat has told her customers that her pins bend. Wat says Meg has told his that his pots leak. Joan, asked, confirms that Wat's pots leak, but only when there is something in them. Each wants you to forbid the other to trade in the village. They have come together, which seems to have surprised them both.",
            quips = {
                even = { "Wat stands on a mounting block to be level with her. She moves to a higher step." },
            },
            silent = "joan",
            choices = {
                { id = "for_meg", label = "Rule for Meg: the pins are good",
                    effects = { { "regard", "meg", 3 }, { "regard", "wat", -3 }, { "later", 20, 40, "alehouse" } },
                    say = "Meg thanks you and gives you a pin, which bends. She says it is a different pin.",
                    remember = "You ruled for her pins." },
                { id = "for_wat", label = "Rule for Wat: the pots are sound",
                    effects = { { "regard", "wat", 3 }, { "regard", "meg", -3 }, { "later", 20, 40, "alehouse" } },
                    say = "Wat thanks you and offers to mend a pot of yours free. You have no broken pot. He makes one.", speaker = "wat",
                    remember = "You ruled for his pots." },
                { id = "joan", label = "Send them both to Joan's to settle it",
                    effects = { { "regard", "joan", 2 }, { "flag", "watmeg.joan" }, { "later", 5, 10, "alehouse" } },
                    say = "They go off to the alehouse side by side, still arguing, and in step." },
            },
        },

        alehouse = {
            title = "Neutral ground",
            herald = "Joan has news, and is enjoying it.",
            speaker = "joan",
            text = "Joan reports that the tinker and the pedlar argued in her alehouse until closing. Then he walked her to the crossroads. 'Arguing, my lord. All the way.' She thinks you might like to know that the crossroads is in the other direction from both their lodgings.",
            variants = {
                { when = { "flag", "watmeg.joan" }, add = "She charged them both for the bench, and for the argument, which kept other custom away." },
            },
            quips = {
                warm = { "Joan has not looked so pleased since the price of barley fell." },
            },
            silent = "course",
            choices = {
                { id = "course", label = "Let it take its course",
                    effects = { { "regard", "joan", 1 }, { "later", 40, 80, "stolen_customer" } },
                    say = "'Courses,' says Joan, 'are what I am best at watching.'" },
                { id = "discourage", label = "A tinker and a pedlar? They would starve.",
                    effects = { { "regard", "joan", -1 }, { "flag", "watmeg.discouraged" }, { "later", 40, 80, "stolen_customer" } },
                    say = "Joan says she will pass that on. She passes it on to both of them, separately, and watches what happens." },
                { id = "wager", label = "Wager Joan they wed by Michaelmas ({s:5} silver)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "flag", "watmeg.wager" }, { "regard", "joan", 2 }, { "later", 40, 80, "stolen_customer" } },
                    say = "Joan takes the wager and chalks it behind the bar, where she keeps the important debts." },
            },
        },

        stolen_customer = {
            title = "A stolen customer",
            herald = "Wat has a grievance about the miller's wife.",
            speaker = "wat",
            text = "Simkin's wife promised to buy her pins from Wat, and then bought them from Meg. Wat would like Meg's licence to trade in the village taken away. There is no such licence. He would like one made, so that it can be taken away.",
            variants = {
                { when = { "flag", "watmeg.discouraged" }, add = "Since you said they would starve each other, they have both been trying very hard to prove you right." },
                { when = { "flag", "watmeg.wager" }, add = "Joan has moved your wager to a more prominent part of the wall." },
            },
            silent = "rota",
            choices = {
                { id = "licence", label = "Make a pedlar's licence, for a fee",
                    effects = { { "wealth", 10 }, { "regard", "wat", -2 }, { "regard", "meg", -2 }, { "flag", "watmeg.licence" }, { "later", 30, 60, "proposal" } },
                    say = "Both buy a licence. Both are furious. Godric is delighted: it is the first licence he has ever issued, and he has made a stick for it." },
                { id = "rota", label = "Wat sells on Mondays, Meg on Thursdays",
                    effects = { { "regard", "godric", 2 }, { "later", 30, 60, "proposal" } },
                    say = "Godric draws up the rota. On Mondays Meg comes to watch Wat sell, and on Thursdays Wat comes to watch Meg." },
                { id = "chose", label = "Tell Wat the customer chose, not Meg",
                    effects = { { "regard", "wat", -2 }, { "regard", "meg", 2 }, { "regard", "simkin", -1 }, { "later", 30, 60, "proposal" } },
                    say = "Wat says he will win the miller's wife back with a better pin. He buys it from Meg." },
            },
        },

        proposal = {
            title = "Banns, or no banns",
            herald = "Father Oswy asks for guidance on a delicate matter.",
            speaker = "oswy",
            text = "Father Oswy says Wat has asked him to read the banns. Meg has asked him not to. They asked within the same hour, and were holding hands on both occasions. He would like guidance. He would also like to know when exactly he became the village's judge of courtship, as it was not in his vows.",
            quips = {
                even = { "He has the face of a man who has been shown two pins and asked which one bends." },
            },
            silent = "banns",
            choices = {
                { id = "banns", label = "Read the banns, and let anyone object",
                    go = "banns",
                    say = "'Anyone,' says Father Oswy, with the air of a man who already knows who." },
                { id = "wait", label = "Tell them to wait a season",
                    effects = { { "regard", "wat", -2 }, { "regard", "meg", -2 }, { "later", 90, 120, "road" } },
                    say = "They agree to wait a season, and spend it waiting very visibly, outside your hall." },
                { id = "road", label = "Let them go, and bless their road",
                    go = "road",
                    say = "Father Oswy looks relieved. 'The road,' he says, 'is a great keeper of secrets, and of tinkers.'" },
            },
        },

        banns = {
            title = "Three Sundays",
            herald = "There have been objections to the banns.",
            speaker = "oswy",
            text = "The banns are read three Sundays. On the first, nobody objects. On the second, Simkin objects: Meg owes him for a sack of flour. On the third, Meg objects, to Wat's hat. Father Oswy says the law has nothing to say about hats, but he would not care to be the man who told her so.",
            silent = "settle",
            choices = {
                { id = "flour", label = "Pay Meg's flour debt to Simkin ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "meg", 4 }, { "regard", "simkin", 1 } }, go = "wedding",
                    say = "Simkin withdraws his objection and adds that the flour was very good flour, which Meg disputes, happily.", speaker = "simkin" },
                { id = "hat", label = "Rule that the hat must go",
                    effects = { { "regard", "meg", 2 }, { "regard", "wat", -2 } }, go = "wedding",
                    say = "The hat goes. Wat says it was his father's. Meg says that explains a great deal." },
                { id = "settle", label = "Tell them to settle their own objections",
                    chance = { p = 0.6, mods = { { { "regard", "joan", ">=", 4 }, 0.15 } },
                        good = { go = "wedding",
                            say = "They settle it at Joan's: Wat keeps the hat, Meg keeps the debt, and Simkin keeps quiet, for once." },
                        bad = { effects = { { "flag", "watmeg.parted" } }, go = "year_on",
                            say = "They settle it by not speaking to each other at all. The banns hang in the porch, unread, and fade." } } },
            },
        },

        wedding = {
            title = "A wedding at the church door",
            herald = "The tinker and the pedlar are to be married.",
            speaker = "joan",
            text = "They are to be married at the church door, as is proper, though both have asked for it to be quick in case the other changes their mind. Joan has offered to brew for it, and wants to know who is paying. Wat has offered to mend the church's pots as a gift. The church has no pots.",
            variants = {
                { when = { "flag", "watmeg.wager" }, add = "Joan mentions, lightly, that this settles a certain wager, and not in your favour." },
            },
            silent = "joy",
            choices = {
                { id = "ale", label = "Pay for the wedding ale ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "joan", 2 }, { "regard", "wat", 3 }, { "regard", "meg", 3 }, { "flag", "watmeg.wed" },
                        { "chronicle", "Wat the tinker and Long Meg the pedlar were married at the church door." }, { "later", 300, 400, "year_on" } },
                    say = "The ale is Joan's best. The dancing goes on till dawn, the arguing till noon, and the marriage, by all accounts, for good." },
                { id = "stall", label = "Give them a stall by the well, rent free",
                    effects = { { "wealth", -5 }, { "regard", "wat", 4 }, { "regard", "meg", 4 }, { "flag", "watmeg.wed" }, { "flag", "watmeg.stall" },
                        { "chronicle", "Wat the tinker and Long Meg the pedlar were married, and given a stall by the well." }, { "later", 300, 400, "year_on" } },
                    say = "They take the stall by the well and argue at once about which side is whose. It has two sides. It is a good start." },
                { id = "joy", label = "Wish them joy, and leave the ale to them",
                    effects = { { "regard", "wat", -1 }, { "flag", "watmeg.wed" }, { "later", 300, 400, "year_on" } },
                    say = "They are married at the church door with Joan's second-best ale, paid for in pins." },
            },
        },

        road = {
            title = "A handcart at the gate",
            herald = "The tinker and the pedlar are at the gate, packed.",
            speaker = "meg",
            text = "Wat and Meg are at the gate with a handcart holding everything they own, which is mostly pins. 'If we stay another season,' says Meg, 'we'll have murdered each other, or worse, agreed.' They mean to be married at the next church they pass, and to keep going.",
            silent = "farewell",
            choices = {
                { id = "mule", label = "Give them a mule for the road ({s:8} silver)",
                    needs = { "silver", ">=", 8 }, why = "You have not {s:8} silver to spare.",
                    effects = { { "silver", -8 }, { "regard", "wat", 4 }, { "regard", "meg", 4 }, { "flag", "watmeg.wed" }, { "flag", "watmeg.road" },
                        { "later", 330, 400, "year_on" } },
                    say = "Father Oswy marries them at the gate before they can reach another church. The mule is the only witness who does not cry.",
                    remember = "You gave them a mule for the road." },
                { id = "stay", label = "Offer them a stall if they stay",
                    effects = { { "flag", "watmeg.stall" } }, go = "wedding",
                    say = "They look at the stall, at the road, and at each other. Meg unpacks the pins." },
                { id = "farewell", label = "Wish them well, and wave",
                    effects = { { "ends", "on_the_road" } },
                    say = "They go off down the valley road, arguing about which way it goes." },
            },
        },

        year_on = {
            title = "Whose cart is it?",
            herald = "The tinker and the pedlar want a ruling. Again.",
            speaker = "wat",
            text = "A year on. Wat and Meg have bought a cart between them, and cannot agree whose it is. Wat paid for the wheels. Meg paid for everything that is not wheels. They have come to you, as they did in the old days, and are holding hands.",
            variants = {
                { when = { "flag", "watmeg.parted" },
                  text = "A year on. Wat and Meg have not spoken since the banns, except through Joan, who charges by the word. Now Wat has bought a cart, and Meg says it is the one she was saving for. They have come to you, and are standing as far apart as the hall allows." },
                { when = { "flag", "watmeg.road" }, add = "They have come back from the road to settle it, with the mule, who seems to be on Meg's side." },
                { when = { "flag", "watmeg.stall" }, add = "The stall by the well has done well. They mean to carry its goods down the valley." },
            },
            silent = { effects = { { "ends", "as_they_are" } },
                say = "Nobody ruled. They are still disputing the cart, and still riding in it together, which Joan says is the answer." },
            choices = {
                { id = "both", label = "Rule the cart belongs to both of them",
                    when = { "not", { "flag", "watmeg.parted" } },
                    effects = { { "regard", "wat", 1 }, { "regard", "meg", 1 }, { "ends", "married_happily" } },
                    say = "They accept the judgement, and quarrel instead over who drives. Meg drives. Wat directs. They have never been happier." },
                { id = "carriers", label = "Make them the village's carriers",
                    effects = { { "wealth", 10 }, { "regard", "wat", 2 }, { "regard", "meg", 2 }, { "regard", "godric", 1 }, { "ends", "carriers" } },
                    say = "The cart goes up and down the valley with the village's goods. The news it brings back is twice as good, and half as true." },
                { id = "stocks", label = "Put them in the stocks together until they talk",
                    when = { "flag", "watmeg.parted" },
                    chance = { p = 0.5, mods = { { { "regard", "joan", ">=", 4 }, 0.1 } },
                        good = { effects = { { "flag", "watmeg.wed" }, { "regard", "oswy", 1 }, { "ends", "late_wedding" } },
                            say = "They talk. By evening Father Oswy is called to the stocks, and asked to be quick about it." },
                        bad = { effects = { { "regard", "wat", -2 }, { "regard", "meg", -2 }, { "ends", "parted" } },
                            say = "They escape from the stocks separately, in opposite directions, each with half the lock." } } },
            },
        },
    },
}
