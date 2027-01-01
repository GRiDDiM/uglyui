-- UglyUI - Chat pane
-- Restyles the main chat windows: a themed backdrop, cleaner tabs, a proper input box,
-- short channel names ([1] instead of [1. General - Elwynn Forest], [G] for guild...), optional timestamps,
-- bigger text, no button clutter, shift-scroll to jump to top / bottom, and a copy button for chat text.
-- Plus a "Quick access" tab after the chat tabs that swaps the chat for a grid of UglyUI shortcuts.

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
        quickTab    = true,    -- "Quick access" tab after the chat tabs: UglyUI shortcuts in place of the chat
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


---------------------------------------------------------------------------
-- Quick access: a tab at the end of the chat tabs. Click it and the chat area turns into a grid of
-- UglyUI shortcuts (settings, gear check, talents, loser list...). Click it again, a chat tab or Esc to go back.
---------------------------------------------------------------------------
local QA_ITEMS
local function Slash(key, arg, module)
    local f = SlashCmdList and SlashCmdList[key]
    if f then pcall(f, arg or "") return end
    ns.P((module or "That module") .. " is turned off - switch it on in /ugly > Modules.")
end
local function Page(name) if ns.OpenConfigTab then ns.OpenConfigTab(name) else Slash("UGLYUI", "") end end
QA_ITEMS = {
    { "Settings", "Trade_Engineering", function() Slash("UGLYUI", "") end, "/ugly" },
    { "Modules", "INV_Gizmo_01", function() Page("Modules") end, "Switch UglyUI's parts on and off" },
    { "Themes", "INV_Misc_Gem_Variety_01", function() Page("Themes") end, "Pick UglyUI's look and colors" },
    { "Shopping list", "INV_Misc_Note_01", function() if ns.ShopToggle then ns.ShopToggle() end end, "/ushop" },
    { "Gear check", "INV_Chest_Chain_05", function() Slash("UGLYUICHECK", "", "Gear & upgrades") end, "/ucheck" },
    { "Talents", "Ability_Marksmanship", function()
        if ns.ToggleTalents then ns.ToggleTalents(true) elseif ToggleTalentFrame then ToggleTalentFrame() end end, "N" },
    { "Quest log", "INV_Misc_Book_08", function() if ToggleQuestLog then ToggleQuestLog() end end, "L" },
    { "Skip list", "Spell_Holy_Silence", function()
        if ToggleQuestLog then ToggleQuestLog() end
        C_Timer.After(0.3, function() if ns.QuestSkipPanelToggle then ns.QuestSkipPanelToggle() end end) end, "Quests worth skipping" },
    { "Group radar", "INV_Misc_GroupNeedMore", function() Slash("UGLYUIRADAR", "", "Quest tracker") end, "/ugr" },
    { "Missions", "Ability_Hunter_MarkedForDeath", function() Slash("UGLYUIMISSION", "", "Missions") end, "/umission" },
    { "Ugly Board", "Spell_Shadow_Twilight", function() Slash("UGLYUIBOARD", "") end, "/uboard: summons, food, services, pet battles" },
    { "Attunements", "INV_Misc_Book_09", function() Slash("UGLYUIGOALS", "", "Attunements") end, "/uattune" },
    { "Gold farming", "INV_Misc_Coin_01", function() Slash("UGLYUIGOLD", "", "Gold farming") end, "/ugold" },
    { "XP & focus", "Spell_Holy_BlessingOfStrength", function() Slash("UGLYUIXP", "", "XP & focus") end, "/uxp" },
    { "What to press", "INV_Misc_Book_07", function() Slash("UGLYUIROTATION", "", "Rotation helper") end, "/urot" },
    { "Crafting helper", "Trade_LeatherWorking", function() Slash("UGLYUICRAFT", "", "Crafting") end, "/ucraft" },
    { "Bags", "INV_Misc_Bag_08", function() if ns.ShowBags then ns.ShowBags() elseif ToggleAllBags then ToggleAllBags() end end, "B" },
    { "World map", "INV_Misc_Map02", function() if ToggleWorldMap then ToggleWorldMap() end end, "M" },
    { "Map overlay", "INV_Misc_Map_01", function()
        if ns.ToggleMapOverlay then ns.ToggleMapOverlay() else Slash("UGLYUIMAPOVERLAY", "", "Minimap style") end end, "See-through map over the screen" },
    { "Damage meter", "Ability_DualWield", function() Slash("UGLYUIMETER", "", "Damage meter") end, "/umeter" },
    { "Super Cool", "INV_ValentinesCandy", function()
        if ns.CoolListToggle then ns.CoolListToggle() else Slash("UGLYUICOOL", "list", "Super Cool") end end, "/cool: people worth remembering" },
    { "Total Losers", "Spell_Shadow_CurseOfSargeras", function()
        if ns.LoserListToggle then ns.LoserListToggle() else Slash("UGLYUILOSER", "list", "Total Losers") end end, "/loser list" },
    { "Uggo", "INV_Gizmo_02", function()
        if ns.UggoShow then ns.UggoShow()
        elseif ns.UggoInstalled and not ns.UggoInstalled() then ns.P("Uggo is his own addon now: get |cffffd200Ugly Uggo AI|r on CurseForge.")
        else Slash("UGLYUIUGGO", "", "Uggo") end end, "/uggo" },
    { "Macros", "INV_Misc_Book_11", function() Page("Macros") end, "/ugly > Macros" },
    { "Games", "Spell_Fire_Volcano", function() Slash("UGLYUIGAMES", "", "Games") end, "/ugames" },
}

