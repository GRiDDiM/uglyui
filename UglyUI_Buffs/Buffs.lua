-- UglyUI - Buffs
-- Bigger, easier to read buff and debuff icons instead of Blizzard's: big timers that turn yellow then red,
-- icons that blink before they run out, stack counts you can read, debuffs edged in their dispel color,
-- and your weapon imbues / poisons in the row too. Right-click a buff to cancel it (works in combat).
--
-- WoW Forever's client has no secure aura header, so the icons are our own: one secure "cancel aura"
-- button per buff slot (slot N always cancels your Nth buff, so nothing has to move in combat), with
-- the picture drawn on top. Debuffs can't be cancelled anyway, so they're plain frames.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "buffs",
    defaults = {
        enabled   = true,
        hideBlizz = true,
        scale     = 1,
        perRow    = 12,
        debuffs   = true,
        timers    = true,
        timerSize = 13,
        shape     = "rounded",   -- any UglyUI button shape
        blink     = true,        -- blink the last 5 seconds
        point     = { "TOPRIGHT", "TOPRIGHT", -215, -14 },
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SIZE, GAP, TEXT = 36, 6, 16
local MAX_BUFFS, MAX_DEBUFFS = 32, 16

local holder = CreateFrame("Frame", "UglyUIBuffs", UIParent)
holder:SetSize(SIZE * 12, SIZE)
holder:SetMovable(true)
holder:SetClampedToScreen(true)
ns.CreateMover(holder, "Buffs", function(p) db.buffs.point = p end)

---------------------------------------------------------------------------
-- Reading auras
---------------------------------------------------------------------------
-- icon, count, dispelType, duration, expires (each nil when the game hides it)
local function Aura(index, filter)
    local ok, a, b, c, d, e, f
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, filter)
        if ok and type(a) == "table" then return a.icon, a.applications, a.dispelName, a.duration, a.expirationTime end
        return
    end
    if UnitAura then
        ok, a, b, c, d, e, f = pcall(UnitAura, "player", index, filter)
        if ok and a then return b, c, d, e, f end
    end
end

local function Weapon(slot)
    if not GetWeaponEnchantInfo then return end
    local hasMain, mainMs, mainCharges, _, hasOff, offMs, offCharges = GetWeaponEnchantInfo()
    local icon = GetInventoryItemTexture("player", slot)
    if slot == 16 and hasMain then return icon, mainCharges, nil, 0, GetTime() + (mainMs or 0) / 1000 end
    if slot == 17 and hasOff then return icon, offCharges, nil, 0, GetTime() + (offMs or 0) / 1000 end
end

local function TimeText(left)
    if left >= 3600 then return math.floor(left / 3600 + 0.5) .. "h", 1, 1, 1 end
    if left >= 60 then return math.floor(left / 60 + 0.5) .. "m", 1, 1, 1 end
    if left >= 10 then return math.floor(left) .. "", 1, 0.85, 0.2 end
    return ("%.0f"):format(left), 1, 0.25, 0.2
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local all = {}           -- every icon, for the timer loop and restyling
local buffs, debuffs, weapons = {}, {}, {}

