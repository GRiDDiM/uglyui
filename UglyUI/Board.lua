-- UglyUI - the Ugly Board: one window for pet battles, summons, food and water, and services. /uboard
-- The boards themselves live in their own modules and hang themselves in here with ns.BoardAdd:
--   { key, name, icon, order, color, modes = { { "find", "Get a ride" }, { "offer", "Give rides" } },
--     build = { find = function(panel, UI) ... return height end, ... }   once; makes the controls
--     update = { find = function(panel) end }                            every refresh
--     rows = { find = function() return { { icon, name, info, right, tip = {}, b1 = { text, fn }, b2 = ... } }, "text when it's empty" end }
--     foot = { find = "..." }, can = { offer = function() return true or false, "why not" end } }

local ADDON, ns = ...
local Net = ns.Net
local BOARDS, BY = {}, {}
local WIDTH, HEIGHT, ROW = 540, 560, 40
local W, cur, Refresh
local mode, UI = {}, {}
ns.BoardUI = UI

function ns.BoardAdd(def)
    BY[def.key] = def
    BOARDS[#BOARDS + 1] = def
    table.sort(BOARDS, function(a, b) return a.order < b.order end)
    mode[def.key] = def.modes[1][1]
    if W then W.tabs = nil end
end
local function On(def)
    local db = ns.GetDB()
    return not def.module or (db and type(db[def.module]) == "table" and db[def.module].enabled ~= false)
end

---------------------------------------------------------------------------
-- parts
---------------------------------------------------------------------------
function UI.Btn(parent, w, h, text, fn, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text or "")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", fn)
    function b:Lit(on) local r, g, bl = ns.BorderRGB() local k = on and 0.55 or 0.2 self.bg:SetColorTexture(r * k, g * k, bl * k, 1) end
    b:Lit(false)
    if tip then UI.Tip(b, text, tip) end
    return b
end
function UI.Tip(f, title, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title or "", 1, 0.82, 0)
        GameTooltip:AddLine(type(text) == "function" and text() or text, 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
function UI.Text(parent, x, y, w, font)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", x, y)
    if w then t:SetWidth(w) end
    t:SetJustifyH("LEFT")
    return t
end
-- a box you type in; done(text) runs on Enter and when you click away
function UI.Edit(parent, x, y, w, label, done, tip)
    local l = UI.Text(parent, x, y - 4)
    l:SetText(label)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20)
    e:SetPoint("LEFT", l, "RIGHT", 10, 0)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusLost", function(self) if done then done(self:GetText() or "", self) end end)
    if tip then UI.Tip(e, label, tip) end
    e.label = l
    return e
end
-- a price box that keeps its price in db[key][path]; ask = an empty box means "ask me"
function UI.Price(parent, x, y, label, key, path, tip, kind)
    return UI.Edit(parent, x, y, 70, label, function(text, self)
        local s = ns.Sub(key)
        local c = Net.ParseMoney(text)
        if c and c >= 0 then s[path] = c else ns.P("prices look like |cffffd2002g 50s|r, |cffffd20050s|r or |cffffd200free|r.") end
        self:SetText(Net.MoneyText(s[path] or 0))
        if kind then Net.Dirty(kind) end
        Refresh()
    end, tip)
end
local CLASS = RAID_CLASS_COLORS or {}
function UI.Who(e)
    local c = CLASS[e.class or ""]
    local n = e.who
    if c and c.r then n = ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, n) end
    return n
end
function UI.Whisper(name)
    if ns.ModuleOn("chat") and ns.OpenWhisper then ns.OpenWhisper(name)
    elseif ChatFrame_SendTell then pcall(ChatFrame_SendTell, name)
    elseif ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. name .. " ") end
end
function UI.Invite(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, name) elseif InviteUnit then pcall(InviteUnit, name) end
end
function UI.Ago(t)
    local s = GetTime() - t
    return s < 60 and "just now" or ("%d min ago"):format(math.floor(s / 60))
end