local QA, qaTab
local function QAShown() return QA and QA:IsShown() end

local function QATabLook()
    if not qaTab then return end
    local r, g, b = ns.BorderRGB()
    local on = QAShown()
    qaTab.line:SetColorTexture(r, g, b, 1)
    qaTab.line:SetShown(on)
    qaTab.text:SetTextColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.65)
end

local function QALayout()
    local w = math.max(200, (QA:GetWidth() or 400) - 26)
    local cols = math.max(1, math.floor(w / 150))
    local bw = math.floor((w - (cols - 1) * 4) / cols)
    for i, b in ipairs(QA.btns) do
        local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
        b:ClearAllPoints()
        b:SetSize(bw, 26)
        b:SetPoint("TOPLEFT", QA.body, "TOPLEFT", c * (bw + 4), -r * 30)
    end
    QA.body:SetSize(w, math.ceil(#QA.btns / cols) * 30)
end

local function BuildQA()
    QA = CreateFrame("Frame", "UglyUIQuickAccess", UIParent)
    QA:EnableMouse(true)
    QA:Hide()
    tinsert(UISpecialFrames, "UglyUIQuickAccess")
    QA.bg = QA:CreateTexture(nil, "BACKGROUND")
    QA.bg:SetAllPoints()
    QA.line = QA:CreateTexture(nil, "BORDER")
    QA.line:SetPoint("TOPLEFT") QA.line:SetPoint("TOPRIGHT") QA.line:SetHeight(2)
    QA.scroll = CreateFrame("ScrollFrame", nil, QA, "UIPanelScrollFrameTemplate")
    QA.scroll:SetPoint("TOPLEFT", 6, -8)
    QA.scroll:SetPoint("BOTTOMRIGHT", -24, 6)
    QA.body = CreateFrame("Frame", nil, QA.scroll)
    QA.body:SetSize(300, 10)
    QA.scroll:SetScrollChild(QA.body)
    QA.btns = {}
    for i, it in ipairs(QA_ITEMS) do
        local b = CreateFrame("Button", nil, QA.body)
        b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(20, 20) b.icon:SetPoint("LEFT", 4, 0)
        b.icon:SetTexture("Interface\\Icons\\" .. it[2])
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0) b.text:SetPoint("RIGHT", -4, 0)
        b.text:SetJustifyH("LEFT") b.text:SetWordWrap(false)
        b.text:SetText(it[1])
        local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnClick", function()
            QA:Hide()
            QATabLook()
            ns.Try("Chat pane", it[3])
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(it[1])
            GameTooltip:AddLine(it[4], 0.7, 0.7, 0.75)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        QA.btns[i] = b
    end
    QA:SetScript("OnHide", function()
        -- give the chat its text back
        for cf, alpha in pairs(QA.faded or {}) do cf:SetAlpha(alpha) end
        QA.faded = nil
        QATabLook()
    end)
    QA:SetScript("OnSizeChanged", function() QALayout() end)
end

local function ShowQA()
    if not QA then BuildQA() end
    local cf = DEFAULT_CHAT_FRAME or ChatFrame1
    local base = ChatFrame1 or cf
    QA:ClearAllPoints()
    QA:SetPoint("TOPLEFT", base, "TOPLEFT", -6, 6)
    QA:SetPoint("BOTTOMRIGHT", base, "BOTTOMRIGHT", 8, -8)
    -- one strata above the chat so its text can't draw over the buttons
    local st = base:GetFrameStrata()
    QA:SetFrameStrata((st == "BACKGROUND" or st == "LOW") and "MEDIUM" or (st == "MEDIUM" and "HIGH") or st)
    QA:SetFrameLevel(base:GetFrameLevel() + 40)
    -- and fade out the text of every chat window under it while the menu is open
    QA.faded = QA.faded or {}
    for i = 1, N do
        local f = _G["ChatFrame" .. i]
        if f and f:IsShown() and not QA.faded[f] then
            QA.faded[f] = f:GetAlpha()
            f:SetAlpha(0)
        end
    end
    local r, g, b = ns.BorderRGB()
    QA.bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
    QA.line:SetColorTexture(r, g, b, 0.9)
    for _, btn in ipairs(QA.btns) do btn.bg:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 0.95) end
    QA:Show()
    QALayout()
    QATabLook()
