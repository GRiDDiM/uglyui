-- UglyUI - World map
-- Things to tweak on the big map: size, moving it, fading it while you walk, a themed frame,
-- your and the cursor's coordinates, and a box to drop a map pin (the waypoint arrow follows it).

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "worldmap",
    defaults = {
        enabled     = true,
        scale       = 1,
        movable     = false,   -- drag the map by its title bar
        point       = nil,
        fade        = true,    -- see-through while you move
        fadeAlpha   = 0.55,
        coords      = true,    -- player + cursor coordinates
        pinBox      = true,    -- "x y" box that drops a map pin
        themed      = true,    -- border in your UglyUI color
        closeCombat = false,   -- close the map when a fight starts
        hideBlack   = false,   -- no black backdrop around the full-screen map
        zoneLevels  = true,    -- color the zones on continent maps by how they fit your level
        zoneLabels  = true,    -- "10-20" on each zone
        zoneAhead   = 4,       -- zones starting up to this many levels above you are "next" (orange)
        dungeons    = true,    -- big spinning swirls at dungeon and raid entrances
        zoneStrength = 1.4,    -- how strong the zone colors are (above 1 adds a second glow layer)
        flightPaths = true,    -- flight masters on the map (green = you have it, grey = not learned)
        fpNames     = true,    -- their names on zone maps
        fpEnemy     = false,   -- the other faction's flight masters too
        fpKnown     = {},      -- ["Name-Realm"] = { ["Sentinel Hill, Westfall"] = true } from flight master visits
        flightTimes = true,    -- how long flights take: on the flight master's map, and a countdown while you fly
        fpSpots     = {},      -- [node name] = { m = mapID, x, y } where you met each flight master (backup when the game has no list)
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WM
local bar, border, pinBox
local built

local function Scroll() return WM.ScrollContainer or WM end

local function Coords(x, y)
    if not x or (x == 0 and y == 0) then return "--" end
    return ("%.1f, %.1f"):format(x * 100, y * 100)
end

local function CursorXY()
    local sc = WM.ScrollContainer
    if sc and sc.GetNormalizedCursorPosition and sc:IsMouseOver() then
        local ok, x, y = pcall(sc.GetNormalizedCursorPosition, sc)
        if ok and x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
    end
end

local function PlayerXY()
    local map = WM.GetMapID and WM:GetMapID()
    if not map then return end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if pos then return pos:GetXY() end
end

local function DropPin(text)
    local x, y = (text or ""):match("([%d%.]+)[,%s]+([%d%.]+)")
    local map = WM.GetMapID and WM:GetMapID()
    if not (x and y and map and C_Map.SetUserWaypoint and UiMapPoint) then ns.P("type it like: 45 62") return end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, tonumber(x) / 100, tonumber(y) / 100))
    if ok then
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
        if ns.ArrowSetQuest then ns.ArrowSetQuest(nil) end
        ns.P(("map pin at %s, %s - the arrow points there."):format(x, y))
    end
end


---------------------------------------------------------------------------
-- Settings right on the map: a gear button that opens a small panel
---------------------------------------------------------------------------
local OPTS = {
    { "head", "Quests on the map", needs = "quests" },
    { "check", "Quest areas", "quests.areas", needs = "quests" },
    { "cycle", "Areas for", "quests.mapShow", { "all", "arrow" }, needs = "quests" },
    { "check", "Gold turn-in spots", "quests.turnIns", needs = "quests" },
    { "check", "Quest givers (!)", "quests.givers", needs = "quests" },
    { "step", "Levels under me", "quests.giverBelow", 1, 0, 60, needs = "quests" },
    { "step", "Levels over me", "quests.giverAbove", 1, 0, 10, needs = "quests" },
    { "step", "Area size", "quests.areaSize", 1, 2, 20, needs = "quests" },
    { "head", "Zones by level" },
    { "check", "Color zones by level", "worldmap.zoneLevels" },
    { "check", "Dungeon entrance swirls", "worldmap.dungeons" },
    { "check", "Flight paths", "worldmap.flightPaths" },
    { "check", "Flight path names", "worldmap.fpNames" },
    { "step", "Zone color strength", "worldmap.zoneStrength", 0.1, 0.3, 2, "%.1f" },
    { "check", "Level ranges on zones", "worldmap.zoneLabels" },
    { "step", "'Next' zones within", "worldmap.zoneAhead", 1, 1, 10 },
    { "head", "Map" },
    { "check", "Coordinates", "worldmap.coords" },
    { "check", "Map pin box", "worldmap.pinBox" },
    { "check", "See-through while moving", "worldmap.fade" },
    { "check", "Themed border", "worldmap.themed" },
    { "check", "Movable (drag the top)", "worldmap.movable" },
    { "step", "Map size", "worldmap.scale", 0.05, 0.5, 1.5, "%.2f" },
}

local function GetP(path)
    local t = db
    for k in path:gmatch("[^%.]+") do if type(t) ~= "table" then return nil end t = t[k] end
    return t
end
local function SetP(path, v)
    local t, last = db, nil
    for k in path:gmatch("[^%.]+") do
        if last then t = t[last] end
        last = k
    end
    if type(t) == "table" then t[last] = v end
end

