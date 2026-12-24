-- UglyUI - unit frames (player / target / target of target / party), drawn with the same
-- shapes, borders and colors as the action buttons.
-- Health and power are written "secret-safe": in dungeons WoW only lets addons display those
-- numbers, not do math on them, so bars and text are filled without comparing anything.

local ns = UglyUI
if not ns then return end
local db
local Known, Truthy = ns.Known, ns.Truthy
local _, CLASS = UnitClass("player")

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local UF = {
    key = "frames",
    defaults = {
        enabled       = false,
        hideBlizzard  = true,
        showTarget    = true,
        showToT       = true,
        showParty     = true,
        hideBlizzardParty = true,
        partyLayout   = "column",    -- "column" (stacked) or "row" (side by side, e.g. under your character for healing)
        partyPreview  = false,       -- show the party frames even when you're not in a group, to place them
        scale         = 1,
        partyScale    = 1,
        portraitShape = "circle",
        barWidth      = 150,
        barHeight     = 18,
        healthColor   = "gradient",  -- "gradient", "class", "green", "border"
        text          = "both",      -- "none", "value", "percent", "both"
        powerText     = "percent",
        barBack       = "grey",      -- "grey", "dark", "tinted"
        comboPoints   = true,
        targetDebuffs = true,        -- your debuffs (DoTs, shocks) in a row under the target frame
        rankMark      = true,        -- elite / rare / boss targets: colored portrait ring + level and a tag over the portrait
        playerPoint   = { "TOPLEFT", "TOPLEFT", 24, -24 },
        targetPoint   = { "TOPLEFT", "TOPLEFT", 300, -24 },
        totPoint      = { "TOPLEFT", "TOPLEFT", 540, -40 },
        partyPoint    = { "TOPLEFT", "TOPLEFT", 24, -150 },
        -- click-casting: what each click (or key pressed while hovering a frame) does
        --   input: left/right/middle/button4/button5 (clicks), wheelup/wheeldown/key (while hovering)
        --   mod: none/shift/ctrl/alt   action: target/menu/spell/macro/none   value: spell name, macro name or /macro text
        clicks        = {
            { input = "left",  mod = "none", action = "target", value = "", key = "" },
            { input = "right", mod = "none", action = "menu",   value = "", key = "" },
        },
    },
}
ns.RegisterModule(UF)
ns.HEALTH_COLORS = { "gradient", "class", "green", "border" }
ns.TEXT_MODES = { "none", "value", "percent", "both" }
ns.BAR_BACKS = { "grey", "dark", "tinted" }

-- brighter than Blizzard's defaults so they stand out on a dark bar (pure blue mana was hard to read)
local POWER_COLORS = {
    [0] = { 0.30, 0.60, 1.00 },  -- mana
    [1] = { 1.00, 0.25, 0.25 },  -- rage
    [2] = { 1.00, 0.60, 0.25 },  -- focus
    [3] = { 1.00, 0.90, 0.30 },  -- energy
    [6] = { 0.30, 0.85, 1.00 },  -- runic power
}

local frames, party = {}, {}
ns.clickHeader = ns.clickHeader or CreateFrame("Frame", "UglyUIClickHeader", UIParent, "SecureHandlerBaseTemplate")

---------------------------------------------------------------------------
-- Click-casting
---------------------------------------------------------------------------
local INPUT_BTN = { left = "1", right = "2", middle = "3", button4 = "4", button5 = "5" }
local MOD_PREFIX = { none = "", shift = "shift-", ctrl = "ctrl-", alt = "alt-" }
local MOD_KEY = { none = "", shift = "SHIFT-", ctrl = "CTRL-", alt = "ALT-" }
ns.CLICK_ROWS = 10

