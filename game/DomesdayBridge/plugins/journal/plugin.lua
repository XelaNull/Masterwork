-- The life journal: a built-in Domesday plugin (PLATFORM.md phase 5; moved out of mod_villager.lua 2026-12-01).
-- For every person of the player's town it keeps a page: the day first seen, the family's work, home and wants,
-- illness, a new rank in a trade, people gone from the household; and for the town, storms, heavy rain, snow,
-- drought, hard frost, winters and the village events. Each change is also one event on the bus (person.arrived,
-- person.died, person.left, person.rank, family.work, family.home, family.wants), which the warehouse keeps.
-- Reads only. Its data is data\villager.lua, the file the villager feature kept, so every save's copy still fits.
-- The villager card asks it: Domesday.ask("journal.person", unit) and Domesday.ask("journal.level").
-- It runs under the villager feature's game-update check (Bridge.featureOn("villager")), as it did inside it.
--
-- Which household is which (2026-12-12). The game keeps a region's families in a list and knows a family only by
-- its place in it; when a family leaves, every later family moves up one place. The journal's keys hold that place
-- too ("<region>|<place>|<name>": the card, the chronicle and the editor's People page look people up by it), so the
-- records are made to FOLLOW their household: whenever a region's number of families changes (and once after a save
-- is loaded) the households on record are matched to the families now in the list by the people in them, and
--   * a household found at another place has its records moved there, without a line;
--   * a household found nowhere has left: each of its people gets "Left the household" once (and person.left on
--     the bus), and its pages are put away under "<region>|gone<N>|<name>" (N counts the households that left), out
--     of the way of the household that now stands at that place. A region with no family left is still looked at.
-- A household is believed gone only when two looks, five seconds apart, miss the same ones (a save being loaded
-- must not empty the journal). Until 2026-12-12 the records stayed at their place: every family after one that left
-- got false "Left the household" and "Joined the household" lines, and the last place was never closed. Records
-- of that time need no change of form: the first look after a load moves and closes what is left over (see
-- applyPlan). journal_households shows the list beside the records; journal_selftest replays a lost game's leavings.

