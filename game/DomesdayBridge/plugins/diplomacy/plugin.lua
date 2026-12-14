-- Letters (diplomacy): a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_diplomacy.lua,
-- moved here unchanged but for its registrations, which are in start() at the end).
-- Diplomacy: lords who read their mail, and write some of their own.
--
-- What the game has (read live, 0.8.117): diplomacy is a letter system. A letter is a list of paragraph
-- names; the paragraphs are the 62 rows of the table DT_Para, each with rules (cost in influence, change in
-- friendship, tags needed, what the previous letter must contain). A picked amount is joined on with "+":
-- "need_silver+50". The other lords never read their inbox: only a letter that forces a yes or no gets an
-- answer, friendship stays at 0, and after the greeting there is almost nothing left to say.
-- CORRECTED 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
-- C_lords_and_war.md section 4; untested in play). The three statements above are half right:
--   * "never read their inbox": true as far as no native code marks a letter read or walks a lord's InBox. But the
--     game's lords DO write and answer, through the game's own chains: a letter timer of their own builds a letter
--     from the paragraphs open to them and sends it when one scores above 0. They answer greetings without force
--     (welcome_too, pleasure_too, displeasure_too) and whatever an open "respond_" quest of theirs names; they
--     write first: a greeting by strength, a villain's demand for silver (at the highest AI aggressiveness, at most
--     every 60 days), an offer or request of silver for peace when at war; not before day 6 and not within 10 days
--     of their last letter. A paragraph the game does not know scores 0 and is never sent: they cannot answer a
--     dd_ row. So this plugin's answers and its subjects (season, gifts, loans, kin) are its own and not a second
--     copy; a demand for silver or a peace offer of our own would be.
--   * "friendship stays at 0": it is NOT fixed at 0. When a letter is sent the game adds up the `relations` of its
--     paragraphs and adds the sum to the pair's friendship (within -99.9 and +99.9) ONLY WHEN THE SUM IS ABOVE 0:
--     it rises with letters whose sum is positive (four rows of the game's: +20, +10, +10, +10) and it never falls;
--     the fourteen negative rows change nothing. Nothing in the lords' own decisions reads friendship.
--   * The game has a one-year peace of its own (peace_offer, with its forced answer and peace_offer_break): it can
--     only be written together with the first greeting. Its accept row sets the relation tag peace_treaty, the tag
--     this plugin's oath sets too. NO CODE READS THAT TAG: in the paragraph table it only forbids two paragraphs
--     (war_hate and the switched-off claim_press). A lord under the game's treaty or under our oath may still lay
--     a claim and hire against the player. The oath here binds what this plugin itself does (the lords' answers,
--     the good name, what is offered to write); it must not be described as stopping a claim.
--   * The game moves silver by letter itself (an amount paragraph; accept_gift) and takes a paragraph's cost from
--     the sender's influence; our gifts and loans use changeSilver, which is proven here.
--
-- What this adds:
--   * things to write, in the game's own letter screen: a compliment, an insult, an apology, asking for
--     news, speaking well or ill of another lord; a gift, a feast, a loan and its repayment, silver for a
--     lord's voice at court and the player's own voice for silver; an oath of peace, a warning, a marriage
--     tie, and breaking an oath;
--   * every lord answers a few days later. The answer depends on friendship, on the lord's character
--     (pride, greed, warmth: fixed per lord), on the player's good name, and on what was written before;
--   * the game's plain request for silver is answered and can be haggled over;
--   * lords write first now and then: a word at the turn of the year, a gift, a request for a loan, an
--     offer of peace, a taunt, a demand that an insult be taken back; each can be answered;
--   * a good name: keeping oaths and repaying loans raises it, breaking them lowers it, and every lord
--     weighs it. A lord's friends hear of an insult or a broken oath.
-- The threat for silver, war, peace for a price and claims stay exactly as the game made them.
--
-- How it is built: new rows are copies of rows the game already has, with their plain fields changed.
-- A list on a row is never assigned and never grown (that crashed the game on 2026-11-30); where a list
-- entry must differ, an entry that is already there is changed in place. The words go into the game's
-- diplomacy text tables, because the letter screen shows a paragraph by looking its name up there.

local CONFIG = {
    ENABLED = true,            -- false: no letter is read and none is answered (paragraphs already added stay, so old letters still show)
    BUILD_ROWS = true,         -- add the new paragraphs to the game's letter table
    SEND = true,               -- lords really read and answer (false: nothing is sent and nothing in the game changes)
    LORDS_WRITE = true,        -- lords also write without being written to
    PICK_WRITE = true,         -- topics without an amount use the game's "ask for silver" row with its amount box switched off
    COURIER_DAYS_MIN = 2,      -- a lord's answer takes at least this many game days
    COURIER_DAYS_MAX = 4,      -- and at most this many
    PACT_DAYS = 366,           -- how long an oath of peace lasts: "a year and a day", as the letters say (was 365: audit D13)
    LOAN_DAYS = 365,           -- how long a loan runs
    LOAN_INTEREST = 0.10,      -- what is added to a loan when it is repaid
    WRITE_EVERY_DAYS = 150,    -- about how often a lord writes unasked
    ANSWER_OLD_LETTERS = true, -- also answer letters that were sent before this was switched on
    GIFT_STRENGTH = 1.0,       -- multiplies the friendship a gift or a feast earns
    ANSWER_WITHIN_DAYS = 45,   -- a lord's request, offer, gift or demand left unanswered this long lapses, and he takes the silence ill
    SHOW_RELATIONS = true,     -- the letter screen's "Current relations" shows the friendship (the game leaves that row empty)
}
if Bridge.applySettings then Bridge.applySettings("diplomacy", CONFIG) end   -- the player's own values from data/settings.lua

local FILE = Bridge.data .. "diplomacy.lua"
Bridge.G.diplomacy = Bridge.G.diplomacy or {}
local S = Bridge.G.diplomacy

-- rows of the game's table that the new rows are copied from
local T_PLAIN = "peace_silver_offer_refuse"   -- no lists at all
local T_AUTO  = "peace_offer_fulfill"         -- the game's own "sent automatically only" row: never offered to the player
local T_ASK   = "need_silver"                 -- amount box; needs one tag ("acquainted"); never with two ("at_war", and the one below); adds one tag when sent
local PENDING_TAG = "requested_funds"         -- the tag the game's "ask" row adds; taken off again when the lord has answered

-- What the player can write: name, tab (0 talk, 1 money, 2 war and claims), influence cost, friendship at
-- once, amount box, words, and when it is offered:
--   7th: the tag that must be on the relation (nothing given: "acquainted");
--   8th: a tag that must NOT be on it (nothing given: the "one open request at a time" tag).
-- So a paragraph only shows when it makes sense: an apology when there is something to mend, a loan when
-- nothing is owed, an oath when none is sworn, and so on. The mod keeps the tags in step: syncTags for who the
-- lord is, a quarrel and a feast; the debt, oath and kin tags are set and taken off where those things happen.
local TOPICS = {
    { "dd_compliment", 0, 5,  0,   false, "Word of your good stewardship travels far. I count myself fortunate in such a neighbour." },
    { "dd_insult",     0, 5,  -15, false, "I have seen swineherds rule their sties with more wit than you rule your lands." },
    { "dd_apology",    0, 10, 0,   false, "I spoke in haste and in anger. I ask your pardon, and would have our quarrel forgotten.", "dd_sore" },
    { "dd_news",       0, 2,  0,   false, "What news from your lands? I would hear how you fare, and what is said of me." },
    { "dd_gift",       1, 0,  0,   true,  "Accept this silver as a token of my esteem, and of my hope for friendship between our houses." },
    { "dd_feast",      1, 0,  0,   true,  "Come and feast at my hall. I shall spend this much to do you honour, and count it well spent.", nil, "dd_feasted" },
    { "dd_loan",       1, 5,  0,   true,  "Lend me this sum. You shall have it back with a tenth more within the year, on my word.", nil, "dd_debt" },
    { "dd_repay",      1, 0,  0,   false, "Here is what I owe you, and my thanks with it.", "dd_debt" },
    { "dd_backing",    1, 5,  0,   true,  "I mean to press my claims and need your voice at court. I offer this silver in return for it." },
    { "dd_sell_voice", 1, 0,  0,   true,  "I will speak for you at court with this much of my influence. Name your thanks in silver." },
    { "dd_pact",       2, 20, 0,   false, "Let us swear that for a year and a day neither of us shall raise sword or claim against the other.", nil, "peace_treaty" },
    { "dd_warn",       2, 10, -5,  false, "Keep your men and your claims away from my borders. I shall not warn you twice." },
    { "dd_kin",        2, 30, 0,   true,  "Let our houses be joined. I offer this dowry to seal a marriage between our kin.", nil, "dd_kin" },
    { "dd_renounce",   2, 0,  0,   false, "I hold our oath void. Look to your borders.", "dd_pact", "dd_kin" },
}
-- what the player can answer: name, the closing line of the lord's letter it answers, words
local REPLIES = {
    { "dd_take_offer",    "dd_m_offer",  "Very well. I accept what you offer." },
    { "dd_push_halfway",  "dd_m_offer",  "You can do better than that. Meet me halfway and we have a bargain." },
    { "dd_leave_offer",   "dd_m_offer",  "No. Keep your silver; I will look elsewhere." },
    { "dd_take_final",    "dd_m_final",  "So be it. I accept." },
    { "dd_leave_final",   "dd_m_final",  "Then we have no bargain." },
    { "dd_pay_terms",     "dd_m_terms",  "So be it. I will pay what you ask." },
    { "dd_refuse_terms",  "dd_m_terms",  "No. On those terms we have nothing more to say." },
    { "dd_grant_ask",     "dd_m_ask",    "You shall have it. The silver goes with this letter." },
    { "dd_half_ask",      "dd_m_ask",    "I can spare half of what you ask, and no more." },
    { "dd_refuse_ask",    "dd_m_ask",    "I cannot help you in this." },
    { "dd_swear_oath",    "dd_m_oath",   "Gladly. You have my oath." },
    { "dd_decline_oath",  "dd_m_oath",   "I will not bind myself. Not now." },
    { "dd_yield_apology", "dd_m_demand", "I spoke ill, and I take it back." },
    { "dd_defy",          "dd_m_demand", "I take back nothing." },
    { "dd_thank_gift",    "dd_m_gift",   "Your gift does you honour. I thank you for it." },
}
-- what the letter screen says under a paragraph the player can pick (the game's own are in the same style)
local DESCR = {
    dd_compliment = "Improves relations a little. Worth far less if repeated within a season.",
    dd_insult = "Worsens relations. It will be remembered, and friends of that house will hear of it.",
    dd_apology = "May mend an insult. A proud lord may name a price.",
    dd_news = "Asks how matters stand. The answer shows the mood there, and what is said of you.",
    dd_gift = "Sends Silver from your Treasury. Improves relations; frequent gifts count for less.",
    dd_feast = "Spends Silver from your Treasury on a feast. Improves relations. Once a year.",
    dd_loan = "Borrows Silver. Repay it with a tenth more within the year, or lose your good name.",
    dd_repay = "Repays your whole debt from your Treasury.",
    dd_backing = "Offers Silver for Influence. The Silver is returned if refused.",
    dd_sell_voice = "Offers this much of your Influence for Silver. Returned if refused.",
    -- (an oath is sworn, not ensured: whether the game's peace tag stops a lord's war is not known, and war voids an
    -- oath: audit D14/D17. A renounced oath's surety is forfeit, and the letter says so: audit D18)
    dd_pact = "When accepted, you both swear to keep the peace for a year and a day.",
    dd_warn = "A threat. A cautious lord grows wary of you; a proud one grows angry.",
    dd_kin = "A marriage tie. Needs warm relations, a good name and a worthy dowry. Your houses swear lasting peace.",
    dd_renounce = "Breaks your oath of peace. Every lord will hear of it, and any surety you gave for the oath is forfeit.",
    dd_take_offer = "Accepts the Silver offered. Relations cool a little.",
    dd_push_halfway = "Asks for more. It may be agreed, or bring a last word.",
    dd_leave_offer = "Ends the bargaining.",
    dd_take_final = "Accepts the Silver offered. Relations cool a little.",
    dd_leave_final = "Ends the bargaining.",
    dd_pay_terms = "Pays what is asked from your Treasury. An empty promise harms your good name.",
    dd_refuse_terms = "Ends the matter.",
    dd_grant_ask = "Lends the Silver asked for from your Treasury. Improves relations. An honest lord repays it with a tenth more.",
    dd_half_ask = "Lends half of the Silver asked for, on the same terms. Improves relations a little.",
    dd_refuse_ask = "Refuses. Relations cool; a proud lord takes it ill.",
    dd_swear_oath = "You both swear to keep the peace for a year and a day.",
    dd_decline_oath = "Refuses the oath. Relations cool a little.",
    dd_yield_apology = "Takes back your insult. Improves relations.",
    dd_defy = "Stands by your insult. Worsens relations, and his friends will hear of it.",
    dd_thank_gift = "A courtesy. Improves relations a little; a gift left unthanked is taken ill.",
}
-- What a lord can write (never offered to the player). Several wordings of the same thing: one is picked per
-- letter. The row of the first wording is "dd_<key>", of the others "dd_<key>_2", "dd_<key>_3".
local VOICE = {
    -- closing lines that open the player's answers
    m_offer = { "What say you?" },
    m_final = { "That is my last word on it." },
    m_terms = { "Those are my terms." },
    m_ask = { "Will you help me in this?" },
    m_oath = { "Will you swear it?" },
    m_demand = { "I await your answer." },
    m_gift = { "Think of me kindly." },
    -- greetings
    r_greet_warm = { "Your greeting does you credit. May our houses prosper side by side.",
        "Well met, neighbour. My door is open to you and yours.", "A fair greeting, fairly answered. I hope we shall be friends.",
        "Your letter found me at table, and improved the dinner. Write again, neighbour.",
        "Greetings returned, and gladly. A good neighbour is worth more than a good wall.",
        "Well met. May your harvests be heavy and your tax-gatherers light." },
    r_greet_cool = { "Your greeting is received. We shall see what manner of neighbour you prove to be.",
        "I have your letter. Time will tell what we are to one another.", "Noted. Keep to your side of the boundary stones and we shall not quarrel.",
        "Your letter is received and read. That is all I will promise for now.",
        "Greetings. I have heard of you. I reserve my judgement on what I have heard." },
    r_greet_rude_proud = { "Mind your tongue. Others have lost more than their lands for less.", "Is this how you greet your betters? I shall remember it.",
        "I have hanged men for less impudence. Fortunately for you, they lived nearer.",
        "Write to me in that manner again, and my answer will come under a banner." },
    r_greet_rude_meek = { "I am sorry to be met so. Have I wronged you somehow?", "A sour welcome. I had hoped for better from a neighbour.",
        "I do not know what I have done to deserve such a letter. I should like to." },
    r_hild_pleased = { "Wise words. Remember them when others slander me, and you will find me a useful friend.",
        "You see more clearly than most. I do not forget those who stand by me.",
        "You are wiser than your neighbours. Most people are, but you more than most." },
    r_hild_cold = { "So you too repeat the lies that are told of me. I forget nothing.", "Another who believes my enemies. You will learn what that costs.",
        "Every word you write of me is written down here also. I keep good accounts." },
    -- compliment, insult, apology
    r_thanks_warm = { "You are kind to say so. I shall remember it.", "Kind words are rare in these times. Thank you.", "You honour me. I hope to deserve it.",
        "Your words were read aloud in my hall. My steward has asked for a copy.",
        "That is generously said. I shall try to deserve it, at least until your next letter." },
    r_thanks_proud = { "It is no more than the truth, but I am glad you have the wit to see it.", "So others say also. Still, it is pleasant to hear.",
        "You are not the first to say so, but you put it better than most.",
        "Praise from a neighbour is pleasant. Praise that is true is more pleasant still." },
    r_flattery_stale = { "You have said as much before. Fine words fill no granaries.", "Twice-told praise wears thin. What is it you want?",
        "You praised me last month in nearly the same words. Has your clerk only the one letter?",
        "Compliments are like ale: the second cup is never as good as the first." },
    r_scorn = { "Spare me your honey. I have not forgotten what you wrote of me.", "Sweet words from a sour mouth. I am not deceived.",
        "Honey from the hand that stung me. I shall taste it carefully." },
    r_insult_proud = { "You will answer for that. I keep a long memory and a sharp sword.", "Brave words, from behind your own walls. We shall see how they sound in the field.",
        "Every word of that letter will be repaid, with interest, at a time of my choosing.",
        "I have read your letter twice. The second time it made me angrier." },
    r_insult_meek = { "I had hoped for better between us. I will not forget this.", "That was ill said, and ill done. I shall keep my distance.",
        "I will not answer insult with insult. I will only remember it.",
        "That was unworthy of you. I hope that, on reflection, you will think so too." },
    r_pardon = { "Let it be forgotten. We all speak in anger now and then.", "Well said. I bear no grudge.", "It takes some courage to write such a letter. The matter is closed.",
        "Forgotten. Or at least forgiven, which is the harder of the two.",
        "Let it be as if it were never written. I have already burned my copy." },
    r_no_quarrel = { "I know of no quarrel between us. Keep your apology for when it is needed.",
        "You apologise for something I never noticed. Now I shall have to wonder what it was." },
    r_amends_done = { "Your silver is received. The matter is closed.", "Paid and forgotten. Let us speak of it no more.",
        "Received, counted and accepted. We need not speak of it again, and I shall not." },
    r_as_you_wish = { "As you wish. The matter rests there.",
        "Let it be as you say. I have more pressing matters." },
    r_empty_purse = { "You promise silver you do not have. Write again when your coffers agree with your pen.",
        "Your letter promises silver. Your treasury, I hear, does not agree with it." },
    -- gifts
    r_gift_warm = { "Your gift is received with thanks. You have a friend in me.", "A generous gift. I shall not forget who sent it.", "My thanks. May I one day return the kindness.",
        "Your gift came with a kind letter, and I hardly know which pleased me more.",
        "Generous, and unlooked for. I shall find a way to repay it." },
    r_gift_proud = { "A handsome gesture. I accept it as my due.", "Fitting. I am glad you know what is owed to my house.",
        "It is a fitting gift. I would have thought less of you for a smaller one." },
    r_gift_small = { "A trifle, but the thought is noted.", "Small coin, but I take the meaning.",
        "I thank you for the coin. My steward thanks you more quietly; he has counted it." },
    r_gift_tired = { "Again you send silver. I begin to wonder what it is you want of me.", "Your purse is busier than your pen. What are you buying?",
        "Another gift. At this rate I shall have to build a room for your generosity." },
    r_gift_refused = { "I will not be bought. Your silver is returned.", "Keep your coin. There is too much between us for silver to mend.",
        "I do not take silver from a house I do not trust. It goes back with this letter." },
    r_gift_empty = { "You write of silver, but none came with your letter.",
        "Your letter speaks of a gift. My steward has shaken the bag and found only the letter." },
    r_promised_empty = { "Your letter speaks of silver, but not a coin came with it. Your treasury, they tell me, is bare." },
    -- oath of peace
    r_pact_yes = { "Let it be so. For a year and a day there shall be no quarrel between us.", "Agreed, and gladly. A year and a day of peace: you have my oath.",
        "So be it. Let us keep the peace a year and a day, and see whether we like it.",
        "Agreed. My men will be glad of a year with nothing to do but farm." },
    r_pact_no = { "I will not bind my hands for you. Not yet.", "Oaths are for friends. We are not there.",
        "An oath is a heavy thing to carry. I am not ready to pick it up.",
        "Not yet. Prove a good neighbour first, and we will speak of oaths after." },
    r_pact_sealed = { "Your surety is received. You have my oath: a year and a day of peace." },
    r_pact_over = { "Our oath has run its course. I hold myself bound by it no longer.",
        "The year and the day are done, and our oath with them. We are free of each other again." },
    r_pact_already = { "We are already sworn to peace. An oath need not be sworn twice.",
        "We are sworn already. Have you forgotten, or are you testing my memory?" },
    -- asking for silver
    r_silver_no_cool = { "My coffers are not yours to dip into.", "No. Look to your own lands for your silver.",
        "I keep my silver for my own people. I suggest you do the same.",
        "You ask for silver as if my treasury were a well. It is not, and you are not my bucket." },
    r_silver_no_kind = { "I would help if I could, but I have nothing to spare this season.", "A hard year here too. I must say no, and am sorry for it.",
        "I am sorry. My own barns are thin this year, and my people come first.",
        "If I had it, you should have it. I have not, and I will not pretend otherwise." },
    r_silver_again = { "You asked not long ago. Do not make a habit of it.",
        "Again? My steward has begun to keep a separate ledger for your letters." },
    r_withdrawn = { "Then keep your pride, and I shall keep my silver.",
        "As you will. My offer was honest, and I shall not make it twice." },
    r_no_offer = { "That matter is closed. I do not follow your meaning." },   -- also said to a yes that comes after the matter has lapsed, whoever raised it
    r_backing_small = { "That sum buys no one's voice. Your silver is returned.",
        "That is not the price of a voice at court. It is barely the price of a cough. Your silver is returned." },
    r_backing_no = { "I will not lend my name to your claims. Your silver is returned.",
        "I will not stand up at court for claims I have not seen proved. Your silver is returned." },
    -- news
    news_warm = { "All is well here, and the better for hearing from you.", "The harvest was fair and my people are content. I hope the same for you.",
        "We are well, and the better for your asking. My people are fed and my roads are dry.",
        "Good news here: a quiet border, a full granary, and a new bell in the chapel." },
    news_fair = { "We get by. The roads are quiet and the tithes are paid.", "Nothing to complain of, and little to boast of.",
        "We get on. The rain came when it should, and stayed rather longer than it should.",
        "The mill turns, the tithe is paid, and nobody has quarrelled with me since Easter." },
    news_cool = { "My affairs are my own. But since you ask: they prosper.", "Well enough. I wonder that it concerns you.",
        "My lands are as they were. I will say no more than that." },
    news_cold = { "You will hear my news when it suits me to send it.", "Ask your spies. I have nothing to tell you.",
        "You have no need of my news. You will hear it soon enough, if it concerns you." },
    hint_pact_yes = { "For my part, I would not refuse an oath of peace, were one offered.",
        "If an oath of peace were offered, you would not find my door closed." },
    hint_pact_price = { "I might be brought to swear peace, though not for nothing.",
        "An oath of peace may be had, but my steward would want to speak of terms." },
    hint_pact_no = { "Do not look for oaths from me while matters stand as they do.",
        "Do not speak to me of oaths yet. There is too much unsettled between us." },
    hint_name_good = { "Your word is well spoken of. That counts for much with me.",
        "Your word is well thought of here. That is worth more than you may know." },
    hint_name_bad = { "Your name is not what it was. It is said your word is lightly given.",
        "Your word has been broken once too often for my liking. People talk." },
    -- feast
    -- (a feast's silver never goes to the lord: when the feast is declined it is put back in the player's
    -- treasury, so the lord says "keep your silver", not "your silver is returned")
    feast_yes = { "I shall come, and gladly. Set a good table.", "A feast! It is too long since I sat at a good table. I accept.",
        "I shall come, and bring my appetite and my steward. Feed the one and ignore the other.",
        "Gladly. I have heard your cook is good. I intend to find out how good." },
    feast_proud = { "I shall attend. See that the hall is worthy of the guest.",
        "I shall come. Seat me where my rank deserves, and we shall get on very well." },
    feast_no = { "I must decline. There is too much unsaid between us for feasting. Keep your silver.",
        "I thank you, but no. I would not eat at a table where I am not sure of my welcome. Keep your silver." },
    feast_soon = { "We feasted not long ago. Let the cooks rest, and keep your silver.",
        "We have barely digested the last feast. Let the year turn first, and keep your silver." },
    feast_poor = { "So thin a purse would shame us both at table. Keep your silver.",
        "A feast on such a purse would be a fast with music. Keep your silver." },
    -- loans
    loan_yes = { "You shall have it. A tenth more within the year, and I hold you to it.", "Take it, and prosper. I shall expect it back with the tenth, as you say.",
        "The silver goes with this letter. See that it comes back, with the tenth, as you promise.",
        "Take it. I lend it on your word, which I hope is as good as your seal." },
    loan_no_cool = { "I am no moneylender, and you are no risk I care to take.", "No. I lend to those I trust.",
        "I do not lend to neighbours I barely know. Write again in a year." },
    loan_no_name = { "Your name is not what it was. I will not lend against it.",
        "A lender reads a man's name before his letter. Yours does not read well." },
    loan_already = { "You owe me still. Pay what is due before you ask for more.",
        "You have a loan from me already. One debt at a time, neighbour." },
    loan_remind = { "A reminder, in friendship: your debt falls due within the month.",
        "My steward reminds me that your debt falls due soon. I remind you more gently." },
    loan_default = { "The year is long past and your debt unpaid. So much for your word. Others shall hear of it.",
        "The day has passed, and the silver has not come. I shall say so to anyone who asks." },
    repay_thanks = { "Paid in full, and in good time. Your word is good.", "Received. I shall lend to you again without fear.",
        "Repaid in full, with the tenth, and on time. I wish all my neighbours were as honest." },
    repay_late = { "Paid at last. Better late than never, though not by much.",
        "Received at last. My steward had stopped expecting it, and so, nearly, had I." },
    repay_none = { "You owe me nothing. Keep your silver." },
    voice_no = { "I have no need of your voice at court. Keep it." },
    voice_small = { "So small a voice is hardly worth the hearing. Keep it." },
    -- a letter that offered influence but took none (an old letter, or none to spare): audit D40
    voice_empty = { "You offer me your voice at court, but no influence of yours came with the letter." },
    -- warning
    warn_defiant = { "Threaten me again and you will have your answer in steel.", "I go where I please. Stop me, if you can.",
        "Your warning is noted, and my borders are where they always were.",
        "I do not take orders from neighbours. I take them from the king, and rarely then." },
    warn_wary = { "There is no need for such words. I have no designs upon you.", "Peace, neighbour. I shall keep well within my bounds.",
        "You have nothing to fear from me. My men have enough to do at home.",
        "Your warning was not needed, but I shall not take it ill. Peace between us." },
    -- marriage tie
    kin_yes = { "Let our houses be one. The dowry is accepted, and the match with it.", "A good match. From this day we are kin, and kin do not make war.",
        "Let the banns be read. From this day your house and mine are one family, for good or ill." },
    kin_cold = { "We are not such friends that I would give my blood to your house. The dowry is returned.",
        "A marriage needs a warmer friendship than ours. The dowry goes back with this letter." },
    kin_name = { "I will not tie my house to a name that breaks its word. The dowry is returned.",
        "A marriage is a promise, and yours are not well thought of. The dowry is returned." },
    kin_already = { "We are kin already. One wedding is enough. The dowry is returned." },
    -- breaking an oath
    renounced = { "So. An oath means nothing to you. Every lord in these lands shall know it.", "Oathbreaker. I shall remember, and so will others.",
        "So the oath is broken. I shall not forget it, and I shall see that nobody else does." },
    renounced_kin = { "Blood is not put aside with a letter. We remain kin, whatever you write." },
    renounced_none = { "There is no oath between us to break." },
    -- speaking of other lords
    ill_defend = { "I will hear no ill of a friend. Take care whom you slander.",
        "That lord is my friend. Speak ill of him to me again and you speak ill of me." },
    ill_believe = { "I had my doubts in that quarter already. I thank you for the warning.",
        "You confirm what I suspected. I shall watch that house more closely." },
    ill_doubt = { "So you say. I shall judge for myself.",
        "I have heard the same said of you, by others. I believed them about as much." },
    ill_again = { "You have told me so before. I heard you the first time.",
        "This again? Say it a third time and I shall begin to wonder why." },
    ill_self = { "You write to me about myself? I think your scribe was drunk." },
    well_agree = { "I think well of that house too. It speaks well of you that you say so.",
        "We think alike in this. It is good to agree with a neighbour now and then." },
    well_noted = { "I shall bear it in mind. A good word costs nothing.",
        "Noted, and kindly meant. I shall see for myself." },
    well_doubt = { "You are a strange one to vouch for another's character.",
        "A good word from you is not the coin it might be." },
    -- letters a lord writes unasked, and what follows the player's answer
    season = { "I think of my neighbours as the seasons turn, and wish you a good harvest and a quiet border.", "A word in friendship: all is well here. I trust it is so with you.",
        "No news is good news, they say. Still, I would not have you think yourself forgotten.",
        "My steward insists that I write to my neighbours at the turn of the season. Here it is. I wish you well.",
        "A good season to you. May your barns be full and your tenants honest.",
        "All is quiet here, which is how I like it. I hope you can say the same." },
    season_cool = { "I trust you keep to your lands, as I keep to mine.", "A word between neighbours: my borders are quiet. See that yours remain so.",
        "My borders are quiet, and I mean them to stay so. I trust you mean the same." },
    -- the last line of a courtesy: a letter of any kind from the player before his next one answers it; none, and it
    -- costs a little friendship (audit D38: that cost was hidden)
    courtesy_reply = { "I should be glad of a word from you before I write again.",
        "A line from you before my next letter would not go amiss.",
        "Write back when you can. A neighbour's silence is a cold thing." },
    taunt = { "I hear your people grumble. A lord who cannot fill bellies will not fill a muster.", "Your walls look thin from here.",
        "They tell me your granaries echo. A pity. Winter is long.", "My huntsmen strayed near your border. They say there is little there worth the taking.",
        "My men watched your fields from the hill. They did not think much of them.",
        "I hear your reeve counts on his fingers. Do borrow some of mine." },
    demand = { "You insulted me, and I have not forgotten. Take back your words.",
        "Your words about me are still remembered here. Take them back, or stand by them." },
    demand_yielded = { "That is well. We shall say no more of it.",
        "Well. That was handsomely done. We shall say no more about it." },
    demand_defied = { "Then there is nothing more to be said between us, until it is said with swords.",
        "Then you have chosen. I hope you have chosen wisely." },
    offer_oath = { "We have been good neighbours. Let us swear peace for a year and a day, and make it plain to all.",
        "We have kept the peace by habit. Let us keep it by oath, and let everyone see it." },
    oath_sworn = { "Then it is sworn. A year and a day of peace between us.",
        "It is sworn. A year and a day. I shall hold you to it, and you me." },
    oath_declined = { "As you will. I had thought better of our friendship.",
        "As you will. My offer stands no longer." },
    ask_thanks = { "You are a friend indeed. You shall have it back with a tenth more within the year.", "I shall not forget this. Expect it back, with thanks, before the year is out.",
        "You are a true neighbour. The silver will come back within the year, and my thanks with it." },
    ask_half_thanks = { "Half is better than none. I thank you, and shall repay it.",
        "Half a loaf feeds half a household. I thank you for it, and it will be repaid." },
    ask_refused_proud = { "I see what your friendship is worth.",
        "Very well. I shall remember who would not help when I asked." },
    ask_refused_meek = { "I understand. I am sorry to have troubled you.",
        "I understand. These are hard times for us all." },
    gift_thanked = { "It was nothing. Good neighbours are worth more than silver.",
        "There is no need for thanks. A neighbour's goodwill is thanks enough." },
    -- silence: a letter that called for an answer and got none, and courtesies that went unanswered
    silence_noted = { "You did not answer my last letter. I shall not trouble you often.", "My last letter went unanswered. I had thought better of our acquaintance.",
        "I wrote, and heard nothing. Perhaps your courier lost his way. Perhaps not." },
    lapse_ask = { "I asked for your help and heard nothing at all. I shall remember it.",
        "I asked for your help once. I shall not ask again." },
    lapse_oath = { "My offer of an oath met only silence. Let it lie, then.",
        "I offered an oath and you offered nothing. I shall not offer twice." },
    lapse_demand = { "You did not answer my demand. Silence is an answer of a kind, and I take it as one.",
        "No answer to my demand. Very well: I know now where you stand." },
    lapse_gift = { "My gift went without a word of thanks. I see how it is between us.",
        "My gift went unremarked. I shall be less generous with my remarks in future." },
    lapse_offer = { "You never took up my offer. It is withdrawn.",
        "My offer has waited long enough. Consider it never made." },
    lapse_terms = { "My terms went unanswered. The matter is closed, and not to your credit.",
        "You let my terms lie. They are withdrawn, and I shall remember the discourtesy." },
    -- after a calamity in the player's lands (the weather feature tells of it: Bridge.diplomacyCalamity)
    w_condole = { "I am grieved to hear what the weather has done to your people. You are in my prayers.",
        "Hard news from your lands. May the year turn kinder to you.", "I have heard of your losses. The same skies have been cruel to us all.",
        "I hear the weather has dealt hardly with you. May your roofs be mended before the next one comes.",
        "The storm passed lightly over us and hard over you. I am sorry for it." },
    w_gloat = { "I hear the heavens have taken your lands in hand. They have better aim than your soldiers.",
        "They say God sends storms to try the unworthy. I wonder what you did.", "A pity about your roofs. Thatch is cheap; good lordship is not.",
        "I hear the sky fell on your roofs. Mine are tiled. You should try it.",
        "Bad weather, they tell me. At least nobody can blame your soldiers for it." },
}
local function rowName(key, i) if i == 1 then return "dd_" .. key end return "dd_" .. key .. "_" .. i end
-- no lord's line may share its row name with something the player writes (one did, and replaced it)
do
    local taken, clash = {}, {}
    for _, def in ipairs(TOPICS) do taken[def[1]] = true end
    for _, def in ipairs(REPLIES) do taken[def[1]] = true end
    for key, list in pairs(VOICE) do for i = 1, #list do if taken[rowName(key, i)] then clash[#clash + 1] = rowName(key, i) end end end
    S.nameClash = #clash > 0 and table.concat(clash, ", ") or nil
    if S.nameClash then Bridge.log("diplomacy: row names used twice: " .. S.nameClash) end
end

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function round10(v) return math.floor(v / 10 + 0.5) * 10 end
local function hash(s) local h = 5381; for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end; return h end
local function unit(s, salt) return (hash(s .. "|" .. salt) % 1000) / 999 end          -- 0..1, always the same for the same words
local function note(text) Bridge.log("diplomacy: " .. tostring(text)) end
-- {name} filled from args (a missing one stays as it is); tr: the same in the player's language (domain "diplomacy")
local function fill(s, a)
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "diplomacy"); if ok and type(r) == "string" then return r end end
    return fill(s, a)
end
local function keyOf(name) return (tostring(name):gsub("[^%w]", "_")) end                -- a lord's name as part of a row name

local function today()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    return tonumber(tc.daysTotal)
end
local function tableNamed(part)
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) then
            local ok, full = pcall(function() return t:GetFullName() end)
            if ok and full:find(part, 1, true) then return t end
        end
    end
    return nil
end
local function paraTable() return tableNamed("DT_Para.DT_Para") end
-- the player's pawn (in the map only, never the controller's) and the other lords, looked up fresh
local function pawns()
    local me, lords = Bridge.playerPawn(true), {}
    if not valid(me) then me = nil end
    for _, p in ipairs(FindAllOf("PawnCPP") or {}) do
        if valid(p) and p.isAI == true then
            local ok, full = pcall(function() return p:GetFullName() end)
            if ok and full:find("PersistentLevel", 1, true) then lords[#lords + 1] = p end
        end
    end
    return me, lords
end

-- ---------------------------------------------------------------- records
-- the core's serializer (commands.lua), looked up when used: a load of this file just before the core's own
-- reload still works once the core is in place
local function ser(v) return Bridge.ser(v) end
-- Whenever what this file makes rows from has changed (a new wording, a new topic, another rule), the rows are
-- looked over again. This is worked out from the lists themselves so that it cannot be forgotten: a letter sent
-- with a wording that has no row would show no words.
do
    -- (PICK_WRITE decides which template a topic is copied from: a change of it makes the rows over)
    local words = Bridge.ser and (ser(TOPICS) .. ser(REPLIES) .. ser(VOICE) .. ser(DESCR)) or ""
    local sig = hash(words .. "|rules 4|pick " .. tostring(CONFIG.PICK_WRITE))
    if S.rowsSig ~= sig then S.rowsSig = sig; S.rowsOk = false; S.cat = nil end
end
local function loadTable(path, chunkName)
    local text = Bridge.readFile(path)
    if not text then return nil end
    local chunk = load(text, chunkName, "t", {})
    if not chunk then return nil end
    local ok, t = pcall(chunk)
    return (ok and type(t) == "table") and t or nil
end
local function data()
    if S.data then return S.data end
    local d = loadTable(FILE, "=diplomacy") or {}
    d.levels = type(d.levels) == "table" and d.levels or {}
    S.data = d
    return d
end
local function save()
    if not S.data then return end
    Bridge.atomicWrite(FILE, "-- diplomacy: what each lord remembers of the player, per map (written by mod_diplomacy.lua)\nreturn " .. ser(S.data) .. "\n")
    S.dirty = false
end
local function levelData(level)
    local d = data()
    local L = d.levels[level]
    if type(L) ~= "table" then L = {}; d.levels[level] = L end
    L.lords = type(L.lords) == "table" and L.lords or {}
    L.events = type(L.events) == "table" and L.events or {}
    return L
end
local function lordState(L, name)
    local st = L.lords[name]
    if type(st) ~= "table" then st = {}; L.lords[name] = st end
    st.seen = type(st.seen) == "table" and st.seen or {}     -- letter -> the day it was noticed
    st.queue = type(st.queue) == "table" and st.queue or {}  -- answers on their way
    st.gifts = type(st.gifts) == "table" and st.gifts or {}  -- days on which a gift arrived
    st.said = type(st.said) == "table" and st.said or {}     -- what the player said of other lords: "ill|Name" -> day
    return st
end
-- The letters a lord has noticed are kept by name so that none is answered twice. Past the newest SEEN_KEEP,
-- a letter is forgotten once the game no longer holds it in his inbox (it cannot be noticed again then); one
-- still there is kept, however old. Nothing is forgotten on a pass that read no mail at all.
local SEEN_KEEP = 200
local function pruneSeen(st, mail)
    if #mail == 0 then return end
    local list = {}
    for guid, d in pairs(st.seen) do list[#list + 1] = { guid, tonumber(d) or 0 } end
    if #list <= SEEN_KEEP then return end
    local inBox = {}
    for _, m in ipairs(mail) do inBox[m.guid] = true end
    table.sort(list, function(a, b)                                  -- those still in his inbox first, then the newest
        local ia, ib = inBox[a[1]] == true, inBox[b[1]] == true
        if ia ~= ib then return ia end
        return a[2] > b[2]
    end)
    for i = SEEN_KEEP + 1, #list do
        if not inBox[list[i][1]] then st.seen[list[i][1]] = nil; S.dirty = true end
    end
end
local function event(L, day, lord, text)
    L.events[#L.events + 1] = { day = day, lord = lord, text = text }
    while #L.events > 40 do table.remove(L.events, 1) end
    S.dirty = true
end
-- the player's good name with every lord of this map: 0 (faithless) to 100 (word as good as gold), 50 to begin with
local function nameOf(L) return clamp(tonumber(L.honour) or 50, 0, 100) end

-- Kept for good, for every save (this file is not a record: it is never put back to an earlier state):
-- lines that name an amount or a lord ("I can send you 60 silver"), written when first needed, and the
-- lords met, so that the rows about them exist before any save is loaded. A letter in any save must
-- always find its words.
local LINES_FILE = Bridge.data .. "diplomacy_lines.lua"
local function catalogue()
    if S.cat then return S.cat end
    local c = loadTable(LINES_FILE, "=diplomacy_lines") or {}
    c.n = tonumber(c.n) or 0
    c.lines = type(c.lines) == "table" and c.lines or {}
    c.lords = type(c.lords) == "table" and c.lords or {}     -- row key -> the lord's name
    c.tpl = type(c.tpl) == "table" and c.tpl or {}           -- row key -> { template, args } (its words in every language)
    c.byText = {}
    for name, words in pairs(c.lines) do if type(name) == "string" and type(words) == "string" then c.byText[words] = name end end
    S.cat = c
    return c
end
local function saveCatalogue()
    local c = S.cat
    if not c then return end
    Bridge.atomicWrite(LINES_FILE, "-- diplomacy: every line a lord has written that names an amount or a lord, and the lords met (kept for all saves; written by mod_diplomacy.lua)\nreturn " ..
        ser({ n = c.n, lines = c.lines, lords = c.lords, tpl = c.tpl }) .. "\n")
end

-- ---------------------------------------------------------------- the words
-- The letter screen does not read a row's own text: it looks the paragraph's name up in the game's diplomacy
-- translation table and shows the bare name when there is no entry (seen 2026-11-30: "dd_insult" on screen).
-- So every new paragraph gets an entry, the same words in every language column. The texts are in the
-- diplomacy table and again in a combined table the game builds from it at start (which does not see rows
-- added to the first afterwards); which of the two a screen reads is not known, so both get the entries.
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
local WORDS_TEMPLATE = "peace_offer"
local function wordsTables()
    local list = {}
    for _, part in ipairs({ "DT_Translation_Diplomacy.DT_Translation_Diplomacy", "CDT_CombinedEvents.CDT_CombinedEvents" }) do
        local t = tableNamed(part)
        if t then list[#list + 1] = t end
    end
    return list
end
-- text: a string (written into every column) or a table lang -> words (wordsAll / lineWords). A change in English
-- or in German (standing in for the others) rewrites the row.
local function setWords(tt, have, name, text)
    local words = type(text) == "table" and text or nil
    local en = words and (words.en_US or "") or tostring(text)
    local function put(row) for _, lang in ipairs(LANGS) do row[lang] = words and (words[lang] or en) or en end end
    if have[name] then
        local row = tt:FindRow(name)
        if row.en_US:ToString() == en and row.de_DE:ToString() == (words and (words.de_DE or en) or en) then return 0 end   -- already says this
        put(row)
        return 1
    end
    tt:AddRow(name, tt:FindRow(WORDS_TEMPLATE))
    local row = tt:FindRow(name)
    put(row)
    have[name] = true
    return 1
end
-- a fixed text (or a template and its args) in every language (the English alone when the i18n layer is not there)
local function wordsAll(text, args)
    local D = Bridge.Domesday
    if D and D.tAll then local ok, t = pcall(D.tAll, text, args, "diplomacy"); if ok and type(t) == "table" then return t end end
    return fill(text, args)
end
-- the words of a catalogue line in every language: from its template where one was kept (a calamity's name in it
-- is looked up too), else the English line in every column
local function lineWords(name, text)
    local tp = S.cat and S.cat.tpl and S.cat.tpl[name]
    local D = Bridge.Domesday
    if not (type(tp) == "table" and type(tp[1]) == "string" and D and D.tl) then return text end
    local out = {}
    for _, lang in ipairs(LANGS) do
        local args = {}
        for k, v in pairs(type(tp[2]) == "table" and tp[2] or {}) do args[k] = v end
        if type(args.what) == "string" then local ok, w = pcall(D.tl, lang, args.what, nil, "diplomacy"); if ok and type(w) == "string" then args.what = w end end
        local ok, s = pcall(D.tl, lang, tp[1], args, "diplomacy")
        out[lang] = (ok and type(s) == "string") and s or text
    end
    out.en_US = text
    return out
end
local function illWords(lord) return "Beware of " .. lord .. ". There is no friend of yours in that hall, whatever the letters from it may say." end
local function wellWords(lord) return lord .. " has dealt fairly with me. You would find a good neighbour there." end
-- every paragraph's words (and the note under the ones the player can pick), where the letter screen looks
local function ensureWords()
    local tables = wordsTables()
    if #tables == 0 then return 0, "the game's diplomacy texts are not loaded yet" end
    local cat, added = catalogue(), 0
    for _, tt in ipairs(tables) do
        local have = {}
        tt:ForEachRow(function(name) local n = tostring(name); if n:sub(1, 3) == "dd_" then have[n] = true end end)
        if not have.dd_m_gift then Bridge.log("diplomacy: writing the paragraphs' words into " .. tostring(tt:GetFullName():match("[^.]+$"))) end
        for _, def in ipairs(TOPICS) do added = added + setWords(tt, have, def[1], wordsAll(def[6])) end
        for _, def in ipairs(REPLIES) do added = added + setWords(tt, have, def[1], wordsAll(def[3])) end
        for key, list in pairs(VOICE) do
            for i, text in ipairs(list) do added = added + setWords(tt, have, rowName(key, i), wordsAll(text)) end
        end
        for name, text in pairs(DESCR) do added = added + setWords(tt, have, name .. "_descr", wordsAll(text)) end
        for name, text in pairs(cat.lines) do
            if type(name) == "string" and type(text) == "string" then added = added + setWords(tt, have, name, lineWords(name, text)) end
        end
        for key, lord in pairs(cat.lords) do
            if type(key) == "string" and type(lord) == "string" then
                local a = { lord = lord }
                added = added + setWords(tt, have, "dd_ill_" .. key, wordsAll("Beware of {lord}. There is no friend of yours in that hall, whatever the letters from it may say.", a))
                added = added + setWords(tt, have, "dd_well_" .. key, wordsAll("{lord} has dealt fairly with me. You would find a good neighbour there.", a))
                added = added + setWords(tt, have, "dd_ill_" .. key .. "_descr", wordsAll("Turns that lord against {lord}, if you are believed.", a))
                added = added + setWords(tt, have, "dd_well_" .. key .. "_descr", wordsAll("Brings that lord and {lord} closer, if you are believed.", a))
            end
        end
    end
    return added
end

-- ---------------------------------------------------------------- the new rows
-- Change one entry that is already in a list (never add one).
local function setEntry(list, index, name)
    local done = false
    list:ForEach(function(i, e) if i == index then e:set(FName(name)); done = true end end)
    return done
end
local function plain(row, name, text)
    row.ID = FName(name)
    row.Text = text
    row.useOnlyOnce = false
    row.numTextVariations = 1                 -- every row of the game's own says 1 (one wording)
    row.requiredSenderQuest = FName("None")
    row.forbiddenSenderQuest = FName("None")
    row.requiredRecipientQuest = FName("None")
    row.forbiddenRecipientQuest = FName("None")
    row.forceResponse = FName("None")
    row.forceResponse_autoResponse = FName("None")
    row.minRelationship = -100
    row.maxRelationship = 100
end
local function addRow(dt, name, template)
    dt:AddRow(name, dt:FindRow(template))
    return dt:FindRow(name)
end
-- When a topic is offered: the one tag it needs and the second of the two it forbids (the first stays "at war").
-- Entries already in the row's lists are changed in place, and only when they differ.
local function gateTopic(row, def)
    local need, forbid, adds = def[7] or "acquainted", def[8] or PENDING_TAG, def[9] or PENDING_TAG
    local function entry(list, index) local ok, s = pcall(function() return list[index]:ToString() end); return ok and s or nil end
    local have = entry(row.requiredTags, 1)
    if have and have ~= need then setEntry(row.requiredTags, 1, need) end
    have = entry(row.forbiddenTags, 2)
    if have and have ~= forbid then setEntry(row.forbiddenTags, 2, forbid) end
    have = entry(row.addTagsWhenSent, 1)                         -- the tag the game puts on the relation when this is sent
    if have and have ~= adds then setEntry(row.addTagsWhenSent, 1, adds) end
end
-- which template a topic is made from: the "ask" row (tag lists, amount box) or the plain row (no lists at all)
local function templateOf(def) return (def[5] or def[7] or def[8] or CONFIG.PICK_WRITE) and T_ASK or T_PLAIN end
local function buildTopic(dt, def)
    local name, cat, cost, rel, amount, text = def[1], def[2], def[3], def[4], def[5], def[6]
    local template = templateOf(def)
    local row = addRow(dt, name, template)
    plain(row, name, text)
    row.Category = cat; row.cost = cost; row.relations = rel
    if template == T_ASK and not amount then row.paraPick = 0 end                  -- no amount box
    if template == T_ASK then gateTopic(row, def) end
end
-- the two paragraphs about one lord: never offered in a letter to that same lord
-- SEEN ON THE SCREEN 2026-12-13: sixteen of these lines stood on the Rhetoric tab of a game with three other lords.
-- The rows are made for every lord of the catalogue, and the catalogue is kept for ALL saves (a save can hold a
-- letter made of them), and they needed only the tag "acquainted". Since then each pair needs a tag of its own,
-- dd_abt_<the lord>, on the relation with the lord written to; syncTags sets it for the few lords aboutWho chooses
-- and for nobody else, so a lord of another game is never offered. (The same game call as before: the tags of
-- changeRelationTags, with new names.)
-- A SHORTER FORM WAS LOOKED FOR AND NOT FOUND: one "for" row and one "against" row with a choice of lord. A
-- paragraph row takes a choice only through its paraPick (paraPick.hpp: MyRegion, OthersRegion, FreeRegion,
-- Resource, OthersClaim, Amt, Time): regions, a resource, a claim, an amount, a time; no kind picks a lord.
-- (Untried idea: OthersRegion, a region standing for its lord. What the game then joins to the row's name, and
-- whether it lists the regions of the lord written to only, is not known; it is not built.)
local ABOUT_MAX = 3            -- at most so many other lords can be spoken of in a letter to one lord (two lines each)
local function lordTopics(key, lord)
    return { "dd_ill_" .. key, 0, 5, 0, false, "Beware of " .. lord .. ". There is no friend of yours in that hall, whatever the letters from it may say.", "dd_abt_" .. key, "dd_is_" .. key },
        { "dd_well_" .. key, 0, 5, 0, false, lord .. " has dealt fairly with me. You would find a good neighbour there.", "dd_abt_" .. key, "dd_is_" .. key }
end
-- An answer to a lord's letter, as a topic: offered only while that kind of matter is open with the lord.
-- (They were first tied to "the previous letter contains the lord's closing line". In play that never offered
-- them: three matters lords opened went unanswered. A tag on the relation, kept by syncTags, does work, and
-- does not depend on which letter happens to be the latest.)
local function openTag(marker) return "dd_open_" .. tostring(marker):gsub("^dd_m_", "") end
local function replyTopic(def)
    -- once an answer is sent the game sets dd_replied, and the answers are not offered a second time while it is on its way
    return { def[1], 0, 0, 0, false, def[3], openTag(def[2]), "dd_replied", "dd_replied" }
end
local function buildLine(dt, name, text)
    local row = addRow(dt, name, T_AUTO)
    plain(row, name, text)
    row.Category = 0; row.cost = 0; row.relations = 0
end
-- make sure every row is in the table (the table is the game's memory only: it starts without them every run,
-- and it can be loaded afresh with a new game)
local function ensureRows()
    local dt = paraTable()
    if not dt then return false, "the letter table is not loaded yet" end
    local cat, have = catalogue(), {}
    dt:ForEachRow(function(name) local n = tostring(name); if n:sub(1, 3) == "dd_" then have[n] = true end end)
    local added = 0
    local function topic(def)
        if not have[def[1]] then buildTopic(dt, def); added = added + 1; return end
        -- a row from an earlier copy of this file: bring its rules up to date, or make it afresh when it is not
        -- the kind of row it should be (a lord's line once took the name of the "break an oath" paragraph)
        -- (A plain row has no tag lists: with PICK_WRITE off, reading its first forbidden tag failed on every pass and
        -- the row was made again each time. The list's length is read first, and never an entry past its end.)
        local row = dt:FindRow(def[1])
        local okn, n = pcall(function() return #row.forbiddenTags end)
        n = okn and tonumber(n) or -1
        if templateOf(def) == T_PLAIN then
            if n ~= 0 then buildTopic(dt, def); added = added + 1 end          -- a plain row as it should be has nothing to bring up to date
        else
            local ok, first = false, nil
            if n >= 1 then ok, first = pcall(function() return row.forbiddenTags[1]:ToString() end) end
            if ok and first == "at_war" then gateTopic(row, def) else buildTopic(dt, def); added = added + 1 end
        end
    end
    for _, def in ipairs(TOPICS) do topic(def) end
    for _, def in ipairs(REPLIES) do topic(replyTopic(def)) end   -- (an answer row of the old kind is made afresh by topic())
    -- a lord's line must never take the name of a paragraph about a lord (names are compared without regard to case)
    local voiceNames = {}
    for key, list in pairs(VOICE) do for i = 1, #list do voiceNames[rowName(key, i):lower()] = true end end
    for key, list in pairs(VOICE) do
        for i, text in ipairs(list) do
            local name = rowName(key, i)
            if not have[name] then buildLine(dt, name, text); added = added + 1 end
        end
    end
    for name, text in pairs(cat.lines) do
        if type(name) == "string" and type(text) == "string" and not have[name] then buildLine(dt, name, text); added = added + 1 end
    end
    for key, lord in pairs(cat.lords) do
        if type(key) == "string" and type(lord) == "string" then
            local ill, well = lordTopics(key, lord)
            if not voiceNames[ill[1]:lower()] then topic(ill) end
            if not voiceNames[well[1]:lower()] then topic(well) end
        end
    end
    local words, why = ensureWords()
    if why then return false, why end
    S.rowsOk = true
    if added > 0 or words > 0 then note("added " .. added .. " paragraphs to the game's letter table and " .. words .. " entries to its texts") end
    return true
end
-- the row for a sentence that names an amount or a lord: the one already kept for it, or a new one
local function genLine(text, tpl, args)
    local c = catalogue()
    if c.byText[text] then
        local name = c.byText[text]
        if tpl and not c.tpl[name] then c.tpl[name] = { tpl, args or {} }; saveCatalogue() end   -- (its other languages at the next look over the rows)
        return name
    end
    local dt = paraTable()
    if not dt then return nil end
    c.n = c.n + 1
    local name = "dd_g_" .. c.n
    buildLine(dt, name, text)
    c.lines[name] = text; c.byText[text] = name
    if tpl then c.tpl[name] = { tpl, args or {} } end
    for _, tt in ipairs(wordsTables()) do setWords(tt, {}, name, lineWords(name, text)) end
    saveCatalogue()
    return name
end

-- ---------------------------------------------------------------- reading the game
local function lordName(p) local ok, n = pcall(function() return p.lordsName:ToString() end); return ok and n or "?" end
local function traitsOf(p)
    local set = {}
    pcall(function() local arr = p.traits; for i = 1, #arr do set[arr[i]:ToString()] = true end end)
    return set
end
-- a lord's character: the same every time for the same lord
local function temper(name, traits)
    local pride, greed, warmth = unit(name, "pride"), unit(name, "greed"), unit(name, "warmth")
    if traits.villain then warmth = warmth * 0.5; greed = math.min(1, greed + 0.25) end
    if traits.illegitimate then pride = math.min(1, pride + 0.3) end
    if traits.bandit then warmth = warmth * 0.3; greed = 1 end
    return { pride = pride, greed = greed, warmth = warmth }
end
local function temperWords(t)
    return tr("{pride}, {greed}, {warmth}", { pride = tr(t.pride >= 0.6 and "proud" or t.pride <= 0.35 and "modest" or "even-tempered"),
        greed = tr(t.greed >= 0.6 and "grasping" or t.greed <= 0.35 and "open-handed" or "careful with money"),
        warmth = tr(t.warmth >= 0.55 and "warm" or t.warmth <= 0.3 and "cold" or "reserved") })
end
local function friendOf(a, b)
    local ok, v = pcall(function() return a:getRelationsWith(b) end)
    return ok and tonumber(v) or 0
end
local function tagsOf(me, lord)
    local set = {}
    pcall(function()
        local eng = FindFirstOf("RTSMultiEngineCPP")
        if not valid(eng) then return end
        local out = {}
        eng:getRelationTags(me, lord, out)
        for i = 1, #out do
            local x = out[i]
            local ok, s = pcall(function() return x:ToString() end)
            if not ok then ok, s = pcall(function() return x:get():ToString() end) end
            if ok then set[s] = true end
        end
    end)
    return set
end
-- the player's letters lying in a lord's inbox
local function mailFromMe(lord, meName)
    local out = {}
    pcall(function()
        local box = lord.InBox
        for i = 1, #box do
            pcall(function()
                local letter = box[i]
                local sender = letter.sender
                if valid(sender) and sender:GetFullName() == meName then
                    local ids, ps = {}, letter.paras
                    for j = 1, #ps do ids[#ids + 1] = ps[j]:ToString() end
                    local g = letter.Guid
                    out[#out + 1] = { guid = tostring(g.A) .. ":" .. tostring(g.B) .. ":" .. tostring(g.C) .. ":" .. tostring(g.D),
                        day = tonumber(letter.daySent) or 0, ids = ids }
                end
            end)
        end
    end)
    return out
end
-- "need_silver+50" -> need_silver, 50
local function parts(ids)
    local has = {}
    for _, p in ipairs(ids) do
        local id, val = tostring(p):match("^([^+]+)%+?(.*)$")
        if id then has[id] = tonumber(val) or true end
    end
    return has
end
local function amountIn(has, id) local v = has[id]; if type(v) == "number" and v > 0 then return math.floor(v) end return nil end

-- ---------------------------------------------------------------- acting in the game (each call guarded)
local function addFriend(c, delta)
    if not delta or delta == 0 then return end
    pcall(function() c.me:changeRelations(c.lord, delta + 0.0) end)
    c.friendChange = (c.friendChange or 0) + delta
end
local function names(list) local out = {}; for i, n in ipairs(list) do out[i] = FName(n) end; return out end
local function changeTags(c, add, remove)
    pcall(function() c.me:changeRelationTags(c.lord, names(add), names(remove)) end)
    if c.tags then
        for _, n in ipairs(add) do c.tags[n] = true end
        for _, n in ipairs(remove) do c.tags[n] = nil end
    end
end
local function silverOf(p) local ok, v = pcall(function() return p.silver end); return ok and tonumber(v) or 0 end
local function giveSilver(p, amount) if amount ~= 0 then pcall(function() p:changeSilver(math.floor(amount)) end) end end
local function influenceOf(p) local ok, v = pcall(function() return p.influence end); return ok and tonumber(v) or 0 end
local function giveInfluence(p, amount)        -- written straight to the lord's own number (never below nothing)
    if amount ~= 0 then pcall(function() p.influence = math.max(0, math.floor(influenceOf(p) + amount)) end) end
end
-- what a lord can pay from: the lord's own silver, plus a reserve the game does not model (it slowly refills)
local function reserveCap(traits) return traits.bandit and 80 or traits.off_map_lord and 400 or 250 end
local function purse(c)
    local st, cap = c.st, reserveCap(c.traits)
    if st.reserve == nil then st.reserve = cap; st.reserveDay = c.day end
    local days = c.day - (st.reserveDay or c.day)
    if days > 0 then st.reserve = math.min(cap, st.reserve + days); st.reserveDay = c.day end
    return math.max(0, silverOf(c.lord)) + st.reserve
end
local function payPlayer(c, amount)
    local own = math.min(math.max(0, silverOf(c.lord)), amount)
    if own > 0 then giveSilver(c.lord, -own) end
    c.st.reserve = math.max(0, (c.st.reserve or 0) - (amount - own))
    giveSilver(c.me, amount)
end
-- the player pays the lord, if the silver is there
local function payLord(c, amount)
    if silverOf(c.me) < amount then return false end
    giveSilver(c.me, -amount); giveSilver(c.lord, amount)
    return true
end
local function goodName(c, delta)
    if delta == 0 then return end
    c.L.honour = clamp(nameOf(c.L) + delta, 0, 100)
    c.nameChange = (c.nameChange or 0) + delta
end
-- what one lord thinks of the player reaches that lord's friends: a third of it
local function ripple(c, delta)
    for _, o in ipairs(c.others or {}) do
        if not o.traits.bandit and friendOf(c.lord, o.pawn) >= 20 then
            pcall(function() c.me:changeRelations(o.pawn, delta / 3) end)
        end
    end
end
-- (2026-12-13, read from the game's code, untested in play: the tag peace_treaty is the game's own, set by its own
-- peace offer too, and no code reads it. It keeps the game from offering two paragraphs; it does not keep a lord from
-- a claim, a challenge or a hire. What the oath is worth is what this file does with pactUntil.)
local function sealPact(c, forever)
    c.st.pactUntil = c.day + (forever and 36500 or CONFIG.PACT_DAYS)
    changeTags(c, { "peace_treaty", "dd_pact" }, {})
    addFriend(c, 10)
end
local function pactOn(c) return c.st.pactUntil ~= nil and c.day < c.st.pactUntil end
-- what this lord charges the player for one point of influence at court, in silver
local function voicePrice(c) return clamp(2 + 3 * c.t.greed - c.friend / 100, 1, 6) end
-- how ready the lord is to swear peace: at 15 and more the oath is sworn, down to -20 a surety is asked first
local function pactScore(c, insulted)
    local t, st = c.t, c.st
    local score = c.friend + 20 * t.warmth - 20 * t.pride - (c.traits.villain and 15 or 0) - (insulted and 25 or 0) + (nameOf(c.L) - 50) / 5
    if st.wary and (c.day - st.wary) < 180 then score = score + 20 end
    if st.defiant and (c.day - st.defiant) < 180 then score = score - 20 end
    if st.oathbreaker and (c.day - st.oathbreaker) < 720 then score = score - 30 end
    if c.tags.at_war then score = -100 end
    return score
end
-- The tags that decide which paragraphs the letter screen offers for this lord (see TOPICS), kept in step with
-- how matters stand: who the lord is (so nothing about a lord is offered in a letter to that lord), whether
-- there is a quarrel to mend, and whether a feast was held within the year.
-- which answers a matter opened by the lord calls for: the kind of matter -> the tag its answers need
-- WHOM A LETTER TO THIS LORD CAN SPEAK OF (the lines "Beware of ..." and "... has dealt fairly with me"):
--   * only lords who are in THIS game now (c.others: the pawns the game has, never the catalogue of all saves);
--   * never the lord written to, never the player (who is no entry of c.others), never bandits;
--   * only a lord the player has met (the game's own tag "acquainted" on the player's relation with that lord): of
--     a stranger the player has nothing to say. The lord written to must be met too (as before);
--   * of those, the ABOUT_MAX about whom the lord written to FEELS MOST STRONGLY, for or against (the game's
--     friendship between the two, by its size): there a word of the player's weighs most, and it is where the
--     answer differs (a lord defends a friend, and believes ill of one already disliked). Equal feelings: by name.
-- Returns the chosen as a set of row keys, and their names in order.
local function aboutWho(c)
    local set, list = {}, {}
    if not (c.tags and c.tags.acquainted) then return set, list end
    local own, cand, seen = keyOf(c.name), {}, {}
    for _, o in ipairs(c.others or {}) do
        local key = keyOf(o.name)
        if not o.traits.bandit and o.name ~= "?" and key ~= own and not seen[key] then
            local known
            if c.knows then known = c.knows(o) == true else known = tagsOf(c.me, o.pawn).acquainted == true end
            if known then
                seen[key] = true
                cand[#cand + 1] = { key = key, name = o.name, weight = math.abs(friendOf(c.lord, o.pawn)) }
            end
        end
    end
    table.sort(cand, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.name < b.name end)
    for i = 1, math.min(#cand, ABOUT_MAX) do set[cand[i].key] = true; list[#list + 1] = cand[i].name end
    return set, list
end
local OPEN_TAGS = { counter = "dd_open_offer", final = "dd_open_final", amends = "dd_open_terms", pact_price = "dd_open_terms",
    ask = "dd_open_ask", oath = "dd_open_oath", demand = "dd_open_demand", gift = "dd_open_gift" }
local function syncTags(c)
    local st = c.st
    local friend = friendOf(c.me, c.lord)
    local want = {
        ["dd_is_" .. keyOf(c.name)] = true,
        dd_sore = (st.insulted ~= nil and (c.day - st.insulted) < 360) or friend < 0,
        dd_feasted = st.lastFeast ~= nil and (c.day - st.lastFeast) < 360,
        -- what the records say, so that the paragraphs offered always match them (records can come from another copy)
        dd_debt = st.loan ~= nil,
        dd_pact = st.pactUntil ~= nil and c.day < st.pactUntil,
        dd_kin = st.kin ~= nil,
        dd_replied = c.tags.dd_replied == true and #(st.queue or {}) > 0,   -- the mark an answer leaves, until the lord has read it
    }
    for _, tag in pairs(OPEN_TAGS) do want[tag] = false end
    if st.open and OPEN_TAGS[st.open.kind] then want[OPEN_TAGS[st.open.kind]] = true end
    -- whom a letter to this lord can speak of: a tag for each of the few chosen, none for anybody else (a tag left
    -- from an earlier day, or of a lord who is gone, is taken off)
    local about, aboutNames = aboutWho(c)
    for key in pairs(about) do want["dd_abt_" .. key] = true end
    for tag in pairs(c.tags) do if tag:sub(1, 7) == "dd_abt_" and want[tag] == nil then want[tag] = false end end
    S.about = type(S.about) == "table" and S.about or {}
    S.about[c.name] = table.concat(aboutNames, ", ")
    local add, remove = {}, {}
    for tag, on in pairs(want) do
        if on and not c.tags[tag] then add[#add + 1] = tag elseif not on and c.tags[tag] then remove[#remove + 1] = tag end
    end
    if #add > 0 or #remove > 0 then changeTags(c, add, remove) end
end
-- one wording of a line, the same one every time for the same letter
local function pick(c, key)
    local list = VOICE[key]
    if not list then return nil end
    return rowName(key, (hash(tostring(c.seed) .. key) % #list) + 1)
end

-- ---------------------------------------------------------------- how a lord answers one letter
-- c: me, lord, name, traits, t (character), st (what the lord remembers), L (map records), day, friend, tags,
--    seed (the letter), others (the other lords: pawn, name, traits)
-- q: the letter: ids, and what was taken from the player when the letter was noticed: gift, feast, backing,
--    dowry (silver), voice (influence)
local function answer(c, q)
    local has = parts(q.ids)
    local st, t, say, did = c.st, c.t, {}, {}
    local function line(name) if name and #say < 4 then say[#say + 1] = name end end
    local function v(key) line(pick(c, key)) end
    local function written(tpl, args) local text = fill(tpl, args); if c.gen then line(c.gen(text)) else line(genLine(text, tpl, args)) end end
    local function done(text) did[#did + 1] = text end
    -- The letter named silver, but none left the treasury with it (the treasury was empty when the mod saw the
    -- letter). The lord says so plainly, and the log says why (a player sent a feast with an empty treasury and
    -- read only "none came with your letter": 2026-12-01).
    local function promisedNothing(kind, what)
        local named = q.named and tonumber(q.named[kind]) or 0
        if named > 0 then
            v("r_promised_empty")
            done("received nothing for " .. what .. ": your letter named " .. named .. " silver, but your treasury was empty when it left")
        else v("r_gift_empty") end
    end
    -- The treasury held less than the letter named: only what it held left with the letter, and that is all the lord
    -- received (or sends back). He names both sums, so the player is not left thinking the whole went (audit D6).
    local function cameShort(kind, n)
        local named = q.named and tonumber(q.named[kind]) or 0
        if n > 0 and named > n then
            written("Your letter named {named} silver; {n} came with it.", { named = named, n = n })
            done("received " .. n .. " of the " .. named .. " silver your letter named (your treasury held no more)")
        end
    end
    local insulted = st.insulted ~= nil and (c.day - st.insulted) < 360
    local open = st.open
    if open and (c.day - (open.day or c.day)) > CONFIG.ANSWER_WITHIN_DAYS + CONFIG.COURIER_DAYS_MAX then open = nil; st.open = nil end   -- a matter nobody took up lapses
    local honour = nameOf(c.L)

    -- ---- answers to an offer, to terms, or to a letter the lord wrote first
    if has.dd_take_offer or has.dd_take_final then
        if open and (open.kind == "counter" or open.kind == "final") then
            payPlayer(c, open.amount); addFriend(c, -2)
            written("As agreed: {n} silver, sent this day.", { n = open.amount })
            done("paid you " .. open.amount .. " silver")
            st.open = nil
        else v("r_no_offer") end
    elseif has.dd_push_halfway then
        if open and open.kind == "counter" then
            local score = c.friend / 100 - (insulted and 0.3 or 0)
            -- halfway between the offer and what was asked, but never more than double the offer
            local mid = math.min(round10((open.asked + open.amount) / 2), open.amount * 2, round10(purse(c) * 0.6))
            if score >= 0.2 and mid > open.amount then
                payPlayer(c, mid); addFriend(c, -3)
                written("You drive a hard bargain. {n} silver, and let that be an end of it.", { n = mid })
                done("met you halfway: " .. mid .. " silver")
                st.open = nil
            else
                open.kind = "final"
                written("{n} silver is what I offered, and {n} is what you may have.", { n = open.amount })
                v("m_final")
                done("held to the offer of " .. open.amount)
            end
        else v("r_no_offer") end
    elseif has.dd_leave_offer or has.dd_leave_final then
        if open and (open.kind == "counter" or open.kind == "final") then st.open = nil; v("r_withdrawn"); done("withdrew the offer") end
    elseif has.dd_pay_terms then
        if open and open.kind == "pact_price" and c.tags.at_war then
            st.open = nil; v("r_pact_no"); done("would not swear peace in the middle of a war")     -- nothing is taken
        elseif open and (open.kind == "amends" or open.kind == "pact_price") then
            if payLord(c, open.amount) then
                if open.kind == "amends" then
                    st.insulted = nil; insulted = false; addFriend(c, 10); v("r_amends_done"); done("took " .. open.amount .. " silver and forgave the insult")
                else
                    sealPact(c); st.surety = open.amount         -- held until the oath has run its course, then returned
                    v("r_pact_sealed"); done("took " .. open.amount .. " silver as surety and swore peace")
                end
                goodName(c, 2)
                st.open = nil
            else v("r_empty_purse"); v("m_terms"); goodName(c, -3); done("found your purse empty") end   -- the terms stand: the closing line again, so that they can still be answered
        else v("r_no_offer") end
    elseif has.dd_refuse_terms then
        if open and (open.kind == "amends" or open.kind == "pact_price") then st.open = nil; v("r_as_you_wish"); done("let the matter rest") end
    elseif has.dd_grant_ask or has.dd_half_ask then
        if open and open.kind == "ask" then
            -- half is half: rounded down, never up (round10 made 70 into 40: audit D26)
            local sum = has.dd_grant_ask and open.amount or math.max(5, math.floor(open.amount / 2))
            if payLord(c, sum) then
                addFriend(c, has.dd_grant_ask and (8 + math.floor(6 * t.greed)) or 5)
                v(has.dd_grant_ask and "ask_thanks" or "ask_half_thanks")
                -- an honest lord repays with a tenth more; a villain may forget
                if not c.traits.villain or unit(c.name, "repays") >= 0.5 then
                    st.owesYou = { amount = math.ceil(sum * (1 + CONFIG.LOAN_INTEREST)), due = c.day + 240 + hash(c.name .. sum) % 100 }
                end
                done("borrowed " .. sum .. " silver from you")
                st.open = nil
            else v("r_empty_purse"); v("m_ask"); done("found your purse empty") end   -- the request stands: the closing line again, so that it can still be answered
        else v("r_no_offer") end
    elseif has.dd_refuse_ask then
        if open and open.kind == "ask" then
            st.open = nil
            if t.pride >= 0.5 then addFriend(c, -8); v("ask_refused_proud") else addFriend(c, -3); v("ask_refused_meek") end
            done("was refused a loan")
        end
    elseif has.dd_swear_oath then
        if open and open.kind == "oath" and c.tags.at_war then st.open = nil; v("r_pact_no"); done("would not swear peace in the middle of a war")
        elseif open and open.kind == "oath" then st.open = nil; sealPact(c); v("oath_sworn"); done("swore peace with you for " .. CONFIG.PACT_DAYS .. " days")
        else v("r_no_offer") end
    elseif has.dd_decline_oath then
        if open and open.kind == "oath" then st.open = nil; addFriend(c, -3); v("oath_declined"); done("was refused an oath of peace") end
    elseif has.dd_yield_apology then
        if open and open.kind == "demand" then st.open = nil; st.insulted = nil; insulted = false; addFriend(c, 8); v("demand_yielded"); done("had your apology")
        else v("r_no_quarrel") end
    elseif has.dd_defy then
        if open and open.kind == "demand" then
            st.open = nil; st.insulted = c.day; addFriend(c, -10); ripple(c, -10); v("demand_defied"); done("was defied")
        end
    elseif has.dd_thank_gift then
        if open and open.kind == "gift" then st.open = nil; addFriend(c, 2); v("gift_thanked"); done("was thanked for a gift") end
    end

    -- ---- an insult is felt before the other topics of the same letter
    if has.dd_insult then
        st.insulted = c.day; insulted = true
        st.demandedApology = nil                                   -- a fresh insult may be answered with a fresh demand
        addFriend(c, -5); ripple(c, -15)
        v(t.pride >= 0.5 and "r_insult_proud" or "r_insult_meek")
        done("took the insult badly")
    end
    if has.dd_apology then
        if insulted or c.friend < 0 then
            if t.pride < 0.55 or c.friend > -30 then
                st.insulted = nil; insulted = false; addFriend(c, 10); v("r_pardon"); done("accepted your apology")
            else
                local price = math.max(20, round10(30 + 90 * t.greed))
                st.open = { kind = "amends", amount = price, day = c.day }
                written("Words are cheap. Send me {n} silver and I may forget what was said.", { n = price })
                v("m_terms")
                done("wants " .. price .. " silver before forgiving")
            end
        else v("r_no_quarrel") end
    end
    if has.dd_compliment then
        if insulted then v("r_scorn"); done("scorned your compliment")
        elseif st.lastCompliment and (c.day - st.lastCompliment) < 90 then addFriend(c, 1); v("r_flattery_stale"); done("has heard it before")
        else
            addFriend(c, t.pride >= 0.5 and 6 or 4); st.lastCompliment = c.day
            v(t.pride >= 0.5 and "r_thanks_proud" or "r_thanks_warm"); done("was pleased by your compliment")
        end
    end
    if has.dd_news then
        v(insulted and "news_cold" or c.friend >= 25 and "news_warm" or c.friend >= 0 and "news_fair" or c.friend >= -25 and "news_cool" or "news_cold")
        if c.friend >= -25 and not insulted then
            -- what is said of the player elsewhere
            local o = (c.others or {})[1 + hash(tostring(c.seed)) % math.max(1, #(c.others or {}))]
            if o and not o.traits.bandit then
                local f = friendOf(c.me, o.pawn)
                written(f >= 20 and "They say {lord} speaks well of you." or f <= -20 and "{lord} has no love for you, I hear."
                    or "Of {lord} and you I hear nothing, good or ill.", { lord = o.name })
            end
            -- and where the lord stands
            if honour >= 70 then v("hint_name_good") elseif honour <= 30 then v("hint_name_bad")
            elseif not pactOn(c) then
                local score = pactScore(c, insulted)
                v(score >= 15 and "hint_pact_yes" or score >= -20 and "hint_pact_price" or "hint_pact_no")
            end
        end
        done("sent you news")
    end
    -- speaking ill or well of another lord
    for id in pairs(has) do
        local kind, key = id:match("^dd_(ill)_(.+)$")
        if not kind then kind, key = id:match("^dd_(well)_(.+)$") end
        if kind then
            local who = nil
            for _, o in ipairs(c.others or {}) do if keyOf(o.name) == key then who = o end end
            if keyOf(c.name) == key then v("ill_self")
            elseif who then
                local memo = kind .. "|" .. who.name
                local opinion = friendOf(c.lord, who.pawn)
                local trust = c.friend + (honour - 50) / 2 - (insulted and 30 or 0)
                if st.said[memo] and (c.day - st.said[memo]) < 120 then v("ill_again")
                elseif kind == "ill" then
                    if opinion >= 25 then addFriend(c, -5); v("ill_defend"); done("defended " .. who.name .. " against your words")
                    elseif trust >= 0 then
                        pcall(function() c.lord:changeRelations(who.pawn, -8.0) end)
                        v("ill_believe"); done("believed you about " .. who.name .. " (their friendship -8)")
                    else addFriend(c, -1); v("ill_doubt"); done("doubted what you said of " .. who.name) end
                else
                    if trust >= 0 then
                        pcall(function() c.lord:changeRelations(who.pawn, 6.0) end)
                        if opinion >= 25 then addFriend(c, 2); v("well_agree") else v("well_noted") end
                        done("heard your good word for " .. who.name .. " (their friendship +6)")
                    else v("well_doubt"); done("doubted your good word for " .. who.name) end
                end
                st.said[memo] = c.day
            end
        end
    end

    -- ---- silver
    if has.dd_gift then
        local n = q.gift or 0
        cameShort("gift", n)
        if n <= 0 then promisedNothing("gift", "a gift")
        elseif c.tags.at_war or insulted and t.pride >= 0.7 then
            giveSilver(c.me, n); v("r_gift_refused"); done("sent your " .. n .. " silver back")
        else
            local recent = 0
            for _, d in ipairs(st.gifts) do if c.day - d < 120 then recent = recent + 1 end end
            local gain = 6 * math.sqrt(n / 25) * (0.8 + 0.5 * t.greed) * (0.5 ^ recent) * CONFIG.GIFT_STRENGTH
            gain = clamp(math.floor(gain + 0.5), 1, 30)
            giveSilver(c.lord, n); addFriend(c, gain)
            st.gifts[#st.gifts + 1] = c.day
            while #st.gifts > 12 do table.remove(st.gifts, 1) end
            v(recent >= 2 and "r_gift_tired" or n < 15 and "r_gift_small" or t.pride >= 0.6 and "r_gift_proud" or "r_gift_warm")
            done("accepted your gift of " .. n .. " silver")
        end
    end
    if has.dd_feast then
        local n = q.feast or 0
        cameShort("feast", n)
        if n <= 0 then promisedNothing("feast", "a feast")
        elseif insulted or c.tags.at_war or c.friend < -20 then giveSilver(c.me, n); v("feast_no"); done("declined your feast")
        elseif st.lastFeast and (c.day - st.lastFeast) < 360 then giveSilver(c.me, n); v("feast_soon"); done("feasted with you too lately")
        elseif n < 20 then giveSilver(c.me, n); v("feast_poor"); done("thought your feast too poor")
        else
            local gain = clamp(math.floor(5 * math.sqrt(n / 20) * (0.7 + 0.6 * t.warmth) * CONFIG.GIFT_STRENGTH + 0.5), 2, 20)
            addFriend(c, gain); st.lastFeast = c.day                 -- the silver is spent on the table: nobody gets it
            v(t.pride >= 0.6 and "feast_proud" or "feast_yes"); done("feasted at your hall (" .. n .. " silver)")
        end
    end
    if has.dd_loan then
        local n = amountIn(has, "dd_loan") or 0
        local trust = c.friend + (honour - 50) / 2
        if st.loan then v("loan_already")
        elseif honour < 30 then v("loan_no_name"); done("would not lend to your name")
        elseif n <= 0 or trust < 10 or insulted or (st.defiant and (c.day - st.defiant) < 180) then addFriend(c, -1); v("loan_no_cool"); done("refused you a loan")
        else
            local can = math.min(n, round10(purse(c) * 0.5))
            if can < 20 then v("r_silver_no_kind"); done("had nothing to lend")
            else
                payPlayer(c, can)
                st.loan = { amount = can, owed = math.ceil(can * (1 + CONFIG.LOAN_INTEREST)), due = c.day + CONFIG.LOAN_DAYS, day = c.day }
                changeTags(c, { "dd_debt" }, {})
                if can < n then written("I can lend you {n} silver, no more, on the same terms.", { n = can }) else v("loan_yes") end
                done("lent you " .. can .. " silver (" .. st.loan.owed .. " to repay within " .. CONFIG.LOAN_DAYS .. " days)")
            end
        end
    end
    if has.dd_repay then
        local loan = st.loan
        if not loan then v("repay_none"); changeTags(c, {}, { "dd_debt" })
        elseif payLord(c, loan.owed) then
            local late = c.day > loan.due
            -- a debt honoured adds to a good name only when it was a real debt: 50 silver or more, held two months or more
            local real = (loan.amount or 0) >= 50 and (c.day - (loan.day or c.day)) >= 60
            addFriend(c, loan.defaulted and 10 or late and 2 or real and 5 or 1)
            goodName(c, loan.defaulted and 10 or late and 3 or real and 10 or 1)
            v(late and "repay_late" or "repay_thanks")
            done("was repaid " .. loan.owed .. " silver" .. (late and ", late" or ""))
            st.loan = nil
            changeTags(c, {}, { "dd_debt" })
        else v("r_empty_purse"); done("found your purse empty") end
    end
    if has.dd_backing then
        local s = q.backing or 0
        cameShort("backing", s)
        if s <= 0 then promisedNothing("backing", "his voice at court")
        elseif c.friend < -20 or insulted or c.tags.at_war then
            giveSilver(c.me, s); v("r_backing_no"); done("refused to back your claims")
        else
            local rate = voicePrice(c)                                                  -- silver for one point of influence
            local gain = math.min(math.floor(s / rate), math.floor(influenceOf(c.lord) * 0.5), 100)
            if gain < 5 then giveSilver(c.me, s); v("r_backing_small"); done("found the sum too small to back you")
            else
                local cost = math.min(s, math.ceil(gain * rate / 5) * 5)                -- what is not needed comes back
                giveSilver(c.lord, cost); giveSilver(c.me, s - cost)
                giveInfluence(c.me, gain); giveInfluence(c.lord, -gain)
                addFriend(c, 2)
                written("You shall have my voice at court. I have spoken for you: {gain} influence, for {n} silver.", { gain = gain, n = cost })
                done("backed your claims: " .. gain .. " influence for " .. cost .. " silver" .. (cost < s and (" (" .. (s - cost) .. " sent back)") or ""))
            end
        end
    end
    if has.dd_sell_voice then
        local n = q.voice or 0
        if n <= 0 then v("voice_empty")                            -- nothing was taken (an old letter, or no influence): audit D40
        elseif c.friend < -20 or insulted or c.tags.at_war then giveInfluence(c.me, n); v("voice_no"); done("had no use for your voice at court")
        else
            -- silver for one point of influence: never more than three fifths of what the same lord charges for a point,
            -- so that buying a voice and selling it back is never a way to make silver
            local rate = math.min(clamp(1.5 + c.friend / 100 - 0.8 * t.greed, 0.6, 2.5), voicePrice(c) * 0.6)
            local sum = math.min(math.floor(n * rate), round10(purse(c) * 0.5))
            if sum < 10 then giveInfluence(c.me, n); v("voice_small"); done("thought your voice worth too little")
            else
                local used = math.min(n, math.ceil(sum / rate))                        -- what the lord cannot pay for comes back
                payPlayer(c, sum); giveInfluence(c.lord, used); giveInfluence(c.me, n - used)
                written("Your voice is welcome at court. Here is {n} silver for it.", { n = sum })
                done("bought " .. used .. " of your influence for " .. sum .. " silver" .. (used < n and (" (" .. (n - used) .. " returned)") or ""))
            end
        end
    end
    -- the game's own plain request for silver (with the threat it is the game's own forced answer: left alone)
    local asked = amountIn(has, "need_silver")
    if asked and not has.threat_silver then
        local score = c.friend / 100 - (insulted and 0.3 or 0) + (honour - 50) / 200 + ((st.wary and (c.day - st.wary) < 180) and 0.1 or 0)
        local have = purse(c)
        if st.lastAsk and (c.day - st.lastAsk) < 60 then
            addFriend(c, -3); v("r_silver_again"); done("is tired of being asked for silver")
        elseif asked <= have * 0.25 and score >= 0.3 then
            payPlayer(c, asked); addFriend(c, -2)
            written("You shall have it. {n} silver goes with this letter.", { n = asked })
            done("sent you the " .. asked .. " silver you asked for")
        else
            local offer = round10(asked * clamp(0.3 + 0.5 * score - 0.3 * t.greed, 0.15, 0.8))
            offer = math.min(offer, round10(have * 0.4))
            if score >= -0.1 and offer >= 10 then
                st.open = { kind = "counter", amount = offer, asked = asked, day = c.day }
                written("That is more than I can spare. I can send you {n} silver.", { n = offer })
                v("m_offer")
                done("offered " .. offer .. " silver instead of " .. asked)
            else
                addFriend(c, -2); v(t.warmth >= 0.5 and "r_silver_no_kind" or "r_silver_no_cool"); done("refused you silver")
            end
        end
        st.lastAsk = c.day
    end

    -- ---- oaths, threats, kin
    if has.dd_pact then
        if pactOn(c) then v("r_pact_already")
        else
            local score = pactScore(c, insulted)
            if score >= 15 then sealPact(c); v("r_pact_yes"); done("swore peace for " .. CONFIG.PACT_DAYS .. " days")
            elseif score >= -20 then
                local price = math.max(30, round10(40 + 120 * t.greed))
                st.open = { kind = "pact_price", amount = price, day = c.day }
                written("Oaths are easily sworn. Send {n} silver as surety and you shall have my word.", { n = price })
                v("m_terms")
                done("wants " .. price .. " silver as surety for an oath of peace")
            else addFriend(c, -2); v("r_pact_no"); done("refused an oath of peace") end
        end
    end
    if has.dd_warn then
        local bold = t.pride >= 0.6 or (t.pride > 0.4 and unit(c.name, "bold") >= 0.5)
        if bold then st.defiant = c.day; st.wary = nil; addFriend(c, -10); v("warn_defiant"); done("defied your warning")
        else st.wary = c.day; st.defiant = nil; v("warn_wary"); done("grew wary of you") end
    end
    if has.dd_kin then
        local dowry = q.dowry or 0
        local need = round10(150 + 200 * t.greed)
        cameShort("dowry", dowry)
        -- no dowry left the treasury (an old letter, or an empty treasury): nothing is "returned" (audit D40)
        if dowry <= 0 then promisedNothing("dowry", "a marriage tie")
        elseif st.kin then giveSilver(c.me, dowry); v("kin_already")
        elseif honour < 40 or (st.oathbreaker and (c.day - st.oathbreaker) < 720) then giveSilver(c.me, dowry); v("kin_name"); done("would not join houses with your name")
        elseif c.friend < 40 or insulted or c.tags.at_war then giveSilver(c.me, dowry); addFriend(c, -2); v("kin_cold"); done("refused a marriage tie")
        elseif dowry < need then
            giveSilver(c.me, dowry)
            written("A dowry of {n} silver would be nearer the mark. Yours is returned.", { n = need })
            done("wants a dowry of " .. need .. " silver")
        else
            giveSilver(c.lord, dowry)
            st.kin = c.day
            if st.surety then payPlayer(c, st.surety); done("returned your surety of " .. st.surety .. " silver"); st.surety = nil end   -- kin need no surety
            sealPact(c, true); changeTags(c, { "dd_kin" }, {})
            addFriend(c, 15); goodName(c, 5)
            v("kin_yes"); done("joined houses with you (dowry " .. dowry .. " silver)")
        end
    end
    if has.dd_renounce then
        if st.kin then v("renounced_kin")
        elseif pactOn(c) then
            st.pactUntil = nil; st.oathbreaker = c.day
            changeTags(c, {}, { "peace_treaty", "dd_pact" })
            addFriend(c, -30); goodName(c, -20); ripple(c, -30)
            local kept = st.surety; st.surety = nil                  -- a surety is forfeit with the oath it stood for
            v("renounced")
            -- the forfeit is said in his answer, with the sum (it was the Mod page's secret before: audit D18)
            if kept then written("Your surety of {n} silver stays with me. It was the pledge of the oath you have broken.", { n = kept }) end
            done("called you oathbreaker" .. (kept and (" and kept your surety of " .. kept .. " silver") or ""))
        else v("renounced_none"); changeTags(c, {}, { "dd_pact" }) end
    end

    -- ---- greetings
    if has.welcome or has.welcome_positive then
        addFriend(c, 3); v(t.warmth >= 0.45 and "r_greet_warm" or "r_greet_cool"); done("answered your greeting")
    elseif has.welcome_bad or has.welcome_negative then
        if t.pride >= 0.5 then addFriend(c, -5); v("r_greet_rude_proud") else v("r_greet_rude_meek") end
        done("answered your rude greeting")
    end
    if has.welcome_response_to_hildebolt_negative then
        addFriend(c, -15); v("r_hild_cold"); done("took your answer as an insult")
    elseif has.welcome_response_to_hildebolt_positive then
        addFriend(c, 10); v("r_hild_pleased"); done("was pleased by your answer")
    end

    -- nothing is waiting on an answer any more: the player may ask again. (A gift the lord sent waits on no
    -- answer and never set the tag, so it must not hold it either: it used to, for up to 90 days.)
    -- (After the game's own threat the tag is the game's business and is left as it is.)
    if not has.threat_silver and (not st.open or st.open.kind == "gift") then changeTags(c, {}, { PENDING_TAG }) end
    syncTags(c)
    return say, did
end

-- ---------------------------------------------------------------- what a lord does unasked (looked at once a game day)
-- Returns a list of letters to send: { say = { rows }, what = "for the log" }.
local function affairsOf(c)
    local st, t, out = c.st, c.t, {}
    -- (a line that could not be made is left out, and the lines after it are still sent)
    local function letter(what, ...)
        local say = {}
        for i = 1, select("#", ...) do local n = select(i, ...); if n then say[#say + 1] = n end end
        out[#out + 1] = { say = say, what = what }
    end
    local function written(tpl, args) local text = fill(tpl, args); if c.gen then return c.gen(text) end return genLine(text, tpl, args) end
    local insulted = st.insulted ~= nil and (c.day - st.insulted) < 360
    syncTags(c)

    -- an oath of peace that war has made void: no honour in it for anyone, and a surety goes back
    if st.pactUntil and c.tags.at_war and not st.kin then
        st.pactUntil = nil
        changeTags(c, {}, { "peace_treaty", "dd_pact" })
        local back = st.surety; st.surety = nil
        if back then
            payPlayer(c, back)
            letter("held the oath of peace void in war and returned your surety of " .. back .. " silver",
                written("There is war between us, and no oath left to keep. Your surety of {n} silver is returned: I hold nothing of yours.", { n = back }))
        end
    end
    -- an oath of peace that has run out
    if st.pactUntil and c.day >= st.pactUntil and not st.kin then
        st.pactUntil = nil
        changeTags(c, {}, { "peace_treaty", "dd_pact" })
        goodName(c, 10)                                            -- an oath kept to its end
        local back = st.surety; st.surety = nil
        if back then
            payPlayer(c, back)
            letter("the oath of peace has run its course; your surety of " .. back .. " silver came back", pick(c, "r_pact_over"),
                written("You kept your word, and I keep mine. Your surety of {n} silver is returned.", { n = back }))
        else letter("the oath of peace has run its course", pick(c, "r_pact_over")) end
    end
    -- the player's debt (in a war between the two no days are counted against it)
    local loan = st.loan
    if loan and c.tags.at_war then
        local days = c.day - (loan.warDay or c.day)
        if days > 0 then loan.due = loan.due + days end
        loan.warDay = c.day
    elseif loan then
        loan.warDay = nil
        if not loan.reminded and c.day >= loan.due - 30 and c.day < loan.due then
            loan.reminded = true
            letter("reminded you of your debt of " .. loan.owed .. " silver", pick(c, "loan_remind"))
        elseif not loan.demanded and c.day >= loan.due then
            loan.demanded = true
            addFriend(c, -5)
            letter("demanded the " .. loan.owed .. " silver you owe", written("The year is out. You owe me {n} silver, and I expect it.", { n = loan.owed }))
        elseif not loan.defaulted and c.day >= loan.due + 45 then
            loan.defaulted = true
            addFriend(c, -25); goodName(c, -25); ripple(c, -25)
            letter("declared you a defaulter", pick(c, "loan_default"))
        end
    end
    -- the lord's own debt to the player
    local owes = st.owesYou
    if owes and c.day >= owes.due then
        st.owesYou = nil
        payPlayer(c, owes.amount)
        letter("repaid you " .. owes.amount .. " silver", written("As I promised: {n} silver, with my thanks.", { n = owes.amount }))
    end
    -- A matter the player never answered lapses, and the silence costs friendship: the lord says so in a letter.
    -- (Not while an answer of the player's is still on its way to him.)
    local open = st.open
    if open and (c.day - (open.day or c.day)) > CONFIG.ANSWER_WITHIN_DAYS and #st.queue == 0 then
        local k = open.kind
        local cost, key, what = 0, nil, nil
        if k == "ask" then cost, key, what = -8, "lapse_ask", "his request for a loan"
        elseif k == "oath" then cost, key, what = -5, "lapse_oath", "his offer of an oath of peace"
        elseif k == "demand" then cost, key, what = -10, "lapse_demand", "his demand for an apology"; st.insulted = c.day   -- silence is taken for a second insult
        elseif k == "gift" then cost, key, what = -4, "lapse_gift", "his gift (no thanks were sent)"
        elseif k == "counter" or k == "final" then cost, key, what = -2, "lapse_offer", "his offer of silver"
        elseif k == "amends" or k == "pact_price" then cost, key, what = -3, "lapse_terms", "his terms" end
        if cost ~= 0 then addFriend(c, cost) end
        if k == "demand" then ripple(c, -5) end                      -- and he tells his friends
        st.open = nil
        changeTags(c, {}, { PENDING_TAG })
        if key then letter("took your silence ill: " .. what .. " went unanswered", pick(c, key)) end
    end

    -- A calamity in the player's lands (told by the weather feature): a friend sends aid or a kind word, a rival
    -- mocks, and a lord whose own lands the same weather struck may ask to borrow. Once per lord and calamity.
    local cal = c.L.calamity
    if CONFIG.LORDS_WRITE and type(cal) == "table" and cal.id and st.calamity ~= cal.id and (c.day - (tonumber(cal.day) or c.day)) <= 40
        and not c.traits.bandit and not c.tags.at_war and c.tags.acquainted and #out == 0 and not st.open and #st.queue == 0 then
        st.calamity = cal.id
        local what, sev = tostring(cal.what or "the storm"), clamp(tonumber(cal.sev) or 1, 1, 3)
        if c.friend >= 30 then
            local sum = math.min(round10(10 + 20 * sev * (1.2 - t.greed)), round10(purse(c) * 0.15))
            if sum >= 10 then
                payPlayer(c, sum)
                st.lastGiftSent = c.day
                st.open = { kind = "gift", day = c.day }
                letter("sent " .. sum .. " silver in aid after " .. what,
                    written("I have heard what {what} did to your people. Take these {n} silver toward the rebuilding, and say no more of it.", { what = what, n = sum }), pick(c, "m_gift"))
            else letter("sent his sympathy after " .. what, pick(c, "w_condole")) end
        elseif c.friend >= 5 then
            if sev >= 2 and not st.owesYou and (c.day - (st.lastNeed or -100000)) > 120 and unit(c.name, "calamity" .. cal.id) < 0.4 then
                st.lastNeed = c.day
                local sum = round10(30 + 30 * sev * unit(c.name, "need" .. cal.id))
                st.open = { kind = "ask", amount = sum, day = c.day }
                changeTags(c, { PENDING_TAG }, {})
                letter("asked you to lend " .. sum .. " silver: " .. what .. " struck his lands too",
                    written("I am in no better case than you: {what} has not spared my lands either, and my barns stand empty. Lend me {n} silver and you will not find me ungrateful.", { what = what, n = sum }),
                    pick(c, "m_ask"))
            else letter("sent his sympathy after " .. what, pick(c, "w_condole")) end
        elseif c.friend <= -20 or (t.pride >= 0.6 and c.friend < 0) then
            letter("mocked your misfortune after " .. what, pick(c, "w_gloat"))
        end
        if #out > 0 then return out end
    end

    -- a letter of the lord's own, now and then
    if not CONFIG.LORDS_WRITE or c.traits.bandit or c.tags.at_war or not c.tags.acquainted then return out end
    if st.nextWrite == nil then st.nextWrite = c.day + 20 + hash(c.name .. "first") % 60 end
    if c.day < st.nextWrite or st.open or #st.queue > 0 or #out > 0 then return out end
    local roll = unit(c.name, "write" .. c.day)
    st.nextWrite = c.day + math.floor(CONFIG.WRITE_EVERY_DAYS * (0.6 + 0.8 * unit(c.name, "next" .. c.day)))
    local function since(day) return day and (c.day - day) or 100000 end
    -- Courtesies the player never answered (any letter from the player since counts as an answer): each one cools
    -- him a little and he says so; after two he writes no more courtesies until the player writes.
    local noted = nil
    -- (< 2, was < 3: after the second he writes no courtesy, so a third count charged the second one twice: audit D38)
    if st.lastCourtesy ~= nil and (st.lastHeard or -1) < st.lastCourtesy and (st.unanswered or 0) < 2 then
        st.unanswered = (st.unanswered or 0) + 1
        addFriend(c, -2)
        noted = pick(c, "silence_noted")
        if st.unanswered == 2 then event(c.L, c.day, c.name, "stopped writing to you as a friend: his letters went unanswered (friendship -2)") end
    end
    local cold = (st.unanswered or 0) >= 2
    -- (the courtesy says that a word back is looked for: its silence costs friendship as above, audit D38)
    local function courtesy(what, key) if not cold then st.lastCourtesy = c.day; letter(what, pick(c, key), pick(c, "courtesy_reply")) end end
    if insulted and t.pride >= 0.5 and not st.demandedApology and c.friend < 0 then
        -- a proud lord does not let an insult lie
        st.demandedApology = c.day
        st.open = { kind = "demand", day = c.day }
        changeTags(c, { PENDING_TAG }, {})                           -- an answer is awaited: the letter screen offers the answers, not new business
        letter("demanded that you take back your insult", pick(c, "demand"), pick(c, "m_demand"))
    elseif c.friend <= -30 then
        letter("sent you a taunt", pick(c, "taunt"))
    elseif cold then
        -- an ignored lord asks nothing and wishes nothing
    elseif c.friend >= 40 then
        local sum = math.min(round10(10 + 40 * (1 - t.greed) * roll), round10(purse(c) * 0.1))
        if not pactOn(c) and since(st.lastOathOffer) > 400 then
            st.lastOathOffer = c.day
            st.open = { kind = "oath", day = c.day }
            changeTags(c, { PENDING_TAG }, {})
            letter("offered you an oath of peace", pick(c, "offer_oath"), pick(c, "m_oath"))
        elseif sum >= 10 and since(st.lastGiftSent) > 240 then
            st.lastGiftSent = c.day
            payPlayer(c, sum)
            st.open = { kind = "gift", day = c.day }
            letter("sent you a gift of " .. sum .. " silver", written("The year has been kind to me. Take these {n} silver, as between friends.", { n = sum }), pick(c, "m_gift"))
        else courtesy("sent you good wishes", "season") end
    elseif c.friend >= 5 then
        -- a lord in need asks a friend, but not while still in debt to that friend, and not every season
        if roll < 0.45 and not st.owesYou and since(st.lastNeed) > 300 then
            st.lastNeed = c.day
            local sum = round10(30 + 70 * unit(c.name, "need" .. c.day))
            -- (reasons that hold in any month: the letter can come at any time of year)
            local reasons = { "A murrain has taken half my herds. Lend me {n} silver and you will not find me ungrateful.",
                "My mill has burned, and must be built anew. Lend me {n} silver and you will not find me ungrateful.",
                "The floods have taken a bridge I cannot do without. Lend me {n} silver and you will not find me ungrateful.",
                "My church roof has fallen in, and the bishop will not wait. Lend me {n} silver and you will not find me ungrateful.",
                "Thieves have emptied my tithe barn. Lend me {n} silver and you will not find me ungrateful.",
                "The king has called on me for scutage, and at short notice. Lend me {n} silver and you will not find me ungrateful." }
            local why = reasons[1 + hash(c.name .. c.day) % #reasons]
            st.open = { kind = "ask", amount = sum, day = c.day }
            changeTags(c, { PENDING_TAG }, {})
            letter("asked you to lend " .. sum .. " silver", written(why, { n = sum }), pick(c, "m_ask"))
        else courtesy("sent you good wishes", "season") end
    elseif roll < 0.5 then
        courtesy("sent you a cool word", "season_cool")
    end
    -- the silence he noticed goes at the head of whatever he writes now
    if noted then
        if #out > 0 then
            table.insert(out[#out].say, 1, noted)
            out[#out].what = out[#out].what .. ", and noted that you never answered his last letter"
        else event(c.L, c.day, c.name, "took it ill that his last letter went unanswered (friendship -2)") end
    end
    return out
end
-- the same, with the tags brought in step afterwards: a matter opened today has its answers on offer today
local function affairs(c)
    local out = affairsOf(c)
    syncTags(c)
    return out
end

-- ---------------------------------------------------------------- the letter screen's "Current relations"
-- What the game has (read live 2026-11-30): letterCreator_C has relations_VB holding the label "Current
-- relations", a "not acquainted" text, and a row (HorizontalBox_2: an icon and relations_txt) whose text the game
-- fills with the friendship but which it leaves collapsed: in the unmodded game every friendship stays 0 (corrected
-- 2026-12-13 from the game's code, untested in play: it can rise, with a letter whose paragraphs' relations sum
-- is above 0, and it never falls). That row
-- is shown here, with a word for the number, and a tooltip with what stands between the player and the lord.
local LETTER_UI = "/Game/UI/Diplomacy/letterCreator.letterCreator_C"
local function relationWord(f)
    return tr(f >= 60 and "devoted" or f >= 30 and "friendly" or f >= 10 and "cordial" or f > -10 and "indifferent"
        or f > -30 and "cool" or f > -60 and "hostile" or "bitter")
end
local function openText(o)
    if not o then return nil end
    local a = { n = tostring(o.amount), asked = tostring(o.asked) }
    return o.kind == "counter" and tr("an offer of {n} silver (you asked {asked})", a)
        or o.kind == "final" and tr("a last offer of {n} silver", a)
        or o.kind == "amends" and tr("{n} silver asked to forgive an insult", a)
        or o.kind == "pact_price" and tr("{n} silver asked as surety for an oath of peace", a)
        or o.kind == "ask" and tr("a request to lend {n} silver", a)
        or o.kind == "oath" and tr("an offer of an oath of peace")
        or o.kind == "demand" and tr("a demand that you take back an insult")
        or o.kind == "gift" and tr("a gift you may give thanks for")
        or tostring(o.kind)
end
local function dressLetterScreen(w)
    if not CONFIG.SHOW_RELATIONS or not valid(w) then return end
    local lord = w.recipientPawn
    if not valid(lord) then return end
    local me = Bridge.playerPawn and Bridge.playerPawn() or (pawns())
    if not valid(me) then return end
    if not tagsOf(me, lord).acquainted then return end              -- the game's own "not acquainted" stands
    local txt = w.relations_txt
    if not valid(txt) then return end
    local f = math.floor(friendOf(me, lord) + 0.5)
    local want = (f > 0 and "+" or "") .. f .. "  (" .. relationWord(f) .. ")"
    local okc, cur = pcall(function() return txt:GetText():ToString() end)
    if not okc or cur ~= want then txt:SetText(FText(want)) end
    local row = txt:GetParent()
    if valid(row) and row:GetVisibility() == 1 then row:SetVisibility(4) end   -- collapsed by the game: shown (not hit-testable itself)
    -- the tooltip: character, good name, what is waiting, what is on its way
    local tip = { tr("Friendship: {n} ({word}). The scale runs from -100 to 100.", { n = (f > 0 and "+" or "") .. f, word = relationWord(f) }) }
    pcall(function()
        local name, day = lordName(lord), today() or 0
        local L = levelData(Bridge.levelName())
        local st = lordState(L, name)
        local traits = traitsOf(lord)
        tip[#tip + 1] = tr("{name} is {temper}.", { name = name, temper = temperWords(temper(name, traits)) })
        tip[#tip + 1] = tr("Your good name among the lords: {n} of 100.", { n = nameOf(L) })
        if st.open then tip[#tip + 1] = tr("Waiting on your answer: {what}.", { what = openText(st.open) }) end
        -- how long each thing still lasts, in game days ("days left: 12" reads right for any number, in any language)
        if #st.queue > 0 then
            local soon = nil
            for _, q in ipairs(st.queue) do
                local d = type(q) == "table" and tonumber(q.due) or nil
                if d and (not soon or d < soon) then soon = d end
            end
            local left = (soon and day > 0) and (soon - day) or 0
            if left > 0 then tip[#tip + 1] = tr("His answer to your letter is on its way (days left: {d}).", { d = left })
            else tip[#tip + 1] = tr("His answer to your letter is on its way.") end
        end
        if st.pactUntil and day < st.pactUntil then
            if st.kin then tip[#tip + 1] = tr("Your houses are joined by marriage.")
            else tip[#tip + 1] = tr("Oath of peace between you (days left: {d}).", { d = st.pactUntil - day }) end
        end
        if st.loan then
            local left = (tonumber(st.loan.due) or day) - day
            if day > 0 and left >= 0 then tip[#tip + 1] = tr("You owe him {n} silver (days left: {d}).", { n = st.loan.owed, d = left })
            elseif day > 0 then tip[#tip + 1] = tr("You owe him {n} silver, and it is overdue.", { n = st.loan.owed })
            else tip[#tip + 1] = tr("You owe him {n} silver.", { n = st.loan.owed }) end
        end
        if st.owesYou then
            local left = (tonumber(st.owesYou.due) or day) - day
            if day > 0 and left >= 0 then tip[#tip + 1] = tr("He owes you {n} silver (days left: {d}).", { n = st.owesYou.amount, d = left })
            else tip[#tip + 1] = tr("He owes you {n} silver.", { n = st.owesYou.amount }) end
        end
        if (st.unanswered or 0) >= 1 then tip[#tip + 1] = tr("His last letter to you went unanswered.") end
        -- a courtesy of his still waiting for any letter of yours: what its silence costs (audit D38)
        if st.lastCourtesy ~= nil and (st.lastHeard or -1) < st.lastCourtesy and (st.unanswered or 0) < 2 then
            tip[#tip + 1] = tr("He wrote to you in courtesy: if no letter of yours reaches him before he writes again, you lose {n} friendship.", { n = 2 })
        end
    end)
    local text = table.concat(tip, "\n")
    S.tips = S.tips or {}
    local key = tostring(w:GetFullName())
    if valid(row) and S.tips[key] ~= text then
        pcall(function() row:SetToolTipText(FText(text)) end)
        S.tips[key] = text
    end
end
local function sweepLetterScreens()
    for _, w in ipairs(FindAllOf("letterCreator_C") or {}) do pcall(dressLetterScreen, w) end
end
Bridge.diplomacyLetterScreen = sweepLetterScreens
local function hookLetterScreen()
    if S.uiHooked or S.uiHookError or not CONFIG.SHOW_RELATIONS then return end
    if not valid(StaticFindObject(LETTER_UI .. ":setRecipient")) then return end       -- loaded once the game has built the screen
    local ok, e = pcall(function()
        for _, fn in ipairs({ "setRecipient", "updateAvailableParagraphs" }) do
            RegisterHook(LETTER_UI .. ":" .. fn, function(self)
                pcall(function()                                          -- nothing in a hook may ever throw into the game
                    if Bridge.featureOn and not Bridge.featureOn("diplomacy") then return end   -- switched off (a game update): hooks stay registered
                    Bridge.after(150, function() if Bridge.diplomacyLetterScreen then Bridge.diplomacyLetterScreen() end end)   -- game thread
                end)
            end)
        end
    end)
    if ok then S.uiHooked = true else S.uiHookError = tostring(e) end
end

-- ---------------------------------------------------------------- switched off (audit D41, 2026-12-06)
-- Off (ENABLED or SEND): no letter is answered, and "nothing changes hands". So what left the treasury with a letter
-- still waiting for its answer comes back, as on the error path, and that letter is dropped (it was seen, so it is
-- not answered later either). Letters that took nothing wait as before. The Mod page's log says what came back.
local function refundQueued(me, L, day)
    if not valid(me) then me = Bridge.playerPawn and Bridge.playerPawn(true) end
    if not valid(me) then return end
    day = day or today()
    if not day then return end
    L = L or levelData(Bridge.levelName())
    for name, st in pairs(L.lords) do
        if type(st) == "table" and type(st.queue) == "table" then
            for i = #st.queue, 1, -1 do
                local q = st.queue[i]
                if type(q) == "table" then
                    local silver = (q.gift or 0) + (q.feast or 0) + (q.backing or 0) + (q.dowry or 0)
                    local voice = q.voice or 0
                    if silver > 0 or voice > 0 then
                        if silver > 0 then giveSilver(me, silver) end
                        if voice > 0 then giveInfluence(me, voice) end
                        table.remove(st.queue, i)
                        event(L, day, name, tr("will not answer your letter while letters are switched off; what you sent with it came back ({silver} silver, {voice} influence)",
                            { silver = silver, voice = voice }))
                    end
                end
            end
        end
    end
    if S.dirty then save() end
end

-- ---------------------------------------------------------------- every few seconds
local function tick()
    if not CONFIG.ENABLED then
        -- (looked at now and then, not every tick: it finds the player's pawn)
        S.offTicks = (S.offTicks or 0) + 1
        if S.offTicks % 10 == 1 then pcall(refundQueued) end
        return
    end
    S.offTicks = nil
    S.ticks = (S.ticks or 0) + 1
    pcall(hookLetterScreen)
    pcall(sweepLetterScreens)
    if S.ticks % 2 == 1 then return end                       -- mail is looked at every six seconds
    local me, lords = pawns()
    local meName = me and me:GetFullName() or "no game"
    -- the lords of this game, so that the rows that speak of them can be made (kept for good: see catalogue)
    local list = {}
    if me then
        local cat, fresh = catalogue(), false
        for _, p in ipairs(lords) do
            local name, traits = lordName(p), traitsOf(p)
            list[#list + 1] = { pawn = p, name = name, traits = traits }
            if not traits.bandit and name ~= "?" and cat.lords[keyOf(name)] ~= name then cat.lords[keyOf(name)] = name; fresh = true end
        end
        if fresh then saveCatalogue(); S.rowsOk = false end
    end
    -- The paragraphs first, wherever we are (the main menu included): a save can hold letters made of them,
    -- so they should be in the table as early as the table exists. Checked again for every newly loaded game.
    if CONFIG.BUILD_ROWS and (not S.rowsOk or S.rowsWorld ~= meName or S.ticks % 200 == 0) then
        local ok, done, why = pcall(ensureRows)
        if not ok then S.rowsOk = false; S.rowError = tostring(done)
        elseif not done then S.rowsOk = false; S.rowError = why
        else S.rowError = nil; S.rowsWorld = meName end
    end
    local day = today()
    if not day or not me or #list == 0 then return end
    local level = Bridge.levelName()
    local L = levelData(level)
    if not CONFIG.SEND then pcall(refundQueued, me, L, day) end         -- lords do not answer: what a waiting letter carried comes back (D41)
    if not (CONFIG.SEND and S.rowsOk) then if S.dirty then save() end return end

    S.affairsDay = S.affairsDay or {}
    for _, lo in ipairs(list) do
        pcall(function()
            local lord, name = lo.pawn, lo.name
            local st = lordState(L, name)
            -- new mail: notice it, take what was sent with it, and set the day the answer will arrive
            -- (a lord never empties his inbox, so reading every letter in it every time grew with the game: it is
            -- read in full only when its length has changed, and once a minute whatever it says)
            S.boxN = S.boxN or {}
            local okn, boxN = pcall(function() return #lord.InBox end)
            local full = not okn or S.boxN[name] ~= boxN or S.ticks % 20 == 0
            local mail = full and mailFromMe(lord, meName) or {}
            if full and okn then S.boxN[name] = boxN end
            for _, m in ipairs(mail) do
                if not st.seen[m.guid] then
                    st.seen[m.guid] = day
                    S.dirty = true
                    -- any letter from the player answers the lord's courtesies
                    if (tonumber(m.day) or 0) > (st.lastHeard or -1) then st.lastHeard = tonumber(m.day) or day end
                    if st.lastCourtesy == nil or st.lastHeard >= st.lastCourtesy then st.unanswered = nil end
                    local fresh = (day - m.day) <= 30
                    if fresh or CONFIG.ANSWER_OLD_LETTERS then
                        local has = parts(m.ids)
                        local q = { guid = m.guid, ids = m.ids }
                        if fresh then
                            -- silver named in the letter leaves the treasury now: gift, feast, backing, dowry, in that order
                            local left = math.max(0, silverOf(me))
                            for _, pair in ipairs({ { "dd_gift", "gift" }, { "dd_feast", "feast" }, { "dd_backing", "backing" }, { "dd_kin", "dowry" } }) do
                                local named = amountIn(has, pair[1]) or 0
                                local take = math.min(named, left)
                                if named > 0 then q.named = q.named or {}; q.named[pair[2]] = named end   -- what the letter promised, for the answer
                                if take > 0 then q[pair[2]] = take; left = left - take end
                            end
                            local total = math.max(0, silverOf(me)) - left
                            if total > 0 then giveSilver(me, -total) end
                            local voice = math.min(amountIn(has, "dd_sell_voice") or 0, influenceOf(me))
                            if voice > 0 then q.voice = voice; giveInfluence(me, -voice) end
                        end
                        local span = math.max(0, CONFIG.COURIER_DAYS_MAX - CONFIG.COURIER_DAYS_MIN)
                        q.due = day + CONFIG.COURIER_DAYS_MIN + (hash(m.guid) % (span + 1))
                        st.queue[#st.queue + 1] = q
                        S.noticed = (S.noticed or 0) + 1
                    end
                end
            end
            S.prunedOn = S.prunedOn or {}                         -- (once a game day per lord is enough)
            if full and S.prunedOn[name] ~= day then S.prunedOn[name] = day; pruneSeen(st, mail) end   -- (only with the inbox read in full)
            local due = false
            for _, q in ipairs(st.queue) do if type(q) == "table" and day >= (tonumber(q.due) or 0) then due = true end end
            local daily = S.affairsDay[name] ~= day
            if not due and not daily then return end
            local others = {}
            for _, o in ipairs(list) do if o.name ~= name then others[#others + 1] = o end end
            local function context(seed)
                return { me = me, lord = lord, name = name, traits = lo.traits, t = temper(name, lo.traits), st = st, L = L, day = day,
                    friend = friendOf(me, lord), tags = tagsOf(me, lord), seed = seed, others = others }
            end
            local function send(c, say, what)
                if #say == 0 then return end
                local sent = pcall(function() lord:sendLetter(me, names(say)) end)
                S.sent = (S.sent or 0) + (sent and 1 or 0)
                if c.friendChange and c.friendChange ~= 0 then what = what .. " (friendship " .. (c.friendChange > 0 and "+" or "") .. c.friendChange .. ")" end
                if c.nameChange and c.nameChange ~= 0 then what = what .. " (your good name " .. (c.nameChange > 0 and "+" or "") .. c.nameChange .. ")" end
                event(L, day, name, what)
            end
            -- answers that are due
            for i = #st.queue, 1, -1 do
                local q = st.queue[i]
                if type(q) == "table" and day >= (tonumber(q.due) or 0) then
                    table.remove(st.queue, i)
                    S.dirty = true
                    local c = context(q.guid)
                    local ok, say, did = pcall(answer, c, q)
                    if not ok then
                        -- the answer could not be worked out: what left the treasury with the letter comes back
                        S.answerError = tostring(say)
                        local silver = (q.gift or 0) + (q.feast or 0) + (q.backing or 0) + (q.dowry or 0)
                        if silver > 0 then giveSilver(me, silver) end
                        if (q.voice or 0) > 0 then giveInfluence(me, q.voice) end
                        if Bridge.log then Bridge.log("diplomacy: an answer from " .. name .. " failed (" .. tostring(say) .. "); returned " .. silver .. " silver, " .. (q.voice or 0) .. " influence") end
                        event(L, day, name, "could not answer your letter" .. ((silver > 0 or (q.voice or 0) > 0) and "; what you sent with it came back" or ""))
                    else send(c, say, #did > 0 and table.concat(did, "; ") or "answered") end
                end
            end
            -- the lord's own affairs, once a game day
            if daily then
                S.affairsDay[name] = day
                local c = context(name .. ":" .. day)
                local before = ser(st)
                local ok, letters = pcall(affairs, c)
                if not ok then S.answerError = tostring(letters)
                else
                    for _, l in ipairs(letters) do
                        local say = {}
                        for _, n in ipairs(l.say) do if n then say[#say + 1] = n end end
                        send(c, say, l.what)
                    end
                end
                if ser(st) ~= before then S.dirty = true end
            end
        end)
    end
    if S.dirty then save() end
end

-- ---------------------------------------------------------------- reports
local function cmd_status()
    local out = { feature = "diplomacy", enabled = CONFIG.ENABLED, paragraphsAdded = CONFIG.BUILD_ROWS and S.rowsOk == true, lordsAnswer = CONFIG.SEND,
        lordsWriteFirst = CONFIG.LORDS_WRITE, rowError = S.rowError or S.nameClash and ("row names used twice: " .. S.nameClash) or "none", answerError = S.answerError or "none",
        relationsOnLetterScreen = CONFIG.SHOW_RELATIONS and (S.uiHooked and "shown" or (S.uiHookError and ("hook failed: " .. S.uiHookError)) or "waiting for the letter screen to be opened once") or "off",
        unansweredLapseDays = CONFIG.ANSWER_WITHIN_DAYS,
        theGameItself = "read from the game's code on 2026-12-13, untested in play: the game's lords write and answer through the game's own letter chains (greetings, a demand for silver, silver for peace) and cannot answer this mod's paragraphs; friendship is not fixed at 0: a letter whose relations sum is above 0 raises it, and nothing lowers it; no code reads the tag peace_treaty, so an oath of peace stops no claim and no hire: it binds what this mod's own answers do",
        lettersNoticed = S.noticed or 0, lettersSent = S.sent or 0, courierDays = CONFIG.COURIER_DAYS_MIN .. " to " .. CONFIG.COURIER_DAYS_MAX,
        yourGoodName = 50, lords = {}, lately = {} }
    pcall(function()
        local day = today()
        local me, lords = pawns()
        if not me or not day then return end
        local L = levelData(Bridge.levelName())
        out.yourGoodName = nameOf(L)
        for _, lord in ipairs(lords) do
            pcall(function()
                local name = lordName(lord)
                local traits = traitsOf(lord)
                local st = lordState(L, name)
                local tags, tagList, traitList = tagsOf(me, lord), {}, {}
                for k in pairs(tags) do tagList[#tagList + 1] = k end
                for k in pairs(traits) do traitList[#traitList + 1] = k end
                table.sort(tagList); table.sort(traitList)
                local onWay = {}
                for _, q in ipairs(st.queue) do onWay[#onWay + 1] = math.max(0, (tonumber(q.due) or day) - day) end
                table.sort(onWay)
                local open = st.open and (openText(st.open) .. ", lapses in " .. math.max(0, CONFIG.ANSWER_WITHIN_DAYS - (day - (st.open.day or day))) .. " days") or "nothing"
                local mood = {}
                if (st.unanswered or 0) >= 2 then mood[#mood + 1] = "no longer writes to you: his letters went unanswered"
                elseif (st.unanswered or 0) == 1 then mood[#mood + 1] = "his last letter went unanswered" end
                if st.wary and (day - st.wary) < 180 then mood[#mood + 1] = "wary of you" end
                if st.defiant and (day - st.defiant) < 180 then mood[#mood + 1] = "defiant" end
                if st.oathbreaker and (day - st.oathbreaker) < 720 then mood[#mood + 1] = "calls you oathbreaker" end
                out.lords[#out.lords + 1] = { name = name, friendship = friendOf(me, lord), character = temperWords(temper(name, traits)),
                    traits = traitList, tags = tagList, waitingOnYou = open, answersOnTheWayInDays = onWay,
                    insulted = st.insulted ~= nil and (day - st.insulted) < 360,
                    oathOfPeaceDaysLeft = (st.pactUntil and not st.kin) and math.max(0, st.pactUntil - day) or 0, kin = st.kin ~= nil,
                    youOwe = st.loan and st.loan.owed or 0, yourDebtDueInDays = st.loan and (st.loan.due - day) or 0, defaulted = st.loan and st.loan.defaulted == true or false,
                    owesYou = st.owesYou and st.owesYou.amount or 0, mood = mood,
                    -- (whom a letter to this lord can speak of: see aboutWho; set at the day's look at this lord)
                    aWordAbout = type(S.about) == "table" and S.about[name] or "not looked at yet",
                    silver = silverOf(lord), influence = influenceOf(lord) }
            end)
        end
        for i = #L.events, math.max(1, #L.events - 11), -1 do
            local e = L.events[i]
            out.lately[#out.lately + 1] = "day " .. tostring(e.day) .. ": " .. tostring(e.lord) .. " " .. tostring(e.text)
        end
    end)
    return out
end

-- for other features (village events): raise or lower the player's good name on this map
function Bridge.diplomacyGoodName(delta)
    local L = levelData(Bridge.levelName())
    L.honour = clamp(nameOf(L) + (tonumber(delta) or 0), 0, 100)
    S.dirty = true
    return L.honour
end

-- for the weather feature: a calamity struck the player's lands. info: { kind, what = "the great gale", day, sev, dead }.
-- Each lord reacts once, within 40 days, in his own affairs (see affairsOf).
function Bridge.diplomacyCalamity(info)
    if type(info) ~= "table" then return false end
    return pcall(function()
        local L = levelData(Bridge.levelName())
        local day = tonumber(info.day) or 0
        L.calamity = { id = tostring(info.kind or "storm") .. "@" .. day, what = tostring(info.what or "the storm"), day = day,
            sev = tonumber(info.sev) or 1, dead = tonumber(info.dead) or 0 }
        S.dirty = true
    end)
end

-- on the platform: listen for the weather's calamity on the bus (the weather no longer calls this directly)
if Bridge.Domesday and Bridge.Domesday.on then
    Bridge.Domesday.on("weather.calamity", "diplomacy", function(info) Bridge.diplomacyCalamity(info) end)
end

-- Try the rules without the game: stand-in lords, nothing sent, nothing changed.
-- args: { letters = { { "dd_gift+50" }, { "dd_take_offer" } ... }, name = "Cristoff", traits = { "villain" }, friend = 10,
--         silver = 200 (the player's), influence = 50 (the player's), lordSilver = 0, lordInfluence = 80, atWar = false,
--         acquainted = true, goodName = 50, daysBetween = 5,
--         others = { { name = "Hildebolt", likes = 30 (what this lord thinks of that one), likesYou = 0, known = true (you have met), traits = { } } },
--         idleDays = 400 (after the letters: let this many days pass and show what the lord does unasked),
--         answerIdle = { "dd_grant_ask" } (what to answer when an unasked letter leaves a matter open) }
-- The letters are answered in order by the same lord, so an offer made in one answer can be taken up in the next.
local function cmd_dry(args)
    args = args or {}
    local name = tostring(args.name or "Cristoff")
    local traits = {}
    for _, t in ipairs(args.traits or {}) do traits[tostring(t)] = true end
    local friend = tonumber(args.friend) or 0
    local log = {}
    local me, lord = {}, {}
    local others = {}
    for _, o in ipairs(args.others or {}) do
        local pawn = { likes = tonumber(o.likes) or 0, likesYou = tonumber(o.likesYou) or 0 }
        local otraits = {}
        for _, t in ipairs(o.traits or {}) do otraits[tostring(t)] = true end
        -- (known = false: a lord of this game the player has not met)
        others[#others + 1] = { pawn = pawn, name = tostring(o.name), traits = otraits, known = o.known ~= false }
    end
    local function relation(a, b)
        if (a == me and b == lord) or (a == lord and b == me) then return friend end
        local other = (a ~= me and a ~= lord) and a or b
        if a == me or b == me then return other.likesYou end
        return other.likes
    end
    local function change(a, b, d)
        if (a == me and b == lord) or (a == lord and b == me) then friend = clamp(friend + d, -100, 100); return end
        local other = (a ~= me and a ~= lord) and a or b
        if a == me or b == me then other.likesYou = clamp(other.likesYou + d, -100, 100) else other.likes = clamp(other.likes + d, -100, 100) end
    end
    local tags = { at_war = args.atWar == true or nil, acquainted = args.acquainted ~= false or nil }
    local function stand(p, silver, influence)
        p.silver, p.influence = silver, influence
        p.changeSilver = function(self, n) self.silver = self.silver + n end
        p.changeRelations = function(self, other, d) change(self, other, d) end
        p.getRelationsWith = function(self, other) return relation(self, other) end
        p.changeRelationTags = function(self, other, add, remove)
            for _, n in ipairs(add) do log[#log + 1] = "tag added: " .. n:ToString() end
            for _, n in ipairs(remove) do if n:ToString() ~= PENDING_TAG and tags[n:ToString()] then log[#log + 1] = "tag removed: " .. n:ToString() end end
        end
        return p
    end
    stand(me, tonumber(args.silver) or 200, tonumber(args.influence) or 50)
    stand(lord, tonumber(args.lordSilver) or 0, tonumber(args.lordInfluence) or 80)
    for _, o in ipairs(others) do stand(o.pawn, 0, 0) end
    local st = { seen = {}, queue = {}, gifts = {}, said = {} }
    -- calamity = { id = "gale@100", what = "the great gale", day = 100, sev = 2 }: a calamity the lord has heard of (weather)
    local L = { events = {}, honour = tonumber(args.goodName) or 50, calamity = type(args.calamity) == "table" and args.calamity or nil }
    local words = {}
    for key, list in pairs(VOICE) do for i, text in ipairs(list) do words[rowName(key, i)] = text end end
    local day, out = 100, {}
    local function context(seed)
        return { me = me, lord = lord, name = name, traits = traits, t = temper(name, traits), st = st, L = L, day = day, friend = friend,
            tags = tags, seed = seed, others = others, knows = function(o) return o.known == true end,
            gen = function(text) return "(written) " .. text end }
    end
    local function shown(say)
        local lines = {}
        for _, n in ipairs(say) do if n then lines[#lines + 1] = words[n] or (tostring(n):gsub("^%(written%) ", "")) end end
        return lines
    end
    local function state(c)
        local bits = { "friendship " .. tostring(friend), "your silver " .. me.silver, "your influence " .. me.influence, "your good name " .. nameOf(L),
            "lord's silver " .. lord.silver .. (st.reserve and (" + reserve " .. st.reserve) or "") }
        if st.open then bits[#bits + 1] = "waiting on you: " .. st.open.kind .. (st.open.amount and (" " .. st.open.amount) or "") end
        if st.loan then bits[#bits + 1] = "you owe " .. st.loan.owed .. " by day " .. st.loan.due .. (st.loan.defaulted and " (defaulted)" or "") end
        if st.owesYou then bits[#bits + 1] = "the lord owes you " .. st.owesYou.amount .. " by day " .. st.owesYou.due end
        if st.pactUntil then bits[#bits + 1] = st.kin and "kin" or ("oath of peace until day " .. st.pactUntil) end
        for _, o in ipairs(others) do bits[#bits + 1] = o.name .. ": the lord's opinion " .. o.pawn.likes .. ", of you " .. o.pawn.likesYou end
        for _, l in ipairs(log) do bits[#bits + 1] = l end
        return table.concat(bits, " | ")
    end
    local function write(ids, label)
        local has = parts(ids)
        local q, left = { ids = ids }, math.max(0, me.silver)
        for _, pair in ipairs({ { "dd_gift", "gift" }, { "dd_feast", "feast" }, { "dd_backing", "backing" }, { "dd_kin", "dowry" } }) do
            local named = amountIn(has, pair[1]) or 0
            local take = math.min(named, left)
            if named > 0 then q.named = q.named or {}; q.named[pair[2]] = named end
            if take > 0 then q[pair[2]] = take; left = left - take end
        end
        me.silver = left
        local voice = math.min(amountIn(has, "dd_sell_voice") or 0, me.influence)
        if voice > 0 then q.voice = voice; me.influence = me.influence - voice end
        log = {}
        local c = context("dry" .. #out .. table.concat(ids, ","))
        local ok, say, did = pcall(answer, c, q)
        if not ok then out[#out + 1] = { day = day, youWrote = table.concat(ids, " + "), error = tostring(say) }
        else out[#out + 1] = { day = day, youWrote = (label or "") .. table.concat(ids, " + "), lordAnswers = shown(say), what = did, now = state(c) } end
    end
    for _, ids in ipairs(args.letters or {}) do
        write(ids)
        day = day + (tonumber(args.daysBetween) or 5)
    end
    for _ = 1, tonumber(args.idleDays) or 0 do
        day = day + 1
        log = {}
        local c = context(name .. ":" .. day)
        local ok, letters = pcall(affairs, c)
        if not ok then out[#out + 1] = { day = day, error = tostring(letters) }
        else
            for _, l in ipairs(letters) do
                out[#out + 1] = { day = day, lordWrites = shown(l.say), what = { l.what }, now = state(c) }
                if st.open and type(args.answerIdle) == "table" then
                    local marker = st.open.kind
                    local mine = {}
                    for _, id in ipairs(args.answerIdle) do
                        for _, def in ipairs(REPLIES) do
                            if def[1] == id and ((marker == "ask" and def[2] == "dd_m_ask") or (marker == "oath" and def[2] == "dd_m_oath")
                                or (marker == "demand" and def[2] == "dd_m_demand") or (marker == "gift" and def[2] == "dd_m_gift")) then mine[#mine + 1] = id end
                        end
                    end
                    if #mine > 0 then day = day + 3; write({ mine[1] }, "(your answer) ") end
                end
            end
        end
    end
    -- whom a letter to this lord could speak of, as the letter screen would offer it now (see aboutWho)
    local _, about = aboutWho(context("about"))
    return { lord = name, character = temperWords(temper(name, traits)), exchange = out, aWordAbout = about, aWordAboutAtMost = ABOUT_MAX }
end
if Bridge.TESTKIT then S.test = { aboutWho = aboutWho, syncTags = syncTags, lordTopics = lordTopics, ABOUT_MAX = ABOUT_MAX } end   -- (for the desk tests of tools\testkit: seen only there)

-- the stand-in module entry (registered in start() below): the records system copies diplomacy.lua with every save and
-- puts it back on a load; the game-update check (compat.lua's contract "diplomacy") gates it; the Mod page finds its
-- settings. Its tick does nothing: the work is the plugin's timer.
local MODULE_ENTRY = {
    tick = function() end, plugin = "diplomacy",
    records = {
        files = { "diplomacy.lua" },
        flush = function() pcall(function() if S.dirty and S.data then save() end end) end,
        -- the file was replaced by the one that belongs to the loaded save: read it again
        reload = function() S.data = nil; S.dirty = false; S.rowsOk = false; S.rowsWorld = nil; S.affairsDay = nil; S.boxN = nil end,
    },
}

-- ---------------------------------------------------------------- the plugin
-- (the real answer, kept before start() puts the platform's stand-in in its old Bridge.* place)
local realGoodName = Bridge.diplomacyGoodName
return {
    name = "diplomacy",
    title = "Lords and letters",
    version = "2.0.0",
    api = "1",
    feature = "diplomacy",             -- its settings, records and game-update check keep the feature's old name
    about = "Other lords read your letters, answer within days and write to you themselves: send gifts, loans, insults, oaths of peace or a marriage tie.",
    author = "Domesday",

    start = function(api)
        Bridge.mods.diplomacy = MODULE_ENTRY
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("diplomacy") then return end     -- the game-update check
            tick()
        end, "tick")
        -- the answer others ask for, under the platform's name and the old Bridge.diplomacyGoodName
        api.provide("lords.goodName", realGoodName, "diplomacyGoodName")
        -- the same command names as before: diplomacy_status, diplomacy_dry
        api.command("status", cmd_status)
        api.command("dry", cmd_dry)
    end,

    -- switched off or reloaded: the letter screen's hooks (registered once per game run) are left with nothing to do;
    -- the storm listener goes
    stop = function(api)
        pcall(function() if S.dirty and S.data then save() end end)
        if Bridge.Domesday and Bridge.Domesday.off then Bridge.Domesday.off("diplomacy") end
        Bridge.diplomacyLetterScreen, Bridge.diplomacyCalamity = nil, nil
        if Bridge.mods.diplomacy == MODULE_ENTRY then Bridge.mods.diplomacy = nil end
    end,
}
