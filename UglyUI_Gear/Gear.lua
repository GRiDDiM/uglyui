-- UglyUI - Gear & upgrades
-- Scores gear with stat weights for your class and spec, and shows it everywhere:
--   * green / red / yellow arrows on items in your bags (upgrade / downgrade / upgrade once you're
--     high enough level)
--   * a line in item tooltips: "+12% upgrade for Enhancement"
--   * the best quest reward highlighted when you turn in a quest (most money if none are upgrades)
--   * ns.GearCompare(link) for other modules (the crafting leftovers panel uses it)
--   * gear sets through the game's equipment manager, with a "pick my best gear for" strip under it: save outfits, swap with one click or
--     /ugear Name, or let it pick your best gear for a spec (ns.GearBestSet)
--   * the character sheet in your UglyUI theme, with item-quality edges on the slots
-- Talents that turn one stat into another count too: Mental Dexterity (Intellect -> attack power)
-- and Mental Quickness (Intellect -> spell power and healing), at your current ranks.
-- Weights are editable on the Gear tab; each spec starts from a sensible leveling preset.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "gear",
    defaults = {
        enabled  = true,
        arrows   = true,     -- arrows on bag items
        tooltip  = true,     -- upgrade line in tooltips
        quest    = true,     -- highlight the best quest reward
        minPct   = 1,        -- ignore changes smaller than this (percent)
        byClass  = {},       -- [CLASS] = { spec = "Enhancement", w = { STR = 2, ... } }
        charSkin = true,     -- character sheet in your UglyUI theme
        sets     = {},       -- ["Name-Realm"] = { { name = "Heals", items = { [invSlot] = itemLink } }, ... }
    },
}
ns.RegisterModule(M)

local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local CLASS = select(2, UnitClass("player"))

-- the stats we weigh, in the order the Gear tab lists them
ns.GEAR_STATS = {
    { "STR", "Strength" }, { "AGI", "Agility" }, { "STA", "Stamina" }, { "INT", "Intellect" }, { "SPI", "Spirit" },
    { "AP", "Attack power" }, { "SP", "Spell power" }, { "HEAL", "Healing" }, { "CRIT", "Crit (per 1%)" },
    { "HIT", "Hit (per 1%)" }, { "MP5", "Mana per 5 sec" }, { "ARMOR", "Armor" }, { "DPS", "Weapon DPS" },
}

-- leveling presets (per point; crit and hit per 1%). Rough on purpose: tweak them on the Gear tab.
local MELEE_STR = { STR = 2, AGI = 1, STA = 0.5, AP = 1, CRIT = 12, HIT = 12, ARMOR = 0.02, DPS = 8 }
local PRESETS = {
    WARRIOR = { { "Arms", MELEE_STR }, { "Fury", MELEE_STR },
                { "Protection", { STA = 1.5, STR = 1, AGI = 0.8, ARMOR = 0.1, HIT = 6, AP = 0.3, DPS = 3 } } },
    PALADIN = { { "Retribution", { STR = 2, AGI = 1, STA = 0.5, INT = 0.3, AP = 1, CRIT = 12, HIT = 12, DPS = 8 } },
                { "Holy", { HEAL = 1, SP = 1, INT = 1, MP5 = 2, CRIT = 6, STA = 0.4, SPI = 0.3 } },
                { "Protection", { STA = 1.5, STR = 1, AGI = 0.6, ARMOR = 0.1, SP = 0.5, INT = 0.3, DPS = 3 } } },
    HUNTER  = { { "Beast Mastery", { AGI = 2, AP = 1, CRIT = 12, HIT = 12, INT = 0.4, STA = 0.5, DPS = 6 } },
                { "Marksmanship", { AGI = 2, AP = 1, CRIT = 12, HIT = 12, INT = 0.4, STA = 0.5, DPS = 6 } },
                { "Survival", { AGI = 2.2, AP = 1, CRIT = 12, HIT = 12, INT = 0.3, STA = 0.6, DPS = 6 } } },
    ROGUE   = { { "Combat", { AGI = 2, STR = 1, AP = 1, CRIT = 12, HIT = 14, STA = 0.5, DPS = 8 } },
                { "Assassination", { AGI = 2, STR = 1, AP = 1, CRIT = 14, HIT = 12, STA = 0.5, DPS = 7 } },
                { "Subtlety", { AGI = 2, STR = 1, AP = 1, CRIT = 12, HIT = 12, STA = 0.6, DPS = 7 } } },
    PRIEST  = { { "Shadow", { SP = 1.2, INT = 0.7, STA = 0.6, SPI = 0.6, HIT = 10, CRIT = 5 } },
                { "Holy", { HEAL = 1, SP = 1, INT = 1, SPI = 1, MP5 = 2, STA = 0.4, CRIT = 5 } },
                { "Discipline", { HEAL = 1, SP = 1, INT = 1, SPI = 1, MP5 = 2, STA = 0.4, CRIT = 5 } } },
    -- Enhancement's Intellect weight is just mana and spell crit here; the attack power it gives through
    -- Mental Dexterity is added on top at your talent rank (see TalentBonus)
    SHAMAN  = { { "Enhancement", { STR = 2, AGI = 1.2, STA = 0.5, INT = 0.3, AP = 1, CRIT = 12, HIT = 12, DPS = 8 } },
                { "Elemental", { SP = 1.2, INT = 0.8, MP5 = 1.5, CRIT = 8, HIT = 10, STA = 0.4 } },
                { "Restoration", { HEAL = 1, SP = 1, INT = 1, MP5 = 2, SPI = 0.4, STA = 0.4, CRIT = 5 } } },
    MAGE    = { { "Frost", { SP = 1.2, INT = 1, STA = 0.4, SPI = 0.4, CRIT = 10, HIT = 12, MP5 = 1 } },
                { "Fire", { SP = 1.2, INT = 1, STA = 0.4, SPI = 0.4, CRIT = 12, HIT = 12, MP5 = 1 } },
                { "Arcane", { SP = 1.2, INT = 1.1, STA = 0.4, SPI = 0.5, CRIT = 10, HIT = 12, MP5 = 1 } } },
    WARLOCK = { { "Affliction", { SP = 1.2, INT = 0.6, STA = 0.8, SPI = 0.5, HIT = 12, CRIT = 5 } },
                { "Demonology", { SP = 1.1, INT = 0.6, STA = 1, SPI = 0.5, HIT = 12, CRIT = 6 } },
                { "Destruction", { SP = 1.2, INT = 0.6, STA = 0.7, SPI = 0.4, HIT = 12, CRIT = 9 } } },
    DRUID   = { { "Feral", { AGI = 1.5, STR = 2, STA = 1, AP = 1, ARMOR = 0.05, CRIT = 12, HIT = 12 } },
                { "Balance", { SP = 1.2, INT = 0.8, SPI = 0.5, CRIT = 8, HIT = 10, STA = 0.4, MP5 = 1 } },
                { "Restoration", { HEAL = 1, SP = 1, INT = 1, SPI = 0.8, MP5 = 2, STA = 0.4 } } },
}
local function SpecList(class)
    local out = {}
    for _, p in ipairs(PRESETS[class] or {}) do out[#out + 1] = p[1] end
    if #out == 0 then out[1] = "Default" end
    return out
end
ns.GEAR_SPECS = SpecList(CLASS)
ns.GEAR_CLASS = CLASS

local function Preset(class, spec)
    for _, p in ipairs(PRESETS[class] or {}) do if p[1] == spec then return p[2] end end
    local first = PRESETS[class] and PRESETS[class][1]
    return first and first[2] or { STR = 1, AGI = 1, STA = 1, INT = 1, SPI = 0.5, AP = 0.5, SP = 0.8, ARMOR = 0.02, DPS = 4 }
end

local function Mine()
    local t = db.gear.byClass[CLASS]
    if type(t) ~= "table" then t = {} db.gear.byClass[CLASS] = t end
    if not t.spec then
        t.spec = SpecList(CLASS)[1]
        -- shamans in this UI are Enhancement unless they say otherwise
        if CLASS == "SHAMAN" then t.spec = "Enhancement" end
    end
    if type(t.w) ~= "table" or t.loaded ~= t.spec then
        t.w = {}
        for k, v in pairs(Preset(CLASS, t.spec)) do t.w[k] = v end
        for _, s in ipairs(ns.GEAR_STATS) do t.w[s[1]] = t.w[s[1]] or 0 end
        t.loaded = t.spec
    end
    return t
end
function ns.GearResetWeights()
    local t = Mine()
    t.loaded = nil
    Mine()
    ns.GearRefresh()
end

---------------------------------------------------------------------------
-- Reading an item's stats
---------------------------------------------------------------------------
local STAT_KEYS = {
    ITEM_MOD_STRENGTH = "STR", ITEM_MOD_AGILITY = "AGI", ITEM_MOD_STAMINA = "STA", ITEM_MOD_INTELLECT = "INT",
    ITEM_MOD_SPIRIT = "SPI", RESISTANCE0_NAME = "ARMOR", ITEM_MOD_ATTACK_POWER = "AP", ITEM_MOD_RANGED_ATTACK_POWER = "AP",
    ITEM_MOD_SPELL_POWER = "SP", ITEM_MOD_SPELL_DAMAGE_DONE = "SP", ITEM_MOD_SPELL_HEALING_DONE = "HEAL",
    ITEM_MOD_CRIT_RATING = "CRIT", ITEM_MOD_CRIT_MELEE_RATING = "CRIT", ITEM_MOD_CRIT_SPELL_RATING = "CRIT",
    ITEM_MOD_CRIT_RANGED_RATING = "CRIT", ITEM_MOD_HIT_RATING = "HIT", ITEM_MOD_HIT_MELEE_RATING = "HIT",
    ITEM_MOD_HIT_SPELL_RATING = "HIT", ITEM_MOD_HIT_RANGED_RATING = "HIT", ITEM_MOD_MANA_REGENERATION = "MP5",
    ITEM_MOD_POWER_REGEN0 = "MP5", ITEM_MOD_DAMAGE_PER_SECOND = "DPS",
}
-- "Equip:" lines older-style items carry as text instead of stats
local TEXT_STATS = {
    { "damage and healing done by magical spells and effects by up to (%d+)", "SP" },
    { "healing done by spells and effects by up to (%d+)", "HEAL" },
    { "chance to get a critical strike with spells by ([%d%.]+)%%", "CRIT" },
    { "chance to get a critical strike by ([%d%.]+)%%", "CRIT" },
    { "chance to hit with spells by ([%d%.]+)%%", "HIT" },
    { "chance to hit by ([%d%.]+)%%", "HIT" },
    { "[Rr]estores (%d+) mana per 5 sec", "MP5" },
    { "%+(%d+) [Aa]ttack [Pp]ower", "AP" },
}

-- Crit and hit come from the game as rating ("+14 Critical Strike"), but our weights are per 1%.
local RATING = { CRIT = 14, HIT = 10 }   -- rating for 1%

local scanTip
local function ScanTip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "UglyUIGearScanTip", UIParent, "GameTooltipTemplate")
        scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    end
    scanTip:ClearLines()
    return scanTip
