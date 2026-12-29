-- UglyUI - Fishing
-- Everything that makes fishing less of a chore:
--   * Easy cast: with a fishing pole in your hands, double right-click the world to cast.
--   * Loud splash: while you fish, game sounds go up and music / ambience go quiet, so you hear the bobber.
--     Your own volume comes back when you put the pole away (or after a couple of minutes without a cast).
--   * Auto loot while fishing, then back to how you had it.
--   * Lure: shows how long your lure has left, warns when it runs out, and one button puts the best lure
--     in your bags on the pole.
--   * Catch log: what you've caught in each zone and how often, plus the fish that got away (lots of
--     getaways mean your skill is too low for that water).
-- The panel shows up when you equip a pole. /ufish shows or hides it.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "fish",
    defaults = {
        enabled  = true,
        panel    = true,        -- show the fishing panel while a pole is equipped
        easyCast = true,        -- double right-click to cast
        loud     = true,        -- louder effects, quiet music and ambience while fishing
        sfx      = 1,           -- effects volume while fishing (0-1)
        autoLoot = true,
        lureWarn = true,
        allZones = false,       -- panel list: this zone or everything
        point    = { "CENTER", "CENTER", 360, -60 },
        log      = {},          -- [zone] = { n = catches, away = getaways, items = { [itemID] = count } }
        saved    = nil,         -- your own sound / loot settings while we've changed them
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local FISHING = (GetSpellInfo and GetSpellInfo(7620)) or "Fishing"
local IDLE_RESTORE = 120     -- seconds without a cast before your sound comes back
local DOUBLE = 0.4           -- seconds between the two right-clicks

-- lures, best first: itemID, skill bonus
local LURES = {
    { 6533, 100 },   -- Aquadynamic Fish Attractor
    { 7307, 75 },    -- Flesh Eating Worm
    { 6532, 75 },    -- Bright Baubles
    { 6811, 50 },    -- Aquadynamic Fish Lens
    { 6530, 50 },    -- Nightcrawlers
    { 6529, 25 },    -- Shiny Bauble
}

---------------------------------------------------------------------------
-- Little helpers
---------------------------------------------------------------------------
local function PoleEquipped()
    local id = GetInventoryItemID("player", 16)
    if not id then return false end
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not inst then return false end
    local _, _, _, _, _, classID, subID = inst(id)
    return classID == 2 and subID == 20
end

-- this client only has C_Item.GetItemInfo
local function GII(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if f then return f(id) end
end
local function CountItem(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and (f(id) or 0) or 0
end

local function BestLure()
    for _, l in ipairs(LURES) do
        if CountItem(l[1]) > 0 then
            local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(l[1])) or GII(l[1])
            if name then return l[1], name, l[2] end
        end
    end
end

local function Skill()
    if not (GetNumSkillLines and GetSkillLineInfo) then return end
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank, temp, mod, maxRank = GetSkillLineInfo(i)
        if not header and name == FISHING then return rank or 0, maxRank or 0, (temp or 0) + (mod or 0) end
    end
end

local function LureLeft()
    if not GetWeaponEnchantInfo then return end
    local has, ms = GetWeaponEnchantInfo()
    if has and PoleEquipped() then return (ms or 0) / 1000 end
end

local function Zone() return (GetRealZoneText and GetRealZoneText()) or "?" end

local function ZoneLog(z)
    db.fish.log = type(db.fish.log) == "table" and db.fish.log or {}
    local t = db.fish.log[z]
    if not t then t = { n = 0, away = 0, items = {} } db.fish.log[z] = t end
    return t
end

local function Clock(s)
    s = math.max(0, math.floor(s or 0))
    if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
    return s .. "s"
end

---------------------------------------------------------------------------
-- Fishing mode: louder splash, auto loot, then everything back
---------------------------------------------------------------------------
local fishing, lastCast = false, 0
local session = { start = 0, n = 0, away = 0 }

local function GetCV(k) return (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(k)) or (GetCVar and GetCVar(k)) end
local function SetCV(k, v) if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, k, v) elseif SetCVar then pcall(SetCVar, k, v) end end

local function Restore()
    local s = db and db.fish.saved
    if type(s) == "table" then
        for k, v in pairs(s) do SetCV(k, v) end
    end
    if db then db.fish.saved = nil end
    fishing = false
end

local function StartFishing()
    lastCast = GetTime()
    if fishing then return end
    fishing = true
    if session.start == 0 then session.start = GetTime() end
    local F = db.fish
    if F.saved then return end   -- already changed (a reload mid-trip)
    local s = {}
    if F.loud then
        for _, k in ipairs({ "Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume" }) do s[k] = GetCV(k) end
        SetCV("Sound_SFXVolume", tostring(F.sfx or 1))
        SetCV("Sound_MusicVolume", "0")
        SetCV("Sound_AmbienceVolume", "0")
    end
    if F.autoLoot then
        s.autoLootDefault = GetCV("autoLootDefault")
        SetCV("autoLootDefault", "1")
    end
    if next(s) then F.saved = s end
end

---------------------------------------------------------------------------
-- Secure buttons: cast and lure (WoW only lets these be clicked by you, which is the point)
---------------------------------------------------------------------------
local Cast = CreateFrame("Button", "UglyUIFishCast", UIParent, "SecureActionButtonTemplate")
Cast:SetAttribute("type", "spell")
Cast:SetAttribute("spell", FISHING)
Cast:RegisterForClicks("AnyUp", "AnyDown")
Cast:SetSize(1, 1)
Cast:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
Cast:SetScript("PostClick", function()
    if not InCombatLockdown() then ClearOverrideBindings(Cast) end
end)

-- easy cast: second right-click within DOUBLE seconds borrows the right mouse button for one click
local lastRight = 0
WorldFrame:HookScript("OnMouseDown", function(_, button)
    if button ~= "RightButton" or not db or not db.fish.enabled or not db.fish.easyCast then return end
    if InCombatLockdown() or IsMounted() or not PoleEquipped() then return end
    local now = GetTime()
    if now - lastRight < DOUBLE then
        lastRight = 0
        SetOverrideBindingClick(Cast, true, "BUTTON2", "UglyUIFishCast")
    else
        lastRight = now
    end
end)

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local P = CreateFrame("Frame", "UglyUIFishing", UIParent)
P:SetSize(230, 210)
P:SetFrameStrata("MEDIUM")
P:SetClampedToScreen(true)
P:SetMovable(true)
P:EnableMouse(true)
P:RegisterForDrag("LeftButton")
P:SetScript("OnDragStart", P.StartMoving)
P:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    db.fish.point = { "CENTER", "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5) }
end)
P:Hide()

P.title = P:CreateFontString(nil, "OVERLAY")
P.title:SetFont(font, 12, "OUTLINE")
P.title:SetPoint("TOPLEFT", 9, -6)
P.title:SetText("FISHING")
P.close = CreateFrame("Button", nil, P)
P.close:SetSize(18, 18)
P.close:SetPoint("TOPRIGHT", -3, -3)
P.close.t = P.close:CreateFontString(nil, "OVERLAY")
P.close.t:SetFont(font, 12, "OUTLINE")
P.close.t:SetPoint("CENTER")
P.close.t:SetText("x")
local hiddenByYou = false
P.close:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    hiddenByYou = true
    P:Hide()
    ns.P("fishing panel hidden until you equip your pole again. /ufish brings it back.")
end)

