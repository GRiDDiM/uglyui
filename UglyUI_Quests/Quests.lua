-- UglyUI - Quests
-- Replaces Blizzard's quest tracker with a themed one:
--   * quests grouped by zone (yours first), colored by level, objectives with progress bars
--   * click a quest and the waypoint arrow points at it; right-click for a menu (map, log, share, hide, abandon)
--   * soft blue areas on the world map where each quest's objectives are (gold where you turn it in)
-- Quest locations come from the game's own quest map data.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "quests",
    defaults = {
        enabled    = true,
        hideBlizz  = true,     -- hide Blizzard's tracker
        show       = "all",    -- "all" quests or just this "zone"
        width      = 250,
        fontSize   = 12,
        maxHeight  = 480,
        bars       = true,     -- progress bars under counted objectives
        levels     = true,     -- [12] before quest names
        doneFirst  = false,    -- finished quests at the top of their zone
        collapsed  = false,
        hidden     = {},       -- [questID] = true: hidden from the tracker
        marked     = {},       -- [questID] = title: quests you marked important yourself (right-click a quest)
        folded     = {},       -- [zone] = true: zone header folded
        autoArrow  = true,     -- point the arrow at quests you accept
        flash      = true,     -- flash an objective when it moves forward
        bgAlpha    = 0.55,
        areas      = true,     -- blue areas on the world map
        areaSize   = 7,        -- % of the map's width
        areaAlpha  = 0.35,
        areaColors = true,     -- areas glow in the quest's level color (off = all blue)
        areaLevels = true,     -- level numbers on quest areas and quest givers
        turnIns    = true,     -- gold areas where finished quests go
        mapShow    = "all",    -- areas for "all" quests in your log, or just the one the "arrow" points at
        skin       = true,     -- quest and gossip windows in UglyUI's look
        autoAccept = true,     -- take quests from NPCs without clicking Accept (hold Shift to skip)
        autoTurnIn = true,     -- hand in finished quests without clicking (stops when you must pick a reward)
        autoTrivial = false,   -- ...also auto-take grey (low level) quests
        callouts   = true,     -- tell your party about quest progress (only while grouped)
        callItems  = false,    -- ...each quest item you pick up (Wolf Pelt: 3/8)
        callStep   = false,    -- ...every step of every objective, kills too (Wolves slain: 3/8)
        callDone   = true,     -- ...when a quest is ready to turn in
        callAccept = false,    -- ...when you pick up a quest
        callTurnIn = false,    -- ...when you turn one in
        callRaid   = false,    -- ...in raids too (goes to your raid group only)
        givers     = true,     -- "!" for quests you can pick up
        giverBelow = 5,        -- show givers for quests down to this many levels under you
        giverAbove = 3,        -- ...and up to this many over
        giversGame = true,     -- use the game's own "available quests" data when it has some
        giversSeen = true,     -- use quest givers your characters have met
        givers_db  = {},       -- [questID] = { m, x, y, n = npc, t = title, l = level, f = faction }
        enders_db  = {},       -- [questID] = { m, x, y, n = npc }
        point      = { "TOPRIGHT", "TOPRIGHT", -40, -250 },
    },
}
ns.RegisterModule(M)


local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local BLUE = { 0.25, 0.6, 1 }
local GOLD = { 1, 0.8, 0.2 }

---------------------------------------------------------------------------
-- Quest log (works on both the old and the new quest API)
---------------------------------------------------------------------------
local function NumEntries()
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then return (C_QuestLog.GetNumQuestLogEntries()) or 0 end
    return GetNumQuestLogEntries and (GetNumQuestLogEntries()) or 0
end

-- title, level, isHeader, questID, isComplete
local function Entry(i)
    if C_QuestLog and C_QuestLog.GetInfo then
        local t = C_QuestLog.GetInfo(i)
        if not t then return end
        local done = t.questID and C_QuestLog.IsComplete and C_QuestLog.IsComplete(t.questID)
        return t.title, t.level, t.isHeader, t.questID, done, t.isHidden
    elseif GetQuestLogTitle then
        local title, level, _, isHeader, _, isComplete, _, qid = GetQuestLogTitle(i)
        return title, level, isHeader, qid, isComplete == 1
    end
end

