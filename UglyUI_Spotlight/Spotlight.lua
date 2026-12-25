-- UglyUI - Markers (was called Spotlight; the folder and the saved settings keep the old name)
-- Three things that help when the screen gets busy:
--   * self markers, each with its own switch: an arrow over your head, an outline around your body, and a spotlight
--     that darkens the screen around you. The arrow and spotlight are placed with the same camera guess the pets use
--     (the game doesn't tell addons where you are on screen), so nudge them in the settings if they sit off.
--     The outline is the game's own (its "Self Highlight"), so it follows your body exactly.
--   * enemy markers: a reticle over your target (our own art, not the game's raid markers or pings). It hangs off the
--     target's nameplate, so the game itself keeps it on them as they move; it needs nameplates showing for that unit
--     (V for enemies, Shift-V for friendly ones).
--   * group markers: a ring and arrow on your group members, colored by role (tank, healer, DPS). These hang off their
--     nameplates too, so they need friendly nameplates showing (Shift-V) - and the game locks friendly nameplates
--     inside dungeons and raids, so there they can't show.
-- /umark or /uspot  (on | off | me | arrow | outline | spotlight | reticle | arrows | roles | test)

local ns = UglyUI
if not ns then return end
local db

local MEDIA = "Interface\\AddOns\\UglyUI_Spotlight\\media\\"

local M = {
    key = "spot",
    defaults = {
        enabled  = true,
        -- target reticle
        reticle  = true,
        rStyle   = "brackets",   -- brackets / crosshair / ring / diamond / lock-on
        rColor   = "reaction",   -- reaction / class / theme / white / red / yellow / green / cyan / purple / orange / pink
        rSize    = 1,
        rAlpha   = 0.9,
        rHeight  = -100,         -- up / down from their nameplate (0 = on the nameplate)
        rSpin    = true,
        rLock    = true,         -- shrinks onto a new target
        rPulse   = false,
        rFriendly = true,
        rCombat  = false,
        edgeArrow = true,        -- target off screen: an arrow at that screen edge instead of the reticle
        -- self markers: each has its own switch
        aOn      = true,         -- arrow over your head
        aColor   = "class",
        aSize    = 1,
        aAlpha   = 0.8,
        aY       = 0,            -- nudge up / down (pixels)
        aPulse   = false,
        aCombat  = false,
        oOn      = false,        -- the game's own outline around your body
        oCombat  = false,
        oWolf    = true,         -- Ghost Wolf gets no outline: show the arrow then
        sOn      = false,        -- spotlight: darkens the screen around you
        sSize    = 1,
        sDim     = 0.5,          -- how dark the rest of the screen gets
        sY       = 0,
        sCombat  = false,
        -- your group, by role
        roles    = true,
        roleTank = "dark green",
        roleHeal = "white",
        roleDps  = "off",
        roleStyle = "arrow", -- ring / arrow / ring & arrow
        roleY    = -140,         -- ring: up / down from their nameplate
        roleSize = 1,
    },
}
ns.RegisterModule(M)

M.R_STYLES = { "brackets", "crosshair", "ring", "diamond", "lock-on" }
M.R_COLORS = { "reaction", "class", "theme", "white", "red", "yellow", "green", "cyan", "purple", "orange", "pink" }
M.M_COLORS = { "class", "theme", "white", "red", "yellow", "green", "cyan", "purple", "orange", "pink" }
M.ROLE_COLORS = { "dark green", "white", "green", "red", "yellow", "cyan", "blue", "purple", "orange", "pink", "off" }
M.ROLE_STYLES = { "ring", "arrow", "ring & arrow" }
ns.SPOT_OPTIONS = M

local R_TEX = {
    brackets = "reticle_brackets", crosshair = "reticle_crosshair", ring = "reticle_ring",
    diamond = "reticle_diamond", ["lock-on"] = "reticle_lockon",
}
local PAL = {
    white = { 1, 1, 1 }, red = { 1, 0.2, 0.15 }, yellow = { 1, 0.88, 0.2 }, green = { 0.25, 0.95, 0.4 },
    cyan = { 0.1, 0.85, 1 }, purple = { 0.66, 0.36, 1 }, orange = { 1, 0.5, 0.08 }, pink = { 1, 0.35, 0.75 },
    ["dark green"] = { 0.05, 0.55, 0.18 }, blue = { 0.2, 0.45, 1 },
}

local function S() return db and db.spot end
local function N(v) if ns.IsSecret and ns.IsSecret(v) then return nil end return v end
local function InCombat() return N(UnitAffectingCombat and UnitAffectingCombat("player")) and true or false end

local function ClassRGB(unit)
    local _, class = UnitClass(unit)
    class = N(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function NamedRGB(name)
    if name == "theme" then return ns.ColorRGB("border") end
    if name == "class" then return ClassRGB("player") end
    local c = PAL[name] or PAL.white
    return c[1], c[2], c[3]
end

local function ReactionRGB(unit)
    if N(UnitIsDead(unit)) then return 0.6, 0.6, 0.6 end
    local r = N(UnitReaction and UnitReaction(unit, "player"))
    if r then
        if r <= 3 then return 1, 0.2, 0.15 elseif r == 4 then return 1, 0.88, 0.2 end
        return 0.25, 0.95, 0.4
    end
    if N(UnitCanAttack("player", unit)) then return 1, 0.2, 0.15 end
    return 0.25, 0.95, 0.4
end

local function TargetRGB(mode)
    if mode == "reaction" then return ReactionRGB("target") end
    if mode == "class" then
        if N(UnitIsPlayer("target")) then return ClassRGB("target") end
        return ReactionRGB("target")
    end
    return NamedRGB(mode)
end

---------------------------------------------------------------------------
-- target reticle
---------------------------------------------------------------------------
-- Off-screen target: WoW Forever won't tell addons where your target is (nameplate positions, map and world
-- positions are all blocked), but the game itself pins an off-screen target's nameplate to the screen edge. So:
-- four clipping strips along the edges, each holding an arrow hung off the target's nameplate. When the game
-- pins the plate to an edge, that strip's arrow lands inside its strip and shows; otherwise it's clipped away.
-- The reticle sits in a clipping frame that leaves those edges out, so it goes away when an arrow takes over.
-- Where the game pins it (measured on a 1024-tall screen): behind you, the plate's center sits ~22% of the screen
-- height up from the bottom; to the sides, half a plate's width in from the edge; above, half a plate's height down.
local PIN_BOTTOM = 0.223
local STRIP = 70           -- strip thickness; arrows are 44 px, placed so they're fully inside only when pinned
local RETCLIP = CreateFrame("Frame", "UglyUISpotReticleClip", UIParent)
RETCLIP:SetFrameStrata("LOW")
RETCLIP:SetClipsChildren(true)
RETCLIP:EnableMouse(false)
local edges = {}
local function EdgeStrip(key, rot, point)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("LOW")
    f:SetClipsChildren(true)
    f:EnableMouse(false)
    f:SetPoint(point)
    local a = CreateFrame("Frame", nil, f)
    a:SetSize(44, 44)
    a.t = a:CreateTexture(nil, "OVERLAY")
    a.t:SetAllPoints()
    a.t:SetTexture(ns.MEDIA .. "Arrow.tga")   -- points up
    a.t:SetRotation(rot)
    f.arrow, f.ox, f.oy = a, 0, 0
    f:Hide()
    edges[key] = f
    return f
end
EdgeStrip("bottom", math.pi, "BOTTOMLEFT")
EdgeStrip("top", 0, "TOPLEFT")
EdgeStrip("left", math.pi / 2, "BOTTOMLEFT")
EdgeStrip("right", -math.pi / 2, "BOTTOMRIGHT")
-- sizes and arrow offsets for this screen and this plate (a plate's size can be read, just not its position)
local function LayoutEdges(plate, rHeight)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local k = (plate:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local okW, pw = pcall(plate.GetWidth, plate)
    local okH, ph = pcall(plate.GetHeight, plate)
    pw = ((okW and N(pw)) or 120) * k
    ph = ((okH and N(ph)) or 40) * k
    local pinB, pinS, pinT = H * PIN_BOTTOM, pw / 2, ph / 2
    -- arrow center = pinned spot + offset lands 38 px inside the strip (fully shown); ~60 px further out it's clipped
    edges.bottom:SetSize(W, STRIP) edges.bottom.ox, edges.bottom.oy = 0, -(pinB - 38)
    edges.top:SetSize(W, STRIP)    edges.top.ox, edges.top.oy = 0, pinT - 38
    edges.left:SetSize(STRIP, H)   edges.left.ox, edges.left.oy = -(pinS - 38), 0
    edges.right:SetSize(STRIP, H)  edges.right.ox, edges.right.oy = pinS - 38, 0
    -- the reticle's clip leaves out the same zones, so it vanishes when an arrow takes over
    RETCLIP:ClearAllPoints()
    RETCLIP:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pinS + 40, math.max(0, pinB + 50 + (rHeight or 0)))
    RETCLIP:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -(pinS + 40), -(pinT + 40))
end
local function HideEdges() for _, f in pairs(edges) do f:Hide() end end

local RET = CreateFrame("Frame", "UglyUISpotReticle", UIParent)
RET:SetSize(70, 70)
RET:EnableMouse(false)
RET:Hide()
local RT = RET:CreateTexture(nil, "OVERLAY")
RT:SetPoint("CENTER")
RT:SetSize(70, 70)
local spin = RT:CreateAnimationGroup()
local spinA = spin:CreateAnimation("Rotation")
spinA:SetDegrees(-360)
spinA:SetDuration(8)
spin:SetLooping("REPEAT")

local cur = { plate = nil, guid = nil, lockT = 0 }

local function Detach()
    RET:Hide()
    HideEdges()
    if cur.plate then
        RET:ClearAllPoints()
        RET:SetParent(UIParent)
        cur.plate = nil
    end
end

local function TargetPlate()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok then return end
    p = N(p)
    if not p or (p.IsForbidden and p:IsForbidden()) then return end
    return p
end

local function WantReticle()
    local o = S()
    if not (o and o.enabled and o.reticle) then return false end
    if not N(UnitExists("target")) or N(UnitIsUnit("target", "player")) then return false end
    if o.rCombat and not InCombat() then return false end
    if not o.rFriendly and not N(UnitCanAttack("player", "target")) then return false end
    return true
end

local function UpdateReticle()
    local o = S()
    if not WantReticle() then Detach() return end
    local plate = TargetPlate()
    if not plate then Detach() return end
    local useEdges = o.edgeArrow ~= false and not cur.noEdges
    if plate ~= cur.plate or cur.edges ~= useEdges then
        -- with edge arrows the reticle lives in the clipping frame (still hung off the plate); without, on the plate
        RET:SetParent(useEdges and RETCLIP or plate)
        RET:ClearAllPoints()
        cur.plate, cur.edges = plate, useEdges
    end
    RET:ClearAllPoints()
    local okP, errP = pcall(RET.SetPoint, RET, "CENTER", plate, "CENTER", 0, o.rHeight or 0)
    if not okP and useEdges then
        -- the game won't let a frame outside the nameplate hang off it: back to the plain reticle on the plate
        cur.noEdges = true
        HideEdges()
        RET:SetParent(plate)
        RET:ClearAllPoints()
        RET:SetPoint("CENTER", plate, "CENTER", 0, o.rHeight or 0)
        cur.edges = false
        useEdges = false
        if ns.DebugNote then ns.DebugNote("Markers: edge arrows can't attach to nameplates - " .. tostring(errP)) end
    end
    if not useEdges then RET:SetFrameLevel((plate:GetFrameLevel() or 0) + 20) end
    if useEdges then
        LayoutEdges(plate, o.rHeight)
        local r, g, b = TargetRGB(o.rColor)
        for _, f in pairs(edges) do
            f.arrow:ClearAllPoints()
            pcall(f.arrow.SetPoint, f.arrow, "CENTER", plate, "CENTER", f.ox, f.oy)
            f.arrow.t:SetVertexColor(r, g, b)
            f:Show()
        end
    else
        HideEdges()
    end
    RT:SetTexture(MEDIA .. (R_TEX[o.rStyle] or R_TEX.brackets))
    RT:SetVertexColor(TargetRGB(o.rColor))
    if o.rSpin and o.rStyle ~= "brackets" then
        if not spin:IsPlaying() then spin:Play() end
    elseif spin:IsPlaying() then spin:Stop() end
    RET:Show()
end

local function TargetChanged()
    local g = N(UnitGUID("target"))
    if g ~= cur.guid then cur.guid, cur.lockT = g, GetTime() end
    UpdateReticle()
end

local function AnimateReticle(now)
    if not RET:IsShown() then return end
    local o = S()
    local base = 70 * (o.rSize or 1)
    local size, alpha = base, o.rAlpha or 0.9
    if o.rLock then
        local k = (now - cur.lockT) / 0.22
        if k < 1 then
            size = base * (1 + 0.9 * (1 - k) * (1 - k))
            alpha = alpha * (0.3 + 0.7 * k)
        end
    end
    if o.rPulse then
        local w = math.sin(now * 5)
        size = size * (1 + 0.06 * w)
        alpha = alpha * (0.8 + 0.2 * w)
    end
    RT:SetSize(size, size)
    RT:SetAlpha(alpha)
end

---------------------------------------------------------------------------
-- self markers
---------------------------------------------------------------------------
local ME = CreateFrame("Frame", "UglyUISpotMe", UIParent)
ME:SetAllPoints(UIParent)
ME:SetFrameStrata("BACKGROUND")
ME:SetFrameLevel(2)
ME:EnableMouse(false)
ME:Hide()

local function Tex(file, layer)
    local t = ME:CreateTexture(nil, layer or "ARTWORK")
    if file then t:SetTexture(MEDIA .. file) end
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    t:Hide()
    return t
end
local arrow = Tex("me_arrow", "OVERLAY")
-- spotlight: a soft hole around you, solid dark around that
local hole = Tex("me_spot", "BACKGROUND")
local dark = {}
for i = 1, 4 do
    local t = Tex(nil, "BACKGROUND")
    t:SetColorTexture(0, 0, 0, 1)
    dark[i] = t
end

-- rough heights in yards; the size setting covers the rest
local RACE_H = { Human = 1.9, Dwarf = 1.45, NightElf = 2.3, Gnome = 1.0, Draenei = 2.4, Orc = 2.0, Scourge = 1.8,
                 Undead = 1.8, Tauren = 2.6, Troll = 2.3, BloodElf = 1.95, Goblin = 1.2 }

local function BodyHeight()
    local _, race = UnitRace("player")
    local h = RACE_H[N(race) or ""] or 2.0
    if N(IsMounted and IsMounted()) then h = h + 1.1 end
    return h
end

-- where a point h yards above your feet lands on screen, and how many pixels a yard is there
-- (same camera guess as the pets: the camera looks at a spot a bit under your head, tilted down)
local function MePoint(h, body, nudge)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local zoom = N(GetCameraZoom and GetCameraZoom()) or 12
    if zoom < 0.8 then return end   -- first person
    local pets = db and db.pets
    local p = math.rad((pets and tonumber(pets.pitch)) or 18)
    local camH = body * 0.8
    local dz = camH - h
    local depth = dz * math.sin(p) + zoom
    if depth < 0.5 then return end
    local up = -dz * math.cos(p)
    local fov = math.rad(tonumber(GetCVar and GetCVar("cameraFov")) or 90)
    local f = (W / 2) / math.tan(fov / 2)
    return W / 2, H / 2 + f * up / depth + (nudge or 0), f / depth
end

-- times when no self marker makes sense
local function MeHidden()
    if N(UnitOnTaxi and UnitOnTaxi("player")) then return true end
    if N(UnitInVehicle and UnitInVehicle("player")) then return true end
    if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then return true end
    return false
end

local function Clamp(v, a, b) return math.max(a, math.min(b, v)) end

local function PlaceSpot(sx, sy, r, alpha)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    hole:ClearAllPoints()
    hole:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
    hole:SetSize(r * 2, r * 2)
    hole:SetAlpha(alpha)
    hole:Show()
    local top, bottom, left, right = dark[1], dark[2], dark[3], dark[4]
    local function Fill(t, w, h, point, x, y)
        if w <= 0.5 or h <= 0.5 then t:Hide() return end
        t:ClearAllPoints()
        t:SetPoint(point, UIParent, point, x, y)
        t:SetSize(w, h)
        t:SetAlpha(alpha)
        t:Show()
    end
    Fill(top, W, H - (sy + r), "TOPLEFT", 0, 0)
    Fill(bottom, W, sy - r, "BOTTOMLEFT", 0, 0)
    Fill(left, sx - r, r * 2, "BOTTOMLEFT", 0, sy - r)
    Fill(right, W - (sx + r), r * 2, "BOTTOMRIGHT", 0, sy - r)
end

local function HideSpot()
    hole:Hide()
    for i = 1, 4 do dark[i]:Hide() end
end

---------------------------------------------------------------------------
-- outline: the game's own Self Highlight outline (Dec 24 2026: checked on WoW Forever, it works). It traces
-- your real body, but the color and thickness are the game's. Your own values are saved first and put back when you
-- switch the outline off or log out (so turning the module off leaves nothing behind).
---------------------------------------------------------------------------
local savedCV            -- [cvar] = your own value, while ours are in
local function CV(n) local ok, v = pcall(GetCVar, n) return ok and v or nil end
local function HasGameOutline() return CV("findYourselfModeOutline") ~= nil and CV("findYourselfAnywhere") ~= nil end
local function PutCV(n, v)
    local old = CV(n)
    if old == nil then return end
    if savedCV[n] == nil then savedCV[n] = old end
    if old ~= v then pcall(SetCVar, n, v) end
end
local function RestoreOutline()
    if not savedCV then return end
    for n, v in pairs(savedCV) do pcall(SetCVar, n, v) end
    savedCV = nil
end
local function SyncOutline()
    if InCombatLockdown() then return end   -- again when the fight ends
    local o = S()
    if not (o and o.enabled and o.oOn and HasGameOutline()) then RestoreOutline() return end
    savedCV = savedCV or {}
    PutCV("findYourselfModeOutline", "1")
    PutCV("findYourselfModeCircle", "0")
    PutCV("findYourselfModeIcon", "0")
    PutCV("findYourselfAnywhereOnlyInCombat", o.oCombat and "1" or "0")
    PutCV("findYourselfAnywhere", "1")
    if CV("graphicsOutlineMode") == "0" then PutCV("graphicsOutlineMode", "2") end   -- outlines are off in the graphics settings
end
-- the game doesn't outline you in Ghost Wolf: the arrow can stand in until you're back in your own form
local IS_SHAMAN = select(2, UnitClass("player")) == "SHAMAN"
local function InWolf() return IS_SHAMAN and (N(GetShapeshiftForm and GetShapeshiftForm()) or 0) > 0 end

local function UpdateMe(now)
    local o = S()
    local wantArrow, wantSpot = false, false
    if o and o.enabled and (o.aOn or o.oOn or o.sOn) and not MeHidden() then
        local fight = InCombat()
        wantArrow = (o.aOn and (fight or not o.aCombat))
            or (o.oOn and o.oWolf and (fight or not o.oCombat) and InWolf())
        wantSpot = o.sOn and (fight or not o.sCombat)
    end
    if not (wantArrow or wantSpot) then
        if ME:IsShown() then arrow:Hide() HideSpot() ME:Hide() end
        return
    end
    if not ME:IsShown() then ME:Show() end
    local body = BodyHeight()

    local ax, ay, appy
    if wantArrow then ax, ay, appy = MePoint(body + 0.5, body, o.aY) end   -- nothing in first person
    if ax then
        local r, g, b = NamedRGB(o.aColor or "class")
        local alpha = o.aAlpha or 0.8
        if o.aPulse then alpha = alpha * (0.75 + 0.25 * math.sin(now * 4)) end
        local s = Clamp(appy * 0.9 * (o.aSize or 1), 22, 110)
        local bob = math.sin(now * 3) * s * 0.12
        arrow:ClearAllPoints()
        arrow:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", ax, ay + bob)
        arrow:SetSize(s, s)
        arrow:SetVertexColor(r, g, b)
        arrow:SetAlpha(alpha)
        arrow:Show()
    else arrow:Hide() end

    local sx, sy, sppy
    if wantSpot then sx, sy, sppy = MePoint(body / 2, body, o.sY) end
    if sx then
        PlaceSpot(sx, sy, Clamp(sppy * body * 1.1 * (o.sSize or 1), 60, 700), Clamp(o.sDim or 0.5, 0.05, 0.95))
    else HideSpot() end
end

---------------------------------------------------------------------------
-- your group, by role: ring + arrow on their nameplates
---------------------------------------------------------------------------
local ROLE_KEY = { TANK = "roleTank", HEALER = "roleHeal", DAMAGER = "roleDps" }
local roleMarks = {}   -- [nameplate] = our marker frame on it

local function RoleMark(plate)
    local m = roleMarks[plate]
    if m then return m end
    m = CreateFrame("Frame", nil, plate)
    m:SetSize(1, 1)
    m:SetPoint("CENTER")
    m:EnableMouse(false)
    m.ring = m:CreateTexture(nil, "BACKGROUND")
    m.ring:SetTexture(MEDIA .. "me_ring")
    m.arrow = m:CreateTexture(nil, "OVERLAY")
    m.arrow:SetTexture(MEDIA .. "me_arrow")
    roleMarks[plate] = m
    return m
end

local function PlateUnit(plate)
    local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    return N(u)
end

local function InMyGroup(unit)
    if N(UnitIsUnit(unit, "player")) or not N(UnitIsPlayer(unit)) then return false end
    return (N(UnitInParty and UnitInParty(unit)) or N(UnitInRaid and UnitInRaid(unit))) and true or false
end

local roleT = 0
local function UpdateRoles(now)
    local o = S()
    for _, m in pairs(roleMarks) do m.on = false end
    local want = o and o.enabled and o.roles and N(IsInGroup and IsInGroup())
    if want and C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)   -- only the plates addons may touch
        for _, plate in ipairs(ok and plates or {}) do
            local unit = not (plate.IsForbidden and plate:IsForbidden()) and PlateUnit(plate)
            if unit and InMyGroup(unit) then
                local role = N(UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit))
                local col = ROLE_KEY[role or ""] and o[ROLE_KEY[role]]
                if col and col ~= "off" then
                    local m = RoleMark(plate)
                    m.on = true
                    local r, g, b = NamedRGB(col)
                    local size = o.roleSize or 1
                    local style = o.roleStyle or "arrow"
                    local alpha = N(UnitIsDeadOrGhost(unit)) and 0.4 or 0.9
                    if style ~= "arrow" then
                        local w = 90 * size
                        m.ring:ClearAllPoints()
                        m.ring:SetPoint("CENTER", plate, "CENTER", 0, o.roleY or -140)
                        m.ring:SetSize(w, w * 0.4)
                        m.ring:SetVertexColor(r, g, b)
                        m.ring:SetAlpha(alpha)
                        m.ring:Show()
                    else
                        m.ring:Hide()
                    end
                    if style ~= "ring" then
                        local a = 30 * size
                        m.arrow:ClearAllPoints()
                        m.arrow:SetPoint("BOTTOM", plate, "TOP", 0, 2 + math.sin(now * 3) * a * 0.12)
                        m.arrow:SetSize(a, a)
                        m.arrow:SetVertexColor(r, g, b)
                        m.arrow:SetAlpha(alpha)
                        m.arrow:Show()
                    else
                        m.arrow:Hide()
                    end
                    m:Show()
                end
            end
        end
    end
    for _, m in pairs(roleMarks) do if not m.on then m:Hide() end end
