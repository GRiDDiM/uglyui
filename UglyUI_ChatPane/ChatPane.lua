-- UglyUI - Chat pane
-- Restyles the main chat windows: a themed backdrop, cleaner tabs, a proper input box,
-- short channel names ([1] instead of [1. General - Elwynn Forest], [G] for guild...), optional timestamps,
-- bigger text, no button clutter, shift-scroll to jump to top / bottom, and a copy button for chat text.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "chatpane",
    defaults = {
        enabled     = true,
        bgAlpha     = 0,       -- our backdrop; 0 = see-through (Blizzard's own chat opacity setting still works)
        fontSize    = 14,
        outline     = false,
        shortNames  = true,
        timestamps  = false,
        hideButtons = true,
        tabs        = true,
        editBox     = true,
        editTop     = false,   -- input box above the chat instead of below
        copy        = true,    -- copy button in the corner
        fastScroll  = true,
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local N = NUM_CHAT_WINDOWS or 10
local styled = {}

local function On() return db and db.chatpane.enabled end

---------------------------------------------------------------------------
-- Message rewriting
---------------------------------------------------------------------------
local SHORT = {
    { "|Hchannel:(%w+)|h%[Guild%]|h", "|Hchannel:%1|h[G]|h" },
    { "|Hchannel:(%w+)|h%[Officer%]|h", "|Hchannel:%1|h[O]|h" },
    { "|Hchannel:(%w+)|h%[Party%]|h", "|Hchannel:%1|h[P]|h" },
    { "|Hchannel:(%w+)|h%[Party Leader%]|h", "|Hchannel:%1|h[PL]|h" },
    { "|Hchannel:(%w+)|h%[Raid%]|h", "|Hchannel:%1|h[R]|h" },
    { "|Hchannel:(%w+)|h%[Raid Leader%]|h", "|Hchannel:%1|h[RL]|h" },
    { "|Hchannel:(%w+)|h%[Raid Warning%]|h", "|Hchannel:%1|h[RW]|h" },
    { "|Hchannel:(%w+)|h%[Instance%]|h", "|Hchannel:%1|h[I]|h" },
    { "|Hchannel:(%w+)|h%[Instance Leader%]|h", "|Hchannel:%1|h[IL]|h" },
    { "%[Raid Warning%]", "[RW]" },
}

local function Rewrite(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return msg end
    local C = db.chatpane
    if C.shortNames then
        -- numbered channels: [1. General - Elwynn Forest] -> [1]
        msg = msg:gsub("|Hchannel:([^|]-)|h%[(%d+)%.%s*[^%]]-%]|h", "|Hchannel:%1|h[%2]|h")
        for _, p in ipairs(SHORT) do msg = msg:gsub(p[1], p[2]) end
    end
    if C.timestamps then msg = "|cff7a7a85" .. date("%H:%M") .. "|r " .. msg end
    return msg
end

local function HookAdd(cf)
    if cf.uglyAdd or cf == ChatFrame2 then return end   -- leave the combat log alone
    local orig = cf.AddMessage
    cf.uglyAdd = orig
    cf.AddMessage = function(self, msg, ...)
        if On() then
            local ok, out = pcall(Rewrite, msg)
            if ok then msg = out end
        end
        return orig(self, msg, ...)
    end
end

---------------------------------------------------------------------------
-- Copy window
---------------------------------------------------------------------------
local copyWin
local function ShowCopy(cf)
    if not copyWin then
        copyWin = CreateFrame("Frame", "UglyUIChatCopy", UIParent)
        copyWin:SetSize(560, 360)
        copyWin:SetPoint("CENTER")
        copyWin:SetFrameStrata("DIALOG")
        copyWin:EnableMouse(true)
        copyWin.bg = copyWin:CreateTexture(nil, "BACKGROUND")
        copyWin.bg:SetAllPoints()
        copyWin.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
        copyWin.edge = copyWin:CreateTexture(nil, "BORDER")
        copyWin.edge:SetPoint("TOPLEFT") copyWin.edge:SetPoint("TOPRIGHT") copyWin.edge:SetHeight(2)
        copyWin.title = copyWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        copyWin.title:SetPoint("TOPLEFT", 10, -8)
        copyWin.title:SetText("Copy chat  |cff888888(Ctrl+A, Ctrl+C - Esc closes)|r")
        local close = CreateFrame("Button", nil, copyWin, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local sf = CreateFrame("ScrollFrame", nil, copyWin, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 10, -30)
        sf:SetPoint("BOTTOMRIGHT", -30, 10)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(510)
        eb:SetScript("OnEscapePressed", function() copyWin:Hide() end)
        sf:SetScrollChild(eb)
        copyWin.eb, copyWin.sf = eb, sf
        tinsert(UISpecialFrames, "UglyUIChatCopy")
    end
    local lines = {}
    local n = cf.GetNumMessages and cf:GetNumMessages() or 0
    for i = math.max(1, n - 300), n do
        local text = cf:GetMessageInfo(i)
        if type(text) == "string" and not ns.IsSecret(text) then
            text = text:gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            lines[#lines + 1] = text
        end
    end
    local r, g, b = ns.BorderRGB()
    copyWin.edge:SetColorTexture(r, g, b, 1)
    copyWin.eb:SetText(table.concat(lines, "\n"))
    copyWin:Show()
    C_Timer.After(0, function() copyWin.sf:SetVerticalScroll(copyWin.sf:GetVerticalScrollRange()) copyWin.eb:SetFocus() end)
end

---------------------------------------------------------------------------
-- Styling one chat window
---------------------------------------------------------------------------
local function TabRegions(tab, alpha)
    for _, r in ipairs({ tab:GetRegions() }) do
        if r:GetObjectType() == "Texture" and r ~= tab.uglyLine then r:SetAlpha(alpha) end
    end
end

local function Style(i)
    local cf = _G["ChatFrame" .. i]
    if not cf then return end
    local name = cf:GetName()
    local C = db.chatpane
    local on = C.enabled
    local s = styled[i]
    if not s then
        s = {}
        styled[i] = s
        s.bg = cf:CreateTexture(nil, "BACKGROUND", nil, -8)
        s.bg:SetPoint("TOPLEFT", -6, 6)
        s.bg:SetPoint("BOTTOMRIGHT", 8, -8)
        s.line = cf:CreateTexture(nil, "BACKGROUND", nil, -7)
        s.line:SetPoint("TOPLEFT", s.bg, "TOPLEFT")
        s.line:SetPoint("TOPRIGHT", s.bg, "TOPRIGHT")
        s.line:SetHeight(2)
        HookAdd(cf)
        cf:HookScript("OnMouseWheel", function(self, delta)
            if not (On() and db.chatpane.fastScroll) then return end
            if IsShiftKeyDown() then
                if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
            end
        end)
        -- copy button
        s.copy = CreateFrame("Button", nil, cf)
        s.copy:SetSize(20, 20)
        s.copy:SetPoint("TOPRIGHT", cf, "TOPRIGHT", 4, 2)
        s.copy:SetFrameLevel(cf:GetFrameLevel() + 10)
        s.copy.t = s.copy:CreateTexture(nil, "ARTWORK")
        s.copy.t:SetAllPoints()
        s.copy.t:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
        s.copy:SetAlpha(0)
        s.copy:SetScript("OnClick", function() ShowCopy(cf) end)
        s.copy:SetScript("OnEnter", function(self)
            self:SetAlpha(1)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT") GameTooltip:AddLine("Copy chat text") GameTooltip:Show()
        end)
        s.copy:SetScript("OnLeave", function(self) self:SetAlpha(0) GameTooltip:Hide() end)
        cf:HookScript("OnEnter", function() if On() and db.chatpane.copy then s.copy:SetAlpha(0.6) end end)
        cf:HookScript("OnLeave", function() if not s.copy:IsMouseOver() then s.copy:SetAlpha(0) end end)
        -- tab underline
        local tab = _G[name .. "Tab"]
        if tab then
            tab.uglyLine = tab:CreateTexture(nil, "OVERLAY")
            tab.uglyLine:SetPoint("BOTTOMLEFT", 6, 2)
            tab.uglyLine:SetPoint("BOTTOMRIGHT", -6, 2)
            tab.uglyLine:SetHeight(2)
        end
    end
    local r, g, b = ns.BorderRGB()
    local ours = on and (C.bgAlpha or 0) > 0
    s.bg:SetColorTexture(0.02, 0.02, 0.04, C.bgAlpha or 0)
    s.line:SetColorTexture(r, g, b, 0.85)
    s.bg:SetShown(ours)
    s.line:SetShown(ours)
    s.copy:SetShown(on and C.copy)

    -- Blizzard's own backdrop: only hidden while ours is showing, so the game's chat opacity setting works otherwise
    for _, t in ipairs(CHAT_FRAME_TEXTURES or {}) do
        local tex = _G[name .. t]
        if tex then tex:SetAlpha(ours and 0 or 1) end
    end

    -- text
    local f, size, flags = cf:GetFont()
    if on then
        if not s.origFont then s.origFont = { f, size, flags } end
        cf:SetFont(f or font, C.fontSize, C.outline and "OUTLINE" or "")
        -- with no backdrop the text needs to stand on its own: a heavier drop shadow (and a soft one with outline)
        cf:SetShadowOffset(2, -2)
        cf:SetShadowColor(0, 0, 0, C.outline and 0.6 or 1)
    elseif s.origFont then
        cf:SetFont(s.origFont[1], s.origFont[2], s.origFont[3])
    end

    -- buttons
    local bf = cf.buttonFrame or _G[name .. "ButtonFrame"]
    if bf then
        if on and C.hideButtons then bf:SetAlpha(0) bf:EnableMouse(false) else bf:SetAlpha(1) bf:EnableMouse(true) end
    end

    -- tab
    local tab = _G[name .. "Tab"]
    if tab then
        local styleTab = on and C.tabs
        TabRegions(tab, styleTab and 0 or 1)
        local fs = tab.Text or tab:GetFontString()
        if fs then
            if styleTab then fs:SetFont(font, 12, "OUTLINE") end
        end
        local selected = (SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME) == cf
        tab.uglyLine:SetColorTexture(r, g, b, 1)
        tab.uglyLine:SetShown(styleTab and selected)
        if fs and styleTab then
            if selected then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.6, 0.6, 0.65) end
        end
    end

    -- input box
    local eb = _G[name .. "EditBox"]
    if eb then
        if not s.eb then
            s.eb = CreateFrame("Frame", nil, eb)
            s.eb:SetPoint("TOPLEFT", 2, -2)
            s.eb:SetPoint("BOTTOMRIGHT", -2, 2)
            s.eb:SetFrameLevel(math.max(0, eb:GetFrameLevel() - 1))
            s.eb.edge = s.eb:CreateTexture(nil, "BACKGROUND", nil, -2)
            s.eb.edge:SetAllPoints()
            s.eb.bg = s.eb:CreateTexture(nil, "BACKGROUND", nil, -1)
            s.eb.bg:SetPoint("TOPLEFT", 2, -2)
            s.eb.bg:SetPoint("BOTTOMRIGHT", -2, 2)
            s.eb.bg:SetColorTexture(0.04, 0.04, 0.07, 0.95)
            s.ebRegions = {}
            for _, rg in ipairs({ eb:GetRegions() }) do
                if rg:GetObjectType() == "Texture" then s.ebRegions[#s.ebRegions + 1] = rg end
            end
            for _, k in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
                local tx = _G[eb:GetName() .. k] or eb[k]
                if tx then s.ebRegions[#s.ebRegions + 1] = tx end
            end
        end
        local styleEb = on and C.editBox
        for _, rg in ipairs(s.ebRegions) do rg:SetAlpha(styleEb and 0 or 1) end
        s.eb.edge:SetColorTexture(r, g, b, 0.9)
        s.eb:SetShown(styleEb)
        if styleEb and not InCombatLockdown() then
            eb:ClearAllPoints()
            if C.editTop then
                eb:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -6, 26)
                eb:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 8, 26)
            else
                eb:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -6, -10)
                eb:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 8, -10)
            end
        end
    end
end

local CLUTTER = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
                  "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "FriendsMicroButton" }

local function StyleAll()
    if not db then return end
    for i = 1, N do pcall(Style, i) end
    local hide = On() and db.chatpane.hideButtons
    for _, n in ipairs(CLUTTER) do
        local b = _G[n]
        if b then b:SetAlpha(hide and 0 or 1) if b.EnableMouse then b:EnableMouse(not hide) end end
    end
end

-- keep tabs / new windows styled
if FCF_Tab_OnClick then hooksecurefunc("FCF_Tab_OnClick", function() C_Timer.After(0, StyleAll) end) end
if FCF_OpenNewWindow then hooksecurefunc("FCF_OpenNewWindow", function() C_Timer.After(0.1, StyleAll) end) end
if FCF_DockUpdate then hooksecurefunc("FCF_DockUpdate", function() C_Timer.After(0, StyleAll) end) end
-- Blizzard puts its backdrop back when you hover a window
if FCF_FadeInChatFrame then
    hooksecurefunc("FCF_FadeInChatFrame", function(cf)
        if On() and (db.chatpane.bgAlpha or 0) > 0 then   -- only while our own backdrop replaces theirs
            local name = cf:GetName()
            for _, t in ipairs(CHAT_FRAME_TEXTURES or {}) do local tex = _G[name .. t] if tex then tex:SetAlpha(0) end end
        end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("UPDATE_CHAT_WINDOWS")
ev:SetScript("OnEvent", function() C_Timer.After(0.5, StyleAll) end)

function M.apply()
    db = ns.GetDB()
    -- see-through chat is the new default: move people off the old 0.45 default once
    local C = db.chatpane
    if not C.clearBg then
        if C.bgAlpha == 0.45 then C.bgAlpha = 0 end
        C.clearBg = true
    end
    StyleAll()
end
