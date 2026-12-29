-- UglyUI - Gear check: GS and UglyScore for you and anyone you look at
--   * GS: the classic gear score formula (item level, quality and slot), so the number matches what
--     other players see on their gear score.
--   * UglyScore: our own. Works out the player's spec (from their talents when the game tells us, else
--     from what their gear's stats are good for), then scores each piece by item level, quality and how
--     well its stats suit that spec. UglyScore / 10 is roughly the "on-spec item level" of their gear.
--   * The gear check: next to the inspect window (and /ucheck), the dungeons and raids around their
--     level, with the GS needed on the left and the UglyScore needed on the right, colored by whether
--     they make it (green = ready, yellow = close, red = undergeared).
--   * Player tooltips: "GS 312   UglyScore 145". Inspects by itself out of combat, never on top of
--     your own inspecting. Scores are remembered per character, like any gear score.
-- Lives in the Gear module and shares its settings (gear.scoreTip, gear.scoreInspect).

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "gear",              -- the Gear module's settings
    defaults = {
        scoreTip     = true,   -- GS / UglyScore on player tooltips
        scoreInspect = true,   -- the gear check next to the inspect window
        announce     = true,   -- "Announce" in your own gear check: your readiness for a dungeon, in chat
        announceSpec = true,   -- ...with your spec on the end
        ding         = true,   -- "Ding!" in guild chat when you level up
        dingTo       = "guild", -- "guild", "party" or "both"
        dingReady    = true,   -- ...with the dungeons you're ready for at the new level
        seen         = {},     -- [guid] = { n = name, c = CLASS, l = level, gs, ug, sp = spec, h = how, t = time }
    },
}
ns.RegisterModule(M)

local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local floor = math.floor

---------------------------------------------------------------------------
-- GS: the classic formula. Per item: ((item level - A) / B) x slot x 1.8618 x quality scale, with A and B
-- by quality (one table up to item level 120, another above). Shirts and tabards don't count; hunters'
-- melee weapons count less and their ranged weapon much more; two two-handers (Titan's Grip) count half.
---------------------------------------------------------------------------
local SLOT = {
    INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.0, INVTYPE_WEAPONMAINHAND = 1.0,
    INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164,
    INVTYPE_SHIELD = 1.0, INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
    INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1.0,
    INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625,
}
local GS_HIGH = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1 } }
local GS_LOW  = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2 }, [1] = { 0, 2.25 } }
local GS_SCALE = 1.8618

local function GSFormula(ilvl, rarity, slotMod)
    local qScale = 1
    if rarity == 5 or rarity == 6 then qScale, rarity = 1.3, 4
    elseif rarity == 0 or rarity == 1 then qScale, rarity = 0.005, 2 end
    if rarity == 7 then rarity, ilvl = 3, 187.05 end   -- heirlooms
    local t = (ilvl > 120 and GS_HIGH or GS_LOW)[rarity]
    if not t then return 0 end
    local s = floor(((ilvl - t[1]) / t[2]) * slotMod * GS_SCALE * qScale)
    return s > 0 and s or 0
end

-- returns the item's GS, or nil when the game hasn't loaded the item yet
local function GSItem(link)
    local name, _, rarity, ilvl, _, _, _, _, loc = GII(link)
    if not name then return nil end
    if not (rarity and ilvl and SLOT[loc]) then return 0 end
    return GSFormula(ilvl, rarity, SLOT[loc])
end

local function GSUnit(links, class)
    local total, pending = 0, false
    local titan = 1
    if links[16] and links[17] and select(9, GII(links[16])) == "INVTYPE_2HWEAPON"
        and select(9, GII(links[17])) == "INVTYPE_2HWEAPON" then titan = 0.5 end
    for s = 1, 18 do
        local link = links[s]
        if s ~= 4 and link then
            local v = GSItem(link)
            if v == nil then pending, v = true, 0 end
            if s == 16 or s == 17 then
                v = v * titan
                if class == "HUNTER" then v = v * 0.3164 end
            elseif s == 18 and class == "HUNTER" then
                v = v * 5.3224
            end
            total = total + v
        end
    end
    return floor(total), pending
end

---------------------------------------------------------------------------
-- UglyScore. Each stat has a rough "budget cost" (what the game charges for it on an item); a spec's
-- weights say how much it wants each stat per point of budget. An item's fit (0 to 1) is the share of its
-- stat budget that went into stats this spec wants. Per item:
--   slot x item level x quality x (0.5 + 0.5 x fit)
-- Items with no stats (whites, plain armor) count as fit 0.2. Totalled over a full set and x10, so
-- a full set of on-spec item level 20 greens comes out around 160-180.
---------------------------------------------------------------------------
local COST = { STR = 1, AGI = 1, STA = 1, INT = 1, SPI = 1, AP = 0.5, SP = 0.86, HEAL = 0.45, CRIT = 14, HIT = 14, MP5 = 2.5 }
local QMULT = { [0] = 0.5, [1] = 0.7, [2] = 0.9, [3] = 1.0, [4] = 1.15, [5] = 1.3, [6] = 1.3, [7] = 1.0 }
local FULL = 12.2539          -- every slot filled (normal)
local FULL_HUNTER = 11.9375   -- hunters: ranged weapon counts as a full slot, melee weapons half
local NO_STATS_FIT = 0.2

-- how much a spec wants each stat per point of budget, 1 = its best stat
local function Wants(w)
    local best = 0
    for k, c in pairs(COST) do
        local r = (w[k] or 0) / c
        if r > best then best = r end
    end
    local u = {}
    for k, c in pairs(COST) do u[k] = best > 0 and ((w[k] or 0) / c) / best or 1 end
    return u
end

-- an item's stat budget, as { [stat] = budget points }
local budgetCache = {}
local function Budget(link)
    local b = budgetCache[link]
    if b then return b end
    b = {}
    local st = ns.GearItemStats and ns.GearItemStats(link) or {}
    for k, v in pairs(st) do
        if COST[k] and tonumber(v) and v > 0 then b[k] = v * COST[k] end
    end
    if GII(link) then budgetCache[link] = b end
    return b
end

-- fit 0..1 and the useful budget points for this spec (nil fit = no stats at all)
local function Fit(link, u)
    local total, useful = 0, 0
    for k, pts in pairs(Budget(link)) do
        total = total + pts
        useful = useful + pts * (u[k] or 0)
    end
    if total <= 0 then return nil, 0 end
    return useful / total, useful
end

