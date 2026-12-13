-- Windfall: a sample Domesday plugin that writes to the game, through a lever.
-- When a storm has passed, the villagers gather the fallen wood: firewood goes into your storehouse, more after a
-- worse storm. It listens for the weather feature's "weather.over" event and pulls the "store.give" lever.
-- To switch it on, put a line   windfall   in plugins\plugins.txt. The reference is PLUGINS.md.

local FIREWOOD = 216                   -- the game's number for firewood (the editor's Annals pages name them all)

return {
    name = "windfall",
    title = "Windfall",
    version = "1.0.0",
    api = "1",
    -- (rewards audit W2/W3, 2026-12-06: the amount is the PER_SEVERITY setting, not always 8; and with no finished
    -- storehouse nothing is gathered, which the Mod page's log says)
    about = "A small example mod: after a gale, thunderstorm or hailstorm of the Weather mod, the fallen branches bring firewood into your storehouse, if you have a finished one: the amount set below for each step of the storm's severity (1 to 3; at first 8 a step, so up to 24).",
    author = "Domesday samples",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Gather the fallen wood after storms. Off: nothing is gathered." },
        PER_SEVERITY = { type = "number", default = 8, min = 1, max = 50, text = "Firewood gathered for each step of the storm's severity (1 to 3)." },
    },

    start = function(api)
        local function gather(severity, why)
            local amount = math.floor(api.settings.PER_SEVERITY * math.max(1, math.min(3, severity or 1)))
            -- a lever is a write that is proven on this game build; it answers ok, and what it did or why not
            local ok, did = api.pull("store.give", { item = FIREWOOD, amount = amount })
            if ok then
                api.log(why .. ": " .. did.amount .. " firewood into " .. did.where)
                api.emit("windfall.gathered", { amount = did.amount, severity = severity })
            else
                api.log(why .. ": no wood gathered (" .. tostring(did) .. ")")
            end
            return ok, did
        end

        -- the weather feature tells the bus when a storm is over: { kind, sev, day, dead, lost }
        api.on("weather.over", function(storm)
            if not api.settings.ENABLED then return end
            -- the weather feature's kinds: thunder, hail, gale, flood, drought, frost, late_frost; wind brings wood down
            if storm and (storm.kind == "gale" or storm.kind == "thunder" or storm.kind == "hail") then
                gather(storm.sev, "after the " .. tostring(storm.kind))
            end
        end)

        -- windfall_test: gather one bundle now (to see it work without waiting for a storm)
        api.command("test", function(args)
            local ok, did = gather(tonumber(args.severity) or 1, "a test")
            return { ok = ok, did = did }
        end)
    end,
}
