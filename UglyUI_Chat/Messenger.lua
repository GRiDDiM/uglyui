-- UglyUI - Whisper windows
-- Every whisper conversation gets its own instant-messenger style window with quick buttons
-- (invite, add friend, who, ignore, clear), a dock for minimized chats, a new-message sound,
-- and per-character history.
--   * profile picture: their race portrait (or class icon), worked out from the whisper itself;
--     their real portrait when they're your target or in your group
--   * a big obvious message box with a Send button and a smiley menu. Smileys are UglyUI's own
--     pictures: people with UglyUI see the picture, everyone else sees the text (":)").

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "chat",
    defaults = {
        enabled      = true,
        hideFromChat = true,
        sound        = true,
        showTime     = true,
        history      = true,
        maxHistory   = 80,
        fontSize     = 13,
        width        = 360,
        height       = 260,
        point        = { "CENTER", "CENTER", -320, 120 },
        dockPoint    = { "BOTTOMLEFT", "BOTTOMLEFT", 20, 230 },
        whispersInTabs = true,   -- the "Whispers" button sits in the chat tab row instead of on the dock
    },
}
ns.RegisterModule(M)

local windows, order = {}, {}
local NewWindow   -- defined further down; the recent list needs it
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Log()
    UglyUIChat = UglyUIChat or {}
    return UglyUIChat
end

local function Short(name) return name and (name:match("^([^%-]+)") or name) or "?" end

-- what we know about who's on the other end: race, sex, class (from the whisper's player GUID)
local function WhoInfo(key)
    local L = Log()
    L.__who = L.__who or {}
    return L.__who[key]
end
local function LearnWho(key, guid)
    if not (guid and guid ~= "" and GetPlayerInfoByGUID) then return end
    local ok, lclass, class, lrace, race, sex = pcall(GetPlayerInfoByGUID, guid)
    if not ok or not (class or race) then return end
    local L = Log()
    L.__who = L.__who or {}
    L.__who[key] = { class = class, lclass = lclass, race = race, lrace = lrace, sex = sex }
end

local function UnitFor(name)
    local short = Short(name)
    for _, u in ipairs({ "target", "focus", "party1", "party2", "party3", "party4" }) do
        if UnitExists(u) and UnitIsPlayer(u) and UnitName(u) == short then return u end
    end
end

local RACE_ATLAS = { Scourge = "undead", NightElf = "nightelf", BloodElf = "bloodelf", HighmountainTauren = "highmountain",
                     LightforgedDraenei = "lightforged", VoidElf = "voidelf" }
local function SetPortrait(tex, key)
    tex:SetTexCoord(0, 1, 0, 1)
    local unit = UnitFor(key)
    if unit and SetPortraitTexture then
        SetPortraitTexture(tex, unit)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return
    end
    local who = WhoInfo(key)
    if who and who.race and tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo then
        local r = (RACE_ATLAS[who.race] or who.race):lower()
        local g = (who.sex == 3) and "female" or "male"
        for _, atlas in ipairs({ "raceicon128-" .. r .. "-" .. g, "raceicon-" .. r .. "-" .. g }) do
            if C_Texture.GetAtlasInfo(atlas) then tex:SetAtlas(atlas) return end
        end
    end
    local tc = who and who.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[who.class]
    if tc then
        tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        return
    end
    if key:find("^BN:") then
        tex:SetTexture("Interface\\FriendsFrame\\Battlenet-Portrait")
    else
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

-- Smileys: our own pictures, sent as plain text codes
local EMOJI_DIR = (ns.MEDIA or "Interface\\AddOns\\UglyUI\\media\\") .. "emoji\\"
local EMOJI = {
    { ":)", "smile", { ":-)" } }, { ":D", "grin", { ":-D" } }, { ";)", "wink", { ";-)" } }, { ":(", "sad", { ":-(" } },
    { ":P", "tongue", { ":p", ":-P" } }, { ":O", "wow", { ":o" } }, { "xD", "laugh", { "XD" } }, { ":'(", "cry" },
    { "B)", "cool" }, { ">:(", "angry" }, { "<3", "heart" }, { "(y)", "thumbs" }, { "(fire)", "fire" },
}
local RAID = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
local CODE = {}
for _, e in ipairs(EMOJI) do
    CODE[e[1]] = e[2]
    for _, a in ipairs(e[3] or {}) do CODE[a] = e[2] end
end
ns.ChatEmojiCodes = CODE   -- the 1337 text tool leaves these alone
local function Pic(name, size) return ("|T%s%s:%d:%d|t"):format(EMOJI_DIR, name, size or 0, size or 0) end
local function RaidPic(i) return ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"):format(i) end

