-- UglyUI - Quest skipping
-- Some quests aren't worth the walk. Mark them skipped and they drop out of your tracker, zone counts and the
-- quest log's focus, and UglyUI won't auto-accept them again. The Skip list (bottom of your quests) shows what
-- you've skipped plus quests that look worth skipping (tick a box to skip, untick to bring back), and can abandon
-- every skipped quest in one go. Quest log rows and zone headers get the same skip boxes (QuestLog.lua).
-- Quests QuestChains.lua calls "skippable" (not a dungeon, raid, attunement, class or sleeping bag quest, and not on the
-- way to one) are suggested too.
--
-- "Looks worth skipping" is careful on purpose. Only:
--   * gray quests (too low to give real XP), and
--   * quests for a dungeon you've outgrown.
-- Never class quests, never the Onyxia attunement chain, never a quest that's already done (just hand it in).

local ns = UglyUI
if not ns then return end

local function DB() return ns.GetDB().quests end

-- the Onyxia attunement chains (unchanged from Classic in WoW Forever) - never suggest skipping these
local KEEP = {}
for _, t in ipairs({
    -- Alliance
    "Dragonkin Menace", "The True Masters", "Marshal Windsor", "Abandoned Hope", "A Crumpled Up Note", "A Shred of Hope",
    "Jail Break!", "Stormwind Rendezvous", "The Great Masquerade", "The Dragon's Eye", "Drakefire Amulet",
    -- Horde
    "Warlord's Command", "Eitrigg's Wisdom", "For The Horde!", "What the Wind Carries", "The Champion of the Horde",
    "The Testament of Rexxar", "Oculus Illusions", "Emberstrife", "The Test of Skulls, Scryer",
    "The Test of Skulls, Somnus", "The Test of Skulls, Chronalis", "The Test of Skulls, Axtroz", "Ascension...",
    "Blood of the Black Dragon Champion",
}) do KEEP[t] = true end

local CLASS_HEADERS = {}
for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    for _, n in pairs(t) do CLASS_HEADERS[n] = true end
end

local function Norm(n)
    n = (n or ""):lower():gsub("^the ", ""):gsub("stormwind ", "")
    return (n:gsub("[^%a]", ""))
end

