-- UglyUI - waypoint arrow
-- A floating arrow that points where you need to go: your map pin first, then the quest you're
-- tracking, then the closest quest objective on your map. Shows distance and turns from red
-- (wrong way) to green (straight ahead). /uway 45 62 drops a pin on your current map.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "arrow",
    defaults = {
        enabled      = true,
        scale        = 1,
        showDistance = true,
        showTitle    = true,
        autoQuest    = true,     -- point at quests when there's no map pin
        corpse       = true,     -- as a ghost, point at your body first
        arriveYards  = 10,
        clearOnArrive = true,    -- remove your map pin when you get there
        point        = { "TOP", "TOP", 0, -130 },
        quest        = nil,      -- quest picked in the quest tracker
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- the client can hand addons "secret" numbers that can't be used in math: treat those as unknown
local function N(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if canaccessvalue and not canaccessvalue(v) then return nil end
    return v
end

-- x, y from a map position. Some clients hand back a plain {x=, y=} table whose GetXY errors, so read the
-- fields first and only then try GetXY (protected)
local function XY(pos)
    if type(pos) ~= "table" and type(pos) ~= "userdata" then return end
    local x, y
    local okf = pcall(function() x, y = pos.x, pos.y end)
    if not (okf and type(x) == "number" and type(y) == "number") then
        x, y = nil, nil
        if pos.GetXY then
            local ok, a, b = pcall(pos.GetXY, pos)
            if ok then x, y = a, b end
        end
    end
    return N(x), N(y)
end

local f = CreateFrame("Button", "UglyUIArrow", UIParent)
f:SetSize(64, 64)
f:SetMovable(true)
f:SetClampedToScreen(true)
f:RegisterForClicks("RightButtonUp")
f:Hide()
f.glow = f:CreateTexture(nil, "BACKGROUND")
f.glow:SetTexture(ns.SOFT)
f.glow:SetBlendMode("ADD")
f.glow:SetPoint("CENTER")
f.glow:SetSize(110, 110)
f.arrow = f:CreateTexture(nil, "ARTWORK")
f.arrow:SetTexture(ns.MEDIA .. "Arrow.tga")
f.arrow:SetAllPoints()
f.dist = f:CreateFontString(nil, "OVERLAY")
f.dist:SetFont(font, 13, "OUTLINE")
f.dist:SetPoint("TOP", f, "BOTTOM", 0, -2)
f.title = f:CreateFontString(nil, "OVERLAY")
f.title:SetFont(font, 11, "OUTLINE")
f.title:SetPoint("TOP", f.dist, "BOTTOM", 0, -2)
f.title:SetTextColor(1, 0.82, 0.2)
ns.CreateMover(f, "Waypoint arrow", function(p) db.arrow.point = p end)

-- The mission circle (UglyUI_Mission) draws itself around this arrow: k = its size. The distance stays right under the
-- arrow, inside the circle, and the name only shows when it's not the mission's own target (a pin, your corpse).
-- nil = on its own again.
function ns.ArrowDock(k)
    if f.dock == k then return end
    f.dock = k
    local s = k or 1
    f.arrow:ClearAllPoints()
    f.dist:ClearAllPoints()
    f.title:ClearAllPoints()
    if k then
        f.arrow:SetPoint("CENTER", 0, 9 * s)
        f.arrow:SetSize(66 * s, 66 * s)
        f.dist:SetPoint("TOP", f, "CENTER", 0, -25 * s)
        f.title:SetPoint("TOP", f.dist, "BOTTOM", 0, -1)
        f.dist:SetWidth(104 * s)
        f.title:SetWidth(88 * s)
    else
        f.arrow:SetAllPoints()
        f.dist:SetPoint("TOP", f, "BOTTOM", 0, -2)
        f.title:SetPoint("TOP", f.dist, "BOTTOM", 0, -2)
        f.dist:SetWidth(0)
        f.title:SetWidth(0)
    end
    f.dist:SetFont(font, 13 * s, "OUTLINE")
    f.title:SetFont(font, (k and 10 or 11) * s, "OUTLINE")
    f.glow:SetSize(110 * s, 110 * s)
    f.level = f.level or f:GetFrameLevel()
    f:SetFrameLevel(k and 24 or f.level)   -- over the circle
end
-- does it have somewhere to point right now?
function ns.ArrowHasTarget() return f:IsShown() and f.c and f.c[1] and true or false end

---------------------------------------------------------------------------
-- Positions (all wrapped: some of these APIs may not exist on every client)
---------------------------------------------------------------------------
local function PlayerMapPos()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not map then return end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = XY(pos)
    if not (x and y) or (x == 0 and y == 0) then return end
    return map, x, y
end

local function World(map, x, y)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and w then
        local wx, wy = N(w.x), N(w.y)
        if wx and wy then return cont, wx, wy end
    end
end

local function QuestTitle(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and t then return t end
    end
    return "Quest"
end

-- quest objective spots on a map: { {id, x, y}, ... }
local function QuestsOnMap(map)
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestsOnMap then
        local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
        if ok and type(list) == "table" then
            for _, q in ipairs(list) do
                local qx, qy = N(q.x), N(q.y)
                if q.questID and qx and qy then out[#out + 1] = { q.questID, qx, qy } end
            end
        end
    end
    if #out == 0 and QuestPOIGetIconInfo then
        local n = (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries())
                  or (GetNumQuestLogEntries and GetNumQuestLogEntries()) or 0
        for i = 1, n do
            local id
            if C_QuestLog and C_QuestLog.GetInfo then
                local info = C_QuestLog.GetInfo(i)
                id = info and not info.isHeader and info.questID
            elseif GetQuestLogTitle then
                local _, _, _, isHeader, _, _, _, qid = GetQuestLogTitle(i)
                id = not isHeader and qid
            end
            if id then
                local ok, _, x, y = pcall(QuestPOIGetIconInfo, id)
                x, y = N(x), N(y)
                if ok and x and y then out[#out + 1] = { id, x, y } end
            end
        end
    end
    return out
end

ns.QuestsOnMap = QuestsOnMap

-- a quest picked in the quest tracker beats everything else until you pick a map pin
local function ForcedSpot(id, pMap)
    if C_QuestLog.GetNextWaypoint then
        local ok, m, x, y = pcall(C_QuestLog.GetNextWaypoint, id)
        x, y = N(x), N(y)
        if ok and m and x and y then return m, x, y end
    end
    local maps = { pMap }
    if C_QuestLog.GetQuestUiMapID then
        local ok, m = pcall(C_QuestLog.GetQuestUiMapID, id)
        if ok and m and m ~= 0 and m ~= pMap then maps[#maps + 1] = m end
    end
    -- and the zone it's listed under in the log (its map shows the quest even while you're somewhere else)
    for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).quests or {}) do
        if q.id == id and q.zone and ns.ZoneMapID then
            local m = ns.ZoneMapID(q.zone.name)
            if m and m ~= maps[1] and m ~= maps[2] then maps[#maps + 1] = m end
            -- the Valley of Bones used to be Desolace; now it's on the map of Shen'dralas
            m = q.zone.name == "Desolace" and ns.ZoneMapID("Shen'dralas")
            if m then maps[#maps + 1] = m end
        end
    end
    for _, m in ipairs(maps) do
        for _, s in ipairs(QuestsOnMap(m)) do if s[1] == id then return m, s[2], s[3] end end
    end
end

-- where a quest wants you: map, x, y (0-1), or nil
function ns.QuestSpot(id)
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local ok, a, b, c = pcall(ForcedSpot, id, m)
    if ok then return a, b, c end
end

function ns.ArrowSetQuest(id)
    db = db or ns.GetDB()
    db.arrow.quest = id
    if id then db.arrow.pin = nil end
    f.cT = 0   -- pick the new target right away
    if id and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, id) end
    if ns.QuestsChanged then ns.QuestsChanged() end
end
function ns.ArrowQuest() db = db or ns.GetDB() return db and db.arrow and db.arrow.quest end
-- point at your map pin (Uggo's "Point at my pin"); false if there's no pin
function ns.ArrowPointPin()
    db = db or ns.GetDB()
    if not (C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()) then return false end
    db.arrow.quest, db.arrow.pin = nil, true
    if not db.arrow.enabled then db.arrow.enabled = true f:Show() end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    f.cT = 0
    if ns.QuestsChanged then ns.QuestsChanged() end
    return true
end

-- your body, while you're a ghost: look on this map, then the zone / continent above it
local function CorpseSpot(pMap)
    if not (C_DeathInfo and type(C_DeathInfo.GetCorpseMapPosition) == "function") then return end
    if not (UnitIsGhost and UnitIsGhost("player")) then return end
    local map, hops = pMap, 0
    while map and map > 0 and hops < 4 do
        local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
        if ok and pos then
            local x, y = XY(pos)
            if x and y and (x > 0 or y > 0) then return map, x, y end
        end
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map = info and info.parentMapID
        hops = hops + 1
    end
end

-- your map pin (ctrl-click on the world map), if there is one: map, x, y
local function PinSpot()
    if not (C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()) then return end
    local okp, pt = pcall(C_Map.GetUserWaypoint)
    pt = okp and pt or nil
    if pt and pt.position and pt.uiMapID then
        local x, y = XY(pt.position)
        if x and y then return pt.uiMapID, x, y end
    end
    -- backup 1: the pin's spot on its own map, or on the map you're on
    if C_Map.GetUserWaypointPositionForMap then
        local maps = { pt and pt.uiMapID, C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") }
        for _, m in ipairs(maps) do
            if m then
                local ok, pos = pcall(C_Map.GetUserWaypointPositionForMap, m)
                if ok and pos then
                    local x, y = XY(pos)
                    if x and y and (x > 0 or y > 0) then return m, x, y end
                end
            end
        end
    end
    -- backup 2: the pin's chat link reads "worldmap:<map>:<x>:<y>" (x and y in hundredths of a percent)
    if C_Map.GetUserWaypointHyperlink then
        local ok, link = pcall(C_Map.GetUserWaypointHyperlink)
        if ok and type(link) == "string" then
            local m, x, y = link:match("worldmap:(%d+):(%d+):(%d+)")
            if m then return tonumber(m), tonumber(x) / 10000, tonumber(y) / 10000 end
        end
    end
end
local function PinFocused()
    return C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint()
end
function ns.ArrowPinSpot() return PinSpot() end
function ns.ArrowOnPin() db = db or ns.GetDB() return (PinFocused() or (db and db.arrow and db.arrow.pin)) and PinSpot() ~= nil end

-- where should the arrow point?  returns map, x, y, label, isPin
local function FindTarget(pMap, px, py)
    if db.arrow.corpse ~= false then
        local m, x, y = CorpseSpot(pMap)
        if m then return m, x, y, "Your corpse" end
    end
    -- the pin you clicked to focus (or asked Uggo to point at) beats a quest picked earlier
    if PinFocused() or db.arrow.pin then
        local m, x, y = PinSpot()
        if m then return m, x, y, "Map pin", true end
    end
    -- on a quest mission: exactly where the mission points, so the two never disagree
    if ns.MissionArrow then
        local m, x, y, label = ns.MissionArrow(true)
        if m then return m, x, y, label end
        if m == false then return end   -- the mission has no spot for this one: better none than a different quest
    end
    local forced = db.arrow.quest
    if forced then
        local m, x, y = ForcedSpot(forced, pMap)
        if m then return m, x, y, QuestTitle(forced) end
    end
    do
        local m, x, y = PinSpot()
        if m then return m, x, y, "Map pin", true end
    end
    if ns.MissionArrow then   -- the other missions (gold, materials, flight points...): unless you picked a quest or a pin
        local m, x, y, label = ns.MissionArrow()
        if m then return m, x, y, label end
        if m == false then return end
    end
    if not db.arrow.autoQuest then return end
    local spots = QuestsOnMap(pMap)
    -- the quest you're tracking wins
    local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if tracked and tracked ~= 0 then
        if C_QuestLog.GetNextWaypoint then
            local ok, m, x, y = pcall(C_QuestLog.GetNextWaypoint, tracked)
            x, y = N(x), N(y)
            if ok and m and x and y then return m, x, y, QuestTitle(tracked) end
        end
        for _, s in ipairs(spots) do if s[1] == tracked then return pMap, s[2], s[3], QuestTitle(tracked) end end
    end
    -- otherwise the closest one on this map
    local best, bd
    for _, s in ipairs(spots) do
        local d = (s[2] - px) ^ 2 + (s[3] - py) ^ 2
        if not bd or d < bd then best, bd = s, d end
    end
    if best then return pMap, best[2], best[3], QuestTitle(best[1]) end
    -- nothing on this map (a city, say): head for your best-XP zone's quests, unfinished ones first
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
    local z = I and I.focus
    if z then
        for pass = 1, 2 do
            for _, q in ipairs(I.quests or {}) do
                if q.zone == z and ((pass == 1) ~= (q.done and true or false)) then
                    local m, x, y = ForcedSpot(q.id, pMap)
                    if m then return m, x, y, QuestTitle(q.id) .. " (" .. z.name .. ")" end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------
local acc = 0
f:SetScript("OnUpdate", function(self, dt)
    acc = acc + dt
    if acc < 0.05 then return end
    acc = 0
    local A = db.arrow
    local pMap, px, py = PlayerMapPos()
    local tMap, tx, ty, label, isPin
    -- finding the target reads the quest map data, so only redo it twice a second (or when the map changes)
    local now = GetTime()
    if pMap and (pMap ~= self.cMap or now - (self.cT or 0) > 0.5) then
        self.cMap, self.cT = pMap, now
        -- if anything goes wrong, drop the old target rather than keep pointing at it (your corpse after you rez...)
        local res = { pcall(FindTarget, pMap, px, py) }
        if res[1] then
            self.c = { res[2], res[3], res[4], res[5], res[6] }
        else
            self.c = nil
            if ns.LogError then pcall(ns.LogError, "Arrow", tostring(res[2])) end
        end
    end
    if pMap and self.c then tMap, tx, ty, label, isPin = self.c[1], self.c[2], self.c[3], self.c[4], self.c[5] end
    if self.dock and label and ns.MissionArrow and label == select(4, ns.MissionArrow()) then label = "" end   -- the circle says it already
    if not tMap and self.dock then   -- the circle shows the mission's icon instead
        self.arrow:SetAlpha(0) self.glow:SetAlpha(0) self.dist:SetText("") self.title:SetText("")
        return
    end
    if not tMap then
        self.arrow:SetAlpha(db.locked and 0 or 0.3)
        self.glow:SetAlpha(0)
        self.dist:SetText(db.locked and "" or "no target")
        self.title:SetText("")
        return
    end
    -- direction in world yards when possible, map space otherwise
    local dNorth, dWest, yards
    local c1, wx1, wy1 = World(pMap, px, py)
    local c2, wx2, wy2 = World(tMap, tx, ty)
    if c1 and c2 and c1 == c2 then
        dNorth, dWest = wx2 - wx1, wy2 - wy1
        yards = math.sqrt(dNorth * dNorth + dWest * dWest)
    elseif tMap == pMap then
        dNorth, dWest = -(ty - py), -(tx - px)
    else
        -- on another continent (or a map we can't line up with yours): say where, don't guess a direction
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(tMap)
        self.arrow:SetRotation(0)
        self.arrow:SetVertexColor(0.6, 0.6, 0.7)
        self.arrow:SetAlpha(0.35)
        self.glow:SetAlpha(0)
        self.dist:SetText((info and info.name or "Far away") .. ((c1 and c2 and c1 ~= c2) and " - other continent" or ""))
        self.title:SetText(A.showTitle and label or "")
        return
    end
    local facing = GetPlayerFacing and N(GetPlayerFacing())
    if not facing then   -- not available indoors in some instances
        self.arrow:SetAlpha(0) self.glow:SetAlpha(0) self.dist:SetText("") self.title:SetText("")
        return
    end
    local rel = math.atan2(dWest, dNorth) - facing
    self.arrow:SetRotation(rel)
    -- color: green ahead -> yellow -> red behind
    local off = math.abs(((rel + math.pi) % (2 * math.pi)) - math.pi) / math.pi
    local r, g = math.min(1, off * 2), math.min(1, 2 - off * 2)
    local arrived = yards and yards <= A.arriveYards
    if arrived then r, g = 0.3, 1 end
    self.arrow:SetVertexColor(r, g, 0.15)
    self.arrow:SetAlpha(1)
    self.glow:SetVertexColor(r, g, 0.15, 0.25)
    self.glow:SetAlpha(1)
    if arrived then
        self.dist:SetText("Arrived!")
        if isPin and A.clearOnArrive and C_Map.ClearUserWaypoint and not self.cleared then
            self.cleared = true
            pcall(PlaySoundFile, ns.MEDIA .. "sounds\\quest.ogg", "Master")
            C_Timer.After(1.5, function() pcall(C_Map.ClearUserWaypoint) self.cleared = nil end)
        end
    else
        self.dist:SetText(A.showDistance and yards and (math.floor(yards + 0.5) .. " yds") or "")
    end
    self.title:SetText(A.showTitle and label or "")
end)

f:SetScript("OnClick", function()
    if ns.MissionArrow and ns.MissionArrow(true) ~= nil and not ns.ArrowOnPin() then
        ns.P("the arrow is following your mission. To stop that: |cffffd200/ugly|r > Missions, or |cffffd200/ugo stop|r.")
        return
    end
    if db.arrow.quest then ns.ArrowSetQuest(nil) ns.P("stopped pointing at that quest.") return end
    if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        pcall(C_Map.ClearUserWaypoint)
        db.arrow.pin = nil
        ns.P("map pin cleared.")
    end
end)
f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Waypoint arrow")
    GameTooltip:AddLine("Points at your map pin, else where your mission points, else your tracked quest, else the nearest quest - or, with none on this map (in a city), your best-XP zone's quests.", 1, 1, 1, true)
    GameTooltip:AddLine("Right-click: stop pointing at the tracker quest / clear the map pin", 1, 1, 1)
    GameTooltip:AddLine("/uway 45 62  -  pin a spot on this map", 1, 1, 1)
    GameTooltip:Show()
end)
f:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- a new map pin (ctrl-click on the map) takes over from a tracker pick
local pinEv = CreateFrame("Frame")
pcall(pinEv.RegisterEvent, pinEv, "USER_WAYPOINT_UPDATED")
pcall(pinEv.RegisterEvent, pinEv, "SUPER_TRACKING_CHANGED")
pcall(pinEv.RegisterEvent, pinEv, "QUEST_TURNED_IN")
pcall(pinEv.RegisterEvent, pinEv, "QUEST_REMOVED")
f.firstPin = C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() and true or nil   -- one left from last time
pinEv:SetScript("OnEvent", function(_, e, qid)
    f.cT = 0
    if not (db and db.arrow) then return end
    if e == "USER_WAYPOINT_UPDATED" then
        local has = C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()
        if has and db.arrow.quest then ns.ArrowSetQuest(nil) end
        if not has then db.arrow.pin = nil end
        -- a pin you just placed also beats the mission, until you clear it (the event fires for old pins too: compare)
        local m, x, y = PinSpot()
        local spot = has and m and ("%s:%.4f:%.4f"):format(tostring(m), x, y) or nil
        if spot and spot ~= f.lastPin and not f.firstPin then db.arrow.pin = true end
        f.lastPin, f.firstPin = spot, nil
    elseif e == "SUPER_TRACKING_CHANGED" then
        -- you clicked your pin to focus it: point there (and let go of a quest picked earlier)
        if PinFocused() and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
            db.arrow.quest, db.arrow.pin = nil, true
        elseif C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then
            local q = N(C_SuperTrack.GetSuperTrackedQuestID())
            if q and q ~= 0 then
                -- you focused a quest instead (clicked it on the map or in the map's quest list): point at THAT one.
                -- A quest picked earlier (tracker click, auto-arrow on accept) used to win over it, so the arrow never moved.
                db.arrow.pin = nil
                if q ~= db.arrow.quest then
                    db.arrow.quest = q
                    -- clicked on the map: a quest mission takes it on (the game also tracks quests by itself; those don't count)
                    if WorldMapFrame and WorldMapFrame:IsShown() and ns.MissionPickQuest then ns.MissionPickQuest(q) end
                    if ns.QuestsChanged then ns.QuestsChanged() end
                end
            end
        end
    elseif qid and qid == db.arrow.quest then
        -- the quest it was pointing at is handed in (or abandoned): stop pointing at it
        ns.ArrowSetQuest(nil)
    end
end)

function M.apply()
    db = ns.GetDB()
    local A = db.arrow
    f:SetShown(A.enabled)
    f:SetScale(A.scale)
    f:ClearAllPoints()
    f:SetPoint(A.point[1], UIParent, A.point[2], A.point[3], A.point[4])
end

function M.resetPositions()
    ns.GetDB().arrow.point = CopyTable(M.defaults.point)
end

-- /uway x y : pin a spot on your current map
SLASH_UGLYUIWAY1 = "/uway"
SlashCmdList.UGLYUIWAY = function(msg)
    local x, y = (msg or ""):match("([%d%.]+)[,%s]+([%d%.]+)")
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not (x and y and map) then ns.P("usage: /uway 45 62") return end
    if not (C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
        ns.P("map pins aren't available on this client.") return
    end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, tonumber(x) / 100, tonumber(y) / 100))
    if ok then
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
        ns.ArrowSetQuest(nil)
        db.arrow.pin = true
        ns.P(("pinned %s, %s"):format(x, y))
    end
end
