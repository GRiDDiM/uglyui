-- UglyUI - Combat ticker
-- A news-ticker strip that scrolls what you actually cast (and optionally damage/heals),
-- tagged with the button or wheel input that fired it - handy for checking macros.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "ticker",
    defaults = {
        enabled    = false,
        position   = "bottom",   -- "bottom" or "top"
        offset     = 0,
        height     = 22,
        fontSize   = 13,
        speed      = 70,
        bgAlpha    = 0.55,
        lineColor  = "border",
        showCasts  = true,
        showFailed = true,
        showSource = true,       -- "[Wheel Up] Lightning Bolt"
        showIcons  = true,
        showTime   = false,
        ignoreAuto = true,       -- hide the "Auto Attack" cast itself
        showAutoToggle = false,  -- "Auto attack on / off"
        showSwings = false,      -- your melee swings landing on your target
        showTargetHits = false,  -- every hit your target takes (spells too)
        showHealsTaken = false,  -- heals landing on you
        pauseHover = true,
    },
}
ns.RegisterModule(M)

local AUTO = { [6603] = true, [75] = true, [5019] = true }   -- Auto Attack, Auto Shot, Shoot

local bar = CreateFrame("Frame", "UglyUITicker", UIParent)
bar:SetFrameStrata("LOW")
bar:SetClipsChildren(true)
bar:Hide()
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.lineTop = bar:CreateTexture(nil, "BORDER")
bar.lineTop:SetPoint("TOPLEFT")
bar.lineTop:SetPoint("TOPRIGHT")
bar.lineTop:SetHeight(1)
bar.lineBottom = bar:CreateTexture(nil, "BORDER")
bar.lineBottom:SetPoint("BOTTOMLEFT")
bar.lineBottom:SetPoint("BOTTOMRIGHT")
bar.lineBottom:SetHeight(1)