local function UglyUnit(links, class, u)
    local sum = 0
    local hunter = class == "HUNTER"
    for s = 1, 18 do
        local link = links[s]
        if s ~= 4 and link then
            local name, _, q, ilvl, _, _, _, _, loc = GII(link)
            if name and ilvl and SLOT[loc] then
                local w = SLOT[loc]
                if hunter then
                    if s == 18 then w = 1 elseif s == 16 or s == 17 then w = w * 0.5 end
                end
                local fit = Fit(link, u)
                sum = sum + w * ilvl * (QMULT[q] or 0.9) * (0.5 + 0.5 * (fit or NO_STATS_FIT))
            end
        end
    end
    return floor(10 * sum / (hunter and FULL_HUNTER or FULL) + 0.5)
end

-- the spec from talents, when the game tells us (inspected players only)
local function TalentSpec(unit, presets)
    if not (presets and GetInspectSpecialization and GetSpecializationInfoByID) then return end
    local ok, id = pcall(GetInspectSpecialization, unit)
    if not (ok and type(id) == "number" and id > 0) then return end
    local ok2, _, name = pcall(GetSpecializationInfoByID, id)
    if not (ok2 and type(name) == "string") then return end
    for _, p in ipairs(presets) do if p[1] == name then return name end end
end

-- the spec whose wants make the most of this gear's stats
local function GuessSpec(links, presets)
    local best, bestV
    for _, p in ipairs(presets or {}) do
        local u, v = Wants(p[2]), 0
        for s = 1, 18 do
            if s ~= 4 and links[s] then v = v + select(2, Fit(links[s], u)) end
        end
        if not bestV or v > bestV then best, bestV = p[1], v end
    end
    if bestV and bestV > 0 then return best end
end

local function ReadUnit(unit)
    local links = {}
    for s = 1, 18 do
        local ok, l = pcall(GetInventoryItemLink, unit, s)
        if ok and type(l) == "string" then links[s] = l end
    end
    return links
end

local function SafeLevel(unit)
    local l = UnitLevel(unit)
    if type(l) ~= "number" or l < 1 then return 60 end   -- -1 = far above you
    return l
end

-- everything we show about a unit; .pending = some items weren't loaded yet
local function Evaluate(unit)
    local links = ReadUnit(unit)
    local name = UnitName(unit)
    local _, class = UnitClass(unit)
    local presets = ns.GearPresetsFor and ns.GearPresetsFor(class)
    local gs, pending = GSUnit(links, class)
    for s = 1, 18 do if links[s] and not GII(links[s]) then pending = true end end
    local spec, how
    if UnitIsUnit(unit, "player") then
        -- you: the spec of the gear set you have on (a set named after a spec), else what your gear suits
        spec = ns.WornSpecSet and ns.WornSpecSet(presets)
        how = spec and "set" or nil
        if not spec then spec, how = GuessSpec(links, presets), "guess" end
        if not spec and ns.GearSpec and ns.GearSpec() ~= "" then spec, how = ns.GearSpec(), "yours" end
    else
        spec = TalentSpec(unit, presets)
        how = spec and "talents" or nil
        if not spec then spec, how = GuessSpec(links, presets), "guess" end
    end
    local w
    for _, p in ipairs(presets or {}) do if p[1] == spec then w = p[2] end end
    local u = Wants(w or { STR = 1, AGI = 1, INT = 1, STA = 0.5, SPI = 0.5 })
    return {
        n = name, c = class, l = SafeLevel(unit), gs = gs, ug = UglyUnit(links, class, u),
        sp = spec, h = how, t = time and time() or 0, pending = pending,
    }
end

---------------------------------------------------------------------------
-- Dungeons and raids, with what we expect you to have when you walk in.
-- Dungeon: a full set of greens at the item level of its starting level (no rings / necklace / trinkets
-- before 20, no trinkets before 40). Raids: blues at the item level below (our own guess, not Blizzard's).
-- Ready = at least that (green), close = 85% of it (yellow), under that = red.
---------------------------------------------------------------------------
-- Starting levels are WoW Forever's (Dec 2026: the game's group finder, Blizzard's list of the new
-- dungeons, and guides that copy the in-game numbers). On top of that, SyncLevels() below reads the
-- group finder's own levels at run time whenever the game offers them, so a Blizzard change fixes itself.
local INSTANCES = {
    { "Ragefire Chasm", 13, 18 }, { "Hall of Thanes", 13, 18 }, { "Ruins of Lordaeron", 15, 20 },
    { "The Deadmines", 16, 24 }, { "Wailing Caverns", 17, 25 }, { "Shadowfang Keep", 18, 28 },
    { "Blackfathom Deeps", 22, 30 }, { "The Stockade", 24, 30 }, { "Razorfen Kraul", 24, 32 },
    { "Excavation Site", 24, 29 }, { "Gnomeregan", 25, 34 }, { "SM: Graveyard", 26, 36 },
    { "City of Dalaran", 28, 33 }, { "SM: Library", 29, 39 }, { "SM: Armory", 32, 42 },
    { "Razorfen Downs", 34, 44 }, { "SM: Cathedral", 35, 45 }, { "Uldaman", 35, 45 },
    { "The Drowned City", 35, 40 }, { "Krol'dok Stronghold", 40, 45 }, { "Zul'Farrak", 42, 50 },
    { "Maraudon", 42, 52 }, { "Sunken Temple", 45, 55 }, { "Blackrock Depths", 48, 58 },
    { "Alcaz Prison", 48, 53 }, { "Lower Blackrock Spire", 53, 60 }, { "Dire Maul", 54, 60 },
    { "Upper Blackrock Spire", 55, 60 }, { "Stratholme", 55, 60 }, { "Blackmaw Hold", 55, 60 },
    { "Scholomance", 57, 60 }, { "Shaper's Terrace", 58, 60 },
    -- raids: name, level, level, item level, "raid size"
    { "Barrow Deeps", 60, 60, 58, "10" }, { "Hyjal Summit", 60, 60, 61, "20" }, { "Onyxia's Lair", 60, 60, 63, "40" },
}
ns.GEAR_CHECK_INSTANCES = INSTANCES

-- the group finder's own levels, when the game has them: match activity names to ours
local function Norm(n)
    n = (n or ""):lower():gsub("^sm:", "scarlet monastery "):gsub("^the ", ""):gsub("stormwind ", "")
    return (n:gsub("[^%a]", ""))