end

---------------------------------------------------------------------------
-- driver
---------------------------------------------------------------------------
local D = CreateFrame("Frame")
local acc = 0
-- runs every frame: if a part breaks, say so once and stop that part (instead of an error line every frame)
local broke = {}
local function Run(k, fn, ...)
    if broke[k] then return end
    if not ns.Try("Markers", fn, ...) then broke[k] = true end
end
D:SetScript("OnUpdate", function(_, dt)
    if not S() then return end
    local now = GetTime()
    acc = acc + dt
    if acc > 0.2 then   -- nameplates come and go (range, line of sight): look again a few times a second
        acc = 0
        Run("reticle", UpdateReticle)
    end
    Run("anim", AnimateReticle, now)
    Run("me", UpdateMe, now)
    roleT = roleT + dt
    if roleT > 0.05 then roleT = 0 Run("roles", UpdateRoles, now) end
end)
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
                     "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_FACTION" }) do
    pcall(D.RegisterEvent, D, e)
end
D:RegisterEvent("PLAYER_LOGOUT")
D:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGOUT" then RestoreOutline() return end   -- also on /reload; it comes back at login
    if not S() then return end
    if e == "PLAYER_REGEN_ENABLED" then ns.Try("Markers", SyncOutline) end
    if e == "PLAYER_TARGET_CHANGED" then ns.Try("Markers", TargetChanged)
    else ns.Try("Markers", UpdateReticle) end
