-- UglyUI - who's open right now (the network behind the Ugly Board: pet battles, summons, food and water, services)
-- There's no server. Someone who's open says so about once a minute with a hidden addon message: on a small hidden chat
-- channel (one per faction), and to their guild. Everyone keeps a list of their own; not heard for 2.5 minutes = gone.
-- You're only in the channel while you're looking, waiting for an alert or open yourself, and only open players tell
-- anyone where they are. Requests go straight to the other player as hidden whispers.
--   Q|me|kind                                                who's open? (channel, guild, or a few players we've met)
--   O|me|kind|state|level|class|map|x|y|place|...            I am: state o = open, b = busy; the rest is the board's own
--   X|me|kind                                                not anymore
--   M|me|kind|command|...                                    between two players (whisper only)

local ADDON, ns = ...
local Net = { kinds = {}, on = {} }
ns.Net = Net

local M = { key = "net", defaults = { channel = true, guild = true, popup = true, sound = true } }
local PREFIX = "UglyNet"
local TTL, EVERY, STAY, BELL = 150, 60, 45, 7200   -- seconds: heard for, said every, left in the channel after use, an alert lasts
local MAXROWS = 200
local MAXLEN = 250

local K = function(v) return ns.Known(v) end
local function Now() return GetTime() end
local function S() local db = ns.GetDB() return db and type(db.net) == "table" and db.net or M.defaults end
local me = ""
for _ = 1, 6 do local i = math.random(1, 36) me = me .. ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):sub(i, i) end

