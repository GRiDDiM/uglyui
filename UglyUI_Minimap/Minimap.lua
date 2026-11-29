-- UglyUI - minimap styling: shape, themed border, glow, clutter hiding and wheel zoom.
-- Plus the map overlay: one key blows the minimap up over the middle of the screen, see-through and
-- click-through, like the old Diablo automap - follow the walls while you play. Same key puts it back.

local ns = UglyUI
if not ns then return end
local db
---------------------------------------------------------------------------
-- Minimap
---------------------------------------------------------------------------
local MM = {
    key = "mmap",
    defaults = {
        enabled     = false,
        shape       = "circle",     -- circle, square, rounded, hexagon, octagon, diamond
        border      = true,
        glow        = false,
        hideClutter = true,
        wheelZoom   = true,
        scale       = 1,
        hide        = false,        -- no minimap at all (works with the styling off too)
        overlay      = false,       -- the big see-through map is up
        overlayKey   = "CTRL-M",    -- key that flips it
        overlaySize  = 0.9,         -- share of the screen height
        overlayAlpha = 0.3,         -- how see-through (0 = invisible, 1 = solid)
        overlayCombatAlpha = 0.3,   -- ... while you're in a fight
        overlayZoom  = 2,           -- 0 = zoomed out ... 5 = zoomed in
        overlayX     = 0,           -- move it left / right from the center
        overlayY     = 0,           -- move it up / down from the center
        overlayRotate = true,       -- map turns with you: up = the way you face (matches the waypoint arrow)
        overlayShape = "circle",    -- circle or square
        overlayAuto  = false,       -- turn it on by itself in dungeons and raids, off outside
    },
}
ns.RegisterModule(MM)

local CLUTTER_FRAMES = {
    "MinimapZoomIn", "MinimapZoomOut", "Minimap.ZoomIn", "Minimap.ZoomOut", "MiniMapWorldMapButton",
    "MinimapToggleButton", "MinimapCluster.BorderTop", "MinimapBorderTop",
}
local CLUTTER_REGIONS = { "MinimapBorder", "MinimapCompassTexture", "MinimapBackdrop.MinimapBorder" }

local mmBorder, mmGlow, origShape, origWheel, styled

---------------------------------------------------------------------------
-- Map overlay
---------------------------------------------------------------------------
local over = { on = false }

local function SaveMinimap()
    over.parent = Minimap:GetParent()
    over.points = {}
    for i = 1, Minimap:GetNumPoints() do over.points[i] = { Minimap:GetPoint(i) } end
    over.w, over.h = Minimap:GetSize()
    over.scale, over.alpha = Minimap:GetScale(), Minimap:GetAlpha()
    over.strata, over.level = Minimap:GetFrameStrata(), Minimap:GetFrameLevel()
    over.mouse = Minimap:IsMouseEnabled()
    over.wheel = Minimap.IsMouseWheelEnabled and Minimap:IsMouseWheelEnabled() or false
    over.zoom = Minimap:GetZoom()
    over.rotate = GetCVar and GetCVar("rotateMinimap") or "0"
end

local function SetRotate(v)
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "rotateMinimap", v)
    elseif SetCVar then pcall(SetCVar, "rotateMinimap", v) end
end

local function OverlayAlpha()
    local S = db.mmap
    if UnitAffectingCombat and UnitAffectingCombat("player") then return S.overlayCombatAlpha or S.overlayAlpha or 0.3 end
    return S.overlayAlpha or 0.3
end

-- the game only redraws the map at a new size after a zoom change
local function Redraw(z)
    local levels = Minimap:GetZoomLevels() or 6
    z = math.max(0, math.min(levels - 1, z or Minimap:GetZoom()))
    Minimap:SetZoom(z > 0 and z - 1 or z + 1)
    Minimap:SetZoom(z)
end

local function LayoutOverlay()
    local S = db.mmap
    local size = UIParent:GetHeight() * (S.overlaySize or 0.9)
    Minimap:SetParent(UIParent)
    Minimap:ClearAllPoints()
    Minimap:SetPoint("CENTER", UIParent, "CENTER", S.overlayX or 0, S.overlayY or 0)
    Minimap:SetScale(1)
    Minimap:SetSize(size, size)
    Minimap:SetFrameStrata("LOW")
    Minimap:SetAlpha(OverlayAlpha())
    Minimap:EnableMouse(false)            -- clicks go to the world underneath
    Minimap:EnableMouseWheel(false)       -- and the mouse wheel (your wheel binds and camera keep working)
    SetRotate(S.overlayRotate and "1" or (over.rotate or "0"))
    -- the shape goes on after the rotation setting (changing it can put the round mask back), and again a moment later
    local shape = ns.SHAPES[S.overlayShape or "circle"] and (S.overlayShape or "circle") or "circle"
    local function Mask()
        if not over.on then return end
        pcall(Minimap.SetMaskTexture, Minimap, ns.SHAPES[shape])
        GetMinimapShape = function() return shape == "circle" and "ROUND" or "SQUARE" end
    end
    Mask()
    C_Timer.After(0.1, Mask)
    C_Timer.After(0.6, Mask)
    if mmBorder then mmBorder:Hide() end
    if mmGlow then mmGlow:Hide() end
    Redraw(S.overlayZoom or 2)
