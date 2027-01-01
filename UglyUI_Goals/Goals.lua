-- UglyUI - Attunements (module "goals", folder UglyUI_Goals - the names stay so nobody loses their settings)
-- Raid / dungeon attunements and keys, your class's important quests and class mounts: done, in progress or
-- not started, and where it starts (the right quest giver for your race).
-- /uattune or /ugoals - also the Attunements page in /ugly. Gold lives in its own module: UglyUI_Gold.

local ns = UglyUI
if not ns then return end
local db

local M = { key = "goals", defaults = { enabled = true } }
ns.RegisterModule(M)

local GOALS = ns.GOALS or {}
local _, CLASS = UnitClass("player")
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount

---------------------------------------------------------------------------
-- Checks
---------------------------------------------------------------------------
local function QuestDone(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        return ok and v and true or false
    end
    return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(id) and true or false
end

local function InLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        return ok and i ~= nil and i > 0
    end
    return GetQuestLogIndexByID and (GetQuestLogIndexByID(id) or 0) > 0
end

local function KnowsSpell(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(name)
        if not info then return false end
        if info.spellID and IsPlayerSpell then return IsPlayerSpell(info.spellID) and true or false end
        return true
    end
    if GetSpellInfo then
        local n, _, _, _, _, _, id = GetSpellInfo(name)
        if not n then return false end
        if id and IsPlayerSpell then return IsPlayerSpell(id) and true or false end
        return true
    end
    return false
end

-- race masks can go past 32 bits, so no bit library: plain math works on these numbers
local RACE_ID = select(3, UnitRace("player"))
local function RaceOK(mask)
    if not mask or not RACE_ID then return true end
    return math.floor(mask / 2 ^ (RACE_ID - 1)) % 2 == 1
end

-- is this goal for you at all? (your class; a chain your faction / race can do)
local function ForMe(e)
    if e.cls and e.cls ~= CLASS then return false end
    if e.heads and #e.heads > 0 then
        for _, h in ipairs(e.heads) do if RaceOK(h[4]) then return true end end
        return false
    end
    return true
end

-- "done", "started" or "todo", plus a quest from the chain that's in your log (for "next:")
local function Status(e)
    for _, id in ipairs(e.finals or {}) do if QuestDone(id) then return "done" end end
    for _, id in ipairs(e.gives or {}) do if InLog(id) then return "done" end end
    for _, id in ipairs(e.items or {}) do
        local ok, n = pcall(GetCount, id, true)
        if ok and (tonumber(n) or 0) > 0 then return "done" end
    end
    for _, s in ipairs(e.spells or {}) do if KnowsSpell(s) then return "done" end end
    local started, current = false, nil
    for _, id in ipairs(e.chain or {}) do
        if InLog(id) then started, current = true, current or id
        elseif QuestDone(id) then started = true end
    end
    return started and "started" or "todo", current
end

local function QuestName(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and t then return t end
    end
    return nil
end

-- where it starts for you
local function StartText(e)
    local best
    for _, h in ipairs(e.heads or {}) do
        if RaceOK(h[4]) and not QuestDone(h[1]) and (not best or h[3] < best[3]) then best = h end
    end
    if best then
        local who = best[5] ~= "" and best[5] or nil
        return ("start: |cffffffff%s|r%s%s"):format(best[2], who and (" from " .. who) or "",
            best[6] ~= "" and (" (" .. best[6] .. ")") or "")
    end
    return e.hint and ("start: " .. e.hint) or nil
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIGoalsFrame", UIParent)
W:SetSize(420, 560)
W:SetPoint("CENTER", 220, 40)
W:SetFrameStrata("HIGH")
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIGoalsFrame")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
W.title:SetPoint("TOPLEFT", 12, -10)
W.title:SetText("To do")
local tab = "attune"   -- or "places"

local function Btn(parent, w, h, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    return b
end

local Refresh
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -6, -6)
-- attunement rows
local rows = {}
local ICON = {
    done = "Interface\\RaidFrame\\ReadyCheck-Ready",
    started = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    todo = "Interface\\COMMON\\Indicator-Gray",
}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, W)
    r:SetHeight(30)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("TOPLEFT", 2, -2)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
    r.name:SetJustifyH("LEFT")
    r.lvl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.lvl:SetPoint("TOPRIGHT", -2, -3)
    r.info = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.info:SetPoint("RIGHT", -2, 0)
    r.info:SetJustifyH("LEFT")
    r.info:SetWordWrap(false)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnEnter", function(self)
        local e, p = self.e, self.place
        if p then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(p.name, 1, 0.82, 0)
            GameTooltip:AddLine(p.why, 1, 1, 1, true)
            GameTooltip:AddLine(ns.PlaceHow(p), 0.6, 0.85, 1, true)
            GameTooltip:AddLine("Click for more, or to be taken there.", 1, 0.82, 0)
            GameTooltip:Show()
            return
        end
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.title, 1, 0.82, 0)
        GameTooltip:AddLine(("Level %d+"):format(e.lvl), 1, 1, 1)
        local doneN, mine = 0, 0
        for _, id in ipairs(e.chain or {}) do
            mine = mine + 1
            if QuestDone(id) then doneN = doneN + 1 end
        end
        if mine > 0 then GameTooltip:AddLine(("Quests in this chain you've done: %d"):format(doneN), 0.8, 0.8, 0.8) end
        if e.items then
            for _, id in ipairs(e.items) do
                local n = GII and GII(id)
                if n then GameTooltip:AddLine("Counts as done when you have: " .. n, 0.8, 0.8, 0.8) end
            end
        end
        local st = StartText(e)
        local s = e.step and ns[e.step] and ns[e.step]()
        if s then
            GameTooltip:AddLine(s.text, 0.6, 0.85, 1, true)
            if s.pin then GameTooltip:AddLine("Click to pin " .. s.pin[1] .. " on your map.", 1, 0.82, 0, true) end
        elseif st and self.status ~= "done" then GameTooltip:AddLine(st, 0.6, 0.85, 1, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        if self.place then ns.PlaceCard(self.place) return end
        local s = self.e and self.e.step and ns[self.e.step] and ns[self.e.step]()
        if s and s.pin and ns.PinDungeon and ns.PinDungeon(s.pin) then
            ns.P(("pinned %s: %s, %.1f, %.1f."):format(s.pin[1], s.pin[2], s.pin[3], s.pin[4]))
        end
    end)
    rows[i] = r
    return r
end

local heads = {}
local function Head(i)
    local h = heads[i]
    if h then return h end
    h = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heads[i] = h
    return h
end

-- the tabs
local tabs = {}
local function Tab(i, key, text)
    local b = Btn(W, 110, 20, text, function() tab = key Refresh() end)
    b:SetPoint("TOPRIGHT", -34 - (i - 1) * 114, -7)
    b.key = key
    tabs[i] = b
end
Tab(1, "attune", "Attunements")
Tab(2, "places", "New places")

-- the new zones and dungeons (UglyUI/Places.lua)
local PICON = { been = ICON.done, now = "Interface\\GossipFrame\\AvailableQuestIcon", later = ICON.todo, past = ICON.todo }
local function ShowPlaceList()
    local y, n, h = -40, 0, 0
    for _, grp in ipairs({ { "New zones", "zone" }, { "New dungeons", "dungeon" } }) do
        h = h + 1
        local hd = Head(h)
        hd:ClearAllPoints()
        hd:SetPoint("TOPLEFT", 12, y)
        hd:SetText(grp[1])
        hd:Show()
        y = y - 18
        for _, p in ipairs(ns.PLACES or {}) do
            if p.kind == grp[2] then
                n = n + 1
                local r = Row(n)
                local st = ns.PlaceState(p)
                r.e, r.status, r.place = nil, nil, p
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 12, y)
                r:SetPoint("RIGHT", W, "RIGHT", -12, 0)
                r.icon:SetTexture(PICON[st])
                r.icon:SetDesaturated(st == "later" or st == "past")
                r.name:SetText(p.name)
                if st == "now" then r.name:SetTextColor(1, 0.82, 0.2) elseif st == "been" then r.name:SetTextColor(0.5, 0.85, 0.5)
                else r.name:SetTextColor(0.8, 0.8, 0.8) end
                r.lvl:SetText("|cffaaaaaaLv " .. p.range .. "|r")
                local ready, have = 0, 0
                for _, x in ipairs(ns.PlaceQuests(p)) do if x.st == "ready" then ready = ready + 1 elseif x.st == "log" then have = have + 1 end end
                r.info:SetText(st == "been" and "|cff66ff66been there|r" or st == "past" and "you've outgrown it"
                    or st == "later" and ("come back at level " .. p.lo)
                    or "|cffffd200Go now!|r Click for how to get there" .. (p.kind == "dungeon" and (", %d quest%s to grab, %d in your log"):format(ready, ready == 1 and "" or "s", have) or ""))
                r:Show()
                y = y - 32
            end
        end
        y = y - 6
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    for i = h + 1, #heads do heads[i]:Hide() end
    W:SetHeight(math.max(200, -y + 14))