local function ApplyClicks(f)
    for _, a in ipairs(f.clickAttrs or {}) do f:SetAttribute(a, nil) end
    f.clickAttrs = {}
    local function S(k, v) f:SetAttribute(k, v) f.clickAttrs[#f.clickAttrs + 1] = k end
    local nh = 0
    for _, c in ipairs(db.frames.clicks or {}) do
        if type(c) == "table" and c.action and c.action ~= "none" then
            local prefix, suffix
            local btn = INPUT_BTN[c.input]
            if btn then
                prefix, suffix = MOD_PREFIX[c.mod] or "", btn
            else
                local key = (c.input == "wheelup" and "MOUSEWHEELUP") or (c.input == "wheeldown" and "MOUSEWHEELDOWN")
                    or (c.key or ""):upper():gsub("%s", "")
                if key ~= "" then
                    nh = nh + 1
                    S("ugly-hoverkey" .. nh, (MOD_KEY[c.mod] or "") .. key)
                    prefix, suffix = "", "-hover" .. nh
                end
            end
            local v = (c.value or ""):match("^%s*(.-)%s*$")
            -- "Tgt" ticked: target the frame's unit too, then cast (the target frame is already your target)
            local tgt = c.tgt ~= false and f.unit ~= "target"
            if suffix then
                if c.action == "target" then S(prefix .. "type" .. suffix, "target")
                elseif c.action == "menu" then S(prefix .. "type" .. suffix, "togglemenu")
                elseif c.action == "spell" and v ~= "" and tgt then
                    S(prefix .. "type" .. suffix, "macro")
                    S(prefix .. "macrotext" .. suffix, ("/target %s\n/cast [@%s] %s"):format(f.unit, f.unit, v))
                elseif c.action == "spell" and v ~= "" then
                    S(prefix .. "type" .. suffix, "spell")
                    S(prefix .. "spell" .. suffix, v)
                elseif c.action == "macro" and v ~= "" and tgt then
                    local body = v:find("^/") and v:gsub("\\n", "\n") or (GetMacroBody and GetMacroBody(v))
                    if body then
                        S(prefix .. "type" .. suffix, "macro")
                        S(prefix .. "macrotext" .. suffix, "/target " .. f.unit .. "\n" .. body:gsub("@unit", "@" .. f.unit))
                    end
                elseif c.action == "macro" and v ~= "" then
                    S(prefix .. "type" .. suffix, "macro")
                    if v:find("^/") then
                        -- macro text: @unit means "this frame's unit"; \n starts a new line
                        local text = v:gsub("@unit", "@" .. f.unit):gsub("\\n", "\n")
                        S(prefix .. "macrotext" .. suffix, text)
                    else
                        S(prefix .. "macro" .. suffix, v)   -- one of your saved macros, by name
                    end
                end
            end
        end
    end
    S("ugly-hovercount", nh)
end

-- ready-made setups for the Click Casting tab
local CLICK_PRESETS = {
    basic = {
        { input = "left", mod = "none", action = "target" },
        { input = "right", mod = "none", action = "menu" },
    },
    shaman = {
        { input = "left",   mod = "none",  action = "spell", value = "Healing Wave" },
        { input = "left",   mod = "shift", action = "spell", value = "Lesser Healing Wave" },
        { input = "left",   mod = "ctrl",  action = "spell", value = "Chain Heal" },
        { input = "left",   mod = "alt",   action = "target" },
        { input = "right",  mod = "none",  action = "menu" },
        { input = "middle", mod = "none",  action = "spell", value = "Cure Poison" },
        { input = "middle", mod = "shift", action = "spell", value = "Cure Disease" },
    },
}
function ns.ApplyClickPreset(key)
    db = ns.GetDB()
    local p = CLICK_PRESETS[key]
    if not p then return end
    local rows = db.frames.clicks
    for i = 1, ns.CLICK_ROWS do
        local src = p[i]
        rows[i] = { input = src and src.input or "left", mod = src and src.mod or "none",
                    action = src and src.action or "none", value = src and src.value or "", key = "", tgt = true }
    end
    ns.SafeApply()
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function Bar(parent, h)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(h)
    holder.border = holder:CreateTexture(nil, "BACKGROUND")
    holder.border:SetAllPoints()
    holder.bg = holder:CreateTexture(nil, "BORDER")
    holder.bg:SetPoint("TOPLEFT", 1, -1)
    holder.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    local sb = CreateFrame("StatusBar", nil, holder)
    sb:SetPoint("TOPLEFT", 1, -1)
    sb:SetPoint("BOTTOMRIGHT", -1, 1)
    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    sb:SetMinMaxValues(0, 1)
    -- soft top highlight so the fill reads as "full" against the background
    sb.shine = sb:CreateTexture(nil, "OVERLAY")
    sb.shine:SetPoint("TOPLEFT", sb:GetStatusBarTexture(), "TOPLEFT")
    sb.shine:SetPoint("BOTTOMRIGHT", sb:GetStatusBarTexture(), "RIGHT")
    sb.shine:SetColorTexture(1, 1, 1, 0.18)
    holder.sb = sb
    holder.text = sb:CreateFontString(nil, "OVERLAY")
    holder.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    holder.text:SetPoint("CENTER")
    holder.text:SetShadowColor(0, 0, 0, 1)
    holder.text:SetShadowOffset(1, -1)
    return holder
end

-- background for the empty part of a bar: clearly different from the fill
local function PaintBack(bar, r, g, b)
    local mode = db.frames.barBack
    if mode == "dark" then
        bar.bg:SetColorTexture(0.02, 0.02, 0.03, 0.95)
    elseif mode == "tinted" then
        bar.bg:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 0.95)
    else
        bar.bg:SetColorTexture(0.16, 0.16, 0.18, 0.95)
    end
