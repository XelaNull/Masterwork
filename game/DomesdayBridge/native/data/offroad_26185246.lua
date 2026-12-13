-- offroad_26185246.lua: the first data block of the native service. DATA ONLY, and used by no plugin yet.
--
-- The three off-road multipliers of the game's path request, for Manor Lords 0.8.117 (Steam build 26185246), as
-- game\research\native_service_design_2026-12-13.md gives them in its section 2.5. A walker's route weighs ground
-- off the roads by one of three numbers: 10 for ordinary errands, 40 in the cart branch, 2 in the ox branch. Each
-- is stored inside an instruction, and one byte of it (the third of its four) changes it a good deal.
--
-- What is here: offsets from the program's start, the one byte that is at each place now, the one byte to put
-- there, and 64-bit FNV-1a hashes (numbers ABOUT the bytes around a place, not the bytes). No game code.
--   routine fnv   the hash of the routine's first 32 bytes
--   window fnv    the hash of the 24 bytes before and the 24 bytes after the changed byte, the byte itself left out
-- Offsets, present bytes and hashes are the design's, unchanged; on 13 December 2026 they were also computed again
-- from our private copy of the program with the service's own hash, and every one agreed.
--
-- The bytes to write: the design gives "A0" for offroad_ordinary (10 becomes 20). For the other two it names the
-- doubled numbers (40 becomes 80, 2 becomes 4) without writing the byte; the bytes here are those numbers' third
-- byte as a 4-byte decimal number (80.0 is 42 A0 00 00, 4.0 is 40 80 00 00, most significant first). A plugin that
-- takes this block over chooses its own values: one byte can make the first anything from 8 to just under 32, the
-- second 32 to 127.5, the third 2 to just under 8.
--
-- route_search is not changed by anything: it is the design's canary, a routine whose start is only read (the
-- verify step of native_step reads every routine named here).
--
-- To use it, a plugin puts this table in its plugin.lua as `native = { ... }`, or copies this file beside its
-- plugin.lua as native.lua and writes `native = "native.lua"` (game\PLUGINS.md, "Native needs").
return {
    ["26185246"] = {
        program = { stamp = 0x6836C1BA, image = 0x9DFD000, size = 161622016 },
        routines = {
            path_request = { at = 0x4DBC910, bytes = 32, fnv = "630ad00e15e43676" },
            route_search = { at = 0x4BA11E0, bytes = 32, fnv = "4d95d7faddb013e3" },
        },
        patches = {
            { id = "offroad_ordinary",
              about = "ordinary errands weigh off-road ground 20 times, not 10",
              at = 0x4DBD4AB, expect = "20", write = "A0",
              window = { before = 24, after = 24, fnv = "8024a1eabf6066b6" },
              inside = "path_request", class = "one-byte", undo = "restore" },
            { id = "offroad_cart",
              about = "the cart branch weighs off-road ground 80 times, not 40",
              at = 0x4DBD4EE, expect = "20", write = "A0",
              window = { before = 24, after = 24, fnv = "6870bde6ba3b6d6e" },
              inside = "path_request", class = "one-byte", undo = "restore" },
            { id = "offroad_ox",
              about = "the ox branch weighs off-road ground 4 times, not 2",
              at = 0x4DBD4CA, expect = "00", write = "80",
              window = { before = 24, after = 24, fnv = "f0f71b03786604d4" },
              inside = "path_request", class = "one-byte", undo = "restore" },
        },
        groups = {
            roads_in_snow = { "offroad_ordinary", "offroad_cart", "offroad_ox",
                title = "Roads matter more in snow", instead = "The mod uses its own slower pace instead." },
        },
    },
}
