-- UglyUI - Missions: collecting flight points.
-- Default = the best route: the order that costs the least travel time overall, which is often but not always the
-- nearest one (going nearest-first leaves stragglers you have to run all the way back for). Your own pick always goes
-- first; points that are practically on the way get grabbed, then it's back to the best route. Everything is worked out
-- from where you stand and what you have right now: walking (through the real passes), the flights you already own,
-- boats / zeppelins / the tram, and your hearthstone. So wander off, die, hearth or grab one early: it just replans.

local ns = UglyUI
if not ns then return end
local B = ns.MissionBrain
local N, K = B.N, B.KINDS
local ZONES, FLIGHTS, PASSES, DOCKS, BOATS = ns.TRAVEL_ZONES, ns.TRAVEL_FLIGHTS, ns.TRAVEL_PASSES, ns.TRAVEL_DOCKS, ns.TRAVEL_BOATS
local F = {}
B.Flights = F

local INF = 1e7
local function Level() return N(UnitLevel("player")) or 1 end
local function Side() return UnitFactionGroup("player") == "Horde" and "H" or "A" end
local function Short(name) return (tostring(name or ""):lower():gsub(",.*$", ""):gsub("^the ", "")) end
local ALIAS = { ["Darnassus"] = "TE", ["The Riverglades"] = "RL", ["Stormwind"] = "SW", ["City of Ironforge"] = "IF", ["Hyjal"] = "HY" }
for k, z in pairs(ZONES) do ALIAS[z[1]] = k end

