-- UglyUI - Uggo, the helper bot
-- A little scrap-metal robot in a panel with a speech bubble. He keeps it to ONE short message at a time:
--   * "What now?"  - the best 2-3 things to do right now for where you are (out questing, in town, in a dungeon),
--                    closest first; click again for the next few. Plus This zone / Town / Dungeons lists.
--   * Ask box      - type a question in plain words; he answers from a built-in list (UggoData.lua)
--   * First-time tips - one line the first time you meet a vendor, mailbox, flight master, die, etc.
--   * Nudges       - bags full, gear breaking, quest finished, new spells at the trainer (with cooldowns)
-- No internet, no real AI: WoW addons can't go online. He never makes things up - when he doesn't know,
-- he says so. In combat he only shows live calls (what to press, AoE, cooldowns, debuffs) - no chatter.
-- /uggo [question]
-- Since Dec 2026 Uggo is his own addon, Ugly Uggo AI (folder UggoAI). It needs UglyUI, which loads it like a module.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "uggo",
    defaults = {
        enabled   = true,
        chat      = "normal",   -- "quiet" (only when asked), "normal", "chatty" (also offers a next step now and then)
        firstTips = true,       -- one-line tips the first time you meet something new
        sounds    = true,
        minimized = false,
        toolbar   = false,      -- the old quick-access buttons under his face (now the "Quick access" chat tab)
        hidden    = false,
        seen      = {},         -- [tip id] = true: first-time tips already shown
        trainedAt = 0,          -- the level you last visited your class trainer at
        point     = nil,        -- nil: sits right on top of the chat window; set once you drag him
        dungeons  = true,       -- tell me when a dungeon opens up at my level, and about attunements
        told      = {},         -- [dungeon or tip] = true: already said
        combatCalls = true,     -- in combat: what to press next, AoE, cooldowns, debuffs (Shaman, Rogue)
        newQuests = true,       -- explain each quest you pick up: what it wants, where, skippable or not
        logMissed = true,       -- write down questions he can't answer (UggoTrainingDB, its own small file)
        trainHint = true,       -- ask players to send that file to Ugly Shammy on CurseForge now and then
        shareAskedAt = 0,       -- time() he last asked a linked player to send their files
    },
}
ns.RegisterModule(M)