end

-- buttons sitting on the minimap's rim (UglyUI's, other addons', mail, tracking...) would float around the
-- big overlay: hide them while it's up and bring them back after. Pins inside the map (quests, waypoints) stay.
local rimHidden, rimHooked = {}, {}
local function HideRimButtons()
    wipe(rimHidden)
    local cx, cy = Minimap:GetCenter()
    if not cx then return end
    local ms = Minimap:GetEffectiveScale()
    cx, cy = cx * ms, cy * ms
    local rad = Minimap:GetWidth() * ms / 2
    for _, c in ipairs({ Minimap:GetChildren() }) do
        pcall(function()
            if c:IsForbidden() or (c.IsProtected and c:IsProtected()) or not c:IsShown() then return end
            local x, y = c:GetCenter()
            if not x then return end
            local s = c:GetEffectiveScale()
            local d = math.sqrt((x * s - cx) ^ 2 + (y * s - cy) ^ 2)
            if d > rad * 0.72 then
                c:Hide()
                rimHidden[c] = true
                if not rimHooked[c] then
                    rimHooked[c] = true
                    -- some buttons show themselves again on updates: keep them down while the overlay is up
                    c:HookScript("OnShow", function(self) if over.on and rimHidden[self] then self:Hide() end end)
                end
            end
        end)
    end
end
local function ShowRimButtons()
    for c in pairs(rimHidden) do pcall(c.Show, c) end
    wipe(rimHidden)
end

local function Overlay(on)
    if not Minimap then return end
    if on and over.on then LayoutOverlay() return end
    if on == over.on then return end
    if on then
        SaveMinimap()
        HideRimButtons()       -- measured while the map is still its normal size
        over.on = true
        LayoutOverlay()
    else
        over.on = false
        ShowRimButtons()
        Minimap:SetParent(over.parent or MinimapCluster or UIParent)
        Minimap:ClearAllPoints()
        for _, p in ipairs(over.points or {}) do Minimap:SetPoint(unpack(p)) end
        Minimap:SetScale(over.scale or 1)
        Minimap:SetSize(over.w or 140, over.h or 140)
        Minimap:SetFrameStrata(over.strata or "LOW")
        Minimap:SetFrameLevel(over.level or 1)
        Minimap:SetAlpha(over.alpha or 1)
        Minimap:EnableMouse(over.mouse ~= false)
        Minimap:EnableMouseWheel(over.wheel and true or false)
        SetRotate(over.rotate or "0")
        if not (db.mmap.enabled) then pcall(Minimap.SetMaskTexture, Minimap, ns.SHAPES.circle) GetMinimapShape = origShape end
        Redraw(over.zoom)
    end
end
ns.MapOverlay = Overlay

local function ToggleOverlay()
    db.mmap.overlay = not db.mmap.overlay
    Overlay(db.mmap.overlay)
    if not db.mmap.overlay and MM.apply then MM.apply() end   -- border and glow back
end
ns.ToggleMapOverlay = ToggleOverlay

-- the key: an override binding on our own button (set out of combat)
local toggler = CreateFrame("Button", "UglyUIMapOverlayToggle", UIParent)
toggler:SetScript("OnClick", function() ToggleOverlay() end)
local boundKey, needBind
local function BindKey()
    if InCombatLockdown() then needBind = true return end
    needBind = false
    local key = db.mmap.overlayKey
    key = (type(key) == "string" and key:match("%S")) and key:upper():gsub("%s+", "") or nil
    if key == boundKey then return end
    ClearOverrideBindings(toggler)
    if key then SetOverrideBindingClick(toggler, false, key, "UglyUIMapOverlayToggle", "LeftButton") end
    boundKey = key
end
local bindEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UPDATE_BINDINGS", "PLAYER_ENTERING_WORLD",
                     "ZONE_CHANGED_NEW_AREA" }) do bindEv:RegisterEvent(e) end
