-- UglyUI - Uggo, the helper bot
-- A little scrap-metal robot in a panel with a speech bubble. He keeps it to ONE short message at a time:
--   * "What now?"  - the single most useful next step right now (dead? bags full? quest done? talent point?)
--   * Ask box      - type a question in plain words; he answers from a built-in list (UggoData.lua)
--   * First-time tips - one line the first time you meet a vendor, mailbox, flight master, die, etc.
--   * Nudges       - bags full, gear breaking, quest finished, new spells at the trainer (with cooldowns)
-- No internet, no real AI: WoW addons can't go online. He never makes things up - when he doesn't know,
-- he says so. Never talks in combat (except to help when you die). /uggo [question]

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
        toolbar   = true,       -- the quick-access buttons under his face
        hidden    = false,
        seen      = {},         -- [tip id] = true: first-time tips already shown
        trainedAt = 0,          -- the level you last visited your class trainer at
        point     = nil,        -- nil: sits right on top of the chat window; set once you drag him
        dungeons  = true,       -- tell me when a dungeon opens up at my level, and about attunements
        told      = {},         -- [dungeon or tip] = true: already said
    },
}
ns.RegisterModule(M)

local MEDIA = "Interface\\AddOns\\UglyUI_Uggo\\media\\"
local FACE, BLINK, TALK = MEDIA .. "Uggo", MEDIA .. "UggoBlink", MEDIA .. "UggoTalk"
local CLASS = select(2, UnitClass("player"))
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Try(fn, ...) if type(fn) == "function" then return pcall(fn, ...) end end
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
U:SetSize(352, 100)
U:SetFrameStrata("MEDIUM")
U:SetClampedToScreen(true)
U:SetMovable(true)
U:Hide()

local HDR = 18   -- height of the drag bar
U.hdr = CreateFrame("Frame", nil, U)
U.hdr:SetPoint("BOTTOMLEFT")      -- drag bar along his bottom edge; everything else stacks above it
U.hdr:SetPoint("BOTTOMRIGHT")
U.hdr:SetHeight(HDR)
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
U.bubble:SetWidth(262)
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
U.close = CreateFrame("Button", nil, U.hdr)
U.close:SetSize(16, 16)
U.close:SetPoint("RIGHT", -3, 0)
U.close.t = U.close:CreateFontString(nil, "OVERLAY")
U.close.t:SetFont(font, 12, "OUTLINE")
U.close.t:SetPoint("CENTER")
U.close.t:SetText("x")
U.mini = CreateFrame("Button", nil, U.hdr)
U.mini:SetSize(16, 16)
U.mini:SetPoint("RIGHT", U.close, "LEFT", -2, 0)
U.mini.t = U.mini:CreateFontString(nil, "OVERLAY")
U.mini.t:SetFont(font, 14, "OUTLINE")
U.mini.t:SetPoint("CENTER", 0, 2)
U.mini.t:SetText("_")

U.text = U.bubble:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
U.text:SetPoint("TOPLEFT", 10, -9)
U.text:SetWidth(242)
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
U.ask:SetSize(160, 20)
U.ask:SetAutoFocus(false)
U.ask:SetMaxLetters(120)
U.ask.hint = U.ask:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
U.ask.hint:SetPoint("LEFT", 2, 0)
U.ask.hint:SetText("Ask me something...")
U.now = CreateFrame("Button", nil, U.bubble, "UIPanelButtonTemplate")
U.now:SetSize(80, 20)
U.now:SetText("What now?")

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
    U.now:ClearAllPoints()
    U.now:SetPoint("LEFT", U.ask, "RIGHT", 6, 0)
    h = h + 30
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

local function Paint()
    local r, g, b = ns.BorderRGB()
    U.bubble.edge:SetColorTexture(r, g, b, 0.95)
    U.tail:SetColorTexture(r, g, b, 0.95)
    U.bubble.bg:SetColorTexture(0.03, 0.03, 0.05, 0.94)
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
end
ns.UggoSay = function(msg) Say(msg, nil, { open = true }) end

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
            f = C_Container.GetContainerNumFreeSlots(bag)
            n = C_Container.GetContainerNumSlots(bag)
        elseif GetContainerNumFreeSlots then
            f, n = GetContainerNumFreeSlots(bag), GetContainerNumSlots(bag)
        end
        free, total = free + (f or 0), total + (n or 0)
    end
    return free, total