end)

---------------------------------------------------------------------------
-- settings + slash
---------------------------------------------------------------------------
function M.apply()
    db = ns.GetDB()
    local o = S()
    if o and (o.styleV or 0) < 2 then
        if o.roleStyle == "ring & arrow" then o.roleStyle = "arrow" end
        o.styleV = 2
    end
    -- once (and for old profiles): the single marker with a style became three switches. The ring is gone, so
    -- anyone on a ring gets the arrow.
    if o and o.mStyle ~= nil then
        local on, st = o.me ~= false, o.mStyle
        o.oOn = on and st == "outline"
        o.sOn = on and st == "spotlight"
        o.aOn = on and not (o.oOn or o.sOn)
        o.aColor, o.aSize, o.aAlpha = o.mColor or o.aColor, o.mSize or o.aSize, o.mAlpha or o.aAlpha
        o.aY, o.sY = o.mY or o.aY, o.mY or o.sY
        o.sSize, o.sDim = o.mSize or o.sSize, o.mDim or o.sDim
        o.aPulse = o.mPulse and true or false
        local c = o.mCombat and true or false
        o.aCombat, o.oCombat, o.sCombat = c, c, c
        for _, k in ipairs({ "me", "mStyle", "mColor", "mSize", "mAlpha", "mY", "mDim", "mPulse", "mCombat" }) do o[k] = nil end
    end
    -- once: -50 put the reticle too high (around the head); anyone still on it moves down to the new -100
    if o and not o.heightV then
        if o.rHeight == -50 then o.rHeight = -100 end
        o.heightV = 1
    end
    cur.lockT = 0
    wipe(broke)
    -- edge arrows need the game to pin an off-screen target's nameplate to the screen edge
    if o and o.enabled and o.edgeArrow ~= false and not InCombatLockdown() then
        local ok, v = pcall(GetCVar, "nameplateTargetRadialPosition")
        if ok and v == "0" then pcall(SetCVar, "nameplateTargetRadialPosition", "1") end
    end
    SyncOutline()
    UpdateReticle()
