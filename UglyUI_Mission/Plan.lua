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
    for b = 0, (NUM_BAG_SLOTS or 4) do   -- not the reagent bag: most loot does not fit in it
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
    for b = 0, ns.LastBag() do
        for s = 1, Slots(b) do
            local i = CT.GetContainerItemInfo(b, s)
            if i and i.itemID and not i.isBound and not (ns.IsTool and ns.IsTool(i.itemID)) then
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
-- Every repair vendor you open is remembered (mission.repairs, all your characters), so places missing from the list
-- above fix themselves. One seen in person beats the list's spot for the same name.
local function Repairs() local d = ns.GetDB and ns.GetDB() return d and d.mission and d.mission.repairs or {} end
function B.SawRepairs(name, map, x, y)
    local d = ns.GetDB and ns.GetDB()
    if not (d and d.mission and type(name) == "string" and map and x and y) or name:find("Repair Bot", 1, true) then return end
    d.mission.repairs = type(d.mission.repairs) == "table" and d.mission.repairs or {}
    local key, side = name .. "@" .. map, Side()
    local old = d.mission.repairs[key]
    d.mission.repairs[key] = { n = name, m = map, x = x, y = y, s = old and old.s:find(side, 1, true) and old.s or (old and old.s or "") .. side }
end
local function RepairSpot(me)
    local side = Side()
    local list, seen = {}, {}
    for _, r in pairs(Repairs()) do
        if r.s:find(side, 1, true) then
            seen[r.n] = true
            list[#list + 1] = { MapName(r.m) or "town", 0, 0, r.n, r.s, spot = { map = r.m, mx = r.x, my = r.y } }
        end
    end
    for _, r in ipairs(REPAIR) do if not seen[r[4]] then list[#list + 1] = r end end
    local e = Pick(list, function(r)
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

-- the zone to work in. A zone is your hub (c.base) once you're actually in it with a few quests; then it stays until
-- it's cleared out, unless you spend time somewhere that has more quests, or pick up a bunch somewhere new.
-- A zone you haven't reached yet isn't sacred: more quests where you are, or a better pile elsewhere, wins right away.
-- Your own /ufocus always wins.
local HUB, DWELL = 3, 90
local function PickZone(c, List)
    if ns.FocusZone and ns.FocusZone() then return ns.FocusZone() end
    local cur, here = c.zone, ZoneHere()
    if UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then c.hereZ = nil return cur end   -- just flying over
    local by = {}
    for _, z in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).zones or {}) do
        if z.n > 0 and not z.isOther and not z.isGroup then by[z.name] = z end
    end
    local now = GetTime()
    if c.hereZ ~= here or not c.hereT or now < c.hereT then c.hereZ, c.hereT = here, now end
    local m = cur and #List(cur) or 0
    if here == cur then return cur end
    local settled = c.base == cur and m > 0
    local n = by[here] and #List(here) or 0
    if n > 0 then
        local got = c.got and c.got.z == here and now - c.got.t < 1200 and now >= c.got.t and c.got.n or 0
        if n >= HUB and got >= HUB then return here end
        if n > m and (not settled or now - c.hereT >= DWELL) then return here end
    end
    if cur and not settled then   -- still on the way there: is there a better pile by now?
        local best, bn = by[cur], m
        for name, z in pairs(by) do
            local k = #List(name)
            if k > bn and (not best or z.score > best.score) then best, bn = z, k end
        end
        return best and best.name or cur
    end
    return cur
end

-- Where a quest wants you: map, x, y, guess?  The game's own spot if it has one right now. If not: the spot it gave
-- before, a hand-in you've used or Uggo knows, or the camp where the mobs in its objectives live.
-- HANDIN = hand-ins where the game's spot isn't where you end up: { map, x, y, tip }
local HANDIN = {
    [94618] = { 2548, 0.537, 0.664, "Feed the Lost Horse, by the river bend north of the Grange. Not there? Someone's escorting it: it's back in 1 to 5 minutes." },
}
local function WhereIs(q)
    local done = q.done and true or false
    local fix = (done or (q.nObj or 0) == 0) and HANDIN[q.id]
    if fix then return fix[1], fix[2], fix[3] end
    local ch = B.Char()
    ch.spots = ch.spots or {}
    local old = ch.spots[q.id]
    local m, x, y
    if ns.QuestSpot then m, x, y = ns.QuestSpot(q.id) end
    if m and x and y then
        if not old or old.d ~= done or old.m ~= m or math.abs(old.x - x) > 0.01 or math.abs(old.y - y) > 0.01 then
            local n = 0
            for _ in pairs(ch.spots) do n = n + 1 end
            if n > 80 then ch.spots = {} end
            ch.spots[q.id] = { m = m, x = x, y = y, d = done }
        end
        return m, x, y
    end
    if old and old.d == done then return old.m, old.x, old.y end
    local note = ns.UGGO_QUESTS and ns.UGGO_QUESTS[q.id]
    if done or (q.nObj or 0) == 0 then
        local set = ns.GetDB and ns.GetDB()
        local e = set and set.quests and set.quests.enders_db and set.quests.enders_db[q.id]
        if e and e.m and e.x and e.y then return e.m, e.x, e.y, true end
        e = note and note.e
        local em = e and e[3] and e[4] and ns.ZoneMapID and ns.ZoneMapID(e[2])
        if em then return em, e[3] / 100, e[4] / 100, true end
    else
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, q.id)
        for _, o in ipairs(ok and type(list) == "table" and list or {}) do
            local t = not o.finished and ns.Known(o.text)
            local mob = type(t) == "string" and (t:match("^%s*%d+/%d+%s+(.-)%s+slain") or t:match("^%s*(.-)%s+slain"))
            if mob and #mob > 3 then
                for _, e in ipairs(CAMPS) do
                    if e[7]:find(mob, 1, true) and (not q.zone or q.zone.name == e[3]) then
                        local cm = ns.ZoneMapID and ns.ZoneMapID(e[3])
                        if cm then return cm, e[4] / 100, e[5] / 100, true end
                    end
                end
            end
        end
    end
