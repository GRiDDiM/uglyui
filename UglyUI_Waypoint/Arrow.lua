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

---------------------------------------------------------------------------
-- Positions (all wrapped: some of these APIs may not exist on every client)
---------------------------------------------------------------------------
local function PlayerMapPos()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not map then return end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    x, y = N(x), N(y)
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
    for _, m in ipairs(maps) do
        for _, s in ipairs(QuestsOnMap(m)) do if s[1] == id then return m, s[2], s[3] end end
    end
end

function ns.ArrowSetQuest(id)
    db = db or ns.GetDB()
    db.arrow.quest = id
    f.cT = 0   -- pick the new target right away
    if id and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, id) end
    if ns.QuestsChanged then ns.QuestsChanged() end
end
function ns.ArrowQuest() db = db or ns.GetDB() return db and db.arrow and db.arrow.quest end

-- your body, while you're a ghost: look on this map, then the zone / continent above it
local function CorpseSpot(pMap)
    if not (C_DeathInfo and type(C_DeathInfo.GetCorpseMapPosition) == "function") then return end
    if not (UnitIsGhost and UnitIsGhost("player")) then return end
    local map, hops = pMap, 0
    while map and map > 0 and hops < 4 do
        local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
        if ok and type(pos) == "table" and pos.GetXY then
            local x, y = pos:GetXY()
            x, y = N(x), N(y)
            if x and y and (x > 0 or y > 0) then return map, x, y end
        end
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map = info and info.parentMapID
        hops = hops + 1
    end
end

-- where should the arrow point?  returns map, x, y, label, isPin
local function FindTarget(pMap, px, py)
    if db.arrow.corpse ~= false then
        local m, x, y = CorpseSpot(pMap)
        if m then return m, x, y, "Your corpse" end
    end
    local forced = db.arrow.quest
    if forced then
        local m, x, y = ForcedSpot(forced, pMap)
        if m then return m, x, y, QuestTitle(forced) end
    end
    if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        local pt = C_Map.GetUserWaypoint()
        if pt and pt.position then
            local x, y = pt.position:GetXY()
            x, y = N(x), N(y)
            if x and y then return pt.uiMapID, x, y, "Map pin", true end
        end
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
        self.c = { FindTarget(pMap, px, py) }
    end
    if pMap and self.c then tMap, tx, ty, label, isPin = self.c[1], self.c[2], self.c[3], self.c[4], self.c[5] end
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
    else
        dNorth, dWest = -(ty - py), -(tx - px)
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
    if db.arrow.quest then ns.ArrowSetQuest(nil) ns.P("stopped pointing at that quest.") return end
    if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        pcall(C_Map.ClearUserWaypoint)
        ns.P("map pin cleared.")
    end
end)
f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Waypoint arrow")
    GameTooltip:AddLine("Points at your map pin, else your tracked quest, else the nearest quest - or, with none on this map (in a city), your best-XP zone's quests.", 1, 1, 1, true)
    GameTooltip:AddLine("Right-click: stop pointing at the tracker quest / clear the map pin", 1, 1, 1)
    GameTooltip:AddLine("/uway 45 62  -  pin a spot on this map", 1, 1, 1)
    GameTooltip:Show()
end)
f:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- a new map pin (ctrl-click on the map) takes over from a tracker pick
local pinEv = CreateFrame("Frame")
pcall(pinEv.RegisterEvent, pinEv, "USER_WAYPOINT_UPDATED")
pcall(pinEv.RegisterEvent, pinEv, "QUEST_TURNED_IN")
pcall(pinEv.RegisterEvent, pinEv, "QUEST_REMOVED")
pinEv:SetScript("OnEvent", function(_, e, qid)
    f.cT = 0
    if not (db and db.arrow) then return end
    if e == "USER_WAYPOINT_UPDATED" then
        if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() and db.arrow.quest then ns.ArrowSetQuest(nil) end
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
        ns.P(("pinned %s, %s"):format(x, y))
    end
end
