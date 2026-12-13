-- The Swans of the Mill Pond: a lord's tale (written out in research\quest_system_design.md, "Tale three").
-- In the design every scene is a letter through diplomacy's own letter screen (phase 7). Until then it is told on
-- the card like any tale; {lord} is the neighbour the tale is about ("your neighbour" when none is known).
-- It opens Odo's Yearly Grievance (odo_grievance.lua) when you keep or roast the cygnets.
--
-- The shape:
--   swans       Odo's letter: the swans were enticed    > return them / their own will / three and three / the King's Keeper
--   gracious    {lord}'s thanks and a pie               > thank him / hint at an oath of peace
--   dispute     six pages and the Abbot's Heron         > a precedent (a gamble) / pay / let him fetch them
--   keeper      Sir Ambrose counts beaks                > pay the fine / make it worth his while (a gamble)
--   net         (days later) Odo, two men and a net     > rescue Odo / let the swans have him / "if you can catch them"
--   cygnets     (next spring) the cob was seen on our water > send them / born on my water / one, roasted
--   ballad      (later) Wat's ballad of the swans       > let him sing / pay him to stop / a kinder verse

return {
    id = "swans",
    title = "The Swans of the Mill Pond",
    kind = "lord",
    summary = "A neighbouring lord's steward says the swans on your mill pond are his lord's, and were enticed.",
    answerDays = 30,

    cast = {
        odo = { name = "Master Odo Fitch", role = "steward to {lord}", regard = 0,
            temper = { warmth = 0.3, greed = 0.5, pride = 0.8 },
            about = "Pedantic, litigious, fond of precedent and of Latin he gets slightly wrong. Signs everything 'in haste'." },
        ambrose = { name = "Sir Ambrose Pell", role = "Keeper of the King's Swans", regard = 0,
            temper = { warmth = 0.7, greed = 0.7, pride = 0.5 },
            about = "Counts beaks for the Crown, and finds most of them belong to it." },
        wat = { name = "Wat the tinker", role = "a tinker and carrier of news", regard = 3,
            temper = { warmth = 0.8, greed = 0.5, pride = 0.2 },
            about = "Mends pots and spreads news, improving both." },
        simkin = { name = "Simkin the miller", role = "the miller", regard = 0,
            temper = { warmth = 0.45, greed = 0.8, pride = 0.65 },
            about = "Prosperous, floury, and very sure of his rights. His thumb is said to weigh more than the rest of him." },
    },

    opens = {
        when = { "all", { "people", ">=", 40 }, { "any", { "season", "spring" }, { "season", "summer" } } },
        earliestDay = 200,
        weight = 8,
    },

    start = "swans",

    endings = {
        swans_friends = "The swans and their cygnets went home to your neighbour's water, and the two houses are the better for it.",
        thanked = "The swans went home. Your neighbour sent a pie, and the matter closed in thanks.",
        paid = "You paid for the swans' absence. Master Odo acknowledged receipt in three languages.",
        precedent_lost = "Master Odo cited a better precedent than yours, and the swans went back. He plainly enjoyed it.",
        royal_fine = "The King's Keeper found the swans unmarked, and therefore the king's. Both lords were fined, and became friends over it.",
        exchequer = "You tried to make it worth the Keeper's while. He reported you to the Exchequer with some relish.",
        feud = "You kept the cygnets. Master Odo has begun a correspondence that may outlive you both.",
        roasted = "You sent Master Odo a cygnet, roasted, with your compliments. The village has not laughed so much in years.",
        odo_rescued = "You pulled Master Odo out of the mill pond. He never mentions swans again.",
        swans_won = "The swans saw off Master Odo and his net. The swans stay, by right of conquest.",
        netted = "Master Odo caught his swans, with great loss of dignity, and carried them home in a net.",
        ballad_kind = "Wat's ballad of the swans is sung in every alehouse, in the kinder version you paid for.",
        ballad_sung = "Wat's ballad of the swans is sung in every alehouse. You come out of it about as well as the steward.",
        ballad_stopped = "You paid Wat not to sing about the swans. He sings about being paid not to sing instead.",
        lapsed = "The matter of the swans was let drop, and the swans did as they pleased.",
    },

    nodes = {
        -- ------------------------------------------------------------ layer 1: the letter
        swans = {
            title = "A matter of swans",
            herald = "A long letter has come about some swans.",
            speaker = "odo",
            text = "Master Odo Fitch, steward to {lord}, writes at length (four pages, two of them in Latin) that the six swans on your mill pond bear his lord's mark on their beaks, were reared on his lord's water, and have been enticed onto yours by bread. He requires their return, and damages for their absence, which he puts at {s:30} silver.",
            quips = {
                even = { "The letter is signed 'Odo Fitch, steward, in haste'. It must have taken him a week." },
            },
            silent = "own_will",
            choices = {
                { id = "return", label = "Return the swans with my compliments",
                    effects = { { "lord", "this", 6 }, { "honour", 1 }, { "regard", "odo", 2 }, { "flag", "swans.gracious" } },
                    go = "gracious",
                    say = "The swans are herded home by four boys and Wat the tinker, who directs. It takes all day. The swans are not consulted, and say so." },
                { id = "own_will", label = "They came of their own will; let them leave so",
                    effects = { { "regard", "odo", -3 } }, go = "dispute",
                    say = "Your reply is one line long. Godric says Master Odo will take that as a personal insult, and he does." },
                { id = "share", label = "Propose to share them, three and three",
                    chance = { p = 0.4,
                        mods = { { { "lord", "this", ">=", 20 }, 0.2 }, { { "regard", "odo", ">=", 5 }, 0.1 }, { { "lord", "this", "<", 0 }, -0.2 } },
                        good = { effects = { { "lord", "this", 3 }, { "flag", "swans.gracious" } }, go = "gracious",
                            say = "Master Odo agrees, in principle. The swans, for their part, decline to be divided, and go home in a body. It is taken as settled." },
                        bad = { effects = { { "regard", "odo", -2 } }, go = "dispute",
                            say = "Master Odo replies that a swan cannot be halved without loss, and that his lord's swans are not a pie. Six pages follow." } } },
                { id = "keeper", label = "Let the King's Keeper of Swans decide",
                    effects = { { "influence", -2 } }, go = "keeper",
                    say = "A rider goes to the King's Keeper of Swans. Godric asks whether the king has a man for everything. He has." },
            },
        },

        -- ------------------------------------------------------------ layer 2: gracious
        gracious = {
            title = "Thanks, and a pie",
            herald = "Your neighbour has sent a pie.",
            speaker = "odo",
            text = "A letter from {lord} himself, in a large plain hand, thanks you for your courtesy over the swans. With it comes a pie of a size and shape that suggests a swan, which you are asked not to inquire into. Master Odo adds a postscript of two pages: his lord would look kindly on a lasting peace between your houses.",
            silent = "thank",
            choices = {
                { id = "thank", label = "Write and thank him for the pie",
                    effects = { { "goods", 330, 6 }, { "lord", "this", 3 }, { "later", 280, 360, "cygnets" } },
                    say = "The pie is eaten in the hall. Nobody inquires. Father Oswy says grace over it with unusual care." },
                { id = "peace", label = "Write back proposing an oath of peace",
                    effects = { { "goods", 330, 6 }, { "lord", "this", 2 }, { "regard", "odo", 3 }, { "flag", "swans.peace_offered" }, { "later", 280, 360, "cygnets" } },
                    say = "Master Odo replies that his lord will consider an oath most favourably, when it is offered in the proper form. He encloses the proper form, in Latin, with two mistakes in it." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the dispute
        dispute = {
            title = "The Case of the Abbot's Heron",
            herald = "Master Odo has written again. Six pages.",
            speaker = "odo",
            text = "Master Odo's second letter runs to six pages and cites the Case of the Abbot's Heron, in which a heron that fed on the abbot's fish was held to be the abbot's heron, 'piscis facit avem', which he says means the fish makes the bird. Father Oswy says it does not mean that at all.",
            quips = {
                even = { "Wat says Odo's clerk has asked for a rise." },
                wary = { "The letter is sealed twice, which Godric says is a bad sign in a steward." },
            },
            silent = { effects = { { "regard", "odo", -2 }, { "later", 10, 20, "net" } },
                say = "You do not answer. Master Odo takes your silence as a challenge, and sends word that he will come for the swans himself." },
            choices = {
                { id = "precedent", label = "Pay a clerk to find a precedent ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare for a clerk.",
                    effects = { { "silver", -10 } },
                    chance = { p = 0.5,
                        mods = { { { "trait", "odo", "pride", ">=", 0.7 }, 0.2 }, { { "regard", "odo", "<", -5 }, -0.1 } },
                        good = { effects = { { "regard", "odo", 8 }, { "flag", "swans.gracious" }, { "later", 280, 360, "cygnets" } },
                            say = "Your clerk finds the Case of the Prior's Goose, which is better. Odo concedes, delighted. It is the best letter he has had in years, and he says so." },
                        bad = { effects = { { "regard", "odo", 2 }, { "lord", "this", 1 }, { "later", 30, 60, "ballad" } },
                            say = "Odo cites the Case of the Two Bishops' Swan, which is better still. The swans go back. He plainly enjoyed every word." } } },
                { id = "pay", label = "Pay the damages ({s:30} silver)",
                    needs = { "silver", ">=", 30 }, why = "You have not {s:30} silver to spare.",
                    effects = { { "silver", -30 }, { "lord", "this", 2 }, { "regard", "odo", 3 }, { "ends", "paid" } },
                    say = "Master Odo acknowledges receipt in three languages, one of which may be his own invention." },
                { id = "fetch", label = "Let him come and fetch them himself",
                    effects = { { "regard", "odo", -2 }, { "later", 10, 20, "net" } },
                    say = "Your answer says the swans are on the pond, and the pond is open, and Master Odo is welcome to try." },
            },
        },

        -- ------------------------------------------------------------ layer 2: the King's Keeper
        keeper = {
            title = "The King's Keeper of Swans",
            herald = "The King's Keeper of Swans is counting beaks.",
            speaker = "ambrose",
            text = "Sir Ambrose Pell, Keeper of the King's Swans, arrives with a boat, a hook and a ledger. He counts beaks all morning. The swans, he announces at dinner, are unmarked. By law all unmarked swans are the king's. Both lords are therefore fined for keeping the king's swans without leave. He seems to find this very satisfactory.",
            silent = { effects = { { "wealth", -10 }, { "lord", "this", 2 }, { "ends", "royal_fine" } },
                say = "You did not answer, so Sir Ambrose fined you in your absence, took it from the village purse, and rode off counting. Your neighbour paid too, and wrote to you about it, quite warmly." },
            choices = {
                { id = "fine", label = "Pay the fine with good grace ({s:15} silver)",
                    needs = { "silver", ">=", 15 }, why = "You have not {s:15} silver to spare.",
                    effects = { { "silver", -15 }, { "lord", "this", 5 }, { "favour", 1 }, { "regard", "ambrose", 3 }, { "ends", "royal_fine" } },
                    say = "You pay. So does {lord}, through his teeth. Nothing unites two neighbours like a royal fine. You find you are writing to each other quite warmly about it." },
                { id = "sweeten", label = "Make it worth his while ({s:20} silver)",
                    needs = { "silver", ">=", 20 }, why = "You have not {s:20} silver to spare.",
                    effects = { { "silver", -20 } },
                    chance = { p = 0.6,
                        mods = { { { "trait", "ambrose", "greed", ">=", 0.6 }, 0.1 } },
                        good = { effects = { { "regard", "odo", -6 }, { "regard", "ambrose", 4 }, { "later", 280, 360, "cygnets" } },
                            say = "On a second count, with a better light, the beaks are found to bear your mark after all. Master Odo writes that he will be raising the matter of the light." },
                        bad = { effects = { { "favour", -2 }, { "honour", -2 }, { "regard", "ambrose", -5 }, { "ends", "exchequer" } },
                            say = "Sir Ambrose takes the silver, counts it, enters it in his ledger, and reports you to the Exchequer with some relish." } } },
            },
        },

        -- ------------------------------------------------------------ layer 3: the net
        net = {
            title = "The steward and the net",
            herald = "Master Odo has come with a net.",
            speaker = "odo",
            text = "Master Odo Fitch arrives in person with two men and a net. The cob, a swan of strong views, takes exception. When you reach the pond, Odo is standing in it up to his waist, his hat floating some way off, and the cob is between him and the bank, hissing. The village has gathered. Simkin is selling places on the mill wall.",
            quips = {
                even = { "Odo is still, from habit, holding his documents above the water." },
            },
            silent = "swans",
            choices = {
                { id = "rescue", label = "Wade in and rescue Master Odo",
                    effects = { { "regard", "odo", 10 }, { "lord", "this", 3 }, { "flag", "odo.owes_you" }, { "ends", "odo_rescued" } },
                    say = "You drive off the cob with a broom and haul Odo out by the collar. He never mentions swans again, though he now writes to you twice a year about other things.",
                    remember = "You pulled me out of a mill pond, and did not laugh until I was dry." },
                { id = "swans", label = "Let the swans have him",
                    effects = { { "lord", "this", -5 }, { "influence", 2 }, { "regard", "odo", -6 }, { "regard", "simkin", 2 }, { "later", 30, 60, "ballad" } },
                    say = "The cob holds the pond till dusk. Odo goes home wet, without swans or hat. Simkin makes a good thing out of the mill wall." },
                { id = "catch", label = "Tell him he may have them, if he can catch them",
                    chance = { p = 0.3,
                        good = { effects = { { "regard", "odo", 2 }, { "ends", "netted" } },
                            say = "He catches them, one by one, with great loss of dignity. He goes home with six swans in a net and a face like a man who has won a war." },
                        bad = { effects = { { "regard", "odo", -3 }, { "later", 280, 360, "cygnets" } },
                            say = "He catches one, and it catches him. He goes home wet. The swans stay, and by spring there is news of them." } } },
            },
        },

        -- ------------------------------------------------------------ layer 3: cygnets
        cygnets = {
            title = "Cygnets",
            herald = "The swans have nested on your pond.",
            speaker = "odo",
            text = "The pair has nested on your mill pond after all, and raised six cygnets. Master Odo writes that by ancient custom cygnets follow the cob, the father, 'who was seen upon my lord's water on the feast of Saint Swithin, and I have witnesses.' He lists them. One is a heron.",
            variants = {
                { when = { "flag", "odo.owes_you" },
                  add = "He writes it more gently than he used to, and ends asking after your health." },
                { when = { "flag", "swans.peace_offered" },
                  add = "A postscript reminds you that his lord has not forgotten talk of an oath of peace." },
            },
            silent = "keep",
            choices = {
                { id = "send", label = "Send the cygnets too",
                    effects = { { "lord", "this", 3 }, { "honour", 1 }, { "regard", "odo", 4 }, { "flag", "swans.gracious" },
                        { "chronicle", "Six cygnets were walked to the neighbour's water by the whole village, in procession." }, { "ends", "swans_friends" } },
                    say = "The cygnets are walked over the boundary by most of the village, in procession, with Wat at the front. It is the best day out anyone has had all year." },
                { id = "keep", label = "Those were born on my water",
                    effects = { { "regard", "odo", -5 }, { "lord", "this", -3 }, { "flag", "swans.feud" }, { "open", "odo_grievance" }, { "ends", "feud" } },
                    say = "Master Odo replies that he will be writing again. Godric says that is not a reply, it is a promise." },
                { id = "roast", label = "Send him one, roasted, with your compliments",
                    effects = { { "lord", "this", -6 }, { "regard", "odo", -10 }, { "influence", 2 }, { "flag", "swans.roasted" }, { "flag", "swans.feud" },
                        { "open", "odo_grievance" }, { "ends", "roasted" } },
                    say = "The village has not laughed so much since the Michaelmas fire. Master Odo's reply arrives under black seal and is, for once, very short." },
            },
        },

        -- ------------------------------------------------------------ layer 4: the ballad
        ballad = {
            title = "The ballad of the swans",
            herald = "Wat has made a song about the swans.",
            speaker = "wat",
            text = "Wat the tinker has made a ballad of the swans. It has eleven verses and a chorus everybody knows by the second hearing. The steward comes out of it badly. So, in verse seven, do you. He offers to sing it at the alehouse tonight, 'unless my lord has a view on verse seven.'",
            silent = "sing",
            choices = {
                { id = "sing", label = "Let him sing it as it stands",
                    effects = { { "regard", "wat", 3 }, { "influence", 1 }, { "ends", "ballad_sung" } },
                    say = "It is sung in every alehouse by Martinmas. Verse seven gets the loudest cheer. You find yourself humming it, and stop." },
                { id = "kinder", label = "Pay him for a kinder verse seven ({s:5} silver)",
                    needs = { "silver", ">=", 5 }, why = "You have not {s:5} silver to spare.",
                    effects = { { "silver", -5 }, { "regard", "wat", 2 }, { "honour", 1 }, { "ends", "ballad_kind" } },
                    say = "The new verse seven makes you wise and patient. Nobody believes it, but everyone sings it, which is nearly as good." },
                { id = "stop", label = "Pay him not to sing it ({s:10} silver)",
                    needs = { "silver", ">=", 10 }, why = "You have not {s:10} silver to spare.",
                    effects = { { "silver", -10 }, { "regard", "wat", -2 }, { "ends", "ballad_stopped" } },
                    say = "Wat takes the silver solemnly. By Sunday he has a new song, about a lord who paid a tinker not to sing. It has twelve verses." },
            },
        },
    },
}
