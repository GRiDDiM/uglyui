-- UglyUI - Damage meter
-- DPS, damage, HPS, healing, damage taken, interrupts and dispels for you and your group, in a small
-- themed window. The numbers come from the game's own combat tracking (the same totals its built-in
-- meter uses), so it works without the combat log - in dungeons too, where WoW may hand some values over
-- as "secret": those still show, they just can't be sorted or shortened by us.
--   * Current fight / Overall / past fights (click the segment button)
--   * click the mode button for the next view, right-click for the previous one
--   * drag the header to move it; /umeter shows or hides it, /umeter reset clears the data

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "meter",
    defaults = {
        enabled   = true,
        mode      = "dps",        -- dps, damage, hps, healing, taken, interrupts, dispels
        session   = "current",    -- current, overall
        rows      = 8,
        width     = 250,
        rowHeight = 18,
        scale     = 1,
        alpha     = 0.92,
        perSecond = true,         -- show per second next to the total (damage / healing)
        hideOOC   = false,        -- only show in fights and groups
        shown     = true,         -- the meter window
        mini      = true,         -- a mini meter under your unit frame and each party frame
        point     = { "BOTTOMRIGHT", "BOTTOMRIGHT", -250, 240 },
    },
}
ns.RegisterModule(M)

local DM = C_DamageMeter
local MT = Enum and Enum.DamageMeterType or {}
local ST = Enum and Enum.DamageMeterSessionType or {}
-- rate = sorted and shown by per second (total in grey beside it); ps = total with per second beside it
local MODES = {
    { key = "dps",        name = "DPS",          type = MT.Dps or MT.DamageDone,  rate = true },
    { key = "damage",     name = "Damage",       type = MT.DamageDone,  ps = true },
    { key = "hps",        name = "HPS",          type = MT.Hps or MT.HealingDone, rate = true },
    { key = "healing",    name = "Healing",      type = MT.HealingDone, ps = true },
    { key = "taken",      name = "Damage taken", type = MT.DamageTaken },
    { key = "interrupts", name = "Interrupts",   type = MT.Interrupts },
    { key = "dispels",    name = "Dispels",      type = MT.Dispels },
}
local MODE_KEYS = {}
for _, m in ipairs(MODES) do MODE_KEYS[#MODE_KEYS + 1] = m.key end
ns.METER_MODES = MODE_KEYS
ns.METER_SESSIONS = { "current", "overall" }

local IsSecret, Known = ns.IsSecret, ns.Known
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function ModeDef()
    for _, m in ipairs(MODES) do if m.key == db.meter.mode then return m end end
    return MODES[1]
end

local function Short(n)
    if IsSecret(n) then return nil end
    n = tonumber(n) or 0
    if n >= 1e6 then return ("%.2fm"):format(n / 1e6) end
    if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
    return ("%d"):format(n)
end

-- put a number in a font string, secret or not
local function SetNumber(fs, n, prefix)
    local s = Short(n)
    if s then fs:SetText((prefix or "") .. s) return end
    if AbbreviateNumbers and pcall(function() fs:SetText(AbbreviateNumbers(n)) end) then return end
    if not pcall(fs.SetText, fs, n) then fs:SetText("?") end
end

-- per second numbers: whole numbers, no decimals (12345, or 123k once it gets big)
local function SetRate(fs, n)
    if rawequal(n, nil) then fs:SetText("") return end
    if not IsSecret(n) then
        n = tonumber(n) or 0
        if n >= 1e5 then fs:SetText(("%dk"):format(math.floor(n / 1e3 + 0.5)))
        else fs:SetText(("%d"):format(math.floor(n + 0.5))) end
        return
    end
    local ok, txt = pcall(string.format, "%d", n)   -- a number the game keeps secret can still be formatted
    if ok and pcall(fs.SetText, fs, txt) then return end
    SetNumber(fs, n)
end

-- per second for a row: the game's own number, or total / fight length when the game left it out (it does for
-- other players now and then). Returns nil when neither can be read (secret values in a fight can't be divided).
local function PerSec(src, dur)
    local aps = src and src.amountPerSecond
    if not rawequal(aps, nil) then return aps end
    local t = src and src.totalAmount
    if not rawequal(t, nil) and not IsSecret(t) and dur and not IsSecret(dur) and dur > 0 then return t / dur end
    return nil
end

---------------------------------------------------------------------------
-- Reading the game's totals
---------------------------------------------------------------------------
local pastID   -- a finished fight picked from the segment menu (nil = current / overall)
local function Session(mode)
    if not (DM and mode.type) then return nil end
    if pastID and DM.GetCombatSessionFromID then
        local ok, s = pcall(DM.GetCombatSessionFromID, pastID, mode.type)
        if ok then return s end
    end
    if not DM.GetCombatSessionFromType then return nil end
    local st = db.meter.session == "overall" and (ST.Overall or 0) or (ST.Current or 1)
    local ok, s = pcall(DM.GetCombatSessionFromType, st, mode.type)
    return ok and s or nil
end

local function PastFights()
    if not (DM and DM.GetAvailableCombatSessions) then return {} end
    local ok, list = pcall(DM.GetAvailableCombatSessions)
    return (ok and type(list) == "table") and list or {}
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIMeter", UIParent)
W:SetFrameStrata("MEDIUM")
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:Hide()
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2) W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 1, -1) W.bg:SetPoint("BOTTOMRIGHT", -1, 1)