-- { {text, done, have, need, type}, ... }   type: "item", "monster", "object"... when the game says
local function Objectives(qid, i)
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                if o.text and o.text ~= "" then out[#out + 1] = { o.text, o.finished, o.numFulfilled, o.numRequired, o.type } end
            end
            return out
        end
    end
    if GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for j = 1, GetNumQuestLeaderBoards(i) or 0 do
            local text, otype, finished = GetQuestLogLeaderBoard(j, i)
            if text then
                local have, need = text:match("(%d+)%s*/%s*(%d+)")
                out[#out + 1] = { text, finished, tonumber(have), tonumber(need), otype }
            end
        end
    end
    return out
end

local function SelectQuest(qid, i)
    if C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, qid)
    elseif SelectQuestLogEntry then SelectQuestLogEntry(i) end
end

-- How far below your level a quest stays green (still worth experience) before it turns grey.
-- Classic's rule: 5 levels up to level 5, then 5 + level/10 (8 at 30), 1 + level/5 from 40, 9 at 60. WoW Forever's
-- own color function greys quests out at only ~5 below, so green quests showed grey on the map; the game's range
-- only wins when it's wider than classic's.
local function GreenRange(L)
    L = L or UnitLevel("player") or 1
    local r
    if L <= 5 then r = 5 elseif L <= 39 then r = 5 + math.floor(L / 10) elseif L <= 59 then r = 1 + math.floor(L / 5) else r = 9 end
    local api = (GetQuestGreenRange and select(2, pcall(GetQuestGreenRange)))
        or (UnitQuestTrivialLevelRange and select(2, pcall(UnitQuestTrivialLevelRange, "player")))
    if type(api) == "number" and api > r then r = api end
    return r
end
ns.QuestGreenRange = GreenRange
-- grey only when the quest is below your green range
local function IsTrivialLevel(level)
    local L = UnitLevel("player") or 1
    return level and level > 0 and level < L - GreenRange(L) or false
end
ns.QuestIsTrivialLevel = IsTrivialLevel
local QCOL = {
    red = { 1, 0.1, 0.1 }, orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, grey = { 0.5, 0.5, 0.5 },
}
local function LevelColor(level)
    if not level or level <= 0 then return 1, 0.82, 0 end
    local L = UnitLevel("player") or 1
    local d = level - L
    local c
    if d >= 5 then c = QCOL.red elseif d >= 3 then c = QCOL.orange elseif d >= -2 then c = QCOL.yellow
    elseif not IsTrivialLevel(level) then c = QCOL.green else c = QCOL.grey end
    return c[1], c[2], c[3]
end
ns.QuestLevelColor = LevelColor

-- level number in its difficulty color
local function LevelText(level)
    local r, g, b = LevelColor(level)
    return ("|cff%02x%02x%02x%d|r"):format(r * 255, g * 255, b * 255, level)
end

local function QuestMap(qid)
    if C_QuestLog and C_QuestLog.GetQuestUiMapID then
        local ok, m = pcall(C_QuestLog.GetQuestUiMapID, qid)
        if ok and m and m ~= 0 then return m end
    end
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
end

-- read the whole log: zones = { {name, quests = { {id, i, title, level, done, objs} } } }
local function ReadLog()
    local zones, cur = {}, nil
    local count = 0
    for i = 1, NumEntries() do
        local title, level, isHeader, qid, done, hiddenQ = Entry(i)
        if isHeader then
            cur = { name = title or "?", quests = {}, i = #zones + 1 }
            zones[#zones + 1] = cur
        elseif qid and title and not hiddenQ and not (ns.QuestSkipped and ns.QuestSkipped(qid)) then
            count = count + 1
            if not cur then cur = { name = "Quests", quests = {}, i = 0 } zones[#zones + 1] = cur end
            local objs = Objectives(qid, i)
            if not done and #objs > 0 then
                done = true
                for _, o in ipairs(objs) do if not o[2] then done = false break end end
            end
            cur.quests[#cur.quests + 1] = { id = qid, i = i, title = title, level = level, done = done, objs = objs }
        end
    end
    return zones, count
end

---------------------------------------------------------------------------
-- Tracker window
---------------------------------------------------------------------------
local T = CreateFrame("Frame", "UglyUIQuests", UIParent)
T:SetSize(250, 40)
T:SetMovable(true)
T:SetClampedToScreen(true)
T:SetFrameStrata("LOW")
T:Hide()
T.bg = T:CreateTexture(nil, "BACKGROUND")
T.bg:SetAllPoints()
T.line = T:CreateTexture(nil, "BORDER")
T.line:SetPoint("TOPLEFT") T.line:SetPoint("TOPRIGHT") T.line:SetHeight(2)
T.head = CreateFrame("Button", nil, T)
T.head:SetPoint("TOPLEFT") T.head:SetPoint("TOPRIGHT") T.head:SetHeight(22)
T.head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
T.title = T.head:CreateFontString(nil, "OVERLAY")
T.title:SetFont(font, 13, "OUTLINE")
T.title:SetPoint("LEFT", 8, 0)
T.fold = T.head:CreateFontString(nil, "OVERLAY")
T.fold:SetFont(font, 14, "OUTLINE")
T.fold:SetPoint("RIGHT", -8, 0)
T.mode = T.head:CreateFontString(nil, "OVERLAY")
T.mode:SetFont(font, 10, "OUTLINE")
T.mode:SetPoint("RIGHT", T.fold, "LEFT", -8, 0)
T.mode:SetTextColor(0.7, 0.7, 0.75)
ns.CreateMover(T, "Quest tracker", function(p) db.quests.point = p end)

local rows, used = {}, 0
local lastCount = {}   -- objective progress, for flashes
local flashes = {}     -- ["qid:n"] = time

local function Row()
    used = used + 1
    local r = rows[used]
    if not r then
        r = CreateFrame("Button", nil, T)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.text = r:CreateFontString(nil, "OVERLAY")
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(true)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.07)
        r.hl:Hide()
        r.mark = r:CreateTexture(nil, "OVERLAY")
        r.mark:SetTexture(ns.MEDIA .. "Arrow.tga")
        r.mark:SetSize(14, 14)
        r.mark:SetPoint("RIGHT", r, "LEFT", 2, 0)
        r.bar = CreateFrame("StatusBar", nil, r)
        r.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        r.bar:SetHeight(3)
        r.bar.bg = r.bar:CreateTexture(nil, "BACKGROUND")
        r.bar.bg:SetAllPoints()
        r.bar.bg:SetColorTexture(1, 1, 1, 0.1)
        r.flash = r:CreateTexture(nil, "BACKGROUND")
        r.flash:SetAllPoints()
        r.flash:SetTexture(ns.SOFT)
        r.flash:SetBlendMode("ADD")
        r.flash:SetAlpha(0)
        r:SetScript("OnEnter", function(self) if self.q then self.hl:Show() M.Tooltip(self) end end)
        r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, btn) M.Click(self, btn) end)
        rows[used] = r
    end
    r.q, r.zone, r.flashKey = nil, nil, nil
    r.mark:Hide() r.bar:Hide() r.flash:SetAlpha(0)
    r:Show()
    return r
end

local function Place(r, y, indent, text, size, cr, cg, cb)
    local w = db.quests.width
    r.text:SetFont(font, size, "OUTLINE")
    r.text:SetTextColor(cr, cg, cb)
    r.text:ClearAllPoints()
    r.text:SetPoint("TOPLEFT", r, "TOPLEFT", indent, 0)
    r.text:SetWidth(w - indent - 12)
    r.text:SetText(text)
    local h = math.max(size + 2, r.text:GetStringHeight() + 2)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", T, "TOPLEFT", 6, -y)
    r:SetSize(w - 12, h)
    return h
end

local refreshPending
function M.Refresh()
    refreshPending = nil
    if not db or not db.quests.enabled then T:Hide() return end
    local Q = db.quests
    local fs = Q.fontSize
    for _, r in ipairs(rows) do r:Hide() end
    used = 0
    local zones, count = ReadLog()
    local maxQ = (MAX_QUESTLOG_QUESTS or 25)
    T.title:SetText(("Quests  |cffaaaaaa%d/%d|r"):format(count, maxQ))
    T.fold:SetText(Q.collapsed and "+" or "-")
    T.mode:SetText(Q.show == "zone" and "this zone" or "all")
    T:SetWidth(Q.width)
    local br, bg, bb = ns.BorderRGB()
    T.line:SetColorTexture(br, bg, bb, 0.9)
    T.bg:SetColorTexture(0.02, 0.02, 0.04, Q.bgAlpha)
    if count == 0 and Q.collapsed == false then T:SetHeight(24) T:SetShown(true) return end
    if Q.collapsed then T:SetHeight(22) T:Show() return end

    local here = GetRealZoneText and GetRealZoneText() or ""
    table.sort(zones, function(a, b)
        local ah, bh = a.name == here, b.name == here
        if ah ~= bh then return ah end
        return a.i < b.i   -- keep the quest log's order (an unstable sort made zones jump around)
    end)
    -- focused on one zone (/ufocus): only its quests, as long as there are any
    local focus = ns.FocusTracker and ns.FocusTracker()
    if focus then
        local has = false
        for _, z in ipairs(zones) do if z.name == focus and #z.quests > 0 then has = true end end
        if not has then focus = nil end
    end
    if focus then T.mode:SetText("focus") end
    local arrowQ = ns.ArrowQuest and ns.ArrowQuest()
    local y, more = 26, 0
    local now = GetTime()
    for _, z in ipairs(zones) do
        local list = {}
        for _, q in ipairs(z.quests) do if not Q.hidden[q.id] then list[#list + 1] = q end end
        local show = #list > 0 and (Q.show == "all" or z.name == here or (arrowQ and (function()
            for _, q in ipairs(list) do if q.id == arrowQ then return true end end end)()))
        if focus then show = #list > 0 and z.name == focus end
        if show then
            if Q.doneFirst then table.sort(list, function(a, b) if a.done ~= b.done then return a.done end return a.i < b.i end) end
            if y > Q.maxHeight then more = more + #list
            else
                local zr = Row()
                zr.zone = z.name
                local folded = Q.folded[z.name]
                y = y + Place(zr, y, 0, (folded and "+ " or "- ") .. (ns.QuestZoneMark and ns.QuestZoneMark(z.name) or "") .. z.name .. (folded and ("  |cff888888(" .. #list .. ")|r") or ""),
                    fs, br, bg, bb) + 2
                if not folded then
                    for _, q in ipairs(list) do
                        if y > Q.maxHeight then more = more + 1
                        else
                            local r = Row()
                            r.q = q
                            local lr, lg, lb = LevelColor(q.level)
                            local name = (Q.levels and q.level and ("[" .. q.level .. "] ") or "") .. q.title
                            if q.done then name = name .. "  |cff44ff66(turn in)|r" end
                            y = y + Place(r, y, 10, name, fs + 1, lr, lg, lb)
                            if q.id == arrowQ then
                                r.mark:SetVertexColor(br, bg, bb) r.mark:SetRotation(-math.pi / 2) r.mark:Show()
                            end
                            if not q.done then
                                for n, o in ipairs(q.objs) do
                                    if y <= Q.maxHeight + 60 then
                                        local orow = Row()
                                        orow.q = q
                                        local txt = o[1]
                                        local cr, cg, cb = 0.85, 0.85, 0.85
                                        if o[2] then txt = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t " .. txt cr, cg, cb = 0.45, 0.85, 0.45
                                        else txt = "- " .. txt end
                                        local h = Place(orow, y, 22, txt, fs, cr, cg, cb)
                                        local key = q.id .. ":" .. n
                                        if o[3] and lastCount[key] and o[3] > lastCount[key] then flashes[key] = now end
                                        lastCount[key] = o[3]
                                        orow.flashKey = key
                                        if Q.bars and o[4] and o[4] > 1 and not o[2] then
                                            orow.bar:ClearAllPoints()
                                            orow.bar:SetPoint("TOPLEFT", orow, "TOPLEFT", 30, -h)
                                            orow.bar:SetWidth(Q.width - 70)
                                            orow.bar:SetMinMaxValues(0, o[4])
                                            orow.bar:SetValue(o[3] or 0)
                                            orow.bar:SetStatusBarColor(br, bg, bb)
                                            orow.bar:Show()
                                            h = h + 5
                                            orow:SetHeight(h)
                                        end
                                        y = y + h
                                    end
                                end
                            end
                            y = y + 4
                        end
                    end
                end
                y = y + 4
            end
        end
    end
    if more > 0 then
        local r = Row()
        y = y + Place(r, y, 0, ("+ %d more (make the tracker taller in /ugly > Quests)"):format(more), fs - 1, 0.6, 0.6, 0.6)
    end
    T:SetHeight(y + 4)
    T:Show()
    if ns.QuestAreasRefresh then ns.QuestAreasRefresh() end
end

local function Soon()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.2, function() if refreshPending then M.Refresh() end end)
end
ns.QuestsChanged = Soon

-- objective flash
T:SetScript("OnUpdate", function()
    if not db or not db.quests.flash or next(flashes) == nil then return end
    local now = GetTime()
    for _, r in ipairs(rows) do
        if r:IsShown() and r.flashKey and flashes[r.flashKey] then
            local a = 1 - (now - flashes[r.flashKey]) / 1.2
            if a <= 0 then flashes[r.flashKey] = nil r.flash:SetAlpha(0)
            else r.flash:SetVertexColor(0.3, 1, 0.4) r.flash:SetAlpha(a * 0.6) end
        end
    end
end)

T.head:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
        db.quests.show = db.quests.show == "all" and "zone" or "all"
    else
        db.quests.collapsed = not db.quests.collapsed
    end
    M.Refresh()
end)
T.head:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Quests")
    GameTooltip:AddLine("Click: fold / unfold", 1, 1, 1)
    GameTooltip:AddLine("Right-click: all quests / just this zone", 1, 1, 1)
    GameTooltip:AddLine("Unlock the bars (/ugly) to move it.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
T.head:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Clicks, tooltip, menu
---------------------------------------------------------------------------
local function PointAt(q)
    if ns.MissionPickQuest and ns.MissionPickQuest(q.id) then Soon() return end   -- a quest mission does it next, arrow included
    if ns.ArrowSetQuest then
        if ns.ArrowQuest() == q.id then ns.ArrowSetQuest(nil) else ns.ArrowSetQuest(q.id) end
    elseif C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        pcall(C_SuperTrack.SetSuperTrackedQuestID, q.id)
    end
    Soon()
end

local function OpenLog(q)
    if QuestMapFrame_OpenToQuestDetails then pcall(QuestMapFrame_OpenToQuestDetails, q.id) return end
    if QuestLogFrame then
        ShowUIPanel(QuestLogFrame)
        if QuestLog_SetSelection then pcall(QuestLog_SetSelection, q.i) else SelectQuestLogEntry(q.i) end
        if QuestLog_Update then pcall(QuestLog_Update) end
    elseif ToggleQuestLog then ToggleQuestLog() end
end

local function ShowMap(q)
    local m = QuestMap(q.id)
    if OpenWorldMap then pcall(OpenWorldMap, m)
    elseif WorldMapFrame then ShowUIPanel(WorldMapFrame) if m then pcall(WorldMapFrame.SetMapID, WorldMapFrame, m) end end
end

local menu = CreateFrame("Frame", "UglyUIQuestMenu", UIParent)
menu:SetFrameStrata("DIALOG")
menu:SetSize(170, 10)
menu:Hide()
menu:EnableMouse(true)
menu.bg = menu:CreateTexture(nil, "BACKGROUND")
menu.bg:SetAllPoints()
menu.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
menu.edge = menu:CreateTexture(nil, "BORDER")
menu.edge:SetPoint("TOPLEFT") menu.edge:SetPoint("TOPRIGHT") menu.edge:SetHeight(2)
menu.items = {}
tinsert(UISpecialFrames, "UglyUIQuestMenu")
menu:SetScript("OnUpdate", function(self, dt)
    if self:IsMouseOver(8, -8, -8, 8) then self.away = 0 return end
    self.away = (self.away or 0) + dt
    if self.away > 1.5 then self:Hide() end
end)

-- quests you marked important yourself: they count as "important" everywhere (quest details, skip hints)
function ns.QuestMarked(qid)
    local m = db and db.quests.marked
    return qid ~= nil and type(m) == "table" and m[qid] ~= nil
end
local function ToggleImportant(q)
    db.quests.marked = db.quests.marked or {}
    local m = db.quests.marked
    if m[q.id] then
        m[q.id] = nil
        ns.P(("no longer marked important: %s"):format(q.title or "quest"))
    else
        m[q.id] = q.title or true
        if ns.QuestSkipped and ns.QuestSkipped(q.id) and ns.QuestSkipToggle then ns.QuestSkipToggle(q) end   -- important = not skipped
        ns.P(("marked important: %s - it won't be called skippable."):format(q.title or "quest"))
    end
    if ns.QuestLogRefresh then ns.QuestLogRefresh() end
    Soon()
end

-- opts.fromMap: opened from the world map (sits above it, no "show on map"); opts.cursor: open at the mouse
local function OpenMenu(anchor, q, opts)
    opts = opts or {}
    local skipped = ns.QuestSkipped and ns.QuestSkipped(q.id)
    local marked = ns.QuestMarked(q.id)
    local acts = {
        { (ns.ArrowQuest and ns.ArrowQuest() == q.id) and "Stop pointing the arrow" or "Point the arrow here", function() PointAt(q) end },
        not opts.fromMap and { "Show on the world map", function() ShowMap(q) end } or nil,
        { "Open in the quest log", function() OpenLog(q) end },
        { "Share with my group", function() SelectQuest(q.id, q.i) if QuestLogPushQuest then QuestLogPushQuest() end end },
        { marked and "Unmark important" or "|cffffd100Mark as important|r", function() ToggleImportant(q) end },
        ns.QuestSkipToggle and { skipped and "Unskip" or "|cffff8c33Skip this quest|r", function()
            if not skipped and marked then db.quests.marked[q.id] = nil end   -- skipping it un-marks it
            ns.QuestSkipToggle(q)
            Soon()
        end } or nil,
        { "Hide from the tracker", function() db.quests.hidden[q.id] = true Soon() ns.P("hidden '" .. (q.title or "quest") .. "'. /ugly > Quests shows them again.") end },
        { "|cffff6060Abandon...|r", function()
            SelectQuest(q.id, q.i)
            if C_QuestLog and C_QuestLog.SetAbandonQuest then C_QuestLog.SetAbandonQuest() elseif SetAbandonQuest then SetAbandonQuest() end
            local d = StaticPopup_Show("ABANDON_QUEST", q.title)
            if d and opts.fromMap and d.SetFrameStrata then d:SetFrameStrata("FULLSCREEN_DIALOG") d:Raise() end   -- not hidden under the map
        end },
    }
    do local packed = {} for i = 1, 10 do if acts[i] then packed[#packed + 1] = acts[i] end end acts = packed end
    if ns.QuestLFG and ns.QuestLFMPicker then
        table.insert(acts, 5, { "LFG in chat", function() ns.QuestLFG(q) end })
        table.insert(acts, 6, { "LFM in chat (healer / tank / dps)...", function()
            if ns.QuestAdvertise then ns.QuestAdvertise(q, anchor) else ns.QuestLFMPicker(q, anchor) end end })
    end
    local r, g, b = ns.BorderRGB()
    menu.edge:SetColorTexture(r, g, b, 1)
    for i, a in ipairs(acts) do
        local it = menu.items[i]
        if not it then
            it = CreateFrame("Button", nil, menu)
            it:SetSize(166, 20)
            it:SetPoint("TOPLEFT", 2, -4 - (i - 1) * 20)
            it.t = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            it.t:SetPoint("LEFT", 8, 0)
            it.hl = it:CreateTexture(nil, "HIGHLIGHT")
            it.hl:SetAllPoints()
            it.hl:SetColorTexture(1, 1, 1, 0.1)
            menu.items[i] = it
        end
        it.t:SetText(a[1])
        it:SetScript("OnClick", function() menu:Hide() a[2]() end)
        it:Show()
    end
    for i = #acts + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetHeight(#acts * 20 + 8)
    menu:ClearAllPoints()
    if opts.cursor then
        local x, y = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc + 6, y / sc - 6)
    else
        menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 0)
    end
    menu:SetFrameStrata(opts.fromMap and "FULLSCREEN_DIALOG" or "DIALOG")   -- the world map can be FULLSCREEN
    menu:Raise()
    menu.away = 0
    menu:Show()