end

local function SetFill(bar, r, g, b)
    bar.sb:SetStatusBarColor(r, g, b)
    PaintBack(bar, r, g, b)
end

-- green -> yellow -> red by percent left
local function Gradient(pct)
    pct = math.max(0, math.min(100, pct)) / 100
    if pct > 0.5 then return (1 - pct) * 2, 0.85, 0.2 end
    return 1, pct * 2 * 0.85, 0.15
end

local function HealthRGB(u, pct)
    local mode = db.frames.healthColor
    if mode == "border" then return ns.BorderRGB() end
    if mode == "green" then return 0.2, 0.85, 0.3 end
    if mode == "gradient" then
        if pct then return Gradient(pct) end
        return 0.2, 0.85, 0.3
    end
    -- class
    if Truthy(UnitIsPlayer(u)) then
        local _, class = UnitClass(u)
        class = Known(class)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    elseif UnitIsTapDenied and Truthy(UnitIsTapDenied(u)) then
        return 0.5, 0.5, 0.5
    else
        local reaction = Known(UnitReaction(u, "player"))
        if type(reaction) == "number" then
            if reaction <= 3 then return 0.85, 0.2, 0.15 elseif reaction == 4 then return 0.95, 0.8, 0.2 end
        end
    end
    return 0.2, 0.85, 0.3
end

---------------------------------------------------------------------------
-- Updates
---------------------------------------------------------------------------
local function UpdateHealth(f)
    local u = f.unit
    if not Truthy(UnitExists(u)) then return end
    local cur, max = UnitHealth(u), UnitHealthMax(u)
    ns.SetBar(f.health.sb, cur, max)
    local pct = ns.PlainPct(cur, max)
    local mode = f.small and "none" or (f.isParty and "percent" or db.frames.text)
    if Truthy(UnitIsDeadOrGhost(u)) then
        f.health.text:SetText("|cffaaaaaaDEAD|r")
    elseif not Truthy(UnitIsConnected(u)) and f.isParty then
        f.health.text:SetText("|cffaaaaaaOFFLINE|r")
    else
        ns.UnitBarText(f.health.text, u, "health", mode, cur, max)
    end
    SetFill(f.health, HealthRGB(u, pct))
    -- low health: the frame's ring pulses red (see OnUpdate)
    f.lowHealth = pct ~= nil and pct > 0 and pct <= 25 or false
end

local function UpdatePower(f)
    local u = f.unit
    if not Truthy(UnitExists(u)) then return end
    local pt = Known(UnitPowerType(u)) or 0
    local cur, max = UnitPower(u, pt), UnitPowerMax(u, pt)
    ns.SetBar(f.power.sb, cur, max)
    local c = POWER_COLORS[pt]
    if not c then
        local pc = PowerBarColor and PowerBarColor[pt]
        c = pc and { pc.r, pc.g, pc.b } or POWER_COLORS[0]
    end
    SetFill(f.power, c[1], c[2], c[3])
    if f.power.text:IsShown() then
        ns.UnitBarText(f.power.text, u, "power", db.frames.powerText, cur, max, pt)
    end
end

-- rogue (and druid in cat form) combo points as pips under the player frame
local COMBO = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local function UpdateCombo(f)
    if not f.combo then return end
    local show = db.frames.comboPoints and (CLASS == "ROGUE" or (CLASS == "DRUID" and Known(UnitPowerType("player")) == 3))
    f.combo:SetShown(show and true or false)
    if not show then return end
    local cp = UnitPower("player", COMBO)
    if Known(cp) == nil and not ns.IsSecret(cp) and GetComboPoints then cp = GetComboPoints("player", "target") end
    local maxCP = Known(UnitPowerMax("player", COMBO))
    maxCP = (type(maxCP) == "number" and maxCP >= 5 and maxCP <= 7) and maxCP or 5
    local w = (db.frames.barWidth - (maxCP - 1) * 3) / maxCP
    for i, pip in ipairs(f.combo.pips) do
        pip:SetShown(i <= maxCP)
        if i <= maxCP then
            pip:SetWidth(w)
            pip:ClearAllPoints()
            pip:SetPoint("LEFT", f.combo, "LEFT", (i - 1) * (w + 3), 0)
            -- a 0..1 bar per pip filled by (cp - (i - 1)): works with secret numbers too
            pcall(pip.sb.SetMinMaxValues, pip.sb, i - 1, i)
            pcall(pip.sb.SetValue, pip.sb, cp or 0)
        end
    end
