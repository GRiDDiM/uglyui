-- UglyUI - Total Losers
-- An ignore list that doesn't stop at ignoring. Right-click someone who did you dirty and pick
-- "Mark as Total Loser" (or /loser Name reason). From then on:
--   * they go on the game's ignore list too (optional), and their chat stays hidden even past its cap
--   * group invites, trades and duels from them are turned down for you
--   * a red "TOTAL LOSER" line (with your reason) in their tooltip, and a tag over their nameplate
--   * a heads-up when one shows up near you or ends up in your group
-- Add more notes about them any time: the Note button in /loser list, right-click > Add a loser note, or
-- /loser note Name what happened. Everything stays on your computer: nothing is posted or sent to anyone.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "losers",
    defaults = {
        enabled   = true,
        list      = {},     -- ["Name-Realm"] = { why = "reason", t = time marked, class = "SHAMAN", seen = n, last = time, zone = "" }
        ignore    = true,   -- also put them on the game's ignore list
        hideChat  = true,   -- hide what they say in public chat and whispers (group chat stays, tagged)
        noInvites = true,   -- turn down their group invites
        noTrades  = true,   -- close trades they open
        noDuels   = true,   -- turn down their duels
        tooltip   = true,   -- red line in their tooltip
        plates    = true,   -- tag over their nameplate
        spotted   = true,   -- heads-up when one is near you
        group     = true,   -- warning when one is in your group
        sound     = true,   -- a sound with the warnings
    },
}
ns.RegisterModule(M)

local function S() return db and db.losers end
local function On() return S() and S().enabled end
local function Now() return time and time() or 0 end

local function MyRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if not r or r == "" then r = (GetRealmName and GetRealmName() or ""):gsub("[%s%-]", "") end
    return r
end

-- "Name" or "Name-Realm" -> lowercase "name-realm" key, plus the name as written. Forever allows spaces in
-- names ("Claw Dio"), so spaces stay; case doesn't matter.
local function Split(name, realm)
    if type(name) ~= "string" then return end
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local n, r = name:match("^([^%-]+)%-(.+)$")
    n = n or name
    r = (realm and realm ~= "" and realm) or r or MyRealm()
    r = r:gsub("[%s%-]", "")
    if n == "" then return end
    return n, r
end

-- Forever has one realm per ruleset, so the name alone is the key (a "-Realm" on it is ignored)
local function Key(name, realm)
    local n = Split(name, realm)
    return n and n:lower()
end

local function Short(key)
    local e = db and S().list[key]
    if e and e.name then return e.name end
    return key
end

local function Entry(name, realm)
    if not On() then return end
    local k = Key(name, realm)
    return k and S().list[k], k
end
ns.LoserEntry = Entry

local function UnitEntry(unit)
    unit = ns.Known(unit)
    if not (unit and UnitExists(unit) and UnitIsPlayer(unit)) then return end
    local n, r = UnitName(unit)
    n, r = ns.Known(n), ns.Known(r)
    return n and Entry(n, r) or nil
end

local function Warn(text, key)
    ns.P(text)
    if S().sound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
end

local function Date(t) return t and date and date("%b %d", t) or "?" end

---------------------------------------------------------------------------
-- Marking and unmarking
---------------------------------------------------------------------------
local function GameIgnore(key, on)
    local short = Short(key)
    local e = S().list[key]
    local full = e and e.name or short
    if on then
        if C_FriendList and C_FriendList.AddIgnore then pcall(C_FriendList.AddIgnore, full)
        elseif AddIgnore then pcall(AddIgnore, full) end
    else
        if C_FriendList and C_FriendList.DelIgnore then pcall(C_FriendList.DelIgnore, full)
        elseif DelIgnore then pcall(DelIgnore, full) end
    end
    return short
end

function ns.LoserMark(name, why, realm, class)
    local k = Key(name, realm)
    if not k then ns.P("who? /loser Name reason") return end
    local e = S().list[k] or { t = Now(), seen = 0 }
    e.name, e.realm = Split(name, realm)
    e.why = (why and why:match("%S")) and why or e.why or "no reason given"
    e.class = class or e.class
    S().list[k] = e
    if S().ignore then GameIgnore(k, true) end
    ns.P(("%s is now a |cffff3333Total Loser|r (%s)."):format(Short(k), e.why))
    if ns.LoserListRefresh then ns.LoserListRefresh() end
end