end

SLASH_UGLYUISPOT1 = "/uspot"
SLASH_UGLYUISPOT2 = "/umark"
local SELF_KEY = { arrow = "aOn", outline = "oOn", spotlight = "sOn" }
SlashCmdList.UGLYUISPOT = function(msg)
    local o = S()
    if not o then return end
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "on" or msg == "off" then
        o.enabled = msg == "on"
    elseif msg == "arrows" then
        o.edgeArrow = not (o.edgeArrow ~= false)
        ns.P("off-screen target arrows " .. (o.edgeArrow and "on" or "off") .. ".")
    elseif msg == "reticle" then
        o.reticle = not o.reticle
        ns.P("target reticle " .. (o.reticle and "on" or "off") .. ".")
    elseif msg == "roles" then
        o.roles = not o.roles
        ns.P("group role marks " .. (o.roles and "on" or "off") .. ".")
    elseif SELF_KEY[msg] then
        local k = SELF_KEY[msg]
        o[k] = not o[k]
        ns.P("your " .. msg .. " " .. (o[k] and "on" or "off") .. ".")
    elseif msg == "me" then   -- all of them off, or back to the ones you had
        if o.aOn or o.oOn or o.sOn then
            o.selfWas = { aOn = o.aOn, oOn = o.oOn, sOn = o.sOn }
            o.aOn, o.oOn, o.sOn = false, false, false
            ns.P("self markers off.")
        else
            local was = o.selfWas or { aOn = true }
            o.aOn, o.oOn, o.sOn = was.aOn or false, was.oOn or false, was.sOn or false
            ns.P("self markers on.")
        end
    elseif msg == "test" then
        local plate = TargetPlate()
        ns.P(("target: %s | nameplate: %s | reticle: %s | zoom: %s | arrow: %s | outline: %s | spotlight: %s"):format(
            N(UnitExists("target")) and (N(UnitName("target")) or "?") or "none",
            plate and "found" or "none (turn nameplates on: V / Shift-V)",
            RET:IsShown() and "showing" or "hidden",
            tostring(N(GetCameraZoom and GetCameraZoom()) or "?"),
            arrow:IsVisible() and "showing" or "hidden",
            not o.oOn and "off" or (HasGameOutline() and "on (drawn by the game)" or "not in this client"),
            hole:IsVisible() and "showing" or "hidden"))
        return
    elseif ns.OpenConfigTab then
        ns.OpenConfigTab("Markers")
        return
    end
    ns.SafeApply()
end
