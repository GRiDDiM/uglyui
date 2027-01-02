-- UglyUI Missions - group farm: a party farms one spot together and splits the loot, not the gold.
-- One player starts it (the host): everyone else with UglyUI is asked to join, and their overlay goes to the same spot.
-- The host keeps the tally of bind-on-equip drops. Whoever has had the least (by value) is up for the next one.
-- Everybody keeps and sells their own. UglyUI never works out, asks for or sends a payment between players, and never
-- rolls for you: gold that changes hands between players is what gets accounts looked at. Keep it that way.
--   hidden party messages, prefix UglyFarm:
--   S|id|goal|map|x|y|zone|mobs|levels    host: this is the farm (again every minute, and when the spot changes)
--   J|id  Q|id                            I'm in / I'm out
--   L|id|item|amount                      a drop that counts, mine
--   V|id|copper                           what I've made so far
--   T|id|next|name;drops;value;made|...   host: the tally, next = whose turn (its number in the list)
--   E|id                                  host: it's over

local ns = UglyUI
if not ns then return end
local B, Net = ns.MissionBrain, ns.Net
if not (B and Net) then return end
local N, K, Money = B.N, B.KINDS, B.Money
local PREFIX = "UglyFarm"
local COLOR = { 1, 0.6, 0.15 }

local function Cur() local c = B.Char().mission return c and c.kind == "farm" and c or nil end
local function Me() return Net.UnitFull("player") or "Me" end
local function InParty()
    return IsInGroup and ns.Truthy(IsInGroup()) and not (IsInRaid and ns.Truthy(IsInRaid())) or false
end
local function Info(id) return ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id) end

local function Send(...)
    local f = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not (f and InParty()) then return end
    local t = { ... }
    for i, v in ipairs(t) do t[i] = tostring(v) end
    pcall(f, PREFIX, table.concat(t, "|"):sub(1, 250), "PARTY")