end
local function ScanTipLines()
    local lines = {}
    for i = 1, scanTip:NumLines() or 0 do
        local fs = _G["UglyUIGearScanTipTextLeft" .. i]
        local t = fs and fs:GetText()
        if t then lines[#lines + 1] = t end
    end
    return lines
end
local function DataLines(data)
    local lines = {}
    for _, l in ipairs(data.lines) do if l.leftText then lines[#lines + 1] = l.leftText end end
    return lines
end

local function TooltipLines(link)
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and data and data.lines then return DataLines(data) end
    end
    local tip = ScanTip()
    pcall(tip.SetHyperlink, tip, link)
    return ScanTipLines()
end

-- the tooltip of the item in a bag slot (shows "Soulbound" once an item is bound to you)
local function BagTooltipLines(bag, slot)
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
        if ok and data and data.lines then return DataLines(data) end
    end
    local tip = ScanTip()
    pcall(tip.SetBagItem, tip, bag, slot)
    return ScanTipLines()
end

-- Right after logging in (or the first time you see an item) the game hands out half-loaded items: the "Equip:"
-- lines come in a moment later. So an item's stats only count as final once two looks a moment apart agree.
local statCache = {}
local settling = {}      -- [link] = { sig, at }: seen, not final yet
local LoadedAt = GetTime()
local function Settle(link, out)
    local sig = {}
    for k, v in pairs(out) do sig[#sig + 1] = k .. "=" .. v end
    table.sort(sig)
    sig = table.concat(sig, ",")
    local now, was = GetTime(), settling[link]
    if was and was.sig == sig then return now - was.at >= 1.5 end
    settling[link] = { sig = sig, at = now }
    return false
end
local function Stats(link)
    if statCache[link] then return statCache[link] end
    local out = {}
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    if f then
        local ok, raw = pcall(f, link)
        if ok and type(raw) == "table" then
            for k, v in pairs(raw) do
                local key = STAT_KEYS[(k:gsub("_SHORT$", ""))]
                if key and tonumber(v) then out[key] = (out[key] or 0) + tonumber(v) end
            end
        end
    end
    local rated = {}
    for k, per in pairs(RATING) do if out[k] then rated[k], out[k] = out[k] / per, nil end end
    for _, line in ipairs(TooltipLines(link)) do
        for _, p in ipairs(TEXT_STATS) do
            local n = line:match(p[1])
            if n and not out[p[2]] then out[p[2]] = tonumber(n) end
        end
    end
    for k, pct in pairs(rated) do out[k] = out[k] or pct end   -- the tooltip's own % wins
    -- only cache once the item's data has loaded
    if GII(link) and Settle(link, out) then statCache[link] = out end
    return out
end

-- what one point of Intellect is worth on top of its own weight, from talents that convert it:
-- Mental Dexterity (attack power = 33/67/100% of Intellect) and Mental Quickness (spell power and
-- healing = 15/30% of Intellect). Needs the Talents module to know your ranks; 0 without it.
local function TalentBonus(w)
    if CLASS ~= "SHAMAN" or not ns.TalentRank then return 0 end
    local md = ns.TalentRank("Mental Dexterity") or 0
    local mq = ns.TalentRank("Mental Quickness") or 0
    return (w.AP or 0) * math.min(md, 3) / 3 + math.max(w.SP or 0, w.HEAL or 0) * 0.15 * math.min(mq, 2)
end

local function ScoreW(link, w)
    if not link then return 0 end
    local s = 0
    local st = Stats(link)
    for k, v in pairs(st) do s = s + v * (w[k] or 0) end
    if st.INT then s = s + st.INT * TalentBonus(w) end
    return s
end

local function Score(link) return ScoreW(link, Mine().w) end

---------------------------------------------------------------------------
-- Comparing with what you wear
---------------------------------------------------------------------------
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
}
ns.GEAR_EQUIP_SLOTS = EQUIP_SLOTS

-- What each class can wear / wield. IsUsableItem only answers for items with an on-use effect,
-- so plain stat gear (cloaks, bracers...) came back "can't use". Armor subclass: 1 cloth, 2 leather,
-- 3 mail, 4 plate, 6 shield. Weapon subclass: 0 1H axe, 1 2H axe, 2 bow, 3 gun, 4 1H mace, 5 2H mace,
-- 6 polearm, 7 1H sword, 8 2H sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand.
local function Set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local PROF = {
    WARRIOR = { a = Set(1, 2, 3, 4, 6), w = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18), late = { [4] = 40 } },
    PALADIN = { a = Set(1, 2, 3, 4, 6), w = Set(0, 1, 4, 5, 6, 7, 8) , late = { [4] = 40 } },
    HUNTER  = { a = Set(1, 2, 3), w = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18), late = { [3] = 40 } },
    ROGUE   = { a = Set(1, 2), w = Set(0, 2, 3, 4, 7, 13, 15, 16, 18) },
    PRIEST  = { a = Set(1), w = Set(4, 10, 15, 19) },
    SHAMAN  = { a = Set(1, 2, 3, 6), w = Set(0, 1, 4, 5, 10, 13, 15), late = { [3] = 40 } },
    MAGE    = { a = Set(1), w = Set(7, 10, 15, 19) },
    WARLOCK = { a = Set(1), w = Set(7, 10, 15, 19) },
    DRUID   = { a = Set(1, 2), w = Set(4, 5, 6, 10, 13, 15) },
}
local GIII = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local function Usable(link)
    local p = PROF[CLASS]
    if not (p and GIII) then return true end
    local ok, _, _, _, loc, _, classID, sub = pcall(GIII, link)
    if not ok or not classID then return true end
    if loc == "INVTYPE_CLOAK" or loc == "INVTYPE_FINGER" or loc == "INVTYPE_NECK" or loc == "INVTYPE_TRINKET"
        or loc == "INVTYPE_HOLDABLE" or loc == "INVTYPE_RELIC" then return true end
    if classID == 4 then
        if sub == 0 then return true end              -- misc armor
        if not p.a[sub] then return false end
        local lvl = p.late and p.late[sub]
        if lvl and (UnitLevel("player") or 1) < lvl then return false end
        return true
    elseif classID == 2 then
        if sub == 14 or sub == 20 then return true end   -- misc / fishing pole
        return p.w[sub] and true or false
    end
    return true
end

-- Returns status, percent, newScore, oldScore, slot
--   status: "upgrade", "downgrade", "same", "later" (upgrade but your level is too low),
--           "unusable", or nil (not gear / not loaded yet)
-- Other modules get nil while the stats or your talents are still loading (they look again a moment later);
-- anyway = true answers with what's known so far (tooltips).
local again
local function LookAgain()
    if again then return end
    again = true
    C_Timer.After(1.7, function()
        again = false
        if ns.GearArrows then ns.GearArrows() end
        if ns.CraftRefresh then pcall(ns.CraftRefresh) end
    end)
end
local function Final(link)
    if type(link) == "number" then link = select(2, GII(link)) end
    if not link then return false end
    Stats(link)
    return statCache[link] ~= nil