end


-- elites, rares, rare elites and bosses: a colored tag, border and "+" so they stand out from normal mobs
local RANKS = {
    elite     = { "Elite", "+", 1, 0.78, 0.1 },
    rare      = { "Rare", "R", 0.55, 0.8, 1 },
    rareelite = { "Rare Elite", "R+", 0.85, 0.45, 1 },
    worldboss = { "Boss", "", 1, 0.25, 0.1 },
}
local function UnitRank(unit)
    if not UnitClassification then return end
    local ok, c = pcall(UnitClassification, unit)
    c = ok and Known(c)
    return type(c) == "string" and RANKS[c] or nil
end

local function UpdateInfo(f)
    local u = f.unit
    if not Truthy(UnitExists(u)) then return end
    pcall(f.name.SetText, f.name, UnitName(u) or "")
    local lvl = Known(UnitLevel(u))
    local rank = (u == "target" or u == "targettarget") and db.frames.rankMark ~= false
        and not Truthy(UnitIsPlayer(u)) and UnitRank(u) or nil
    local lt = (type(lvl) == "number" and lvl > 0) and tostring(lvl) or "??"
    f.level.text:SetText(rank and (lt .. rank[2]) or lt)
    local br, bg, bb = ns.BorderRGB()
    if rank then
        f.ringRGB = { rank[3], rank[4], rank[5] }
        f.level.ring:SetColorTexture(rank[3], rank[4], rank[5], 1)
        f.level.text:SetTextColor(rank[3], rank[4], rank[5])
    else
        f.ringRGB = { br, bg, bb }
        f.level.ring:SetColorTexture(br, bg, bb, 1)
        f.level.text:SetTextColor(1, 1, 1)
    end
    if f.rankTag then
        f.rankTag:SetText(rank and rank[1]:upper() or "")
        if rank then f.rankTag:SetTextColor(rank[3], rank[4], rank[5]) end
        f.rankTag:SetShown(rank and true or false)
    end
    pcall(SetPortraitTexture, f.portrait, u)
end