local gearPanel
---------------------------------------------------------------------------
-- Zones colored by level on continent maps:
--   green = your level, orange = next up, red = way too high, grey = below you
---------------------------------------------------------------------------
-- Classic level ranges, for when the game doesn't say (by zone name)
local ZONE_LEVELS = {
    ["Elwynn Forest"] = { 1, 10 }, ["Dun Morogh"] = { 1, 10 }, ["Teldrassil"] = { 1, 10 }, ["Durotar"] = { 1, 10 },
    ["Mulgore"] = { 1, 10 }, ["Tirisfal Glades"] = { 1, 10 }, ["Westfall"] = { 10, 20 }, ["Loch Modan"] = { 10, 20 },
    ["Darkshore"] = { 10, 20 }, ["The Barrens"] = { 10, 25 }, ["Silverpine Forest"] = { 10, 20 },
    ["Redridge Mountains"] = { 15, 25 }, ["Stonetalon Mountains"] = { 15, 27 }, ["Ashenvale"] = { 18, 30 },
    ["Duskwood"] = { 18, 30 }, ["Hillsbrad Foothills"] = { 20, 30 }, ["Wetlands"] = { 20, 30 },
    ["Thousand Needles"] = { 25, 35 }, ["Alterac Mountains"] = { 30, 40 }, ["Arathi Highlands"] = { 30, 40 },
    ["Desolace"] = { 30, 40 }, ["Stranglethorn Vale"] = { 30, 45 }, ["Dustwallow Marsh"] = { 35, 45 },
    ["Badlands"] = { 35, 45 }, ["Swamp of Sorrows"] = { 35, 45 }, ["Feralas"] = { 40, 50 }, ["Tanaris"] = { 40, 50 },
    ["The Hinterlands"] = { 40, 50 }, ["Hinterlands"] = { 40, 50 }, ["Searing Gorge"] = { 43, 50 }, ["Azshara"] = { 45, 55 },
    ["Blasted Lands"] = { 45, 55 }, ["Un'Goro Crater"] = { 48, 55 }, ["Felwood"] = { 48, 55 },
    ["Burning Steppes"] = { 50, 58 }, ["Western Plaguelands"] = { 51, 58 }, ["Eastern Plaguelands"] = { 53, 60 },
    ["Winterspring"] = { 53, 60 }, ["Deadwind Pass"] = { 55, 60 }, ["Moonglade"] = { 55, 60 }, ["Silithus"] = { 55, 60 },
    ["Riverglades"] = { 36, 44 }, ["The Riverglades"] = { 36, 44 }, ["Shen'dralas"] = { 38, 45 }, ["Mount Hyjal"] = { 55, 60 },
}
-- a new zone it's time to see: marked on the continent map until you've been there
local function NewTag(name)
    for _, p in ipairs(ns.PLACES or {}) do
        if p.zone and name and name:gsub("^The ", "") == p.zone then
            local st = ns.PlaceState(p)
            return st == "now" and "\n|cffffd200NEW ZONE - GO!|r" or st == "later" and "\n|cffbbbbbbnew zone|r" or ""
        end
    end
    return ""
end

local zoneTex, zoneTex2, zoneText, zoneUsed = {}, {}, {}, 0
local ZONE_COLORS = { green = { 0.15, 1, 0.2 }, orange = { 1, 0.5, 0 }, red = { 1, 0.08, 0.05 }, grey = { 0.55, 0.55, 0.6 } }

local function ZoneRange(id, name)
    if C_Map.GetMapLevels then
        local ok, lo, hi = pcall(C_Map.GetMapLevels, id)
        if ok and type(lo) == "number" and type(hi) == "number" and hi > 0 then return lo, hi end
    end
    local t = name and ZONE_LEVELS[name]
    if t then return t[1], t[2] end
end

local function ZoneColor(lo, hi)
    local L = UnitLevel("player") or 1
    -- "below you" only once even the zone's top quests are grey for you (the same green range as quest colors)
    local green = ns.QuestGreenRange and ns.QuestGreenRange(L) or 5
    if hi < L - green then return "grey" end
    if lo <= L then return "green" end
    if lo <= L + (db.worldmap.zoneAhead or 4) then return "orange" end
    return "red"
end

-- the middle of the zone's actual shape (its rect's middle can be outside it for odd shapes):
-- average of a grid of points that land inside the zone
local function InsidePoint(cont, zone)
    if not C_Map.GetMapRectOnMap then return end
    local ok, x1, x2, y1, y2 = pcall(C_Map.GetMapRectOnMap, zone, cont)
    if not (ok and x1 and x2 and y1 and y2) then return end
    local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    if not C_Map.GetMapInfoAtPosition then return cx, cy end
    local function hit(x, y)
        local ok2, info = pcall(C_Map.GetMapInfoAtPosition, cont, x, y)
        return ok2 and type(info) == "table" and info.mapID == zone
    end
    local sx, sy, n = 0, 0, 0
    local N = 7
    for i = 1, N do
        for j = 1, N do
            local x, y = x1 + (x2 - x1) * (i - 0.5) / N, y1 + (y2 - y1) * (j - 0.5) / N
            if hit(x, y) then sx, sy, n = sx + x, sy + y, n + 1 end
        end
    end
    if n == 0 then return end
    local mx, my = sx / n, sy / n
    if hit(mx, my) then return mx, my end
    -- the average fell outside (crescent shapes): use the inside point nearest to it
    local best, bx, by
    for i = 1, N do
        for j = 1, N do
            local x, y = x1 + (x2 - x1) * (i - 0.5) / N, y1 + (y2 - y1) * (j - 0.5) / N
            if hit(x, y) then
                local d = (x - mx) ^ 2 + (y - my) ^ 2
                if not best or d < best then best, bx, by = d, x, y end
            end
        end
    end
    return bx, by
end

-- "Westfall  Level 10-20" across the top of the map when you're looking at one zone
local zoneBanner
local function ZoneBanner(info)
    if not zoneBanner then
        local sc = WM.ScrollContainer or WM
        zoneBanner = CreateFrame("Frame", nil, sc)
        zoneBanner:SetSize(360, 30)
        zoneBanner:SetPoint("TOP", sc, "TOP", 0, -8)
        zoneBanner:SetFrameLevel((sc:GetFrameLevel() or 1) + 2400)
        zoneBanner.bg = zoneBanner:CreateTexture(nil, "BACKGROUND")
        zoneBanner.bg:SetAllPoints()
        zoneBanner.line = zoneBanner:CreateTexture(nil, "BORDER")
        zoneBanner.line:SetPoint("BOTTOMLEFT") zoneBanner.line:SetPoint("BOTTOMRIGHT") zoneBanner.line:SetHeight(2)
        zoneBanner.text = zoneBanner:CreateFontString(nil, "OVERLAY")
        zoneBanner.text:SetFont(font, 15, "OUTLINE")
        zoneBanner.text:SetPoint("CENTER", 0, 1)
    end
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local lo, hi
    if info and info.mapType == ZONE then lo, hi = ZoneRange(info.mapID, info.name) end
    if not (lo and db.worldmap.zoneLabels) then zoneBanner:Hide() return end
    local col = ZONE_COLORS[ZoneColor(lo, hi)]
    local words = { green = "your level", orange = "next up", red = "too high", grey = "below you" }
    zoneBanner.text:SetText(("%s   |cff%02x%02x%02xLevel %s|r  |cff999999(%s)|r"):format(info.name or "",
        col[1] * 255, col[2] * 255, col[3] * 255, lo == hi and tostring(lo) or (lo .. "-" .. hi), words[ZoneColor(lo, hi)]))
    zoneBanner:SetWidth(zoneBanner.text:GetStringWidth() + 40)
    zoneBanner.bg:SetColorTexture(0.02, 0.02, 0.04, 0.8)
    zoneBanner.line:SetColorTexture(col[1], col[2], col[3], 0.9)
    zoneBanner:Show()
