-- tales.lua: the evaluator of the Domesday tales (branching quests and negotiations), PROTOTYPE.
--
-- Pure Lua (5.4; also written to run on 5.1/5.3), no game calls, no globals. It walks a tale (a data table, see
-- tale_wendreda.lua) from a plain state table, as the design in ..\quest_system_design.md describes:
--   offers      which tales could begin now, and T.begin to begin one (pacing rules in T.pace)
--   scene       what the player sees: the speaker, his mood, the text, a quip, what you recall of him, the answers
--               (each answer shown or hidden by its `when`, open or closed by its `needs`, with the reason)
--   choose      an answer: conditions checked, effects applied, the reply said, the tale moved on
--   haggle      a negotiation node: offers, counter-offers and walking away, from the other side's temper and regard
--   due         follow-ups days or months later (timers), and silence (an answer left too long settles itself)
--
-- What changes where:
--   * the ledger (state.ledger: flags, characters, tales, timers, log, chronicle) is changed in place here. In the
--     game it is the plugin's record that follows the save (api.store);
--   * changes to the WORLD (silver, regional wealth, goods, influence, the king's favour, good name, retinue
--     experience, a company's goodwill, a lord's friendship) are NOT made here. They come back as plain ops in
--     result.world, e.g. { "silver", -40 } or { "goods", 28, -10 }. In the game each op is one proven lever;
--     here T.simulate(state, ops) stands in for the game and changes the state table.
--
-- Amounts of silver, regional wealth and goods are written for a village of 40 people and scaled by state.scale
-- (the plugin sets it from the population, as the village events do). Seeded, never random: the same save, tale
-- and step always give the same pick, so a dry run shows what will happen.

local T = {}
T.version = "0.1.1"                  -- 0.1.1 (2026-12-13): T.begin takes `allow` and vars as a function; nothing else changed

-- pacing (the plugin takes these from its settings)
T.pace = { maxOpen = 3, gapDays = 40, firstDay = 60 }

