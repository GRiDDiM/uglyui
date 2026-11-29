-- UglyUI - Friends list
-- Restyles Blizzard's friends window in your theme: dark glass backdrop with a colored edge,
-- clean tabs, names in class colors, a "level / class / zone" line you can read, a colored
-- online dot, and an "online / total" count in the title.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "friends",
    defaults = {
        enabled     = true,
        classColors = true,   -- names in class colors
        infoLine    = true,   -- "Lv 23 Shaman - Westfall"
        tabs        = true,
        bgAlpha     = 0.94,
        scale       = 1,
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local F            -- FriendsFrame
local skin         -- our pieces
local CLASS_BY_NAME = {}
for token, name in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do CLASS_BY_NAME[name] = token end
for token, name in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do CLASS_BY_NAME[name] = token end

local function On() return db and db.friends.enabled end

local function ClassRGB(className)
    local token = className and (CLASS_BY_NAME[className] or className:upper())
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return c.r, c.g, c.b end
end

-- Blizzard decoration we hide while skinned
local DECOR = { "NineSlice", "Bg", "TopTileStreaks", "PortraitContainer", "TitleContainer", "Inset" }
local DECOR_G = { "FriendsFramePortrait", "FriendsFrameBg", "FriendsFrameInset", "FriendsFrameTopLeft",
                  "FriendsFrameTopRight", "FriendsFrameBottomLeft", "FriendsFrameBottomRight",
                  "FriendsFrameTitleBg", "FriendsFrameIcon" }

-- textures only: a frame's own text (the title) and children (the list) stay visible
local function Fade(r, a)
    if type(r) ~= "table" or not r.GetObjectType then return end
    if r:GetObjectType() == "Texture" then r:SetAlpha(a) return end
    if r.NineSlice and r.NineSlice.SetAlpha then r.NineSlice:SetAlpha(a) end
    if r.GetRegions then
        for _, rg in ipairs({ r:GetRegions() }) do if rg:GetObjectType() == "Texture" then rg:SetAlpha(a) end end
    end
end

local function Decor(hide)
    local a = hide and 0 or 1
    for _, k in ipairs(DECOR) do Fade(F[k], a) end
    for _, n in ipairs(DECOR_G) do Fade(_G[n], a) end
    -- old-style frames keep their art as plain textures on the frame itself
    for _, r in ipairs({ F:GetRegions() }) do
        if r:GetObjectType() == "Texture" and not r.ugly and r:GetDrawLayer() ~= "OVERLAY" then
            if hide then
                if r.uglyA == nil then r.uglyA = r:GetAlpha() end
                r:SetAlpha(0)
            elseif r.uglyA then r:SetAlpha(r.uglyA) end
        end
    end
end

local function Tabs()
    local styled = On() and db.friends.tabs
    local r, g, b = ns.BorderRGB()
    local sel = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(F)
    for i = 1, 6 do
        local tab = _G["FriendsFrameTab" .. i]
        if tab then
            if not tab.uglyLine then
                tab.uglyLine = tab:CreateTexture(nil, "OVERLAY")
                tab.uglyLine.ugly = true
                tab.uglyLine:SetPoint("TOPLEFT", 8, -2)
                tab.uglyLine:SetPoint("TOPRIGHT", -8, -2)
                tab.uglyLine:SetHeight(2)
                tab.uglyBg = tab:CreateTexture(nil, "BACKGROUND", nil, -8)
                tab.uglyBg.ugly = true
                tab.uglyBg:SetPoint("TOPLEFT", 4, 0)
                tab.uglyBg:SetPoint("BOTTOMRIGHT", -4, 4)
            end
            for _, rg in ipairs({ tab:GetRegions() }) do
                if rg:GetObjectType() == "Texture" and not rg.ugly then rg:SetAlpha(styled and 0 or 1) end
            end
            local active = sel == i
            tab.uglyLine:SetColorTexture(r, g, b, 1)
            tab.uglyLine:SetShown(styled and active)
            tab.uglyBg:SetColorTexture(0.03, 0.03, 0.05, active and 0.95 or 0.8)
            tab.uglyBg:SetShown(styled)
            local fs = tab.Text or tab:GetFontString()
            if fs and styled then
                fs:SetFont(font, 11, "OUTLINE")
                if active then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.6, 0.6, 0.65) end
            end
        end
    end
end

local function Count()
    if not (skin and skin.count) then return end
    local total = (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumFriends()) or 0
    local online = (C_FriendList and C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends()) or 0
    if BNGetNumFriends then
        local ok, bt, bo = pcall(BNGetNumFriends)
        if ok then total, online = total + (bt or 0), online + (bo or 0) end
    end
    skin.count:SetText(On() and ("|cff55ff55%d|r |cff888888/ %d online|r"):format(online, total) or "")
end