end
function ns.GearCompare(link, anyway)
    if not (db and db.gear and link and GII) then return nil end
    local _, _, _, _, minLevel, _, _, _, loc = GII(link)
    local slots = loc and EQUIP_SLOTS[loc]
    if not slots then return nil end
    -- picks, skinning knives, hammers, fishing poles: for working, not for fighting, so never an upgrade or a downgrade
    if ns.IsToolItem and ns.IsToolItem(type(link) == "number" and link or tonumber(link:match("item:(%d+)"))) then return nil end
    local new = Score(link)
    -- the weakest piece it would replace (2H replaces main + off hand)
    local old, slot
    for _, s in ipairs(slots) do
        local worn = GetInventoryItemLink("player", s)
        local sc = worn and Score(worn) or 0
        if loc == "INVTYPE_2HWEAPON" then
            local off = GetInventoryItemLink("player", 17)
            if off then sc = sc + Score(off) end
        end
        if not old or sc < old then old, slot = sc, s end
    end
    old = old or 0
    if not anyway then
        local sure = Final(link)
        for _, s in ipairs(slots) do
            local worn = GetInventoryItemLink("player", s)
            if worn and not Final(worn) then sure = false end
        end
        if loc == "INVTYPE_2HWEAPON" and GetInventoryItemLink("player", 17) and not Final(GetInventoryItemLink("player", 17)) then sure = false end
        -- (talents count for shamans; give up waiting for them after a while)
        if CLASS == "SHAMAN" and ns.TalentsReady and GetTime() - LoadedAt < 60 and not ns.TalentsReady() then sure = false end
        if not sure then LookAgain() return nil, "loading" end
    end
    local pct
    if old > 0 then pct = (new - old) / old * 100 elseif new > 0 then pct = 100 else pct = 0 end
    local status
    if math.abs(pct) < (db.gear.minPct or 1) then status = "same"
    elseif pct > 0 then status = "upgrade" else status = "downgrade" end
    if status == "upgrade" then
        if minLevel and minLevel > (UnitLevel("player") or 1) then status = "later"
        elseif not Usable(link) then status = "unusable" end
    end
    return status, pct, new, old, slot
end

function ns.GearSpec() return db and Mine().spec or "" end

-- for the gear check (Score.lua): an item's stats, and every spec's starting weights for a class
ns.GearItemStats = Stats
function ns.GearPresetsFor(class) return PRESETS[class] end

---------------------------------------------------------------------------
-- Best set for a spec: the best piece per slot from what you're wearing and carrying, scored with that
-- spec's weights (your edited weights for your own spec, the preset for the others) - for gear sets.
---------------------------------------------------------------------------
local CT = C_Container
-- every bag you carry: backpack, the four bag slots, and the extra (reagent / profession) slot when the
-- game has one - the same range the bags window and its Sort button use
local LAST_BAG = ns.LastBag()
local function BagLink(bag, slot)
    if CT and CT.GetContainerItemLink then return CT.GetContainerItemLink(bag, slot) end
    if GetContainerItemLink then return GetContainerItemLink(bag, slot) end
end
local function BagSlots(bag) return ((CT and CT.GetContainerNumSlots) or GetContainerNumSlots)(bag) or 0 end

-- Bind on Equip and not bound to you yet: putting it on binds it (no more trading or selling it on the AH)
local BIND_ON_EQUIP_TEXT = ITEM_BIND_ON_EQUIP or "Binds when equipped"
local function NeedsBind(bag, slot, link)
    if not (bag and slot and link) then return false end
    local bindType = select(14, GII(link))
    if bindType and bindType ~= 2 then return false end           -- 2 = binds when equipped
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, bound = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, slot))
        if ok and bound then return false end
        if ok and bound == false and bindType == 2 then return true end
    end
    -- the tooltip says "Binds when equipped" until it's bound, "Soulbound" after
    for _, line in ipairs(BagTooltipLines(bag, slot)) do
        if line == BIND_ON_EQUIP_TEXT then return true end
    end
    return false
end
ns.GearNeedsBind = NeedsBind

-- returns items ([invSlot] = link) and bind ([invSlot] = link for picks that aren't soulbound yet).
-- noBind: leave unbound Bind-on-Equip items out (so the next best soulbound piece gets the slot).
function ns.GearBestSet(spec, noBind)
    if not (db and GII) then return nil end
    local w = {}
    if spec == Mine().spec then for k, v in pairs(Mine().w) do w[k] = v end
    else for k, v in pairs(Preset(CLASS, spec)) do w[k] = v end end
    local level = UnitLevel("player") or 1
    local cands = {}
    local function add(link, key, bag, slot)
        if not link then return end
        local _, _, _, _, minLevel, _, _, _, loc = GII(link)
        if not (loc and EQUIP_SLOTS[loc]) then return end
        if (minLevel and minLevel > level) or not Usable(link) then return end
        if bag and ns.IsToolItem and ns.IsToolItem(tonumber(link:match("item:(%d+)"))) then return end
        local bind = bag and NeedsBind(bag, slot, link) or false
        if bind and noBind then return end
        cands[#cands + 1] = { link = link, loc = loc, score = ScoreW(link, w), key = key, bind = bind }
    end
    for s = 1, 19 do add(GetInventoryItemLink("player", s), "worn" .. s) end
    for bag = 0, LAST_BAG do
        for slot = 1, BagSlots(bag) do add(BagLink(bag, slot), bag .. ":" .. slot, bag, slot) end
    end
    local used, out, picked = {}, {}, {}
    local function best(filter)
        local pick
        for _, c in ipairs(cands) do
            if not used[c.key] and filter(c) and (not pick or c.score > pick.score) then pick = c end
        end
        return pick
    end
    local function fits(slot)
        return function(c) for _, s in ipairs(EQUIP_SLOTS[c.loc]) do if s == slot then return true end end end
    end
    for _, slot in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 18 }) do
        local c = best(fits(slot))
        if c then used[c.key] = true out[slot] = c.link picked[slot] = c end
    end
    -- weapons: the best two-hander against the best one-hander + shield / off-hand
    local two = best(function(c) return c.loc == "INVTYPE_2HWEAPON" end)
    local mh = best(function(c) return c.loc == "INVTYPE_WEAPON" or c.loc == "INVTYPE_WEAPONMAINHAND" end)
    local oh = best(function(c) return c.loc == "INVTYPE_SHIELD" or c.loc == "INVTYPE_HOLDABLE" or c.loc == "INVTYPE_WEAPONOFFHAND" end)
    local pair = (mh and mh.score or 0) + (oh and oh.score or 0)
    if two and two.score >= pair then
        out[16] = two.link picked[16] = two
    else
        if mh then out[16] = mh.link picked[16] = mh end
        if oh then out[17] = oh.link picked[17] = oh end
    end
    local bind = {}
    for s, c in pairs(picked) do if c.bind then bind[s] = c.link end end
    return out, bind
end

---------------------------------------------------------------------------
-- Tooltip line
---------------------------------------------------------------------------
local COLORS = { upgrade = "|cff33ff33", downgrade = "|cffff4444", same = "|cffaaaaaa", later = "|cffffd200", unusable = "|cff888888" }

local SHORT = { STR = "Str", AGI = "Agi", STA = "Sta", INT = "Int", SPI = "Spi", CRIT = "crit", HIT = "hit", HEAL = "healing",
    SP = "spell power", ARMOR = "armor", AP = "AP", MP5 = "mana/5" }
