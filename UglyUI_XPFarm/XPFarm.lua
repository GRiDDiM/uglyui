-- UglyUI - XP & focus (its own module: UglyUI_XPFarm)
-- One window, four tabs:
--   * Focus: your quests by zone, best XP first. Focus on one and the tracker, the zone star and the arrow stick to
--     it, in a sensible order, until that zone is done. Nothing is abandoned: the other quests are just out of sight.
--   * Grind spots: camps for your level (or any level range), with the XP a kill is worth to you.
--   * Dungeons: what each one's quests pay the first time, and how many of them are in your log.
--   * Speed: rested XP, XP an hour this session, time to level and the XP boosts that stack.
-- /uxp opens it. /ufocus = focus on your best zone, or stop; /ufocus Desolace; /ufocus off.

local ns = UglyUI
if not ns then return end
local db

local M = { key = "xpfarm", defaults = { enabled = true, arrow = true, tracker = true } }
ns.RegisterModule(M)

local CAMPS, ZONES, QZONES, DUNGEONS = ns.XP_CAMPS or {}, ns.XP_ZONES or {}, ns.XP_QUEST_ZONES or {}, ns.XP_DUNGEONS or {}
local MAXLVL = 60

-- some of the game's numbers can be off limits to addons: treat those as unknown
local function N(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return tonumber(v)
end
local function Level() return N(UnitLevel("player")) or 1 end
local function XPNow() return N(UnitXP("player")) or 0, math.max(1, N(UnitXPMax("player")) or 1) end
local function Rested() return N(GetXPExhaustion and GetXPExhaustion()) or 0 end
local function Side() return UnitFactionGroup("player") == "Horde" and "H" or "A" end
local function Big(n)
    n = math.floor((n or 0) + 0.5)
    if n >= 10000 then return (("%.1fk"):format(n / 1000):gsub("%.0k", "k")) end
    return tostring(n)
end
local function Pct(xp) local _, max = XPNow() return math.floor(xp / max * 100 + 0.5) end
local function ByLevel(list, lvl)
    for _, z in ipairs(list) do if lvl <= z[1] then return Side() == "H" and z[3] or z[2] end end
end

-- what a kill is worth to you (the classic formula; Forever uses the same outdoors)
local function KillXP(mob, lvl)
    local base = lvl * 5 + 45
    if mob >= lvl then return base * (1 + 0.05 * math.min(4, mob - lvl)) end
    local zd = lvl < 8 and 5 or lvl < 10 and 6 or lvl < 12 and 7 or lvl < 16 and 8 or lvl < 20 and 9 or lvl < 30 and 11
        or lvl < 40 and 12 or lvl < 45 and 13 or lvl < 50 and 14 or lvl < 55 and 15 or 16
    return math.max(0, base * (1 - (lvl - mob) / zd))
end

---------------------------------------------------------------------------
-- Focus: one zone at a time (saved per character)
---------------------------------------------------------------------------
local function Char()
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    if type(UglyUICharDB.focus) ~= "table" then UglyUICharDB.focus = {} end
    return UglyUICharDB.focus
end
local function On() return db and db.xpfarm and db.xpfarm.enabled ~= false end

-- the zone you're focused on, or nil (the quest log picks this one as its star)
function ns.FocusZone() return On() and Char().zone or nil end
-- the same, for the tracker: only when it should hide the rest
function ns.FocusTracker() return On() and db.xpfarm.tracker and Char().zone or nil end

local function Info() return ns.QuestZoneInfo and ns.QuestZoneInfo() or {} end

-- zones worth picking, best XP first
local function ZoneList()
    local out = {}
    for _, z in ipairs(Info().zones or {}) do if z.n > 0 and not z.isOther then out[#out + 1] = z end end
    table.sort(out, function(a, b)
        local ga, gb = a.isGroup and 1 or 0, b.isGroup and 1 or 0
        if ga ~= gb then return ga < gb end
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return out
end
local function BestZone(skip)
    for _, z in ipairs(ZoneList()) do if not z.isGroup and z.name ~= skip and z.score > 0 then return z end end
end

-- a zone's quests in the order to do them: hand-ins right next to you, then what's closest (or furthest along),
-- then the other hand-ins in one go
local CLOSE = 300 * 300
local function Steps(zone)
    local out = {}
    for _, q in ipairs(Info().quests or {}) do
        if q.zone and q.zone.name == zone then
            local d
            if C_QuestLog and C_QuestLog.GetDistanceSqToQuest then
                local ok, v = pcall(C_QuestLog.GetDistanceSqToQuest, q.id)
                d = ok and N(v) or nil
            end
            out[#out + 1] = { q = q, d = d or math.huge, part = q.done and (d and d < CLOSE and 1 or 3) or 2, frac = q.frac or 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.part ~= b.part then return a.part < b.part end
        if a.d ~= b.d then return a.d < b.d end
        if a.frac ~= b.frac then return a.frac > b.frac end
        return a.q.id < b.q.id
    end)
    return out
end

local function Point(q)
    local c = Char()
    c.cur, c.curDone = q.id, q.done and true or false
    if ns.ArrowSetQuest then ns.ArrowSetQuest(q.id) end
end

local function Changed()
    if ns.QuestLogRefresh then ns.QuestLogRefresh() end
    if ns.QuestsChanged then ns.QuestsChanged() end
end

function ns.FocusSet(name, quiet)
    local c = Char()
    c.zone, c.cur, c.curDone = name, nil, nil
    Changed()
    if name then
        local s = Steps(name)
        if db.xpfarm.arrow and s[1] then Point(s[1].q) end
        if not quiet then
            ns.P(("focused on |cffffd200%s|r: %d quest%s. The rest of your log is still there, just out of sight. |cffffd200/ufocus off|r brings it back.")
                :format(name, #s, #s == 1 and "" or "s"))
        end
    elseif not quiet then ns.P("focus off: all your quests are back.") end
    if ns.XPFarmRefresh then ns.XPFarmRefresh() end
end

-- the quest we pointed at got finished or left the log: on to the next. Leaves your own pin or arrow pick alone.
local left = false   -- a quest was handed in or dropped since the last look
local function Advance()
    local c = Char()
    if not (On() and c.zone) then return end
    local I = Info()
    if not I.quests or #I.quests == 0 and not left then return end   -- the log isn't loaded yet
    local s = Steps(c.zone)
    if #s == 0 then
        if left then
            left = false
            local was, nxt = c.zone, BestZone(c.zone)
            ns.FocusSet(nil, true)
            ns.P(("|cff66ff66%s is done!|r %s"):format(was, nxt
                and ("Next best is |cffffd200%s|r (%d quest%s): |cffffd200/ufocus|r goes there."):format(nxt.name, nxt.n, nxt.n == 1 and "" or "s")
                or "No other quest zones in your log. |cffffd200/uxp|r has places to grind and dungeons to run."))
        end
        return
    end
    left = false
    if not db.xpfarm.arrow then return end
    local cur
    for _, x in ipairs(s) do if x.q.id == c.cur then cur = x.q end end
    if cur and (cur.done and true or false) == c.curDone then return end
    local aq = ns.ArrowQuest and ns.ArrowQuest()
    if (db.arrow and db.arrow.pin) or (aq and aq ~= c.cur) then
        if cur then c.curDone = cur.done and true or false end
        return
    end
    Point(s[1].q)
end

---------------------------------------------------------------------------
-- XP an hour (this session; time away from the keyboard for 10+ minutes doesn't count)
---------------------------------------------------------------------------
local S = { xp = 0, time = 0 }
local function CountXP()
    local xp, max = XPNow()
    local now = GetTime()
    if S.last then
        local gain = xp - S.last
        if gain < 0 then gain = gain + (S.max or max) end   -- leveled up
        if gain > 0 then
            S.xp = S.xp + gain
            S.time = S.time + math.min(600, now - (S.at or now))
            S.at = now
        end
    else S.at = now end
    S.last, S.max = xp, max
end
local function Rate()
    if S.time < 300 or S.xp <= 0 then return nil end
    return S.xp / S.time * 3600
end
local function Hours(h)
    local m = math.floor(h * 60 + 0.5)
    if m < 60 then return m .. " min" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

---------------------------------------------------------------------------
-- Lists for the other tabs
---------------------------------------------------------------------------
local BANDS = { { "My level" }, { "5-20", 5, 20 }, { "21-30", 21, 30 }, { "31-40", 31, 40 }, { "41-50", 41, 50 }, { "51-60", 51, 60 } }
local band = 1
local function CampList(b)
    local lvl, side, out = Level(), Side(), {}
    for _, c in ipairs(CAMPS) do
        local fits
        if b[2] then fits = c[1] <= b[3] and c[2] >= b[2] else fits = c[1] <= lvl + 1 and c[2] >= lvl - 3 end
        if fits and (not c[7] or c[7] == side) then
            local mid = (c[1] + c[2]) / 2
            local xp = KillXP(mid, b[2] and math.floor(mid) or lvl)
            out[#out + 1] = { c = c, xp = xp, score = xp * (0.6 + 0.4 * math.min(c[6], 25) / 25) }
        end
    end
    table.sort(out, function(x, y)
        if b[2] and x.c[1] ~= y.c[1] then return x.c[1] < y.c[1] end
        if x.score ~= y.score then return x.score > y.score end
        return x.c[4] < y.c[4]
    end)
    return out
end

local function Norm(n) return ((n or ""):lower():gsub("^the ", ""):gsub("[^%a]", "")) end
local function DungeonList()
    local lvl, side, out, mine = Level(), Side(), {}, {}
    for _, z in ipairs(Info().zones or {}) do mine[Norm(z.name)] = z.n end
    for _, d in ipairs(DUNGEONS) do
        local v = d[side]
        if v then
            local name = d.name or d.at
            local when = lvl > v[2] + 3 and 3 or (lvl >= v[1] - 1 and 1 or 2)   -- now, later, outgrown
            out[#out + 1] = { d = d, v = v, name = name, when = when, have = mine[Norm(name)] or 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.when ~= b.when then return a.when < b.when end
        if a.when == 1 and a.v[4] ~= b.v[4] then return a.v[4] > b.v[4] end
        if a.v[1] ~= b.v[1] then return a.v[1] < b.v[1] end
        return a.name < b.name
    end)
    return out
end

-- for the Missions module
ns.XPSteps, ns.XPBestZone, ns.XPKill, ns.XPRate, ns.XPDungeons = Steps, BestZone, KillXP, Rate, DungeonList

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local WIDTH, HEIGHT = 480, 540
local W = CreateFrame("Frame", "UglyUIXPFrame", UIParent)
W:SetSize(WIDTH, HEIGHT)
W:SetPoint("CENTER", 200, 40)
W:SetFrameStrata("DIALOG")
W:SetToplevel(true)
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIXPFrame")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
W.title:SetPoint("TOPLEFT", 12, -10)
W.title:SetText("XP & focus")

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

local tab = "focus"
local Refresh
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -6, -6)

local scroll = CreateFrame("ScrollFrame", nil, W, "UIPanelScrollFrameTemplate")
local body = CreateFrame("Frame", nil, scroll)
body:SetSize(WIDTH - 46, 10)
scroll:SetScrollChild(body)
local function Top() scroll:SetVerticalScroll(0) end

local tabs, bandBtns = {}, {}
for i, t in ipairs({ { "focus", "Focus" }, { "grind", "Grind spots" }, { "dungeon", "Dungeons" }, { "speed", "Speed" } }) do
    local b = Btn(W, 104, 22, t[2], function() tab = t[1] Refresh() Top() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 109, -36)
    b.key = t[1]
    tabs[i] = b
end
for i, bd in ipairs(BANDS) do
    local b = Btn(W, 70, 18, bd[1], function() band = i Refresh() Top() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 75, -64)
    bandBtns[i] = b
end
-- focus tab: what's going on, and two buttons
local head = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
head:SetPoint("TOPLEFT", 14, -68)
head:SetPoint("TOPRIGHT", -14, -68)
head:SetHeight(34)
head:SetJustifyH("LEFT")
head:SetJustifyV("TOP")
local goBtn = Btn(W, 240, 22, "", function()
    if ns.FocusZone() then ns.FocusSet(nil) return end
    local z = BestZone()
    if z then ns.FocusSet(z.name) end
end)
goBtn:SetPoint("TOPLEFT", 12, -106)
local skipBtn = Btn(W, 180, 22, "", function()
    if ToggleQuestLog then ToggleQuestLog() end
    C_Timer.After(0.3, function() if ns.QuestSkipPanelToggle then ns.QuestSkipPanelToggle() end end)
end)
skipBtn:SetPoint("LEFT", goBtn, "RIGHT", 6, 0)
local foot = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
foot:SetPoint("BOTTOMLEFT", 12, 10)
foot:SetPoint("BOTTOMRIGHT", -12, 10)
foot:SetJustifyH("LEFT")
local text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOPLEFT", 2, -4)
text:SetPoint("TOPRIGHT", -4, -4)
text:SetJustifyH("LEFT")
text:SetSpacing(4)

local ROW = 36
local rows = {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, body)
    r:SetHeight(ROW - 2)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
    r.lvl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.lvl:SetPoint("TOPLEFT", 2, -3)
    r.lvl:SetWidth(42)
    r.lvl:SetJustifyH("LEFT")
    r.pay = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.pay:SetPoint("TOPRIGHT", -4, -3)
    r.pay:SetJustifyH("RIGHT")
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 46, -2)
    r.name:SetPoint("TOPRIGHT", r.pay, "TOPLEFT", -8, 1)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.info = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.info:SetPoint("TOPLEFT", 46, -18)
    r.info:SetPoint("TOPRIGHT", -4, -18)
    r.info:SetJustifyH("LEFT")
    r.info:SetWordWrap(false)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for n, l in ipairs(self.tip) do
            if n == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) if self.go then self.go() end end)
    rows[i] = r
    return r
end
local function Set(i, lvl, name, pay, info, tip, go, dim)
    local r = Row(i)
    r.lvl:SetText("|cffaaaaaa" .. lvl .. "|r")
    r.name:SetText(name)
    r.pay:SetText(pay)
    r.info:SetText(info)
    r.tip, r.go = tip, go
    r:SetAlpha(dim and 0.55 or 1)
    r:Show()
end
local function Finish(n)
    for i = n + 1, #rows do rows[i]:Hide() end
    body:SetHeight(math.max(10, n * ROW + 6))
end
local function Say(t)   -- a tab that's just text
    text:SetText(t or "")
    text:SetShown(t ~= nil)
    if t then body:SetHeight((text:GetStringHeight() or 100) + 12) end
end
local function Span(a, b) return (not a or not b) and "" or (a == b and tostring(a) or a .. "-" .. b) end

local function OpenZone(zone)
    if InCombatLockdown() then ns.P("the map can wait until after the fight.") return end
    local m = ns.ZoneMapID and ns.ZoneMapID(zone)
    if m and OpenWorldMap then pcall(OpenWorldMap, m)
    elseif m and WorldMapFrame then ShowUIPanel(WorldMapFrame) pcall(WorldMapFrame.SetMapID, WorldMapFrame, m) end
end

local function ShowFocus()
    local I, zone = Info(), ns.FocusZone()
    if not I.quests then
        head:SetText("Focus needs the Quest tracker module: switch it on in /ugly > Modules.")
        goBtn:Hide() skipBtn:Hide() Finish(0) foot:SetText("")
        return
    end
    local nHint = #(I.hints or {})
    skipBtn.t:SetText(nHint > 0 and ("Skip list (%d not worth it)"):format(nHint) or "Skip list")
    skipBtn:Show()
    local list = ZoneList()
    if zone then
        local s, xp = Steps(zone), 0
        for _, x in ipairs(s) do xp = xp + (x.q.xp or 0) end
        head:SetText(("Focused on |cffffd200%s|r: %d quest%s left, about %d%% of a level."):format(zone, #s, #s == 1 and "" or "s", Pct(xp)))
        goBtn.t:SetText("Stop focusing - show everything")
        goBtn:Show()
        local cur = ns.ArrowQuest and ns.ArrowQuest()
        for i, x in ipairs(s) do
            local q = x.q
            local what = q.done and "|cff66ff66hand it in|r"
                or (q.tag == 1 and "|cffff9933group quest|r  " or "") .. ((q.nObj or 0) > 0 and math.floor((q.frac or 0) * 100 + 0.5) .. "% done" or "go talk to someone")
            Set(i, (q.level or 0) > 0 and q.level or "", (q.id == cur and "|cffffd200> |r" or "") .. i .. ". " .. q.title, "+" .. Big(q.xp) .. " XP",
                what, { q.title, "Click to point the arrow at it." }, function() Point(q) Refresh() end)
        end
        Finish(#s)
        foot:SetText("Do them top to bottom. The arrow moves on by itself when one is finished.")
        return
    end
    local n, spread = 0, 0
    for _, z in ipairs(list) do n = n + z.n if not z.isGroup then spread = spread + 1 end end
    local best = BestZone()
    if not best then
        head:SetText("No zone quests in your log. The other tabs have places to grind and dungeons to run.")
        goBtn:Hide()
    else
        head:SetText(("%d quests across %d zones. |cffffd200%s|r is worth the most right now."):format(n, spread, best.name))
        goBtn.t:SetText("Focus on " .. best.name)
        goBtn:Show()
    end
    for i, z in ipairs(list) do
        local info = ("%d quest%s"):format(z.n, z.n == 1 and "" or "s")
        if z.ready > 0 then info = info .. (", |cff66ff66%d to hand in|r"):format(z.ready) end
        if z.isGroup then info = info .. "  |cffc58cffdungeon or group|r" end
        local xp = 0
        for _, q in ipairs(I.quests) do if q.zone == z then xp = xp + (q.xp or 0) end end
        Set(i, Span(z.lo, z.hi), z.name, ("%d%% of a level"):format(Pct(xp)), info,
            { z.name, "Click to focus on it: only these quests show in your tracker, and the arrow takes you through them one by one.",
              "Your other quests stay in your log." }, function() ns.FocusSet(z.name) Top() end, z.isGroup)
    end
    Finish(#list)
    foot:SetText("Pick one zone and forget the rest for a while. Best XP is at the top, with a bonus for where you're standing.")
end

local function ShowGrind()
    local lvl = Level()
    local list = CampList(BANDS[band])
    local _, max = XPNow()
    for i, x in ipairs(list) do
        local c = x.c
        local tip = { c[4] .. ", " .. c[3], ("%s, level %s"):format(c[5], Span(c[1], c[2])) .. (c[6] > 0 and (", about %d of them"):format(c[6]) or "") }
        if band == 1 and x.xp > 0 and lvl < MAXLVL then tip[#tip + 1] = ("About %d kills for a whole level, half that while rested"):format(math.ceil(max / x.xp)) end
        if c[9] then tip[#tip + 1] = ("Timed or worked out at about %s XP an hour, not rested"):format(Big(c[9])) end
        if c[8] then tip[#tip + 1] = "Good for pulling several at once" end
        tip[#tip + 1] = "Click to open the zone's map."
        Set(i, Span(c[1], c[2]), c[3] .. ": " .. c[4], "~" .. math.floor(x.xp + 0.5) .. " XP a kill",
            ("%s%s%s%s"):format(c[5], c[6] > 0 and (", %d of them"):format(c[6]) or "", c[8] and "  |cff66ccffAoE|r" or "", c[9] and ("  |cff66ff66~" .. Big(c[9]) .. " XP/h|r") or ""),
            tip, function() OpenZone(c[3]) end)
    end
    Finish(#list)
    if #list == 0 then Say(lvl >= MAXLVL and band == 1 and "You're 60: no more XP to grind. /ugold has the gold spots." or "No camps listed for your level. Pick a level range above.") end
    local z = ByLevel(ZONES, lvl)
    foot:SetText((z and ("Most mobs at level " .. lvl .. ": |cffffd200" .. z .. "|r. ") or "") .. "Quests beat grinding: come here when you run out, or have rested XP to burn.")
end

local function ShowDungeons()
    local list = DungeonList()
    for i, x in ipairs(list) do
        local v = x.v
        local info = ("%d quests"):format(v[3])
        if x.have > 0 then info = info .. ("  |cff66ff66you have %d|r"):format(x.have) end
        if v[5] then info = info .. "  optional" end
        if x.when == 3 then info = info .. "  you've outgrown it" end
        if x.d.tip then info = info .. "  " .. x.d.tip end
        Set(i, Span(v[1], v[2]), x.name, x.when == 1 and ("%d%% of a level"):format(Pct(v[4])) or Big(v[4]) .. " XP", info,
            { x.name, ("All %d quests pay about %s XP together, once."):format(v[3], Big(v[4])), x.d.tip or "Collect the quests before you go in.", "Click to pin the entrance." },
            function()
                for _, e in ipairs(ns.DUNGEON_ENTRANCES or {}) do
                    if e[1] == x.d.at then if ns.PinDungeon and ns.PinDungeon(e) then ns.P(("pinned %s: %s, %.1f, %.1f."):format(e[1], e[2], e[3], e[4])) end return end
                end
            end, x.when ~= 1)
    end
    Finish(#list)
    foot:SetText("Run each dungeon once with all its quests, then move on: repeats pay much less. If anyone in the group is more than 12 levels above a mob, nobody gets XP for it.")
end

local function HasBuff(name)
    if AuraUtil and AuraUtil.FindAuraByName then
        local ok, v = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
        if ok then return v ~= nil end
    end
end

local function ShowSpeed()
    Finish(0)
    local lvl = Level()
    if lvl >= MAXLVL then Say("You're 60. Nothing left to speed up: /ugold is next.") foot:SetText("") return end
    local xp, max = XPNow()
    local rest, rate, t = Rested(), Rate(), {}
    local kill = KillXP(lvl, lvl)
    t[#t + 1] = ("|cffffd200Level %d|r: %s XP to go (%d%% done)"):format(lvl, Big(max - xp), math.floor(xp / max * 100))
    t[#t + 1] = rate and ("This session: |cffffffff%s XP an hour|r, so level %d in about %s."):format(Big(rate), lvl + 1, Hours((max - xp) / rate))
        or "|cffaaaaaaXP an hour shows up after about five minutes of earning some.|r"
    t[#t + 1] = rest > 0 and ("Rested: |cffbb88ff%d%% of a level|r, about %d kills at double XP."):format(math.floor(rest / max * 100 + 0.5), math.ceil(rest / kill))
        or "|cffff9933Not rested.|r Log out in an inn or a city: 5% of a level every 8 hours, up to a level and a half."
    local zones = ByLevel(QZONES, lvl)
    if zones then t[#t + 1] = "Quest zones for your level: |cffffffff" .. zones .. "|r" end
    t[#t + 1] = " "
    t[#t + 1] = "|cffffd200Boosts that stack|r"
    local fed = HasBuff("Well Fed")
    t[#t + 1] = "- |cffffffffWell Fed|r: +5% XP from kills. Almost any cooked food." .. (fed == true and " |cff66ff66You have it.|r" or fed == false and " |cffff9933You don't have it.|r" or "")
    t[#t + 1] = "- |cffffffffCozy Sleeping Bag|r: rest in it for 3 minutes for +3% XP. The quest chain starts at level 14."
    t[#t + 1] = "- |cffffffffCamp Tent|r (Leatherworking): rested XP for 5% of a level, anywhere, once an hour."
    t[#t + 1] = "- |cffffffffRested|r doubles kills, not quests. Save grinding for when you have it."
    t[#t + 1] = " "
    t[#t + 1] = "|cffffd200Where the XP is|r"
    t[#t + 1] = "- One zone at a time. Walking between zones pays nothing: that's what the Focus tab is for."
    t[#t + 1] = "- Quests at your level first, each dungeon once with all its quests, grinding to fill the gaps."
    t[#t + 1] = "- Leave orange and red quests for later. Drop the gray ones."
    Say(table.concat(t, "\n"))
    foot:SetText("|cffffd200/ufocus|r focuses on your best zone without opening this window.")
end

function Refresh()
    if not W:IsShown() then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    goBtn.bg:SetColorTexture(r * 0.45, g * 0.45, b * 0.45, 1)
    skipBtn.bg:SetColorTexture(r * 0.2, g * 0.2, b * 0.2, 1)
    local function Paint(btn, on) local k = on and 0.55 or 0.2 btn.bg:SetColorTexture(r * k, g * k, b * k, 1) end
    for _, t in ipairs(tabs) do Paint(t, t.key == tab) end
    for i, t in ipairs(bandBtns) do Paint(t, i == band) t:SetShown(tab == "grind") end
    head:SetShown(tab == "focus")
    if tab ~= "focus" then goBtn:Hide() skipBtn:Hide() end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 12, tab == "focus" and -136 or tab == "grind" and -90 or -66)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    Say(nil)
    if tab == "focus" then ShowFocus() elseif tab == "grind" then ShowGrind()
    elseif tab == "dungeon" then ShowDungeons() else ShowSpeed() end
end
ns.XPFarmRefresh = Refresh

function ns.ShowXP(which)
    db = ns.GetDB()
    if W:IsShown() and not which then W:Hide() return end
    if which then tab = which end
    W:Show()
    W:Raise()
    Refresh()
    Top()
end

SLASH_UGLYUIXP1 = "/uxp"
SlashCmdList.UGLYUIXP = function(msg)
    msg = (msg or ""):lower()
    if msg:find("grind") then ns.ShowXP("grind") elseif msg:find("dung") then ns.ShowXP("dungeon")
    elseif msg:find("speed") then ns.ShowXP("speed") elseif msg:find("focus") then ns.ShowXP("focus") else ns.ShowXP() end
end
SLASH_UGLYUIFOCUS1 = "/ufocus"
SlashCmdList.UGLYUIFOCUS = function(msg)
    msg = ((msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    if not On() then ns.P("XP & focus is turned off - switch it on in /ugly > Modules.") return end
    if msg == "off" or msg == "stop" or (msg == "" and ns.FocusZone()) then ns.FocusSet(nil) return end
    if msg == "" then
        local z = BestZone()
        if z then ns.FocusSet(z.name) else ns.P("no zone quests in your log to focus on.") end
        return
    end
    for _, z in ipairs(ZoneList()) do if z.name:lower():find(msg, 1, true) then ns.FocusSet(z.name) return end end
    ns.P(("no quests in your log for '%s'."):format(msg))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local soon = false
local function Look() soon = false Advance() Refresh() end
local function Soon()
    if soon or not On() or not (W:IsShown() or Char().zone) then return end
    soon = true
    C_Timer.After(1, function() if ns.Guard then ns.Guard("XP", Look) else Look() end end)
end
ev:SetScript("OnEvent", function(_, e)
    if not db then return end
    if e == "QUEST_TURNED_IN" or e == "QUEST_REMOVED" then left = true end
    if e == "PLAYER_XP_UPDATE" or e == "PLAYER_ENTERING_WORLD" then CountXP() end
    Soon()
end)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED",
                     "QUEST_TURNED_IN", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function M.init() db = ns.GetDB() CountXP() end
function M.apply()
    db = ns.GetDB()
    if not On() then W:Hide() elseif W:IsShown() then Refresh() end
    if Char().zone then Changed() end
end