end

local DungeonSwirls, FlightPaths
local function ZoneLevels()
    if DungeonSwirls then pcall(DungeonSwirls) end
    if FlightPaths then local ok, err = pcall(FlightPaths) if not ok and ns.LogError then ns.LogError("World map flight paths", err) end end
    for _, t in ipairs(zoneTex) do t:Hide() end
    for _, t in ipairs(zoneTex2) do t:Hide() end
    for _, t in ipairs(zoneText) do t:Hide() end
    zoneUsed = 0
    if zoneBanner then zoneBanner:Hide() end
    if not (db and db.worldmap.enabled and db.worldmap.zoneLevels and WM and WM:IsShown()) then return end
    local cont = WM.GetMapID and WM:GetMapID()
    local info = cont and C_Map.GetMapInfo and C_Map.GetMapInfo(cont)
    local CONT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    ZoneBanner(info)
    if not (info and info.mapType == CONT) then return end
    local canvas = WM.ScrollContainer and WM.ScrollContainer.Child
    if not (canvas and C_Map.GetMapChildrenInfo) then return end
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, cont, Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3)
    if not (ok and type(kids) == "table") then return end
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    for _, z in ipairs(kids) do
        local lo, hi = ZoneRange(z.mapID, z.name)
        if lo then
            local col = ZONE_COLORS[ZoneColor(lo, hi)]
            local x, y = InsidePoint(cont, z.mapID)
            if x then
                zoneUsed = zoneUsed + 1
                local i = zoneUsed
                -- the same zone shape Blizzard lights up when you hover a zone
                local okH, file, _, px, py, tw, th, sx, sy = pcall(C_Map.GetMapHighlightInfoAtPosition, cont, x, y)
                if okH and file and file ~= 0 and tw and tw > 0 then
                    -- the zone glow is added light, so it's stacked twice when the strength is over 1
                    local str = db.worldmap.zoneStrength or 1.4
                    for layer, list in ipairs({ zoneTex, zoneTex2 }) do
                        local a = layer == 1 and math.min(1, str) or math.max(0, str - 1)
                        local t = list[i]
                        if a > 0.02 then
                            if not t then t = canvas:CreateTexture(nil, "ARTWORK", nil, layer) list[i] = t end
                            t:SetParent(canvas)
                            t:SetTexture(file)
                            t:SetTexCoord(0, px, 0, py)
                            t:ClearAllPoints()
                            t:SetPoint("TOPLEFT", canvas, "TOPLEFT", sx * W, -sy * H)
                            t:SetSize(tw * W, th * H)
                            t:SetBlendMode("ADD")
                            t:SetVertexColor(col[1], col[2], col[3], a)
                            t:Show()
                        elseif t then t:Hide() end
                    end
                end
                if db.worldmap.zoneLabels then
                    local fs = zoneText[i]
                    if not fs then
                        fs = canvas:CreateFontString(nil, "OVERLAY")
                        zoneText[i] = fs
                    end
                    fs:SetFont(font, math.max(10, math.min(20, W * 0.0145)), "THICKOUTLINE")
                    fs:SetShadowColor(0, 0, 0, 1)
                    fs:SetShadowOffset(1, -1)
                    fs:SetText((lo == hi and tostring(lo) or (lo .. "-" .. hi)) .. (ns.QuestZoneMapTag and ns.QuestZoneMapTag(z.name) or "") .. NewTag(z.name))
                    fs:SetTextColor(col[1], col[2], col[3])
                    fs:ClearAllPoints()
                    fs:SetPoint("CENTER", canvas, "TOPLEFT", x * W, -y * H)
                    fs:Show()
                end
            end
        end
    end
end
M.ZoneLevels = ZoneLevels

---------------------------------------------------------------------------
-- Dungeon and raid entrances: a big spinning swirl on each (purple dungeon, orange raid, blue Blackrock Mountain),
-- with the name and levels under it colored by how they fit your level. On zone maps and continent maps.
-- Click one: a map pin there, and the waypoint arrow points at it. Data: ns.DUNGEON_ENTRANCES (Shared.lua).
---------------------------------------------------------------------------
local swirls, swirlUsed = {}, 0
local SWIRL_COLOR = { dungeon = { 0.75, 0.45, 1 }, raid = { 1, 0.55, 0.15 }, hub = { 0.35, 0.75, 1 } }

local function Swirl(canvas, i)
    local b = swirls[i]
    if b then b:SetParent(canvas) return b end
    b = CreateFrame("Button", nil, canvas)
    b.glow = b:CreateTexture(nil, "BACKGROUND")
    b.glow:SetPoint("CENTER")
    b.glow:SetTexture("Interface\\Cooldown\\ping4")
    b.glow:SetBlendMode("ADD")
    b.spin = b:CreateTexture(nil, "ARTWORK")
    b.spin:SetAllPoints()
    b.spin:SetTexture("Interface\\Cooldown\\star4")
    b.spin:SetBlendMode("ADD")
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("CENTER")
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, 2)
    local ag = b.spin:CreateAnimationGroup()
    local rot = ag:CreateAnimation("Rotation")
    rot:SetDegrees(-360)
    rot:SetDuration(5)
    ag:SetLooping("REPEAT")
    b.ag = ag
    b:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e[1], 1, 0.82, 0)
        GameTooltip:AddLine(e[5] == e[6] and ("Level %d %s"):format(e[5], e[7] == "raid" and "raid" or "")
            or ("Levels %d-%d"):format(e[5], e[6]), 1, 1, 1)
        GameTooltip:AddLine(("%s, about %.1f %.1f"):format(e[2], e[3], e[4]), 0.8, 0.8, 0.8)
        if e[9] and e[9] ~= "" then GameTooltip:AddLine(e[9], 1, 1, 1, true) end
        GameTooltip:AddLine("Click: map pin here - the waypoint arrow points at it.", 0.7, 0.7, 0.75, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if self.e and ns.PinDungeon and ns.PinDungeon(self.e) then
            ns.P(("pinned %s (%s %.1f, %.1f) - follow the arrow."):format(self.e[1], self.e[2], self.e[3], self.e[4]))
        end
    end)
    swirls[i] = b
    return b