local function AddTooltipLine(tip)
    if not (db and db.gear.enabled and db.gear.tooltip) or not tip or not tip.GetItem then return end
    local _, link = tip:GetItem()
    if not link then return end
    local status, pct, new, old, slot = ns.GearCompare(link, true)
    if not status then return end
    local spec = Mine().spec
    local text
    if status == "upgrade" then text = ("+%d%% upgrade for %s"):format(math.floor(pct + 0.5), spec)
    elseif status == "downgrade" then text = ("%d%% downgrade for %s"):format(math.floor(pct - 0.5), spec)
    elseif status == "later" then
        local lvl = select(5, GII(link))
        text = ("+%d%% upgrade for %s at level %d"):format(math.floor(pct + 0.5), spec, lvl or 0)
    elseif status == "unusable" then text = "You can't use this"
    else text = "About the same as what you wear" end
    tip:AddDoubleLine("|cff33ccffUglyUI|r " .. COLORS[status] .. text .. "|r",
        ("|cff888888score %.0f vs %.0f|r"):format(new or 0, old or 0))
    -- why: what you'd gain and lose against the piece it's compared with, biggest first, in points
    local worn = slot and GetInventoryItemLink("player", slot)
    if worn and status ~= "unusable" and worn ~= link then
        local a, b, w, diff = Stats(link), Stats(worn), Mine().w, {}
        for _, st in ipairs(ns.GEAR_STATS) do
            local k = st[1]
            local d = (a[k] or 0) - (b[k] or 0)
            local pts = d * ((w[k] or 0) + (k == "INT" and TalentBonus(w) or 0))
            if math.abs(pts) >= 0.5 then diff[#diff + 1] = { pts = pts, t = ("%s%+.4g %s|r"):format(d > 0 and "|cff66dd66" or "|cffdd6666", math.floor(d * 10 + 0.5) / 10, SHORT[k] or k) } end
        end
        table.sort(diff, function(x, y) return math.abs(x.pts) > math.abs(y.pts) end)
        local t = {}
        for i = 1, math.min(5, #diff) do t[i] = diff[i].t end
        tip:AddLine("|cff888888vs|r " .. worn .. (#t > 0 and ("|cff888888:|r " .. table.concat(t, "  ")) or ""), 1, 1, 1, true)
    end
    tip:Show()
end

local tipHooked
local function HookTooltips()
    if tipHooked then return end
    tipHooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
            if tip == GameTooltip or tip == ItemRefTooltip then ns.Guard("Gear", AddTooltipLine, tip) end
        end)
    else
        for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tip and tip.HookScript then
                pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self) ns.Guard("Gear", AddTooltipLine, self) end)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Bag arrows
---------------------------------------------------------------------------
local overlay = setmetatable({}, { __mode = "k" })   -- our arrow per bag button (never stored on Blizzard's frame)
local ARROW = { upgrade = { 0.2, 1, 0.2 }, downgrade = { 1, 0.25, 0.25 }, later = { 1, 0.82, 0 } }

local function Arrow(btn)
    local a = overlay[btn]
    if a then return a end
    a = btn:CreateTexture(nil, "OVERLAY", nil, 7)
    a:SetSize(14, 14)
    a:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    overlay[btn] = a
    return a
end

local function ButtonBagSlot(b)
    if b.GetBagID then
        local ok, bag = pcall(b.GetBagID, b)
        if ok and bag then return bag, b:GetID() end
    end
    local p = b:GetParent()
    return p and p:GetID(), b:GetID()
end

local function EachBagButton(fn)
    if ns.EachUglyBagButton then ns.EachUglyBagButton(fn) end   -- UglyUI's own bag window
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
    frames[#frames + 1] = _G.ContainerFrameCombinedBags
    for _, f in ipairs(frames) do
        if f and f:IsShown() then
            if type(f.Items) == "table" then
                for _, b in ipairs(f.Items) do fn(b) end
            else
                local name = f:GetName()
                for j = 1, 40 do
                    local b = _G[name .. "Item" .. j]
                    if not b then break end
                    fn(b)
                end
            end
        end
    end
end

local function UpdateArrows()
    local on = db and db.gear.enabled and db.gear.arrows
    EachBagButton(function(b)
        local a = overlay[b]
        if not on then if a then a:Hide() end return end
        local bag, slot = ButtonBagSlot(b)
        local link = bag and slot and b:IsShown() and BagLink(bag, slot)
        local status = link and ns.GearCompare(link)
        local c = status and ARROW[status]
        -- junk with the "safe to toss" coin: the coin is the useful bit, so no arrow on top of it
        if c and b.uglyTrashIcon and b.uglyTrashIcon:IsShown() then c = nil end
        if c then
            a = Arrow(b)
            a:SetTexture(status == "downgrade" and ns.SHAPES.arrowDown or ns.SHAPES.arrowUp)
            a:SetVertexColor(c[1], c[2], c[3], 1)
            a:Show()
        elseif a then
            a:Hide()
        end
    end)
end

local pending
local function SoonArrows()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function() pending = false ns.Guard("Gear", UpdateArrows) end)
end

ns.GearArrows = SoonArrows

local hookedFrames = {}
local function HookBags()
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
    frames[#frames + 1] = _G.ContainerFrameCombinedBags
    for _, f in ipairs(frames) do
        if f and not hookedFrames[f] then
            hookedFrames[f] = true
            f:HookScript("OnShow", SoonArrows)
            if f.UpdateItems then pcall(hooksecurefunc, f, "UpdateItems", SoonArrows) end
        end
    end
    if type(ContainerFrame_Update) == "function" and not hookedFrames.cfu then
        hookedFrames.cfu = true
        hooksecurefunc("ContainerFrame_Update", SoonArrows)
    end
end

---------------------------------------------------------------------------
-- Quest rewards
---------------------------------------------------------------------------
local questMark
local function RewardButton(i)
    local r = QuestInfoRewardsFrame
    if r and type(r.RewardButtons) == "table" and r.RewardButtons[i] then return r.RewardButtons[i] end
    return _G["QuestInfoRewardsFrameQuestInfoItem" .. i] or _G["QuestRewardItem" .. i]
end

local function BestQuestReward()
    if questMark then questMark:Hide() end
    if not (db.gear.enabled and db.gear.quest) or not GetNumQuestChoices then return end
    local n = GetNumQuestChoices() or 0
    if n < 2 then return end
    local best, bestPct, money, moneyVal = nil, nil, nil, -1
    for i = 1, n do
        local link = GetQuestItemLink and GetQuestItemLink("choice", i)
        if link then
            local status, pct = ns.GearCompare(link, true)
            if status == "upgrade" and (not bestPct or pct > bestPct) then best, bestPct = i, pct end
            local sell = (select(11, GII(link))) or 0
            if sell > moneyVal then money, moneyVal = i, sell end
        end
    end
    local pickI = best or money
    if not pickI then return end
    local btn = RewardButton(pickI)
    local link = GetQuestItemLink("choice", pickI)
    if btn then
        if not questMark then
            questMark = CreateFrame("Frame", nil, UIParent)
            questMark:SetFrameStrata("DIALOG")
            questMark.glow = questMark:CreateTexture(nil, "OVERLAY")
            questMark.glow:SetAllPoints()
            questMark.glow:SetColorTexture(0.2, 1, 0.2, 0.18)
            questMark.arrow = questMark:CreateTexture(nil, "OVERLAY", nil, 7)
            questMark.arrow:SetSize(18, 18)
            questMark.arrow:SetPoint("TOPLEFT", 2, -2)
            questMark.arrow:SetTexture(ns.SHAPES.arrowUp)
        end
        questMark:SetParent(btn)
        questMark:ClearAllPoints()
        questMark:SetAllPoints(btn)
        if best then
            questMark.glow:SetColorTexture(0.2, 1, 0.2, 0.18)
            questMark.arrow:SetVertexColor(0.2, 1, 0.2)
        else
            questMark.glow:SetColorTexture(1, 0.82, 0, 0.15)
            questMark.arrow:SetVertexColor(1, 0.82, 0)
        end
        questMark:Show()
    end
    if best then
        ns.P(("best reward: %s (+%d%% for %s)"):format(link or "?", math.floor(bestPct + 0.5), Mine().spec))
    else
        ns.P(("no upgrades here - %s sells for the most."):format(link or "?"))
    end
end

---------------------------------------------------------------------------
-- Gear sets, on the character sheet: save what you're wearing under a name, put it back on with one
-- click, or let it pick your best pieces for a spec. Kept per character. Only slots that had something
-- in them are saved - empty slots are left alone. Swaps one item at a time, never in combat.
-- Items that aren't soulbound yet (Bind on Equip) are never put on without asking first.
---------------------------------------------------------------------------
local SET_SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 14, 18, 16, 17 }   -- main hand before off hand
local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17, [17] = 16 }

local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "") end
local function BagItem(bag, slot)
    if CT and CT.GetContainerItemInfo then
        local t = CT.GetContainerItemInfo(bag, slot)
        if t then return t.hyperlink, t.itemID, t.isLocked end
        return
    end
    local _, _, locked, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    return link, id, locked
end
local function Pickup(bag, slot) local f = (CT and CT.PickupContainerItem) or PickupContainerItem return f(bag, slot) end
local function Busy()
    if CursorHasItem and CursorHasItem() then return true end
    for bag = 0, LAST_BAG do
        for slot = 1, BagSlots(bag) do local _, _, locked = BagItem(bag, slot) if locked then return true end end
    end
    for s = 1, 19 do if IsInventoryItemLocked and IsInventoryItemLocked(s) then return true end end
end

local function MySets()
    local all = db.gear.sets
    local k = CharKey()
    if type(all[k]) ~= "table" then all[k] = {} end
    return all[k]
end

local function FindSet(name)
    if not name then return end
    name = name:lower()
    for i, set in ipairs(MySets()) do if set.name:lower() == name then return set, i end end
end

local SetsRefresh = function() end   -- the panel, below

