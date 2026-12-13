-- The Thing in the Tithe Barn: a village tale for the Domesday tales (see research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 18 herbs.
--
-- The shape (each line a scene; > an answer):
--   lights         lights and moaning in the tithe barn        > Oswy blesses it / a vigil / Old Agnes smokes it out / leave it be
--   blessing       the moaning moves to the hayloft            > find out who / pretend to believe in ghosts / a notice
--   couple         the ghost is two people                     > tell Godric / keep their secret / tell both fathers at Joan's
--   vigil          the lord sits up in the barn                > go towards the noise / shout / send Godric first
--   smoke          Agnes's smoke brings out an owl and a sack  > what is in the sack / pay Agnes, no questions / make it a custom
--   worse          (weeks later, if left) it has spread        > bless / vigil / smoke / a passing pardoner
--   candlemas      (a year on) lights in the barn again         > every barn deserves a ghost / look, with Godric / a penny to see it

return {
    id = "ghost",
    title = "The Thing in the Tithe Barn",
    kind = "village",
    summary = "There are lights in the tithe barn at night, and a moaning, and the reeve will not go in.",
    answerDays = 15,

    cast = {
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        agnes = { name = "Old Agnes", role = "the herbwife", regard = 0,
            temper = { warmth = 0.4, greed = 0.3, pride = 0.7 },
            about = "Older than the church, by her own account. Knows a remedy for everything except other people." },
        simkin = { name = "Simkin the miller", role = "the miller", regard = 0,
            temper = { warmth = 0.45, greed = 0.8, pride = 0.65 },
            about = "Prosperous, floury, and very sure of his rights. His thumb is said to weigh more than the rest of him." },
        joan = { name = "Joan the alewife", role = "the alewife", regard = 2,
            temper = { warmth = 0.6, greed = 0.55, pride = 0.5 },
            about = "Brews the best ale in the valley and says so. Knows everything said in her alehouse, and most of what is thought." },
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
            { "any", { "season", "autumn" }, { "season", "winter" } } },
        earliestDay = 120,
        weight = 10,
    },

    start = "lights",

    endings = {
        haunted = "Nobody did anything about the tithe barn, and it has been haunted ever since, to the profit of Joan, who tells the story for the price of a cup.",
        gilbert_ghost = "Gilbert the pardoner sold the village a pardon against the ghost. The noise stopped the day he left. So did two hams.",
        kept_ghost = "The tithe barn keeps its ghost. Every barn, the village says, deserves one, and theirs has manners.",
        owls = "The ghost of the tithe barn was owls, a whole family of them. The village is fond of them now, and the rats are not.",
        wat_in_barn = "The ghost of the tithe barn, the second time, was Wat the tinker, who had been sleeping there to save the price of a bed at Joan's.",
        show_barn = "The haunted tithe barn is shown to visitors for a penny. Father Oswy does not approve, and has been seen there twice.",
        lapsed = "The lights in the tithe barn went out by themselves in time, and nobody asked why.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the lights
        lights = {
            title = "Lights in the tithe barn",
            herald = "The reeve has seen something in the tithe barn.",
            speaker = "godric",
            text = "Godric reports lights in the tithe barn at night, and a moaning, and a smell he will not describe. He went to look. He went quickly, he says, and came back more quickly. He would like it noted that he is not afraid. He is merely leaving the barn's accounts until spring.",
            quips = {
                even = { "He has a sprig of rowan in his hat. He says it is for the colour." },
                warm = { "He apologises for troubling you with ghosts. He would not, he says, if it were a small ghost." },
            },
            silent = "ignore",
            choices = {
                { id = "bless", label = "Ask Father Oswy to bless the barn", go = "blessing",
                    say = "Father Oswy takes his stole and his holy water and an expression of great patience." },
                { id = "vigil", label = "Sit up in the barn yourself", go = "vigil",
                    effects = { { "regard", "godric", 2 } },
                    say = "Godric insists on coming too. He brings a cudgel, a lantern and a psalter, and is not sure which he will need." },
                { id = "agnes", label = "Send Old Agnes to smoke it out", go = "smoke",
                    say = "Old Agnes says she has smoked out worse than ghosts. She does not say what. She takes a very large bundle." },
                { id = "ignore", label = "Barns creak. Leave it be",
                    effects = { { "regard", "godric", -2 }, { "later", 20, 40, "worse" } },
                    say = "Godric bows, and goes away to sleep with every candle he owns lit.",
                    remember = "You told him barns creak." },
            },
        },

        -- ------------------------------------------------------------ layer 2: three ways in
        blessing = {
            title = "The ghost is not for blessing",
            herald = "Father Oswy has blessed the barn, with results.",
            speaker = "oswy",
            text = "Father Oswy blesses the barn at length, with holy water and a candle. The moaning stops. Then it starts again, louder, from the hayloft. Oswy considers the hayloft for some time. 'That,' he says at last, 'is not a soul in torment. That is two souls, and they are not in torment at all.'",
            silent = "pretend",
            choices = {
                { id = "who", label = "Find out who, quietly", go = "couple",
                    say = "Father Oswy coughs loudly at the foot of the ladder. Two figures come down it with straw in their hair and great dignity." },
                { id = "pretend", label = "Agree it is a ghost, and leave them be",
                    effects = { { "flag", "ghost.courting" }, { "regard", "oswy", -1 }, { "later", 300, 400, "candlemas" } },
                    say = "'A ghost,' says Father Oswy, slowly. 'Yes. A very restless one. I shall pray for it, and for its mother.'" },
                { id = "notice", label = "Have Godric post a notice: no courting in barns",
                    effects = { { "flag", "ghost.laid" }, { "regard", "godric", 3 }, { "later", 300, 400, "candlemas" } },
                    say = "Godric writes the notice with great care and nails it to the barn door. The ghost is not heard again. Two people are seen walking out by the mill instead.",
                    speaker = "godric" },
            },
        },

        couple = {
            title = "The ghost, in two parts",
            herald = "The ghost has been found, and it is two people.",
            speaker = "oswy",
            text = "The ghost of the tithe barn is Hob, the miller's son, and Edith, the reeve's daughter. They stand in the churchyard picking straw off each other and look as ghosts look who have been caught. Godric, who has been afraid of this barn for a month, does not yet know his daughter has been haunting it.",
            variants = {
                { when = { "flag", "mill.caught" },
                  add = "Since Godric proved Simkin a cheat, the two fathers do not speak. The children have found other ways of speaking." },
            },
            silent = "secret",
            choices = {
                { id = "tell", label = "Tell Godric, gently",
                    effects = { { "flag", "ghost.laid" }, { "regard", "godric", -1 }, { "later", 300, 400, "candlemas" } },
                    say = "Godric hears it out, says 'the miller's son' three times in three different voices, and goes to sit in the barn by himself.",
                    speaker = "godric" },
                { id = "secret", label = "Keep their secret, for now",
                    effects = { { "flag", "ghost.courting" }, { "flag", "ghost.laid" }, { "regard", "oswy", 1 }, { "later", 300, 400, "candlemas" } },
                    say = "'For now,' says Father Oswy. 'Secrets in a village are like mice in a granary. They do not stay where you put them.'",
                    remember = "You kept the secret of the barn with him." },
                { id = "fathers", label = "Tell both fathers at once, at Joan's",
                    effects = { { "flag", "ghost.laid" }, { "regard", "joan", 4 }, { "regard", "godric", -2 }, { "regard", "simkin", -2 },
                        { "chronicle", "The ghost of the tithe barn was found to be the miller's son and the reeve's daughter, and both fathers were told at once, in the alehouse." },
                        { "later", 300, 400, "candlemas" } },
                    say = "Joan says it is the best night her alehouse has had since Lammas. Both fathers leave by different doors and meet outside.",
                    speaker = "joan" },
            },
        },

        vigil = {
            title = "A vigil in the barn",
            herald = "Midnight in the tithe barn.",
            speaker = "godric",
            text = "You sit up in the barn with a lantern, a cudgel and Godric, who has brought a second cudgel and a psalter and holds them both upside down. At midnight, something in the rafters moans. Godric's lantern begins to shake, which makes the shadows dance, which makes Godric shake. Something rustles.",
            silent = "shout",
            choices = {
                { id = "towards", label = "Go towards the noise",
                    chance = { p = 0.55,
                        good = { effects = { { "flag", "ghost.laid" }, { "regard", "godric", 3 }, { "influence", 1 }, { "later", 300, 400, "candlemas" } },
                            say = "In the rafters sits a barn owl, in a fury at being disturbed. It moans at you. Godric laughs until he has to sit down, and tells everyone you were very brave." },
                        bad = { effects = { { "regard", "godric", -2 }, { "later", 20, 40, "worse" } },
                            say = "The lantern goes out. Something moans, then laughs, then leaves by the back. In the morning Godric says he heard you scream. You did not scream. You were startled, aloud." } } },
                { id = "shout", label = "Shout that the lord is here, armed",
                    effects = { { "flag", "ghost.laid" }, { "regard", "joan", -1 }, { "later", 300, 400, "candlemas" } },
                    say = "Two figures leave by the back door at speed. One of them, Godric swears, was wearing his daughter's shawl. He says it again in the morning, more quietly." },
                { id = "godric", label = "Send Godric towards it first",
                    effects = { { "flag", "ghost.laid" }, { "regard", "godric", -4 }, { "later", 300, 400, "candlemas" } },
                    say = "Godric goes, with both cudgels and a short prayer, and finds an owl. The owl finds him first. He has three new scratches and no forgiveness.",
                    remember = "You sent him first into the dark." },
            },
        },

        smoke = {
            title = "Agnes's smoke",
            herald = "Old Agnes has smoked out the tithe barn.",
            speaker = "agnes",
            text = "Old Agnes fills the barn with a smoke of rue, wormwood and something she calls 'my own mixture'. Out come, in order: an owl, two rats, the alehouse cat, and Simkin the miller's lad with a sack on his back. The owl looks the most offended. The miller's lad looks the most surprised.",
            variants = {
                { when = { "flag", "mill.caught" },
                  add = "The village remembers the miller's scales. The village looks at the sack." },
            },
            silent = "sack",
            choices = {
                { id = "sack", label = "Ask what is in the sack",
                    effects = { { "flag", "ghost.laid" }, { "wealth", 10 }, { "regard", "simkin", -5 }, { "regard", "agnes", 2 },
                        { "later", 300, 400, "candlemas" } },
                    say = "Flour. Toll flour, the lad says, kept in the tithe barn where nobody goes, because it is haunted. It was haunted, he adds, by him. The flour goes to the village purse.",
                    speaker = "simkin" },
                { id = "pay", label = "Pay Agnes, and ask no questions ({s:5} silver)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "flag", "ghost.laid" }, { "regard", "agnes", 4 }, { "regard", "simkin", 3 },
                        { "later", 300, 400, "candlemas" } },
                    say = "Agnes takes the silver. Simkin, who was not there, sends you a loaf the next morning, which is how you know he was." },
                { id = "custom", label = "Make Agnes's smoke a yearly custom",
                    needs = { "goods", 18, ">=", 5 }, why = "There are not {s:5} herbs in the stores for her smoke.",
                    effects = { { "goods", 18, -5 }, { "flag", "ghost.laid" }, { "flag", "ghost.smoke_custom" }, { "regard", "agnes", 5 }, { "regard", "oswy", -2 },
                        { "later", 300, 400, "candlemas" } },
                    say = "Agnes agrees to smoke the barn every autumn. 'It keeps the moth out,' she says, 'and the miller.' Father Oswy says it is pagan, and stands upwind." },
            },
        },

        worse = {
            title = "The ghost spreads",
            herald = "The moaning has spread to the cart-shed.",
            speaker = "godric",
            text = "The moaning has spread to the cart-shed. Godric now sleeps at the alehouse, where Joan charges him for it. Two carters will not unload after dark. And by chance a pardoner has arrived, Gilbert by name, who sells pardons against all manner of things and has, he says, a very good one against ghosts.",
            silent = { effects = { { "regard", "godric", -3 }, { "ends", "haunted" } },
                say = "Nobody did anything. The barn stayed haunted, and Joan tells the story for the price of a cup." },
            choices = {
                { id = "bless", label = "Ask Father Oswy to bless the barn after all", go = "blessing" },
                { id = "vigil", label = "Sit up in the barn yourself", go = "vigil" },
                { id = "agnes", label = "Send for Old Agnes and her smoke", go = "smoke" },
                { id = "gilbert", label = "Buy Gilbert's pardon against ghosts ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "gilbert", 3 }, { "regard", "oswy", -3 }, { "ends", "gilbert_ghost" } },
                    say = "Gilbert reads the pardon aloud in the barn, in a Latin of his own. The noise stops the day he leaves. So do two hams.",
                    speaker = "gilbert" },
            },
        },

        -- ------------------------------------------------------------ layer 3: a year on
        candlemas = {
            title = "Candlemas in the barn",
            herald = "Lights in the tithe barn again, at Candlemas.",
            speaker = "godric",
            text = "A year on, at Candlemas, Godric reports lights in the tithe barn again. He reports it calmly. He has a blessed candle of his own this time, and a hat with a brim against owls. He only asks whether my lord wants it looked into, or would rather the barn kept its ghost.",
            variants = {
                { when = { "flag", "ghost.courting" },
                  add = "He adds, with heavy meaning, that the miller's son has been seen near it, and his own daughter has taken up walking at night for her health." },
                { when = { "flag", "ghost.smoke_custom" },
                  add = "Old Agnes is already on her way with her bundle, unasked." },
            },
            silent = "keep",
            choices = {
                { id = "keep", label = "Leave it. Every barn deserves one ghost",
                    effects = { { "wealth", 5 }, { "regard", "joan", 2 }, { "flag", "ghost.laid" }, { "ends", "kept_ghost" } },
                    say = "Godric nods slowly. He has, he admits, grown used to it. Joan says the ghost is worth a cask a week to her." },
                { id = "look", label = "Go and look, with Godric this time",
                    chance = { p = 0.5,
                        good = { effects = { { "flag", "ghost.laid" }, { "regard", "godric", 3 }, { "ends", "owls" } },
                            say = "Owls: the old one and four young, all moaning. Godric holds up his lantern and looks at them for a long time. 'Well,' he says. 'Well.'" },
                        bad = { effects = { { "flag", "ghost.laid" }, { "regard", "wat", -2 }, { "regard", "godric", 1 }, { "ends", "wat_in_barn" } },
                            say = "It is Wat the tinker, asleep in the hay, who moans in his sleep and has been saving the price of a bed at Joan's. He is very sorry and asks you not to tell her.", speaker = "wat" } } },
                { id = "show", label = "Charge the curious a penny to see it",
                    effects = { { "wealth", 10 }, { "regard", "oswy", -3 }, { "regard", "joan", 1 }, { "ends", "show_barn" } },
                    say = "A penny a look. The ghost, whatever it is, does not appear for paying customers. They come anyway. Father Oswy is appalled, and is seen there twice.",
                    speaker = "oswy" },
            },
        },
    },
}