end

local function LowestDurability()
    local low
    for slot = 1, 18 do
        local c, m = GetInventoryItemDurability(slot)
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

-- the single most useful thing to do right now (msg, acts)
local function NextStep()
    if UnitIsDeadOrGhost("player") then
        return "You're dead! Release your spirit, run your ghost back to your body (follow the minimap arrow) and click Resurrect."
    end
    local free, total = FreeBagSlots()
    if total > 0 and free <= 1 then
        return "Your bags are full! Sell gray junk to any vendor - I'll sell it for you the moment you open one.", { "bags" }
    end
    local dur = LowestDurability()
    if dur and dur < 0.25 then
        return "Your gear is about to break! Find a vendor with an anvil icon and click Repair All."
    end
    local tp = TalentPoints()
    if tp > 0 then
        return ("You have %d talent point%s to spend - the glowing one is a good pick."):format(tp, tp == 1 and "" or "s"), { "talents" }
    end
    local ready = QuestsReady()
    if #ready > 0 then
        return ("\"%s\" is done! Go hand it in - I'll point the arrow."):format(ready[1].title), { "turnin" }
    end
    local due, lvl = TrainerDue()
    if due then
        return ("You're level %d - your class trainer in town probably has new spells for you."):format(lvl)
    end
    if (UnitHealth("player") or 1) / math.max(1, UnitHealthMax("player") or 1) < 0.5 and not InCombatLockdown() then
        return "You're hurt - sit and eat something before the next fight."
    end
    if CLASS == "ROGUE" and KnowsSpell("Poisons") then
        local mh = GetWeaponEnchantInfo and GetWeaponEnchantInfo()
        if not mh then return "No poison on your weapons! Put one on from your bags before you fight." end
    end
    local I = ns.QuestZoneInfo and ns.QuestZoneInfo()
    if I and I.focus then
        local here = GetRealZoneText and GetRealZoneText()
        local z = I.focus
        if z.name == here then
            return ("Keep questing here in %s - you have %d quest%s in this zone."):format(z.name, z.n, z.n == 1 and "" or "s"), { "zone", "questlog" }
        end
        return ("Best XP right now: %s - you have %d quest%s there."):format(z.name, z.n, z.n == 1 and "" or "s"), { "zone", "map" }
    end
    if I and #(I.quests or {}) == 0 then
        return "No quests yet! Look for people with a yellow ! over their head in town and talk to them."
    end
    return "You're doing great! Keep doing your quests - click one in the tracker and the arrow shows the way."
end
ns.UggoNextStep = NextStep

local function WhatNow()
    local msg, acts = NextStep()
    Say(msg, acts, { open = true })
end

---------------------------------------------------------------------------
-- Answering questions
---------------------------------------------------------------------------
local STOP = {}
for w in ("how do i the a an to what is my where can you get it of for in on with why does are me and or should "
    .. "which when this that there am i'm im be was it's its we us your just like want need help please uggo hey hi "
    .. "go going goto reach route way located location from"):gmatch("%S+") do
    STOP[w] = true
end

local index   -- { { words = {set}, entry } }
local function Index()
    if index then return index end
    index = {}
    for _, e in ipairs(ns.UGGO_KB or {}) do
        local set = {}
        for w in e.k:lower():gmatch("%w+") do set[w] = true end
        index[#index + 1] = { set = set, e = e }
    end
    return index
end

local function Answer(q)
    local low = (q or ""):lower()
    if low:find("what now") or low:find("what should i do") or low:find("what do i do") then return NextStep() end
    local words = {}
    for w in low:gmatch("[%w']+") do
        w = (ns.UGGO_SYNONYMS or {})[w] or w
        if not STOP[w] and #w > 1 then words[#words + 1] = w end
    end
    if #words == 0 then return "Ask me in a few words - like \"how do I repair\" or \"what are combo points\"." end
    local best, bestScore = nil, 0
    for _, it in ipairs(Index()) do
        local score = 0
        for _, w in ipairs(words) do
            if it.set[w] then score = score + 1
            elseif #w >= 4 then
                for k in pairs(it.set) do
                    if #k >= 4 and (k:sub(1, #w) == w or w:sub(1, #k) == k) then score = score + 0.6 break end
                end
            end
        end
        if score > bestScore then best, bestScore = it.e, score end
    end
    if best and bestScore >= 1 then
        local a = best.a
        if type(a) == "table" then   -- directions differ by faction: { A = alliance, H = horde }
            a = (UnitFactionGroup("player") == "Horde") and (a.H or a.A) or (a.A or a.H)
        end
        return a, best.act and { best.act } or nil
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
    GameTooltip:Show()
end)
U.face:SetScript("OnLeave", function() GameTooltip:Hide() end)
U.mini:SetScript("OnClick", Minimize)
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