---------------------------------------------------------------------------
-- the window
---------------------------------------------------------------------------
local panels = {}
local function MakeRow(i)
    local r = CreateFrame("Frame", nil, W.body)
    r:SetHeight(ROW - 2)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
    r:EnableMouse(true)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(28, 28)
    r.icon:SetPoint("LEFT", 5, 0)
    r.b1 = UI.Btn(r, 72, 22, "", function(self) if self.fn then self.fn() Refresh() end end)
    r.b1:SetPoint("RIGHT", -5, 0)
    r.b2 = UI.Btn(r, 72, 22, "", function(self) if self.fn then self.fn() Refresh() end end)
    r.b2:SetPoint("RIGHT", r.b1, "LEFT", -5, 0)
    r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.right:SetJustifyH("RIGHT")
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 40, -4)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.info = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.info:SetPoint("TOPLEFT", 40, -21)
    r.info:SetJustifyH("LEFT")
    r.info:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for n, l in ipairs(self.tip) do if n == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end
local function SetBtn(b, def)
    b.fn = def and def[2]
    b:SetShown(def ~= nil)
    if def then b.t:SetText(def[1]) b:Lit(def[2] ~= nil) b.t:SetAlpha(def[2] and 1 or 0.5) end
end
local function SetRow(i, d)
    local r = W.rows[i]
    if not r then r = MakeRow(i) W.rows[i] = r end
    r.icon:SetTexture(d.icon)
    if d.coords then r.icon:SetTexCoord(unpack(d.coords)) else r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    SetBtn(r.b1, d.b1)
    SetBtn(r.b2, d.b2)
    r.right:ClearAllPoints()
    if d.b2 then r.right:SetPoint("RIGHT", r.b2, "LEFT", -8, 0)
    elseif d.b1 then r.right:SetPoint("RIGHT", r.b1, "LEFT", -8, 0)
    else r.right:SetPoint("RIGHT", -8, 0) end
    r.right:SetText(d.right or "")
    local w = WIDTH - 46 - 52 - (d.b1 and 80 or 0) - (d.b2 and 77 or 0) - (tonumber((r.right:GetStringWidth())) or 0)   -- what's left for the text
    r.name:SetWidth(math.max(60, w))
    r.info:SetWidth(math.max(60, w))
    r.name:SetText(d.name or "")
    r.info:SetText(d.info or "")
    r.tip = d.tip
    r:SetAlpha(d.dim and 0.55 or 1)
    r:Show()
end

