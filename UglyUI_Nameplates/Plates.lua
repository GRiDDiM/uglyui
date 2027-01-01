-- UglyUI - themed nameplates + quest highlights
-- Floating health bars drawn in your theme (border, colors, target glow), quest icons and a
-- sparkle on mobs you need for a quest, and a sparkle burst + chime when your cursor finds
-- something with quest progress.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "plates",
    defaults = {
        enabled    = false,
        width      = 110,
        height     = 10,
        scale      = 1,
        showName   = true,
        showLevel  = true,
        healthText = true,
        targetGlow = true,
        friendly   = false,
        questIcons = true,
        questGlow  = true,
        cursorFX   = true,
        cursorSound = false,
        debuffs    = true,     -- your debuffs (DoTs, shocks) above each enemy's nameplate
        debuffSize = 20,
        castBars   = true,     -- what each enemy is casting, under its health bar
        rankMark   = true,     -- elites, rares and bosses: colored border, "+" by the level and an Elite / Rare tag
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"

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
    c = ok and ns.Known(c)
    return type(c) == "string" and RANKS[c] or nil
end

---------------------------------------------------------------------------
-- Quest detection (reads the unit's tooltip for "3/10"-style objective lines)
---------------------------------------------------------------------------
local scan = CreateFrame("GameTooltip", "UglyUIScanTip", nil, "GameTooltipTemplate")
scan:SetOwner(WorldFrame, "ANCHOR_NONE")
local questCache = {}

local function LinesHaveQuest(texts)
    for _, t in ipairs(texts) do
        local a, b
        if not ns.IsSecret(t) then a, b = t:match("(%d+)%s*/%s*(%d+)") end
        if a and tonumber(a) < tonumber(b) then return true end
    end
    return false
end

local function UnitIsQuest(unit)
    local guid = ns.Known(UnitGUID(unit))
    if not guid then return false end
    local c = questCache[guid]
    if c and GetTime() - c.t < 5 then return c.v end
    local texts = {}
    local ok = pcall(function()
        if C_TooltipInfo and C_TooltipInfo.GetUnit then
            local d = C_TooltipInfo.GetUnit(unit)
            for _, l in ipairs(d and d.lines or {}) do if l.leftText then texts[#texts + 1] = l.leftText end end
        else
            scan:ClearLines()
            scan:SetUnit(unit)
            for i = 2, scan:NumLines() do
                local fs = _G["UglyUIScanTipTextLeft" .. i]
                local t = fs and fs:GetText()
                if t then texts[#texts + 1] = t end
            end
        end
    end)
    local v = ok and LinesHaveQuest(texts) or false
    questCache[guid] = { t = GetTime(), v = v }
    return v
end

---------------------------------------------------------------------------
-- Nameplate overlay
---------------------------------------------------------------------------
local plates = {}

local function Build(plate)
    local o = CreateFrame("Frame", nil, plate)
    o:SetPoint("CENTER", plate, "CENTER", 0, 0)
    o:SetSize(110, 30)
    o.glow = o:CreateTexture(nil, "BACKGROUND", nil, -7)
    o.glow:SetTexture(ns.SOFT)
    o.glow:SetBlendMode("ADD")
    o.edge = o:CreateTexture(nil, "BACKGROUND", nil, -2)
    o.bg = o:CreateTexture(nil, "BACKGROUND", nil, -1)
    o.hp = CreateFrame("StatusBar", nil, o)
    o.hp:SetStatusBarTexture(ns.MEDIA .. "EnergyFill.tga")
    o.edge:SetPoint("TOPLEFT", o.hp, "TOPLEFT", -2, 2)
    o.edge:SetPoint("BOTTOMRIGHT", o.hp, "BOTTOMRIGHT", 2, -2)
    o.bg:SetAllPoints(o.hp)
    o.name = o:CreateFontString(nil, "OVERLAY")
    o.name:SetFont(font, 10, "OUTLINE")
    o.name:SetPoint("BOTTOM", o.hp, "TOP", 0, 3)
    o.level = o:CreateFontString(nil, "OVERLAY")
    o.level:SetFont(font, 9, "OUTLINE")
    o.level:SetPoint("RIGHT", o.hp, "LEFT", -3, 0)
    o.text = o.hp:CreateFontString(nil, "OVERLAY")
    o.text:SetFont(font, 8, "OUTLINE")
    o.text:SetPoint("CENTER")
    o.rank = o:CreateFontString(nil, "OVERLAY")
    o.rank:SetFont(font, 9, "OUTLINE")
    o.rank:SetPoint("LEFT", o.hp, "RIGHT", 4, 0)
    o.rankGlow = o:CreateTexture(nil, "BACKGROUND", nil, -8)
    o.rankGlow:SetTexture(ns.SOFT)
    o.rankGlow:SetBlendMode("ADD")
    o.quest = o:CreateTexture(nil, "OVERLAY")
    o.quest:SetTexture(QUEST_ICON)
    o.quest:SetSize(18, 18)
    o.quest:SetPoint("LEFT", o.hp, "RIGHT", 4, 0)
    o.sparkle = o:CreateTexture(nil, "OVERLAY", nil, 1)
    o.sparkle:SetTexture(ns.SOFT)
    o.sparkle:SetBlendMode("ADD")
    o.sparkle:SetPoint("CENTER", o.quest, "CENTER")
    o.sparkle:SetSize(34, 34)
    -- cast bar (placed in Style, filled by UpdateCast)
    local c = CreateFrame("StatusBar", nil, o)
    c:SetStatusBarTexture(ns.MEDIA .. "EnergyFill.tga")
    c:Hide()
    c.edge = c:CreateTexture(nil, "BACKGROUND", nil, -2)
    c.edge:SetPoint("TOPLEFT", -1, 1) c.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    c.edge:SetColorTexture(0, 0, 0, 0.9)
    c.bg = c:CreateTexture(nil, "BACKGROUND", nil, -1) c.bg:SetAllPoints()
    c.bg:SetColorTexture(0.03, 0.03, 0.05, 0.85)
    c.icon = c:CreateTexture(nil, "OVERLAY")
    c.icon:SetPoint("RIGHT", c, "LEFT", -2, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = c:CreateFontString(nil, "OVERLAY")
    c.text:SetFont(font, 8, "OUTLINE")
    c.text:SetPoint("CENTER")
    o.cast = c
    return o
end

-- Everything below is "secret-safe": in dungeons WoW hides real numbers/names/booleans from
-- addons (they can be displayed but not compared). We never compare one of those, and the
-- Blizzard plate is only hidden after our own plate is up, so a problem can't leave an enemy
-- with no plate at all.
local Known, Truthy = ns.Known, ns.Truthy

local function Color(unit)
    if Truthy(UnitIsPlayer(unit)) then
        local _, class = UnitClass(unit)
        class = Known(class)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    end
    if UnitIsTapDenied and Truthy(UnitIsTapDenied(unit)) then return 0.5, 0.5, 0.5 end
    local r = Known(UnitReaction(unit, "player"))
    if type(r) == "number" then
        if r <= 3 then return 0.9, 0.2, 0.15 elseif r == 4 then return 0.95, 0.8, 0.2 end
        return 0.25, 0.85, 0.35
    end
    if Truthy(UnitCanAttack("player", unit)) then return 0.9, 0.2, 0.15 end
    return 0.8, 0.8, 0.8
end

local function UpdateHealth(o, unit)
    local cur, max = UnitHealth(unit), UnitHealthMax(unit)
    ns.SetBar(o.hp, cur, max)
    ns.UnitBarText(o.text, unit, "health", db.plates.healthText and "percent" or "none", cur, max)
end

-- the plate that belongs to your target (comparing frames is fine; UnitIsUnit can be secret)
local function IsTargetPlate(o)
    local tp = C_NamePlate and C_NamePlate.GetNamePlateForUnit and ns.Known(C_NamePlate.GetNamePlateForUnit("target"))
    return tp ~= nil and tp == o:GetParent()
end

local function Style(o, unit)
    local P = db.plates
    local r, g, b = ns.BorderRGB()
    o:SetScale(P.scale)
    o.hp:ClearAllPoints()
    o.hp:SetPoint("CENTER", o, "CENTER", 0, -4)
    o.hp:SetSize(P.width, P.height)
    o.bg:SetColorTexture(0.03, 0.03, 0.05, 0.85)
    o.hp:SetStatusBarColor(Color(unit))
    if P.showName then pcall(o.name.SetText, o.name, UnitName(unit) or "") else o.name:SetText("") end
    local lvl = Known(UnitLevel(unit))
    local rank = P.rankMark ~= false and not Truthy(UnitIsPlayer(unit)) and UnitRank(unit) or nil
    local lvlText = (type(lvl) == "number" and lvl > 0) and tostring(lvl) or "??"
    if rank then lvlText = ("|cff%02x%02x%02x%s%s|r"):format(rank[3] * 255, rank[4] * 255, rank[5] * 255, lvlText, rank[2]) end
    o.level:SetText(P.showLevel and lvlText or "")
    o.rank:SetText(rank and rank[1] or "")
    if rank then o.rank:SetTextColor(rank[3], rank[4], rank[5]) end
    o.rankGlow:ClearAllPoints()
    o.rankGlow:SetPoint("CENTER", o.hp, "CENTER")
    o.rankGlow:SetSize(P.width * 1.35, P.height * 3.5)
    o.rankGlow:SetVertexColor(rank and rank[3] or 0, rank and rank[4] or 0, rank and rank[5] or 0, rank and 0.45 or 0)
    local isTarget = IsTargetPlate(o)
    o.glow:ClearAllPoints()
    o.glow:SetPoint("CENTER", o.hp, "CENTER")
    o.glow:SetSize(P.width * 1.5, P.height * 5)
    o.glow:SetVertexColor(r, g, b, (P.targetGlow and isTarget) and 0.7 or 0)
    if isTarget then o.edge:SetColorTexture(1, 1, 1, 1)
    elseif rank then o.edge:SetColorTexture(rank[3], rank[4], rank[5], 1)
    else o.edge:SetColorTexture(r, g, b, db.borderAlpha) end
    -- ranked mobs get a thicker border
    local t = rank and 3 or 2
    o.edge:ClearAllPoints()
    o.edge:SetPoint("TOPLEFT", o.hp, "TOPLEFT", -t, t)
    o.edge:SetPoint("BOTTOMRIGHT", o.hp, "BOTTOMRIGHT", t, -t)
    local q = false
    if P.questIcons and not IsInInstance() and not Truthy(UnitIsPlayer(unit)) and Truthy(UnitCanAttack("player", unit)) then
        q = UnitIsQuest(unit)
    end
    o.isQuest = q
    o.quest:ClearAllPoints()
    if rank then o.quest:SetPoint("LEFT", o.rank, "RIGHT", 3, 0) else o.quest:SetPoint("LEFT", o.hp, "RIGHT", 4, 0) end
    o.quest:SetShown(q)
    o.sparkle:SetShown(q and P.questGlow)
    local h = math.max(7, math.floor(P.height * 0.9))
    o.cast:ClearAllPoints()
    o.cast:SetPoint("TOP", o.hp, "BOTTOM", 0, -4)
    o.cast:SetSize(P.width, h)
    o.cast.icon:SetSize(h + 4, h + 4)
    UpdateHealth(o, unit)
end

-- What the enemy is casting. Start / end times can come back secret in dungeons: then the game times the bar
-- itself where it can (SetTimerDuration), or the bar just shows full with the spell name.
local function StopCast(c) c:SetScript("OnUpdate", nil) c:Hide() end
local function UpdateCast(o, unit)
    local c = o.cast
    if not db.plates.castBars then StopCast(c) return end
    local channel = false
    local name, text, tex, st, et, _, _, notInt = UnitCastingInfo(unit)
    if rawequal(name, nil) and UnitChannelInfo then
        name, text, tex, st, et, _, notInt = UnitChannelInfo(unit)
        channel = not rawequal(name, nil)
    end
    if rawequal(name, nil) then if not c.interrupted then StopCast(c) end return end   -- let "Interrupted" finish
    c.interrupted = nil
    if not pcall(c.text.SetText, c.text, text or name) then c.text:SetText("") end
    pcall(c.icon.SetTexture, c.icon, tex)
    if Known(notInt) == true then c:SetStatusBarColor(0.6, 0.6, 0.65) else c:SetStatusBarColor(1, 0.72, 0.1) end
    local s, e = Known(st), Known(et)
    if type(s) == "number" and type(e) == "number" and e > s then
        c:SetMinMaxValues(0, (e - s) / 1000)
        c:SetScript("OnUpdate", function(self)
            local now = GetTime() * 1000
            if now >= e then StopCast(self) return end
            self:SetValue((channel and (e - now) or (now - s)) / 1000)
        end)
    else
        c:SetScript("OnUpdate", nil)
        local fn = channel and UnitChannelDuration or UnitCastingDuration
        local ok, dur = false, nil
        if fn and c.SetTimerDuration then ok, dur = pcall(fn, unit) end
        if not (ok and dur and pcall(c.SetTimerDuration, c, dur)) then
            c:SetMinMaxValues(0, 1)
            c:SetValue(1)
        end
    end
    c:Show()
end

-- "Interrupted!" for a moment, then gone
local function CastInterrupted(o)
    local c = o.cast
    if not c:IsShown() then return end
    c:SetScript("OnUpdate", nil)
    c:SetMinMaxValues(0, 1) c:SetValue(1)
    c:SetStatusBarColor(0.9, 0.15, 0.1)
    c.text:SetText("Interrupted")
    local token = {}
    c.interrupted = token
    C_Timer.After(0.6, function() if c.interrupted == token then StopCast(c) end end)
end

-- Hide / show Blizzard's own plate under ours. Returns true when Blizzard's is really out of sight.
-- Blizzard sets the plate's alpha again on its own (when a plate is reused, on target changes), and in
-- some places (dungeons, combat) the game won't let addons change it at all - so we watch for both, and
-- if we can't hide Blizzard's, we hide OURS instead: one plate per enemy, never two.
local function BlizzHidden(uf)
    local ok, a = pcall(uf.GetAlpha, uf)
    return ok and type(a) == "number" and not ns.IsSecret(a) and a < 0.05
end
local function ShowBlizzard(plate, show)
    local uf = plate and plate.UnitFrame
    if not uf or (uf.IsForbidden and uf:IsForbidden()) then return show end
    uf.uglyHide = not show
    if not uf.uglyHooked and hooksecurefunc then
        uf.uglyHooked = true
        hooksecurefunc(uf, "SetAlpha", function(self, a)
            if not self.uglyHide or self.uglyBusy or type(a) ~= "number" or ns.IsSecret(a) or a <= 0 then return end
            self.uglyBusy = true
            pcall(self.SetAlpha, self, 0)
            self.uglyBusy = nil
            if not BlizzHidden(self) then
                -- couldn't hide Blizzard's: hide ours instead
                local o = ns.overlayFor and ns.overlayFor[self:GetParent()]
                if o then o:Hide() end
                self.uglyHide = false
            end
        end)
    end
    uf.uglyBusy = true
    pcall(uf.SetAlpha, uf, show and 1 or 0)
    uf.uglyBusy = nil
    if show then return true end
    return BlizzHidden(uf)
end

local function Added(unit)
    local P = db.plates
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
    -- friendly plates: leave Blizzard's alone unless you asked for them (in dungeons we can't tell -> ours)
    local hostile = Truthy(UnitCanAttack("player", unit))
    if not P.friendly and hostile == false then
        if plates[unit] then plates[unit]:Hide() plates[unit] = nil end
        ShowBlizzard(plate, true)
        return
    end
    local o = ns.overlayFor and ns.overlayFor[plate]
    if not o then
        o = Build(plate)
        ns.overlayFor = ns.overlayFor or setmetatable({}, { __mode = "k" })
        ns.overlayFor[plate] = o
    end
    o.unit = unit
    plates[unit] = o
    o:Show()
    local ok = ns.Guard("Nameplates", Style, o, unit)
    if ok then ns.Guard("Nameplate cast", UpdateCast, o, unit) end
    -- only hide Blizzard's plate once ours is drawn, and only keep ours if Blizzard's really went away
    if not ok then o:Hide() ShowBlizzard(plate, true) return end
    if not ShowBlizzard(plate, false) then
        o:Hide() ShowBlizzard(plate, true)
        return
    end
    -- Blizzard finishes setting up a new plate right after us: check again next frame
    C_Timer.After(0, function()
        if plates[unit] ~= o or not o:IsShown() then return end
        if not ShowBlizzard(plate, false) then o:Hide() ShowBlizzard(plate, true) end
    end)
end

local function Removed(unit)
    local o = plates[unit]
    if o then o:Hide() plates[unit] = nil end
end

local function RefreshAll()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then ns.Guard("Nameplates", Added, unit) end
    end
end

-- sparkle pulse
local pulse = CreateFrame("Frame")
local pt = 0
pulse:SetScript("OnUpdate", function(_, dt)
    pt = pt + dt
    local a = 0.35 + 0.35 * math.abs(math.sin(pt * 3))
    for _, o in pairs(plates) do
        if o.isQuest and o.sparkle:IsShown() then
            o.sparkle:SetVertexColor(1, 0.85, 0.3, a)
            o.sparkle:SetSize(30 + a * 16, 30 + a * 16)
        end
    end
end)

---------------------------------------------------------------------------
-- Your debuffs above each enemy's nameplate, each mob its own row.
-- Hung on the game's plate itself, so it works with UglyUI's plates on or off.
-- Names/timers can be hidden in combat on this client; icons and stacks still show. If the game
-- returns nothing for your target, the casts the Helpers module saw land fill in.
---------------------------------------------------------------------------
local DEBUFF_MAX = 6
local rows = setmetatable({}, { __mode = "k" })   -- [plate] = row
local plateUnit = {}                               -- [unit] = plate

local function Row(plate)
    local r = rows[plate]
    if r then return r end
    r = CreateFrame("Frame", nil, plate)
    r:SetSize(10, 10)
    r:SetFrameLevel((plate:GetFrameLevel() or 1) + 20)
    r.icons = {}
    rows[plate] = r
    return r
end

local function RowIcon(r, i, size)
    local d = r.icons[i]
    if not d then
        d = CreateFrame("Frame", nil, r)
        d.edge = d:CreateTexture(nil, "BACKGROUND")
        d.edge:SetAllPoints()
        d.icon = d:CreateTexture(nil, "ARTWORK")
        d.icon:SetPoint("TOPLEFT", 1, -1)
        d.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        d.count = d:CreateFontString(nil, "OVERLAY")
        d.count:SetPoint("BOTTOMRIGHT", 2, -1)
        d.time = d:CreateFontString(nil, "OVERLAY")
        d.time:SetPoint("CENTER", d, "CENTER", 0, 0)
        r.icons[i] = d
    end
    d:SetSize(size, size)
    d.count:SetFont(font, math.max(8, size * 0.45), "OUTLINE")
    d.time:SetFont(font, math.max(8, size * 0.5), "OUTLINE")
    return d
end

local function IsTarget(plate)
    local tp = C_NamePlate and C_NamePlate.GetNamePlateForUnit and Known(C_NamePlate.GetNamePlateForUnit("target"))
    return tp ~= nil and tp == plate
end

-- casts you landed, per mob: [plate] = { [debuff name] = { t = cast time, dur = seconds } }
-- (in combat the game won't let addons read a mob's debuffs at all, so this is what shows then)
local plateCasts = setmetatable({}, { __mode = "k" })
function ns.PlateDebuffCast(name, dur)
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and Known(C_NamePlate.GetNamePlateForUnit("target"))
    if not plate then return end
    plateCasts[plate] = plateCasts[plate] or {}
    plateCasts[plate][name] = { t = GetTime(), dur = dur }
end

local function SpellIcon(name)
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name)) or (GetSpellTexture and GetSpellTexture(name))
end

local function UpdateRow(unit)
    local plate = plateUnit[unit]
    if not plate then return end
    local r = Row(plate)
    local P = db.plates
    local size = P.debuffSize or 20
    local n, now = 0, GetTime()
    if P.debuffs and Truthy(UnitCanAttack("player", unit)) ~= false then
        -- 1) the real debuffs, when the game lets us read them (out of combat)
        local list = {}
        local ok = pcall(function()
            for i = 1, 40 do
                local icon, count, exp
                if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                    local a = C_UnitAuras.GetAuraDataByIndex(unit, i, "HARMFUL|PLAYER")
                    if not a then break end
                    icon, count, exp = a.icon, a.applications, a.expirationTime
                elseif UnitAura then
                    local nm, ic, c, _, _, ex = UnitAura(unit, i, "HARMFUL|PLAYER")
                    if not nm then break end
                    icon, count, exp = ic, c, ex
                else break end
                list[#list + 1] = { icon = icon, count = count, exp = exp }
                if #list >= DEBUFF_MAX then break end
            end
        end)
        -- 2) otherwise: what you cast on this mob
        if not ok or #list == 0 then
            list = {}
            for name, c in pairs(plateCasts[plate] or {}) do
                if now - c.t < c.dur then
                    list[#list + 1] = { icon = SpellIcon(name), exp = c.t + c.dur }
                else
                    plateCasts[plate][name] = nil
                end
            end
        end
        for _, e in ipairs(list) do
            if n >= DEBUFF_MAX then break end
            n = n + 1
            local d = RowIcon(r, n, size)
            pcall(d.icon.SetTexture, d.icon, e.icon)
            if ns.IsSecret(e.count) then pcall(d.count.SetText, d.count, e.count)
            else local c = Known(e.count) d.count:SetText((type(c) == "number" and c > 1) and c or "") end
            local x = Known(e.exp)
            d.time:SetText((type(x) == "number" and x > now) and ("%d"):format(math.ceil(x - now)) or "")
            d:Show()
        end
    end
    local br, bg, bb = ns.BorderRGB()
    local gap = 2
    local w = n * size + math.max(0, n - 1) * gap
    for i = 1, n do
        local d = r.icons[i]
        d.edge:SetColorTexture(br, bg, bb, db.borderAlpha or 1)
        d:ClearAllPoints()
        d:SetPoint("LEFT", r, "LEFT", (i - 1) * (size + gap), 0)
    end
    for i = n + 1, #r.icons do r.icons[i]:Hide() end
    r:SetSize(math.max(1, w), size)
    r:ClearAllPoints()
    -- just above the name: on UglyUI's plate when it's showing, otherwise on the game's
    local o = ns.overlayFor and ns.overlayFor[plate]
    if o and o:IsShown() and o.name then
        r:SetPoint("BOTTOM", o.name, "TOP", 0, 3)
    else
        r:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    end
    r:SetShown(n > 0)
end

function ns.PlateDebuffsOn() return db and db.plates.debuffs and true or false end

local dbEv = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED" }) do pcall(dbEv.RegisterEvent, dbEv, e) end
dbEv:SetScript("OnEvent", function(_, event, unit)
    if not db then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
        if plate and not (plate.IsForbidden and plate:IsForbidden()) then
            plateUnit[unit] = plate
            ns.Guard("Nameplate debuffs", UpdateRow, unit)
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local plate = plateUnit[unit]
        if plate and rows[plate] then rows[plate]:Hide() end
        if plate then plateCasts[plate] = nil end
        plateUnit[unit] = nil
    end
end)
local dAcc = 0
dbEv:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    dAcc = dAcc + dt
    if dAcc < 0.2 then return end
    dAcc = 0
    for unit in pairs(plateUnit) do ns.Guard("Nameplate debuffs", UpdateRow, unit) end
end)

---------------------------------------------------------------------------
-- Cursor quest sparkle: when the tooltip under your cursor shows quest progress
---------------------------------------------------------------------------
local fx = CreateFrame("Frame", "UglyUIQuestSparkle", UIParent)
fx:SetSize(80, 80)
fx:SetFrameStrata("TOOLTIP")
fx:Hide()
fx.glow = fx:CreateTexture(nil, "OVERLAY")
fx.glow:SetTexture(ns.SOFT)
fx.glow:SetBlendMode("ADD")
fx.glow:SetAllPoints()
fx.stars = {}
for i = 1, 6 do
    local s = fx:CreateTexture(nil, "OVERLAY", nil, 1)
    s:SetTexture(ns.MEDIA .. "Diamond.tga")
    s:SetBlendMode("ADD")
    s:SetSize(8, 8)
    fx.stars[i] = s
end
fx.icon = fx:CreateTexture(nil, "OVERLAY", nil, 2)
fx.icon:SetTexture(QUEST_ICON)
fx.icon:SetSize(22, 22)
fx.icon:SetPoint("BOTTOMLEFT", fx, "CENTER", 10, 10)
fx:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local s = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    local a = math.max(0, 1 - self.t / 1.2)
    self.glow:SetVertexColor(1, 0.85, 0.3, a * 0.6)
    for i, st in ipairs(self.stars) do
        local ang = i / 6 * math.pi * 2 + self.t * 2
        local r = 12 + self.t * 40
        st:ClearAllPoints()
        st:SetPoint("CENTER", self, "CENTER", math.cos(ang) * r, math.sin(ang) * r)
        st:SetVertexColor(1, 0.95, 0.6, a)
    end
    self.icon:SetAlpha(a)
    if self.t > 1.2 then self:Hide() end
end)

