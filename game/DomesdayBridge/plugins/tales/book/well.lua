-- The Sweet Well: a village tale for the Domesday tales (see research\quest_system_design.md).
-- Plain values only. Amounts are for a village of 40 and are scaled. Goods: 28 ale. Wells: 21, 114.
--
-- The shape (each line a scene; > an answer):
--   taste          the well tastes of old nails                 > clean it out / hear the pardoner / it will clear
--   cattle         (weeks later, if left) the cattle go to the mill pond  > clean it / hear Gilbert / pay Simkin for the pond
--   miracle        Gilbert declares it holy                      > Oswy blesses it / Gilbert's flasks / let Agnes look first
--   badger         Agnes goes down on a rope                     > clean it and drink / holy after all / ask Wat about his pots
--   pilgrims       (weeks later) a queue at the well             > a penny a bucket / water free, ale at a price / send them on
--   found          (months later) the badger is found            > leave him be / stop the crack / say nothing to the pilgrims
--   bottles        (half a year on) Gilbert's flasks in the next valley  > a share / Oswy preaches / laugh

return {
    id = "well",
    title = "The Sweet Well",
    kind = "village",
    summary = "The village well has begun to taste of old nails, and a pardoner has noticed.",
    answerDays = 20,

    cast = {
        agnes = { name = "Old Agnes", role = "the herbwife", regard = 0,
            temper = { warmth = 0.4, greed = 0.3, pride = 0.7 },
            about = "Older than the church, by her own account. Knows a remedy for everything except other people." },
        gilbert = { name = "Gilbert the pardoner", role = "a travelling pardoner", regard = 0,
            temper = { warmth = 0.3, greed = 0.9, pride = 0.7 },
            about = "Anselm without the charm." },
        oswy = { name = "Father Oswy", role = "the parish priest", regard = 5,
            temper = { warmth = 0.35, greed = 0.15, pride = 0.6 },
            about = "Dry as a sermon in Lent. Suspicious of relics, friars, and enthusiasm in general." },
        godric = { name = "Godric the reeve", role = "the reeve", regard = 3,
            temper = { warmth = 0.55, greed = 0.25, pride = 0.5 },
            about = "Keeps the village's accounts on notched sticks and its worries in his head. Expects the worst, and is put out when it does not come." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        joan = { name = "Joan the alewife", role = "the alewife", regard = 2,
            temper = { warmth = 0.6, greed = 0.55, pride = 0.5 },
            about = "Brews the best ale in the valley and says so. Knows everything said in her alehouse, and most of what is thought." },
        simkin = { name = "Simkin the miller", role = "the miller", regard = 0,
            temper = { warmth = 0.45, greed = 0.8, pride = 0.65 },
            about = "Prosperous, floury, and very sure of his rights. His thumb is said to weigh more than the rest of him." },
    },

    opens = {
        when = { "all",
            { "people", ">=", 25 },
            { "not", { "season", "winter" } },
            { "any", { "building", 21, ">=", 1 }, { "building", 114, ">=", 1 }, { "people", ">=", 50 } } },
        earliestDay = 120,
        weight = 10,
    },

    start = "taste",

    endings = {
        badger_stays = "The well is sweet again, and the badger who drank from it through a crack in the stones still lives beside it, by right of prior claim.",
        badger_evicted = "The crack in the well was stopped and the badger moved to the churchyard, where Father Oswy has views about him.",
        share = "Gilbert the pardoner sells flasks of your well water in the next valley, and sends you a share, which is more honest than anyone expected.",
        no_share = "Gilbert the pardoner sells flasks of your well water in the next valley and sends you nothing but his blessing, which is worth about that.",
        preached = "Father Oswy preached Gilbert's flasks out of the next valley. Gilbert has moved on to selling the air of the Holy Land.",
        laughed = "Gilbert sells flasks from your village's 'holy well' wherever he goes. The village is famous for a badger, and does not mind.",
        lapsed = "The well cleared by itself in time, and nobody asked why.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the taste
        taste = {
            title = "Water like old nails",
            herald = "The well has begun to taste strange.",
            speaker = "agnes",
            text = "The water of the village well has begun to taste of old nails. The cattle refuse it and give everyone a look. Old Agnes says there is something dead down there, and offers to say what. A pardoner, Gilbert, who stopped to drink at it, has gone very quiet and thoughtful, which in a pardoner is a bad sign.",
            quips = {
                even = { "Agnes has brought a cup of it to show you. She does not offer to share it." },
                cold = { "Agnes says she told you about this well three years ago. She did not, but she might have." },
            },
            silent = "wait",
            choices = {
                { id = "clean", label = "Have the well cleaned out, properly",
                    effects = { { "wealth", -5 }, { "regard", "agnes", 2 } },
                    say = "Agnes volunteers to go down on the rope. Nobody else does. She does not seem surprised.", go = "badger" },
                { id = "gilbert", label = "Hear what the pardoner has to say", go = "miracle",
                    say = "Gilbert clears his throat in a way that suggests a long speech, and a price at the end of it." },
                { id = "wait", label = "It will clear by itself",
                    effects = { { "regard", "godric", -1 }, { "later", 15, 30, "cattle" } },
                    say = "Agnes says that is what they said about the last well, and the one before. She does not say what happened to them." },
            },
        },

        cattle = {
            title = "The cattle go to the mill pond",
            herald = "The miller has sent a bill for water.",
            speaker = "simkin",
            text = "The well has not cleared. The cattle have taken to drinking at the mill pond, which Simkin the miller considers his, and he has sent a bill. It is a very exact bill: so many cows, so many mouthfuls. Meanwhile Gilbert the pardoner is still in the village, sitting by the well with his eyes closed.",
            silent = { effects = { { "flag", "well.holy" }, { "regard", "oswy", -2 } },
                say = "With nobody to stop him, Gilbert stands on the well-head and declares the water holy.", go = "miracle" },
            choices = {
                { id = "clean", label = "Clean the well out after all",
                    effects = { { "wealth", -5 }, { "regard", "agnes", 1 } }, go = "badger",
                    say = "Agnes has been waiting by the well with the rope for a fortnight. She says so." },
                { id = "gilbert", label = "Hear what Gilbert has to say", go = "miracle" },
                { id = "simkin", label = "Pay Simkin for the pond water ({s:5} silver)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "regard", "simkin", 3 }, { "later", 40, 80, "found" } },
                    say = "Simkin takes the silver and says he will throw in the frogs for nothing. Gilbert, finding no one to listen, moves on, thoughtfully." },
            },
        },

        miracle = {
            title = "A holy spring",
            herald = "A pardoner says your well is holy.",
            speaker = "gilbert",
            text = "Gilbert has tasted the water three times and pronounced it holy. Iron, he says, is the taste of sanctity: the nails of the Cross. He would like to sell it in little flasks to pilgrims, takings to be split. Old Agnes, at his elbow, says again that there is a badger in it.",
            variants = {
                { when = { "flag", "wendreda.relic" },
                  add = "He suggests calling it Saint Wendreda's Well, since the saint is in business here already." },
                { when = { "flag", "anselm.herbalist" },
                  add = "Brother Anselm, your herbalist, tastes it and says nothing, which from Anselm is a great deal." },
            },
            quips = {
                even = { "He has already drawn a little picture of a saint on a flask. It looks rather like a badger." },
            },
            silent = "bless",
            choices = {
                { id = "bless", label = "Have Father Oswy bless it; let pilgrims come",
                    effects = { { "flag", "well.holy" }, { "regard", "oswy", -2 }, { "regard", "gilbert", 1 }, { "later", 20, 40, "pilgrims" } },
                    say = "Father Oswy blesses the well. He says a blessing never hurt water, and that he will say nothing about the nails. He says it twice.",
                    speaker = "oswy" },
                { id = "flasks", label = "Let Gilbert sell flasks, half to the manor",
                    effects = { { "flag", "well.holy" }, { "flag", "well.flasks" }, { "silver", 10 }, { "regard", "gilbert", 4 }, { "regard", "oswy", -4 }, { "honour", -1 },
                        { "later", 20, 40, "pilgrims" } },
                    say = "Gilbert pays you the first half in advance, which should have warned you. By evening there are flasks on a trestle and a notice nobody can read.",
                    remember = "You went halves with him on the holy water." },
                { id = "agnes", label = "Let Agnes look for her badger first", go = "badger",
                    effects = { { "regard", "agnes", 3 }, { "regard", "gilbert", -2 } },
                    say = "'A badger,' says Gilbert, 'is not a theological argument.' Agnes says it is if you have to drink it." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the bottom of the well
        badger = {
            title = "The bottom of the well",
            herald = "Old Agnes has been down the well.",
            speaker = "agnes",
            text = "Agnes is lowered into the well on a rope, issuing orders the whole way. She comes up with a bucket of black mud, a rusty sword-hilt, a horseshoe, three pots Wat sold the village years ago, and no badger. She looks personally offended. The water, at least, is clearer.",
            variants = {
                { when = { "flag", "well.holy" },
                  add = "The pilgrims who have already come watch the sword-hilt come up in silence, and then begin to whisper." },
            },
            silent = "clean",
            choices = {
                { id = "clean", label = "Clean it, cover it, and drink",
                    effects = { { "flag", "well.cleaned" }, { "regard", "agnes", 2 }, { "later", 60, 120, "found" } },
                    say = "The well is cleaned and covered. The water tastes of water. The cattle come back, sulking." },
                { id = "holy", label = "The sword-hilt is a sign. Holy after all",
                    effects = { { "flag", "well.holy" }, { "regard", "agnes", -3 }, { "regard", "gilbert", 2 }, { "later", 20, 40, "pilgrims" } },
                    say = "A knight's sword in a holy well: the story tells itself, and Gilbert tells it better. Agnes goes home and refuses to be lowered into anything again." },
                { id = "wat", label = "Ask Wat about his pots",
                    effects = { { "flag", "well.cleaned" }, { "regard", "wat", -2 }, { "regard", "agnes", 2 }, { "later", 60, 120, "found" } },
                    say = "Wat looks at his three pots for a long time and says the iron must have come out of them, which proves they were good pots, being so generous.",
                    speaker = "wat" },
            },
        },

        pilgrims = {
            title = "A queue at the well",
            herald = "There are pilgrims queueing at the well.",
            speaker = "joan",
            text = "A queue of pilgrims stretches from the well to the alehouse, which Joan says is the right way round. They drink the water, say it tastes very holy, and ask for something to take the taste away. The cottagers cannot get near their own well to fill a bucket.",
            quips = {
                pleased = { "Joan has put a bench out. And a second bench. And a man to carry the casks." },
            },
            silent = "free",
            choices = {
                { id = "penny", label = "Charge a penny a bucket",
                    effects = { { "wealth", 15 }, { "regard", "oswy", -3 }, { "regard", "godric", 1 }, { "later", 60, 120, "found" } },
                    say = "A penny a bucket. Godric keeps the tally and is happy for the first time in a month. Father Oswy says he has heard of this sort of thing in Jerusalem, and it did not end well." },
                { id = "ale", label = "Water free, ale at a price",
                    needs = { "goods", 28, ">=", 10 }, why = "There is not enough ale in the stores ({s:10} wanted).",
                    effects = { { "goods", 28, -10 }, { "wealth", 12 }, { "regard", "joan", 3 }, { "later", 60, 120, "found" } },
                    say = "The water is free. The ale is not. The pilgrims go home holy and cheerful, which Joan says is the best kind." },
                { id = "free", label = "Let them drink, but cottagers first at dawn",
                    effects = { { "influence", 1 }, { "regard", "godric", 2 }, { "later", 60, 120, "found" } },
                    say = "Godric stands by the well at dawn with a stick, letting cottagers through first. He enjoys it more than he should, and nobody minds." },
            },
        },

        -- ------------------------------------------------------------ layer 3: the badger
        found = {
            title = "The badger",
            herald = "Godric has found the badger.",
            speaker = "godric",
            text = "Godric, digging a drain behind the well, has found the badger. It is alive and well, and has been living in a tunnel beside the well all year, drinking from it through a crack in the stones and, in a manner of speaking, giving back. It looks at Godric as a landlord looks at a tenant behind with his rent.",
            variants = {
                { when = { "flag", "well.holy" },
                  add = "The holy water, it is now clear, was in part the badger's. Gilbert, in the next valley, has not been told." },
            },
            silent = "stays",
            choices = {
                { id = "stays", label = "Leave the badger be. He was here first",
                    effects = { { "regard", "agnes", 3 }, { "regard", "godric", -1 }, { "later", 150, 250, "bottles" } },
                    say = "Agnes says she always knew there was a badger. She is so pleased about being right that she is civil to Godric for a week." },
                { id = "stop", label = "Stop the crack and move the badger on",
                    effects = { { "flag", "well.cleaned" }, { "wealth", -5 }, { "regard", "godric", 2 }, { "later", 150, 250, "bottles" } },
                    say = "The crack is stopped with clay. The badger moves house to the churchyard, which Father Oswy takes as a comment." },
                { id = "quiet", label = "Say nothing of it to the pilgrims",
                    when = { "flag", "well.holy" },
                    effects = { { "wealth", 10 }, { "honour", -1 }, { "regard", "oswy", -2 }, { "flag", "well.secret" }, { "later", 150, 250, "bottles" } },
                    say = "The pilgrims keep coming. Godric keeps the secret, badly: he winks at every one of them.",
                    remember = "You asked him to keep quiet about the badger." },
            },
        },

        bottles = {
            title = "Holy water, by the flask",
            herald = "Wat brings news from the next valley.",
            speaker = "wat",
            text = "Wat brings word from the next valley. Gilbert is selling little flasks of water from 'the Holy Well of {village}' at a fair there, each with a picture of a saint on it that looks very like a badger. Business, Wat says, is brisk. The water, Wat adds, comes from Gilbert's own pump.",
            variants = {
                { when = { "flag", "well.cleaned" },
                  add = "Your own well, meanwhile, tastes of nothing at all, as a well should. Wat says it is a waste of a good story." },
            },
            silent = "laugh",
            choices = {
                { id = "share", label = "Write and demand a share",
                    chance = { p = 0.35,
                        mods = { { { "flag", "well.flasks" }, 0.35 } },
                        good = { effects = { { "silver", 15 }, { "regard", "gilbert", -1 }, { "ends", "share" } },
                            say = "Gilbert sends a share, with a letter saying he was going to all along. The letter is longer than the share, but the share is real." },
                        bad = { effects = { { "regard", "gilbert", -4 }, { "ends", "no_share" } },
                            say = "Gilbert writes back that the water is from a different holy well altogether, and encloses his blessing." } } },
                { id = "preach", label = "Send Father Oswy to preach against him",
                    when = { "regard", "oswy", ">=", 3 },
                    effects = { { "regard", "oswy", 3 }, { "influence", 1 }, { "regard", "gilbert", -6 }, { "ends", "preached" } },
                    say = "Father Oswy rides over and preaches at the fair on false waters. Gilbert's trade falls off at once. Oswy comes home looking younger.",
                    speaker = "oswy" },
                { id = "laugh", label = "Laugh. It is good for the village's name",
                    effects = { { "regard", "wat", 2 }, { "wealth", 5 }, { "ends", "laughed" } },
                    say = "Wat tells the story in every village on his round. Travellers come to see the badger. The badger does not come out to see them." },
            },
        },
    },
}