local function UpdateAllFor(f)
    if f.isParty and not Truthy(UnitExists(f.unit)) then
        -- an empty slot shown for placing: say which one it is
        f.name:SetText("|cff888888" .. f.unit:gsub("^party", "Party ") .. "|r")
        f.health.text:SetText("")
        f.health.sb:SetMinMaxValues(0, 1) f.health.sb:SetValue(1)
        f.power.sb:SetMinMaxValues(0, 1) f.power.sb:SetValue(0)
        return
    end
    ns.Guard("Unit frames", UpdateInfo, f)
    ns.Guard("Unit frame health", UpdateHealth, f)
    ns.Guard("Unit frame power", UpdatePower, f)
    if f.combo then ns.Guard("Combo points", UpdateCombo, f) end
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function CreateUnitFrame(unit, name, mirrored, small, isParty)
    local f = CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate")
    f.unit, f.mirrored, f.small, f.isParty = unit, mirrored, small, isParty
    f:SetAttribute("unit", unit)
    f:RegisterForClicks("AnyUp")
    f:SetMovable(true)
    f:SetClampedToScreen(true)

    local p = CreateFrame("Frame", nil, f)
    f.portraitHolder = p
    f.ring = ns.MaskedTex(p, "BACKGROUND", "circle")
    f.inner = ns.MaskedTex(p, "BORDER", "circle")
    f.inner:SetColorTexture(0.04, 0.04, 0.05, 0.95)
    f.portrait = ns.MaskedTex(p, "ARTWORK", "circle")

    f.health = Bar(f, 14)
    f.power = Bar(f, 7)
    f.name = f:CreateFontString(nil, "OVERLAY", small and "GameFontNormalSmall" or "GameFontNormal")

    f.level = CreateFrame("Frame", nil, p)
    f.level:SetFrameLevel(p:GetFrameLevel() + 3)
    f.level.ring = ns.MaskedTex(f.level, "ARTWORK", "circle")
    f.level.ring:SetAllPoints()
    f.level.inner = ns.MaskedTex(f.level, "ARTWORK", "circle", 1)
    f.level.inner:SetColorTexture(0.06, 0.06, 0.08, 1)
    f.level.text = f.level:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.level.text:SetPoint("CENTER", 0.5, 0)
    f.level:SetShown(not small)
    if unit == "target" or unit == "targettarget" then
        f.rankTag = p:CreateFontString(nil, "OVERLAY")
        f.rankTag:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", small and 8 or 10, "OUTLINE")
        f.rankTag:SetPoint("BOTTOM", p, "TOP", 0, 1)
        f.rankTag:Hide()
    end

    if unit == "player" then
        local c = CreateFrame("Frame", nil, f)
        c:SetHeight(6)
        c.pips = {}
        for i = 1, 7 do
            local pip = CreateFrame("Frame", nil, c)
            pip:SetHeight(6)
            pip.bg = pip:CreateTexture(nil, "BACKGROUND")
            pip.bg:SetAllPoints()
            pip.bg:SetColorTexture(0.16, 0.16, 0.18, 0.95)
            pip.sb = CreateFrame("StatusBar", nil, pip)
            pip.sb:SetAllPoints()
            pip.sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            pip.sb:SetStatusBarColor(1, 0.82, 0.15)
            c.pips[i] = pip
        end
        c:Hide()
        f.combo = c
    end

    f:SetScript("OnEnter", function(self)
        if Truthy(UnitExists(self.unit)) then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
            GameTooltip:SetUnit(self.unit)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f:SetScript("OnEvent", function(self, event, arg1, arg2)
        if not db then return end
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_HEALTH_FREQUENT"
            or event == "UNIT_CONNECTION" then
            ns.Guard("Unit frame health", UpdateHealth, self)
        elseif event:find("POWER") then
            if self.combo and (arg2 == "COMBO_POINTS" or event == "UNIT_DISPLAYPOWER") then ns.Guard("Combo points", UpdateCombo, self) end
            ns.Guard("Unit frame power", UpdatePower, self)
        elseif event == "PLAYER_TARGET_CHANGED" and self.combo then
            ns.Guard("Combo points", UpdateCombo, self)
        else
            UpdateAllFor(self)
        end
    end)
    f:HookScript("OnShow", function(self) if db then UpdateAllFor(self) end end)
    -- hover keys: while the mouse is over this frame, its keys/wheel are bound to it (secure, works in combat)
    if SecureHandlerWrapScript then
        SecureHandlerWrapScript(f, "OnEnter", ns.clickHeader, [[
            self:ClearBindings()
            local n = self:GetAttribute("ugly-hovercount") or 0
            for i = 1, n do
                local key = self:GetAttribute("ugly-hoverkey" .. i)
                if key then self:SetBindingClick(true, key, self:GetName(), "hover" .. i) end
            end
        ]])
        SecureHandlerWrapScript(f, "OnLeave", ns.clickHeader, [[ self:ClearBindings() ]])
        SecureHandlerWrapScript(f, "OnHide", ns.clickHeader, [[ self:ClearBindings() ]])
    end

    local label = (unit == "player" and "Player") or (unit == "target" and "Target")
        or (unit == "targettarget" and "Target of target") or nil
    if label then
        ns.CreateMover(f, label, function(pt)
            local key = (unit == "player" and "playerPoint") or (unit == "target" and "targetPoint") or "totPoint"
            db.frames[key] = pt
        end)
    end
    frames[unit] = f
    f:Hide()
    return f
end

local function LayoutUnitFrame(f, point)
    local F = db.frames
    local small, isParty = f.small, f.isParty
    local P = small and 30 or (isParty and 38 or 52)
    local W = small and 90 or (isParty and 130 or F.barWidth)
    local HH = small and 9 or (isParty and 13 or F.barHeight)
    local PH = small and 4 or (isParty and 6 or math.max(6, math.floor(F.barHeight * 0.6)))
    local border = math.max(1, db.borderSize)
    local r, g, b = ns.BorderRGB()

    f:SetScale(isParty and F.partyScale or F.scale)
    f:SetSize(P + W + 4, math.max(P, HH + PH + 3))
    if point then
        f:ClearAllPoints()
        f:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    end

    local p = f.portraitHolder
    p:SetSize(P, P)
    p:ClearAllPoints()
    p:SetPoint(f.mirrored and "RIGHT" or "LEFT", f, f.mirrored and "RIGHT" or "LEFT", 0, 0)
    for _, t in ipairs({ f.ring, f.inner, f.portrait }) do ns.SetMaskShape(t, F.portraitShape) end
    ns.Inset(f.ring, p, 0)
    ns.Inset(f.inner, p, border)
    ns.Inset(f.portrait, p, border + 1)
    f.ring:SetColorTexture(r, g, b, db.borderAlpha)
    f.ringRGB = { r, g, b }

    f.health:SetHeight(HH)
    f.power:SetHeight(PH)
    for _, bar in ipairs({ f.health, f.power }) do
        bar:SetWidth(W)
        bar.border:SetColorTexture(r, g, b, db.borderAlpha * 0.9)
    end
    local fontSize = small and 8 or (isParty and 9 or math.max(9, math.min(13, HH - 6)))
    f.health.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontSize, "OUTLINE")
    f.power.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(7, PH - 1), "OUTLINE")
    f.power.text:SetShown(not small and not isParty and F.powerText ~= "none" and PH >= 8)

    f.health:ClearAllPoints()
    f.power:ClearAllPoints()
    local side, other = f.mirrored and "RIGHT" or "LEFT", f.mirrored and "LEFT" or "RIGHT"
    f.health:SetPoint(side, p, other, f.mirrored and -2 or 2, small and 0 or math.floor(PH / 2) + 1)
    f.power:SetPoint("TOP", f.health, "BOTTOM", 0, -1)
    f.name:ClearAllPoints()
    f.name:SetPoint("BOTTOM", f.health, "TOP", 0, 2)

    f.level:SetSize(20, 20)
    f.level:ClearAllPoints()
    f.level:SetPoint("CENTER", p, f.mirrored and "BOTTOMRIGHT" or "BOTTOMLEFT", f.mirrored and -6 or 6, 6)
    f.level.ring:SetColorTexture(r, g, b, 1)
    ns.Inset(f.level.inner, f.level, 2)
    f.level:SetShown(not small and not isParty)

    if f.combo then
        f.combo:SetWidth(W)
        f.combo:ClearAllPoints()
        f.combo:SetPoint("TOP", f.power, "BOTTOM", 0, -3)
    end
