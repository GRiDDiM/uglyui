-- UglyUI - Super Cool
-- Total Losers, the other way around: people worth remembering, whether or not they're on your friends list.
-- Right-click someone > "Mark as Super Cool" (or /cool Name why). From then on: a line with your note in their tooltip,
-- a tag over their nameplate, a heads-up when one is near you or joins your group, and a list with Invite and Whisper.
-- Everything stays on your computer: nothing is posted or sent to anyone.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "cool",
    defaults = {
        enabled = true,
        list    = {},     -- ["first surname"] = { name = "First Surname", why, t = marked, notes = { { t, text } }, class, seen, last, zone }
        tooltip = true,
        plates  = true,
        spotted = true,   -- heads-up when one is near you
        group   = true,   -- ...or in your group
        sound   = true,
    },
}
ns.RegisterModule(M)

local LABEL = "|cff33ff99Super Cool|r"
local function S() return db and db.cool end
local function On() return S() and S().enabled end
local function Now() return time and time() or 0 end
local function Date(t) return t and date and date("%b %d", t) or "?" end
local function Has(text) return type(text) == "string" and text:match("%S") ~= nil end

local function Entry(name, surname)
    if not On() then return end
    local k = ns.PersonKey(name, surname)
    return k and S().list[k], k
end
ns.CoolEntry = Entry
local function UnitEntry(unit)
    unit = ns.Known(unit)
    if not (unit and UnitExists(unit) and ns.Truthy(UnitIsPlayer(unit))) then return end
    local n, s = UnitName(unit)
    if ns.LoserEntry and ns.LoserEntry(n, s) then return end   -- turned out to be a loser: that list wins
    return Entry(n, s)
end
local function Tell(text)
    ns.P(text)
    if S().sound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master") end
end
local function Refresh() if ns.CoolListRefresh then ns.CoolListRefresh() end end

---------------------------------------------------------------------------
-- Marking, notes, taking off
---------------------------------------------------------------------------
function ns.CoolMark(name, why, surname, class)
    local k = ns.PersonKey(name, surname)
    if not (k and db) then ns.P("who? |cffffd200/cool Name what they did|r") return end
    if ns.LoserEntry and ns.LoserEntry(name, surname) then ns.P(("%s is on your Total Losers list. Forgive them first."):format(ns.PersonName(name, surname))) return end
    local e = S().list[k]
    if e then   -- already on it: what you typed becomes a note
        if Has(why) then ns.CoolNote(e.name, why) else ns.P(("%s is already %s."):format(e.name, LABEL)) end
        return
    end
    S().list[k] = { name = ns.PersonName(name, surname), why = Has(why) and why or nil, t = Now(), seen = 0, class = class, zone = GetRealZoneText and ns.Known(GetRealZoneText()) or nil }
    ns.P(("%s is now %s%s."):format(S().list[k].name, LABEL, Has(why) and " (" .. why .. ")" or ""))
    Refresh()