end
local synced = {}
local function SyncLevels()
    local L = C_LFGList
    if not (L and L.GetAvailableCategories and L.GetAvailableActivities and L.GetActivityInfoTable) then return 0 end
    local byName = {}
    for _, d in ipairs(INSTANCES) do if not d[4] then byName[Norm(d[1])] = d end end
    local n = 0
    local okC, cats = pcall(L.GetAvailableCategories)
    for _, cat in ipairs(okC and cats or {}) do
        local okA, acts = pcall(L.GetAvailableActivities, cat)
        for _, id in ipairs(okA and acts or {}) do
            local okI, t = pcall(L.GetActivityInfoTable, id)
            if okI and type(t) == "table" then
                local key = Norm(t.fullName or t.shortName)
                local d = byName[key]
                if not d then   -- "Scarlet Monastery - Graveyard" and the like: unique containment only
                    local hit
                    for k, x in pairs(byName) do
                        if #key >= 6 and (k:find(key, 1, true) or key:find(k, 1, true)) then
                            if hit then hit = false break end
                            hit = x
                        end
                    end
                    d = hit or nil
                end
                local function Pos(...) for i = 1, select("#", ...) do local v = tonumber((select(i, ...))) if v and v > 0 then return v end end end
                local lo = Pos(t.minLevelSuggestion, t.minLevel)
                local hi = Pos(t.maxLevelSuggestion, t.maxLevel)
                if d and lo and lo >= 1 and lo <= 60 then
                    d[2] = lo
                    if hi and hi >= lo and hi <= 60 then d[3] = hi end
                    d.gsNeed, d.ugNeed = nil, nil
                    synced[d[1]] = true
                    n = n + 1
                end
            end
        end
    end
    return n
end
ns.GearSyncLevels = SyncLevels

local function RefSlots(level)
    if level < 20 then return FULL - 0.5625 - 1.125 - 1.125 end
    if level < 40 then return FULL - 1.125 end
    return FULL
end

-- what an instance asks for: GS, UglyScore
local function Needs(d)
    if d.gsNeed then return d.gsNeed, d.ugNeed end
    local raid = d[4] ~= nil
    local ilvl = d[4] or d[2]
    local rarity = raid and 3 or 2
    local slots = RefSlots(d[2])
    d.gsNeed = GSFormula(ilvl, rarity, slots)
    d.ugNeed = floor(10 * ilvl * QMULT[rarity] * 0.9 * slots / FULL + 0.5)   -- 0.9 = gear that fits the spec well
    return d.gsNeed, d.ugNeed
end

