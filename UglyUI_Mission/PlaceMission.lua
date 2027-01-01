-- UglyUI - Missions: going somewhere new (the zones and dungeons WoW Forever added; the list is UglyUI/Places.lua).
-- A new zone: door to door (flights you own, boats, tram, passes, hearthstone), picks up a quest that leads there when
-- it's right next to you, then shows you who to talk to. Done once you hold a few of its quests, and you're back on the
-- mission you had. A new dungeon: collects its quests around the world first, cheapest trip first, then walks you to the door.

local ns = UglyUI
if not ns then return end
local B = ns.MissionBrain
local N, K, F = B.N, B.KINDS, B.Flights
if not (ns.PLACES and F) then return end

local ENOUGH, CLOSE = 3, 700     -- quests to hold before the zone counts as started; a lead-in quest this close is worth the stop
local FAR = 1500                 -- a dungeon quest more than 25 minutes away isn't: it's listed, but not on the route
local function Level() return N(UnitLevel("player")) or 1 end

local function Target(q) return { zone = q[6], x = q[7], y = q[8], name = q[6], radius = 25 } end
local function QuestStop(s, q, me)
    s.key, s.icon = "pq" .. (q[1] or q[2]), "Interface\\GossipFrame\\AvailableQuestIcon"
    s.here, s.hereSub = "TALK TO " .. q[5], "for \"" .. q[2] .. "\""
    return F.Lead(s, Target(q), me, "FOR \"" .. q[2] .. "\"")
end

