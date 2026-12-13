-- A Domesday plugin template. Copy this folder, rename the copy (letters, digits and _), set `name` below to the
-- same, and put that name on a line of its own in plugins\plugins.txt. The game picks it up within a few seconds,
-- and again whenever you save this file. The full reference is PLUGINS.md; the samples are popwatch (reads only)
-- and windfall (a write, through a lever).

return {
    name = "my_plugin",                -- must be the folder's name
    title = "My plugin",
    version = "0.1.0",
    api = "1",                         -- the Domesday API major version this was written for
    about = "One line on what it does.",
    -- author = "Your name",           -- take the two dashes away and put your name or handle: the Mods page then
                                       -- shows "by <author>" (without an author it shows "added")

    -- optional: settings the player can change (api.settings holds the values). They show in the editor's Mod page
    -- and, by themselves, on the Mods tab of the game's own Settings screen: an on/off setting as a checkbox, a
    -- number as a slider, which needs min and max. `text` is shown to the player as the setting's label, so write it
    -- as a short sentence. ENABLED shows first, as "Active". A setting with hide = true stays in the editor only.
    settings = {
        ENABLED = { type = "bool", default = true, text = "My plugin does its work. Off: it does nothing." },
        EVERY_DAYS = { type = "number", default = 7, min = 1, max = 60, text = "Days between two of its reports." },
    },

    start = function(api)
        -- listen to the bus: day.begin, month.begin, season.begin, weather.calamity, weather.over, game.saved,
        -- game.loaded, person.arrived, person.died, family.work, building.finished ... (see PLUGINS.md)
        api.onDay(function(cal)
            if not api.settings.ENABLED then return end
            -- cal = { daysTotal, day, month, dayOfMonth, year, season } (see PLUGINS.md: how the calendar events come)
            local every = math.max(1, math.floor(tonumber(api.settings.EVERY_DAYS) or 7))
            if math.floor(tonumber(cal and cal.daysTotal) or 0) % every == 0 then api.log("a report is due") end
        end)

        -- a command you can call while the game runs:   my_plugin_hello
        api.command("hello", function(args)
            return { hello = "world", day = (api.view.calendar() or {}).daysTotal }
        end)

        api.log("started")
    end,

    -- optional: called when the plugin is switched off or reloaded (its handlers are removed for you anyway)
    stop = function(api) end,
}