-- the dungeon a quest log header names, from the gear check's list (WoW Forever levels)
local function DungeonFor(header)
    local key = Norm(header)
    for _, d in ipairs(ns.GEAR_CHECK_INSTANCES or {}) do
        if not d[4] then
            local k = Norm(d[1])
            if k == key or (#key >= 6 and k:find(key, 1, true)) then return d end
        end
    end
end

local function GrayLine(p)
    if GetQuestGreenRange then
        local ok, r = pcall(GetQuestGreenRange, "player")
        if ok and tonumber(r) then return p - tonumber(r) end
    end
    return p - (p <= 39 and (5 + math.floor(p / 10)) or 9)
end

-- why a quest looks worth skipping, or nil
function ns.QuestSkipHint(q, p)
    if not DB().skipHints or q.done or KEEP[q.title or ""] then return end
    if ns.QuestMarked and ns.QuestMarked(q.id) then return end   -- you marked it important
    local header = q.zone and q.zone.name
    if header and CLASS_HEADERS[header] then return end
    -- important quests that never go stale: class, attunement and sleeping bag chains
    local what, why = nil, nil
    if ns.QuestChain then what, why = ns.QuestChain(q.id, q.title, header, q.tag) end
    if what == "keep" and why and (why:find("class", 1, true) or why:find("attunement", 1, true)
        or why:find("Sleeping Bag", 1, true) or why == "your mount") then return end
    local d = header and DungeonFor(header)
    if d and d[3] < p then return ("you've outgrown %s (%d-%d)"):format(d[1], d[2], d[3]) end
    if q.level and q.level > 0 and q.level < GrayLine(p) then return "gray - almost no XP at your level" end
    -- doesn't lead to any dungeon quest or attunement (dungeon / group quests themselves are never called skippable)
    if DB().skipChains and ns.QuestChain and q.tag ~= 81 and q.tag ~= 62 and not (q.zone and q.zone.isGroup) then
        if what == "skippable" then return "not a dungeon, raid, attunement or class quest, and doesn't lead to one" end
    end
end

function ns.QuestSkipped(idOrTitle)
    local S = DB().skip
    if type(idOrTitle) == "number" then return S[idOrTitle] ~= nil end
    if type(idOrTitle) == "string" then
        for _, t in pairs(S) do if t == idOrTitle then return true end end
    end
    return false
end

function ns.QuestSkipToggle(q)
    if not (q and q.id) then return end
    local S = DB().skip
    if S[q.id] then
        S[q.id] = nil
        ns.P(("back on your list: %s"):format(q.title or "quest"))
    else
        S[q.id] = q.title or true
        ns.P(("skipped: %s - out of your tracker, counts and focus. Unskip it from the quest's details or the Skip list.")
            :format(q.title or "quest"))
    end
    if ns.QuestLogRefresh then ns.QuestLogRefresh() end
    if ns.QuestSkipRefresh then C_Timer.After(0.3, ns.QuestSkipRefresh) end
end

-- skip (on = true) or unskip a whole list of quests at once, e.g. every quest under a zone header
function ns.QuestSkipSet(list, on, label)
    local S = DB().skip
    local n = 0
    for _, q in ipairs(list or {}) do
        if q and q.id then
            if on and not S[q.id] then S[q.id] = q.title or true n = n + 1
            elseif not on and S[q.id] then S[q.id] = nil n = n + 1 end
        end
    end
    if n > 0 then
        ns.P(("%s %d quest%s%s."):format(on and "skipped" or "unskipped", n, n == 1 and "" or "s",
            label and (" in " .. label) or ""))
    end
    if ns.QuestLogRefresh then ns.QuestLogRefresh() end
    if ns.QuestSkipRefresh then C_Timer.After(0.3, ns.QuestSkipRefresh) end
end

-- forget skips for quests that left the log (turned in or abandoned), so the list doesn't grow forever
local function Prune()
    local S = DB().skip
    local have = {}
    local n = (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries())
        or (GetNumQuestLogEntries and GetNumQuestLogEntries()) or 0
    for i = 1, n do
        local id
        if C_QuestLog and C_QuestLog.GetInfo then
            local t = C_QuestLog.GetInfo(i)
            id = t and not t.isHeader and t.questID
        elseif GetQuestLogTitle then
            local _, _, _, isHeader, _, _, _, qid = GetQuestLogTitle(i)
            id = not isHeader and qid
        end
        if id then have[id] = true end
    end
    if n == 0 then return end
    for id in pairs(S) do if not have[id] then S[id] = nil end end
end

---------------------------------------------------------------------------
-- Abandon every skipped quest (asks first)
---------------------------------------------------------------------------
local function LogIndex(qid)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then return C_QuestLog.GetLogIndexForQuestID(qid) end
    if GetQuestLogIndexByID then return GetQuestLogIndexByID(qid) end
end

local function AbandonOne(qid)
    if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
        C_QuestLog.SetSelectedQuest(qid)
        C_QuestLog.SetAbandonQuest()
        C_QuestLog.AbandonQuest()
        return true
    end
    local i = LogIndex(qid)
    if i and i > 0 and SelectQuestLogEntry and SetAbandonQuest and AbandonQuest then
        SelectQuestLogEntry(i)
        SetAbandonQuest()
        AbandonQuest()
        return true
    end
end

-- before abandoning, remember the quest and where you got it, so you can go back for it
local function Remember(id)
    local Q = DB()
    Q.dropped = Q.dropped or {}
    local level
    for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).skipped or {}) do if q.id == id then level = q.level end end
    local g = Q.givers_db and Q.givers_db[id]
    local title = type(Q.skip[id]) == "string" and Q.skip[id] or (g and g.t) or ("Quest " .. id)
    Q.dropped[id] = { t = title, l = level, at = time(),
                      g = g and { m = g.m, x = g.x, y = g.y, n = g.n } or nil }
