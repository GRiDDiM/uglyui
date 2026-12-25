-- UglyUI - Discord
-- /ugly discord shows the support server's invite link (to copy, addons can't open a browser) and today's
-- player code. Typing /verify with that code on the server shows you have UglyUI, which lets you post in
-- the pet battle and Uggo training channels. The code only depends on the date: it holds nothing about you.

local ADDON, ns = ...

local URL = "https://discord.gg/WZ5FwX98DS"
ns.DISCORD_URL = URL

-- same math as the bot; changes once a day (UTC)
function ns.DiscordCode(day)
    day = day or math.floor(((GetServerTime and GetServerTime()) or time()) / 86400)
    local h = 5381
    for c in ("uglyui:" .. day):gmatch(".") do h = (h * 33 + c:byte()) % 4294967296 end
    h = (h * 69069 + 12345) % 4294967296
    local abc, out = "ABCDEFGHJKMNPQRSTUVWXYZ23456789", ""
    for _ = 1, 6 do
        local i = h % 31
        out = out .. abc:sub(i + 1, i + 1)
        h = math.floor(h / 31)
    end
    return "UGLY-" .. out
end

local win
local function CopyBox(parent, y, label)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 18, y)
    fs:SetText(label)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(324, 22)
    e:SetPoint("TOPLEFT", 24, y - 18)
    e:SetAutoFocus(false)
    e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(self.value or "") self:HighlightText() end end)
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    e:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    e:SetScript("OnEscapePressed", function() parent:Hide() end)
    function e:Put(v) self.value = v self:SetText(v) self:SetCursorPosition(0) end
    return e
end

local function Build()
    win = CreateFrame("Frame", "UglyUIDiscord", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(368, 196)
    win:SetPoint("CENTER", 0, 80)
    win:SetFrameStrata("FULLSCREEN_DIALOG")   -- above /ugly and everything else
    win:SetToplevel(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
        win:SetBackdropColor(0.04, 0.04, 0.07, 0.97)
    end
    local t = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOP", 0, -12)
    t:SetText("UglyUI on Discord")
    CreateFrame("Button", nil, win, "UIPanelCloseButton"):SetPoint("TOPRIGHT", 2, 2)
    win.link = CopyBox(win, -40, "Invite link (click it, then Ctrl+C)")
    win.code = CopyBox(win, -88, "Your code for /verify on the server")
    local n = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    n:SetPoint("BOTTOMLEFT", 18, 12)
    n:SetPoint("BOTTOMRIGHT", -18, 12)
    n:SetJustifyH("LEFT")
    n:SetText("Help, bug reports, ideas, pet battles, and Uggo to talk to. The code changes every day and says nothing about you.")
    tinsert(UISpecialFrames, "UglyUIDiscord")
end

function ns.ShowDiscord()
    if not win then Build() end
    local r, g, b = 0.31, 0.91, 1
    if ns.BorderRGB then r, g, b = ns.BorderRGB() end
    if win.SetBackdropBorderColor then win:SetBackdropBorderColor(r, g, b, 1) end
    win.link:Put(URL)
    win.code:Put(ns.DiscordCode())
    win:Show()
    win:Raise()
end

local base = SlashCmdList.UGLYUI
if base then
    SlashCmdList.UGLYUI = function(msg)
        local cmd = ((msg or ""):match("^%s*(%S+)") or ""):lower()
        if cmd == "discord" then ns.ShowDiscord() return end
        return base(msg)
    end
end