-- instances around a level: started at most 3 levels above it, not outgrown by more than 3
local function Around(level)
    local out = {}
    for _, d in ipairs(INSTANCES) do
        if d[2] <= level + 3 and d[3] >= level - 3 then out[#out + 1] = d end
    end
    return out
end

local function Mark(have, need)
    if not have or not need or need <= 0 then return "|cffffffff" end
    local r = have / need
    if r >= 1 then return "|cff33ff33" elseif r >= 0.85 then return "|cffffd200" end
    return "|cffff4444"
end

---------------------------------------------------------------------------
-- Remembering scores, and inspecting players for them
---------------------------------------------------------------------------
local function Remember(guid, res)
    if type(guid) ~= "string" or not db then return end
    db.gear.seen[guid] = { n = res.n, c = res.c, l = res.l, gs = res.gs, ug = res.ug, sp = res.sp, h = res.h, t = res.t }
end

local function Seen(guid) return db and type(guid) == "string" and db.gear.seen[guid] or nil end

local function Prune()
    local seen, now, list = db.gear.seen, time and time() or 0, {}
    for g, r in pairs(seen) do
        if type(r) ~= "table" or (now - (r.t or 0)) > 14 * 86400 then seen[g] = nil else list[#list + 1] = g end
    end
    if #list > 400 then
        table.sort(list, function(a, b) return (seen[a].t or 0) < (seen[b].t or 0) end)
        for i = 1, #list - 400 do seen[list[i]] = nil end
    end
end

local Fill, F   -- the gear check panel, below
local pendingGUID, pendingUnit, lastNotify = nil, nil, 0

local function InspectShown() return InspectFrame and InspectFrame:IsShown() end

local function InRange(unit)
    if not CheckInteractDistance then return true end
    local ok, near = pcall(CheckInteractDistance, unit, 1)
    return not ok or near
end

-- ask the game for someone's gear (answers with INSPECT_READY)
local function TryInspect(unit, now)
    if InCombatLockdown() or InspectShown() then return false end
    if not (UnitExists(unit) and UnitIsPlayer(unit)) or UnitIsUnit(unit, "player") then return false end
    if CanInspect and not CanInspect(unit) then return false end
    if not InRange(unit) then return false end
    if not now and GetTime() - lastNotify < 1.5 then return false end
    lastNotify = GetTime()
    pendingGUID, pendingUnit = ns.Known(UnitGUID(unit)), unit
    NotifyInspect(unit)
    return true
end

local function Refreshed(guid, res)
    if F and F:IsShown() and F.guid == guid then Fill(res) end
    if GameTooltip:IsShown() then
        local ok, _, u = pcall(GameTooltip.GetUnit, GameTooltip)
        u = ok and ns.Known(u) or nil
        if u and ns.Known(UnitGUID(u)) == guid and not GameTooltip.uglyScoreAdded then pcall(GameTooltip.SetUnit, GameTooltip, u) end
    end
end

-- score a unit, waiting a moment for items the game hasn't loaded yet
local function Measure(unit, guid, tries)
    if not (UnitExists(unit) and guid and ns.Known(UnitGUID(unit)) == guid) then return end
    local res = Evaluate(unit)
    if res.pending and tries < 4 then
        C_Timer.After(0.5, function() ns.Guard("Gear check", Measure, unit, guid, tries + 1) end)
        return
    end
    Remember(guid, res)
    Refreshed(guid, res)
end

local function OnInspectReady(guid)
    guid = ns.Known(guid)
    if not (db and db.gear.enabled) or type(guid) ~= "string" then return end
    local unit
    for _, u in ipairs({ InspectShown() and InspectFrame.unit or false, "target", "mouseover", "focus", pendingUnit or false }) do
        if u and UnitExists(u) and ns.Known(UnitGUID(u)) == guid then unit = u break end
    end
    if guid == pendingGUID then pendingGUID = nil end
    if not unit then return end
    C_Timer.After(0.2, function() ns.Guard("Gear check", Measure, unit, guid, 0) end)
end

---------------------------------------------------------------------------
-- Player tooltips
---------------------------------------------------------------------------
local selfRes, selfAt = nil, 0
local function SelfScores()
    if not selfRes or GetTime() - selfAt > 3 then selfRes, selfAt = Evaluate("player"), GetTime() end
    return selfRes
end

local function AddUnitLine(tip)
    if not (db and db.gear.enabled and db.gear.scoreTip) or tip ~= GameTooltip then return end
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if not (ok and unit) then return end
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    if not (okP and isPlayer == true) then return end
    local guid = ns.Known(UnitGUID(unit))
    if type(guid) ~= "string" then return end
    local s
    if UnitIsUnit(unit, "player") then
        if not InCombatLockdown() then s = SelfScores() end
    else
        s = Seen(guid)
        if not s or ((time and time() or 0) - (s.t or 0)) > 300 then TryInspect(unit) end
    end
    if not s then return end
    tip:AddDoubleLine(("|cff33ccffUglyUI|r  GS |cffffffff%d|r"):format(s.gs or 0),
        ("UglyScore |cffffffff%d|r%s"):format(s.ug or 0, s.sp and (" |cff888888(" .. s.sp .. ")|r") or ""), 1, 0.82, 0, 1, 0.82, 0)
    if UnitIsUnit(unit, "player") and s.h ~= "set" then
        tip:AddLine("Spec guessed - save a gear set per spec for an exact score", 0.55, 0.55, 0.55, true)
    end
    tip.uglyScoreAdded = true
    tip:Show()
end

local tipHooked
local function HookTooltips()
    if tipHooked then return end
    tipHooked = true
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", function(self) self.uglyScoreAdded = nil end)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip) ns.Guard("Gear check", AddUnitLine, tip) end)
    else
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(self) ns.Guard("Gear check", AddUnitLine, self) end)
    end
end

---------------------------------------------------------------------------
-- The gear check panel: next to the inspect window, or on its own with /ucheck
---------------------------------------------------------------------------
local skinFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local rows = {}
local ROW_H = 16

local function Text(parent, size, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(skinFont, size, "OUTLINE")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

---------------------------------------------------------------------------
-- Ready announce: "[UglyUI] The Stockade (22-30): lvl 21 (1 under), GS 214/180 ready, ..." to party,
-- raid, guild or say. Click a dungeon row in your own gear check, or the Announce button.
-- Messages go out straight from a click or a typed command (the game needs that for say).
---------------------------------------------------------------------------
local ANN_ALIASES = {
    stocks = "The Stockade", stockade = "The Stockade", stockades = "The Stockade", sfk = "Shadowfang Keep",
    bfd = "Blackfathom Deeps", wc = "Wailing Caverns", rfc = "Ragefire Chasm", vc = "The Deadmines",
    dm = "The Deadmines", deadmines = "The Deadmines", gnomer = "Gnomeregan", gnome = "Gnomeregan",
    rfk = "Razorfen Kraul", rfd = "Razorfen Downs", ulda = "Uldaman", uld = "Uldaman", zf = "Zul'Farrak",
    mara = "Maraudon", st = "Sunken Temple", brd = "Blackrock Depths", lbrs = "Lower Blackrock Spire",
    ubrs = "Upper Blackrock Spire", scholo = "Scholomance", strat = "Stratholme", gy = "SM: Graveyard",
    lib = "SM: Library", arm = "SM: Armory", armory = "SM: Armory", cath = "SM: Cathedral", ony = "Onyxia's Lair",
}

local function FindInstance(q)
    q = (q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then return end
    local alias = ANN_ALIASES[q]
    for _, d in ipairs(INSTANCES) do
        if (alias and d[1] == alias) or d[1]:lower() == q then return d end
    end
    for _, d in ipairs(INSTANCES) do if d[1]:lower():find(q, 1, true) then return d end end
end

local function ReadyLine(d, res)
    local gsN, ugN = Needs(d)
    local l = res.l or UnitLevel("player") or 1
    local lo, hi = d[2], d[3]
    local lvlState, lvlText
    if l < lo - 2 then lvlState, lvlText = 0, (lo - l) .. " levels under"
    elseif l < lo then lvlState, lvlText = 1, (lo - l) .. " under"
    elseif l > hi then lvlState, lvlText = 2, "over level"
    else lvlState, lvlText = 2, "in range" end
    local function G(have, need)
        have = have or 0
        if not need or need <= 0 or have >= need then return 2, "ready" end
        local r = have / need
        return (r >= 0.85) and 1 or 0, floor(r * 100) .. "%"
    end
    local gsState, gsText = G(res.gs, gsN)
    -- the verdict goes by level and GS (the number other players know); UglyScore is shown for info
    local worst = math.min(lvlState, gsState)
    local verdict = worst == 2 and "READY" or (worst == 1 and "ALMOST READY" or "NOT READY")
    local range = d[4] and ("level " .. lo .. " raid") or (lo .. "-" .. hi)
    local spec = (db.gear.announceSpec and res.sp) and (" (" .. res.sp .. ")") or ""
    return ("[UglyUI] %s (%s): lvl %d (%s), GS %d/%d %s, UglyScore %d - %s%s"):format(
        d[1], range, l, lvlText, res.gs or 0, gsN, gsText, res.ug or 0, verdict, spec), worst
end

local ANN_CHANNELS = {
    { "PARTY", "Party", function() return IsInGroup() end },
    { "RAID", "Raid", function() return IsInRaid() end },
    { "INSTANCE_CHAT", "Instance", function() return LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end },
    { "GUILD", "Guild", function() return IsInGuild() end },
    { "SAY", "Say", function() return true end },
}

local function Announce(d, chatType)
    if not d then return end
    local res = SelfScores()
    local msg = ReadyLine(d, res)
    SendChatMessage(msg, chatType)
end

local AP
local function AnnPanel()
    if AP then return AP end
    AP = CreateFrame("Frame", "UglyUIReadyAnnounce", UIParent)
    AP:SetSize(300, 150)
    AP:SetFrameStrata("DIALOG")
    AP:SetClampedToScreen(true)
    AP:EnableMouse(true)
    AP:SetMovable(true)
    AP:RegisterForDrag("LeftButton")
    AP:SetScript("OnDragStart", AP.StartMoving)
    AP:SetScript("OnDragStop", AP.StopMovingOrSizing)
    AP:Hide()
    tinsert(UISpecialFrames, "UglyUIReadyAnnounce")
    AP.edge = AP:CreateTexture(nil, "BACKGROUND", nil, -2) AP.edge:SetAllPoints()
    AP.bg = AP:CreateTexture(nil, "BACKGROUND", nil, -1)
    AP.bg:SetPoint("TOPLEFT", 2, -2) AP.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    AP.bg:SetColorTexture(0.025, 0.025, 0.04, 0.97)
    AP.title = Text(AP, 12)
    AP.title:SetPoint("TOPLEFT", 10, -8)
    AP.title:SetText("ANNOUNCE MY READINESS")
    AP.close = CreateFrame("Button", nil, AP, "UIPanelCloseButton")
    AP.close:SetPoint("TOPRIGHT", 2, 2)
    -- < The Stockade >
    AP.prev = CreateFrame("Button", nil, AP, "UIPanelButtonTemplate")
    AP.prev:SetSize(24, 20) AP.prev:SetPoint("TOPLEFT", 10, -28) AP.prev:SetText("<")
    AP.next = CreateFrame("Button", nil, AP, "UIPanelButtonTemplate")
    AP.next:SetSize(24, 20) AP.next:SetPoint("TOPRIGHT", -10, -28) AP.next:SetText(">")
    AP.name = AP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    AP.name:SetPoint("LEFT", AP.prev, "RIGHT", 4, 0) AP.name:SetPoint("RIGHT", AP.next, "LEFT", -4, 0)
    AP.preview = AP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    AP.preview:SetPoint("TOPLEFT", 10, -56) AP.preview:SetPoint("RIGHT", -10, 0)
    AP.preview:SetJustifyH("LEFT") AP.preview:SetJustifyV("TOP") AP.preview:SetWordWrap(true)
    local function Step(dir)
        local i = AP.i + dir
        if i < 1 then i = #INSTANCES elseif i > #INSTANCES then i = 1 end
        AP.i = i
        AP:Refresh()
    end
    AP.prev:SetScript("OnClick", function() Step(-1) end)
    AP.next:SetScript("OnClick", function() Step(1) end)
    AP.btns = {}
    local w = (300 - 20 - 4 * 4) / #ANN_CHANNELS
    for k, c in ipairs(ANN_CHANNELS) do
        local b = CreateFrame("Button", nil, AP, "UIPanelButtonTemplate")
        b:SetSize(w, 22)
        b:SetPoint("BOTTOMLEFT", 10 + (k - 1) * (w + 4), 10)
        b:SetText(c[2])
        b.c = c
        b:SetScript("OnClick", function(self)
            Announce(INSTANCES[AP.i], self.c[1])
        end)
        AP.btns[k] = b
    end
    function AP:Refresh()
        local r, g, b = ns.BorderRGB()
        self.edge:SetColorTexture(r, g, b, 0.95)
        self.title:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
        local d = INSTANCES[self.i]
        local msg, worst = ReadyLine(d, SelfScores())
        local col = worst == 2 and "|cff33ff33" or (worst == 1 and "|cffffd200" or "|cffff4444")
        self.name:SetText(col .. d[1] .. "|r")
        self.preview:SetText(msg)
        for _, bt in ipairs(self.btns) do bt:SetEnabled(bt.c[3]() and true or false) end
        self:SetHeight(56 + self.preview:GetStringHeight() + 44)
    end
    return AP
end

---------------------------------------------------------------------------
-- Ding! "[UglyUI] Ding! Level 22! GS 214, UglyScore 145. Ready for: Shadowfang Keep; almost: Blackfathom Deeps"
-- Only the highest dungeon you're ready for and the next one up you're almost ready for.
---------------------------------------------------------------------------
local function DingLine(level)
    local res = Evaluate("player")
    res.l = level
    local msg = ("[UglyUI] Ding! Level %d! GS %d, UglyScore %d"):format(level, res.gs or 0, res.ug or 0)
    if db.gear.dingReady then
        local best, nextUp
        local almost = {}
        for _, d in ipairs(Around(level)) do
            local _, worst = ReadyLine(d, res)
            if d[3] >= level then   -- outleveled ones aren't worth announcing
                if worst == 2 then
                    if not best or d[2] > best[2] or (d[2] == best[2] and d[3] >= best[3]) then best = d end
                elseif worst == 1 then
                    almost[#almost + 1] = d
                end
            end
        end
        -- the next one up: the lowest "almost" that starts at or above your best "ready"
        for _, d in ipairs(almost) do
            if (not best or d[2] >= best[2]) and (not nextUp or d[2] < nextUp[2]) then nextUp = d end
        end
        local function Short(d) return (d[1]:gsub("^The ", "")) end
        if best then msg = msg .. ". Ready for: " .. Short(best) end
        if nextUp then msg = msg .. (best and "; almost: " or ". Almost ready for: ") .. Short(nextUp) end
    end
    if #msg > 250 then msg = msg:sub(1, 247) .. "..." end
    return msg
end

local function Ding(level)
    if not (db and db.gear.enabled and db.gear.ding) then return end
    local msg = DingLine(level)
    local to, sent = db.gear.dingTo or "guild", false
    if (to == "guild" or to == "both") and IsInGuild() then SendChatMessage(msg, "GUILD") sent = true end
    if (to == "party" or to == "both") and IsInGroup() then
        SendChatMessage(msg, (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT"
            or (IsInRaid() and "RAID" or "PARTY"))
        sent = true
    end
    if not sent then ns.P((msg:gsub("^%[UglyUI%] ", ""))) end   -- nobody to tell: just for you
end
ns.GearDingLine = DingLine

-- open the announce box on an instance (or the first one around your level)
local function OpenAnnounce(d, anchor)
    if not (db and db.gear.announce) then return end
    AnnPanel()
    local idx
    if d then for i, x in ipairs(INSTANCES) do if x == d then idx = i end end end
    if not idx then
        local first = Around(UnitLevel("player") or 1)[1]
        for i, x in ipairs(INSTANCES) do if x == first then idx = i end end
    end
    AP.i = idx or 1
    AP:ClearAllPoints()
    if anchor then AP:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0) else AP:SetPoint("CENTER", 0, 100) end
    AP:Refresh()
    AP:Show()
end
ns.GearAnnounce = OpenAnnounce

local function Panel()
    if F then return F end
    F = CreateFrame("Frame", "UglyUIGearCheck", UIParent)
    F.uglyOwn = true
    F:SetSize(270, 200)
    F:SetFrameStrata("HIGH")
    F:SetClampedToScreen(true)
    F:EnableMouse(true)
    F:SetMovable(true)
    F:RegisterForDrag("LeftButton")
    F:SetScript("OnDragStart", function(self) if not self.docked then self:StartMoving() end end)
    F:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    F:Hide()
    tinsert(UISpecialFrames, "UglyUIGearCheck")
    F.edge = F:CreateTexture(nil, "BACKGROUND", nil, -2) F.edge:SetAllPoints()
    F.bg = F:CreateTexture(nil, "BACKGROUND", nil, -1)
    F.bg:SetPoint("TOPLEFT", 2, -2) F.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    F.bg:SetColorTexture(0.025, 0.025, 0.04, 0.97)
    F.head = F:CreateTexture(nil, "BORDER")
    F.head:SetPoint("TOPLEFT", 2, -2) F.head:SetPoint("TOPRIGHT", -2, -2) F.head:SetHeight(24)
    F.headLine = F:CreateTexture(nil, "ARTWORK")
    F.headLine:SetPoint("TOPLEFT", F.head, "BOTTOMLEFT") F.headLine:SetPoint("TOPRIGHT", F.head, "BOTTOMRIGHT")
    F.headLine:SetHeight(1)
    F.title = Text(F, 12)
    F.title:SetPoint("LEFT", F.head, "LEFT", 8, 0)
    F.title:SetText("|cffff4fd8UGLY|r GEAR CHECK")
    F.close = CreateFrame("Button", nil, F)
    F.close:SetSize(20, 18)
    F.close:SetPoint("RIGHT", F.head, "RIGHT", -3, 0)
    F.close.bg = F.close:CreateTexture(nil, "BACKGROUND") F.close.bg:SetAllPoints()
    F.close.t = Text(F.close, 11, "CENTER") F.close.t:SetPoint("CENTER") F.close.t:SetText("X")
    F.close:SetScript("OnClick", function() F:Hide() end)
    F.ann = CreateFrame("Button", nil, F)
    F.ann:SetSize(64, 18)
    F.ann:SetPoint("RIGHT", F.close, "LEFT", -4, 0)
    F.ann.bg = F.ann:CreateTexture(nil, "BACKGROUND") F.ann.bg:SetAllPoints()
    F.ann.t = Text(F.ann, 10, "CENTER") F.ann.t:SetPoint("CENTER") F.ann.t:SetText("Announce")
    F.ann:SetScript("OnClick", function(self) OpenAnnounce(nil, F) end)
    F.ann:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Announce my readiness", 1, 0.82, 0)
        GameTooltip:AddLine("Post your level, GS and UglyScore against what a dungeon asks for, in party, raid, guild or say. "
            .. "Or click a dungeon row.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    F.ann:SetScript("OnLeave", function() GameTooltip:Hide() end)
    F.ann:Hide()
    -- who, and how they play
    F.who = Text(F, 12)
    F.who:SetPoint("TOPLEFT", 10, -34) F.who:SetPoint("RIGHT", -10, 0)
    F.spec = F:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    F.spec:SetPoint("TOPLEFT", F.who, "BOTTOMLEFT", 0, -3) F.spec:SetPoint("RIGHT", -10, 0)
    F.spec:SetJustifyH("LEFT")
    -- the two scores: GS left, UglyScore right
    F.gsLabel = Text(F, 9) F.gsLabel:SetPoint("TOPLEFT", 10, -70) F.gsLabel:SetText("GS")
    F.gs = Text(F, 20) F.gs:SetPoint("TOPLEFT", F.gsLabel, "BOTTOMLEFT", 0, -2)
    F.ugLabel = Text(F, 9, "RIGHT") F.ugLabel:SetPoint("TOPRIGHT", -10, -70) F.ugLabel:SetText("UGLYSCORE")
    F.ug = Text(F, 20, "RIGHT") F.ug:SetPoint("TOPRIGHT", F.ugLabel, "BOTTOMRIGHT", 0, -2)
    -- column heads
    F.colLine = F:CreateTexture(nil, "ARTWORK") F.colLine:SetHeight(1)
    F.colLine:SetPoint("TOPLEFT", 10, -124) F.colLine:SetPoint("TOPRIGHT", -10, -124)
    F.colL = Text(F, 9) F.colL:SetPoint("BOTTOMLEFT", F.colLine, "TOPLEFT", 0, 3) F.colL:SetText("GS NEEDED")
    F.colM = Text(F, 9, "CENTER") F.colM:SetPoint("BOTTOM", F.colLine, "TOP", 0, 3) F.colM:SetText("AROUND THEIR LEVEL")
    F.colR = Text(F, 9, "RIGHT") F.colR:SetPoint("BOTTOMRIGHT", F.colLine, "TOPRIGHT", 0, 3) F.colR:SetText("UGLY NEEDED")
    F.empty = F:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    F.empty:SetPoint("TOPLEFT", F.colLine, "BOTTOMLEFT", 0, -8) F.empty:SetPoint("RIGHT", -10, 0)
    F.empty:SetJustifyH("LEFT")
    F.note = F:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    F.note:SetPoint("BOTTOMLEFT", 10, 8) F.note:SetPoint("RIGHT", -10, 0)
    F.note:SetJustifyH("LEFT")
    F.note:SetText("|cff33ff33ready|r   |cffffd200close|r   |cffff4444undergeared|r   - hover a row for details")
    -- for yourself, when your spec is only a guess: how to make it exact (click: open the equipment manager)
    F.hint = CreateFrame("Button", nil, F)
    F.hint:SetPoint("BOTTOMLEFT", 10, 26) F.hint:SetPoint("RIGHT", -10, 0) F.hint:SetHeight(28)
    F.hint.t = F.hint:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    F.hint.t:SetAllPoints() F.hint.t:SetJustifyH("LEFT") F.hint.t:SetJustifyV("TOP")
    F.hint.t:SetText("|cffffd200Tip:|r save a gear set per spec (named like 'Restoration') for an exact score. |cff88ccffClick to set up.|r")
    F.hint:SetScript("OnClick", function() if ns.ToggleEquipmentManager then ns.ToggleEquipmentManager() end end)
    F.hint:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Make your score exact", 1, 0.82, 0)
        GameTooltip:AddLine("Right now your spec is guessed from your gear's stats. Save each outfit as a gear set named "
            .. "after its spec - the 'Best gear for' buttons on the equipment manager page do it in one click - and "
            .. "your score (and your helpers) will follow whichever set you have on.", 1, 1, 1, true)
        GameTooltip:AddLine("Click to open the equipment manager.", 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    F.hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
    F.hint:Hide()
    F:SetScript("OnHide", function(self) self.guid = nil end)
    return F
end

local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, F)
    r:SetHeight(ROW_H)
    r:EnableMouse(true)
    r.hl = r:CreateTexture(nil, "BACKGROUND") r.hl:SetAllPoints() r.hl:SetColorTexture(1, 1, 1, 0.06) r.hl:Hide()
    r.l = Text(r, 11) r.l:SetPoint("LEFT", 2, 0) r.l:SetWidth(52)
    r.r = Text(r, 11, "RIGHT") r.r:SetPoint("RIGHT", -2, 0) r.r:SetWidth(52)
    r.m = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.m:SetPoint("LEFT", 56, 0) r.m:SetPoint("RIGHT", -56, 0)
    r.m:SetJustifyH("CENTER") r.m:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        self.hl:Show()
        local d, res = self.d, self.res
        if not (d and res) then return end
        local gsN, ugN = Needs(d)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(d[1] .. (d[5] and (" (" .. d[5] .. "-player raid)") or ""), 1, 0.82, 0)
        GameTooltip:AddLine(d[4] and ("Level %d. We expect blues around item level %d."):format(d[2], d[4])
            or ("Levels %d-%d. We expect a full set of greens at item level %d."):format(d[2], d[3], d[2]), 1, 1, 1, true)
        GameTooltip:AddDoubleLine("GS", ("%s%d|r of %d"):format(Mark(res.gs, gsN), res.gs or 0, gsN), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("UglyScore", ("%s%d|r of %d"):format(Mark(res.ug, ugN), res.ug or 0, ugN), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddLine("Green = ready, yellow = within 15%, red = undergeared.", 0.6, 0.6, 0.6, true)
        if F.guid == UnitGUID("player") and db.gear.announce then
            GameTooltip:AddLine("Click: announce your readiness for it in chat", 0.6, 0.8, 1)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
    r:SetScript("OnMouseUp", function(self)
        if F.guid == UnitGUID("player") and self.d then OpenAnnounce(self.d, F) end
    end)
    rows[i] = r
    return r
end

local HOW = { yours = "your Gear tab spec", talents = "from their talents", guess = "guessed from their gear",
              set = "the gear set you have on" }

-- the spec named by an equipment manager set you're wearing right now ("Restoration", "Resto gear"...)
local SHORT_SPEC = { enh = "Enhancement", enhance = "Enhancement", ele = "Elemental", resto = "Restoration",
                     heal = "Restoration", heals = "Restoration", healer = "Restoration", healing = "Restoration",
                     prot = "Protection", tank = "Protection", bm = "Beast Mastery", mm = "Marksmanship",
                     surv = "Survival", sub = "Subtlety", assa = "Assassination", sin = "Assassination",
                     disc = "Discipline", destro = "Destruction", demo = "Demonology", affli = "Affliction",
                     ret = "Retribution", boomkin = "Balance", cat = "Feral", bear = "Feral" }
-- the set you last put on, per character (two sets with the same items both count as "on")
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "") end
local function NoteSet(id)
    local EM = C_EquipmentSet
    if not (db and id and EM and EM.GetEquipmentSetInfo) then return end
    local ok, name = pcall(EM.GetEquipmentSetInfo, id)
    if ok and type(name) == "string" then
        db.gear.lastSet = type(db.gear.lastSet) == "table" and db.gear.lastSet or {}
        db.gear.lastSet[CharKey()] = name
    end
end

local function SpecOfName(name, presets)
    local lower = name:lower()
    for _, p in ipairs(presets) do
        if lower:find(p[1]:lower(), 1, true) then return p[1] end
    end
    for word in lower:gmatch("%a+") do
        local s = SHORT_SPEC[word]
        if s then for _, p in ipairs(presets) do if p[1] == s then return s end end end
    end
end

function ns.WornSpecSet(presets)
    local EM = C_EquipmentSet
    if not (EM and EM.GetEquipmentSetIDs and EM.GetEquipmentSetInfo) then return end
    if not presets then
        local _, class = UnitClass("player")
        presets = ns.GearPresetsFor and ns.GearPresetsFor(class)
    end
    if not presets then return end
    local ok, ids = pcall(EM.GetEquipmentSetIDs)
    if not ok or type(ids) ~= "table" then return end
    local found, last = {}, db and type(db.gear.lastSet) == "table" and db.gear.lastSet[CharKey()]
    for _, id in ipairs(ids) do
        local ok2, name, _, _, isEquipped = pcall(EM.GetEquipmentSetInfo, id)
        if ok2 and isEquipped and type(name) == "string" then
            local s = SpecOfName(name, presets)
            if s then
                if name == last then return s end   -- the one you put on last wins
                found[#found + 1] = s
            end
        end
    end
    -- one match: that's it. Several matching sets on at once (same items) and we don't know which you
    -- picked: only certain if they all say the same spec
    for i = 2, #found do if found[i] ~= found[1] then return nil end end
    return found[1]
end

Fill = function(res)
    Panel()
    local r, g, b = ns.BorderRGB()
    F.edge:SetColorTexture(r, g, b, 0.9)
    F.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    F.headLine:SetColorTexture(r, g, b, 0.9)
    F.colLine:SetColorTexture(r, g, b, 0.4)
    F.close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    local lr, lg, lb = math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4)
    for _, fs in ipairs({ F.gsLabel, F.ugLabel, F.colL, F.colM, F.colR }) do fs:SetTextColor(lr, lg, lb) end
    for _, row in ipairs(rows) do row:Hide() end
    if not res then
        F.who:SetText(F.whoName or "")
        F.spec:SetText(F.waitText or "Reading their gear...")
        F.gs:SetText("|cff888888-|r") F.ug:SetText("|cff888888-|r")
        F.empty:SetText("") F.hint:Hide() F.ann:Hide() F:SetHeight(170)
        return
    end
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[res.c or ""]
    F.who:SetText(("%s%s|r  |cffaaaaaalevel %d|r"):format(cc and cc.colorStr and ("|c" .. cc.colorStr) or "|cffffffff",
        res.n or "?", res.l or 0))
    F.spec:SetText(res.sp and ("Plays: |cffffffff%s|r  |cff888888(%s)|r"):format(res.sp, HOW[res.h] or "guess")
        or "|cff888888Couldn't tell their spec.|r")
    local list = Around(res.l or 1)
    -- the headline numbers take the color of the first instance they'd walk into
    local first = list[1]
    local gsN, ugN
    if first then gsN, ugN = Needs(first) end
    F.gs:SetText(Mark(res.gs, gsN) .. (res.gs or 0) .. "|r")
    F.ug:SetText(Mark(res.ug, ugN) .. (res.ug or 0) .. "|r")
    F.empty:SetText(#list == 0 and "No dungeons around this level." or "")
    for i, d in ipairs(list) do
        local row = Row(i)
        row.d, row.res = d, res
        local a, c = Needs(d)
        row.l:SetText(Mark(res.gs, a) .. a .. "|r")
        row.r:SetText(Mark(res.ug, c) .. c .. "|r")
        local range = d[4] and ("raid " .. d[5]) or (d[2] .. "-" .. d[3])
        row.m:SetText(d[1] .. "  |cff888888" .. range .. "|r")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", F.colLine, "BOTTOMLEFT", 0, -4 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", F, "RIGHT", -10, 0)
        row:Show()
    end
    F.ann:SetShown(F.guid == UnitGUID("player") and db.gear.announce and true or false)
    F.ann.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    if AP and AP:IsShown() and F.guid == UnitGUID("player") then AP:Refresh() end
    local hint = F.guid == UnitGUID("player") and res.h ~= "set"
    F.hint:SetShown(hint)
    F:SetHeight(130 + math.max(1, #list) * ROW_H + 30 + (hint and 32 or 0))
end

local function CharShown() return CharacterFrame and CharacterFrame:IsShown() end

-- next to the inspect window, left of your character sheet (for you), or on its own
local function Dock(unit)
    F:ClearAllPoints()
    if InspectShown() and not UnitIsUnit(unit, "player") then
        F.docked = "inspect"
        F:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", 4, 0)
    elseif UnitIsUnit(unit, "player") and CharShown() then
        F.docked = "char"
        F:SetPoint("TOPRIGHT", CharacterFrame, "TOPLEFT", -4, 0)
    else
        F.docked = nil
        F:SetPoint("CENTER", UIParent, "CENTER", 320, 60)
    end
end

-- show the gear check for a unit (yourself when it's you)
local function ShowFor(unit)
    if not (db and db.gear.enabled) then return end
    if not UnitExists(unit) then return end
    Panel()
    local guid = ns.Known(UnitGUID(unit))
    F.guid = guid
    F.whoName = UnitName(unit)
    F.waitText = nil
    Dock(unit)
    F:Show()
    if UnitIsUnit(unit, "player") then
        Fill(nil)
        Measure("player", guid, 0)
        return
    end
    local s = Seen(guid)
    Fill(s)
    if InspectShown() then return end   -- the inspect window asked already; INSPECT_READY fills us in
    if not TryInspect(unit, true) and not s then
        F.waitText = InCombatLockdown() and "Can't inspect in combat." or "Get closer to inspect them."
        Fill(nil)
    end
end
ns.GearCheck = ShowFor

-- a "Gear check" button in the character sheet's top-left corner (opens it for you)
local charBtn
local function CharButton()
    local cf = CharacterFrame
    if not cf then return end
    if not charBtn then
        local b = CreateFrame("Button", "UglyUIGearCheckButton", cf)
        b.uglyOwn = true
        b:SetSize(96, 22)
        b:RegisterForClicks("LeftButtonUp")
        b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -1) b.edge:SetAllPoints() b.edge.ugly = true
        b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg.ugly = true
        b.bg:SetPoint("TOPLEFT", 1, -1) b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetSize(16, 16) b.icon:SetPoint("LEFT", 4, 0)
        b.text = Text(b, 11) b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
        b.text:SetText("Gear check")
        local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnClick", function()
            if F and F:IsShown() and F.guid == UnitGUID("player") then F:Hide() return end
            ns.Guard("Gear check", ShowFor, "player")
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Ugly gear check", 1, 0.82, 0)
            GameTooltip:AddLine("Your GS and UglyScore, and the dungeons and raids around your level with what each one asks for. "
                .. "Inspect someone to see theirs, or /ucheck.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cf:HookScript("OnShow", function() ns.Guard("Gear check", CharButton) end)
        cf:HookScript("OnHide", function() if F and F.docked == "char" then F:Hide() end end)
        charBtn = b
    end
    local r, g, b = ns.BorderRGB()
    charBtn.edge:SetColorTexture(r, g, b, 0.7)
    charBtn.bg:SetColorTexture(0.04, 0.04, 0.06, 0.95)
    charBtn:SetFrameLevel(math.min(9000, CharacterFrame:GetFrameLevel() + 500))
    charBtn:ClearAllPoints()
    charBtn:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", 4, -27)   -- where the gear sets button used to sit
    charBtn:SetShown(db and db.gear.enabled and true or false)
end

local inspectHooked
local function HookInspect()
    if inspectHooked or not InspectFrame then return end
    inspectHooked = true
    InspectFrame:HookScript("OnShow", function()
        C_Timer.After(0, function()
            if not (db and db.gear.enabled and db.gear.scoreInspect) then return end
            local unit = InspectFrame.unit
            if unit and UnitExists(unit) then ns.Guard("Gear check", ShowFor, unit) end
        end)
    end)
    InspectFrame:HookScript("OnHide", function() if F and F.docked == "inspect" then F:Hide() end end)
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1, ...)
    if event == "INSPECT_READY" then
        ns.Guard("Gear check", OnInspectReady, arg1)
    elseif event == "ADDON_LOADED" then
        if arg1 == "Blizzard_InspectUI" then HookInspect() end
    elseif event == "EQUIPMENT_SWAP_FINISHED" then
        NoteSet((...))   -- arg1 = worked?, then the set's ID
        selfRes = nil
        if F and F:IsShown() and F.guid == UnitGUID("player") then ns.Guard("Gear check", Measure, "player", F.guid, 0) end
    elseif event == "PLAYER_LEVEL_UP" then
        local level = tonumber(arg1)
        -- a moment later, so the new level has settled and the level-up fanfare has had its turn
        if level then C_Timer.After(2, function() ns.Guard("Gear check", Ding, level) end) end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        selfRes = nil
        if F and F:IsShown() and F.guid == UnitGUID("player") then ns.Guard("Gear check", Measure, "player", F.guid, 0) end
    end
end)

function M.init()
    db = ns.GetDB()
    db.gear.seen = type(db.gear.seen) == "table" and db.gear.seen or {}
    Prune()
    for _, e in ipairs({ "INSPECT_READY", "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "EQUIPMENT_SWAP_FINISHED", "PLAYER_LEVEL_UP" }) do pcall(ev.RegisterEvent, ev, e) end
    C_Timer.After(10, function() pcall(SyncLevels) end)
    HookTooltips()
    HookInspect()
    if C_EquipmentSet and C_EquipmentSet.UseEquipmentSet then
        pcall(hooksecurefunc, C_EquipmentSet, "UseEquipmentSet", function(id) NoteSet(id) end)
    end
    ns.Guard("Gear check", CharButton)
    -- /ucheck = the gear check for your target (or yourself)
    SLASH_UGLYUICHECK1 = "/ucheck"
    SlashCmdList.UGLYUICHECK = function(msg)
        -- /ucheck party stockade, /ucheck guild sfk, /ucheck say bfd, /ucheck announce
        local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
        cmd = (cmd or ""):lower()
        local TYPES = { party = "PARTY", p = "PARTY", raid = "RAID", guild = "GUILD", g = "GUILD", say = "SAY", s = "SAY",
                        instance = "INSTANCE_CHAT", i = "INSTANCE_CHAT" }
        if TYPES[cmd] then
            local d = FindInstance(rest)
            if not d then ns.P("which dungeon? e.g. /ucheck " .. cmd .. " stockade") return end
            Announce(d, TYPES[cmd])
            return
        elseif cmd == "ding" then
            ns.P("your Ding! would say: " .. DingLine(UnitLevel("player") or 1))
            return
        elseif cmd == "levels" then
            local n = SyncLevels()
            ns.P(("dungeon levels (%d from the game's group finder, marked *):"):format(n))
            for _, d in ipairs(INSTANCES) do
                if not d[4] then ns.P(("  %s %d-%d%s"):format(d[1], d[2], d[3], synced[d[1]] and " *" or "")) end
            end
            return
        elseif cmd == "announce" then
            OpenAnnounce(FindInstance(rest), nil)
            return
        end
        local unit = (UnitExists("target") and UnitIsPlayer("target")) and "target" or "player"
        ns.Guard("Gear check", ShowFor, unit)
    end
end

function M.apply()
    db = ns.GetDB()
    if F and F:IsShown() and not db.gear.enabled then F:Hide() end
    if charBtn then ns.Guard("Gear check", CharButton) end
end
