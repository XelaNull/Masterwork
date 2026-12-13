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
    -- number as a slider, which needs min and max, a text with `choices` as a row of buttons. ENABLED shows first,
    -- as "Active". A setting with hide = true stays in the editor only.
    -- The least a setting needs is type, default and text: the text is then the row's label, so write it as a short
    -- sentence. Everything else is optional and only shapes the row (PLUGINS.md, "Settings"):
    --   label = a short name for the row; the text then stands under it as the explanation
    --   step, unit ("days", "s", "%", "x" for a multiple, or a word of your own), scale (shown = value x scale)
    --   group = the heading the row stands under;  order = its place among the rows (lower first)
    --   since = the version of this plugin the setting came with (the row says "New in ..." during that version)
    settings = {
        ENABLED = { type = "bool", default = true, text = "My plugin does its work. Off: it does nothing." },
        EVERY_DAYS = { type = "number", default = 7, min = 1, max = 60, step = 1, unit = "days", order = 1,
            label = "Days between two reports", text = "A report is written to the mod's log when this many days have passed." },
        -- a share kept as 0 to 1 and shown as a percentage, under a heading of its own
        LOUDNESS = { type = "number", default = 0.5, min = 0, max = 1, scale = 100, unit = "%", step = 5, order = 2,
            group = "The report", label = "How much it says", text = "100%: every detail. 0%: the headline only." },
        -- one of a few named choices (the value is a text): { value, label }
        STYLE = { type = "choice", default = "plain", order = 3, group = "The report", since = "0.1.0",
            label = "Style", text = "How the report is worded.",
            choices = { { value = "plain", label = "Plain" }, { value = "grand", label = "Grand" } } },
    },

    -- optional: the game's own numbers your code holds, by name: { enum, value's name, number }. Enum numbers move
    -- between game versions; the platform checks these before the plugin starts and refuses it, with the reason, if
    -- one now means something else (add warn = true to an entry the plugin only reports with). Leave it out when
    -- your code holds no such number.
    -- enums = { { "EBuildingType", "Sawpit", 18 }, { "EItemType", "Firewood", 216 } },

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
            -- (a choice is a text: "plain" or "grand"; a share is the value itself, 0 to 1, whatever the row shows)
            return { hello = "world", day = (api.view.calendar() or {}).daysTotal, style = api.settings.STYLE, loudness = api.settings.LOUDNESS }
        end)

        api.log("started")
    end,

    -- optional: called when the plugin is switched off or reloaded (its handlers are removed for you anyway)
    stop = function(api) end,
}