local function Line(y, size)
    local t = P:CreateFontString(nil, "OVERLAY")
    t:SetFont(font, size or 11, "")
    t:SetPoint("TOPLEFT", 10, y)
    t:SetPoint("RIGHT", -10, 0)
    t:SetJustifyH("LEFT")
    return t
end
P.skill = Line(-30)
P.lure = Line(-46)
P.trip = Line(-62)
P.zone = Line(-84, 10)
P.list = Line(-100, 11)
P.list:SetSpacing(2)
P.list:SetJustifyV("TOP")

local function Btn(name, w, secure)
    local b = CreateFrame("Button", name, P, secure and "SecureActionButtonTemplate,UIPanelButtonTemplate" or "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    return b
end
P.cast = Btn("UglyUIFishCastBtn", 64, true)
P.cast:SetAttribute("type", "spell")
P.cast:SetAttribute("spell", FISHING)
P.cast:RegisterForClicks("AnyUp")
P.cast:SetText("Cast")
P.cast:SetPoint("BOTTOMLEFT", 8, 8)
P.lureBtn = Btn("UglyUIFishLureBtn", 70, true)
P.lureBtn:SetAttribute("type", "macro")
P.lureBtn:RegisterForClicks("AnyUp")
P.lureBtn:SetText("Lure")
P.lureBtn:SetPoint("LEFT", P.cast, "RIGHT", 4, 0)
P.view = Btn(nil, 70)
P.view:SetPoint("LEFT", P.lureBtn, "RIGHT", 4, 0)
P.view:SetScript("OnClick", function()
    db.fish.allZones = not db.fish.allZones
    ns.FishRefresh()
end)
for _, b in ipairs({ P.cast, P.lureBtn, P.view }) do
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self == P.cast then
            GameTooltip:AddLine("Cast your line")
            GameTooltip:AddLine("Or double right-click anywhere in the world.", 0.8, 0.8, 0.85)
        elseif self == P.lureBtn then
            local _, name, bonus = BestLure()
            GameTooltip:AddLine(name and ("Put %s on your pole (+%d)"):format(name, bonus) or "No lures in your bags")
            if not name then GameTooltip:AddLine("Fishing supply vendors sell Shiny Baubles and Nightcrawlers.", 0.8, 0.8, 0.85) end
        else
            GameTooltip:AddLine(db.fish.allZones and "Show this zone" or "Show every zone")
        end
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function UpdateLureMacro()
    if InCombatLockdown() then return end
    local _, name = BestLure()
    P.lureBtn:SetAttribute("macrotext", name and ("/use " .. name .. "\n/use 16") or "")
    P.lureBtn:SetEnabled(name and true or false)
end

local function Top(items, total, max)
    local rows = {}
    for id, n in pairs(items or {}) do rows[#rows + 1] = { id = id, n = n } end
    table.sort(rows, function(a, b) return a.n > b.n end)
    local out = {}
    for i = 1, math.min(max, #rows) do
        local r = rows[i]
        local name, _, q = GII(r.id)
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
        local hex = c and c.hex or "|cffffffff"
        out[#out + 1] = ("%s%s|r  |cffaaaaaa%d  (%d%%)|r"):format(hex, name or ("item " .. r.id), r.n, math.floor(r.n * 100 / math.max(1, total) + 0.5))
    end
    return out
end

function ns.FishRefresh()
    if not db or not P:IsShown() then return end
    local r, g, b = ns.BorderRGB()
    P.title:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
    local rank, maxRank, bonus = Skill()
    if rank then
        P.skill:SetText(("Skill  |cffffffff%d|r / %d%s"):format(rank, maxRank, bonus > 0 and ("  |cff66ff66+%d lure|r"):format(bonus) or ""))
    else
        P.skill:SetText("|cffff6666You haven't learned Fishing yet|r - any fishing trainer in a town teaches it.")
    end
    local left = LureLeft()
    if left and left > 0 then
        P.lure:SetText(("Lure  |cff66ff66%s left|r"):format(Clock(left)))
    else
        local _, name = BestLure()
        P.lure:SetText(name and "Lure  |cffffaa33none on - click Lure|r" or "Lure  |cff999999none (no lures in bags)|r")
    end
    if session.n > 0 or session.away > 0 then
        P.trip:SetText(("This trip  |cffffffff%d|r caught%s  in %s"):format(session.n,
            session.away > 0 and (", |cffff8866%d got away|r"):format(session.away) or "",
            Clock(GetTime() - session.start)))
    else
        P.trip:SetText("This trip  |cff999999nothing yet - double right-click to cast|r")
    end
    local items, total, away = {}, 0, 0
    if db.fish.allZones then
        for _, z in pairs(db.fish.log or {}) do
            total, away = total + (z.n or 0), away + (z.away or 0)
            for id, n in pairs(z.items or {}) do items[id] = (items[id] or 0) + n end
        end
        P.zone:SetText(("|cffbbbbbbEVERY ZONE|r  %d caught"):format(total))
    else
        local z = (db.fish.log or {})[Zone()] or {}
        items, total, away = z.items or {}, z.n or 0, z.away or 0
        P.zone:SetText(("|cffbbbbbb%s|r  %d caught"):format(Zone():upper(), total))
    end
    local lines = Top(items, total, 5)
    if #lines == 0 then lines[1] = "|cff999999No catches logged here yet.|r" end
    local tries = total + away
    if tries >= 10 and away / tries >= 0.25 then
        lines[#lines + 1] = ("|cffff8866%d%% get away here - your skill is low for this water.|r"):format(math.floor(away * 100 / tries + 0.5))
    end
    P.list:SetText(table.concat(lines, "\n"))
    P.view:SetText(db.fish.allZones and "This zone" or "All zones")
    if not InCombatLockdown() then P:SetHeight(math.max(150, 108 + P.list:GetStringHeight() + 34)) end
end

local function ShowPanel(on)
    if InCombatLockdown() then return end
    if on then
        local p = db.fish.point
        P:ClearAllPoints()
        P:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        ns.SkinWindow(P)
        UpdateLureMacro()
        P:Show()
        ns.FishRefresh()
    else
        P:Hide()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local E = CreateFrame("Frame")
local lureWarned = false
local lastLoot = 0

local function Check()
    if not db then return end
    local pole = db.fish.enabled and PoleEquipped()
    if not pole then
        hiddenByYou = false
        if fishing or db.fish.saved then Restore() end
        if P:IsShown() then ShowPanel(false) end
        return
    end
    if db.fish.panel and not hiddenByYou and not P:IsShown() then ShowPanel(true) end
end

E:SetScript("OnEvent", function(_, ev, a1, a2, a3)
    if not db or not db.fish.enabled then return end
    if ev == "PLAYER_EQUIPMENT_CHANGED" or ev == "PLAYER_ENTERING_WORLD" or ev == "PLAYER_REGEN_ENABLED" then
        Check()
        if ev == "PLAYER_REGEN_ENABLED" then UpdateLureMacro() end
    elseif ev == "UNIT_SPELLCAST_CHANNEL_START" then
        if a1 == "player" then
            local name = GetSpellInfo and a3 and GetSpellInfo(a3)
            if not name and UnitChannelInfo then name = UnitChannelInfo("player") end
            if name == FISHING then StartFishing() end
        end
    elseif ev == "LOOT_OPENED" then
        if IsFishingLoot and IsFishingLoot() and GetTime() - lastLoot > 1 then
            lastLoot = GetTime()
            local z = ZoneLog(Zone())
            for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
                local link = GetLootSlotLink and GetLootSlotLink(i)
                local id = link and tonumber(link:match("item:(%d+)"))
                if id then
                    local _, _, qty = GetLootSlotInfo(i)
                    z.items[id] = (z.items[id] or 0) + (qty or 1)
                end
            end
            z.n = z.n + 1
            session.n = session.n + 1
            ns.FishRefresh()
        end
    elseif ev == "UI_ERROR_MESSAGE" or ev == "UI_INFO_MESSAGE" then
        local msg = type(a2) == "string" and a2 or a1
        if msg == ERR_FISH_ESCAPED then
            local z = ZoneLog(Zone())
            z.away = (z.away or 0) + 1
            session.away = session.away + 1
            ns.FishRefresh()
        end
    elseif ev == "BAG_UPDATE_DELAYED" then
        UpdateLureMacro()
    elseif ev == "PLAYER_LOGOUT" then
        Restore()
    end
end)
for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "LOOT_OPENED",
                      "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT" }) do
    pcall(E.RegisterEvent, E, ev)
end
ns.RegUnit(E, "UNIT_SPELLCAST_CHANNEL_START", "player")

-- once a second: lure timer, lure warning, putting your sound back after a break
local tick = 0
E:SetScript("OnUpdate", function(_, el)
    tick = tick + el
    if tick < 1 then return end
    tick = 0
    if not db or not db.fish.enabled then return end
    if fishing and GetTime() - lastCast > IDLE_RESTORE then Restore() end
    if PoleEquipped() then
        local left = LureLeft()
        if left and left > 0 then
            lureWarned = false
        elseif fishing and db.fish.lureWarn and not lureWarned then
            lureWarned = true
            local _, name = BestLure()
            ns.P(name and ("your lure ran out - click Lure on the fishing panel to put on %s."):format(name)
                or "your lure ran out (and there are no lures in your bags).")
            if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
        end
    end
    ns.FishRefresh()
end)

---------------------------------------------------------------------------
function M.apply()
    db = ns.GetDB()
    local F = db.fish
    F.log = type(F.log) == "table" and F.log or {}
    if not fishing and F.saved then Restore() end   -- left over from a crash or a reload mid-trip
    if not F.enabled then
        if fishing or F.saved then Restore() end
        ShowPanel(false)
        return
    end
    if not F.panel and P:IsShown() then ShowPanel(false) end
    Check()
    if P:IsShown() then ns.SkinWindow(P) ns.FishRefresh() end
end

function M.resetPositions()
    ns.GetDB().fish.point = CopyTable(M.defaults.point)
end

function ns.FishResetLog()
    db.fish.log = {}
    session.n, session.away, session.start = 0, 0, 0
    ns.FishRefresh()
    ns.P("fishing log cleared.")
end

SLASH_UGLYUIFISH1 = "/ufish"
SlashCmdList.UGLYUIFISH = function(msg)
    if not db then return end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then ns.FishResetLog() return end
    if InCombatLockdown() then ns.P("the fishing panel can't open in combat.") return end
    if P:IsShown() then hiddenByYou = true ShowPanel(false) else hiddenByYou = false ShowPanel(true) end
end