end

-- party holder (moves the whole party column)
local partyHolder = CreateFrame("Frame", "UglyUIPartyHolder", UIParent)
partyHolder:SetMovable(true)
partyHolder:SetClampedToScreen(true)
partyHolder:SetSize(180, 4 * 52)
ns.CreateMover(partyHolder, "Party", function(pt) db.frames.partyPoint = pt end)

local BLIZZ_UNIT = { "PlayerFrame", "TargetFrame", "TargetFrameToT", "ComboFrame", "ComboPointPlayerFrame" }
local BLIZZ_PARTY = { "PartyFrame", "CompactPartyFrame", "PartyMemberFrame1", "PartyMemberFrame2",
                      "PartyMemberFrame3", "PartyMemberFrame4", "PartyMemberBackground" }

local function SetWatched(f, on, always)
    if InCombatLockdown() then return end
    if not on then
        UnregisterUnitWatch(f)
        f:Hide()
    elseif always then
        UnregisterUnitWatch(f)
        f:Show()
    else
        RegisterUnitWatch(f)
    end
end

local function RegisterUnitEvents(f)
    f:UnregisterAllEvents()
    local u = f.unit
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEALTH_FREQUENT", "UNIT_POWER_UPDATE",
        "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_PORTRAIT_UPDATE",
        "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_CONNECTION" }) do
        pcall(f.RegisterUnitEvent, f, e, u)
    end
    if u == "target" or u == "player" then pcall(f.RegisterEvent, f, "PLAYER_TARGET_CHANGED") end
    if f.isParty then pcall(f.RegisterEvent, f, "GROUP_ROSTER_UPDATE") end
    pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
end

-- secure frames are created at load time (never in combat)
CreateUnitFrame("player", "UglyUIPlayerFrame", false, false)
CreateUnitFrame("target", "UglyUITargetFrame", true, false)
CreateUnitFrame("targettarget", "UglyUIToTFrame", true, true)
for i = 1, 4 do
    local f = CreateUnitFrame("party" .. i, "UglyUIPartyFrame" .. i, false, false, true)
    f:SetParent(partyHolder)
    party[i] = f
end
-- for the damage meter's mini meters under each frame
ns.UF_PLAYER, ns.UF_PARTY = frames.player, party