---------------------------------------------------------------------------
-- The travel network: flight points, passes and docks as dots, with what it takes to get from one to the next
---------------------------------------------------------------------------
local V, byName, byDock, builtFor     -- V[i] = { spot, zones = { key = true }, fp = name, zone = key, c, x, y }
local open = {}                       -- zone pairs without a mapped pass: just walk over
local function Spot(zone, x, y) return { zone = zone, x = x, y = y } end
local function Build()
    local side = Side()
    if V and builtFor == side then return #V > 0 end
    V, byName, byDock, builtFor = {}, {}, {}, side
    local function Add(zone, x, y, zones, t)
        local spot = Spot(ZONES[zone][1], x, y)
        local c, wx, wy = B.Locate(spot)
        if not c and zone == "RL" then
            spot = Spot("The Riverglades", x, y)
            c, wx, wy = B.Locate(spot)
        end
        if not c then return end
        t.spot, t.zones, t.zone, t.c, t.x, t.y = spot, zones, zone, c, wx, wy
        V[#V + 1] = t
        t.i = #V
        return t
    end
    for _, f in ipairs(FLIGHTS) do
        if f[1] == side then
            local part = f[2] == "Feathermoon" and "FI" or f[3]
            local t = Add(f[3], f[4], f[5], { [part] = true }, { fp = f[2], links = f[6], name = f[2] })
            if t then byName[f[2]] = t end
        end
    end
    for _, p in ipairs(PASSES) do
        if p[3] then Add(p[3], p[4], p[5], { [p[1]] = true, [p[2]] = true }, { name = p[6], pass = true })
        else open[p[1] .. p[2]], open[p[2] .. p[1]] = true, true end
    end
    for k, d in pairs(DOCKS) do byDock[k] = Add(d[1], d[2], d[3], { [d[5] or d[1]] = true }, { name = d[4], dock = k }) end
    for _, v in ipairs(V) do
        if v.links then
            v.fly = {}
            for n in v.links:gmatch("[^;]+") do if byName[n] then v.fly[#v.fly + 1] = byName[n] end end
        end
        v.boats = {}
    end
    for _, b in ipairs(BOATS) do
        local a, z = byDock[b[1]], byDock[b[2]]
        if a and z and (b[3] == "" or b[3] == side) then
            a.boats[#a.boats + 1] = { to = z, t = b[5], what = b[4] }
            if b[6] then z.boats[#z.boats + 1] = { to = a, t = b[5], what = b[4] } end
        end
    end
    if #V == 0 then V = nil return false end
    return true
end

local function Speed()   -- yards a second on the road
    local lvl = Level()
    local _, class = UnitClass("player")
    if lvl >= 40 then return 11.2 end
    if (class == "SHAMAN" and lvl >= 20) or (class == "DRUID" and lvl >= 30) then return 9.8 end
    return 7
end
local function Danger(zone)   -- way above your level: longer way around, deaths. Avoid unless it's the only way
    local z = ZONES[zone]
    return 1 + 0.15 * math.min(20, math.max(0, (z and z[2] or 1) - Level() - 2))
end
-- walking from one dot to another: seconds, or nil when they don't share ground
local function Shared(za, zb)
    for z in pairs(za) do if zb[z] then return z, 1.25 end end
    for a in pairs(za) do for b in pairs(zb) do
        if open[a .. b] then return ZONES[a][2] > ZONES[b][2] and a or b, 1.5 end
    end end
end
local function Yards(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local walkFor
local function Walks()   -- who can walk to whom (redone when you level: faster feet, safer zones)
    local key = Level() .. builtFor
    if walkFor == key then return end
    walkFor = key
    local sp = Speed()
    for _, v in ipairs(V) do v.walk = {} end
    for i = 1, #V do
        for j = i + 1, #V do
            local a, b = V[i], V[j]
            if a.c == b.c then
                local z, bend = Shared(a.zones, b.zones)
                if z then
                    local t = Yards(a, b) * bend / sp * Danger(z)
                    a.walk[#a.walk + 1] = { to = b, t = t }
                    b.walk[#b.walk + 1] = { to = a, t = t }
                end
            end
        end
    end
end

-- cheapest way from a starting point to every dot. have(name) = flight points you can use
local function Dijkstra(start, have, extra)
    local dist, prev, how, done, n = {}, {}, {}, {}, #V
    for i = 1, n do dist[i] = INF end
    local function Try(from, d, to, t, kind)
        local nd = d + t
        if nd < dist[to.i] then dist[to.i], prev[to.i], how[to.i] = nd, from, kind end
    end
    if start.i then dist[start.i] = 0
    else for _, e in ipairs(start.edges) do Try(0, 0, e.to, e.t, e.kind) end end
    for _ = 1, n do
        local u, best
        for i = 1, n do if not done[i] and dist[i] < (best or INF) then u, best = i, dist[i] end end
        if not u then break end
        done[u] = true
        local v = V[u]
        for _, e in ipairs(v.walk) do Try(u, best, e.to, e.t, "walk") end
        for _, e in ipairs(v.boats) do Try(u, best, e.to, e.t, e.what) end
        if v.fly and (have[v.fp] or v.fp == extra) then
            for _, w in ipairs(v.fly) do
                if have[w.fp] or w.fp == extra then Try(u, best, w, 20 + Yards(v, w) * 1.15 / 31, "fly") end
            end
        end
    end
    return { d = dist, prev = prev, how = how }
end
local function PathTo(run, to)   -- { { v, kind }, ... } from the start to a dot
    local out, i = {}, to.i
    while i and i ~= 0 and run.how[i] do
        table.insert(out, 1, { V[i], run.how[i] })
        i = run.prev[i]
    end
    return out
end

---------------------------------------------------------------------------
-- What you have
---------------------------------------------------------------------------
local state, stateT = nil, -99
-- { have = { name = true }, no = { name = true }, checked = { [continent] = true }, sig }
function F.State(fresh)
    if state and not fresh and GetTime() - stateT < 2 then return state end
    if not (ns.FlightState and Build()) then return end
    stateT = GetTime()
    local raw, seen = ns.FlightState(V)
    local s = { have = {}, no = {}, checked = {}, n = 0 }
    local count, sig = {}, {}
    for name, v in pairs(byName) do
        local k = raw[Short(name)]
        if k then s.have[name] = true s.n = s.n + 1 sig[#sig + 1] = name
        elseif k == false then s.no[name] = true end
        if k ~= nil then count[v.c] = (count[v.c] or 0) + 1 end
    end
    for _, v in ipairs(V) do if seen[v.c] or (count[v.c] or 0) >= 3 then s.checked[v.c] = true end end
    table.sort(sig)
    s.sig = table.concat(sig, ";")
    state = s
    return s
end
local function Fits(v) return (ZONES[v.zone][2] or 1) <= Level() + 4 end
local function InScope(v, c)
    local s = c.scope or "level"
    if s == "all" then return true end
    if s == "one" then return v.fp == (c.only or c.want) end
    if s == "level" then return Fits(v) end
    return v.c == s   -- a continent
end
function F.Count(c)
    local st = F.State()
    if not st then return 0, 0 end
    local have, all = 0, 0
    for name, v in pairs(byName) do
        if InScope(v, c) then all = all + 1 if st.have[name] then have = have + 1 end end
    end
    return have, all
end

---------------------------------------------------------------------------
-- From where you stand
---------------------------------------------------------------------------
local BIND = { ["trade district"] = "Stormwind", ["gilded rose"] = "Stormwind", ["stormwind city"] = "Stormwind", ["commons"] = "Ironforge", ["stonefire tavern"] = "Ironforge",
    ["valley of strength"] = "Orgrimmar", ["trade quarter"] = "Undercity", ["lower rise"] = "Thunder Bluff", ["feathermoon stronghold"] = "Feathermoon" }
local function Ready(start, dur) start, dur = N(start), N(dur) return start ~= nil and dur ~= nil and (dur < 2 or start == 0) end
local function Hearth()
    local at = GetBindLocation and GetBindLocation()
    if type(at) ~= "string" or (issecretvalue and issecretvalue(at)) then return end
    local v
    for name, x in pairs(byName) do if Short(name) == Short(at) or BIND[Short(at)] == name then v = x end end
    if not v then return end
    -- a Shaman's Astral Recall is a second hearthstone
    local known = (IsPlayerSpell and IsPlayerSpell(556)) or (IsSpellKnown and IsSpellKnown(556))
    if known then
        local ok, a, b = pcall(function()
            if C_Spell and C_Spell.GetSpellCooldown then local i = C_Spell.GetSpellCooldown(556) return i.startTime, i.duration end
            return GetSpellCooldown(556)
        end)
        if ok and Ready(a, b) then return v, "recall" end
    end
    local has = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not (has and (N(has(6948)) or 0) > 0) then return end
    local cd = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not cd then return end
    local ok, a, b = pcall(cd, 6948)
    if ok and Ready(a, b) then return v, "hearth" end
end

local CITY = { SW = "Stormwind", IF = "Ironforge", UC = "Undercity", OG = "Orgrimmar", TB = "Thunder Bluff" }
local function Here(me, foot)   -- the starting point: edges to every dot you can reach on foot (or by hearthstone)
    local key = ALIAS[GetRealZoneText and GetRealZoneText() or ""]
    if not key and me.map and C_Map.GetMapInfo then
        local i = C_Map.GetMapInfo(me.map)
        key = i and ALIAS[i.name]
    end
    local s, sp = { edges = {}, key = key }, Speed()
    if me.cont and me.wx then
        local p = { x = me.wx, y = me.wy }
        s.c, s.x, s.y = me.cont, me.wx, me.wy
        local mine = {}
        if key == "FE" and (me.x or 1) < 0.36 then key = "FI" end   -- on the Feathermoon island
        if key then mine[key] = true end
        for _, v in ipairs(V) do   -- standing in a pass: both sides count
            if v.pass and v.c == me.cont and (not key or v.zones[key]) and Yards(v, p) < 130 then for z in pairs(v.zones) do mine[z] = true end end
        end
        for _, v in ipairs(V) do
            if v.c == me.cont then
                local z, bend = Shared(mine, v.zones)
                if not key then z, bend = v.zone, 1.6 end
                if z and not (v.pass and mine[z] and Yards(v, p) < 130) then
                    s.edges[#s.edges + 1] = { to = v, t = Yards(v, p) * bend / sp * (key and Danger(z) or 1), kind = "walk" }
                end
            end
        end
    elseif key and CITY[key] and byName[CITY[key]] then   -- a city that won't say where you are: start from its flight master
        s.city = byName[CITY[key]]
        s.c = s.city.c
        s.edges[1] = { to = s.city, t = 45, kind = "walk" }
    else return end
    local hv, hk
    if not foot then hv, hk = Hearth() end
    if hv and not (hv.c == s.c and s.x and Yards(hv, s) < 800) then
        s.edges[#s.edges + 1] = { to = hv, t = 260, kind = hk }   -- counted as 4 minutes, so it's only used when it really saves time
    end
    return s
end

---------------------------------------------------------------------------
-- The order
---------------------------------------------------------------------------
local rows, rowsFor = {}, nil
local function Row(v, st)   -- everything from a flight point you've just picked up (you can fly from it right away)
    local r = rows[v.i]
    if not r then r = Dijkstra(v, st.have, v.fp) rows[v.i] = r end
    return r
end
local function Cost(order, from, st)
    local t, last = 0, nil
    for _, v in ipairs(order) do
        t = t + (last and Row(last, st).d[v.i] or from.d[v.i])
        last = v
    end
    return t
end
-- nearest-first as a start (tried with a few different first stops), then keep moving stops to where they cost less
local function Tour(list, from, st, first)
    if #list == 0 then return {}, 0 end
    local function D(a, b) return b and (a and Row(a, st).d[b.i] or from.d[b.i]) or 0 end
    local starts = {}
    if first then starts[1] = first
    else
        for i, v in ipairs(list) do starts[i] = v end
        table.sort(starts, function(a, b) return from.d[a.i] < from.d[b.i] end)
        for i = #starts, 5, -1 do starts[i] = nil end
    end
    local best, bc
    for _, s in ipairs(starts) do
        local order, left = { s }, {}
        for _, v in ipairs(list) do if v ~= s then left[#left + 1] = v end end
        while #left > 0 do
            local bi, bd
            for i, v in ipairs(left) do local d = D(order[#order], v) if not bd or d < bd then bi, bd = i, d end end
            order[#order + 1] = table.remove(left, bi)
        end
        local lo = first and 2 or 1
        for _ = 1, 30 do
            local gain, gi, gl, gj = 0.5, nil, nil, nil
            for len = 1, 3 do
                for i = lo, #order - len + 1 do
                    local a, b, c, d = order[i - 1], order[i], order[i + len - 1], order[i + len]
                    local cut = D(a, b) + (d and D(c, d) or 0) - (d and D(a, d) or 0)
                    if cut > gain then
                        for j = lo - 1, #order do   -- put it after stop j
                            if j < i - 1 or j >= i + len then
                                local p, q = order[j], order[j + 1]
                                local add = D(p, b) + (q and D(c, q) or 0) - (q and D(p, q) or 0)
                                if cut - add > gain then gain, gi, gl, gj = cut - add, i, len, j end
                            end
                        end
                    end
                end
            end
            if not gi then break end
            local seg = {}
            for _ = 1, gl do seg[#seg + 1] = table.remove(order, gi) end
            local at = gj >= gi and gj - gl or gj
            for i, v in ipairs(seg) do table.insert(order, at + i, v) end
        end
        local cost = Cost(order, from, st)
        if not bc or cost < bc then best, bc = order, cost end
    end
    -- practically walking past one (two minutes extra at most)? Take it now, it may open up a flight for later
    local i = first and 2 or 1
    while i < #best do
        local a, b = best[i - 1], best[i]
        for j = i + 1, #best do
            local k = best[j]
            if D(a, k) + D(k, b) <= D(a, b) + 120 then table.remove(best, j) table.insert(best, i, k) break end
        end
        i = i + 1
    end
    return best, Cost(best, from, st)
end

-- the ones you can handle first, the ones way above your level after that (you may well have leveled by then)
local function Route(list, from, st, first)
    local now, later = {}, {}
    for _, v in ipairs(list) do local t = (Fits(v) or v == first) and now or later t[#t + 1] = v end
    local order = Tour(now, from, st, first)
    if #later > 0 then
        for _, v in ipairs((Tour(later, #order > 0 and Row(order[#order], st) or from, st))) do order[#order + 1] = v end
    end
    return order, Cost(order, from, st)
end

local plan = {}
function F.Reset() plan, rows, rowsFor, state, stateT = {}, {}, nil, nil, -99 end
local function Plan(c, me)
    local st = F.State()
    if not st then return nil, "The flight point mission needs the World map module: switch it on in /ugly > Modules." end
    Walks()
    if plan.order and UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) and plan.want == c.want then return plan end   -- no second thoughts mid-flight
    local here = Here(me)
    if not here then return nil, "The game hides where you are in here. Step outside and the route picks up again." end
    if rowsFor ~= st.sig .. walkFor then rows, rowsFor, plan.key = {}, st.sig .. walkFor, nil end
    local from = Dijkstra(here, st.have)
    -- your pick: done or skipped = back to the best route
    if c.want and (not byName[c.want] or st.have[c.want] or (c.skip and c.skip["fp" .. c.want])) then c.want = nil end
    local list, n = {}, 0
    for name, v in pairs(byName) do
        if not st.have[name] and (InScope(v, c) or name == c.want) and not (c.skip and c.skip["fp" .. name]) and from.d[v.i] < INF then list[#list + 1] = v end
    end
    table.sort(list, function(a, b) return a.i < b.i end)
    if #list == 0 then return nil end
    for _ in pairs(c.skip or {}) do n = n + 1 end
    local key = table.concat({ rowsFor, c.want or "", tostring(c.scope), c.only or "", n, #list, here.key or "?" }, "|")
    local moved = plan.x and here.x and math.sqrt((plan.x - here.x) ^ 2 + (plan.y - here.y) ^ 2) or 0
    if plan.key ~= key or moved > 250 or GetTime() - (plan.t or -99) > 30 then
        local first, why
        if c.want then
            first, why = byName[c.want], "pick"
            local direct, bd = from.d[first.i], nil
            for _, v in ipairs(list) do   -- practically on the way? grab it
                if v ~= first then
                    local via = from.d[v.i] + Row(v, st).d[first.i]
                    if via <= direct * 1.08 + 45 and (not bd or from.d[v.i] < bd) then bd, why = from.d[v.i], v end
                end
            end
        elseif here.c and not st.checked[here.c] and not here.city then
            -- never seen your flight list on this continent: any flight master will do, so take the closest
            for _, v in ipairs(list) do if v.c == here.c and (not first or from.d[v.i] < from.d[first.i]) then first = v end end
            why = first and "check"
        end
        local order, cost
        if type(why) == "table" then
            local rest = {}
            for _, v in ipairs(list) do if v ~= why then rest[#rest + 1] = v end end
            order = Route(rest, Row(why, st), st, first)
            table.insert(order, 1, why)
            cost = Cost(order, from, st)
            why = "onway"
        else
            order, cost = Route(list, from, st, first)
            -- don't change your mind over nothing: the stop you're heading for stays unless the new order is clearly better
            local cur = not first and c.fpNext and byName[c.fpNext]
            if cur and cur ~= order[1] then
                local still
                for _, v in ipairs(list) do if v == cur then still = true end end
                if still then
                    local o2, c2 = Route(list, from, st, cur)
                    if (Fits(cur) or not Fits(order[1])) and cost > c2 * 0.93 - 60 then order, cost = o2, c2 end
                end
            end
        end
        plan = { key = key, x = here.x, y = here.y, t = GetTime(), order = order, cost = cost, why = why, want = c.want }
    end
    plan.from, plan.here, plan.st = from, here, st
    return plan
end

---------------------------------------------------------------------------
-- The mission
---------------------------------------------------------------------------
local HOW = { boat = "BOAT", ferry = "FERRY", tram = "TRAM", zeppelin = "ZEPPELIN" }
local function Place(name)   -- "the north pier at Menethil Harbor" -> "Menethil Harbor"
    return (name:gsub("^the ", ""):gsub("^.- at ", ""):gsub("^Deeprun Tram in ", ""):gsub("^zeppelin tower outside ", ""):gsub(" zeppelin tower$", ""):gsub(" docks?$", ""))
end
local function FpIn(v)   -- "Lakeshire, Redridge Mountains", but not "Ironforge, Ironforge"
    local z = ZONES[v.zone][1]
    return z:sub(1, #v.fp) == v.fp and v.fp or v.fp .. ", " .. z
end
local function Legs(path, out)   -- walk and flight legs for the maps
    local last = "me"
    for _, p in ipairs(path) do
        if p[2] == "walk" or p[2] == "fly" then out[#out + 1] = { last, p[1].spot, p[2] == "fly" } end
        last = p[1].spot
    end
    return out
end

local function FlightStep(c, me)
    if GetRealZoneText and GetRealZoneText() == "Deeprun Tram" then
        return { key = "tram", noTravel = true, here = "RIDE THE TRAM", hereSub = c.fpNext and "next: " .. c.fpNext or "to the other city", todo = {} }
    end
    local p, err = Plan(c, me)
    if not p then return nil, err end
    local T = p.order[1]
    c.fpNext = T.fp
    local path = PathTo(p.from, T)
    while path[2] and path[1][2] == "walk" and path[2][2] == "walk" and not path[1][1].pass do table.remove(path, 1) end
    local zone = ZONES[T.zone][1]
    local s = { key = "fp" .. T.fp, todo = {}, legs = {}, here = "TALK TO THE FLIGHT MASTER", hereSub = FpIn(T),
        icon = "Interface\\Icons\\Ability_Mount_Wyvern_01" }
    if Side() == "A" then s.icon = "Interface\\Icons\\Ability_Mount_Gryphon_01" end
    -- the stops: click one to do it next
    for i, v in ipairs(p.order) do s.todo[i] = { (i == 1 and "Now: " or i .. ". ") .. v.fp } end
    s.click = function(i)
        if i == 5 and #p.order > 5 then ns.ShowMissions() return end
        if i > 1 and p.order[i] then c.want = p.order[i].fp end
    end
    if UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then
        s.go, s.goSub, s.spot, s.radius = "GO GET " .. T.fp, "", T.spot, 0
        return s
    end
    -- what comes first on the way: a flight, a boat, your hearthstone, or just walking
    local act, u, dest
    for i, e in ipairs(path) do
        if e[2] ~= "walk" then
            act, u, dest = e[2], path[i - 1] and path[i - 1][1], e[1]
            if act == "fly" then for j = i + 1, #path do if path[j][2] == "fly" then dest = path[j][1] else break end end end
            break
        end
    end
    local first = path[1] and path[1][1] or T
    s.spot, s.radius = first.spot, 0
    if act == "hearth" or act == "recall" then
        if u then act = nil else
            s.noTravel, s.phase, s.spot = true, act, nil
            s.here = act == "recall" and "CAST ASTRAL RECALL" or "USE YOUR HEARTHSTONE"
            s.hereSub = dest == T and ("to %s, and grab its flight point"):format(T.fp) or ("to %s, then on to %s"):format(dest.fp, T.fp)
        end
    elseif act == "fly" then
        s.go, s.goSub, s.phase = "FLY TO " .. dest.fp, dest == T and "" or "THEN GO GET " .. T.fp, "fly" .. dest.fp
        s.here, s.hereSub = "FLY TO " .. dest.fp, "Talk to the flight master" .. (dest == T and "" or ", then go get " .. T.fp)
        s.hint = "Flight master: " .. u.fp .. "."
        if first == u then s.radius = 14 end
    elseif act then
        local what = HOW[act] or act:upper()
        s.go, s.goSub, s.phase = "TAKE THE " .. what .. " TO " .. Place(dest.name), "FOR " .. FpIn(T), "boat" .. dest.name
        s.here, s.hereSub = "TAKE THE " .. what, "to " .. Place(dest.name)
        s.hint = "It leaves from " .. u.name .. "."
        if first == u then s.radius = 45 end
    else
        s.go, s.goSub = "GO GET " .. T.fp, "THE FLIGHT POINT IN " .. zone
        if first == T then s.radius = 25 end
    end
    s.land = dest and dest.spot
    if first.pass and not s.noTravel then s.hint = "Head for " .. first.name .. "." end
    if p.here.city and first == p.here.city and act == "fly" then s.noTravel = true end   -- the city won't tell us where you are
    if p.here.city and not act and first == T then s.hint, s.lost = "It's in this city: ask a guard for the flight master.", true end
    if not s.hint then
        s.hint = p.why == "pick" and "Your pick. After this, back to the best route."
            or p.why == "onway" and c.want and ("It's on the way to %s, your pick."):format(c.want)
            or p.why == "check" and "Once you've opened a flight map, I know which ones you have."
            or #p.order > 1 and "Best route. Click a stop on the right to do that one next." or nil
    end
    local zlow = ZONES[T.zone][2]
    if zlow > Level() + 4 then s.warn = ("Mobs there are level %d and up: stick to the road."):format(zlow) end
    -- the way there, then the rest of the route
    Legs(path, s.legs)
    s.route = {}
    for i, v in ipairs(p.order) do
        s.route[i] = { spot = v.spot, name = v.fp, legs = i > 1 and Legs(PathTo(Row(p.order[i - 1], p.st), v), {}) or {} }
        if s.route[i].legs[1] and s.route[i].legs[1][1] == "me" then s.route[i].legs[1][1] = p.order[i - 1].spot end
    end
    return s
end

-- Anywhere, not just flight points: the quickest way from where you stand to { zone, x, y } with what you have right now.
-- Returns the path ({ { dot, kind }, ... } ending in the spot itself) and the seconds it takes; nil = can't tell.
-- foot = no hearthstone. t.spot = a spot that's already worked out (t.zone still says which zone it's in).
local reaches = {}
function F.Path(t, me, foot)
    if not (t and t.zone and (t.x or t.spot) and Build()) then return end
    local R = reaches[foot and 1 or 2] or { t = -99 }
    reaches[foot and 1 or 2] = R
    local reach, reachT, reachMe = R.reach, R.t, R.me
    Walks()
    local moved = reachMe and me.wx and (reachMe.c ~= me.cont or (reachMe.x - me.wx) ^ 2 + (reachMe.y - me.wy) ^ 2 > 60 ^ 2)
    if not reach or moved or GetTime() - reachT > 5 or GetTime() < reachT then
        local here = Here(me, foot)
        if not here then R.reach = nil return end
        local st = F.State()
        reach, reachT = { here = here, run = Dijkstra(here, st and st.have or {}) }, GetTime()
        R.reach, R.t, R.me = reach, reachT, me.wx and { c = me.cont, x = me.wx, y = me.wy } or nil
    end
    local key = ALIAS[t.zone]
    local spot = t.spot or Spot(t.zone, t.x, t.y)
    local c, x, y = B.Locate(spot)
    if not (c and key) then return end
    local T, goal, sp = { spot = spot, x = x, y = y, c = c, zone = key, name = t.name or t.zone }, { [key] = true }, Speed()
    local here, run, best, via = reach.here, reach.run, INF, nil
    if here.key and here.x and here.c == c then
        local z, bend = Shared({ [here.key] = true }, goal)
        if z then best = Yards(here, T) * bend / sp * Danger(z) end
    elseif here.city and here.key == key then best = 60 end
    for _, v in ipairs(V) do
        if v.c == c and run.d[v.i] < best then
            local z, bend = Shared(v.zones, goal)
            local d = z and run.d[v.i] + Yards(v, T) * bend / sp * Danger(z)
            if d and d < best then best, via = d, v end
        end
    end
    if best >= INF then return end
    local straight = here.key and here.x and here.c == c and here.key == key and Yards(here, T) * 1.25 / sp or nil
    local path = via and PathTo(run, via) or {}
    path[#path + 1] = { T, "walk" }
    return path, best, here, straight
end
-- For any mission: the way to a spot by road. Where to go right now (a flight master, a pass, a dock) and the whole route,
-- or nil when you can just walk straight there. Flight points only count when they're in the quest's own zone or a road
-- leads from there, so never the one behind the mountains.
function F.Road(spot, me)
    local zone = F.ZoneAt(spot)
    if not zone then return end
    local path, secs, here, straight = F.Path({ spot = spot, zone = zone }, me, true)
    if not path then return end
    while path[2] and path[1][2] == "walk" and path[2][2] == "walk" and not path[1][1].pass do table.remove(path, 1) end
    if #path == 1 then return end
    local r = { secs = secs }
    for i, e in ipairs(path) do
        if e[2] ~= "walk" then
            r.how, r.from, r.to = e[2], path[i - 1] and path[i - 1][1] or here.city, e[1]
            if e[2] == "fly" then for j = i + 1, #path do if path[j][2] == "fly" then r.to = path[j][1] else break end end end
            break
        end
    end
    if straight and (not r.how or secs > straight * 0.7) then return end   -- same zone: only fly when it really saves time
    r.first, r.legs = path[1][1], Legs(path, {})
    if r.how and r.how ~= "fly" then r.ride, r.toName = HOW[r.how] or r.how:upper(), Place(r.to.name) end
    return r
end
-- the zone a spot is really in: zone maps show a bit of their neighbors as well
function F.ZoneAt(spot)
    if spot.zoneAt ~= nil then return spot.zoneAt or nil end
    local name
    if not (spot.map or B.Locate(spot)) then return end
    if C_Map.GetMapInfoAtPosition then
        local ok, i = pcall(C_Map.GetMapInfoAtPosition, spot.map, spot.mx, spot.my)
        name = ok and i and ALIAS[i.name] and i.name or nil
    end
    if not name then
        local i = C_Map.GetMapInfo and C_Map.GetMapInfo(spot.map)
        name = i and ALIAS[i.name] and i.name or spot.zone and ALIAS[spot.zone] and spot.zone or nil
    end
    spot.zoneAt = name or false
    return name
end
-- how far by road, as yards on foot (a flight counts for the time it takes); nil = no idea
function F.RoadYards(spot, me)
    local zone = F.ZoneAt(spot)
    if not zone or ALIAS[zone] == ALIAS[GetRealZoneText and GetRealZoneText() or ""] then return end
    local _, secs = F.Path({ spot = spot, zone = zone }, me, true)
    return secs and secs * Speed() / 1.25
end
-- the step that gets you closer to { zone, x, y, name }: fills in where to go now. what = "FOR ..." line
function F.Lead(s, t, me, what)
    local path, secs, here = F.Path(t, me)
    if not path then   -- no idea where you are (or it is): point straight at it
        s.spot, s.radius, s.go, s.goSub = Spot(t.zone, t.x, t.y), t.radius or 40, "GO TO " .. t.zone, what
        return s
    end
    while path[2] and path[1][2] == "walk" and path[2][2] == "walk" and not path[1][1].pass do table.remove(path, 1) end
    local T = path[#path][1]
    s.secs, s.legs = secs, Legs(path, {})
    if UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then
        s.go, s.goSub, s.spot, s.radius, s.route = "GO TO " .. t.name, "", T.spot, 0, {}
        return s
    end
    local act, u, dest
    for i, e in ipairs(path) do
        if e[2] ~= "walk" then
            act, u, dest = e[2], path[i - 1] and path[i - 1][1], e[1]
            if act == "fly" then for j = i + 1, #path do if path[j][2] == "fly" then dest = path[j][1] else break end end end
            break
        end
    end
    local first = path[1][1]
    s.spot, s.radius = first.spot, 0
    if (act == "hearth" or act == "recall") and not u then
        s.noTravel, s.phase, s.spot = true, act, nil
        s.here = act == "recall" and "CAST ASTRAL RECALL" or "USE YOUR HEARTHSTONE"
        s.hereSub = "to " .. dest.fp .. ", then on to " .. t.name
    elseif act == "fly" then
        s.go, s.goSub, s.phase = "FLY TO " .. dest.fp, "THEN ON TO " .. t.name, "fly" .. dest.fp
        s.here, s.hereSub = s.go, "Talk to the flight master, then on to " .. t.name
        s.hint = "Flight master: " .. (u and u.fp or here.city and here.city.fp or "") .. "."
        if first == u then s.radius = 14 end
        if here.city and first == here.city then s.noTravel = true end
    elseif act and act ~= "hearth" and act ~= "recall" then
        local kind = HOW[act] or act:upper()
        s.go, s.goSub, s.phase = "TAKE THE " .. kind .. " TO " .. Place(dest.name), "ON THE WAY TO " .. t.name, "boat" .. dest.name
        s.here, s.hereSub = "TAKE THE " .. kind, "to " .. Place(dest.name)
        s.hint = u and "It leaves from " .. u.name .. "." or nil
        if first == u then s.radius = 45 end
    elseif first ~= T then
        s.go, s.goSub, s.phase = "GO TO " .. t.name, what, "via" .. (first.name or "")
    else
        s.go, s.goSub, s.radius = "GO TO " .. t.name, what, t.radius or 40
    end
    if first.pass and not s.noTravel then s.hint = "Head for " .. first.name .. "." end
    s.land = dest and dest.spot
    return s
end

function F.Active() local c = B.Char().mission return c and c.kind == "flights" and c or nil end
-- "go there next" (map click, picker): true when it took
function ns.MissionFlightPick(name)
    local c = F.Active()
    local st = c and F.State(true)
    if not st then return false end
    for n in pairs(byName) do
        if Short(n) == Short(name) and not st.have[n] then
            c.want = n
            if c.skip then c.skip["fp" .. n] = nil end
            if c.scope == "one" then c.only = n end
            ns.P(("%s is next."):format(n))
            ns.MissionRefresh()
            return true
        end
    end
    return false
end
function ns.MissionFlightsChanged() stateT = -99 if F.Active() then ns.MissionRefresh() end end

-- for the picker: the ones you're missing, closest first
function F.Missing(scope)
    local st, out = F.State(true), {}
    if not st then return end
    Walks()
    local map, x, y, cont, wx, wy = B.Me()
    local here = Here({ map = map, x = x, y = y, cont = cont, wx = wx, wy = wy })
    local from = here and Dijkstra(here, st.have)
    for name, v in pairs(byName) do
        if not st.have[name] and InScope(v, { scope = scope == "one" and "all" or scope }) then out[#out + 1] = { name, v, from and from.d[v.i] or v.i } end
    end
    table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
    return out, st, here and here.c
end

K.flights = {
    name = "Flight points", icon = "Interface\\Icons\\Ability_Mount_Wyvern_01", color = { 0.3, 0.9, 0.85 },
    desc = "Collects the flight points you're missing in the order that wastes the least time from where you are. Pick one yourself any time and it goes there next, then back to the best route.",
    title = function(c)
        if c.scope == "one" then return "GET " .. (c.only or c.want or "ONE") end
        return c.scope == 1 and "KALIMDOR FLIGHT POINTS" or c.scope == 0 and "EASTERN KINGDOMS FLIGHT POINTS" or c.scope == "all" and "EVERY FLIGHT POINT" or "FLIGHT POINTS"
    end,
    start = function(c)
        if c.scope == "one" then c.only = c.only or c.want end
        c.have0 = F.Count(c)
        F.Reset()
    end,
    step = FlightStep,
    progress = function(c)
        local have, all = F.Count(c)
        local text = ("%d of %d"):format(have, all)
        if c.scope == "one" then text = c.only or "" end
        if plan.cost and plan.cost < INF then text = text .. (" - about %s of travel left"):format(B.Hours(plan.cost / 3600)) end
        return { frac = all > 0 and have / all or 0, left = have, right = all, text = text, done = all > 0 and have >= all }
    end,
    finished = function(c)
        local _, all = F.Count(c)
        return c.scope == "one" and (c.only or "FLIGHT POINT") .. " LEARNED!" or ("ALL %d FLIGHT POINTS!"):format(all)
    end,
}
table.insert(B.ORDER, 7, "flights")
