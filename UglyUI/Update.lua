-- UglyUI - Update check.
-- The game can't go online, so UglyUI asks other UglyUI players instead: on login it tells your guild
-- (and your group when you join one) which version you have, and anyone with a newer one answers.
-- When a newer version turns up you get one line in chat and a notice the next time you open /ugly.
-- Remembered between sessions until you've updated. /ugly version shows what you have and what's out.
local ADDON, ns = ...

local PREFIX = "UglyUI"
local URL = "curseforge.com/wow/addons/uglyui"
local SOURCE = "github.com/GRiDDiM/uglyui"
ns.UPDATE_URL, ns.SOURCE_URL = URL, SOURCE

local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local okV, MINE = pcall(getMeta, ADDON, "Version")
if not okV or type(MINE) ~= "string" then MINE = "0" end
ns.VERSION = MINE

local function P(...) print("|cff33ccffUglyUI:|r", ...) end

-- "1.5.3-beta" -> { 1, 5, 3 }, rank (release 3 > beta 2 > alpha 1); nil if it doesn't look like a version
local TAG = { alpha = 1, beta = 2 }
local function Parse(v)
    if type(v) ~= "string" or #v > 24 or not v:match("^%d+%.%d+") then return end
    local nums = {}
    for n in v:match("^[%d%.]+"):gmatch("%d+") do nums[#nums + 1] = tonumber(n) end
    local tag = v:match("%-(%a+)")
    return nums, tag and (TAG[tag:lower()] or 0) or 3
end
-- > 0 when a is newer than b
local function Compare(a, b)
    local na, ra = Parse(a)
    local nb, rb = Parse(b)
    if not na or not nb then return 0 end
    for i = 1, math.max(#na, #nb) do
        local x, y = na[i] or 0, nb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    if ra ~= rb then return ra > rb and 1 or -1 end
    return 0
end
ns.CompareVersions = Compare

local store                       -- UglyUIUpdate (saved): { newest = "1.5.4-beta", dismissed = "1.5.4-beta" }
local toldThisSession = false

local function Newest()
    if store and store.newest and Compare(store.newest, MINE) > 0 then return store.newest end
end
ns.NewestVersion = Newest

---------------------------------------------------------------------------
-- The notice on the settings window
---------------------------------------------------------------------------
local notice
local function BuildNotice()
    local host = _G.UglyUIConfig
    if notice or not host then return end
    notice = CreateFrame("Frame", "UglyUIUpdateNotice", host, BackdropTemplateMixin and "BackdropTemplate" or nil)
    notice:SetSize(440, 92)
    notice:SetPoint("BOTTOM", host, "TOP", 0, 6)
    notice:SetFrameStrata("DIALOG")
    if notice.SetBackdrop then
        notice:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
        notice:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    end
    notice.title = notice:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    notice.title:SetPoint("TOP", 0, -10)
    notice.body = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notice.body:SetPoint("TOP", notice.title, "BOTTOM", 0, -6)
    notice.body:SetWidth(410)
    notice.url = CreateFrame("EditBox", nil, notice, "InputBoxTemplate")
    notice.url:SetSize(250, 20)
    notice.url:SetPoint("BOTTOMLEFT", 22, 10)
    notice.url:SetAutoFocus(false)
    notice.url:SetScript("OnTextChanged", function(self) if self:GetText() ~= URL then self:SetText(URL) end end)
    notice.url:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    notice.url:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function Btn(text, x, fn)
        local b = CreateFrame("Button", nil, notice, "UIPanelButtonTemplate")
        b:SetSize(70, 22)
        b:SetPoint("BOTTOMRIGHT", x, 9)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        return b
    end
    Btn("Got it", -10, function()
        if store then store.dismissed = store.newest end
        notice:Hide()
    end)
    Btn("Later", -84, function() notice:Hide() end)
end

local function ShowNotice()
    local v = Newest()
    if not v or (store and store.dismissed == v) then if notice then notice:Hide() end return end
    BuildNotice()
    if not notice then return end
    local r, g, b = 0.31, 0.91, 1
    if ns.BorderRGB then r, g, b = ns.BorderRGB() end
    if notice.SetBackdropBorderColor then notice:SetBackdropBorderColor(r, g, b, 1) end
    notice.title:SetText(("|cffffd200UglyUI %s is out|r"):format(v))
    notice.body:SetText(("You have %s. Update with the CurseForge app, or download it here (click, Ctrl+C):"):format(MINE))
    notice.url:SetText(URL)
    notice:Show()
end

local hooked = false
local function HookConfig()
    if hooked or not _G.UglyUIConfig then return end
    hooked = true
    _G.UglyUIConfig:HookScript("OnShow", ShowNotice)
    if _G.UglyUIConfig:IsShown() then ShowNotice() end
end
if ns.ToggleConfig then hooksecurefunc(ns, "ToggleConfig", HookConfig) end
if ns.OpenConfigTab then hooksecurefunc(ns, "OpenConfigTab", HookConfig) end

---------------------------------------------------------------------------
-- Finding out
---------------------------------------------------------------------------
local function Tell()
    local v = Newest()
    if not v or toldThisSession then return end
    toldThisSession = true
    P(("|cffffd200version %s is out|r (you have %s) - update with the CurseForge app or at %s"):format(v, MINE, URL))
    if ns.Sfx then pcall(ns.Sfx, "whisper", "warnings") end
    if _G.UglyUIConfig and _G.UglyUIConfig:IsShown() then ShowNotice() end
end

local function Heard(ver)
    if not store or not Parse(ver) then return end
    if Compare(ver, MINE) > 0 and (not store.newest or Compare(ver, store.newest) > 0) then
        store.newest = ver
        Tell()
    end
end

local Send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local function Say(kind, channel, target)
    if not Send then return end
    pcall(Send, PREFIX, kind .. ":" .. MINE, channel, target)
end

local function GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local me
local replied = {}           -- [sender] = time we last answered them
local lastGroup, wasInGroup = 0, false

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
    if event == "PLAYER_LOGIN" then
        UglyUIUpdate = type(UglyUIUpdate) == "table" and UglyUIUpdate or {}
        store = UglyUIUpdate
        -- updated since we last saw a newer one: forget it
        if store.newest and Compare(store.newest, MINE) <= 0 then store.newest, store.dismissed = nil, nil end
        me = UnitName("player")
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end
        C_Timer.After(12, function()
            if IsInGuild and IsInGuild() then Say("V", "GUILD") end
            local ch = GroupChannel()
            if ch then Say("V", ch) lastGroup = GetTime() wasInGroup = true end
            Tell()   -- a newer version heard in an earlier session
        end)
        HookConfig()
        return
    end
    if event == "GROUP_ROSTER_UPDATE" then
        local ch = GroupChannel()
        -- say hello when you join a group (and at most once a minute while people come and go)
        if ch and (not wasInGroup or GetTime() - lastGroup > 60) then
            lastGroup = GetTime()
            C_Timer.After(3, function() local c = GroupChannel() if c then Say("V", c) end end)
        end
        wasInGroup = ch ~= nil
        return
    end
    -- CHAT_MSG_ADDON
    if prefix ~= PREFIX or type(msg) ~= "string" or not store then return end
    local short = sender and (Ambiguate and Ambiguate(sender, "none") or sender:match("^[^-]+"))
    if short == me then return end
    local kind, ver = msg:match("^(%a):(.+)$")
    if not kind or not Parse(ver) then return end
    Heard(ver)
    -- someone announced an older version: tell them ours (once every 10 minutes per person)
    if kind == "V" and Compare(MINE, ver) > 0 and sender then
        local t = replied[sender]
        if not t or GetTime() - t > 600 then
            replied[sender] = GetTime()
            Say("R", "WHISPER", sender)
        end
    end
end)

---------------------------------------------------------------------------
-- /ugly version (and /ugly update)
---------------------------------------------------------------------------
local base = SlashCmdList.UGLYUI
if base then
    SlashCmdList.UGLYUI = function(msg)
        local cmd = ((msg or ""):match("^%s*(%S+)") or ""):lower()
        if cmd == "version" or cmd == "update" or cmd == "ver" then
            local v = Newest()
            if v then
                P(("you have %s - |cffffd200%s is out|r. Update with the CurseForge app or at %s"):format(MINE, v, URL))
                if store then store.dismissed = nil end
                if ns.ToggleConfig and not (_G.UglyUIConfig and _G.UglyUIConfig:IsShown()) then ns.ToggleConfig() else ShowNotice() end
            else
                P(("you have %s - the newest one seen from other UglyUI players in your guild and groups. Downloads: %s  Source: %s"):format(MINE, URL, SOURCE))
            end
            return
        end
        return base(msg)
    end
end
