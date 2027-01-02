-- UglyUI - Missions (its own module: UglyUI_Mission)
-- One goal at a time, and an overlay that holds your hand until you hit it: GO TO this place FOR that, what to do
-- there, a goal bar, a pointer, and a breadcrumb trail on the world map and minimap. Then it asks what's next.
-- It only adds to the screen: your tracker, map pins and themes are left alone. The waypoint arrow follows along
-- (setting mission.arrow), except while it points at a pin of yours.
-- The thinking is in Plan.lua, the places in MissionData.lua.
-- /umission (or /ugo) opens the list. /umission skip, /umission stop.

local ns = UglyUI
if not ns then return end
local B = ns.MissionBrain
local N, K = B.N, B.KINDS
local db

local M = {
    key = "mission",
    defaults = {
        enabled = true, scale = 1, alpha = 1, pointer = true, arrow = true, splash = true, sound = true, dimCombat = true, bagStop = true, escort = true, hunt = true, lowSkip = true,
        mapTrail = true, miniTrail = true, loginAsk = false, idle = true, party = true, bankAuto = true, style = "bar", ringPoint = { "TOP", "TOP", 0, -130 }, point = { "TOP", "TOP", 0, -30 },
    },
}
ns.RegisterModule(M)

local MEDIA = "Interface\\AddOns\\UglyUI_Mission\\media\\"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function Opt() return db and db.mission or M.defaults end
local function On() return db and db.mission and db.mission.enabled ~= false end
local function Cur() return On() and B.Char().mission or nil end
local function Sound(name) if Opt().sound and ns.Sfx then ns.Sfx(name) end end

---------------------------------------------------------------------------
-- The overlay
---------------------------------------------------------------------------
local H = CreateFrame("Frame", "UglyUIMission", UIParent)
H:SetSize(620, 98)
H:SetFrameStrata("MEDIUM")
H:SetFrameLevel(20)
H:SetMovable(true)
H:SetClampedToScreen(true)
H:Hide()
H.bg = H:CreateTexture(nil, "BACKGROUND", nil, -3)
H.bg:SetTexture(MEDIA .. "panel.tga")
H.bg:SetPoint("TOPLEFT", -50, 6)
H.bg:SetPoint("BOTTOMRIGHT", 50, -6)
H.bg:SetVertexColor(0.02, 0.02, 0.04, 0.8)
H.tint = H:CreateTexture(nil, "BACKGROUND", nil, -2)
H.tint:SetTexture(MEDIA .. "panel.tga")
H.tint:SetAllPoints(H.bg)
H.tint:SetBlendMode("ADD")
H.lines = {}
for i, p in ipairs({ "TOP", "BOTTOM" }) do
    local l = H:CreateTexture(nil, "BORDER")
    l:SetTexture(MEDIA .. "line.tga")
    l:SetHeight(4)
    l:SetPoint("LEFT", H, p .. "LEFT", 0, 0)
    l:SetPoint("RIGHT", H, p .. "RIGHT", 0, 0)
    l:SetBlendMode("ADD")
    H.lines[i] = l
end
local function Text(parent, size, flags)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(FONT, size, flags or "OUTLINE")
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    return t
end
-- left: the pointer (or the mission's icon once you're there) and the distance
H.glow = H:CreateTexture(nil, "BORDER")
H.glow:SetTexture(ns.SOFT)
H.glow:SetBlendMode("ADD")
H.glow:SetSize(110, 110)
H.glow:SetPoint("CENTER", H, "LEFT", 48, 14)
H.arrow = H:CreateTexture(nil, "ARTWORK")
H.arrow:SetTexture(MEDIA .. "pointer.tga")
H.arrow:SetSize(52, 52)
H.arrow:SetPoint("CENTER", H.glow)
H.icon = H:CreateTexture(nil, "ARTWORK")
H.icon:SetSize(38, 38)
H.icon:SetPoint("CENTER", H.glow)
H.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
H.dist = Text(H, 11)
H.dist:SetPoint("TOP", H.glow, "CENTER", 0, -26)
H.dist:SetJustifyH("CENTER")
-- middle: the words
H.label = Text(H, 10)
H.label:SetPoint("TOPLEFT", 96, -5)
H.label:SetWidth(336)
H.head = Text(H, 22, "THICKOUTLINE")
H.head:SetPoint("TOPLEFT", 96, -17)
H.head:SetWidth(330)
H.sub = Text(H, 13)
H.sub:SetPoint("TOPLEFT", 96, -42)
H.sub:SetWidth(330)
H.hint = Text(H, 10)
H.hint:SetPoint("TOPLEFT", 96, -59)
H.hint:SetWidth(330)
-- right: the to-do list
H.todo = {}
for i = 1, 5 do
    local r = CreateFrame("Button", nil, H)
    r:SetSize(176, 13)
    r:SetPoint("TOPLEFT", H, "TOPLEFT", 438, -6 - (i - 1) * 13)
    r.t = Text(r, 11)
    r.t:SetPoint("LEFT")
    r.t:SetWidth(176)
    r:SetScript("OnClick", function() if H.click then H.click(i) ns.MissionRefresh() end end)
    r:EnableMouse(false)
    H.todo[i] = r
end
-- bottom: the goal bar
local bar = CreateFrame("Frame", nil, H)
bar:SetPoint("BOTTOMLEFT", 96, 7)
bar:SetPoint("BOTTOMRIGHT", -12, 7)
bar:SetHeight(15)
bar.edge = bar:CreateTexture(nil, "BACKGROUND")
bar.edge:SetPoint("TOPLEFT", -1, 1)
bar.edge:SetPoint("BOTTOMRIGHT", 1, -1)
bar.edge:SetTexture(WHITE)
bar.back = bar:CreateTexture(nil, "BORDER")
bar.back:SetAllPoints()
bar.back:SetTexture(WHITE)
bar.back:SetVertexColor(0.04, 0.04, 0.06, 1)
bar.fill = bar:CreateTexture(nil, "ARTWORK")
bar.fill:SetTexture(MEDIA .. "bar.tga")
bar.fill:SetPoint("TOPLEFT")
bar.fill:SetPoint("BOTTOMLEFT")
bar.extra = bar:CreateTexture(nil, "ARTWORK")   -- gold: the part that's still loot
bar.extra:SetTexture(MEDIA .. "bar.tga")
bar.extra:SetPoint("TOPLEFT", bar.fill, "TOPRIGHT")
bar.extra:SetPoint("BOTTOMLEFT", bar.fill, "BOTTOMRIGHT")
bar.spark = bar:CreateTexture(nil, "OVERLAY")
bar.spark:SetTexture(ns.SOFT)
bar.spark:SetBlendMode("ADD")
bar.spark:SetSize(26, 34)
bar.ticks = {}
for i = 1, 9 do
    local t = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    t:SetTexture(WHITE)
    t:SetVertexColor(0, 0, 0, 0.45)
    t:SetWidth(1)
    bar.ticks[i] = t
end
bar.l, bar.r, bar.m = Text(bar, 10), Text(bar, 10), Text(bar, 10)
bar.l:SetPoint("LEFT", 5, 0)
bar.r:SetPoint("RIGHT", -5, 0)
bar.m:SetPoint("CENTER")
bar.at = 0

-- buttons that show up while your mouse is over the overlay (it never blocks a click otherwise)
local tools = CreateFrame("Frame", nil, H)
tools:SetSize(300, 18)
tools:SetPoint("TOP", H, "BOTTOM", 40, -3)
tools:Hide()
local function Btn(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetAllPoints()
    b.edge:SetColorTexture(0.35, 0.35, 0.42, 0.9)
    b.bg = b:CreateTexture(nil, "BORDER")
    b.bg:SetPoint("TOPLEFT", 1, -1)
    b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    b.bg:SetColorTexture(0.07, 0.07, 0.1, 0.95)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.12)
    b.t = b:CreateFontString(nil, "OVERLAY", h < 20 and "GameFontHighlightSmall" or "GameFontHighlight")
    b.t:SetPoint("LEFT", 4, 0)
    b.t:SetPoint("RIGHT", -4, 0)
    b.t:SetWordWrap(false)
    b.t:SetText(text)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(text, 1, 0.82, 0)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end
local toolDefs = {
    { "Skip", function() ns.MissionSkip() end, "Not this one: take me to the next best." },
    { "Pin it", function() ns.MissionPin() end, "Drop a normal map pin there, so the waypoint arrow points at it too." },
    { "Change", function() ns.ShowMissions() end, "Pick another mission." },
    { "Stop", function() ns.MissionStop() end, "End this mission." },
}
for i, d in ipairs(toolDefs) do
    local b = Btn(tools, 70, 18, d[1], d[2], d[3])
    b:SetPoint("LEFT", (i - 1) * 74, 0)