end

-- the tab: after the last chat tab (and after the Whispers button if that sits in the tab row)
local function PlaceQATab()
    if not qaTab then return end
    local last, lastX
    for i = 1, N do
        local tab, cf = _G["ChatFrame" .. i .. "Tab"], _G["ChatFrame" .. i]
        if tab and tab:IsShown() and cf and (cf.isDocked or i == 1) then
            local x = tab:GetRight()
            if x and (not lastX or x > lastX) then last, lastX = tab, x end
        end
    end
    if not last then qaTab:Hide() return end
    local anchor = last
    local parent = last:GetParent()
    if parent then
        for _, c in ipairs({ parent:GetChildren() }) do
            if c ~= qaTab and c:IsShown() and c.GetPoint then
                local ok, _, rel = pcall(c.GetPoint, c, 1)
                if ok and rel == last then anchor = c end
            end
        end
    end
    qaTab:SetParent(parent or UIParent)
    qaTab:SetFrameStrata(last:GetFrameStrata())
    qaTab:SetFrameLevel(last:GetFrameLevel() + 2)
    qaTab:SetHeight(math.max(18, math.floor((last:GetHeight() or 22) - 4)))
    qaTab:ClearAllPoints()
    qaTab:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
    qaTab:SetShown(On() and db.chatpane.quickTab ~= false)
    QATabLook()
end

local function MakeQATab()
    if qaTab then return end
    qaTab = CreateFrame("Button", "UglyUIQuickAccessTab", UIParent)
    qaTab.text = qaTab:CreateFontString(nil, "OVERLAY")
    qaTab.text:SetFont(font, 12, "OUTLINE")
    qaTab.text:SetPoint("CENTER", 0, 1)
    qaTab.text:SetText("Quick access")
    qaTab:SetWidth(math.ceil(qaTab.text:GetStringWidth()) + 16)
    qaTab.line = qaTab:CreateTexture(nil, "OVERLAY")
    qaTab.line:SetPoint("BOTTOMLEFT", 6, 0) qaTab.line:SetPoint("BOTTOMRIGHT", -6, 0) qaTab.line:SetHeight(2)
    local hl = qaTab:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.08)
    qaTab:SetScript("OnClick", function() if QAShown() then QA:Hide() else ShowQA() end end)
    qaTab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Quick access")
        GameTooltip:AddLine("UglyUI shortcuts in place of the chat. Click again, click a chat tab or press Esc to get the chat back.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    qaTab:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

ns.QuickAccessToggle = function() if QAShown() then QA:Hide() else ShowQA() end end
-- clicking a real chat tab brings the chat back
if FCF_Tab_OnClick then hooksecurefunc("FCF_Tab_OnClick", function() if QAShown() then QA:Hide() end end) end
for _, fn in ipairs({ "FCF_DockUpdate", "FCFDock_UpdateTabs", "FCF_Close", "FCF_OpenNewWindow" }) do
    -- after the Whispers button has found its spot
    if _G[fn] then hooksecurefunc(fn, function() C_Timer.After(0.1, function() ns.Try("Chat pane", PlaceQATab) end) end) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("UPDATE_CHAT_WINDOWS")
ev:SetScript("OnEvent", function()
    C_Timer.After(0.5, StyleAll)
    C_Timer.After(0.8, function() MakeQATab() ns.Try("Chat pane", PlaceQATab) end)
end)

function M.apply()
    db = ns.GetDB()
    -- see-through chat is the new default: move people off the old 0.45 default once
    local C = db.chatpane
    if not C.clearBg then
        if C.bgAlpha == 0.45 then C.bgAlpha = 0 end
        C.clearBg = true
    end
    StyleAll()
    MakeQATab()
    PlaceQATab()
    if QA and not (On() and C.quickTab ~= false) then QA:Hide() end
end