end

function M.Click(r, btn)
    if r.zone then
        db.quests.folded[r.zone] = not db.quests.folded[r.zone] or nil
        M.Refresh()
        return
    end
    local q = r.q
    if not q then return end
    if btn == "RightButton" then OpenMenu(r, q)
    elseif IsShiftKeyDown() then OpenLog(q)
    elseif IsControlKeyDown() then ShowMap(q)
    else PointAt(q) end
end

function M.Tooltip(r)
    local q = r.q
    GameTooltip:SetOwner(r, "ANCHOR_LEFT")
    GameTooltip:AddLine(q.title, LevelColor(q.level))
    for _, o in ipairs(q.objs) do
        GameTooltip:AddLine((o[2] and "|cff55dd55" or "|cffdddddd") .. o[1] .. "|r")
    end
    if q.done then GameTooltip:AddLine("Ready to turn in", 0.3, 1, 0.4) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: point the arrow here", 0.7, 0.7, 0.75)
    GameTooltip:AddLine("Shift-click: quest log   Ctrl-click: map", 0.7, 0.7, 0.75)
    GameTooltip:AddLine("Right-click: more", 0.7, 0.7, 0.75)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Blue areas on the world map
---------------------------------------------------------------------------
local areas, areaUsed = {}, 0
local areaToggle, giverToggle