local function SaveSet(name)
    name = name and strtrim(name) or ""
    if name == "" then return end
    local items = {}
    for _, s in ipairs(SET_SLOTS) do
        local link = GetInventoryItemLink("player", s)
        if link then items[s] = link end
    end
    local set = FindSet(name)
    if set then
        set.items = items
        set.bindOK = nil
        ns.P(("updated gear set \"%s\" with what you're wearing."):format(set.name))
    else
        local sets = MySets()
        sets[#sets + 1] = { name = name, items = items }
        ns.P(("saved gear set \"%s\"."):format(name))
    end
    SetsRefresh()
end

local function Wearing(set)
    for s, link in pairs(set.items) do
        if GetInventoryItemID("player", s) ~= ItemID(link) then return false end
    end
    return true
end

-- a bag slot holding this item (exact match first, else the same item ID)
local function FindInBags(link)
    local id = ItemID(link)
    local fb, fs
    for bag = 0, LAST_BAG do
        for slot = 1, BagSlots(bag) do
            local l, iid = BagItem(bag, slot)
            if iid and iid == id then
                if l == link then return bag, slot end
                if not fb then fb, fs = bag, slot end
            end
        end
    end
    return fb, fs
end

-- Ask before putting on anything that isn't soulbound yet. bind = { [invSlot] = link }.
-- go(true) = put them on (and bind them), go(false) = leave them out. Esc = do nothing.
StaticPopupDialogs.UGLYUI_GEAR_BIND = {
    text = "%s\n\n|cffffd200Not soulbound yet.|r Putting it on binds it to you - no more trading it or selling it on the auction house.",
    button1 = "Equip & bind",
    button2 = "Skip it",
    OnAccept = function(self, data) if data and data.go then ns.Guard("Gear", data.go, true) end end,
    OnCancel = function(self, data, reason)
        if data and data.go and reason == "clicked" then ns.Guard("Gear", data.go, false) end
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, noCancelOnEscape = 1, preferredIndex = 3,
}
local function AskBind(what, bind, go)
    local links = {}
    for _, s in ipairs(SET_SLOTS) do if bind and bind[s] then links[#links + 1] = "  " .. bind[s] end end
    if #links == 0 then go(false) return end
    StaticPopup_Show("UGLYUI_GEAR_BIND", ("Your %s gear includes:\n%s"):format(what, table.concat(links, "\n")), nil, { go = go })
end

local equipping
local equipper = CreateFrame("Frame", "UglyUIGearSetEquipper")
equipper:Hide()

local function EquipDone(job)
    equipping = nil
    equipper:Hide()
    local notes = {}
    if #job.missing > 0 then notes[#notes + 1] = "couldn't find: " .. table.concat(job.missing, ", ") end
    if #job.skipped > 0 then notes[#notes + 1] = "left off (not soulbound yet): " .. table.concat(job.skipped, ", ") end
    if #notes > 0 then
        ns.P(("put on \"%s\" - %s"):format(job.set.name, table.concat(notes, "; ")))
    else
        ns.P(("now wearing \"%s\"."):format(job.set.name))
    end
    SetsRefresh()
    if job.onDone then C_Timer.After(0.6, function() ns.Guard("Gear", job.onDone, job) end) end
end

equipper:SetScript("OnUpdate", function(self, dt)
    self.t = (self.t or 0) + dt
    if self.t < 0.15 then return end
    self.t = 0
    local job = equipping
    if not job then self:Hide() return end
    if InCombatLockdown() then
        equipping = nil self:Hide()
        ns.P("gear swap stopped - you're in combat.")
        return
    end
    if Busy() then
        self.wait = (self.wait or 0) + 1
        if self.wait > 60 then ClearCursor() EquipDone(job) end
        return
    end
    self.wait = 0
    while job.i <= #SET_SLOTS do
        local s = SET_SLOTS[job.i]
        job.i = job.i + 1
        local link = job.set.items[s]
        local id = ItemID(link)
        if id and GetInventoryItemID("player", s) ~= id then
            local bag, slot = FindInBags(link)
            local pair = PAIR[s]
            local moved, binding = false, false
            if bag then
                local needs = NeedsBind(bag, slot, link)
                if needs then
                    if job.allowBind then binding = true else job.skipped[#job.skipped + 1] = link end
                end
                if binding or not needs then
                    if binding then job.expectBind = GetTime() end
                    Pickup(bag, slot)
                    PickupInventoryItem(s)
                    moved = true
                end
            elseif pair and GetInventoryItemID("player", pair) == id then
                PickupInventoryItem(pair)   -- it's on the other ring / trinket / hand slot: swap them
                PickupInventoryItem(s)
                moved = true
            else
                job.missing[#job.missing + 1] = link
            end
            -- a binding item waits on the game's "this will bind" check (answered below), so leave the cursor be
            if not binding and CursorHasItem and CursorHasItem() then ClearCursor() end
            if moved then return end   -- wait a tick for the game to finish the move
        end
    end
    EquipDone(job)
end)

-- the game's own "will bind to you" check for an item we're putting on: the player already said yes in
-- our prompt, so answer it - only for our own swap, and only right after we moved an approved item
local function ConfirmBind(_, _, slot)
    local job = equipping
    if not (job and job.allowBind and job.expectBind and GetTime() - job.expectBind < 5) then return end
    job.expectBind = nil
    local f = (C_Item and C_Item.EquipPendingItem) or EquipPendingItem
    if f and slot then pcall(f, slot) end
    local function hide()
        if StaticPopup_Hide then
            StaticPopup_Hide("EQUIP_BIND")
            StaticPopup_Hide("EQUIP_BIND_TRADEABLE")
        end
    end
    hide()
    C_Timer.After(0, hide)   -- in case the game shows its box after we've answered
end
for _, e in ipairs({ "EQUIP_BIND_CONFIRM", "EQUIP_BIND_TRADEABLE_CONFIRM" }) do pcall(equipper.RegisterEvent, equipper, e) end
equipper:SetScript("OnEvent", function(...) ns.Guard("Gear", ConfirmBind, ...) end)

local function StartEquip(set, allow, onDone)
    if InCombatLockdown() then ns.P("can't swap gear in combat.") return end
    equipping = { set = set, i = 1, missing = {}, skipped = {}, allowBind = allow, onDone = onDone }
    equipper.t, equipper.wait = 0, 0
    equipper:Show()
end

local function EquipSet(set)
    if not set then return end
    if InCombatLockdown() then ns.P("can't swap gear in combat.") return end
    if Wearing(set) then ns.P(("already wearing \"%s\"."):format(set.name)) return end
    if set.bindOK then StartEquip(set, true) return end
    local bind = {}
    for s, link in pairs(set.items) do
        if GetInventoryItemID("player", s) ~= ItemID(link) then
            local bag, slot = FindInBags(link)
            if bag and NeedsBind(bag, slot, link) then bind[s] = link end
        end
    end
    AskBind("\"" .. set.name .. "\"", bind, function(allow) StartEquip(set, allow) end)
end
ns.EquipGearSet = function(name) EquipSet(FindSet(name)) end

-- Blizzard's equipment manager (WoW Forever has it): sets live in the game itself, are saved on the
-- character, and swap with /equipset. When it's there, UglyUI uses it for storing and equipping sets and
-- only adds the "best gear for a spec" picker on top. UglyUI's own sets are the fallback without it.
local EM = C_EquipmentSet
local function HasEM() return EM and EM.CreateEquipmentSet and EM.GetEquipmentSetID and EM.UseEquipmentSet and true or false end
ns.GearUsesBlizzardSets = HasEM

local SPEC_ICONS = {
    Enhancement = "Interface\\Icons\\Spell_Nature_LightningShield", Elemental = "Interface\\Icons\\Spell_Nature_Lightning",
    Restoration = "Interface\\Icons\\Spell_Nature_MagicImmunity",
}
local function SpecIcon(spec)
    local path = SPEC_ICONS[spec] or "Interface\\Icons\\INV_Chest_Chain"
    if GetFileIDFromPath then
        local ok, id = pcall(GetFileIDFromPath, path)
        if ok and id then return id end
    end
    return path
end

-- save what you're wearing as a Blizzard set; only the slots in `keep` count (the rest are left alone
-- when the set is put on, instead of being taken off)
local function SaveBlizzardSet(name, keep, icon)
    if EM.IgnoreSlotForSave then
        for s = 1, 19 do if not keep[s] then pcall(EM.IgnoreSlotForSave, s) end end
    end
    local id = EM.GetEquipmentSetID(name)
    local ok
    if id then ok = pcall(EM.SaveEquipmentSet, id, icon)
    else ok = pcall(EM.CreateEquipmentSet, name, icon) end
    if EM.ClearIgnoredSlotsForSave then pcall(EM.ClearIgnoredSlotsForSave) end
    return ok
end

-- put on a set of items (from your bags), then call onDone
local function EquipItems(name, items, onDone, allowBind)
    StartEquip({ name = name, items = items }, allowBind, onDone)
end

-- Build (or rebuild) a set named after the spec from your best pieces for it, in your bags or on you.
-- With Blizzard's equipment manager: puts that gear on, then saves it there as a set.
-- If the best pieces include something that isn't soulbound yet, it asks first; "Skip it" picks the
-- best soulbound piece for that slot instead.
function ns.AutoGearSet(spec)
    if HasEM() then
        if InCombatLockdown() then ns.P("can't build a gear set in combat.") return end
        local items, bind = ns.GearBestSet(spec)
        if not (items and next(items)) then ns.P("couldn't work out a set.") return end
        local function run(list, allow)
            if not (list and next(list)) then ns.P("couldn't work out a set.") return end
            EquipItems(spec, list, function(job)
                local keep = {}
                for s in pairs(list) do keep[s] = true end
                if SaveBlizzardSet(spec, keep, SpecIcon(spec)) then
                    ns.P(("saved your best %s gear as the \"%s\" set in the equipment manager%s. Swap with /equipset %s."):format(
                        spec, spec, #job.missing > 0 and " (some pieces couldn't be found)" or "", spec))
                else
                    ns.P("couldn't save the set in the equipment manager.")
                end
                if PaperDollFrame and PaperDollFrame.EquipmentManagerPane and PaperDollEquipmentManagerPane_Update then
                    pcall(PaperDollEquipmentManagerPane_Update)
                end
            end, allow)
        end
        AskBind("best " .. spec, bind, function(allow)
            if allow then run(items, true) else run((ns.GearBestSet(spec, true)), false) end
        end)
        return
    end
    ns.AutoGearSetOwn(spec)
end

function ns.AutoGearSetOwn(spec)
    local items, bind = ns.GearBestSet(spec)
    if not (items and next(items)) then ns.P("couldn't work out a set.") return end
    AskBind("best " .. spec, bind, function(allow)
        if not allow then items = ns.GearBestSet(spec, true) or {} end
        local set = FindSet(spec)
        if set then
            set.items = items
        else
            set = { name = spec, items = items }
            local sets = MySets()
            sets[#sets + 1] = set
        end
        set.bindOK = allow or nil
        local changes = {}
        for s, link in pairs(items) do
            if GetInventoryItemID("player", s) ~= ItemID(link) then changes[#changes + 1] = link end
        end
        if #changes == 0 then
            ns.P(("\"%s\" set saved - you're already wearing your best %s gear."):format(spec, spec))
        else
            ns.P(("\"%s\" set saved - it swaps in %s. Click it to put it on."):format(spec, table.concat(changes, ", ")))
        end
        SetsRefresh()
    end)
end

StaticPopupDialogs.UGLYUI_SAVE_GEARSET = {
    text = "Name this gear set (saves what you're wearing now):",
    button1 = SAVE or "Save",
    button2 = CANCEL or "Cancel",
    hasEditBox = 1,
    maxLetters = 24,
    OnShow = function(self)
        local eb = self.editBox or self.EditBox
        if eb then eb:SetText("") eb:SetFocus() end
    end,
    OnAccept = function(self)
        local eb = self.editBox or self.EditBox
        SaveSet(eb and eb:GetText())
    end,
    EditBoxOnEnterPressed = function(self)
        SaveSet(self:GetText())
        self:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

---------------------------------------------------------------------------
-- The character sheet: our theme on it, colored edges on the item slots, and a "Gear sets" tab
-- button (top-left of the sheet) that opens the sets panel beside it
---------------------------------------------------------------------------
local skinFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local P            -- the sets panel
local setsTab

-- open the character sheet on Ugly gear sets (used by the settings window)
function ns.OpenGearSets()
    if InCombatLockdown() then ns.P("can't open gear sets in combat.") return end
    if CharacterFrame and not CharacterFrame:IsShown() and ToggleCharacter then ToggleCharacter("PaperDollFrame") end
    C_Timer.After(0.15, function() if setsTab and setsTab:IsShown() then setsTab:Click() end end)
end
local setRows = {}

-- Buttons sitting just outside a window's right edge (side tabs like the character sheet's and the
-- profession window's), top to bottom. Found by position - they have no fixed names - in screen
-- pixels, so different scales don't throw it off. Frames we made ourselves (.uglyOwn) are skipped.
local function EdgeTabs(frame)
    local out = {}
    if not (frame and frame.GetRight) then return out end
    local fs = frame:GetEffectiveScale()
    local right, top, bottom = frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (right and top and bottom) then return out end
    right, top, bottom = right * fs, top * fs, bottom * fs
    local seen = {}
    local function scan(parent, depth)
        for _, c in ipairs({ parent:GetChildren() }) do
            -- some of the game's frames are off-limits to addons and error when touched: skip those
            local okF, forbidden = pcall(function() return c.IsForbidden and c:IsForbidden() end)
            if okF and not forbidden and not seen[c] and not c.uglyOwn then
                pcall(function()
                    if not c:IsShown() then return end
                    local s = c:GetEffectiveScale()
                    local l, t, w, h = c:GetLeft(), c:GetTop(), c:GetWidth(), c:GetHeight()
                    if l and t and w and h then
                        l, t, w, h = l * s, t * s, w * s, h * s
                        if l >= right - 20 * fs and l <= right + 30 * fs and t <= top + 6 * fs and t >= bottom
                            and w >= 18 * fs and w <= 70 * fs and h >= 18 * fs and h <= 70 * fs
                            and c.IsMouseEnabled and c:IsMouseEnabled() then
                            seen[c] = true
                            out[#out + 1] = c
                        end
                    end
                    if depth < 2 then scan(c, depth + 1) end
                end)
            end
        end
    end
    scan(frame, 1)
    scan(UIParent, 2)   -- only UIParent's own children
    pcall(table.sort, out, function(a, b) return (a:GetTop() or 0) * a:GetEffectiveScale() > (b:GetTop() or 0) * b:GetEffectiveScale() end)
    return out
end

local function PBtn(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

-- the panel sits right of the sheet, past its side tabs (portrait, reputation, skills...)
local function PlacePanel()
    local cf = CharacterFrame
    if not (P and cf and cf:GetRight()) then return end
    local fs = cf:GetEffectiveScale()
    local off = 4
    for _, t in ipairs(EdgeTabs(cf)) do
        local r = (t:GetRight() or 0) * t:GetEffectiveScale()
        off = math.max(off, (r - cf:GetRight() * fs) / fs + 6)
    end
    off = math.min(off, 120)   -- never shove it off into the distance
    P:ClearAllPoints()
    P:SetPoint("TOPLEFT", cf, "TOPRIGHT", off, 0)
    P:SetPoint("BOTTOMLEFT", cf, "BOTTOMRIGHT", off, 0)
end

local function Section(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(skinFont, 10, "OUTLINE")
    fs:SetText(text)
    fs.line = parent:CreateTexture(nil, "ARTWORK")
    fs.line:SetHeight(1)
    fs.line:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    fs.line:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
    return fs
end

local function Panel()
    if P or not CharacterFrame then return P end
    local cf = CharacterFrame
    P = CreateFrame("Frame", "UglyUIGearSets", cf)
    P.uglyOwn = true
    P:SetWidth(236)
    P:SetPoint("TOPLEFT", cf, "TOPRIGHT", 60, 0)        -- default: clear of the side tabs
    P:SetPoint("BOTTOMLEFT", cf, "BOTTOMRIGHT", 60, 0)
    P:SetFrameLevel(math.min(9000, cf:GetFrameLevel() + 500))
    P:EnableMouse(true)
    P:Hide()
    P.glow = P:CreateTexture(nil, "BACKGROUND", nil, -3)
    P.glow:SetTexture(ns.SOFT) P.glow:SetBlendMode("ADD")
    P.glow:SetPoint("TOPLEFT", -30, 30) P.glow:SetPoint("BOTTOMRIGHT", 30, -30)
    P.edge = P:CreateTexture(nil, "BACKGROUND", nil, -2) P.edge:SetAllPoints()
    P.bg = P:CreateTexture(nil, "BACKGROUND", nil, -1)
    P.bg:SetPoint("TOPLEFT", 2, -2) P.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    P.bg:SetColorTexture(0.025, 0.025, 0.04, 0.97)
    -- header bar
    P.head = P:CreateTexture(nil, "BORDER")
    P.head:SetPoint("TOPLEFT", 2, -2) P.head:SetPoint("TOPRIGHT", -2, -2) P.head:SetHeight(26)
    P.headLine = P:CreateTexture(nil, "ARTWORK")
    P.headLine:SetPoint("TOPLEFT", P.head, "BOTTOMLEFT") P.headLine:SetPoint("TOPRIGHT", P.head, "BOTTOMRIGHT")
    P.headLine:SetHeight(1)
    P.icon = P:CreateTexture(nil, "OVERLAY")
    P.icon:SetTexture("Interface\\Icons\\INV_Chest_Chain") P.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    P.icon:SetSize(18, 18) P.icon:SetPoint("LEFT", P.head, "LEFT", 6, 0)
    P.title = P:CreateFontString(nil, "OVERLAY")
    P.title:SetFont(skinFont, 13, "OUTLINE")
    P.title:SetPoint("LEFT", P.icon, "RIGHT", 6, 0)
    P.title:SetText("|cffff4fd8UGLY|r GEAR SETS")
    P.close = PBtn(P, 20, 18, "X", function() P:Hide() end, "Close")
    P.close:SetPoint("RIGHT", P.head, "RIGHT", -4, 0)
    -- your sets
    P.setsHead = Section(P, "YOUR SETS")
    P.setsHead:SetPoint("TOPLEFT", 10, -38)
    P.empty = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    P.empty:SetPoint("TOPLEFT", P.setsHead, "BOTTOMLEFT", 0, -8)
    P.empty:SetPoint("RIGHT", -10, 0)
    P.empty:SetJustifyH("LEFT")
    P.empty:SetText("No sets yet. Save what you're wearing, or let it pick your best gear for a spec.")
    P.save = PBtn(P, 216, 24, "+  Save what I'm wearing", function() StaticPopup_Show("UGLYUI_SAVE_GEARSET") end,
        "Saves every piece you have on under a name you pick.")
    -- auto picks
    P.autoHead = Section(P, "PICK MY BEST GEAR FOR")
    P.auto = {}
    for i, spec in ipairs(ns.GEAR_SPECS) do
        local label = (spec == "Restoration" or spec == "Holy" or spec == "Discipline") and (spec .. "  |cff88ccff(healing)|r") or spec
        P.auto[i] = PBtn(P, 216, 22, label, function() ns.AutoGearSet(spec) end,
            ("Looks through what you're wearing and carrying, picks the best piece for each slot for %s, "
            .. "and saves it as the \"%s\" set (replacing an older one). Asks first before using anything "
            .. "that isn't soulbound yet."):format(spec, spec))
    end
    -- footer
    P.footLine = P:CreateTexture(nil, "ARTWORK")
    P.footLine:SetHeight(1)
    P.footLine:SetPoint("BOTTOMLEFT", 10, 34) P.footLine:SetPoint("BOTTOMRIGHT", -10, 34)
    P.note = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    P.note:SetPoint("BOTTOMLEFT", 10, 10)
    P.note:SetPoint("RIGHT", -10, 0)
    P.note:SetJustifyH("LEFT")
    P.note:SetText("Click a set to put it on.\nIn a macro: |cffffffff/ugear Name|r")
    P:SetScript("OnShow", function()
        ns.Guard("Gear", PlacePanel)
        ns.Guard("Gear", SetsRefresh)
        if setsTab then setsTab:SetActive(true) end
    end)
    P:SetScript("OnHide", function() if setsTab then setsTab:SetActive(false) end end)
    return P
end

local function SetRow(i)
    local row = setRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, P)
    row:SetSize(216, 24)
    row.bg = row:CreateTexture(nil, "BACKGROUND") row.bg:SetAllPoints()
    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.check:SetSize(18, 18)
    row.check:SetPoint("LEFT", 2, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetPoint("RIGHT", -76, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    local hl = row:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.08)
    row.update = PBtn(row, 48, 18, "Update", nil, "Replace this set with what you're wearing now.")
    row.update:SetPoint("RIGHT", -24, 0)
    row.del = PBtn(row, 20, 18, "X", nil, "Delete this set (click twice).")
    row.del:SetPoint("RIGHT", -2, 0)
    row:SetScript("OnClick", function(self) EquipSet(self.set) end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.set.name, 1, 0.82, 0)
        for _, s in ipairs(SET_SLOTS) do
            local link = self.set.items[s]
            if link then
                local have = GetInventoryItemID("player", s) == ItemID(link)
                GameTooltip:AddLine((have and "|cff55ff55" or "|cffffffff") .. "  " .. link .. "|r")
            end
        end
        GameTooltip:AddLine("Click to put it on. Green = already wearing it.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    setRows[i] = row
    return row
end

SetsRefresh = function()
    if not (P and P:IsShown() and db) then return end
    local r, g, b = ns.BorderRGB()
    local lr, lg, lb = math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4)
    P.edge:SetColorTexture(r, g, b, 0.9)
    P.glow:SetVertexColor(r, g, b, 0.15)
    P.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    P.headLine:SetColorTexture(r, g, b, 0.9)
    P.footLine:SetColorTexture(r, g, b, 0.35)
    P.close.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    for _, h in ipairs({ P.setsHead, P.autoHead }) do
        h:SetTextColor(lr, lg, lb)
        h.line:SetColorTexture(r, g, b, 0.35)
    end
    local sets = MySets()
    local y = -54
    for i, set in ipairs(sets) do
        local row = SetRow(i)
        row.set = set
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 10, y)
        row.name:SetText(set.name)
        local on = Wearing(set)
        row.check:SetShown(on)
        row.name:SetTextColor(on and 0.4 or 1, on and 1 or 1, on and 0.4 or 1)
        row.bg:SetColorTexture(r * 0.12, g * 0.12, b * 0.12, 0.9)
        for _, btn in ipairs({ row.update, row.del }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
        row.del.armed = nil
        row.del.t:SetText("X")
        row.update:SetScript("OnClick", function() SaveSet(set.name) end)
        row.del:SetScript("OnClick", function(self)
            if not self.armed or GetTime() - self.armed > 3 then
                self.armed = GetTime()
                self.t:SetText("|cffff5555?|r")
                return
            end
            for k, s in ipairs(MySets()) do if s == set then table.remove(MySets(), k) break end end
            ns.P(("deleted gear set \"%s\"."):format(set.name))
            SetsRefresh()
        end)
        row:Show()
        y = y - 28
    end
    for i = #sets + 1, #setRows do setRows[i]:Hide() end
    P.empty:SetShown(#sets == 0)
    if #sets == 0 then y = y - 30 end
    P.save:ClearAllPoints()
    P.save:SetPoint("TOPLEFT", 10, y - 4)
    P.save.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
    P.autoHead:ClearAllPoints()
    P.autoHead:SetPoint("TOPLEFT", P.save, "BOTTOMLEFT", 0, -18)
    local anchor = P.autoHead
    for _, btn in ipairs(P.auto) do
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, anchor == P.autoHead and -8 or -4)
        btn.bg:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 1)
        anchor = btn
    end
end

-- open / close the equipment manager page of the character sheet
local function EMSidebarIndex()
    if type(PAPERDOLL_SIDEBARS) == "table" then
        for i, sb in ipairs(PAPERDOLL_SIDEBARS) do
            local f = type(sb) == "table" and sb.frame
            if type(f) == "string" and f:find("EquipmentManager") then return i end
        end
    end
    return 3
end
local function EMPane() return PaperDollFrame and PaperDollFrame.EquipmentManagerPane or _G.PaperDollEquipmentManagerPane end

local function ToggleEquipmentManager()
    if InCombatLockdown() and not (CharacterFrame and CharacterFrame:IsShown()) then return end
    if CharacterFrame and not CharacterFrame:IsShown() and ToggleCharacter then pcall(ToggleCharacter, "PaperDollFrame") end
    if PaperDollFrame and not PaperDollFrame:IsShown() and ToggleCharacter then pcall(ToggleCharacter, "PaperDollFrame") end
    local pane = EMPane()
    if pane and PaperDollFrame_SetSidebar then
        if pane:IsShown() then pcall(PaperDollFrame_SetSidebar, PaperDollFrame, 1)
        else pcall(PaperDollFrame_SetSidebar, PaperDollFrame, EMSidebarIndex()) end
    elseif _G.GearManagerDialog then
        _G.GearManagerDialog:SetShown(not _G.GearManagerDialog:IsShown())
    end
end
ns.ToggleEquipmentManager = ToggleEquipmentManager

-- "UGLY BEST GEAR": the spec buttons, tucked into the empty bottom of Blizzard's equipment manager page,
-- right above its "New Set" button
local strip

-- the pane's "New Set" button (found by its text, since it has no fixed name)
local function NewSetButton(pane)
    local label = PAPERDOLL_NEWEQUIPMENTSET or "New Set"
    local found
    local function scan(f, depth)
        if found or depth > 4 then return end
        for _, c in ipairs({ f:GetChildren() }) do
            local ok, hit = pcall(function()
                if c.uglyOwn then return false end
                if c.GetText and c:GetText() == label then return true end
                for _, rg in ipairs({ c:GetRegions() }) do
                    if rg.GetText and rg:GetText() == label then return true end
                end
            end)
            if ok and hit then found = c return end
            scan(c, depth + 1)
        end
    end
    pcall(scan, pane, 1)
    return found
end

local function PlaceStrip()
    local pane = EMPane()
    if not (strip and pane) then return end
    strip:ClearAllPoints()
    local nb = NewSetButton(pane)
    if nb and nb:IsShown() then
        strip:SetPoint("BOTTOMLEFT", nb, "TOPLEFT", -6, 6)
        strip:SetPoint("BOTTOMRIGHT", nb, "TOPRIGHT", 6, 6)
    else
        strip:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 8, 72)
        strip:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -24, 72)
    end
end

local function BestGearStrip()
    local pane = EMPane()
    if strip or not pane then return strip end
    strip = CreateFrame("Frame", "UglyUIBestGear", pane)
    strip.uglyOwn = true
    strip:SetHeight(38)
    strip:SetFrameLevel(math.min(9000, pane:GetFrameLevel() + 500))
    strip:EnableMouse(true)
    strip.edge = strip:CreateTexture(nil, "BACKGROUND", nil, -2) strip.edge:SetAllPoints()
    strip.bg = strip:CreateTexture(nil, "BACKGROUND", nil, -1)
    strip.bg:SetPoint("TOPLEFT", 1, -1) strip.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    strip.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    strip.title = strip:CreateFontString(nil, "OVERLAY")
    strip.title:SetFont(skinFont, 9, "OUTLINE")
    strip.title:SetPoint("TOPLEFT", 5, -4)
    strip.title:SetText("|cffff4fd8UGLY|r  BEST GEAR FOR")
    strip.btns = {}
    local n = #ns.GEAR_SPECS
    local SHORT = { Enhancement = "Enhance", Elemental = "Ele", Restoration = "Resto" }
    for i, spec in ipairs(ns.GEAR_SPECS) do
        local b = PBtn(strip, 10, 17, SHORT[spec] or spec, function() ns.AutoGearSet(spec) end,
            ("Puts on your best pieces for %s from what you're wearing and carrying, then saves them as the "
            .. "\"%s\" set here (replacing an older one). Asks first before putting on anything that isn't "
            .. "soulbound yet. Out of combat only."):format(spec, spec))
        strip.btns[i] = b
    end
    strip:SetScript("OnSizeChanged", function(self, w)
        local bw = ((w or self:GetWidth()) - 6 - (n - 1) * 3) / n
        for i, b in ipairs(self.btns) do
            b:SetWidth(bw)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 3 + (i - 1) * (bw + 3), 3)
        end
    end)
    strip:SetScript("OnShow", function() ns.Guard("Gear", PlaceStrip) end)
    pane:HookScript("OnShow", function() C_Timer.After(0, function() ns.Guard("Gear", PlaceStrip) end) end)
    PlaceStrip()
    return strip
end

local function PaintStrip()
    if not strip then return end
    local r, g, b = ns.BorderRGB()
    strip.edge:SetColorTexture(r, g, b, 0.8)
    for _, btn in ipairs(strip.btns) do btn.bg:SetColorTexture(r * 0.25, g * 0.25, b * 0.25, 1) end
    local w = strip:GetWidth()
    if w and w > 0 then strip:GetScript("OnSizeChanged")(strip, w) end
end

local SLOT_FRAMES = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist",
                      "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }

-- a colored edge around each item slot: the item's quality color, or the theme color when empty
local function SlotEdges(on)
    local r, g, b = ns.BorderRGB()
    for _, n in ipairs(SLOT_FRAMES) do
        local btn = _G["Character" .. n .. "Slot"]
        if btn then
            if not btn.uglyEdge then
                btn.uglyEdge = btn:CreateTexture(nil, "BACKGROUND", nil, -7)
                btn.uglyEdge:SetPoint("TOPLEFT", -2, 2)
                btn.uglyEdge:SetPoint("BOTTOMRIGHT", 2, -2)
                btn.uglyEdge.ugly = true
            end
            btn.uglyEdge:SetShown(on)
            if on then
                local q = btn.GetID and GetInventoryItemQuality("player", btn:GetID())
                local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
                if c and q > 1 then btn.uglyEdge:SetColorTexture(c.r, c.g, c.b, 1)
                else btn.uglyEdge:SetColorTexture(r * 0.5, g * 0.5, b * 0.5, 0.9) end
            end
        end
    end
end

local function StyleCharTabs()
    local cf = CharacterFrame
    if not cf then return end
    local sel = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(cf)
    for i = 1, 6 do
        local t = _G["CharacterFrameTab" .. i]
        if t then ns.StyleTab(t, sel == i) end
    end
    if setsTab then setsTab:SetActive(P and P:IsShown()) end
end

local charHooked = false
local function SkinCharacter()
    local cf = CharacterFrame
    if not (cf and db) then return end
    Panel()
    if not setsTab then
        -- a small button in the sheet's top-left corner (where the portrait used to be)
        local b = CreateFrame("Button", "UglyUIGearSetsTab", cf)
        b.uglyOwn = true
        b:SetSize(122, 22)
        b:RegisterForClicks("LeftButtonUp")
        b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -1) b.edge:SetAllPoints() b.edge.ugly = true
        b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg.ugly = true
        b.bg:SetPoint("TOPLEFT", 1, -1) b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetTexture("Interface\\Icons\\INV_Chest_Chain")
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 5, 0)
        b.text = b:CreateFontString(nil, "OVERLAY")
        b.text:SetFont(skinFont, 11, "OUTLINE")
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
        b.text:SetText("|cffff4fd8Ugly|r gear sets")
        local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.12)
        function b:SetActive(on)
            local r, g, bb = ns.BorderRGB()
            self.edge:SetColorTexture(r, g, bb, on and 1 or 0.6)
            self.bg:SetColorTexture(on and r * 0.3 or 0.04, on and g * 0.3 or 0.04, on and bb * 0.3 or 0.06, 0.95)
        end
        b:SetActive(false)
        setsTab = b
        setsTab:SetScript("OnClick", function()
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            if HasEM() and EMPane() then ToggleEquipmentManager() else P:SetShown(not P:IsShown()) end
        end)
        setsTab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Ugly gear sets", 1, 0.82, 0)
            GameTooltip:AddLine("Opens the equipment manager: save outfits (like questing and healing) and swap with one "
                .. "click, or let UglyUI pick your best gear for a spec.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        setsTab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- top-left corner, under the title bar, left of "Level 16 Shaman". The sheet's own header strip sits
    -- high up in the frame levels, so ours (and the panel) go well above it or they get drawn underneath
    local top = math.min(9000, cf:GetFrameLevel() + 500)
    setsTab:SetFrameLevel(top)
    if P then P:SetFrameLevel(top) end
    setsTab:ClearAllPoints()
    setsTab:SetPoint("TOPLEFT", cf, "TOPLEFT", 4, -27)
    setsTab:SetActive(P and P:IsShown())
    -- with the game's equipment manager the corner button isn't needed (its own tab opens it);
    -- it only shows as the way into UglyUI's fallback sets panel
    setsTab:SetShown(not (HasEM() and EMPane()))
    ns.Guard("Gear", PlacePanel)
    if HasEM() and BestGearStrip() then PaintStrip() end
    local on = db.gear.enabled and db.gear.charSkin
    if on then
        ns.SkinWindow(cf, P)
        -- the sheet's inner art (the classic parchment, the newer inset panels)
        for _, f in ipairs({ _G.PaperDollFrame, _G.CharacterFrameInset, _G.CharacterFrameInsetRight, cf.Inset, cf.InsetRight }) do
            if type(f) == "table" and f.GetRegions then
                for _, rg in ipairs({ f:GetRegions() }) do
                    if rg:GetObjectType() == "Texture" and not rg.ugly then
                        local layer = rg:GetDrawLayer()
                        if layer == "BACKGROUND" or layer == "BORDER" or layer == "ARTWORK" then rg:SetAlpha(0) end
                    end
                end
                if type(f.NineSlice) == "table" and f.NineSlice.SetAlpha then f.NineSlice:SetAlpha(0) end
                if type(f.Bg) == "table" and f.Bg.SetAlpha then f.Bg:SetAlpha(0) end
            end
        end
        StyleCharTabs()
    end
    SlotEdges(on)
    if not charHooked then
        charHooked = true
        cf:HookScript("OnShow", function() ns.Guard("Gear", SkinCharacter) end)
        if PanelTemplates_SetTab then
            hooksecurefunc("PanelTemplates_SetTab", function(frame)
                if frame == CharacterFrame and db and db.gear.enabled and db.gear.charSkin then ns.Guard("Gear", StyleCharTabs) end
            end)
        end
    end
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------
function ns.GearRefresh()
    wipe(statCache)
    SoonArrows()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1)
    if not (db and db.gear.enabled) then return end
    if event == "QUEST_COMPLETE" then
        C_Timer.After(0.2, function() ns.Guard("Gear", BestQuestReward) end)
    elseif event == "QUEST_FINISHED" then
        if questMark then questMark:Hide() end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        SoonArrows()
    elseif event == "SPELL_TEXT_UPDATE" then
        -- an "Equip:" line just loaded: whatever was read before may have missed it
        if not ev.textSoon then
            ev.textSoon = true
            C_Timer.After(0.5, function() ev.textSoon = nil wipe(statCache) SoonArrows() end)
        end
    elseif event == "ADDON_LOADED" then
        HookBags()
        if CharacterFrame and not charHooked then ns.Guard("Gear", SkinCharacter) end
    else
        if event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" then wipe(statCache) end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            SetsRefresh()
            if CharacterFrame and CharacterFrame:IsShown() then SlotEdges(db.gear.charSkin) end
        end
        if event == "PLAYER_ENTERING_WORLD" and CharacterFrame then ns.Guard("Gear", SkinCharacter) end
        HookBags()
        SoonArrows()
    end
end)

function M.init()
    db = ns.GetDB()
    db.gear.byClass = type(db.gear.byClass) == "table" and db.gear.byClass or {}
    db.gear.sets = type(db.gear.sets) == "table" and db.gear.sets or {}
    -- sets saved while they lived in the bags window move over
    if type(db.bags) == "table" and type(db.bags.gearSets) == "table" then
        for k, list in pairs(db.bags.gearSets) do
            if type(db.gear.sets[k]) ~= "table" or #db.gear.sets[k] == 0 then db.gear.sets[k] = list end
        end
        db.bags.gearSets = nil
    end
    Mine()
    if HasEM() and #MySets() > 0 and not db.gear.emNote then
        db.gear.emNote = true
        C_Timer.After(5, function()
            ns.P("gear sets now live in Blizzard's equipment manager (Ugly gear sets button). Your old UglyUI sets "
                .. "still work with /ugear - rebuild them there with the 'Pick my best gear for' buttons.")
        end)
    end
    -- /ugear Name = put on that set (works in macros, out of combat); /ugear = list your sets
    SLASH_UGLYUIGEAR1 = "/ugear"
    SlashCmdList.UGLYUIGEAR = function(msg)
        msg = msg and strtrim(msg) or ""
        if msg == "" then
            local names = {}
            if HasEM() and EM.GetEquipmentSetIDs then
                for _, sid in ipairs(EM.GetEquipmentSetIDs() or {}) do names[#names + 1] = (EM.GetEquipmentSetInfo(sid)) end
            end
            for _, set in ipairs(MySets()) do names[#names + 1] = set.name end
            ns.P(#names > 0 and ("gear sets: " .. table.concat(names, ", ")) or "no gear sets yet - open your character sheet and click Ugly gear sets (top left).")
            return
        end
        if HasEM() then
            local id = EM.GetEquipmentSetID(msg)
            if not id and EM.GetEquipmentSetIDs and EM.GetEquipmentSetInfo then
                for _, sid in ipairs(EM.GetEquipmentSetIDs() or {}) do
                    local nm = EM.GetEquipmentSetInfo(sid)
                    if nm and nm:lower() == msg:lower() then id = sid end
                end
            end
            if id then
                if InCombatLockdown() then ns.P("can't swap gear in combat.") return end
                EM.UseEquipmentSet(id)
                return
            end
        end
        local set = FindSet(msg)
        if set then EquipSet(set) else ns.P(("no gear set called \"%s\"."):format(msg)) end
    end
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "QUEST_COMPLETE",
                         "QUEST_FINISHED", "GET_ITEM_INFO_RECEIVED", "SPELL_TEXT_UPDATE", "ADDON_LOADED", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    HookTooltips()
    HookBags()
    if CharacterFrame then ns.Guard("Gear", SkinCharacter) end
end

function M.apply()
    db = ns.GetDB()
    Mine()
    ns.GearRefresh()
    if CharacterFrame then ns.Guard("Gear", SkinCharacter) end
    SetsRefresh()
end