end

local function PlaceSwirl(canvas, e, x, y, size)
    swirlUsed = swirlUsed + 1
    local b = Swirl(canvas, swirlUsed)
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local col = SWIRL_COLOR[e[7]] or SWIRL_COLOR.dungeon
    b.e = e
    b:SetSize(size, size)
    b:SetFrameStrata(canvas:GetFrameStrata())
    b:SetFrameLevel(canvas:GetFrameLevel() + 2500)
    b:ClearAllPoints()
    b:SetPoint("CENTER", canvas, "TOPLEFT", x * W, -y * H)
    b.glow:SetSize(size * 1.9, size * 1.9)
    b.glow:SetVertexColor(col[1], col[2], col[3], 0.55)
    b.spin:SetVertexColor(col[1], col[2], col[3], 1)
    b.icon:SetSize(size * 0.62, size * 0.62)
    local atlas = e[7] == "raid" and "Raid" or "Dungeon"
    if not (b.icon.SetAtlas and pcall(b.icon.SetAtlas, b.icon, atlas)) or not b.icon:GetAtlas() then
        b.icon:SetTexture("Interface\\Minimap\\Tracking\\Class")   -- fallback dot if the atlas isn't there
    end
    local lc = ZONE_COLORS[ZoneColor(e[5], e[6])]
    b.label:SetFont(font, math.max(9, math.min(14, size * 0.42)), "OUTLINE")
    local short = e[1]:gsub("^The ", "")
    b.label:SetText(("%s |cffcccccc%s|r"):format(short, e[5] == e[6] and tostring(e[5]) or (e[5] .. "-" .. e[6])))
    b.label:SetTextColor(lc[1], lc[2], lc[3])
    b:Show()
    b.ag:Play()
end

DungeonSwirls = function()
    for _, b in ipairs(swirls) do b:Hide() b.ag:Stop() end
    swirlUsed = 0
    if not (db and db.worldmap.enabled and db.worldmap.dungeons ~= false and WM and WM:IsShown() and ns.DUNGEON_ENTRANCES) then return end
    local canvas = WM.ScrollContainer and WM.ScrollContainer.Child
    local mapID = WM.GetMapID and WM:GetMapID()
    local info = mapID and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    if not (canvas and info) then return end
    local W = canvas:GetWidth()
    local CONT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    if info.mapType == CONT then
        -- continent: move each zone's entrances onto this map
        if not (C_Map.GetMapChildrenInfo and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
        local ok, kids = pcall(C_Map.GetMapChildrenInfo, mapID, nil, true)
        if not (ok and type(kids) == "table") then return end
        local byName = {}
        for _, z in ipairs(kids) do byName[z.name] = byName[z.name] or z.mapID end
        local size = math.max(16, math.min(28, W * 0.016))
        for _, e in ipairs(ns.DUNGEON_ENTRANCES) do
            local zid = byName[e[2]]
            if zid then
                local okW, cont, world = pcall(C_Map.GetWorldPosFromMapPos, zid, CreateVector2D(e[3] / 100, e[4] / 100))
                if okW and world then
                    local okM, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, mapID)
                    if okM and pos then
                        local x, y = pos:GetXY()
                        if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then PlaceSwirl(canvas, e, x, y, size) end
                    end
                end
            end
        end
    else
        local size = math.max(24, math.min(44, W * 0.03))
        for _, e in ipairs(ns.DUNGEON_ENTRANCES) do
            if e[2] == info.name then PlaceSwirl(canvas, e, e[3] / 100, e[4] / 100, size) end
        end
    end
end
M.DungeonSwirls = DungeonSwirls


---------------------------------------------------------------------------
-- Flight paths: every flight master on the map you're looking at (zone or continent). Green = you've learned it
-- (seen at a flight master on this character), grey = not learned yet. Names on zone maps. Click: a pin there,
-- the waypoint arrow points at it. Positions come from the game's flight point list; if this client has none,
-- from where you stood each time you talked to a flight master.
---------------------------------------------------------------------------
local fpPins, fpUsed = {}, 0
local FP_FACTION = { [0] = "Neutral", [1] = "Horde", [2] = "Alliance" }

local function CharKey()
    local n, r = UnitFullName and UnitFullName("player")
    n = n or UnitName("player") or "?"
    r = r or (GetRealmName and GetRealmName()) or ""
    return n .. "-" .. r
end

-- this character's list: [name] = true (learned), false (seen at a flight master, not learned), nil (don't know yet)
local function KnownList(make)
    local W = db.worldmap
    if type(W.fpKnown) ~= "table" or W.fpV ~= 2 then   -- once: the first lists counted points you can't fly to as learned
        W.fpKnown, W.fpV = {}, 2
    end
    local k = CharKey()
    if make and not W.fpKnown[k] then W.fpKnown[k] = {} end
    return W.fpKnown[k]
end

