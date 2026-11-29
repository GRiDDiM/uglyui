-- UglyUI - Touchpad UI (built for touchscreens)
-- Left: movement stick + a clump of action buttons on its inner side.
-- Right: an analog camera stick (drag to look around) + a clump of action buttons.
--
-- Touch buttons have their own action slots: the first 6 per side use slots 85-96
-- (free slots nothing else uses). Extra buttons (7-10 per side) use slots 73-80.
--
-- Movement: WoW doesn't let addons move your character directly, so while your finger or
-- cursor is over a movement wedge, a left-click/tap is bound to that movement key. The
-- binding is kept until you actually move off the wedge, so releasing stops you.
-- Camera: the camera stick uses the (unprotected) camera-turn functions directly.

local ADDON, ns = ...
local db

local M = {
    key = "touch",
    defaults = {
        show        = false,
        scale       = 1,
        stickSize   = 70,
        btnSize     = 46,
        spacing     = 0,
        perSide     = 6,
        arcShape    = "circle",
        moveStick   = true,
        cameraStick = true,
        cameraSpeed = 1,
        invertPitch = false,
        clickToMove = false,
        fade        = false,
        keys        = {},
        leftPoint   = { "BOTTOMLEFT", "BOTTOMLEFT", 20, 20 },
        rightPoint  = { "BOTTOMRIGHT", "BOTTOMRIGHT", -20, 20 },
    },
}
ns.RegisterModule(M)

local MAX_PER_SIDE = 10
ns.TOUCH_MAX = MAX_PER_SIDE * 2

local DIRS = {
    { key = "up",    shape = "wedgeUp",    dx =  0, dy =  1 },
    { key = "right", shape = "wedgeRight", dx =  1, dy =  0 },
    { key = "down",  shape = "wedgeDown",  dx =  0, dy = -1 },
    { key = "left",  shape = "wedgeLeft",  dx = -1, dy =  0 },
}
local MOVE_CMDS = { up = "MOVEFORWARD", right = "STRAFERIGHT", down = "MOVEBACKWARD", left = "STRAFELEFT", center = "JUMP" }

-- slot for touch button g (1..20): left 1-10, right 11-20
local function TouchSlot(g)
    local side = (g <= MAX_PER_SIDE) and 1 or 2
    local i = g - (side - 1) * MAX_PER_SIDE
    if i <= 6 then return 84 + (side - 1) * 6 + i end
    return 72 + (side - 1) * 4 + (i - 6)
end
ns.TouchSlot = TouchSlot

local root = CreateFrame("Frame", "UglyUITouchRoot", UIParent)
root:SetAllPoints()
root:Hide()

local sides = {}
for idx, name in ipairs({ "Left", "Right" }) do
    local f = CreateFrame("Frame", "UglyUITouch" .. name, root)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f.side = idx
    sides[idx] = f
end

local function StickArt(s)
    s.disc = ns.MaskedTex(s, "BACKGROUND", "circle", -6)
    s.outer = ns.MaskedTex(s, "BACKGROUND", "ring", -5)
end

local function PaintStickArt(s, R)
    local r1, g1, b1 = ns.BorderRGB()
    s:SetSize(R * 2 + 20, R * 2 + 20)
    s.disc:ClearAllPoints()
    s.disc:SetPoint("CENTER")
    s.disc:SetSize(R * 2 + 10, R * 2 + 10)
    s.disc:SetColorTexture(0.02, 0.02, 0.03, math.max(0.35, db.underlayAlpha))
    s.outer:ClearAllPoints()
    s.outer:SetPoint("CENTER")
    s.outer:SetSize(R * 2 + 16, R * 2 + 16)
    s.outer:SetColorTexture(r1, g1, b1, db.borderAlpha * 0.8)
end

---------------------------------------------------------------------------
-- Movement stick (secure hover zones that borrow the left click)
---------------------------------------------------------------------------
local clickPassThrough = true
local zones = {}