local function Canvas() return WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child end

local function QuestInfoByID()
    local byId = {}
    local zones = ReadLog()
    for _, z in ipairs(zones) do for _, q in ipairs(z.quests) do byId[q.id] = q end end
    return byId
end

-- Right-click the game's own quest markers on the map: the same menu as the tracker (skip, important, abandon...)
-- Skipped quests aren't in ReadLog, so build a bare one from the quest log for those (so you can unskip them).
local function QuestStub(qid)
    local i = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
    if not i then return end   -- not in your log: nothing to skip or abandon
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
    local sk = db.quests.skip and db.quests.skip[qid]
    return { id = qid, i = i, title = title or (type(sk) == "string" and sk) or "quest", objs = {} }
end
local function PinRightClick(pin, btn)
    if btn ~= "RightButton" then return end
    local qid = pin.questID
    if type(qid) ~= "number" or qid <= 0 then return end
    -- right-click on the map also means "zoom out": stay on this map
    local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if map then C_Timer.After(0, function()
        if WorldMapFrame:GetMapID() ~= map then pcall(WorldMapFrame.SetMapID, WorldMapFrame, map) end
    end) end
    local q = QuestInfoByID()[qid] or QuestStub(qid)
    if q then OpenMenu(pin, q, { cursor = true, fromMap = true }) end
end
local function HookMapPins()
    if not (WorldMapFrame and WorldMapFrame.EnumerateAllPins) then return end
    for pin in WorldMapFrame:EnumerateAllPins() do
        -- pins are reused, so the handler reads pin.questID when clicked, not now
        if not pin.uglyRightClick and pin.HookScript and type(pin.questID) == "number" then
            pin.uglyRightClick = true
            pin:HookScript("OnMouseUp", function(self, btn) ns.Guard("Quests", PinRightClick, self, btn) end)
        end
    end
end
local pinHookSoon
local function HookMapPinsSoon()
    if pinHookSoon then return end
    pinHookSoon = true
    C_Timer.After(0.1, function() pinHookSoon = nil ns.Guard("Quests", HookMapPins) end)
end

local function Area(canvas)
    areaUsed = areaUsed + 1
    local a = areas[areaUsed]
    if not a then
        a = CreateFrame("Button", nil, canvas)
        -- a faint dark halo under the glow, so yellow/orange areas still stand out on the sandy maps
        a.shade = a:CreateTexture(nil, "BACKGROUND")
        a.shade:SetTexture(ns.SOFT)
        a.shade:SetPoint("CENTER")
        a.blob = a:CreateTexture(nil, "ARTWORK")
        a.blob:SetTexture(ns.SOFT)
        a.blob:SetPoint("CENTER")
        a.ring = a:CreateTexture(nil, "ARTWORK", nil, 1)
        a.ring:SetTexture(ns.SOFT)
        a.ring:SetBlendMode("ADD")
        a.ring:SetPoint("CENTER")
        a.dot = a:CreateTexture(nil, "OVERLAY")
        a.dot:SetTexture(ns.MEDIA .. "Soft.tga")
        a.dot:SetPoint("CENTER")
        -- level number, up and to the right of the spot like a badge
        a.lvl = a:CreateFontString(nil, "OVERLAY")
        a.lvl:SetFont(font, 12, "OUTLINE")
        a.lvl:SetPoint("BOTTOMLEFT", a, "CENTER", 7, 5)
        a.lvl:SetShadowColor(0, 0, 0, 1)
        a.lvl:SetShadowOffset(1, -1)
        a:SetScript("OnEnter", function(self) if self.q then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.q.title, LevelColor(self.q.level))
            if self.q.level and self.q.level > 0 then GameTooltip:AddLine("Level " .. self.q.level, LevelColor(self.q.level)) end
            for _, o in ipairs(self.q.objs) do GameTooltip:AddLine((o[2] and "|cff55dd55" or "|cffdddddd") .. o[1] .. "|r") end
            if self.q.done then GameTooltip:AddLine("Turn it in here", 1, 0.8, 0.2) end
            GameTooltip:AddLine("Click: point the arrow here", 0.7, 0.7, 0.75)
            GameTooltip:AddLine("Right-click: skip, mark important, abandon...", 0.7, 0.7, 0.75)
            GameTooltip:Show()
        end end)
        a:SetScript("OnLeave", function() GameTooltip:Hide() end)
        a:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        a:SetScript("OnClick", function(self, btn)
            if not self.q then return end
            if btn == "RightButton" then OpenMenu(self, self.q, { cursor = true, fromMap = true }) else PointAt(self.q) end
        end)
        areas[areaUsed] = a
    end
    a:SetParent(canvas)
    a.lvl:Hide()
    a:Show()
    return a
end

