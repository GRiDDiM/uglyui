-- UglyUI - Missions, the thinking part: works out the ONE thing to do right now for the mission you picked,
-- where that is, and how far along you are. Mission.lua draws it (overlay, map trails, the "what next?" window).
-- A step is { key, go, goSub, here, hereSub, todo = { { text, done } }, hint, spot, radius, loop, noTravel }:
-- go/goSub while you're on your way, here/hereSub once you're there.

local ns = UglyUI
if not ns then return end
local B = {}
ns.MissionBrain = B

local CAMPS, MATS, GOLDSPOT, REPAIR, ZLEVELS = ns.MISSION_CAMPS or {}, ns.MISSION_MATS or {}, ns.MISSION_GOLD or {},
    ns.MISSION_REPAIR or {}, ns.MISSION_ZONE_LEVELS or {}
B.MATS = MATS

-- some of the game's numbers are off limits to addons: treat those as unknown
local function N(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if canaccessvalue and not canaccessvalue(v) then return nil end
    return tonumber(v)
end
B.N = N
local function Level() return N(UnitLevel("player")) or 1 end
local function XPNow() return N(UnitXP("player")) or 0, math.max(1, N(UnitXPMax("player")) or 1) end
local function Side() return UnitFactionGroup("player") == "Horde" and "H" or "A" end
local function Big(n)
    n = math.floor((n or 0) + 0.5)
    if n >= 10000 then return (("%.1fk"):format(n / 1000):gsub("%.0k", "k")) end
    return tostring(n)
end
local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many or one .. "s") end
function B.Money(c)
    c = math.max(0, math.floor((c or 0) + 0.5))
    local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
    if g >= 100 then return g .. "g" end
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or g .. "g" end
    if s > 0 then return s .. "s" end
    return c .. "c"
end
local Money = B.Money
function B.Hours(h)
    local m = math.floor(h * 60 + 0.5)
    if m < 1 then return "a minute" end
    if m < 60 then return m .. " min" end
    if m >= 6000 then return "100+ hours" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end
local Hours = B.Hours

function B.Char()
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    return UglyUICharDB
end

---------------------------------------------------------------------------
-- Where things are. World yards (north, west) so any two spots on a continent can be compared
---------------------------------------------------------------------------
local function XY(pos)
    if not pos then return end
    local x, y
    if not pcall(function() x, y = pos.x, pos.y end) or type(x) ~= "number" then
        local ok, a, b = pcall(function() return pos:GetXY() end)
        if ok then x, y = a, b end
    end
    return N(x), N(y)
end
function B.World(map, x, y)
    if not (map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok and w) then return end
    local a, b = XY(w)
    if a and b then return N(cont), a, b end