return {
    name = "journal",
    title = "Life journal",
    version = "2.1.0",
    api = "1",
    about = "Keeps a life story for every villager (arrival, work, home, hunger, sickness, new ranks, who left) and a chronicle of the village's weather and events, for the villager card and the editor.",
    author = "Domesday",
    storeFile = "villager.lua",        -- a built-in plugin's own file name (the saves' copies are under this name)

    settings = {
        ENABLED = { type = "bool", default = true, text = "Keep a life journal for every villager" },
        FAMILIES_PER_TICK = { type = "number", default = 3, min = 1, max = 20, text = "Families the journal looks at every three seconds. More families: changes are noticed sooner, at a small cost in speed." },
        SAVE_SECONDS = { type = "number", default = 120, min = 10, max = 1200, text = "Shortest time between two writes of the journal to disk, in seconds. It is also written whenever the game saves." },
        MAX_ENTRIES = { type = "number", default = 30, min = 5, max = 500, text = "Most journal lines kept for one person. The oldest go first." },
        MAX_VILLAGE = { type = "number", default = 120, min = 10, max = 2000, text = "Most lines kept in the village chronicle. The oldest go first." },
    },

    start = function(api)
        Bridge.G.journal = Bridge.G.journal or {}
        local S = Bridge.G.journal                 -- survives a reload of this file: the pass in progress, the weather seen
        local CFG = api.settings
        local valid = Bridge.valid
        local function str(v) local ok, s = pcall(function() return v:ToString() end); return ok and s or nil end
        local function num(v) return tonumber(v) or 0 end

        -- ------------------------------------------------ game tables (paths cached, never objects)
        S.tr, S.tablePath, S.jobOf = S.tr or {}, S.tablePath or {}, S.jobOf or {}
        -- Is this object really a building? Asked before reading any building field of an object the game hands over
        -- (a task's target can be something else; 2026-12-01 a click on a cart puller crashed the game).
        local function isBuilding(b)
            if not valid(b) then return false end
            local ok, yes = pcall(function()
                local cls = StaticFindObject("/Script/ManorLords.SMBuildingMaster")
                return valid(cls) and b:IsA(cls) == true
            end)
            return ok and yes == true
        end
        local function tbl(name)
            local p = S.tablePath[name]
            if p then local t = StaticFindObject(p); if valid(t) then return t end; S.tablePath[name] = nil end
            for _, d in ipairs(FindAllOf("DataTable") or {}) do
                if valid(d) then
                    local full = d:GetFullName()
                    if full:match("[^.]+$") == name then S.tablePath[name] = full:match("^%S+%s+(.+)$"); return d end
                end
            end
            return nil
        end
        -- the game's own words in the player's language (Domesday.rowText), cached per language
        -- (named gameWord, not tr: the translation layer's source scan takes the first text of every tr(...) for a
        -- text of the mod's own to translate, and listed the game's table names as untranslated)
        local function gameWord(tableName, key)
            local D = Bridge.Domesday
            local lang = (D and type(D.lang) == "function" and D.lang()) or "en_US"
            local T = S.tr[lang .. "|" .. tableName]
            if not T then T = {}; S.tr[lang .. "|" .. tableName] = T end
            local v = T[key]
            if v == nil then
                v = false
                local t = tbl(tableName)
                if t then
                    local ok, s = pcall(function()
                        local r = t:FindRow(key)
                        if not r then return nil end
                        if D and type(D.rowText) == "function" then return D.rowText(r) end
                        return r.en_US:ToString()
                    end)
                    if ok and type(s) == "string" and s ~= "" then v = s end
                end
                T[key] = v
            end
            return v or nil
        end
        local function buildingName(b)
            if not isBuilding(b) then return nil end
            local bt = num(b.Data.bType)
            return gameWord("DT_Translation_BuildingNames", "buildingID_" .. bt) or ("building " .. bt)
        end
        local function jobOfType(bt)
            local j = S.jobOf[bt]
            if j == nil then
                j = 0
                local t = tbl("buildingStats")
                if t then pcall(function() local r = t:FindRow(tostring(bt)); if r then j = num(r.job) end end) end
                S.jobOf[bt] = j
            end
            return j
        end
        -- the number of the trade a family works at (the game's job id; 0 when there is none)
        local function jobId(work, home)
            if not isBuilding(work) then return 0 end
            local job = jobOfType(num(work.Data.bType))
            if job == 0 and valid(home) and work:GetAddress() == home:GetAddress() then pcall(function() job = num(work.artisanJob) end) end
            return job
        end
        local function jobName(work, home)
            local job = jobId(work, home)
            if job == 0 then return nil end
            return gameWord("DT_Translation_Jobs", "JobID_" .. job)
        end

        -- ------------------------------------------------ the town
        local function calendar()
            local tc = FindFirstOf("TemporalComponent")
            if not valid(tc) then return nil end
            local c = { day = num(tc.daysTotal), year = num(tc.Year), season = num(tc.Season), month = num(tc.month),
                        raining = num(tc.raining), snowing = num(tc.snowing), storm = tc.enableThunderstorm == true,
                        drought = tc.isDrought == true, temp = nil }
            pcall(function() c.temp = tc.TemperatureCurve:GetFloatValue(tc.day) end)
            return c
        end
        -- the player's regions, one with no family left too (its last household has to be closed in the journal)
        local function myRegions()
            local pawn = Bridge.playerPawn and Bridge.playerPawn()
            if not valid(pawn) then return {} end
            local addr, out = pawn:GetAddress(), {}
            for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
                if valid(r) then
                    local ok, mine = pcall(function() return r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr end)
                    if ok and mine then out[#out + 1] = r end
                end
            end
            return out
        end
        local function regionKey(r) return r:GetFullName():match("[^.:]+$") end
        local function familyOf(u)
            if not valid(u) then return nil end
            local id, addr = num(u.workerFamilyID), u:GetAddress()
            for _, r in ipairs(myRegions()) do
                local wf = r.workerFamilies
                if id >= 0 and id < #wf then
                    local m = wf[id + 1].familyMembers
                    for j = 1, #m do if valid(m[j]) and m[j]:GetAddress() == addr then return r, id end end
                end
            end
            return nil
        end

        -- ------------------------------------------------ the journal's data (data\villager.lua, through the store)
        local function data()
            local d = api.store.get()
            d.v = d.v or 1
            if type(d.levels) ~= "table" then d.levels = {} end
            return d
        end
        local function level()
            local d = data()
            local name = Bridge.levelName and Bridge.levelName() or "?"
            S.lname = name                              -- (for townTick: asking the level's name is not free)
            local L = d.levels[name]
            if type(L) ~= "table" then L = { people = {}, fam = {}, village = {}, passes = 0 }; d.levels[name] = L end
            L.people = L.people or {}; L.fam = L.fam or {}; L.village = L.village or {}; L.passes = L.passes or 0
            return L
        end
        local function save(now)
            if not S.dirty then return end
            if not now and S.savedAt and os.time() - S.savedAt < CFG.SAVE_SECONDS then return end
            api.store.save()
            S.dirty, S.savedAt = false, os.time()
        end
        -- (more: plain numbers kept with a line so that the card can say it in the player's language; a new rank
        -- carries k = "rank", r = the rank, job = the game's job id)
        local function addEntry(P, day, text, more)
            P.j = P.j or {}
            local last = P.j[#P.j]
            if last and last.t == text and day - num(last.d) < 3 then return end
            local e = { d = day, t = text }
            if type(more) == "table" then for k, v in pairs(more) do e[k] = v end end
            P.j[#P.j + 1] = e
            while #P.j > CFG.MAX_ENTRIES do table.remove(P.j, 1) end
            S.dirty = true
        end
        local function addVillage(L, day, kind, text)
            for i = #L.village, math.max(1, #L.village - 6), -1 do
                local e = L.village[i]
                if e.k == kind and day - num(e.d) < 3 and (kind ~= "event" or e.t == text) then return end
            end
            L.village[#L.village + 1] = { d = day, k = kind, t = text }
            while #L.village > CFG.MAX_VILLAGE do table.remove(L.village, 1) end
            S.dirty = true
        end

        -- the town's weather and the village events, a few reads per tick
        local function townTick(L, c)
            local W = S.weather or {}
            S.weather = W
            local function edge(key, now, kind, text)
                if now and not W[key] then addVillage(L, c.day, kind, text) end
                W[key] = now
            end
            edge("storm", c.storm, "storm", "A thunderstorm")
            if c.raining > 0.6 then edge("rain", true, "rain", "Heavy rain") elseif c.raining < 0.3 then W.rain = false end
            if c.snowing > 0.3 then edge("snow", true, "snow", "Snow") elseif c.snowing < 0.1 then W.snow = false end
            edge("drought", c.drought, "drought", "Drought")
            if c.temp and c.temp < -5 then edge("frost", true, "frost", "A hard frost") elseif c.temp and c.temp > -2 then W.frost = false end
            if W.season ~= nil and W.season ~= c.season and c.season == 0 then addVillage(L, c.day, "winter", "Winter came") end
            W.season = c.season
            -- mod_events' log of answered events (read only)
            pcall(function()
                local E = Bridge.G.events and Bridge.G.events.data and Bridge.G.events.data.levels
                local lv = E and E[S.lname or Bridge.levelName()]
                local lg = lv and lv.log
                if type(lg) ~= "table" then return end
                local seen = num(L.eventsSeen)
                if #lg < seen then seen = 0 end
                for i = seen + 1, #lg do
                    local e = lg[i]
                    if type(e) == "table" and type(e.text) == "string" then
                        -- only an event the village saw answered (or left unanswered) is village talk, by its
                        -- title; the log's other lines are the events mod's working notes
                        local title = e.text:match('^(.-): you chose "') or e.text:match("^(.-): no answer was given") or e.text:match("^(.-): the guests left")
                        if title and title ~= "" then addVillage(L, num(e.day) > 0 and num(e.day) or c.day, "event", title) end
                    end
                end
                if #lg ~= seen then L.eventsSeen = #lg; S.dirty = true end
            end)
        end

        local function csKey(cs)
            return table.concat({ num(cs.hunger), num(cs.cold), num(cs.ale), num(cs.garments), num(cs.footwear), num(cs.sickness), num(cs.injured) }, ",")
        end
        local function csParse(key)
            local v = {}
            for n in tostring(key):gmatch("[^,]+") do v[#v + 1] = tonumber(n) or 0 end
            return { hunger = v[1], cold = v[2], ale = v[3], garments = v[4], footwear = v[5], sickness = v[6], injured = v[7] }
        end
        local function wants(cs)
            return { food = num(cs.hunger) ~= 2, fuel = num(cs.cold) ~= 2, clothes = num(cs.garments) ~= 2 or num(cs.footwear) ~= 2,
                     ill = num(cs.sickness) > 0, hurt = num(cs.injured) > 0 }
        end
        local function locKey(b)
            if not valid(b) then return "none" end
            local l = b:K2_GetActorLocation()
            return math.floor(l.X / 100 + 0.5) .. "," .. math.floor(l.Y / 100 + 0.5)
        end
        local function tradeOf(work)
            if not isBuilding(work) then return nil end
            local w = api.ask("expertise.workplaceRank", work)
            return type(w) == "table" and w.trade or nil
        end

        -- who is in a family now: living (the journal's name key -> role), list ({ key, name, u } of the living),
        -- died (name -> true: still listed, but dead)
        local function membersOf(f)
            local living, list, count, died = {}, {}, {}, {}
            local m = f.familyMembers
            for j = 1, #m do
                local u = m[j]
                if valid(u) and u.dead then
                    local nm = str(u.DisplayName)
                    if nm and nm ~= "" then died[nm] = true end      -- still listed, but dead: gone by death, not by leaving
                elseif valid(u) then
                    local nm = str(u.DisplayName)
                    if nm and nm ~= "" then
                        count[nm] = (count[nm] or 0) + 1
                        local key = count[nm] > 1 and (nm .. "#" .. count[nm]) or nm
                        living[key] = num(u.assignedUnitRole)
                        list[#list + 1] = { key = key, name = nm, u = u }
                    end
                end
            end
            return living, list, died
        end

        -- ------------------------------------------------ which household is which (see the top of this file)
        local HOLD_SECONDS = 5          -- two looks this far apart must miss the same households before they are closed
        S.count, S.hold, S.redo = S.count or {}, S.hold or {}, S.redo or {}
        -- a region's families as they stand in the game's list now, as plain values: n, present[place] = { names =
        -- { name key -> role, -1 for one listed dead }, n, home }, and here = every living name (without "#2")
        local function readPresent(r)
            local wf = r.workerFamilies
            local n, present, here = #wf, {}, {}
            for i = 0, n - 1 do
                local f = wf[i + 1]
                local living, _, died = membersOf(f)
                local names, k = {}, 0
                for key, role in pairs(living) do
                    names[key] = role; k = k + 1
                    here[(key:gsub("#%d+$", ""))] = true
                end
                for nm in pairs(died) do if names[nm] == nil then names[nm] = -1; k = k + 1 end end
                present[i] = { names = names, n = k, home = locKey(f.familyHome) }
            end
            return n, present, here
        end
        -- Match the households on record to the families in the list (plain tables only). A pair is possible when
        -- it shares at least one name; the best pairs are taken first: most shared names, fewest names on one side
        -- only, then the same home, the same roles, the same place. A family that shares nobody with any record
        -- keeps the record at its own place only when one of the two has no names to compare.
        -- Returns nil when the region has nothing on record, else { stored = { place -> record }, placeOf =
        -- { old place -> place now }, leavers = { old places, sorted }, moves = how many stand at another place }.
        local function planHouseholds(L, rkey, n, present)
            local prefix = rkey .. "|"
            local stored, any = {}, false
            for fkey, F in pairs(L.fam) do
                if type(F) == "table" and fkey:sub(1, #prefix) == prefix then
                    local s = tonumber(fkey:sub(#prefix + 1))
                    if s then stored[s] = F; any = true end
                end
            end
            if not any then return nil end
            local idx, size = {}, {}                    -- name key -> the records that hold it; names in a record
            for s, F in pairs(stored) do
                local k = 0
                if type(F.names) == "table" then
                    for key in pairs(F.names) do
                        k = k + 1
                        local l = idx[key]
                        if not l then l = {}; idx[key] = l end
                        l[#l + 1] = s
                    end
                end
                size[s] = k
            end
            local cand = {}
            for i = 0, n - 1 do
                local P, votes, roles = present[i], {}, {}
                for key, role in pairs(P.names) do
                    local l = idx[key]
                    if l then
                        for _, s in ipairs(l) do
                            votes[s] = (votes[s] or 0) + 1
                            if stored[s].names[key] == role then roles[s] = (roles[s] or 0) + 1 end
                        end
                    end
                end
                for s, v in pairs(votes) do
                    local score = v * 100 - (size[s] - v) * 10 - (P.n - v) * 10 + (roles[s] or 0) * 2
                    if P.home ~= "none" and stored[s].home == P.home then score = score + 15 end
                    if s == i then score = score + 1 end
                    cand[#cand + 1] = { i = i, s = s, score = score }
                end
            end
            table.sort(cand, function(a, b)
                if a.score ~= b.score then return a.score > b.score end
                if a.i ~= b.i then return a.i < b.i end
                return a.s < b.s
            end)
            local from, placeOf = {}, {}                -- place now -> old place, and back
            for _, e in ipairs(cand) do
                if from[e.i] == nil and placeOf[e.s] == nil then from[e.i] = e.s; placeOf[e.s] = e.i end
            end
            for i = 0, n - 1 do
                if from[i] == nil and stored[i] and placeOf[i] == nil and (present[i].n == 0 or size[i] == 0) then from[i] = i; placeOf[i] = i end
            end
            local leavers, moves = {}, 0
            for s in pairs(stored) do
                if placeOf[s] == nil then leavers[#leavers + 1] = s elseif placeOf[s] ~= s then moves = moves + 1 end
            end
            table.sort(leavers)
            return { stored = stored, placeOf = placeOf, leavers = leavers, moves = moves }
        end
        -- Carry a plan out on the records (plain tables only; emit is the bus, or a list's collector in the self-test).
        -- live: the list was watched until now, so a household that is missing left today: a line and person.left
        -- for each of its people. Not live (the first look after a load, or after the mod was off): nobody saw it
        -- happen, so nothing goes on the bus and the day is the last one the household was seen on; and a page whose
        -- name still lives in the region is closed without a line (stale = true), for it may be that same person's
        -- older page: the fault this replaces left such copies at the places past the end of the list.
        local function applyPlan(L, rkey, plan, here, day, live, emit)
            local prefix = rkey .. "|"
            local stored, placeOf = plan.stored, plan.placeOf
            local byPlace = {}                          -- the pages of every household that moves or leaves
            for key, p in pairs(L.people) do
                if type(p) == "table" and key:sub(1, #prefix) == prefix then
                    local place, nameKey = key:sub(#prefix + 1):match("^(%d+)|(.*)$")
                    place = tonumber(place)
                    if place and stored[place] and placeOf[place] ~= place then
                        local l = byPlace[place]
                        if not l then l = {}; byPlace[place] = l end
                        l[#l + 1] = { key = key, nameKey = nameKey, p = p }
                    end
                end
            end
            local put = {}                              -- pages to write back under their new keys, when all are taken out
            for _, s in ipairs(plan.leavers) do
                local F = stored[s]
                L.leftN = math.floor(num(L.leftN)) + 1
                local tag = "gone" .. L.leftN
                local gday = day
                if not live and tonumber(F.d) and tonumber(F.d) < day then gday = tonumber(F.d) end
                for _, e in ipairs(byPlace[s] or {}) do
                    local gp = e.p
                    if not gp.gone then
                        gp.gone = gday
                        local base = e.nameKey:gsub("#%d+$", "")
                        if live or not here[base] then
                            addEntry(gp, gday, "Left the household")
                            if live then emit("person.left", { village = rkey, fam = s, name = gp.n or base, role = gp.r, first = gp.first }) end
                        else
                            gp.stale = true
                        end
                    end
                    L.people[e.key] = nil
                    gp.f, gp.was = tag, s               -- (f stays the middle part of the key; was = the place it had)
                    put[#put + 1] = { key = prefix .. tag .. "|" .. e.nameKey, p = gp }
                end
                L.fam[prefix .. s] = nil
            end
            local famPut = {}
            for s, i in pairs(placeOf) do
                if i ~= s then
                    for _, e in ipairs(byPlace[s] or {}) do
                        L.people[e.key] = nil
                        e.p.f = i
                        put[#put + 1] = { key = prefix .. i .. "|" .. e.nameKey, p = e.p }
                    end
                    famPut[i] = stored[s]
                    L.fam[prefix .. s] = nil
                end
            end
            for i, F in pairs(famPut) do L.fam[prefix .. i] = F end
            for _, e in ipairs(put) do L.people[e.key] = e.p end
            S.dirty = true
        end
        -- one region: read the list, match, and move or close what the match says. Households that seem gone are
        -- closed at the second look that misses the same ones; until then the region's census waits (S.hold).
        local function alignRegion(L, r, rkey, c)
            local n, present, here = readPresent(r)
            local plan = planHouseholds(L, rkey, n, present)
            if plan and #plan.leavers > 0 then
                local sig = n .. ":" .. table.concat(plan.leavers, ",")
                local h = S.hold[rkey]
                if not h or h.sig ~= sig then S.hold[rkey] = { at = os.time(), sig = sig }; return end
                if os.time() - h.at < HOLD_SECONDS then return end
            end
            S.hold[rkey] = nil
            if plan and (#plan.leavers > 0 or plan.moves > 0) then
                applyPlan(L, rkey, plan, here, c.day, S.count[rkey] ~= nil, api.emit)
                S.aligns = (S.aligns or 0) + 1
                S.lastAlign = "day " .. c.day .. ", " .. rkey .. ": " .. #plan.leavers .. " left, " .. plan.moves .. " moved to another place"
            end
            S.count[rkey], S.redo[rkey] = n, nil
        end

        -- one family: who is in it, its work, its home, its wants; journal lines and one bus event per change
        local function censusFamily(L, r, rkey, id, c, first)
            local f = r.workerFamilies[id + 1]
            local fkey = rkey .. "|" .. id
            local F = L.fam[fkey]
            local newFam = F == nil
            local work, home = f.assignedTo, f.familyHome
            local living, list, died = membersOf(f)
            if not newFam and type(F.names) == "table" and next(F.names) ~= nil and next(living) ~= nil then
                -- the record at this place and the family at this place share nobody: the list has shifted unseen.
                -- Write nothing; the region is matched again before the next families are looked at.
                local shared = false
                for key in pairs(living) do if F.names[key] ~= nil then shared = true; break end end
                if not shared then for nm in pairs(died) do if F.names[nm] ~= nil then shared = true; break end end end
                if not shared then S.redo[rkey] = true; return end
            end
            if newFam then F = { names = {} }; L.fam[fkey] = F end
            if type(F.names) ~= "table" then F.names = {} end
            local function P(key, name, role)
                local pk = fkey .. "|" .. key
                local p = L.people[pk]
                if type(p) ~= "table" or p.gone then
                    p = { n = name, r = role, f = id, rk = rkey, first = c.day, fy = c.year, fs = c.season, j = {} }
                    L.people[pk] = p
                    S.dirty = true
                    if first then addEntry(p, c.day, "Already in the village when this chronicle began")
                    elseif newFam then addEntry(p, c.day, "Came to " .. tostring(str(r.regionName) or "the village") .. " with the family")
                    else addEntry(p, c.day, "Joined the household (born, wed or taken in)") end
                    if not first then api.emit("person.arrived", { village = rkey, fam = id, name = name, role = role, how = newFam and "came with the family" or "joined the household" }) end
                end
                p.r = role
                return p
            end
            local people = {}
            for _, e in ipairs(list) do people[#people + 1] = { p = P(e.key, e.name, living[e.key]), u = e.u, name = e.name } end
            for key in pairs(F.names) do
                if living[key] == nil then
                    local gp = L.people[fkey .. "|" .. key]
                    if type(gp) == "table" and not gp.gone then
                        gp.gone = c.day
                        local base = tostring(key):gsub("#%d+$", "")
                        local dead = died[base] == true
                        if dead then gp.died = true end              -- (the villager card mourns only the dead)
                        addEntry(gp, c.day, dead and "Died" or "Left the household")
                        api.emit(dead and "person.died" or "person.left", { village = rkey, fam = id, name = gp.n or base, role = gp.r, first = gp.first })
                        for _, q in ipairs(people) do addEntry(q.p, c.day, (gp.n or base) .. (dead and " died" or " left the household")) end
                    end
                end
            end
            F.names = living
            local wbt = valid(work) and num(work.Data.bType) or 0
            if not newFam and F.job ~= nil and F.job ~= wbt then
                local text = wbt == 0 and "The family was left without work" or ("The family was set to work: " .. (jobName(work, home) or buildingName(work) or "?"))
                local more = wbt ~= 0 and { k = "work", job = math.floor(num(jobId(work, home))), bt = math.floor(wbt) } or nil
                for _, q in ipairs(people) do addEntry(q.p, c.day, text, more) end
                api.emit("family.work", { village = rkey, fam = id, from = F.job, to = wbt, text = text, people = #people })
            end
            F.job = wbt
            local hk = locKey(home)
            if not newFam and F.home ~= nil and F.home ~= hk then
                local text = hk == "none" and "Lost the roof over their heads" or ("Moved to a new home: " .. (buildingName(home) or "?"))
                local more = (hk ~= "none" and isBuilding(home)) and { k = "home", bt = math.floor(num(home.Data.bType)) } or nil
                for _, q in ipairs(people) do addEntry(q.p, c.day, text, more) end
                api.emit("family.home", { village = rkey, fam = id, text = text, people = #people })
            end
            F.home = hk
            local ck = csKey(f.ConsumptionStatus)
            if not newFam and F.cs ~= nil and F.cs ~= ck and tostring(F.cs):find(",", 1, true) then
                local was, now = wants(csParse(F.cs)), wants(f.ConsumptionStatus)
                local lines = {}
                if now.food and not was.food then lines[#lines + 1] = "Went short of food" end
                if was.food and not now.food then lines[#lines + 1] = "Food on the table again" end
                if now.fuel and not was.fuel then lines[#lines + 1] = "Went short of firewood" end
                if now.clothes and not was.clothes then lines[#lines + 1] = "Went short of clothes or shoes" end
                if now.ill and not was.ill then lines[#lines + 1] = "Sickness in the household" end
                if was.ill and not now.ill then lines[#lines + 1] = "The sickness passed" end
                if now.hurt and not was.hurt then lines[#lines + 1] = "Someone in the household was hurt" end
                if was.fuel and not now.fuel then lines[#lines + 1] = "Firewood for the hearth again" end
                if was.clothes and not now.clothes then lines[#lines + 1] = "Clothed and shod again" end
                if was.hurt and not now.hurt then lines[#lines + 1] = "The hurt has mended" end
                for _, l in ipairs(lines) do
                    for _, q in ipairs(people) do addEntry(q.p, c.day, l) end
                    api.emit("family.wants", { village = rkey, fam = id, text = l, people = #people })
                end
            end
            F.cs = ck
            F.d = c.day
            -- ranks in the family's trade (the workshop expertise feature; nothing when it is not there)
            local trade = tradeOf(work)
            if trade and api.has("expertise.personRank") then
                for _, q in ipairs(people) do
                    local pr = api.ask("expertise.personRank", q.u, trade)
                    if type(pr) == "table" and pr.known then
                        q.p.rank = q.p.rank or {}
                        local was = q.p.rank[trade]
                        if was ~= nil and pr.rank > was then
                            local rn = tostring(pr.rankName):lower()
                            addEntry(q.p, c.day, "Became " .. (rn:match("^[aeiou]") and "an " or "a ") .. rn .. " " .. tostring(jobName(work, home) or "in the trade"):lower(),
                                { k = "rank", r = math.floor(num(pr.rank)), job = math.floor(num(jobId(work, home))) })
                            api.emit("person.rank", { village = rkey, fam = id, name = q.name, rank = rn, trade = tostring(jobName(work, home) or trade) })
                            q.p.rankDay = c.day
                        end
                        if was ~= pr.rank then q.p.rank[trade] = pr.rank; S.dirty = true end
                    end
                end
            end
        end

        local function tick()
            if not CFG.ENABLED then return end
            if Bridge.featureOn and not Bridge.featureOn("villager") then return end    -- the villager feature's game-update check
            local c = calendar()
            if not c then return end
            local L = level()
            townTick(L, c)
            local regions = myRegions()
            if #regions == 0 then return end
            local byKey = {}
            for _, r in ipairs(regions) do byKey[regionKey(r)] = r end
            -- which household is which: one number read a region when nothing changed; the whole list is read only
            -- when the number of families changed, once after a load, or when the census met strangers at a place
            for rk in pairs(S.hold) do if not byKey[rk] then S.hold[rk] = nil end end
            local ta, looked = os.clock(), false
            for rk, r in pairs(byKey) do
                local n, h = #r.workerFamilies, S.hold[rk]
                if (h and os.time() - h.at >= HOLD_SECONDS) or (not h and (S.count[rk] ~= n or S.redo[rk])) then
                    local ok, err = pcall(alignRegion, L, r, rk, c)
                    if not ok then
                        -- (the census goes on by place, as it always did, until the number of families changes again)
                        S.lastError = "households: " .. tostring(err)
                        S.hold[rk], S.redo[rk], S.count[rk] = nil, nil, n
                    end
                    looked = true
                end
            end
            if looked then S.alignMs = math.floor((os.clock() - ta) * 10000 + 0.5) / 10 end
            if not S.pass or S.pass.i > #S.pass.list then
                -- (a pass over no family at all is not a pass: a region still empty when the game begins must not
                -- use up the first pass, the one that writes "Already in the village when this chronicle began")
                if S.pass and #S.pass.list > 0 then L.passes = L.passes + 1; S.dirty = true end
                local list = {}
                for _, r in ipairs(regions) do
                    local rk = regionKey(r)
                    for i = 1, #r.workerFamilies do list[#list + 1] = { rk = rk, id = i - 1 } end
                end
                S.pass = { list = list, i = 1, started = os.time() }
                if L.began == nil and #list > 0 then L.began = c.day; S.dirty = true end
            end
            local first = L.passes == 0
            local t0, n = os.clock(), 0
            while S.pass.i <= #S.pass.list and n < CFG.FAMILIES_PER_TICK do
                local e = S.pass.list[S.pass.i]
                if S.hold[e.rk] then break end          -- a household of this region seems gone: wait for the second look
                S.pass.i = S.pass.i + 1
                local r = byKey[e.rk]
                if r and e.id < #r.workerFamilies then
                    local ok, err = pcall(censusFamily, L, r, e.rk, e.id, c, first)
                    if not ok then S.lastError = "census: " .. tostring(err) end
                    n = n + 1
                end
            end
            S.censusMs = math.floor((os.clock() - t0) * 10000 + 0.5) / 10
            save(false)
        end
        api.every(3, tick, "census")

        -- ------------------------------------------------ what others ask
        -- a live unit's page: record, level (nil and the level when the person is not in the journal yet)
        api.provide("journal.person", function(u)
            local r, id = familyOf(u)
            local L = level()
            if not r then return nil, L end
            local p = L.people[regionKey(r) .. "|" .. id .. "|" .. (str(u.DisplayName) or "?")]
            if type(p) == "table" and not p.gone then return p, L end
            return nil, L
        end)
        api.provide("journal.level", function() return level() end)
        api.provide("journal.status", function()
            local L = level()
            local living, all, fams = 0, 0, 0
            for _, p in pairs(L.people) do all = all + 1; if type(p) == "table" and not p.gone then living = living + 1 end end
            for _ in pairs(L.fam) do fams = fams + 1 end
            local waiting = {}
            for rk in pairs(S.hold) do waiting[#waiting + 1] = rk end
            return { people = all, living = living, families = fams, townLines = #L.village, passes = L.passes, began = L.began or "not yet",
                     passAt = S.pass and (S.pass.i - 1) .. " of " .. #S.pass.list or "-", censusMs = S.censusMs or 0, dirty = S.dirty == true, lastError = S.lastError,
                     householdsLeft = num(L.leftN), aligns = S.aligns or 0, lastAlign = S.lastAlign or "none yet", alignMs = S.alignMs or 0,
                     waiting = #waiting > 0 and table.concat(waiting, ", ") or "nothing" }
        end)
        api.command("status", function() return api.ask("journal.status") end)

        -- journal_households: every region's list of families beside the journal's records, place by place. Reads
        -- only (the same reads as one look at the whole list); changes nothing.
        api.command("households", function()
            local L = level()
            local function namesOf(t)
                local l = {}
                for k in pairs(type(t) == "table" and t or {}) do l[#l + 1] = tostring(k) end
                table.sort(l)
                return table.concat(l, ", ")
            end
            local out = {}
            for _, r in ipairs(myRegions()) do
                local rk = regionKey(r)
                local prefix = rk .. "|"
                local n, present = readPresent(r)
                local places, differ, kept = {}, 0, 0
                for i = 0, n - 1 do
                    local F = L.fam[prefix .. i]
                    local now, was = namesOf(present[i].names), F and namesOf(F.names) or "(not looked at yet)"
                    if now ~= was then differ = differ + 1 end
                    places[#places + 1] = i .. ": " .. now .. (now == was and "" or ("   <- on record: " .. was))
                end
                for fkey in pairs(L.fam) do if fkey:sub(1, #prefix) == prefix then kept = kept + 1 end end
                out[#out + 1] = { region = rk, families = n, onRecord = kept, differ = differ, waiting = S.hold[rk] ~= nil, places = places }
            end
            return { regions = out, householdsLeft = num(L.leftN), aligns = S.aligns or 0, lastAlign = S.lastAlign or "none yet", lastError = S.lastError }
        end)

        -- journal_selftest: replays how the families of a lost game left one by one (2026-12-12: the family at
        -- place 2 on day 46, at place 0 on day 61, at place 1 on day 75, then the last two), and a record of the
        -- old form with stale pages past the end of the list, on tables of its own. It touches neither the game
        -- nor the journal's data and puts nothing on the bus.
        api.command("selftest", function()
            local failed, sent, checks = {}, {}, 0
            local function check(name, yes) checks = checks + 1; if not yes then failed[#failed + 1] = name end end
            local function emit(ev, d) sent[#sent + 1] = ev .. " " .. tostring(d.fam) .. "|" .. tostring(d.name) end
            local function town(rk, fams)
                local Lt = { people = {}, fam = {} }
                for place, f in pairs(fams) do
                    Lt.fam[rk .. "|" .. place] = { names = f.names, home = "1,1", d = f.d }
                    for key, role in pairs(f.names) do
                        Lt.people[rk .. "|" .. place .. "|" .. key] = { n = (key:gsub("#%d+$", "")), r = role, f = place, rk = rk, first = 0, j = { { d = 0, t = "Already in the village when this chronicle began" } } }
                    end
                end
                return Lt
            end
            local function look(Lt, rk, day, live, families)
                local present, here = {}, {}
                for i, names in ipairs(families) do
                    local k = 0
                    for key in pairs(names) do k = k + 1; here[(key:gsub("#%d+$", ""))] = true end
                    present[i - 1] = { names = names, n = k, home = "1,1" }
                end
                local plan = planHouseholds(Lt, rk, #families, present)
                if plan then applyPlan(Lt, rk, plan, here, day, live, emit) end
                return plan or { leavers = {}, moves = 0 }
            end
            local function lines(p) return type(p) == "table" and type(p.j) == "table" and #p.j or -1 end
            local wasDirty = S.dirty
            -- the lost game on day 45
            local A, B, C, D, E = { Fritz = 0, Paulus = 2, Ursel = 1 }, { Barbara = 1 }, { Hanns = 0, ["Hanns#2"] = 2 }, { Lorentz = 0, Madalena = 1 }, { Hanns = 2, Herman = 0 }
            local Lt = town("T", { [0] = { names = A, d = 45 }, [1] = { names = B, d = 45 }, [2] = { names = C, d = 45 }, [3] = { names = D, d = 45 }, [4] = { names = E, d = 45 } })
            Lt.people["T|1|Cristoff"] = { n = "Cristoff", r = 0, f = 1, rk = "T", first = 0, gone = 40, j = { { d = 40, t = "Left the household" } } }
            local p = look(Lt, "T", 46, true, { A, B, D, E })
            check("day 46: one household left, two moved", #p.leavers == 1 and p.leavers[1] == 2 and p.moves == 2)
            check("day 46: the leavers are closed once", lines(Lt.people["T|gone1|Hanns"]) == 2 and Lt.people["T|gone1|Hanns#2"].gone == 46 and #sent == 2)
            check("day 46: the others keep their pages", lines(Lt.people["T|2|Lorentz"]) == 1 and lines(Lt.people["T|3|Herman"]) == 1 and Lt.people["T|3|Hanns"].f == 3 and Lt.people["T|4|Hanns"] == nil and Lt.fam["T|4"] == nil and Lt.fam["T|3"].names == E)
            p = look(Lt, "T", 61, true, { B, D, E })
            check("day 61: the first household left", #p.leavers == 1 and p.leavers[1] == 0 and p.moves == 3 and Lt.people["T|gone2|Paulus"].gone == 61 and #sent == 5)
            check("day 61: Barbara keeps her page and her household's dead", lines(Lt.people["T|0|Barbara"]) == 1 and Lt.people["T|0|Cristoff"].gone == 40 and lines(Lt.people["T|0|Cristoff"]) == 1)
            p = look(Lt, "T", 75, true, { B, E })
            check("day 75: Lorentz and Madalena left, Hanns moved up", #p.leavers == 1 and p.leavers[1] == 1 and Lt.people["T|gone3|Madalena"].gone == 75 and lines(Lt.people["T|1|Hanns"]) == 1 and #sent == 7)
            p = look(Lt, "T", 80, true, { B })
            check("day 80: the family at the last place is closed", #p.leavers == 1 and Lt.people["T|gone4|Herman"].gone == 80 and Lt.people["T|gone4|Hanns"].was == 1 and #sent == 9)
            p = look(Lt, "T", 89, true, {})
            local open = 0
            for _, q in pairs(Lt.people) do if not q.gone then open = open + 1 end end
            check("day 89: the empty region closes the last household", #p.leavers == 1 and open == 0 and next(Lt.fam) == nil and #sent == 10 and lines(Lt.people["T|gone5|Barbara"]) == 2 and lines(Lt.people["T|gone5|Cristoff"]) == 1)
            -- a record of the old form on day 76: stale pages of Hanns at places 2 and 3, past the end of the list
            local Lm = town("M", { [0] = { names = { Barbara = 1 }, d = 76 }, [1] = { names = { Hanns = 2 }, d = 76 }, [2] = { names = { Hanns = 2 }, d = 74 }, [3] = { names = { Hanns = 2, Herman = 0 }, d = 45 } })
            p = look(Lm, "M", 76, false, { { Barbara = 1 }, { Hanns = 2 } })
            check("old record: the two leftovers are closed, nothing on the bus", #p.leavers == 2 and p.moves == 0 and #sent == 10)
            check("old record: the living keep their pages", lines(Lm.people["M|1|Hanns"]) == 1 and not Lm.people["M|1|Hanns"].gone and lines(Lm.people["M|0|Barbara"]) == 1)
            check("old record: a stale page of a living name gets no line", Lm.people["M|gone1|Hanns"].stale == true and Lm.people["M|gone1|Hanns"].gone == 74 and lines(Lm.people["M|gone1|Hanns"]) == 1 and Lm.people["M|gone2|Hanns"].stale == true)
            check("old record: one who is gone gets the line, on the last day seen", lines(Lm.people["M|gone2|Herman"]) == 2 and Lm.people["M|gone2|Herman"].gone == 45)
            S.dirty = wasDirty
            return { ok = #failed == 0, checks = checks, failed = #failed > 0 and table.concat(failed, "; ") or "none", sent = table.concat(sent, ", ") }
        end)
    end,

    -- a save was loaded: the store now holds that save's copy; start the pass and the weather afresh, and match
    -- every region's households again (S.count empty: the next look is "the first look after a load")
    reloaded = function(api)
        local S = Bridge.G.journal or {}
        S.dirty, S.pass, S.weather = false, nil, nil
        S.count, S.hold, S.redo = {}, {}, {}
    end,
    stop = function(api)
        local S = Bridge.G.journal or {}
        if S.dirty then api.store.save(); S.dirty = false end
    end,
}