end

---------------------------------------------------------------------------
-- Two looks: a circle around the waypoint arrow (one arrow, not two), or the wide bar with a pointer of its own.
-- In the circle the goal bar is the thick ring, and the words sit under it.
---------------------------------------------------------------------------
local SEGS, RING, HUB = 48, 176, 94   -- blocks in the ring, its size, from the top of the overlay to its middle
local R = CreateFrame("Frame", nil, H)
R:SetSize(RING, RING)
R:SetPoint("CENTER", H, "TOP", 0, -HUB)
R:SetFrameLevel(18)   -- behind the arrow
R:Hide()
R.disc = R:CreateTexture(nil, "BACKGROUND", nil, -1)
R.disc:SetTexture(MEDIA .. "disc.tga")
R.disc:SetAllPoints()
R.disc:SetVertexColor(0.03, 0.03, 0.05, 1)
R.rim = R:CreateTexture(nil, "ARTWORK", nil, 1)
R.rim:SetTexture(MEDIA .. "rim.tga")
R.rim:SetBlendMode("ADD")
R.rim:SetAllPoints()
R.seg = {}
for i = 1, SEGS do
    local s = R:CreateTexture(nil, "BORDER")
    s:SetTexture(MEDIA .. "seg.tga")
    s:SetAllPoints()
    s:SetRotation(-(i - 0.5) * 2 * math.pi / SEGS)   -- clockwise from the top
    R.seg[i] = s
end
R.spark = R:CreateTexture(nil, "OVERLAY")
R.spark:SetTexture(ns.SOFT)
R.spark:SetBlendMode("ADD")
R.spark:SetSize(34, 34)
R.prog = Text(H, 11)
R.prog:SetPoint("TOP", 0, -HUB * 2 - 57)
R.prog:SetWidth(330)
R.prog:SetJustifyH("CENTER")
R.prog:Hide()
local function Ring() return Opt().style == "circle" end
-- the arrow module's arrow goes in the middle when it's on and follows the mission; else the overlay's own pointer
local function ArrowF()
    local f = _G.UglyUIArrow
    return f and ns.ArrowDock and db and db.arrow and db.arrow.enabled and Opt().arrow ~= false and f or nil
end
-- at, extra: how full (0-1), and the part that's still loot
local function PaintRing(at, extra, r, g, b)
    local key = ("%.4f %.3f %.2f%.2f%.2f"):format(at, extra, r, g, b)
    if R.key == key then return end
    R.key = key
    for i, s in ipairs(R.seg) do
        local on = math.max(0, math.min(1, at * SEGS - (i - 1)))
        local ex = math.max(0, math.min(1, (at + extra) * SEGS - (i - 1)))
        local v = 0.13 + 0.87 * math.max(on, ex * 0.42)
        s:SetVertexColor(r * v + 0.03, g * v + 0.03, b * v + 0.03, 1)
    end
    local a = math.min(at, 0.9999) * 2 * math.pi
    R.spark:ClearAllPoints()
    R.spark:SetPoint("CENTER", R, "CENTER", math.sin(a) * RING * 0.43, math.cos(a) * RING * 0.43)
    R.spark:SetVertexColor(r, g, b, 0.9)
end
local laidOut
local function Layout()
    local ring = Ring()
    if laidOut == ring then return end
    laidOut = ring
    H.bg:ClearAllPoints()
    for i, t in ipairs({ H.label, H.head, H.sub, H.hint }) do
        t:ClearAllPoints()
        t:SetJustifyH(ring and "CENTER" or "LEFT")
        if ring then t:SetPoint("TOP", 0, -HUB * 2 - ({ -2, 9, 29, 44 })[i]) else t:SetPoint("TOPLEFT", 96, -({ 5, 17, 42, 59 })[i]) end
    end
    for i, row in ipairs(H.todo) do
        row:ClearAllPoints()
        row:SetWidth(ring and 320 or 176)
        row.t:SetWidth(ring and 320 or 176)
        row.t:SetJustifyH(ring and "CENTER" or "LEFT")
        if ring then row:SetPoint("TOP", H, "TOP", 0, -HUB * 2 - 73 - (i - 1) * 13) else row:SetPoint("TOPLEFT", H, "TOPLEFT", 438, -6 - (i - 1) * 13) end
    end
    H.glow:ClearAllPoints()
    H.dist:ClearAllPoints()
    tools:ClearAllPoints()
    if ring then
        H:SetWidth(340)
        H.bg:SetPoint("TOPLEFT", H, "TOPLEFT", -45, -HUB * 2 + 10)
        H.bg:SetPoint("BOTTOMRIGHT", 45, -4)
        H.glow:SetPoint("CENTER", H, "TOP", 0, -HUB + 9)
        H.dist:SetPoint("TOP", H, "TOP", 0, -HUB - 25)
        tools:SetPoint("TOP", H, "BOTTOM", 0, -3)
    else
        H:SetSize(620, 98)
        H.bg:SetPoint("TOPLEFT", -50, 6)
        H.bg:SetPoint("BOTTOMRIGHT", 50, -6)
        H.glow:SetPoint("CENTER", H, "LEFT", 48, 14)
        H.dist:SetPoint("TOP", H.glow, "CENTER", 0, -26)
        tools:SetPoint("TOP", H, "BOTTOM", 40, -3)
    end
    R:SetShown(ring)
    for _, l in ipairs(H.lines) do l:SetShown(not ring) end
end
-- put it on the screen. Around the arrow, the arrow's own spot decides: move either one, both go
local function Dock()
    local O = Opt()
    local f = Ring() and H:IsShown() and ArrowF() or nil
    if ns.ArrowDock then ns.ArrowDock(f and (O.scale or 1) or nil) end
    H.docked = f and true or false
end
local function Place()
    local O = Opt()
    Layout()
    H:ClearAllPoints()
    local f = Ring() and ArrowF() or nil
    H.around = f or false
    H:SetClampedToScreen(not f)
    H:SetScale((O.scale or 1) * (f and db.arrow.scale or 1))
    if f then H:SetPoint("TOP", f, "CENTER", 0, HUB)
    else
        local p = Ring() and O.ringPoint or O.point
        H:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    Dock()
end
local function Around() if Ring() and (ArrowF() or false) ~= H.around then Place() end end   -- the arrow was switched on or off
H:HookScript("OnShow", Dock)
H:HookScript("OnHide", Dock)
ns.CreateMover(H, "Mission overlay", function(p)
    local f = Ring() and ArrowF()
    if f then
        local x, y = R:GetCenter()
        local k = R:GetEffectiveScale() / f:GetEffectiveScale()
        db.arrow.point = { "CENTER", "BOTTOMLEFT", x * k, y * k }
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * k, y * k)
        Place()
    elseif Ring() then db.mission.ringPoint = p
    else db.mission.point = p end
end)

---------------------------------------------------------------------------
-- No mission on: the overlay is the mission picker. Click a kind, then a goal. What needs more choices (materials,
-- flight points) opens the full window. Gone during fights; the x puts it away until the next mission or /ugo.
---------------------------------------------------------------------------
local SHORT = { place = "New places", quest = "Questing", level = "Level up", grind = "XP grind", gold = "Gold", farm = "Group farm", mats = "Materials",
                flights = "Flights", dungeon = "Dungeon", town = "Town run", bank = "Bank run" }
local FULL = { mats = true, flights = true }
local I = CreateFrame("Frame", nil, H)
I:SetAllPoints()
I:Hide()
I.title = Text(I, 15, "THICKOUTLINE")
I.note = Text(I, 11)
I.note:SetTextColor(0.78, 0.78, 0.82)
local idleKind, idleHead, idleAway   -- the kind being picked from, what was just finished, put away with the x
local mission = { H.glow, H.label, H.head, H.sub, H.hint, H.dist }
local DrawIdle
I.x = Btn(I, 18, 18, "x", function()
    idleAway = true
    H:Hide()
    ns.P("mission picker away. |cffffd200/ugo|r brings it back, or switch it off for good in /ugly > Missions.")
end, "Put this away until your next mission, or /ugo.")
I.x.t:SetJustifyH("CENTER")
I.cards, I.chips = {}, {}
local function IdleStart(kind, goal)
    local g = {}   -- a copy: the mission writes its own notes into it
    for k, v in pairs(goal or {}) do g[k] = v end
    ns.MissionStart(kind, g)