end
local function Split(s, by)
    local t = {}
    for part in (s .. by):gmatch("([^" .. by .. "]*)" .. by) do t[#t + 1] = part end
    return t
end
local function Name(n) return (Net.Clean(n, 22):gsub("[;]", "")) end

-- everyone in the party right now, you first
local function Roster()
    local out = { Me() }
    for i = 1, 4 do
        local u = "party" .. i
        if UnitExists and ns.Truthy(UnitExists(u)) then
            local n = Net.UnitFull(u)
            if n then out[#out + 1] = n end
        end
    end
    return out
end
local function Member(c, name)
    for _, m in ipairs(c.m) do if Net.Same(m.n, name) then return m end end
    local m = { n = Name(name), c = 0, v = 0, e = 0 }
    c.m[#c.m + 1] = m
    return m
end

-- what an item would bring you: auction after the cut, or the vendor. nil while the game is still loading it
local function Worth(id)
    local name, _, _, _, _, _, _, _, _, _, sell = Info(id)
    if not name then return nil end
    local p, _, stale
    if ns.AHPrice then p, _, stale = ns.AHPrice(id) end
    return math.max(N(sell) or 0, p and not stale and p * 0.95 or 0)
end
-- green or better and still sellable: these take turns
local function Counts(id)
    local name, _, quality, _, _, _, _, _, _, _, _, class, _, bind = Info(id)
    if not name then return nil end
    return (N(quality) or 0) >= 2 and bind ~= 1 and bind ~= 4 and class ~= 12
end
-- run f once the game knows the item
local function WhenLoaded(id, f, tries)
    if Info(id) then f() return end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    if (tries or 0) < 5 then C_Timer.After(1, function() WhenLoaded(id, f, (tries or 0) + 1) end) end
end

---------------------------------------------------------------------------
-- The tally (host)
---------------------------------------------------------------------------
local function NextUp(c)
    local best
    for _, name in ipairs(Roster()) do
        local m = Member(c, name)
        if not best or m.v < best.v or (m.v == best.v and (m.c < best.c or (m.c == best.c and m.n < best.n))) then best = m end
    end
    return best
end
local lastT, dirty = 0, false
local function Tally(c)
    local up = NextUp(c)
    c.next = up and up.n
    local t, at = {}, 0
    for _, m in ipairs(c.m) do
        local here
        for _, n in ipairs(Roster()) do if Net.Same(n, m.n) then here = true end end
        if here and #t < 5 then
            t[#t + 1] = ("%s;%d;%d;%d"):format(m.n, m.c, math.floor(m.v), math.floor(m.e))
            if m == up then at = #t end
        end
    end
    lastT, dirty = GetTime(), false
    Send("T", c.id, at, unpack(t))
end
local function Drop(c, name, id, n)
    WhenLoaded(id, function()
        if Cur() ~= c or c.over or not Counts(id) then return end
        local m, v = Member(c, name), (Worth(id) or 0) * n
        m.c, m.v = m.c + 1, m.v + v
        if not m.app then m.e = m.e + v end
        dirty = true
        local up = NextUp(c)
        c.next = up and up.n
        ns.P(("%s got %s (about %s). Next one: |cffffd200%s|r."):format(m.n, select(2, Info(id)) or "something good", Money(v), up and up.n or "?"))
    end)
end
local function Announce(c)
    local s = c.spotF
    if s then Send("S", c.id, c.goal, s.map, ("%.4f"):format(s.mx), ("%.4f"):format(s.my), Net.Clean(s.zone, 40), Net.Clean(s.who, 80), s.lv or "") end
end

---------------------------------------------------------------------------
-- Loot lines in chat
---------------------------------------------------------------------------
local function Pattern(s)
    if type(s) ~= "string" then return end
    s = s:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%d?%$?s", "(.+)"):gsub("%%%d?%$?d", "(%%d+)")
    return "^" .. s .. "$"
end
local SELF = { Pattern(LOOT_ITEM_SELF_MULTIPLE), Pattern(LOOT_ITEM_SELF) }
local OTHER = { Pattern(LOOT_ITEM_MULTIPLE), Pattern(LOOT_ITEM) }
local function OnLoot(c, text)
    text = ns.Known(text)
    local id = text and tonumber(text:match("|Hitem:(%d+)"))
    if not id then return end
    for i = 1, 2 do
        local item, n = nil, nil
        if SELF[i] then item, n = text:match(SELF[i]) end
        if item then
            n = i == 1 and tonumber(n) or 1
            if c.host then Drop(c, Me(), id, n)
            else WhenLoaded(id, function() if Cur() == c and Counts(id) then Send("L", c.id, id, n) end end) end
            return
        end
    end
    if not c.host then return end
    for i = 1, 2 do   -- somebody without UglyUI: count what the chat says they got
        local who, item, n
        if OTHER[i] then who, item, n = text:match(OTHER[i]) end
        if who and item and Net.GroupUnit(who) then
            local m = Member(c, Net.UnitFull(Net.GroupUnit(who)) or who)
            if m.app then return end   -- they tell us themselves
            n = i == 1 and tonumber(n) or 1
            WhenLoaded(id, function()
                if Cur() ~= c then return end
                if Counts(id) then Drop(c, m.n, id, n) else m.e = m.e + (Worth(id) or 0) * n end
            end)
            return
        end
    end
end

---------------------------------------------------------------------------
-- The mission
---------------------------------------------------------------------------
local function Made(c) return math.max(0, (select(1, B.Earned(c))) + (select(2, B.Earned(c)))) end
local function Total(c)
    local t = 0
    for _, m in ipairs(c.m) do t = t + (m.e or 0) end
    return t
end
local function IsMe(name) return name and Net.Same(name, Me()) or false end

local lostT
local function Lost(c)   -- left the party, it became a raid, or the host is gone. 20 seconds of grace: a /reload looks the same
    local gone = not InParty() or (not c.host and not Net.GroupUnit(c.by or ""))
    if not gone then lostT = nil return false end
    lostT = lostT or GetTime()
    return GetTime() - lostT > 20
end

local function Step(c, me)
    local s
    if c.host then
        s = B.GoldStep(c, me)
        if not s then return end
        local sp = s.spot
        B.Locate(sp)   -- fills in the map and the 0-1 position
        if sp and sp.map and sp.mx then
            local old = c.spotF
            if not old or old.key ~= s.key then
                local lv = (s.hereSub or ""):match("%d+%-%d+") or ""
                c.spotF = { key = s.key, map = sp.map, mx = sp.mx, my = sp.my, zone = s.go:gsub("^GO TO ", ""), who = s.goSub:gsub("^FOR ", ""), lv = lv }
                Announce(c)
            end
        end
    else
        local f = c.spotF
        s = { key = "farm" .. f.map .. ":" .. f.mx, spot = { map = f.map, mx = f.mx, my = f.my }, radius = 120, go = "GO TO " .. f.zone, goSub = "FOR " .. f.who,
            here = "KILL " .. f.who, hereSub = f.lv ~= "" and "level " .. f.lv or "" }
    end
    s.todo = {}
    for _, m in ipairs(c.m) do
        s.todo[#s.todo + 1] = { ("%s%s: %d %s, %s"):format(IsMe(m.n) and "You" or m.n, c.next == m.n and " |cffffd200(next)|r" or "", m.c, m.c == 1 and "drop" or "drops", Money(m.v)) }
    end
    s.hint = c.next and ("Next green or better: %s. Everyone keeps and sells their own."):format(IsMe(c.next) and "|cff66ff66you|r" or c.next) or "Everyone keeps and sells their own."
    return s
end

local function Summary(c)
    local total = Total(c)
    ns.P(("|cffffd200group farm:|r %s made between %d of you%s."):format(Money(total), #c.m,
        (c.played or 0) > 300 and (" in %s, %s an hour"):format(B.Hours(c.played / 3600), Money(total / c.played * 3600)) or ""))
    for _, m in ipairs(c.m) do
        ns.P(("  %s: %d %s worth about %s, %s made in all"):format(IsMe(m.n) and "You" or m.n, m.c, m.c == 1 and "drop" or "drops", Money(m.v), Money(m.e)))
    end
end
-- over, one way or another: say so, show how it went, back to what you were doing
local function Leave(c)
    if not c.over then
        if c.host then Tally(c) end   -- the final score, so everyone's summary matches
        Send(c.host and "E" or "Q", c.id)
    end
    c.over = true
    Summary(c)
    local prev = c.prev
    if type(prev) == "table" and K[prev.kind] and not Cur() and not B.Char().mission then
        for _, k in ipairs({ "zone", "base", "quest", "questDone", "spotQ", "at", "camp", "pick", "there" }) do prev[k] = nil end
        B.Char().mission = prev
        ns.MissionRefresh()
        return true
    end
end

K.farm = {
    name = "Group farm", icon = "Interface\\Icons\\INV_Misc_GroupLooking", color = COLOR,
    desc = "Farm a spot with your party. Everyone with UglyUI gets the same spot and goal. Greens and better take turns, so it evens out, and everybody keeps and sells their own.",
    none = "Get a party together first (not a raid). Then pick how much you want to make between you.",
    earns = true, bags = true,
    goals = function()
        if not InParty() then return {} end
        local out = {}
        for _, g in ipairs({ 10, 25, 50, 100, 250 }) do out[#out + 1] = { g .. "g together", { goal = g * 10000 } } end
        return out
    end,
    start = function(c)
        c.cash0, c.bags0, c.auc = N(GetMoney()) or 0, B.BagValue(), 0
        c.bags = c.bags0
        local old = B.Char().mission
        if type(old) == "table" and not ({ farm = 1, hunt = 1, place = 1, flights = 1 })[old.kind] then c.prev = old
        elseif type(old) == "table" and old.kind == "farm" then c.prev = old.prev end
        c.m = {}
        lostT, dirty = nil, true
        if not c.id then   -- you're starting it
            c.host, c.id = true, ("%04x"):format(math.random(0, 65535))
            for _, n in ipairs(Roster()) do Member(c, n) end
            Member(c, Me()).app = true
            ns.P("group farm on. Your party is asked to join (they need UglyUI for the overlay; the turns count for everyone). "
                .. "Set the loot to Group Loot, and only roll when it's your turn.")
        else Member(c, Me()).app = true end
    end,
    title = function(c) return "GROUP FARM: " .. Money(c.goal) end,
    step = Step,
    progress = function(c)
        local mine = Member(c, Me())
        mine.e = Made(c)
        if not c.over and Lost(c) then
            c.over = true
            ns.P(c.host and "no party anymore, so the group farm is over." or "lost touch with the host, so the group farm is over.")
        end
        local total = Total(c)
        local text = #c.m .. " players"
        if (c.played or 0) > 600 and total > 0 then text = text .. ", " .. Money(total / c.played * 3600) .. " an hour" end
        return { frac = mine.e / c.goal, extra = math.max(0, total - mine.e) / c.goal, left = Money(total), right = Money(c.goal), text = text,
            done = c.over or (c.host and total >= c.goal) or false }
    end,
    finished = function(c) return Total(c) >= c.goal and Money(c.goal):upper() .. " TOGETHER!" or "GROUP FARM DONE!" end,
    after = Leave,
    stopped = Leave,
}
for i, k in ipairs(B.ORDER) do if k == "gold" then table.insert(B.ORDER, i + 1, "farm") break end end

---------------------------------------------------------------------------
-- Talking to the party
---------------------------------------------------------------------------
local invite      -- the farm you can join: { id, goal, by, spotF }
local asked = {}  -- ids you've been asked about
function ns.FarmJoin()
    local v = invite
    if not v or not Net.GroupUnit(v.by) then ns.P("nobody in your party has a group farm going.") return end
    local c = Cur()
    if c and c.id == v.id then ns.P("you're already in.") return end
    ns.MissionStart("farm", { id = v.id, goal = v.goal, by = v.by, spotF = v.spotF })
    Send("J", v.id)
end

local function Spot(f)
    local map, x, y = tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
    if not (map and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return end
    return { map = map, mx = x, my = y, zone = Net.Clean(f[7], 40), who = Net.Clean(f[8], 80), lv = (f[9] or ""):match("^%d+%-%d+$") or "" }
end
local function Copper(s, max) return math.max(0, math.min(max or 1e8, math.floor(tonumber(s) or 0))) end

local function OnMessage(text, sender)
    text, sender = ns.Known(text), ns.Known(sender)
    local unit = text and sender and Net.GroupUnit(sender)   -- only people in your party; your own come back as nil
    if not unit or not InParty() then return end
    local who = Net.UnitFull(unit) or sender
    local f = Split(text, "|")
    local cmd, id, c = f[1], f[2], Cur()
    if not id or id == "" then return end
    if cmd == "S" then
        local s, goal = Spot(f), Copper(f[3], 1e8)
        if not s or goal <= 0 then return end
        if c and c.id == id then
            if not c.host and Net.Same(c.by, who) then c.spotF, c.goal = s, goal end
            return
        end
        invite = { id = id, goal = goal, by = who, spotF = s }
        local db = ns.GetDB()
        if asked[id] or c or (db and db.mission and db.mission.party == false) or not (db and db.mission and db.mission.enabled ~= false) then return end
        asked[id] = true
        if ns.BoardAsk then
            ns.BoardAsk("farm", nil, { text = ("%s started a group farm: %s in %s, %s together.\n\nGreens and better take turns. Everyone keeps and sells their own.\n(|cffffd200/ugo join|r works later too)"):format(
                who, s.who, s.zone, Money(goal)), yes = "Join", no = "Not now", onYes = ns.FarmJoin })
        end
        return
    end
    if not c or c.id ~= id or c.over then return end
    if c.host then
        local m = Member(c, who)
        if cmd == "J" then
            m.app, dirty = true, true
            ns.P(who .. " joined the group farm.")
        elseif cmd == "Q" then m.app, dirty = nil, true ns.P(who .. " left the group farm.")
        elseif cmd == "L" and tonumber(f[3]) then m.app = true Drop(c, who, tonumber(f[3]), math.max(1, Copper(f[4], 200)))
        elseif cmd == "V" then m.app, m.e = true, Copper(f[3]) end
    elseif Net.Same(c.by, who) then
        if cmd == "T" then
            local list = {}
            for i = 4, #f do
                local p = Split(f[i], ";")
                if p[1] and p[1] ~= "" and #list < 5 then list[#list + 1] = { n = Name(p[1]), c = Copper(p[2], 9999), v = Copper(p[3]), e = Copper(p[4]) } end
            end
            if #list > 0 then
                local up = list[tonumber(f[3]) or 0]
                c.m, c.next = list, up and up.n
            end
        elseif cmd == "E" then c.over = true ns.MissionRefresh() end
    end
end

-- a roll pops up: whose turn is it? Only says so, the rolling is yours.
local function OnRoll(c, roll)
    local link = GetLootRollItemLink and ns.Known(GetLootRollItemLink(roll))
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id or not c.next then return end
    WhenLoaded(id, function()
        if Cur() ~= c or not Counts(id) then return end
        local name = Info(id)
        if IsMe(c.next) then
            ns.P(("|cff66ff66your turn|r for %s: roll on it."):format(link))
            if ns.MissionSplash then ns.MissionSplash("YOUR TURN", "Roll on " .. name, COLOR) end
        else ns.P(("%s is |cffffd200%s's|r turn: pass, unless you need it to wear."):format(link, c.next)) end
    end)
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
    if e == "CHAT_MSG_ADDON" then
        if a1 == PREFIX then ns.Guard("Missions", OnMessage, a2, a4) end
        return
    end
    local c = Cur()
    if not c or c.over then return end
    if e == "CHAT_MSG_LOOT" then ns.Guard("Missions", OnLoot, c, a1)
    elseif e == "START_LOOT_ROLL" then ns.Guard("Missions", OnRoll, c, a1)
    elseif e == "GROUP_ROSTER_UPDATE" and c.host then
        C_Timer.After(3, function()
            if Cur() ~= c or c.over then return end
            for _, n in ipairs(Roster()) do Member(c, n) end
            Announce(c)
            dirty = true
        end)
    end
end)
for _, e in ipairs({ "CHAT_MSG_ADDON", "CHAT_MSG_LOOT", "START_LOOT_ROLL", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
do
    local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if reg then pcall(reg, PREFIX) end
end

local w, lastS, lastV = 0, 0, 0
ev:SetScript("OnUpdate", function(_, dt)
    w = w + dt
    if w < 1 then return end
    w = 0
    local c = Cur()
    if not c or c.over then return end
    local now = GetTime()
    if c.host then
        if now - lastS > 60 or now < lastS then lastS = now ns.Guard("Missions", Announce, c) end
        if now - lastT > (dirty and 4 or 20) or now < lastT then ns.Guard("Missions", Tally, c) end
    elseif now - lastV > 15 or now < lastV then
        lastV = now
        Send("V", c.id, math.floor(Made(c)))
    end
end)
