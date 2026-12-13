-- A Bell for the Church: a long village tale for the Domesday tales (see research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 6 tools. Church: 34, 77, 120.
--
-- The shape (each line a scene; > an answer):
--   ask            Father Oswy wants a bell                     > pay for the metal / the village's pots / next year / the jackdaws will do
--   ask_again      (a year on) he has not forgotten             > pay / pots / no, again
--   pots           Wat collects old pots                        > the manor's cauldron / silver for weight / Wat keeps a tenth
--   casting        the bellfounder pours on the green           > a silver coin for a sweet note / just pour / Oswy blesses the pit
--   naming         the bell is hung                             > Wendreda / after your mother / the village names her
--   dawn           (months later) a complaint, or a storm       > ring her later / at dawn, as is proper / a pie for the neighbour / thank the ringer
--   cracked        the bell came out cracked                    > hang it anyway / make him recast it / sell it for the metal
--   recast         (two years on) the goose in the tower         > recast / keep the old voice / melt it into tools

return {
    id = "bell",
    title = "A Bell for the Church",
    kind = "village",
    summary = "Father Oswy wants a bell for the church tower, and the village has a great many old pots.",
    answerDays = 25,

    cast = {
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        roger = { name = "Roger the bellfounder", role = "a travelling bellfounder", regard = 0,
            temper = { warmth = 0.6, greed = 0.6, pride = 0.85 },
            about = "Has cast bells for three abbeys and a cathedral, he says. The cathedral's is the one that fell down." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 40 },
            { "any", { "building", 34, ">=", 1 }, { "building", 77, ">=", 1 }, { "building", 120, ">=", 1 } },
            { "not", { "season", "winter" } } },
        earliestDay = 150,
        weight = 10,
    },

    start = "ask",

    endings = {
        no_bell = "The church tower holds jackdaws and no bell. Father Oswy has stopped mentioning it, which is worse.",
        rung_late = "The bell rings at prime instead of dawn. The neighbours sleep, and Father Oswy says the hours are the hours, whatever the hounds think.",
        rung_dawn = "The bell rings at dawn, as is proper. The neighbouring hall has bought its hounds earmuffs, or says it means to.",
        pie = "The bell rings at dawn, and a pie goes to the neighbouring hall every Michaelmas, by way of apology. The pie is now the more famous of the two.",
        storm_bell = "The bell rang all night in the storm and brought the carters in off the road. Godric has been given the rope for life.",
        sold = "The cracked bell was sold for its metal. The tower is quiet, and so, for once, is Father Oswy.",
        cracked_beloved = "The bell is cracked and sounds like a goose being sat on. The village would not have it any other way.",
        melted = "The cracked bell was melted down and made into tools. Every hoe in the village now rings faintly when it strikes a stone.",
        founder_fled = "The bellfounder left by night with his furnace and your coin. The cracked bell hangs in the tower as a lesson in something.",
        lapsed = "The matter of the bell was let lie. The jackdaws are content.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the asking
        ask = {
            title = "A bell for the tower",
            herald = "Father Oswy has been looking at the church tower.",
            speaker = "oswy",
            text = "Father Oswy wants a bell. The church has a tower, of a kind, and nothing in it but jackdaws. 'A bell calls the faithful, marks the hours, and frightens off storms,' he says. 'Two of those I believe.' A bellfounder is on the road from the coast, and metal is dear.",
            quips = {
                warm = { "He has already measured the tower. Twice. With a rope he will not say where he got." },
                wary = { "He asks the way a man asks who expects to be refused, and has a sermon ready if he is." },
            },
            silent = "later",
            choices = {
                { id = "pay", label = "Pay for the metal yourself ({s:30} silver)",
                    needs = { "silver", ">=", 30 }, why = "You have not {s:30} silver to spare.",
                    effects = { { "silver", -30 }, { "regard", "oswy", 5 }, { "flag", "bell.good_metal" }, { "later", 20, 40, "casting" } },
                    say = "'Good metal,' says Father Oswy, 'makes a good note. Mostly.' He writes to the bellfounder that afternoon, before you can change your mind." },
                { id = "pots", label = "Let the village give its old pots", go = "pots",
                    say = "'Pots,' says Father Oswy, as a man says 'turnips'. But he does not say no." },
                { id = "later", label = "Next year, Father, when the harvest is in",
                    effects = { { "regard", "oswy", -3 }, { "later", 300, 400, "ask_again" } },
                    say = "'Next year,' says Father Oswy, in the voice he keeps for the Book of Lamentations." },
                { id = "no", label = "The jackdaws will do",
                    effects = { { "regard", "oswy", -4 }, { "ends", "no_bell" } },
                    say = "Father Oswy looks at the jackdaws for a long time. The jackdaws look back. Neither side gives way." },
            },
        },

        ask_again = {
            title = "The bell, again",
            herald = "Father Oswy has not forgotten the bell.",
            speaker = "oswy",
            text = "Father Oswy has not forgotten the bell. He has, in fact, mentioned it in every sermon this year, between the Gospel and the notices. The harvest is in. The bellfounder is on the road again. The jackdaws have raised a family in the tower, which Oswy takes personally.",
            silent = "pots",
            choices = {
                { id = "pay", label = "Pay for the metal ({s:30} silver)",
                    needs = { "silver", ">=", 30 }, why = "You have not {s:30} silver to spare.",
                    effects = { { "silver", -30 }, { "regard", "oswy", 6 }, { "flag", "bell.good_metal" }, { "later", 20, 40, "casting" } },
                    say = "'At last,' says Father Oswy, and then, because he is an honest man, 'thank you.'" },
                { id = "pots", label = "Let the village give its old pots", go = "pots" },
                { id = "no", label = "No bell. Not this year, not any year",
                    effects = { { "regard", "oswy", -6 }, { "ends", "no_bell" } },
                    say = "Father Oswy preaches the next Sunday on the walls of Jericho, which fell at the sound of a trumpet. Nobody misses the point.",
                    remember = "You refused the church its bell, twice." },
            },
        },

        pots = {
            title = "Old pots for a new bell",
            herald = "Wat is going from door to door collecting pots.",
            speaker = "wat",
            text = "Wat goes from door to door collecting old pots, cracked ladles, a warming-pan and one helmet nobody will explain. He keeps up a commentary on each: who burned what in it, and when, and why. By evening the heap on the green is the most talked-of thing in the village. It is still, Wat says, a little light.",
            quips = {
                even = { "Wat says he recognises half the pots. He mended them, and he would like it known he mended them well." },
            },
            silent = "cauldron",
            choices = {
                { id = "cauldron", label = "Add the manor's great cauldron",
                    effects = { { "regard", "oswy", 2 }, { "regard", "wat", 2 }, { "later", 20, 40, "casting" } },
                    say = "The cauldron goes on the heap. Your cook watches it go as a widow watches a funeral." },
                { id = "silver", label = "Make up the weight ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "oswy", 3 }, { "flag", "bell.good_metal" }, { "later", 20, 40, "casting" } },
                    say = "Good tin to sweeten the copper. Father Oswy says it is the best-spent silver in the parish, and looks at the alehouse as he says it." },
                { id = "tenth", label = "Let Wat keep a tenth for his trouble",
                    effects = { { "regard", "wat", 4 }, { "flag", "bell.thin_metal" }, { "later", 20, 40, "casting" } },
                    say = "Wat keeps a tenth, by his own reckoning, which is generous to Wat. The heap looks much the same. The bellfounder will know.",
                    remember = "You let him keep a tenth of the bell-metal." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the casting
        casting = {
            title = "Casting on the green",
            herald = "The bellfounder has dug a pit on the green.",
            speaker = "roger",
            text = "Roger the bellfounder has dug a pit on the green and built a furnace beside it that the children are told not to go near, and do. The metal glows. 'By custom,' he says, 'the lord throws in a silver coin, for a sweet note. I do not say it works. I say every bell I ever cast without one cracked.'",
            variants = {
                { when = { "flag", "bell.thin_metal" },
                  add = "He weighs the heap with his eye and says nothing about it, loudly." },
            },
            quips = {
                even = { "He has cast bells for three abbeys and a cathedral. He does not mention the cathedral again." },
            },
            silent = "pour",
            choices = {
                { id = "coin", label = "Throw in a silver coin ({s:5} silver)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "regard", "roger", 2 } },
                    chance = { p = 0.6,
                        mods = { { { "flag", "bell.good_metal" }, 0.2 }, { { "flag", "bell.thin_metal" }, -0.3 } },
                        good = { effects = { { "flag", "bell.hung" } },
                            say = "They raise the bell from the pit at dawn and strike it once. The note goes out over the fields and every head in the village turns.", go = "naming" },
                        bad = { effects = { { "flag", "bell.cracked" } },
                            say = "They raise the bell at dawn and strike it once. It makes the noise of a goose being sat upon.", go = "cracked" } } },
                { id = "pour", label = "Superstition. Pour the metal",
                    chance = { p = 0.5,
                        mods = { { { "flag", "bell.good_metal" }, 0.2 }, { { "flag", "bell.thin_metal" }, -0.3 } },
                        good = { effects = { { "flag", "bell.hung" }, { "flag", "bell.loud" } },
                            say = "The bell comes out whole, and loud. Very loud. When Roger strikes it, a cow two fields away sits down.", go = "naming" },
                        bad = { effects = { { "flag", "bell.cracked" } },
                            say = "The bell comes out of the pit with a crack from lip to shoulder. 'There,' says Roger. 'What did I tell you.'", go = "cracked" } } },
                { id = "bless", label = "Ask Father Oswy to bless the pit first",
                    when = { "regard", "oswy", ">=", 5 },
                    effects = { { "regard", "oswy", 2 } },
                    chance = { p = 0.65,
                        mods = { { { "flag", "bell.good_metal" }, 0.15 }, { { "flag", "bell.thin_metal" }, -0.3 } },
                        good = { effects = { { "flag", "bell.hung" } },
                            say = "Father Oswy blesses the pit, the furnace and, after some thought, the bellfounder. The bell rings true. Oswy takes no credit, visibly.", speaker = "oswy", go = "naming" },
                        bad = { effects = { { "flag", "bell.cracked" } },
                            say = "Father Oswy blesses the pit. The bell cracks anyway. 'Providence,' he says, 'is not a bellfounder.'", speaker = "oswy", go = "cracked" } } },
            },
        },

        -- ------------------------------------------------------------ layer 3: a bell in the tower
        naming = {
            title = "A name for the bell",
            herald = "The new bell is hung, and wants a name.",
            speaker = "oswy",
            text = "The bell hangs in the tower and rings true. The jackdaws have moved to the alehouse roof in protest. A bell must have a name, says Father Oswy, cut round its shoulder before it is blessed. Suggestions have been many. Godric's was 'Godric'.",
            variants = {
                { when = { "flag", "bell.loud" },
                  text = "The bell hangs in the tower and rings with a voice that can be heard in the next valley, and is. The jackdaws have left the parish. A bell must have a name, says Father Oswy, cut round its shoulder before it is blessed. Godric suggested 'Godric'." },
            },
            silent = "village",
            choices = {
                { id = "wendreda", label = "Name her Wendreda, for the saint's toe",
                    when = { "flag", "wendreda.relic" },
                    effects = { { "set", "bellname", "Wendreda" }, { "regard", "oswy", 1 }, { "regard", "wat", 2 },
                        { "chronicle", "A bell named Wendreda was hung in the church tower." }, { "later", 120, 240, "dawn" } },
                    say = "'Wendreda,' says Father Oswy. 'At least the bell is certainly hers.'" },
                { id = "mother", label = "Name her after your lady mother",
                    effects = { { "set", "bellname", "Great Maud" }, { "influence", 1 }, { "regard", "oswy", -1 },
                        { "chronicle", "A bell named Great Maud was hung in the church tower." }, { "later", 120, 240, "dawn" } },
                    say = "The bell is cut with your mother's name. The village calls her Great Maud, which your mother, when she hears of it, will not like at all." },
                { id = "village", label = "Let the village choose",
                    effects = { { "set", "bellname", "Old Clapper" }, { "regard", "wat", 2 }, { "regard", "godric", -1 },
                        { "chronicle", "A bell named Old Clapper was hung in the church tower, by the choice of the village." }, { "later", 120, 240, "dawn" } },
                    say = "The village chooses 'Old Clapper' by a show of hands. Godric's hand was the only one up for 'Godric'." },
            },
        },

        dawn = {
            title = "A bell at dawn",
            herald = "A letter about the bell, from the neighbouring hall.",
            speaker = "godric",
            text = "A letter has come from the neighbouring hall. {bellname} is rung at dawn, it says, and the neighbouring lord's hounds now howl at dawn too, and his lady would be glad to know whose idea this was. Godric, who rings her, would also be glad to know whose idea it was, as he has to get up for it.",
            variants = {
                { when = { "flag", "bell.loud" },
                  add = "The letter adds that the neighbouring lord's chaplain now rises for lauds without being told, which he considers an injury." },
                { when = { "calamity", "any", 60 },
                  add = "Yet when the storm came, Godric rang {bellname} all night, and every carter on the road followed the sound in to shelter." },
            },
            silent = "dawn_kept",
            choices = {
                { id = "prime", label = "Ring her later, at prime",
                    effects = { { "regard", "oswy", -2 }, { "regard", "godric", 3 }, { "ends", "rung_late" } },
                    say = "Godric is so grateful he rings her at prime with real feeling. Father Oswy says the hours are the hours, and looks at the neighbour's hall as he says it.",
                    speaker = "oswy" },
                { id = "dawn_kept", label = "Ring her at dawn, as is proper",
                    effects = { { "regard", "oswy", 3 }, { "regard", "godric", -2 }, { "influence", 1 }, { "ends", "rung_dawn" } },
                    say = "'As is proper,' says Father Oswy, with deep contentment. Godric sighs and goes to bed earlier.",
                    speaker = "oswy" },
                { id = "pie", label = "Keep ringing, and send the neighbour a pie",
                    effects = { { "wealth", -5 }, { "regard", "oswy", 1 }, { "ends", "pie" } },
                    say = "The pie goes. A letter of thanks comes back, praising the pie and not mentioning the bell, which is as near as a lord comes to giving way." },
                { id = "ringer", label = "Reward Godric for his night at the rope ({s:10} silver)",
                    when = { "calamity", "any", 60 },
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "godric", 6 }, { "regard", "oswy", 2 },
                        { "chronicle", "Godric the reeve rang the church bell all night in the storm and brought the carters in off the road." }, { "ends", "storm_bell" } },
                    say = "Godric takes the silver and the thanks, and then, to everyone's surprise, a bow. His arms will not be the same until Whitsun." },
            },
        },

        -- ------------------------------------------------------------ layer 3: a cracked bell
        cracked = {
            title = "A bell like a goose",
            herald = "The new bell has come out of the pit cracked.",
            speaker = "roger",
            text = "The bell came out of the pit with a crack from lip to shoulder. It rings, after a fashion: a sound like a goose being sat on. Roger the bellfounder blames the metal, the weather and the village's pots, in that order. Wat says nothing, which is so unusual that people notice.",
            quips = {
                even = { "Roger strikes it again, to be sure. A goose answers from the common." },
            },
            silent = "hang",
            choices = {
                { id = "hang", label = "Hang it anyway. It is still a bell",
                    effects = { { "regard", "oswy", -1 }, { "regard", "wat", 2 }, { "later", 500, 700, "recast" } },
                    say = "It goes up into the tower. On Sundays it calls the faithful, and the geese, and the faithful come laughing. Attendance has never been better.",
                    speaker = "oswy" },
                { id = "recast", label = "He must recast it at his own cost",
                    chance = { p = 0.4,
                        mods = { { { "regard", "roger", ">=", 2 }, 0.2 }, { { "flag", "bell.thin_metal" }, -0.2 } },
                        good = { effects = { { "flag", "bell.hung" }, { "unflag", "bell.cracked" }, { "regard", "roger", -2 } },
                            say = "Roger grumbles, breaks it up, and casts it again. This time it rings true. He leaves without saying goodbye, which he considers dignified.", go = "naming" },
                        bad = { effects = { { "regard", "roger", -6 }, { "regard", "oswy", -2 }, { "later", 500, 700, "recast" } },
                            say = "Roger agrees, takes his supper, and leaves by night with his furnace, his tools and your silver coin. The cracked bell stays." } } },
                { id = "sell", label = "Sell it for the metal",
                    effects = { { "silver", 15 }, { "regard", "oswy", -4 }, { "unflag", "bell.cracked" }, { "ends", "sold" } },
                    say = "The bell is broken up and sold by weight to a tinker from the town. Wat watches him take it away and refuses to say what he thinks.",
                    speaker = "wat" },
            },
        },

        recast = {
            title = "The goose in the tower",
            herald = "Father Oswy wishes to speak about the goose.",
            speaker = "oswy",
            text = "Father Oswy has put up with the goose in the tower for two years. A bellfounder is on the road again, a careful man by all accounts, with a recommendation from an abbot who still has his bell. Oswy would like it recast. The village, oddly, would not: the goose has become theirs.",
            silent = "keep",
            choices = {
                { id = "recast", label = "Recast it properly ({s:20} silver)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 }, { "flag", "bell.hung" }, { "unflag", "bell.cracked" }, { "regard", "oswy", 6 }, { "regard", "wat", -1 } },
                    say = "It comes out of the pit whole and true. Father Oswy listens to it for a long time with his eyes closed. Wat says he misses the goose.",
                    go = "naming" },
                { id = "keep", label = "Keep the old voice",
                    effects = { { "regard", "oswy", -2 }, { "regard", "wat", 3 },
                        { "chronicle", "The village kept its cracked bell, which sounds like a goose, out of affection." }, { "ends", "cracked_beloved" } },
                    say = "The goose stays. Father Oswy says that if God can hear the prayers of the village, He can hear the bell, and that is the best that can be said for either." },
                { id = "melt", label = "Melt it down for tools",
                    effects = { { "goods", 6, 8 }, { "regard", "oswy", -3 }, { "unflag", "bell.cracked" }, { "ends", "melted" } },
                    say = "The bell becomes hoes and a ploughshare. Every one of them rings faintly when it strikes a stone, in a tone that some say is a goose." },
            },
        },
    },
}
