-- Population watch: a sample Domesday plugin that only reads.
-- On the first day of every month it writes down how many people live in your regions, keeps the figures in its
-- own data file (which follows the save), tells the bus, answers anyone who asks, and adds two commands.
-- To switch it on, put a line   popwatch   in plugins\plugins.txt. The reference is PLUGINS.md.

return {
    name = "popwatch",                 -- the same as the folder's name
    title = "Population watch",
    version = "1.0.0",
    api = "1",                         -- the Domesday API it was written for
    about = "A small example mod: on the first day of each month it notes how many people live in your lands and keeps the figures with your save (two years of them unless you set otherwise). It changes nothing in play.",
    author = "Domesday samples",

    -- the player can change these in the editor's Mod page; api.settings holds the values in use
    settings = {
        ENABLED = { type = "bool", default = true, text = "Note the population on the first day of each month. Off: nothing is noted; the figures already kept stay." },
        KEEP_MONTHS = { type = "number", default = 24, min = 1, max = 240, text = "Months of figures kept" },
    },

    start = function(api)
        -- the plugin's data: always ask the store, since loading a save swaps it for that save's copy
        local function months()
            local data = api.store.get()
            data.months = data.months or {}
            return data.months
        end

        local function note()
            local cal, pop = api.view.calendar(), api.view.population()
            if not (cal and pop) then return nil end            -- in the menu, or a loading screen
            local list = months()
            local last = list[#list]
            if last and last.daysTotal == cal.daysTotal then return last end   -- already written today
            local row = { daysTotal = cal.daysTotal, year = cal.year, month = cal.month, people = pop.total }
            list[#list + 1] = row
            while #list > api.settings.KEEP_MONTHS do table.remove(list, 1) end
            api.store.save()
            -- (the Mod page's "Said lately" is the only place a player sees this mod: each month's figure is said there)
            pcall(function()
                api.log(string.format("year %d month %d: %d people%s", row.year, row.month, row.people,
                    last and string.format(" (%+d since the last count)", row.people - last.people) or ""))
            end)
            api.emit("popwatch.month", { people = row.people, change = last and (row.people - last.people) or nil, year = row.year, month = row.month })
            return row
        end

        -- the first day of every month (switched off: nothing is noted; note_now below still works)
        api.onMonth(function() if api.settings.ENABLED ~= false then return note() end end)

        -- a question any feature or plugin may ask:  Domesday.ask("popwatch.months")
        api.provide("popwatch.months", function() return months() end)

        -- commands, for the bridge or the editor's HTTP API: popwatch_report, popwatch_note_now
        api.command("report", function()
            local list, lines = months(), {}
            for i, r in ipairs(list) do
                local prev = list[i - 1]
                lines[#lines + 1] = string.format("year %d month %d: %d people%s", r.year, r.month, r.people,
                    prev and string.format(" (%+d)", r.people - prev.people) or "")
            end
            return { months = #list, lines = lines }
        end)
        api.command("note_now", function() local r = note(); return { ok = r ~= nil, row = r } end)

        api.log("watching; " .. #months() .. " months written so far")
    end,
}