-- a point on one map, moved onto another (nil if it isn't on it)
local function MapToMap(from, x, y, to)
    if from == to then return x, y end
    if not (C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
    local okW, cont, world = pcall(C_Map.GetWorldPosFromMapPos, from, CreateVector2D(x, y))
    if not (okW and world) then return end
    local okM, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, to)
    if not (okM and pos) then return end
    local px, py = pos:GetXY()
    if px and px >= 0 and px <= 1 and py >= 0 and py <= 1 then return px, py end
end

local function FactionOf(n)
    local f = n.faction
    if type(f) == "number" then f = FP_FACTION[f] end
    if type(f) ~= "string" or f == "" then
        local a = type(n.atlasName) == "string" and n.atlasName or ""
        f = a:find("Alliance") and "Alliance" or a:find("Horde") and "Horde" or "Neutral"
    end
    return f
end

-- Blizzard's retired flight points are still in the game's list, renamed "zzOLD..." (one sits right on Southshore)
local function Retired(name) return type(name) == "string" and name:lower():find("^zz") ~= nil end

local function NodesFor(mapID)
    local out = {}
    if C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap then
        local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, mapID)
        if ok and type(list) == "table" then
            for _, n in ipairs(list) do
                local x, y
                if n.position and n.position.GetXY then x, y = n.position:GetXY() end
                if n.name and not Retired(n.name) and x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    out[#out + 1] = { name = n.name, x = x, y = y, faction = FactionOf(n), undiscovered = n.isUndiscovered }
                end
            end
        end
    end
    if #out == 0 then   -- no list from the game: the flight masters you've met
        for name, sp in pairs(db.worldmap.fpSpots or {}) do
            if type(sp) == "table" and sp.m then
                local x, y = MapToMap(sp.m, sp.x, sp.y, mapID)
                if x then out[#out + 1] = { name = name, x = x, y = y, faction = sp.f or "Neutral" } end
            end
        end
    end
    return out
end

-- the closest flight master to a spot (0-1) that this character can use: { name, x, y }, or nil. Missions use it.
function ns.FlightNear(mapID, x, y)
    db = db or ns.GetDB()
    if not (db and mapID and x) then return end
    local known, best, bd = KnownList(), nil, nil
    for _, n in ipairs(known and NodesFor(mapID) or {}) do
        if known[n.name] then
            local d = (n.x - x) ^ 2 + (n.y - y) ^ 2
            if not bd or d < bd then best, bd = n, d end
        end
    end
    return best
end

-- for the flight point mission: { [short lowercase name] = true / false } for this character, and which continents
-- a flight master has shown us. dots = the mission's list, for their maps.
local function ShortName(name) return (tostring(name):lower():gsub(",.*$", ""):gsub("^the ", "")) end
local undis, undisT = {}, -99
function ns.FlightState(dots)
    db = db or ns.GetDB()
    local out, seen = {}, {}
    if not (db and db.worldmap) then return out, seen end
    local known = KnownList() or {}
    -- some clients say for every flight point whether you've discovered it. Only trusted when it says "no" somewhere
    -- and never contradicts what a flight master told us
    if GetTime() - undisT > 20 then
        undisT = GetTime()
        local mine, maps, any, wrong = UnitFactionGroup and UnitFactionGroup("player"), {}, false, false
        undis = {}
        for _, v in ipairs(dots or {}) do
            local m = v.fp and v.spot and v.spot.map
            if m and not maps[m] then
                maps[m] = true
                for _, n in ipairs(NodesFor(m)) do
                    local u = n.undiscovered
                    if type(u) == "boolean" and not (ns.IsSecret and ns.IsSecret(u)) and (n.faction == mine or n.faction == "Neutral") then
                        if u then any = true elseif known[n.name] == false then wrong = true end
                        undis[ShortName(n.name)] = not u
                    end
                end
            end
        end
        if wrong or not any then undis = {} end
    end
    for k, v in pairs(undis) do out[k] = v end
    for name, v in pairs(known) do if v or out[ShortName(name)] == nil then out[ShortName(name)] = v end end
    local W = db.worldmap
    for c in pairs(type(W.fpSeen) == "table" and W.fpSeen[CharKey()] or {}) do seen[c] = true end
    if next(undis) then seen[0], seen[1] = true, true end
    return out, seen
end

local function PinAt(mapID, x, y)
    if not (C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if not pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y)) then return false end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    if ns.ArrowSetQuest then pcall(ns.ArrowSetQuest, nil) end
    if ns.ArrowPointPin then pcall(ns.ArrowPointPin) end
    return true
end

local function FpPin(canvas, i)
    local b = fpPins[i]
    if b then b:SetParent(canvas) return b end
    b = CreateFrame("Button", nil, canvas)
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetPoint("CENTER")
    b.ring:SetTexture("Interface\\Cooldown\\ping4")
    b.ring:SetBlendMode("ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, 1)
    b:SetScript("OnEnter", function(self)
        local n = self.n
        if not n then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(n.name, 1, 0.82, 0)
        if self.state == "known" then GameTooltip:AddLine("Flight path - you have this one", 0.3, 1, 0.3)
        elseif self.state == "unknown" then GameTooltip:AddLine("Flight path - not learned yet: talk to its flight master", 0.75, 0.75, 0.75, true)
        else GameTooltip:AddLine("Flight path (talk to a flight master on this continent and UglyUI marks which ones you have)", 1, 1, 1, true) end
        if self.state ~= "known" and UglyUICharDB and UglyUICharDB.mission and UglyUICharDB.mission.kind == "flights" then
            GameTooltip:AddLine("Click: your flight point mission goes here next.", 0.3, 0.9, 0.85, true)
        end
        if n.faction ~= "Neutral" then GameTooltip:AddLine(n.faction, n.faction == "Horde" and 1 or 0.4, 0.4, n.faction == "Alliance" and 1 or 0.4) end
        GameTooltip:AddLine("Click: map pin here - the waypoint arrow points at it.", 0.7, 0.7, 0.75, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if self.n and self.state ~= "known" and ns.MissionFlightPick and ns.MissionFlightPick(self.n.name) then return end
        if self.n and self.mapID and PinAt(self.mapID, self.n.x, self.n.y) then
            ns.P(("pinned the %s flight master - follow the arrow."):format(self.n.name))
        end
    end)
    fpPins[i] = b
    return b
end

local function SetIcon(tex, state)
    -- the game's wing icon if this client has it; the taxi map dots otherwise
    local atlas = "TaxiNode_Neutral"
    if not (tex.SetAtlas and pcall(tex.SetAtlas, tex, atlas)) or not (tex.GetAtlas and tex:GetAtlas()) then
        tex:SetTexture(state == "unknown" and "Interface\\TaxiFrame\\UI-Taxi-Icon-Gray" or "Interface\\TaxiFrame\\UI-Taxi-Icon-Green")
        tex:SetTexCoord(0, 1, 0, 1)
    end
    tex:SetDesaturated(state == "unknown")
    if state == "unknown" then tex:SetVertexColor(0.65, 0.65, 0.65) else tex:SetVertexColor(1, 1, 1) end
end

FlightPaths = function()
    for _, b in ipairs(fpPins) do b:Hide() end
    fpUsed = 0
    if not (db and db.worldmap.enabled and db.worldmap.flightPaths and WM and WM:IsShown()) then return end
    local canvas = WM.ScrollContainer and WM.ScrollContainer.Child
    local mapID = WM.GetMapID and WM:GetMapID()
    local info = mapID and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    if not (canvas and info) then return end
    local CONT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    if info.mapType ~= CONT and info.mapType ~= ZONE then return end
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local cont = info.mapType == CONT
    local size = cont and math.max(14, math.min(22, W * 0.013)) or math.max(20, math.min(30, W * 0.02))
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local known = KnownList()
    for _, n in ipairs(NodesFor(mapID)) do
        if db.worldmap.fpEnemy or n.faction == "Neutral" or n.faction == mine then
            fpUsed = fpUsed + 1
            local b = FpPin(canvas, fpUsed)
            b.n, b.mapID = n, mapID
            local have = known and known[n.name]
            b.state = have and "known" or have == false and "unknown" or "?"
            b:SetSize(size, size)
            b:SetFrameStrata(canvas:GetFrameStrata())
            b:SetFrameLevel(canvas:GetFrameLevel() + 2450)
            b:ClearAllPoints()
            b:SetPoint("CENTER", canvas, "TOPLEFT", n.x * W, -n.y * H)
            SetIcon(b.icon, b.state)
            b.ring:SetSize(size * 1.8, size * 1.8)
            if b.state == "known" then b.ring:SetVertexColor(0.3, 1, 0.35, 0.6)
            elseif b.state == "unknown" then b.ring:SetVertexColor(0.5, 0.5, 0.5, 0.25)
            else b.ring:SetVertexColor(1, 0.85, 0.3, 0.5) end
            if db.worldmap.fpNames and not cont then
                b.label:SetFont(font, math.max(9, math.min(13, size * 0.45)), "OUTLINE")
                b.label:SetText((n.name:gsub(",.*$", "")))
                if b.state == "unknown" then b.label:SetTextColor(0.7, 0.7, 0.7)
                elseif b.state == "known" then b.label:SetTextColor(0.55, 1, 0.55)
                else b.label:SetTextColor(1, 0.9, 0.55) end
                b.label:Show()
            else b.label:Hide() end
            b:Show()
        end
    end
end
M.FlightPaths = FlightPaths

-- at a flight master: note which flight paths this character has, and where this flight master stands
local function TaxiOpened()
    if not (NumTaxiNodes and TaxiNodeName) then return end
    local W = db.worldmap
    if type(W.fpSpots) ~= "table" then W.fpSpots = {} end
    local list = KnownList(true)
    local here
    for i = 1, NumTaxiNodes() do
        local name = TaxiNodeName(i)
        local t = TaxiNodeGetType and TaxiNodeGetType(i)
        if name and not Retired(name) then
            -- DISTANT = on the flight map, but you can't fly there. Never undoes a point you've had.
            if t == "CURRENT" or t == "REACHABLE" then list[name] = true
            elseif t and list[name] == nil then list[name] = false end
        end
        if t == "CURRENT" then here = name end
    end
    if here and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local m = C_Map.GetBestMapForUnit("player")
        local pos = m and C_Map.GetPlayerMapPosition(m, "player")
        local x, y
        if pos and pos.GetXY then x, y = pos:GetXY() end
        if ns.IsSecret and (ns.IsSecret(x) or ns.IsSecret(y)) then x = nil end
        if x and y then W.fpSpots[here] = { m = m, x = x, y = y, f = UnitFactionGroup and UnitFactionGroup("player") or "Neutral" } end
        -- this continent's list has been seen
        if m and C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local ok, cont = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(0.5, 0.5))
            if ok and type(cont) == "number" and not (ns.IsSecret and ns.IsSecret(cont)) then
                W.fpSeen = type(W.fpSeen) == "table" and W.fpSeen or {}
                local k = CharKey()
                W.fpSeen[k] = W.fpSeen[k] or {}
                W.fpSeen[k][cont] = true
            end
        end
    end
    if ns.MissionFlightsChanged then ns.MissionFlightsChanged() end
end

-- "New flight path discovered!": the closest flight master on this map just became yours (the flight map may not even open)
local function TaxiLearned()
    local m = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not m then return end
    local mine, own = UnitFactionGroup and UnitFactionGroup("player"), {}
    for _, n in ipairs(NodesFor(m)) do if n.faction == mine or n.faction == "Neutral" then own[#own + 1] = n end end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(m, "player")
    local x, y
    if pos and pos.GetXY then x, y = pos:GetXY() end
    if ns.IsSecret and (ns.IsSecret(x) or ns.IsSecret(y)) then x = nil end
    local best, bd
    if x and y and (x > 0 or y > 0) then
        for _, n in ipairs(own) do
            local d = (n.x - x) ^ 2 + (n.y - y) ^ 2
            if d < 0.004 and (not bd or d < bd) then best, bd = n, d end
        end
    elseif #own == 1 then best = own[1] end
    if best then KnownList(true)[best.name] = true end
    if ns.MissionFlightsChanged then ns.MissionFlightsChanged() end
    if WM and WM:IsShown() then FlightPaths() end
end

local function Changed()
    if ns.SafeApply then ns.SafeApply() end
    if ns.QuestAreasRefresh then ns.QuestAreasRefresh() end
    ZoneLevels()
    if gearPanel then gearPanel:Refresh() end
end

local function BuildGear()
    local sc = Scroll()
    local gear = CreateFrame("Button", nil, sc)
    gear:SetSize(22, 22)
    gear:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -6, -6)
    gear:SetFrameLevel(sc:GetFrameLevel() + 2700)
    gear.bg = gear:CreateTexture(nil, "BACKGROUND")
    gear.bg:SetAllPoints()
    gear.icon = gear:CreateTexture(nil, "ARTWORK")
    gear.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    gear.icon:SetPoint("TOPLEFT", 2, -2)
    gear.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    gear.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    gear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Map settings")
        GameTooltip:AddLine("Quest areas, quest givers, coordinates and more. Everything else is in /ugly.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local P = CreateFrame("Frame", nil, sc)
    P:SetPoint("TOPRIGHT", gear, "BOTTOMRIGHT", 0, -4)
    P:SetWidth(230)
    P:SetFrameLevel(gear:GetFrameLevel() + 5)
    P:EnableMouse(true)
    P:Hide()
    P.edge = P:CreateTexture(nil, "BACKGROUND", nil, -2)
    P.edge:SetAllPoints()
    P.bg = P:CreateTexture(nil, "BACKGROUND", nil, -1)
    P.bg:SetPoint("TOPLEFT", 1, -1)
    P.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    P.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
    P.rows = {}
    local y = -8
    for _, o in ipairs(OPTS) do
        local r = CreateFrame("Button", nil, P)
        r:SetPoint("TOPLEFT", 8, y)
        r:SetSize(214, o[1] == "head" and 18 or 20)
        r.o = o
        r.text = r:CreateFontString(nil, "OVERLAY", o[1] == "head" and "GameFontNormalSmall" or "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", o[1] == "head" and 0 or 22, 0)
        r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.val:SetPoint("RIGHT", -2, 0)
        if o[1] == "check" then
            r.box = r:CreateTexture(nil, "ARTWORK")
            r.box:SetSize(14, 14)
            r.box:SetPoint("LEFT", 2, 0)
            r.tick = r:CreateTexture(nil, "OVERLAY")
            r.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            r.tick:SetSize(20, 20)
            r.tick:SetPoint("CENTER", r.box, "CENTER")
        end
        if o[1] ~= "head" then
            r.hl = r:CreateTexture(nil, "HIGHLIGHT")
            r.hl:SetAllPoints()
            r.hl:SetColorTexture(1, 1, 1, 0.08)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:SetScript("OnClick", function(self, btn)
                local kind, path = o[1], o[3]
                if kind == "check" then SetP(path, not GetP(path))
                elseif kind == "cycle" then
                    local cur, idx = GetP(path), 1
                    for i, c in ipairs(o[4]) do if c == cur then idx = i end end
                    SetP(path, o[4][idx % #o[4] + 1])
                elseif kind == "step" then
                    local d = (btn == "RightButton") and -o[4] or o[4]
                    local v = math.floor(((GetP(path) or 0) + d) / o[4] + 0.5) * o[4]
                    SetP(path, math.max(o[5], math.min(o[6], v)))
                end
                Changed()
            end)
            if o[1] == "step" then
                r:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                    GameTooltip:AddLine("Click: up   Right-click: down", 1, 1, 1)
                    GameTooltip:Show()
                end)
                r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end
        P.rows[#P.rows + 1] = r
        y = y - (o[1] == "head" and 20 or 21)
    end
    P.more = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    P.more:SetPoint("TOPLEFT", 8, y - 4)
    P.more:SetText("More in /ugly > Map & arrow, and Quests")

    function P:Refresh()
        local r, g, b = ns.BorderRGB()
        self.edge:SetColorTexture(r, g, b, 0.9)
        gear.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
        local yy = -8
        for _, row in ipairs(self.rows) do
            local o = row.o
            local ok = not o.needs or (db[o.needs] and (not ns.ModuleLoaded or ns.ModuleLoaded(o.needs)))
            row:SetShown(ok and true or false)
            if ok then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 8, yy)
                yy = yy - (o[1] == "head" and 20 or 21)
                if o[1] == "head" then
                    row.text:SetText(o[2]:upper())
                    row.text:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
                else
                    row.text:SetText(o[2])
                    local v = GetP(o[3])
                    if o[1] == "check" then
                        row.box:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
                        row.tick:SetShown(v and true or false)
                        row.val:SetText("")
                    elseif o[1] == "cycle" then
                        row.val:SetText("|cffffd200" .. tostring(v) .. "|r")
                    else
                        row.val:SetText(("|cffffd200" .. (o[7] or "%d") .. "|r  |cff888888-/+|r"):format(v or 0))
                    end
                end
            end
        end
        self.more:ClearAllPoints()
        self.more:SetPoint("TOPLEFT", 8, yy - 4)
        self:SetHeight(-yy + 24)
    end
    gear:SetScript("OnClick", function()
        P:SetShown(not P:IsShown())
        if P:IsShown() then P:Refresh() end
    end)
    gearPanel = P
    M.gear = gear
end

local function Build()
    if built or not WorldMapFrame then return end
    built = true
    WM = WorldMapFrame
    local sc = Scroll()

    -- bottom strip: coordinates + pin box
    bar = CreateFrame("Frame", nil, sc)
    bar:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", sc, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(22)
    bar:SetFrameLevel(sc:GetFrameLevel() + 2600)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.6)
    bar.me = bar:CreateFontString(nil, "OVERLAY")
    bar.me:SetFont(font, 12, "OUTLINE")
    bar.me:SetPoint("LEFT", 10, 0)
    bar.cur = bar:CreateFontString(nil, "OVERLAY")
    bar.cur:SetFont(font, 12, "OUTLINE")
    bar.cur:SetPoint("LEFT", bar.me, "RIGHT", 24, 0)
    local acc = 0
    bar:SetScript("OnUpdate", function(self, dt)
        acc = acc + dt
        if acc < 0.08 then return end
        acc = 0
        if db.worldmap.coords then
            local r, g, b = ns.BorderRGB()
            local hex = ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
            self.me:SetText(hex .. "You|r  " .. Coords(PlayerXY()))
            local cx, cy = CursorXY()
            self.cur:SetText(cx and (hex .. "Cursor|r  " .. Coords(cx, cy)) or "")
        else
            self.me:SetText("") self.cur:SetText("")
        end
        -- fade while moving
        local W = db.worldmap
        local want = 1
        if W.enabled and W.fade and IsPlayerMoving and IsPlayerMoving() and not WM:IsMouseOver() then want = W.fadeAlpha end
        local a = WM:GetAlpha()
        if math.abs(a - want) > 0.01 then WM:SetAlpha(a + (want - a) * 0.35) end
    end)

    pinBox = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    pinBox:SetSize(70, 18)
    pinBox:SetPoint("RIGHT", -10, 0)
    pinBox:SetAutoFocus(false)
    pinBox:SetFontObject("GameFontHighlightSmall")
    pinBox.label = bar:CreateFontString(nil, "OVERLAY")
    pinBox.label:SetFont(font, 11, "OUTLINE")
    pinBox.label:SetPoint("RIGHT", pinBox, "LEFT", -8, 0)
    pinBox.label:SetText("Pin at x y")
    pinBox:SetScript("OnEnterPressed", function(self) DropPin(self:GetText()) self:SetText("") self:ClearFocus() end)
    pinBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- themed border (four 2px lines)
    border = {}
    for i = 1, 4 do border[i] = WM:CreateTexture(nil, "OVERLAY", nil, 7) end
    border[1]:SetPoint("TOPLEFT", sc, -2, 2) border[1]:SetPoint("TOPRIGHT", sc, 2, 2) border[1]:SetHeight(2)
    border[2]:SetPoint("BOTTOMLEFT", sc, -2, -2) border[2]:SetPoint("BOTTOMRIGHT", sc, 2, -2) border[2]:SetHeight(2)
    border[3]:SetPoint("TOPLEFT", sc, -2, 2) border[3]:SetPoint("BOTTOMLEFT", sc, -2, -2) border[3]:SetWidth(2)
    border[4]:SetPoint("TOPRIGHT", sc, 2, 2) border[4]:SetPoint("BOTTOMRIGHT", sc, 2, -2) border[4]:SetWidth(2)

    -- moving
    WM:HookScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" and db.worldmap.enabled and db.worldmap.movable and not InCombatLockdown() then
            local _, y = GetCursorPosition()
            local top = self:GetTop() * self:GetEffectiveScale()
            if top - y < 40 * self:GetEffectiveScale() then   -- title bar area only
                self:SetMovable(true)
                self:StartMoving()
                self.uglyMoving = true
            end
        end
    end)
    WM:HookScript("OnMouseUp", function(self)
        if self.uglyMoving then
            self:StopMovingOrSizing()
            self.uglyMoving = nil
            local p, _, rp, x, y = self:GetPoint()
            db.worldmap.point = { p, rp, x, y }
        end
    end)
    WM:HookScript("OnShow", function() C_Timer.After(0, M.Place) C_Timer.After(0, ZoneLevels) end)
    WM:HookScript("OnSizeChanged", function() C_Timer.After(0, M.Place) end)   -- full size <-> window
    if WM.OnMapChanged then hooksecurefunc(WM, "OnMapChanged", function() C_Timer.After(0, ZoneLevels) end) end
    local canvas = WM.ScrollContainer and WM.ScrollContainer.Child
    if canvas then canvas:HookScript("OnSizeChanged", function() C_Timer.After(0, ZoneLevels) end) end
    BuildGear()
end

-- never bigger than the screen: the full-size map already fills it, so a size over 1 pushed the bottom off
function ns.WorldMapFit(v)
    if not WM then return v end
    local w, h, sw, sh = ns.Known(WM:GetWidth()), ns.Known(WM:GetHeight()), UIParent:GetWidth(), UIParent:GetHeight()
    if not (w and h and sw and sh) or w < 1 or h < 1 then return v end
    return math.min(v, sw / w, sh / h)
end

function M.Place()
    if not WM or InCombatLockdown() then return end
    local W = db.worldmap
    if W.enabled then
        pcall(WM.SetScale, WM, ns.WorldMapFit(W.scale))
        if W.movable and W.point then
            WM:ClearAllPoints()
            WM:SetPoint(W.point[1], UIParent, W.point[2], W.point[3], W.point[4])
        end
    else
        pcall(WM.SetScale, WM, 1)
    end
    local black = WM.BlackoutFrame
    if type(black) == "table" and black.SetAlpha then black:SetAlpha((W.enabled and W.hideBlack) and 0 or 1) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("TAXIMAP_OPENED")
pcall(ev.RegisterEvent, ev, "UI_INFO_MESSAGE")
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if not db then return end
    if e == "TAXIMAP_OPENED" then pcall(TaxiOpened) return end
    if e == "UI_INFO_MESSAGE" then
        local msg = ns.Known(type(a2) == "string" and a2 or a1)
        if msg and ERR_NEWTAXIPATH and msg == ERR_NEWTAXIPATH then pcall(TaxiLearned) end
        return
    end
    if e == "ADDON_LOADED" then if not built and WorldMapFrame then M.apply() end return end
    if e == "PLAYER_LEVEL_UP" then C_Timer.After(0.5, ZoneLevels) return end
    if e == "PLAYER_REGEN_DISABLED" and db.worldmap.enabled and db.worldmap.closeCombat and WM and WM:IsShown() then
        pcall(HideUIPanel, WM)
    end
end)

function M.apply()
    db = ns.GetDB()
    if ns.FlightTime then ns.FlightTime.Apply() end
    Build()
    if not WM then return end
    local W = db.worldmap
    bar:SetShown(W.enabled)
    bar.bg:SetShown(W.coords or W.pinBox)
    pinBox:SetShown(W.pinBox)
    pinBox.label:SetShown(W.pinBox)
    local r, g, b = ns.BorderRGB()
    for _, t in ipairs(border) do t:SetColorTexture(r, g, b, 0.95) t:SetShown(W.enabled and W.themed) end
    if not W.enabled or not W.fade then WM:SetAlpha(1) end
    if W.enabled and W.fade and PlayerMovementFrameFader and PlayerMovementFrameFader.RemoveFrame then
        pcall(PlayerMovementFrameFader.RemoveFrame, WM)
    end
    if M.gear then M.gear:SetShown(W.enabled) end
    if gearPanel and gearPanel:IsShown() then gearPanel:Refresh() end
    M.Place()
    ZoneLevels()
end

function M.resetPositions()
    ns.GetDB().worldmap.point = nil
    ns.GetDB().worldmap.flightPoint = nil
end