bindEv:SetScript("OnEvent", function(_, event)
    if not db then return end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        if over.on then Minimap:SetAlpha(OverlayAlpha()) end   -- fight / no fight see-through
        if event == "PLAYER_REGEN_DISABLED" or not needBind then return end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        -- auto: on in dungeons and raids, off outside; and put it back up after a loading screen
        if db.mmap.overlayAuto then
            local inInst, kind = IsInInstance()
            local want = inInst and (kind == "party" or kind == "raid") or false
            if want ~= db.mmap.overlay then
                db.mmap.overlay = want
                if MM.apply then ns.Guard("Map overlay", MM.apply) end
                return
            end
        end
        if over.on then C_Timer.After(0.5, function() if over.on then ns.Guard("Map overlay", LayoutOverlay) end end) end
        return
    end
    if event == "UPDATE_BINDINGS" then boundKey = nil end   -- something rebound keys: put ours back
    BindKey()
end)

SLASH_UGLYUIMAPOVERLAY1 = "/umap"
SlashCmdList.UGLYUIMAPOVERLAY = function() if db then ToggleOverlay() end end

local Style
function MM.apply()
    db = ns.GetDB()
    if not Minimap then return end
    if not db.mmap.overlayV2 then
        db.mmap.overlayV2 = true
        if db.mmap.overlayAlpha == 0.4 then db.mmap.overlayAlpha = 0.3 end
    end
    if over.on then Overlay(false) end
    Style()
    if db.mmap.overlay then Overlay(true) end
    BindKey()
end

Style = function()
    local S = db.mmap
    if not mmBorder then
        local parent = Minimap:GetParent() or UIParent
        mmBorder = CreateFrame("Frame", nil, parent)
        mmBorder:SetFrameStrata(Minimap:GetFrameStrata())
        mmBorder:SetFrameLevel(math.max(0, Minimap:GetFrameLevel() - 1))
        mmBorder.tex = ns.MaskedTex(mmBorder, "BACKGROUND", "circle")
        mmBorder.tex:SetAllPoints()
        mmGlow = mmBorder:CreateTexture(nil, "BACKGROUND", nil, -7)
        mmGlow:SetTexture(ns.SOFT)
        mmGlow:SetBlendMode("ADD")
        origShape = GetMinimapShape
        origWheel = { enabled = Minimap.IsMouseWheelEnabled and Minimap:IsMouseWheelEnabled() or false,
                      script = Minimap:GetScript("OnMouseWheel") }
    end

    ns.HideFrame(MinimapCluster or Minimap, S.hide and true or false)
    if not S.enabled then
        if styled then
            pcall(Minimap.SetMaskTexture, Minimap, ns.SHAPES.circle)
            GetMinimapShape = origShape
            mmBorder:Hide()
            Minimap:EnableMouseWheel(origWheel.enabled)
            Minimap:SetScript("OnMouseWheel", origWheel.script)
            for _, n in ipairs(CLUTTER_FRAMES) do ns.HideFrame(ns.Resolve(n), false) end
            for _, n in ipairs(CLUTTER_REGIONS) do ns.FadeRegion(ns.Resolve(n), false) end
            local holder = MinimapCluster or Minimap
            holder:SetScale(1)
            styled = false
        end
        return
    end
    styled = true

    pcall(Minimap.SetMaskTexture, Minimap, ns.SHAPES[S.shape] or ns.SHAPES.circle)
    local round = (S.shape == "circle")
    GetMinimapShape = function() return round and "ROUND" or "SQUARE" end

    local b = math.max(1, db.borderSize)
    mmBorder:ClearAllPoints()
    mmBorder:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -b, b)
    mmBorder:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", b, -b)
    ns.SetMaskShape(mmBorder.tex, S.shape)
    local r, g, bl = ns.BorderRGB()
    mmBorder.tex:SetColorTexture(r, g, bl, db.borderAlpha)
    mmBorder.tex:SetShown(S.border)
    mmGlow:ClearAllPoints()
    mmGlow:SetPoint("CENTER", Minimap, "CENTER")
    mmGlow:SetSize(Minimap:GetWidth() * 1.5, Minimap:GetHeight() * 1.5)
    mmGlow:SetVertexColor(r, g, bl, 0.45)
    mmGlow:SetShown(S.glow)
    mmBorder:Show()

    for _, n in ipairs(CLUTTER_FRAMES) do ns.HideFrame(ns.Resolve(n), S.hideClutter) end
    for _, n in ipairs(CLUTTER_REGIONS) do ns.FadeRegion(ns.Resolve(n), S.hideClutter) end

    if S.wheelZoom then
        Minimap:EnableMouseWheel(true)
        Minimap:SetScript("OnMouseWheel", function(self, delta)
            local z = self:GetZoom() + (delta > 0 and 1 or -1)
            self:SetZoom(math.max(0, math.min(self:GetZoomLevels() - 1, z)))
        end)
    else
        Minimap:EnableMouseWheel(origWheel.enabled)
        Minimap:SetScript("OnMouseWheel", origWheel.script)
    end
    local holder = MinimapCluster or Minimap
    holder:SetScale(S.scale)
end
