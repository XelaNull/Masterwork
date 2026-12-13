-- domesday_banks.lua: a data file kept as two alternating complete copies ("two banks"), begun 2026-12-13.
-- Loaded by commands.lua before the settings are first read, and again whenever its text changes.
-- State: Bridge.G.banks (only what was already said in the log).
--
-- Why: this PC stops hard now and then, and a file written shortly before the stop can come back with zero
-- length or full of NUL bytes, even when it was written as a temp file and renamed (Bridge.atomicWrite). With two
-- banks a write cut off by a hard stop costs that one change, never the file. (The method is another author's,
-- described in knowledge\techniques\two-bank-settings-file.md; the code here is our own.)
--
--   Bridge.bankedWrite(path, text)  -> true, "A"|"B", revision     or  false, why
--   Bridge.bankedRead(path)         -> text, "A"|"B"|"old", revision   or  nil
--
-- The banks of  data\settings.lua  are  data\settings.bankA.lua  and  data\settings.bankB.lua  (a path with no
-- ending gets .bankA / .bankB at its end). `path` itself, the single file from before, is never written or
-- removed here; it is only read when no bank can be used.
--
-- One bank, byte for byte:
--   --DOMESDAY-BANK-BEGIN v1 rev=<revision> len=<bytes in the body> sum=<checksum of the body, 8 hex digits>\n
--   <the body: exactly the text given to bankedWrite>
--   \n--DOMESDAY-BANK-END v1 rev=<the same> len=<the same> sum=<the same>\n
-- Both marks are Lua comments, so a bank whose body is Lua can still be opened and loaded as it is.
-- A bank is good only when the first line parses, the file is exactly as long as the first line says, the last
-- line repeats the first, and the body's checksum is the one written down. The body is found by its length, never
-- by looking for the last line, so a body may itself hold lines that look like marks.
--
-- Writing: both banks are checked; the text goes to the one that does NOT hold the newest good revision (bank A
-- when neither is good), with that revision plus one. The other bank is not touched.
-- Reading: the good bank with the highest revision. A bank that is there but not good is skipped, and that is
-- said in the log once per bank and reason. No good bank: the old single file, as Bridge.readFile gives it (nil
-- when there is none, which is what today's readers get for a missing file).
--
-- Plain Lua io only: no game call, no hook, no timer.

local VERSION = 1
local BEGIN, END = "--DOMESDAY-BANK-BEGIN ", "--DOMESDAY-BANK-END "
local BEGIN_PAT = "^%-%-DOMESDAY%-BANK%-BEGIN "
Bridge.G.banks = Bridge.G.banks or { said = {} }
local S = Bridge.G.banks
S.said = S.said or {}
local byte = string.byte

local function log(text) if Bridge.log then Bridge.log("banks: " .. tostring(text)) end end
local function short(file) return tostring(file):match("[^/\\]+$") or tostring(file) end
-- say it once: again only when what there is to say about this file has changed
local function sayOnce(key, text)
    if S.said[key] == text then return end
    S.said[key] = text
    log(text)
end

-- the two bank files of a path
local function bankFiles(path)
    local stem, ext = tostring(path):match("^(.*)(%.[%w_]+)$")
    if stem then return stem .. ".bankA" .. ext, stem .. ".bankB" .. ext end
    return path .. ".bankA", path .. ".bankB"
end

-- A simple checksum of a text: every byte counts, and so does its place. (h * 33 + byte, kept below 2^32; four
-- bytes at a step stay far below 2^53, so the sum is the same whatever kind of number Lua counts with.)
local function checksum(s)
    local h, n, i = 5381, #s, 1
    while i + 7 <= n do
        local a, b, c, d, e, f, g, k = byte(s, i, i + 7)
        h = ((((h * 33 + a) * 33 + b) * 33 + c) * 33 + d) % 4294967296
        h = ((((h * 33 + e) * 33 + f) * 33 + g) * 33 + k) % 4294967296
        i = i + 8
    end
    while i <= n do
        h = (h * 33 + byte(s, i)) % 4294967296
        i = i + 1
    end
    return string.format("%08x", h)
end

local function marks(rev, text)
    return string.format("v%d rev=%d len=%d sum=%s", VERSION, rev, #text, checksum(text))
end

-- a file's whole content; or nil, "missing"; or nil, why it cannot be read
local function slurp(file)
    local f, msg, code = io.open(file, "rb")
    if not f then
        if code == 2 or tostring(msg):find("No such file", 1, true) then return nil, "missing" end
        return nil, "it cannot be opened (" .. tostring(msg) .. ")"
    end
    local text = f:read("*a")
    f:close()
    if type(text) ~= "string" then return nil, "it cannot be read" end
    return text
end

-- one bank's text -> revision, body;  or nil, why it is not good
local function parse(text)
    if text == "" then return nil, "it is empty (zero length)" end
    local ver = text:match(BEGIN_PAT .. "v(%d+)[ \n]")
    if not ver then
        if not text:find("[^\0]") then return nil, "it holds nothing but NUL bytes (" .. #text .. ")" end
        return nil, "it does not begin with a bank's first line"
    end
    if tonumber(ver) > VERSION then return nil, "it was written by a newer version of the mod (bank format " .. ver .. ")" end
    local sig, rev, len, sum, bodyAt = text:match(BEGIN_PAT .. "(v%d+ rev=(%d+) len=(%d+) sum=(%x+))\n()")
    if not sig or tonumber(ver) ~= VERSION then return nil, "its first line is damaged" end
    rev, len = math.tointeger(tonumber(rev)), math.tointeger(tonumber(len))
    if not rev or rev < 1 or not len then return nil, "its first line is damaged" end
    local tail = "\n" .. END .. sig .. "\n"
    local whole = bodyAt - 1 + len + #tail
    if #text < whole then return nil, "it is cut off (" .. #text .. " of " .. whole .. " bytes)" end
    if #text > whole or text:sub(bodyAt + len) ~= tail then return nil, "its last line does not repeat its first" end
    local body = text:sub(bodyAt, bodyAt + len - 1)
    if checksum(body) ~= sum:lower() then return nil, "its content does not fit its checksum" end
    return rev, body
end

-- one bank file -> revision, body;  or nil, nil, true when it is there but cannot be used (said in the log once)
local function look(file)
    local text, why = slurp(file)
    if text then
        local rev, body = parse(text)
        if rev then S.said[file] = nil; return rev, body end
        why = body
    end
    if why == "missing" then S.said[file] = nil; return nil, nil, false end
    sayOnce(file, "skipped " .. short(file) .. ": " .. tostring(why))
    return nil, nil, true
end

local function bankedRead(path)
    local fileA, fileB = bankFiles(path)
    local revA, bodyA, badA = look(fileA)
    local revB, bodyB, badB = look(fileB)
    if revA and (not revB or revA >= revB) then S.said[path] = nil; return bodyA, "A", revA end
    if revB then S.said[path] = nil; return bodyB, "B", revB end
    local old = Bridge.readFile(path)
    if badA or badB then
        sayOnce(path, "no bank of " .. short(path) .. " can be used: " ..
            (old ~= nil and "the old single file is read instead" or "there is no old single file either, so it reads as missing"))
    end
    if old ~= nil then return old, "old", 0 end
    return nil
end

local function bankedWrite(path, text)
    if type(text) ~= "string" or text == "" then return false, "nothing to write" end
    local fileA, fileB = bankFiles(path)
    local revA = look(fileA)
    local revB = look(fileB)
    local file, slot, rev = fileA, "A", 1                 -- neither bank is good: begin (again) in A
    if revA and (not revB or revA >= revB) then file, slot, rev = fileB, "B", revA + 1
    elseif revB then file, slot, rev = fileA, "A", revB + 1 end
    local sig = marks(rev, text)
    local f, msg = io.open(file, "wb")
    if not f then
        sayOnce(file .. "|write", "could not write " .. short(file) .. " (" .. tostring(msg) .. "); the other bank is as it was")
        return false, tostring(msg)
    end
    local wrote, werr = f:write(BEGIN, sig, "\n", text, "\n", END, sig, "\n")
    local closed, cerr = f:close()
    if not wrote or not closed then
        sayOnce(file .. "|write", "could not write " .. short(file) .. " (" .. tostring(werr or cerr) .. "); the other bank is as it was")
        return false, tostring(werr or cerr)
    end
    S.said[file .. "|write"] = nil
    return true, slot, rev
end

Bridge.bankedWrite = bankedWrite
Bridge.bankedRead = bankedRead
-- for the desk tests and for a look from the editor's console
Bridge.banks = { version = VERSION, files = bankFiles, parse = parse, checksum = checksum }
return Bridge.banks