W.head = CreateFrame("Frame", nil, W)
W.head:SetPoint("TOPLEFT", 1, -1) W.head:SetPoint("TOPRIGHT", -1, -1) W.head:SetHeight(20)
W.head:EnableMouse(true)
W.head:RegisterForDrag("LeftButton")
W.head:SetScript("OnDragStart", function() if not InCombatLockdown() then W:StartMoving() end end)
W.head:SetScript("OnDragStop", function()
    W:StopMovingOrSizing()
    local p, _, rp, x, y = W:GetPoint()
    db.meter.point = { p, rp, x, y }
end)
W.head.bg = W.head:CreateTexture(nil, "BACKGROUND") W.head.bg:SetAllPoints()
W.head.line = W.head:CreateTexture(nil, "ARTWORK") W.head.line:SetHeight(1)
W.head.line:SetPoint("BOTTOMLEFT") W.head.line:SetPoint("BOTTOMRIGHT")

local function HeadButton(w, onClick, tip)
    local b = CreateFrame("Button", nil, W.head)
    b:SetSize(w, 16)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY")
    b.t:SetFont(font, 10, "OUTLINE")
    b.t:SetPoint("CENTER")
    local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local Refresh   -- below

W.mode = HeadButton(84, function(_, btn)
    local idx = 1
    for i, m in ipairs(MODES) do if m.key == db.meter.mode then idx = i end end
    idx = (idx - 1 + (btn == "RightButton" and -1 or 1)) % #MODES + 1
    db.meter.mode = MODES[idx].key
    Refresh()
end, "What to show. Left-click: next. Right-click: previous.")
W.mode:SetPoint("LEFT", 3, 0)

-- the segment menu: Current, Overall, then finished fights
local menu = CreateFrame("Frame", "UglyUIMeterMenu", UIParent)
menu:SetFrameStrata("DIALOG")
menu:SetSize(170, 10)
menu:EnableMouse(true)
menu:Hide()
menu.bg = menu:CreateTexture(nil, "BACKGROUND") menu.bg:SetAllPoints() menu.bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
menu.items = {}
tinsert(UISpecialFrames, "UglyUIMeterMenu")
menu:SetScript("OnUpdate", function(self, dt)
    if self:IsMouseOver(10, -10, -10, 10) then self.away = 0 return end
    self.away = (self.away or 0) + dt
    if self.away > 1 then self:Hide() end
end)