local active, pool = {}, {}
local queue = {}
local font = (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")

local function GetEntry()
    local e = table.remove(pool)
    if not e then
        e = CreateFrame("Frame", nil, bar)
        e.icon = e:CreateTexture(nil, "ARTWORK")
        e.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        e.text = e:CreateFontString(nil, "OVERLAY")
        e.sep = ns.MaskedTex(e, "ARTWORK", "diamond")
    end
    return e
end

local function Release(e)
    e:Hide()
    pool[#pool + 1] = e
end

local function Push(text, icon, r, g, b)
    if not db or not db.ticker.enabled then return end
    queue[#queue + 1] = { text = text, icon = icon, r = r or 1, g = g or 1, b = b or 1 }
end
ns.TickerPush = Push

local function Place(item)
    local T = db.ticker
    local e = GetEntry()
    local h = T.height
    e:SetHeight(h)
    e.text:SetFont(font, T.fontSize, "OUTLINE")
    local text = item.text
    if T.showTime then text = "|cff888888" .. date("%H:%M:%S") .. "|r  " .. text end
    e.text:SetText(text)
    e.text:SetTextColor(item.r, item.g, item.b)
    local x = 0
    if T.showIcons and item.icon then
        e.icon:SetTexture(item.icon)
        e.icon:SetSize(h - 6, h - 6)
        e.icon:ClearAllPoints()
        e.icon:SetPoint("LEFT", 0, 0)
        e.icon:Show()
        x = h - 2
    else
        e.icon:Hide()
    end
    e.text:ClearAllPoints()
    e.text:SetPoint("LEFT", x, 0)
    local w = x + e.text:GetStringWidth() + 18
    local r1, g1, b1 = ns.ColorRGB(T.lineColor)
    e.sep:SetColorTexture(r1, g1, b1, 0.9)
    e.sep:SetSize(6, 6)
    e.sep:ClearAllPoints()
    e.sep:SetPoint("RIGHT", -6, 0)
    e:SetWidth(w)

    local last = active[#active]
    local startX = bar:GetWidth()
    if last and (last.x + last.w) > startX then startX = last.x + last.w end
    e.x, e.w = startX, w
    e:ClearAllPoints()
    e:SetPoint("LEFT", bar, "LEFT", e.x, 0)
    e:Show()
    active[#active + 1] = e
end

bar:SetScript("OnUpdate", function(self, dt)
    if not db then return end
    while #queue > 0 do Place(table.remove(queue, 1)) end
    if #active == 0 then return end
    if db.ticker.pauseHover and self:IsMouseOver() then return end

    local W = self:GetWidth()
    local last = active[#active]
    local backlog = (last.x + last.w) - W
    local speed = db.ticker.speed
    if backlog > W * 0.5 then speed = speed * (1 + backlog / W) end   -- catch up when busy
    local dx = speed * dt
    local i = 1
    while i <= #active do
        local e = active[i]
        e.x = e.x - dx
        if e.x + e.w < 0 then
            Release(e)
            table.remove(active, i)
        else
            e:SetPoint("LEFT", self, "LEFT", e.x, 0)
            i = i + 1
        end
    end
end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local castSource = {}    -- castGUID -> button label
local lastFail = { id = nil, t = 0 }
local lastCastT = 0

local ev = CreateFrame("Frame")
local function SourcePrefix(guid)
    if not db.ticker.showSource then return "" end
    local label = guid and castSource[guid]
    if label then return "|cff9999ff[" .. label .. "]|r " end
    return ""
end

ev:SetScript("OnEvent", function(_, event, ...)
    if not db or not db.ticker.enabled then return end
    local T = db.ticker
    if event == "UNIT_SPELLCAST_SENT" then
        local unit, _, guid = ...
        if unit == "player" and guid and ns.lastPress.label and GetTime() - ns.lastPress.t < 0.4 then
            castSource[guid] = ns.lastPress.label
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, guid, spellID = ...
        if unit ~= "player" or not T.showCasts then return end
        if T.ignoreAuto and AUTO[spellID] then return end
        lastCastT = GetTime()
        local name, icon = ns.SpellInfo(spellID)
        if not name then return end
        Push(SourcePrefix(guid) .. name, icon, 1, 0.92, 0.6)
        if guid then castSource[guid] = nil end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local unit, guid, spellID = ...
        if unit ~= "player" or not T.showFailed then return end
        if T.ignoreAuto and AUTO[spellID] then return end
        local now = GetTime()
        if lastFail.id == spellID and now - lastFail.t < 1 then return end   -- don't spam GCD fails
        lastFail.id, lastFail.t = spellID, now
        local name, icon = ns.SpellInfo(spellID)
        if not name then return end
        local why = (event == "UNIT_SPELLCAST_INTERRUPTED") and "interrupted" or "failed"
        Push(SourcePrefix(guid) .. name .. " |cffff6666(" .. why .. ")|r", icon, 1, 0.45, 0.45)
        if guid then castSource[guid] = nil end
    elseif event == "PLAYER_ENTER_COMBAT" then
        if T.showAutoToggle then Push("Auto attack |cff55ff55on|r", select(2, ns.SpellInfo(6603)), 0.85, 0.85, 0.85) end
    elseif event == "PLAYER_LEAVE_COMBAT" then
        if T.showAutoToggle then Push("Auto attack |cffff5555off|r", select(2, ns.SpellInfo(6603)), 0.7, 0.7, 0.7) end
    elseif event == "UNIT_COMBAT" then
        local unit, action, flag, amount, school = ...
        local now = GetTime()
        if unit == "target" and (T.showSwings or T.showTargetHits) then
            -- a physical hit with no spell cast just before it, while auto attack is on = a swing
            local ok, isSwing = pcall(function()
                return school == 1 and (now - lastCastT) > 0.3 and IsCurrentSpell(6603)
            end)
            isSwing = ok and isSwing
            if not (T.showTargetHits or (T.showSwings and isSwing)) then return end
            local what = isSwing and "Swing" or "Hit on target"
            local text
            local okText = pcall(function()
                if action == "WOUND" then
                    text = what .. " " .. tostring(amount)
                    if flag == "CRITICAL" then text = text .. " |cffffff00crit|r"
                    elseif flag == "GLANCING" then text = text .. " (glancing)" end
                else
                    text = what .. " |cffaaaaaa(" .. tostring(action):lower() .. ")|r"
                end
            end)
            if not okText or not text then text = what end
            Push(text, isSwing and select(2, ns.SpellInfo(6603)) or nil, 1, 0.6, 0.25)
        elseif unit == "player" and action == "HEAL" and T.showHealsTaken then
            local text = "Healed"
            pcall(function() text = "Healed +" .. tostring(amount) end)
            Push(text, nil, 0.4, 1, 0.5)
        end
    end
end)

function ns.TickerTest()
    db = ns.GetDB()
    if not db.ticker.enabled then ns.P("turn the ticker on first (Ticker tab).") return end
    local samples = { 403, 8017, 331, 6603 }   -- Lightning Bolt, Rockbiter Weapon, Healing Wave
    Push("|cff9999ff[Wheel Up]|r Test cast", select(2, ns.SpellInfo(403)), 1, 0.92, 0.6)
    Push("|cff9999ff[Ctrl + Middle Button]|r Test cast", select(2, ns.SpellInfo(8017)), 1, 0.92, 0.6)
    Push("Test spell |cffff6666(failed)|r", select(2, ns.SpellInfo(331)), 1, 0.45, 0.45)
    Push("Swing 18 |cffffff00crit|r", select(2, ns.SpellInfo(6603)), 1, 0.6, 0.25)
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local registered = false
function M.apply()
    db = ns.GetDB()
    local T = db.ticker
    bar:SetShown(T.enabled)
    if not T.enabled then
        if registered then ev:UnregisterAllEvents() registered = false end
        return
    end
    if not registered then
        -- note: no combat log - WoW Forever only allows Blizzard's UI to read it
        for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
                             "UNIT_SPELLCAST_INTERRUPTED", "UNIT_COMBAT", "PLAYER_ENTER_COMBAT",
                             "PLAYER_LEAVE_COMBAT" }) do
            pcall(ev.RegisterEvent, ev, e)
        end
        registered = true
    end
    bar:ClearAllPoints()
    if T.position == "top" then
        bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -T.offset)
        bar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, -T.offset)
    else
        bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, T.offset)
        bar:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, T.offset)
    end
    bar:SetHeight(T.height)
    bar:EnableMouse(T.pauseHover)
    bar.bg:SetColorTexture(0, 0, 0, T.bgAlpha)
    local r, g, b = ns.ColorRGB(T.lineColor)
    bar.lineTop:SetColorTexture(r, g, b, 0.8)
    bar.lineBottom:SetColorTexture(r, g, b, 0.8)
end
