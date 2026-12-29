-- UglyUI - Talents
-- All three talent trees in one themed window instead of Blizzard's, a planner (calculator) you can
-- switch on to try builds without spending anything, and a suggested next point that glows.
-- Suggestions follow a build: a popular leveling build for your class/spec, or your own saved plan.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "talents",
    defaults = {
        enabled  = true,
        replace  = true,     -- open ours instead of Blizzard's talent window
        suggest  = true,     -- glow on the next point of your build
        remind   = true,     -- chat line when you have a point to spend
        confirm  = true,     -- click twice to learn (talents cost gold to undo)
        build    = {},       -- [character] = build key
        mine     = {},       -- [character] = { {name, rank}, ... } saved from the planner
        plans    = {},       -- [character] = { {tab, i, r}, ... } the planner's points, in order
        point    = nil,
    },
}
ns.RegisterModule(M)

local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local _, CLASS = UnitClass("player")
local CELL, ICON, COLS, ROWS = 46, 36, 4, 7
local TREE_W = COLS * CELL + 20

---------------------------------------------------------------------------
-- Builds: { name of talent, rank to reach }, in the order to take them
---------------------------------------------------------------------------
-- WoW Forever's own trees (Dec 2026). enh = the mana-friendly leveling order from the big guides (two-hander);
-- the others = the order most players take while leveling. tab = its tree, so the build follows the spec you're in.
local BUILDS = {
    SHAMAN = {
        { key = "enh", tab = 2, name = "Enhancement leveling", list = {
            { "Thundering Strikes", 5 }, { "Mental Dexterity", 3 }, { "Ancestral Knowledge", 2 }, { "Shamanistic Focus", 1 },
            { "Anticipation", 3 }, { "Ancestral Knowledge", 3 }, { "Stormstrike", 1 }, { "Improved Ghost Wolf", 2 }, { "Flurry", 2 },
            { "Improved Stormstrike", 2 }, { "Spirit Weapons", 1 }, { "Tidal Focus", 5 }, { "Mindfulness", 3 }, { "Mental Quickness", 2 },
            { "Maelstrom Weapon", 1 }, { "Improved Reincarnation", 2 }, { "Water Shield", 1 }, { "Convection", 5 },
            { "Elemental Devastation", 3 }, { "Call of Flame", 2 }, { "Elemental Focus", 1 }, { "Flurry", 5 } } },
        { key = "ele", tab = 1, name = "Elemental leveling", list = {
            { "Concussion", 5 }, { "Elemental Alacrity", 3 }, { "Call of Flame", 2 }, { "Convection", 5 }, { "Call of Flame", 3 },
            { "Elemental Focus", 1 }, { "Eye of the Storm", 3 }, { "Lightning Overload", 3 }, { "Call of Thunder", 1 },
            { "Elemental Reach", 1 }, { "Elemental Fury", 5 } } },
        { key = "resto", tab = 3, name = "Restoration", list = {
            { "Improved Healing Wave", 5 }, { "Mindfulness", 3 }, { "Tidal Focus", 5 }, { "Healing Focus", 3 }, { "Water Shield", 1 },
            { "Ancestral Healing", 3 }, { "Mana Tide Totem", 1 }, { "Healing Way", 3 }, { "Nature's Swiftness", 1 },
            { "Purification", 5 }, { "Tidal Mastery", 5 }, { "Restorative Totems", 5 }, { "Riptide", 1 },
            { "Ancestral Knowledge", 5 }, { "Thundering Strikes", 5 } } },
    },
    ROGUE = {
        { key = "combat", tab = 2, name = "Combat leveling", list = {
            { "Efficient Strikes", 2 }, { "Coup de Grace", 3 }, { "Deflection", 3 }, { "Precision", 3 }, { "Riposte", 1 },
            { "Composure", 2 }, { "Endurance", 2 }, { "Flawless Execution", 1 }, { "Aggression", 3 }, { "Weapon Expertise", 2 },
            { "Blade Flurry", 1 }, { "Dual Wield Specialization", 2 }, { "Flash of Steel", 5 }, { "Hack and Slash", 5 },
            { "Adrenaline Rush", 1 }, { "Malice", 5 }, { "Ruthlessness", 3 }, { "Improved Slice and Dice", 3 },
            { "Lethality", 2 }, { "Vigor", 2 } } },
        { key = "assa", tab = 1, name = "Assassination leveling", list = {
            { "Malice", 5 }, { "Ruthlessness", 3 }, { "Improved Slice and Dice", 3 }, { "Vigor", 2 }, { "Lethality", 2 },
            { "Vile Poisons", 5 }, { "Cold Blood", 1 }, { "Relentless Strikes", 5 }, { "Venom", 1 }, { "Seal Fate", 3 },
            { "Mutilate", 1 }, { "Coup de Grace", 3 }, { "Lightning Reflexes", 2 }, { "Puncturing Wounds", 3 }, { "Precision", 1 } } },
        { key = "sub", tab = 3, name = "Subtlety leveling", list = {
            { "Opportunity", 5 }, { "Improved Ambush", 3 }, { "Dirty Deeds", 2 }, { "Serrated Blades", 3 }, { "Initiative", 3 },
            { "Premeditation", 1 }, { "Ghostly Strike", 1 }, { "Elusiveness", 2 }, { "Camouflage", 3 }, { "Hemorrhage", 1 },
            { "Preparation", 1 }, { "Boot Knife", 5 }, { "Efficient Strikes", 2 }, { "Coup de Grace", 3 }, { "Death Mark", 1 },
            { "Precision", 3 }, { "Malice", 5 }, { "Improved Slice and Dice", 3 }, { "Ruthlessness", 3 }, { "Blood Splatter", 1 } } },
    },
}