end

local function ShowAttune()
    local y, n, h = -40, 0, 0
    local groups = {
        { "Your class", function(e) return e.cat == "class" end },
        { "Class mounts", function(e) return e.cat == "mount" end },
        { "Raids & dungeons", function(e) return e.cat == "raid" end },
    }
    for _, grp in ipairs(groups) do
        local list = {}
        for _, e in ipairs(GOALS) do if grp[2](e) and ForMe(e) then list[#list + 1] = e end end
        if #list > 0 then
            h = h + 1
            local hd = Head(h)
            hd:ClearAllPoints()
            hd:SetPoint("TOPLEFT", 12, y)
            hd:SetText(grp[1])
            hd:Show()
            y = y - 18
            table.sort(list, function(a, b) return a.lvl < b.lvl end)
            local lvl = UnitLevel("player") or 1
            for _, e in ipairs(list) do
                n = n + 1
                local r = Row(n)
                local st, cur = Status(e)
                r.e, r.status, r.place = e, st, nil
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 12, y)
                r:SetPoint("RIGHT", W, "RIGHT", -12, 0)
                r.icon:SetTexture(ICON[st])
                r.icon:SetDesaturated(st == "todo")
                local low = st ~= "done" and lvl < e.lvl
                r.name:SetText(e.title)
                r.name:SetTextColor(st == "done" and 0.5 or 1, st == "done" and 0.85 or 1, st == "done" and 0.5 or 1)
                r.lvl:SetText((low and "|cffff6666" or "|cffaaaaaa") .. "Lv " .. e.lvl .. "|r")
                local info
                if st == "done" then
                    info = "|cff66ff66done|r"
                elseif st == "started" then
                    local qn = cur and QuestName(cur)
                    info = "|cffffd200in progress|r" .. (qn and (" - now: " .. qn) or "")
                else
                    info = (StartText(e) or "not started") .. (low and "  |cffff6666(level " .. e.lvl .. ")|r" or "")
                end
                r.info:SetText(info)
                r:Show()
                y = y - 32
            end
            y = y - 6
        end
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    for i = h + 1, #heads do heads[i]:Hide() end
    W:SetHeight(math.max(200, -y + 14))
