-- UglyUI - lightning energy XP bar
-- An energy tube you fill up: neon track, glowing fill with lightning crawling through it,
-- a crackling spark at the leading edge, rested XP as a dim charge ahead of it, and a
-- surge flash whenever you gain XP. At max level it shows your watched reputation instead.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "xp",
    defaults = {
        enabled      = false,
        hideBlizzard = true,
        width        = 700,
        height       = 16,
        fullWidth    = false,
        color        = "border",
        restedColor  = "purple",
        animate      = true,
        lightning    = true,       -- art crawling inside the fill
        art          = "lightning",
        spark        = true,
        segments     = 10,
        text         = "full",     -- "none", "percent", "full"
        textOnHover  = false,
        point        = { "BOTTOM", "BOTTOM", 0, 60 },
    },
}
ns.RegisterModule(M)
ns.XP_TEXT = { "none", "percent", "full" }

local MEDIA = ns.MEDIA
local bar = CreateFrame("Frame", "UglyUIXPBar", UIParent)
bar:SetMovable(true)
bar:SetClampedToScreen(true)
bar:EnableMouse(true)
bar:Hide()

-- track
bar.glow = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
bar.glow:SetTexture(ns.SOFT)
bar.glow:SetBlendMode("ADD")
bar.border = ns.MaskedTex(bar, "BACKGROUND", "pill", -5)
bar.track = ns.MaskedTex(bar, "BACKGROUND", "pill", -4)

-- clip frame holds everything that should stop at the fill line
local clip = CreateFrame("Frame", nil, bar)
clip:SetClipsChildren(true)
local restClip = CreateFrame("Frame", nil, bar)
restClip:SetClipsChildren(true)

bar.rested = restClip:CreateTexture(nil, "ARTWORK", nil, 1)
bar.rested:SetTexture(MEDIA .. "EnergyFill.tga")
bar.fill = clip:CreateTexture(nil, "ARTWORK", nil, 2)
bar.fill:SetTexture(MEDIA .. "EnergyFill.tga")
bar.fill:SetBlendMode("ADD")
bar.core = clip:CreateTexture(nil, "ARTWORK", nil, 3)
bar.core:SetTexture(MEDIA .. "EnergyCore.tga")
bar.core:SetBlendMode("ADD")
bar.bolts = {}
for i = 1, 2 do
    local b = clip:CreateTexture(nil, "OVERLAY", nil, i)
    b:SetTexture(MEDIA .. "BoltH" .. i .. ".tga", "REPEAT", "CLAMP")
    b:SetBlendMode("ADD")
    bar.bolts[i] = b
end

-- segment ticks + leading spark sit above the clip
local over = CreateFrame("Frame", nil, bar)
over:SetAllPoints()
over:SetFrameLevel(clip:GetFrameLevel() + 3)
bar.ticks = {}
bar.spark = over:CreateTexture(nil, "OVERLAY", nil, 1)
bar.spark:SetTexture(ns.SOFT)
bar.spark:SetBlendMode("ADD")
bar.sparkBolt = over:CreateTexture(nil, "OVERLAY", nil, 2)
bar.sparkBolt:SetTexture(MEDIA .. "BoltV2.tga")
bar.sparkBolt:SetBlendMode("ADD")
bar.text = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.text:SetPoint("CENTER", 0, 0)
bar.level = over:CreateFontString(nil, "OVERLAY", "GameFontNormal")

local state = { pct = 0, shown = 0, rested = 0, surge = 0, mode = "xp" }
local dirty, lastW, lastH = true, 0, 0   -- with animation off, only redraw when something changed

local function Fmt(n)
    if n >= 1e6 then return ("%.1fm"):format(n / 1e6) end
    if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return out
end

local function MaxLevel()
    if GetMaxLevelForPlayerExpansion then return GetMaxLevelForPlayerExpansion() end
    if GetMaxPlayerLevel then return GetMaxPlayerLevel() end
    return 60
end

local function WatchedRep()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local d = C_Reputation.GetWatchedFactionData()
        if d and d.name then
            return d.name, d.currentStanding - d.currentReactionThreshold,
                d.nextReactionThreshold - d.currentReactionThreshold
        end
    elseif GetWatchedFactionInfo then
        local name, _, minV, maxV, value = GetWatchedFactionInfo()
        if name then return name, value - minV, maxV - minV end
    end
end