end
local function IdlePick(key)
    Sound("click")
    if FULL[key] then ns.ShowMissions(nil, nil, key) return end
    local goals = K[key].goals and K[key].goals() or {}
    if #goals == 1 then IdleStart(key, goals[1][2]) return end
    idleKind = key
    DrawIdle()
end
function DrawIdle()
    local key = idleKind
    local ring = Ring()
    Layout()
    I.title:ClearAllPoints()
    I.note:ClearAllPoints()
    I.x:ClearAllPoints()
    if ring then
        I.title:SetPoint("TOP", 0, -HUB * 2 - 3)
        I.note:SetPoint("TOP", I.title, "BOTTOM", 0, -2)
        I.x:SetPoint("TOPRIGHT", -14, -HUB * 2 - 2)
    else
        I.title:SetPoint("TOPLEFT", 14, -7)
        I.note:SetPoint("LEFT", I.title, "RIGHT", 12, -1)
        I.x:SetPoint("TOPRIGHT", -8, -5)
    end
    local r, g, b = 1, 0.82, 0.2
    if key then r, g, b = unpack(K[key].color) end
    H.tint:SetVertexColor(r, g, b, 0.07)
    for _, l in ipairs(H.lines) do l:SetVertexColor(r, g, b, 0.9) end
    R.rim:SetVertexColor(r, g, b, 1)
    if ring then PaintRing(0, 0, 0.5, 0.5, 0.6) R.spark:Hide() end
    I.title:SetTextColor(r, g, b)
    I.title:SetText(key and (K[key].name):upper() or idleHead or "PICK A MISSION")
    I.note:SetText(key and "" or idleHead and "What's next?" or "")
    for i, k in ipairs(B.ORDER) do
        local c = I.cards[i]
        if not c then
            c = Btn(I, 64, 56, "", nil)
            c.ic = c:CreateTexture(nil, "ARTWORK")
            c.ic:SetSize(28, 28)
            c.ic:SetPoint("TOP", 0, -5)
            c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            c.t:SetFont(FONT, 9, "OUTLINE")
            c.t:ClearAllPoints()
            c.t:SetPoint("BOTTOMLEFT", 1, 6)
            c.t:SetPoint("BOTTOMRIGHT", -1, 6)
            c.t:SetJustifyH("CENTER")
            c:SetScript("OnClick", function(self) IdlePick(self.key) end)
            c:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(K[self.key].name, unpack(K[self.key].color))
                GameTooltip:AddLine(K[self.key].desc or "", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            I.cards[i] = c
        end
        local w = math.min(74, math.floor((596 - (#B.ORDER - 1) * 3) / #B.ORDER))
        c:ClearAllPoints()
        if ring then   -- round the circle, on top of the ring
            local a = (i - 1) * 2 * math.pi / #B.ORDER
            c:SetSize(38, 38)
            c:SetPoint("CENTER", R, "CENTER", math.sin(a) * RING * 0.42, math.cos(a) * RING * 0.42)
            c.ic:SetPoint("TOP", 0, -4)
            c.ic:SetSize(30, 30)
        else
            c:SetSize(w, 56)
            c:SetPoint("TOPLEFT", 12 + (i - 1) * (w + 3), -32)
            c.ic:SetPoint("TOP", 0, -5)
            c.ic:SetSize(28, 28)
        end
        c.t:SetShown(not ring)
        c.key = k
        c.ic:SetTexture(K[k].icon)
        c.t:SetText(SHORT[k] or K[k].name)
        c.edge:SetColorTexture(K[k].color[1] * 0.6, K[k].color[2] * 0.6, K[k].color[3] * 0.6, 1)
        c:SetShown(key == nil)
    end
    local n = 0
    local function Chip(text, onClick)
        n = n + 1
        local c = I.chips[n]
        if not c then
            c = Btn(I, 115, 20, "", nil)
            c.t:SetJustifyH("CENTER")
            I.chips[n] = c
        end
        c:ClearAllPoints()
        if ring then c:SetPoint("TOPLEFT", 20 + ((n - 1) % 2) * 153, -HUB * 2 - 26 - math.floor((n - 1) / 2) * 22) c:SetWidth(147)
        else c:SetPoint("TOPLEFT", 12 + ((n - 1) % 5) * 120, -29 - math.floor((n - 1) / 5) * 22) c:SetWidth(115) end
        c.t:SetText(text)
        c.edge:SetColorTexture(r * 0.6, g * 0.6, b * 0.6, 1)
        c:SetScript("OnClick", onClick)
        c:Show()
    end
    if key then
        local goals = K[key].goals and K[key].goals() or {}
        if #goals == 0 then I.note:SetText(K[key].none or "Nothing here for your level.") end
        for i, o in ipairs(goals) do
            if i <= (#goals > 13 and 12 or 13) then Chip(o[1], function() IdleStart(key, o[2]) end) end
        end
        if #goals > 13 then Chip("All of them...", function() ns.ShowMissions(nil, nil, key) end) end
        Chip("< Back", function() Sound("click") idleKind = nil DrawIdle() end)
    end
    for i = n + 1, #I.chips do I.chips[i]:Hide() end
    if ring then
        if not key and not idleHead then I.note:SetText("Hover a picture, click to choose.") end
        H:SetHeight(HUB * 2 + (key and 32 + math.ceil(n / 2) * 22 or 40))
    end
end
-- switch the overlay between the two
local function Idle(on)
    if I:IsShown() == on then return end
    I:SetShown(on)
    for _, t in ipairs(mission) do t:SetShown(not on) end
    bar:SetShown(not on and not Ring())
    R.prog:SetShown(not on and Ring())
    R.spark:SetShown(not on)
    if on then
        H.arrow:Hide()
        H.icon:Hide()
        for _, row in ipairs(H.todo) do row:Hide() end
        tools:Hide()
        idleKind = nil
        DrawIdle()
    else
        idleHead, idleAway = nil, nil
    end
end
-- is it time to show the picker? Called twice a second while there's no mission
local function IdleCheck()
    local want = On() and Opt().idle ~= false and not idleAway and not InCombatLockdown()
        and not (UnitOnTaxi and ns.Truthy(UnitOnTaxi("player"))) and GetTime() - (M.t0 or GetTime()) > 2
    if not want then H:Hide() return end
    Around()
    Idle(true)
    H:SetAlpha(Opt().alpha or 1)
    H:Show()
    Dock()
end

---------------------------------------------------------------------------
-- Big text when there's something new to do
---------------------------------------------------------------------------
local splash = CreateFrame("Frame", nil, UIParent)
splash:SetSize(900, 110)
splash:SetPoint("CENTER", 0, 210)
splash:SetFrameStrata("HIGH")
splash:Hide()
splash.burst = splash:CreateTexture(nil, "BACKGROUND")
splash.burst:SetTexture(MEDIA .. "burst.tga")
splash.burst:SetBlendMode("ADD")
splash.burst:SetPoint("CENTER")
splash.line = splash:CreateTexture(nil, "BORDER")
splash.line:SetTexture(MEDIA .. "line.tga")
splash.line:SetBlendMode("ADD")
splash.line:SetSize(620, 5)
splash.line:SetPoint("CENTER", 0, -4)
splash.a = Text(splash, 38, "THICKOUTLINE")
splash.a:SetPoint("BOTTOM", splash, "CENTER", 0, 2)
splash.a:SetJustifyH("CENTER")
splash.b = Text(splash, 19)
splash.b:SetPoint("TOP", splash, "CENTER", 0, -10)
splash.b:SetJustifyH("CENTER")
splash.t, splash.life = 0, 0
splash:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local t, life = self.t, self.life
    if t >= life then self:Hide() return end
    local a = t < 0.18 and t / 0.18 or t > life - 0.6 and (life - t) / 0.6 or 1
    self:SetAlpha(a)
    self:SetScale(t < 0.18 and 1.35 - 0.35 * (t / 0.18) or 1)
    self.line:SetWidth(620 * math.min(1, t / 0.4))
    if self.big then
        self.burst:SetRotation(t * 0.35)
        local s = 260 + 160 * math.min(1, t / 0.5)
        self.burst:SetSize(s, s)
    end
end)
local function Splash(head, sub, color, big)
    splash.a:SetText(head)
    splash.b:SetText(sub or "")
    local r, g, b = unpack(color)
    splash.a:SetTextColor(r, g, b)
    splash.line:SetVertexColor(r, g, b, 1)
    splash.burst:SetVertexColor(r, g, b, 0.55)
    splash.burst:SetShown(big and true or false)
    splash.t, splash.life, splash.big = 0, big and 4.5 or 2.8, big
    splash:Show()
end
ns.MissionSplash = Splash

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local step, me, prog = nil, {}, nil
local lastKey, lastSplash = nil, 0
local path = {}        -- legs to walk: { from, to, fly } in world yards
local finishing

local function BuildPath()
    wipe(path)
    if not (step and step.spot and me.cont and not step.noTravel) then return end
    local function P(s) local c, x, y = B.Locate(s) return c and { c = c, x = x, y = y } end
    local at, to = { c = me.cont, x = me.wx, y = me.wy }, P(step.spot)
    if step.legs or step.road then   -- comes with its own way there
        for _, l in ipairs(step.legs or step.road) do
            local a, b = l[1] == "me" and at or P(l[1]), P(l[2])
            if a and b and a.c == b.c then path[#path + 1] = { a, b, l[3] } end
        end
        return
    end
    if not to or to.c ~= at.c then return end
    if step.via then
        local a, b = P(step.via), P(step.viaTo)
        if a and b then
            path[1], path[2], path[3] = { at, a }, { a, b, true }, { b, to }
            return
        end
    end
    path[1] = { at, to }
end

local function Upper(s) return (tostring(s or "")):upper() end
local function Draw()
    local c = Cur()
    if not (c and step and prog) then return end
    Idle(false)
    local ring = Ring()
    Layout()
    bar:SetShown(not ring)
    R.prog:SetShown(ring)
    local kind = K[c.kind]
    local r, g, b = unpack(step.urgent and { 1, 0.35, 0.25 } or kind.color)
    H.tint:SetVertexColor(r, g, b, 0.07)
    for _, l in ipairs(H.lines) do l:SetVertexColor(r, g, b, 0.9) end
    H.glow:SetVertexColor(r, g, b, 0.35)
    H.label:SetText(Upper(kind.title(c) .. (step.tag and "  -  " .. step.tag or "")))
    H.label:SetTextColor(r, g, b)
    local there = step.arrived
    H.head:SetText(Upper(there and step.here or step.go))
    H.head:SetTextColor(1, 1, 1)
    -- long headlines shrink rather than get cut off
    for _, size in ipairs(ring and { 19, 17, 15, 13 } or { 22, 19, 16, 14 }) do
        H.head:SetFont(FONT, size, "THICKOUTLINE")
        if (H.head.GetUnboundedStringWidth and H.head:GetUnboundedStringWidth() or H.head:GetStringWidth() or 0) <= (ring and 334 or 330) then break end
    end
    H.sub:SetText(there and (step.hereSub or "") or Upper(step.goSub or ""))
    H.sub:SetTextColor(r, g, b)
    H.hint:SetText(step.warn and ("|cffff6655" .. step.warn .. "|r") or step.hint or "")
    H.hint:SetTextColor(0.78, 0.78, 0.82)
    H.icon:SetTexture(step.icon or kind.icon)
    H.click = step.click
    local n = 0
    local list = step.todo or {}
    for i, row in ipairs(H.todo) do
        local t = list[i]
        if i == #H.todo and #list > #H.todo then
            row.t:SetText(("|cffaaaaaa+ %d more|r"):format(#list - i + 1))
        elseif t then
            row.t:SetText((t[2] == true and "|cff55dd55" or t[2] == false and "|cffffffff" or "|cffd8d8e0") ..
                (t[2] == true and "|TInterface\\RaidFrame\\ReadyCheck-Ready:11|t " or "- ") .. t[1] .. "|r")
        end
        row:SetShown(t ~= nil)
        row:EnableMouse(t ~= nil and step.click ~= nil)
        if t then n = n + 1 end
    end
    -- the goal bar
    bar.edge:SetVertexColor(r * 0.6, g * 0.6, b * 0.6, 1)
    bar.fill:SetVertexColor(r, g, b, 1)
    bar.extra:SetVertexColor(r, g, b, 0.38)
    bar.spark:SetVertexColor(r, g, b, 0.9)
    bar.l:SetText(prog.left or "")
    bar.r:SetText(prog.right or "")
    bar.m:SetText(prog.text or "")
    bar.target = math.max(0, math.min(1, prog.frac or 0))
    bar.targetX = math.max(0, math.min(1 - bar.target, prog.extra or 0))
    bar.col = { r, g, b }
    if ring then
        R.rim:SetVertexColor(r, g, b, 1)
        local a, z, m = prog.left or "", prog.right or "", prog.text or ""
        local ends = a ~= "" and z ~= "" and a .. " |cff888888to|r " .. z or a .. z
        R.prog:SetText(ends .. (ends ~= "" and m ~= "" and "  |cff888888-|r  " or "") .. m)
        R.prog:SetTextColor(r, g, b)
        for _, size in ipairs({ 11, 10, 9 }) do
            R.prog:SetFont(FONT, size, "OUTLINE")
            if (R.prog.GetUnboundedStringWidth and R.prog:GetUnboundedStringWidth() or R.prog:GetStringWidth() or 0) <= 330 then break end
        end
        H:SetHeight(HUB * 2 + 76 + n * 13)
        return
    end
    local w = bar:GetWidth() or 500
    for i, t in ipairs(bar.ticks) do
        t:ClearAllPoints()
        t:SetPoint("TOP", bar, "TOPLEFT", w * i / 10, 0)
        t:SetPoint("BOTTOM", bar, "BOTTOMLEFT", w * i / 10, 0)
    end
end

-- goal reached (or nothing left): celebrate, then ask what's next. Never in the middle of a fight.
local function Finish(c, why)
    if InCombatLockdown() then finishing = true return end
    finishing = nil
    local kind = K[c.kind]
    local head = Upper(kind.finished(c))
    local took = (c.played or 0) > 90 and ("That took " .. B.Hours(c.played / 3600) .. ".") or ""
    B.Char().mission = nil
    step, prog, lastKey = nil, nil, nil
    wipe(path)
    H:Hide()
    Splash(head, took, kind.color, true)
    Sound("victory")
    ns.P(("|cff66ff66%s|r %s"):format(head, took))
    if kind.after and kind.after(c) then return end   -- it knows what comes next
    if Opt().idle ~= false then   -- the overlay asks what's next
        idleAway, idleHead, idleKind = nil, head, nil
        IdleCheck()
        DrawIdle()
        return
    end
    C_Timer.After(3, function()
        if not Cur() and not InCombatLockdown() then ns.ShowMissions(head, (took ~= "" and took .. " " or "") .. (why or "What do you want to focus on next?")) end
    end)
end

local function Think()
    Around()
    local c = Cur()
    if not c then step = nil IdleCheck() return end
    local kind = K[c.kind]
    if not kind then B.Char().mission = nil H:Hide() return end
    if (c.kind == "gold" or kind.earns) and not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then c.bags = B.BagValue() end
    prog = kind.progress(c)
    if prog.done then Finish(c) return end
    local err
    step, me, err = B.Now(c, Opt())
    me = me or {}
    if not step then
        if err then
            step = { key = "err", noTravel = true, arrived = true, here = "SOMETHING'S OFF", hereSub = err, todo = {} }
        elseif c.kind == "quest" then
            if not (ns.QuestZoneInfo and ns.QuestZoneInfo().quests) or GetTime() - (M.t0 or 0) < 12 then H:Hide() return end   -- the log is still loading
            Finish(c, "No more zone quests in your log. What next?") return
        else
            step = { key = "none", noTravel = true, arrived = true, here = "NOTHING LEFT TO TRY", hereSub = "You skipped every spot I know. Change the mission, or start it again.", todo = {} }
        end
    end
    prog = kind.progress(c)
    H:SetShown(true)
    Dock()
    BuildPath()
    Draw()
    if ns.MissionSyncArrow then ns.MissionSyncArrow() end
    -- new thing to do: say it big, once
    local key = step.key .. (step.arrived and "|here" or "") .. (step.via and step.viaTo and "|fly" or step.via and "|road" or "") .. (step.phase or "") .. (step.quest and c.questDone and "|done" or "")
    if step.loop then key = step.key .. (step.arrived and "|here" or "") end
    if key ~= lastKey then
        local first = lastKey == nil
        lastKey = key
        local now = GetTime()
        if Opt().splash and not InCombatLockdown() and (first or now - lastSplash > 4) and not step.taxi then
            lastSplash = now
            local there = step.arrived
            Splash(Upper(there and step.here or step.go), there and step.hereSub or Upper(step.goSub), step.urgent and { 1, 0.4, 0.3 } or kind.color)
            if not first then Sound("quest") end
        end
    end
    if ns.MissionMapDraw then ns.MissionMapDraw() end
end
function ns.MissionRefresh() if ns.Guard then ns.Guard("Missions", Think) else Think() end end

local synced, starZone   -- the quest we put the arrow on; let go of it when the mission changes
local function FreeArrow()
    if synced and ns.ArrowQuest and ns.ArrowQuest() == synced then ns.ArrowSetQuest(nil) end
    synced = nil
end
function ns.MissionStart(kind, goal)
    db = db or ns.GetDB()
    local c = { kind = kind, played = 0, skip = {} }
    for k, v in pairs(goal or {}) do c[k] = v end
    if K[kind].start then K[kind].start(c) end
    local old = Cur()
    if old and K[old.kind] and K[old.kind].stopped then K[old.kind].stopped(old) end   -- a group farm: tell the party
    FreeArrow()
    B.Char().mission = c
    lastKey, step, finishing, bar.at = nil, nil, nil, 0
    Sound("start")
    ns.MissionRefresh()
end
function ns.MissionStop(quiet)
    if not Cur() then return end
    local hunted = Cur().kind == "hunt" and Cur()
    if hunted then B.huntOff = true end   -- don't start it again by itself
    local was = Cur()
    FreeArrow()
    B.Char().mission = nil
    if K[was.kind] and K[was.kind].stopped and K[was.kind].stopped(was) then ns.P("back to your mission from before.") return end
    if hunted and B.Resume(hunted) then ns.P("hunt off, back to your mission.") return end
    step, prog, lastKey, finishing = nil, nil, nil, nil
    wipe(path)
    H:Hide()
    idleHead, idleAway = nil, nil
    IdleCheck()
    if ns.MissionMapDraw then ns.MissionMapDraw() end
    if not quiet then ns.P("mission off." .. (Opt().idle == false and " |cffffd200/umission|r picks a new one." or "")) end
end
function ns.MissionSkip()
    local c = Cur()
    if not (c and step) or step.urgent then return end
    c.skip = c.skip or {}
    if c.kind == "dungeon" or c.kind == "town" then ns.ShowMissions() return end
    if c.kind == "place" and step.main then
        if c.there then c.n = 99 ns.MissionRefresh() else ns.ShowMissions() end
        return
    end
    if c.kind == "farm" and not c.host then ns.P("only " .. (c.by or "the host") .. " can move the group farm. Stop takes you out of it.") return end
    c.skip[step.key] = true
    if c.kind == "gold" and c.farm == step.key and step.arrived then
        B.GoldSkipped(step.key)
        ns.P("noted. That spot goes down the list for your next 2 levels.")
    end
    c.camp, c.farm, c.spotI, c.lzone, c.quest = nil, nil, nil, nil, nil
    lastSplash = 0
    ns.MissionRefresh()
end
---------------------------------------------------------------------------
-- The waypoint arrow: same target as the overlay
---------------------------------------------------------------------------
local function OnQuests()   -- running a mission made of quests, with the arrow following it
    local c = Cur()
    return c and (c.kind == "level" or c.kind == "quest") and Opt().arrow ~= false and c or nil
end
ns.MissionOnQuests = OnQuests
function ns.MissionZone() local c = OnQuests() return c and c.zone or nil end   -- the quest log's star goes on this zone
-- for Uggo: what the mission wants right now
function ns.MissionNow()
    local c = Cur()
    if not c or not step or step.taxi or step.key == "err" or step.key == "none" then return nil end
    return { key = step.key, quest = step.quest, title = step.title, done = c.questDone, quests = OnQuests() ~= nil,
        text = step.arrived and ((step.here or "") .. ", " .. (step.hereSub or "")) or ((step.go or "") .. " " .. (step.goSub or "")) }
end
-- where the overlay points right now: map, x, y, label. nil = no mission for the arrow; false = nothing to point at.
-- quests = only answer for the quest missions (those beat a quest the arrow was told about earlier)
function ns.MissionArrow(quests)
    local c = Cur()
    if not c or Opt().arrow == false or not step or step.taxi or step.key == "err" or step.key == "none" then return nil end
    if quests and not OnQuests() then return nil end
    local s = step.legs and step.legs[1] and step.legs[1][2] or step.via or step.spot
    if step.noTravel or not (s and B.Locate(s)) then return false end
    return s.map, s.mx, s.my, step.title or step.go
end
-- you clicked a quest yourself (tracker, map): the mission does that one next, then carries on
function ns.MissionPickQuest(id)
    local c = OnQuests()
    if not (c and id) then return false end
    if step and step.quest == id then return true end
    for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).quests or {}) do
        if q.id == id then
            c.pick, c.pickDone = id, q.done and true or false
            if c.skip then c.skip["q" .. id] = nil end
            ns.P(("mission: |cffffd200%s|r is next."):format(q.title))
            ns.MissionRefresh()
            return true
        end
    end
    return false
end
local function SyncArrow()   -- the tracker's highlight and the game's own quest marker go along too. Never over your own pin
    if not (step and step.quest and OnQuests() and ns.ArrowSetQuest and ns.ArrowQuest) then return end
    if ns.ArrowQuest() ~= step.quest and not (ns.ArrowOnPin and ns.ArrowOnPin()) then ns.ArrowSetQuest(step.quest) end
    synced = step.quest
    local z = ns.MissionZone()
    if z ~= starZone then starZone = z if ns.QuestLogRefresh then ns.QuestLogRefresh() end end
end
ns.MissionSyncArrow = SyncArrow

function ns.MissionPin()
    local s = step and (step.via or step.spot)
    if not (s and B.Locate(s)) or not (C_Map.SetUserWaypoint and UiMapPoint) then ns.P("nothing to pin right now.") return end
    if pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(s.map, s.mx, s.my)) then
        if ns.ArrowPointPin then pcall(ns.ArrowPointPin) end
        ns.P("pinned it on your map.")
    end
end

---------------------------------------------------------------------------
-- Breadcrumbs: dots from you to where you're going, marching the way you should walk
---------------------------------------------------------------------------
local function DotPool(parent, layer)
    local pool = { n = 0 }
    function pool:Get()
        self.n = self.n + 1
        local d = self[self.n]
        if not d then
            d = parent:CreateTexture(nil, layer or "OVERLAY")
            d:SetTexture(MEDIA .. "dot.tga")
            self[self.n] = d
        end
        d:Show()
        return d
    end
    function pool:Done() for i = self.n + 1, #self do self[i]:Hide() end end
    return pool
end

local mapF, mapDots, mapRing, nums
local mapT = { id = nil }
-- world yards -> this map's 0-1, worked out from the map's corners
local function MapFrameFor(id)
    if mapT.id ~= id then
        local c0, n0, w0 = B.World(id, 0, 0)
        local c1, n1, w1 = B.World(id, 1, 1)
        mapT.id = id
        mapT.ok = c0 and c1 and c0 == c1 and n0 ~= n1 and w0 ~= w1
        mapT.c, mapT.n0, mapT.w0, mapT.dn, mapT.dw = c0, n0, w0, mapT.ok and n1 - n0, mapT.ok and w1 - w0
    end
    return mapT.ok and mapT
end
local function ToMap(t, wx, wy) return (wy - t.w0) / t.dw, (wx - t.n0) / t.dn end

local function DrawWorldMap(phase)
    local WM = WorldMapFrame
    local canvas = WM and WM.ScrollContainer and WM.ScrollContainer.Child
    local c = Cur()
    if not (canvas and WM:IsShown()) then if mapF then mapF:Hide() end return end
    local id = WM.GetMapID and N(WM:GetMapID())
    local t = c and step and Opt().mapTrail and id and MapFrameFor(id)
    if not t then if mapF then mapF:Hide() end return end
    if not mapF then
        mapF = CreateFrame("Frame", nil, canvas)
        mapF:SetAllPoints()
        mapDots = DotPool(mapF)
        mapRing = mapF:CreateTexture(nil, "OVERLAY", nil, 3)
        mapRing:SetTexture(MEDIA .. "ring.tga")
    end
    mapF:SetFrameStrata(canvas:GetFrameStrata())
    mapF:SetFrameLevel(canvas:GetFrameLevel() + 2440)
    mapF:Show()
    local W, HH = canvas:GetWidth(), canvas:GetHeight()
    local size = math.max(7, W * 0.0085)
    local r, g, b = unpack(K[c.kind].color)
    mapDots.n = 0
    local function Dot(x, y, s, cr, cg, cb, a)
        if x < 0 or x > 1 or y < 0 or y > 1 or mapDots.n >= 260 then return end
        local d = mapDots:Get()
        d:SetSize(s, s)
        d:SetVertexColor(cr, cg, cb, a)
        d:ClearAllPoints()
        d:SetPoint("CENTER", canvas, "TOPLEFT", x * W, -y * HH)
    end
    local function Leg(x1, y1, x2, y2, gap, s, cr, cg, cb, a, move)
        local dx, dy = (x2 - x1) * W, (y2 - y1) * HH
        local len = math.sqrt(dx * dx + dy * dy)
        local p = gap * (move and phase or 0.5)
        while p < len do
            local f = p / len
            Dot(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, s, cr, cg, cb, a)
            p = p + gap
        end
    end
    -- gathering: the whole loop, faint, with a dot at every stop
    if step.loop then
        local pts = step.loop
        for i, p in ipairs(pts) do
            local q = pts[i % #pts + 1]
            local ca, ax, ay = B.Locate(p)
            local cb2, bx, by = B.Locate(q)
            if ca == t.c and cb2 == t.c then
                local x1, y1 = ToMap(t, ax, ay)
                local x2, y2 = ToMap(t, bx, by)
                Leg(x1, y1, x2, y2, size * 1.5, size * 0.5, 1, 1, 1, 0.55)
                Dot(x1, y1, size * 1.25, r, g, b, 0.9)
            end
        end
    end
    -- flight points: the rest of the route, faint, with the stops numbered
    for _, s in ipairs(nums or {}) do s:Hide() end
    if step.route then
        local pts = {}
        for i, stop in ipairs(step.route) do
            for _, l in ipairs(stop.legs) do
                local ca, ax, ay = B.Locate(l[1])
                local cb2, bx, by = B.Locate(l[2])
                if ca == t.c and cb2 == t.c then
                    local x1, y1 = ToMap(t, ax, ay)
                    local x2, y2 = ToMap(t, bx, by)
                    if l[3] then Leg(x1, y1, x2, y2, size * 2.4, size * 0.45, 0.55, 0.85, 1, 0.5)
                    else Leg(x1, y1, x2, y2, size * 1.6, size * 0.5, 1, 1, 1, 0.5) end
                end
            end
            local cc, wx, wy = B.Locate(stop.spot)
            if cc == t.c then
                local x, y = ToMap(t, wx, wy)
                if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    nums = nums or {}
                    local f = nums[i]
                    if not f then f = Text(mapF, 12, "THICKOUTLINE") nums[i] = f end
                    f:SetFont(FONT, math.max(10, size * 1.7), "THICKOUTLINE")
                    f:SetText(i)
                    f:SetTextColor(i == 1 and 1 or r, i == 1 and 1 or g, i == 1 and 1 or b)
                    f:ClearAllPoints()
                    f:SetPoint("BOTTOMLEFT", canvas, "TOPLEFT", x * W + size * 0.7, -y * HH + size * 0.5)
                    f:Show()
                end
            end
        end
    end
    local tx, ty
    for _, l in ipairs(path) do
        if l[1].c == t.c then
            local x1, y1 = ToMap(t, l[1].x, l[1].y)
            local x2, y2 = ToMap(t, l[2].x, l[2].y)
            if l[3] then Leg(x1, y1, x2, y2, size * 2.6, size * 0.7, 0.55, 0.85, 1, 0.9, true)
            else Leg(x1, y1, x2, y2, size * 1.9, size, r, g, b, 1, true) end
            tx, ty = x2, y2
        end
    end
    mapDots:Done()
    if not tx and step.spot then
        local cc, wx, wy = B.Locate(step.spot)
        if cc == t.c then tx, ty = ToMap(t, wx, wy) end
    end
    if tx and tx >= 0 and tx <= 1 and ty >= 0 and ty <= 1 then
        local s = size * (3.4 + 0.9 * math.sin(GetTime() * 4))
        mapRing:SetSize(s, s)
        mapRing:SetVertexColor(r, g, b, 1)
        mapRing:ClearAllPoints()
        mapRing:SetPoint("CENTER", canvas, "TOPLEFT", tx * W, -ty * HH)
        mapRing:Show()
    else mapRing:Hide() end
end

local mini = CreateFrame("Frame", nil, Minimap)
mini:SetAllPoints()
mini:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 4)
mini:Hide()
local miniDots = DotPool(mini)
local miniRing = mini:CreateTexture(nil, "OVERLAY", nil, 3)
miniRing:SetTexture(MEDIA .. "ring.tga")
local RADIUS = { [0] = 233.3, 200, 166.7, 133.3, 100, 66.7 }   -- yards from the middle to the edge, by zoom, outdoors
local function DrawMinimap(phase, wx, wy, facing)
    local c = Cur()
    local leg = path[1]
    if not (c and step and leg and wx and Opt().miniTrail) or not Minimap:IsVisible() then mini:Hide() return end
    mini:Show()
    local yards = C_Minimap and C_Minimap.GetViewRadius and N(C_Minimap.GetViewRadius()) or RADIUS[N(Minimap:GetZoom()) or 0] or 200
    local half = (Minimap:GetWidth() or 140) / 2
    local r, g, b = unpack(K[c.kind].color)
    local turn = GetCVar and GetCVar("rotateMinimap") == "1" and facing or 0
    local cs, sn = math.cos(turn), math.sin(turn)
    local function Put(d, n, w)   -- yards north / west of you
        local x, y = -w / yards * half, n / yards * half
        d:ClearAllPoints()
        d:SetPoint("CENTER", mini, "CENTER", x * cs + y * sn, -x * sn + y * cs)
    end
    local dn, dw = leg[2].x - wx, leg[2].y - wy
    local len = math.sqrt(dn * dn + dw * dw)
    miniDots.n = 0
    local gap = yards / 7
    local p, stop = gap * phase, math.min(len, yards * 0.9)
    if p < yards * 0.08 then p = p + gap end
    while p < stop and len > 0 do
        local d = miniDots:Get()
        d:SetSize(7, 7)
        d:SetVertexColor(r, g, b, 1)
        Put(d, dn * p / len, dw * p / len)
        p = p + gap
    end
    miniDots:Done()
    if len < yards * 0.95 then
        local s = 17 + 4 * math.sin(GetTime() * 4)
        miniRing:SetSize(s, s)
        miniRing:SetVertexColor(r, g, b, 1)
        Put(miniRing, dn, dw)
        miniRing:Show()
    else miniRing:Hide() end
end
function ns.MissionMapDraw() DrawWorldMap((GetTime() * 0.9) % 1) end

---------------------------------------------------------------------------
-- Keeping it moving
---------------------------------------------------------------------------
local tick = CreateFrame("Frame")
local tFast, tThink, tMap = 0, 0, 0
tick:SetScript("OnUpdate", function(_, dt)
    local c = Cur()
    if not c then
        if mini:IsShown() or (mapF and mapF:IsShown()) then mini:Hide() if mapF then mapF:Hide() end end
        tThink = tThink + dt
        if tThink > 0.5 then tThink = 0 IdleCheck() end
        return
    end
    c.played = (c.played or 0) + math.min(dt, 1)
    tThink = tThink + dt
    if tThink > 1 then
        tThink = 0
        if finishing then if not InCombatLockdown() then Finish(c) end return end
        ns.MissionRefresh()
    end
    if not (step and H:IsShown()) then return end
    -- smooth bar
    if bar.target then
        local w = bar:GetWidth() or 0
        bar.at = bar.at + (bar.target - bar.at) * math.min(1, dt * 4)
        if Ring() and bar.col then
            PaintRing(bar.at, bar.targetX or 0, bar.col[1], bar.col[2], bar.col[3])
            R.spark:SetAlpha(0.6 + 0.4 * math.sin(GetTime() * 5))
        end
        bar.fill:SetWidth(math.max(0.01, w * bar.at))
        bar.extra:SetWidth(math.max(0.01, w * (bar.targetX or 0)))
        bar.extra:SetShown((bar.targetX or 0) > 0.001)
        bar.spark:SetPoint("CENTER", bar, "LEFT", w * bar.at, 0)
        bar.spark:SetAlpha(0.6 + 0.4 * math.sin(GetTime() * 5))
    end
    tFast, tMap = tFast + dt, tMap + dt
    if tFast < 0.04 then return end
    tFast = 0
    local O = Opt()
    -- quieter in a fight; the buttons only come out under your mouse
    local fight = O.dimCombat and InCombatLockdown()
    H:SetAlpha((O.alpha or 1) * (fight and 0.35 or 1))
    tools:SetShown(not fight and (H:IsMouseOver() or tools:IsMouseOver(6, -6, -6, 6)))
    -- pointer
    local _, _, _, cont, wx, wy = B.Me()
    local facing = GetPlayerFacing and N(GetPlayerFacing())
    local to = path[1] and path[1][2]
    local yards
    if to and cont == to.c and wx then
        local dn, dw = to.x - wx, to.y - wy
        yards = math.sqrt(dn * dn + dw * dw)
        if facing then H.arrow:SetRotation(math.atan2(dw, dn) - facing) end
    end
    local point = O.pointer and yards and facing and not step.taxi and (not step.arrived or (step.loop and yards > 12))
    -- in the circle the waypoint arrow does the pointing; with nowhere to point (or once you're there), the icon
    local docked, own = H.docked, false
    if docked then
        own = ns.ArrowHasTarget()
        point = false
    end
    H.arrow:SetShown(point and true or false)
    H.icon:SetShown(not point and not own)
    H.glow:SetShown(not own)
    if point then
        local r, g, b = unpack(step.urgent and { 1, 0.35, 0.25 } or K[c.kind].color)
        H.arrow:SetVertexColor(r, g, b)
        H.arrow:SetSize(52 + 3 * math.sin(GetTime() * 5), 52 + 3 * math.sin(GetTime() * 5))
    end
    H.dist:SetText(own and "" or yards and (not step.arrived or step.loop) and (yards >= 1000 and ("%.1fk yards"):format(yards / 1000) or math.floor(yards + 0.5) .. " yards")
        or step.arrived and not step.noTravel and "You're here" or "")
    local phase = (GetTime() * 0.9) % 1
    DrawMinimap(phase, cont and to and cont == to.c and wx, wy, facing or 0)
    if tMap > 0.08 then tMap = 0 DrawWorldMap(phase) end
end)

---------------------------------------------------------------------------
-- The window: pick a mission (and "what next?" when one is done)
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIMissionPick", UIParent)
W:SetSize(600, 508)
W:SetPoint("CENTER", 0, 30)
W:SetFrameStrata("DIALOG")
W:SetToplevel(true)
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIMissionPick")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -3)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
W.burst = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.burst:SetTexture(MEDIA .. "burst.tga")
W.burst:SetBlendMode("ADD")
W.burst:SetSize(150, 150)
W.burst:SetPoint("CENTER", W, "TOP", 0, -30)
W.title = Text(W, 24, "THICKOUTLINE")
W.title:SetPoint("TOP", 0, -14)
W.sub = Text(W, 13)
W.sub:SetPoint("TOP", 0, -44)
W.sub:SetTextColor(0.85, 0.85, 0.9)
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close.t:SetJustifyH("CENTER")
close:SetPoint("TOPRIGHT", -6, -6)

local sel, choice, matGroup, matItem, matN = "level", nil, "Leather", nil, 50
local fScope, fWant   -- flight points: which ones, and the one to start with
local Show
local cards = {}
for i, key in ipairs(B.ORDER) do
    local k = K[key]
    local b = Btn(W, 176, 36, "", function() sel, choice = key, nil Sound("click") Show() end)
    b:SetPoint("TOPLEFT", 12, -72 - (i - 1) * 39)
    b.ic = b:CreateTexture(nil, "ARTWORK")
    b.ic:SetTexture(k.icon)
    b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.ic:SetSize(30, 30)
    b.ic:SetPoint("LEFT", 6, 0)
    b.t:ClearAllPoints()
    b.t:SetPoint("LEFT", b.ic, "RIGHT", 8, 0)
    b.t:SetText(k.name)
    b.key = key
    cards[i] = b
end
local pane = CreateFrame("Frame", nil, W)
pane:SetPoint("TOPLEFT", 200, -72)
pane:SetPoint("BOTTOMRIGHT", -12, 12)
pane.name = Text(pane, 18)
pane.name:SetPoint("TOPLEFT", 0, -2)
pane.desc = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
pane.desc:SetPoint("TOPLEFT", 0, -26)
pane.desc:SetWidth(384)
pane.desc:SetJustifyH("LEFT")
pane.desc:SetSpacing(2)
pane.ask = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
pane.ask:SetPoint("TOPLEFT", 0, -84)
pane.note = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
pane.note:SetPoint("BOTTOMLEFT", 0, 40)
pane.note:SetWidth(384)
pane.note:SetJustifyH("LEFT")
local chips = {}
local chipN = 0
local function Chip(text, x, y, w, on, onClick)
    chipN = chipN + 1
    local b = chips[chipN]
    if not b then b = Btn(pane, 60, 22, "", nil) b.t:SetJustifyH("CENTER") chips[chipN] = b end
    b:SetSize(w, 22)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -y)
    b.t:SetText(text)
    local r, g, bl = unpack(K[sel].color)
    b.edge:SetColorTexture(on and r or 0.3, on and g or 0.3, on and bl or 0.36, 1)
    b.bg:SetColorTexture(on and r * 0.3 or 0.07, on and g * 0.3 or 0.07, on and bl * 0.3 or 0.1, 1)
    b:SetScript("OnClick", function() Sound("click") onClick() Show() end)
    b:Show()
end
local go = Btn(pane, 200, 30, "START", function()
    if not choice then return end
    W:Hide()
    ns.MissionStart(sel, choice)
end)
go:SetPoint("BOTTOMRIGHT", 0, 0)
go.t:SetJustifyH("CENTER")
local stop = Btn(pane, 150, 30, "Stop this mission", function() ns.MissionStop() W:Hide() end)
stop:SetPoint("BOTTOMLEFT", 0, 0)
stop.t:SetJustifyH("CENTER")

function Show()
    local k = K[sel]
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 1)
    for _, c in ipairs(cards) do
        local on = c.key == sel
        local cr, cg, cb = unpack(K[c.key].color)
        c.edge:SetColorTexture(on and cr or 0.25, on and cg or 0.25, on and cb or 0.3, 1)
        c.bg:SetColorTexture(on and cr * 0.22 or 0.06, on and cg * 0.22 or 0.06, on and cb * 0.22 or 0.09, 1)
    end
    local cr, cg, cb = unpack(k.color)
    pane.name:SetText(k.name)
    pane.name:SetTextColor(cr, cg, cb)
    pane.desc:SetText(k.desc)
    pane.note:SetText("")
    chipN = 0
    local x, y = 0, 104
    local function Flow(list, w, isOn, pick)
        for _, o in ipairs(list) do
            if x + w > 386 then x, y = 0, y + 26 end
            Chip(o[1], x, y, w, isOn(o), function() pick(o) end)
            x = x + w + 5
        end
        x, y = 0, y + 32
    end
    if sel == "mats" then
        pane.ask:SetText("What do you need?")
        local groups, seen = {}, {}
        for _, m in ipairs(B.MATS) do if not seen[m.grp] then seen[m.grp] = true groups[#groups + 1] = { m.grp } end end
        Flow(groups, 60, function(o) return o[1] == matGroup end, function(o) matGroup, matItem = o[1], nil end)
        local items = {}
        for _, m in ipairs(B.MATS) do if m.grp == matGroup then items[#items + 1] = { m.name, m } end end
        if not matItem and items[1] then
            -- start on the one that fits you: your profession skill, or your level
            local lvl, profs = N(UnitLevel("player")) or 1, B.Professions()
            matItem = items[1][2]
            for _, o in ipairs(items) do
                local m = o[2]
                local low = 99
                for _, s in ipairs(m.spots or {}) do low = math.min(low, s[1]) end
                if (m.loops and (m.skill or 1) <= (profs[m.prof] or 1)) or (m.spots and low <= lvl) then matItem = m end
            end
        end
        Flow(items, #items > 16 and 93 or 125, function(o) return o[2] == matItem end, function(o) matItem = o[2] end)
        Flow({ { "20", 20 }, { "50", 50 }, { "100", 100 }, { "200", 200 }, { "500", 500 } }, 60, function(o) return o[2] == matN end, function(o) matN = o[2] end)
        if matItem then
            local have = B.Have(matItem.id)
            choice = { item = matItem.id, name = matItem.name, goal = have + matN }
            local t = ("%d more %s (you have %d)."):format(matN, matItem.name, have)
            if matItem.prof then
                local p = B.Professions()[matItem.prof]
                if not p then t = t .. (" |cffff6655Needs %s, which you don't have.|r"):format(matItem.prof)
                elseif matItem.skill and p < matItem.skill then t = t .. (" |cffff6655Needs %s %d, you have %d.|r"):format(matItem.prof, matItem.skill, p) end
            end
            pane.note:SetText(t)
        end
    elseif sel == "flights" then
        pane.ask:SetText("Which ones?")
        local cur = Cur()
        if fScope == nil then
            fScope, fWant = "level", nil
            if cur and cur.kind == "flights" then fScope, fWant = cur.scope or "level", cur.want end
        end
        Flow({ { "Fit my level", "level" }, { "Kalimdor", 1 }, { "Eastern Kingdoms", 0 }, { "Every one", "all" }, { "Just one", "one" } }, 125,
            function(o) return o[2] == fScope end, function(o) fScope, fWant = o[2], nil end)
        local list, st, cont = B.Flights.Missing(fScope)
        if not list then
            pane.note:SetText("Needs the World map module: /ugly > Modules.")
            choice = nil
        elseif #list == 0 then
            pane.note:SetText("You have all of these. Nice!")
            choice = nil
        else
            local opts, ok = {}, false
            if fScope ~= "one" then opts[1] = { "Best route" } end
            for i, m in ipairs(list) do if #opts < 15 then opts[#opts + 1] = { m[1], m[1] } end if m[1] == fWant then ok = true end end
            if not ok then fWant = fScope == "one" and list[1][1] or nil end
            Flow(opts, 125, function(o) return o[2] == fWant end, function(o) fWant = o[2] end)
            choice = { scope = fScope, want = fWant, only = fScope == "one" and fWant or nil }
            local note = (fScope == "one" and "%d to pick from, closest first." or "%d left to get, closest first. Best route = least travel in all; pick a name, or click one on the world map later, to do that one first."):format(#list)
            if cont and not st.checked[cont] then note = note .. " |cffffd200Talk to any flight master once so I can see which ones you have.|r" end
            pane.note:SetText(note)
        end
    else
        local goals = k.goals and k.goals() or {}
        pane.ask:SetText(#goals > 1 and (sel == "dungeon" and "Which one?" or "What's the goal?") or "")
        if #goals == 0 then pane.note:SetText(k.none or "Nothing here for your level.") choice = nil end
        local found
        for _, o in ipairs(goals) do if choice and o[1] == W.pick then found, choice = true, o[2] end end
        if not found and goals[1] then
            local d = goals[1]
            if sel == "level" then for _, o in ipairs(goals) do if o[2].goal % 10 == 0 then d = o break end end end
            if sel == "gold" and goals[3] then d = goals[3] end
            W.pick, choice = d[1], d[2]
        end
        Flow(goals, (sel == "dungeon" or sel == "place") and 190 or #goals == 4 and 188 or 125, function(o) return o[1] == W.pick end, function(o) W.pick, choice = o[1], o[2] end)
    end
    for i = chipN + 1, #chips do chips[i]:Hide() end
    go.edge:SetColorTexture(cr, cg, cb, 1)
    go.bg:SetColorTexture(cr * 0.35, cg * 0.35, cb * 0.35, 1)
    go:SetAlpha(choice and 1 or 0.4)
    stop:SetShown(Cur() ~= nil)
    go.t:SetText(Cur() and "SWITCH TO THIS" or "START")
end

function ns.ShowMissions(title, sub, kind)
    db = db or ns.GetDB()
    if not On() then ns.P("Missions are switched off: /ugly > Modules.") return end
    local done = title ~= nil
    W.title:SetText(title or "WHAT'S THE MISSION?")
    W.sub:SetText(sub or "One thing at a time. Pick a goal and follow the overlay.")
    W.title:SetTextColor(1, done and 0.85 or 1, done and 0.3 or 1)
    W.burst:SetShown(done)
    W.burst:SetVertexColor(1, 0.75, 0.2, 0.7)
    local c = Cur()
    if c then sel = c.kind end
    if kind and K[kind] then sel = kind end
    idleAway = nil
    if (sel == "level" or sel == "grind") and (N(UnitLevel("player")) or 1) >= 60 then sel = "gold" end
    choice, fScope = nil, nil
    W:Show()
    W:Raise()
    Show()
    if ns.ToFront then ns.ToFront(W) end
end

SLASH_UGLYUIMISSION1, SLASH_UGLYUIMISSION2 = "/umission", "/ugo"
SlashCmdList.UGLYUIMISSION = function(msg)
    msg = ((msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    if msg == "stop" or msg == "off" then ns.MissionStop()
    elseif msg == "skip" or msg == "next" then ns.MissionSkip()
    elseif msg == "pin" then ns.MissionPin()
    elseif msg == "join" and ns.FarmJoin then ns.FarmJoin()
    elseif msg == "bank" then ns.MissionStart("bank", {})
    elseif msg == "party" or msg == "group" then ns.ShowMissions(nil, nil, "farm")
    elseif W:IsShown() then W:Hide()
    else ns.ShowMissions() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local cash
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if e == "QUEST_ACCEPTED" then pcall(B.EscortStart, N(a2) or N(a1)) end
    if e == "PLAYER_ENTERING_WORLD" and a1 == true and B.Char().escort then B.Char().escort = nil end   -- logged out: they're gone
    if e == "MERCHANT_SHOW" then
        if CanMerchantRepair and ns.Truthy(CanMerchantRepair()) and C_Map and C_Map.GetBestMapForUnit then
            local m = N(C_Map.GetBestMapForUnit("player"))
            local p = m and C_Map.GetPlayerMapPosition(m, "player")
            if p then pcall(B.SawRepairs, ns.Known(UnitName("npc")), m, N(p.x), N(p.y)) end
        end
        return
    end
    local c = Cur()
    if e == "PLAYER_ENTERING_WORLD" then M.t0 = GetTime() mapT.id = nil if c then c.spotQ, c.at, c.got = nil, nil, nil end end
    if not c and e == "PLAYER_LEVEL_UP" and I:IsShown() then C_Timer.After(1, function() if I:IsShown() then DrawIdle() end end) end   -- goals by level
    if not c then return end
    if e == "QUEST_ACCEPTED" then   -- new quests: look again at what's closest, and at where your quests are
        local z, now = GetRealZoneText and GetRealZoneText() or "", GetTime()
        if not (c.got and c.got.z == z and now >= c.got.t and now - c.got.t < 1200) then c.got = { z = z, n = 0 } end
        c.got.n, c.got.t, c.repick = c.got.n + 1, now, now
    end
    if e == "QUEST_ACCEPTED" and c.there then c.n = (c.n or 0) + 1 end
    if e == "QUEST_TURNED_IN" and c.kind == "quest" then c.did = (c.did or 0) + 1 end
    -- gold: what you post at the auction house still counts; when the mail pays out, it turns into cash
    if c.kind == "gold" or K[c.kind] and K[c.kind].earns then
        if e == "AUCTION_HOUSE_CLOSED" then
            local now = B.BagValue()
            c.auc = (c.auc or 0) + math.max(0, (c.bags or 0) - now)
            c.bags = now
        elseif e == "PLAYER_MONEY" then
            local m = N(GetMoney()) or 0
            if cash and m > cash and MailFrame and MailFrame:IsShown() then c.auc = math.max(0, (c.auc or 0) - (m - cash)) end
        end
    end
    cash = N(GetMoney()) or cash
    if c.kind == "town" and c.ticks then
        if e == "MERCHANT_CLOSED" then c.ticks.sell = true if B.Durability() > 0.95 then c.ticks.repair = true end
        elseif e == "MAIL_CLOSED" then c.ticks.mail = true
        elseif e == "TRAINER_CLOSED" then c.ticks.train = true
        elseif e == "AUCTION_HOUSE_CLOSED" then c.ticks.ah = true end
    end
    tThink = math.max(tThink, 0.7)   -- look again in a moment
end)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
                     "PLAYER_MONEY", "MERCHANT_SHOW", "MERCHANT_CLOSED", "MAIL_CLOSED", "TRAINER_CLOSED", "AUCTION_HOUSE_CLOSED", "ZONE_CHANGED_NEW_AREA",
                     "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "TAXIMAP_CLOSED" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function M.init()
    db = ns.GetDB()
    if not db.mission.barBack then db.mission.barBack, db.mission.style = true, "bar" end   -- the circle was the default for a day: an option now
    M.t0 = GetTime()
    local c = B.Char().mission
    if c then c.spotQ, c.at = nil, nil end
end
function M.apply()
    db = ns.GetDB()
    local O = Opt()
    Place()
    if I:IsShown() then DrawIdle() end
    if Cur() and step then ns.MissionRefresh() end
    if not Cur() then IdleCheck() end
    if not On() then H:Hide() W:Hide() mini:Hide() if mapF then mapF:Hide() end end
end
function M.resetPositions()
    ns.GetDB().mission.point = CopyTable(M.defaults.point)
    ns.GetDB().mission.ringPoint = CopyTable(M.defaults.ringPoint)
end
