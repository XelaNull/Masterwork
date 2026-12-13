-- baron_26185246.lua: the baron's pay, as data for the native service. DATA ONLY.
--
-- For Manor Lords 0.8.117 (Steam build 26185246). What the game's own program does for the one lord who carries
-- the trait off_map_lord (the baron), and for nobody else, is three numbers inside its code, as
-- game\research\redundancy_audit_2026-12-13\C_lords_and_war.md gives them in its second round ("Native needs for
-- equal footing"; read from the program, untested in play):
--   * he pays 1 silver a month for a hired company, whatever the company costs (every other lord pays its cost);
--   * at each month's start he is given 10, 30 or 50 silver and 10, 25 or 100 Influence, by the game set-up's AI
--     aggressiveness (0, 1, 2);
--   * at each month's start his silver, if below 0, is set to 0.
--
-- What is here: offsets from the program's start, the one byte that is at each place now, a byte to put there, and
-- 64-bit FNV-1a hashes (numbers ABOUT the bytes around a place, not the bytes). No game code.
--   routine fnv   the hash of the routine's first 32 bytes
--   window fnv    the hash of the `before` bytes before and the `after` bytes after the changed byte, the byte
--                 itself left out
-- Offsets and present bytes are the report's, unchanged. The report gave the bytes around each place and no hashes;
-- the hashes here were computed on 13 December 2026 from our private copy of the program with the service's own
-- hash (the same run gave the five hashes of offroad_26185246.lua again, digit for digit), and every byte the
-- report lists around a place agreed with the copy.
--
-- THE WINDOWS ARE SHORT WHERE PLACES LIE CLOSE. The six stipend numbers stand within 60 bytes of each other, and
-- the service refuses a block in which one patch's window covers a byte another patch changes. So each window ends
-- just short of its neighbours: together the six windows still cover every byte from 24 before the first place to
-- 24 after the last, the six places themselves left out.
--
-- `tune` IS NOT READ BY THE SERVICE (it ignores what it does not know). It says which other bytes the same place
-- may hold and what number each means, for a plugin that lets the player choose:
--   tune = { min = a, max = b }             the byte IS the number: any whole number a to b
--   tune = { min = a, max = b, bias = 1 }   the number is 1 + the byte read as a signed number (so 0 is FF, 50 is 31)
--   tune = { bytes = { ["40"] = 6.25, ... } }  only these bytes, each with the number it gives
-- The service has no way to take a number at the moment of asking: a patch's `write` is fixed when the plugin is
-- loaded. A plugin that wants a chosen number therefore declares one patch for each byte it may ask for, all at
-- the same place (the service allows the same place wanted another way), named <id>_<the byte as two hex digits>,
-- and asks for the one it wants (the fair_fight plugin does exactly this from this file). The `write` each patch
-- carries HERE is one fixed choice, so that this file is a whole block the service accepts and
-- native_step { step = "verify", file = "native/data/baron_26185246.lua" } can read every routine and place of it:
--   baron_monthly_pay           5A = 90, the cost of his own two army rows in the unmodded company table
--   the three silver stipends   none (FF = 1 + (-1) = 0; 00; 00): the game's routine gives nothing for 0
--   the three Influence ones    00 as the top byte of the decimal number: a vanishing fraction, cut off when added
-- A plugin that leaves a number at the game's own value asks for nothing at that place.
--
-- `recorded` IS NOT READ BY THE SERVICE EITHER, and nothing in it is applied by anybody. It holds the places the
-- report found that this block does NOT use, each with the reason, so that the finding is not lost:
--   * the real cost each month (not a flat sum) is a jump's distance, not a number of the game's;
--   * keeping his debt is the opcode of a jump; by a number alone only a half measure exists;
--   * a silver test at his challenge hire is not possible by any byte: there is no comparison there to bend.
--
-- challenge_army is changed by nothing: like route_search in the off-road file it is a routine whose start is only
-- read (the verify step reads every routine named here).
return {
    ["26185246"] = {
        program = { stamp = 0x6836C1BA, image = 0x9DFD000, size = 161622016 },
        routines = {
            quest_day = { at = 0x4C2A4C0, bytes = 32, fnv = "030486384f4f1b3f" },        -- the daily step over every lord's quests (the monthly pay)
            monthly_step = { at = 0x4D78770, bytes = 32, fnv = "9845ea3da466da83" },     -- the monthly step (the debt reset, the stipend)
            challenge_army = { at = 0x4C29C80, bytes = 32, fnv = "04a760da3ceb74fb" },   -- the baron's challenge army (read only)
        },
        patches = {
            { id = "baron_monthly_pay",
              about = "the baron pays 90 silver a month for each hired company, not 1",
              at = 0x4C2AE90, expect = "01", write = "5A",
              window = { before = 24, after = 24, fnv = "350dd8d674bea9f2" },
              inside = "quest_day", class = "one-byte", undo = "restore",
              tune = { min = 0, max = 255 } },
            { id = "baron_stipend_silver_high",
              about = "the baron is given no silver each month at AI aggressiveness 2 (the game gives 50)",
              at = 0x4D78B8D, expect = "31", write = "FF",
              window = { before = 24, after = 14, fnv = "91dd424b4a41cbca" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { min = 0, max = 128, bias = 1 } },
            { id = "baron_stipend_silver_mid",
              about = "the baron is given no silver each month at AI aggressiveness 1 (the game gives 30)",
              at = 0x4D78BA0, expect = "1E", write = "00",
              window = { before = 3, after = 17, fnv = "f09236b8f9bd6264" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { min = 0, max = 255 } },
            { id = "baron_stipend_silver_low",
              about = "the baron is given no silver each month at AI aggressiveness 0 (the game gives 10)",
              at = 0x4D78BB6, expect = "0A", write = "00",
              window = { before = 3, after = 17, fnv = "3dd464d7bd4c21f0" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { min = 0, max = 255 } },
            { id = "baron_stipend_influence_high",
              about = "the baron is given no Influence each month at AI aggressiveness 2 (the game gives 100)",
              at = 0x4D78B9C, expect = "42", write = "00",
              window = { before = 14, after = 3, fnv = "6e214ec79f90dead" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { bytes = { ["00"] = 0, ["40"] = 6.25, ["41"] = 25, ["43"] = 400 } } },
            { id = "baron_stipend_influence_mid",
              about = "the baron is given no Influence each month at AI aggressiveness 1 (the game gives 25)",
              at = 0x4D78BB2, expect = "41", write = "00",
              window = { before = 17, after = 3, fnv = "4ab92a1928a232d8" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { bytes = { ["00"] = 0, ["40"] = 6.25, ["42"] = 100, ["43"] = 400 } } },
            { id = "baron_stipend_influence_low",
              about = "the baron is given no Influence each month at AI aggressiveness 0 (the game gives 10)",
              at = 0x4D78BC8, expect = "41", write = "00",
              window = { before = 17, after = 24, fnv = "d69b0eb87f27bce6" },
              inside = "monthly_step", class = "one-byte", undo = "restore",
              tune = { bytes = { ["00"] = 0, ["40"] = 2.5, ["42"] = 40, ["43"] = 160 } } },
        },
        groups = {
            baron_pays = { "baron_monthly_pay",
                title = "The baron pays for his army", instead = "The mod keeps its own book for the baron instead." },
        },
        -- NOT APPLIED, by this file or by any plugin. Places the report found and this block leaves alone. A window
        -- here is 24 bytes before and 24 after, hashed as above. (The window of real_cost_jump covers the place of
        -- baron_monthly_pay: the two are alternatives and could never stand in one block's `patches` as they are.)
        recorded = {
            { id = "real_cost_jump",
              about = "the baron pays each company's real cost each month: the distance of the short jump taken when the trait is found, so that it lands past the instruction that loads 1",
              at = 0x4C2AE82, expect = "0B", write = "11",
              window = { before = 24, after = 24, fnv = "d7a7af4c46fd8a1d" }, inside = "quest_day",
              kind = "the distance of a short jump",
              why = "not applied: the service's design (section 4.6) admits one byte inside an instruction's NUMBER, and the owner chose the number site. The service's code would take it (its class one-byte asks only that exactly one byte changes); it is the design's rule that keeps it out" },
            { id = "real_cost_test",
              about = "the same end, other form: the test before that jump becomes 'clear the result', so the trait is never seen there",
              at = 0x4C2AE7F, expect = "84", write = "30",
              window = { before = 24, after = 24, fnv = "729e799002a968fa" }, inside = "quest_day",
              kind = "an instruction's opcode",
              why = "not applied: an opcode, not a number" },
            { id = "keep_debt_jump",
              about = "the baron keeps his debt: the jump 'silver is not below 0: skip the reset' is always taken",
              at = 0x4D78B65, expect = "7D", write = "EB",
              window = { before = 24, after = 24, fnv = "f43838efb7afd55c" }, inside = "monthly_step",
              kind = "the opcode of a short jump",
              why = "not applied: an opcode, not a number" },
            { id = "keep_debt_number",
              about = "a half measure by a number alone: the number his silver is compared with becomes -128, so debts down to -128 are kept and deeper ones are still wiped to 0",
              at = 0x4D78B64, expect = "00", write = "80",
              window = { before = 24, after = 24, fnv = "b4f2484e13dd04ee" }, inside = "monthly_step",
              kind = "a number inside an instruction",
              why = "not applied: a half measure. His own army's hire takes 90, well within 128, so it would hold for one such debt; a second hire in debt goes deeper and is wiped" },
            { id = "no_stipend_jump",
              about = "no stipend at all, by one jump over both gifts (the debt reset stays)",
              at = 0x4D78B71, expect = "498B", write = "EB62",
              window = { before = 24, after = 24, fnv = "96ae7c59558b4ffc" }, inside = "monthly_step",
              kind = "two bytes of an instruction (class word: only the helper inside the game could write it)",
              why = "not applied: the six numbers above do the same and can be tuned" },
            { id = "trait_unseen_monthly",
              about = "no stipend and the debt kept, by one byte: the monthly step never sees the trait",
              at = 0x4D78B4F, expect = "84", write = "30",
              window = { before = 24, after = 24, fnv = "2b4db6a569c83100" }, inside = "monthly_step",
              kind = "an instruction's opcode",
              why = "not applied: an opcode, not a number" },
            { id = "challenge_army_never",
              about = "the challenge army is never hired at all: the routine returns at once",
              at = 0x4C29C80, expect = "40", write = "C3",
              window = { before = 24, after = 24, fnv = "c5202bb996cfcf19" }, inside = "challenge_army",
              kind = "the first byte of the routine",
              why = "not applied and not wanted: harsher than equal footing. It is here only to say what a byte CAN do at this place" },
        },
        -- What no byte can do. For whoever builds the next part of the native service.
        needs = {
            "A silver test at the baron's challenge hire. The routine at 0x4C29C80 never looks at his silver, and the hire it calls does not either: there is no comparison to bend. It needs new code reached by a jump (read his silver, read the row's cost, compare, skip the hire): the design's 'real compiled logic', not in version 1 of the service.",
            "The real cost each month, and his debt kept, as the game's own instructions would do them: both are single bytes that are not numbers (a jump's distance, a jump's opcode). They wait for the design to admit such bytes; see `recorded`.",
            "A number given at the moment of asking. The service fixes a patch's `write` when the plugin is loaded, so a plugin declares one patch for each byte it may want. One patch with a range, and the number handed over with the request, would replace some 900 declared patches by four.",
        },
    },
}