local function Update()
    if not db then return end
    dirty = true
    local X = db.xp
    local lvl = UnitLevel("player")
    local cur, max, rested, label
    if lvl >= MaxLevel() then
        local name, v, m = WatchedRep()
        if not name then bar:SetAlpha(0) return end
        bar:SetAlpha(1)
        cur, max, rested, label = v, math.max(1, m), 0, name
        state.mode = "rep"
    else
        bar:SetAlpha(1)
        cur, max = UnitXP("player"), math.max(1, UnitXPMax("player"))
        rested = GetXPExhaustion and GetXPExhaustion() or 0
        label = "Lv " .. lvl
        state.mode = "xp"
    end
    local newPct = math.min(1, cur / max)
    if newPct > state.pct + 0.0001 then state.surge = 1 end
    state.pct = newPct
    state.rested = math.min(1, (cur + (rested or 0)) / max)
    if not X.animate then state.shown = newPct end
    if newPct < state.shown then state.shown = newPct end   -- level up: restart from empty

    bar.level:SetText(label)
    local t = ""
    if X.text == "percent" then
        t = ("%.1f%%"):format(newPct * 100)
    elseif X.text == "full" then
        t = ("%s / %s  (%.1f%%)"):format(Fmt(cur), Fmt(max), newPct * 100)
        if rested and rested > 0 then t = t .. ("   |cffbb88ffrested %d%%|r"):format(math.floor(rested / max * 100)) end
    end
    bar.text:SetText(t)
    bar.text:SetShown(not X.textOnHover or bar:IsMouseOver())
end
ns.UpdateXPBar = Update

local tAcc, flick = 0, 1
bar:SetScript("OnUpdate", function(self, dt)
    if not db then return end
    local X = db.xp
    if not X.animate and state.surge <= 0 and state.shown >= state.pct then
        local w, h = self:GetWidth(), self:GetHeight()
        if not dirty and w == lastW and h == lastH then
            if X.textOnHover then self.text:SetShown(self:IsMouseOver()) end
            return
        end
        lastW, lastH = w, h
    end
    dirty = false
    tAcc = tAcc + dt
    -- ease the fill toward the real value
    if X.animate and state.shown < state.pct then
        state.shown = math.min(state.pct, state.shown + math.max(0.002, (state.pct - state.shown) * dt * 3))
    end
    local W, H = self:GetWidth(), self:GetHeight()
    local fw = math.max(0.001, W * state.shown)
    clip:SetWidth(fw)
    restClip:SetWidth(math.max(0.001, W * state.rested))

    local r, g, b = ns.ColorRGB(X.color)
    local surge = state.surge
    if surge > 0 then
        state.surge = math.max(0, surge - dt * 1.5)
        if state.surge == 0 then dirty = true end   -- draw the settled look once more
    end
    local pulse = X.animate and (0.85 + 0.15 * math.sin(tAcc * 3)) or 1
    self.fill:SetVertexColor(r, g, b, 0.85 * pulse + surge * 0.3)
    self.core:SetVertexColor(1, 1, 1, 0.35 + 0.4 * surge)
    self.glow:SetVertexColor(r, g, b, 0.25 + 0.35 * surge)

    if X.lightning then
        if X.animate and math.random() < dt * 8 then flick = 0.45 + math.random() * 0.55 end
        for i, bt in ipairs(self.bolts) do
            local off = X.animate and (tAcc * (i == 1 and 0.18 or -0.11)) or 0
            local reps = W / (H * 9)
            bt:SetTexCoord(off, off + reps, 0, 1)
            if ns.ArtBaked and ns.ArtBaked(X.art) then
                bt:SetVertexColor(1, 1, 1, (0.6 + surge * 0.4) * flick)
            else
                bt:SetVertexColor(math.min(1, r + 0.4), math.min(1, g + 0.4), math.min(1, b + 0.4), (0.55 + surge * 0.45) * flick)
            end
        end
    end
    if X.spark and state.shown > 0.002 and state.shown < 0.999 then
        self.spark:Show()
        self.spark:SetPoint("CENTER", self, "LEFT", fw, 0)
        self.spark:SetVertexColor(r, g, b, 0.8 + surge * 0.2)
        self.sparkBolt:Show()
        self.sparkBolt:SetPoint("CENTER", self, "LEFT", fw, 0)
        self.sparkBolt:SetVertexColor(1, 1, 1, X.animate and (0.4 + math.random() * 0.6) or 0.8)
    else
        self.spark:Hide()
        self.sparkBolt:Hide()
    end
    if X.textOnHover then self.text:SetShown(self:IsMouseOver()) end
end)