local function First(id, msg, acts)
    if not db.uggo.firstTips or db.uggo.chat == "quiet" or db.uggo.seen[id] then return end
    db.uggo.seen[id] = true
    Say(msg, acts)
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
    for _, q in ipairs(QuestsReady()) do
        if not doneSeen[q.id] then
            doneSeen[q.id] = true
            if db.uggo.chat ~= "quiet" then
                Say(("\"%s\" is done! Want the arrow to point at where you hand it in?"):format(q.title), { "turnin" },
                    { key = "quest" .. q.id })
            end
        end
    end
end

local ev = CreateFrame("Frame")
local EVENTS = { "PLAYER_LOGIN", "PLAYER_DEAD", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY",
                 "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "QUEST_LOG_UPDATE", "PLAYER_UPDATE_RESTING",
                 "PLAYER_ENTERING_WORLD" }
for k in pairs(FIRST) do EVENTS[#EVENTS + 1] = k end
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end

local questPrimed = false
ev:SetScript("OnEvent", function(_, e, a1)
    if not (db and db.uggo.enabled) then return end
    local U2 = db.uggo
    if FIRST[e] then
        if e == "TRAINER_SHOW" then U2.trainedAt = UnitLevel("player") or 0 end
        First(e, FIRST[e], FIRST_ACTS[e])
        return
    end
    if e == "PLAYER_DEAD" then
        Say("Oof, you died! Click Release Spirit, run your ghost back to your body (follow the arrow on the minimap) and click Resurrect. "
            .. "The Spirit Healer can revive you right there, but it costs more.", nil, { urgent = true, key = "dead", every = 30 })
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
                { key = "bags", every = 600 })
        end
    elseif e == "UPDATE_INVENTORY_DURABILITY" then
        if U2.chat == "quiet" then return end
        local d = LowestDurability()
        if d and d < 0.25 then
            Say("Your gear is breaking! Repair at a vendor with an anvil icon.", nil, { key = "repair", every = 900 })
        end
    elseif e == "PLAYER_REGEN_DISABLED" then
        if CLASS == "ROGUE" then First("rogueFight", "Rogue tip: builders like Sinister Strike add combo points, then a finisher like Eviscerate spends them. More points, bigger hit!") end
    elseif e == "PLAYER_REGEN_ENABLED" then
        if pending then
            local p = pending
            pending = nil
            C_Timer.After(1, function() Say(p[1], p[2]) end)
            return
        end
        if U2.chat == "quiet" then return end
        local hp = (UnitHealth("player") or 1) / math.max(1, UnitHealthMax("player") or 1)
        if hp < 0.4 and not UnitIsDeadOrGhost("player") then
            local n = (U2.seen.lowHp or 0)
            if U2.chat == "chatty" or n < 3 then
                U2.seen.lowHp = n + 1
                Say("You're low on health - sit and eat some food before the next fight.", nil, { key = "eat", every = 300 })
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
    end
end

function M.resetPositions()
    ns.GetDB().uggo.point = nil
    if db then ns.UggoPlace() end
end

SLASH_UGLYUIUGGO1 = "/uggo"
SlashCmdList.UGLYUIUGGO = function(msg)
    if not db then return end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "reset" then ns.UggoResetTips() return end
    if msg == "home" then db.uggo.point = nil ns.UggoPlace() ns.P("Uggo is back above your chat.") return end
    ns.UggoShow()
    if msg ~= "" then
        local a, acts = Answer(msg)
        Say(a, acts, { open = true })
    end
end