local function Look(b, shape)
    b.edge = ns.MaskedTex(b, "BACKGROUND", shape)
    b.edge:SetAllPoints()
    b.icon = ns.MaskedTex(b, "ARTWORK", shape, 1)
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.glow:SetTexture(ns.SOFT)
    b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(SIZE * 1.7, SIZE * 1.7)
    b.glow:SetAlpha(0)
    b.count = b:CreateFontString(nil, "OVERLAY")
    b.count:SetFont(font, 15, "THICKOUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", 3, -2)
    b.time = b:CreateFontString(nil, "OVERLAY")
    b.time:SetFont(font, 13, "OUTLINE")
    b.time:SetPoint("TOP", b, "BOTTOM", 0, -2)
    all[#all + 1] = b
end

local function Tooltip(b)
    if not b.has then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    if b.slot then pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", b.slot)
    else pcall(GameTooltip.SetUnitAura, GameTooltip, "player", b.index, b.filter) end
    if b.secure then GameTooltip:AddLine("Right-click to cancel", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

local function SecureIcon(i, slot)
    local b = CreateFrame("Button", slot and ("UglyUIWeaponBuff" .. slot) or ("UglyUIBuff" .. i), holder, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("RightButtonUp")
    b:SetAttribute("type2", "cancelaura")
    b:SetAttribute("unit", "player")
    if slot then
        b:SetAttribute("target-slot", slot)
        b.slot = slot
    else
        b:SetAttribute("index", i)
        b:SetAttribute("filter", "HELPFUL")
        b.index, b.filter = i, "HELPFUL"
    end
    b.secure = true
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Look(b, "rounded")
    return b
end

local function PlainIcon(i)
    local b = CreateFrame("Frame", nil, holder)
    b:SetSize(SIZE, SIZE)
    b:EnableMouse(true)
    b.index, b.filter = i, "HARMFUL"
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Look(b, "rounded")
    return b
end

for i = 1, MAX_BUFFS do buffs[i] = SecureIcon(i) end
weapons[1], weapons[2] = SecureIcon(nil, 16), SecureIcon(nil, 17)
for i = 1, MAX_DEBUFFS do debuffs[i] = PlainIcon(i) end

-- draw one icon (textures only, so this is fine in combat)
local function Paint(b, icon, count, dtype, duration, expires, kind)
    b.has = icon ~= nil
    count, dtype, duration, expires = ns.Known(count), ns.Known(dtype), ns.Known(duration), ns.Known(expires)
    for _, t in ipairs({ b.icon, b.edge, b.count, b.time }) do t:SetShown(b.has) end
    if not b.has then b.glow:SetAlpha(0) b.expires = nil return end
    b.icon:SetTexture(icon)
    b.count:SetText((type(count) == "number" and count > 1) and count or "")
    b.duration, b.expires = duration, expires
    local r, g, bl
    if kind == "debuff" then
        local c = (DebuffTypeColor and DebuffTypeColor[dtype or "none"]) or { r = 0.8, g = 0, b = 0 }
        r, g, bl = c.r, c.g, c.b
    elseif kind == "weapon" then
        r, g, bl = 0.75, 0.4, 1      -- weapon imbues in purple
    else
        r, g, bl = ns.BorderRGB()
    end
    b.edge:SetColorTexture(r, g, bl, 1)
    b.glow:SetVertexColor(r, g, bl)
end

---------------------------------------------------------------------------
-- Layout: buffs (weapons first) right to left from the corner, debuffs in rows underneath
---------------------------------------------------------------------------
local pending, inFight = nil, false
local nBuffs, nWeapons, nDebuffs = 0, 0, 0

local function Spot(n, perRow, top)
    local col, row = (n - 1) % perRow, math.floor((n - 1) / perRow)
    return -col * (SIZE + GAP), top - row * (SIZE + TEXT + GAP)
end

-- secure buttons only move / show / hide out of combat
local function Place()
    if InCombatLockdown() then pending = true return end
    pending = nil
    local B = db.buffs
    local perRow = B.perRow
    local n = 0
    for _, w in ipairs(weapons) do
        w:ClearAllPoints()
        if w.has then
            n = n + 1
            w:SetPoint("TOPRIGHT", holder, "TOPRIGHT", Spot(n, perRow, 0))
            w:Show()
        else
            w:Hide()
        end
    end
    local maxSlots = math.min(MAX_BUFFS, perRow * 3 - n)
    for i, b in ipairs(buffs) do
        b:ClearAllPoints()
        if i <= maxSlots then
            b:SetPoint("TOPRIGHT", holder, "TOPRIGHT", Spot(n + i, perRow, 0))
            -- out of combat only filled slots are shown; when a fight starts all of them are,
            -- so buffs you get mid-fight still have a (cancelable) spot
            b:SetShown(B.enabled and (b.has or inFight))
        else
            b:Hide()
        end
    end
    local rows = math.max(1, math.ceil((n + math.max(nBuffs, 1)) / perRow))
    local top = -(rows * (SIZE + TEXT + GAP)) - 4
    for i, d in ipairs(debuffs) do
        d:ClearAllPoints()
        d:SetPoint("TOPRIGHT", holder, "TOPRIGHT", Spot(i, perRow, top))
    end
end

local function Refresh()
    if not db then return end
    local B = db.buffs
    nWeapons = 0
    for _, w in ipairs(weapons) do
        local ic, co, dt, du, ex = Weapon(w.slot)
        Paint(w, ic, co, dt, du, ex, "weapon")
        if w.has then nWeapons = nWeapons + 1 end
    end
    nBuffs = 0
    for i, b in ipairs(buffs) do
        Paint(b, Aura(i, "HELPFUL"))
        if b.has then nBuffs = i end
    end
    nDebuffs = 0
    for i, d in ipairs(debuffs) do
        if B.debuffs then
            local ic, co, dt, du, ex = Aura(i, "HARMFUL")
            Paint(d, ic, co, dt, du, ex, "debuff")
            if d.has then nDebuffs = i end
        else
            Paint(d, nil)
        end
        d:SetShown(B.enabled and d.has)
    end
    -- the layout follows how many there are; in combat it waits (pictures still update right away)
    local key = nWeapons .. ":" .. nBuffs
    for _, b in ipairs(buffs) do if b.has ~= b:IsShown() then key = key .. "!" break end end
    if key ~= holder.layoutKey or pending then
        holder.layoutKey = key
        Place()
    end
end

---------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------
local acc, wacc = 0, 0
holder:SetScript("OnUpdate", function(_, dt)
    acc, wacc = acc + dt, wacc + dt
    if acc < 0.1 or not db then return end
    acc = 0
    if wacc > 1 then wacc = 0 Refresh() end    -- weapon imbue time has no event
    local B = db.buffs
    local now = GetTime()
    for _, b in ipairs(all) do
        if b.has and b:IsVisible() then
            local left = type(b.expires) == "number" and b.expires > 0 and (b.expires - now)
            if B.timers and left and left > 0 then
                local t, r, g, bl = TimeText(left)
                b.time:SetText(t)
                b.time:SetTextColor(r, g, bl)
            else
                b.time:SetText("")
            end
            if B.blink and left and left > 0 and left < 5 then
                b.icon:SetAlpha(0.55 + 0.45 * math.sin(now * 10))
                b.glow:SetAlpha(0.7)
            else
                b.icon:SetAlpha(1)
                b.glow:SetAlpha(0)
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local BLIZZ = { "BuffFrame", "TemporaryEnchantFrame", "DebuffFrame" }

local function Apply()
    if InCombatLockdown() then pending = true return end
    local B = db.buffs
    holder:ClearAllPoints()
    holder:SetPoint(B.point[1], UIParent, B.point[2], B.point[3], B.point[4])
    holder:SetScale(B.scale)
    holder:SetSize((SIZE + GAP) * B.perRow, SIZE + TEXT)
    for _, n in ipairs(BLIZZ) do if _G[n] then ns.HideFrame(_G[n], B.hideBlizz and true or false) end end   -- on its own: you can have neither
    for _, b in ipairs(all) do
        if ns.SetMaskShape then ns.SetMaskShape(b.icon, B.shape) ns.SetMaskShape(b.edge, B.shape) end
        b.time:SetFont(font, B.timerSize, "OUTLINE")
    end
    holder:SetShown(B.enabled)
    holder.layoutKey = nil
    Refresh()
    Place()
end

function ns.BuffsStatus()
    local shown = 0
    for _, b in ipairs(buffs) do if b.has and b:IsVisible() then shown = shown + 1 end end
    return ("%d buffs, %d imbues, %d debuffs - %d buff icons showing"):format(nBuffs, nWeapons, nDebuffs, shown)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do pcall(ev.RegisterEvent, ev, e) end
ns.RegUnit(ev, "UNIT_AURA", "player")
ns.RegUnit(ev, "UNIT_INVENTORY_CHANGED", "player")
ev:SetScript("OnEvent", function(_, e, unit)
    if not db or not db.buffs.enabled then return end
    if (e == "UNIT_AURA" or e == "UNIT_INVENTORY_CHANGED") and unit ~= "player" then return end
    if e == "PLAYER_REGEN_DISABLED" then
        -- the last moment before combat locks things: put out every slot so new buffs have a home
        inFight = true
        holder.layoutKey = nil
        Place()
        return
    elseif e == "PLAYER_REGEN_ENABLED" then
        inFight = false
        holder.layoutKey = nil
        Place()
    end
    Refresh()
end)

function M.apply()
    db = ns.GetDB()
    Apply()
end

function M.resetPositions()
    ns.GetDB().buffs.point = CopyTable(M.defaults.point)
end

-- the XML template from older versions still calls these; nothing uses it now
function UglyUI_AuraLoad() end
function UglyUI_AuraAttr() end
function UglyUI_AuraEnter() end