bar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if state.mode == "rep" then
        local name, v, m = WatchedRep()
        GameTooltip:AddLine(name or "Reputation")
        if v then GameTooltip:AddLine(("%s / %s"):format(Fmt(v), Fmt(m)), 1, 1, 1) end
    else
        local cur, max = UnitXP("player"), UnitXPMax("player")
        GameTooltip:AddLine("Experience")
        GameTooltip:AddLine(("%s / %s  (%s to go)"):format(Fmt(cur), Fmt(max), Fmt(max - cur)), 1, 1, 1)
        local rested = GetXPExhaustion and GetXPExhaustion()
        if rested and rested > 0 then GameTooltip:AddLine(("Rested: %s"):format(Fmt(rested)), 0.75, 0.55, 1) end
    end
    GameTooltip:Show()
end)
bar:SetScript("OnLeave", function() GameTooltip:Hide() end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
                     "UPDATE_FACTION" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function() if bar:IsShown() then Update() end end)

ns.CreateMover(bar, "XP bar", function(p) db.xp.point = p end)

function M.apply()
    db = ns.GetDB()
    dirty = true
    local X = db.xp
    bar:SetShown(X.enabled)
    if not X.enabled then return end

    local H = X.height
    bar:ClearAllPoints()
    if X.fullWidth then
        local p = X.point
        bar:SetPoint("LEFT", UIParent, "LEFT", 12, 0)
        bar:SetPoint("RIGHT", UIParent, "RIGHT", -12, 0)
        bar:SetPoint(p[1]:find("TOP") and "TOP" or "BOTTOM", UIParent, p[2]:find("TOP") and "TOP" or "BOTTOM", 0, p[4])
    else
        local p = X.point
        bar:SetWidth(X.width)
        bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    bar:SetHeight(H)

    local r, g, b = ns.ColorRGB(X.color)
    local br, bg, bb = ns.BorderRGB()
    local bs = math.max(1, db.borderSize - 1)
    ns.Inset(bar.border, bar, 0)
    bar.border:SetColorTexture(br, bg, bb, db.borderAlpha)
    ns.Inset(bar.track, bar, bs)
    bar.track:SetColorTexture(0.03, 0.03, 0.05, 0.92)
    bar.glow:ClearAllPoints()
    bar.glow:SetPoint("TOPLEFT", -H * 1.5, H * 1.5)
    bar.glow:SetPoint("BOTTOMRIGHT", H * 1.5, -H * 1.5)

    for _, c in ipairs({ clip, restClip }) do
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "TOPLEFT", bs, -bs)
        c:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", bs, bs)
    end
    local W = X.fullWidth and (UIParent:GetWidth() - 24) or X.width
    for _, t in ipairs({ bar.fill, bar.core }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", clip, "TOPLEFT")
        t:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT")
        t:SetWidth(math.max(1, W))
    end
    bar.rested:ClearAllPoints()
    bar.rested:SetPoint("TOPLEFT", restClip, "TOPLEFT")
    bar.rested:SetPoint("BOTTOMLEFT", restClip, "BOTTOMLEFT")
    bar.rested:SetWidth(math.max(1, W))
    local rr, rg, rb = ns.ColorRGB(X.restedColor)
    bar.rested:SetVertexColor(rr, rg, rb, 0.35)
    local art = X.art or "lightning"
    for i, bt in ipairs(bar.bolts) do
        if art ~= "none" then
            bt:SetTexture(ns.ArtTexture(art, i, false), "REPEAT", "CLAMP")
            bt:SetBlendMode(ns.ArtBlend(art))
        end
        bt:ClearAllPoints()
        bt:SetPoint("LEFT", clip, "LEFT", 0, 0)
        bt:SetSize(math.max(1, W), H * 1.6)
        bt:SetShown(X.lightning and art ~= "none")
    end
    bar.spark:SetSize(H * 3, H * 3)
    bar.sparkBolt:SetSize(H * 0.9, H * 2.2)

    -- segment ticks
    local n = X.segments
    for i = 1, math.max(n, #bar.ticks) do
        local t = bar.ticks[i]
        if not t then
            t = over:CreateTexture(nil, "OVERLAY")
            bar.ticks[i] = t
        end
        if i < n then
            t:ClearAllPoints()
            t:SetPoint("TOP", bar, "TOPLEFT", W * i / n, -bs)
            t:SetPoint("BOTTOM", bar, "BOTTOMLEFT", W * i / n, bs)
            t:SetWidth(1)
            t:SetColorTexture(br, bg, bb, 0.35)
            t:Show()
        else
            t:Hide()
        end
    end
    bar.level:ClearAllPoints()
    bar.level:SetPoint("RIGHT", bar, "LEFT", -6, 0)
    Update()
end

function M.resetPositions()
    db = ns.GetDB()
    db.xp.point = CopyTable(M.defaults.point)
end