local STATUS = {
    join = "Connecting...",
    off = "The shared channel is off in /ugly > Ugly Board, so this only reaches your guild and players you've met.",
    quiet = "Can't reach everyone right now. Your guild and players you've met still work.",
}
local function Build()
    W = CreateFrame("Frame", "UglyUIBoard", UIParent)
    W:SetSize(WIDTH, HEIGHT)
    W:SetPoint("CENTER", -120, 40)
    W:SetFrameStrata("DIALOG")
    W:SetToplevel(true)
    W:SetClampedToScreen(true)
    W:SetMovable(true)
    W:EnableMouse(true)
    W:RegisterForDrag("LeftButton")
    W:SetScript("OnDragStart", W.StartMoving)
    W:SetScript("OnDragStop", W.StopMovingOrSizing)
    W:Hide()
    tinsert(UISpecialFrames, "UglyUIBoard")
    W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
    W.edge:SetAllPoints()
    W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
    W.bg:SetPoint("TOPLEFT", 2, -2)
    W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
    W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    W.title:SetPoint("TOPLEFT", 12, -10)
    W.title:SetText("Ugly Board")
    W.close = UI.Btn(W, 22, 22, "X", function() W:Hide() end)
    W.close:SetPoint("TOPRIGHT", -6, -6)
    W.gear = UI.Btn(W, 70, 22, "Settings", function() if ns.OpenConfigTab then ns.OpenConfigTab("Ugly Board") end end)
    W.gear:SetPoint("RIGHT", W.close, "LEFT", -6, 0)
    W.boardBtns, W.modeBtns, W.rows = {}, {}, {}
    for i = 1, 2 do
        W.modeBtns[i] = UI.Btn(W, 150, 22, "", function(self) mode[cur] = self.key W.scroll:SetVerticalScroll(0) Refresh() end)
        W.modeBtns[i]:SetPoint("TOPLEFT", 12 + (i - 1) * 156, -66)
    end
    W.bell = UI.Btn(W, 130, 22, "", function()
        local def = BY[cur]
        if Net.BellOn(cur) then Net.Bell(cur, nil) else Net.Bell(cur, def.bell.test(), def.bell.label) end
        Refresh()
    end)
    W.bell:SetPoint("TOPRIGHT", -12, -66)
    UI.Tip(W.bell, "Tell me when someone opens", "Get a message as soon as someone new shows up on this list, even with the window closed. Lasts two hours.")
    W.note = UI.Text(W, 14, 0, WIDTH - 28)
    W.scroll = CreateFrame("ScrollFrame", nil, W, "UIPanelScrollFrameTemplate")
    W.body = CreateFrame("Frame", nil, W.scroll)
    W.body:SetSize(WIDTH - 46, 10)
    W.scroll:SetScrollChild(W.body)
    W.empty = UI.Text(W.body, 6, -10, WIDTH - 66, "GameFontHighlight")
    W.empty:SetSpacing(4)
    W.foot = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    W.foot:SetPoint("BOTTOMLEFT", 12, 10)
    W.foot:SetPoint("BOTTOMRIGHT", -12, 10)
    W.foot:SetJustifyH("LEFT")
    W:SetScript("OnHide", function() for _, d in ipairs(BOARDS) do Net.Watch(d.key, false) end end)
    W:SetScript("OnUpdate", function(self, el)
        self.w = (self.w or 0) + el
        if self.w > 3 then self.w = 0 Refresh() end
    end)