local function Build()
    if skin or not FriendsFrame then return end
    F = FriendsFrame
    skin = {}
    skin.glow = F:CreateTexture(nil, "BACKGROUND", nil, -8)
    skin.glow.ugly = true
    skin.glow:SetTexture(ns.SOFT)
    skin.glow:SetBlendMode("ADD")
    skin.glow:SetPoint("TOPLEFT", -40, 40)
    skin.glow:SetPoint("BOTTOMRIGHT", 40, -40)
    skin.edge = F:CreateTexture(nil, "BACKGROUND", nil, -7)
    skin.edge.ugly = true
    skin.edge:SetAllPoints()
    skin.bg = F:CreateTexture(nil, "BACKGROUND", nil, -6)
    skin.bg.ugly = true
    skin.bg:SetPoint("TOPLEFT", 2, -2)
    skin.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    skin.head = F:CreateTexture(nil, "BACKGROUND", nil, -5)
    skin.head.ugly = true
    skin.head:SetPoint("TOPLEFT", 2, -2)
    skin.head:SetPoint("TOPRIGHT", -2, -2)
    skin.head:SetHeight(24)
    skin.line = F:CreateTexture(nil, "BACKGROUND", nil, -4)
    skin.line.ugly = true
    skin.line:SetPoint("TOPLEFT", skin.head, "BOTTOMLEFT")
    skin.line:SetPoint("TOPRIGHT", skin.head, "BOTTOMRIGHT")
    skin.line:SetHeight(1)
    local holder = CreateFrame("Frame", nil, F)
    holder:SetAllPoints()
    holder:SetFrameLevel(F:GetFrameLevel() + 20)
    skin.count = holder:CreateFontString(nil, "OVERLAY")
    skin.count:SetFont(font, 11, "OUTLINE")
    skin.count:SetPoint("TOPRIGHT", F, "TOPRIGHT", -30, -7)
    F:HookScript("OnShow", function() if On() then M.apply() end end)
    if PanelTemplates_SetTab then hooksecurefunc("PanelTemplates_SetTab", function(frame) if frame == F then Tabs() end end) end
end

---------------------------------------------------------------------------
-- Friend rows
---------------------------------------------------------------------------
local function StyleButton(button)
    if not On() or not button then return end
    local F2 = db.friends
    local name, info = button.name, button.info
    if not name then return end
    local r, g, b = ns.BorderRGB()
    if not button.uglyHl then
        button.uglyHl = button:CreateTexture(nil, "BACKGROUND", nil, -1)
        button.uglyHl:SetAllPoints()
        button.uglyDot = button:CreateTexture(nil, "OVERLAY")
        button.uglyDot:SetTexture(ns.SOFT)
        button.uglyDot:SetSize(12, 12)
        button.uglyDot:SetPoint("RIGHT", name, "LEFT", -1, 0)
    end
    button.uglyHl:SetColorTexture(r, g, b, 0.06)

    local connected, className, level, area, charName
    local btype = button.buttonType
    if btype == (FRIENDS_BUTTON_TYPE_WOW or 2) and C_FriendList and C_FriendList.GetFriendInfoByIndex then
        local fi = C_FriendList.GetFriendInfoByIndex(button.id)
        if fi then connected, className, level, area, charName = fi.connected, fi.className, fi.level, fi.area, fi.name end
    elseif btype == (FRIENDS_BUTTON_TYPE_BNET or 1) and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local ai = C_BattleNet.GetFriendAccountInfo(button.id)
        local ga = ai and ai.gameAccountInfo
        if ga then
            connected = ga.isOnline
            if ga.clientProgram == (BNET_CLIENT_WOW or "WoW") then
                className, level, area, charName = ga.className, ga.characterLevel, ga.areaName, ga.characterName
            end
        end
    else
        button.uglyDot:Hide()
        return
    end
    button.uglyDot:Show()
    if connected then button.uglyDot:SetVertexColor(0.3, 1, 0.4, 0.9) else button.uglyDot:SetVertexColor(0.4, 0.4, 0.45, 0.6) end
    if not connected then return end
    if F2.classColors and className and btype == (FRIENDS_BUTTON_TYPE_WOW or 2) then
        local cr, cg, cb = ClassRGB(className)
        if cr then name:SetTextColor(cr, cg, cb) end
    end
    if F2.infoLine and info and (level or area) then
        local cr, cg, cb = ClassRGB(className)
        local cls = className and (cr and ("|cff%02x%02x%02x%s|r"):format(cr * 255, cg * 255, cb * 255, className) or className) or ""
        local lv = (level and level ~= 0) and ("Lv " .. level .. " ") or ""
        local who = (btype == (FRIENDS_BUTTON_TYPE_BNET or 1) and charName) and (charName .. " - ") or ""
        info:SetText(("|cffaaaaaa%s%s|r%s|cff888888%s|r"):format(who, lv, cls, (area and area ~= "") and ("  -  " .. area) or ""))
    end
end

if FriendsFrame_UpdateFriendButton then
    hooksecurefunc("FriendsFrame_UpdateFriendButton", function(button) pcall(StyleButton, button) end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE",
                     "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
    if not db then return end
    if e == "ADDON_LOADED" or e == "PLAYER_ENTERING_WORLD" then if not skin and FriendsFrame then M.apply() end return end
    Count()
end)

function M.apply()
    db = ns.GetDB()
    Build()
    if not skin then return end
    local on = On()
    local r, g, b = ns.BorderRGB()
    skin.glow:SetVertexColor(r, g, b, 0.18)
    skin.edge:SetColorTexture(r, g, b, 0.9)
    skin.bg:SetColorTexture(0.025, 0.025, 0.04, db.friends.bgAlpha)
    skin.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    skin.line:SetColorTexture(r, g, b, 0.9)
    for _, k in ipairs({ "glow", "edge", "bg", "head", "line" }) do skin[k]:SetShown(on) end
    Decor(on)
    if not InCombatLockdown() then pcall(F.SetScale, F, on and db.friends.scale or 1) end
    Tabs()
    Count()
    if F:IsShown() and FriendsList_Update then pcall(FriendsList_Update, true) end
end