---------------------------------------------------------------------------
-- Reading the trees
---------------------------------------------------------------------------
local trees = {}        -- [tab] = { name, spent, bg, talents = { [i] = t } }
local byName = {}       -- talent name -> t
local byPos = {}        -- "tab:tier:col" -> t

local unnamed = false  -- some talents had no name yet the last time we looked (right after logging in)
local mode            -- "traits" (WoW Forever: Retail's talent system with the classic trees) or "classic"
local cfgID, treeID   -- traits: the active loadout and its tree

local function TabInfo(tab)
    local r = { pcall(GetTalentTabInfo, tab) }
    if not r[1] then return "?", 0 end
    if type(r[2]) == "number" and type(r[3]) == "string" then   -- newer layout: id, name, desc, icon, spent, bg
        return r[3], r[6] or 0, r[7]
    end
    return r[2], r[4] or 0, r[5]                                 -- classic: name, icon, spent, bg
end

local function Unspent()
    if mode == "traits" and cfgID and treeID and C_Traits.GetTreeCurrencyInfo then
        local ok, cur = pcall(C_Traits.GetTreeCurrencyInfo, cfgID, treeID, false)
        if ok and type(cur) == "table" and cur[1] then return tonumber(cur[1].quantity) or 0 end
    end
    local n
    if UnitCharacterPoints then n = UnitCharacterPoints("player") end
    if not n and GetUnspentTalentPoints then n = GetUnspentTalentPoints() end
    return tonumber(n) or 0
end

local function ReadClassic()
    if not (GetNumTalentTabs and GetTalentInfo) then return false end
    local any = false
    for tab = 1, GetNumTalentTabs() or 0 do
        local name, spent, bg = TabInfo(tab)
        local tr = { name = name, spent = tonumber(spent) or 0, bg = bg, talents = {} }
        trees[tab] = tr
        for i = 1, (GetNumTalents and GetNumTalents(tab)) or 0 do
            local ok, n, icon, tier, col, rank, max = pcall(GetTalentInfo, tab, i)
            if ok and n and tier and col then
                local t = { tab = tab, i = i, name = n, icon = icon, tier = tier, col = col, rank = rank or 0, max = max or 1 }
                if GetTalentPrereqs then
                    local okP, pt, pc = pcall(GetTalentPrereqs, tab, i)
                    if okP and pt then t.preTier, t.preCol = pt, pc end
                end
                tr.talents[i] = t
                byName[n] = t
                byPos[tab .. ":" .. tier .. ":" .. col] = t
                any = true
            end
        end
    end
    return any
end

-- the class's one tree on WoW Forever, holding its three classic trees as groups side by side
local function FindTree()
    cfgID = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    treeID = nil
    if cfgID and C_Traits.GetConfigInfo then
        local ok, info = pcall(C_Traits.GetConfigInfo, cfgID)
        if ok and type(info) == "table" and type(info.treeIDs) == "table" then treeID = info.treeIDs[1] end
    end
    if not treeID and C_ClassTalents and C_ClassTalents.GetTraitTreeForSpec then
        local _, _, classID = UnitClass("player")
        local getSpec = GetSpecializationInfoForClassID or (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoForClassID)
        local okS, specID = pcall(getSpec, classID, 1)
        if okS and specID then local okT, t = pcall(C_ClassTalents.GetTraitTreeForSpec, specID) if okT then treeID = t end end
    end
    return cfgID and treeID
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id)
end

-- grid steps from positions: the smallest gap between different values
local function Step(vals)
    table.sort(vals)
    local best
    for k = 2, #vals do
        local d = vals[k] - vals[k - 1]
        if d > 1 and (not best or d < best) then best = d end
    end
    return best or 1
end