local lastFX, lastTip = 0, nil
local function CheckTooltip()
    if not (db and db.plates.cursorFX) then return end
    if GameTooltip:GetOwner() ~= UIParent and GameTooltip:GetOwner() ~= WorldFrame then return end
    local texts = {}
    for i = 1, GameTooltip:NumLines() do
        local fs = _G["GameTooltipTextLeft" .. i]
        local t = fs and fs:GetText()
        if ns.IsSecret(t) then return end
        if t then texts[#texts + 1] = t end
    end
    local key = texts[1]
    if not key or key == lastTip and GetTime() - lastFX < 4 then return end
    if LinesHaveQuest(texts) then
        lastTip, lastFX = key, GetTime()
        fx.t = 0
        fx:Show()
        if db.plates.cursorSound then pcall(PlaySoundFile, ns.MEDIA .. "sounds\\quest.ogg", "Master") end
    end
end
GameTooltip:HookScript("OnShow", function() C_Timer.After(0.05, CheckTooltip) end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local registered = false
ev:SetScript("OnEvent", function(_, event, unit)
    if not db or not db.plates.enabled then return end
    if event == "NAME_PLATE_UNIT_ADDED" then ns.Guard("Nameplates", Added, unit)
    elseif event == "PLAYER_REGEN_ENABLED" then RefreshAll()   -- plates we had to give back in combat
    elseif event == "NAME_PLATE_UNIT_REMOVED" then Removed(unit)
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        local o = plates[unit]
        if o then ns.Guard("Nameplate health", UpdateHealth, o, unit) end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        local o = plates[unit]
        if o then ns.Guard("Nameplate cast", CastInterrupted, o) end
    elseif event:sub(1, 15) == "UNIT_SPELLCAST_" then
        local o = plates[unit]
        if o then ns.Guard("Nameplate cast", UpdateCast, o, unit) end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "QUEST_LOG_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" then
        if event ~= "PLAYER_TARGET_CHANGED" then wipe(questCache) end
        for u, o in pairs(plates) do ns.Guard("Nameplates", Style, o, u) end
    end
end)

function M.apply()
    db = ns.GetDB()
    if not db.plates.chimeOff then db.plates.chimeOff, db.plates.cursorSound = true, false end   -- was on by default: off once, then it stays as picked
    if not registered then
        for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_HEALTH", "UNIT_MAXHEALTH",
                             "PLAYER_TARGET_CHANGED", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "PLAYER_REGEN_ENABLED",
                             "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
                             "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
                             "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
            pcall(ev.RegisterEvent, ev, e)
        end
        registered = true
    end
    -- refresh what's on screen
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if unit then
                if db.plates.enabled then ns.Guard("Nameplates", Added, unit)
                else
                    local o = ns.overlayFor and ns.overlayFor[plate]
                    if o then o:Hide() end
                    if not (plate.IsForbidden and plate:IsForbidden()) then ShowBlizzard(plate, true) end
                end
            end
        end
    end
    if not db.plates.enabled then wipe(plates) end
    -- debuff rows for plates already on screen
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if unit and not (plate.IsForbidden and plate:IsForbidden()) then plateUnit[unit] = plate end
        end
    end
end

SLASH_UGLYUIPLATEDEBUFFS1 = "/uglydots"
SlashCmdList.UGLYUIPLATEDEBUFFS = function()
    db = ns.GetDB()
    db.plates.debuffs = not db.plates.debuffs
    ns.P("debuffs on nameplates: " .. (db.plates.debuffs and "on" or "off"))
    if ns.SafeApply then ns.SafeApply() end
end