end
-- you: map, x, y, continent, north, west (nil in cities and dungeons where the game won't say)
function B.Me()
    local map = C_Map and C_Map.GetBestMapForUnit and N(C_Map.GetBestMapForUnit("player"))
    if not map then return end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    local x, y
    if ok then x, y = XY(pos) end
    if not (x and y) or (x == 0 and y == 0) then return map end
    return map, x, y, B.World(map, x, y)
end
-- fills in a spot's map and world position once: { zone, x, y } in percent, or { map, mx, my }
function B.Locate(s)
    if not s then return end
    if s.wx then return s.cont, s.wx, s.wy end
    if not s.map then
        s.map = ns.ZoneMapID and ns.ZoneMapID(s.zone)
        if not s.map or not s.x then return end
        s.mx, s.my = s.x / 100, s.y / 100
    end
    s.cont, s.wx, s.wy = B.World(s.map, s.mx, s.my)
    return s.cont, s.wx, s.wy
end
local function Spot(zone, x, y) return { zone = zone, x = x, y = y } end
-- yards from you to a spot; nil = can't tell; 2nd result true = another continent
function B.Dist(s, me)
    local c, x, y = B.Locate(s)
    if not (c and me and me.cont) then return nil end
    if c ~= me.cont then return nil, true end
    return math.sqrt((x - me.wx) ^ 2 + (y - me.wy) ^ 2)
end
-- how much a trip costs a spot's score: close by = 1, across the continent less, another continent least
local function Near(s, me)
    local d, far = B.Dist(s, me)
    if far then return 0.3 end
    return d and 1 / (1 + d / 3500) or 0.6
end
local function ZoneHere() return GetRealZoneText and GetRealZoneText() or "" end
local function MapName(m) local i = m and C_Map.GetMapInfo and C_Map.GetMapInfo(m) return i and i.name end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
local CT = C_Container
local function Slots(b) return N(((CT and CT.GetContainerNumSlots) or GetContainerNumSlots)(b)) or 0 end
function B.FreeSlots()
    local free, total = 0, 0
    for b = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local f, family = ((CT and CT.GetContainerNumFreeSlots) or GetContainerNumFreeSlots)(b)
        if (N(family) or 0) == 0 then free, total = free + (N(f) or 0), total + Slots(b) end
    end
    return free, total
end
-- what the loot you're carrying would bring: auction price (after the cut) or vendor, whichever is more
function B.BagValue()
    if not (CT and CT.GetContainerItemInfo) then return 0 end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local sum = 0
    for b = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for s = 1, Slots(b) do
            local i = CT.GetContainerItemInfo(b, s)
            if i and i.itemID and not i.isBound then
                local n = N(i.stackCount) or 1
                local vend = info and N((select(11, info(i.itemID)))) or 0
                local ah, age
                if ns.AHPrice then ah, age = ns.AHPrice(i.itemID) end
                if not (ah and age and age < 14 * 86400) or (N(i.quality) or 0) == 0 then ah = 0 end
                sum = sum + n * math.max(vend, ah * 0.95)
            end
        end
    end
    return sum
end
local function Have(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and N(f(id)) or 0
end
B.Have = Have
local function Durability()
    local low
    for slot = 1, 18 do
        local a, b = GetInventoryItemDurability(slot)
        a, b = N(a), N(b)
        if a and b and b > 0 then low = math.min(low or 1, a / b) end
    end
    return low or 1
end
B.Durability = Durability
function B.Professions()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then return out end
    local function Add(...)
        for i = 1, select("#", ...) do
            local idx = select(i, ...)
            if idx then
                local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                if ok and name then out[name] = N(rank) or 0 end
            end
        end
    end
    Add(GetProfessions())
    return out
end

---------------------------------------------------------------------------
-- Pieces the missions share
---------------------------------------------------------------------------
local function Pick(list, score)   -- the best-scoring entry (nil / 0 scores don't count)
    local best, bs
    for i, e in ipairs(list) do
        local s = score(e, i)
        if s and s > 0 and (not bs or s > bs) then best, bs = e, s end
    end
    return best
end
local function Skipped(c, key) return c.skip and c.skip[key] end

-- nearest vendor who repairs (a mailbox next door is worth a bit of a walk)
local function RepairSpot(me)
    local side = Side()
    local e = Pick(REPAIR, function(r)
        if not r[5]:find(side, 1, true) then return end
        r.spot = r.spot or Spot(r[1], r[2], r[3])
        local d, far = B.Dist(r.spot, me)
        if far then return 0.001 end
        return 1000 / (100 + (d or 5000) * (r[6] and 1 or 1.35))
    end)
    return e
end

local function SellStep(me, why)
    local r = RepairSpot(me)
    local s = { key = "sell", icon = "Interface\\Icons\\INV_Misc_Bag_10", radius = 40, here = "SELL AND REPAIR", hereSub = why,
        todo = { { "Sell the junk" }, { "Repair" }, { "Mail or auction the good stuff" } } }
    if r then
        s.spot, s.go, s.goSub = r.spot, "GO TO " .. r[1], "TO SELL AND REPAIR AT " .. r[4]
        s.hint = "Or hearth, if it's ready."
    else s.go, s.noTravel = "GO TO TOWN", true end
    return s
end

local Kill = function(mob, lvl) return ns.XPKill and ns.XPKill(mob, lvl) or math.max(0, lvl * 5 + 45 - math.max(0, lvl - mob) * 20) end

local function GrindStep(c, me, forGold)
    local lvl, side = Level(), Side()
    local camp = c.camp and CAMPS[c.camp]
    if camp and (Skipped(c, "camp" .. c.camp) or camp[2] < lvl - 3) then camp = nil end
    if not camp then
        local best, bi
        for i, e in ipairs(CAMPS) do
            if e[1] <= lvl + 1 and e[2] >= lvl - 3 and (not e[8] or e[8] == side) and not Skipped(c, "camp" .. i) then
                e.spot = e.spot or Spot(e[3], e[4], e[5])
                local s = Kill((e[1] + e[2]) / 2, lvl) * (0.5 + 0.5 * math.min(e[6], 30) / 30) * Near(e.spot, me)
                if e[2] > lvl + 1 then s = s * 0.8 end
                if not best or s > best then best, bi = s, i end
            end
        end
        c.camp, camp = bi, bi and CAMPS[bi]
    end
    if not camp then return end
    camp.spot = camp.spot or Spot(camp[3], camp[4], camp[5])
    local xp = Kill((camp[1] + camp[2]) / 2, lvl)
    local cur, max = XPNow()
    local rest = N(GetXPExhaustion and GetXPExhaustion()) or 0
    local kills = math.ceil(math.max(0, max - cur - math.min(rest, (max - cur) / 2)) / math.max(1, xp))
    local s = { key = "camp" .. c.camp, spot = camp.spot, radius = 110, go = "GO TO " .. camp[3], goSub = "FOR " .. camp[7],
        here = "KILL " .. camp[7], hereSub = ("level %d-%d, about %d XP each"):format(camp[1], camp[2], xp), todo = {},
        hint = "Crowded or already cleared? Skip picks another spot." }
    if not forGold then
        s.todo[1] = { ("About %d kills to level %d"):format(kills, lvl + 1) }
        if rest > 0 then s.todo[2] = { ("Rested: double XP for %d%% of a level"):format(math.floor(rest / max * 100 + 0.5)) } end
    end
    return s
end

local function Objectives(id)
    local out, left = {}, nil
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
        if o.text and o.text ~= "" then
            out[#out + 1] = { o.text, o.finished and true or false }
            if not o.finished then left = left or o.text end
        end
    end
    return out, left
end

local function QuestStep(c, me)
    if not (ns.XPSteps and ns.XPBestZone) then return nil, "Missions need the XP & focus and Quest tracker modules for quests: switch them on in /ugly > Modules." end
    local function List(zone)
        local out = {}
        for _, x in ipairs(zone and ns.XPSteps(zone) or {}) do if not Skipped(c, "q" .. x.q.id) then out[#out + 1] = x end end
        return out
    end
    local zone = ns.FocusZone and ns.FocusZone() or c.zone
    local list = List(zone)
    if #list == 0 then
        local I = ns.QuestZoneInfo and ns.QuestZoneInfo() or {}
        zone = nil
        local best
        for _, z in ipairs(I.zones or {}) do
            if z.n > 0 and not z.isOther and not z.isGroup and z.score > 0 and (not best or z.score > best.score) and #List(z.name) > 0 then best = z end
        end
        if not best then return end
        zone = best.name
        list = List(zone)
    end
    c.zone = zone
    -- stay on the quest you're on until it's finished (or handed in), then take the next one
    local cur
    for _, x in ipairs(list) do
        if x.q.id == c.quest and (x.q.done and true or false) == (c.questDone or false) then cur = x end
    end
    cur = cur or list[1]
    local q = cur.q
    c.quest, c.questDone = q.id, q.done and true or false
    local s = { key = "q" .. q.id, quest = q.id, zone = zone, radius = q.done and 35 or 90, count = #list }
    if not c.spotQ or c.spotQ.id ~= q.id or c.spotQ.done ~= c.questDone or (GetTime() - c.spotQ.t) > 10 then
        local m, x, y
        if ns.QuestSpot then m, x, y = ns.QuestSpot(q.id) end
        c.spotQ = { id = q.id, done = c.questDone, t = GetTime(), s = m and { map = m, mx = x, my = y } or nil }
    end
    s.spot = c.spotQ.s
    local where = s.spot and MapName(s.spot.map) or zone
    s.go = "GO TO " .. where
    if q.done then
        s.goSub, s.here, s.hereSub = "TO HAND IN " .. q.title, "HAND IN YOUR QUEST", q.title
        s.todo = { { ("+%s XP"):format(Big(q.xp)) } }
        s.icon = "Interface\\GossipFrame\\ActiveQuestIcon"
    else
        local todo, first = Objectives(q.id)
        s.goSub, s.here, s.hereSub = "FOR " .. q.title, first and first:gsub("^%s+", "") or "DO THE QUEST", q.title
        s.todo = todo
        s.icon = "Interface\\GossipFrame\\AvailableQuestIcon"
        if q.tag == 1 then s.hint = "This one's a group quest: find a friend, or Skip it." end
    end
    s.next = list[1] == cur and list[2] or list[1]
    if s.next and s.next ~= cur then s.hint = s.hint or ("After this: " .. s.next.q.title) end
    if not s.spot then s.noTravel, s.hint = true, "The game doesn't say where this one is: read the quest text." end
    return s
end

---------------------------------------------------------------------------
-- The missions. step(c, me) -> the step (nil = nothing left to do); progress(c) -> { frac, extra, left, right, text, done }
---------------------------------------------------------------------------
local K = {}
B.KINDS = K
B.ORDER = { "quest", "level", "grind", "gold", "mats", "dungeon", "town" }

K.quest = {
    name = "Questing", icon = "Interface\\Icons\\INV_Misc_Book_08", color = { 1, 0.82, 0.2 },
    desc = "One quest after another: where to go, what to do there, then the next one. It finishes a zone before moving on.",
    goals = function()
        return { { "Until I'm out of quests", {} }, { "5 quests", { goal = 5 } }, { "10 quests", { goal = 10 } }, { "20 quests", { goal = 20 } } }
    end,
    title = function(c) return c.goal and ("DO " .. c.goal .. " QUESTS") or "QUEST AFTER QUEST" end,
    step = QuestStep,
    progress = function(c)
        local did = c.did or 0
        local left = 0
        for _, z in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).zones or {}) do if z.name == c.zone then left = z.n end end
        if c.goal then return { frac = did / c.goal, left = did, right = c.goal, text = Plural(did, "quest") .. " done", done = did >= c.goal } end
        return { frac = did / math.max(1, did + left), left = Plural(did, "quest") .. " done", right = left .. " left", text = c.zone or "" }
    end,
    finished = function(c) return c.goal and (c.goal .. " QUESTS DONE!") or "OUT OF QUESTS!" end,
}

local function XPLeft(goal)
    local lvl = Level()
    local cur, max = XPNow()
    local left, m = max - cur, max
    for _ = lvl + 1, goal - 1 do m = m * 1.045 left = left + m end   -- each level takes a bit more than the last
    return math.max(0, left)
end
local function LevelProgress(c)
    local lvl = Level()
    local cur, max = XPNow()
    local at, from = lvl + cur / max, c.from or Level()
    local rate = ns.XPRate and ns.XPRate()
    local text = ("%d%%"):format(math.floor(math.max(0, math.min(1, (at - from) / math.max(0.01, c.goal - from))) * 100))
    if rate then text = text .. (" - about %s at %s XP an hour"):format(Hours(XPLeft(c.goal) / rate), Big(rate))
    else text = text .. " - " .. Big(XPLeft(c.goal)) .. " XP to go" end
    return { frac = (at - from) / math.max(0.01, c.goal - from), left = "Level " .. lvl, right = "Level " .. c.goal, text = text, done = lvl >= c.goal }
end
local function LevelGoals()
    local lvl, out = Level(), {}
    if lvl >= 60 then return out end
    out[1] = { "Level " .. (lvl + 1), { goal = lvl + 1 } }
    for _, g in ipairs({ lvl + 2, math.ceil((lvl + 1) / 5) * 5, math.ceil((lvl + 1) / 10) * 10, 40, 60 }) do
        local dup = g <= lvl or g > 60
        for _, o in ipairs(out) do if o[2].goal == g then dup = true end end
        if not dup then out[#out + 1] = { "Level " .. g, { goal = g } } end
    end
    table.sort(out, function(a, b) return a[2].goal < b[2].goal end)
    return out
end
K.level = {
    name = "Level up", icon = "Interface\\Icons\\Spell_Holy_BlessingOfStrength", color = { 0.75, 0.5, 1 },
    desc = "Pick a level and it holds your hand all the way there: your best quests first, and the best grinding camp when you run out.",
    goals = LevelGoals,
    none = "You're 60! Try gold or materials.",
    start = function(c) local cur, max = XPNow() c.from = Level() + cur / max end,
    title = function(c) return "LEVEL " .. c.goal .. " ASAP" end,
    step = function(c, me)
        local q = QuestStep(c, me)
        if q then
            -- a dungeon you hold several quests for beats a zone: say so
            for _, d in ipairs(ns.XPDungeons and ns.XPDungeons() or {}) do
                if d.when == 1 and d.have >= 3 then q.hint = ("%s: you have %d quests for it. Worth a group!"):format(d.name, d.have) break end
            end
            return q
        end
        return GrindStep(c, me)
    end,
    progress = LevelProgress,
    finished = function(c) return "LEVEL " .. c.goal .. "!" end,
}
K.grind = {
    name = "XP grind", icon = "Interface\\Icons\\Ability_DualWield", color = { 0.35, 0.8, 1 },
    desc = "No quests, no reading: the best camp for your level, and how many kills are left.",
    goals = LevelGoals,
    none = "You're 60! Try gold or materials.",
    start = K.level.start,
    title = function(c) return "GRIND TO LEVEL " .. c.goal end,
    step = function(c, me) return GrindStep(c, me) end,
    progress = LevelProgress,
    finished = K.level.finished,
}

-- gathering loops: "x,y;x,y;..." once turned into spots
local function LoopSpots(l)
    if not l.pts then
        l.pts = {}
        for x, y in l[2]:gmatch("([%d%.]+),([%d%.]+)") do l.pts[#l.pts + 1] = Spot(l[1], tonumber(x), tonumber(y)) end
    end
    return l.pts
end
local function LoopStep(c, me, m, l, verb)
    local pts = LoopSpots(l)
    if #pts == 0 then return end
    local key = m.id .. l[1]
    if c.loop ~= key then c.loop, c.pt = key, nil end
    if not (c.pt and pts[c.pt]) then   -- start at the closest one
        local best
        for i, p in ipairs(pts) do
            local d = B.Dist(p, me)
            if d and (not best or d < best) then best, c.pt = d, i end
        end
        c.pt = c.pt or 1
    end
    local d = B.Dist(pts[c.pt], me)
    if d and d < 45 then c.pt = c.pt % #pts + 1 end
    return { key = "loop" .. key, spot = pts[c.pt], radius = 0, loop = pts, go = "GO TO " .. l[1], goSub = "FOR " .. m.name,
        here = "FOLLOW THE TRAIL", hereSub = ("%s %s - stop %d of %d"):format(verb, m.name, c.pt, #pts), inZone = l[1], todo = {},
        hint = "Grab anything you see on the way: the stops are where it can grow." }
end
local VERB = { Mining = "mine", Herbalism = "pick", Skinning = "skin" }
local FIND = { Mining = "Turn on Find Minerals", Herbalism = "Turn on Find Herbs" }

local function MatStep(c, me)
    local m
    for _, e in ipairs(MATS) do if e.id == c.item then m = e end end
    if not m then return end
    local lvl, side, s = Level(), Side(), nil
    if m.loops then
        local l
        for _, e in ipairs(m.loops) do if c.lzone == e[1] and not Skipped(c, "loop" .. m.id .. e[1]) then l = e end end
        l = l or Pick(m.loops, function(e, i)
            if Skipped(c, "loop" .. m.id .. e[1]) then return end
            local z = ZLEVELS[e[1]]
            local w = ({ 1, 0.8, 0.6 })[i] * Near(LoopSpots(e)[1], me)
            if z and z[1] > lvl + 3 then w = w * 0.02 elseif z and z[2] > lvl + 6 then w = w * 0.6 end
            return w
        end)
        if not l then return end
        c.lzone = l[1]
        s = LoopStep(c, me, m, l, VERB[m.prof])
        local z = ZLEVELS[l[1]]
        if z and z[1] > lvl + 3 then s.hint = ("Careful: mobs here are mostly level %d-%d."):format(z[1], z[2]) end
    else
        local e = c.spotI and m.spots[c.spotI]
        if e and Skipped(c, "mat" .. m.id .. "_" .. c.spotI) then e = nil end
        if not e then
            c.spotI = nil
            for pass = 1, 2 do   -- first camps you can handle, then whatever is lowest
                local bs
                for i, x in ipairs(m.spots) do
                    if (not x[9] or x[9] == side) and not Skipped(c, "mat" .. m.id .. "_" .. i) and (pass == 2 or x[1] <= lvl + 1) then
                        x.spot = x.spot or Spot(x[3], x[4], x[5])
                        local w = pass == 2 and 1 / x[1] or (0.4 + math.min(x[6], 30) / 30) * math.max(8, x[8]) * Near(x.spot, me)
                        if not bs or w > bs then bs, c.spotI = w, i end
                    end
                end
                if c.spotI then break end
            end
            e = c.spotI and m.spots[c.spotI]
        end
        if not e then return end
        e.spot = e.spot or Spot(e[3], e[4], e[5])
        s = { key = "mat" .. m.id .. "_" .. c.spotI, spot = e.spot, radius = 110, go = "GO TO " .. e[3], goSub = "FOR " .. m.name,
            here = (m.prof and "KILL AND SKIN " or "KILL ") .. e[7], hereSub = ("level %d-%d, for %s"):format(e[1], e[2], m.name), todo = {} }
        if e[8] > 0 then s.todo[1] = { ("Drops from about 1 in %d"):format(math.max(1, math.floor(100 / e[8] + 0.5))) } end
        if e[1] > lvl + 1 then s.hint = "Careful: these are above your level." end
    end
    if m.prof then
        local r = B.Professions()[m.prof]
        if not r then s.warn = "You need " .. m.prof .. " for this."
        elseif m.skill and r < m.skill then s.warn = ("Needs %s %d (you have %d)."):format(m.prof, m.skill, r) end
        if FIND[m.prof] then table.insert(s.todo, 1, { FIND[m.prof] }) end
    end
    local left = math.max(0, c.goal - Have(m.id))
    s.todo[#s.todo + 1] = { left .. " more to go" }
    if ns.AHPrice then
        local p, age = ns.AHPrice(m.id)
        if p and age and age < 7 * 86400 then s.todo[#s.todo + 1] = { ("Or buy the rest: about %s"):format(Money(p * left)) } end
    end
    return s
end

-- gold: cash + what's in your bags + what you put up for auction while on the mission
local function Earned(c)
    local cash = (N(GetMoney and GetMoney()) or 0) - (c.cash0 or 0)
    local bags = math.max(0, (c.bags or c.bags0 or 0) - (c.bags0 or 0)) + (c.auc or 0)
    return cash, bags
end
B.Earned = Earned
local function GoldStep(c, me)
    local list = ns.GoldFarmList and ns.GoldFarmList() or {}
    local function SpotOf(e)
        if e.prof then
            for _, it in ipairs(e.items or {}) do
                for _, m in ipairs(MATS) do
                    if m.id == it[1] then for _, l in ipairs(m.loops or {}) do if l[1] == e.zone then return nil, m, l end end end
                end
            end
        end
        if e.x then return Spot(e.zone, e.x, e.y) end
        local g = GOLDSPOT[e.zone .. "|" .. e.what .. "|" .. e.lo]
        if g then return Spot(e.zone, g[1], g[2]), nil, nil, g[3] end
    end
    local pick
    for _, x in ipairs(list) do
        x.key = "gold" .. x.e.zone .. x.e.what .. x.e.lo
        if x.st == "ok" and x.key == c.farm and not Skipped(c, x.key) then pick = x end
    end
    pick = pick or Pick(list, function(x)
        if x.st ~= "ok" or Skipped(c, x.key) then return end
        local s, m, l = SpotOf(x.e)
        s = s or l and LoopSpots(l)[1]
        if not s then return end
        return math.sqrt((x.e.g and x.e.g[1] * x.e.g[2]) or 0.5) * Near(s, me)
    end)
    if not pick then return GrindStep(c, me, true) end
    c.farm = pick.key
    local e = pick.e
    local spot, m, l, who = SpotOf(e)
    local keep = {}
    for _, it in ipairs(e.items or {}) do keep[#keep + 1] = it[2] end
    local s
    if l then s = LoopStep(c, me, m, l, VERB[e.prof] or "gather") s.key = pick.key
        s.todo[#s.todo + 1] = FIND[e.prof] and { FIND[e.prof] } or nil
    else
        local name = who or e.what
        s = { key = pick.key, spot = spot, radius = 120, go = "GO TO " .. e.zone, goSub = "FOR " .. name, here = "KILL " .. name,
            hereSub = ("level %d-%d"):format(e.lo, e.hi), todo = {}, hint = e.tip }
    end
    if #keep > 0 then s.todo[#s.todo + 1] = { "Keep: " .. table.concat(keep, ", ") } end
    if e.g then s.todo[#s.todo + 1] = { ("Guides say %s-%sg an hour"):format(e.g[1], e.g[2]) } end
    return s
end

local function InInstance()
    local ok, inside, kind = pcall(IsInInstance)
    return ok and inside and (kind == "party" or kind == "raid" or kind == nil)
end
local function DungeonStep(c, me)
    local d
    for _, x in ipairs(ns.XPDungeons and ns.XPDungeons() or {}) do if x.name == c.dungeon then d = x end end
    local e
    for _, x in ipairs(ns.DUNGEON_ENTRANCES or {}) do if x[1] == (d and d.d.at or c.dungeon) then e = e or x end end
    if not (d or e) then return end
    local todo = {}
    for _, z in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).zones or {}) do
        if z.name:gsub("^The ", "") == c.dungeon:gsub("^The ", "") then
            for _, q in ipairs(ns.QuestZoneInfo().quests or {}) do if q.zone == z then todo[#todo + 1] = { q.title, q.done } end end
        end
    end
    if InInstance() then
        c.inP = c.inP or c.played or 0   -- when you went in
        return { key = "in", noTravel = true, here = "CLEAR " .. c.dungeon, hereSub = #todo > 0 and "finish these before you leave" or "have fun in there", todo = todo }
    end
    local grouped = IsInGroup and IsInGroup()
    local s = { key = grouped and "door" or "group", spot = e and Spot(e[2], e[3], e[4]), radius = 40, todo = todo,
        go = "GO TO " .. (e and e[2] or c.dungeon), goSub = "FOR " .. c.dungeon, here = "GO INSIDE", hereSub = e and e[9] or c.dungeon }
    if c.inP then s.key, s.here, s.goSub = "back", "GO BACK IN", "BACK TO " .. c.dungeon
    elseif not grouped then s.hint = "Find a group on the way: say you're looking in chat, or open the group finder." end
    if #todo == 0 and d then s.todo[1] = { ("It has %d quests: grab them first"):format(d.v[3]) } end
    return s
end

local TOWN = { { "repair", "Repair your gear" }, { "sell", "Sell the junk" }, { "mail", "Check the mailbox" }, { "train", "See your trainer" }, { "ah", "Post at the auction house" } }

K.gold = {
    name = "Make gold", icon = "Interface\\Icons\\INV_Misc_Coin_01", color = { 1, 0.75, 0.1 },
    desc = "Sends you to the best gold spot you can handle and fills the bar with cash, plus what your loot is worth. Bags full? It walks you to a vendor.",
    goals = function()
        local out = {}
        for _, g in ipairs({ 1, 5, 10, 25, 50, 100, 250 }) do out[#out + 1] = { "Earn " .. g .. "g", { goal = g * 10000 } } end
        return out
    end,
    start = function(c) c.cash0, c.bags0, c.auc = N(GetMoney()) or 0, B.BagValue(), 0 c.bags = c.bags0 end,
    title = function(c) return "EARN " .. Money(c.goal) end,
    bags = true,
    step = GoldStep,
    progress = function(c)
        local cash, bags = Earned(c)
        local total = cash + bags
        local text = ("%s cash + %s in loot"):format(Money(cash), Money(bags))
        if (c.played or 0) > 600 and total > 0 then
            local rate = total / c.played * 3600
            text = text .. (" - %s an hour, about %s left"):format(Money(rate), Hours(math.max(0, c.goal - total) / rate))
        end
        return { frac = math.max(0, cash) / c.goal, extra = bags / c.goal, left = Money(total), right = Money(c.goal), text = text, done = total >= c.goal }
    end,
    finished = function(c) return Money(c.goal):upper() .. " EARNED!" end,
}
K.mats = {
    name = "Gather materials", icon = "Interface\\Icons\\INV_Ore_Copper_01", color = { 0.4, 1, 0.5 },
    desc = "Pick a crafting material and how many. Ore and herbs get a loop to follow; cloth, leather and the rest get the best camp for your level.",
    title = function(c) return ("GET %d %s"):format(c.goal, c.name or "") end,
    bags = true,
    step = MatStep,
    progress = function(c)
        local have = Have(c.item)
        local text = ("%d of %d"):format(have, c.goal)
        local got = have - (c.have0 or 0)
        if got > 0 and (c.played or 0) > 300 then
            local rate = got / c.played * 3600
            text = text .. (" - about %s left"):format(Hours(math.max(0, c.goal - have) / rate))
        end
        return { frac = have / c.goal, left = have, right = c.goal, text = text, done = have >= c.goal }
    end,
    start = function(c) c.have0 = Have(c.item) end,
    finished = function(c) return ("%d %s!"):format(c.goal, c.name or "") end,
}
K.dungeon = {
    name = "Dungeon run", icon = "Interface\\Icons\\INV_Misc_Key_10", color = { 1, 0.45, 0.35 },
    desc = "Gets you to the door with your quests in hand, then keeps the list of what to finish before you leave.",
    goals = function()
        local out = {}
        for _, d in ipairs(ns.XPDungeons and ns.XPDungeons() or {}) do
            if d.when == 1 or (d.when == 2 and #out < 6) then
                out[#out + 1] = { d.name .. (d.have > 0 and (" (" .. Plural(d.have, "quest") .. ")") or ""), { dungeon = d.name } }
            end
        end
        return out
    end,
    none = "Needs the XP & focus module: /ugly > Modules.",
    title = function(c) return c.dungeon end,
    step = DungeonStep,
    progress = function(c)
        local n, done = 0, 0
        for _, t in ipairs(c.lastTodo or {}) do if t[2] ~= nil then n = n + 1 if t[2] then done = done + 1 end end end
        local inside = InInstance()
        return { frac = inside and (n > 0 and 0.4 + 0.6 * done / n or 0.5) or 0.1, left = inside and "Inside" or "On the way",
            right = "Done", text = n > 0 and ("%d of %d quests ready"):format(done, n) or "", done = c.inP and (c.played or 0) - c.inP > 480   -- popping out for a minute isn't "done"
                and not inside and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) }
    end,
    finished = function(c) return c.dungeon .. " DONE!" end,
}
K.town = {
    name = "Town run", icon = "Interface\\Icons\\INV_Misc_Bag_10", color = { 0.95, 0.6, 0.3 },
    desc = "Repair, sell, mail, trainer, auctions: ticks each one off, so you leave town with nothing forgotten.",
    goals = function() return { { "Let's go", {} } } end,
    title = function() return "TOWN RUN" end,
    start = function(c)
        c.ticks = {}
        if Durability() > 0.95 then c.ticks.repair = true end
        if HasNewMail and not ns.Truthy(HasNewMail()) then c.ticks.mail = true end
        if Level() % 2 == 1 then c.ticks.train = true end   -- new ranks come at even levels
    end,
    step = function(c, me)
        local s = SellStep(me, "tick them off, then get back out there")
        s.key, s.todo, s.here = "town", {}, "GET YOUR TOWN STUFF DONE"
        for i, t in ipairs(TOWN) do s.todo[i] = { t[2], c.ticks[t[1]] or false } end
        s.click = function(i) if TOWN[i] then c.ticks[TOWN[i][1]] = not c.ticks[TOWN[i][1]] end end
        s.hint = "Not needed? Click a line to tick it off."
        return s
    end,
    progress = function(c)
        local n = 0
        for _, t in ipairs(TOWN) do if c.ticks[t[1]] then n = n + 1 end end
        return { frac = n / #TOWN, left = n, right = #TOWN, text = n .. " of " .. #TOWN .. " done", done = n >= #TOWN }
    end,
    finished = function() return "TOWN RUN DONE!" end,
}

---------------------------------------------------------------------------
-- What to do right now: the mission's step, unless something more urgent comes first; then how to get there
---------------------------------------------------------------------------
local WALK = 900   -- closer than this, just walk

local function Travel(s, me, c)
    if not s.spot then s.noTravel = true end
    if s.noTravel then s.arrived = true return s end
    local d, far = B.Dist(s.spot, me)
    s.dist = d
    if far then
        s.go = "CROSS TO " .. (s.spot.cont == 0 and "THE EASTERN KINGDOMS" or s.spot.cont == 1 and "KALIMDOR" or "ANOTHER CONTINENT")
        s.goSub, s.hint, s.lost = s.goSub or "", "Take a boat or zeppelin (or your hearthstone, if it's set over there). Then this points the way.", true
        return s
    end
    local zone = s.inZone or s.spot.zone or MapName(s.spot.map)
    if not d then   -- the game won't say where you are (a city): the zone name is all we have
        s.lost = true
        return s
    end
    if s.inZone then s.arrived = ZoneHere() == s.inZone
    else
        local r = s.radius or 80
        s.arrived = d <= ((c.at == s.key) and r * 1.7 or r)   -- a bit of slack, so it doesn't flicker at the edge
        c.at = s.arrived and s.key or nil
        if not s.arrived and zone and zone == ZoneHere() then   -- right zone already: say what, not where
            s.go, s.goSub = (s.goSub or s.go):gsub("^FOR ", "GO TO THE "):gsub("^TO ", "GO "), zone
            s.go = s.go:gsub("^BACK TO", "GO BACK TO")
            if s.go:find("^GO TO THE [Tt]he ") then s.go = s.go:gsub("^GO TO THE [Tt]he ", "GO TO THE ") end
            if s.quest then
                if c.questDone then s.go = "GO HAND IN " .. s.hereSub else s.go, s.goSub = "GO DO " .. s.hereSub, s.here end
            end
        end
    end
    -- far away and you know flight paths at both ends that save most of the walk: fly
    if not s.arrived and d > WALK and ns.FlightNear and not (UnitOnTaxi and ns.Truthy(UnitOnTaxi("player"))) then
        local a = ns.FlightNear(me.map, me.x, me.y)
        local b = ns.FlightNear(s.spot.map, s.spot.mx, s.spot.my)
        if a and b and a.name ~= b.name then
            local sa, sb = { map = me.map, mx = a.x, my = a.y }, { map = s.spot.map, mx = b.x, my = b.y }
            local da = B.Dist(sa, me)
            local cb, bx, by = B.Locate(sb)
            local db = cb == s.spot.cont and math.sqrt((bx - s.spot.wx) ^ 2 + (by - s.spot.wy) ^ 2)
            if da and db and da + db < d * 0.65 then
                s.via, s.viaTo = sa, sb
                s.dest, s.destSub = s.go, s.goSub
                local short = b.name:gsub(",.*$", "")
                s.go, s.goSub = "FLY TO " .. short, (s.goSub or "")
                s.hint = ("Flight master: %s. Then %d yards on foot."):format((a.name:gsub(",.*$", "")), math.floor(db / 10 + 0.5) * 10)
                s.dist = da
            end
        end
    end
    return s
end

local BAGSTOP = 1
function B.Now(c, opts)
    local kind = K[c.kind]
    local map, x, y, cont, wx, wy = B.Me()
    local me = { map = map, x = x, y = y, cont = cont, wx = wx, wy = wy }
    local s
    if UnitIsGhost and ns.Truthy(UnitIsGhost("player")) then
        s = { key = "corpse", go = "RUN BACK TO YOUR BODY", goSub = "then we carry on", here = "GET BACK UP", radius = 35, urgent = true }
        if C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and map then
            local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
            local cx, cy = XY(ok and pos or nil)
            if cx and (cx > 0 or cy > 0) then s.spot = { map = map, mx = cx, my = cy } end
        end
        if not s.spot then s.here = s.go end
        return Travel(s, me, c), me
    end
    local free = B.FreeSlots()
    if opts and opts.bagStop and c.kind ~= "town" and c.kind ~= "dungeon" then
        if free <= BAGSTOP then c.full = true elseif free >= 6 then c.full = nil end
        if c.full and not InInstance() then
            s = SellStep(me, "make some room, then we carry on")
            s.go, s.warn, s.urgent = s.go, "Your bags are full.", true
            return Travel(s, me, c), me
        end
    else c.full = nil end
    local err
    s, err = kind.step(c, me)
    if not s then return nil, me, err end
    c.lastTodo = s.todo
    if UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then
        s.go, s.goSub, s.taxi = "ENJOY THE FLIGHT", "next: " .. (s.go or ""):lower():gsub("^%l", string.upper), true
    end
    if not s.warn then
        if Durability() < 0.2 then s.warn = "Your gear is about to break: repair soon."
        elseif free <= 3 and c.kind ~= "town" then s.warn = ("Only %d bag slots left."):format(free) end
    end
    return Travel(s, me, c), me
end