end

local function AbandonSkipped()
    local list = {}
    for id in pairs(DB().skip) do list[#list + 1] = id end
    for _, id in ipairs(list) do pcall(Remember, id) end
    local done = 0
    local function Next()
        local id = table.remove(list, 1)
        if not id then
            ns.P(("abandoned %d skipped quest%s."):format(done, done == 1 and "" or "s"))
            if ns.QuestLogRefresh then ns.QuestLogRefresh() end
            return
        end
        if pcall(AbandonOne, id) then done = done + 1 end
        DB().skip[id] = nil
        C_Timer.After(0.35, Next)
    end
    Next()
end

StaticPopupDialogs["UGLYUI_ABANDON_SKIPPED"] = {
    text = "Abandon your %d skipped quest(s)?\n\nThe Skip list keeps them under 'Abandoned' with who gave them to you, so you can go back for them.",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() AbandonSkipped() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function PointAt(g)
    if not (g and g.m and g.x and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
    pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(g.m, g.x, g.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    if ns.ArrowSetQuest then ns.ArrowSetQuest(nil) end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(g.m)
    ns.P(("map pin dropped at %s%s."):format(g.n or "the quest giver", info and info.name and (" in " .. info.name) or ""))
end

-- open a quest in the quest log so you can read it before skipping or unskipping
local selId
local function ShowInLog(q)
    if not (q and q.id) then return end
    selId = q.id
    if _G.QuestMapFrame_ShowQuestDetails then
        if not (WorldMapFrame and WorldMapFrame:IsShown()) and ToggleQuestLog then ToggleQuestLog() end
        pcall(QuestMapFrame_ShowQuestDetails, q.id)
    else
        local i = LogIndex(q.id)
        if i and i > 0 then
            if QuestLog_SetSelection then pcall(QuestLog_SetSelection, i)
            elseif SelectQuestLogEntry then SelectQuestLogEntry(i) if QuestLog_Update then pcall(QuestLog_Update) end end
        end
    end
    if ns.QuestSkipRefresh then C_Timer.After(0.1, ns.QuestSkipRefresh) end
end

---------------------------------------------------------------------------
-- The Skip list panel, opened from a button at the bottom of your quests
---------------------------------------------------------------------------
local SP, spBtn
local function LogHost() return _G.QuestMapFrame or _G.QuestLogFrame end

local function MakePanel()
    SP = CreateFrame("Frame", "UglyUISkipPanel", LogHost() or UIParent)
    SP:SetSize(330, 60)
    SP:SetFrameStrata("HIGH")
    SP:SetClampedToScreen(true)
    SP:EnableMouse(true)
    SP:Hide()
    SP.edge = SP:CreateTexture(nil, "BACKGROUND", nil, -2) SP.edge:SetAllPoints()
    SP.bg = SP:CreateTexture(nil, "BACKGROUND", nil, -1)
    SP.bg:SetPoint("TOPLEFT", 1, -1) SP.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    SP.close = CreateFrame("Button", nil, SP, "UIPanelCloseButton")
    SP.close:SetPoint("TOPRIGHT", 2, 2)
    SP.title = SP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    SP.title:SetPoint("TOPLEFT", 10, -7)
    SP.title:SetText("Skip list")
    SP.text = SP:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    SP.text:SetPoint("TOPLEFT", 10, -26) SP.text:SetPoint("RIGHT", -10, 0)
    SP.text:SetJustifyH("LEFT")
    SP.skipAll = CreateFrame("Button", nil, SP, "UIPanelButtonTemplate")
    SP.skipAll:SetSize(120, 20)
    SP.skipAll:SetPoint("BOTTOMRIGHT", -8, 8)
    SP.skipAll:SetScript("OnClick", function()
        local I = ns.QuestZoneInfo and ns.QuestZoneInfo() or {}
        local S = DB().skip
        local n = 0
        for _, q in ipairs(I.hints or {}) do if q.id and not S[q.id] then S[q.id] = q.title or true n = n + 1 end end
        ns.P(("skipped %d suggested quest%s. Unskip any of them here or from the quest's details."):format(n, n == 1 and "" or "s"))
        if ns.QuestLogRefresh then ns.QuestLogRefresh() end
        C_Timer.After(0.3, ns.QuestSkipRefresh)
    end)
    SP.abandon = CreateFrame("Button", nil, SP, "UIPanelButtonTemplate")
    SP.abandon:SetSize(150, 20)
    SP.abandon:SetPoint("BOTTOMLEFT", 8, 8)
    SP.abandon:SetScript("OnClick", function()
        local n = 0
        for _ in pairs(DB().skip) do n = n + 1 end
        if n > 0 then StaticPopup_Show("UGLYUI_ABANDON_SKIPPED", n) end
    end)
    SP.rows = {}
end

local function Row(i)
    local r = SP.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, SP)
    r:SetSize(312, 30)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetPoint("TOPLEFT", -4, 1) r.sel:SetPoint("BOTTOMRIGHT", 2, -1)
    r.sel:SetColorTexture(1, 0.82, 0, 0.14)
    r.sel:Hide()
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints(r.sel)
    r.hl:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnClick", function(self) if self.q and not self.drop then ShowInLog(self.q) end end)
    r:SetScript("OnEnter", function(self)
        if not self.q then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(self.q.title or "Quest")
        if self.drop then
            GameTooltip:AddLine(self.drop.g and ("Picked up from " .. (self.drop.g.n or "?") .. ". Point drops a map pin there.")
                or "UglyUI didn't see where you picked this one up. Your quest helper's map shows it once it's available again.",
                1, 1, 1, true)
        else
            GameTooltip:AddLine("Click to open it in your quest log and read it first.", 1, 1, 1, true)
            GameTooltip:AddLine("Ticked = skipped: hidden from your tracker, still in your log. Nothing is abandoned unless you press Abandon.", 0.6, 0.6, 0.65, true)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.pt = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.pt:SetSize(50, 18) r.pt:SetPoint("RIGHT", 0, 0)
    r.pt:SetText("Point")
    r.pt:SetScript("OnClick", function(self) PointAt(self:GetParent().drop and self:GetParent().drop.g) end)
    r.pt:Hide()
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("TOPLEFT", 0, -1) r.text:SetPoint("RIGHT", -64, 0)
    r.text:SetJustifyH("LEFT") r.text:SetWordWrap(false)
    r.why = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.why:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -2) r.why:SetPoint("RIGHT", -64, 0)
    r.why:SetJustifyH("LEFT") r.why:SetWordWrap(false)
    -- checked = on the skip list. Ticking a suggestion skips it, unticking a skipped quest brings it back.
    r.btn = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.btn:SetSize(24, 24) r.btn:SetPoint("RIGHT", -26, 0)
    r.btn.label = r.btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.btn.label:SetPoint("LEFT", r.btn, "RIGHT", -2, 1)
    r.btn.SetText = function(self, t) self.label:SetText(t) end
    r.btn:SetScript("OnClick", function(self)
        local q = self:GetParent().q
        if not (q and q.id) then return end
        local want = self:GetChecked() and true or false
        if (DB().skip[q.id] ~= nil) ~= want then ns.QuestSkipToggle(q) end
    end)
    SP.rows[i] = r
    return r
end

function ns.QuestSkipRefresh()
    if spBtn and ns.QuestZoneInfo then
        local I = ns.QuestZoneInfo() or {}
        local n = #(I.hints or {})
        spBtn:SetText(n > 0 and ("Skip list (" .. n .. ")") or "Skip list")
    end
    if not (SP and SP:IsShown()) then return end
    local r, g, b = ns.BorderRGB()
    SP.edge:SetColorTexture(r, g, b, 0.95)
    SP.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    local I = ns.QuestZoneInfo() or {}
    local y, n = -26, 0
    local function Add(q, why, label, color)
        n = n + 1
        local row = Row(n)
        row.q = q
        row.drop = nil
        row.pt:Hide()
        row.sel:SetShown(q.id ~= nil and q.id == selId)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 10, y)
        row.text:SetText(("%s%s%s|r"):format(color, q.level and q.level > 0 and ("[" .. q.level .. "] ") or "", q.title or "?"))
        row.why:SetText(why)
        row.btn:SetText(label)
        row.btn:SetChecked(q.id and DB().skip[q.id] ~= nil or false)
        row:Show()
        y = y - 32
    end
    SP.text:ClearAllPoints()
    SP.text:SetPoint("TOPLEFT", 10, y) SP.text:SetPoint("RIGHT", -10, 0)
    local hints = I.hints or {}
    if #hints > 0 then
        SP.text:SetText("|cffffd200Look worth skipping|r  |cff999999click one to read it first|r")
        y = y - 16
        local show = math.min(12, #hints)
        for i = 1, show do Add(hints[i], hints[i].hint, "skip", "|cffffffff") end
        if #hints > show then
            n = n + 1
            local more = Row(n)
            more.q = nil more.drop = nil more.pt:Hide() more.sel:Hide()
            more:ClearAllPoints() more:SetPoint("TOPLEFT", 10, y)
            more.text:SetText(("|cff999999+%d more - skip some and the rest move up|r"):format(#hints - show))
            more.why:SetText("") more.btn:Hide() more:Show()
            y = y - 20
        end
    else
        SP.text:SetText("Nothing in your log looks skippable. Gray quests, quests for dungeons you've outgrown and quests "
            .. "that don't lead to a dungeon, raid, attunement or class quest show up here.")
        y = y - 44
    end
    local skipped = I.skipped or {}
    if #skipped > 0 then
        n = n + 1
        local hdr = Row(n)
        hdr.q = nil hdr.drop = nil hdr.pt:Hide() hdr.sel:Hide()
        hdr:ClearAllPoints() hdr:SetPoint("TOPLEFT", 10, y - 4)
        hdr.text:SetText("|cffffd200Skipped|r") hdr.why:SetText("") hdr.btn:Hide() hdr:Show()
        y = y - 22
        for i = 1, math.min(8, #skipped) do Add(skipped[i], "skipped by you - untick to bring it back", "skip", "|cff999999") end
    end
    -- abandoned skipped quests, newest first, with where to pick them up again
    local drops = {}
    for id, d in pairs(DB().dropped or {}) do drops[#drops + 1] = { id = id, d = d } end
    table.sort(drops, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
    if #drops > 0 then
        n = n + 1
        local hdr = Row(n)
        hdr.q = nil hdr.drop = nil hdr.pt:Hide() hdr.sel:Hide()
        hdr:ClearAllPoints() hdr:SetPoint("TOPLEFT", 10, y - 4)
        hdr.text:SetText("|cffffd200Abandoned - pick up again|r") hdr.why:SetText("") hdr.btn:Hide() hdr:Show()
        y = y - 22
        for i = 1, math.min(6, #drops) do
            local e = drops[i]
            n = n + 1
            local row = Row(n)
            row.q = { id = e.id, title = e.d.t, level = e.d.l }
            row.drop = e.d
            row.sel:Hide()
            row:ClearAllPoints() row:SetPoint("TOPLEFT", 10, y)
            row.text:SetText(("|cffbbbbbb%s%s|r"):format(e.d.l and ("[" .. e.d.l .. "] ") or "", e.d.t or "?"))
            local g = e.d.g
            local where = g and g.n and ("from " .. g.n) or "giver not recorded"
            if g and g.m and C_Map and C_Map.GetMapInfo then
                local info = C_Map.GetMapInfo(g.m)
                if info and info.name then where = where .. " - " .. info.name end
            end
            row.why:SetText(where)
            row.btn:Hide()
            row.pt:SetShown(g and g.m and true or false)
            row:Show()
            y = y - 32
        end
    end
    for i = 1, n do if SP.rows[i].q and not SP.rows[i].drop then SP.rows[i].btn:Show() end end
    for i = n + 1, #SP.rows do SP.rows[i]:Hide() end
    SP.abandon:SetText(("Abandon skipped (%d)"):format(#skipped))
    SP.abandon:SetEnabled(#skipped > 0)
    SP.skipAll:SetText(("Skip all (%d)"):format(#hints))
    SP.skipAll:SetEnabled(#hints > 0)
    SP:SetHeight(-y + 36)
end

local function ShowPanel()
    local host = LogHost()
    if not host then return end
    if not SP then MakePanel() end
    SP:SetParent(host)
    SP:SetFrameStrata("HIGH")
    SP:ClearAllPoints()
    local right, sw = host:GetRight(), UIParent:GetRight()
    local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if right and sw and right * scale + 340 > sw then
        SP:SetPoint("TOPRIGHT", _G.QuestScrollFrame or host, "TOPLEFT", -6, 0)
    else
        SP:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    end
    if _G.UglyUIFinderPanel then UglyUIFinderPanel:Hide() end   -- same spot as Group quests
    SP:Show()
    ns.QuestSkipRefresh()
end

function ns.QuestSkipPanelToggle()
    if SP and SP:IsShown() then SP:Hide() else ShowPanel() end
end

local function Button()
    local host = LogHost()
    if not host then return end
    if not spBtn then
        local list = _G.QuestScrollFrame or host
        spBtn = CreateFrame("Button", "UglyUISkipListButton", host, "UIPanelButtonTemplate")
        spBtn:SetSize(92, 20)
        spBtn:SetText("Skip list")
        local nav = host == _G.QuestMapFrame and _G.WorldMapFrame and WorldMapFrame.NavBar
        if nav then
            -- right end of the map's breadcrumb bar (Group quests sits just left of it)
            spBtn:SetPoint("RIGHT", nav, "RIGHT", -4, 0)
            spBtn:SetFrameLevel(nav:GetFrameLevel() + 10)
        elseif _G.UglyUIGroupQuestsButton then
            spBtn:SetPoint("LEFT", UglyUIGroupQuestsButton, "RIGHT", 4, 0)
            spBtn:SetFrameLevel(host:GetFrameLevel() + 30)
        else
            spBtn:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 4, 4)
            spBtn:SetFrameLevel(host:GetFrameLevel() + 30)
        end
        spBtn:SetScript("OnClick", ns.QuestSkipPanelToggle)
        spBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Skip list")
            GameTooltip:AddLine("Quests that look worth skipping, the ones you've skipped, and a button to abandon them all.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        spBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        host:HookScript("OnHide", function() if SP then SP:Hide() end end)
    end
    spBtn:Show()
    ns.QuestSkipRefresh()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_REMOVED", "ADDON_LOADED", "QUEST_ACCEPTED" }) do pcall(ev.RegisterEvent, ev, e) end
local soon
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if not ns.GetDB then return end
    local Q = ns.GetDB().quests
    if Q and Q.dropped then
        if e == "QUEST_ACCEPTED" then
            local id = a2 or a1
            if id and Q.dropped[id] then Q.dropped[id] = nil end
        elseif e == "PLAYER_ENTERING_WORLD" then
            local old = time() - 30 * 86400
            for id, d in pairs(Q.dropped) do if (d.at or 0) < old then Q.dropped[id] = nil end end
        end
    end
    if e == "PLAYER_ENTERING_WORLD" then C_Timer.After(5, function() ns.Try("Quest log", Prune) end) end
    if soon then return end
    soon = true
    C_Timer.After(0.5, function()
        soon = nil
        ns.Try("Quest log", Button)
    end)
end)
