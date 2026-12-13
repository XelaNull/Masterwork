-- Rain watch: counts rainy days in a row and remembers the longest run. Reads only; pulls no levers.
-- Once each game day it reads the weather; a day is rainy when raining >= RAIN_AT.
-- Its data (current run, longest run and the day that run ended) lives in the plugin's store, so it follows the save.

return {
    name = "rainwatch",
    title = "Rain watch",
    version = "1.0.0",
    api = "1",
    about = "A small example mod: counts rainy days in a row and remembers the longest run. It changes nothing in play.",
    author = "Domesday samples",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Count rainy days in a row. Off: nothing is counted; the longest run so far is kept." },
        RAIN_AT = { type = "number", default = 0.3, min = 0, max = 1, text = "A day counts as rainy when the game's rain strength (0 to 1) is at or above this at the start of the day." },
    },

    start = function(api)
        -- always reach the data through the store: loading a save swaps it for that save's copy
        local function data()
            local d = api.store.get()
            d.run = d.run or 0
            d.longest = d.longest or 0
            return d
        end

        local function threshold()
            local t = tonumber(api.settings.RAIN_AT) or 0.3
            if t < 0 then t = 0 elseif t > 1 then t = 1 end
            return t
        end

        api.onDay(function(cal)
            if api.settings.ENABLED == false then return end    -- switched off: nothing counted (the record is kept)
            local weather = api.view.weather()
            if not (cal and weather) then return end
            local d = data()
            local today = cal.daysTotal
            if d.lastDay == today then return end               -- already counted today

            local raining = tonumber(weather.raining) or 0
            -- a run only continues from yesterday; a gap (a jump in the calendar) starts afresh
            if d.lastDay == nil or today ~= d.lastDay + 1 then d.run = 0 end

            if raining >= threshold() then
                d.run = d.run + 1
            else
                -- (the Mod page's "Said lately" is the only place a player sees this mod: a run of rain that ends is said there)
                if d.run >= 2 then api.log("the rain stopped after " .. d.run .. " days") end
                d.run = 0
            end
            d.lastDay = today
            d.lastRaining = raining

            if d.run > d.longest then
                d.longest = d.run
                d.longestEnded = today
                api.emit("rainwatch.record", { run = d.run, daysTotal = today })
                api.log("new longest run of rain: " .. d.run .. " days")
            end
            api.store.save()
        end)

        api.command("status", function(args)
            local d = data()
            local weather = api.view.weather()
            return {
                threshold = threshold(),
                run = d.run,
                longest = d.longest,
                longestEnded = d.longestEnded,
                raining = weather and weather.raining or nil,  -- the weather right now
                rainingAtDayStart = d.lastRaining,             -- what the day handler read
                lastDay = d.lastDay,
                today = (api.view.calendar() or {}).daysTotal,
            }
        end)

        local d = data()
        api.log("watching the rain; longest run so far " .. d.longest .. " days")
    end,
}