end
local function Tabs()
    local list = {}
    for _, d in ipairs(BOARDS) do if On(d) then list[#list + 1] = d end end
    for i, d in ipairs(list) do
        local b = W.boardBtns[i]
        if not b then
            b = UI.Btn(W, 124, 24, "", function(self) ns.ShowBoard(self.key, nil, true) end)
            b:SetPoint("TOPLEFT", 12 + (i - 1) * 129, -36)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(16, 16)
            b.icon:SetPoint("LEFT", 5, 0)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            W.boardBtns[i] = b
        end
        b.key = d.key
        b.icon:SetTexture(d.icon)
        b.t:SetText(d.name .. (Net.IsOpen(d.key) and " |cff66ff66on|r" or ""))
        b:Lit(d.key == cur)
        b:Show()
    end
    for i = #list + 1, #W.boardBtns do W.boardBtns[i]:Hide() end
    return list
end

function Refresh()
    if not (W and W:IsShown()) then return end
    local list = Tabs()
    if not (cur and BY[cur] and On(BY[cur])) then cur = list[1] and list[1].key end
    local def = cur and BY[cur]
    if not def then W:Hide() return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    local m = mode[cur]
    for i, t in ipairs(W.modeBtns) do
        local d = #def.modes > 1 and def.modes[i]
        t:SetShown(d and true or false)
        if d then t.key = d[1] t.t:SetText(d[2]) t:Lit(d[1] == m) end
    end
    local bell = Net.BellOn(cur)
    W.bell:SetShown(def.bell ~= nil and m == def.modes[1][1])
    W.bell.t:SetText(bell and "Alert is on" or "Tell me when...")
    W.bell:Lit(bell ~= nil)
    for _, p in pairs(panels) do p:Hide() end
    local can, why = true, nil
    if def.can and def.can[m] then can, why = def.can[m]() end
    local y = -96
    if can and def.build[m] then
        local p = panels[cur .. m]
        if not p then
            p = CreateFrame("Frame", nil, W)
            p:SetPoint("TOPLEFT", 12, -96)
            p:SetPoint("TOPRIGHT", -12, -96)
            p.h = def.build[m](p, UI) or 30
            p:SetHeight(p.h)
            panels[cur .. m] = p
        end
        if def.update and def.update[m] then def.update[m](p) end
        p:Show()
        y = y - p.h - 4
    end
    local st = STATUS[Net.Status()]
    local show = st and (m == def.modes[1][1] or Net.IsOpen(cur))
    W.note:SetShown(show and true or false)
    if show then
        W.note:SetText("|cffff9933" .. st .. "|r")
        W.note:ClearAllPoints()
        W.note:SetPoint("TOPLEFT", 14, y)
        y = y - 18
    end
    W.scroll:ClearAllPoints()
    W.scroll:SetPoint("TOPLEFT", 12, y)
    W.scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    local rows, empty = {}, why
    if can then rows, empty = def.rows[m]() end
    for i, d in ipairs(rows) do SetRow(i, d) end
    for i = #rows + 1, #W.rows do W.rows[i]:Hide() end
    W.empty:SetText(#rows == 0 and (empty or "Nobody right now.") or "")
    W.body:SetHeight(math.max(80, #rows * ROW + 6))
    W.foot:SetText(def.foot and def.foot[m] or "")
end

function ns.BoardRefresh(kind) if not kind or kind == cur then Refresh() elseif W and W:IsShown() then Tabs() end end
function ns.ShowBoard(key, m, stay)
    if not ns.GetDB() then return end
    if not W then Build() end
    local def = key and BY[key]
    if key and not (def and On(def)) then ns.P("that board's module is off: switch it on in /ugly > Modules.") return end
    if W:IsShown() and not stay and (not key or key == cur) and (not m or m == mode[cur]) then W:Hide() return end
    if key then
        if cur and cur ~= key then Net.Watch(cur, false) end
        cur = key
        W.scroll:SetVerticalScroll(0)
    end
    if m then mode[cur] = m end
    W:Show()
    W:Raise()
    Refresh()
    if cur and W:IsShown() then Net.Watch(cur, true) Refresh() end
end

---------------------------------------------------------------------------
-- something happened: a chat line and a sound, and a popup when there's something to decide
---------------------------------------------------------------------------
local function Sound()
    local s = ns.Sub("net")
    if s.sound == false then return end
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960, "Master")
end
function ns.BoardAlert(kind, m, text)
    ns.P(text)
    Sound()
    if not InCombatLockdown() and ns.Banner and BY[kind] then ns.Banner(BY[kind].name:upper(), 1, 0.82, 0.2, (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
end
StaticPopupDialogs["UGLYUI_BOARD"] = {
    text = "%s",
    button1 = "Yes", button2 = "No",
    timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    OnShow = function(self, data)
        data = data or self.data
        if not data then return end
        for i, t in ipairs({ data.yes, data.no }) do
            local b = self["button" .. i] or (self.GetButton and self:GetButton(i))
            if b and t then b:SetText(t) end
        end
    end,
    OnAccept = function(_, data) if data and data.onYes then data.onYes() ns.BoardRefresh() end end,
    OnCancel = function(_, data, why) if data and data.onNo and why == "clicked" then data.onNo() ns.BoardRefresh() end end,
}
-- ask = { text, yes, no, onYes, onNo }. In a fight, or with popups off, it's a chat line: the window has the same buttons.
function ns.BoardAsk(kind, m, ask)
    Sound()
    ns.P((ask.text:gsub("\n+", " ")))
    if ns.Sub("net").popup == false or InCombatLockdown() then return end
    if StaticPopup_Visible and StaticPopup_Visible("UGLYUI_BOARD") then return end   -- one at a time; the rest wait in the window
    StaticPopup_Show("UGLYUI_BOARD", ask.text, nil, ask)
end

SLASH_UGLYUIBOARD1 = "/uboard"
SlashCmdList.UGLYUIBOARD = function() ns.ShowBoard() end