function ns.LoserUnmark(name, realm)
    local k = Key(name, realm)
    if not (k and S().list[k]) then ns.P((name or "?") .. " isn't on your loser list.") return end
    GameIgnore(k, false)
    local who = Short(k)
    S().list[k] = nil
    ns.P(who .. " is off your loser list (and off the ignore list).")
    if ns.LoserListRefresh then ns.LoserListRefresh() end
end

StaticPopupDialogs["UGLYUI_LOSER_MARK"] = {
    text = "Mark |cffff3333%s|r as a Total Loser?\n\nWhat did they do? (just for you to remember)",
    button1 = "Mark them", button2 = CANCEL or "Cancel",
    hasEditBox = true, editBoxWidth = 260, maxLetters = 120,
    OnShow = function(self) local eb = self.editBox or self.EditBox if eb then eb:SetText("") eb:SetFocus() end end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox
        ns.LoserMark(data.name, eb and eb:GetText(), data.realm, data.class)
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        ns.LoserMark(p.data.name, self:GetText(), p.data.realm, p.data.class)
        p:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function AskMark(name, realm, class)
    if not name then return end
    if Entry(name, realm) then ns.LoserUnmark(name, realm) return end
    local dlg = StaticPopup_Show("UGLYUI_LOSER_MARK", name)
    if dlg then dlg.data = { name = name, realm = realm, class = class } end
end

-- Notes: add more about someone any time after marking them (dated, newest last)
function ns.LoserNote(name, text)
    local e, k = Entry(name)
    if not e then ns.P((name or "?") .. " isn't on your loser list - mark them first.") return end
    if not (text and text:match("%S")) then return end
    e.notes = e.notes or {}
    e.notes[#e.notes + 1] = { t = Now(), text = text }
    ns.P(("note added for %s: %s"):format(Short(k), text))
    if ns.LoserListRefresh then ns.LoserListRefresh() end
end

StaticPopupDialogs["UGLYUI_LOSER_NOTE"] = {
    text = "Add a note about |cffff3333%s|r",
    button1 = "Add note", button2 = CANCEL or "Cancel",
    hasEditBox = true, editBoxWidth = 260, maxLetters = 200,
    OnShow = function(self) local eb = self.editBox or self.EditBox if eb then eb:SetText("") eb:SetFocus() end end,
    OnAccept = function(self, data) local eb = self.editBox or self.EditBox ns.LoserNote(data.name, eb and eb:GetText()) end,
    EditBoxOnEnterPressed = function(self) local p = self:GetParent() ns.LoserNote(p.data.name, self:GetText()) p:Hide() end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function AskNote(name)
    local e, k = Entry(name)
    if not e then return end
    local dlg = StaticPopup_Show("UGLYUI_LOSER_NOTE", Short(k))
    if dlg then dlg.data = { name = name } end
end
ns.LoserAskNote = AskNote

---------------------------------------------------------------------------
-- Right-click menus (the game's unit menus: unit frames, chat names, group, guild...)
---------------------------------------------------------------------------
local MENUS = { "MENU_UNIT_PLAYER", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID",
                "MENU_UNIT_FRIEND", "MENU_UNIT_FRIEND_OFFLINE", "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_CHAT_ROSTER",
                "MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_GUILD", "MENU_UNIT_GUILDS_GUILD", "MENU_UNIT_WORLD_STATE_SCORE" }

local function MenuWho(owner, ctx)
    ctx = ctx or {}
    local name, realm, class = ctx.name, ctx.server, nil
    local unit = ctx.unit
    if unit and UnitExists(unit) then
        if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
        name, realm = UnitName(unit)
        class = select(2, UnitClass(unit))
    end
    if not name or name == UnitName("player") then return end
    return name, realm, class
end

local menusDone
local function HookMenus()
    if menusDone or not (Menu and Menu.ModifyMenu) then return end
    menusDone = true
    for _, tag in ipairs(MENUS) do
        pcall(Menu.ModifyMenu, tag, function(owner, root, ctx)
            if not On() then return end
            local name, realm, class = MenuWho(owner, ctx)
            if not name then return end
            local marked = Entry(name, realm)
            root:CreateDivider()
            if marked then
                root:CreateButton("|cffff8c33Add a loser note|r", function() ns.Try("Total Losers", AskNote, name) end)
            end
            root:CreateButton(marked and "|cff88ff88Not a loser after all|r" or "|cffff3333Mark as Total Loser|r", function()
                ns.Try("Total Losers", AskMark, name, realm, class)
            end)
        end)
    end
end

---------------------------------------------------------------------------
-- Chat: hide public chat and whispers; tag them in group chat
---------------------------------------------------------------------------
local HIDE = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL", "CHAT_MSG_WHISPER", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
               "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_AFK", "CHAT_MSG_DND" }
local TAG  = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
               "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }

local function HideFilter(_, _, msg, sender, ...)
    if S() and S().hideChat and Entry(sender) then return true end
end
local function TagFilter(_, _, msg, sender, ...)
    if S() and Entry(sender) then return false, "|cffff3333[LOSER]|r " .. (msg or ""), sender, ... end
end

local chatDone
local function HookChat()
    if chatDone or not ChatFrame_AddMessageEventFilter then return end
    chatDone = true
    for _, e in ipairs(HIDE) do ChatFrame_AddMessageEventFilter(e, HideFilter) end
    for _, e in ipairs(TAG) do ChatFrame_AddMessageEventFilter(e, TagFilter) end
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function TipUnit(tip)
    if not (On() and S().tooltip) then return end
    local _, unit = tip:GetUnit()
    local e = UnitEntry(unit)
    if not e then return end
    tip:AddLine(("TOTAL LOSER - %s"):format(e.why or "?"), 1, 0.2, 0.2, true)
    local last = e.notes and e.notes[#e.notes]
    if last then
        tip:AddLine(("%s: %s%s"):format(Date(last.t), last.text, #e.notes > 1 and (" (+%d more notes)"):format(#e.notes - 1) or ""),
            1, 0.55, 0.4, true)
    end
    tip:AddLine(("marked %s, seen %d time%s since"):format(Date(e.t), e.seen or 0, (e.seen or 0) == 1 and "" or "s"), 0.7, 0.4, 0.4)
    tip:Show()
end

local tipDone
local function HookTip()
    if tipDone then return end
    tipDone = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip)
            if tip == GameTooltip then ns.Try("Total Losers", TipUnit, tip) end
        end)
    elseif GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tip) ns.Try("Total Losers", TipUnit, tip) end)
    end
end

---------------------------------------------------------------------------
-- Nameplate tag
---------------------------------------------------------------------------
local function PlateTag(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
    local e = S().plates and UnitEntry(unit)
    if e and not plate.uuiLoser then
        local t = plate:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
        t:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        t:SetTextColor(1, 0.2, 0.2)
        t:SetText("TOTAL LOSER")
        plate.uuiLoser = t
    end
    if plate.uuiLoser then plate.uuiLoser:SetShown(e and true or false) end
end

---------------------------------------------------------------------------
-- Spotting them, and keeping track
---------------------------------------------------------------------------
local told = {}   -- [key] = GetTime() of the last heads-up

local function Spot(unit)
    local e, k = UnitEntry(unit)
    if not e then return end
    if not e.class then e.class = select(2, UnitClass(unit)) end
    local now = GetTime()
    if told[k] and now - told[k] < 600 then return end   -- one heads-up per 10 minutes each
    told[k] = now
    e.seen = (e.seen or 0) + 1
    e.last = Now()
    e.zone = GetRealZoneText and GetRealZoneText() or e.zone
    if S().spotted then Warn(("|cffff3333Total Loser nearby:|r %s - %s"):format(Short(k), e.why or "?"), k) end
end

local inGroup = {}
local function CheckGroup()
    if not S().group then return end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local now = {}
    local prefix = IsInRaid and IsInRaid() and "raid" or "party"
    for i = 1, n do
        local unit = prefix .. i
        local e, k = UnitEntry(unit)
        if e then
            now[k] = true
            if not inGroup[k] then Warn(("|cffff3333Total Loser in your group:|r %s - %s"):format(Short(k), e.why or "?"), k) end
        end
    end
    inGroup = now
end

---------------------------------------------------------------------------
-- Invites, trades, duels
---------------------------------------------------------------------------
local function OnInvite(name)
    if not (S().noInvites and Entry(name)) then return end
    if DeclineGroup then DeclineGroup() end
    if StaticPopup_Hide then StaticPopup_Hide("PARTY_INVITE") end
    if LFGInvitePopup and LFGInvitePopup.Hide then pcall(LFGInvitePopup.Hide, LFGInvitePopup) end
    ns.P(("turned down a group invite from %s (Total Loser)."):format(name))
end

local function OnTrade()
    if not S().noTrades then return end
    local n, r = UnitName("NPC")
    if n and Entry(n, r) then
        if CloseTrade then CloseTrade() end
        ns.P(("closed a trade from %s (Total Loser)."):format(n))
    end
end

local function OnDuel(name)
    if not (S().noDuels and Entry(name)) then return end
    if CancelDuel then CancelDuel() end
    if StaticPopup_Hide then StaticPopup_Hide("DUEL_REQUESTED") end
    ns.P(("turned down a duel from %s (Total Loser)."):format(name))
end

---------------------------------------------------------------------------
-- The list window (/loser)
---------------------------------------------------------------------------
local W
local function BuildList()
    W = CreateFrame("Frame", "UglyUILoserList", UIParent)
    W:SetSize(420, 360)
    W:SetPoint("CENTER")
    -- same layer as the /ugly window and the game's pop-ups, but always brought to the front when it opens or is clicked
    W:SetFrameStrata("DIALOG")
    W:SetToplevel(true)
    W:EnableMouse(true)
    W:SetMovable(true)
    W:RegisterForDrag("LeftButton")
    W:SetScript("OnDragStart", W.StartMoving)
    W:SetScript("OnDragStop", W.StopMovingOrSizing)
    W:SetClampedToScreen(true)
    W:Hide()
    tinsert(UISpecialFrames, "UglyUILoserList")
    W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2) W.edge:SetAllPoints()
    W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
    W.bg:SetPoint("TOPLEFT", 2, -2) W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
    W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    W.title:SetPoint("TOPLEFT", 10, -9)
    W.close = CreateFrame("Button", nil, W, "UIPanelCloseButton")
    W.close:SetPoint("TOPRIGHT", 2, 2)
    W.hint = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    W.hint:SetPoint("BOTTOMLEFT", 10, 10) W.hint:SetPoint("RIGHT", -10, 0)
    W.hint:SetJustifyH("LEFT")
    W.hint:SetText("Right-click anyone and pick 'Mark as Total Loser', or /loser Name reason.")
    W.scroll = CreateFrame("ScrollFrame", nil, W, "UIPanelScrollFrameTemplate")
    W.scroll:SetPoint("TOPLEFT", 10, -36)
    W.scroll:SetPoint("BOTTOMRIGHT", -30, 30)
    W.body = CreateFrame("Frame", nil, W.scroll)
    W.body:SetSize(370, 10)
    W.scroll:SetScrollChild(W.body)
    W.rows = {}
end

local function ListRow(i)
    local r = W.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, W.body)
    r:SetSize(370, 34)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 36)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 0, -2)
    r.why = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.why:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2) r.why:SetPoint("RIGHT", -128, 0)
    r.why:SetJustifyH("LEFT") r.why:SetWordWrap(false)
    r.meta = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.meta:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.btn:SetSize(64, 20) r.btn:SetPoint("RIGHT", 0, 0)
    r.btn:SetText("Forgive")
    r.btn:SetScript("OnClick", function(self) ns.LoserUnmark(self:GetParent().key) end)
    r.note = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.note:SetSize(54, 20) r.note:SetPoint("RIGHT", r.btn, "LEFT", -4, 0)
    r.note:SetText("Note")
    r.note:SetScript("OnClick", function(self) AskNote(self:GetParent().key) end)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        local e = S().list[self.key]
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Short(self.key), 1, 0.2, 0.2)
        GameTooltip:AddLine(("%s: %s"):format(Date(e.t), e.why or "?"), 1, 1, 1, true)
        for _, n in ipairs(e.notes or {}) do GameTooltip:AddLine(("%s: %s"):format(Date(n.t), n.text), 1, 0.7, 0.5, true) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Note: add another note.  Forgive: off the list and off ignore.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    W.rows[i] = r
    return r