---------------------------------------------------------------------------
-- Your debuffs on your target, in a row under the target frame
-- Names/timers can be hidden in combat on this client, but icons and stacks can still be shown, so the
-- row draws whatever it's given. If the game returns nothing at all, it falls back to the casts the
-- Helpers module saw land (ns.HelperCastDebuffs).
---------------------------------------------------------------------------
local DEBUFF_SIZE, DEBUFF_MAX = 24, 8
local debuffRow = CreateFrame("Frame", nil, frames.target)
debuffRow:SetSize(DEBUFF_MAX * (DEBUFF_SIZE + 3), DEBUFF_SIZE + 12)
local debuffIcons = {}
local function DebuffIcon(i)
    local d = debuffIcons[i]
    if d then return d end
    d = CreateFrame("Frame", nil, debuffRow)
    d:SetSize(DEBUFF_SIZE, DEBUFF_SIZE)
    d.edge = d:CreateTexture(nil, "BACKGROUND")
    d.edge:SetAllPoints()
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetPoint("TOPLEFT", 1, -1)
    d.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.count = d:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    d.count:SetPoint("BOTTOMRIGHT", 1, 0)
    d.time = d:CreateFontString(nil, "OVERLAY")
    d.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    d.time:SetPoint("TOP", d, "BOTTOM", 0, -1)
    debuffIcons[i] = d
    return d
end