end

-- how far a quest is, in yards (by road when it is in another zone), and where. Looked up fresh every 10 seconds.
local qSpots = {}
local function QuestAt(q)
    local e, now = qSpots[q.id], GetTime()
    local done = q.done and true or false
    if not e or e.done ~= done or now < e.t or now - e.t > (e.s and 10 or 1) then   -- a new quest's spot can come in a moment late
        local m, x, y = WhereIs(q)
        e = { done = done, t = now, s = m and { map = m, mx = x, my = y } or nil }
        if e.s then e.c, e.x, e.y = B.Locate(e.s) end
        qSpots[q.id] = e
    end
    return e
end
local function QuestYards(q, me)
    local e = QuestAt(q)
    if e.c and me.cont and e.c == me.cont and me.wx then
        local d = math.sqrt((e.x - me.wx) ^ 2 + (e.y - me.wy) ^ 2)
        -- in another zone: what counts is the way around the mountains
        if d > 400 and e.s and B.Flights and B.Flights.RoadYards then
            if not e.roadT or GetTime() - e.roadT > 5 or GetTime() < e.roadT then e.road, e.roadT = B.Flights.RoadYards(e.s, me), GetTime() end
            if e.road and e.road > d then return e.road end
        end
        return d
    end
end
-- Hand in now, or do the next quest first? Compare the trips: handing in on the way costs (you -> hand-in -> quest)
-- minus (you -> quest). Worth it when the hand-in is closer than the quest, or the detour is under 300 yards for each
-- quest you can hand in there. Never pulls you off a spot you're already working.
local WORK, DETOUR, HUBSIZE = 120, 300, 200
local function HandInFirst(list, nxt, me)
    local dn = nxt and QuestYards(nxt.q, me)
    if dn and dn <= WORK then return end
    local best, bs
    for _, x in ipairs(list) do
        if x.q.done then
            local d, a = QuestYards(x.q, me), QuestAt(x.q)
            if d then
                local n = 0
                for _, o in ipairs(list) do
                    local b = o.q.done and QuestAt(o.q)
                    if b and b.c == a.c and (b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 <= HUBSIZE ^ 2 then n = n + 1 end
                end
                local detour = -1   -- the next quest is on another continent or nobody knows where: hand in first
                if dn then
                    local t = QuestAt(nxt.q)
                    detour = d + math.sqrt((t.x - a.x) ^ 2 + (t.y - a.y) ^ 2) - dn
                end
                if (not dn or d <= dn or detour <= DETOUR * n) and (not bs or d < bs) then best, bs = x, d best.n = n end
            end
        end
    end
    return best
end

-- Too low to be worth a trip? Quests pay in full until you're 5 levels above them (green ones too), then 20% less per
-- level, so at 7 levels under you it's 60% or less. Not when you're right next to it, or it leads somewhere important.
local LOW, NEARBY = 7, 250
local function TooLow(q)
    local set = ns.GetDB and ns.GetDB()
    if set and set.mission and set.mission.lowSkip == false then return false end
    return not q.done and (q.level or 0) > 0 and Level() - q.level >= LOW and not (ns.QuestImportant and ns.QuestImportant(q.id))
end

local function QuestStep(c, me)
    if not (ns.XPSteps and ns.XPBestZone) then return nil, "Missions need the XP & focus and Quest tracker modules for quests: switch them on in /ugly > Modules." end
    local left   -- the too-low ones the last List left out
    local function List(zone)
        local out = {}
        left = {}
        local lvl, near = Level(), false
        local drop = c.kind == "level" and not (ns.FocusZone and ns.FocusZone())
        for _, x in ipairs(zone and ns.XPSteps(zone) or {}) do
            local tooHard = not x.q.done and ((x.q.level or lvl) >= lvl + 5 or x.q.tag == 81 or x.q.tag == 62)   -- red, dungeon, raid: not now
            if not tooHard and not Skipped(c, "q" .. x.q.id) and (x.q.done or not B.QuestFailed(x.q.id)) then
                x.low = TooLow(x.q) and c.lowOn ~= x.q.id and (QuestYards(x.q, me) or math.huge) > NEARBY
            else tooHard = true end
            if x.low and drop and not tooHard then left[#left + 1] = x.q end
            if not tooHard and not (x.low and drop) then
                out[#out + 1] = x
                if x.d < math.huge then near = true end
            end
        end
        -- ones that send you to another part of the world wait until the rest is done and handed in
        if near then
            local first, last = {}, {}
            for _, x in ipairs(out) do local t = (x.d == math.huge and not x.q.done) and last or first t[#t + 1] = x end
            for _, x in ipairs(last) do first[#first + 1] = x end
            out = first
        end
        return out
    end
    -- a quest you clicked yourself goes first, wherever it is; once it's finished (or gone) it's back to the plan
    local picked
    if c.pick then
        for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).quests or {}) do
            if q.id == c.pick and (q.done and true or false) == c.pickDone and not Skipped(c, "q" .. q.id) then picked = { q = q, d = math.huge } end
        end
        if not picked then c.pick = nil end
    end
    local zone = PickZone(c, List)
    local list = List(zone)
    if picked and #list == 0 then list = { picked } zone = zone or picked.q.zone and picked.q.zone.name end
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
    if #list >= HUB and c.base ~= zone and ZoneHere() == zone then
        c.base, c.hub = zone, nil
        ns.P(("|cffffd200%s|r is your quest hub now: %d quests. Clearing it out before moving on."):format(zone, #list))
    end
    -- stay on the quest you're on until it's finished (or handed in), then take the next one
    local cur
    for _, x in ipairs(list) do
        if x.q.id == c.quest and (x.q.done and true or false) == (c.questDone or false) then cur = x end
    end
    if cur and cur.low then for _, x in ipairs(list) do if not x.low then cur = nil break end end end   -- better things to do
    -- closest first, measured the same way for all of them; ones without a known spot keep their place at the end
    if me.cont then
        local pos = {}
        for i, x in ipairs(list) do pos[x] = i x.y = QuestYards(x.q, me) end
        table.sort(list, function(a, b)
            local da, dd = a.q.done and 1 or 0, b.q.done and 1 or 0
            local fa, fb = a.y and 0 or 1, b.y and 0 or 1
            if (a.low and 1 or 0) ~= (b.low and 1 or 0) then return not a.low end
            if fa ~= fb then return fa < fb end
            if da ~= dd then return da < dd end
            if a.y and b.y and a.y ~= b.y then return a.y < b.y end
            return pos[a] < pos[b]
        end)
    end
    -- just picked up new ones: start over from what's closest, unless you're right on top of the current one. Keeps
    -- looking for a bit, because the game says where a new quest is a moment after you accept it.
    if c.repick then
        local ago = type(c.repick) == "number" and GetTime() - c.repick or 99
        if cur and (cur.y or math.huge) > NEARBY then cur = nil end
        if ago < 0 or ago > 12 then c.repick = nil end
    end
    -- still on the way, and another one is less than half as far by now: take that one first (not halfway through one)
    local n = list[1]
    if cur and not cur.q.done and cur.y and n ~= cur and n.y and not n.q.done and not n.low
        and cur.y > ((cur.q.frac or 0) > 0 and 600 or NEARBY) and n.y < cur.y / 2 and cur.y - n.y > 200 then cur = n end
    if not picked and not (cur and cur.q.done) then
        local handin = HandInFirst(list, cur or (not list[1].q.done and list[1]) or nil, me)
        if handin then cur = handin c.handId, c.handN = cur.q.id, cur.n end
    end
    cur = picked or cur or list[1]
    local q = cur.q
    c.quest, c.questDone = q.id, q.done and true or false
    c.lowOn = TooLow(q) and q.id or nil   -- once you're on one, walking around it doesn't drop it
    if c.kind == "level" then             -- say it once per quest
        local names = {}
        c.lowTold = c.lowTold or {}
        List(zone)
        for _, lq in ipairs(left) do
            if lq.id ~= q.id and not c.lowTold[lq.id] then c.lowTold[lq.id] = true names[#names + 1] = lq.title end
        end
        if #names > 0 then
            ns.P(("leaving out %d quest%s that pay%s too little XP at your level: %s. Click one in the tracker to do it anyway."):format(#names,
                #names == 1 and "" or "s", #names == 1 and "s" or "", table.concat(names, ", ")))
        end
    end
    local s = { key = "q" .. q.id, quest = q.id, title = q.title, zone = zone, radius = q.done and 35 or 90, count = #list,
        tag = picked and "your pick" or #list > 1 and (c.base == zone and "clearing %s, %d left" or "%s, %d left"):format(zone, #list) or nil }
    if not c.spotQ or c.spotQ.id ~= q.id or c.spotQ.done ~= c.questDone or (GetTime() - c.spotQ.t) > 10 then
        local m, x, y, guess = WhereIs(q)
        c.spotQ = { id = q.id, done = c.questDone, t = GetTime() - (m and 0 or 8), guess = guess, s = m and { map = m, mx = x, my = y } or nil }
    end
    s.spot = c.spotQ.s
    local where = s.spot and MapName(s.spot.map) or zone
    s.go = "GO TO " .. where
    if q.done then
        s.goSub, s.here, s.hereSub = "TO HAND IN " .. q.title, "HAND IN YOUR QUEST", q.title
        s.todo = { { ("+%s XP"):format(Big(q.xp)) } }
        if c.handId == q.id and #list > (c.handN or 1) then
            s.hint = (c.handN or 1) > 1 and ("%d to hand in there. Quicker than coming back for them."):format(c.handN) or "Quicker than coming back for it."
        end
        s.icon = "Interface\\GossipFrame\\ActiveQuestIcon"
    else
        local todo, first = Objectives(q.id)
        s.goSub, s.here, s.hereSub = "FOR " .. q.title, first and first:gsub("^%s+", "") or "DO THE QUEST", q.title
        s.todo = todo
        s.icon = "Interface\\GossipFrame\\AvailableQuestIcon"
        if B.EscortOf(q.id) then s.hint = "Escort quest. If nobody's there, abandon it and take it again." end
        if q.tag == 1 then s.hint = "This one's a group quest: find a friend, or Skip it." end
    end
    s.next = list[1] == cur and list[2] or list[1]
    if s.next and s.next ~= cur then s.hint = s.hint or ("After this: " .. s.next.q.title) end
    if s.spot and c.spotQ.guess then s.hint = "The game doesn't mark this one. It should be around here." end
    if (q.done or (q.nObj or 0) == 0) and HANDIN[q.id] then s.hint = HANDIN[q.id][4] end
    if not s.spot then
        local note = ns.UGGO_QUESTS and ns.UGGO_QUESTS[q.id]
        local e = note and (q.done or (q.nObj or 0) == 0) and note.e
        if e and e[1] and e[2] then s.here, s.hereSub = "GO FIND " .. e[1], e[2] .. ", for " .. q.title end
        s.noTravel = true
        s.hint = note and note.h and (note.h:match("^(.-%.)%s") or note.h) or "The game doesn't say where this one is: read the quest text."
    end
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
    step = function(c, me)
        local s, err = QuestStep(c, me)
        if s or err then return s, err end
        if ns.QuestZoneInfo and ns.QuestZoneInfo().quests and B.NewPlaceStep then return B.NewPlaceStep(c, me) end
    end,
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
        local p = B.NewPlaceStep and B.NewPlaceStep(c, me)   -- out of quests: is there a new zone for your level?
        if p then return p end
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
B.Spot, B.Skipped = Spot, Skipped
-- What a spot is really worth to you, in gold an hour. Guides' rates are for strong players, so mobs above you and the
-- tough ones count for less. Once you've farmed a spot for 10 minutes your own rate takes over (char.goldRate[key] =
-- { copper an hour, minutes, level }), and one you skipped while standing there (char.goldNo[key] = level) counts for
-- a third until you're 2 levels up.
local party = false   -- picking for a group farm: tough mobs are fine, a spot only one of you can gather at isn't
local function FarmWorth(x)
    local e, lvl, ch = x.e, Level(), B.Char()
    local w = math.sqrt((e.g and e.g[1] * e.g[2]) or 0.5)
    if party then return e.prof and w * 0.4 or w end
    if e.hi > lvl then w = w * 0.85 ^ (e.hi - lvl) end
    if e.hard and lvl < e.hi + 2 then w = w * 0.4 end
    local mine = ch.goldRate and ch.goldRate[x.key]
    if mine and lvl - mine[3] <= 4 then
        local k = math.min(0.9, mine[2] / 30)
        w = w * (1 - k) + mine[1] / 10000 * k
    end
    local no = ch.goldNo and ch.goldNo[x.key]
    if no and lvl < no + 2 then w = w * 0.33 end
    return w
end
function B.GoldSkipped(key)   -- skipped while you were there: too hard, too crowded, not worth it
    local ch = B.Char()
    ch.goldNo = ch.goldNo or {}
    ch.goldNo[key] = Level()
end
-- time the spot you're at: cash + loot since you got there
local function Clock(c, key, spot, me)
    if c.kind ~= "gold" then return end
    local cash, bags = Earned(c)
    local run = c.run
    if not run or run.key ~= key then
        local d, far = B.Dist(spot, me)
        if d and not far and d < 150 then c.run = { key = key, p = c.played or 0, v = cash + bags } end
        return
    end
    local sum = cash + bags
    if run.last and sum < run.last - 50000 then c.run = nil return end   -- you bought something big: start over
    run.last = sum
    local mins, made = ((c.played or 0) - run.p) / 60, sum - run.v
    if mins < 10 or made <= 0 then return end
    local rate = made / mins * 60
    local ch = B.Char()
    ch.goldRate = ch.goldRate or {}
    ch.goldRate[key] = { math.floor(rate), math.floor(mins), Level() }
    return rate, mins
end
local function GoldStep(c, me)
    party = c.kind == "farm"
    local set = ns.GetDB and ns.GetDB()
    local noProf = set and set.gold and set.gold.skipProf   -- "no profession spots" on the Gold farming page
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
        if x.st == "ok" and x.key == c.farm and not Skipped(c, x.key) and not (noProf and x.e.prof) then pick = x end
    end
    local function Score(x)
        if x.st ~= "ok" or Skipped(c, x.key) or (noProf and x.e.prof) then return end
        local s, m, l = SpotOf(x.e)
        if l and party then return end
        s = s or l and LoopSpots(l)[1]
        if not s then return end
        return FarmWorth(x) * Near(s, me)
    end
    pick = pick or Pick(list, Score)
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
        s = { key = pick.key, spot = spot, radius = 120, go = "GO TO " .. e.zone, goSub = "FOR " .. name, here = (e.skin and "KILL AND SKIN " or "KILL ") .. name,
            hereSub = ("level %d-%d"):format(e.lo, e.hi), todo = {}, hint = e.tip }
    end
    if #keep > 0 then s.todo[#s.todo + 1] = { "Keep: " .. table.concat(keep, ", ") } end
    local rate, mins = Clock(c, pick.key, s.spot, me)
    if rate then
        s.todo[#s.todo + 1] = { ("You make about %s an hour here"):format(Money(rate)) }
        if mins >= 15 then   -- is there something clearly better by now?
            local alt = Pick(list, function(x) return x ~= pick and Score(x) or nil end)
            if alt and FarmWorth(alt) * 10000 > rate * 1.5 then
                s.hint = ("Skip might pay more: %s in %s, about %s an hour."):format(alt.e.what, alt.e.zone, Money(FarmWorth(alt) * 10000))
            end
        end
    elseif e.g then s.todo[#s.todo + 1] = { (e.skin and "About %s-%sg an hour at your prices" or "Guides say %s-%sg an hour"):format(e.g[1], e.g[2]) } end
    return s
end

B.GoldStep = GoldStep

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
-- Escorts: these start the moment you accept the quest, so while one runs nothing else matters (state in Char().escort)
---------------------------------------------------------------------------
local ESCORT = {   -- quest id -> who you walk with
    [155] = "the Defias Traitor", [219] = "Corporal Keeshan", [435] = "Erland", [648] = "OOX-17/TN", [660] = "Kinelory", [665] = "Professor Phizzlethorpe",
    [836] = "OOX-09/HL", [863] = "Wizzlecrank", [898] = "Gilthares Firebough", [938] = "Mist", [945] = "Therylune", [976] = "Feero", [994] = "Volcor",
    [995] = "Volcor", [1144] = "Willix the Importer", [1222] = "Stinky", [1270] = "Stinky", [1393] = "Galen", [1440] = "Dalinda Malem", [2742] = "Rin'ji",
    [2767] = "OOX-22/FE", [2904] = "Kernobee", [4121] = "Grark Lorkrub", [4245] = "A-Me 01", [4261] = "Arei", [4265] = "Raschal", [4491] = "Ringo",
    [4770] = "Pao'ka Swiftmountain", [4904] = "Lakota Windsong", [5203] = "Arko'narin", [5321] = "Kerlonian Evershade", [5821] = "the Gizelton Caravan",
    [5943] = "the Gizelton Caravan", [5944] = "Taelan Fordring", [6132] = "Melizza Brimbuzzle", [6403] = "Reginald Windsor", [6482] = "Ruul",
    [6523] = "Kaya Flathoof", [6544] = "Torek", [6641] = "Muglash",
}
local GUARD = {    -- ... or who you stand and fight for
    [667] = "Shakes O'Breen", [731] = "Prospector Remtravel", [1651] = "Daphne Stilwell", [3382] = "Captain Vanessa Beltis", [3525] = "Belnistrasz",
    [3982] = "Gor'shak", [4901] = "Ranshalla", [4966] = "Kanati Greycloud", [5713] = "Sentinel Aynasha",
}
local escCache = {}
-- who, guard?  Quests that aren't on the lists: "Escort Somebody ..." in the quest text
function B.EscortOf(id)
    if not id then return end
    if ESCORT[id] then return ESCORT[id] end
    if GUARD[id] then return GUARD[id], true end
    if escCache[id] ~= nil then return escCache[id] or nil end
    local text
    pcall(function()
        local i = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) or GetQuestLogIndexByID and GetQuestLogIndexByID(id)
        local _, o = GetQuestLogQuestText(i)
        text = o
    end)
    text = ns.Known(text)
    if type(text) ~= "string" or text == "" then return end   -- not loaded yet: ask again later
    local who = text:match("^Escort ([^,%.!]+)") or text:match("^Safely escort ([^,%.!]+)")
    if who then
        for _, w in ipairs({ " to ", " from ", " out ", " back ", " through ", " past ", " safely", " across ", " until ", " as ", " while ", " on ", " and " }) do
            local at = who:find(w, 1, true)
            if at then who = who:sub(1, at - 1) end
        end
        if #who > 32 then who = "your friend" end
    end
    escCache[id] = who or false
    return who
end
local function QuestFailed(id)
    if C_QuestLog.IsFailed then
        local ok, v = pcall(C_QuestLog.IsFailed, id)
        if ok then return ns.Truthy(v) and true or false end
    end
    if GetQuestLogIndexByID and GetQuestLogTitle then
        local ok, v = pcall(function() return (select(6, GetQuestLogTitle(GetQuestLogIndexByID(id)))) end)
        return ok and N(v) == -1 or false
    end
    return false
end
B.QuestFailed = QuestFailed
local function LogQuest(id)   -- on your quest log?, done?
    local on, done
    if C_QuestLog.IsOnQuest then local ok, v = pcall(C_QuestLog.IsOnQuest, id) on = ok and ns.Truthy(v) and true or false end
    if C_QuestLog.IsComplete then local ok, v = pcall(C_QuestLog.IsComplete, id) done = ok and ns.Truthy(v) and true or false end
    if on == nil or done == nil then
        for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).quests or {}) do
            if q.id == id then if on == nil then on = true end if done == nil then done = q.done and true or false end end
        end
    end
    return on or false, done or false
end
-- you just accepted a quest: is it an escort? Remembers where, in case it has to be done over
function B.EscortStart(id, tries)
    local who, guard = B.EscortOf(id)
    if not who then
        if (tries or 0) < 3 and escCache[id] == nil and C_Timer then   -- the quest text can be a moment late
            C_Timer.After(0.7, function() if LogQuest(id) then B.EscortStart(id, (tries or 0) + 1) end end)
        end
        return
    end
    local ch = B.Char()
    local ok, t = pcall(function() return C_QuestLog.GetTitleForQuestID(id) end)
    local map, x, y = B.Me()
    ch.escort = { id = id, who = who, guard = guard, t = time(), title = ok and ns.Known(t) or nil, m = x and map or nil, x = x, y = y }
    if ch.mission and ch.mission.skip then ch.mission.skip["esc" .. id] = nil end
    if ns.MissionRefresh then ns.MissionRefresh() end
end
local ESC_MAX = 1800
local function EscortStep(c, me)
    local ch = B.Char()
    local e = ch.escort
    if not e then return end
    local age = time() - (e.t or 0)
    local on, done = LogQuest(e.id)
    if done or age < 0 or age > ESC_MAX or Skipped(c, "esc" .. e.id) then ch.escort = nil return end
    local up = e.who:upper()
    if not e.failed and on and QuestFailed(e.id) then e.failed, e.t = true, time() end
    if e.failed then
        if c.kind ~= "quest" and c.kind ~= "level" then ch.escort = nil return end   -- not what you're here for
        return { key = "esc" .. e.id, phase = "|failed", title = e.title, radius = 40,
            spot = e.m and { map = e.m, mx = e.x, my = e.y } or nil,
            go = "GO BACK AND TRY AGAIN", goSub = "THE ESCORT FAILED: " .. up, here = "TAKE THE QUEST AGAIN", hereSub = e.title or ("find " .. e.who),
            todo = { { "Abandon the failed quest", not on }, { "Take it again where you got it", false } },
            hint = "They can take a few minutes to come back. Not worth it? Skip." }
    end
    if not on then
        if age > 6 then ch.escort = nil return end   -- abandoned (right after you accept, the log can be a moment behind)
    elseif age > 6 and UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then ch.escort = nil return end   -- flew off
    local todo = on and Objectives(e.id) or {}
    if #todo == 0 then todo = { { "Get " .. e.who .. (e.guard and " through it alive" or " there alive"), false } } end
    c.quest, c.questDone = e.id, false
    return { key = "esc" .. e.id, quest = e.id, title = e.title, noTravel = true, escort = true,
        here = (e.guard and "PROTECT " or "ESCORT ") .. up,
        hereSub = e.guard and "stay put and fight off whatever comes" or "stay close and keep them alive", todo = todo,
        tag = "escort", icon = "Interface\\Icons\\Ability_Rogue_Sprint", hint = "Nothing else to do until this is over. Lost them? Skip." }
end

---------------------------------------------------------------------------
-- What to do right now: the mission's step, unless something more urgent comes first; then how to get there
---------------------------------------------------------------------------
local WALK = 900   -- closer than this, just walk

local SHORT = 400   -- this close to a spot over the border: just go
-- Somewhere else? Take the road there: the pass between the zones, a flight, a boat. True when it changed the step.
local function Road(s, me, d)
    s.via, s.viaTo, s.road = nil, nil, nil
    local F = B.Flights
    if s.arrived or not (F and F.Road) or UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then return end
    if d and d <= SHORT then return end
    if d and d <= WALK and F.ZoneAt(s.spot) == ZoneHere() then return end
    local r = F.Road(s.spot, me)
    if not r then return end
    s.via, s.viaTo, s.road = r.first.spot, r.to and r.to.spot or nil, r.legs
    s.dest, s.destSub = s.go, s.goSub
    s.dist = B.Dist(s.via, me) or s.dist
    local pass = r.first.pass and ("Head for " .. r.first.name .. ".") or nil
    if r.how == "fly" then
        s.go, s.goSub = "FLY TO " .. r.to.fp, s.goSub or ""
        s.hint = pass and (pass .. " Then the flight master at " .. r.from.fp .. ".") or "Flight master: " .. (r.from and r.from.fp or "the nearest one") .. "."
    elseif r.how then
        s.go, s.goSub = "TAKE THE " .. r.ride .. " TO " .. r.toName, s.goSub or ""
        s.hint = pass or r.from and ("It leaves from " .. r.from.name .. ".") or nil
    else s.hint = pass or s.hint end
    return true
end
local function Travel(s, me, c)
    if not s.spot then s.noTravel = true end
    if s.noTravel then s.arrived = true return s end
    local d, far = B.Dist(s.spot, me)
    s.dist = d
    if s.legs then   -- it already knows how to get there (flight points)
        s.arrived = d ~= nil and s.radius > 0 and d <= ((c.at == s.key) and s.radius * 1.7 or s.radius)
        c.at = s.arrived and s.key or nil
        s.lost = s.lost or not d
        return s
    end
    if (far or not d) and Road(s, me) then
        s.lost = true
        return s
    end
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
    Road(s, me, d)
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
    if not opts or opts.escort ~= false then
        local e = EscortStep(c, me)
        if e then c.lastTodo = e.todo return Travel(e, me, c), me end
    end
    local free = B.FreeSlots()
    if opts and opts.bagStop and c.kind ~= "town" and c.kind ~= "bank" and c.kind ~= "dungeon" then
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
        if s.route then s.arrived = nil end
        s.go, s.goSub, s.taxi = "ENJOY THE FLIGHT", "next: " .. (s.go or ""):lower():gsub("^%l", string.upper), true
        local left, to, sure = nil, nil, nil
        if ns.FlightLeft then left, to, sure = ns.FlightLeft() end
        if left and left > 0 then s.hint = ("Landing at %s in %s%s."):format(to, sure and "" or "about ", ns.FlightTime.Clock(left)) end
    end
    if not s.warn then
        if Durability() < 0.2 then s.warn = "Your gear is about to break: repair soon."
        elseif free <= 3 and c.kind ~= "town" then s.warn = ("Only %d bag slots left."):format(free) end
    end
    return Travel(s, me, c), me
end

---------------------------------------------------------------------------
-- Hunts: a boss that wanders. Starts by itself when you have his quest and you're in his zone; walks you from spot to spot
-- until he's seen (target, mouse or nameplate) or yells. Afterwards you're back on the mission you had.
---------------------------------------------------------------------------
do
    local HUNTS = {
        { key = "greench", npc = 13602, name = "The Abominable Greench", zone = "Alterac Mountains", quests = { 7043, 6983 },
          back = { A = "Wulmort Jinglepocket in Ironforge", H = "Kaymard Copperpinch in Orgrimmar" }, respawn = 600,
          -- x, y, where. The first two are published spawns, the last is the end of his walk; the others fill in the yeti valley
          spots = { { 37.3, 71.1, "outside Growless Cave" }, { 40.8, 67.8, "the yetis north-east of the cave" }, { 43, 64.5, "the top of the yeti valley" },
                    { 34.4, 61, "halfway along his walk" }, { 31.6, 50.8, "the north end of his walk" } } },
    }
    local BY, NPC = {}, {}
    for _, h in ipairs(HUNTS) do BY[h.key] = h NPC[h.npc] = h end
    local NEAR, WAIT = 45, 5   -- yards from a spot, seconds to look around there
    local seen, yell, dead, away, wasIn = {}, {}, {}, {}, {}   -- per hunt: when

    local function InZone(h) return GetRealZoneText and GetRealZoneText() == h.zone or false end
    -- on the quest, treats not in your bags yet
    local function Wanted(h)
        for _, id in ipairs(h.quests) do
            local on, done = LogQuest(id)
            if on then return not done, id, done end
        end
        return false
    end

    -- back to the mission from before (also used when the hunt is stopped)
    function B.Resume(c)
        local prev = c.prev
        if type(prev) ~= "table" or not K[prev.kind] or prev.kind == "hunt" then return end
        for _, k in ipairs({ "zone", "quest", "questDone", "spotQ", "at", "camp", "pick" }) do prev[k] = nil end
        B.Char().mission = prev
        ns.MissionRefresh()
        return true
    end

    K.hunt = {
        name = "Hunt", icon = "Interface\\Icons\\Ability_Hunter_SniperShot", color = { 1, 0.35, 0.3 },
        desc = "Looking for a boss that wanders. Starts by itself.",
        goals = function() return {} end,
        start = function(c)
            local old = B.Char().mission
            if type(old) == "table" and old.kind ~= "hunt" then c.prev = old end
            c.seen, c.lap, c.yell = {}, 1, yell[c.hunt]
        end,
        title = function(c) local h = BY[c.hunt] return h and "HUNTING " .. h.name or "HUNT" end,
        finished = function() return "GOT HIM!" end,
        after = function(c)
            local h = BY[c.hunt]
            if h then ns.P(("bring it to |cffffd200%s|r."):format(h.back[UnitFactionGroup("player") == "Horde" and "H" or "A"])) end
            B.Resume(c)
            return true
        end,
        progress = function(c)
            local h = BY[c.hunt]
            if not h then return { frac = 1, done = true } end
            local n = 0
            for _ in pairs(c.seen) do n = n + 1 end
            local _, _, done = Wanted(h)
            return { frac = n / #h.spots, left = "Lap " .. (c.lap or 1), right = "All spots", text = ("%d of %d spots checked"):format(n, #h.spots), done = done and true or false }
        end,
        step = function(c, me)
            local h = BY[c.hunt]
            local now, up = GetTime(), h.name:upper()
            local todo, best, bd, left = {}, nil, nil, 0
            if seen[h.key] and now - seen[h.key] < 25 then
                return { key = "huntseen", noTravel = true, urgent = true, here = "THERE HE IS!", hereSub = h.name .. ": he's right here", todo = {},
                    hint = "He's an elite. Hit him before somebody else does.", icon = K.hunt.icon }
            end
            -- a yell means he's just come back: every spot counts again
            if yell[h.key] and c.yell ~= yell[h.key] then c.yell = yell[h.key] c.seen, c.skip, c.lap = {}, {}, (c.lap or 1) + 1 end
            for i, sp in ipairs(h.spots) do
                local d = B.Dist(Spot(h.zone, sp[1], sp[2]), me)
                if not c.seen[i] then
                    if Skipped(c, "hunt" .. i) then c.seen[i] = true
                    elseif d and d <= NEAR then
                        if c.lookAt ~= i then c.lookAt, c.lookT = i, now end
                        if now - (c.lookT or now) >= WAIT then c.seen[i] = true end
                    end
                end
                if not c.seen[i] then
                    left = left + 1
                    local w = (d or i * 1000) - (c.goingTo == i and 80 or 0)   -- no flip-flopping between two
                    if not bd or w < bd then best, bd = i, w end
                end
            end
            if not best then   -- been everywhere: start over
                c.seen, c.skip, c.lap, c.lookAt, c.goingTo = {}, {}, (c.lap or 1) + 1, nil, nil
                best, left = 1, #h.spots
                for i, sp in ipairs(h.spots) do   -- not the one you're standing on
                    local d = B.Dist(Spot(h.zone, sp[1], sp[2]), me)
                    if d and d > NEAR and (not bd or d < bd) then best, bd = i, d end
                end
            end
            c.goingTo = best
            local sp = h.spots[best]
            for i, o in ipairs(h.spots) do todo[i] = { ("%s (%.0f, %.0f)"):format(o[3]:gsub("^%l", string.upper), o[1], o[2]), c.seen[i] or false } end
            local s = { key = "hunt" .. best, spot = Spot(h.zone, sp[1], sp[2]), radius = NEAR, icon = K.hunt.icon, todo = todo, title = h.name,
                go = "GO TO " .. h.zone, goSub = "TO CHECK " .. sp[3], here = "LOOK AROUND", hereSub = sp[3],
                tag = ("spot %d of %d%s"):format(#h.spots - left + 1, #h.spots, (c.lap or 1) > 1 and ", lap " .. c.lap or ""),
                hint = "He can be anywhere between these spots. Nameplates on (V) helps: I spot him when his shows up." }
            if yell[h.key] and now - yell[h.key] < 120 then s.hint = "He just yelled: he's up right now!"
            elseif dead[h.key] and now - dead[h.key] < h.respawn then
                s.hint = ("Somebody killed him. Back in about %d min or less."):format(math.ceil((h.respawn - (now - dead[h.key])) / 60))
            end
            return s
        end,
    }

    local function Look()
        local set = ns.GetDB and ns.GetDB()
        set = set and set.mission
        if not set then return end
        local c = B.Char().mission
        for _, h in ipairs(HUNTS) do
            local here = InZone(h)
            if here and not wasIn[h.key] then B.huntOff = nil end   -- a fresh visit: on again
            wasIn[h.key] = here
            local running = type(c) == "table" and c.kind == "hunt" and c.hunt == h.key
            if running then
                if here then away[h.key] = nil
                else
                    away[h.key] = away[h.key] or GetTime()
                    if not (UnitIsGhost and ns.Truthy(UnitIsGhost("player"))) and GetTime() - away[h.key] > 45 or not Wanted(h) and not select(3, Wanted(h)) then
                        away[h.key] = nil
                        B.Char().mission = nil
                        if not B.Resume(c) then ns.MissionRefresh() end
                    end
                end
                if here and not (Wanted(h)) and not select(3, Wanted(h)) then   -- abandoned
                    B.Char().mission = nil
                    if not B.Resume(c) then ns.MissionRefresh() end
                end
            elseif here and set.enabled ~= false and set.hunt ~= false and not B.huntOff and not B.Char().escort and not InInstance()
                and not (UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")))
                and not (type(c) == "table" and (c.kind == "place" or c.kind == "dungeon" or c.kind == "flights")) and Wanted(h) then
                ns.P(("you're after |cffffd200%s|r: taking you past his spots. |cffffd200/ugo stop|r calls it off."):format(h.name))
                ns.MissionStart("hunt", { hunt = h.key })
            end
        end
    end

    local function Check(unit)
        if not (unit and UnitGUID) then return end
        local ok, g = pcall(UnitGUID, unit)
        g = ok and ns.Known(g)
        if type(g) ~= "string" then return end
        local h = NPC[tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")) or 0]
        if not h then return end
        local ok2, d = pcall(UnitIsDead, unit)
        if ok2 and ns.Truthy(d) then
            seen[h.key], yell[h.key] = nil, nil
            dead[h.key] = dead[h.key] or GetTime()
            if GetTime() - dead[h.key] > h.respawn then dead[h.key] = GetTime() end
            return
        end
        local first = not seen[h.key] or GetTime() - seen[h.key] > 25
        seen[h.key], dead[h.key] = GetTime(), nil
        if first and ns.MissionRefresh then ns.MissionRefresh() end
    end
    local ev = CreateFrame("Frame")
    ev:SetScript("OnEvent", function(_, e, a1, a2)
        if e == "NAME_PLATE_UNIT_ADDED" then Check(a1)
        elseif e == "UPDATE_MOUSEOVER_UNIT" then Check("mouseover")
        elseif e == "PLAYER_TARGET_CHANGED" then Check("target")
        elseif e == "CHAT_MSG_MONSTER_YELL" then
            local who = ns.Known(a2)
            for _, h in ipairs(HUNTS) do
                if type(who) == "string" and who == h.name then yell[h.key], dead[h.key] = GetTime(), nil if ns.MissionRefresh then ns.MissionRefresh() end end
            end
        elseif C_Timer then C_Timer.After(e == "PLAYER_ENTERING_WORLD" and 8 or 1.5, Look) end
    end)
    for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED", "CHAT_MSG_MONSTER_YELL",
        "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_CONTROL_GAINED" }) do pcall(ev.RegisterEvent, ev, e) end
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(5, function()
        for _, h in ipairs(HUNTS) do if wasIn[h.key] or InZone(h) then Check("target") Look() return end end
        local c = B.Char().mission
        if type(c) == "table" and c.kind == "hunt" then Look() end
    end) end
    B.HuntLook = Look
end
