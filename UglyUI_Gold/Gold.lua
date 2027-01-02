-- UglyUI - Gold farming (its own module: UglyUI_Gold)
-- One window, three tabs:
--   * Where to farm: open-world spots for your level (or any level range), best payers you can do first.
--   * Dungeons: solo farms by class, what can be soloed while leveling, and what full group clears pay.
--   * Saving up: what your next class training costs (read from your trainer's list), riding at 40 and 60, a bar
--     for how close you are, and tips for your class and professions (with the Treasurer's auction prices).
-- Click a row to pin it on the map. /ugold (/ugold dungeons, /ugold save) - also the Gold Farming page in /ugly.
-- Trainer prices stay in UglyUICharDB.goals: the rotation helper reads them there too.

local ns = UglyUI
if not ns then return end
local db

local M = { key = "gold", defaults = { enabled = true, hideProf = false, skipProf = false } }
ns.RegisterModule(M)

local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local FARMS, DUNGEONS, GATHER = ns.GOLD_FARMS or {}, ns.GOLD_DUNGEONS or {}, ns.GATHER or {}
local CLASS_NAME, CLASS = UnitClass("player")
local WEEK = 7 * 24 * 3600

-- Riding prices from WoW Forever guides (the gold goes into the skill and the first mount comes with it).
-- Replaced by the real price as soon as you open a riding trainer. Honored with your faction: 10% off.
local RIDING = {
    { name = "Apprentice Riding", lvl = 40, cost = 100 * 10000, skill = 75 },
    { name = "Journeyman Riding", lvl = 60, cost = 1000 * 10000, skill = 150 },
}

-- Per-character notes (training costs differ per class, riding per character)
---------------------------------------------------------------------------
local function Char()
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    local g = UglyUICharDB.goals
    if type(g) ~= "table" then g = {} UglyUICharDB.goals = g end
    g.train = type(g.train) == "table" and g.train or {}     -- [name|rank] = { n, r, l = level, c = copper, now = learnable now }
    g.riding = type(g.riding) == "table" and g.riding or {}  -- [name] = copper (what your riding trainer asks)
    return g
end

local function Money(c)
    c = math.floor((c or 0) + 0.5)
    if c <= 0 then return "0" end
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if cp > 0 and g == 0 then out[#out + 1] = cp .. "|cffeda55fc|r" end
    return table.concat(out, " ")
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

-- Trainer: read the upcoming spells and what they cost
---------------------------------------------------------------------------
local scanning = false
local function ScanTrainer()
    if scanning or not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
    scanning = true
    local g = Char()
    local isTrade = IsTradeskillTrainer and IsTradeskillTrainer()
    local fresh, riding = {}, false
    for i = 1, GetNumTrainerServices() or 0 do
        local ok, name, rank, category = pcall(GetTrainerServiceInfo, i)
        if ok and name and category ~= "header" then
            local cost = tonumber((GetTrainerServiceCost and select(1, GetTrainerServiceCost(i))) or 0) or 0
            local lvl = tonumber(GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 0) or 0
            if name:find("Riding") then
                riding = true
                if cost > 0 then g.riding[name] = cost end
            elseif not isTrade and (category == "available" or category == "unavailable") then
                fresh[name .. "|" .. (rank or "")] = { n = name, r = rank, l = lvl, c = cost, now = category == "available" }
            end
        end
    end
    -- a class trainer shows its whole list: that's the new truth (not for riding / profession trainers)
    if not isTrade and not riding and next(fresh) then g.train = fresh g.when = time and time() or 0 end
    scanning = false
end

local function TrainingSums()
    local g = Char()
    local lvl = UnitLevel("player") or 1
    local nowCost, nowN, nextLvl, nextCost, nextN, to40 = 0, 0, nil, 0, 0, 0
    for _, s in pairs(g.train) do
        if s.l <= lvl then
            nowCost, nowN = nowCost + s.c, nowN + 1
        else
            if not nextLvl or s.l < nextLvl then nextLvl = s.l end
            if s.l <= 40 then to40 = to40 + s.c end
        end
    end
    if nextLvl then
        for _, s in pairs(g.train) do if s.l == nextLvl then nextCost, nextN = nextCost + s.c, nextN + 1 end end
    end
    return { nowCost = nowCost, nowN = nowN, nextLvl = nextLvl, nextCost = nextCost, nextN = nextN, to40 = to40,
             known = next(g.train) ~= nil }
end

local function RidingSkill()
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, header, _, rank = GetSkillLineInfo(i)
            if not header and name == "Riding" then return rank or 0 end
        end
    end
    return 0
end

local function RidingSteps()
    local g, skill, out = Char(), RidingSkill(), {}
    for _, r in ipairs(RIDING) do
        local cost = g.riding[r.name] or r.cost
        out[#out + 1] = { name = r.name, lvl = r.lvl, cost = cost, real = g.riding[r.name] ~= nil,
                          done = skill >= r.skill or KnowsSpell(r.name) }
    end
    return out
end

---------------------------------------------------------------------------
-- What you can do: professions, faction, class
---------------------------------------------------------------------------
local CLASS_TIPS = {
    WARRIOR = "Grind humanoids for coin, cloth and gear to sell; tanks get dungeon invites fast and the drops add up.",
    PALADIN = "You can grind for a long time without stopping to drink - long solo grinds on humanoids pay steadily.",
    HUNTER  = "Your pet lets you solo elites and tough packs others skip; skin or sell everything they drop.",
    ROGUE   = "Pick Pocket humanoids before you kill them, and once you have Lockpicking, open lockboxes for other players for tips.",
    PRIEST  = "Heal dungeon runs - healers get groups quickly, and the drops are worth more than questing time.",
    SHAMAN  = "Heal dungeon runs to skip the DPS queue, and grind humanoids for coin and cloth between quests.",
    MAGE    = "Area-of-effect grinding on packs is the fastest coin for mages; from 40, sell portals in the capital cities.",
    WARLOCK = "DoT several mobs at once while grinding, and offer summons for tips once you can summon.",
    DRUID   = "Herbalism suits druids (gather in travel form without dismounting); heal or tank dungeons for groups.",
}

local function Professions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local function Add(...)
            for i = 1, select("#", ...) do   -- not ipairs: there are gaps (no archaeology, a free slot)
                local idx = select(i, ...)
                if idx then
                    local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                    if ok and name then out[name] = rank or 0 end
                end
            end
        end
        Add(GetProfessions())
    elseif GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, header, _, rank = GetSkillLineInfo(i)
            if not header and name then out[name] = rank or 0 end
        end
    end
    return out
end

local function MySide(e)
    if not e.fac then return true end
    return e.fac == ((UnitFactionGroup("player") == "Horde") and "H" or "A")
end

-- one number to sort a { low, high } range by (closer to the low end, so one lucky report doesn't win)
local function Worth(e) return e.g and math.sqrt(e.g[1] * e.g[2]) or 0 end

local function Num(v) return v >= 10 and ("%d"):format(math.floor(v + 0.5)) or (("%.1f"):format(v):gsub("%.0$", "")) end
local function PerHour(e)
    if not e.g then return "|cffaaaaaano rate|r" end
    local a, b = e.g[1], e.g[2]
    if b < 1 then
        return ("~%d|cffc7c7cfs|r/h"):format(math.floor((a + b) / 2 * 100 + 0.5))
    end
    a, b = Num(a), Num(b)
    return (a == b and "~" .. a or a .. "-" .. b) .. "|cffffd700g|r/h"
end

local function ItemList(e)
    local t = {}
    for _, it in ipairs(e.items or {}) do t[#t + 1] = it[2] end
    return table.concat(t, ", ")
end

-- "ok", "low" (you have the profession, not the skill yet) or "no"
local function ProfState(e, profs)
    if not e.prof then return "ok" end
    local s = profs[e.prof]
    if not s then return "no" end
    return s >= (e.skill or 1) and "ok" or "low"
end

local BANDS = { { "My level" }, { "1-20", 1, 20 }, { "21-30", 21, 30 }, { "31-40", 31, 40 }, { "41-50", 41, 50 }, { "51-60", 51, 60 } }
local band = 1

-- Skinning spots for your level, worked out from your own prices instead of a guide: the leather at the auction house
-- or vendor price, or what it brings crafted with a recipe you know, plus the usual gray loot. The camps come with the
-- Missions module. Assumes a camp of 30 gives about 80 kills an hour and 1.3 leather a kill.
local function SkinFarms(lvl, skill)
    local out = {}
    for _, m in ipairs(ns.MISSION_MATS or {}) do
        if m.grp == "Leather" then
            local sell = tonumber((select(11, GII(m.id)))) or 0
            local p, _, stale
            if ns.AHPrice then p, _, stale = ns.AHPrice(m.id) end
            if p and not stale then sell = math.max(sell, p * 0.95) end
            local each, tip = sell, nil
            local use, made, how
            if ns.CraftUse then use, made, how = ns.CraftUse(m.id) end
            if use and sell > 0 and use > sell * 1.1 then
                -- only so many of one thing sell at the auction house, so that counts for 1.5x at the most
                each = how == "vendor" and use or math.min(use, sell * 1.5)
                tip = ("Worth more crafted: %s, then %s it."):format(GII(made) or "something you can make", how)
            end
            for _, x in ipairs(each > 0 and m.spots or {}) do
                if x[2] <= lvl and x[1] >= lvl - 8 and not x[7]:find("Shadowstalker", 1, true) then   -- satyrs: no leather worth the trip
                    local rate = 80 * (0.5 + 0.5 * math.min(x[6], 30) / 30) * (1.3 * each + (x[1] + x[2]) / 2 * 12) / 10000
                    local need = x[2] <= 10 and 1 or x[2] <= 20 and (x[2] - 10) * 10 or x[2] * 5
                    out[#out + 1] = { e = { lo = x[1], hi = x[2], zone = x[3], x = x[4], y = x[5], what = x[7], skin = true,
                        g = { math.floor(rate * 8 + 0.5) / 10, math.floor(rate * 12 + 0.5) / 10 }, items = { { m.id, m.name } },
                        prof = "Skinning", skill = need, tip = tip or "Skin everything. The rate is worked out from your own prices." },
                        st = skill >= need and "ok" or "low", skill = skill }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.st ~= b.st then return a.st == "ok" end
        return Worth(a.e) > Worth(b.e)
    end)
    return out
end

-- all = every skinning spot, for the Missions module to weigh the trip; the window shows the best four
local function FarmList(b, all)
    local lvl, profs, out = UnitLevel("player") or 1, Professions(), {}
    local rank = { ok = 1, low = 2, no = 3 }
    for _, e in ipairs(FARMS) do
        local fits
        if b[2] then
            fits = e.lo <= b[3] and e.hi >= b[2]
        else
            fits = e.lo <= lvl + 1 and e.hi >= lvl - 4
        end
        local st = ProfState(e, profs)
        if fits and MySide(e) and not (st == "no" and db and db.gold.hideProf) then
            out[#out + 1] = { e = e, st = st, skill = e.prof and profs[e.prof] }
        end
    end
    if not b[2] and profs.Skinning then
        for i, x in ipairs(SkinFarms(lvl, profs.Skinning)) do if all or i <= 4 then out[#out + 1] = x end end
    end
    table.sort(out, function(x, y)
        if x.st ~= y.st then return rank[x.st] < rank[y.st] end
        local a, c = Worth(x.e), Worth(y.e)
        if a ~= c then return a > c end
        if x.e.zone ~= y.e.zone then return x.e.zone < y.e.zone end
        return x.e.what < y.e.what
    end)
    return out
end

-- for the Missions module: the farms for your level, { e = farm, st = "ok" / "low" / "no" }, best first
function ns.GoldFarmList() db = db or ns.GetDB() return FarmList(BANDS[1], true) end

local function ClassFits(e) return not e.cls or (" " .. e.cls .. " "):find(" " .. CLASS .. " ", 1, true) ~= nil end
local function ClassNames(e)
    local t = {}
    for c in (e.cls or ""):gmatch("%a+") do
        t[#t + 1] = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or (c:sub(1, 1) .. c:sub(2):lower())
    end
    return table.concat(t, ", ")
end

-- the dungeon list: { head = text } and { e = entry, ok = you can do it now }
local function DungeonList()
    local lvl, out = UnitLevel("player") or 1, {}
    local function Section(kind, head)
        local list = {}
        for _, e in ipairs(DUNGEONS) do
            if e.kind == kind and MySide(e) then
                local ok
                if kind == "group" then ok = lvl >= e.lo - 1 and lvl <= e.hi + 3
                else ok = ClassFits(e) and lvl >= e.lvl end
                list[#list + 1] = { e = e, ok = ok, fits = ClassFits(e) }
            end
        end
        table.sort(list, function(x, y)
            if x.ok ~= y.ok then return x.ok end
            if x.fits ~= y.fits then return x.fits end
            local a, c = Worth(x.e), Worth(y.e)
            if a ~= c then return a > c end
            return x.e.name < y.e.name
        end)
        out[#out + 1] = { head = head }
        for _, r in ipairs(list) do out[#out + 1] = r end
    end
    if lvl >= 58 then Section("solo60", "Alone at 60") end
    Section("group", "Full group clears - gold an hour for each player")
    Section("solo", "Alone while leveling")
    if lvl < 58 then Section("solo60", "Alone at 60") end
    return out
end

---------------------------------------------------------------------------
-- Saving up: tips for your class and professions
---------------------------------------------------------------------------
local function GoldIdeas()
    local ideas = {}
    local lvl = UnitLevel("player") or 1
    local profs = Professions()
    local anyPrice = false
    local top = FarmList(BANDS[1])[1]
    if top and top.st == "ok" and top.e.g then
        ideas[#ideas + 1] = ("Best spot for you right now: |cffffffff%s|r - %s, %s."):format(top.e.zone, top.e.what, PerHour(top.e))
    end
    for _, prof in ipairs({ "Herbalism", "Mining", "Skinning" }) do
        local list, skill = GATHER[prof], profs[prof]
        if list and skill then
            local best = {}
            for _, it in ipairs(list) do
                if it[3] <= skill + 25 then           -- what you can gather now (and the next tier)
                    local p, age
                    if ns.AHPrice then p, age = ns.AHPrice(it[1]) end
                    if p and age and age < WEEK then
                        best[#best + 1] = { name = it[2], p = p, need = it[3] }
                        anyPrice = true
                    end
                end
            end
            table.sort(best, function(a, b) return a.p > b.p end)
            if #best > 0 then
                local parts = {}
                for i = 1, math.min(3, #best) do
                    local b = best[i]
                    parts[#parts + 1] = ("%s ~%s%s"):format(b.name, Money(b.p),
                        b.need > skill and (" |cffaaaaaa(at %d skill)|r"):format(b.need) or "")
                end
                ideas[#ideas + 1] = ("|cff66ff66%s|r (%d): best sellers on the AH - %s each."):format(prof, skill, table.concat(parts, ", "))
            else
                local reach
                for _, it in ipairs(list) do if it[3] <= skill then reach = it[2] end end
                ideas[#ideas + 1] = ("|cff66ff66%s|r (%d): you can gather up to %s. Scan the AH with the Treasurer to see which pays best."):format(
                    prof, skill, reach or "the starter tier")
            end
        end
    end
    if not (profs.Herbalism or profs.Mining or profs.Skinning) then
        ideas[#ideas + 1] = "No gathering profession yet: gatherers make the steadiest gold at every level. Herbs and ore top most of the lists here."
    end
    if CLASS_TIPS[CLASS] then ideas[#ideas + 1] = "|cff66ccff" .. CLASS_NAME .. ":|r " .. CLASS_TIPS[CLASS] end
    if lvl < 40 then
        ideas[#ideas + 1] = "Sell green (uncommon) items on the AH instead of to vendors - the Treasurer shows which way pays more for everything in your bags."
    end
    if lvl >= 48 then
        ideas[#ideas + 1] = "Quests from level 48 on pay extra gold. Do them before you settle in to farm."
    end
    ideas[#ideas + 1] = "Buy only the training ranks you'll actually use, and keep riding gold apart from everything else."
    if not anyPrice and ns.AHPrice then
        ideas[#ideas + 1] = "|cffaaaaaaTip: run a bargain scan with the Treasurer at the auction house to see your own prices here.|r"
    end
    return ideas
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local WIDTH, HEIGHT = 480, 560
local W = CreateFrame("Frame", "UglyUIGoldFrame", UIParent)
W:SetSize(WIDTH, HEIGHT)
W:SetPoint("CENTER", 240, 40)
W:SetFrameStrata("DIALOG")
W:SetToplevel(true)
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIGoldFrame")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
W.title:SetPoint("TOPLEFT", 12, -10)
W.title:SetText("Gold farming")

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

local tab = "farm"
local Refresh
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -6, -6)

local scroll = CreateFrame("ScrollFrame", nil, W, "UIPanelScrollFrameTemplate")
local body = CreateFrame("Frame", nil, scroll)
body:SetSize(WIDTH - 46, 10)
scroll:SetScrollChild(body)

local function Top() scroll:SetVerticalScroll(0) end
local tabs = {}
for i, t in ipairs({ { "farm", "Where to farm" }, { "dungeon", "Dungeons" }, { "save", "Saving up" } }) do
    local b = Btn(W, 120, 22, t[2], function() tab = t[1] Refresh() Top() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 126, -36)
    b.key = t[1]
    tabs[i] = b
end
local bandBtns = {}
for i, bd in ipairs(BANDS) do
    local b = Btn(W, 70, 18, bd[1], function() band = i Refresh() Top() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 75, -64)
    bandBtns[i] = b
end
local foot = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
foot:SetPoint("BOTTOMLEFT", 12, 10)
foot:SetPoint("BOTTOMRIGHT", -12, 10)
foot:SetJustifyH("LEFT")

-- click: a pin where we have a spot, otherwise the zone's map
local function Go(e)
    if e.at then
        for _, d in ipairs(ns.DUNGEON_ENTRANCES or {}) do
            if d[1] == e.at then
                if ns.PinDungeon and ns.PinDungeon(d) then ns.P(("pinned %s: %s, %.1f, %.1f."):format(d[1], d[2], d[3], d[4])) end
                return
            end
        end
        return
    end
    if e.x and ns.PinDungeon and ns.PinDungeon({ e.what, e.zone, e.x, e.y }) then
        ns.P(("pinned %s: %s, %.1f, %.1f."):format(e.what, e.zone, e.x, e.y))
        return
    end
    if InCombatLockdown() then ns.P("the map can wait until after the fight.") return end
    local m = ns.ZoneMapID and ns.ZoneMapID(e.zone)
    if m and OpenWorldMap then pcall(OpenWorldMap, m)
    elseif m and WorldMapFrame then ShowUIPanel(WorldMapFrame) pcall(WorldMapFrame.SetMapID, WorldMapFrame, m) end
end

local ROW = 36
local rows, heads = {}, {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, body)
    r:SetHeight(ROW - 2)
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
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.name or e.what, 1, 0.82, 0)
        GameTooltip:AddLine(e.zone or e.at, 1, 1, 1)
        if e.g then GameTooltip:AddLine("Guides say " .. PerHour(e) .. (e.kind == "group" and " for each player" or ""), 0.8, 0.8, 0.8) end
        if e.prof then GameTooltip:AddLine(("Needs %s %d"):format(e.prof, e.skill), 0.8, 0.8, 0.8) end
        if e.cls then GameTooltip:AddLine("Done by: " .. ClassNames(e), 0.8, 0.8, 0.8, true) end
        if e.tip then GameTooltip:AddLine(e.tip, 0.6, 0.85, 1, true) end
        for _, it in ipairs(e.items or {}) do
            local p, age
            if ns.AHPrice then p, age = ns.AHPrice(it[1]) end
            GameTooltip:AddDoubleLine(it[2], (p and age and age < WEEK) and Money(p) or "no price yet", 1, 1, 1, 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine((e.at or e.x) and "Click to pin it on your map." or "Click to open the zone's map.", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) if self.e then Go(self.e) end end)
    rows[i] = r
    return r
end
local function Head(i)
    local h = heads[i]
    if h then return h end
    h = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heads[i] = h
    return h
end
local empty = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
empty:SetPoint("TOPLEFT", 2, -6)
empty:SetPoint("TOPRIGHT", -4, -6)
empty:SetJustifyH("LEFT")

-- saving up
local G = CreateFrame("Frame", nil, body)
G:SetPoint("TOPLEFT", 2, -4)
G:SetPoint("TOPRIGHT", -4, -4)
G:SetHeight(10)
G.text = G:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
G.text:SetPoint("TOPLEFT")
G.text:SetPoint("RIGHT")
G.text:SetJustifyH("LEFT")
G.text:SetSpacing(3)
G.bar = CreateFrame("StatusBar", nil, G)
G.bar:SetHeight(14)
G.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
G.bar.bg = G.bar:CreateTexture(nil, "BACKGROUND")
G.bar.bg:SetAllPoints()
G.bar.bg:SetColorTexture(0, 0, 0, 0.6)
G.bar.t = G.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
G.bar.t:SetPoint("CENTER")
G.ideas = G:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
G.ideas:SetJustifyH("LEFT")
G.ideas:SetSpacing(4)

local function Place(r, y)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetPoint("TOPRIGHT", 0, -y)
    r:Show()
end
local function Finish(n, h, y)
    for i = n + 1, #rows do rows[i]:Hide() end
    for i = h + 1, #heads do heads[i]:Hide() end
    body:SetHeight(math.max(10, y + 6))
end

local function ShowFarms()
    G:Hide()
    local list = FarmList(BANDS[band])
    for i, x in ipairs(list) do
        local r, e = Row(i), x.e
        r.e = e
        r.lvl:SetText("|cffaaaaaa" .. (e.lo == e.hi and e.lo or e.lo .. "-" .. e.hi) .. "|r")
        r.pay:SetText(PerHour(e))
        r.name:SetText(e.zone .. ": " .. e.what)
        local info = ItemList(e)
        if info == "" then info = e.tip or "" end
        if x.st == "low" then info = ("|cffffd200needs %s %d (you have %d)|r  "):format(e.prof, e.skill, x.skill or 0) .. info
        elseif x.st == "no" then info = ("|cffff6666needs %s %d|r  "):format(e.prof, e.skill) .. info
        elseif e.prof then info = "|cff66ff66" .. e.prof .. "|r  " .. info end
        r.info:SetText(info)
        r:SetAlpha(x.st == "ok" and 1 or 0.55)
        Place(r, (i - 1) * ROW)
    end
    empty:SetShown(#list == 0)
    empty:SetText("Nothing worth farming at your level yet: quests pay more. Pick a level range above to look ahead.")
    Finish(#list, 0, math.max(#list * ROW, 30))
    foot:SetText("Gold per hour is from player guides (Dec 2026) and moves with prices. Hover for your own AH prices, click for the map.")
end

local function ShowDungeons()
    G:Hide()
    empty:Hide()
    local n, h, y = 0, 0, 0
    for _, x in ipairs(DungeonList()) do
        if x.head then
            h = h + 1
            local hd = Head(h)
            hd:ClearAllPoints()
            hd:SetPoint("TOPLEFT", 2, -(y + 6))
            hd:SetText(x.head)
            hd:Show()
            y = y + 24
        else
            n = n + 1
            local r, e = Row(n), x.e
            r.e = e
            r.lvl:SetText("|cffaaaaaa" .. (e.kind == "group" and (e.lo .. "-" .. e.hi) or (e.lvl .. (e.lvl < 60 and "+" or ""))) .. "|r")
            r.pay:SetText(PerHour(e))
            r.name:SetText(e.name)
            local info = e.tip or ItemList(e)
            if e.kind ~= "group" then
                info = (not e.cls and "|cff66ff66any class|r" or (x.fits and "|cff66ff66" or "|cffff6666") .. ClassNames(e) .. "|r")
                    .. (info ~= "" and "  " .. info or "")
            end
            r.info:SetText(info)
            r:SetAlpha(x.ok and 1 or 0.55)
            Place(r, y)
            y = y + ROW
        end
    end
    Finish(n, h, y)
    foot:SetText("You can enter about 5 dungeons an hour, so aim for 12-minute runs. Rates are player reports (Dec 2026), solo ones in good gear.")
end

local function ShowSavings()
    Finish(0, 0, 0)
    empty:Hide()
    foot:SetText("Training costs come from your class trainer: open the window once and UglyUI reads them.")
    G:Show()
    local money = GetMoney and GetMoney() or 0
    local lvl = UnitLevel("player") or 1
    local t, lines = TrainingSums(), {}
    lines[#lines + 1] = ("You have: |cffffffff%s|r"):format(Money(money))
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffffd200Class training|r"
    local goal, goalName
    if not t.known then
        lines[#lines + 1] = "|cffaaaaaaVisit your class trainer once - UglyUI reads the spells that are coming and what they cost.|r"
    else
        if t.nowN > 0 then
            lines[#lines + 1] = ("Ready to learn now: %d spell%s, %s"):format(t.nowN, t.nowN == 1 and "" or "s", Money(t.nowCost))
            goal, goalName = t.nowCost, "training you can learn now"
        end
        if t.nextLvl then
            lines[#lines + 1] = ("Next at level %d: %d spell%s, %s"):format(t.nextLvl, t.nextN, t.nextN == 1 and "" or "s", Money(t.nextCost))
            if not goal then goal, goalName = t.nextCost, ("level %d training"):format(t.nextLvl) end
        end
        if lvl < 40 and t.to40 > 0 then lines[#lines + 1] = ("All training up to level 40: %s"):format(Money(t.to40)) end
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffffd200Riding|r"
    local ride
    for _, r in ipairs(RidingSteps()) do
        local tag = r.done and "|cff66ff66learned|r" or (Money(r.cost) .. (r.real and "" or " |cffaaaaaa(guide price - checked at your riding trainer)|r"))
        lines[#lines + 1] = ("%s (level %d): %s"):format(r.name, r.lvl, tag)
        if not r.done and not ride then ride = r end
    end
    if ride then lines[#lines + 1] = "|cffaaaaaaHonored with your home faction: 10% off riding.|r" end
    -- the bar: next training plus the next riding step, saved up together
    if ride then
        local total = (goal or 0) + ride.cost
        goal, goalName = total, (goalName and (goalName .. " + ") or "") .. ride.name
    end
    G.text:SetText(table.concat(lines, "\n"))
    G.bar:ClearAllPoints()
    G.bar:SetPoint("TOPLEFT", G.text, "BOTTOMLEFT", 0, -10)
    G.bar:SetPoint("RIGHT", G, "RIGHT", 0, 0)
    if goal and goal > 0 then
        G.bar:SetMinMaxValues(0, goal)
        G.bar:SetValue(math.min(money, goal))
        local r, gc, b = ns.BorderRGB()
        G.bar:SetStatusBarColor(money >= goal and 0.2 or r, money >= goal and 0.9 or gc, money >= goal and 0.2 or b)
        G.bar.t:SetText(money >= goal and ("Enough for " .. goalName .. "!")
            or ("Saving for %s: %s to go"):format(goalName, Money(goal - money)))
        G.bar:Show()
    else
        G.bar:Hide()
    end
    local ideas = GoldIdeas()
    G.ideas:ClearAllPoints()
    G.ideas:SetPoint("TOPLEFT", G.bar:IsShown() and G.bar or G.text, "BOTTOMLEFT", 0, -14)
    G.ideas:SetPoint("RIGHT", G, "RIGHT", 0, 0)
    G.ideas:SetText("|cffffd200Ways to make the gold|r\n- " .. table.concat(ideas, "\n- "))
    local hgt = (G.text:GetStringHeight() or 200) + 24 + (G.ideas:GetStringHeight() or 200) + 30
    G:SetHeight(hgt)
    body:SetHeight(hgt + 8)
end

function Refresh()
    if not W:IsShown() then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    local function Paint(btn, on) local k = on and 0.55 or 0.2 btn.bg:SetColorTexture(r * k, g * k, b * k, 1) end
    for _, t in ipairs(tabs) do Paint(t, t.key == tab) end
    for i, t in ipairs(bandBtns) do Paint(t, i == band) t:SetShown(tab == "farm") end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 12, tab == "farm" and -90 or -66)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    if tab == "save" then ShowSavings() elseif tab == "dungeon" then ShowDungeons() else ShowFarms() end
end

function ns.ShowGold(which)
    db = ns.GetDB()
    if W:IsShown() and not which then W:Hide() return end
    if which then tab = which end
    W:Show()
    W:Raise()
    Refresh()
    Top()
end

SLASH_UGLYUIGOLD1 = "/ugold"
SlashCmdList.UGLYUIGOLD = function(msg)
    msg = (msg or ""):lower()
    if msg:find("dung") then ns.ShowGold("dungeon")
    elseif msg:find("sav") or msg:find("train") or msg:find("rid") then ns.ShowGold("save")
    elseif msg:find("farm") then ns.ShowGold("farm")
    else ns.ShowGold() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local soon = false
local function SoonRefresh()
    if soon or not W:IsShown() then return end
    soon = true
    C_Timer.After(0.5, function() soon = false if ns.Guard then ns.Guard("Gold", Refresh) else Refresh() end end)
end
-- The trainer list hides spells you're too low for. Show them while the trainer is open (that's how we
-- read what's coming and what it costs), and put your filter back when you close it.
local restoreFilter = false
ev:SetScript("OnEvent", function(_, event)
    if event == "TRAINER_SHOW" then
        if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter and not GetTrainerServiceTypeFilter("unavailable") then
            restoreFilter = true
            pcall(SetTrainerServiceTypeFilter, "unavailable", 1)   -- fires TRAINER_UPDATE, which scans
        end
        if ns.Guard then ns.Guard("Gold", ScanTrainer) else ScanTrainer() end
    elseif event == "TRAINER_UPDATE" then
        if ns.Guard then ns.Guard("Gold", ScanTrainer) else ScanTrainer() end
    elseif event == "TRAINER_CLOSED" then
        if restoreFilter and SetTrainerServiceTypeFilter then pcall(SetTrainerServiceTypeFilter, "unavailable", 0) end
        restoreFilter = false
    end
    SoonRefresh()
end)
for _, e in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "PLAYER_LEVEL_UP", "PLAYER_MONEY",
                     "LEARNED_SPELL_IN_TAB", "SKILL_LINES_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function M.init() db = ns.GetDB() end
function M.apply()
    db = ns.GetDB()
    if db.gold and db.gold.enabled == false then W:Hide() elseif W:IsShown() then Refresh() end
end