local function MakeZone(parent, dirKey, shape)
    local z = CreateFrame("Frame", nil, parent, "SecureHandlerEnterLeaveTemplate")
    z.dirKey = dirKey
    z.ring = ns.MaskedTex(z, "BACKGROUND", shape)
    z.fill = ns.MaskedTex(z, "BORDER", shape)
    z.hl = ns.MaskedTex(z, "ARTWORK", shape)
    z.hl:SetBlendMode("ADD")
    z.hl:SetAlpha(0)
    z.label = z:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    z.label:SetPoint("CENTER")
    if z.SetMouseClickEnabled and z.SetMouseMotionEnabled then
        z:SetMouseMotionEnabled(true)
        z:SetMouseClickEnabled(false)    -- taps fall through to the world, where our binding catches them
    else
        z:EnableMouse(true)
        clickPassThrough = false
    end
    z:SetAttribute("cmd", MOVE_CMDS[dirKey])
    z:SetAttribute("_onenter", [[ self:SetBinding(true, "BUTTON1", self:GetAttribute("cmd")) ]])
    -- Pressing in the world can briefly steal mouse focus; only give the click back once the
    -- cursor has really left, otherwise the release never reaches the movement key and you keep going.
    z:SetAttribute("_onleave", [[
        if self.IsUnderMouse and self:IsUnderMouse() then return end
        self:ClearBindings()
    ]])
    z:HookScript("OnEnter", function(self) self.hl:SetAlpha(0.35) end)
    z:HookScript("OnLeave", function(self) self.hl:SetAlpha(0) end)
    zones[#zones + 1] = z
    return z
end

local move = CreateFrame("Frame", nil, sides[1])
StickArt(move)
move.zones = {}
for _, d in ipairs(DIRS) do
    local z = MakeZone(move, d.key, d.shape)
    z.dir = d
    z.arrow = ns.MakeBadge(z, d.key:upper())
    move.zones[d.key] = z
end
move.zones.center = MakeZone(move, "center", "circle")
sides[1].stick = move

-- Safety net: out of combat, if the cursor is off every zone and the button is up, make sure
-- left-click is back to normal.
local watchdog = CreateFrame("Frame", nil, root)
local wdT = 0
watchdog:SetScript("OnUpdate", function(_, dt)
    wdT = wdT + dt
    if wdT < 0.5 then return end
    wdT = 0
    if InCombatLockdown() or IsMouseButtonDown("LeftButton") then return end
    for _, z in ipairs(zones) do
        if not z:IsMouseOver() then ClearOverrideBindings(z) end
    end
end)

local function LayoutMove(R)
    local s = move
    PaintStickArt(s, R)
    local r1, g1, b1 = ns.BorderRGB()
    local K = 0.4142
    local r = R * K
    local long, short = 2 * R * 0.7071, R - r * 0.7071
    local centre = (R + r * 0.7071) / 2
    local border = math.max(1, db.borderSize)
    for key, z in pairs(s.zones) do
        z.ring:SetColorTexture(r1, g1, b1, db.borderAlpha)
        z.fill:SetColorTexture(0.07, 0.07, 0.09, 0.85)
        z.hl:SetColorTexture(r1, g1, b1, 1)
        z:ClearAllPoints()
        if key == "center" then
            z:SetSize(r * 2 - 8, r * 2 - 8)
            z:SetPoint("CENTER")
            z.label:SetText("JUMP")
        else
            local d = z.dir
            local w, h = long, short
            if d.dx ~= 0 then w, h = short, long end
            z:SetSize(w, h)
            z:SetPoint("CENTER", s, "CENTER", d.dx * centre, d.dy * centre)
            if d.dx == 0 then z:SetHitRectInsets(w * 0.2, w * 0.2, 0, 0)
            else z:SetHitRectInsets(0, 0, h * 0.2, h * 0.2) end
            z.arrow:SetSize(16, 16)
            z.arrow:ClearAllPoints()
            z.arrow:SetPoint("CENTER", z, "CENTER", d.dx * R * 0.06, d.dy * R * 0.06)
            z.arrow:SetShown(db.showGlyphs)
        end
        ns.Inset(z.ring, z, 0)
        ns.Inset(z.fill, z, border)
        ns.Inset(z.hl, z, border)
        ClearOverrideBindings(z)
    end
end

---------------------------------------------------------------------------
-- Camera stick (analog: press and drag to look around, like a phone game)
---------------------------------------------------------------------------
local cam = CreateFrame("Frame", nil, sides[2])
StickArt(cam)
cam:EnableMouse(true)
cam:EnableMouseWheel(true)
cam.knob = CreateFrame("Frame", nil, cam)
cam.knob.ring = ns.MaskedTex(cam.knob, "ARTWORK", "circle")
cam.knob.ring:SetAllPoints()
cam.knob.inner = ns.MaskedTex(cam.knob, "ARTWORK", "circle", 1)
cam.knob.text = cam.knob:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
cam.knob.text:SetPoint("CENTER")
cam.knob.text:SetText("LOOK")
cam.arrows = {}
for _, d in ipairs(DIRS) do
    local a = ns.MakeBadge(cam, d.key:upper())
    a.d = d
    cam.arrows[#cam.arrows + 1] = a
end
sides[2].stick = cam

local camState = { yaw = nil, pitch = nil }
local function StopYaw()
    if camState.yaw == "L" then MoveViewLeftStop() elseif camState.yaw == "R" then MoveViewRightStop() end
    camState.yaw = nil
end
local function StopPitch()
    if camState.pitch == "U" then MoveViewUpStop() elseif camState.pitch == "D" then MoveViewDownStop() end
    camState.pitch = nil
end

cam:SetScript("OnMouseDown", function(self) self.active = true end)
cam:SetScript("OnMouseUp", function(self)
    self.active = false
    StopYaw()
    StopPitch()
    self.knob:ClearAllPoints()
    self.knob:SetPoint("CENTER")
end)
cam:SetScript("OnHide", function(self) self.active = false StopYaw() StopPitch() end)
cam:SetScript("OnMouseWheel", function(_, delta)
    if delta > 0 then CameraZoomIn(1.5) else CameraZoomOut(1.5) end
end)
cam:SetScript("OnUpdate", function(self)
    if not self.active then return end
    local cx, cy = self:GetCenter()
    local s = self:GetEffectiveScale()
    local px, py = GetCursorPosition()
    local R = self.R or 70
    local dx, dy = (px / s - cx) / R, (py / s - cy) / R
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 1 then dx, dy = dx / len, dy / len end
    self.knob:ClearAllPoints()
    self.knob:SetPoint("CENTER", self, "CENTER", dx * R * 0.6, dy * R * 0.6)

    local dead, speed = 0.18, db.touch.cameraSpeed
    if math.abs(dx) > dead then
        local dir = dx > 0 and "R" or "L"
        if camState.yaw and camState.yaw ~= dir then StopYaw() end
        camState.yaw = dir
        local v = speed * (math.abs(dx) - dead) / (1 - dead)
        if dir == "R" then MoveViewRightStart(v) else MoveViewLeftStart(v) end
    elseif camState.yaw then
        StopYaw()
    end
    if db.touch.invertPitch then dy = -dy end
    if math.abs(dy) > dead then
        local dir = dy > 0 and "U" or "D"
        if camState.pitch and camState.pitch ~= dir then StopPitch() end
        camState.pitch = dir
        local v = speed * 0.6 * (math.abs(dy) - dead) / (1 - dead)
        if dir == "U" then MoveViewUpStart(v) else MoveViewDownStart(v) end
    elseif camState.pitch then
        StopPitch()
    end
end)

-- zoom buttons next to the camera stick
local zoomBtns = {}
for i, z in ipairs({ { "+", function() CameraZoomIn(2) end }, { "-", function() CameraZoomOut(2) end } }) do
    local b = CreateFrame("Button", nil, sides[2])
    b.ring = ns.MaskedTex(b, "BACKGROUND", "circle")
    b.ring:SetAllPoints()
    b.inner = ns.MaskedTex(b, "BORDER", "circle")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.text:SetPoint("CENTER", 0, 1)
    b.text:SetText(z[1])
    b:SetScript("OnClick", z[2])
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    zoomBtns[i] = b
end

local function LayoutCam(R)
    PaintStickArt(cam, R)
    cam.R = R
    local r1, g1, b1 = ns.BorderRGB()
    cam.knob:SetSize(R * 0.8, R * 0.8)
    cam.knob:ClearAllPoints()
    cam.knob:SetPoint("CENTER")
    cam.knob.ring:SetColorTexture(r1, g1, b1, db.borderAlpha)
    ns.Inset(cam.knob.inner, cam.knob, math.max(2, db.borderSize))
    cam.knob.inner:SetColorTexture(0.07, 0.07, 0.09, 0.95)
    for _, a in ipairs(cam.arrows) do
        a:SetSize(16, 16)
        a:ClearAllPoints()
        a:SetPoint("CENTER", cam, "CENTER", a.d.dx * R * 0.78, a.d.dy * R * 0.78)
        a:SetShown(db.showGlyphs)
    end
end

---------------------------------------------------------------------------
-- Action buttons (clumped radially on the inner side of each stick)
---------------------------------------------------------------------------
local buttons = {}
M.buttons = buttons
for g = 1, MAX_PER_SIDE * 2 do
    local side = (g <= MAX_PER_SIDE) and 1 or 2
    local i = g - (side - 1) * MAX_PER_SIDE
    local info = { name = ((side == 1) and "Left " or "Right ") .. i, side = side, i = i }
    local b = ns.CreateActionButton("UglyUITouchButton" .. g, sides[side], TouchSlot(g), info, "touch", g)
    b.badge = ns.MakeBadge(b.overlay, tostring(i))
    buttons[g] = b
end

ns.CreateMover(sides[1], "Touch: move stick + buttons", function(p) db.touch.leftPoint = p end)
ns.CreateMover(sides[2], "Touch: camera stick + buttons", function(p) db.touch.rightPoint = p end)
for _, f in ipairs(sides) do
    ns.fadeBars[#ns.fadeBars + 1] = { frame = f, enabled = function() return db.touch.fade end }
end

function ns.UpdateTouchLabels()
    if not db then return end
    for g, b in ipairs(buttons) do
        local key = db.touch.keys[g]
        b.hotkey:SetText((db.showKeys and key and key ~= "") and ns.ShortKey(key) or "")
    end
end

-- rings of buttons hugging the stick, filled from the inside out and centred on the inner diagonal
local function ClumpPositions(n, R, btn, gap, side)
    local pos = {}
    local ringR = R + gap + btn / 2 + 8
    local minA, maxA = math.rad(-8), math.rad(98)
    local centreA = math.rad(45)
    while #pos < n do
        local stepA = (btn + gap) / ringR
        local cap = math.floor((maxA - minA) / stepA) + 1
        local m = math.min(cap, n - #pos)
        local span = (m - 1) * stepA
        local start = centreA - span / 2
        for k = 0, m - 1 do
            local a = start + k * stepA
            if side == 2 then a = math.pi - a end
            pos[#pos + 1] = { math.cos(a) * ringR, math.sin(a) * ringR }
        end
        ringR = ringR + btn * 0.88 + gap
    end
    return pos
end

local function LayoutSide(f)
    local T = db.touch
    local R = T.stickSize + T.spacing
    local btn, gap = T.btnSize, 6 + T.spacing
    local n = math.max(0, math.min(MAX_PER_SIDE, T.perSide))
    local pos = ClumpPositions(n, R, btn, gap, f.side)

    local minX, maxX, minY, maxY = -R - 10, R + 10, -R - 10, R + 10
    for _, p in ipairs(pos) do
        minX, maxX = math.min(minX, p[1] - btn / 2), math.max(maxX, p[1] + btn / 2)
        minY, maxY = math.min(minY, p[2] - btn / 2), math.max(maxY, p[2] + btn / 2)
    end
    if f.side == 2 then minY = math.min(minY, -R - 40) end   -- room for zoom buttons
    f:SetScale(T.scale)
    f:SetSize(maxX - minX + 16, maxY - minY + 16)
    local cx, cy = -(minX + maxX) / 2, -(minY + maxY) / 2
    local pt = (f.side == 1) and T.leftPoint or T.rightPoint
    f:ClearAllPoints()
    f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])

    local stickOn = (f.side == 1) and T.moveStick or T.cameraStick
    f.stick:ClearAllPoints()
    f.stick:SetPoint("CENTER", f, "CENTER", cx, cy)
    f.stick:SetShown(stickOn)
    if f.side == 1 then LayoutMove(R) else LayoutCam(R) end

    if f.side == 2 then
        local r1, g1, b1 = ns.BorderRGB()
        for i, zb in ipairs(zoomBtns) do
            zb:SetSize(28, 28)
            zb:ClearAllPoints()
            zb:SetPoint("CENTER", f, "CENTER", cx + R * 0.75 + (i - 1) * 32 - 16, cy - R - 22)
            zb.ring:SetColorTexture(r1, g1, b1, db.borderAlpha)
            ns.Inset(zb.inner, zb, math.max(1, db.borderSize))
            zb.inner:SetColorTexture(0.07, 0.07, 0.09, 0.95)
            zb:SetShown(stickOn)
        end
    end

    for i = 1, MAX_PER_SIDE do
        local g = (f.side - 1) * MAX_PER_SIDE + i
        local b = buttons[g]
        if pos[i] then
            ns.StyleButton(b, T.arcShape, btn, btn)
            b:ClearAllPoints()
            b:SetPoint("CENTER", f, "CENTER", cx + pos[i][1], cy + pos[i][2])
            b.badge:SetSize(14, 14)
            b.badge:ClearAllPoints()
            b.badge:SetPoint("CENTER", b, "TOPLEFT", 6, -6)
            b.badge:SetShown(db.showGlyphs)
            b:Show()
        else
            b:Hide()
        end
    end
end

local savedCTM
function M.apply()
    db = ns.GetDB()
    local T = db.touch
    local show = T.show and true or false
    root:SetShown(show)

    local want = show and T.clickToMove
    if want and savedCTM == nil then
        local ok, v = pcall(GetCVar, "autoInteract")
        savedCTM = ok and v or "0"
        pcall(SetCVar, "autoInteract", "1")
    elseif not want and savedCTM ~= nil then
        pcall(SetCVar, "autoInteract", savedCTM)
        savedCTM = nil
    end

    if not show then
        for _, z in ipairs(zones) do ClearOverrideBindings(z) end
        return
    end
    if not clickPassThrough then
        ns.P("this game version can't pass taps through the movement stick, so it won't move you here.")
    end
    for _, f in ipairs(sides) do LayoutSide(f) end
    for g, b in ipairs(buttons) do b:SetAttribute("action", TouchSlot(g)) end
end

function M.resetPositions()
    db = ns.GetDB()
    db.touch.leftPoint = CopyTable(M.defaults.leftPoint)
    db.touch.rightPoint = CopyTable(M.defaults.rightPoint)
    db.touch.scale, db.touch.spacing, db.touch.stickSize, db.touch.btnSize = 1, 0, 70, 46
end
