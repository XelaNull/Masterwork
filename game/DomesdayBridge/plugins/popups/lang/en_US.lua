-- English (en_US): Domesday texts of popups. The English is the key; this file lists every text of plugin.lua the
-- player can see, in the form of the other language files, so that a translator has them in one place.
-- (The older settings of this feature have their rows in the platform's list: their words are in plugins\_platform\lang.)
return {
    ["Tidier messages"] = "Tidier messages",
    ["The empty 'Royal Tax increased' box gets its words and the new amount and comes less often, and a pile of message scrolls becomes one scroll with a count."] = "The empty 'Royal Tax increased' box gets its words and the new amount and comes less often, and a pile of message scrolls becomes one scroll with a count.",
    ["The Crown has reassessed your lands. It now expects {n} silver from your treasury when the royal tax next falls due. The tax grows with your settlement; the tax screen shows what is owed."] = "The Crown has reassessed your lands. It now expects {n} silver from your treasury when the royal tax next falls due. The tax grows with your settlement; the tax screen shows what is owed.",
    ["The Crown has reassessed your lands and raised the royal tax. The tax grows with your settlement; the tax screen shows what is owed."] = "The Crown has reassessed your lands and raised the royal tax. The tax grows with your settlement; the tax screen shows what is owed.",

    -- message kinds (new in 2.1.0; none of it is shown in the game until its parts are proven in play)
    -- the kind named on a scroll
    ["Raiders and war"] = "Raiders and war",
    ["Letter"] = "Letter",
    ["Travelling company"] = "Travelling company",
    ["Village matter"] = "Village matter",
    ["Objective"] = "Objective",
    ["Other message"] = "Other message",
    -- the line of counts on the one scroll ("2 letters, 1 village matter"), joined with ", "
    ["1 war message"] = "1 war message",
    ["{n} war messages"] = "{n} war messages",
    ["1 letter"] = "1 letter",
    ["{n} letters"] = "{n} letters",
    ["1 company message"] = "1 company message",
    ["{n} company messages"] = "{n} company messages",
    ["1 village matter"] = "1 village matter",
    ["{n} village matters"] = "{n} village matters",
    ["1 objective"] = "1 objective",
    ["{n} objectives"] = "{n} objectives",
    ["1 other"] = "1 other",
    ["{n} others"] = "{n} others",
    -- settings (the game's Settings screen, Mods tab)
    ["Sort messages by kind"] = "Sort messages by kind",
    ["On: the message scrolls say what kind of message waits (a letter, a village matter, a travelling company, raiders and war, an objective), with a count for each kind. Off: one scroll with the count of all."] = "On: the message scrolls say what kind of message waits (a letter, a village matter, a travelling company, raiders and war, an objective), with a count for each kind. Off: one scroll with the count of all.",
    ["Kinds kept out of sight"] = "Kinds kept out of sight",
    ["Keep letters out of sight"] = "Keep letters out of sight",
    ["On: no scroll is shown for a letter. The letter still waits unread, and one that asks for an answer can lapse."] = "On: no scroll is shown for a letter. The letter still waits unread, and one that asks for an answer can lapse.",
    ["Keep village matters out of sight"] = "Keep village matters out of sight",
    ["On: no scroll is shown for a village matter. It still waits, and lapses unanswered when its days run out."] = "On: no scroll is shown for a village matter. It still waits, and lapses unanswered when its days run out.",
    ["Keep travelling companies out of sight"] = "Keep travelling companies out of sight",
    ["On: no scroll is shown for a travelling company's message. It still waits, and silence settles it when its days run out."] = "On: no scroll is shown for a travelling company's message. It still waits, and silence settles it when its days run out.",
    ["Keep raiders and war out of sight"] = "Keep raiders and war out of sight",
    ["On: no scroll is shown for raiders or the spoils of war. The message still waits, and its time can run out while you do not see it."] = "On: no scroll is shown for raiders or the spoils of war. The message still waits, and its time can run out while you do not see it.",
    ["Keep objectives out of sight"] = "Keep objectives out of sight",
    ["On: no scroll is shown for a new objective. It still waits, and other messages of the game may wait behind it."] = "On: no scroll is shown for a new objective. It still waits, and other messages of the game may wait behind it.",
}