local function ReadTraits()
    if not (C_Traits and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and FindTree()) then return false end
    local okN, nodeIDs = pcall(C_Traits.GetTreeNodes, treeID)
    if not okN or type(nodeIDs) ~= "table" then return false end
    local nodes = {}
    unnamed = false
    for _, nid in ipairs(nodeIDs) do
        local ok, n = pcall(C_Traits.GetNodeInfo, cfgID, nid)
        if ok and type(n) == "table" and n.ID and n.ID ~= 0 and n.isVisible ~= false and n.posX and n.posY then
            local entry = n.activeEntry and n.activeEntry.entryID or (n.entryIDs and n.entryIDs[1])
            local spell, name, icon
            if entry and C_Traits.GetEntryInfo then
                local okE, ei = pcall(C_Traits.GetEntryInfo, cfgID, entry)
                local def = okE and ei and ei.definitionID
                if def and C_Traits.GetDefinitionInfo then
                    local okD, di = pcall(C_Traits.GetDefinitionInfo, def)
                    if okD and di then
                        spell = di.spellID
                        name = di.overrideName or (spell and SpellName(spell))
                        icon = di.overrideIcon or (spell and SpellIcon(spell))
                    end
                end
            end
            if not name or name == "" then unnamed = true end   -- its spell hasn't loaded yet
            if name and name ~= "" then
                nodes[#nodes + 1] = { node = n, entry = entry, spell = spell, name = name, icon = icon }
            end
        end
    end
    if #nodes == 0 then return false end
    -- split into the three trees by x position: the two biggest gaps between columns
    local xs = {}
    for _, d in ipairs(nodes) do xs[#xs + 1] = d.node.posX end
    table.sort(xs)
    local gaps = {}
    for k = 2, #xs do if xs[k] > xs[k - 1] then gaps[#gaps + 1] = { at = (xs[k] + xs[k - 1]) / 2, size = xs[k] - xs[k - 1] } end end
    table.sort(gaps, function(a, b) return a.size > b.size end)
    local cuts = {}
    for k = 1, math.min(2, #gaps) do cuts[#cuts + 1] = gaps[k].at end
    table.sort(cuts)
    local function TabOf(x) local t = 1 for _, c in ipairs(cuts) do if x > c then t = t + 1 end end return t end
    -- tree names from the tree's groups (left to right = their order)
    local names = {}
    if C_Traits.GetGroupDisplayInfoByTreeID then
        local okG, groups = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
        if okG and type(groups) == "table" then
            table.sort(groups, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
            for k, g in ipairs(groups) do names[k] = g.displayName end
        end
    end
    local byTab = {}
    for _, d in ipairs(nodes) do
        local tab = TabOf(d.node.posX)
        byTab[tab] = byTab[tab] or {}
        table.insert(byTab[tab], d)
    end
    local byNode = {}
    for tab = 1, #cuts + 1 do
        local list = byTab[tab] or {}
        local tr = { name = names[tab] or ("Tree " .. tab), spent = 0, talents = {} }
        trees[tab] = tr
        local px, py = {}, {}
        local minX, minY
        for _, d in ipairs(list) do
            px[#px + 1], py[#py + 1] = d.node.posX, d.node.posY
            minX = math.min(minX or d.node.posX, d.node.posX)
            minY = math.min(minY or d.node.posY, d.node.posY)
        end
        local sx, sy = Step(px), Step(py)
        for i, d in ipairs(list) do
            local n = d.node
            local t = { tab = tab, i = i, name = d.name, icon = d.icon, spell = d.spell, nodeID = n.ID, entryID = d.entry,
                        tier = math.floor((n.posY - minY) / sy + 0.5) + 1, col = math.min(4, math.floor((n.posX - minX) / sx + 0.5) + 1),
                        rank = n.currentRank or n.activeRank or 0, max = n.maxRanks or 1, canBuy = n.canPurchaseRank,
                        edges = n.visibleEdges }
            tr.spent = tr.spent + t.rank
            tr.talents[i] = t
            byName[t.name] = t
            byPos[tab .. ":" .. t.tier .. ":" .. t.col] = t
            byNode[n.ID] = t
        end
    end
    -- arrows: an edge from A to B means A comes first
    for _, tr in ipairs(trees) do
        for _, t in pairs(tr.talents) do
            for _, e in ipairs(type(t.edges) == "table" and t.edges or {}) do
                local to = byNode[e.targetNode]
                if to and to.tab == t.tab then to.preTier, to.preCol = t.tier, t.col end
            end
        end
    end
    return true
end

local function Read()
    wipe(trees) wipe(byName) wipe(byPos)
    if ReadTraits() then mode = "traits" return true end
    wipe(trees) wipe(byName) wipe(byPos)
    mode = "classic"
    return ReadClassic()
end

-- points spent in each tree, for other modules working out your spec: { { name =, spent = }, ... }.
-- Works with WoW Forever's newer talent system, where the old per-tree count always says 0. Cached briefly.
local spentAt, spentList = -100, {}
function ns.TalentTreesSpent()
    if GetTime() - spentAt > 3 then
        spentAt = GetTime()
        spentList = {}
        if pcall(Read) then
            for i, tr in ipairs(trees) do spentList[i] = { name = tr.name, spent = tr.spent or 0 } end
        end
    end
    return spentList
end

-- your rank in a talent, by name (0 if you don't have it). Used by the Gear module so talents like
-- Mental Dexterity (Intellect -> attack power) count in gear scores. Cached for a few seconds.
local rankCache, rankAt, ranksOK = {}, -100, false
local function ReadRanks()
    if GetTime() - rankAt <= (ranksOK and 5 or 1) then return end
    rankAt = GetTime()
    local ok, read = pcall(Read)
    if not (ok and read) then return end          -- nothing to read yet: keep what we knew
    if not unnamed then wipe(rankCache) end       -- (a half-loaded list only adds to it)
    for n, t in pairs(byName) do rankCache[n] = t.rank or 0 end
    ranksOK = not unnamed
end
function ns.TalentRank(name)
    ReadRanks()
    return rankCache[name] or 0
end
-- false until your talents have been read completely (the first seconds after logging in)
function ns.TalentsReady()
    ReadRanks()
    return ranksOK
end
local function ForgetRanks() rankAt = -100 end

-- spend one point on t
local function Learn(t)
    if mode == "traits" and t.nodeID then
        if not (cfgID and C_Traits.PurchaseRank) then return end
        local ok = pcall(C_Traits.PurchaseRank, cfgID, t.nodeID)
        if not ok and t.entryID and C_Traits.SetSelection then ok = pcall(C_Traits.SetSelection, cfgID, t.nodeID, t.entryID) end
        if ok and C_Traits.CommitConfig then pcall(C_Traits.CommitConfig, cfgID) end
        return
    end
    pcall(LearnTalent, t.tab, t.i)
end

-- what Read found, for /ugly talents probe
function ns.TalentsProbe()
    local ok = Read()
    local n = 0
    for _, tr in ipairs(trees) do for _ in pairs(tr.talents) do n = n + 1 end end
    local msg = ("talents: mode %s, %d trees, %d talents, %d points to spend. config %s, tree %s. C_Traits %s, classic API %s"):format(
        tostring(mode), #trees, n, Unspent(), tostring(cfgID), tostring(treeID), C_Traits and "yes" or "no",
        GetNumTalentTabs and tostring(GetNumTalentTabs()) or "no")
    ns.P(msg)
    if ns.DebugNote then ns.DebugNote(msg) end
    for k, tr in ipairs(trees) do
        local c = 0 for _ in pairs(tr.talents) do c = c + 1 end
        ns.P(("  %d. %s: %d talents, %d spent"):format(k, tr.name or "?", c, tr.spent or 0))
    end
    return ok
end

local function Pre(t) return t.preTier and byPos[t.tab .. ":" .. t.preTier .. ":" .. t.preCol] end

---------------------------------------------------------------------------
-- Plan (calculator) and what's allowed
---------------------------------------------------------------------------
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
local function Plan()
    local T = db.talents
    T.plans[CharKey()] = T.plans[CharKey()] or {}
    return T.plans[CharKey()]
end

-- planned extra ranks per talent, and per tree
local planned, plannedTree, plannedTotal = {}, {}, 0
local function Tally()
    wipe(planned) wipe(plannedTree) plannedTotal = 0
    local p = Plan()
    -- drop planned points you've since learned, and anything no longer reachable
    local keep, sim, simTree = {}, {}, {}
    for _, e in ipairs(p) do
        local tr = trees[e.tab]
        local t = tr and tr.talents[e.i]
        if t and t.rank < e.r then
            local cur = t.rank + (sim[t] or 0)
            local inTree = tr.spent + (simTree[e.tab] or 0)
            local pre = Pre(t)
            local preOk = not pre or (pre.rank + (sim[pre] or 0)) >= pre.max
            if cur < t.max and inTree >= (t.tier - 1) * 5 and preOk then
                sim[t] = (sim[t] or 0) + 1
                simTree[e.tab] = (simTree[e.tab] or 0) + 1
                e.r = t.rank + sim[t]
                keep[#keep + 1] = e
            end
        end
    end
    db.talents.plans[CharKey()] = keep
    for t, n in pairs(sim) do planned[t] = n end
    for tab, n in pairs(simTree) do plannedTree[tab] = n end
    plannedTotal = #keep
end

local function TotalSpent() local n = 0 for _, tr in ipairs(trees) do n = n + tr.spent end return n end
local function MaxPoints() return math.max(0, (UnitLevel("player") or 10) - 9) end

-- can t take one more point?  withPlan: on top of the planner's points (and up to level 60)
local function CanAdd(t, withPlan)
    local tr = trees[t.tab]
    local cur = t.rank + (withPlan and planned[t] or 0)
    if cur >= t.max then return false end
    local inTree = tr.spent + (withPlan and plannedTree[t.tab] or 0)
    if inTree < (t.tier - 1) * 5 then return false end
    local pre = Pre(t)
    if pre and (pre.rank + (withPlan and planned[pre] or 0)) < pre.max then return false end
    if withPlan then return TotalSpent() + plannedTotal < 51 end
    if mode == "traits" and t.canBuy ~= nil then return t.canBuy and Unspent() > 0 end
    return Unspent() > 0
end

---------------------------------------------------------------------------
-- Suggestion: the first point of your build you haven't taken that you can take
---------------------------------------------------------------------------
local function BuildList()
    local T = db.talents
    local key = T.build[CharKey()]
    if key == "mine" then return T.mine[CharKey()], "My build" end
    if key == "none" then return nil end
    for _, b in ipairs(BUILDS[CLASS] or {}) do
        if b.key == key then return b.list, b.name end
    end
    local first = (BUILDS[CLASS] or {})[1]
    if key == nil and first then   -- not picked: the one for the tree you've put the most points in
        local best, most = first, 0
        for tab, tr in ipairs(trees) do
            for _, b in ipairs(BUILDS[CLASS]) do
                if b.tab == tab and (tr.spent or 0) > most then best, most = b, tr.spent end
            end
        end
        return best.list, best.name
    end
    if T.mine[CharKey()] then return T.mine[CharKey()], "My build" end
end

-- A point you left behind isn't suggested again and again: anything the build had more than 5 points ago counts as
-- skipped on purpose, and only comes back when there's nothing else left in it. (Your own saved build is followed to the letter.)
local BEHIND = 5
local function Suggest()
    local list, name = BuildList()
    if not list then return end
    local spent = TotalSpent()
    for pass = (name == "My build") and 2 or 1, 2 do
        local at, seen = 0, {}
        for _, e in ipairs(list) do
            at = at + math.max(0, e[2] - (seen[e[1]] or 0))
            seen[e[1]] = math.max(seen[e[1]] or 0, e[2])
            local t = byName[e[1]]
            if t and t.rank < e[2] and (pass == 2 or at > spent - BEHIND) then
                local tr, pre = trees[t.tab], Pre(t)
                if t.rank < t.max and tr.spent >= (t.tier - 1) * 5 and (not pre or pre.rank >= pre.max) then return t end
            end
        end
    end
end

function ns.TalentNextText()
    if not db or not db.talents.enabled then return end
    Read()
    local t = Suggest()
    if t then return ("%s (%d/%d) in %s"):format(t.name, t.rank + 1, t.max, trees[t.tab].name or "?") end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "UglyUITalents", UIParent)
win:SetSize(14 * 2 + TREE_W * 3 + 20, 78 + ROWS * CELL + 92)
win:SetPoint("CENTER", 0, 40)
win:SetFrameStrata("HIGH")
win:SetMovable(true)
win:SetClampedToScreen(true)
win:EnableMouse(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", function(self) self:StartMoving() end)
win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.talents.point = { p, rp, x, y }
end)
win:Hide()
tinsert(UISpecialFrames, "UglyUITalents")

win.edge = win:CreateTexture(nil, "BACKGROUND", nil, -3) win.edge:SetAllPoints()
win.bg = win:CreateTexture(nil, "BACKGROUND", nil, -2)
win.bg:SetPoint("TOPLEFT", 2, -2) win.bg:SetPoint("BOTTOMRIGHT", -2, 2)
win.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
win.title = win:CreateFontString(nil, "OVERLAY")
win.title:SetFont(font, 22, "THICKOUTLINE")
win.title:SetPoint("TOPLEFT", 16, -12)
win.title:SetText("TALENTS")
win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
win.sub:SetPoint("LEFT", win.title, "RIGHT", 10, -2)
win.points = win:CreateFontString(nil, "OVERLAY")
win.points:SetFont(font, 16, "OUTLINE")
win.points:SetPoint("TOPRIGHT", -44, -16)

local function Btn(parent, w, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -1) b.edge:SetAllPoints()
    b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg:SetPoint("TOPLEFT", 1, -1) b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    b.bg:SetColorTexture(0.06, 0.06, 0.09, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints(b.bg) hl:SetColorTexture(1, 1, 1, 0.1)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    win.btns = win.btns or {}
    win.btns[#win.btns + 1] = b
    return b
end

local close = Btn(win, 22, "X", function() win:Hide() end)
close:SetPoint("TOPRIGHT", -10, -12)

-- trees
local cells = {}
win.cells = cells
win.trees = {}
for tab = 1, 3 do
    local f = CreateFrame("Frame", nil, win)
    f:SetSize(TREE_W, ROWS * CELL + 14)
    f:SetPoint("TOPLEFT", 14 + (tab - 1) * (TREE_W + 10), -74)
    f.art = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.art:SetAllPoints()
    f.art:SetAlpha(0.22)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.05, 0.05, 0.08, 0.9)
    f.name = f:CreateFontString(nil, "OVERLAY")
    f.name:SetFont(font, 14, "OUTLINE")
    f.name:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, 5)
    f.spent = f:CreateFontString(nil, "OVERLAY")
    f.spent:SetFont(font, 14, "OUTLINE")
    f.spent:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -2, 5)
    f.lines = {}
    win.trees[tab] = f
end

local function CellPos(tier, col) return 10 + (col - 1) * CELL + (CELL - ICON) / 2, -(8 + (tier - 1) * CELL) end

local armed, armedAt   -- "tab:i" of the talent waiting for the second click (the tables are rebuilt on every refresh)
local function Key(t) return t.tab .. ":" .. t.i end
local function Paint() end  -- forward

local function OnClick(self, button)
    local t = self.t
    if not t then return end
    if win.planMode then
        local p = Plan()
        if button == "RightButton" then
            for k = #p, 1, -1 do if p[k].tab == t.tab and p[k].i == t.i then table.remove(p, k) break end end
        elseif CanAdd(t, true) then
            p[#p + 1] = { tab = t.tab, i = t.i, r = t.rank + (planned[t] or 0) + 1 }
        end
        Paint()
        return
    end
    if button ~= "LeftButton" or not CanAdd(t, false) then return end
    if db.talents.confirm and armed ~= Key(t) then
        armed, armedAt = Key(t), GetTime()
        Paint()
        return
    end
    armed = nil
    Learn(t)
end

local function Tip(self)
    local t = self.t
    if not t then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local shown = false
    if t.spell then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, t.spell) end
    if not shown and mode == "classic" then shown = pcall(GameTooltip.SetTalent, GameTooltip, t.tab, t.i) end
    if not shown then GameTooltip:AddLine(t.name, 1, 1, 1) end
    GameTooltip:AddLine(("Rank %d/%d"):format(t.rank, t.max), 1, 0.82, 0)
    if (planned[t] or 0) > 0 then GameTooltip:AddLine(("Planned: +%d (to %d/%d)"):format(planned[t], t.rank + planned[t], t.max), 0.3, 0.9, 1) end
    if win.next == t then GameTooltip:AddLine("Suggested next point", 1, 0.82, 0) end
    if win.planMode then
        GameTooltip:AddLine("Left-click: plan a point   Right-click: unplan", 0.6, 0.8, 1)
    elseif CanAdd(t, false) then
        GameTooltip:AddLine(db.talents.confirm and "Click twice to learn" or "Click to learn", 0.6, 1, 0.6)
    end
    GameTooltip:Show()
end

local function Cell(tab, idx)
    local key = tab .. ":" .. idx
    if cells[key] then return cells[key] end
    local b = CreateFrame("Button", nil, win.trees[tab])
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.edge = b:CreateTexture(nil, "BORDER") b.edge:SetPoint("TOPLEFT", -2, 2) b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK") b.icon:SetAllPoints() b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.glow = b:CreateTexture(nil, "BACKGROUND") b.glow:SetTexture(ns.SOFT) b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER") b.glow:SetSize(ICON * 2.2, ICON * 2.2)
    b.rank = b:CreateFontString(nil, "OVERLAY")
    b.rank:SetFont(font, 11, "OUTLINE")
    b.rank:SetPoint("BOTTOMRIGHT", 6, -6)
    b.plus = b:CreateFontString(nil, "OVERLAY")
    b.plus:SetFont(font, 12, "THICKOUTLINE")
    b.plus:SetPoint("TOPRIGHT", 6, 5)
    b.plus:SetTextColor(0.3, 0.9, 1)
    b.tag = b:CreateFontString(nil, "OVERLAY")
    b.tag:SetFont(font, 9, "OUTLINE")
    b.tag:SetPoint("BOTTOM", b, "TOP", 0, 3)
    b:SetScript("OnClick", OnClick)
    b:SetScript("OnEnter", Tip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[key] = b
    return b
end

-- prerequisite arrows (as simple lines)
local function Line(f, n)
    local l = f.lines[n]
    if not l then l = f:CreateTexture(nil, "BORDER", nil, -1) f.lines[n] = l end
    l:Show()
    return l
end

-- footer
win.mode = Btn(win, 130, "", function() win.planMode = not win.planMode armed = nil Paint() end)
win.mode:SetPoint("BOTTOMLEFT", 14, 40)
win.build = Btn(win, 190, "", function(_, mouse)
    local opts = { }
    for _, b in ipairs(BUILDS[CLASS] or {}) do opts[#opts + 1] = b.key end
    if db.talents.mine[CharKey()] then opts[#opts + 1] = "mine" end
    opts[#opts + 1] = "none"
    local cur = db.talents.build[CharKey()] or opts[1]
    local idx = 1
    for k, v in ipairs(opts) do if v == cur then idx = k end end
    idx = (idx - 1 + ((mouse == "RightButton") and -1 or 1)) % #opts + 1
    db.talents.build[CharKey()] = opts[idx]
    Paint()
end)
win.build:RegisterForClicks("LeftButtonUp", "RightButtonUp")
win.build:SetPoint("LEFT", win.mode, "RIGHT", 8, 0)
win.load = Btn(win, 130, "Load build as plan", function()
    local list = BuildList()
    if not list then return end
    wipe(Plan())
    Tally()
    for _, e in ipairs(list) do
        local t = byName[e[1]]
        while t and (t.rank + (planned[t] or 0)) < e[2] and CanAdd(t, true) do
            local p = Plan()
            p[#p + 1] = { tab = t.tab, i = t.i, r = t.rank + (planned[t] or 0) + 1 }
            Tally()
        end
    end
    win.planMode = true
    Paint()
end)
win.load:SetPoint("LEFT", win.build, "RIGHT", 8, 0)
win.save = Btn(win, 140, "Save plan as my build", function()
    -- your build = what you have now, then the plan on top, in order
    local list, seen = {}, {}
    for _, tr in ipairs(trees) do
        local ts = {}
        for _, t in pairs(tr.talents) do if t.rank > 0 then ts[#ts + 1] = t end end
        table.sort(ts, function(a, b) return a.tier < b.tier or (a.tier == b.tier and a.col < b.col) end)
        for _, t in ipairs(ts) do list[#list + 1] = { t.name, t.rank } seen[t] = t.rank end
    end
    for _, e in ipairs(Plan()) do
        local t = trees[e.tab] and trees[e.tab].talents[e.i]
        if t then list[#list + 1] = { t.name, e.r } end
    end
    db.talents.mine[CharKey()] = list
    db.talents.build[CharKey()] = "mine"
    ns.P("saved your plan as 'My build' - the suggested point follows it now.")
    Paint()
end)
win.save:SetPoint("LEFT", win.load, "RIGHT", 8, 0)

win.learn = Btn(win, 150, "", function()
    if InCombatLockdown() then ns.P("can't learn talents in combat.") return end
    win.learning = true
    win.waitT = 0
    local e = Plan()[1]
    local t = e and trees[e.tab] and trees[e.tab].talents[e.i]
    if t and Unspent() > 0 then Learn(t) else win.learning = false end
    Paint()
end)
win.learn:SetPoint("BOTTOMLEFT", 14, 12)
win.clear = Btn(win, 100, "Clear plan", function() wipe(Plan()) Paint() end)
win.clear:SetPoint("LEFT", win.learn, "RIGHT", 8, 0)
win.nextText = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
win.nextText:SetPoint("LEFT", win.clear, "RIGHT", 14, 0)
win.nextText:SetPoint("RIGHT", -14, 0)
win.nextText:SetJustifyH("RIGHT")

Paint = function()
    if not win:IsShown() then return end
    Read()
    Tally()
    local r, g, b = ns.BorderRGB()
    win.edge:SetColorTexture(r, g, b, 0.9)
    for _, bt in ipairs(win.btns) do bt.edge:SetColorTexture(r, g, b, 0.6) end
    local lvl = UnitLevel("player") or 0
    win.sub:SetText(("%s  -  level %d"):format(UnitClass("player") or "", lvl))
    local left = Unspent()
    win.points:SetText(win.planMode and ("|cff4fe8ffPlanned %d|r  -  %d left to plan"):format(plannedTotal, math.max(0, 51 - TotalSpent() - plannedTotal))
        or ((left > 0 and "|cff55ff55" or "|cff888888") .. ("Points to spend: %d|r"):format(left)))
    win.next = db.talents.suggest and Suggest() or nil
    local _, buildName = BuildList()
    win.mode.text:SetText(win.planMode and "|cff4fe8ffPlanner: ON|r" or "Planner: off")
    win.build.text:SetText("Build: " .. (buildName or "none"))
    win.learn.text:SetText(("Learn plan (%d)"):format(math.min(plannedTotal, left)))
    win.learn:SetEnabled(plannedTotal > 0 and left > 0)
    win.learn:SetAlpha((plannedTotal > 0 and left > 0) and 1 or 0.5)
    win.nextText:SetText(win.next and ("Next: |cffffd200%s|r (%d/%d)"):format(win.next.name, win.next.rank + 1, win.next.max)
        or (buildName and "|cff55ff55Build done for now|r" or "|cff888888Pick a build for suggestions|r"))
    if armed and GetTime() - (armedAt or 0) > 3 then armed = nil end
    for _, c in pairs(cells) do c:Hide() end
    for tab = 1, 3 do
        local f = win.trees[tab]
        local tr = trees[tab]
        for _, l in ipairs(f.lines) do l:Hide() end
        f:SetShown(tr ~= nil)
        if tr then
            f.name:SetText(tr.name or "")
            f.name:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
            f.spent:SetText(tr.spent .. ((plannedTree[tab] or 0) > 0 and (" |cff4fe8ff+" .. plannedTree[tab] .. "|r") or ""))
            if tr.bg and tr.bg ~= "" then
                local path = tostring(tr.bg)
                if not path:find("\\", 1, true) then path = "Interface\\TalentFrame\\" .. path .. "-TopLeft" end
                f.art:SetTexture(path)
            end
            f.box:SetColorTexture(0.05, 0.05, 0.08, 0.9)
            local nl = 0
            for i, t in pairs(tr.talents) do
                local c = Cell(tab, i)
                c.t = t
                local x, y = CellPos(t.tier, t.col)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
                c.icon:SetTexture(t.icon)
                local pl = planned[t] or 0
                local now = CanAdd(t, false)
                local open = CanAdd(t, win.planMode)
                local er, eg, eb, ea = 0.3, 0.3, 0.35, 1
                if t.rank >= t.max then er, eg, eb = 1, 0.82, 0
                elseif pl > 0 then er, eg, eb = 0.3, 0.9, 1
                elseif t.rank > 0 then er, eg, eb = 0.3, 1, 0.35
                elseif open then er, eg, eb = r, g, b end
                c.edge:SetColorTexture(er, eg, eb, ea)
                c.icon:SetDesaturated(t.rank == 0 and pl == 0 and not open)
                c.icon:SetVertexColor(1, 1, 1, (t.rank == 0 and pl == 0 and not open) and 0.55 or 1)
                c.rank:SetText(("%d/%d"):format(t.rank, t.max))
                c.rank:SetTextColor(t.rank >= t.max and 1 or 0.85, t.rank >= t.max and 0.82 or 0.85, t.rank >= t.max and 0 or 0.85)
                c.plus:SetText(pl > 0 and ("+" .. pl) or "")
                c.isNext = (win.next == t)
                c.tag:SetText(armed == Key(t) and "|cff55ff55CLICK AGAIN|r" or (c.isNext and "|cffffd200NEXT|r" or ""))
                c.glow:SetVertexColor(1, 0.82, 0.2)
                c.glow:SetAlpha(c.isNext and 0.6 or 0)
                c:Show()
                -- line from the prerequisite
                local pre = Pre(t)
                if pre then
                    local px, py = CellPos(pre.tier, pre.col)
                    local met = pre.rank >= pre.max or (pre.rank + (planned[pre] or 0)) >= pre.max
                    local lr, lg, lb = met and 1 or 0.4, met and 0.82 or 0.4, met and 0 or 0.45
                    if pre.col == t.col then
                        nl = nl + 1
                        local l = Line(f, nl)
                        l:ClearAllPoints()
                        l:SetPoint("TOP", f, "TOPLEFT", px + ICON / 2, py - ICON)
                        l:SetSize(3, (py - ICON) - y)
                        l:SetColorTexture(lr, lg, lb, 0.9)
                    else
                        nl = nl + 1
                        local h = Line(f, nl)
                        h:ClearAllPoints()
                        local x1, x2 = math.min(px, x) + ICON / 2, math.max(px, x) + ICON / 2
                        h:SetPoint("TOPLEFT", f, "TOPLEFT", x1, py - ICON / 2 + 1)
                        h:SetSize(x2 - x1, 3)
                        h:SetColorTexture(lr, lg, lb, 0.9)
                        if t.tier ~= pre.tier then
                            nl = nl + 1
                            local v = Line(f, nl)
                            v:ClearAllPoints()
                            v:SetPoint("TOP", f, "TOPLEFT", x + ICON / 2, py - ICON / 2)
                            v:SetSize(3, (py - ICON / 2) - y)
                            v:SetColorTexture(lr, lg, lb, 0.9)
                        end
                    end
                end
            end
        end
    end
end
ns.TalentsRefresh = function() Paint() end

-- pulse the suggested talent, and keep learning a plan one point at a time
local pt = 0
win:SetScript("OnUpdate", function(self, dt)
    pt = pt + dt
    local a = 0.35 + 0.35 * math.abs(math.sin(pt * 3))
    for _, c in pairs(cells) do if c.isNext and c:IsShown() then c.glow:SetAlpha(a) end end
    if self.learning then
        self.waitT = (self.waitT or 0) + dt
        if self.waitT > 3 then self.learning = false Paint() end
    end
    if armed and GetTime() - (armedAt or 0) > 3 then armed = nil Paint() end
end)

function ns.ToggleTalents(show)
    if not db or not db.talents.enabled then return end
    if show == nil then show = not win:IsShown() end
    if show then
        local p = db.talents.point
        if p then win:ClearAllPoints() win:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
        win:Show()
        Paint()
    else
        win:Hide()
    end
end

---------------------------------------------------------------------------
-- The talent key (N): it toggles our window directly, so Blizzard's never opens on the way.
-- (Before, N opened Blizzard's, which we closed and swapped for ours - so pressing N again just
-- opened Blizzard's again and the loop repeated instead of closing.) Same trick as the bag key.
---------------------------------------------------------------------------
local keyBtn = CreateFrame("Button", "UglyUITalentsToggle", UIParent)
keyBtn:SetScript("OnClick", function() ns.ToggleTalents() end)
local keysBound, lastKeys = false, nil
local function BindKeys()
    if InCombatLockdown() then keysBound = false return end
    local keys = {}
    if db and db.talents.enabled and db.talents.replace then
        for _, action in ipairs({ "TOGGLETALENTS", "TOGGLECLASSTALENTS" }) do
            for _, key in ipairs({ GetBindingKey(action) }) do keys[#keys + 1] = key end
        end
    end
    local sig = table.concat(keys, ",")
    if keysBound and sig == lastKeys then return end   -- nothing changed (setting them fires UPDATE_BINDINGS again)
    ClearOverrideBindings(keyBtn)
    for _, key in ipairs(keys) do SetOverrideBindingClick(keyBtn, false, key, "UglyUITalentsToggle", "LeftButton") end
    keysBound, lastKeys = true, sig
end

---------------------------------------------------------------------------
-- Blizzard's window: replace it, or at least put the glow on it
-- (Other ways of opening it - the micro menu button - still land here and just show ours.)
---------------------------------------------------------------------------
local hooked = false
local function BlizzFrame() return _G.PlayerTalentFrame or _G.TalentFrame end
-- Forever / Retail: talents are a page (TalentsFrame) of the player spells window (which may also hold the spellbook)
local function TraitPage() local f = _G.PlayerSpellsFrame return f and f.TalentsFrame, f end

local blizzGlow
local function GlowBlizzard()
    local bf = BlizzFrame()
    if not (bf and bf:IsShown() and db.talents.suggest) then if blizzGlow then blizzGlow:Hide() end return end
    Read()
    local t = Suggest()
    local tab = bf.selectedTab or (PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(bf)) or 1
    local btn = t and t.tab == tab and _G[bf:GetName() .. "Talent" .. t.i]
    if not btn then if blizzGlow then blizzGlow:Hide() end return end
    if not blizzGlow then
        blizzGlow = CreateFrame("Frame", nil, UIParent)
        blizzGlow.t = blizzGlow:CreateTexture(nil, "OVERLAY")
        blizzGlow.t:SetTexture(ns.SOFT) blizzGlow.t:SetBlendMode("ADD") blizzGlow.t:SetAllPoints()
        blizzGlow.t:SetVertexColor(1, 0.82, 0.2, 0.7)
        blizzGlow.tag = blizzGlow:CreateFontString(nil, "OVERLAY")
        blizzGlow.tag:SetFont(font, 10, "OUTLINE") blizzGlow.tag:SetPoint("BOTTOM", blizzGlow, "TOP", 0, -10)
        blizzGlow.tag:SetText("|cffffd200NEXT|r")
    end
    blizzGlow:SetParent(btn)
    blizzGlow:SetFrameLevel(btn:GetFrameLevel() + 3)
    blizzGlow:ClearAllPoints()
    blizzGlow:SetPoint("TOPLEFT", btn, "TOPLEFT", -14, 14)
    blizzGlow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 14, -14)
    blizzGlow:Show()
end

local traitHooked = false
local function HookTraitPage()
    local page, outer = TraitPage()
    if traitHooked or not page then return end
    traitHooked = true
    page:HookScript("OnShow", function()
        if not (db and db.talents.enabled and db.talents.replace) or InCombatLockdown() then return end
        -- only the talents page: the spellbook in the same window stays Blizzard's
        C_Timer.After(0, function()
            if page:IsVisible() then
                pcall(HideUIPanel, outer)
                ns.ToggleTalents(true)
            end
        end)
    end)
end

local function HookBlizzard()
    HookTraitPage()
    local bf = BlizzFrame()
    if hooked or not bf then return end
    hooked = true
    bf:HookScript("OnShow", function(self)
        if db and db.talents.enabled and db.talents.replace then
            HideUIPanel(self)
            ns.ToggleTalents(true)
        else
            C_Timer.After(0, GlowBlizzard)
        end
    end)
    for _, fn in ipairs({ "TalentFrame_Update", "PlayerTalentFrame_Update" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, function() C_Timer.After(0, GlowBlizzard) end) end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE",
                     "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
                     "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, e) end
local reminded = 0
ev:SetScript("OnEvent", function(_, e, arg1)
    if not db then return end
    if e == "ADDON_LOADED" then
        if arg1 == "Blizzard_TalentUI" or arg1 == "Blizzard_PlayerSpells" or arg1 == "Blizzard_ClassTalentUI" then HookBlizzard() end
        return
    end
    if e == "UPDATE_BINDINGS" then BindKeys() return end
    if e == "PLAYER_REGEN_ENABLED" then if not keysBound then BindKeys() end return end
    if e == "PLAYER_ENTERING_WORLD" then HookBlizzard() BindKeys() end
    if e == "CHARACTER_POINTS_CHANGED" or e == "PLAYER_TALENT_UPDATE" or e == "TRAIT_CONFIG_UPDATED" then
        ForgetRanks()
        if ns.GearRefresh then ns.GearRefresh() end   -- talent conversions change gear scores
    end
    if win:IsShown() then
        Paint()
        -- learning a plan: the next point once the last one landed
        if win.learning and (e == "CHARACTER_POINTS_CHANGED" or e == "PLAYER_TALENT_UPDATE" or e == "TRAIT_CONFIG_UPDATED") then
            local p = Plan()
            if #p > 0 and Unspent() > 0 then
                win.waitT = 0
                C_Timer.After(0.3, function()
                    Read()
                    local n = Plan()[1]
                    local t = n and trees[n.tab] and trees[n.tab].talents[n.i]
                    if t then Learn(t) end
                end)
            else
                win.learning = false
            end
        end
    end
    GlowBlizzard()
    -- a nudge when there's a point to spend
    if (e == "PLAYER_LEVEL_UP" or e == "PLAYER_ENTERING_WORLD") and db.talents.enabled and db.talents.remind then
        C_Timer.After(2, function()
            Read()
            local left = Unspent()
            if left > 0 and GetTime() - reminded > 60 then
                reminded = GetTime()
                local nextText = ns.TalentNextText()
                ns.P(("you have %d talent point%s to spend%s. Press N (or /ugly talents)."):format(left, left == 1 and "" or "s",
                    nextText and (" - suggested: |cffffd200" .. nextText .. "|r") or ""))
            end
        end)
    end
end)

function M.apply()
    db = ns.GetDB()
    local T = db.talents
    if type(T.plans) ~= "table" then T.plans = {} end
    if not T.enabled then win:Hide() end
    HookBlizzard()
    keysBound = false
    BindKeys()
    if win:IsShown() then Paint() end
end

function M.resetPositions()
    ns.GetDB().talents.point = nil
    win:ClearAllPoints()
    win:SetPoint("CENTER", 0, 40)
end