local function ShowMenu(anchor)
    local rows = {
        { text = "Current fight", fn = function() pastID = nil db.meter.session = "current" end },
        { text = "Overall", fn = function() pastID = nil db.meter.session = "overall" end },
    }
    local list = PastFights()
    for i = #list, math.max(1, #list - 9), -1 do
        local s = list[i]
        if type(s) == "table" and s.sessionID then
            local name = (not IsSecret(s.name) and s.name) or ("Fight " .. i)
            local id = s.sessionID
            rows[#rows + 1] = { text = name, fn = function() pastID = id end }
        end
    end
    if DM and DM.ResetAllCombatSessions then
        rows[#rows + 1] = { text = "|cffff7777Reset all|r", fn = function() pcall(DM.ResetAllCombatSessions) pastID = nil end }
    end
    local y = -4
    for i, r in ipairs(rows) do
        local it = menu.items[i]
        if not it then
            it = CreateFrame("Button", nil, menu)
            it:SetSize(166, 18)
            it.t = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            it.t:SetPoint("LEFT", 6, 0) it.t:SetPoint("RIGHT", -6, 0) it.t:SetJustifyH("LEFT") it.t:SetWordWrap(false)
            local hl = it:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.1)
            menu.items[i] = it
        end
        it.t:SetText(r.text)
        it:SetScript("OnClick", function() r.fn() menu:Hide() Refresh() end)
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", 2, y)
        it:Show()
        y = y - 18
    end
    for i = #rows + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetHeight(-y + 4)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu.away = 0
    menu:Show()
end

W.seg = HeadButton(64, function(self, btn)
    if btn == "RightButton" then
        pastID = nil
        db.meter.session = db.meter.session == "overall" and "current" or "overall"
        Refresh()
    else
        ShowMenu(self)
    end
end, "Which fight. Click: pick (current, overall, earlier fights, reset). Right-click: current / overall.")
W.seg:SetPoint("LEFT", W.mode, "RIGHT", 3, 0)

W.close = HeadButton(16, function() db.meter.shown = false W:Hide() end, "Hide (/umeter to show again)")
W.close.t:SetText("X")
W.close:SetPoint("RIGHT", -3, 0)

W.time = W.head:CreateFontString(nil, "OVERLAY")
W.time:SetFont(font, 10, "OUTLINE")
W.time:SetPoint("RIGHT", W.close, "LEFT", -5, 0)

W.empty = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
W.empty:SetPoint("TOPLEFT", 8, -28)
W.empty:SetPoint("RIGHT", -8, 0)
W.empty:SetJustifyH("LEFT")

local rows = {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("StatusBar", nil, W)
    r:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    r.bg = r:CreateTexture(nil, "BACKGROUND") r.bg:SetAllPoints() r.bg:SetColorTexture(0.08, 0.08, 0.11, 0.8)
    r.rank = r:CreateFontString(nil, "OVERLAY")
    r.name = r:CreateFontString(nil, "OVERLAY")
    r.value = r:CreateFontString(nil, "OVERLAY")
    r.ps = r:CreateFontString(nil, "OVERLAY")
    r.rank:SetPoint("LEFT", 3, 0)
    r.name:SetPoint("LEFT", r.rank, "RIGHT", 3, 0)
    r.ps:SetPoint("RIGHT", -4, 0)
    r.value:SetPoint("RIGHT", r.ps, "LEFT", -4, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
    r.name:SetJustifyH("LEFT") r.name:SetWordWrap(false)
    rows[i] = r
    return r
end

local function ClassColor(cls)
    local ok, c = pcall(function() return RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] end)
    if ok and c then return c.r, c.g, c.b end
    return 0.55, 0.55, 0.6
end

local function Layout()
    local C = db.meter
    local r, g, b = ns.BorderRGB()
    W:SetScale(C.scale or 1)
    W:SetWidth(C.width or 250)
    W.edge:SetColorTexture(r, g, b, 0.85)
    W.bg:SetColorTexture(0.02, 0.02, 0.035, C.alpha or 0.92)
    W.head.bg:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    W.head.line:SetColorTexture(r, g, b, 0.9)
    for _, btn in ipairs({ W.mode, W.seg, W.close }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
    local h = C.rowHeight or 18
    local fs = math.max(9, math.floor(h * 0.62))
    for i = 1, math.max(#rows, C.rows or 8) do
        local row = Row(i)
        row:SetHeight(h)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 3, -23 - (i - 1) * (h + 1))
        row:SetPoint("RIGHT", W, "RIGHT", -3, 0)
        for _, t in ipairs({ row.rank, row.name, row.value, row.ps }) do t:SetFont(font, fs, "OUTLINE") end
        row.ps:SetTextColor(0.75, 0.75, 0.75)
        row.rank:SetTextColor(0.7, 0.7, 0.7)
        if i > (C.rows or 8) then row:Hide() end
    end
    W:SetHeight(23 + (C.rows or 8) * (h + 1) + 3)
    W:ClearAllPoints()
    local p = C.point
    W:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

Refresh = function()
    if not (db and W:IsShown()) then return end
    local C = db.meter
    local mode = ModeDef()
    W.mode.t:SetText(mode.name)
    W.seg.t:SetText(pastID and "Earlier" or (C.session == "overall" and "Overall" or "Current"))
    if not DM then
        W.empty:SetText("This game client doesn't give addons fight totals, so the meter has nothing to show.")
        for _, row in ipairs(rows) do row:Hide() end
        W.time:SetText("")
        return
    end
    local s = Session(mode)
    local list = s and s.combatSources or {}
    local n = math.min(#list, C.rows or 8)
    W.empty:SetText(n == 0 and "No fight yet - go hit something." or "")
    local dur = s and s.durationSeconds
    if dur and not IsSecret(dur) and dur > 0 then
        W.time:SetText(("%d:%02d"):format(math.floor(dur / 60), math.floor(dur % 60)))
    else
        W.time:SetText("")
    end
    local maxV = s and s.maxAmount
    -- DPS / HPS: bars and numbers by per second (the list comes best first); totals when that's unreadable
    local top = mode.rate and list[1] and list[1].amountPerSecond
    local byRate = mode.rate and not rawequal(top, nil) and not IsSecret(top) and top > 0
    if byRate then maxV = top end
    for i = 1, n do
        local src = list[i]
        local row = Row(i)
        pcall(row.SetMinMaxValues, row, 0, maxV or 1)
        local barV = byRate and src.amountPerSecond or src.totalAmount
        if not pcall(row.SetValue, row, barV or 0) then row:SetValue(0) end
        local cr, cg, cb = ClassColor(src.classFilename)
        local me = false
        pcall(function() me = src.isLocalPlayer == true end)
        row:SetStatusBarColor(cr, cg, cb, me and 0.95 or 0.75)
        row.rank:SetText(i .. ".")
        if not pcall(row.name.SetText, row.name, src.name) then row.name:SetText("?") end
        local aps = PerSec(src, dur)
        if mode.rate then
            if rawequal(aps, nil) then SetNumber(row.value, src.totalAmount) else SetRate(row.value, aps) end
            row.ps:Show()
            SetNumber(row.ps, src.totalAmount)   -- the total, in grey
        elseif mode.ps and C.perSecond and not rawequal(aps, nil) then
            SetNumber(row.value, src.totalAmount)
            row.ps:Show()
            SetRate(row.ps, aps)
        else
            SetNumber(row.value, src.totalAmount)
            row.ps:SetText("")
            row.ps:Hide()
        end
        row:Show()
    end
    for i = n + 1, #rows do rows[i]:Hide() end
end

---------------------------------------------------------------------------
-- Mini meters: a thin bar under your unit frame and each party frame with just that person's number
---------------------------------------------------------------------------
function ns.MeterMiniOn() return db and db.meter.enabled and db.meter.mini and true or false end

local minis = {}
local function Mini(f)
    local m = minis[f]
    if m then return m end
    m = CreateFrame("StatusBar", nil, f)
    m:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    m:SetHeight(15)
    m.edge = m:CreateTexture(nil, "BACKGROUND", nil, -1)
    m.edge:SetPoint("TOPLEFT", -1, 1) m.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    m.bg = m:CreateTexture(nil, "BACKGROUND") m.bg:SetAllPoints()
    m.label = m:CreateFontString(nil, "OVERLAY") m.label:SetFont(font, 11, "OUTLINE") m.label:SetPoint("LEFT", 3, 0)
    m.value = m:CreateFontString(nil, "OVERLAY") m.value:SetFont(font, 11, "OUTLINE")
    m.value:SetPoint("LEFT", m.label, "RIGHT", 4, 0)
    m.ps = m:CreateFontString(nil, "OVERLAY") m.ps:SetFont(font, 10, "OUTLINE")
    m.ps:SetPoint("LEFT", m.value, "RIGHT", 5, 0)
    m.ps:SetTextColor(0.75, 0.75, 0.75)
    m.rank = m:CreateFontString(nil, "OVERLAY") m.rank:SetFont(font, 11, "OUTLINE") m.rank:SetPoint("RIGHT", -3, 0)
    m.label:SetTextColor(0.75, 0.75, 0.8)
    m.rank:SetTextColor(1, 0.82, 0.3)
    minis[f] = m
    return m
end

local function PlainString(v) return type(v) == "string" and not IsSecret(v) and v or nil end

-- one person's numbers straight from the game by unit, so a party member's mini meter doesn't vanish in a fight
-- (names and IDs come back secret then, so they can't be matched to the list)
local BASE = { dps = MT.DamageDone, hps = MT.HealingDone }
local function UnitSource(t, unit)
    if not (DM and t and unit) or pastID then return nil end
    local ok, s
    if db.meter.session ~= "overall" and DM.GetCurrentCombatSessionSource then
        ok, s = pcall(DM.GetCurrentCombatSessionSource, t, unit)
    elseif DM.GetCombatSessionSourceFromType then
        ok, s = pcall(DM.GetCombatSessionSourceFromType, ST.Overall or 0, t, UnitGUID(unit))
    end
    return ok and type(s) == "table" and s or nil
end

local function UpdateMini()
    local frames = {}
    if ns.UF_PLAYER then frames[#frames + 1] = ns.UF_PLAYER end
    for _, f in ipairs(ns.UF_PARTY or {}) do frames[#frames + 1] = f end
    if #frames == 0 then return end
    local mode = ModeDef()
    local s = Session(mode)
    local list = s and s.combatSources or {}
    -- who's who: by GUID or name when the game lets us read them; you by the "that's you" flag
    local byGUID, byName, me = {}, {}, nil
    for i, src in ipairs(list) do
        local g, n = PlainString(src.sourceGUID), PlainString(src.name)
        if g then byGUID[g] = i end
        if n then byName[n] = i end
        local ok, isMe = pcall(function() return src.isLocalPlayer == true end)
        if ok and isMe then me = i end
    end
    local top
    if list[1] then
        top = list[1].totalAmount
        if mode.rate and not rawequal(list[1].amountPerSecond, nil) then top = list[1].amountPerSecond end
    end
    local maxV = (not rawequal(top, nil) and not IsSecret(top)) and top or (s and s.maxAmount)
    local r, g, b = ns.BorderRGB()
    for _, f in ipairs(frames) do
        local m = Mini(f)
        local idx
        if f:IsShown() and f.unit and UnitExists(f.unit) then
            if f.unit == "player" and me then idx = me end
            if not idx then
                local guid = PlainString(UnitGUID(f.unit))
                idx = guid and byGUID[guid]
            end
            if not idx then
                local name = PlainString(GetUnitName and GetUnitName(f.unit, true) or UnitName(f.unit))
                idx = name and (byName[name] or byName[(name:gsub("%-.*$", ""))])
            end
        end
        local src = idx and list[idx]
        local label, v, ps = mode.name, nil, nil
        local vRate = false   -- is v a per-second number (then no decimals)
        if src then
            v = src.totalAmount
            local aps = PerSec(src, s and s.durationSeconds)
            if mode.rate then
                if not rawequal(aps, nil) then v, ps, vRate = aps, src.totalAmount, true end
            elseif mode.ps and db.meter.perSecond then
                ps = aps
            end
        elseif f:IsShown() and f.unit and UnitExists(f.unit) then
            -- not in the list we can read: ask the game for this unit directly (rate views by their total)
            local u = UnitSource(mode.rate and (BASE[mode.key] or mode.type) or mode.type, f.unit)
            if u and not rawequal(u.totalAmount, nil) then
                src = u
                v = u.totalAmount
                ps = u.amountPerSecond
                if mode.rate then
                    if not rawequal(ps, nil) then v, ps, vRate = ps, u.totalAmount, true
                    else label = (mode.key == "hps") and "Healing" or "Damage" end
                elseif not (mode.ps and db.meter.perSecond) then
                    ps = nil
                end
                idx = nil
            end
        end
        if src then
            m:ClearAllPoints()
            m:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3)
            m:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3)
            m.edge:SetColorTexture(r, g, b, 0.6)
            m.bg:SetColorTexture(0.04, 0.04, 0.06, 0.9)
            local ok, c = pcall(function() return RAID_CLASS_COLORS and RAID_CLASS_COLORS[src.classFilename] end)
            if ok and c then m:SetStatusBarColor(c.r, c.g, c.b, 0.6) else m:SetStatusBarColor(r, g, b, 0.6) end
            pcall(m.SetMinMaxValues, m, 0, maxV or 1)
            if not pcall(m.SetValue, m, v or 0) then m:SetValue(0) end
            m.label:SetText(label)
            if vRate then SetRate(m.value, v) else SetNumber(m.value, v) end
            if not rawequal(ps, nil) then
                if vRate then SetNumber(m.ps, ps) else SetRate(m.ps, ps) end
                m.ps:Show()
            else m.ps:SetText("") m.ps:Hide() end
            m.rank:SetText(idx and ("#" .. idx) or "")
            m:Show()
        else
            m:Hide()
        end
    end
end

local function HideMini() for _, m in pairs(minis) do m:Hide() end end

-- show / hide: your choice, then "only in fights and groups" if that's on
local function Visible()
    local C = db.meter
    if not (C.enabled and C.shown) then return false end   -- the window (mini meters have their own switch)
    if C.hideOOC and not (UnitAffectingCombat("player") or IsInGroup()) then return false end
    return true
end

local acc = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    acc = acc + dt
    if acc < 0.4 then return end
    acc = 0
    local v = Visible()
    if v ~= W:IsShown() then W:SetShown(v) end
    if v then ns.Guard("Damage meter", Refresh) end
    if ns.MeterMiniOn() then ns.Guard("Mini meters", UpdateMini) else HideMini() end
end)

function M.init()
    db = ns.GetDB()
    SLASH_UGLYUIMETER1 = "/umeter"
    SlashCmdList.UGLYUIMETER = function(msg)
        msg = (msg or ""):lower():match("^%s*(.-)%s*$")
        if msg == "reset" then
            if DM and DM.ResetAllCombatSessions then pcall(DM.ResetAllCombatSessions) pastID = nil ns.P("damage meter reset.")
            else ns.P("this game client can't reset the meter's fights from an addon.") end
            return
        end
        db.meter.shown = not db.meter.shown
        if db.meter.shown then db.meter.enabled = true end
        ns.P(db.meter.shown and "damage meter shown." or "damage meter hidden (/umeter to show it).")
    end
end

function M.apply()
    db = ns.GetDB()
    Layout()
    W:SetShown(Visible())
    Refresh()
end

function M.resetPositions()
    db = ns.GetDB()
    db.meter.point = CopyTable(M.defaults.point)
end