local MARK = { done = true, log = true }
local function ZoneStep(p, c, me)
    local side = ns.PlaceSide()
    local stop = p.stop[side]
    local t = { zone = stop[2], x = stop[3], y = stop[4], name = p.name, radius = 70 }
    local s = { main = true, key = "place" .. p.key, todo = {}, icon = p.icon, tag = "new zone" }
    local d = B.Dist(B.Spot(t.zone, t.x, t.y), me)
    if d and d <= 90 and not c.there then
        c.there, c.thereT = p.key, time()
        ns.PlaceBeen(p)
    end
    if c.there == p.key then
        s.key, s.noTravel, s.here, s.hereSub = "placein" .. p.key, true, "TALK TO EVERYONE WITH A !", stop[1] .. ", " .. p.name
        for i, l in ipairs(p.arrive[side]) do s.todo[i] = { l } end
        s.hint = ("Pick up %d quests and we're off."):format(math.max(1, ENOUGH - (c.n or 0)))
        return s
    end
    -- a quest that leads there, practically next to you
    local list = ns.PlaceQuests(p)
    for _, x in ipairs(list) do
        local q = x.q
        if x.st == "ready" and q[7] and not B.Skipped(c, "pq" .. (q[1] or q[2])) then
            local qd = B.Dist(B.Spot(q[6], q[7], q[8]), me)
            if qd and qd < CLOSE then
                s.main = nil
                s.todo = { { "Then on to " .. p.name } }
                s.hint = "It leads to " .. p.name .. ", so take it along."
                return QuestStop(s, q, me)
            end
        end
    end
    for _, x in ipairs(list) do if x.st == "log" and #s.todo < 2 then s.todo[#s.todo + 1] = { x.q[2] .. " (hand it in there)", true } end end
    s.here, s.hereSub = "FIND " .. stop[1], p.name
    F.Lead(s, t, me, "LEVEL " .. p.range .. ", NEW IN WOW FOREVER")
    if s.secs then s.todo[#s.todo + 1] = { ("About %s to get there"):format(B.Hours(s.secs / 3600)) } end
    if not s.hint then
        local z = GetRealZoneText and GetRealZoneText() or ""
        s.hint = z:gsub("^The ", "") == p.zone and ("Your base in there is %s."):format(stop[1]) or p.care or ns.PlaceHow(p)
    end
    if Level() < p.lo - 1 then s.warn = ("It's made for level %s: careful in there."):format(p.range) end
    return s
end

local function DungeonStep(p, c, me)
    local s = { key = "place" .. p.key, todo = {}, icon = p.icon, tag = "new dungeon" }
    local ok, inside = pcall(IsInInstance)
    if ok and inside then ns.PlaceBeen(p) c.there = p.key end
    local best, bs, left = nil, nil, 0
    local list = ns.PlaceQuests(p)
    local cheap = {}
    for i, x in ipairs(list) do
        local q = x.q
        if x.st == "ready" and q[7] then
            local _, secs = F.Path(Target(q), me)
            cheap[i] = secs or FAR - 1
            if cheap[i] <= FAR and not B.Skipped(c, "pq" .. (q[1] or q[2])) then
                left = left + 1
                local w = cheap[i] - (c.wantQ == q[2] and 1e6 or 0) - (c.lastQ == q[2] and 90 or 0)   -- no flip-flopping
                if not bs or w < bs then best, bs = x, w end
            end
        end
    end
    local pick = {}
    for i, x in ipairs(list) do
        local q = x.q
        if #s.todo < 5 and (x.st ~= "low") then
            local note = x.miss and " (" .. x.miss .. ")" or cheap[i] and cheap[i] > FAR and " (too far out of the way)" or MARK[x.st] and "" or " - " .. q[5]
            s.todo[#s.todo + 1] = { q[2] .. note, MARK[x.st] or false }
            pick[#s.todo] = x.st == "ready" and q[7] and q[2] or nil
        end
    end
    s.click = function(i) if pick[i] then c.wantQ = pick[i] end end
    if best then
        c.lastQ = best.q[2]
        s.hint = left > 1 and ("%d quests to collect. Click one to get it next."):format(left) or "The last one, then to the door."
        return QuestStop(s, best.q, me)
    end
    s.main = true
    local e = p.door
    s.here, s.hereSub = "GO INSIDE", e[9] or p.name
    F.Lead(s, { zone = e[2], x = e[3], y = e[4], name = p.name, radius = 40 }, me, "IN " .. e[2])
    if IsInGroup and not IsInGroup() then s.hint = "Find a group on the way: say you're looking in chat, or open the group finder." end
    return s
end

local function Step(c, me)
    local p = ns.PlaceOf(c.place)
    if not p then return end
    return (p.kind == "zone" and ZoneStep or DungeonStep)(p, c, me)
end

-- level and quest missions, out of quests: the new zone for your level, if you've never been there
function B.NewPlaceStep(c, me)
    local set = ns.GetDB and ns.GetDB()
    if not (set and set.places) or set.places.mission == false then return end
    local p = c.there and ns.PlaceOf(c.there)
    if p and time() - (c.thereT or 0) < 420 and (c.n or 0) < ENOUGH then return ZoneStep(p, c, me) end   -- just got there: find the quests
    c.there = nil
    p = ns.PlaceNext("zone")
    if not p or B.Skipped(c, "place" .. p.key) or B.Skipped(c, "placein" .. p.key) then return end
    c.n = 0
    local s = ZoneStep(p, c, me)
    s.main = nil
    s.tag = "out of quests: new zone"
    return s
end

K.place = {
    name = "New places", icon = "Interface\\Icons\\INV_Misc_Map_01", color = { 1, 0.7, 0.2 },
    desc = "WoW Forever added three zones and nine dungeons that are easy to miss. Pick one: it takes you there door to door and gets you its first quests.",
    none = "Nothing new at your level that you haven't seen. /uplaces has the whole list.",
    goals = function()
        local now, been = {}, {}
        for _, p in ipairs(ns.PLACES) do
            local st = ns.PlaceState(p)
            if st == "now" then now[#now + 1] = { (p.name:gsub("^The ", "")), { place = p.key } }
            elseif st == "been" and Level() <= p.hi then been[#been + 1] = { p.name:gsub("^The ", "") .. " (been)", { place = p.key } } end
        end
        for _, o in ipairs(been) do now[#now + 1] = o end
        return now
    end,
    start = function(c)
        local old = B.Char().mission   -- what you were doing: back to it afterwards
        if type(old) == "table" and old.kind ~= "place" then c.prev = old elseif type(old) == "table" then c.prev = old.prev end
    end,
    title = function(c) local p = ns.PlaceOf(c.place) return p and (p.kind == "zone" and "DISCOVER " or "GET READY FOR ") .. p.name or "NEW PLACES" end,
    step = Step,
    progress = function(c)
        local p = ns.PlaceOf(c.place)
        if not p then return { frac = 1, done = true } end
        if p.kind == "zone" then
            local n = c.there and math.min(ENOUGH, c.n or 0) or 0
            return { frac = c.there and 0.6 + 0.4 * n / ENOUGH or 0.1, left = c.there and "You're there" or "On the way", right = "Level " .. p.range,
                text = c.there and ("%d of %d quests"):format(n, ENOUGH) or "", done = c.there ~= nil and (c.n or 0) >= ENOUGH }
        end
        local have, all = 0, 0
        for _, x in ipairs(ns.PlaceQuests(p)) do if not x.q.lead then all = all + 1 if MARK[x.st] then have = have + 1 end end end
        return { frac = c.there and 1 or all > 0 and 0.9 * have / all or 0.1, left = "Level " .. p.range, right = "Inside",
            text = all > 0 and ("%d of %d quests"):format(have, all) or "", done = c.there ~= nil }
    end,
    finished = function(c) local p = ns.PlaceOf(c.place) return p and (p.kind == "zone" and "WELCOME TO " .. p.name .. "!" or "READY FOR " .. p.name .. "!") or "DONE!" end,
    after = function(c)   -- straight on: the mission you had, or leveling in the new zone; for a dungeon, the run itself
        local p, prev = ns.PlaceOf(c.place), c.prev
        if not p then return end
        if p.kind == "dungeon" then ns.MissionStart("dungeon", { dungeon = p.dungeon }) return true end
        if type(prev) == "table" and K[prev.kind] and prev.kind ~= "place" and prev.kind ~= "flights" then
            for _, k in ipairs({ "zone", "base", "quest", "questDone", "spotQ", "at", "camp", "pick", "there" }) do prev[k] = nil end
            B.Char().mission = prev
        elseif Level() < 60 then ns.MissionStart("level", { goal = Level() + 1 })
        else ns.MissionStart("quest", {}) end
        ns.MissionRefresh()
        return true
    end,
}
table.insert(B.ORDER, 1, "place")