end

function ns.LoserListRefresh()
    if not (W and W:IsShown()) then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    local keys = {}
    for k in pairs(S().list) do keys[#keys + 1] = k end
    table.sort(keys, function(a, c) return (S().list[a].t or 0) > (S().list[c].t or 0) end)
    W.title:SetText(("Total Losers (%d)"):format(#keys))
    for i, k in ipairs(keys) do
        local e, row = S().list[k], ListRow(i)
        row.key = k
        local cc = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
        row.name:SetText((cc and ("|c" .. (cc.colorStr or "ffffffff")) or "|cffffffff") .. Short(k) .. "|r")
        local nn = e.notes and #e.notes or 0
        row.why:SetText("|cffff6666" .. (e.why or "") .. "|r" .. (nn > 0 and (" |cffffaa77+%d note%s|r"):format(nn, nn == 1 and "" or "s") or ""))
        row.meta:SetText(("marked %s%s"):format(Date(e.t),
            (e.seen or 0) > 0 and (", seen %d time%s%s"):format(e.seen, e.seen == 1 and "" or "s",
                e.zone and e.zone ~= "" and (", last in " .. e.zone) or "") or ""))
        row:Show()
    end
    for i = #keys + 1, #W.rows do W.rows[i]:Hide() end
    W.body:SetHeight(math.max(10, #keys * 36))
    if #keys == 0 then W.hint:SetText("Nobody yet. Right-click anyone and pick 'Mark as Total Loser', or /loser Name reason.")
    else W.hint:SetText("Forgive = off this list and off the game's ignore list.") end
end

function ns.LoserListToggle()
    if not W then BuildList() end
    if W:IsShown() then W:Hide() else W:Show() W:Raise() ns.LoserListRefresh() end
end

SLASH_UGLYUILOSER1 = "/loser"
SLASH_UGLYUILOSER2 = "/losers"
SlashCmdList.UGLYUILOSER = function(msg)
    if not db then return end
    msg = msg or ""
    local cmd, rest = msg:match('^%s*"([^"]+)"%s*(.-)%s*$')   -- /loser "Claw Dio" reason (names with spaces)
    if cmd then ns.LoserMark(cmd, rest) return end
    cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    if (cmd:lower() == "remove" or cmd:lower() == "forgive") and rest:match('^"') then rest = rest:gsub('"', "") end
    if cmd == "" then
        if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
            local n, r = UnitName("target")
            AskMark(n, r, select(2, UnitClass("target")))
        else
            ns.LoserListToggle()
        end
    elseif cmd:lower() == "list" then ns.LoserListToggle()
    elseif cmd:lower() == "remove" or cmd:lower() == "forgive" then ns.LoserUnmark(rest)
    elseif cmd:lower() == "note" then
        -- /loser note Name text   or   /loser note "Two Names" text   (no text: opens the note box)
        local who, text = rest:match('^"([^"]+)"%s*(.-)$')
        if not who then
            who, text = rest:match("^(%S+)%s*(.-)$")
            -- two-word names without quotes: use the first two words if that's someone on the list
            local w2, t2 = rest:match("^(%S+%s+%S+)%s*(.-)$")
            if who and not Entry(who) and w2 and Entry(w2) then who, text = w2, t2 end
        end
        if not who then ns.P('/loser note Name what happened  (or /loser note "Two Names" ...)') return end
        if text and text:match("%S") then ns.LoserNote(who, text) else AskNote(who) end
    else ns.LoserMark(cmd, rest) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
                     "GROUP_ROSTER_UPDATE", "PARTY_INVITE_REQUEST", "TRADE_SHOW", "DUEL_REQUESTED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1)
    if not On() then return end
    if e == "PLAYER_TARGET_CHANGED" then ns.Try("Total Losers", Spot, "target")
    elseif e == "UPDATE_MOUSEOVER_UNIT" then ns.Try("Total Losers", Spot, "mouseover")
    elseif e == "NAME_PLATE_UNIT_ADDED" then
        ns.Try("Total Losers", PlateTag, a1)
        ns.Try("Total Losers", Spot, a1)
    elseif e == "NAME_PLATE_UNIT_REMOVED" then
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, a1)
        if ok and plate and plate.uuiLoser then plate.uuiLoser:Hide() end
    elseif e == "GROUP_ROSTER_UPDATE" then ns.Try("Total Losers", CheckGroup)
    elseif e == "PARTY_INVITE_REQUEST" then ns.Try("Total Losers", OnInvite, a1)
    elseif e == "TRADE_SHOW" then ns.Try("Total Losers", OnTrade)
    elseif e == "DUEL_REQUESTED" then ns.Try("Total Losers", OnDuel, a1)
    end
end)

function M.apply()
    db = ns.GetDB()
    if type(S().list) ~= "table" then S().list = {} end
    HookMenus()
    HookChat()
    HookTip()
end