local function UpdateTargetDebuffs()
    local n = 0
    local now = GetTime()
    if Truthy(UnitExists("target")) ~= false then
        -- in combat the game won't let addons read a mob's debuffs (it errors), so read safely
        local list = {}
        pcall(function()
            for i = 1, 40 do
                local icon, count, exp
                if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                    local a = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL|PLAYER")
                    if not a then break end
                    icon, count, exp = a.icon, a.applications, a.expirationTime
                elseif UnitAura then
                    local nm, ic, c, _, _, ex = UnitAura("target", i, "HARMFUL|PLAYER")
                    if not nm then break end
                    icon, count, exp = ic, c, ex
                else break end
                list[#list + 1] = { icon = icon, count = count, exp = exp }
                if #list >= DEBUFF_MAX then break end
            end
        end)
        for _, e in ipairs(list) do
            n = n + 1
            local d = DebuffIcon(n)
            pcall(d.icon.SetTexture, d.icon, e.icon)
            local c = Known(e.count)
            if ns.IsSecret(e.count) then pcall(d.count.SetText, d.count, e.count)
            else d.count:SetText((type(c) == "number" and c > 1) and c or "") end
            local x = Known(e.exp)
            d.time:SetText((type(x) == "number" and x > now) and ("%d"):format(math.ceil(x - now)) or "")
            d:Show()
        end
        if n == 0 and ns.HelperCastDebuffs then
            for name, c in pairs(ns.HelperCastDebuffs()) do
                local left = c.t + c.dur - now
                if left > 0 and n < DEBUFF_MAX then
                    n = n + 1
                    local d = DebuffIcon(n)
                    local icon
                    if C_Spell and C_Spell.GetSpellTexture then icon = C_Spell.GetSpellTexture(name)
                    elseif GetSpellTexture then icon = GetSpellTexture(name) end
                    d.icon:SetTexture(icon)
                    d.count:SetText("")
                    d.time:SetText(("%d"):format(math.ceil(left)))
                    d:Show()
                end
            end
        end
    end
    local r, g, b = ns.BorderRGB()
    for i = 1, n do
        local d = debuffIcons[i]
        d.edge:SetColorTexture(r, g, b, db.borderAlpha)
        d:ClearAllPoints()
        d:SetPoint("TOPRIGHT", debuffRow, "TOPRIGHT", -(i - 1) * (DEBUFF_SIZE + 3), 0)
    end
    for i = n + 1, #debuffIcons do debuffIcons[i]:Hide() end
end

-- low health pulse on the portrait ring + polling for target of target
local pulse = CreateFrame("Frame")
local acc, t = 0, 0
pulse:SetScript("OnUpdate", function(_, dt)
    if not db or not db.frames.enabled then return end
    t = t + dt
    acc = acc + dt
    if acc > 0.25 then
        acc = 0
        if frames.targettarget:IsVisible() then UpdateAllFor(frames.targettarget) end
        if debuffRow:IsVisible() then ns.Guard("Target debuffs row", UpdateTargetDebuffs) end
    end
    local a = 0.55 + 0.45 * math.abs(math.sin(t * 5))
    for _, f in pairs(frames) do
        if f:IsVisible() and f.ringRGB then
            if f.lowHealth then f.ring:SetColorTexture(1, 0.15, 0.1, a)
            else f.ring:SetColorTexture(f.ringRGB[1], f.ringRGB[2], f.ringRGB[3], db.borderAlpha) end
        end
    end
end)

function UF.init()
    db = ns.GetDB()
    -- 1.4 default look: health colored by how much is left, values on the bar, grey bar backs
    if not db.frames.look14 then
        db.frames.look14 = true
        if db.frames.healthColor == "class" then db.frames.healthColor = "gradient" end
        if db.frames.text == "percent" then db.frames.text = "both" end
        if (db.frames.barWidth or 0) < 150 then db.frames.barWidth = 150 end
    end
    for _, f in pairs(frames) do RegisterUnitEvents(f) end
    -- the Click Casting tab edits ns.CLICK_ROWS rows; make sure they all exist
    local rows = db.frames.clicks
    for i = 1, ns.CLICK_ROWS do
        if type(rows[i]) ~= "table" then rows[i] = {} end
        local r = rows[i]
        r.input, r.mod, r.action = r.input or "left", r.mod or "none", r.action or "none"
        r.value, r.key = r.value or "", r.key or ""
        if r.tgt == nil then r.tgt = true end   -- clicks target the frame's unit unless you untick "Tgt"
    end
end

function UF.apply()
    db = ns.GetDB()
    local F = db.frames
    local on = F.enabled
    local unlocked = not db.locked

    if on then
        LayoutUnitFrame(frames.player, F.playerPoint)
        LayoutUnitFrame(frames.target, F.targetPoint)
        LayoutUnitFrame(frames.targettarget, F.totPoint)
        local tf = frames.target
        debuffRow:ClearAllPoints()
        debuffRow:SetPoint("TOPRIGHT", tf.power, "BOTTOMRIGHT", 0, (tf.combo and tf.combo:IsShown()) and -12 or -4)
        debuffRow:SetShown(F.targetDebuffs and true or false)
        local pp = F.partyPoint
        partyHolder:SetScale(F.partyScale)
        partyHolder:ClearAllPoints()
        partyHolder:SetPoint(pp[1], UIParent, pp[2], pp[3], pp[4])
        local row = F.partyLayout == "row"
        local fw, fh = 0, 0
        -- room for the damage meter's mini meter under each frame
        local extra = (ns.MeterMiniOn and ns.MeterMiniOn()) and 20 or 0
        for i, f in ipairs(party) do
            LayoutUnitFrame(f, nil)
            f:SetScale(1)
            fw, fh = f:GetWidth(), f:GetHeight()
            f:ClearAllPoints()
            if row then
                f:SetPoint("TOPLEFT", partyHolder, "TOPLEFT", (i - 1) * (fw + 10), -14)
            else
                f:SetPoint("TOPLEFT", partyHolder, "TOPLEFT", 0, -(i - 1) * (52 + extra) - 14)
            end
        end
        if row then partyHolder:SetSize(4 * (fw + 10) - 10, fh + 18 + extra)
        else partyHolder:SetSize(math.max(180, fw), 4 * (52 + extra)) end
    end
    partyHolder:SetShown(on and F.showParty and true or false)
    SetWatched(frames.player, on, true)
    SetWatched(frames.target, on and F.showTarget, unlocked)
    SetWatched(frames.targettarget, on and F.showToT, unlocked)
    -- preview: party frames stay up outside a group (empty ones show "party1".. so you can place them)
    for _, f in ipairs(party) do SetWatched(f, on and F.showParty, unlocked or F.partyPreview) end
    for _, f in pairs(frames) do if f:IsShown() then UpdateAllFor(f) end end
    for _, f in pairs(frames) do ns.Guard("Click casting", ApplyClicks, f) end

    for _, n in ipairs(BLIZZ_UNIT) do ns.HideFrame(_G[n], F.hideBlizzard and true or false) end   -- works with ours off too
    for _, n in ipairs(BLIZZ_PARTY) do ns.HideFrame(_G[n], F.hideBlizzardParty and (not on or F.showParty) and true or false) end
end

function UF.resetPositions()
    db = ns.GetDB()
    for _, k in ipairs({ "playerPoint", "targetPoint", "totPoint", "partyPoint" }) do db.frames[k] = CopyTable(UF.defaults[k]) end
    db.frames.scale = 1
    db.frames.partyScale = 1
end

-- Blizzard can bring its party frames back when the group changes or Edit Mode closes
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "GROUP_ROSTER_UPDATE")
pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
local dirty = false
ev:SetScript("OnEvent", function(_, event)
    if not (db and db.frames.hideBlizzardParty and (not db.frames.enabled or db.frames.showParty)) then return end
    if InCombatLockdown() then dirty = true return end
    if event == "GROUP_ROSTER_UPDATE" or dirty then
        dirty = false
        for _, n in ipairs(BLIZZ_PARTY) do ns.HideFrame(_G[n], db.frames.hideBlizzardParty) end
    end
end)