function ns.QuestAreasRefresh()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    for _, a in ipairs(areas) do a:Hide() end
    areaUsed = 0
    if areaToggle then areaToggle:SetChecked(db.quests.areas) end
    if giverToggle then giverToggle:SetChecked(db.quests.givers) end
    if M.HideGivers then M.HideGivers() end
    if not db.quests.enabled then return end
    if not db.quests.areas then
        local canvas, map = Canvas(), WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
        if canvas and map then M.DrawGivers(canvas, map, QuestInfoByID()) end
        return
    end
    local canvas = Canvas()
    local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if not (canvas and map) then return end
    local spots = {}
    if C_QuestLog and C_QuestLog.GetQuestsOnMap then
        local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
        if ok and type(list) == "table" then
            for _, q in ipairs(list) do if q.questID and q.x then spots[#spots + 1] = { q.questID, q.x, q.y } end end
        end
    end
    local pMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if #spots == 0 and map == pMap and ns.QuestsOnMap then spots = ns.QuestsOnMap(map) end
    local byId = QuestInfoByID()
    -- turn-ins the game has no spot for: where you turned them in before (another character, maybe)
    local have = {}
    for _, sp in ipairs(spots) do have[sp[1]] = true end
    for id, q in pairs(byId) do
        local e = q.done and db.quests.enders_db[id]
        if e and e.m == map and not have[id] then spots[#spots + 1] = { id, e.x, e.y } end
    end
    M.DrawGivers(canvas, map, byId)
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local size = W * db.quests.areaSize / 100
    local arrowQ = ns.ArrowQuest and ns.ArrowQuest()
    local shown = {}
    for _, s in ipairs(spots) do
        local q = byId[s[1]]
        if q and not db.quests.hidden[q.id] and (not q.done or db.quests.turnIns)
           and (db.quests.mapShow ~= "arrow" or q.id == arrowQ) then
            shown[#shown + 1] = { s = s, q = q }
        end
    end
    -- a lone area is hard to spot (stacked ones glow brighter together), so lone ones are drawn bigger and bolder
    local near = (db.quests.areaSize / 100) * 1.2
    for i, e in ipairs(shown) do
        local n = 0
        for j, o in ipairs(shown) do
            if i ~= j and math.abs(o.s[2] - e.s[2]) < near and math.abs(o.s[3] - e.s[3]) < near then n = n + 1 end
        end
        e.lone = n == 0
    end
    local colored = db.quests.areaColors
    local tagged, tagList = {}, {}   -- quests sharing a spot get one label: "14 16"
    for _, e in ipairs(shown) do
        local s, q = e.s, e.q
        local a = Area(canvas)
        a.q = q
        local c = BLUE
        if q.done then c = GOLD
        elseif colored and q.level and q.level > 0 then c = { LevelColor(q.level) } end
        local picked = q.id == arrowQ
        local sz = (q.done and size * 0.55 or size) * (e.lone and 1.35 or 1)
        local alpha = math.min(0.85, db.quests.areaAlpha * ((picked or e.lone) and 1.8 or 1))
        a:SetSize(sz * 0.3, sz * 0.3)
        a:ClearAllPoints()
        a:SetPoint("CENTER", canvas, "TOPLEFT", s[2] * W, -s[3] * H)
        a:SetFrameLevel(canvas:GetFrameLevel() + 2000)
        a.shade:SetSize(sz * 1.15, sz * 1.15)
        a.shade:SetVertexColor(0, 0, 0, (colored and not q.done) and alpha * 0.45 or 0)
        a.blob:SetSize(sz, sz)
        a.blob:SetVertexColor(c[1], c[2], c[3], colored and math.min(0.9, alpha * 1.2) or alpha)
        a.ring:SetSize(sz * 1.1, sz * 1.1)
        a.ring:SetVertexColor(c[1], c[2], c[3], picked and 0.5 or (e.lone and 0.35 or (colored and 0.15 or 0)))
        a.dot:SetSize(sz * (e.lone and 0.18 or 0.12), sz * (e.lone and 0.18 or 0.12))
        a.dot:SetVertexColor(1, 1, 1, 0.95)
        if db.quests.areaLevels and q.level and q.level > 0 then
            local key = math.floor(s[2] * 40) .. ":" .. math.floor(s[3] * 40)
            local t = tagged[key]
            if not t then t = { a = a, lv = {} } tagged[key] = t tagList[#tagList + 1] = t end
            t.lv[q.level] = true
        end
    end
    local fsz = math.max(10, math.min(17, W * 0.012))
    for _, t in ipairs(tagList) do
        local lv = {}
        for l in pairs(t.lv) do lv[#lv + 1] = l end
        table.sort(lv)
        local parts = {}
        for i, l in ipairs(lv) do
            if i > 3 then parts[#parts + 1] = "|cffaaaaaa+|r" break end
            parts[#parts + 1] = LevelText(l)
        end
        t.a.lvl:SetFont(font, fsz, "OUTLINE")
        t.a.lvl:SetText(table.concat(parts, " "))
        t.a.lvl:Show()
    end
end

---------------------------------------------------------------------------
-- Quest givers ("!" on the map) for quests you don't have yet
---------------------------------------------------------------------------
local pins, pinUsed = {}, 0

local function Completed(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok then return done end
    end
    if IsQuestFlaggedCompleted then local ok, done = pcall(IsQuestFlaggedCompleted, id) if ok then return done end end
end

local function QuestLevel(id)
    if C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
        local ok, l = pcall(C_QuestLog.GetQuestDifficultyLevel, id)
        if ok and type(l) == "number" and l > 0 then return l end
    end
end

local function LevelOK(l)
    if not l or l <= 0 then return true end
    local p = UnitLevel("player") or 1
    return l >= p - db.quests.giverBelow and l <= p + db.quests.giverAbove
end

function M.HideGivers()
    for _, pin in ipairs(pins) do pin:Hide() end
    pinUsed = 0
end

local function Pin(canvas)
    pinUsed = pinUsed + 1
    local pin = pins[pinUsed]
    if not pin then
        pin = CreateFrame("Button", nil, canvas)
        pin.glow = pin:CreateTexture(nil, "BACKGROUND")
        pin.glow:SetTexture(ns.SOFT)
        pin.glow:SetBlendMode("ADD")
        pin.glow:SetPoint("CENTER")
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        pin.icon:SetAllPoints()
        pin.lvl = pin:CreateFontString(nil, "OVERLAY")
        pin.lvl:SetFont(font, 11, "OUTLINE")
        pin.lvl:SetPoint("BOTTOM", pin, "TOP", 0, 1)
        pin.lvl:SetShadowColor(0, 0, 0, 1)
        pin.lvl:SetShadowOffset(1, -1)
        pin:SetScript("OnEnter", function(self)
            local g = self.g
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(g.t or "Quest", 1, 0.82, 0)
            if g.l then GameTooltip:AddLine("Level " .. g.l, LevelColor(g.l)) end
            if g.n then GameTooltip:AddLine("From " .. g.n, 1, 1, 1) end
            GameTooltip:AddLine(g.src == "game" and "Available here" or "A quest giver you've met before", 0.6, 0.6, 0.65)
            GameTooltip:AddLine("Click: map pin + arrow here", 0.6, 0.6, 0.65)
            GameTooltip:Show()
        end)
        pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pin:SetScript("OnClick", function(self)
            local g = self.g
            if C_Map.SetUserWaypoint and UiMapPoint then
                pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(g.m, g.x, g.y))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
                if ns.ArrowSetQuest then ns.ArrowSetQuest(nil) end
            end
        end)
        pins[pinUsed] = pin
    end
    pin:SetParent(canvas)
    pin:Show()
    return pin
end

-- what the game itself says you can pick up on this map (if Forever has that data)
local function GameGivers(map)
    local out = {}
    if not (db.quests.giversGame and C_QuestLine and C_QuestLine.GetAvailableQuestLines) then return out end
    if C_QuestLine.RequestQuestLinesForMap then pcall(C_QuestLine.RequestQuestLinesForMap, map) end
    local ok, list = pcall(C_QuestLine.GetAvailableQuestLines, map)
    if ok and type(list) == "table" then
        for _, ql in ipairs(list) do
            if ql.questID and ql.x and not ql.isHidden then
                out[#out + 1] = { id = ql.questID, m = map, x = ql.x, y = ql.y, t = ql.questName, l = QuestLevel(ql.questID), src = "game" }
            end
        end
    end
    return out
end

function M.DrawGivers(canvas, map, byId)
    if not db.quests.givers then return end
    local list, seen = GameGivers(map), {}
    for _, g in ipairs(list) do seen[g.id] = true end
    if db.quests.giversSeen then
        local fac = UnitFactionGroup and UnitFactionGroup("player")
        for id, g in pairs(db.quests.givers_db) do
            if g.m == map and not seen[id] and (not g.f or g.f == fac) then
                list[#list + 1] = { id = id, m = g.m, x = g.x, y = g.y, t = g.t, l = g.l, n = g.n, src = "seen" }
            end
        end
    end
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local sz = math.max(10, W * 0.018)
    local fsz = math.max(9, math.min(15, W * 0.010))
    for _, g in ipairs(list) do
        if not byId[g.id] and LevelOK(g.l) and not Completed(g.id) then
            local pin = Pin(canvas)
            pin.g = g
            pin:SetSize(sz, sz * 1.5)
            pin:ClearAllPoints()
            pin:SetPoint("BOTTOM", canvas, "TOPLEFT", g.x * W, -g.y * H)
            pin:SetFrameLevel(canvas:GetFrameLevel() + 2100)
            pin.glow:SetSize(sz * 2.4, sz * 2.4)
            local r, gg, b = 1, 0.82, 0
            if g.l then r, gg, b = LevelColor(g.l) end
            pin.glow:SetVertexColor(r, gg, b, 0.45)
            local trivial = g.l and IsTrivialLevel(g.l)
            pin.icon:SetVertexColor(trivial and 0.6 or 1, trivial and 0.6 or 1, trivial and 0.6 or 1)
            if db.quests.areaLevels and g.l and g.l > 0 then
                pin.lvl:SetFont(font, fsz, "OUTLINE")
                pin.lvl:SetText(LevelText(g.l))
                pin.lvl:Show()
            else
                pin.lvl:Hide()
            end
        end
    end
end

-- learn quest givers and turn-in spots as you play (shared by all your characters)
local offer
local function Here()
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = m and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(m, "player")
    if pos then local x, y = pos:GetXY() if x and x > 0 then return m, x, y end end
end
local learn = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_DETAIL", "QUEST_ACCEPTED", "QUEST_COMPLETE" }) do pcall(learn.RegisterEvent, learn, e) end
learn:SetScript("OnEvent", function(_, e, a1, a2)
    if not db then return end
    if e == "QUEST_DETAIL" then
        local npc = UnitName("npc")
        local m, x, y = Here()
        if npc and m and UnitExists("npc") and not UnitIsPlayer("npc") then
            offer = { t = GetTime(), id = GetQuestID and GetQuestID(), n = npc, m = m, x = x, y = y, title = GetTitleText and GetTitleText() }
        else
            offer = nil
        end
    elseif e == "QUEST_ACCEPTED" then
        local id = a2 or a1
        if not (offer and id and GetTime() - offer.t < 300 and (not offer.id or offer.id == 0 or offer.id == id)) then return end
        C_Timer.After(0.5, function()
            local level
            for _, z in ipairs(ReadLog()) do for _, q in ipairs(z.quests) do if q.id == id then level = q.level end end end
            db.quests.givers_db[id] = { m = offer.m, x = offer.x, y = offer.y, n = offer.n, t = offer.title, l = level,
                                        f = UnitFactionGroup and UnitFactionGroup("player") }
            offer = nil
        end)
    elseif e == "QUEST_COMPLETE" then
        local id = GetQuestID and GetQuestID()
        local m, x, y = Here()
        if id and id > 0 and m and UnitExists("npc") and not UnitIsPlayer("npc") then
            db.quests.enders_db[id] = { m = m, x = x, y = y, n = UnitName("npc") }
        end
    end
end)

local hooked
local function HookMap()
    if hooked or not WorldMapFrame then return end
    hooked = true
    WorldMapFrame:HookScript("OnShow", function() C_Timer.After(0, ns.QuestAreasRefresh) HookMapPinsSoon() end)
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() C_Timer.After(0, ns.QuestAreasRefresh) HookMapPinsSoon() end) end
    -- new quest markers get the right-click menu as the map makes them
    if WorldMapFrame.AcquirePin then hooksecurefunc(WorldMapFrame, "AcquirePin", HookMapPinsSoon) end
    -- a toggle on the map itself
    areaToggle = CreateFrame("CheckButton", nil, WorldMapFrame, "UICheckButtonTemplate")
    areaToggle:SetSize(24, 24)
    local sc = WorldMapFrame.ScrollContainer or WorldMapFrame
    areaToggle:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -120, -5)
    areaToggle:SetFrameLevel((sc:GetFrameLevel() or 1) + 2500)
    areaToggle.label = areaToggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    areaToggle.label:SetPoint("LEFT", areaToggle, "RIGHT", 0, 1)
    areaToggle.label:SetText("Quest areas")
    areaToggle:SetScript("OnClick", function(self)
        db.quests.areas = self:GetChecked() and true or false
        ns.QuestAreasRefresh()
    end)
    giverToggle = CreateFrame("CheckButton", nil, WorldMapFrame, "UICheckButtonTemplate")
    giverToggle:SetSize(24, 24)
    giverToggle:SetPoint("RIGHT", areaToggle, "LEFT", -96, 0)
    giverToggle:SetFrameLevel(areaToggle:GetFrameLevel())
    giverToggle.label = giverToggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    giverToggle.label:SetPoint("LEFT", giverToggle, "RIGHT", 0, 1)
    giverToggle.label:SetText("Quest givers")
    giverToggle:SetScript("OnClick", function(self)
        db.quests.givers = self:GetChecked() and true or false
        ns.QuestAreasRefresh()
    end)
    pcall(function()
        local f = CreateFrame("Frame")
        f:RegisterEvent("QUESTLINE_UPDATE")
        f:SetScript("OnEvent", function() if WorldMapFrame:IsShown() then ns.QuestAreasRefresh() end end)
    end)
    -- the picked quest pulses
    local t = 0
    sc:HookScript("OnUpdate", function(_, dt)
        t = t + dt
        local p = 0.35 + 0.25 * math.sin(t * 4)
        for i = 1, areaUsed do
            local a = areas[i]
            if a.q and ns.ArrowQuest and a.q.id == ns.ArrowQuest() then a.ring:SetAlpha(p) end
        end
    end)
end

---------------------------------------------------------------------------
-- Blizzard's tracker
---------------------------------------------------------------------------
local BLIZZ = { "ObjectiveTrackerFrame", "WatchFrame", "QuestWatchFrame" }
local function HideBlizz(hide)
    if InCombatLockdown() then M.pendingBlizz = true return end
    M.pendingBlizz = nil
    for _, n in ipairs(BLIZZ) do
        local f = _G[n]
        if f then ns.HideFrame(f, hide) end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Quest / gossip window skin: dark panel in your color, parchment hidden, text made readable
---------------------------------------------------------------------------
local PARCH = { "parchment", "questbg", "material", "questdetail", "questreward", "questprogress", "questgreeting", "gossip" }
local function IsParchment(rg)
    -- never hide item icons/slots or button art: QuestProgressItem1IconTexture, QuestRewardItem1IconTexture
    -- etc. carry the panel keywords in their names
    local rn = (rg:GetName() or ""):lower()
    if rn:find("icon", 1, true) or rn:find("item", 1, true) then return false end
    local par = rg.GetParent and rg:GetParent()
    if par and par.GetObjectType then
        local pt = par:GetObjectType()
        if pt == "Button" or pt == "ItemButton" or pt == "CheckButton" then return false end
        local pn = (par.GetName and par:GetName() or ""):lower()
        if pn:find("item", 1, true) then return false end
    end
    local a = rg.GetAtlas and rg:GetAtlas()
    local t = rg.GetTexture and rg:GetTexture()
    local name = ((type(a) == "string" and a) or "") .. " " .. ((type(t) == "string" and t) or "") .. " " .. (rg:GetName() or "")
    name = name:lower()
    for _, k in ipairs(PARCH) do if name:find(k, 1, true) then return true end end
    return false
end

-- "|cAARRGGBB" codes darker than this are turned into light parchment-ink
local function LightCodes(txt)
    return (txt:gsub("|c(%x%x)(%x%x)(%x%x)(%x%x)", function(_, r, g, b)
        if tonumber(r, 16) + tonumber(g, 16) + tonumber(b, 16) < 0x150 then return "|cffebe6d6" end
    end))
end

-- dark text (Blizzard's brown/black on parchment) turned light; recursive, also catches pooled buttons
local function Lighten(f, depth)
    depth = depth or 1
    if depth > 9 or type(f) ~= "table" or not f.GetRegions then return end
    for _, rg in ipairs({ f:GetRegions() }) do
        local ty = rg:GetObjectType()
        if ty == "FontString" then
            -- gossip/greeting quest names carry their color inside the text ("|cff000000Title|r"),
            -- so SetTextColor can't reach them: rewrite dark codes to light ones
            local txt = ns.Known(rg:GetText())
            if type(txt) == "string" and txt:find("|c", 1, true) then
                local fixed = LightCodes(txt)
                if fixed ~= txt then rg:SetText(fixed) end
            end
            if rg:IsShown() and (rg:GetAlpha() or 1) < 0.9 then rg:SetAlpha(1) end   -- text left faded out reads as "dark"
            local r, g, b = rg:GetTextColor()
            if r and (r + g + b) < 1.3 then
                local big = select(2, rg:GetFont()) or 12
                if big >= 15 then rg:SetTextColor(1, 0.82, 0.2) else rg:SetTextColor(0.92, 0.9, 0.84) end
                rg:SetShadowColor(0, 0, 0, 1)
                rg:SetShadowOffset(1, -1)
            end
        elseif ty == "Texture" and depth <= 6 and IsParchment(rg) then
            rg:SetAlpha(0)
        end
    end
    for _, c in ipairs({ f:GetChildren() }) do Lighten(c, depth + 1) end
end

local skinHooked = {}
-- the game re-colors quest text at odd moments (reward panel, page changes, text fading in), so while a quest or
-- gossip window is open, go over it a few times a second; it only touches text that turned dark again
local lightTick = CreateFrame("Frame")
lightTick:Hide()
local lightAcc = 0
lightTick:SetScript("OnUpdate", function(self, dt)
    lightAcc = lightAcc + dt
    if lightAcc < 0.25 then return end
    lightAcc = 0
    if not (db and db.quests.skin) then self:Hide() return end
    local any
    for _, f in ipairs({ _G.QuestFrame, _G.GossipFrame }) do
        if type(f) == "table" and f.IsShown and f:IsShown() then any = true pcall(Lighten, f) end
    end
    if not any then self:Hide() end
end)
local function SkinNPC()
    if not (db and db.quests.skin) then return end
    for _, f in ipairs({ _G.QuestFrame, _G.GossipFrame }) do
        if type(f) == "table" and f.GetRegions then
            ns.SkinWindow(f)
            Lighten(f)
            if not skinHooked[f] then
                skinHooked[f] = true
                f:HookScript("OnShow", function()
                    if not db.quests.skin then return end
                    ns.SkinWindow(f)
                    Lighten(f)
                    lightAcc = 0
                    lightTick:Show()
                    -- gossip options and greeting text fill in (and get re-colored by the game) a little later:
                    -- go over it a few more times during the first two seconds
                    for _, t in ipairs({ 0.05, 0.25, 0.6, 1.2, 2 }) do
                        C_Timer.After(t, function() if f:IsShown() and db.quests.skin then Lighten(f) end end)
                    end
                end)
                -- rows the game's scroll lists hand out later (scrolling, new options) get lightened as they appear
                local function HookScroll(sb)
                    if type(sb) ~= "table" or skinHooked[sb] then return end
                    skinHooked[sb] = true
                    if ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
                        pcall(ScrollUtil.AddAcquiredFrameCallback, sb, function(_, frame)
                            if db.quests.skin and frame then C_Timer.After(0, function() Lighten(frame) end) end
                        end, f, true)
                    end
                end
                HookScroll(f.GreetingPanel and f.GreetingPanel.ScrollBox)
                HookScroll(f.ScrollBox)
            end
        end
    end
    if not skinHooked.qi then
        skinHooked.qi = true
        -- Blizzard re-colors quest text every time it shows a quest
        for _, fn in ipairs({ "QuestInfo_Display", "QuestFrameProgressItems_Update", "QuestFrameGreetingPanel_OnShow" }) do
            if type(_G[fn]) == "function" then
                hooksecurefunc(fn, function()
                    if db.quests.skin and QuestFrame then Lighten(QuestFrame) lightTick:Show() end
                end)
            end
        end
        if GossipFrame and type(GossipFrame.Update) == "function" then
            hooksecurefunc(GossipFrame, "Update", function()
                if db.quests.skin then
                    Lighten(GossipFrame)
                    C_Timer.After(0.05, function() Lighten(GossipFrame) end)
                    C_Timer.After(0.25, function() if GossipFrame:IsShown() then Lighten(GossipFrame) end end)
                end
            end)
        end
    end
end
ns.QuestSkinNPC = SkinNPC

---------------------------------------------------------------------------
-- Auto accept / auto turn-in (hold Shift while talking to the NPC to do it by hand)
---------------------------------------------------------------------------
local tried = {}   -- [questID or title] = time we picked it, so a quest that can't be handed in doesn't loop
local function Fresh(key)
    if not key then return true end
    local t = tried[key]
    if t and GetTime() - t < 8 then return false end
    tried[key] = GetTime()
    return true
end

local function Paused() return IsShiftKeyDown and IsShiftKeyDown() end
local function FromPlayer() return UnitExists("npc") and UnitIsPlayer("npc") end   -- a quest shared by a group member

local function AutoGossip()
    local Q = db.quests
    if Paused() or not (Q.autoAccept or Q.autoTurnIn) then return end
    local G = C_GossipInfo
    if not (G and G.GetActiveQuests) then return end
    if Q.autoTurnIn then
        for i, q in ipairs(G.GetActiveQuests() or {}) do
            if q.isComplete and Fresh(q.questID or q.title) then
                G.SelectActiveQuest(q.questID or i)
                return
            end
        end
    end
    if Q.autoAccept and G.GetAvailableQuests then
        for i, q in ipairs(G.GetAvailableQuests() or {}) do
            local skipped = ns.QuestSkipped and (ns.QuestSkipped(q.questID) or ns.QuestSkipped(q.title))
            if (Q.autoTrivial or not q.isTrivial) and not skipped and Fresh(q.questID or q.title) then
                G.SelectAvailableQuest(q.questID or i)
                return
            end
        end
    end
end

-- NPCs with several quests and no chat options use the "greeting" panel instead of gossip
local function AutoGreeting()
    local Q = db.quests
    if Paused() then return end
    if Q.autoTurnIn and GetNumActiveQuests then
        for i = 1, GetNumActiveQuests() or 0 do
            local title, done = GetActiveTitle(i)
            if done and Fresh(title) then SelectActiveQuest(i) return end
        end
    end
    if Q.autoAccept and GetNumAvailableQuests then
        for i = 1, GetNumAvailableQuests() or 0 do
            local trivial = GetAvailableQuestInfo and GetAvailableQuestInfo(i)
            local title = GetAvailableTitle and GetAvailableTitle(i)
            local skipped = ns.QuestSkipped and ns.QuestSkipped(title)
            if (Q.autoTrivial or not trivial) and not skipped and Fresh(title or i) then SelectAvailableQuest(i) return end
        end
    end
end

local auto = CreateFrame("Frame")
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
    pcall(auto.RegisterEvent, auto, e)
end
auto:SetScript("OnEvent", function(_, e)
    if not (db and db.quests) then return end
    local Q = db.quests
    if e == "GOSSIP_SHOW" then
        ns.Guard("Quests", AutoGossip)
    elseif e == "QUEST_GREETING" then
        ns.Guard("Quests", AutoGreeting)
    elseif e == "QUEST_DETAIL" then
        if not Q.autoAccept or Paused() or FromPlayer() then return end
        local qt = GetTitleText and GetTitleText()
        if ns.QuestSkipped and ((GetQuestID and ns.QuestSkipped(GetQuestID())) or ns.QuestSkipped(qt)) then
            ns.P("you skipped this quest before, so it wasn't auto-accepted. Accept it yourself if you want it back.")
            return
        end
        -- a short wait so the quest-giver spot gets learned first
        C_Timer.After(0.1, function()
            if QuestFrame and QuestFrame:IsShown() and not Paused() then
                if QuestGetAutoAccept and QuestGetAutoAccept() then
                    if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
                else
                    AcceptQuest()
                end
            end
        end)
    elseif e == "QUEST_PROGRESS" then
        if Q.autoTurnIn and not Paused() and IsQuestCompletable and IsQuestCompletable() then CompleteQuest() end
    elseif e == "QUEST_COMPLETE" then
        if not Q.autoTurnIn or Paused() then return end
        local n = GetNumQuestChoices and GetNumQuestChoices() or 0
        if n > 1 then
            ns.P("pick your reward - auto turn-in leaves that choice to you.")
            return
        end
        C_Timer.After(0.1, function()
            if QuestFrame and QuestFrame:IsShown() and not Paused() then GetQuestReward(n > 0 and n or nil) end
        end)
    end
end)

---------------------------------------------------------------------------
-- Party callouts: quest progress into party chat while you're grouped
---------------------------------------------------------------------------
local snap, snapReady = {}, false   -- [questID] = { title, done, objs = { {have, finished, text, isItem} } }

-- is this objective an item to collect? Uses the game's objective type; if it gives none, guesses from the
-- text (kill, slay, destroy, use... objectives aren't items)
local KILL_WORDS = { "slain", "killed", "kill ", "slay", "destroyed", "defeated", "used", "explored", "rescued", "freed" }
local function IsItemObjective(o)
    if o[5] then return o[5] == "item" end
    local t = (o[1] or ""):lower()
    if not t:find("%d+%s*/%s*%d+") then return false end
    for _, w in ipairs(KILL_WORDS) do if t:find(w, 1, true) then return false end end
    return true
end
local outQ, sending = {}, false

local function CallChannel()
    local Q = db.quests
    if IsInRaid and IsInRaid() then return Q.callRaid and "PARTY" or nil end   -- PARTY in a raid = your raid group
    if not IsInGroup then
        return (GetNumPartyMembers and (GetNumPartyMembers() or 0) > 0) and "PARTY" or nil
    end
    if LE_PARTY_CATEGORY_HOME and IsInGroup(LE_PARTY_CATEGORY_HOME) then return "PARTY" end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    return IsInGroup() and "PARTY" or nil
end

local function QuestName(qid, title)
    if GetQuestLink then
        local ok, link = pcall(GetQuestLink, qid)
        if ok and type(link) == "string" and link ~= "" then return link end
    end
    return "[" .. (title or ("quest " .. tostring(qid))) .. "]"
end

-- one line every 1.2 s at most, so a big pull can't flood chat; keeps the newest 8
local function Say(msg)
    if #outQ >= 8 then table.remove(outQ, 1) end
    outQ[#outQ + 1] = #msg > 255 and (msg:sub(1, 252) .. "...") or msg
    if sending then return end
    sending = true
    local function Pump()
        local m = table.remove(outQ, 1)
        local ch = m and CallChannel()
        if not m then sending = false return end
        if ch then pcall(SendChatMessage, m, ch) end
        C_Timer.After(1.2, Pump)
    end
    Pump()
end

local function Callouts()
    if not db then return end
    local Q = db.quests
    local new = {}
    for i = 1, NumEntries() do
        local title, _, isHeader, qid, done, hiddenQ = Entry(i)
        if not isHeader and qid and title and not hiddenQ then
            local objs = Objectives(qid, i)
            if not done and #objs > 0 then
                done = true
                for _, o in ipairs(objs) do if not o[2] then done = false break end end
            end
            local s = { title = title, done = done and true or false, objs = {} }
            for n, o in ipairs(objs) do s.objs[n] = { o[3], o[2] and true or false, o[1], IsItemObjective(o) } end
            new[qid] = s
        end
    end
    -- first look after login/reload only remembers; quests that just showed up aren't announced
    if snapReady and Q.callouts and CallChannel() then
        for qid, s in pairs(new) do
            local old = snap[qid]
            if old then
                if s.done and not old.done and Q.callDone then
                    Say(QuestName(qid, s.title) .. " - all done, ready to turn in")
                elseif not s.done or not Q.callDone then
                    local parts = {}
                    for n, o in ipairs(s.objs) do
                        local was = old.objs[n]
                        if was then
                            if o[2] and not was[2] then parts[#parts + 1] = o[3] .. " (done)"
                            elseif (Q.callStep or (Q.callItems and o[4])) and o[1] and was[1] and o[1] > was[1] then
                                parts[#parts + 1] = o[3]
                            end
                        end
                    end
                    if #parts > 0 then Say(QuestName(qid, s.title) .. ": " .. table.concat(parts, ", ")) end
                end
            end
        end
    end
    snap, snapReady = new, true
end

local callPending
local function CalloutsSoon()
    if callPending then return end
    callPending = true
    C_Timer.After(0.4, function() callPending = false ns.Guard("Quests", Callouts) end)
end

local function CallQuestTitle(qid)
    if snap[qid] then return snap[qid].title end
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
        if ok and t then return t end
    end
end

local function CallEvent(e, a1, a2)
    local Q = db.quests
    if not Q.callouts then return end
    if e == "QUEST_ACCEPTED" and Q.callAccept then
        local qid = a2 or a1
        if qid and qid > 30 then
            C_Timer.After(0.6, function()
                if CallChannel() then Say("Picked up " .. QuestName(qid, CallQuestTitle(qid))) end
            end)
        end
    elseif e == "QUEST_TURNED_IN" and Q.callTurnIn and a1 and CallChannel() then
        Say("Turned in " .. QuestName(a1, CallQuestTitle(a1)))
    end
end

local ev = CreateFrame("Frame")
local EVENTS = { "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED",
                 "UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
                 "PLAYER_ENTERING_WORLD", "SUPER_TRACKING_CHANGED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED",
                 "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "GOSSIP_SHOW",
                 "PLAYER_LEVEL_UP" }
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if not db then return end
    if e == "PLAYER_REGEN_ENABLED" then
        if M.pendingBlizz then HideBlizz(db.quests.enabled and db.quests.hideBlizz) end
        return
    end
    if e == "ADDON_LOADED" then HookMap() return end
    if e == "QUEST_LOG_UPDATE" or e == "QUEST_ACCEPTED" or e == "QUEST_REMOVED" or e == "PLAYER_ENTERING_WORLD"
        or (e == "UNIT_QUEST_LOG_CHANGED" and a1 == "player") then
        CalloutsSoon()
    end
    if e == "QUEST_ACCEPTED" or e == "QUEST_TURNED_IN" then ns.Guard("Quests", CallEvent, e, a1, a2) end
    if e == "QUEST_DETAIL" or e == "QUEST_PROGRESS" or e == "QUEST_COMPLETE" or e == "QUEST_GREETING" or e == "GOSSIP_SHOW" then
        ns.Guard("Quests", SkinNPC)
        C_Timer.After(0.05, function() ns.Guard("Quests", SkinNPC) end)
        return
    end
    if e == "QUEST_ACCEPTED" and db.quests.enabled and db.quests.autoArrow and not (ns.FocusZone and ns.FocusZone())
       and not (ns.MissionOnQuests and ns.MissionOnQuests()) then
        local qid = a2 or a1
        if qid and qid > 30 and ns.ArrowSetQuest then
            C_Timer.After(0.5, function() ns.ArrowSetQuest(qid) end)
        end
    end
    if (e == "QUEST_TURNED_IN" or e == "QUEST_REMOVED") and ns.ArrowQuest and ns.ArrowQuest() == a1 then
        ns.ArrowSetQuest(nil)
    end
    if e == "QUEST_TURNED_IN" and a1 then db.quests.hidden[a1] = nil end
    Soon()
end)
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end

function M.apply()
    db = ns.GetDB()
    local Q = db.quests
    if (Q.callV or 0) < 3 then
        -- groups found every kill and pickup too chatty: by default only finished objectives and finished quests
        if (Q.callV or 0) >= 1 and (Q.callStep or Q.callItems) then
            C_Timer.After(8, function() ns.P("quest callouts now only say finished objectives and finished quests. "
                .. "Kill counts and item pickups are back in /ugly > Quests > Callouts if you want them.") end)
        end
        Q.callStep, Q.callItems, Q.callV = false, false, 3
    end
    HookMap()
    ns.Guard("Quests", SkinNPC)
    HideBlizz(Q.enabled and Q.hideBlizz)
    T:ClearAllPoints()
    T:SetPoint(Q.point[1], UIParent, Q.point[2], Q.point[3], Q.point[4])
    if Q.enabled then M.Refresh() else T:Hide() end
    if ns.QuestAreasRefresh then ns.QuestAreasRefresh() end
end

function M.resetPositions()
    ns.GetDB().quests.point = CopyTable(M.defaults.point)
end

function ns.QuestsUnhideAll()
    wipe(ns.GetDB().quests.hidden)
    Soon()
end

SLASH_UGLYUIQUESTS1 = "/uq"
SlashCmdList.UGLYUIQUESTS = function(msg)
    msg = (msg or ""):lower()
    if msg == "zone" or msg == "all" then db.quests.show = msg
    elseif msg == "unhide" then wipe(db.quests.hidden)
    elseif msg == "party" then
        db.quests.callouts = not db.quests.callouts
        ns.P("quest callouts to party chat: " .. (db.quests.callouts and "on" or "off") .. ". More options in /ugly > Quests > Callouts.")
        if ns.RefreshConfig then ns.RefreshConfig() end
        return
    elseif msg == "colors" or msg == "levels" then
        local k = msg == "colors" and "areaColors" or "areaLevels"
        db.quests[k] = not db.quests[k]
        ns.P(("map quest %s: %s"):format(msg == "colors" and "level colors" or "level numbers", db.quests[k] and "on" or "off"))
        ns.QuestAreasRefresh()
        return
    elseif msg == "text" then
        -- what color and transparency the text in the open quest / gossip window really has
        local f = (GossipFrame and GossipFrame:IsShown() and GossipFrame) or (QuestFrame and QuestFrame:IsShown() and QuestFrame)
        if not f then ns.P("talk to an NPC first, then type /uq text.") return end
        local n = 0
        local function Walk(fr, d)
            if n >= 8 or d > 9 or not (fr and fr.GetRegions) then return end
            for _, rg in ipairs({ fr:GetRegions() }) do
                if n < 8 and rg:GetObjectType() == "FontString" and rg:IsVisible() and (rg:GetText() or "") ~= "" then
                    n = n + 1
                    local r, g, b, a = rg:GetTextColor()
                    ns.P(("%d. \"%s\" color %.2f %.2f %.2f a%.2f, alpha %.2f, shown %.2f, font %s"):format(n, (rg:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):sub(1, 30),
                        r or 0, g or 0, b or 0, a or 0, rg:GetAlpha() or 0, rg:GetEffectiveAlpha() or 0, tostring(rg:GetFontObject() and rg:GetFontObject():GetName())))
                end
            end
            for _, c in ipairs({ fr:GetChildren() }) do Walk(c, d + 1) end
        end
        Walk(f, 1)
        ns.P(("window skin %s, window alpha %.2f"):format(db.quests.skin and "on" or "off", f:GetEffectiveAlpha() or 0))
    elseif msg == "probe" then
        local map = (WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID())
            or (C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
        local n1, n2, n3 = 0, 0, 0
        if C_QuestLog and C_QuestLog.GetQuestsOnMap then
            local ok, l = pcall(C_QuestLog.GetQuestsOnMap, map) if ok and type(l) == "table" then n1 = #l end
        end
        local g = GameGivers(map) n2 = #g
        for _, v in pairs(db.quests.givers_db) do if v.m == map then n3 = n3 + 1 end end
        ns.P(("map %s: %d quest spots from the game, %d available quests from the game%s, %d quest givers learned."):format(
            tostring(map), n1, n2, (C_QuestLine and C_QuestLine.GetAvailableQuestLines) and "" or " (no API)", n3))
        return
    else db.quests.collapsed = not db.quests.collapsed end
    M.Refresh()
end