end
function ns.CoolNote(name, text)
    local e = Entry(name)
    if not e then ns.P((name or "?") .. " isn't on your Super Cool list yet.") return end
    if not Has(text) then return end
    if not e.why then e.why = text
    else
        e.notes = e.notes or {}
        e.notes[#e.notes + 1] = { t = Now(), text = text }
    end
    ns.P(("note added for %s: %s"):format(e.name, text))
    Refresh()
end
function ns.CoolRemove(name)
    local e, k = Entry(name)
    if not e then ns.P((name or "?") .. " isn't on your Super Cool list.") return end
    S().list[k] = nil
    ns.P(e.name .. " is off your Super Cool list.")
    Refresh()
end

local function Box(self) return self.editBox or self.EditBox end
local function Popup(text, yes, save)
    return {
        text = text, button1 = yes, button2 = CANCEL or "Cancel",
        hasEditBox = true, editBoxWidth = 260, maxLetters = 200,
        OnShow = function(self) local eb = Box(self) if eb then eb:SetText("") eb:SetFocus() end end,
        OnAccept = function(self, d) local eb = Box(self) save(d, eb and eb:GetText()) end,
        EditBoxOnEnterPressed = function(self) local p = self:GetParent() save(p.data, self:GetText()) p:Hide() end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end
StaticPopupDialogs["UGLYUI_COOL_MARK"] = Popup("Mark |cff33ff99%s|r as Super Cool?\n\nWhat did they do? (just for you to remember)", "Mark them",
    function(d, text) ns.CoolMark(d.name, text, d.surname, d.class) end)
StaticPopupDialogs["UGLYUI_COOL_NOTE"] = Popup("Add a note about |cff33ff99%s|r", "Add note", function(d, text) ns.CoolNote(d.name, text) end)
local function AskMark(name, surname, class)
    local d = { name = name, surname = surname, class = class }
    local dlg = StaticPopup_Show("UGLYUI_COOL_MARK", ns.PersonName(name, surname), nil, d)
    if dlg then dlg.data = d end
end
local function AskNote(name)
    local e = Entry(name)
    if not e then return end
    local d = { name = e.name }
    local dlg = StaticPopup_Show("UGLYUI_COOL_NOTE", e.name, nil, d)
    if dlg then dlg.data = d end
end

---------------------------------------------------------------------------
-- Right-click menus
---------------------------------------------------------------------------
local menusDone
local function HookMenus()
    if menusDone or not (Menu and Menu.ModifyMenu) then return end
    menusDone = true
    for _, tag in ipairs({ "PLAYER", "ENEMY_PLAYER", "PARTY", "RAID_PLAYER", "RAID", "FRIEND", "FRIEND_OFFLINE", "TARGET", "FOCUS", "CHAT_ROSTER",
                           "COMMUNITIES_GUILD_MEMBER", "GUILD", "GUILDS_GUILD", "WORLD_STATE_SCORE" }) do
        pcall(Menu.ModifyMenu, "MENU_UNIT_" .. tag, function(_, root, ctx)
            if not On() then return end
            ctx = ctx or {}
            local name, surname, class, unit = ctx.name, ctx.server, nil, ctx.unit
            if unit and UnitExists(unit) then
                if not ns.Truthy(UnitIsPlayer(unit)) or ns.Truthy(UnitIsUnit(unit, "player")) then return end
                name, surname = UnitName(unit)
                class = select(2, UnitClass(unit))
            end
            name, surname, class = ns.Known(name), ns.Known(surname), ns.Known(class)
            if not name or ns.PersonKey(name, surname) == ns.PersonKey(UnitName("player")) then return end
            if ns.LoserEntry and ns.LoserEntry(name, surname) then return end
            local e = Entry(name, surname)
            if e then
                root:CreateButton("|cff33ff99Add a Super Cool note|r", function() ns.Try("Super Cool", AskNote, e.name) end)
                root:CreateButton("|cffaaaaaaTake off the Super Cool list|r", function() ns.Try("Super Cool", ns.CoolRemove, e.name) end)
            else
                root:CreateButton("|cff33ff99Mark as Super Cool|r", function() ns.Try("Super Cool", AskMark, name, surname, class) end)
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Tooltip and nameplate
---------------------------------------------------------------------------
local function TipUnit(tip)
    if not (On() and S().tooltip) then return end
    local _, unit = tip:GetUnit()
    local e = UnitEntry(unit)
    if not e then return end
    tip:AddLine("SUPER COOL" .. (e.why and " - " .. e.why or ""), 0.2, 1, 0.6, true)
    local last = e.notes and e.notes[#e.notes]
    if last then tip:AddLine(("%s: %s%s"):format(Date(last.t), last.text, #e.notes > 1 and (" (+%d more)"):format(#e.notes - 1) or ""), 0.6, 1, 0.8, true) end
    tip:Show()
end
local tipDone
local function HookTip()
    if tipDone then return end
    tipDone = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip) if tip == GameTooltip then ns.Try("Super Cool", TipUnit, tip) end end)
    elseif GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tip) ns.Try("Super Cool", TipUnit, tip) end)
    end
end
local function Plate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if ok and p and not (p.IsForbidden and p:IsForbidden()) then return p end
end
local function PlateTag(unit)
    local p = Plate(unit)
    if not p then return end
    local e = S().plates and UnitEntry(unit)
    if e and not p.uuiCool then
        p.uuiCool = p:CreateFontString(nil, "OVERLAY")
        p.uuiCool:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
        p.uuiCool:SetPoint("BOTTOM", p, "TOP", 0, 2)
        p.uuiCool:SetTextColor(0.2, 1, 0.6)
        p.uuiCool:SetText("SUPER COOL")
    end
    if p.uuiCool then p.uuiCool:SetShown(e and true or false) end
end

---------------------------------------------------------------------------
-- Running into them
---------------------------------------------------------------------------
local told, inGroup = {}, {}
local function Spot(unit)
    local e, k = UnitEntry(unit)
    if not e then return end
    e.class = e.class or ns.Known((select(2, UnitClass(unit))))
    if told[k] and GetTime() - told[k] < 600 then return end   -- once per 10 minutes each
    told[k] = GetTime()
    if inGroup[k] then return end   -- you know
    e.seen, e.last, e.zone = (e.seen or 0) + 1, Now(), GetRealZoneText and ns.Known(GetRealZoneText()) or e.zone
    if S().spotted then Tell(("%s person nearby: %s%s"):format(LABEL, e.name, e.why and " - " .. e.why or "")) end
end
local function CheckGroup()
    local now, raid = {}, IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local e, k = UnitEntry((raid and "raid" or "party") .. i)
        if e then
            now[k] = true
            if not inGroup[k] and S().group then told[k] = GetTime() Tell(("%s person in your group: %s%s"):format(LABEL, e.name, e.why and " - " .. e.why or "")) end
        end
    end
    inGroup = now
end

---------------------------------------------------------------------------
-- The list (/cool)
---------------------------------------------------------------------------
local W
local function Btn(parent, w, text, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end
local function Build()
    W = CreateFrame("Frame", "UglyUICoolList", UIParent)
    W:SetSize(540, 360)
    W:SetPoint("CENTER")
    W:SetFrameStrata("DIALOG")
    W:SetToplevel(true)
    W:EnableMouse(true)
    W:SetMovable(true)
    W:RegisterForDrag("LeftButton")
    W:SetScript("OnDragStart", W.StartMoving)
    W:SetScript("OnDragStop", W.StopMovingOrSizing)
    W:SetClampedToScreen(true)
    W:Hide()
    tinsert(UISpecialFrames, "UglyUICoolList")
    W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
    W.edge:SetAllPoints()
    W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
    W.bg:SetPoint("TOPLEFT", 2, -2)
    W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
    W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    W.title:SetPoint("TOPLEFT", 10, -9)
    W.close = CreateFrame("Button", nil, W, "UIPanelCloseButton")
    W.close:SetPoint("TOPRIGHT", 2, 2)
    W.hint = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    W.hint:SetPoint("BOTTOMLEFT", 10, 10)
    W.hint:SetText("Right-click anyone and pick 'Mark as Super Cool', or /cool Name what they did.")
    W.scroll = CreateFrame("ScrollFrame", nil, W, "UIPanelScrollFrameTemplate")
    W.scroll:SetPoint("TOPLEFT", 10, -36)
    W.scroll:SetPoint("BOTTOMRIGHT", -30, 30)
    W.body = CreateFrame("Frame", nil, W.scroll)
    W.body:SetSize(490, 10)
    W.scroll:SetScrollChild(W.body)
    W.rows = {}
end
local function Row(i)
    local r = W.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, W.body)
    r:SetSize(490, 34)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 36)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 0, -2)
    r.meta = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.meta:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.why = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.why:SetPoint("TOPLEFT", 0, -18)
    r.why:SetWidth(262)
    r.why:SetJustifyH("LEFT")
    r.why:SetWordWrap(false)
    local function Who() return r.e.name end
    r.off = Btn(r, 62, "Remove", function() ns.CoolRemove(Who()) end)
    r.off:SetPoint("RIGHT", 0, -6)
    r.note = Btn(r, 46, "Note", function() AskNote(Who()) end)
    r.note:SetPoint("RIGHT", r.off, "LEFT", -3, 0)
    r.say = Btn(r, 62, "Whisper", function() ns.BoardUI.Whisper(Who()) end)
    r.say:SetPoint("RIGHT", r.note, "LEFT", -3, 0)
    r.inv = Btn(r, 48, "Invite", function() ns.BoardUI.Invite(Who()) end)
    r.inv:SetPoint("RIGHT", r.say, "LEFT", -3, 0)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        local e = self.e
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.name, 0.2, 1, 0.6)
        GameTooltip:AddLine(("%s: %s"):format(Date(e.t), e.why or "no note yet"), 1, 1, 1, true)
        for _, n in ipairs(e.notes or {}) do GameTooltip:AddLine(("%s: %s"):format(Date(n.t), n.text), 0.6, 1, 0.8, true) end
        if (e.seen or 0) > 0 then GameTooltip:AddLine(("Ran into them %d time%s, last %s%s"):format(e.seen, e.seen == 1 and "" or "s", Date(e.last), e.zone and " in " .. e.zone or ""), 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    W.rows[i] = r
    return r
end
function ns.CoolListRefresh()
    if not (W and W:IsShown()) then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    local list = {}
    for _, e in pairs(S().list) do list[#list + 1] = e end
    table.sort(list, function(a, c) if (a.t or 0) ~= (c.t or 0) then return (a.t or 0) > (c.t or 0) end return a.name < c.name end)
    W.title:SetText(("Super Cool People (%d)"):format(#list))
    for i, e in ipairs(list) do
        local row = Row(i)
        row.e = e
        local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
        row.name:SetText((c and c.colorStr and "|c" .. c.colorStr or "|cffffffff") .. e.name .. "|r")
        row.meta:SetText("since " .. Date(e.t) .. ((e.seen or 0) > 0 and (", seen %dx"):format(e.seen) or ""))
        local n = e.notes and #e.notes or 0
        row.why:SetText("|cff66ffb3" .. (e.why or "") .. "|r" .. (n > 0 and (" |cffaaffcc+%d note%s|r"):format(n, n == 1 and "" or "s") or ""))
        row:Show()
    end
    for i = #list + 1, #W.rows do W.rows[i]:Hide() end
    W.body:SetHeight(math.max(10, #list * 36))
end
function ns.CoolListToggle()
    if not On() then return end
    if not W then Build() end
    if W:IsShown() then W:Hide() else W:Show() W:Raise() ns.CoolListRefresh() end
end

-- "First Surname what they did": quotes around the name, your target's name, or two capitalized words; else the first word
local function Parse(msg)
    local who, rest = msg:match('^"([^"]+)"%s*(.*)$')
    if who then return who, rest end
    if UnitExists("target") and ns.Truthy(UnitIsPlayer("target")) then
        local t = ns.PersonName(UnitName("target"))
        if t and msg:sub(1, #t):lower() == t:lower() and not msg:sub(#t + 1, #t + 1):match("%w") then return t, (msg:sub(#t + 1):gsub("^[%s:,%-]+", "")) end
    end
    local two, more = msg:match("^(%S+%s+%S+)%s*(.*)$")
    if two and (Entry((two:gsub("[:,]$", ""))) or two:match("^%S+%s+%u")) then return (two:gsub("[:,]$", "")), (more:gsub("^[:,%-]%s*", "")) end
    who, rest = msg:match("^(%S+)%s*(.*)$")
    return who and who:gsub("[:,]$", ""), rest
end
SLASH_UGLYUICOOL1, SLASH_UGLYUICOOL2 = "/cool", "/supercool"
SlashCmdList.UGLYUICOOL = function(msg)
    if not On() then return end
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = cmd:lower()
    if msg == "" then
        if UnitExists("target") and ns.Truthy(UnitIsPlayer("target")) and not ns.Truthy(UnitIsUnit("target", "player")) and not UnitEntry("target") then
            local n, s = UnitName("target")
            AskMark(n, s, ns.Known((select(2, UnitClass("target")))))
        else ns.CoolListToggle() end
    elseif cmd == "list" and rest == "" then ns.CoolListToggle()
    elseif (cmd == "remove" or cmd == "forget") and rest ~= "" then ns.CoolRemove((rest:gsub('"', "")))
    elseif cmd == "note" and rest ~= "" then
        local who, text = Parse(rest)
        if Has(text) then ns.CoolNote(who, text) else AskNote(who) end
    else ns.CoolMark(Parse(msg)) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, unit)
    if not On() then return end
    if e == "PLAYER_TARGET_CHANGED" then ns.Try("Super Cool", Spot, "target")
    elseif e == "UPDATE_MOUSEOVER_UNIT" then ns.Try("Super Cool", Spot, "mouseover")
    elseif e == "NAME_PLATE_UNIT_ADDED" then ns.Try("Super Cool", PlateTag, unit) ns.Try("Super Cool", Spot, unit)
    elseif e == "NAME_PLATE_UNIT_REMOVED" then local p = Plate(unit) if p and p.uuiCool then p.uuiCool:Hide() end
    else ns.Try("Super Cool", CheckGroup) end
end)
function M.apply()
    db = ns.GetDB()
    if type(S().list) ~= "table" then S().list = {} end
    HookMenus()
    HookTip()
    Refresh()
end