-- ---------------------------------------------------------------- small helpers
local function hash(s)
    s = tostring(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end
local function unit(s) return (hash(s) % 10000) / 9999 end          -- 0..1, the same for the same words
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function r5(v)                                                  -- to a round 5 (never 0 for a non-zero amount)
    if v == 0 then return 0 end
    local a = math.max(5, math.floor(math.abs(v) / 5 + 0.5) * 5)
    if v < 0 then return -a end
    return a
end
T.hash, T.unit = hash, unit

local CMP = {
    [">="] = function(a, b) return a >= b end,
    ["<="] = function(a, b) return a <= b end,
    [">"] = function(a, b) return a > b end,
    ["<"] = function(a, b) return a < b end,
    ["=="] = function(a, b) return a == b end,
    ["~="] = function(a, b) return a ~= b end,
}
local function cmp(a, op, b)
    local f = CMP[op]
    if not f then error("unknown comparison " .. tostring(op), 0) end
    return f(tonumber(a) or 0, tonumber(b) or 0)
end

-- ---------------------------------------------------------------- moods: what a character thinks of you
T.MOOD_WORDS = { warm = "fond of you", pleased = "well disposed towards you", even = "civil", wary = "wary of you", cold = "cold towards you" }
-- a text written for one mood stands in for its neighbours when there is none for the mood itself
local FALLBACK = {
    warm = { "warm", "pleased", "even", "wary", "cold" },
    pleased = { "pleased", "warm", "even", "wary", "cold" },
    even = { "even", "pleased", "wary", "warm", "cold" },
    wary = { "wary", "cold", "even", "pleased", "warm" },
    cold = { "cold", "wary", "even", "pleased", "warm" },
}
local function moodOf(regard)
    regard = tonumber(regard) or 0
    if regard >= 15 then return "warm" elseif regard >= 5 then return "pleased" elseif regard > -5 then return "even"
    elseif regard > -15 then return "wary" end
    return "cold"
end
T.moodOf = moodOf

-- A text field may be: a string; a list of strings (one is picked, seeded); or a table keyed by mood
-- (warm, pleased, even, wary, cold) whose values are again strings or lists.
-- Quips are stricter: one written for a mood is said only in that mood or its nearest neighbour, or not at all.
local NEAR = { warm = { "warm", "pleased" }, pleased = { "pleased", "warm" }, even = { "even" }, wary = { "wary", "cold" }, cold = { "cold", "wary" } }
local function pickText(v, mood, seed, order)
    if v == nil then return nil end
    if type(v) ~= "table" then return tostring(v) end
    if #v > 0 then return pickText(v[1 + hash(seed) % #v], mood, seed .. "+", order) end
    for _, m in ipairs((order or FALLBACK)[mood] or FALLBACK.even) do
        if v[m] ~= nil then return pickText(v[m], mood, seed, order) end
    end
    return nil
end

-- ---------------------------------------------------------------- the ledger: the one memory of tales and people
function T.ledger(state)
    local L = state.ledger
    if type(L) ~= "table" then L = {}; state.ledger = L end
    L.flags = L.flags or {}          -- name -> true or a value. Namespaced: "wendreda.relic", "ev.wolves", "co.camped"
    L.chars = L.chars or {}          -- cast id -> { regard, last, notes }
    L.threads = L.threads or {}      -- tale id -> { status, node, opened, moved, awaitingSince, closed, outcome, path, vars, haggle }
    L.timers = L.timers or {}        -- { day, thread, node, from }
    L.unlocked = L.unlocked or {}    -- tale id -> true: another tale has opened the way to it
    L.log = L.log or {}              -- what was said and chosen, newest last (the Matters page's history)
    L.chronicle = L.chronicle or {}  -- lines for the village chronicle (the journal plugin)
    L.seed = L.seed or "domesday"    -- the save's own seed (the plugin uses the level name and the save's first day)
    return L
end

-- A book: every tale the plugin knows, indexed. A character may appear in several tales (Wat the tinker, Father
-- Oswy): the first tale that describes him gives his description, and his memory is one entry in the ledger.
function T.book(stories)
    local B = { stories = {}, order = {}, cast = {}, castOf = {} }
    for _, s in ipairs(stories) do
        if type(s) ~= "table" or type(s.id) ~= "string" then error("a tale needs an id", 0) end
        if B.stories[s.id] then error("two tales are called " .. s.id, 0) end
        B.stories[s.id] = s
        B.order[#B.order + 1] = s.id
        for cid, c in pairs(s.cast or {}) do
            if B.cast[cid] == nil then B.cast[cid] = c; B.castOf[cid] = s.id end
        end
    end
    return B
end

local function char(B, state, cid)
    local L = T.ledger(state)
    local c = L.chars[cid]
    if c == nil then
        local def = B.cast[cid] or {}
        c = { regard = tonumber(def.regard) or 0 }
        L.chars[cid] = c
    end
    c.notes = c.notes or {}
    return c
end
T.character = char
function T.mood(B, state, cid)
    if cid == nil then return "even" end
    return moodOf(char(B, state, cid).regard)
end

-- the seed of one step of one tale in one save
local function seedOf(state, tid)
    local L = T.ledger(state)
    local th = L.threads[tid]
    return L.seed .. "|" .. tostring(tid) .. "|" .. tostring(th and th.opened or 0) .. "|" .. tostring(th and #th.path or 0)
end

local function scaled(state, n)
    n = tonumber(n) or 0
    local s = tonumber(state.scale) or 1
    if s == 1 then return n end
    return r5(n * s)
end
-- an amount in an effect: a number, or "$name" / "-$name" for a value the tale remembers (a price agreed)
local function amount(state, th, v, scale)
    if type(v) == "string" then
        local neg, name = v:match("^(%-?)%$([%w_]+)$")
        if name then
            local x = tonumber(th and th.vars and th.vars[name]) or 0     -- already scaled when it was agreed
            if neg == "-" then return -x end
            return x
        end
        v = tonumber(v)
    end
    v = tonumber(v) or 0
    if scale then return scaled(state, v) end
    return v
end

-- Words in braces: {s:40} 40 silver scaled to the village; {name:anselm} a character's name; {silver}, {wealth},
-- {people}, {influence} what the player has; {band}, {captain} the company the tale is about; {lord} the lord it
-- is about; {village}; any other {word} a value the tale remembers ({price}, {ask}, {offer}). Unknown: left as is.
-- T.translate: set by the plugin to the player's language (text -> text; the English key when there is none).
-- Nil outside the game: the text stays as written.
local function tw(text)
    if T.translate and type(text) == "string" and text ~= "" then
        local ok, s = pcall(T.translate, text)
        if ok and type(s) == "string" then return s end
    end
    return text
end
T.tw = tw
local function render(B, state, tid, text)
    if type(text) ~= "string" then return text end
    text = tw(text)
    local L = T.ledger(state)
    local th = tid and L.threads[tid] or nil
    local vars = th and th.vars or {}
    local out = text:gsub("{([%w_]+):?([%w_]*)}", function(k, arg)
        if k == "s" then return tostring(scaled(state, tonumber(arg) or 0)) end
        if k == "name" then local c = B.cast[arg]; if c and c.name and not c.name:find("{name:", 1, true) then return render(B, state, tid, c.name) end return arg end
        if k == "silver" or k == "wealth" or k == "people" or k == "influence" then return tostring(math.floor(tonumber(state[k]) or 0)) end
        if k == "band" then return state.band and state.band.title or tw("the company") end
        if k == "captain" then return state.band and state.band.captain or tw("the captain") end
        if k == "village" then return state.village or tw("the village") end
        if k == "lord" then return tostring(vars.lord or tw("your neighbour")) end
        -- a name the tale remembers ({bellname} "Great Maud", {advocate} "Godric the reeve") is words: translated
        if vars[k] ~= nil then local v = vars[k]; if type(v) == "string" then return tw(v) end return tostring(v) end
        return nil
    end)
    return out
end
T.render = render

-- ---------------------------------------------------------------- conditions
-- A condition is a list whose first entry names it (see the design, "The quest model"):
--   { "all", c1, c2, ... }  { "any", c1, ... }  { "not", c }
--   { "flag", name }  { "flag", name, value }
--   { "silver"|"wealth", op, n }            (n scaled)        { "goods", item, op, n }  (n scaled)
--   { "influence"|"favour"|"honour"|"people"|"retinue"|"day"|"month", op, n }
--   { "building", type, op, n }   { "regard", who, op, n }   { "mood", who, mood }   { "trait", who, trait, op, x }
--   { "season", name }   { "chose", tale, node [, choice] }   { "thread", tale, "open"|"closed"|"never"|"begun" }
--   { "outcome", tale [, outcome] }   { "since", tale|"this", op, days }   { "band", op, n }
--   { "lord", name|"this", op, n }   { "calamity", kind|"any", withinDays }
-- nil is always true.
function T.test(B, state, tid, c)
    if c == nil then return true end
    if type(c) ~= "table" then error("a condition must be a table", 0) end
    local L = T.ledger(state)
    local op = c[1]
    if op == "all" then
        for i = 2, #c do if not T.test(B, state, tid, c[i]) then return false end end
        return true
    elseif op == "any" then
        for i = 2, #c do if T.test(B, state, tid, c[i]) then return true end end
        return false
    elseif op == "not" then
        return not T.test(B, state, tid, c[2])
    elseif op == "flag" then
        local v = L.flags[c[2]]
        if c[3] == nil then return v ~= nil and v ~= false end
        return v == c[3]
    elseif op == "silver" or op == "wealth" then
        return cmp(state[op], c[2], scaled(state, c[3]))
    elseif op == "influence" or op == "favour" or op == "honour" or op == "people" or op == "retinue" or op == "day" or op == "month" then
        return cmp(state[op], c[2], c[3])
    elseif op == "goods" then
        return cmp((state.goods or {})[c[2]], c[3], scaled(state, c[4]))
    elseif op == "building" then
        return cmp((state.buildings or {})[c[2]], c[3], c[4])
    elseif op == "regard" then
        return cmp(char(B, state, c[2]).regard, c[3], c[4])
    elseif op == "mood" then
        return T.mood(B, state, c[2]) == c[3]
    elseif op == "trait" then
        local def = B.cast[c[2]] or {}
        local t = def.temper or {}
        return cmp(tonumber(t[c[3]]) or 0.5, c[4], c[5])
    elseif op == "season" then
        return state.season == c[2]
    elseif op == "chose" then
        local th = L.threads[c[2]]
        if not th then return false end
        for _, p in ipairs(th.path) do
            if p.node == c[3] and (c[4] == nil or p.choice == c[4]) then return true end
        end
        return false
    elseif op == "thread" then
        local th = L.threads[c[2]]
        local want = c[3]
        if want == "never" then return th == nil end
        if want == "begun" then return th ~= nil and th.opened ~= nil end
        if not th then return false end
        return th.status == want
    elseif op == "outcome" then
        local th = L.threads[c[2]]
        return th ~= nil and th.status == "closed" and (c[3] == nil or th.outcome == c[3])
    elseif op == "since" then
        local th = L.threads[c[2] == "this" and tid or c[2]]
        if not th then return false end
        return cmp((state.day or 0) - (th.moved or 0), c[3], c[4])
    elseif op == "band" then
        return state.band ~= nil and cmp(state.band.regard, c[2], c[3])
    elseif op == "lord" then
        local who = c[2]
        if who == "this" then local th = L.threads[tid]; who = th and th.vars.lord end
        if who == nil then return false end
        return cmp((state.lords or {})[who], c[3], c[4])
    elseif op == "calamity" then
        local k = state.calamity
        if type(k) ~= "table" then return false end
        if c[2] ~= nil and c[2] ~= "any" and k.kind ~= c[2] then return false end
        return (state.day or 0) - (tonumber(k.day) or -100000) <= (tonumber(c[3]) or 60)
    end
    error("unknown condition " .. tostring(op), 0)
end

-- ---------------------------------------------------------------- moving a tale
local function closeThread(state, tid, outcome)
    local L = T.ledger(state)
    local th = L.threads[tid]
    if th == nil then th = { path = {}, vars = {} }; L.threads[tid] = th end    -- closed before it began: it never will
    if th.status == "closed" then return false end
    th.status, th.outcome, th.node, th.closed, th.haggle = "closed", outcome, nil, state.day, nil
    for i = #L.timers, 1, -1 do
        if L.timers[i].thread == tid then table.remove(L.timers, i) end
    end
    return true
end
T.close = closeThread

local function hasTimer(L, tid)
    for _, t in ipairs(L.timers) do if t.thread == tid then return true end end
    return false
end

local function logStep(L, entry)
    L.log[#L.log + 1] = entry
    while #L.log > 200 do table.remove(L.log, 1) end
end

local function finish(B, state, tid, out, nextNode)
    local L = T.ledger(state)
    local th = L.threads[tid]
    th.moved = state.day
    if out.ended and th.status == "open" then
        closeThread(state, tid, out.ended)
    end
    if th.status ~= "open" then
        out.next = nil
        out.ended = out.ended or th.outcome
    elseif nextNode then
        th.node = nextNode
        th.awaitingSince = state.day
        out.next = nextNode
    else
        th.node = nil                           -- the tale waits for a follow-up (a timer), or another tale
        out.next = nil
        out.waiting = hasTimer(L, tid)
    end
    logStep(L, { day = state.day, thread = tid, node = out.node, choice = out.choice, label = out.label, said = out.said,
        luck = out.luck, ended = out.ended, silent = out.silent })
end

-- Effects, in order. Ledger changes are made here; world changes are returned in out.world.
--   { "silver"|"wealth", n } (scaled)   { "goods", item, n } (scaled)   { "influence"|"favour"|"honour"|"retinue"|"band", n }
--   { "lord", name|"this", n }   { "regard", who, n }   { "flag", name [, value] }   { "unflag", name }
--   { "set", var, value }   { "later", minDays, maxDays, node [, tale] }   { "open", tale }   { "close", tale, outcome }
--   { "ends", outcome }   { "chronicle", text }
-- n may be "$var" or "-$var" (a value the tale remembers, such as the price agreed).
local function applyEffects(B, state, tid, list, out)
    if list == nil then return end
    local L = T.ledger(state)
    local th = L.threads[tid]
    local vars = th and th.vars or {}
    for i, e in ipairs(list) do
        local op = e[1]
        if op == "silver" or op == "wealth" then
            out.world[#out.world + 1] = { op, amount(state, th, e[2], true) }
        elseif op == "influence" or op == "favour" or op == "honour" or op == "retinue" or op == "band" then
            out.world[#out.world + 1] = { op, amount(state, th, e[2], false) }
        elseif op == "goods" then
            out.world[#out.world + 1] = { "goods", e[2], amount(state, th, e[3], true) }
        elseif op == "lord" then
            local who = e[2]
            if who == "this" then who = vars.lord end
            if who ~= nil then out.world[#out.world + 1] = { "lord", who, amount(state, th, e[3], false) } end
        elseif op == "regard" then
            local c = char(B, state, e[2])
            c.regard = clamp(c.regard + amount(state, th, e[3], false), -50, 50)
            c.last = state.day
        elseif op == "flag" then
            if e[3] == nil then L.flags[e[2]] = true else L.flags[e[2]] = e[3] end
        elseif op == "unflag" then
            L.flags[e[2]] = nil
        elseif op == "set" then
            if th then th.vars[e[2]] = e[3] end
        elseif op == "later" then
            local lo = tonumber(e[2]) or 0
            local hi = tonumber(e[3]) or lo
            local span = math.max(0, hi - lo)
            local when = (state.day or 0) + lo + hash(seedOf(state, tid) .. "|later|" .. i .. "|" .. tostring(e[4])) % (span + 1)
            L.timers[#L.timers + 1] = { day = when, thread = e[5] or tid, node = e[4], from = tid }
        elseif op == "open" then
            L.unlocked[e[2]] = true
            out.opened[#out.opened + 1] = e[2]
        elseif op == "close" then
            if closeThread(state, e[2], e[3] or "closed") then
                out.closed = out.closed or {}
                out.closed[#out.closed + 1] = e[2]
            end
        elseif op == "ends" then
            out.ended = e[2] or "ended"
        elseif op == "chronicle" then
            L.chronicle[#L.chronicle + 1] = { day = state.day, thread = tid, text = render(B, state, tid, e[2]) }
        else
            error("unknown effect " .. tostring(op), 0)
        end
    end
end

-- one answer of an ordinary node (def: the answer as written; for silence, the node's own silent table)
local function runChoice(B, state, tid, node, def, cid, out)
    local L = T.ledger(state)
    local th = L.threads[tid]
    local seed = seedOf(state, tid) .. "|" .. cid
    local branch = nil
    if def.chance then
        local ch = def.chance
        local p = tonumber(ch.p) or 0.5
        for _, m in ipairs(ch.mods or {}) do
            if T.test(B, state, tid, m[1]) then p = p + (tonumber(m[2]) or 0) end
        end
        p = clamp(p, 0, 1)
        local good = unit(seed .. "|luck") < p
        branch = good and ch.good or ch.bad
        out.luck = good and "good" or "bad"
    end
    th.path[#th.path + 1] = { node = th.node, choice = cid, day = state.day, luck = out.luck }
    applyEffects(B, state, tid, def.effects, out)
    if branch then applyEffects(B, state, tid, branch.effects, out) end
    -- the reply comes after the effects, so it is said in the mood the answer left
    local who = (branch and branch.speaker) or def.speaker or node.speaker
    out.speaker = who
    out.said = render(B, state, tid, pickText((branch and branch.say) or def.say, T.mood(B, state, who), seed .. "|say"))
    local rem = (branch and branch.remember) or def.remember
    if rem and who then
        local c = char(B, state, who)
        local text = render(B, state, tid, rem)
        -- the same memory twice is kept once (the newest day): "You recall" must not repeat a line
        for i = #c.notes, 1, -1 do if c.notes[i].text == text then table.remove(c.notes, i) end end
        c.notes[#c.notes + 1] = { day = state.day, text = text }
        while #c.notes > 6 do table.remove(c.notes, 1) end
    end
    if who then char(B, state, who).last = state.day end
    finish(B, state, tid, out, (branch and branch.go) or def.go)
    return out
end

-- ---------------------------------------------------------------- haggling
-- node.haggle = { with = cast id, ask, floor (scaled), rounds, pay = "silver"|"wealth", deal = node, walk = node,
--   dealEffects, walkEffects, lines = { counter, insulted, deal, walk (he leaves), left (you leave) }, labels }
-- The other side takes any offer of at least  floor + (ask - floor) * (0.3 + 0.5 * greed) - max(0, regard) / 2,
-- worked out from what he asks NOW (so each concession lowers his limit too; `rounds` bounds how far that goes).
-- A lower offer gets a counter-offer that comes down further the humbler he is; an offer under six tenths of his
-- limit is an insult: no concession, and regard -1 (-2 when proud). After `rounds` refusals he walks. The answer
-- clock is not reset by a counter-offer: a whole haggle has one deadline.
local function haggleNow(B, state, tid, node, store)
    local L = T.ledger(state)
    local th = L.threads[tid]
    local h = th.haggle
    if type(h) ~= "table" or h.node ~= th.node then
        local hg = node.haggle
        h = { node = th.node, ask = scaled(state, hg.ask), floor = scaled(state, hg.floor), rounds = tonumber(hg.rounds) or 3, round = 0 }
        if store then th.haggle = h; th.vars.ask = h.ask end
    end
    return h
end
local function haggleNeed(B, state, node, h)
    local hg = node.haggle
    local t = (B.cast[hg.with] or {}).temper or {}
    local greed = tonumber(t.greed) or 0.5
    local regard = char(B, state, hg.with).regard
    local n = h.floor + (h.ask - h.floor) * (0.3 + 0.5 * greed) - math.max(0, regard) * 0.5
    return math.max(h.floor, math.ceil(n))
end
local function haggleOffers(h)
    local list = {}
    local lo = math.max(1, r5(h.ask * 0.5))
    local mid = r5(h.ask * 0.75)
    if lo < h.ask then list[#list + 1] = { id = "low", amount = lo } end
    if mid > lo and mid < h.ask then list[#list + 1] = { id = "fair", amount = mid } end
    list[#list + 1] = { id = "meet", amount = h.ask }
    return list
end
local function haggleChoose(B, state, tid, node, cid, out)
    local L = T.ledger(state)
    local th = L.threads[tid]
    local hg = node.haggle
    local h = haggleNow(B, state, tid, node, true)
    local who = hg.with
    local t = (B.cast[who] or {}).temper or {}
    local pride = tonumber(t.pride) or 0.5
    local seed = seedOf(state, tid) .. "|" .. cid
    local lines = hg.lines or {}
    local pay = hg.pay or "silver"
    out.speaker = who
    char(B, state, who).last = state.day
    if cid == "walk" then
        th.path[#th.path + 1] = { node = th.node, choice = "walk", day = state.day }
        applyEffects(B, state, tid, hg.walkEffects, out)
        out.said = render(B, state, tid, pickText(lines.left or "You leave it there.", T.mood(B, state, who), seed))
        th.haggle = nil
        finish(B, state, tid, out, hg.walk)
        return out
    end
    local offer = nil
    for _, o in ipairs(haggleOffers(h)) do if o.id == cid then offer = o.amount end end
    if not offer then return { ok = false, why = "no such offer" } end
    local need = haggleNeed(B, state, node, h)
    th.vars.offer = offer
    if offer >= need then
        th.path[#th.path + 1] = { node = th.node, choice = "deal", day = state.day, price = offer }
        th.vars.price = offer
        out.world[#out.world + 1] = { pay, -offer }
        if offer >= h.ask then local c = char(B, state, who); c.regard = clamp(c.regard + 2, -50, 50) end
        applyEffects(B, state, tid, hg.dealEffects, out)
        out.said = render(B, state, tid, pickText(lines.deal or "Done.", T.mood(B, state, who), seed))
        out.deal = offer
        th.haggle = nil
        finish(B, state, tid, out, hg.deal)
        return out
    end
    h.round = h.round + 1
    local insulted = offer < need * 0.6
    if insulted then local c = char(B, state, who); c.regard = clamp(c.regard - (pride >= 0.5 and 2 or 1), -50, 50) end
    th.path[#th.path + 1] = { node = th.node, choice = "offer", day = state.day, offer = offer }
    if h.round >= h.rounds then
        applyEffects(B, state, tid, hg.walkEffects, out)
        out.said = render(B, state, tid, pickText(lines.walk or "The haggling ends there.", T.mood(B, state, who), seed))
        th.haggle = nil
        out.walked = true
        finish(B, state, tid, out, hg.walk)
        return out
    end
    -- the counter-offer: down towards the offer, never below what he would take, never up
    local newAsk = h.ask - (h.ask - offer) * (0.5 - 0.3 * pride)
    newAsk = math.max(need, math.floor(newAsk + 0.5))
    if newAsk > h.ask or insulted then newAsk = h.ask end      -- an insult wins no concession
    h.ask = newAsk
    th.vars.ask = newAsk
    local said = insulted and (lines.insulted or lines.counter) or lines.counter
    h.line = render(B, state, tid, pickText(said or "{ask}, then.", T.mood(B, state, who), seed))
    out.said = h.line
    out.next = th.node
    th.moved = state.day
    logStep(L, { day = state.day, thread = tid, node = out.node, choice = cid, label = out.label, said = out.said })
    return out
end

-- ---------------------------------------------------------------- what the player sees
-- The scene of the tale's waiting node, or nil when nothing waits. Plain values only: safe to hand to the UI (or to
-- the HTTP API) as it is. Reading a scene changes nothing but a first entry for a character not met before.
function T.scene(B, state, tid)
    local L = T.ledger(state)
    local th = L.threads[tid]
    if not th or th.status ~= "open" or not th.node then return nil end
    local story = B.stories[tid]
    local node = story and story.nodes[th.node]
    if not node then return nil end
    local who = node.speaker or (node.haggle and node.haggle.with)
    local mood = T.mood(B, state, who)
    local seed = seedOf(state, tid)
    -- the text: the first variant whose condition holds replaces it; every "add" variant that holds is added
    local text, adds, replaced = node.text, {}, false
    for _, v in ipairs(node.variants or {}) do
        if T.test(B, state, tid, v.when) then
            if v.add then adds[#adds + 1] = v.add
            elseif not replaced and v.text then text = v.text; replaced = true end
        end
    end
    -- each piece is translated and filled in by itself: a body joined first is a text no language file can hold
    local body = render(B, state, tid, pickText(text, mood, seed .. "|text")) or ""
    for _, a in ipairs(adds) do body = body .. " " .. (render(B, state, tid, pickText(a, mood, seed .. "|add")) or "") end
    local sc = {
        thread = tid, node = th.node, tale = story.title,
        title = render(B, state, tid, node.title or story.title),
        speaker = who, speakerName = who and B.cast[who] and render(B, state, tid, B.cast[who].name) or nil,
        mood = mood, moodWords = who and tw(T.MOOD_WORDS[mood]) or nil,
        quip = render(B, state, tid, pickText(node.quips, mood, seed .. "|quip", NEAR)),
        recall = {}, choices = {},
        since = th.awaitingSince, answerDays = node.answerDays or story.answerDays or 30,
    }
    if node.haggle then
        local hg = node.haggle
        local h = haggleNow(B, state, tid, node, false)
        local pay = hg.pay or "silver"
        if h.round > 0 and h.line then body = h.line end
        local labels = hg.labels or {}
        for _, o in ipairs(haggleOffers(h)) do
            local lab = labels[o.id] or ((o.id == "meet") and "Pay what is asked: {amount} silver" or "Offer {amount} silver")
            -- translated and filled in once ({amount} is left alone by render and put in after); the reason is a whole
            -- sentence for each way of paying, so that a language file can hold it
            lab = render(B, state, tid, lab):gsub("{amount}", tostring(o.amount))
            local ok = (tonumber(state[pay]) or 0) >= o.amount
            sc.choices[#sc.choices + 1] = { id = o.id, label = lab, ok = ok, amount = o.amount,
                why = (not ok) and (tw(pay == "wealth" and "You have not {n} wealth to hand." or "You have not {n} silver to hand."):gsub("{n}", tostring(o.amount))) or nil }
        end
        sc.choices[#sc.choices + 1] = { id = "walk", label = render(B, state, tid, labels.walk or "Walk away"), ok = true }
    else
        for _, c in ipairs(node.choices or {}) do
            if T.test(B, state, tid, c.when) then
                local ok = T.test(B, state, tid, c.needs)
                sc.choices[#sc.choices + 1] = { id = c.id, label = render(B, state, tid, c.label), ok = ok,
                    why = (not ok) and render(B, state, tid, c.why or "That cannot be done now.") or nil }
            end
        end
    end
    sc.text = body                    -- (rendered piece by piece above; a haggle's line was rendered when it was said)
    if who then
        local seen = {}      -- records written before notes were kept once may still hold the same line twice
        for _, n in ipairs(char(B, state, who).notes) do
            if not seen[n.text] then seen[n.text] = true; sc.recall[#sc.recall + 1] = n.text end
        end
    end
    return sc
end

-- The player's answer. opts.silent: silence settles it (conditions not asked); opts.def: an answer not in the
-- node's list (the node's own `silent` table).
function T.choose(B, state, tid, cid, opts)
    opts = opts or {}
    local L = T.ledger(state)
    local th = L.threads[tid]
    if not th or th.status ~= "open" or not th.node then return { ok = false, why = "nothing in this tale waits for an answer" } end
    local story = B.stories[tid]
    local node = story and story.nodes[th.node]
    if not node then return { ok = false, why = "the tale has lost its place (" .. tostring(th.node) .. ")" } end
    local out = { ok = true, thread = tid, node = th.node, choice = cid, world = {}, opened = {}, silent = opts.silent }
    if node.haggle then
        if not opts.silent then
            local sc = T.scene(B, state, tid)
            local pick = nil
            for _, c in ipairs(sc.choices) do if c.id == cid then pick = c end end
            if not pick then return { ok = false, why = "no such answer here" } end
            if not pick.ok then return { ok = false, why = pick.why } end
            out.label = pick.label
        end
        return haggleChoose(B, state, tid, node, cid, out)
    end
    local def = nil
    if type(opts.def) == "table" then
        def = opts.def
    else
        for _, c in ipairs(node.choices or {}) do if c.id == cid then def = c end end
        if not def then return { ok = false, why = "no such answer here" } end
        if not opts.silent then
            if not T.test(B, state, tid, def.when) then return { ok = false, why = "that answer is not open to you" } end
            if not T.test(B, state, tid, def.needs) then return { ok = false, why = render(B, state, tid, def.why or "That cannot be done now.") } end
        end
    end
    out.label = render(B, state, tid, def.label)
    return runChoice(B, state, tid, node, def, cid, out)
end

-- ---------------------------------------------------------------- beginnings, follow-ups and silence
function T.open(B, state, tid, vars)
    local L = T.ledger(state)
    local story = B.stories[tid]
    if not story then return nil, "no tale named " .. tostring(tid) end
    if L.threads[tid] then return nil, "that tale has already begun or been closed" end
    local th = { status = "open", node = story.start, opened = state.day, moved = state.day, awaitingSince = state.day, path = {}, vars = {} }
    if type(vars) == "table" then for k, v in pairs(vars) do th.vars[k] = v end end
    L.threads[tid] = th
    L.unlocked[tid] = nil
    logStep(L, { day = state.day, thread = tid, opened = true, label = story.title })
    return th
end

-- Tales that could begin now: not begun or closed, and either opened by another tale or fitting the village.
function T.offers(B, state)
    local L = T.ledger(state)
    local list = {}
    for _, id in ipairs(B.order) do
        if L.threads[id] == nil then
            local o = B.stories[id].opens or {}
            local ok = false
            if L.unlocked[id] then
                ok = true
            elseif not o.onlyWhenUnlocked then
                ok = (state.day or 0) >= (tonumber(o.earliestDay) or T.pace.firstDay) and T.test(B, state, id, o.when)
            end
            if ok then list[#list + 1] = id end
        end
    end
    return list
end

-- Begin one tale, if the pacing allows: at most T.pace.maxOpen in hand, T.pace.gapDays between two beginnings,
-- a tale another tale opened before the rest; otherwise weighted by `opens.weight`, seeded.
-- allow (optional): function(id, story) -> false for a tale that must not begin by itself now (the plugin: a tale
-- that could not be shown or told properly yet). vars may be a function(id, story) -> the vars of the tale chosen.
function T.begin(B, state, vars, allow)
    local L = T.ledger(state)
    local open = 0
    for _, th in pairs(L.threads) do if th.status == "open" then open = open + 1 end end
    if open >= T.pace.maxOpen then return nil, "enough tales are in hand" end
    if L.lastBegun and (state.day - L.lastBegun) < T.pace.gapDays then return nil, "too soon after the last" end
    local list = T.offers(B, state)
    if type(allow) == "function" then
        local kept = {}
        for _, id in ipairs(list) do if allow(id, B.stories[id]) ~= false then kept[#kept + 1] = id end end
        list = kept
    end
    local first = {}
    for _, id in ipairs(list) do if L.unlocked[id] then first[#first + 1] = id end end
    if #first > 0 then list = first end
    if #list == 0 then return nil, "no tale fits the village now" end
    local total = 0
    for _, id in ipairs(list) do total = total + (tonumber((B.stories[id].opens or {}).weight) or 10) end
    local r = unit(L.seed .. "|begin|" .. tostring(state.day)) * total
    local chosen = list[#list]
    for _, id in ipairs(list) do
        r = r - (tonumber((B.stories[id].opens or {}).weight) or 10)
        if r <= 0 then chosen = id; break end
    end
    if type(vars) == "function" then vars = vars(chosen, B.stories[chosen]) end
    local th, why = T.open(B, state, chosen, vars)
    if not th then return nil, why end
    L.lastBegun = state.day
    return chosen
end

-- Follow-ups that have come due. A tale still waiting for an answer gets its next scene 3 days after.
-- A follow-up into a tale not yet begun begins it at that scene. A scene with `await` (a condition) waits for it,
-- looked at again every 10 days; after `awaitDays` (365 if not given) of waiting the tale lapses.
-- Returns { { thread, node } }.
function T.due(B, state)
    local L = T.ledger(state)
    local fired, lapse = {}, {}
    table.sort(L.timers, function(a, b)
        if a.day ~= b.day then return a.day < b.day end
        return (tostring(a.thread) .. "|" .. tostring(a.node)) < (tostring(b.thread) .. "|" .. tostring(b.node))
    end)
    local keep = {}
    for _, t in ipairs(L.timers) do
        local story = B.stories[t.thread]
        local node = story and story.nodes[t.node]
        local waits = t.day <= (state.day or 0) and node ~= nil and node.await ~= nil and not T.test(B, state, t.thread, node.await)
        if t.day > (state.day or 0) then
            keep[#keep + 1] = t
        elseif waits then
            t.since = t.since or t.day
            if (state.day - t.since) > (tonumber(node.awaitDays) or 365) then
                lapse[#lapse + 1] = t.thread
            else
                t.day = state.day + 10
                keep[#keep + 1] = t
            end
        else
            local th = L.threads[t.thread]
            if th == nil and B.stories[t.thread] then
                th = T.open(B, state, t.thread)
                if th then th.node = nil end
            end
            if th and th.status == "open" then
                if th.node then
                    t.day = state.day + 3
                    keep[#keep + 1] = t
                else
                    th.node = t.node
                    th.awaitingSince = state.day
                    th.moved = state.day
                    fired[#fired + 1] = { thread = t.thread, node = t.node }
                end
            end
        end
    end
    L.timers = keep
    for _, tid in ipairs(lapse) do
        if L.threads[tid] and L.threads[tid].status == "open" then
            closeThread(state, tid, "lapsed")
            logStep(L, { day = state.day, thread = tid, ended = "lapsed", silent = true })
        end
    end
    return fired
end

-- Answers left too long settle themselves: the node's `silent` answer (an id, or a table like an answer), a
-- haggle as walking away, or else the tale lapses. Returns the results (their .world ops still to be made).
function T.silence(B, state)
    local L = T.ledger(state)
    local done = {}
    for _, tid in ipairs(B.order) do
        local th = L.threads[tid]
        if th and th.status == "open" and th.node then
            local story = B.stories[tid]
            local node = story.nodes[th.node]
            local days = (node and node.answerDays) or story.answerDays or 30
            if node and (state.day - (th.awaitingSince or state.day)) > days then
                local r
                if node.haggle then
                    r = T.choose(B, state, tid, "walk", { silent = true })
                elseif type(node.silent) == "string" then
                    r = T.choose(B, state, tid, node.silent, { silent = true })
                elseif type(node.silent) == "table" then
                    r = T.choose(B, state, tid, "silence", { silent = true, def = node.silent })
                else
                    closeThread(state, tid, "lapsed")
                    r = { ok = true, thread = tid, ended = "lapsed", world = {}, opened = {} }
                    logStep(L, { day = state.day, thread = tid, ended = "lapsed", silent = true })
                end
                r.silent = true
                done[#done + 1] = r
            end
        end
    end
    return done
end

-- ---------------------------------------------------------------- what the Matters page shows
function T.awaiting(B, state)
    local L = T.ledger(state)
    local list = {}
    for _, id in ipairs(B.order) do
        local th = L.threads[id]
        if th and th.status == "open" and th.node then
            local story = B.stories[id]
            local node = story.nodes[th.node] or {}
            local days = node.answerDays or story.answerDays or 30
            list[#list + 1] = { thread = id, node = th.node, title = render(B, state, id, node.title or story.title),
                herald = render(B, state, id, node.herald), since = th.awaitingSince,
                daysLeft = days - ((state.day or 0) - (th.awaitingSince or state.day or 0)) }
        end
    end
    table.sort(list, function(a, b)
        if (a.since or 0) ~= (b.since or 0) then return (a.since or 0) < (b.since or 0) end
        return a.thread < b.thread
    end)
    return list
end

local function lastSaid(L, tid)
    for i = #L.log, 1, -1 do
        local e = L.log[i]
        if e.thread == tid and e.said then return e.said end
    end
    return nil
end

function T.matters(B, state)
    local L = T.ledger(state)
    local out = { awaiting = T.awaiting(B, state), inHand = {}, closed = {}, people = {} }
    for _, id in ipairs(B.order) do
        local th, story = L.threads[id], B.stories[id]
        if th and th.status == "open" and not th.node then
            local nextDay = nil
            for _, t in ipairs(L.timers) do
                if t.thread == id and (nextDay == nil or t.day < nextDay) then nextDay = t.day end
            end
            out.inHand[#out.inHand + 1] = { thread = id, title = render(B, state, id, story.title), last = lastSaid(L, id), nextDay = nextDay }
        elseif th and th.status == "closed" and th.opened then
            out.closed[#out.closed + 1] = { thread = id, title = render(B, state, id, story.title), outcome = th.outcome, day = th.closed,
                ending = story.endings and render(B, state, id, story.endings[th.outcome]) or nil }
        end
    end
    local ids = {}
    for cid in pairs(L.chars) do ids[#ids + 1] = cid end
    table.sort(ids)
    for _, cid in ipairs(ids) do
        local c, def = L.chars[cid], B.cast[cid] or {}
        if c.last then
            local m = moodOf(c.regard)
            local notes = c.notes or {}
            out.people[#out.people + 1] = { id = cid, name = render(B, state, nil, def.name or cid), role = render(B, state, nil, def.role), regard = c.regard, mood = m,
                words = tw(T.MOOD_WORDS[m]), recall = notes[#notes] and notes[#notes].text or nil, last = c.last }
        end
    end
    return out
end

-- ---------------------------------------------------------------- the world, simulated (the game's stand-in)
-- In the game every op is one lever (see the design's table). Here they change the state table, with the same
-- rules the village events keep: never take more than is there.
function T.simulate(state, ops)
    local did = {}
    for _, w in ipairs(ops or {}) do
        local op = w[1]
        if op == "silver" or op == "wealth" then
            local n = tonumber(w[2]) or 0
            if n < 0 then n = -math.min(-n, math.max(0, tonumber(state[op]) or 0)) end
            state[op] = (tonumber(state[op]) or 0) + n
            did[#did + 1] = op .. " " .. n
        elseif op == "influence" or op == "favour" then
            state[op] = math.max(0, (tonumber(state[op]) or 0) + (tonumber(w[2]) or 0))
            did[#did + 1] = op .. " " .. tostring(w[2])
        elseif op == "honour" then
            state.honour = clamp((tonumber(state.honour) or 50) + (tonumber(w[2]) or 0), 0, 100)
            did[#did + 1] = "good name " .. tostring(w[2])
        elseif op == "retinue" then
            state.retinueXp = (tonumber(state.retinueXp) or 0) + (tonumber(w[2]) or 0)
            did[#did + 1] = "retinue experience " .. tostring(w[2])
        elseif op == "goods" then
            state.goods = state.goods or {}
            local have = tonumber(state.goods[w[2]]) or 0
            local n = tonumber(w[3]) or 0
            if n < 0 then n = -math.min(-n, have) end
            state.goods[w[2]] = have + n
            did[#did + 1] = "goods " .. tostring(w[2]) .. " " .. n
        elseif op == "band" then
            if type(state.band) == "table" then state.band.regard = clamp((tonumber(state.band.regard) or 0) + (tonumber(w[2]) or 0), -50, 50) end
            did[#did + 1] = "company goodwill " .. tostring(w[2])
        elseif op == "lord" then
            state.lords = state.lords or {}
            state.lords[w[2]] = (tonumber(state.lords[w[2]]) or 0) + (tonumber(w[3]) or 0)
            did[#did + 1] = "friendship with " .. tostring(w[2]) .. " " .. tostring(w[3])
        else
            did[#did + 1] = "unknown op " .. tostring(op)
        end
    end
    return did
end

-- ---------------------------------------------------------------- checking a book before it is used
local COND_OPS = { all = true, any = true, ["not"] = true, flag = true, silver = true, wealth = true, influence = true,
    favour = true, honour = true, people = true, retinue = true, day = true, month = true, goods = true, building = true,
    regard = true, mood = true, trait = true, season = true, chose = true, thread = true, outcome = true, since = true,
    band = true, lord = true, calamity = true }
local CMP_AT = { silver = 2, wealth = 2, influence = 2, favour = 2, honour = 2, people = 2, retinue = 2, day = 2, month = 2,
    band = 2, goods = 3, building = 3, regard = 3, since = 3, lord = 3, trait = 4 }
local EFFECT_OPS = { silver = true, wealth = true, influence = true, favour = true, honour = true, retinue = true, goods = true,
    band = true, lord = true, regard = true, flag = true, unflag = true, set = true, later = true, open = true, close = true,
    ends = true, chronicle = true }

local function checkCond(B, c, where, P)
    if c == nil then return end
    if type(c) ~= "table" then P[#P + 1] = where .. ": a condition must be a table"; return end
    local op = c[1]
    if not COND_OPS[op] then P[#P + 1] = where .. ": unknown condition '" .. tostring(op) .. "'"; return end
    if op == "all" or op == "any" then
        for i = 2, #c do checkCond(B, c[i], where, P) end
    elseif op == "not" then
        checkCond(B, c[2], where, P)
    elseif op == "regard" or op == "mood" or op == "trait" then
        if not B.cast[c[2]] then P[#P + 1] = where .. ": nobody called '" .. tostring(c[2]) .. "' in the cast" end
    elseif op == "chose" or op == "outcome" or op == "thread" or (op == "since" and c[2] ~= "this") then
        if not B.stories[c[2]] then P[#P + 1] = "note: " .. where .. ": refers to the tale '" .. tostring(c[2]) .. "', not in this book" end
    end
    local at = CMP_AT[op]
    if at and not CMP[c[at]] then P[#P + 1] = where .. ": '" .. tostring(c[at]) .. "' is not a comparison" end
end

local function hasOp(list, name)
    for _, e in ipairs(list or {}) do if e[1] == name then return true end end
    return false
end
local function laterHere(list, tid)
    for _, e in ipairs(list or {}) do if e[1] == "later" and (e[5] == nil or e[5] == tid) then return true end end
    return false
end

local function checkEffects(B, story, list, where, P, edges)
    for _, e in ipairs(list or {}) do
        local op = e[1]
        if not EFFECT_OPS[op] then
            P[#P + 1] = where .. ": unknown effect '" .. tostring(op) .. "'"
        elseif op == "regard" and not B.cast[e[2]] then
            P[#P + 1] = where .. ": nobody called '" .. tostring(e[2]) .. "' in the cast"
        elseif op == "later" then
            local target = B.stories[e[5] or story.id]
            if not tonumber(e[2]) or not tonumber(e[3]) or tonumber(e[2]) > tonumber(e[3]) then
                P[#P + 1] = where .. ": 'later' wants a least and a most number of days"
            end
            if not target then
                P[#P + 1] = "note: " .. where .. ": a follow-up into the tale '" .. tostring(e[5]) .. "', not in this book"
            elseif not target.nodes[e[4]] then
                P[#P + 1] = where .. ": a follow-up to '" .. tostring(e[4]) .. "', which is not a scene of " .. target.id
            elseif target == story then
                edges[#edges + 1] = e[4]
            end
        elseif (op == "open" or op == "close") and not B.stories[e[2]] then
            P[#P + 1] = "note: " .. where .. ": " .. op .. " the tale '" .. tostring(e[2]) .. "', not in this book"
        elseif op == "goods" and (not tonumber(e[2]) or tonumber(e[3]) == nil and type(e[3]) ~= "string") then
            P[#P + 1] = where .. ": 'goods' wants an item number and an amount"
        end
    end
end

-- an answer leads somewhere: to a scene, a follow-up or an ending (both sides of a gamble, if it is one)
local function leads(def, tid)
    if def.go or hasOp(def.effects, "ends") or laterHere(def.effects, tid) then return true end
    if def.chance then
        local g, b = def.chance.good or {}, def.chance.bad or {}
        local function one(x) return x.go ~= nil or hasOp(x.effects, "ends") or laterHere(x.effects, tid) end
        return one(g) and one(b)
    end
    return false
end

-- Returns a list of problems; those starting "note:" are worth a look but do not stop the tale.
function T.validate(B)
    local P = {}
    for _, tid in ipairs(B.order) do
        local s = B.stories[tid]
        local where0 = tid
        if type(s.nodes) ~= "table" then P[#P + 1] = where0 .. ": no scenes"
        else
            if not s.nodes[s.start] then P[#P + 1] = where0 .. ": the first scene '" .. tostring(s.start) .. "' does not exist" end
            checkCond(B, (s.opens or {}).when, where0 .. " (opens)", P)
            local names = {}
            for name in pairs(s.nodes) do names[#names + 1] = name end
            table.sort(names)
            local edges = {}
            local reach = {}
            for _, name in ipairs(names) do
                local n = s.nodes[name]
                local where = tid .. "." .. name
                local out = {}
                if n.speaker and not B.cast[n.speaker] then P[#P + 1] = where .. ": the speaker '" .. tostring(n.speaker) .. "' is not in the cast" end
                for _, v in ipairs(n.variants or {}) do checkCond(B, v.when, where .. " (variant)", P) end
                checkCond(B, n.await, where .. " (await)", P)
                if n.haggle then
                    local hg = n.haggle
                    if not B.cast[hg.with] then P[#P + 1] = where .. ": haggles with '" .. tostring(hg.with) .. "', not in the cast" end
                    if not (tonumber(hg.ask) and tonumber(hg.floor) and tonumber(hg.floor) <= tonumber(hg.ask)) then P[#P + 1] = where .. ": a haggle wants ask >= floor" end
                    for _, k in ipairs({ "deal", "walk" }) do
                        if hg[k] then
                            if s.nodes[hg[k]] then out[#out + 1] = hg[k] else P[#P + 1] = where .. ": " .. k .. " leads to '" .. tostring(hg[k]) .. "', which does not exist" end
                        end
                    end
                    checkEffects(B, s, hg.dealEffects, where .. " (deal)", P, out)
                    checkEffects(B, s, hg.walkEffects, where .. " (walk)", P, out)
                    if not (hg.deal or hasOp(hg.dealEffects, "ends") or laterHere(hg.dealEffects, tid)) then P[#P + 1] = where .. ": a deal leads nowhere" end
                    if not (hg.walk or hasOp(hg.walkEffects, "ends") or laterHere(hg.walkEffects, tid)) then P[#P + 1] = where .. ": walking away leads nowhere" end
                else
                    if type(n.choices) ~= "table" or #n.choices == 0 then P[#P + 1] = where .. ": no answers" end
                    local seen = {}
                    for _, c in ipairs(n.choices or {}) do
                        local cw = where .. "/" .. tostring(c.id)
                        if not c.id then P[#P + 1] = where .. ": an answer without an id" end
                        if seen[c.id] then P[#P + 1] = cw .. ": two answers with this id" end
                        seen[c.id] = true
                        if c.id == "silence" or c.id == "walk" or c.id == "deal" or c.id == "offer" then P[#P + 1] = cw .. ": this id is kept for the evaluator" end
                        checkCond(B, c.when, cw .. " (when)", P)
                        checkCond(B, c.needs, cw .. " (needs)", P)
                        checkEffects(B, s, c.effects, cw, P, out)
                        if c.go then
                            if s.nodes[c.go] then out[#out + 1] = c.go else P[#P + 1] = cw .. ": goes to '" .. tostring(c.go) .. "', which does not exist" end
                        end
                        if c.chance then
                            for _, k in ipairs({ "good", "bad" }) do
                                local br = c.chance[k] or {}
                                checkEffects(B, s, br.effects, cw .. " (" .. k .. ")", P, out)
                                if br.go then
                                    if s.nodes[br.go] then out[#out + 1] = br.go else P[#P + 1] = cw .. " (" .. k .. "): goes to '" .. tostring(br.go) .. "', which does not exist" end
                                end
                            end
                            for _, m in ipairs(c.chance.mods or {}) do checkCond(B, m[1], cw .. " (chance)", P) end
                        end
                        if not leads(c, tid) then P[#P + 1] = cw .. ": leads nowhere (no scene, follow-up or ending)" end
                    end
                    if type(n.silent) == "string" and not seen[n.silent] then P[#P + 1] = where .. ": silence is the answer '" .. n.silent .. "', which is not here" end
                    if type(n.silent) == "table" then
                        checkEffects(B, s, n.silent.effects, where .. " (silence)", P, out)
                        if n.silent.go then
                            if s.nodes[n.silent.go] then out[#out + 1] = n.silent.go else P[#P + 1] = where .. ": silence goes to '" .. tostring(n.silent.go) .. "', which does not exist" end
                        end
                        if not leads(n.silent, tid) then P[#P + 1] = where .. ": silence leads nowhere" end
                    end
                end
                edges[name] = out
            end
            -- every scene can be reached from the first, or from a follow-up written in another tale
            local queue = { s.start }
            for _, other in ipairs(B.order) do
                if other ~= tid then
                    for _, n in pairs(B.stories[other].nodes or {}) do
                        local lists = {}
                        local function push(l) if l then lists[#lists + 1] = l end end
                        if n.haggle then push(n.haggle.dealEffects); push(n.haggle.walkEffects) end
                        if type(n.silent) == "table" then push(n.silent.effects) end
                        for _, c in ipairs(n.choices or {}) do
                            push(c.effects)
                            if c.chance then push((c.chance.good or {}).effects); push((c.chance.bad or {}).effects) end
                        end
                        for _, l in ipairs(lists) do
                            for _, e in ipairs(l) do
                                if e[1] == "later" and e[5] == tid then queue[#queue + 1] = e[4] end
                            end
                        end
                    end
                end
            end
            while #queue > 0 do
                local name = table.remove(queue)
                if name and not reach[name] and s.nodes[name] then
                    reach[name] = true
                    for _, nx in ipairs(edges[name] or {}) do queue[#queue + 1] = nx end
                end
            end
            for _, name in ipairs(names) do
                if not reach[name] then P[#P + 1] = "note: " .. tid .. "." .. name .. " is never reached" end
            end
        end
    end
    return P
end

return T