---------------------------------------------------------------------------
-- names and text
---------------------------------------------------------------------------
function Net.Short(full) return full and (Ambiguate and Ambiguate(full, "none") or full:gsub("%-.*$", "")) end
-- "First Surname", "First-Surname", "First Surname-Realm": the same player whichever way the game writes it
local function Words(n)
    local t = {}
    for w in (n or ""):lower():gmatch("[^%s%-]+") do t[#t + 1] = w end
    return t
end
function Net.Same(a, b)
    local x, y = Words(a), Words(b)
    if #x == 0 or #y == 0 then return false end
    if #x > #y then x, y = y, x end
    for i, w in ipairs(x) do if y[i] ~= w then return false end end
    return #x > 1 or #y == 1 or #x == #y
end
function Net.UnitFull(unit)
    local n, s = UnitName(unit)
    n, s = K(n), K(s)
    if not n then return end
    return s and s ~= "" and not n:find(" ", 1, true) and n .. " " .. s or n
end
-- the group member a name belongs to: "party2", "raid7"
function Net.GroupUnit(name)
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists(u) and not ns.Truthy(UnitIsUnit(u, "player")) then
            local n = K(GetUnitName and GetUnitName(u, true))
            if Net.Same(n, name) or Net.Same(Net.UnitFull(u), name) then return u end
        end
    end
end
-- no bars, no color codes, cut at a whole letter
local function Clean(s, max)
    s = tostring(s or ""):gsub("[|%c]", "")
    if #s <= max then return s end
    s = s:sub(1, max)
    return (s:gsub("[\194-\244][\128-\191]*$", ""))
end
Net.Clean = Clean
local function Split(s)
    local t = {}
    for part in (s .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
    return t
end

---------------------------------------------------------------------------
-- money: copper. -1 = ask
---------------------------------------------------------------------------
function Net.Money(c)
    c = tonumber(c) or 0
    if c < 0 then return "ask" elseif c == 0 then return "|cff66ff66free|r" end
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local o = {}
    if g > 0 then o[#o + 1] = "|cffffd700" .. g .. "g|r" end
    if s > 0 then o[#o + 1] = "|cffd0d0d8" .. s .. "s|r" end
    if k > 0 then o[#o + 1] = "|cffeda55f" .. k .. "c|r" end
    return table.concat(o, " ")
end
-- "2g 50s", "50s", "1.5" (gold), "free"; nil = can't tell
function Net.ParseMoney(t)
    t = (t or ""):lower():gsub(",", "."):gsub("%s+", "")
    if t == "" or t == "ask" then return -1 end
    if t == "free" then return 0 end
    local c, hit = 0, false
    if tonumber(t) then c, hit = tonumber(t) * 10000, true
    else
        for n, u in t:gmatch("([%d%.]+)([gsc])") do
            if not tonumber(n) then return end
            c, hit = c + tonumber(n) * (u == "g" and 10000 or u == "s" and 100 or 1), true
        end
    end
    if not hit or c ~= c or c < 0 then return end
    return math.min(9999999, math.floor(c + 0.5))
end
function Net.MoneyText(c) return (c or 0) < 0 and "" or c == 0 and "free" or (Net.Money(c):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

---------------------------------------------------------------------------
-- places
---------------------------------------------------------------------------
local function XY(pos)
    if not pos then return end
    local x, y
    if not pcall(function() x, y = pos.x, pos.y end) or type(x) ~= "number" then
        local ok, a, b = pcall(function() return pos:GetXY() end)
        if ok then x, y = a, b end
    end
    return K(x), K(y)
end
local function World(map, x, y)
    if not (map and x and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok and w) then return end
    local a, b = XY(w)
    if a and b then return K(cont), a, b end
end
function Net.Here()
    local map = C_Map and C_Map.GetBestMapForUnit and K(C_Map.GetBestMapForUnit("player"))
    if not map then return end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    local x, y
    if ok then x, y = XY(pos) end
    if x == 0 and y == 0 then x, y = nil, nil end
    return map, x, y
end
function Net.Zone(e)
    local i = e and e.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(e.map)
    return i and i.name or nil
end
function Net.Place(e)
    local z, p = Net.Zone(e), e.place ~= "" and e.place or nil
    return p and z and p ~= z and p .. ", " .. z or p or z or "somewhere"
end
-- yards from you to someone; nil = other continent, or can't tell
function Net.Yards(e)
    if not (e and e.map and e.x) then return end
    local map, x, y = Net.Here()
    local c1, a1, b1 = World(map, x, y)
    local c2, a2, b2 = World(e.map, e.x, e.y)
    if c1 and c1 == c2 then return math.sqrt((a1 - a2) ^ 2 + (b1 - b2) ^ 2) end
end
function Net.FarText(e)
    local d = Net.Yards(e)
    if d and d < 40 then return "right here" elseif d and d < 1500 then return ("%d yards away"):format(math.floor(d / 10 + 0.5) * 10) end
end
-- how long you'd travel there yourself, in seconds (needs the Missions module)
function Net.Travel(e)
    local B = ns.MissionBrain
    local zone = Net.Zone(e)
    if not (B and B.Flights and B.Flights.Path and B.Me and zone and e.x) then return end
    local ok, secs = pcall(function()
        local map, x, y, cont, wx, wy = B.Me()
        if not wx then return end
        return (select(2, B.Flights.Path({ zone = zone, x = e.x * 100, y = e.y * 100 }, { map = map, x = x, y = y, cont = cont, wx = wx, wy = wy })))
    end)
    return ok and tonumber(secs) or nil
end
function Net.Pin(e)
    if not (e and e.map and e.x and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if not pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(e.map, e.x, e.y)) then return false end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    if ns.ArrowPointPin then pcall(ns.ArrowPointPin) end
    return true
end
-- your own spot for a message: map|x|y|place
function Net.Spot()
    local map, x, y = Net.Here()
    local sub = GetSubZoneText and K(GetSubZoneText()) or ""
    if sub == "" then sub = GetRealZoneText and K(GetRealZoneText()) or "" end
    return ("%s|%s|%s|%s"):format(map or "", x and math.floor(x * 1000 + 0.5) or "", y and math.floor(y * 1000 + 0.5) or "", Clean(sub, 32))
end
local function ReadSpot(e, f, i)
    e.map = tonumber(f[i])
    local x, y = tonumber(f[i + 1]), tonumber(f[i + 2])
    if x and y and x >= 0 and x <= 1000 and y >= 0 and y <= 1000 then e.x, e.y = x / 1000, y / 1000 end
    e.place = Clean(f[i + 3], 32)
    return e
end
function Net.ReadSpot(f, i) return ReadSpot({}, f, i) end
function Net.Mine() return ReadSpot({}, Split(Net.Spot()), 1) end

---------------------------------------------------------------------------
-- sending: one slow line, about a message a second after the first few (that's what the game allows)
---------------------------------------------------------------------------
local queue, tokens, tokenAt = {}, 6, 0
local channel   -- the name of the one we use
local pump = CreateFrame("Frame")
pump:Hide()
local function ChannelIndex()
    if not (channel and GetChannelName) then return end
    local i = K(GetChannelName(channel))
    return tonumber(i) and i > 0 and i or nil
end
local function Locked()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not f then return false end
    local ok, v = pcall(f)
    return ok and ns.Truthy(v) or false
end
local function Raw(text, chan, target)
    local f = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not f then return end
    local ok, r = pcall(f, PREFIX, text, chan, target)
    return ok and r
end
local asked = {}   -- [name, lower case] = when we last whispered them: for hiding "No player named..."
local function Push(text, chan, target, key)
    text = text:sub(1, MAXLEN)
    if key then for _, q in ipairs(queue) do if q.key == key then q.text = text return end end end
    if #queue > 40 then return end
    queue[#queue + 1] = { text = text, chan = chan, target = target, key = key, tries = 0, t = Now() }
    pump:Show()
end
pump:SetScript("OnUpdate", function(self, el)
    self.w = (self.w or 0) + el
    if self.w < 0.2 then return end
    self.w = 0
    if #queue == 0 then self:Hide() return end
    if Locked() then return end
    local now = Now()
    tokens, tokenAt = math.min(6, tokens + math.max(0, now - tokenAt)), now
    if tokens < 1 then return end
    local at
    for i, q in ipairs(queue) do if q.chan ~= "CHANNEL" or ChannelIndex() then at = i break end end   -- waiting to get into the channel: others go first
    if not at then
        for i = #queue, 1, -1 do if now - queue[i].t > 20 then table.remove(queue, i) end end
        return
    end
    local q = table.remove(queue, at)
    tokens = tokens - 1
    if q.chan == "WHISPER" then
        asked[q.target:lower()] = now
        asked[(Net.Short(q.target) or q.target):lower()] = now
    end
    local r = Raw(q.text, q.chan, q.chan == "CHANNEL" and ChannelIndex() or q.target)
    if (r == 3 or r == 8) and q.tries < 4 then   -- too fast: slow down and try again
        q.tries, tokens = q.tries + 1, 0
        table.insert(queue, 1, q)
    end
end)

function Net.Tell(who, kind, cmd, ...)
    if not who then return end
    local t = { "M", me, kind, cmd }
    for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
    Push(table.concat(t, "|"), "WHISPER", who)
end

---------------------------------------------------------------------------
-- the hidden channel: joined only while it's needed
---------------------------------------------------------------------------
local watch, open, bells = {}, {}, {}
local joinAt, wantAt, echoAt, saidAt, try, born = -99, -99, nil, nil, 1, Now()
local function Wanted() return next(watch) ~= nil or next(open) ~= nil or next(bells) ~= nil end
local function Name(n) return "UglyNet" .. (UnitFactionGroup("player") == "Horde" and "H" or "A") .. (n > 1 and n or "") end
local function Joined()   -- how many channels you're in, and whether the game's own are there yet
    local n, list = 0, GetChannelList and { GetChannelList() } or {}
    for _, v in ipairs(list) do if type(K(v)) == "string" then n = n + 1 end end
    return n
end
local function HideFromChat()
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local f = _G["ChatFrame" .. i]
        if f and channel then
            if ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, channel)
            elseif f.RemoveChannel then pcall(f.RemoveChannel, f, channel) end
        end
    end
end
local function Join()
    if not S().channel or not Wanted() or ChannelIndex() then return end
    local now = Now()
    if now - joinAt < 8 or now - born < 6 then return end
    local n = Joined()
    if (n == 0 and now - born < 60) or n >= 9 then return end   -- the game's own channels come first, and leave you a free one
    joinAt = now
    channel = Name(try)
    local f = JoinTemporaryChannel or JoinChannelByName
    if f then pcall(f, channel) end
    C_Timer.After(1, HideFromChat)
end
local function Leave()
    if not ChannelIndex() then return end
    if LeaveChannelByName then pcall(LeaveChannelByName, channel) end
    echoAt, saidAt = nil, nil
end
-- "ok" = the channel carries our messages, "join" = getting in, "off" = you turned it off, "quiet" = nothing comes back
function Net.Status()
    if not S().channel then return "off" end
    if ChannelIndex() and echoAt then return "ok" end
    if Now() - wantAt < 25 then return "join" end
    return "quiet"
end

---------------------------------------------------------------------------
-- the lists
---------------------------------------------------------------------------
local lists = {}
local function List(kind) lists[kind] = lists[kind] or {} return lists[kind] end
local soon = {}
local function Changed(kind)
    if soon[kind] then return end
    soon[kind] = true
    C_Timer.After(0.2, function()
        soon[kind] = nil
        local on = Net.on[kind]
        if on and on.changed then ns.Try("Board", on.changed) end
        if ns.BoardRefresh then ns.BoardRefresh(kind) end
    end)
end
Net.Changed = Changed
function Net.List(kind)
    local out, now = {}, Now()
    for key, e in pairs(List(kind)) do
        if now - e.t > TTL then List(kind)[key] = nil
        elseif not (ns.LoserEntry and ns.LoserEntry(e.who)) then out[#out + 1] = e end
    end
    return out
end
function Net.Find(kind, who)
    for _, e in pairs(List(kind)) do if Net.Same(e.who, who) then return e end end
end

-- kind = { fields = function() return "a|b" end, busy = function() } ; on = { changed, msg(cmd, f, sender, who), hear(e) }
function Net.Register(kind, on) Net.kinds[kind] = true Net.on[kind] = on or {} end

local function Line(kind)
    local o = open[kind]
    local ok, fields = pcall(o.fields)
    if not ok then fields = "" end
    local afk = UnitIsAFK and ns.Truthy(UnitIsAFK("player"))
    local inst = IsInInstance and select(1, IsInInstance())
    local busy = afk or (inst and not o.anywhere) or (o.busy and o.busy())
    o.isBusy = busy and true or false
    local _, class = UnitClass("player")
    return ("O|%s|%s|%s|%d|%s|%s|%s"):format(me, kind, busy and "b" or "o", K(UnitLevel("player")) or 0, class or "", Net.Spot(), fields)
end
local function Beacon(kind)
    local o = open[kind]
    if not o then return end
    local text = Line(kind)
    o.at, o.sig, saidAt = Now(), text, saidAt or Now()
    if S().channel then Push(text, "CHANNEL", nil, "O" .. kind) end
    if S().guild and IsInGuild and IsInGuild() then Push(text, "GUILD", nil, "G" .. kind) end
end
function Net.Dirty(kind)   -- your price or place changed: say so soon (not more than every 5 seconds)
    local o = open[kind]
    if not o or o.soon then return end
    o.soon = true
    C_Timer.After(math.max(0.3, 5 - (Now() - (o.at or -99))), function() o.soon = nil if open[kind] == o then Beacon(kind) end end)
end
function Net.IsOpen(kind) return open[kind] ~= nil, open[kind] and open[kind].isBusy end
function Net.Open(kind, o)
    open[kind] = o
    o.since, wantAt = Now(), Now()
    Join()
    Beacon(kind)
    Changed(kind)
end
function Net.Close(kind)
    if not open[kind] then return end
    open[kind] = nil
    local text = ("X|%s|%s"):format(me, kind)
    if ChannelIndex() then Push(text, "CHANNEL", nil, "O" .. kind) end
    if S().guild and IsInGuild and IsInGuild() then Push(text, "GUILD", nil, "G" .. kind) end
    wantAt = Now()
    Changed(kind)
end

local askAt = {}
local function Ask(kind)
    if askAt[kind] and Now() - askAt[kind] < 20 then return end
    askAt[kind] = Now()
    saidAt = saidAt or Now()
    local text = ("Q|%s|%s"):format(me, kind)
    if S().channel then Push(text, "CHANNEL", nil, "Q" .. kind) end
    if S().guild and IsInGuild and IsInGuild() then Push(text, "GUILD", nil, "g" .. kind) end
    -- a few UglyUI players we've met lately, in case the channel is having a bad day
    local n = 0
    for who, u in pairs(ns.PetsUsers or {}) do
        if n < 6 and type(u) == "table" and u.sender and Now() - (u.t or 0) < 1200 then
            n = n + 1
            Push(text, "WHISPER", u.sender, "q" .. kind .. who)
        end
    end
end
function Net.Watch(kind, on)
    if not on then if watch[kind] then watch[kind] = nil wantAt = Now() end return end
    if not watch[kind] then wantAt = Now() end
    watch[kind] = true
    Join()
    Ask(kind)
end
-- an alert: tells you when someone new opens who passes the test. Lasts two hours or until you turn it off.
function Net.Bell(kind, test, label)
    bells[kind] = test and { test = test, label = label, t = Now(), told = {} } or nil
    if test then
        for _, e in ipairs(Net.List(kind)) do bells[kind].told[e.who] = true end
        wantAt = Now()
        Join()
        Ask(kind)
    end
    Changed(kind)
end
function Net.BellOn(kind) return bells[kind] end

---------------------------------------------------------------------------
-- hearing
---------------------------------------------------------------------------
local spam, answered = {}, {}
local function TooMany(who)
    local s = spam[who]
    if not s or Now() - s.t > 60 then spam[who] = { t = Now(), n = 1 } return false end
    s.n = s.n + 1
    return s.n > 20
end
local function Hear(kind, sender, who, f)
    local L = List(kind)
    local e = L[who]
    if not e then
        local n = 0
        for _ in pairs(L) do n = n + 1 end
        if n >= MAXROWS then return end
        e = { who = who, first = Now() }
        L[who] = e
    end
    e.sender, e.t, e.state, e.level, e.class = sender, Now(), f[4] == "b" and "b" or "o", tonumber(f[5]) or 0, Clean(f[6], 12)
    e.map, e.x, e.y = nil, nil, nil
    ReadSpot(e, f, 7)
    e.f = {}
    for i = 11, #f do e.f[i - 10] = Clean(f[i], 200) end
    local on = Net.on[kind]
    if on.hear and on.hear(e) == false then L[who] = nil return end
    local b = bells[kind]
    if b and e.state == "o" and not b.told[who] and not (ns.LoserEntry and ns.LoserEntry(who)) then
        local ok, hit = pcall(b.test, e)
        if ok and hit then
            b.told[who] = true
            if ns.BoardAlert then ns.BoardAlert(kind, "find", ("%s: |cffffd200%s|r is open at %s."):format(b.label, who, Net.Place(e))) end
        end
    end
    Changed(kind)
end
local function OnMessage(text, chan, sender)
    text, sender, chan = K(text), K(sender), K(chan)
    if type(text) ~= "string" or type(sender) ~= "string" or #text > 255 then return end
    local f = Split(text)
    local cmd, id, kind = f[1], f[2], f[3]
    if id == me then if chan == "CHANNEL" then if not echoAt then echoAt = Now() Changed(kind) end echoAt = Now() end return end
    if not (kind and Net.kinds[kind]) then return end
    local who = Net.Short(sender)
    if not who or who == "" or (chan == "WHISPER" and TooMany(who)) then return end
    if cmd == "O" then Hear(kind, sender, who, f)
    elseif cmd == "X" then if List(kind)[who] then List(kind)[who] = nil Changed(kind) end
    elseif cmd == "Q" then
        local o = open[kind]
        if not o then return end
        if chan == "CHANNEL" and Now() - (o.at or -99) > 10 then   -- one answer for everyone who's asking
            if not o.reply then
                o.reply = true
                C_Timer.After(0.3 + math.random() * 2, function() o.reply = nil if open[kind] == o then Beacon(kind) end end)
            end
        elseif not answered[who .. kind] or Now() - answered[who .. kind] > 20 then
            answered[who .. kind] = Now()
            Push(Line(kind), "WHISPER", sender, "a" .. kind .. who)
        end
    elseif cmd == "M" and chan == "WHISPER" then
        if ns.LoserEntry and ns.LoserEntry(who) then return end
        local on = Net.on[kind]
        if on.msg then
            for i = 5, #f do f[i] = Clean(f[i], 100) end
            ns.Try("Board", on.msg, f[4], f, sender, who)
        end
    end
end

local regs = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
if regs then regs(PREFIX) end
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "CHAT_MSG_CHANNEL_NOTICE")
ev:SetScript("OnEvent", function(_, e, a, b, c, d, _, _, _, _, base)
    if e == "CHAT_MSG_ADDON" then if K(a) == PREFIX then OnMessage(b, c, d) end
    elseif e == "PLAYER_LOGOUT" then
        for kind in pairs(open) do if ChannelIndex() then Raw(("X|%s|%s"):format(me, kind), "CHANNEL", ChannelIndex()) end end
    elseif e == "PLAYER_ENTERING_WORLD" then joinAt = -99
    elseif e == "CHAT_MSG_CHANNEL_NOTICE" then
        local what, name = K(a), K(base)
        if type(name) == "string" and channel and name:lower() == channel:lower() then
            if (what == "WRONG_PASSWORD" or what == "BANNED") and try < 3 then try, joinAt = try + 1, -99
            elseif what == "YOU_CHANGED" or what == "YOU_JOINED" then HideFromChat() for k in pairs(watch) do askAt[k] = nil Ask(k) end end
        end
    end
end)

-- the channel never shows up in chat, whatever someone types in it
if ChatFrame_AddMessageEventFilter then
    local function Ours(_, _, ...)
        local base = K((select(9, ...)))
        return type(base) == "string" and base:lower():find("^uglynet[ah]%d?$") ~= nil
    end
    for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
        ChatFrame_AddMessageEventFilter(e, function(...) return Ours(...) and true or false end)
    end
    if type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" then
        local pat = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
            msg = K(msg)
            local name = type(msg) == "string" and msg:match(pat)
            if not name then return false end
            name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("[%[%]]", "")
            local t = asked[name:lower()] or asked[(Net.Short(name) or name):lower()]
            if not (t and Now() - t < 15) then return false end
            for kind, L in pairs(lists) do for k, e in pairs(L) do if Net.Same(e.who, name) then L[k] = nil Changed(kind) end end end
            for _, on in pairs(Net.on) do if on.gone then pcall(on.gone, name) end end
            return true
        end)
    end
end

C_Timer.NewTicker(2, function()
    local now = Now()
    for kind, b in pairs(bells) do if now - b.t > BELL then bells[kind] = nil Changed(kind) end end
    if not S().channel or (not Wanted() and now - wantAt > STAY) then Leave() else Join() end
    for kind, o in pairs(open) do
        local gap = now - (o.at or -99)
        if gap > EVERY + (o.jit or 0) then o.jit = math.random(-8, 8) Beacon(kind)
        elseif gap > 5 and Line(kind) ~= o.sig then
            -- moved within the same place: the minute's message is soon enough. A new place, price or state isn't.
            local a, b = Split(Line(kind)), Split(o.sig)
            a[8], a[9], b[8], b[9] = "", "", "", ""
            if table.concat(a, "|") ~= table.concat(b, "|") then Beacon(kind) end
        end
    end
end)
ns.RegisterModule(M)
