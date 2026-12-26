-- UglyUI - Ugly goals (its own module: UglyUI_Goals)
-- One window, two tabs:
--   * Attunements: raid / dungeon attunements and keys, your class's important quests and class mounts.
--     Done, in progress or not started, and where it starts (the right quest giver for your race).
--   * Gold: what your next class training costs (read from your trainer's list of upcoming spells),
--     riding at 40 and 60, a bar for how close you are, and ideas for making the gold with your
--     class, professions and level (with auction house prices from the Treasurer when it has them).
--   * Bags: your bags and their sizes, and what to get next - bigger bags you can buy, make or find,
--     profession bags for what you gather, and a reagent bag if you craft.
-- /ugoals (or /uattune; /ugoals gold, /ugoals bags or /ubagup for those tabs) - also the Goals page in /ugly.

local ns = UglyUI
if not ns then return end
local db

local M = { key = "goals", defaults = { enabled = true } }
ns.RegisterModule(M)

local GOALS, GATHER, BAGS = ns.GOALS or {}, ns.GATHER or {}, ns.BAGS or {}
local _, CLASS = UnitClass("player")
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount

-- Riding prices from WoW Forever guides (the gold goes into the skill and the first mount comes with it).
-- Replaced by the real price as soon as you open a riding trainer. Honored with your faction: 10% off.
local RIDING = {
    { name = "Apprentice Riding", lvl = 40, cost = 100 * 10000, skill = 75 },
    { name = "Journeyman Riding", lvl = 60, cost = 1000 * 10000, skill = 150 },
}

---------------------------------------------------------------------------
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
-- Gold ideas: your class, your professions (with AH prices when the Treasurer has them), your level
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
        for _, idx in ipairs({ GetProfessions() }) do
            if idx then
                local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                if ok and name then out[name] = rank or 0 end
            end
        end
    elseif GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, header, _, rank = GetSkillLineInfo(i)
            if not header and name then out[name] = rank or 0 end
        end
    end
    return out
end

local function GoldIdeas()
    local ideas = {}
    local lvl = UnitLevel("player") or 1
    local profs = Professions()
    local anyPrice = false
    for prof, list in pairs(GATHER) do
        local skill = profs[prof]
        if skill then
            local best = {}
            for _, it in ipairs(list) do
                if it[3] <= skill + 25 then           -- what you can gather now (and the next tier)
                    local p, age
                    if ns.AHPrice then p, age = ns.AHPrice(it[1]) end
                    if p and age and age < 7 * 24 * 3600 then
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
                ideas[#ideas + 1] = ("|cff66ff66%s|r (%d): best sellers on the AH right now - %s each."):format(prof, skill, table.concat(parts, ", "))
            else
                -- no prices yet: say what your skill reaches
                local top
                for _, it in ipairs(list) do if it[3] <= skill then top = it[2] end end
                ideas[#ideas + 1] = ("|cff66ff66%s|r (%d): you can gather up to %s. Scan the AH with the Treasurer to see which pays best."):format(
                    prof, skill, top or "the starter tier")
            end
        end
    end
    if profs["Leatherworking"] then
        ideas[#ideas + 1] = "|cff66ff66Leatherworking|r: armor kits and crafted gear sell at the AH - the crafting helper's leftovers panel at a vendor shows what's worth more on the AH."
    end
    local gathering = profs.Herbalism or profs.Mining or profs.Skinning
    if not gathering then
        ideas[#ideas + 1] = "No gathering profession yet: gatherers make the steadiest gold while leveling (Skinning pairs well with Leatherworking, Mining with Blacksmithing or Engineering, Herbalism with Alchemy)."
    end
    if CLASS_TIPS[CLASS] then ideas[#ideas + 1] = "|cff66ccff" .. (UnitClass("player")) .. ":|r " .. CLASS_TIPS[CLASS] end
    if lvl < 40 then
        ideas[#ideas + 1] = "Sell green (uncommon) items on the AH instead of to vendors - the Treasurer shows which way pays more for everything in your bags."
    end
    ideas[#ideas + 1] = "Skip things you don't need yet: buy only the training ranks you'll actually use, and keep riding gold apart from everything else."
    if not anyPrice and ns.AHPrice then
        ideas[#ideas + 1] = "|cffaaaaaaTip: run a bargain scan with the Treasurer at the auction house and these ideas will show real prices.|r"
    end
    return ideas
end

---------------------------------------------------------------------------
-- Bags: sizes (read from tooltips, remembered) and what to get next
---------------------------------------------------------------------------
local CT = C_Container
local function NumSlots(bag) return ((CT and CT.GetContainerNumSlots) or GetContainerNumSlots)(bag) or 0 end
local function BagItemID(bag)
    if bag == 0 then return nil end
    local f = (CT and CT.ContainerIDToInventoryID) or ContainerIDToInventoryID
    local ok, inv = pcall(f, bag)
    return ok and inv and GetInventoryItemID("player", inv) or nil
end

local bagTip
local function SlotsOf(id)
    local cache = db and db.goalsBagSlots
    if cache and cache[id] then return cache[id] end
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do if type(l.leftText) == "string" then lines[#lines + 1] = l.leftText end end
        end
    else
        if not bagTip then
            bagTip = CreateFrame("GameTooltip", "UglyUIGoalsScanTip", nil, "GameTooltipTemplate")
            bagTip:SetOwner(UIParent, "ANCHOR_NONE")
        end
        bagTip:ClearLines()
        pcall(bagTip.SetItemByID, bagTip, id)
        for i = 1, bagTip:NumLines() do
            local fs = _G["UglyUIGoalsScanTipTextLeft" .. i]
            if fs and fs:GetText() then lines[#lines + 1] = fs:GetText() end
        end
    end
    for _, t in ipairs(lines) do
        local n = t:match("^(%d+) Slot")
        if n then
            if cache then cache[id] = tonumber(n) end
            return tonumber(n)
        end
    end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
end

local CRAFT_PROF = { Linen = "Tailoring", Woolen = "Tailoring", Silk = "Tailoring", Mageweave = "Tailoring", Runecloth = "Tailoring",
    Mooncloth = "Tailoring", Bottomless = "Tailoring", Felcloth = "Tailoring", Cenarion = "Tailoring", Enchant = "Tailoring",
    Soul = "Tailoring", Leather = "Leatherworking", Hide = "Leatherworking" }
local function CraftProf(name)
    for word, prof in pairs(CRAFT_PROF) do if name:find(word) then return prof end end
end

local function MyVendor(list)
    if not list then return nil end
    local f = (UnitFactionGroup("player") == "Horde") and "H" or "A"
    for _, v in ipairs(list) do
        local fac, who, zone = v:match("^(%a+)|([^|]*)|(.*)$")
        if fac and fac:find(f) then return who .. (zone ~= "" and (" (" .. zone .. ")") or "") end
    end
end

-- how to get a bag, how good a route it is (lower = easier), and a price if we know one
local function HowToGet(b, profs)
    local id, name = b[1], b[2]
    local parts, rank, price = {}, 9, nil
    if b.pat then
        local prof = CraftProf(name) or "a crafter"
        local where = MyVendor(b.pat.v) or (b.pat.d and ("drops in " .. b.pat.d)) or (b.pat.w and "world drop")
            or (b.pat.q and ("quest " .. b.pat.q)) or "trainer"
        if profs[prof] then
            parts[#parts + 1] = ("|cff66ff66you can make it|r (%s - pattern: %s)"):format(prof, where)
            rank = 1
        else
            parts[#parts + 1] = ("made by %s (pattern: %s)"):format(prof, where)
            rank = math.min(rank, 5)
        end
    end
    local v = MyVendor(b.v)
    if v then
        local cost = db and db.craft and db.craft.vendor and db.craft.vendor[id]
        parts[#parts + 1] = "vendor: " .. v .. (cost and (" - " .. Money(cost)) or "")
        rank, price = math.min(rank, 2), cost or price
    end
    if ns.AHPrice then
        local p, age = ns.AHPrice(id)
        if p and age and age < 7 * 24 * 3600 then
            parts[#parts + 1] = "auction house ~" .. Money(p)
            rank, price = math.min(rank, 3), price and math.min(price, p) or p
        end
    end
    if b.quest then parts[#parts + 1] = "quest: " .. b.quest rank = math.min(rank, 4) end
    if b.drops and b.drops > 0 then
        parts[#parts + 1] = b.drops > 12 and "random drop" or "rare drop"
        rank = math.min(rank, 6)
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "; "), rank, price
end

local KIND_FOR = { Herbalism = "herb", Mining = "mining", Skinning = "skinning", Enchanting = "enchant" }
local KIND_NAME = { herb = "herb bag", mining = "mining bag", skinning = "skinning bag", enchant = "enchanting bag",
                    soul = "soul bag", quiver = "quiver", ammo = "ammo pouch", reagent = "reagent bag" }

local function BagReport()
    local lines, ideas = {}, {}
    local profs = Professions()
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    local smallest, empty, have = nil, 0, {}
    local total, free = 0, 0
    lines[#lines + 1] = "|cffffd200Your bags|r"
    for bag = 0, last do
        local n = NumSlots(bag)
        local id = BagItemID(bag)
        local name = bag == 0 and "Backpack" or (id and GII and GII(id)) or nil
        local f = (CT and CT.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
        local fr, family = f(bag)
        if bag > 0 and n == 0 then
            if bag <= (NUM_BAG_SLOTS or 4) then empty = empty + 1 end
            lines[#lines + 1] = (bag > (NUM_BAG_SLOTS or 4)) and "|cffaaaaaaReagent bag slot: empty|r" or "|cffff6666Empty bag slot!|r"
        elseif n > 0 then
            total, free = total + n, free + (fr or 0)
            if id then have[id] = true end
            for _, b in ipairs(BAGS) do if b[1] == id then have[b[3]] = true end end
            local special = (family or 0) ~= 0 or bag > (NUM_BAG_SLOTS or 4)
            lines[#lines + 1] = ("%s: |cffffffff%d slots|r%s"):format(name or "Bag", n, special and " |cffaaaaaa(special bag)|r" or "")
            if bag > 0 and not special and (not smallest or n < smallest) then smallest = n end
        end
    end
    lines[#lines + 1] = ("Total: %d slots, %d free"):format(total, free)
    -- 1. empty slots first
    if empty > 0 then
        ideas[#ideas + 1] = ("|cffff6666You have %d empty bag slot%s|r - any bag at all is free space. The cheapest: a vendor bag from a general goods vendor."):format(empty, empty == 1 and "" or "s")
        smallest = 0
    end
    -- 2. bigger general bags
    local cands = {}
    for _, b in ipairs(BAGS) do
        if b[3] == "bag" and not have[b[1]] then
            local n = SlotsOf(b[1])
            if n and n > (smallest or 0) then
                local how, rank, price = HowToGet(b, profs)
                if how then cands[#cands + 1] = { b = b, n = n, how = how, rank = rank, price = price } end
            end
        end
    end
    table.sort(cands, function(a, c)
        if a.rank ~= c.rank then return a.rank < c.rank end
        return a.n > c.n
    end)
    for i = 1, math.min(5, #cands) do
        local c = cands[i]
        ideas[#ideas + 1] = ("|cffffffff%s|r (%d slots, +%d): %s"):format(c.b[2], c.n, c.n - (smallest or 0), c.how)
    end
    if #cands == 0 then
        ideas[#ideas + 1] = smallest and ("Nothing bigger than %d slots that UglyUI knows the size of yet - sizes are learned as items load, so check back in a moment."):format(smallest)
            or "Sizes are being read from the game - check back in a moment."
    end
    -- 3. profession bags for what you gather (and soul bags / quivers for those classes)
    local want = {}
    for prof, kind in pairs(KIND_FOR) do if profs[prof] and not have[kind] then want[#want + 1] = kind end end
    if CLASS == "WARLOCK" and not have.soul then want[#want + 1] = "soul" end
    if CLASS == "HUNTER" and not (have.quiver or have.ammo) then want[#want + 1] = "quiver" end
    local hasCraft = profs.Tailoring or profs.Leatherworking or profs.Blacksmithing or profs.Alchemy or profs.Engineering or profs.Enchanting
    if hasCraft and last > (NUM_BAG_SLOTS or 4) and NumSlots(last) == 0 then want[#want + 1] = "reagent" end
    for _, kind in ipairs(want) do
        local best
        for _, b in ipairs(BAGS) do
            if b[3] == kind then
                local how, rank = HowToGet(b, profs)
                local n = SlotsOf(b[1]) or 0
                if how and (not best or rank < best.rank or (rank == best.rank and n > best.n)) then
                    best = { b = b, how = how, rank = rank, n = n }
                end
            end
        end
        if best then
            ideas[#ideas + 1] = ("|cff66ccffA %s|r (holds only those, frees up your other bags): %s%s - %s"):format(
                KIND_NAME[kind] or kind, best.b[2], best.n > 0 and (" (" .. best.n .. " slots)") or "", best.how)
        end
    end
    if profs.Tailoring then
        ideas[#ideas + 1] = "You're a tailor: cloth bags are the cheapest big bags - make them yourself, and sell extras on the AH."
    end
    return table.concat(lines, "\n"), ideas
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
W.title:SetText("Ugly goals")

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

local tab = "attune"
local Refresh
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -6, -6)
local tabA = Btn(W, 120, 22, "Attunements", function() tab = "attune" Refresh() end)
tabA:SetPoint("TOPLEFT", 12, -36)
local tabG = Btn(W, 120, 22, "Gold", function() tab = "gold" Refresh() end)
tabG:SetPoint("LEFT", tabA, "RIGHT", 6, 0)
local tabB = Btn(W, 120, 22, "Bags", function() tab = "bags" Refresh() end)
tabB:SetPoint("LEFT", tabG, "RIGHT", 6, 0)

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
        local e = self.e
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

-- gold widgets
local G = CreateFrame("Frame", nil, W)
G:SetPoint("TOPLEFT", 12, -68)
G:SetPoint("BOTTOMRIGHT", -12, 12)
G.text = G:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
G.text:SetPoint("TOPLEFT")
G.text:SetPoint("RIGHT")
G.text:SetJustifyH("LEFT")
G.text:SetSpacing(3)
G.bar = CreateFrame("StatusBar", nil, G)
G.bar:SetHeight(14)
G.bar:SetPoint("LEFT")
G.bar:SetPoint("RIGHT")
G.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
G.bar.bg = G.bar:CreateTexture(nil, "BACKGROUND")
G.bar.bg:SetAllPoints()
G.bar.bg:SetColorTexture(0, 0, 0, 0.6)
G.bar.t = G.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
G.bar.t:SetPoint("CENTER")
G.ideas = G:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
G.ideas:SetPoint("LEFT")
G.ideas:SetPoint("RIGHT")
G.ideas:SetJustifyH("LEFT")
G.ideas:SetSpacing(4)

local function ShowAttune()
    G:Hide()
    local y, n, h = -70, 0, 0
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
                r.e, r.status = e, st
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

local function ShowGold()
    for _, r in ipairs(rows) do r:Hide() end
    for _, hd in ipairs(heads) do hd:Hide() end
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
    local hgt = 68 + (G.text:GetStringHeight() or 200) + 24 + (G.ideas:GetStringHeight() or 200) + 30
    W:SetHeight(math.max(300, hgt))
end

local function ShowBagTab()
    for _, r in ipairs(rows) do r:Hide() end
    for _, hd in ipairs(heads) do hd:Hide() end
    G:Show()
    G.bar:Hide()
    local text, ideas = BagReport()
    G.text:SetText(text)
    G.ideas:ClearAllPoints()
    G.ideas:SetPoint("TOPLEFT", G.text, "BOTTOMLEFT", 0, -14)
    G.ideas:SetPoint("RIGHT", G, "RIGHT", 0, 0)
    G.ideas:SetText("|cffffd200What to get next|r\n- " .. table.concat(ideas, "\n- "))
    W:SetHeight(math.max(300, 68 + (G.text:GetStringHeight() or 200) + 24 + (G.ideas:GetStringHeight() or 200) + 20))
end

function Refresh()
    if not W:IsShown() then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    tabA.bg:SetColorTexture(r * (tab == "attune" and 0.55 or 0.2), g * (tab == "attune" and 0.55 or 0.2), b * (tab == "attune" and 0.55 or 0.2), 1)
    tabG.bg:SetColorTexture(r * (tab == "gold" and 0.55 or 0.2), g * (tab == "gold" and 0.55 or 0.2), b * (tab == "gold" and 0.55 or 0.2), 1)
    tabB.bg:SetColorTexture(r * (tab == "bags" and 0.55 or 0.2), g * (tab == "bags" and 0.55 or 0.2), b * (tab == "bags" and 0.55 or 0.2), 1)
    if tab == "gold" then ShowGold() elseif tab == "bags" then ShowBagTab() else ShowAttune() end
end

function ns.ShowGoals(which)
    db = ns.GetDB()
    db.goalsBagSlots = type(db.goalsBagSlots) == "table" and db.goalsBagSlots or {}   -- [itemID] = slots
    if which then tab = which end
    if W:IsShown() and not which then W:Hide() return end
    W:Show()
    Refresh()
end

SLASH_UGLYUIGOALS1, SLASH_UGLYUIGOALS2 = "/ugoals", "/uattune"
SLASH_UGLYUIBAGUP1 = "/ubagup"
SlashCmdList.UGLYUIBAGUP = function() ns.ShowGoals("bags") end
SlashCmdList.UGLYUIGOALS = function(msg)
    msg = (msg or ""):lower()
    if msg:find("gold") then ns.ShowGoals("gold") elseif msg:find("bag") then ns.ShowGoals("bags") else ns.ShowGoals("attune") end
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
-- The trainer list hides spells you're too low for. Show them while the trainer is open (that's how we
-- read what's coming and what it costs), and put your filter back when you close it.
local restoreFilter = false
ev:SetScript("OnEvent", function(_, event)
    if event == "TRAINER_SHOW" then
        if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter and not GetTrainerServiceTypeFilter("unavailable") then
            restoreFilter = true
            pcall(SetTrainerServiceTypeFilter, "unavailable", 1)   -- fires TRAINER_UPDATE, which scans
        end
        if ns.Guard then ns.Guard("Goals", ScanTrainer) else ScanTrainer() end
    elseif event == "TRAINER_UPDATE" then
        if ns.Guard then ns.Guard("Goals", ScanTrainer) else ScanTrainer() end
    elseif event == "TRAINER_CLOSED" then
        if restoreFilter and SetTrainerServiceTypeFilter then pcall(SetTrainerServiceTypeFilter, "unavailable", 0) end
        restoreFilter = false
    end
    SoonRefresh()
end)
for _, e in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED",
                     "PLAYER_LEVEL_UP", "PLAYER_MONEY", "LEARNED_SPELL_IN_TAB", "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function M.init() db = ns.GetDB() end
function M.apply()
    db = ns.GetDB()
    if db.goals and db.goals.enabled == false then W:Hide() elseif W:IsShown() then Refresh() end
end