-- turn codes in a message into pictures (never inside item/spell links)
local function Emojify(text)
    if not text or text == "" then return text end
    local links = {}
    text = text:gsub("|H.-|h.-|h", function(l) links[#links + 1] = l return "\001" .. #links .. "\002" end)
    text = text:gsub("{(%a+%d?)}", function(w)
        w = w:lower()
        for i, n in ipairs(RAID) do if w == n or w == "rt" .. i then return RaidPic(i) end end
    end)
    text = text:gsub("%S+", function(tok)
        local pic = CODE[tok]
        if pic then return Pic(pic) end
        -- a smiley stuck to punctuation, like ":)!" or "<3<3"
        local core, tail = tok:match("^(.-)([!%.%?,]+)$")
        if core and CODE[core] then return Pic(CODE[core]) .. tail end
    end)
    return (text:gsub("\001(%d+)\002", function(i) return links[tonumber(i)] end))
end
ns.ChatEmojify = Emojify

local function ClassColor(name)
    local _, class
    local who = WhoInfo(name)
    if who then class = who.class end
    for i = 1, 4 do
        if UnitExists("party" .. i) and UnitName("party" .. i) == Short(name) then _, class = UnitClass("party" .. i) end
    end
    if UnitExists("target") and UnitName("target") == Short(name) then _, class = UnitClass("target") end
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 0.55, 1
end

---------------------------------------------------------------------------
-- Dock (minimized conversations)
---------------------------------------------------------------------------
local dock = CreateFrame("Frame", "UglyUIChatDock", UIParent)
dock:SetSize(140, 20)
dock:SetMovable(true)
dock:SetClampedToScreen(true)
dock.tabs = {}
ns.CreateMover(dock, "Whisper dock", function(p) db.chat.dockPoint = p end)
-- always-there button: your recent conversations, even ones you closed
do
    local b = CreateFrame("Button", nil, dock)
    b:SetSize(140, 22)
    b:SetPoint("BOTTOMLEFT")
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.2, 0.2, 0.3, 0.95)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 5, 0)
    b.icon:SetTexture("Interface\\ChatFrame\\UI-ChatWhisperIcon")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
    b.text:SetText("Whispers")
    local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.12)
    b:SetScript("OnClick", function(self) ns.ShowRecentWhispers(self) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Recent whispers", 1, 1, 1)
        GameTooltip:AddLine("Everyone you've talked to lately, even closed chats. Click one to pick it back up. Also /uw.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    dock.recentBtn = b
end

local function LayoutDock()
    local n = 0
    for _, key in ipairs(order) do
        local w = windows[key]
        if w and w.minimized then
            n = n + 1
            local t = dock.tabs[n]
            if not t then
                t = CreateFrame("Button", nil, dock)
                t:SetSize(140, 22)
                t.bg = t:CreateTexture(nil, "BACKGROUND")
                t.bg:SetAllPoints()
                t.edge = t:CreateTexture(nil, "BORDER")
                t.edge:SetPoint("BOTTOMLEFT")
                t.edge:SetPoint("BOTTOMRIGHT")
                t.edge:SetHeight(2)
                t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                t.text:SetPoint("LEFT", 8, 0)
                t.text:SetPoint("RIGHT", -6, 0)
                t.text:SetJustifyH("LEFT")
                local hl = t:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(1, 1, 1, 0.1)
                dock.tabs[n] = t
            end
            local r, g, b = ns.BorderRGB()
            t.bg:SetColorTexture(0.04, 0.04, 0.07, 0.9)
            t.edge:SetColorTexture(r, g, b, 0.9)
            t.text:SetText((w.unread and "|cffffd200* |r" or "") .. w.title)
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", 0, (dock.recentBtn and dock.recentBtn.inTabs and (n - 1) or n) * 24)
            t:SetScript("OnClick", function() w:Restore() end)
            t:Show()
        end
    end
    for i = n + 1, #dock.tabs do dock.tabs[i]:Hide() end
    if dock.recentBtn then
        local r, g, b = ns.BorderRGB()
        local inTabs = dock.recentBtn.inTabs
        dock.recentBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, inTabs and 0 or 0.95)
    end
end

-- Put the Whispers button at the end of the chat tab row (or back on the dock)
local function LastChatTab()
    local last, lastX
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local tab = _G["ChatFrame" .. i .. "Tab"]
        local cf = _G["ChatFrame" .. i]
        if tab and tab:IsShown() and cf and (cf.isDocked or i == 1) then
            local x = tab:GetRight()
            if x and (not lastX or x > lastX) then last, lastX = tab, x end
        end
    end
    return last
end
local function PlaceWhispers()
    local b = dock.recentBtn
    if not b or not db then return end
    local tab = db.chat.whispersInTabs and db.chat.enabled and LastChatTab()
    b:ClearAllPoints()
    b.inTabs = tab and true or false
    if tab then
        b:SetParent(tab:GetParent() or UIParent)
        b:SetFrameStrata(tab:GetFrameStrata())
        b:SetFrameLevel(tab:GetFrameLevel() + 2)
        b:SetSize(math.ceil(b.text:GetStringWidth()) + 32, math.max(18, math.floor((tab:GetHeight() or 22) - 4)))
        b:SetPoint("LEFT", tab, "RIGHT", 4, 0)
        b:SetShown(true)
    else
        b:SetParent(dock)
        b:SetSize(140, 22)
        b:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT")
        b:SetShown(true)
    end
    LayoutDock()
end
for _, fn in ipairs({ "FCF_DockUpdate", "FCFDock_UpdateTabs", "FCF_Close", "FCF_OpenNewWindow" }) do
    if _G[fn] then hooksecurefunc(fn, function() if C_Timer then C_Timer.After(0, PlaceWhispers) else PlaceWhispers() end end) end
end

---------------------------------------------------------------------------
-- Recent conversations (the "Whispers" button on the dock, or /uw with no name)
---------------------------------------------------------------------------
local recent
local function Ago(t)
    local now = time and time() or 0
    local d = now - (t or 0)
    if d < 60 then return "now" elseif d < 3600 then return math.floor(d / 60) .. "m" elseif d < 86400 then return math.floor(d / 3600) .. "h" end
    return math.floor(d / 86400) .. "d"
end

function ns.ShowRecentWhispers(anchor)
    if not recent then
        recent = CreateFrame("Frame", "UglyUIChatRecent", UIParent)
        recent:SetFrameStrata("DIALOG")
        recent:SetClampedToScreen(true)
        recent:EnableMouse(true)
        recent.edge = recent:CreateTexture(nil, "BACKGROUND", nil, -2)
        recent.edge:SetAllPoints()
        recent.bg = recent:CreateTexture(nil, "BACKGROUND", nil, -1)
        recent.bg:SetPoint("TOPLEFT", 2, -2)
        recent.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        recent.bg:SetColorTexture(0.04, 0.04, 0.07, 0.97)
        recent.title = recent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        recent.title:SetPoint("TOPLEFT", 10, -8)
        recent.title:SetText("Recent whispers")
        recent.rows = {}
        tinsert(UISpecialFrames, "UglyUIChatRecent")
    end
    if recent:IsShown() then recent:Hide() return end
    local L = Log()
    local list = {}
    for key, e in pairs(L.__recent or {}) do list[#list + 1] = { key = key, e = e } end
    -- conversations from before this list existed: still in the history, just without a time
    for key, hist in pairs(L) do
        if type(key) == "string" and not key:find("^__") and type(hist) == "table" and not (L.__recent and L.__recent[key]) then
            list[#list + 1] = { key = key, e = { t = 0, title = key:find("^BN:") and "Battle.net friend" or Short(key), line = hist[#hist] } }
        end
    end
    table.sort(list, function(a, b) return (a.e.t or 0) > (b.e.t or 0) end)
    local r, g, b = ns.BorderRGB()
    recent.edge:SetColorTexture(r, g, b, 0.95)
    local shown = math.min(#list, 12)
    for i = 1, math.max(shown, #recent.rows) do
        local row = recent.rows[i]
        if i <= shown then
            if not row then
                row = CreateFrame("Button", nil, recent)
                row:SetSize(300, 34)
                row:SetPoint("TOPLEFT", 6, -26 - (i - 1) * 36)
                row.pic = row:CreateTexture(nil, "ARTWORK")
                row.pic:SetSize(28, 28)
                row.pic:SetPoint("LEFT", 2, 0)
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.name:SetPoint("TOPLEFT", row.pic, "TOPRIGHT", 6, -1)
                row.when = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.when:SetPoint("TOPRIGHT", -4, -3)
                row.line = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.line:SetPoint("BOTTOMLEFT", row.pic, "BOTTOMRIGHT", 6, 1)
                row.line:SetPoint("RIGHT", -4, 0)
                row.line:SetJustifyH("LEFT")
                row.line:SetWordWrap(false)
                local hl = row:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.08)
                recent.rows[i] = row
            end
            local it = list[i]
            SetPortrait(row.pic, it.key)
            row.name:SetText(it.e.title or Short(it.key))
            row.name:SetTextColor(ClassColor(it.key))
            row.when:SetText(it.e.t and it.e.t > 0 and Ago(it.e.t) or "")
            -- the last line, without its time stamp
            row.line:SetText(((it.e.line or ""):gsub("^|cff777777%d+:%d+|r ", "")))
            row:SetScript("OnClick", function()
                recent:Hide()
                local key = it.key
                local w = windows[key]
                if not w then
                    local bn = key:match("^BN:(%d+)$")
                    w = NewWindow(key, it.e.title or Short(key), bn and tonumber(bn) or nil)
                end
                w:Restore()
                w.edit:SetFocus()
            end)
            row:Show()
        elseif row then
            row:Hide()
        end
    end
    if shown == 0 then
        recent.title:SetText("Recent whispers |cff888888- none yet|r")
    else
        recent.title:SetText("Recent whispers")
    end
    recent:SetSize(312, 32 + math.max(1, shown) * 36)
    recent:ClearAllPoints()
    if anchor then recent:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4) else recent:SetPoint("CENTER") end
    recent:Show()
end

---------------------------------------------------------------------------
-- Conversation window
---------------------------------------------------------------------------
local function SmallButton(parent, text, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(math.max(30, (#text * 7) + 14), 18)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tip, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function Stamp()
    return db.chat.showTime and ("|cff777777" .. date("%H:%M") .. "|r ") or ""
end

function NewWindow(key, title, bnetID)
    local C = db.chat
    local w = CreateFrame("Frame", nil, UIParent)
    w.key, w.title, w.bnetID = key, title, bnetID
    w:SetSize(C.width, C.height)
    w:SetFrameStrata("MEDIUM")
    w:SetToplevel(true)
    w:SetMovable(true)
    w:SetResizable(true)
    if w.SetResizeBounds then w:SetResizeBounds(240, 160, 900, 700) end
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    local n = #order
    local p = C.point
    w:SetPoint(p[1], UIParent, p[2], p[3] + (n % 5) * 24, p[4] - (n % 5) * 24)

    w.edge = w:CreateTexture(nil, "BACKGROUND", nil, -2)
    w.edge:SetAllPoints()
    w.bg = w:CreateTexture(nil, "BACKGROUND", nil, -1)
    w.bg:SetPoint("TOPLEFT", 2, -2)
    w.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    w.bar = w:CreateTexture(nil, "BORDER")
    w.bar:SetPoint("TOPLEFT", 2, -2)
    w.bar:SetPoint("TOPRIGHT", -2, -2)
    w.bar:SetHeight(24)

    local drag = CreateFrame("Frame", nil, w)
    drag:SetPoint("TOPLEFT", 2, -2)
    drag:SetPoint("TOPRIGHT", -60, -2)
    drag:SetHeight(24)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() w:StartMoving() end)
    drag:SetScript("OnDragStop", function() w:StopMovingOrSizing() end)
    drag:SetScript("OnMouseDown", function() w:Raise() end)

    -- profile picture
    local pic = CreateFrame("Frame", nil, w)
    pic:SetSize(44, 44)
    pic:SetPoint("TOPLEFT", 5, -5)
    pic:SetFrameLevel(w:GetFrameLevel() + 5)
    pic.edge = pic:CreateTexture(nil, "BACKGROUND")
    pic.edge:SetAllPoints()
    pic.tex = pic:CreateTexture(nil, "ARTWORK")
    pic.tex:SetPoint("TOPLEFT", 2, -2)
    pic.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    pic:EnableMouse(true)
    pic:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, ClassColor(key))
        local who = WhoInfo(key)
        local unit = UnitFor(key)
        if unit then
            GameTooltip:AddLine(("Level %s %s %s"):format(UnitLevel(unit) or "?", UnitRace(unit) or "", UnitClass(unit) or ""), 1, 1, 1)
        elseif who then
            GameTooltip:AddLine(("%s %s"):format(who.lrace or "", who.lclass or ""), 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    pic:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w.pic = pic

    w.name = w:CreateFontString(nil, "OVERLAY")
    w.name:SetFont(font, 14, "OUTLINE")
    w.name:SetPoint("LEFT", w.bar, "LEFT", 54, 0)
    w.name:SetText(title)
    w.name:SetTextColor(ClassColor(key))

    local close = SmallButton(w, "X", "Close (history is kept)", function() w:Hide() w.minimized = false LayoutDock() end)
    close:SetPoint("TOPRIGHT", -5, -5)
    local mini = SmallButton(w, "_", "Minimize to the dock", function() w:Minimize() end)
    mini:SetPoint("RIGHT", close, "LEFT", -3, 0)

    -- quick action buttons
    local acts = {}
    if not bnetID then
        acts[#acts + 1] = SmallButton(w, "Invite", "Invite to your group", function()
            if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(key) elseif InviteUnit then InviteUnit(key) end
        end)
        acts[#acts + 1] = SmallButton(w, "Friend", "Add to your friends list", function()
            if C_FriendList and C_FriendList.AddFriend then C_FriendList.AddFriend(key) elseif AddFriend then AddFriend(key) end
        end)
        acts[#acts + 1] = SmallButton(w, "Who", "Look them up (level, zone, guild)", function()
            local q = 'n-"' .. Short(key) .. '"'
            if C_FriendList and C_FriendList.SendWho then C_FriendList.SendWho(q) elseif SendWho then SendWho(q) end
        end)
        acts[#acts + 1] = SmallButton(w, "Ignore", "Ignore this player", function()
            if C_FriendList and C_FriendList.AddIgnore then C_FriendList.AddIgnore(key) elseif AddIgnore then AddIgnore(key) end
            ns.P(Short(key) .. " ignored.")
        end)
    end
    acts[#acts + 1] = SmallButton(w, "Clear", "Clear this conversation's history", function()
        w.msgs:Clear()
        Log()[key] = nil
    end)
    for i, b in ipairs(acts) do
        b:SetPoint("TOPLEFT", w, "TOPLEFT", 54 + (i - 1) * 56, -30)
        b:SetWidth(52)
    end
    w.acts = acts
    w.buttons = { close, mini }
    for _, b in ipairs(acts) do w.buttons[#w.buttons + 1] = b end

    -- messages
    local msgs = CreateFrame("ScrollingMessageFrame", nil, w)
    msgs:SetPoint("TOPLEFT", 8, -54)
    msgs:SetPoint("BOTTOMRIGHT", -8, 44)
    msgs:SetFading(false)
    msgs:SetMaxLines(400)
    msgs:SetJustifyH("LEFT")
    msgs:SetFont(font, C.fontSize, "")
    msgs:SetHyperlinksEnabled(true)
    msgs:SetScript("OnHyperlinkClick", function(_, link, text, button) SetItemRef(link, text, button) end)
    msgs:EnableMouseWheel(true)
    msgs:SetScript("OnMouseWheel", function(self, d)
        if d > 0 then if IsShiftKeyDown() then self:ScrollToTop() else self:ScrollUp() end
        else if IsShiftKeyDown() then self:ScrollToBottom() else self:ScrollDown() end end
    end)
    w.msgs = msgs

    -- input: a clear box with a colored border (bright while you type), Send and smiley buttons
    local send = SmallButton(w, "Send", "Send (or press Enter)", nil)
    send:SetSize(48, 28)
    send:SetPoint("BOTTOMRIGHT", -20, 8)
    local smiley = CreateFrame("Button", nil, w)
    smiley:SetSize(28, 28)
    smiley:SetPoint("RIGHT", send, "LEFT", -4, 0)
    smiley.bg = smiley:CreateTexture(nil, "BACKGROUND")
    smiley.bg:SetAllPoints()
    smiley.icon = smiley:CreateTexture(nil, "ARTWORK")
    smiley.icon:SetPoint("TOPLEFT", 3, -3)
    smiley.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    smiley.icon:SetTexture(EMOJI_DIR .. "smile")
    do local hl = smiley:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.15) end

    local edit = CreateFrame("EditBox", nil, w)
    edit:SetPoint("BOTTOMLEFT", 10, 10)
    edit:SetPoint("RIGHT", smiley, "LEFT", -6, 0)
    edit:SetHeight(24)
    edit:SetAutoFocus(false)
    edit:SetFontObject("ChatFontNormal")
    edit:SetTextInsets(8, 8, 0, 0)
    edit.border = edit:CreateTexture(nil, "BACKGROUND", nil, -1)
    edit.border:SetPoint("TOPLEFT", -2, 2)
    edit.border:SetPoint("BOTTOMRIGHT", 2, -2)
    edit.bg = edit:CreateTexture(nil, "BACKGROUND")
    edit.bg:SetAllPoints()
    edit.hint = edit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    edit.hint:SetPoint("LEFT", 9, 0)
    edit.hint:SetText(("Message %s...  (Enter to send)"):format(title))
    local function Send()
        local text = edit:GetText()
        edit:SetText("")
        if not (text and text:match("%S")) then return end
        -- "/w someone else hi", "/r hi" and other slash commands are NOT a message to this person
        if text:find("^%s*/") then
            ns.ChatSlashFromWindow(text, w)
            return
        end
        if ns.LeetOutgoing then text = ns.LeetOutgoing(text) end   -- 1337 auto mode
        if w.bnetID and BNSendWhisper then BNSendWhisper(w.bnetID, text)
        else SendChatMessage(text, "WHISPER", nil, w.key) end
    end
    -- stays focused after sending so you can keep typing; Esc leaves the box
    edit:SetScript("OnEnterPressed", Send)
    send:SetScript("OnClick", function() Send() edit:SetFocus() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusGained", function() w:Style() end)
    edit:SetScript("OnEditFocusLost", function() w:Style() end)
    edit:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
    w.edit = edit
    smiley:SetScript("OnClick", function(self) ns.ChatEmojiMenu(self, edit) end)
    smiley:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Smileys", 1, 1, 1)
        GameTooltip:Show()
    end)
    smiley:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w.smiley, w.send = smiley, send
    w:SetScript("OnMouseDown", function() w:Raise() edit:SetFocus() end)

    -- resize grip
    local grip = CreateFrame("Button", nil, w)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function() w:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() w:StopMovingOrSizing() end)

    function w:Style()
        local r, g, b = ns.BorderRGB()
        self.edge:SetColorTexture(r, g, b, 0.95)
        self.bg:SetColorTexture(0.03, 0.03, 0.05, 0.92)
        self.bar:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 0.95)
        local typing = self.edit:HasFocus()
        self.edit.bg:SetColorTexture(typing and 0.12 or 0.09, typing and 0.12 or 0.09, typing and 0.17 or 0.13, 1)
        self.edit.border:SetColorTexture(r, g, b, typing and 1 or 0.45)
        for _, bt in ipairs(self.buttons) do bt.bg:SetColorTexture(r * 0.25, g * 0.25, b * 0.25, 1) end
        self.send.bg:SetColorTexture(r * 0.45, g * 0.45, b * 0.45, 1)
        self.smiley.bg:SetColorTexture(r * 0.25, g * 0.25, b * 0.25, 1)
        self.pic.edge:SetColorTexture(r, g, b, 0.9)
        SetPortrait(self.pic.tex, self.key)
        self.name:SetTextColor(ClassColor(self.key))
        self.msgs:SetFont(font, db.chat.fontSize, "")
    end
    function w:Minimize() self.minimized = true self:Hide() LayoutDock() end
    function w:Restore()
        self.minimized, self.unread = false, false
        self:Show() self:Raise()
        LayoutDock()
    end
    function w:Flash()
        if not self:IsShown() then self.unread = true LayoutDock() end
    end

    -- load history
    local hist = Log()[key]
    if db.chat.history and hist then
        for _, line in ipairs(hist) do msgs:AddMessage(line) end
        msgs:AddMessage("|cff555555- earlier messages -|r")
    end
    w:Style()
    w:Hide()
    windows[key] = w
    order[#order + 1] = key
    return w
end

---------------------------------------------------------------------------
-- Smiley menu (one shared popup)
---------------------------------------------------------------------------
local menu
function ns.ChatEmojiMenu(anchor, edit)
    if not menu then
        menu = CreateFrame("Frame", "UglyUIChatEmoji", UIParent)
        menu:SetFrameStrata("DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu.edge = menu:CreateTexture(nil, "BACKGROUND", nil, -2)
        menu.edge:SetAllPoints()
        menu.bg = menu:CreateTexture(nil, "BACKGROUND", nil, -1)
        menu.bg:SetPoint("TOPLEFT", 2, -2)
        menu.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        menu.bg:SetColorTexture(0.05, 0.05, 0.08, 0.97)
        local function Cell(i, row, col, tex, coords, code, tip)
            local b = CreateFrame("Button", nil, menu)
            b:SetSize(30, 30)
            b:SetPoint("TOPLEFT", 8 + col * 34, -row)
            b.t = b:CreateTexture(nil, "ARTWORK")
            b.t:SetPoint("TOPLEFT", 3, -3)
            b.t:SetPoint("BOTTOMRIGHT", -3, 3)
            b.t:SetTexture(tex)
            local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.2)
            b:SetScript("OnClick", function()
                local e = menu.edit
                if e then
                    local cur = e:GetText() or ""
                    e:Insert(((cur ~= "" and not cur:match("%s$")) and " " or "") .. code .. " ")
                    e:SetFocus()
                end
                if not IsShiftKeyDown() then menu:Hide() end
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(code, 1, 1, 1)
                if tip then GameTooltip:AddLine(tip, 0.7, 0.7, 0.7, true) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        menu.head1 = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        menu.head1:SetPoint("TOPLEFT", 10, -8)
        menu.head1:SetText("Smileys")
        local y = 24
        for i, e in ipairs(EMOJI) do
            local col = (i - 1) % 7
            if i > 1 and col == 0 then y = y + 34 end
            Cell(i, y, col, EMOJI_DIR .. e[2], nil, e[1], "UglyUI users see the picture, everyone else sees the text.")
        end
        y = y + 40
        menu.head2 = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        menu.head2:SetPoint("TOPLEFT", 10, -y)
        menu.head2:SetText("Raid icons")
        y = y + 16
        for i, n in ipairs(RAID) do
            local col = (i - 1) % 7
            if i > 1 and col == 0 then y = y + 34 end
            Cell(100 + i, y, col, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i, nil, "{" .. n .. "}",
                "The game shows these as icons in most chats.")
        end
        menu.foot = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        menu.foot:SetPoint("TOPLEFT", 10, -(y + 38))
        menu.foot:SetText("Shift-click to add several")
        menu:SetSize(8 + 7 * 34 + 6, y + 58)
        menu:SetScript("OnShow", function(self)
            local r, g, b = ns.BorderRGB()
            self.edge:SetColorTexture(r, g, b, 0.95)
        end)
        tinsert(UISpecialFrames, "UglyUIChatEmoji")
    end
    if menu:IsShown() and menu.anchor == anchor then menu:Hide() return end
    menu.anchor, menu.edit = anchor, edit
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6)
    menu:Show()
end

---------------------------------------------------------------------------
-- Slash commands typed into a whisper window
---------------------------------------------------------------------------
-- Names here can have spaces ("Em Larac"), so "/w Em Larac hi" can't just split on the first space.
-- Match the longest name we know: open conversations, history, friends, guild, group, target.
local function KnownNames()
    local known = {}
    local function add(n)
        if type(n) == "string" and n ~= "" and not n:find("^BN:") and not n:find("^__") then
            known[n:lower()] = n
            local short = Short(n)
            if short ~= n and not known[short:lower()] then known[short:lower()] = n end
        end
    end
    for key in pairs(windows) do add(key) end
    for key in pairs(Log()) do add(key) end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local ok, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
            if ok and info then add(info.name) end
        end
    end
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() or 0 do add((GetGuildRosterInfo(i))) end
    end
    for _, u in ipairs({ "target", "focus", "party1", "party2", "party3", "party4" }) do
        if UnitExists(u) and UnitIsPlayer(u) then add(UnitName(u)) end
    end
    if IsInRaid and IsInRaid() then for i = 1, 40 do if UnitExists("raid" .. i) then add(UnitName("raid" .. i)) end end end
    return known
end

-- "Em Larac hello there" -> "Em Larac", "hello there" (longest known name first); nil if no known name
local function SplitTarget(rest)
    local words = {}
    for wd in rest:gmatch("%S+") do words[#words + 1] = wd end
    local known = KnownNames()
    for k = math.min(4, #words - 1), 1, -1 do
        local name = table.concat(words, " ", 1, k)
        if known[name:lower()] then return known[name:lower()], table.concat(words, " ", k + 1) end
    end
end

local WHISPER_CMDS = { w = true, whisper = true, t = true, tell = true, send = true, msg = true }
local REPLY_CMDS = { r = true, reply = true }

-- hand a command to the normal chat box: the game knows every command and every player name
local function ToMainChat(text, w)
    if ChatFrame_OpenChat then ChatFrame_OpenChat(text, DEFAULT_CHAT_FRAME) end
    if w and w.msgs then
        w.msgs:AddMessage("|cff999999That's a command, not a message to " .. (w.title or "them")
            .. " - it's waiting in your main chat box, press Enter there.|r")
    end
end

local function WhisperTo(name, msg)
    if not (name and msg and msg:match("%S")) then return false end
    if ns.LeetOutgoing then msg = ns.LeetOutgoing(msg) end
    SendChatMessage(msg, "WHISPER", nil, name)
    -- the "you whispered" event puts it in that person's own window; open it now
    ns.OpenWhisper(name)
    return true
end

function ns.ChatSlashFromWindow(text, w)
    local cmd, rest = text:match("^%s*/(%S+)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if WHISPER_CMDS[cmd] then
        local name, msg = SplitTarget(rest or "")
        if name and WhisperTo(name, msg) then return end
        ToMainChat(text, w)                       -- a name we don't know yet: let the game work it out
    elseif REPLY_CMDS[cmd] then
        local last = ChatEdit_GetLastTellTarget and ChatEdit_GetLastTellTarget()
        if type(last) == "string" and last ~= "" and WhisperTo(last, rest) then return end
        ToMainChat(text, w)
    else
        ToMainChat(text, w)
    end
end

local function Add(key, title, line, incoming, bnetID)
    local C = db.chat
    local w = windows[key] or NewWindow(key, title, bnetID)
    w.msgs:AddMessage(line)
    -- for the recent-conversations list
    local L = Log()
    L.__recent = L.__recent or {}
    L.__recent[key] = { t = time and time() or 0, title = title, line = line }
    if C.history then
        local L = Log()
        L[key] = L[key] or {}
        table.insert(L[key], line)
        while #L[key] > C.maxHistory do table.remove(L[key], 1) end
    end
    if incoming then
        if w.minimized then w:Flash()
        elseif not w:IsShown() then w:Show() w:Raise() end
        if C.sound and ns.Sfx then
            if ns.SfxEnabled() then ns.Sfx("whisper") else pcall(PlaySoundFile, ns.MEDIA .. "sounds\\whisper.ogg", "Master") end
        end
    elseif not w:IsShown() and not w.minimized then
        w:Show() w:Raise()
    end
end

function ns.OpenWhisper(name)
    if not name or name == "" then return end
    db = ns.GetDB()
    name = KnownNames()[name:lower()] or name   -- "em larac" finds Em Larac's conversation
    local w = windows[name] or NewWindow(name, Short(name))
    w:Restore()
    w.edit:SetFocus()
end

---------------------------------------------------------------------------
-- Events + keeping whispers out of the main chat
---------------------------------------------------------------------------
local function Filter()
    return db and db.chat.enabled and db.chat.hideFromChat
end
if ChatFrame_AddMessageEventFilter then
    for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
                         "CHAT_MSG_AFK", "CHAT_MSG_DND" }) do
        ChatFrame_AddMessageEventFilter(e, function() return Filter() and true or false end)
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
                     "CHAT_MSG_AFK", "CHAT_MSG_DND" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, text, sender, ...)
    if not db or not db.chat.enabled then return end
    local guid, bnetID = select(10, ...), select(11, ...)   -- read the varargs here: the inner function can't see them
    local ok = pcall(function()
        local key, title = sender, Short(sender)
        if event:find("BN_") then
            key = "BN:" .. tostring(bnetID or sender) title = sender
            -- a Battle.net friend playing WoW: use their character for the picture
            if C_BattleNet and C_BattleNet.GetAccountInfoByID and bnetID then
                local okB, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
                guid = okB and info and info.gameAccountInfo and info.gameAccountInfo.playerGuid or nil
            else
                guid = nil
            end
        end
        if guid and guid ~= UnitGUID("player") then LearnWho(key, guid) end
        if windows[key] then windows[key]:Style() end
        text = Emojify(text)
        local r, g, b = ClassColor(sender)
        local who = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, title)
        if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
            Add(key, title, Stamp() .. who .. ": " .. text, true, event:find("BN_") and bnetID)
        elseif event == "CHAT_MSG_WHISPER_INFORM" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
            Add(key, title, Stamp() .. "|cff9fc8ffYou|r: " .. text, false, event:find("BN_") and bnetID)
        else
            if windows[key] then windows[key].msgs:AddMessage(Stamp() .. "|cff999999" .. who .. " is away: " .. text .. "|r") end
        end
    end)
end)

SLASH_UGLYUIWHISPER1 = "/uw"
SlashCmdList.UGLYUIWHISPER = function(msg)
    -- the whole thing is the name: Forever names can have spaces ("/uw Em Larac")
    local name = (msg or ""):match("^%s*(.-)%s*$")
    if name ~= "" then ns.OpenWhisper(name) else ns.ShowRecentWhispers(dock.recentBtn) end
end

function M.apply()
    db = ns.GetDB()
    local p = db.chat.dockPoint
    dock:ClearAllPoints()
    dock:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    dock:SetShown(db.chat.enabled)
    for _, w in pairs(windows) do w:Style() end
    LayoutDock()
    PlaceWhispers()
    if C_Timer then C_Timer.After(1, PlaceWhispers) end   -- the chat tabs finish laying out after login
end

function M.resetPositions()
    db = ns.GetDB()
    db.chat.point = CopyTable(M.defaults.point)
    db.chat.dockPoint = CopyTable(M.defaults.dockPoint)
end