end

function Refresh()
    if not W:IsShown() then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    for _, t in ipairs(tabs) do
        local on = t.key == tab
        t.bg:SetColorTexture(r * (on and 0.5 or 0.12), g * (on and 0.5 or 0.12), b * (on and 0.5 or 0.12), 1)
        t:SetShown(ns.PLACES ~= nil)
    end
    if tab == "places" and ns.PLACES then ShowPlaceList() else ShowAttune() end
end

function ns.ShowPlaces()
    if W:IsShown() and tab == "places" then W:Hide() return end
    db = ns.GetDB()
    tab = "places"
    W:Show()
    W:Raise()
    Refresh()
    if ns.ToFront then ns.ToFront(W) end
end
function ns.ShowGoals(show)
    db = ns.GetDB()
    if W:IsShown() and tab == "attune" and not show then W:Hide() return end
    tab = "attune"
    W:Show()
    Refresh()
end

SLASH_UGLYUIGOALS1, SLASH_UGLYUIGOALS2 = "/uattune", "/ugoals"
SlashCmdList.UGLYUIGOALS = function(msg)
    if (msg or ""):lower():find("gold") then   -- /ugoals gold: it moved to its own module
        if ns.ShowGold then ns.ShowGold("save") else ns.P("gold is its own module now: switch on Gold farming in /ugly > Modules.") end
        return
    end
    ns.ShowGoals()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local soon = false
local function SoonRefresh()
    if soon then return end
    soon = true
    C_Timer.After(0.5, function() soon = false if ns.Guard then ns.Guard("Goals", Refresh) else Refresh() end end)
end
ev:SetScript("OnEvent", SoonRefresh)
for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "LEARNED_SPELL_IN_TAB",
                     "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function M.init()
    db = ns.GetDB()
    db.goalsBagSlots = nil   -- left over from the old bag tab
end
function M.apply()
    db = ns.GetDB()
    if db.goals and db.goals.enabled == false then W:Hide() elseif W:IsShown() then Refresh() end
end