local MEDIA = "Interface\\AddOns\\UggoAI\\media\\"
local FACE, BLINK, TALK = MEDIA .. "Uggo", MEDIA .. "UggoBlink", MEDIA .. "UggoTalk"
local CLASS = select(2, UnitClass("player"))
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Try(fn, ...) if type(fn) == "function" then return pcall(fn, ...) end end
-- WoW Forever's client can hand addons "secret" numbers that can't be used in math (cooldowns, positions...):
-- treat those as unknown instead of breaking
local function N(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if canaccessvalue and not canaccessvalue(v) then return nil end
    return v
end
local function Slash(key, arg) local f = SlashCmdList and SlashCmdList[key] if f then pcall(f, arg or "") return true end end

---------------------------------------------------------------------------
-- Buttons Uggo can offer
---------------------------------------------------------------------------
local function QuestsReady()
    local out = {}
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
    for _, q in ipairs(I and I.quests or {}) do if q.done then out[#out + 1] = q end end
    return out
end

local ACT = {
    map       = { "Open map", function() if ToggleWorldMap then ToggleWorldMap() end end },
    bags      = { "Open bags", function() if ToggleAllBags then ToggleAllBags() elseif OpenAllBags then OpenAllBags() end end },
    fill      = { "Fill my bars", function() if ns.FillBars then ns.FillBars(true) end end },
    talents   = { "Open talents", function()
        if ns.ToggleTalents then ns.ToggleTalents(true) elseif ToggleTalentFrame then ToggleTalentFrame() end end },
    questlog  = { "Open quest log", function() if ToggleQuestLog then ToggleQuestLog() end end },
    skiplist  = { "Open skip list", function()
        if ToggleQuestLog then ToggleQuestLog() end
        C_Timer.After(0.3, function() if ns.QuestSkipPanelToggle then ns.QuestSkipPanelToggle() end end) end },
    turnin    = { "Point the arrow", function()
        local q = QuestsReady()[1]
        if q and ns.ArrowSetQuest then ns.ArrowSetQuest(q.id) end end },
    gearcheck = { "Gear check", function() Slash("UGLYUICHECK", "") end },
    rotation  = { "What to press", function() Slash("UGLYUIROTATION", "") end },
    goals     = { "Open goals", function() Slash("UGLYUIGOALS", "") end },
    games     = { "Play a game", function() Slash("UGLYUIGAMES", "") end },
    config    = { "Open settings", function() Slash("UGLYUI", "") end },
    zone      = { "Point the arrow", function()
        local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
        local z = I and I.focus
        if z and ns.ArrowSetQuest then
            for _, q in ipairs(I.quests or {}) do if q.zone == z and not q.done then ns.ArrowSetQuest(q.id) return end end
        end
    end },
}

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local U = CreateFrame("Frame", "UglyUIUggo", UIParent)
U:SetSize(390, 100)
U:SetFrameStrata("MEDIUM")
U:SetClampedToScreen(true)
U:SetMovable(true)
U:Hide()

local HDR = 0    -- no drag bar any more: drag Uggo himself (the bar is kept hidden for anything that still points at it)
U.hdr = CreateFrame("Frame", nil, U)
U.hdr:SetPoint("BOTTOMLEFT")      -- drag bar along his bottom edge; everything else stacks above it
U.hdr:SetPoint("BOTTOMRIGHT")
U.hdr:SetHeight(1)
U.hdr:Hide()
U.hdr:EnableMouse(true)
U.hdr:RegisterForDrag("LeftButton")
U.hdr.edge = U.hdr:CreateTexture(nil, "BACKGROUND", nil, -2)
U.hdr.edge:SetAllPoints()
U.hdr.bg = U.hdr:CreateTexture(nil, "BACKGROUND", nil, -1)
U.hdr.bg:SetPoint("TOPLEFT", 1, -1)
U.hdr.bg:SetPoint("BOTTOMRIGHT", -1, 1)
U.hdr.grip = U.hdr:CreateFontString(nil, "OVERLAY")
U.hdr.grip:SetFont(font, 10, "OUTLINE")
U.hdr.grip:SetPoint("CENTER", 0, 0)
U.hdr.grip:SetText(":::::  drag  :::::")
U.hdr.grip:SetTextColor(0.55, 0.55, 0.6)

U.face = CreateFrame("Button", nil, U)
U.face:SetSize(84, 84)
U.face:SetPoint("BOTTOMLEFT", 0, HDR + 2)
U.face:RegisterForClicks("LeftButtonUp", "RightButtonUp")
U.face:RegisterForDrag("LeftButton")
U.face.tex = U.face:CreateTexture(nil, "ARTWORK")
U.face.tex:SetAllPoints()
U.face.tex:SetTexture(FACE)

-- quick-access toolbar under his face: the UglyUI windows people open most
local function Run(key, arg, module)
    if not Slash(key, arg) then ns.P(module .. " is turned off - switch it on in /ugly > Modules.") end
end
local TOOLS = {
    { "Settings", "Trade_Engineering", "/ugly", function() Run("UGLYUI", "", "UglyUI") end },
    { "Gear check", "INV_Chest_Chain_05", "/ucheck", function() Run("UGLYUICHECK", "", "Gear & upgrades") end },
    { "Quest log", "INV_Misc_Book_08", "L", function() if ToggleQuestLog then ToggleQuestLog() end end },
    { "Talents", "Ability_Marksmanship", "N", function()
        if ns.ToggleTalents then ns.ToggleTalents(true) elseif ToggleTalentFrame then ToggleTalentFrame() end end },
    { "Group radar", "INV_Misc_GroupNeedMore", "/ugr", function() Run("UGLYUIRADAR", "", "Quest tracker") end },
    { "Damage meter", "Ability_DualWield", "/umeter", function() Run("UGLYUIMETER", "", "Damage meter") end },
    { "Goals", "INV_Misc_Book_09", "/ugoals", function() Run("UGLYUIGOALS", "", "Goals") end },
    { "What to press", "INV_Misc_Book_07", "/urot", function() Run("UGLYUIROTATION", "", "Rotation helper") end },
    { "Games", "Spell_Fire_Volcano", "/ugames", function() Run("UGLYUIGAMES", "", "Games") end },
    { "Bags", "INV_Misc_Bag_08", "B", function()
        if ns.ShowBags then ns.ShowBags() elseif ToggleAllBags then ToggleAllBags() end end },
    { "World map", "INV_Misc_Map02", "M", function() if ToggleWorldMap then ToggleWorldMap() end end },
    { "Crafting helper", "Trade_LeatherWorking", "/ucraft", function() Run("UGLYUICRAFT", "", "Crafting") end },
    { "Macros", "INV_Misc_Book_11", "/ugly > Macros", function()
        if ns.OpenConfigTab then ns.OpenConfigTab("Macros") else Run("UGLYUI", "", "UglyUI") end end },
}
local TOOL, TGAP, TCOLS = 24, 2, 13   -- one row, right under the drag bar
U.tools = CreateFrame("Frame", nil, U)
U.tools:SetSize(TCOLS * TOOL + (TCOLS - 1) * TGAP, math.ceil(#TOOLS / TCOLS) * (TOOL + TGAP) - TGAP)
U.tools.btns = {}
for i, t in ipairs(TOOLS) do
    local b = CreateFrame("Button", nil, U.tools)
    b:SetSize(TOOL, TOOL)
    b:SetPoint("TOPLEFT", ((i - 1) % TCOLS) * (TOOL + TGAP), -math.floor((i - 1) / TCOLS) * (TOOL + TGAP))
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", -1, 1)
    b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\Icons\\" .. t[2])
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function() Try(t[4]) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t[1])
        GameTooltip:AddLine(t[3], 0.7, 0.7, 0.75)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    U.tools.btns[i] = b
end

U.bubble = CreateFrame("Frame", nil, U)
U.bubble:SetPoint("BOTTOMLEFT", U.face, "BOTTOMRIGHT", 6, 0)   -- bottom stays put, a long answer grows upward
U.bubble:SetWidth(300)
U.bubble.edge = U.bubble:CreateTexture(nil, "BACKGROUND", nil, -2)
U.bubble.edge:SetAllPoints()
U.bubble.bg = U.bubble:CreateTexture(nil, "BACKGROUND", nil, -1)
U.bubble.bg:SetPoint("TOPLEFT", 2, -2)
U.bubble.bg:SetPoint("BOTTOMRIGHT", -2, 2)
U.tail = U.bubble:CreateTexture(nil, "BACKGROUND", nil, -2)   -- the little point toward Uggo
U.tail:SetSize(10, 10)
U.tail:SetPoint("RIGHT", U.bubble, "BOTTOMLEFT", 2, 42)
U.tail:SetRotation(math.pi / 4)

U.name = U.hdr:CreateFontString(nil, "OVERLAY")
U.name:SetFont(font, 11, "OUTLINE")
U.name:SetPoint("LEFT", 8, 0)
U.name:SetText("UGGO")
U.close = CreateFrame("Button", nil, U.bubble)
U.close:SetSize(16, 16)
U.close:SetPoint("TOPRIGHT", U.bubble, "TOPRIGHT", -6, -5)
U.close.t = U.close:CreateFontString(nil, "OVERLAY")
U.close.t:SetFont(font, 12, "OUTLINE")
U.close.t:SetPoint("CENTER")
U.close.t:SetText("x")
U.mini = CreateFrame("Button", nil, U.bubble)
U.mini:SetSize(16, 16)
U.mini:SetPoint("RIGHT", U.close, "LEFT", -2, 0)
U.mini.t = U.mini:CreateFontString(nil, "OVERLAY")
U.mini.t:SetFont(font, 14, "OUTLINE")
U.mini.t:SetPoint("CENTER", 0, 2)
U.mini.t:SetText("_")

U.text = U.bubble:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
U.text:SetPoint("TOPLEFT", 12, -10)
U.text:SetWidth(256)   -- leaves room for the _ and x in the corner
U.text:SetJustifyH("LEFT")
U.text:SetSpacing(2)

U.btns = {}
for i = 1, 2 do
    local b = CreateFrame("Button", nil, U.bubble, "UIPanelButtonTemplate")
    b:SetSize(116, 20)
    b:Hide()
    U.btns[i] = b
end

-- ask row
U.ask = CreateFrame("EditBox", nil, U.bubble, "InputBoxTemplate")
U.ask:SetSize(268, 20)
U.ask:SetAutoFocus(false)
U.ask:SetMaxLetters(120)
U.ask.hint = U.ask:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
U.ask.hint:SetPoint("LEFT", 2, 0)
U.ask.hint:SetText("Ask me something...")
local function QuickBtn(text, w, tip)
    local b = CreateFrame("Button", nil, U.bubble, "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    b:SetText(text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(text)
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end
U.now = QuickBtn("What now?", 78, "The best few things to do right now, for where you are. Click again for the next few.")
U.zoneBtn = QuickBtn("This zone", 68, "Your quests around here, closest first, with how far each one is.")
U.townBtn = QuickBtn("Town", 52, "Errands for next time you're in town: trainer, repairs, mail, things worth auctioning, quests to hand in.")
U.dunBtn = QuickBtn("Dungeons", 72, "Dungeons that fit your level and how many of their quests you have.")
U.quick = { U.now, U.zoneBtn, U.townBtn, U.dunBtn }

-- minimized: just his head, bouncing when he has something to say
local H = CreateFrame("Button", "UglyUIUggoHead", UIParent)
H:SetSize(46, 46)
H:SetFrameStrata("MEDIUM")
H:SetClampedToScreen(true)
H:SetMovable(true)
H:RegisterForDrag("LeftButton")
H:RegisterForClicks("LeftButtonUp", "RightButtonUp")
H:Hide()
H.tex = H:CreateTexture(nil, "ARTWORK")
H.tex:SetAllPoints()
H.tex:SetTexture(FACE)
H.badge = H:CreateFontString(nil, "OVERLAY")
H.badge:SetFont(font, 18, "OUTLINE")
H.badge:SetPoint("TOPRIGHT", 4, 4)
H.badge:SetTextColor(1, 0.82, 0)
H.badge:SetText("!")
H.badge:Hide()

---------------------------------------------------------------------------
-- Talking: one message at a time, typed out, mouth moving
---------------------------------------------------------------------------
local cur = { full = "", shown = 0, acts = nil }
local pending          -- a message waiting for combat to end (or for you to open him)
local lastSaid = {}    -- [key] = time, for nudge cooldowns

local function Layout()
    local h = 9 + math.max(14, U.text:GetStringHeight()) + 8
    local nb = 0
    for i, b in ipairs(U.btns) do
        if b:IsShown() then
            nb = nb + 1
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", U.bubble, "TOPLEFT", 10 + (i - 1) * 122, -h)
        end
    end
    if nb > 0 then h = h + 24 end
    U.ask:ClearAllPoints()
    U.ask:SetPoint("TOPLEFT", U.bubble, "TOPLEFT", 16, -h - 2)
    h = h + 26
    local x = 10
    for _, b in ipairs(U.quick) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", U.bubble, "TOPLEFT", x, -h)
        x = x + b:GetWidth() + 4
    end
    h = h + 28
    U.bubble:SetHeight(h)
    -- from the bottom up: drag bar, quick buttons, then Uggo and his bubble
    local base = HDR + 2
    local showTools = not db or db.uggo.toolbar ~= false
    U.tools:SetShown(showTools)
    if showTools then
        U.tools:ClearAllPoints()
        U.tools:SetPoint("BOTTOMLEFT", U, "BOTTOMLEFT", 4, base + 1)
        base = base + 1 + TOOL + 3
    end
    U.face:ClearAllPoints()
    U.face:SetPoint("BOTTOMLEFT", 0, base)
    U:SetHeight(base + math.max(84, h) + 2)
end

-- a rounded rectangle from four circle corners and two crossing bars (all opaque, so the overlaps don't show)
local function RoundRect(f, sub, inset, R)
    local parts = {}
    for _, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local t = ns.MaskedTex(f, "BACKGROUND", "circle", sub)
        t:SetSize(R * 2, R * 2)
        t:SetPoint(pt, f, pt, pt:find("LEFT") and inset or -inset, pt:find("TOP") and -inset or inset)
        parts[#parts + 1] = t
    end
    local h = f:CreateTexture(nil, "BACKGROUND", nil, sub)
    h:SetPoint("TOPLEFT", inset + R, -inset) h:SetPoint("BOTTOMRIGHT", -(inset + R), inset)
    local v = f:CreateTexture(nil, "BACKGROUND", nil, sub)
    v:SetPoint("TOPLEFT", inset, -(inset + R)) v:SetPoint("BOTTOMRIGHT", -inset, inset + R)
    parts[#parts + 1] = h
    parts[#parts + 1] = v
    return parts
end

local function Paint()
    local r, g, b = ns.BorderRGB()
    U.tail:SetColorTexture(r, g, b, 1)
    if ns.MaskedTex then
        if not U.bubble.round then
            U.bubble.round = { edge = RoundRect(U.bubble, -3, 0, 14), fill = RoundRect(U.bubble, -1, 2, 12) }
            U.bubble.edge:Hide()
            U.bubble.bg:Hide()
            if U.bubble.SetBackdrop then U.bubble:SetBackdrop(nil) end
        end
        for _, t in ipairs(U.bubble.round.edge) do t:SetColorTexture(r, g, b, 1) end
        for _, t in ipairs(U.bubble.round.fill) do t:SetColorTexture(0.03, 0.03, 0.05, 1) end
    else
        U.bubble.edge:SetColorTexture(r, g, b, 0.95)
        U.bubble.bg:SetColorTexture(0.03, 0.03, 0.05, 0.94)
    end
    U.hdr.edge:SetColorTexture(r, g, b, 0.95)
    U.hdr.bg:SetColorTexture(0.08, 0.08, 0.11, 0.96)
    for _, btn in ipairs(U.tools.btns) do btn.edge:SetColorTexture(r, g, b, 0.9) end
    U.name:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
end

local function SetActs(acts)
    for i, b in ipairs(U.btns) do
        local a = acts and acts[i]
        if type(a) == "string" then a = ACT[a] end
        if a then
            b:SetText(a[1])
            b:SetScript("OnClick", function() Try(a[2]) end)
            b:Show()
        else
            b:Hide()
        end
    end
end

local function Open()
    db.uggo.hidden, db.uggo.minimized = false, false
    H:Hide()
    H.badge:Hide()
    U:Show()
    Paint()
    Layout()
end

local function Minimize()
    db.uggo.minimized = true
    U:Hide()
    H:ClearAllPoints()
    H:SetPoint("TOPLEFT", U.face, "TOPLEFT", 0, 0)
    H:Show()
end

local function Speak(msg, acts)
    cur.full, cur.shown, cur.acts = msg or "", 0, acts
    U.text:SetText("")
    SetActs(nil)
    U.text:SetText(cur.full)   -- measure the full size first so the bubble doesn't jump while typing
    Layout()
    U.text:SetText("")
    if db.uggo.sounds then pcall(PlaySound, 856) end
end

-- the one way anything gets said
-- opts.key   - cooldown key;  opts.every - seconds before the same key may speak again
-- opts.urgent - may speak in combat (death help)
-- A message doesn't hang around once it's out of date:
-- opts.valid - function: while it returns true the message stays (bags still full, bank still open...)
-- opts.keys  - What now? picks shown: the message goes once none of them apply any more
-- opts.tag   - first-time tip for a window (MERCHANT_SHOW...): goes when that window closes
-- opts.life  - seconds before it goes anyway (default 90, or 5 minutes for things you asked for)
local function Say(msg, acts, opts)
    if not (db and db.uggo.enabled) or db.uggo.hidden then return end
    opts = opts or {}
    if opts.key then
        local t = lastSaid[opts.key]
        if t and opts.every and GetTime() - t < opts.every then return end
        lastSaid[opts.key] = GetTime()
    end
    if InCombatLockdown() and not opts.urgent then
        pending = { msg, acts }
        return
    end
    if db.uggo.minimized and not opts.open then
        pending = { msg, acts }
        H.badge:Show()
        H.bounce = 0
        return
    end
    Open()
    Speak(msg, acts)
    cur.idle, cur.valid, cur.keys, cur.tag = false, opts.valid, opts.keys, opts.tag
    cur.expire = GetTime() + (opts.life or (opts.open and 300 or 90))
end
ns.UggoSay = function(msg) Say(msg, nil, { open = true }) end

-- back to a quiet hint once the message is out of date
local IDLE = "|cff9a9aa6Click What now? any time - or ask me something.|r"
local function Idle()
    cur.full, cur.shown, cur.acts = IDLE, #IDLE, nil
    cur.idle, cur.valid, cur.keys, cur.tag = true, nil, nil, nil
    U.text:SetText(IDLE)
    SetActs(nil)
    Layout()
end

-- typing + blinking
local tick, blinkAt, blinking = 0, GetTime() + 3, false
U:SetScript("OnUpdate", function(_, dt)
    tick = tick + dt
    local now = GetTime()
    if cur.shown < #cur.full then
        cur.shown = math.min(#cur.full, cur.shown + math.max(1, math.floor(dt * 75)))
        -- don't split a multi-byte letter
        while cur.shown < #cur.full and cur.full:byte(cur.shown + 1) and cur.full:byte(cur.shown + 1) >= 128
              and cur.full:byte(cur.shown + 1) < 192 do cur.shown = cur.shown + 1 end
        U.text:SetText(cur.full:sub(1, cur.shown))
        U.face.tex:SetTexture((math.floor(tick * 8) % 2 == 0) and TALK or FACE)
        if cur.shown >= #cur.full then
            U.face.tex:SetTexture(FACE)
            SetActs(cur.acts)
            Layout()
        end
        return
    end
    if blinking and now > blinkAt then
        blinking = false
        U.face.tex:SetTexture(FACE)
        blinkAt = now + 2.5 + math.random() * 4
    elseif not blinking and now > blinkAt then
        blinking = true
        U.face.tex:SetTexture(BLINK)
        blinkAt = now + 0.14
    end
end)

H:SetScript("OnUpdate", function(self, dt)
    if not self.badge:IsShown() then
        if self.moved then self.moved = nil self.tex:ClearAllPoints() self.tex:SetAllPoints() end
        return
    end
    self.moved = true
    self.bounce = (self.bounce or 0) + dt
    local y = math.abs(math.sin(self.bounce * 5)) * 6
    self.tex:ClearAllPoints()
    self.tex:SetPoint("TOPLEFT", 0, y)
    self.tex:SetPoint("BOTTOMRIGHT", 0, y)
end)

---------------------------------------------------------------------------
-- What's going on with you
---------------------------------------------------------------------------
local function FreeBagSlots()
    local free, total = 0, 0
    for bag = 0, 4 do
        local f, n
        if C_Container and C_Container.GetContainerNumFreeSlots then
            f = N(C_Container.GetContainerNumFreeSlots(bag))
            n = N(C_Container.GetContainerNumSlots(bag))
        elseif GetContainerNumFreeSlots then
            f, n = N(GetContainerNumFreeSlots(bag)), N(GetContainerNumSlots(bag))
        end
        free, total = free + (f or 0), total + (n or 0)
    end
    return free, total
end

local function LowestDurability()
    local low
    for slot = 1, 18 do
        local c, m = GetInventoryItemDurability(slot)
        c, m = N(c), N(m)
        if c and m and m > 0 then
            local r = c / m
            if not low or r < low then low = r end
        end
    end
    return low
end

local function TalentPoints()
    local n
    if UnitCharacterPoints then n = UnitCharacterPoints("player") end
    if not n and GetUnspentTalentPoints then n = GetUnspentTalentPoints() end
    return tonumber(n) or 0
end

local function KnowsSpell(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, i = pcall(C_Spell.GetSpellInfo, name)
        if ok and i then return true end
    end
    if GetSpellInfo then return GetSpellInfo(name) ~= nil end
end

local function TrainerDue()
    local lvl = UnitLevel("player") or 1
    local due = lvl - (lvl % 2)
    return lvl >= 2 and (db.uggo.trainedAt or 0) < due, lvl
end

local function DNorm(n)
    n = (n or ""):lower():gsub("^sm:", "scarlet monastery "):gsub("^the ", ""):gsub("stormwind ", "")
    return (n:gsub("[^%a]", ""))
end
local HORDE_ONLY = { ["Ragefire Chasm"] = true, ["Ruins of Lordaeron"] = true }
local ALLY_ONLY = { ["The Stockade"] = true }

-- how many quests in your log sit under this dungeon's header
local function DungeonQuests(name)
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
    if not I then return 0 end
    local key, n = DNorm(name), 0
    for _, z in ipairs(I.zones or {}) do
        local k = DNorm(z.name)
        if k == key or (#k >= 6 and key:find(k, 1, true)) then n = n + (z.n or 0) end
    end
    return n
end

---------------------------------------------------------------------------
-- Where things are: quest spots on the map you're on, in yards from you
---------------------------------------------------------------------------
local function PlayerMap() return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") end

local function Yards(map, x1, y1, x2, y2)
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok1, _, a = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x1, y1))
        local ok2, _, b = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x2, y2))
        if ok1 and ok2 and a and b and a.GetXY then
            local ax, ay = a:GetXY()
            local bx, by = b:GetXY()
            ax, ay, bx, by = N(ax), N(ay), N(bx), N(by)
            if not (ax and ay and bx and by) then return nil end
            return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
        end
    end
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) * 1000   -- rough: a zone is about 1000 yards across
end

-- [questID] = yards to its spot on this map (objective area, or where you hand it in once it's done)
local function QuestSpots()
    local out = {}
    local map = PlayerMap()
    if not (map and C_QuestLog and C_QuestLog.GetQuestsOnMap and C_Map.GetPlayerMapPosition) then return out end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return out end
    local px, py = pos:GetXY()
    px, py = N(px), N(py)
    if not (px and py) then return out end
    local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
    for _, s in ipairs(ok and type(list) == "table" and list or {}) do
        local sx, sy = N(s.x), N(s.y)
        if s.questID and sx and sy then
            local d = Yards(map, px, py, sx, sy)
            if d and (not out[s.questID] or d < out[s.questID]) then out[s.questID] = d end
        end
    end
    return out
end

local NEAR = 700   -- yards: "close enough to go do it now"

local function MapName(m)
    local i = m and m ~= 0 and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    return i and i.name
end

-- the zone you hand a finished quest in (its log header is where you got it, which can be somewhere else)
local function TurnInWhere(q)
    if C_QuestLog.GetQuestUiMapID then
        local ok, m = pcall(C_QuestLog.GetQuestUiMapID, q.id)
        local n = ok and MapName(m)
        if n then return n end
    end
    local E = db and ns.GetDB().quests and ns.GetDB().quests.enders_db
    local e = E and E[q.id]
    return e and MapName(e.m)
end

local function YardsText(d)
    if not d then return "" end
    if d < 60 then return "right here" end
    return ("~%d yd"):format(math.floor(d / 10 + 0.5) * 10)
end

-- your world-map pin: "45, 62 in Elwynn Forest"
local function PinText()
    local m, x, y = ns.ArrowPinSpot and ns.ArrowPinSpot()
    if not m then return nil end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    return ("%d, %d in %s"):format(math.floor(x * 100 + 0.5), math.floor(y * 100 + 0.5), info and info.name or "that map")
end
local PIN_ACT = { "Point at my pin", function() if ns.ArrowPointPin then ns.ArrowPointPin() end end }

---------------------------------------------------------------------------
-- Cozy Sleeping Bag guide: the chain is hidden (no map markers), so Uggo pins each step for you.
-- Spots from Ben's guide (Wowhead / Mobalytics, Dec 2026). Quest ids from QuestImportant (the chain's group).
---------------------------------------------------------------------------
local SB_IDS = { 79007, 79008, 79192, 79974, 79975, 79976, 79980, 80001 }
local SB = {
    { t = "...and that note you found", lvl = 14,
      start = { A = { "Westfall", 37.4, 50.7, "Click the Burned-Out Remains at Alexston Farmstead to start it." },
                H = { "The Barrens", 46.3, 73.9, "Click the Burned-Out Remains south of Camp Taurajo to start it." } },
      fin   = { A = { "The Barrens", 46.3, 73.9, "Hand it in at the burned tower south of Camp Taurajo (yes, the Horde side), then take Stepping Stones." },
                H = { "Westfall", 37.4, 50.7, "Hand it in at the wrecked cart at Alexston Farmstead (yes, the Alliance side), then take Stepping Stones." } } },
    { t = "Stepping Stones", fin = { "Stonetalon Mountains", 40.6, 52.4, "Click the Pocket Litter at the abandoned camp." } },
    { t = "Scramble", fin = { "Stonetalon Mountains", 39.6, 49.8, "Click the Mound of Dirt just north of the camp - it gives you Wet Job." } },
    { t = "Wet Job", fin = { "Loch Modan", 49.4, 12.9, "Click the Carved Eagle Figurine on Stonewrought Dam - it gives you Eagle's Fist." } },
    { t = "Eagle's Fist", fin = { "Hillsbrad Foothills", 87.3, 49.6, "On the Hillsbrad side of Thoradin's Wall, use the cart to climb up and click the hanging Messenger Bag." } },
    { t = "This Must Be the Place", fin = { "Hillsbrad Foothills", 87.3, 49.6, "Click the Hastily Rolled-Up Satchel below the messenger bag - that's your Cozy Sleeping Bag!" } },
}
local SB_MAPGUESS = { ["Westfall"] = 1436, ["The Barrens"] = 1413, ["Stonetalon Mountains"] = 1442, ["Loch Modan"] = 1432, ["Hillsbrad Foothills"] = 1424 }
local sbMap = {}
local function SBNorm(t) return (tostring(t or ""):lower():gsub("[^%a]", "")) end
local function SBMapID(name)
    if sbMap[name] ~= nil then return sbMap[name] or nil end
    local function is(id) local i = C_Map.GetMapInfo and C_Map.GetMapInfo(id) return i and i.name == name end
    local id = SB_MAPGUESS[name]
    if not (id and is(id)) then
        id = nil
        for m = 1, 3000 do
            local i = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
            if i and i.name == name and (not Enum or not Enum.UIMapType or i.mapType == Enum.UIMapType.Zone) then id = m break end
        end
    end
    sbMap[name] = id or false
    return id
end
local function SBStore()
    db = db or ns.GetDB()
    db.uggo.sbag = db.uggo.sbag or { done = {}, auto = true }
    return db.uggo.sbag
end
-- what's done / in your log, by quest title
local function SBState()
    local st, done, inlog = SBStore(), {}, {}
    for k in pairs(st.done) do done[k] = true end
    local isDone = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    for _, id in ipairs(SB_IDS) do
        local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
        if title and isDone and isDone(id) then done[SBNorm(title)] = true end
    end
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
    for _, q in ipairs(I and I.quests or {}) do inlog[SBNorm(q.title)] = q end
    local have = (GetItemCount and GetItemCount("Cozy Sleeping Bag") or 0) > 0
    return done, inlog, have
end
-- the step you're on: { idx, zone, x, y, what, title, started }
function ns.SleepingBagStep()
    local done, inlog, have = SBState()
    if have or done[SBNorm(SB[#SB].t)] then return { finished = true } end
    local fac = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
    -- a chain quest in your log wins (the latest one, if somehow more than one)
    for i = #SB, 1, -1 do
        local s = SB[i]
        local q = inlog[SBNorm(s.t)]
        if q then
            local fin = s.fin[fac] or s.fin
            return { idx = i, zone = fin[1], x = fin[2], y = fin[3], what = fin[4], title = s.t, started = true, ready = q.done }
        end
    end
    -- otherwise: the step after the last one you've handed in
    local last = 0
    for i, s in ipairs(SB) do if done[SBNorm(s.t)] then last = i end end
    for i, s in ipairs(SB) do
        local key = SBNorm(s.t)
        if i > last then
            if i == 1 then
                local st = s.start[fac]
                return { idx = 1, zone = st[1], x = st[2], y = st[3], what = st[4], title = s.t, started = false }
            end
            -- not picked up yet: it's handed out where the step before it ended
            local prev = SB[i - 1].fin[fac] or SB[i - 1].fin
            return { idx = i, zone = prev[1], x = prev[2], y = prev[3], what = ("Pick up %s here (where %s ended)."):format(s.t, SB[i - 1].t),
                     title = s.t, started = true }
        end
    end
    return { finished = true }
end
-- drop a map pin on the step and point the arrow at it; returns the step or nil
function ns.SleepingBagPin(quiet)
    local s = ns.SleepingBagStep()
    if not s or s.finished then return s end
    local m = SBMapID(s.zone)
    if m and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(m, s.x / 100, s.y / 100))
        if ok and ns.ArrowPointPin then ns.ArrowPointPin() end
        s.pinned = ok
    end
    if not quiet then
        ns.P(("Sleeping bag step %d/%d - %s: %s %s (%.1f, %.1f)%s"):format(s.idx, #SB, s.title, s.what, s.zone, s.x, s.y,
            s.pinned and " - pinned on your map." or ""))
    end
    SBStore().last = s.idx .. "|" .. s.zone .. s.x .. s.y
    return s
end
local function SBText(s)
    if s.finished then return "You've got the Cozy Sleeping Bag! Nap with it out in the world for up to 3% bonus XP." end
    return ("Sleeping bag, step %d of %d - %s: %s %s, %.1f %.1f."):format(s.idx, #SB, s.title, s.what, s.zone, s.x, s.y)
end
local SB_ACT = { "Pin it on my map", function()
    local s = ns.SleepingBagPin(true)
    if s and not s.finished then Say(SBText(s) .. (s.pinned and " Pinned - follow the arrow!" or "")) end
end }
-- new step (picked up or handed in): pin the next spot by itself
do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }) do pcall(ev.RegisterEvent, ev, e) end
    ev:SetScript("OnEvent", function(_, e, a1, a2)
        local qid = (e == "QUEST_ACCEPTED" and type(a2) == "number" and a2) or a1
        local isSB = false
        for _, id in ipairs(SB_IDS) do if id == qid then isSB = true end end
        local title = qid and C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
        if title then for _, s in ipairs(SB) do if SBNorm(s.t) == SBNorm(title) then isSB = true end end end
        if not isSB then return end
        if e == "QUEST_TURNED_IN" and title then SBStore().done[SBNorm(title)] = true end
        C_Timer.After(1, function()
            local st = SBStore()
            if st.auto == false then return end
            local s = ns.SleepingBagStep()
            if not s or s.finished then
                if s and s.finished then ns.P("Beep! Cozy Sleeping Bag chain done - enjoy the bonus XP.") end
                return
            end
            if st.last ~= (s.idx .. "|" .. s.zone .. s.x .. s.y) then ns.SleepingBagPin() end
        end)
    end)
end

local function PointAct(q, label)
    return { label or "Point the arrow", function() if ns.ArrowSetQuest then ns.ArrowSetQuest(q.id) end end }
end

local function HearthLeft()
    local s, d
    if C_Container and C_Container.GetItemCooldown then s, d = C_Container.GetItemCooldown(6948)
    elseif GetItemCooldown then s, d = GetItemCooldown(6948) end
    s, d = N(s), N(d)
    if not d then return 0 end
    if not s or s == 0 then return 0 end
    return math.max(0, s + d - GetTime())
end

local function HearthText()
    local left = HearthLeft()
    local home = GetBindLocation and GetBindLocation()
    if left <= 0 then return ("your hearthstone is ready%s"):format(home and (" (" .. home .. ")") or "") end
    return ("hearthstone ready in %d min"):format(math.ceil(left / 60))
end

-- things in your bags the Treasurer says are worth auctioning (it remembers prices from your scans)
local function AuctionWorthy()
    local out = {}
    if not ns.AHPrice then return out end
    local seen = {}
    for bag = 0, 4 do
        local n = (C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0
        for slot = 1, n do
            local id, count, bound
            if C_Container and C_Container.GetContainerItemInfo then
                local t = C_Container.GetContainerItemInfo(bag, slot)
                if t then id, count, bound = t.itemID, N(t.stackCount), t.isBound end
            end
            if id and not bound and not seen[id] then
                seen[id] = true
                local p = ns.AHPrice(id)
                local name, _, _, _, _, _, _, _, _, _, sell = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
                count = count or 1
                if p and name and p * 0.95 > (sell or 0) * 1.3 and p * count >= 2000 then
                    out[#out + 1] = { name = name, value = p * count }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.value > b.value end)
    return out
end

local function Money(c)
    c = math.floor(c or 0)
    local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or ("%dg"):format(g) end
    return ("%ds"):format(math.max(1, s))
end

local function Context()
    local inInst, kind = IsInInstance()
    if inInst and (kind == "party" or kind == "raid") then return "dungeon" end
    if IsResting and IsResting() then return "town" end
    return "field"
end

local function Here() return GetRealZoneText and GetRealZoneText() or "" end

-- dungeons at your level (from the gear check's list), with how many of their quests you have
local function DungeonsInRange()
    local lvl = UnitLevel("player") or 1
    local horde = UnitFactionGroup("player") == "Horde"
    local out = {}
    for _, d in ipairs(ns.GEAR_CHECK_INSTANCES or {}) do
        if not d[4] and lvl >= d[2] - 1 and lvl <= d[3] and not (horde and ALLY_ONLY[d[1]]) and not (not horde and HORDE_ONLY[d[1]]) then
            out[#out + 1] = { name = d[1], lo = d[2], hi = d[3], have = DungeonQuests(d[1]) }
        end
    end
    table.sort(out, function(a, b) if a.have ~= b.have then return a.have > b.have end return a.lo < b.lo end)
    return out
end

---------------------------------------------------------------------------
-- What now: a few picks that fit where you are, best first
---------------------------------------------------------------------------
-- each pick: { s = score, k = key, t = text, a = { actions } }
local function Picks(force)
    local P = {}
    local function Add(s, k, t, a) P[#P + 1] = { s = s, k = k, t = t, a = a } end
    local ctx = force or Context()
    local here = Here()

    -- urgent, anywhere
    if UnitIsDeadOrGhost("player") then
        Add(1000, "dead", "You're dead! Release, run your ghost back to your body (follow the minimap arrow) and click Resurrect.")
    end
    local free, total = FreeBagSlots()
    if total > 0 and free <= 1 then Add(950, "bagsfull", "Your bags are full - sell gray junk at any vendor (I sell it for you).", { "bags" })
    elseif total > 0 and free <= 4 then Add(ctx == "town" and 60 or 25, "bags", ("Only %d bag slot%s left - clear some out while you're near a vendor."):format(free, free == 1 and "" or "s"), { "bags" }) end
    local dur = LowestDurability()
    if dur and dur < 0.25 then Add(940, "repair", "Your gear is about to break - repair at a vendor with an anvil icon.")
    elseif dur and dur < 0.6 and ctx == "town" then Add(80, "repair", ("Your gear is at %d%% - repair while you're in town."):format(dur * 100)) end
    local tp = TalentPoints()
    if tp > 0 then Add(900, "talents", ("Spend your %d talent point%s - the glowing one is a good pick."):format(tp, tp == 1 and "" or "s"), { "talents" }) end
    if CLASS == "SHAMAN" and not InCombatLockdown() and GetWeaponEnchantInfo then
        local mh = GetWeaponEnchantInfo()
        local imbue = (KnowsSpell("Flametongue Weapon") and "Flametongue Weapon") or (KnowsSpell("Rockbiter Weapon") and "Rockbiter Weapon")
        if not mh and imbue then Add(880, "imbue", ("No weapon imbue! Put %s on before your next pull."):format(imbue)) end
    end
    if CLASS == "ROGUE" and KnowsSpell("Poisons") and GetWeaponEnchantInfo and not GetWeaponEnchantInfo() then
        Add(880, "poison", "No poison on your weapons - put one on from your bags before you fight.")
    end
    local myHp = (function()
        local c, m = N(UnitHealth("player")), N(UnitHealthMax("player"))
        return c and m and m > 0 and c / m or nil
    end)()
    if ctx ~= "dungeon" and not InCombatLockdown() and myHp and myHp < 0.5 then
        Add(700, "eat", "You're hurt - sit and eat before the next fight.")
    end
    -- the hidden Cozy Sleeping Bag chain
    if UnitLevel("player") >= 14 then
        local sb = ns.SleepingBagStep()
        if sb and not sb.finished and (sb.started or UnitLevel("player") <= 40) then
            Add(sb.started and 90 or 30, "sbag" .. sb.idx, SBText(sb), { SB_ACT })
        end
    end
    -- your map pin, when the arrow isn't already heading there
    local pin = PinText()
    if pin and not (ns.ArrowOnPin and ns.ArrowOnPin()) then
        Add(96, "pin", ("You dropped a pin at %s. Want the arrow to point there?"):format(pin), { PIN_ACT })
    end

    -- quests
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo() or {}
    local quests = I.quests or {}
    local spots = QuestSpots()
    local nearDone, farDone, farZones, doneXP = {}, {}, {}, 0
    local closest, nearly
    for _, q in ipairs(quests) do
        local d = spots[q.id]
        if q.done then
            doneXP = doneXP + (q.xp or 0)
            if d and d < NEAR then nearDone[#nearDone + 1] = { q = q, d = d }
            else
                farDone[#farDone + 1] = q
                local z = TurnInWhere(q)
                if z and not farZones[z] then farZones[z] = true farZones[#farZones + 1] = z end
            end
        elseif d and not (q.tag == 81 or q.tag == 62) then
            if not closest or d < closest.d then closest = { q = q, d = d } end
            if (q.frac or 0) >= 0.5 and (not nearly or d < nearly.d) then nearly = { q = q, d = d } end
        end
    end
    table.sort(nearDone, function(a, b) return a.d < b.d end)
    if nearDone[1] then
        local q, d = nearDone[1].q, nearDone[1].d
        Add(ctx == "dungeon" and 60 or 92, "turnin" .. q.id, ("Hand in \"%s\" - %s.%s"):format(q.title, YardsText(d),
            #nearDone > 1 and (" (%d more to hand in around here)"):format(#nearDone - 1) or ""), { PointAct(q) })
    end
    if ctx == "field" then
        if nearly then
            Add(85, "finish" .. nearly.q.id, ("Finish \"%s\" - %d%% done, %s."):format(nearly.q.title, math.floor(nearly.q.frac * 100), YardsText(nearly.d)),
                { PointAct(nearly.q) })
        end
        if closest and not (nearly and closest.q == nearly.q) then
            Add(70, "closest" .. closest.q.id, ("Closest quest: \"%s\" - %s."):format(closest.q.title, YardsText(closest.d)), { PointAct(closest.q) })
        end
        if not closest and I.focus and I.focus.name ~= here then
            Add(55, "focus", ("Nothing left to do around here - best XP now is %s (%d quest%s)."):format(I.focus.name, I.focus.n,
                I.focus.n == 1 and "" or "s"), { "zone", "map" })
        end
    end
    if #farDone > 0 then
        local where = {}
        for i = 1, math.min(3, #farZones) do where[#where + 1] = farZones[i] end
        local wtxt = #where > 0 and (" (in " .. table.concat(where, ", ") .. ")") or ""
        Add(ctx == "town" and 75 or 40, "farturnins", ("%d quest%s ready to hand in somewhere else%s - worth the trip when you head back; %s."):format(
            #farDone, #farDone == 1 and "" or "s", wtxt, HearthText()), { PointAct(farDone[1], "Point at one"), "questlog" })
    end

    -- leveling
    local xp, xpMax = N(UnitXP("player")) or 0, N(UnitXPMax("player")) or 1
    local need = xpMax - xp
    if doneXP > 0 and doneXP >= need and UnitLevel("player") < (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then
        Add(83, "ding", ("Your finished quests are worth about %d XP - turning them in levels you up (%d to go)."):format(doneXP, need))
    elseif xpMax > 0 and need / xpMax < 0.15 then
        Add(35, "close", ("Only %d XP to level %d!"):format(need, (UnitLevel("player") or 1) + 1))
    end
    local rested = GetXPExhaustion and N(GetXPExhaustion())
    if rested and rested > 0 and ctx == "field" then
        Add(15, "rested", ("You have %d rested XP - kills give double until it runs out."):format(rested))
    end

    -- town errands
    local due, lvl = TrainerDue()
    if due then Add(ctx == "town" and 90 or 30, "trainer", ("Visit your class trainer - you have new spells waiting%s."):format(
        ctx == "town" and "" or " (next time you're in town)")) end
    if HasNewMail and HasNewMail() then Add(ctx == "town" and 72 or 20, "mail", "You've got mail - check a mailbox (auction gold lands there).") end
    local worth = AuctionWorthy()
    if #worth > 0 then
        local names = {}
        for i = 1, math.min(2, #worth) do names[#names + 1] = ("%s (~%s)"):format(worth[i].name, Money(worth[i].value)) end
        Add(ctx == "town" and 68 or 18, "ah", "Worth selling at the auction house: " .. table.concat(names, ", ")
            .. (#worth > 2 and (" and %d more"):format(#worth - 2) or "") .. ".")
    end

    -- log housekeeping
    local inLog = #quests + #(I.skipped or {})
    local skip = #(I.hints or {})
    if inLog >= 35 and skip > 0 then
        Add(65, "skip", ("Your log is %d/40 - %d quest%s look skippable. Clear some out."):format(inLog, skip, skip == 1 and "" or "s"), { "skiplist" })
    elseif skip >= 5 then
        Add(22, "skip", ("%d quests in your log look skippable."):format(skip), { "skiplist" })
    end
    if #quests == 0 and ctx ~= "dungeon" then
        Add(50, "noquests", "No quests! Look for people with a yellow ! over their head and talk to them.")
    end

    -- dungeons
    if ctx == "dungeon" then
        local list = {}
        local key = DNorm(here)
        for _, q in ipairs(quests) do
            local k = DNorm(q.zone and q.zone.name or "")
            if k == key or (#k >= 6 and key:find(k, 1, true)) then list[#list + 1] = q end
        end
        if #list > 0 then
            local parts = {}
            for i = 1, math.min(4, #list) do
                local q = list[i]
                parts[#parts + 1] = q.done and (q.title .. " (done)") or ("%s (%d%%)"):format(q.title, math.floor((q.frac or 0) * 100))
            end
            Add(95, "dquests", "Your quests in here: " .. table.concat(parts, ", ") .. ".", { "questlog" })
        else
            Add(40, "dnoquests", "You have no quests for this dungeon - ask your group if someone can share one.")
        end
    else
        local dd = DungeonsInRange()
        if dd[1] and dd[1].have > 0 then
            Add(45, "dungeon" .. dd[1].name, ("%s fits your level (%d-%d) and you have %d of its quests - /ugr finds a group."):format(
                dd[1].name, dd[1].lo, dd[1].hi, dd[1].have))
        end
    end

    table.sort(P, function(a, b) return a.s > b.s end)
    return P
end

-- picks -> one message: up to three lines, the first pick's buttons
local shownAt, shownFrom, shownTop = 0, 1, nil
local function Compose(P, from, title, max)
    from, max = from or 1, max or 3
    if #P == 0 then return "Nothing pressing - you're all set. Keep questing, or click This zone for what's around you." end
    if P[1].s >= 900 then return P[1].t, P[1].a, { P[1].k } end   -- urgent: just that
    local lines = {}
    for i = from, math.min(#P, from + max - 1) do lines[#lines + 1] = "- " .. P[i].t end
    local acts = {}
    for i = from, math.min(#P, from + max - 1) do
        for _, a in ipairs(P[i].a or {}) do if #acts < 2 then acts[#acts + 1] = a end end
    end
    local keys = {}
    for i = from, math.min(#P, from + max - 1) do keys[#keys + 1] = P[i].k end
    local head = title or (from > 1 and "Also:" or nil)
    return (head and (head .. "\n") or "") .. table.concat(lines, "\n"), acts, keys
end

-- the single most useful thing(s) to do right now (msg, acts)
local function NextStep()
    local P = Picks()
    -- clicked again with nothing new on top: show the next few instead of repeating
    local from = 1
    if P[1] and P[1].k == shownTop and GetTime() - shownAt < 90 and #P > shownFrom + 2 then from = shownFrom + 3 end
    if from > #P then from = 1 end
    shownAt, shownFrom, shownTop = GetTime(), from, P[1] and P[1].k
    return Compose(P, from)
end
ns.UggoNextStep = NextStep

local function Safe(fn)
    local ok, msg, acts, keys = pcall(fn)
    if not ok then
        if ns.LogError then pcall(ns.LogError, "Uggo", tostring(msg)) end
        local where, what = tostring(msg):match("([%w_]+%.lua:%d+): (.*)")
        msg, acts = "Oops, something in my head broke: " .. (what or tostring(msg)) .. (where and (" [" .. where .. "]") or "")
            .. " - screenshot this for the dev!", nil
        keys = nil
    end
    Say(msg, acts, { open = true, keys = keys })
end

local function WhatNow() Safe(NextStep) end

-- "This zone": your quests here, closest first
local function ZoneReport()
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo() or {}
    local spots = QuestSpots()
    local here = Here()
    local list = {}
    for _, q in ipairs(I.quests or {}) do
        local d = spots[q.id]
        if d or (q.zone and q.zone.name == here) then list[#list + 1] = { q = q, d = d or 99999 } end
    end
    table.sort(list, function(a, b)
        if a.q.done ~= b.q.done then return a.q.done end
        return a.d < b.d
    end)
    if #list == 0 then
        local f = I.focus
        return ("No quests for %s in your log.%s"):format(here, f and (" Best XP right now: %s."):format(f.name) or ""), f and { "zone", "map" } or nil
    end
    local lines = {}
    for i = 1, math.min(6, #list) do
        local q, d = list[i].q, list[i].d
        local where = q.done and d >= 99999 and TurnInWhere(q)
        lines[#lines + 1] = ("- %s%s%s"):format(q.title,
            q.done and (" - done, hand it in" .. (where and where ~= here and (" in " .. where) or "")) or (" - %d%%"):format(math.floor((q.frac or 0) * 100)),
            d < 99999 and (", " .. YardsText(d)) or "")
    end
    if #list > 6 then lines[#lines + 1] = ("...and %d more"):format(#list - 6) end
    return ("Your quests in %s:\n"):format(here) .. table.concat(lines, "\n"), { PointAct(list[1].q, "Point at the first"), "questlog" }
end

-- "Town list": the errands, wherever you are
local function TownReport()
    local P = Picks("town")
    local out = {}
    for _, p in ipairs(P) do
        if p.k == "trainer" or p.k == "repair" or p.k == "mail" or p.k == "ah" or p.k == "bags" or p.k == "bagsfull" or p.k == "farturnins" then
            out[#out + 1] = p
        end
    end
    if #out == 0 then return "Nothing to do in town right now - no trainer visit, repairs, mail or things worth auctioning. " .. HearthText():gsub("^%l", string.upper) .. "." end
    return Compose(out, 1, "Next time you're in town:", 6)
end

-- "Dungeons": what fits your level and how many of their quests you have
local function DungeonReport()
    local dd = DungeonsInRange()
    if #dd == 0 then return "No dungeons right at your level yet - keep questing." end
    local lines = {}
    for i = 1, math.min(4, #dd) do
        local d = dd[i]
        lines[#lines + 1] = ("- %s (%d-%d): %d of its quests in your log"):format(d.name, d.lo, d.hi, d.have)
    end
    return "Dungeons for your level:\n" .. table.concat(lines, "\n") .. "\nGrab their quests before you go - the group radar (/ugr) finds people.", { "questlog" }
end

---------------------------------------------------------------------------
-- Answering questions
---------------------------------------------------------------------------
local STOP = {}
for w in ("how do i the a an to what is my where can you get it of for in on with why does are me and or should "
    .. "which when this that there am i'm im be was it's its we us your just like want need help please uggo hey hi "
    .. "go going goto reach route way located location from wheres whats hows where's what's how's whos who's"):gmatch("%S+") do
    STOP[w] = true
end

-- Knowledge packs: optional addons (like UggoAI) add answers without bloating UglyUI.
--   UGGO_KB_PACKS = UGGO_KB_PACKS or {}
--   table.insert(UGGO_KB_PACKS, { id = "mypack", entries = { { k = "words", a = "answer", act = "map" } }, synonyms = { word = "keyword" } })
-- Built-in answers come first; pack synonyms never override built-in ones.
ns.UggoPacksSupported = true
local function Packs()
    local out = {}
    for _, p in ipairs(UGGO_KB_PACKS or {}) do if type(p) == "table" then out[#out + 1] = p end end
    return out
end

local WEAK = {}
for w in ("new get got find best good make use more fast faster quick easy first next thing things much many time "
    .. "really very still now right some any all big little start"):gmatch("%S+") do
    WEAK[w] = true
end

local index   -- { { words = {set}, entry } }
local function Index()
    if index then return index end
    index = {}
    local function Add(e)
        if type(e) ~= "table" or type(e.k) ~= "string" or not e.a then return end
        local set = {}
        for w in e.k:lower():gmatch("%w+") do set[w] = true end
        index[#index + 1] = { set = set, e = e }
    end
    -- what the player taught him (/uggo teach) comes first, so it wins over everything else
    local taught = db and db.uggo and db.uggo.taught
    if type(taught) == "table" then
        for _, t in ipairs(taught) do if type(t) == "table" and t.q and t.a then Add({ k = t.k or t.q, a = t.a, taught = true }) end end
    end
    for _, e in ipairs(ns.UGGO_KB or {}) do Add(e) end
    for _, p in ipairs(Packs()) do
        if type(p.entries) == "table" then for _, e in ipairs(p.entries) do Add(e) end end
    end
    return index
end

local function Synonym(w)
    local s = (ns.UGGO_SYNONYMS or {})[w]
    if s then return s end
    for _, p in ipairs(Packs()) do
        if type(p.synonyms) == "table" and type(p.synonyms[w]) == "string" then return p.synonyms[w] end
    end
    return w
end

-- live answers that need the game, not the word list
local function LiveAnswer(low)
    if low:match("^%s*what time%s*%??%s*$") or low:find("time is it") or low:find("server time") or low:find("what's the time") or low:match("^%s*time%s*%??%s*$") then
        local h, m = GetGameTime()
        local here = date("%I:%M %p"):gsub("^0", "")
        return ("It's %s on your computer, and %d:%02d on the server."):format(here, h, m)
    end
end

-- Training log: questions he couldn't answer (and what players taught him) go in UggoTrainingDB, the
-- Uggo addon's own SavedVariables file WTF\Account\<ACCOUNT>\SavedVariables\UggoAI.lua. It holds no
-- character names or other settings, so players can send just that file to Ugly Shammy on CurseForge.
local MISSED_MAX, SHARE_EVERY = 300, 7 * 24 * 3600
-- Uggo used to be the UglyUI_Uggo module, so older logs sit in SavedVariables\UglyUI_Uggo.lua. UglyUI still ships a
-- tiny UglyUI_Uggo folder that only declares UggoTrainingDB: loading it once (when this addon has no log yet) brings
-- the old log in, and from then on WoW saves it here too.
local migrateTried
local function TDB()
    if type(UggoTrainingDB) ~= "table" and not migrateTried then
        migrateTried = true
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "UglyUI_Uggo") end
    end
    UggoTrainingDB = type(UggoTrainingDB) == "table" and UggoTrainingDB or {}
    local T = UggoTrainingDB
    T.v = 1
    T.missed = type(T.missed) == "table" and T.missed or {}
    T.taught = type(T.taught) == "table" and T.taught or {}
    return T
end
local function MissKey(q)
    local words = {}
    for w in (q or ""):lower():gmatch("[%w']+") do
        w = Synonym(w)
        if not STOP[w] and #w > 1 then words[#words + 1] = w end
    end
    return table.concat(words, " ")
end
local function Version()
    local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(f, "UggoAI", "Version")
    return ok and v or "?"
end
local function MissedCount() return #TDB().missed end
local function LogMissed(q)
    if not (db and db.uggo.logMissed ~= false) then return false end
    q = tostring(q or ""):gsub("[\r\n|]+", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 200)
    local key = MissKey(q)
    if key == "" then return false end
    local list, now = TDB().missed, time()
    for _, m in ipairs(list) do
        if m.k == key then m.n, m.last = (m.n or 1) + 1, now return true end   -- asked again: count it
    end
    if #list >= MISSED_MAX then   -- full: drop the one asked least recently
        local old = 1
        for i, m in ipairs(list) do if (m.last or 0) < (list[old].last or 0) then old = i end end
        table.remove(list, old)
    end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local info = mapID and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    list[#list + 1] = {
        q = q, k = key, n = 1, first = now, last = now,
        zone = (info and info.name) or (GetRealZoneText and GetRealZoneText()) or "?",
        lvl = UnitLevel("player"), class = CLASS, faction = UnitFactionGroup("player"),
        ver = Version(), linked = ns.UggoLink and ns.UggoLink.HasProvider() or false,
    }
    return true
end
-- the player taught him something: keep a copy in the training file too
local function LogTaught(q, a)
    if not (db and db.uggo.logMissed ~= false) then return end
    local T, key = TDB(), MissKey(q)
    for i = #T.taught, 1, -1 do if T.taught[i].k == key then table.remove(T.taught, i) end end
    T.taught[#T.taught + 1] = { q = q, a = a, k = key, t = time(), ver = Version() }
    while #T.taught > 200 do table.remove(T.taught, 1) end
end

-- "where is Deadmines?" / "blackmaw hold entrance" / "how do i get to brd": entrance zone, coordinates and levels
-- from ns.DUNGEON_ENTRANCES (Shared.lua), with a button that pins it on the map for the arrow
local DUN_INTENT = { "where", "entrance", "entry", "locat", "find", "get to", "get into", "go to", "coord", "way to", "way in",
    "take me", "pin", "path to", "route", "how far", "door", "portal", "enter" }
local DUN_OTHER = { "quest", "attun", "key", "loot", "drop", "boss", "level", "gear", "reset", "lockout", "rep" }
local DUN_SHORT = { rfc = true, wc = true, sfk = true, bfd = true, rfk = true, rfd = true, sm = true, uld = true, zf = true,
    brd = true, lbrs = true, ubrs = true, brm = true, dm = true, ony = true, strat = true, scholo = true, mara = true, gnomer = true }
local function DungeonAsk(low)
    local E = ns.DUNGEON_ENTRANCES
    if not E then return end
    local padded = " " .. low:gsub("[^%w']+", " ") .. " "
    local hit
    for _, e in ipairs(E) do
        local name = e[1]:lower():gsub("^the ", "")
        if low:find(name, 1, true) then hit = e break end
        for w in (e[8] or ""):gmatch("%S+") do
            if (#w >= 5 or DUN_SHORT[w]) and padded:find(" " .. w .. " ", 1, true) then hit = e break end
        end
        if hit then break end
    end
    if not hit then return end
    local intent = false
    for _, w in ipairs(DUN_INTENT) do if low:find(w, 1, true) then intent = true break end end
    local nwords = select(2, low:gsub("%S+", ""))
    if not intent then
        if nwords > 3 then return end
        for _, w in ipairs(DUN_OTHER) do if low:find(w, 1, true) then return end end
    end
    local e = hit
    local lv = e[5] == e[6] and ("level " .. e[5]) or ("levels " .. e[5] .. "-" .. e[6])
    local text = ("Beep! %s (%s%s): %s, about %.1f, %.1f. %s"):format(e[1], lv, e[7] == "raid" and " raid" or "", e[2], e[3], e[4], e[9] or "")
    if e[1] == "Blackrock Mountain" then
        for _, o in ipairs(E) do
            if o[1] == e[1] and o ~= e then text = text .. (" Other way in: %s, about %.1f, %.1f."):format(o[2], o[3], o[4]) end
        end
    elseif e[1] == "Stratholme" then
        text = text .. " Service gate: Eastern Plaguelands, about 47.9, 23.9."
    end
    return text, { { "Pin it on my map", function()
        if ns.PinDungeon and ns.PinDungeon(e) then Say(("Pinned %s - follow the arrow!"):format(e[1])) end
    end } }
end

local function Answer(q)
    local low = (q or ""):lower()
    if low:find("what now") or low:find("what should i do") or low:find("what do i do") then return NextStep() end
    if low:find("sleeping bag") or low:find("sleepingbag") or (low:find("cozy") and low:find("bag")) then
        if low:find("next") or low:find("step") or low:find("where") or low:find("pin") or low:find("mark") or low:find("go")
            or low:find("help") or low:find("guide") or low:find("start") or low:find("arrow") then
            local sb = ns.SleepingBagPin(true)
            if sb then return SBText(sb) .. (sb.pinned and " I pinned it on your map - follow the arrow!" or "") end
        end
    end
    if (low:find("pin") or low:find("waypoint") or low:find("marker")) and (low:find("point") or low:find("arrow")
        or low:find("where") or low:find("take me") or low:find("go to") or low:find("guide") or low:find("lead")) then
        local pin = PinText()
        if not pin then
            return "You don't have a map pin. Ctrl-click a spot on the world map (or type |cffffd200/uway 45 62|r), then ask me again!"
        end
        if ns.ArrowPointPin and ns.ArrowPointPin() then
            return ("Beep! The arrow points at your pin now: %s."):format(pin)
        end
    end
    local dunText, dunActs = DungeonAsk(low)
    if dunText then return dunText, dunActs end
    local live = LiveAnswer(low)
    if live then return live end
    local words = {}
    for w in low:gmatch("[%w']+") do
        w = Synonym(w)
        if not STOP[w] and #w > 1 then words[#words + 1] = w end
    end
    if #words == 0 then return "Ask me in a few words - like \"how do I repair\" or \"what are combo points\"." end
    -- everyday words count half, so "where is the NEW raid" doesn't pick the trainer answer for "new";
    -- and a long question needs more than one weak hit before he answers instead of passing it on
    local best, bestScore = nil, 0
    for _, it in ipairs(Index()) do
        local score = 0
        for _, w in ipairs(words) do
            local weight = WEAK[w] and 0.5 or 1
            if it.set[w] then score = score + weight
            elseif #w >= 4 then
                for k in pairs(it.set) do
                    if #k >= 4 and (k:sub(1, #w) == w or w:sub(1, #k) == k) then score = score + 0.6 * weight break end
                end
            end
        end
        if score > bestScore then best, bestScore = it.e, score end
    end
    if best and bestScore >= 1 and bestScore >= #words * 0.4 then
        local a = best.a
        if type(a) == "table" then   -- directions differ by faction: { A = alliance, H = horde }
            a = (UnitFactionGroup("player") == "Horde") and (a.H or a.A) or (a.A or a.H)
        end
        return a, best.act and { best.act } or nil
    end
    -- write it down for training (its own SavedVariables file, so sharing it shares nothing else)
    local logged = LogMissed(q)
    -- Uggo Link (UggoLink.lua): a companion addon may pass questions he can't answer to an outside AI
    local okM, passedTo = false, nil
    if ns.UggoMissed then okM, passedTo = pcall(ns.UggoMissed, q) end
    local hint = db and db.uggo.trainHint ~= false
    if okM and passedTo then
        local msg = ("I don't know that one, so I passed it to %s. The answer shows up in /uggo link after the next sync."):format(passedTo)
        -- linked players: a reminder about once a week (and never in the first few misses of a fresh install)
        local G = db and db.uggo
        if hint and logged and G and time() - (G.shareAskedAt or 0) > SHARE_EVERY and MissedCount() >= 5 then
            G.shareAskedAt = time()
            msg = msg .. " Psst: now and then, send your Uggo files to Ugly Shammy on CurseForge to help train me! |cffffd200/uggo share|r says which."
        end
        return msg
    end
    if hint and logged then
        return "Hmm, I don't know that one yet. Try asking another way, or look in /ugly - there's a search box at the top. "
            .. "I wrote it down: pass the log to Ugly Shammy on CurseForge to help train me! |cffffd200/uggo share|r says how.", { "config" }
    end
    return "Hmm, I don't know that one yet. Try asking another way, or look in /ugly - there's a search box at the top.", { "config" }
end
ns.UggoAnswer = Answer

U.ask:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
U.ask:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
U.ask:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
U.ask:SetScript("OnEnterPressed", function(self)
    local q = self:GetText()
    self:SetText("")
    self:ClearFocus()
    if q and q:match("%S") then
        local msg, acts = Answer(q)
        Say(msg, acts, { open = true })
    end
end)
U.now:SetScript("OnClick", WhatNow)
U.zoneBtn:SetScript("OnClick", function() Safe(ZoneReport) end)
U.townBtn:SetScript("OnClick", function() Safe(TownReport) end)
U.dunBtn:SetScript("OnClick", function() Safe(DungeonReport) end)

U.face:SetScript("OnClick", function(_, btn) if btn == "RightButton" then Minimize() else WhatNow() end end)
local function DragStart() U:StartMoving() end
local function DragStop()
    U:StopMovingOrSizing()
    local x, y = U:GetLeft(), U:GetBottom()
    if not (x and y) then return end
    db.uggo.point = { "BOTTOMLEFT", "BOTTOMLEFT", math.floor(x + 0.5), math.floor(y + 0.5) }
    U:ClearAllPoints()
    U:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db.uggo.point[3], db.uggo.point[4])
end
U.face:SetScript("OnDragStart", DragStart)
U.face:SetScript("OnDragStop", DragStop)
U.hdr:SetScript("OnDragStart", DragStart)
U.hdr:SetScript("OnDragStop", DragStop)
U.hdr:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Drag to move Uggo")
    GameTooltip:AddLine("/uggo home puts him back above your chat.", 0.7, 0.7, 0.75)
    GameTooltip:Show()
end)
U.hdr:SetScript("OnLeave", function() GameTooltip:Hide() end)
U.face:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Uggo")
    GameTooltip:AddLine("Click: what should I do now?", 1, 1, 1)
    GameTooltip:AddLine("Right-click: shrink me.  Drag: move me.", 0.7, 0.7, 0.75)
    GameTooltip:AddLine("/uggo home puts me back above your chat.", 0.7, 0.7, 0.75)
    GameTooltip:Show()
end)
U.face:SetScript("OnLeave", function() GameTooltip:Hide() end)
U.mini:SetScript("OnClick", Minimize)
for _, b in ipairs({ { U.mini, "Shrink to just my head" }, { U.close, "Hide Uggo (/uggo brings him back)" } }) do
    b[1]:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP") GameTooltip:AddLine(b[2]) GameTooltip:Show() end)
    b[1]:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
U.close:SetScript("OnClick", function()
    db.uggo.hidden = true
    U:Hide()
    H:Hide()
    ns.P("Uggo is hiding. Type /uggo to bring him back.")
end)

H:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then return end
    Open()
    if pending then
        local p = pending
        pending = nil
        Speak(p[1], p[2])
    elseif cur.full == "" then
        WhatNow()
    end
end)
H:SetScript("OnDragStart", function(self) self:StartMoving() end)
H:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetLeft(), self:GetBottom()
    if not (x and y) then return end
    x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    db.uggo.point = { "BOTTOMLEFT", "BOTTOMLEFT", x, y }
    self:ClearAllPoints()
    self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    U:ClearAllPoints()
    U:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
end)
H:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Uggo")
    GameTooltip:AddLine(self.badge:IsShown() and "He has something to tell you - click!" or "Click to open.", 1, 1, 1)
    GameTooltip:Show()
end)
H:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- First-time tips and nudges
---------------------------------------------------------------------------
local FIRST = {
    MERCHANT_SHOW = "A vendor! Buy food and drink here, and sell junk. I sell your gray items automatically.",
    MAIL_SHOW = "A mailbox. Gold from the auction house and things friends send you show up here.",
    TAXIMAP_OPENED = "A flight master! Every one you talk to is a new place you can fly to from any other.",
    BANKFRAME_OPENED = "The bank: extra room for things you want to keep but don't need to carry around.",
    TRAINER_SHOW = "A trainer! Learn your new spells here - then I can put them on your bars.",
    AUCTION_HOUSE_SHOW = "The auction house! Buy from and sell to other players. Treasurer shows what your stuff is worth.",
    GROUP_JOINED = "You're in a group! Party chat is /p. Stick close to each other and let the tank go first.",
}
local FIRST_ACTS = { TRAINER_SHOW = { "fill" } }

local function First(id, msg, acts, opts)
    if not db.uggo.firstTips or db.uggo.chat == "quiet" or db.uggo.seen[id] then return end
    db.uggo.seen[id] = true
    Say(msg, acts, opts or { tag = id })
end

local function LevelTips(lvl)
    local due = lvl % 2 == 0
    local parts = { ("Ding! Level %d!"):format(lvl) }
    local acts = {}
    if TalentPoints() > 0 then parts[#parts + 1] = "You got a talent point to spend." acts[#acts + 1] = "talents" end
    if due then parts[#parts + 1] = "Your trainer probably has new spells for you." end
    if CLASS == "ROGUE" then
        if lvl == 10 then parts[#parts + 1] = "Rogue tip: talents start now - and Sprint is a lifesaver."
        elseif lvl == 16 then parts[#parts + 1] = "Rogue tip: around now you can usually learn Lockpicking."
        elseif lvl == 20 then parts[#parts + 1] = "Rogue tip: poisons usually come around level 20 through a class quest - check Goals." acts[#acts + 1] = "goals" end
    end
    Say(table.concat(parts, " "), acts)
end

---------------------------------------------------------------------------
-- Dungeons opening up, attunements, and quests worth skipping
---------------------------------------------------------------------------
local function DungeonTips(lvl, quietCatchUp)
    local U2 = db.uggo
    if not U2.dungeons or U2.chat == "quiet" then return end
    U2.told = type(U2.told) == "table" and U2.told or {}
    local horde = UnitFactionGroup("player") == "Horde"
    local open = {}
    for _, d in ipairs(ns.GEAR_CHECK_INSTANCES or {}) do
        local name = d[1]
        if not d[4] and not U2.told[name] and lvl >= d[2] and lvl <= math.min(d[3], d[2] + 2)
           and not (horde and ALLY_ONLY[name]) and not (not horde and HORDE_ONLY[name]) then
            open[#open + 1] = d
        end
        -- outgrown or already past: never bring it up later
        if not d[4] and lvl > d[2] + 2 then U2.told[name] = true end
    end
    if quietCatchUp then
        -- first time Uggo sees this character: just remember what's already open
        for _, d in ipairs(open) do U2.told[d[1]] = true end
        return
    end
    local msg
    if #open > 0 then
        local d = open[1]
        for _, x in ipairs(open) do U2.told[x[1]] = true end
        local have = DungeonQuests(d[1])
        msg = ("%s is open to you now (%d-%d)! Its quests are spread around the world, not at the door - grab them before you go "
            .. "(your guild knows where, or look up its quest list). You have %d of its quests right now."):format(d[1], d[2], d[3], have)
        if #open > 1 then
            local more = {}
            for i = 2, math.min(4, #open) do more[#more + 1] = open[i][1] end
            msg = msg .. " Also open: " .. table.concat(more, ", ") .. "."
        end
        if d[1] == "City of Dalaran" then msg = msg .. " City of Dalaran needs a key - one per group is enough." end
    end
    if lvl >= 50 and not U2.told.onyAttune then
        U2.told.onyAttune = true
        msg = (msg and (msg .. " ") or "") .. (horde
            and "Raid prep: Onyxia's Lair is the only raid that needs an attunement (the Drakefire Amulet). The Horde chain starts with "
                .. "'Warlord's Command' from Warlord Goretooth in Kargath, Badlands. Barrow Deeps and Hyjal Summit need nothing."
            or "Raid prep: Onyxia's Lair is the only raid that needs an attunement (the Drakefire Amulet). The Alliance chain starts with "
                .. "'Dragonkin Menace' from Helendis Riverhorn at Morgan's Vigil, Burning Steppes. Barrow Deeps and Hyjal Summit need nothing.")
    end
    if msg then Say(msg, { "questlog" }, { key = "dungeons", every = 5 }) end
end

local skipNagged = false
local function SkipTip()
    if skipNagged or not db.uggo.dungeons or db.uggo.chat == "quiet" or not ns.QuestZoneInfo then return end
    local I = ns.QuestZoneInfo() or {}
    local hints = #(I.hints or {})
    local count = #(I.quests or {})
    if hints >= 3 or (hints >= 1 and count >= 30) then
        skipNagged = true
        Say(("%d quests in your log look worth skipping (too low for you, or for a dungeon you've outgrown). "
            .. "The Skip list shows them - skip what you don't want and it'll stop cluttering your tracker."):format(hints),
            { "skiplist" }, { key = "skip", every = 3600 })
    end
end

local doneSeen = {}
local function CheckQuestsDone()
    local spots
    for _, q in ipairs(QuestsReady()) do
        if not doneSeen[q.id] then
            doneSeen[q.id] = true
            -- only offer the arrow when the hand-in is close by; far ones wait for What now? / Town
            spots = spots or QuestSpots()
            local d = spots[q.id]
            if db.uggo.chat ~= "quiet" and d and d < NEAR then
                local qid = q.id
                Say(("\"%s\" is done - you hand it in %s."):format(q.title, YardsText(d)), { PointAct(q) },
                    { key = "quest" .. qid, valid = function()
                        for _, r in ipairs(QuestsReady()) do if r.id == qid then return true end end
                    end })
            end
        end
    end
end

---------------------------------------------------------------------------
-- New quests: what it wants, in one line (you auto-accept and never read them)
---------------------------------------------------------------------------
local function QuestBrief(qid)
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
    local objs = {}
    if C_QuestLog.GetQuestObjectives then
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
        for _, o in ipairs(ok and type(list) == "table" and list or {}) do
            if o.text and o.text ~= "" then objs[#objs + 1] = (o.text:gsub("%s*%d+%s*/%s*%d+%s*$", ""):gsub(":%s*$", "")) .. (N(o.numRequired) and N(o.numRequired) > 1 and (" x" .. N(o.numRequired)) or "") end
        end
    end
    local summary
    local idx = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
    if idx and GetQuestLogQuestText then
        local ok, _, objText = pcall(GetQuestLogQuestText, idx)
        if ok and objText and objText ~= "" then summary = objText:gsub("%s+", " ") end
    end
    -- what to do: the objectives if it has any, else the short quest summary (talk to someone, deliver something)
    local what
    if #objs > 0 then what = table.concat(objs, ", ")
    elseif summary then what = #summary > 150 and (summary:sub(1, 147):gsub("%s+%S*$", "") .. "...") or summary
    else what = "no objectives listed - probably talk to someone or deliver something" end
    -- where
    local where
    local d = QuestSpots()[qid]
    if d then where = YardsText(d) == "right here" and "right around here" or (YardsText(d) .. " from you")
    elseif C_QuestLog.GetQuestUiMapID then
        local ok, m = pcall(C_QuestLog.GetQuestUiMapID, qid)
        where = ok and MapName(m) and ("in " .. MapName(m)) or nil
    end
    -- worth it?
    local note
    local q = { id = qid, title = title }
    if ns.QuestChain then
        local kind, dest = ns.QuestChain(qid, title)
        if kind == "skippable" then note = "doesn't lead to a dungeon or attunement - skip it if it's out of your way"
        elseif kind == "keep" then note = "leads to " .. (dest or "a dungeon") end
    end
    return title or "New quest", what, where, note, q
end

local newQ, newQTimer = {}, nil
local function ExplainNew()
    newQTimer = nil
    local ids = newQ
    newQ = {}
    if not (db and db.uggo.newQuests ~= false) or db.uggo.chat == "quiet" or #ids == 0 then return end
    local lines, acts, keepIds = {}, {}, {}
    for i = 1, math.min(3, #ids) do
        local ok, title, what, where, note, q = pcall(QuestBrief, ids[i])
        if ok then
            lines[#lines + 1] = ("%s\"%s\": %s%s%s"):format(#ids > 1 and "- " or "", title, what,
                where and (" (" .. where .. ")") or "", note and (" - " .. note) or "")
            if #acts < 2 and where then acts[#acts + 1] = PointAct(q, #ids > 1 and ("Point: " .. title:sub(1, 12)) or "Point the arrow") end
            keepIds[#keepIds + 1] = ids[i]
        end
    end
    if #lines == 0 then return end
    if #ids > 3 then lines[#lines + 1] = ("...and %d more - click This zone for the list."):format(#ids - 3) end
    local head = #ids > 1 and ("Picked up %d quests:\n"):format(#ids) or "New quest - "
    Say(head .. table.concat(lines, "\n"), acts, { key = "newq", life = 120, valid = function()
        for _, id in ipairs(keepIds) do
            if C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) then return true end
        end
    end })
end

local function QuestAccepted(a1, a2)
    -- (questLogIndex, questID) on older clients, (questID) on newer ones
    local qid = a2 or a1
    if type(qid) ~= "number" then return end
    if a2 == nil and C_QuestLog.GetInfo and not (C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)) then
        local info = C_QuestLog.GetInfo(a1)   -- it was an index after all
        if info and info.questID then qid = info.questID end
    end
    newQ[#newQ + 1] = qid
    -- auto-accept can take several at once: wait a moment and explain them together
    if not newQTimer then newQTimer = true C_Timer.After(1.2, function() ns.Try("Uggo", ExplainNew) end) end
end


---------------------------------------------------------------------------
-- In combat: what to press next, how many are on you, cooldowns and debuffs. Shown live in his bubble
-- (no typing, no sounds), then he goes quiet again when the fight ends. Shaman and Rogue for now.
-- Anything the game keeps secret in combat (cooldowns, auras, casts) is just skipped, never guessed.
---------------------------------------------------------------------------
local function HP(unit)
    local c, m = N(UnitHealth(unit or "player")), N(UnitHealthMax(unit or "player"))
    if not (c and m) or m <= 0 then return nil end
    return c / m
end

local function Bool(v) if v == nil then return nil end if issecretvalue and issecretvalue(v) then return nil end return v and true or false end

-- true = ready, false = cooling down, nil = can't tell
local function Ready(name)
    if not KnowsSpell(name) then return false end
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, name)
        if ok and type(cd) == "table" then start, dur = N(cd.startTime), N(cd.duration) end
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, name)
        if ok then start, dur = N(s), N(d) end
    end
    if not (start and dur) then return nil end
    if dur <= 1.6 then return true end                      -- just the global cooldown
    return start + dur - GetTime() <= 0.4
end

local function Usable(name)
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u, noMana = pcall(C_Spell.IsSpellUsable, name)
        if ok then
            local usable = Bool(u)
            if usable == nil then return nil end
            return usable, Bool(noMana)
        end
    end
    return nil
end

-- true / false / nil (can't tell)
local function HasAura(unit, name, filter)
    if not UnitExists(unit) then return false end
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, filter)
        if not ok then return nil end
        if a == nil then return false end
        if issecretvalue and issecretvalue(a) then return nil end
        return true
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        local ok, a = pcall(AuraUtil.FindAuraByName, name, unit, filter)
        if ok then return a ~= nil end
    end
    return nil
end

-- enemies that are fighting you or your group (on a threat table, from their nameplates)
local function Engaged()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
    local n = 0
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if u and UnitCanAttack("player", u) and not UnitIsDeadOrGhost(u) then
            local inFight = Bool(UnitAffectingCombat(u))
            local threat = UnitThreatSituation and UnitThreatSituation("player", u)
            if issecretvalue and issecretvalue(threat) then threat = nil end
            if inFight and (threat ~= nil or UnitIsUnit(u .. "target", "player")) then n = n + 1 end
        end
    end
    return n
end

local function TargetCasting()
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return false end
    local ok, name, _, _, _, _, _, _, notInt = pcall(UnitCastingInfo, "target")
    if not ok then return nil end
    if name == nil then
        ok, name, _, _, _, _, _, notInt = pcall(UnitChannelInfo, "target")
        if not ok then return nil end
    end
    if name == nil then return false end
    if issecretvalue and (issecretvalue(name) or issecretvalue(notInt)) then return nil end
    return not notInt, name
end

local function FireTotemUp(want)
    if not GetTotemInfo then return nil end
    local ok, have, name = pcall(GetTotemInfo, 1)
    if not ok then return nil end
    if issecretvalue and (issecretvalue(have) or issecretvalue(name)) then return nil end
    if not have then return false end
    return not want or (type(name) == "string" and name:find(want, 1, true) ~= nil)
end

local function Spec()
    local best, bestN = 1, -1
    if GetTalentTabInfo then
        for t = 1, 3 do
            local ok, a, b, c, d, e = pcall(GetTalentTabInfo, t)
            -- classic: name, icon, pointsSpent; newer: id, name, desc, icon, pointsSpent
            local pts = ok and (type(c) == "number" and c or type(e) == "number" and e) or 0
            if pts > bestN then best, bestN = t, pts end
        end
    end
    return bestN > 0 and best or nil
end

-- the calls: { main = "Spell", why = "short reason" }, plus up to two extra lines
local function ShamanCalls()
    local main, extra = nil, {}
    local function Say1(spell, why) if not main then main = { spell, why } end end
    local spec = Spec()
    local ele = spec == 1 or (KnowsSpell("Elemental Mastery") and not KnowsSpell("Stormstrike"))
    if spec == 3 then return nil end   -- healers: nothing to call yet
    local hp = HP()
    if hp and hp < 0.35 then
        if KnowsSpell("Lesser Healing Wave") then Say1("Lesser Healing Wave", "you're low - heal up")
        elseif KnowsSpell("Healing Wave") then Say1("Healing Wave", "you're low - heal up") end
    end
    local interrupt, what = TargetCasting()
    if interrupt and Ready("Earth Shock") ~= false then Say1("Earth Shock", "interrupt " .. (what or "the cast")) end
    if GetWeaponEnchantInfo and not ele then
        local mh = Bool(GetWeaponEnchantInfo())
        if mh == false then
            local imbue = (KnowsSpell("Windfury Weapon") and "Windfury Weapon") or (KnowsSpell("Flametongue Weapon") and "Flametongue Weapon")
                or (KnowsSpell("Rockbiter Weapon") and "Rockbiter Weapon")
            if imbue then extra[#extra + 1] = "no weapon imbue - " .. imbue .. " after this fight" end
        end
    end
    if KnowsSpell("Lightning Shield") and HasAura("player", "Lightning Shield", "HELPFUL") == false then
        extra[#extra + 1] = "Lightning Shield is down"
    end
    local n = Engaged()
    if n and n >= 3 then
        local fireUp = FireTotemUp("Magma")
        if KnowsSpell("Magma Totem") and fireUp == false then Say1("Magma Totem", n .. " enemies on you - drop it in the middle")
        elseif Ready("Fire Nova Totem") then Say1("Fire Nova Totem", n .. " enemies - burst them")
        elseif Ready("Chain Lightning") then Say1("Chain Lightning", n .. " enemies") end
        extra[#extra + 1] = n .. " enemies - AoE time"
    end
    if not ele and Ready("Stormstrike") then Say1("Stormstrike", "off cooldown - your big hit") end
    if UnitExists("target") and UnitCanAttack("player", "target") then
        local fs = HasAura("target", "Flame Shock", "HARMFUL|PLAYER")
        local thp = HP("target")
        if KnowsSpell("Flame Shock") and fs == false and (not thp or thp > 0.4) and Ready("Flame Shock") ~= false then
            Say1("Flame Shock", "not on your target yet")
        elseif fs == false and KnowsSpell("Flame Shock") then
            extra[#extra + 1] = "Flame Shock missing on target"
        end
        if thp and thp < 0.25 and Ready("Earth Shock") then Say1("Earth Shock", "finish it off") end
    end
    if ele then
        if Ready("Chain Lightning") and n and n >= 2 then Say1("Chain Lightning", "hits " .. n) end
        Say1("Lightning Bolt", "filler")
    else
        Say1("Melee", "keep swinging - shocks when they're ready")
    end
    return main, extra
end

local function RogueCalls()
    local main, extra = nil, {}
    local function Say1(spell, why) if not main then main = { spell, why } end end
    local cp = N(GetComboPoints and GetComboPoints("player", "target")) or N(UnitPower("player", 4))
    local hp = HP()
    if hp and hp < 0.35 and Ready("Evasion") then Say1("Evasion", "you're getting hit hard") end
    local interrupt, what = TargetCasting()
    if interrupt and Ready("Kick") then Say1("Kick", "interrupt " .. (what or "the cast")) end
    if Usable("Riposte") and Ready("Riposte") then Say1("Riposte", "you parried - free hit") end
    local n = Engaged()
    if n and n >= 2 and Ready("Blade Flurry") then Say1("Blade Flurry", n .. " enemies") end
    if n and n >= 3 then extra[#extra + 1] = n .. " enemies on you" end
    local snd = KnowsSpell("Slice and Dice") and HasAura("player", "Slice and Dice", "HELPFUL")
    if cp then
        if snd == false and cp >= 2 then Say1("Slice and Dice", "keep it up") end
        if cp >= 5 then Say1("Eviscerate", "5 combo points - spend them") end
        local thp = HP("target")
        if cp >= 3 and thp and thp < 0.2 then Say1("Eviscerate", "finish it") end
        extra[#extra + 1] = cp .. " combo point" .. (cp == 1 and "" or "s")
    end
    if Ready("Adrenaline Rush") and n and n >= 2 then extra[#extra + 1] = "Adrenaline Rush is ready" end
    Say1(KnowsSpell("Backstab") and not KnowsSpell("Sinister Strike") and "Backstab" or "Sinister Strike", "build combo points")
    return main, extra
end

local combatTicker, saved
local function SpellIcon(name)
    if name == "Melee" then return "Interface\\Icons\\INV_Sword_04" end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, t = pcall(C_Spell.GetSpellTexture, name)
        if ok and t then return t end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function CombatTick()
    if not (db and db.uggo.enabled and db.uggo.combatCalls ~= false) or db.uggo.hidden or db.uggo.minimized then return end
    local fn = (CLASS == "SHAMAN" and ShamanCalls) or (CLASS == "ROGUE" and RogueCalls)
    if not fn then return end
    local ok, main, extra = pcall(fn)
    if not ok or not main then return end
    local lines = { ("|T%s:20:20:0:0|t |cffffd200%s|r  |cff9a9aa6%s|r"):format(SpellIcon(main[1]), main[1], main[2] or "") }
    for i = 1, math.min(2, #(extra or {})) do lines[#lines + 1] = "|cffff9966" .. extra[i] .. "|r" end
    local text = table.concat(lines, "\n")
    if not U:IsShown() then return end
    if text ~= cur.full then
        cur.full, cur.shown, cur.acts = text, #text, nil
        cur.idle, cur.valid, cur.keys, cur.tag, cur.combat = false, nil, nil, nil, true
        cur.expire = GetTime() + 600
        U.text:SetText(text)
        SetActs(nil)
        Layout()
    end
end

local function CombatStart()
    if not (db and db.uggo.combatCalls ~= false) or (CLASS ~= "SHAMAN" and CLASS ~= "ROGUE") then return end
    if combatTicker then combatTicker:Cancel() end
    combatTicker = C_Timer.NewTicker(0.25, function() ns.Try("Uggo", CombatTick) end)
    ns.Try("Uggo", CombatTick)
end

local function CombatEnd()
    if combatTicker then combatTicker:Cancel() combatTicker = nil end
    if cur.combat then cur.combat = nil Idle() end
end

local ev = CreateFrame("Frame")
local EVENTS = { "PLAYER_LOGIN", "PLAYER_DEAD", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY",
                 "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "QUEST_LOG_UPDATE", "PLAYER_UPDATE_RESTING",
                 "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED" }
for k in pairs(FIRST) do EVENTS[#EVENTS + 1] = k end
-- a window closing: its first-time tip goes too
local CLOSES = { MERCHANT_CLOSED = "MERCHANT_SHOW", MAIL_CLOSED = "MAIL_SHOW", TAXIMAP_CLOSED = "TAXIMAP_OPENED",
                 BANKFRAME_CLOSED = "BANKFRAME_OPENED", TRAINER_CLOSED = "TRAINER_SHOW", AUCTION_HOUSE_CLOSED = "AUCTION_HOUSE_SHOW",
                 GROUP_LEFT = "GROUP_JOINED" }
for k in pairs(CLOSES) do EVENTS[#EVENTS + 1] = k end
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end

local questPrimed = false
ev:SetScript("OnEvent", function(_, e, a1, ...)
    if not (db and db.uggo.enabled) then return end
    local U2 = db.uggo
    if CLOSES[e] then
        if cur.tag == CLOSES[e] then Idle() end
        return
    end
    if e == "QUEST_ACCEPTED" then
        local a2 = select(1, ...)
        QuestAccepted(a1, a2)
        return
    end
    if FIRST[e] then
        if e == "TRAINER_SHOW" then U2.trainedAt = UnitLevel("player") or 0 end
        First(e, FIRST[e], FIRST_ACTS[e])
        return
    end
    if e == "PLAYER_DEAD" then
        Say("Oof, you died! Click Release Spirit, run your ghost back to your body (follow the arrow on the minimap) and click Resurrect. "
            .. "The Spirit Healer can revive you right there, but it costs more.", nil, { urgent = true, key = "dead", every = 30,
            valid = function() return UnitIsDeadOrGhost("player") end, life = 600 })
    elseif e == "PLAYER_LEVEL_UP" then
        local lvl = tonumber(a1)
        if lvl and U2.chat ~= "quiet" then
            C_Timer.After(4, function() LevelTips(lvl) end)
            C_Timer.After(20, function() if not InCombatLockdown() then DungeonTips(lvl) end end)
        end
    elseif e == "BAG_UPDATE_DELAYED" then
        if U2.chat == "quiet" then return end
        local free, total = FreeBagSlots()
        if total > 0 and free <= 1 then
            Say("Your bags are full! Sell gray junk at any vendor - I'll do it for you when you open one.", { "bags" },
                { key = "bags", every = 600, valid = function() local f, t = FreeBagSlots() return t > 0 and f <= 1 end, life = 600 })
        end
    elseif e == "UPDATE_INVENTORY_DURABILITY" then
        if U2.chat == "quiet" then return end
        local d = LowestDurability()
        if d and d < 0.25 then
            Say("Your gear is breaking! Repair at a vendor with an anvil icon.", nil, { key = "repair", every = 900,
                valid = function() local d2 = LowestDurability() return d2 and d2 < 0.25 end, life = 600 })
        end
    elseif e == "PLAYER_REGEN_DISABLED" then
        CombatStart()
        if CLASS == "ROGUE" then First("rogueFight", "Rogue tip: builders like Sinister Strike add combo points, then a finisher like Eviscerate spends them. More points, bigger hit!") end
    elseif e == "PLAYER_REGEN_ENABLED" then
        CombatEnd()
        if pending then
            local p = pending
            pending = nil
            C_Timer.After(1, function() Say(p[1], p[2]) end)
            return
        end
        if U2.chat == "quiet" then return end
        local hp = HP()
        if hp and hp < 0.4 and not UnitIsDeadOrGhost("player") then
            local n = (U2.seen.lowHp or 0)
            if U2.chat == "chatty" or n < 3 then
                U2.seen.lowHp = n + 1
                Say("You're low on health - sit and eat some food before the next fight.", nil, { key = "eat", every = 300,
                    valid = function() local h = HP() return h and h < 0.8 end })
            end
        end
    elseif e == "QUEST_LOG_UPDATE" then
        if not questPrimed then
            for _, q in ipairs(QuestsReady()) do doneSeen[q.id] = true end   -- don't nag about what was done before login
            questPrimed = true
            return
        end
        C_Timer.After(0.5, CheckQuestsDone)
    elseif e == "PLAYER_UPDATE_RESTING" then
        if IsResting and IsResting() then
            First("rest", "You're in a rest area (an inn or city). Log out here and you build rested XP - double XP from kills for a while.")
        end
    elseif e == "PLAYER_ENTERING_WORLD" then
        if not U2.dungeonsPrimed then
            U2.dungeonsPrimed = true
            C_Timer.After(15, function() DungeonTips(UnitLevel("player") or 1, true) end)
        else
            C_Timer.After(30, function()
                if InCombatLockdown() then return end
                DungeonTips(UnitLevel("player") or 1)
                C_Timer.After(60, SkipTip)
            end)
        end
        local inInst, kind = IsInInstance()
        if inInst and (kind == "party" or kind == "raid") then
            First("dungeon", "You're in a dungeon! Stay with your group, let the tank pull, and don't run ahead.")
        end
    end
end)

-- every few seconds: drop a message that's out of date
C_Timer.NewTicker(3, function()
    if not (db and db.uggo.enabled) or cur.idle or cur.full == "" or not U:IsShown() then return end
    if cur.shown < #cur.full or InCombatLockdown() then return end
    local stale = GetTime() > (cur.expire or 0)
    if not stale and cur.valid then
        local ok, still = pcall(cur.valid)
        stale = ok and not still
    end
    if not stale and cur.keys then
        local ok, P = pcall(Picks)
        if ok and P then
            local have = {}
            for _, p in ipairs(P) do have[p.k] = true end
            stale = true
            for _, k in ipairs(cur.keys) do if have[k] then stale = false break end end
        end
    end
    if stale then Idle() end
end)

-- chatty: now and then, out of combat, offer the next step
C_Timer.NewTicker(240, function()
    if not (db and db.uggo.enabled) or db.uggo.chat ~= "chatty" or db.uggo.hidden or InCombatLockdown() then return end
    if U:IsShown() and cur.shown < #cur.full then return end
    local msg, acts = NextStep()
    Say(msg, acts, { key = "chatty", every = 230 })
end)

---------------------------------------------------------------------------
-- Show / hide, settings
---------------------------------------------------------------------------
function ns.UggoShow()
    if not db then return end
    db.uggo.hidden = false
    Open()
    if cur.full == "" then WhatNow() end
end

function ns.UggoResetTips()
    wipe(db.uggo.seen)
    ns.P("Uggo will show his first-time tips again.")
end

-- where he sits: your dragged spot, or just above the chat window (following it if the chat moves)
function ns.UggoPlace()
    local p = db.uggo.point
    U:ClearAllPoints()
    H:ClearAllPoints()
    if p then
        U:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        H:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        return
    end
    local tab, chat = _G.ChatFrame1Tab, _G.ChatFrame1
    if tab then
        U:SetPoint("BOTTOMLEFT", tab, "TOPLEFT", 0, 6)
    elseif chat then
        U:SetPoint("BOTTOMLEFT", chat, "TOPLEFT", -4, 34)
    else
        U:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 40, 300)
    end
    H:SetPoint("BOTTOMLEFT", U, "BOTTOMLEFT", 0, 0)
end

function M.apply()
    db = ns.GetDB()
    local G = db.uggo
    -- his toolbar moved to the "Quick access" chat tab: off once for everyone (the setting can bring it back)
    if not G.toolbarMoved then G.toolbarMoved = true G.toolbar = false end
    -- the old fixed default spots: anyone still on one never dragged him, so let him sit on the chat window
    local p = G.point
    if p and p[1] == "BOTTOMLEFT" and ((p[3] == 300 and p[4] == 210) or (p[3] == 62 and p[4] == 303)) then G.point = nil end
    ns.UggoPlace()
    if not G.enabled or G.hidden then U:Hide() H:Hide() return end
    Paint()
    Layout()
    if G.minimized then U:Hide() H:Show() else H:Hide() U:Show() end
    if not G.seen.intro then
        G.seen.intro = true
        C_Timer.After(6, function()
            Say("Hi, I'm Uggo! When you're not sure what to do, click me or What now? - or type a question below, like \"how do I repair\".",
                nil, { open = true })
        end)
    elseif not M.greeted then
        -- every login / reload: a hello plus the one thing most worth doing right now
        M.greeted = true
        C_Timer.After(4, function()
            if cur.full ~= "" or InCombatLockdown() then return end
            local ok, P = pcall(Picks)
            local top = ok and P and P[1]
            local hi = ("Hey %s!"):format(UnitName("player") or "you")
            if top then
                Say(hi .. " First thing: " .. top.t:gsub("^%u", string.lower), top.a, { keys = { top.k } })
            else
                Say(hi .. " Nothing pressing right now. Click What now? any time.")
            end
        end)
    end
end

function M.resetPositions()
    ns.GetDB().uggo.point = nil
    if db then ns.UggoPlace() end
end

-- /uggo teach <question> = <answer>   /uggo forget <question>   /uggo taught
-- Taught answers stay on this PC (UglyUI's saved settings) and beat every built-in or pack answer.
-- An Uggo Link companion may also hear about them (provider.taught), so the player's own AI can learn too.
local function TeachKey(q)
    local words = {}
    for w in (q or ""):lower():gmatch("[%w']+") do
        w = Synonym(w)
        if not STOP[w] and #w > 1 then words[#words + 1] = w end
    end
    return table.concat(words, " ")
end
function ns.UggoTeach(cmd, rest)
    if not db then return end
    db.uggo.taught = db.uggo.taught or {}
    local list = db.uggo.taught
    rest = (rest or ""):gsub("[\r\n]+", " ")
    if cmd == "taught" then
        if #list == 0 then ns.P("Uggo hasn't been taught anything yet. /uggo teach how do I get to the bank = Take the left road.") return end
        for i, t in ipairs(list) do ns.P(("%d. \"%s\" = %s"):format(i, t.q, t.a)) end
        return
    end
    if cmd == "forget" then
        local key, n = TeachKey(rest), tonumber(rest)
        for i = #list, 1, -1 do
            if i == n or (key ~= "" and TeachKey(list[i].q) == key) then
                ns.P(("Uggo forgot \"%s\"."):format(list[i].q)) table.remove(list, i) index = nil return
            end
        end
        ns.P("Uggo wasn't taught that. /uggo taught lists what he knows from you.")
        return
    end
    local q, a = rest:match("^(.-)%s*=%s*(.+)$")
    q, a = q and q:gsub("^%s+", ""), a and a:gsub("%s+$", "")
    if not q or q == "" or not a or a == "" then ns.P("Teach Uggo like this: /uggo teach where is the mailbox = Next to the inn.") return end
    if TeachKey(q) == "" then ns.P("Use a few real words in the question, so Uggo can recognize it later.") return end
    a = a:sub(1, 250)
    for i = #list, 1, -1 do if TeachKey(list[i].q) == TeachKey(q) then table.remove(list, i) end end
    if #list >= 200 then ns.P("Uggo's head is full (200 things). /uggo forget some first.") return end
    list[#list + 1] = { q = q:sub(1, 120), a = a, k = TeachKey(q) }
    index = nil
    if ns.UggoTaught then pcall(ns.UggoTaught, q, a) end
    LogTaught(q:sub(1, 120), a)
    Say(("Beep! Got it. When someone asks \"%s\" I'll say: %s"):format(q, a), nil, { open = true })
end

-- /uggo share: which files to send Ugly Shammy to help train Uggo.   /uggo missed [clear]: the log itself.
function ns.UggoShare()
    local T = TDB()
    ns.P(("Uggo's training log: %d question%s he couldn't answer, %d thing%s you taught him."):format(
        #T.missed, #T.missed == 1 and "" or "s", #T.taught, #T.taught == 1 and "" or "s"))
    ns.P("Send it to |cffffd200Ugly Shammy on CurseForge|r (UglyUI page > Comments, or message uUIDev). First type /reload so WoW saves it, then grab:")
    ns.P("  |cff7fe9ffWorld of Warcraft\\_forever_\\WTF\\Account\\<ACCOUNT>\\SavedVariables\\UggoAI.lua|r")
    ns.P("  (just questions, zone, level, class - no character names, nothing else from your settings)")
    if ns.UggoLink and ns.UggoLink.HasProvider() then
        ns.P("Got Uggo Link? Also send, if you're OK sharing them: your companion's SavedVariables file (the questions it passed on) "
            .. "and its Inbox.lua (your AI's answers). Never send your sync's config - that's where API keys live.")
    end
    if db and db.uggo.logMissed == false then ns.P("|cffff8080The log is switched off|r - turn it on in /ugly > Uggo.") end
end

local function MissedCmd(rest)
    local T = TDB()
    if rest == "clear" then wipe(T.missed) ns.P("Uggo's unanswered-questions log is empty now.") return end
    if #T.missed == 0 then ns.P("Uggo hasn't missed any questions yet.") return end
    local from = math.max(1, #T.missed - 9)
    for i = from, #T.missed do
        local m = T.missed[i]
        ns.P(("%d. \"%s\"%s"):format(i, m.q, (m.n or 1) > 1 and (" (asked %d times)"):format(m.n) or ""))
    end
    ns.P("/uggo share says where the file is. /uggo missed clear empties it.")
end

SLASH_UGLYUIUGGO1 = "/uggo"
SlashCmdList.UGLYUIUGGO = function(msg)
    if not db then return end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "reset" then ns.UggoResetTips() return end
    if msg == "home" then db.uggo.point = nil ns.UggoPlace() ns.P("Uggo is back above your chat.") return end
    if msg == "link" then if ns.UggoLink then ns.UggoLink.Toggle() end return end
    local cmd, rest = msg:match("^(%a+)%s*(.*)$")
    cmd = cmd and cmd:lower()
    if cmd == "teach" or cmd == "forget" or cmd == "taught" then ns.UggoTeach(cmd, rest) return end
    if cmd == "share" and rest == "" then ns.UggoShare() return end
    if cmd == "missed" and (rest == "" or rest:lower() == "clear") then MissedCmd(rest:lower()) return end
    ns.UggoShow()
    if msg ~= "" then
        local a, acts = Answer(msg)
        Say(a, acts, { open = true })
    end
end
