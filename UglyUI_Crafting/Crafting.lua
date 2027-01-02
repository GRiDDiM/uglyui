-- UglyUI - Ugly crafting (profession leveling helper)
-- Looks at the profession window you have open (any crafting profession, Cooking and First Aid too),
-- works out which recipe gets you skill points for the least, and gives you one big Craft button.
--
--   * Odds are the real skill-up formula: (grey - skill) / (grey - yellow). Orange is always a point.
--     The skill numbers come from a built-in table for the common leveling recipes (Leatherworking,
--     Cooking, First Aid) and are learned for everything else as you level (it notices the skill
--     a recipe changes color at).
--   * Cost = what the ingredients are worth (vendor sell value, or the buy price for vendor goods
--     like thread, salt and spices) minus what the thing you make sells back for, per expected point.
--   * It plans ahead through your whole bag: "24x Light Armor Kit, then 10x Embossed Leather Gloves
--     -> about skill 55", and "Craft all" only makes the first run, so it never keeps crafting
--     something after it stops being the best choice.
--   * If a cheap vendor buy (thread, salt, spices...) would unlock a cheaper route, it says so, and
--     buys it for you when you're at a vendor that sells it.
--   * Recipes you haven't learned say where the pattern comes from (the game's own text, or a
--     built-in list for Forever's new patterns, which the game doesn't describe).
--
--   * "Level to": type the skill you want (say 140) and it says exactly what to craft and what to buy to
--     get there - vendor goods and auction house materials (prices from the Treasurer) - and the list
--     comes back up at vendors and the auction house until you've bought it all.
--
-- Open it with the UglyUI crest next to each profession in your professions book, the
-- "Ugly crafting" tab above the profession tabs on the right of the profession window, /ugly craft, or the Crafting settings tab.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "craft",
    defaults = {
        enabled     = true,
        autoShow    = true,     -- (side panel only) show the helper whenever a profession window opens
        dock        = "tab",    -- "tab": an Ugly crafting tab on the profession window; "side": a panel beside it
        openTab     = false,    -- open profession windows straight on the Ugly crafting tab
        skin        = true,     -- profession window in your UglyUI theme
        includeBank = false,    -- count items in your bank too (they still need to be in your bags to craft)
        skipGreen   = false,    -- only suggest orange and yellow recipes
        countSell   = true,     -- take off what the crafted item sells back to a vendor for
        leftovers   = true,     -- at a vendor: apply your armor kits, then sell what you crafted
        buyHelp     = true,     -- suggest (and buy at a vendor) cheap vendor reagents
        maxBatch    = 20,       -- most "Craft all" makes in one go before it re-checks
        listSize    = 6,
        scale       = 1,
        tooltip     = true,     -- item tooltips: what it costs to craft, and what you'd make selling it
    },
}
ns.RegisterModule(M)

local TS = C_TradeSkillUI
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount

-- relativeDifficulty: 0 orange, 1 yellow, 2 green, 3 grey
local CHANCE = { [0] = 1, [1] = 0.75, [2] = 0.25, [3] = 0 }   -- only used when we don't know a recipe's numbers
local DIFF_COLOR = { [0] = { 1, 0.5, 0.25 }, [1] = { 1, 1, 0 }, [2] = { 0.25, 0.75, 0.25 }, [3] = { 0.5, 0.5, 0.5 } }
local DIFF_NAME = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }
local PER_CRAFT = 1   -- copper: a tiny "your time" cost per craft, so equal-cost recipes go to the surer one

-- Skill numbers (learn/orange, yellow, green, grey) for WoW Forever's common leveling recipes, from the
-- game data as published by metabot.gg (Nov 2026). Anything not listed is learned while you play. If a
-- number here disagrees with the color the game shows, the game wins and the entry is ignored.
local BANDS = {
    -- Leatherworking
    ["Light Armor Kit"] = { 1, 30, 45, 60 }, ["Light Leather"] = { 1, 20, 30, 40 }, ["Cured Light Hide"] = { 30, 50, 60, 70 },
    ["Handstitched Leather Boots"] = { 1, 40, 55, 70 }, ["Handstitched Leather Cloak"] = { 1, 40, 55, 70 },
    ["Handstitched Leather Belt"] = { 35, 55, 70, 85 }, ["Handstitched Leather Vest"] = { 1, 40, 55, 70 },
    ["Handstitched Leather Pants"] = { 25, 45, 60, 75 }, ["Rugged Leather Pants"] = { 30, 60, 75, 90 },
    ["Embossed Leather Gloves"] = { 50, 70, 85, 100 }, ["Embossed Leather Boots"] = { 60, 80, 95, 110 },
    ["Embossed Leather Vest"] = { 45, 65, 80, 95 }, ["Embossed Leather Pants"] = { 60, 80, 95, 110 },
    ["Embossed Leather Cloak"] = { 50, 70, 85, 100 }, ["Fine Leather Belt"] = { 65, 85, 100, 115 },
    ["Fine Leather Gloves"] = { 50, 80, 95, 110 }, ["Medium Armor Kit"] = { 70, 90, 98, 105 },
    ["Medium Leather"] = { 55, 75, 80, 85 }, ["Cured Medium Hide"] = { 70, 90, 98, 105 },
    ["Light Leather Pants"] = { 80, 100, 115, 130 }, ["Dark Leather Belt"] = { 105, 125, 138, 150 },
    ["Hillman's Belt"] = { 95, 125, 138, 150 }, ["Hillman's Shoulders"] = { 110, 130, 143, 155 },
    ["Hillman's Leather Gloves"] = { 125, 145, 158, 170 }, ["Heavy Leather"] = { 105, 125, 130, 135 },
    ["Cured Heavy Hide"] = { 115, 135, 140, 145 }, ["Heavy Armor Kit"] = { 125, 145, 155, 165 },
    ["Green Leather Belt"] = { 135, 155, 165, 175 }, ["Green Leather Armor"] = { 130, 150, 160, 170 },
    ["Barbaric Shoulders"] = { 150, 170, 180, 190 }, ["Barbaric Leggings"] = { 145, 165, 175, 185 },
    ["Barbaric Harness"] = { 165, 185, 195, 205 }, ["Guardian Gloves"] = { 165, 185, 195, 205 },
    ["Cured Thick Hide"] = { 155, 175, 175, 175 }, ["Thick Leather"] = { 155, 175, 178, 180 },
    ["Thick Armor Kit"] = { 175, 195, 205, 215 }, ["Nightscape Headband"] = { 180, 200, 210, 220 },
    ["Nightscape Pants"] = { 205, 225, 235, 245 }, ["Nightscape Boots"] = { 210, 230, 240, 250 },
    ["Faintly Glowing Leather"] = { 200, 200, 210, 220 }, ["Cured Rugged Hide"] = { 205, 225, 230, 235 },
    ["Rugged Armor Kit"] = { 205, 225, 235, 245 }, ["Volcanic Leggings"] = { 245, 265, 275, 285 },
    ["Scarlet Infiltrator's Bracers"] = { 250, 260, 283, 305 }, ["Gordok Ogre Suit"] = { 265, 285, 290, 295 },
    ["Wicked Leather Gauntlets"] = { 235, 255, 265, 275 }, ["Blue Suede Shoes"] = { 235, 255, 265, 275 },
    ["Runic Leather Headband"] = { 265, 285, 295, 305 }, ["Big Voodoo Pants"] = { 215, 230, 240, 250 },
    ["Tough Scorpid Leggings"] = { 220, 240, 250, 260 }, ["Tooled Leather Boots"] = { 240, 260, 270, 280 },
    -- Cooking
    ["Charred Wolf Meat"] = { 1, 45, 65, 85 }, ["Roasted Boar Meat"] = { 1, 45, 65, 85 }, ["Spiced Wolf Meat"] = { 10, 50, 70, 90 },
    ["Herb Baked Egg"] = { 5, 45, 65, 85 }, ["Brilliant Smallfish"] = { 1, 45, 65, 85 }, ["Slitherskin Mackerel"] = { 1, 45, 65, 85 },
    ["Basic Campfire"] = { 1, 25, 50, 75 }, ["Coyote Steak"] = { 50, 90, 110, 130 }, ["Boiled Clams"] = { 50, 90, 110, 130 },
    ["Goretusk Liver Pie"] = { 50, 90, 110, 130 }, ["Longjaw Mud Snapper"] = { 50, 90, 110, 130 },
    ["Rainbow Fin Albacore"] = { 50, 90, 110, 130 }, ["Smoked Bear Meat"] = { 40, 80, 100, 120 },
    ["Crab Cake"] = { 75, 115, 135, 155 }, ["Westfall Stew"] = { 75, 115, 135, 155 }, ["Crocolisk Steak"] = { 80, 120, 140, 160 },
    ["Smoked Sagefish"] = { 80, 120, 140, 160 }, ["Dig Rat Stew"] = { 90, 130, 150, 170 },
    ["Redridge Goulash"] = { 100, 135, 155, 175 }, ["Bristle Whisker Catfish"] = { 100, 140, 160, 180 },
    ["Goblin Deviled Clams"] = { 125, 165, 185, 205 }, ["Hot Lion Chops"] = { 125, 175, 195, 215 },
    ["Curiously Tasty Omelet"] = { 130, 170, 190, 210 }, ["Rockscale Cod"] = { 175, 190, 210, 230 },
    ["Mithril Head Trout"] = { 175, 215, 235, 255 }, ["Plain Ol' Paletusk"] = { 185, 200, 215, 230 },
    ["Raging Raptor Ribs"] = { 180, 280, 295, 310 }, ["Spotted Yellowtail"] = { 225, 265, 285, 305 },
    ["Monster Omelet"] = { 225, 265, 285, 305 }, ["Tender Wolf Steak"] = { 225, 265, 285, 305 },
    -- First Aid (bandages, poultices, potions and the rest moved here in Forever)
    ["First Aid Kit"] = { 1, 20, 23, 25 }, ["Linen Bandage"] = { 1, 30, 45, 60 }, ["Heavy Linen Bandage"] = { 35, 50, 75, 100 },
    ["Minor Healing Potion"] = { 40, 55, 75, 95 }, ["Anti-Venom"] = { 65, 80, 115, 150 }, ["Wool Bandage"] = { 65, 80, 115, 150 },
    ["Lesser Healing Potion"] = { 70, 85, 105, 125 }, ["Simple Poultice"] = { 75, 90, 125, 160 },
    ["Heavy Wool Bandage"] = { 100, 115, 150, 185 }, ["Woolen Tourniquet"] = { 105, 120, 155, 190 },
    ["Healing Potion"] = { 120, 135, 155, 175 }, ["Strong Anti-Venom"] = { 130, 130, 165, 200 },
    ["Silk Bandage"] = { 135, 150, 180, 210 }, ["Clever Poultice"] = { 140, 160, 190, 220 }, ["Toxin Study"] = { 140, 140, 143, 145 },
    ["Greater Healing Potion"] = { 155, 175, 195, 215 }, ["Heavy Silk Bandage"] = { 180, 180, 210, 240 },
    ["Leather Tourniquet"] = { 200, 220, 250, 280 }, ["Mageweave Bandage"] = { 210, 210, 240, 270 },
    ["Superior Poultice"] = { 210, 225, 255, 285 }, ["Potent Anti-Venom"] = { 215, 230, 260, 290 },
    ["Superior Healing Potion"] = { 215, 230, 250, 270 }, ["Heavy Mageweave Bandage"] = { 225, 240, 270, 300 },
    ["Runecloth Bandage"] = { 245, 260, 290, 320 }, ["Surgical Tourniquet"] = { 265, 280, 310, 340 },
    ["Heavy Runecloth Bandage"] = { 275, 290, 320, 350 }, ["Major Healing Potion"] = { 275, 290, 310, 330 },
    ["Powerful Poultice"] = { 280, 295, 325, 355 }, ["Crystal Infused Bandage"] = { 285, 300, 330, 360 },
    ["Dense Runecloth Bandage"] = { 300, 315, 328, 340 }, ["Powerful Anti-Venom"] = { 300, 300, 330, 360 },
}

-- Where Forever's new patterns come from - the game gives no source text for them. Checked against
-- Forever's own item / NPC data (vendor lists and boss drop tables, Dec 2026) - not retail/classic
-- Wowhead. Only the Belt, Gloves, Boots, Hood, Tunic and Kilt/Leggings/Legguards patterns are sold by the
-- leatherworking supply vendors (30 Merchant's Favor); the Armor, Pants and Helm patterns are dungeon
-- drops only. id = the pattern's item ID. A vendor you actually open overrides this (db.craft.sold).
local FAVOR_VENDOR = { Alliance = "Daniel Stitchsong, Redridge Mountains", Horde = "Pawani, The Barrens" }
local SOURCES = {
    -- Brawler's
    ["Brawler's Leather Belt"]      = { id = 252765, favor = 30 },
    ["Brawler's Leather Gloves"]    = { id = 252777, favor = 30, drop = "Deadmines / Ragefire Chasm" },
    ["Brawler's Leather Boots"]     = { id = 252786, favor = 30 },
    ["Brawler's Leather Armor"]     = { id = 252771, drop = "Deadmines / Wailing Caverns / Ragefire Chasm" },
    ["Brawler's Leather Pants"]     = { id = 252792, drop = "Deadmines / Wailing Caverns / Shadowfang Keep" },
    ["Brawler's Leather Hood"]      = { id = 252798, favor = 30, drop = "Wailing Caverns" },
    ["Brawler's Leather Helm"]      = { id = 252814, drop = "Blackfathom Deeps" },
    ["Brawler's Leather Tunic"]     = { id = 252805, favor = 30 },
    ["Brawler's Leather Legguards"] = { id = 252820, favor = 30, drop = "Stockade / Blackfathom Deeps" },
    -- Defender's
    ["Defender's Leather Belt"]     = { id = 252767, favor = 30 },
    ["Defender's Leather Gloves"]   = { id = 252779, favor = 30, drop = "Deadmines / Wailing Caverns" },
    ["Defender's Leather Boots"]    = { id = 252788, favor = 30 },
    ["Defender's Leather Armor"]    = { id = 252773, drop = "Deadmines / Wailing Caverns / Shadowfang Keep / Ragefire Chasm" },
    ["Defender's Leather Pants"]    = { id = 252794, drop = "Deadmines / Shadowfang Keep / Wailing Caverns" },
    ["Defender's Leather Hood"]     = { id = 252800, favor = 30, drop = "Blackfathom Deeps / Wailing Caverns" },
    ["Defender's Leather Tunic"]    = { id = 252807, favor = 30 },
    ["Defender's Leather Kilt"]     = { id = 252822, favor = 30, drop = "Stockade" },
    -- Dec 21 2026: missing before, so the helper said "trainer". Rare boss drop (about 1%); also on the auction house.
    ["Defender's Leather Helm"]     = { id = 252816, drop = "Stockade / Blackfathom Deeps / Razorfen Kraul / Gnomeregan / Scarlet Monastery Graveyard (rare boss drop)" },
    -- same tier, not confirmed yet which dungeons (no pattern ID either, so no auction price)
    ["Trapper's Leather Helm"]      = { drop = "a level 25-35 dungeon boss (not confirmed which)" },
    ["Totemic Leather Helm"]        = { drop = "a level 25-35 dungeon boss (not confirmed which)" },
    -- Stormrider's
    ["Stormrider's Leather Belt"]   = { id = 252769, favor = 30 },
    ["Stormrider's Leather Gloves"] = { id = 252781, favor = 30, drop = "Deadmines / Shadowfang Keep" },
    ["Stormrider's Leather Boots"]  = { id = 252790, favor = 30 },
    ["Stormrider's Leather Armor"]  = { id = 252775, drop = "Deadmines / Wailing Caverns / Ragefire Chasm" },
    ["Stormrider's Leather Pants"]  = { id = 252796, drop = "Wailing Caverns / Shadowfang Keep" },
    ["Stormrider's Leather Hood"]   = { id = 252802, favor = 30, drop = "Blackfathom Deeps" },
    ["Stormrider's Leather Helm"]   = { id = 252818, drop = "Blackfathom Deeps" },
    ["Stormrider's Leather Tunic"]  = { id = 252809, favor = 30 },
    ["Stormrider's Leather Kilt"]   = { id = 252824, favor = 30, drop = "Razorfen Kraul / Blackfathom Deeps" },
    -- Totemic
    ["Totemic Leather Belt"]        = { id = 252768, favor = 30 },
    ["Totemic Leather Gloves"]      = { id = 252780, favor = 30, drop = "Deadmines / Ragefire Chasm" },
    ["Totemic Leather Boots"]       = { id = 252789, favor = 30 },
    ["Totemic Leather Armor"]       = { id = 252774, drop = "Deadmines / Wailing Caverns / Shadowfang Keep / Ragefire Chasm" },
    ["Totemic Leather Pants"]       = { id = 252795, drop = "Wailing Caverns" },
    ["Totemic Leather Hood"]        = { id = 252801, favor = 30, drop = "Wailing Caverns / Shadowfang Keep" },
    ["Totemic Leather Tunic"]       = { id = 252808, favor = 30 },
    ["Totemic Leather Leggings"]    = { id = 252823, favor = 30, drop = "Blackfathom Deeps" },
    -- Trapper's
    ["Trapper's Leather Belt"]      = { id = 252766, favor = 30 },
    ["Trapper's Leather Gloves"]    = { id = 252778, favor = 30, drop = "Deadmines" },
    ["Trapper's Leather Boots"]     = { id = 252787, favor = 30 },
    ["Trapper's Leather Armor"]     = { id = 252772, drop = "Deadmines / Wailing Caverns / Shadowfang Keep / Ragefire Chasm" },
    ["Trapper's Leather Pants"]     = { id = 252793, drop = "Deadmines / Wailing Caverns / Shadowfang Keep" },
    ["Trapper's Leather Hood"]      = { id = 252799, favor = 30, drop = "Deadmines / Shadowfang Keep / Blackfathom Deeps / Wailing Caverns" },
    ["Trapper's Leather Tunic"]     = { id = 252806, favor = 30 },
    ["Trapper's Leather Legguards"] = { id = 252821, favor = 30, drop = "Blackfathom Deeps" },
    -- Wisdom's
    ["Wisdom's Leather Belt"]       = { id = 252770, favor = 30 },
    ["Wisdom's Leather Gloves"]     = { id = 252782, favor = 30, drop = "Wailing Caverns" },
    ["Wisdom's Leather Boots"]      = { id = 252791, favor = 30 },
    ["Wisdom's Leather Armor"]      = { id = 252776, drop = "Deadmines / Wailing Caverns / Ragefire Chasm" },
    ["Wisdom's Leather Pants"]      = { id = 252797, drop = "Wailing Caverns" },
    ["Wisdom's Leather Hood"]       = { id = 252803, favor = 30, drop = "Shadowfang Keep / Blackfathom Deeps / Wailing Caverns" },
    ["Wisdom's Leather Helm"]       = { id = 252819, drop = "Stockade" },
    ["Wisdom's Leather Tunic"]      = { id = 252810, favor = 30 },
    ["Wisdom's Leather Leggings"]   = { id = 252825, favor = 30, drop = "Stockade / Blackfathom Deeps" },
}
local RECIPE_PREFIXES = { "Pattern: ", "Recipe: ", "Plans: ", "Formula: ", "Schematic: ", "Design: ", "Manual: " }
local function StripRecipePrefix(name)
    if type(name) ~= "string" then return nil end
    for _, p in ipairs(RECIPE_PREFIXES) do
        if name:sub(1, #p) == p then return name:sub(#p + 1) end
    end
end

local function BuiltInSource(name)
    if not name then return nil end
    local parts = {}
    -- seen for sale in game: that's the truth, whatever our list says
    local seen = db and db.craft.sold and db.craft.sold[name]
    if type(seen) == "table" and seen.vendor then
        parts[#parts + 1] = "vendor: " .. seen.vendor .. (seen.zone and seen.zone ~= "" and (", " .. seen.zone) or "")
            .. (seen.favor and (" - %d Merchant's Favor"):format(seen.favor) or "")
    end
    local s = SOURCES[name]
    local faction = UnitFactionGroup and UnitFactionGroup("player") or "Alliance"
    if s and s.favor and #parts == 0 then
        parts[#parts + 1] = ("vendor: %s - %d Merchant's Favor"):format(FAVOR_VENDOR[faction] or FAVOR_VENDOR.Alliance, s.favor)
    end
    if s and s.drop then parts[#parts + 1] = "dungeon drop: " .. s.drop end
    -- everything else: the Forever recipe data in Sources.lua
    local g = not s and ns.CRAFT_SOURCES and ns.CRAFT_SOURCES[name]
    if g then
        if g.v and #parts == 0 then
            local mine, f = {}, faction == "Horde" and "H" or "A"
            for _, v in ipairs(g.v) do
                local fac, who, zone = v:match("^(%a+)|([^|]*)|(.*)$")
                if fac and fac:find(f) and #mine < 2 then mine[#mine + 1] = who .. (zone ~= "" and (" (" .. zone .. ")") or "") end
            end
            if #mine > 0 then parts[#parts + 1] = "vendor: " .. table.concat(mine, " or ")
            else parts[#parts + 1] = "vendor (other faction only)" end
        end
        if g.d then parts[#parts + 1] = "drop: " .. g.d end
        if g.w then parts[#parts + 1] = "world drop (random creatures)" end
        if g.q then parts[#parts + 1] = "quest reward: " .. g.q end
        if g.o then parts[#parts + 1] = "found in: " .. g.o end
        if #parts == 0 then parts[#parts + 1] = "pattern exists, source unknown" end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "; ")
end

-- Trade goods vendors sell (threads, salt, spices, dyes, vials, flux, water/milk). Their real cost is the
-- buy price, which is learned whenever you open a vendor; until then it's estimated as 4x the sell price.
local VENDOR_GOODS = {
    [2320] = true, [2321] = true, [4291] = true, [8343] = true, [14341] = true,             -- threads
    [4289] = true,                                                                            -- salt
    [2678] = true, [2692] = true, [3713] = true, [159] = true, [1179] = true,                -- spices, water, milk
    [2324] = true, [2604] = true, [2325] = true, [6260] = true, [4340] = true, [6261] = true, -- bleach, dyes
    [2880] = true, [3466] = true, [3371] = true, [3372] = true, [8925] = true, [18256] = true, -- flux, vials
    [4399] = true, [4400] = true,                                                              -- stocks
}

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
local function Money(c)
    c = math.floor(c + 0.5)
    if c <= 0 then return "free" end
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if cp > 0 and g == 0 then out[#out + 1] = cp .. "|cffeda55fc|r" end
    return table.concat(out, " ")
end

-- Item names load from the server on demand. Until one arrives we show "loading..." (never the raw ID),
-- note the ID, and redraw when GET_ITEM_INFO_RECEIVED says it's here (see Events).
local waitingItems = {}   -- itemID -> true while we're waiting for its name
local function ItemNameOrNil(id)
    if not id then return nil end
    local name = GII and GII(id)
    if name then waitingItems[id] = nil return name end
    if not waitingItems[id] then
        waitingItems[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return nil
end
local function ItemName(id)
    return ItemNameOrNil(id) or "|cff999999loading...|r"
end

local function SellPrice(id)
    if not GII then return 0 end
    local price = select(11, GII(id))
    return tonumber(price) or 0
end

local function IsVendor(id) return (db.craft.vendor[id] ~= nil) or VENDOR_GOODS[id] or false end

-- what using up one of this item costs you
local function Price(id)
    local v = db.craft.vendor[id]
    if v then return v end
    if VENDOR_GOODS[id] then return SellPrice(id) * 4 end
    -- with auction prices from the Treasurer: what you'd get selling it there (after the 5% cut)
    if ns.AHPrice then
        local p, _, stale = ns.AHPrice(id)
        if p and not stale then return math.max(SellPrice(id), p * 0.95) end
    end
    return SellPrice(id)
end

local function Have(id)
    local ok, n = pcall(GetCount, id, db.craft.includeBank)
    return ok and tonumber(n) or 0
end

local OpenProfession   -- defined below

-- the pattern / recipe item that teaches a recipe, when we know it: our list, or one seen at a vendor
local function PatternID(name)
    local s = SOURCES[name]
    if s and s.id then return s.id end
    local g = ns.CRAFT_SOURCES and ns.CRAFT_SOURCES[name]
    if g and g[1] then return g[1] end
    return db and db.craft.patternIDs and db.craft.patternIDs[name]
end

-- Can you get it on the auction house? The last price the Treasurer saw there (its AH scans now note
-- recipes too), or - when there's no price yet - whether the pattern can be traded at all.
local AH_FRESH = 7 * 24 * 3600
local function AHInfo(name)
    local pid = PatternID(name)
    if not pid then return nil end
    if ns.AHPrice then
        local p, age = ns.AHPrice(pid)
        if p and age and age < AH_FRESH then
            local ago = age < 3600 and "within the hour" or age < 86400 and (math.floor(age / 3600) .. "h ago")
                or (math.floor(age / 86400) .. "d ago")
            return ("auction house: ~%s (seen %s)"):format(Money(p), ago)
        end
    end
    local itemName = ItemNameOrNil(pid)                 -- loads it if needed; the helper redraws when it's in
    if not itemName then return nil end
    local bind = select(14, GII(pid))
    if bind == 1 then return nil end                    -- soulbound when picked up: never on the AH
    return "auction house: check it - this pattern can be traded"
end

-- where an unlearned recipe comes from: the game's text if it has any, else our list - plus the AH
local function RecipeSource(id, name)
    local src
    if TS and TS.GetRecipeSourceText then
        local ok, txt = pcall(TS.GetRecipeSourceText, id)
        if ok and type(txt) == "string" and txt:gsub("%s", "") ~= "" then
            src = (txt:gsub("|n", " "):gsub("\n", " "))
        end
    end
    src = src or BuiltInSource(name)
    if not src and ns.CRAFT_SOURCES and not PatternID(name) then
        -- not in our lists: that used to say "trainer", but our data has gaps (it called the Defender's Leather Helm
        -- pattern, a dungeon drop, a trainer recipe). Say what we actually know.
        local prof = OpenProfession and OpenProfession()
        src = "not in our list - check your " .. (prof or "profession") .. " trainer, or it may be a drop or vendor pattern"
    end
    local ah = AHInfo(name)
    if ah then src = src and (src .. "; " .. ah) or ah end
    return src
end

-- which profession is open, as text + skill numbers
function OpenProfession()
    if not TS then return nil end
    for _, fn in ipairs({ "GetChildProfessionInfo", "GetBaseProfessionInfo" }) do
        if TS[fn] then
            local ok, info = pcall(TS[fn])
            if ok and type(info) == "table" and info.professionName and info.professionName ~= "" then
                return info.professionName, info.skillLevel, info.maxSkillLevel
            end
        end
    end
    if TS.GetTradeSkillLine then
        local ok, _, name, rank, maxRank = pcall(TS.GetTradeSkillLine)
        if ok and name then return name, rank, maxRank end
    end
end

-- the color a recipe has at skill s, given its numbers
local function ColorAt(b, s)
    if s < b[2] then return 0 elseif s < b[3] then return 1 elseif s < b[4] then return 2 end
    return 3
end

-- the real skill-up odds at skill s
local function ChanceAt(b, s)
    local c = ColorAt(b, s)
    if c == 0 then return 1 elseif c == 3 then return 0 end
    local span = b[4] - b[2]
    if span <= 0 then return 0 end
    return math.max(0.02, math.min(1, (b[4] - s) / span))
end

-- Watch recipes change color as your skill goes up, and remember the skill it happened at.
-- (Only when we saw it at the skill right before, so the number is exact.)
local function Learn(id, diff, rank)
    if not rank then return end
    local seen = db.craft.seen[id]
    if seen and seen.d ~= diff and diff > seen.d and rank > seen.s and rank - seen.s <= 2 then
        local l = db.craft.learned[id] or {}
        if diff >= 1 and seen.d < 1 then l.y = rank end
        if diff >= 2 and seen.d < 2 then l.g = rank end
        if diff >= 3 then l.x = rank end
        db.craft.learned[id] = l
    end
    db.craft.seen[id] = { d = diff, s = rank }
end

-- best known yellow/green/grey numbers for a recipe, or nil. Checked against the color the game shows.
local function Bands(id, name, diff, rank)
    if not rank then return nil end
    local t = BANDS[name]
    local l = db.craft.learned[id]
    local y = (l and l.y) or (t and t[2])
    local g = (l and l.g) or (t and t[3])
    local x = (l and l.x) or (t and t[4])
    -- fill one gap from the other two (bands are usually even)
    if y and g and not x then x = g + (g - y) end
    if g and x and not y then y = g - (x - g) end
    if not (y and g and x) then return nil end
    local b = { 0, y, g, x }
    if ColorAt(b, rank) ~= diff then return nil end   -- the game disagrees; trust the game
    return b
end

-- cost per expected skill point (lower is better)
local function Score(net, chance)
    if chance <= 0 then return math.huge end
    return (math.max(net, 0) + PER_CRAFT) / chance
end

-- every learned recipe, with what it needs and how much of it you have. Returns the ones that still
-- give points, plus a map of item -> the recipes that make it (grey ones too), for "make this first".
local function Scan(rank)
    local results, makers, unlearned, upgrades = {}, {}, {}, {}
    if not (TS and TS.GetAllRecipeIDs and TS.GetRecipeInfo and TS.GetRecipeSchematic) then return results, makers, unlearned, upgrades end
    local ok, ids = pcall(TS.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return results, makers, unlearned, upgrades end
    for _, id in ipairs(ids) do
        local okI, info = pcall(TS.GetRecipeInfo, id)
        if okI and info and not info.disabled and not info.isRecraft and not info.isDummyRecipe
            and not info.isGatheringRecipe and not info.isSalvageRecipe then
            local diff = info.relativeDifficulty or 3
            local name = info.name or "?"
            local learned = info.learned
            local learnAt = BANDS[name] and BANDS[name][1]
            -- recipes you don't know yet: only ones you're high enough to learn (when we know the skill)
            local skip = not learned and learnAt and rank and rank < learnAt
            if learned then Learn(id, diff, rank) end
            if not skip then
            local bands = Bands(id, name, diff, rank)
            local chance = bands and ChanceAt(bands, rank) or (CHANCE[diff] or 0)
            if info.canSkillUp == false then chance = 0 end
            local okS, sch = pcall(TS.GetRecipeSchematic, id, false)
            if okS and sch and sch.reagentSlotSchematics then
                local need, cost, canMake, missing = {}, 0, math.huge, {}
                local potential, allBuyable = math.huge, true
                for _, slot in ipairs(sch.reagentSlotSchematics) do
                    local basic = slot.reagentType == 1 or slot.required
                    if basic and slot.quantityRequired and slot.quantityRequired > 0 and slot.reagents and slot.reagents[1] then
                        -- a slot can accept several items (e.g. different leathers); use whichever you have most of
                        local bestID, bestHave = nil, -1
                        for _, r in ipairs(slot.reagents) do
                            local rid = r.itemID or (r.reagent and r.reagent.itemID)
                            if rid then
                                local h = Have(rid)
                                if h > bestHave then bestID, bestHave = rid, h end
                            end
                        end
                        if bestID then
                            local q = slot.quantityRequired
                            local vend = IsVendor(bestID)
                            local price = Price(bestID)
                            need[#need + 1] = { id = bestID, qty = q, have = bestHave, vendor = vend, price = price }
                            cost = cost + price * q
                            canMake = math.min(canMake, math.floor(bestHave / q))
                            if not vend then potential = math.min(potential, math.floor(bestHave / q)) end
                            if bestHave < q then
                                missing[#missing + 1] = { id = bestID, qty = q - bestHave }
                                if not vend then allBuyable = false end
                            end
                        end
                    end
                end
                if canMake == math.huge then canMake = 0 end
                -- what the result sells back for
                local out = sch.outputItemID
                local outQty = math.max(1, tonumber(sch.quantityMin) or 1)
                local outValue = out and SellPrice(out) * outQty or 0
                local back = db.craft.countSell and outValue or 0
                local ups = tonumber(info.numSkillUps) or 1
                if ups < 1 then ups = 1 end
                local r = {
                    id = id, name = name, icon = info.icon or sch.icon, diff = diff, bands = bands,
                    chance = chance, ups = ups, cost = cost, back = back, net = cost - back,
                    score = Score(cost - back, chance * ups), canMake = canMake, potential = potential,
                    allBuyable = allBuyable, need = need, missing = missing, link = info.hyperlink,
                    out = out, outQty = outQty, outValue = outValue,
                }
                if not learned then r.source = RecipeSource(id, name) end
                -- would the thing it makes be a gear upgrade for you? (any color, learned or not)
                if out and ns.GearCompare and GII then
                    local outLink = select(2, GII(out))
                    if outLink then
                        local status, pct = ns.GearCompare(outLink)
                        if status == "upgrade" then
                            r.upPct, r.outLink, r.learned = pct, outLink, learned
                            upgrades[#upgrades + 1] = r
                        end
                    end
                end
                if not learned then
                    if chance > 0 then
                        r.learnKnown = learnAt ~= nil
                        unlearned[#unlearned + 1] = r
                    end
                else
                    if chance > 0 then results[#results + 1] = r end
                    if out then db.craft.made[out] = true end
                    for _, n in ipairs(need) do db.craft.reagents[n.id] = true end
                    if out and #need > 0 then
                        makers[out] = makers[out] or {}
                        table.insert(makers[out], r)
                    end
                end
            end
            end
        end
    end
    return results, makers, unlearned, upgrades
end

local function Better(a, b)
    if math.abs(a.score - b.score) > 0.5 then return a.score < b.score end
    if a.chance ~= b.chance then return a.chance > b.chance end
    if a.net ~= b.net then return a.net < b.net end
    return a.canMake > b.canMake
end

local function Allowed(r, color)
    return not (db.craft.skipGreen and (color or r.diff) >= 2)
end

local function OddsAt(r, s)
    if r.bands then return ChanceAt(r.bands, s), ColorAt(r.bands, s) end
    return r.chance, r.diff
end

-- Can we make r right now, if needed by first crafting its missing ingredients from other recipes?
-- Returns the extra crafts needed ({ {maker, count}, ... }) and the leftover inventory, or nil.
local function ChainFor(r, inv, makers, s)
    local tmp, steps = {}, {}
    local function get(id) local v = tmp[id] if v == nil then v = inv[id] or 0 end return v end
    for _, n in ipairs(r.need) do
        local short = n.qty - get(n.id)
        if short > 0 then
            local done = false
            for _, m in ipairs(makers[n.id] or {}) do
                if m ~= r then
                    local k = math.ceil(short / m.outQty)
                    local ok = true
                    for _, mn in ipairs(m.need) do if get(mn.id) < mn.qty * k then ok = false break end end
                    if ok then
                        for _, mn in ipairs(m.need) do tmp[mn.id] = get(mn.id) - mn.qty * k end
                        tmp[n.id] = get(n.id) + m.outQty * k
                        steps[#steps + 1] = { m = m, k = k }
                        done = true
                        break
                    end
                end
            end
            if not done then return nil end
        end
    end
    -- the target's own ingredients, after the extra crafts
    for _, n in ipairs(r.need) do if get(n.id) < n.qty then return nil end end
    return steps, tmp
end

-- Play it forward: keep crafting the best thing your bags allow - including "make the ingredient first"
-- - with the odds dropping as you level, and see where you end up.
-- Returns the steps in order ({ r, n, chainFor }) and the final skill.
local function Simulate(list, makers, rank, cap)
    local inv = {}
    local function addNeeds(r) for _, n in ipairs(r.need) do inv[n.id] = n.have end end
    for _, r in ipairs(list) do addNeeds(r) end
    for _, ms in pairs(makers) do for _, m in ipairs(ms) do addNeeds(m) end end
    local s, steps, count = rank, {}, 0
    cap = (cap and cap > 0) and cap or 1e9
    local function push(r, n, chainFor)
        local last = steps[#steps]
        if last and last.r == r and last.chainFor == chainFor then last.n = last.n + n
        else steps[#steps + 1] = { r = r, n = n, chainFor = chainFor } end
    end
    while count < 600 and s < cap do
        count = count + 1
        local best, bestScore, bestChance, bestChain
        for _, r in ipairs(list) do
            local c, color = OddsAt(r, s)
            if c > 0 and Allowed(r, color) then
                local direct = true
                for _, n in ipairs(r.need) do if (inv[n.id] or 0) < n.qty then direct = false break end end
                local chain, net, pts = nil, r.net, c * r.ups
                if not direct then
                    chain = ChainFor(r, inv, makers, s)
                    if chain then
                        -- the ingredient now costs what its own materials are worth, not its sell price
                        for _, st in ipairs(chain) do
                            local mc = OddsAt(st.m, s)
                            local used = 0
                            for _, n in ipairs(r.need) do if n.id == st.m.out then used = n.price * math.min(n.qty, st.m.outQty * st.k) end end
                            net = net - used + st.m.cost * st.k
                            if mc > 0 then pts = pts + mc * st.m.ups * st.k end
                        end
                    end
                end
                if direct or chain then
                    local sc = Score(net, pts)
                    if not best or sc < bestScore - 0.5 or (math.abs(sc - bestScore) <= 0.5 and c > bestChance) then
                        best, bestScore, bestChance, bestChain = r, sc, c, chain
                    end
                end
            end
        end
        if not best then break end
        if bestChain then
            for _, st in ipairs(bestChain) do
                for _, mn in ipairs(st.m.need) do inv[mn.id] = (inv[mn.id] or 0) - mn.qty * st.k end
                inv[st.m.out] = (inv[st.m.out] or 0) + st.m.outQty * st.k
                local mc = OddsAt(st.m, s)
                s = math.min(cap, s + mc * st.m.ups * st.k)
                push(st.m, st.k, best)
            end
        end
        for _, n in ipairs(best.need) do inv[n.id] = (inv[n.id] or 0) - n.qty end
        if best.out then inv[best.out] = (inv[best.out] or 0) + best.outQty end   -- what you make lands in your bags
        s = math.min(cap, s + bestChance * best.ups)
        push(best, 1, nil)
    end
    return steps, s
end

-- the best thing to buy from a vendor, if it would make leveling cheaper (or possible)
local function BuyIdea(all, pick)
    if not db.craft.buyHelp then return nil end
    local batch = db.craft.maxBatch or 20
    local best
    for _, r in ipairs(all) do
        if Allowed(r) and r.allBuyable and r.potential > r.canMake and r.canMake < batch then
            local target = math.min(r.potential, batch)
            if target > r.canMake and (not pick or r == pick or r.score < pick.score - 0.5) then
                if not best or Better(r, best) then best = r end
            end
        end
    end
    if not best then return nil end
    local target = math.min(best.potential, batch)
    local items, total = {}, 0
    for _, n in ipairs(best.need) do
        if n.vendor then
            local want = n.qty * target - n.have
            if want > 0 then
                items[#items + 1] = { id = n.id, qty = want, price = n.price }
                total = total + want * n.price
            end
        end
    end
    if #items == 0 then return nil end
    return { r = best, crafts = target, items = items, total = total }
end

-- a recipe you haven't learned yet that would level you clearly cheaper than what you can do now
local function TrainIdea(unlearned, current)
    local best
    local bar = current and (current.score * 0.8 - 1) or math.huge
    for _, r in ipairs(unlearned) do
        local makeable = r.canMake > 0 or (r.allBuyable and r.potential > 0)
        if Allowed(r) and makeable and r.score < bar and (not best or Better(r, best)) then best = r end
    end
    return best
end

local function Plan(rank, cap)
    local all, makers, unlearned, upgrades = Scan(rank)
    -- biggest upgrade first; ones you can make right now before ones you can't
    table.sort(upgrades, function(a, b)
        if (a.learned and a.canMake > 0) ~= (b.learned and b.canMake > 0) then return a.learned and a.canMake > 0 end
        return a.upPct > b.upPct
    end)
    local ready, almost = {}, {}
    for _, r in ipairs(all) do
        if Allowed(r) then
            if r.canMake > 0 then ready[#ready + 1] = r
            elseif #r.missing > 0 then almost[#almost + 1] = r end
        end
    end
    table.sort(ready, Better)
    -- "almost": the ones missing the fewest things first, best value first
    table.sort(almost, function(a, b)
        if #a.missing ~= #b.missing then return #a.missing < #b.missing end
        return Better(a, b)
    end)
    local steps, finalSkill = Simulate(all, makers, rank or 0, cap)
    local current = steps[1] and (steps[1].chainFor or steps[1].r) or ready[1]
    return ready, almost, steps, finalSkill, BuyIdea(all, ready[1]), makers, TrainIdea(unlearned, current), upgrades
end


---------------------------------------------------------------------------
-- Level to a goal: plan the crafts from your skill now to the skill you picked, buying whatever's
-- missing - from a vendor if one sells it, otherwise at the auction house (Treasurer prices).
---------------------------------------------------------------------------
-- what buying one costs: vendor price, or the auction price. nil = no price known (can't plan on buying it)
local function BuyPrice(id)
    local v = db.craft.vendor[id]
    if v then return v, "vendor" end
    if VENDOR_GOODS[id] then return SellPrice(id) * 4, "vendor" end
    if ns.AHPrice then
        local p, _, stale = ns.AHPrice(id)
        if p and p > 0 then return p, stale and "ah-old" or "ah" end
    end
    return nil
end

-- recipes we have no numbers for: guess they go down one color every ~10 points from what the game shows now
local function GuessBands(diff, s)
    if diff == 0 then return { 0, s + 10, s + 20, s + 30 } end
    if diff == 1 then return { 0, s - 5, s + 8, s + 18 } end
    if diff == 2 then return { 0, s - 15, s - 3, s + 8 } end
    return nil
end

local function GoalPlan(rank, goal, cap)
    local all = Scan(rank)
    local inv = {}
    for _, r in ipairs(all) do for _, n in ipairs(r.need) do inv[n.id] = n.have end end
    local bands = {}
    for _, r in ipairs(all) do bands[r] = r.bands or GuessBands(r.diff, rank) end
    local stop = math.min(goal, (cap and cap > 0) and cap or goal)
    local s, crafts, runs, items, total, blocked, guessed = rank, 0, {}, {}, 0, {}, false
    while crafts < 1000 and s < stop do
        local best, bestScore, bestC
        for _, r in ipairs(all) do
            local b = bands[r]
            local c, color
            if b then c, color = ChanceAt(b, s), ColorAt(b, s) else c, color = 0, 3 end
            if c > 0 and Allowed(r, color) then
                local cost, ok = 0, true
                for _, n in ipairs(r.need) do
                    local have = math.max(0, inv[n.id] or 0)
                    local use = math.min(have, n.qty)
                    cost = cost + use * n.price
                    if n.qty > use then
                        local p = BuyPrice(n.id)
                        if not p then ok = false blocked[n.id] = true break end
                        cost = cost + (n.qty - use) * p
                    end
                end
                if ok then
                    local sc = Score(cost - r.back, c * r.ups)
                    if not best or sc < bestScore - 0.5 or (math.abs(sc - bestScore) <= 0.5 and c > bestC) then
                        best, bestScore, bestC = r, sc, c
                    end
                end
            end
        end
        if not best then break end
        if not best.bands then guessed = true end
        for _, n in ipairs(best.need) do
            local have = math.max(0, inv[n.id] or 0)
            local use = math.min(have, n.qty)
            inv[n.id] = have - use
            local it = items[n.id]
            if not it then
                local p, src = BuyPrice(n.id)
                it = { id = n.id, need = 0, price = p or n.price, src = src or "have" }
                items[n.id] = it
            end
            it.need = it.need + n.qty
            if n.qty > use then total = total + (n.qty - use) * (it.price or 0) end
        end
        if best.out then inv[best.out] = (inv[best.out] or 0) + best.outQty end
        s = s + bestC * best.ups
        crafts = crafts + 1
        local last = runs[#runs]
        if last and last.id == best.id then last.n = last.n + 1
        else runs[#runs + 1] = { id = best.id, name = best.name, icon = best.icon, n = 1 } end
    end
    -- things you'll make along the way and use again aren't shopping
    for _, run in ipairs(runs) do
        for _, r in ipairs(all) do
            if r.id == run.id and r.out and items[r.out] then items[r.out].made = true end
        end
    end
    return { runs = runs, items = items, total = total, final = s, crafts = crafts, blocked = blocked, guessed = guessed }
end

---------------------------------------------------------------------------
-- Vendors: learn buy prices, buy reagents
---------------------------------------------------------------------------
local merchantHas = {}   -- itemID -> merchant slot, while a vendor is open

local function MerchantInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, t = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(t) == "table" then return t.price, t.stackCount, t.hasExtendedCost end
    end
    if GetMerchantItemInfo then
        local ok, _, _, price, quantity, _, _, _, ext = pcall(GetMerchantItemInfo, i)
        if ok then return price, quantity, ext end
    end
end

local function ScanMerchant()
    wipe(merchantHas)
    if not (GetMerchantNumItems and GetMerchantItemID) then return end
    local npc = UnitName and UnitName("npc")
    local zone = GetSubZoneText and GetSubZoneText() or ""
    if zone == "" and GetZoneText then zone = GetZoneText() end
    for i = 1, GetMerchantNumItems() or 0 do
        local id = GetMerchantItemID(i)
        local price, qty, ext = MerchantInfo(i)
        price, qty = tonumber(price), tonumber(qty) or 1
        if id and price and price > 0 and not ext then
            merchantHas[id] = i
            db.craft.vendor[id] = price / math.max(1, qty)
        end
        -- recipes for sale here (gold or Merchant's Favor): remember who really sells them
        local recipe = id and StripRecipePrefix(GetMerchantItemInfo and (GetMerchantItemInfo(i)) or ItemNameOrNil(id))
        if recipe then
            local seen = { vendor = npc, zone = zone }
            if ext and GetMerchantItemCostInfo and GetMerchantItemCostItem then
                local ok, n = pcall(GetMerchantItemCostInfo, i)
                for c = 1, (ok and tonumber(n) or 0) do
                    local ok2, _, value, _, currency = pcall(GetMerchantItemCostItem, i, c)
                    if ok2 and currency == "Merchant's Favor" then seen.favor = tonumber(value) end
                end
            end
            if npc then db.craft.sold[recipe] = seen end
            db.craft.patternIDs[recipe] = id
        end
    end
end

local function MerchantOpen() return MerchantFrame and MerchantFrame:IsShown() end

local function CanBuyHere(idea)
    if not (idea and MerchantOpen()) then return false end
    for _, it in ipairs(idea.items) do if not merchantHas[it.id] then return false end end
    return true
end

local function BuyItems(idea)
    if not CanBuyHere(idea) or not BuyMerchantItem then return end
    for _, it in ipairs(idea.items) do
        local i = merchantHas[it.id]
        local _, stack = MerchantInfo(i)
        stack = tonumber(stack) or 1
        if stack > 1 then
            for _ = 1, math.ceil(it.qty / stack) do pcall(BuyMerchantItem, i, 1) end
        else
            local left = it.qty
            local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or 20
            if not maxStack or maxStack < 1 then maxStack = 20 end
            while left > 0 do
                local n = math.min(left, maxStack)
                pcall(BuyMerchantItem, i, n)
                left = left - n
            end
        end
    end
    ns.P(("bought reagents for %d %s (%s)."):format(idea.crafts, idea.r.name, Money(idea.total)))
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUICraftHelper", UIParent)
W:SetSize(320, 430)
W:SetFrameStrata("HIGH")
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:Hide()
tinsert(UISpecialFrames, "UglyUICraftHelper")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
W.title:SetPoint("TOPLEFT", 12, -10)
W.title:SetText("Ugly crafting")
W.skill = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
W.skill:SetPoint("TOPLEFT", W.title, "BOTTOMLEFT", 0, -3)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", function(self) if not self.docked then self:StartMoving() end end)
W:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() self.moved = true end)

local function SmallBtn(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local close = SmallBtn(W, 22, 22, "X", function() W:Hide() end, "Close (it opens again with your profession window - turn that off on the Crafting tab)")
close:SetPoint("TOPRIGHT", -6, -6)

-- the pick
local pick = CreateFrame("Button", nil, W)
pick:SetPoint("TOPLEFT", 10, -52)
pick:SetPoint("TOPRIGHT", -10, -52)
pick:SetHeight(112)
pick.bg = pick:CreateTexture(nil, "BACKGROUND")
pick.bg:SetAllPoints()
pick.icon = pick:CreateTexture(nil, "ARTWORK")
pick.icon:SetSize(40, 40)
pick.icon:SetPoint("TOPLEFT", 8, -8)
pick.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
pick.name = pick:CreateFontString(nil, "OVERLAY", "GameFontNormal")
pick.name:SetPoint("TOPLEFT", pick.icon, "TOPRIGHT", 8, 0)
pick.name:SetPoint("RIGHT", -8, 0)
pick.name:SetJustifyH("LEFT")
pick.info = pick:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
pick.info:SetPoint("TOPLEFT", pick.name, "BOTTOMLEFT", 0, -3)
pick.info:SetPoint("RIGHT", -8, 0)
pick.info:SetJustifyH("LEFT")
pick.uses = pick:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
pick.uses:SetPoint("TOPLEFT", pick.icon, "BOTTOMLEFT", 0, -6)
pick.uses:SetPoint("RIGHT", -8, 0)
pick.uses:SetJustifyH("LEFT")
pick.plan = pick:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
pick.plan:SetPoint("TOPLEFT", pick.uses, "BOTTOMLEFT", 0, -4)
pick.plan:SetPoint("RIGHT", -8, 0)
pick.plan:SetJustifyH("LEFT")
pick.plan:SetTextColor(0.6, 0.85, 1)
pick:SetScript("OnEnter", function(self)
    if self.r and self.r.link then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.r.link)
        GameTooltip:Show()
    end
end)
pick:SetScript("OnLeave", function() GameTooltip:Hide() end)

local selected   -- recipe the Craft buttons use (the pick, or one you clicked in the list)
local runLength  -- how many of the pick to make before something else becomes the better choice
local craftWhat  -- { r, n }: when the pick needs an ingredient made first, the Craft buttons make that
local userPicked -- you clicked a recipe in the list: keep it until it can't be made
local buyIdea

local function AllCount()
    if craftWhat then
        return math.max(1, math.min(craftWhat.n, craftWhat.r.canMake, db.craft.maxBatch or 20))
    end
    local r = selected
    if not r then return 0 end
    if r.upPct and r.chance <= 0 then return 1 end   -- a gear upgrade with no points: you only need one
    local n = r.canMake
    if runLength and runLength.r == r then n = math.min(n, runLength.n) end
    return math.max(1, math.min(n, db.craft.maxBatch or 20))
end

local function Craft(n)
    local r = craftWhat and craftWhat.r or selected
    if not r then return end
    if InCombatLockdown() then ns.P("can't craft in combat.") return end
    n = math.max(1, math.min(n, r.canMake))
    local ok, err = pcall(TS.CraftRecipe, r.id, n)
    if not ok then
        ns.LogError("Crafting", err)
        ns.P("couldn't start crafting from here - it's selected in your profession window instead, press Create there.")
        if TS.OpenRecipe then pcall(TS.OpenRecipe, r.id) end
    end
end

local craft1 = SmallBtn(W, 96, 26, "Craft 1", function() Craft(1) end, "Make one of the selected recipe.")
craft1:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -8)
local craftAll = SmallBtn(W, 196, 26, "Craft all", function() Craft(AllCount()) end,
    "Makes the selected recipe until something else becomes the better choice (or your bags run out), "
    .. "then the helper switches to the next best pick.")
craftAll:SetPoint("LEFT", craft1, "RIGHT", 8, 0)

-- vendor tip (and a Buy button while you're at a vendor that sells it)
W.buy = CreateFrame("Frame", nil, W)
W.buy:SetPoint("TOPLEFT", craft1, "BOTTOMLEFT", 0, -8)
W.buy:SetPoint("RIGHT", W, "RIGHT", -10, 0)
W.buy:SetHeight(40)
W.buy.text = W.buy:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
W.buy.text:SetPoint("TOPLEFT")
W.buy.text:SetPoint("RIGHT", -70, 0)
W.buy.text:SetJustifyH("LEFT")
W.buy.text:SetTextColor(1, 0.85, 0.4)
local buyBtn = SmallBtn(W.buy, 62, 22, "Buy", function() BuyItems(buyIdea) end,
    "Buy these from this vendor now.")
buyBtn:SetPoint("TOPRIGHT", 0, 0)

-- "go train this" tip
W.train = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
W.train:SetJustifyH("LEFT")
W.train:SetTextColor(0.5, 0.85, 1)

-- lists
W.readyHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
W.readyHead:SetPoint("TOPLEFT", craft1, "BOTTOMLEFT", 0, -12)
W.readyHead:SetText("Other options from your bags")
local rows = {}
local upRows = {}
local function Row(i, pool)
    pool = pool or rows
    local r = pool[i]
    if r then return r end
    r = CreateFrame("Button", nil, W)
    r:SetHeight(18)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.text:SetPoint("RIGHT", -2, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.1)
    r:SetScript("OnEnter", function(self)
        if self.r and self.r.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetHyperlink, GameTooltip, self.r.link)
            if self.r.source and not self.r.learned then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Pattern from: " .. self.r.source, 0.4, 0.8, 1, true)
            end
            if self.extra then GameTooltip:AddLine(self.extra, 1, 0.6, 0.6, true) end
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pool[i] = r
    return r
end
W.upHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
W.upHead:SetText("|cff33ff33Gear upgrades you can craft|r")
local upWarned = {}
W.almostHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")

local function Hex(c) return ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end

-- click a recipe you're short on: what's missing goes on the Treasurer's shopping list (/ushop), and the list opens.
-- Once per recipe per session, so a second click doesn't double the amounts.
local shopped = {}
local function ShopMissing(x)
    if not (x and x.missing and #x.missing > 0) then return end
    if not ns.ShopAdd then ns.P("turn on Ugly Treasurer in /ugly to use the shopping list.") return end
    if shopped[x.id] then
        -- already added this session: just show the list
    else
        shopped[x.id] = true
        local parts = {}
        for _, mi in ipairs(x.missing) do
            ns.ShopAdd(mi.id, mi.qty, "craft", true)
            parts[#parts + 1] = mi.qty .. "x " .. ItemName(mi.id)
        end
        ns.P(("added to your shopping list for %s: %s."):format(x.name, table.concat(parts, ", "))
            .. (x.learned == false and " Learn the recipe too!" or ""))
    end
    if ns.ShopToggle then ns.ShopToggle(true) end
end
local SHOP_TIP = "Click: show it at the top, with a button to put what's missing on your shopping list."

-- in the pick area: "Add to shopping list" for a recipe you're short on, and "Back" to the helper's own pick
pick.shop = SmallBtn(pick, 150, 20, "Add to shopping list", function(self)
    if pick.r then ShopMissing(pick.r) end
    self.t:SetText("On your shopping list")
    self:SetAlpha(0.6)
end, "Puts what you're missing for this recipe on the Treasurer's shopping list (/ushop). It pops up at vendors and the auction house.")
pick.shop:SetPoint("BOTTOMRIGHT", -8, 8)
pick.shop:Hide()
pick.back = SmallBtn(pick, 60, 20, "Back", function() end, "Back to the helper's best pick.")
pick.back:SetPoint("RIGHT", pick.shop, "LEFT", -6, 0)
pick.back:Hide()

local function ShowPick(r, chain)
    selected = r
    craftWhat = chain
    pick.r = r
    if not r then
        pick.icon:SetTexture(nil)
        pick.name:SetText("Nothing to make right now")
        pick.info:SetText("None of your recipes that still give points can be made from what's in your bags.")
        pick.uses:SetText("Check the list below for what you're missing.")
        pick.plan:SetText("")
        if pick.shop then pick.shop:Hide() pick.back:Hide() end
        craft1:Disable() craftAll:Disable()
        craft1:SetAlpha(0.4) craftAll:SetAlpha(0.4)
        return
    end
    local c = DIFF_COLOR[r.diff] or DIFF_COLOR[3]
    pick.icon:SetTexture(r.icon)
    pick.name:SetText(Hex(c) .. r.name .. "|r")
    local odds = ("%d%% chance of a point%s"):format(math.floor(r.chance * 100 + 0.5), r.bands and "" or " (estimate)")
    if r.ups > 1 then odds = odds .. (" (%d points)"):format(r.ups) end
    local sells = (r.back > 0) and ("  |cffaaaaaa(sells back for %s)|r"):format(Money(r.back)) or ""
    if r.chance <= 0 then
        pick.info:SetText(("%s - no skill points\n|cff33ff33Crafting it as a +%d%% gear upgrade|r   You can make: |cffffffff%d|r")
            :format(DIFF_NAME[r.diff] or "", math.floor((r.upPct or 0) + 0.5), r.canMake))
    else
        local up = r.upPct and ("  |cff33ff33+%d%% upgrade|r"):format(math.floor(r.upPct + 0.5)) or ""
        pick.info:SetText(("%s - %s%s\nCost per point: |cffffffff%s|r%s   You can make: |cffffffff%d|r")
            :format(DIFF_NAME[r.diff] or "", odds, up, Money(r.score - PER_CRAFT / math.max(r.chance, 0.01)), sells, r.canMake))
    end
    local parts = {}
    for _, n in ipairs(r.need) do parts[#parts + 1] = ("%dx %s (%d)"):format(n.qty, ItemName(n.id), n.have) end
    pick.uses:SetText("Uses: " .. table.concat(parts, ", "))
    if chain then
        local from = {}
        for _, n in ipairs(chain.r.need) do from[#from + 1] = ItemName(n.id) end
        pick.uses:SetText(("|cff66ff66Make %dx %s first|r (from your %s) to make %d of these - the Craft buttons do that step.")
            :format(chain.n, chain.r.name, table.concat(from, " + "), chain.targets))
    end
    -- a recipe you clicked that you can't make yet (missing a little, or a gear upgrade): show it, no crafting
    local short = not chain and ((r.canMake or 0) <= 0 or r.learned == false)
    if pick.shop then
        local missingAny = r.missing and #r.missing > 0
        pick.shop:SetShown(short and missingAny and true or false)
        pick.back:SetShown(userPicked and short and true or false)
        if short and missingAny then
            local on = shopped[r.id]
            pick.shop.t:SetText(on and "On your shopping list" or "Add to shopping list")
            pick.shop:SetAlpha(on and 0.6 or 1)
        end
    end
    if short then
        local need = {}
        for _, mi in ipairs(r.missing or {}) do need[#need + 1] = mi.qty .. "x " .. ItemName(mi.id) end
        local txt = pick.uses:GetText() or ""
        if #need > 0 then txt = txt .. "\n|cffff8888Missing: " .. table.concat(need, ", ") .. "|r" end
        if r.learned == false then txt = txt .. "\n|cff66ccffLearn it first|r" .. (r.source and (" - " .. r.source) or "") end
        pick.uses:SetText(txt)
        craft1:Disable() craftAll:Disable()
        craft1:SetAlpha(0.4) craftAll:SetAlpha(0.4)
        craftAll.t:SetText("Craft all")
        return
    end
    craft1:Enable() craftAll:Enable()
    craft1:SetAlpha(1) craftAll:SetAlpha(1)
    craftAll.t:SetText(("Craft all (%d)"):format(AllCount()))
end

-- "Plan: 24x Light Armor Kit, 10x Embossed Leather Gloves -> about skill 55"
local function PlanText(runs, finalSkill, rank)
    if not runs or #runs == 0 then return "" end
    -- add up the steps per recipe, in the order they first come up
    local order, total = {}, {}
    for _, st in ipairs(runs) do
        if not total[st.r] then order[#order + 1] = st.r total[st.r] = 0 end
        total[st.r] = total[st.r] + st.n
    end
    local parts = {}
    for i = 1, math.min(4, #order) do parts[#parts + 1] = ("%dx %s"):format(total[order[i]], order[i].name) end
    if #order > 4 then parts[#parts + 1] = "..." end
    local gain = math.floor((finalSkill or rank or 0) - (rank or 0) + 0.5)
    return ("Plan from your bags: %s -> about skill %d (+%d)"):format(table.concat(parts, ", "),
        math.floor((finalSkill or 0) + 0.5), gain)
end

local GoalRefresh   -- the "Level to" panel, below
local function Refresh()
    if GoalRefresh then ns.Guard("Crafting", GoalRefresh) end
    if not W:IsShown() or not db then return end
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    pick.bg:SetColorTexture(r * 0.15, g * 0.15, b * 0.15, 0.9)
    for _, btn in ipairs({ close, craft1, craftAll, pick.shop, pick.back }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
    if W.goalBtn then W.goalBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
    W:SetScale(W.docked and 1 or (db.craft.scale or 1))

    local name, rank, maxRank = OpenProfession()
    if not name then
        W.skill:SetText("Open a profession to see what to craft.")
        ShowPick(nil)
        for _, row in ipairs(rows) do row:Hide() end
        W.almostHead:Hide()
        return
    end
    W.title:SetText("Ugly crafting: " .. name)
    local capNote = (rank and maxRank and maxRank > 0 and rank >= maxRank) and "  |cffff8888at your cap - visit a trainer|r" or ""
    W.skill:SetText(rank and (("Skill %d / %d"):format(rank, maxRank or 0) .. capNote) or "")
    local ready, almost, runs, finalSkill, idea, makers, train, upgrades = Plan(rank, maxRank)
    runLength = runs[1]
    -- keep a recipe you clicked in the list if it's still makeable
    local keep
    if userPicked and selected then
        for _, x in ipairs(ready) do if x.id == selected.id then keep = x end end
        for _, x in ipairs(upgrades) do if x.id == selected.id then keep = keep or x end end
        for _, x in ipairs(almost) do if x.id == selected.id then keep = keep or x end end
    end
    if not keep then userPicked = false end
    local first = runs[1]
    if keep then
        ShowPick(keep)
    elseif first and first.chainFor then
        -- the best next step is making an ingredient for something better: count the whole stretch
        local target, maker, k, t = first.chainFor, first.r, 0, 0
        for _, st in ipairs(runs) do
            if st.r == maker and st.chainFor == target then k = k + st.n
            elseif st.r == target and not st.chainFor then t = t + st.n
            else break end
        end
        ShowPick(target, { r = maker, n = k, targets = t })
    elseif first then
        ShowPick(first.r)
    else
        ShowPick(ready[1])
    end
    pick.plan:SetText(PlanText(runs, finalSkill, rank))
    if pick.back:IsShown() or pick.shop:IsShown() then pick.plan:SetText("") end   -- viewing a recipe you can't make yet

    -- vendor tip
    buyIdea = idea
    if idea then
        local items = {}
        for _, it in ipairs(idea.items) do items[#items + 1] = ("%dx %s"):format(it.qty, ItemName(it.id)) end
        local what = (idea.r == ready[1]) and ("to make %d %s"):format(idea.crafts, idea.r.name)
            or ("for %d %s - cheaper per point (%s)"):format(idea.crafts, idea.r.name, Money(idea.r.score))
        local here = CanBuyHere(idea) and "" or "  |cffaaaaaa(at a vendor)|r"
        W.buy.text:SetText(("Buy %s (%s) %s%s"):format(table.concat(items, ", "), Money(idea.total), what, here))
        buyBtn:SetShown(CanBuyHere(idea))
        buyBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
        W.buy:SetHeight(math.max(22, (W.buy.text:GetStringHeight() or 12) + 6))
        W.buy:Show()
        W.readyHead:ClearAllPoints()
        W.readyHead:SetPoint("TOPLEFT", W.buy, "BOTTOMLEFT", 0, -6)
    else
        W.buy:Hide()
        W.readyHead:ClearAllPoints()
        W.readyHead:SetPoint("TOPLEFT", craft1, "BOTTOMLEFT", 0, -12)
    end

    -- go train something better: shown here with where to get it (no chat spam)
    if train then
        local cur = ready[1]
        local can = train.canMake > 0 and ("you have materials for %d"):format(train.canMake)
            or "materials from a vendor"
        local maybe = train.learnKnown and "" or " |cffaaaaaa- if you can learn it yet|r"
        local where = (train.source and train.source ~= "") and train.source or "source unknown"
        W.train:SetText(("|cff66ccffTip: learn %s|r - %s per point vs %s now, %s.%s\n|cffffd200Get it:|r %s")
            :format(train.name, Money(train.score), cur and Money(cur.score) or "nothing", can, maybe, where))
        W.train:ClearAllPoints()
        W.train:SetPoint("TOPLEFT", idea and W.buy or craft1, "BOTTOMLEFT", 0, idea and -4 or -8)
        W.train:SetPoint("RIGHT", W, "RIGHT", -10, 0)
        W.train:Show()
        W.readyHead:ClearAllPoints()
        W.readyHead:SetPoint("TOPLEFT", W.train, "BOTTOMLEFT", 0, -8)
    else
        W.train:Hide()
    end

    -- gear upgrades you could craft (whether or not they're good for skill points)
    local u = 0
    if #upgrades > 0 then
        local _, rel, _, ux, uy = W.readyHead:GetPoint(1)
        W.upHead:ClearAllPoints()
        W.upHead:SetPoint("TOPLEFT", rel or craft1, "BOTTOMLEFT", ux or 0, uy or -12)
        W.upHead:Show()
        local uAnchor = W.upHead
        for i = 1, math.min(#upgrades, 3) do
            local x = upgrades[i]
            u = u + 1
            local row = Row(u, upRows)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", uAnchor, "BOTTOMLEFT", 0, -3)
            row:SetPoint("RIGHT", W, "RIGHT", -10, 0)
            row.icon:SetTexture(x.icon)
            local how
            if not x.learned then
                how = "|cff66ccfflearn it first|r" .. (x.source and (" |cffaaaaaa(" .. x.source .. ")|r") or " |cffaaaaaa(source unknown)|r")
            elseif x.canMake > 0 then
                how = "|cff33ff33you have the materials - click to pick it|r"
            else
                local need = {}
                for _, mi in ipairs(x.missing) do need[#need + 1] = mi.qty .. "x " .. ItemName(mi.id) end
                how = "|cffff8888need " .. table.concat(need, ", ") .. "|r"
            end
            row.text:SetText(("%s |cff33ff33+%d%%|r  %s"):format(x.name, math.floor(x.upPct + 0.5), how))
            row.r, row.extra = x, ("Makes a +%d%% upgrade for %s. Hover for the recipe; the item: %s"):format(
                math.floor(x.upPct + 0.5), (ns.GearSpec and ns.GearSpec()) or "you", x.outLink or "?")
            if x.learned and x.canMake > 0 then
                row:SetScript("OnClick", function() userPicked = true ShowPick(x) end)
            elseif x.missing and #x.missing > 0 then
                row.extra = row.extra .. "\n" .. SHOP_TIP
                row:SetScript("OnClick", function() userPicked = true ShowPick(x) end)
            else
                row:SetScript("OnClick", nil)
            end
            row:Show()
            uAnchor = row
            if not upWarned[x.id] then
                upWarned[x.id] = true
                local tail = ""
                if not x.learned then
                    tail = " - learn the recipe first" .. (x.source and (" (" .. x.source .. ")") or "")
                elseif x.canMake == 0 then
                    tail = " - missing a few materials"
                end
                ns.P(("you can craft an upgrade: %s (+%d%%)%s."):format(x.outLink or x.name, math.floor(x.upPct + 0.5), tail))
            end
        end
        W.readyHead:ClearAllPoints()
        W.readyHead:SetPoint("TOPLEFT", uAnchor, "BOTTOMLEFT", 0, -8)
    else
        W.upHead:Hide()
    end
    for i = u + 1, #upRows do upRows[i]:Hide() end

    local n, y = 0, -4
    local anchor = W.readyHead
    local size = db.craft.listSize or 6
    W.readyHead:SetShown(#ready > 1)
    for i = 1, math.min(#ready, size + 1) do
        local x = ready[i]
        if x ~= selected and n < size then
            n = n + 1
            local row = Row(n)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
            row:SetPoint("RIGHT", W, "RIGHT", -10, 0)
            row.icon:SetTexture(x.icon)
            local c = DIFF_COLOR[x.diff]
            row.text:SetText(("%s%s|r  |cffaaaaaa%s/pt, %d%%, x%d|r"):format(Hex(c), x.name, Money(x.score), math.floor(x.chance * 100 + 0.5), x.canMake))
            row.r, row.extra = x, nil
            row:SetScript("OnClick", function() userPicked = true ShowPick(x) end)
            row:Show()
            anchor, y = row, -2
        end
    end
    -- what you're close to
    local almostAnchor = n > 0 and rows[n] or W.readyHead
    W.almostHead:ClearAllPoints()
    W.almostHead:SetPoint("TOPLEFT", almostAnchor, "BOTTOMLEFT", 0, -10)
    W.almostHead:SetText("Missing a little")
    W.almostHead:SetShown(#almost > 0)
    anchor, y = W.almostHead, -4
    local m = 0
    for i = 1, math.min(#almost, 4) do
        local x = almost[i]
        m = m + 1
        local row = Row(n + m)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
        row:SetPoint("RIGHT", W, "RIGHT", -10, 0)
        row.icon:SetTexture(x.icon)
        local need = {}
        for _, mi in ipairs(x.missing) do
            local can = makers and makers[mi.id] and "|cff66ff66 (you can make it)|r|cffff8888" or ""
            need[#need + 1] = mi.qty .. "x " .. ItemName(mi.id) .. can
        end
        -- cost per point once you have it all, green when it beats what you're making now
        local cmp = selected and selected.score or nil
        local better = cmp and x.score < cmp - 0.5
        local per = (better and "|cff33ff33" or "|cffaaaaaa") .. Money(x.score) .. "/pt|r"
        local fill = 0
        for _, mi in ipairs(x.missing) do fill = fill + Price(mi.id) * mi.qty end
        row.text:SetText(("%s%s|r  %s  |cffff8888need %s|r"):format(Hex(DIFF_COLOR[x.diff]), x.name, per, table.concat(need, ", ")))
        row.r, row.extra = x, ("Missing: %s\nCost per point once you have it: %s%s\nThe missing part is worth about %s.")
            :format(table.concat(need, ", "), Money(x.score),
                cmp and (better and (" - |cff33ff33cheaper than your pick (%s/pt)|r"):format(Money(cmp))
                    or (" - your pick is %s/pt"):format(Money(cmp))) or "", Money(fill)) .. "\n" .. SHOP_TIP
        row:SetScript("OnClick", function() userPicked = true ShowPick(x) end)
        row:Show()
        anchor, y = row, -2
    end
    for i = n + m + 1, #rows do rows[i]:Hide() end
    if not W.docked then W:SetHeight(math.max(280, 250 + (n + m) * 20 + (#almost > 0 and 20 or 0) + (W.buy:IsShown() and W.buy:GetHeight() + 6 or 0)
        + (W.train:IsShown() and (W.train:GetStringHeight() or 14) + 8 or 0) + (u > 0 and (20 + u * 21) or 0))) end
end
pick.back:SetScript("OnClick", function() userPicked = false selected = nil Refresh() end)
ns.CraftRefresh = Refresh

---------------------------------------------------------------------------
-- "Level to" panel
---------------------------------------------------------------------------
local GP = CreateFrame("Frame", "UglyUICraftGoal", UIParent)
GP:SetSize(300, 200)
GP:SetFrameStrata("HIGH")
GP:SetClampedToScreen(true)
GP:SetMovable(true)
GP:EnableMouse(true)
GP:Hide()
tinsert(UISpecialFrames, "UglyUICraftGoal")
GP.edge = GP:CreateTexture(nil, "BACKGROUND", nil, -2)
GP.edge:SetAllPoints()
GP.bg = GP:CreateTexture(nil, "BACKGROUND", nil, -1)
GP.bg:SetPoint("TOPLEFT", 2, -2)
GP.bg:SetPoint("BOTTOMRIGHT", -2, 2)
GP.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)
GP:RegisterForDrag("LeftButton")
GP:SetScript("OnDragStart", function(self) self:StartMoving() end)
GP:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() self.moved = true end)
GP.title = GP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
GP.title:SetPoint("TOPLEFT", 10, -10)
GP.title:SetText("Level to")
GP.minus = SmallBtn(GP, 18, 18, "-", nil, "One point lower")
GP.minus:SetPoint("LEFT", GP.title, "RIGHT", 8, 0)
GP.box = CreateFrame("EditBox", nil, GP, "InputBoxTemplate")
GP.box:SetSize(38, 18)
GP.box:SetPoint("LEFT", GP.minus, "RIGHT", 8, 0)
GP.box:SetAutoFocus(false)
GP.box:SetNumeric(true)
GP.box:SetMaxLetters(3)
GP.box:SetJustifyH("CENTER")
GP.plus = SmallBtn(GP, 18, 18, "+", nil, "One point higher")
GP.plus:SetPoint("LEFT", GP.box, "RIGHT", 4, 0)
GP.close = SmallBtn(GP, 20, 20, "X", function() GP:Hide() GP.closedHere = true end, "Close")
GP.close:SetPoint("TOPRIGHT", -6, -6)
GP.sum = GP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
GP.sum:SetPoint("TOPLEFT", 10, -36)
GP.sum:SetPoint("RIGHT", -10, 0)
GP.sum:SetJustifyH("LEFT")
GP.buyHead = GP:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
GP.buyHead:SetText("Buy")
GP.foot = GP:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
GP.foot:SetPoint("RIGHT", -10, 0)
GP.foot:SetJustifyH("LEFT")
GP.buyBtn = SmallBtn(GP, 280, 22, "Buy the vendor items here", nil, "Buys everything on the list this vendor sells.")
GP.shopBtn = SmallBtn(GP, 280, 22, "Add to my shopping list", nil, "Puts everything still to buy on the Treasurer's shopping list (/ushop).")
GP.rows = {}

local function GoalFor(name, rank, maxRank)
    db.craft.goals = type(db.craft.goals) == "table" and db.craft.goals or {}
    local g = db.craft.goals[name]
    if not g or not rank or g <= rank then g = (rank or 0) + 5 end
    return g
end
local function SetGoal(v)
    local plan = db.craft.goalPlan
    local name = (OpenProfession()) or (plan and plan.prof)
    if not name or not v then return end
    db.craft.goals = type(db.craft.goals) == "table" and db.craft.goals or {}
    db.craft.goals[name] = math.max(1, math.min(450, v))
    GP.closedHere = false
    ns.Guard("Crafting", GoalRefresh)
end
GP.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() SetGoal(tonumber(self:GetText())) end)
GP.box:SetScript("OnEditFocusLost", function(self) SetGoal(tonumber(self:GetText())) end)
GP.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
GP.minus:SetScript("OnClick", function() SetGoal((tonumber(GP.box:GetText()) or 0) - 1) end)
GP.plus:SetScript("OnClick", function() SetGoal((tonumber(GP.box:GetText()) or 0) + 1) end)

local function SearchAH(name, id)
    if ns.TreasurerFindOnAH then ns.TreasurerFindOnAH(id, name) return end
    local f = AuctionHouseFrame
    local bar = f and f.SearchBar
    if bar and bar.SetSearchText and bar.StartSearch then
        if ns.TreasurerTabHide then pcall(ns.TreasurerTabHide) end
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy) end
        pcall(bar.SetSearchText, bar, name)
        pcall(bar.StartSearch, bar)
    elseif BrowseName and BrowseName.SetText then
        BrowseName:SetText(name)
        if AuctionFrameBrowse_Search then pcall(AuctionFrameBrowse_Search) end
    else
        ns.P("search for " .. name .. " at the auction house.")
    end
end
local function AHOpen()
    return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown()) or false
end

-- buy n of an item from the open vendor (it sells in batches or single items)
local function BuyFromVendor(id, n)
    local i = merchantHas[id]
    if not i or not BuyMerchantItem or n <= 0 then return 0 end
    local _, stack = MerchantInfo(i)
    stack = tonumber(stack) or 1
    if stack > 1 then
        for _ = 1, math.ceil(n / stack) do pcall(BuyMerchantItem, i, 1) end
    else
        local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or 20
        if not maxStack or maxStack < 1 then maxStack = 20 end
        local left = n
        while left > 0 do
            local k = math.min(left, maxStack)
            pcall(BuyMerchantItem, i, k)
            left = left - k
        end
    end
    return n * (db.craft.vendor[id] or 0)
end

-- what's still to buy on the saved plan (your bags change, so it's worked out fresh each time)
local function StillToBuy(plan)
    local out = {}
    if not (plan and plan.items) then return out end
    for id, it in pairs(plan.items) do
        if not it.made then
            local left = it.need - Have(id)
            if left > 0 then out[#out + 1] = { id = id, qty = left, price = it.price, src = it.src } end
        end
    end
    table.sort(out, function(a, b) return (a.price or 0) * a.qty > (b.price or 0) * b.qty end)
    return out
end

local function GoalRow(i)
    local row = GP.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, GP)
    row:SetHeight(18)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.text:SetPoint("RIGHT", -64, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.val = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.val:SetPoint("RIGHT", 0, 0)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        local e = self.e
        if not e then return end
        if MerchantOpen() and merchantHas[e.id] then
            BuyFromVendor(e.id, e.qty)
            C_Timer.After(0.6, function() ns.Guard("Crafting", GoalRefresh) end)
        elseif AHOpen() then
            SearchAH(ItemNameOrNil(e.id), e.id)
        end
    end)
    row:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, e.id)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("Still to buy: %d  (you have %d)"):format(e.qty, Have(e.id)), 0.6, 0.9, 1)
        if MerchantOpen() and merchantHas[e.id] then GameTooltip:AddLine("Click: buy them from this vendor.", 0.7, 0.7, 0.7, true)
        elseif AHOpen() then GameTooltip:AddLine("Click: find it in the Buy tab.", 0.7, 0.7, 0.7, true)
        elseif e.src == "vendor" then GameTooltip:AddLine("Sold by vendors (trade supplies).", 0.7, 0.7, 0.7, true)
        else GameTooltip:AddLine("Buy it at the auction house.", 0.7, 0.7, 0.7, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    GP.rows[i] = row
    return row
end

GP.shopBtn:SetScript("OnClick", function()
    if not ns.ShopAdd then return end
    local n = 0
    for _, e in ipairs(StillToBuy(db.craft.goalPlan)) do ns.ShopAdd(e.id, e.qty, "craft", true) n = n + 1 end
    if n > 0 then ns.P(("added %d item%s to your shopping list (/ushop)."):format(n, n == 1 and "" or "s")) end
    if ns.ShopToggle then ns.ShopToggle(true) end
end)
GP.buyBtn:SetScript("OnClick", function()
    local spent = 0
    for _, e in ipairs(StillToBuy(db.craft.goalPlan)) do
        if merchantHas[e.id] then spent = spent + BuyFromVendor(e.id, e.qty) end
    end
    if spent > 0 then ns.P(("bought the vendor part of your list (%s)."):format(Money(spent))) end
    C_Timer.After(0.6, function() ns.Guard("Crafting", GoalRefresh) end)
end)

local function PlaceGoal()
    if GP.moved then return end
    GP:ClearAllPoints()
    local VP = _G.UglyUITreasurerVendor
    local RP = VP
    if W:IsShown() then
        GP:SetPoint("TOPLEFT", W, "TOPRIGHT", 4, 0)
    elseif MerchantOpen() then
        local LP2 = _G.UglyUICraftLeftovers
        if VP and VP:IsShown() then GP:SetPoint("TOPLEFT", VP, "BOTTOMLEFT", 0, -4)
        elseif LP2 and LP2:IsShown() then GP:SetPoint("TOPLEFT", LP2, "BOTTOMLEFT", 0, -4)
        else GP:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0) end
    elseif AHOpen() then
        local ah = (AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame) or AuctionFrame
        if RP and RP:IsShown() then GP:SetPoint("TOPLEFT", RP, "BOTTOMLEFT", 0, -4)
        else GP:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0) end
    else
        GP:SetPoint("CENTER", UIParent, "CENTER", 200, 60)
    end
end

GoalRefresh = function()
    if not (db and GP:IsShown()) then return end
    local br, bg, bb = ns.BorderRGB()
    GP.edge:SetColorTexture(br, bg, bb, 0.95)
    for _, btn in ipairs({ GP.close, GP.minus, GP.plus, GP.buyBtn, GP.shopBtn }) do btn.bg:SetColorTexture(br * 0.3, bg * 0.3, bb * 0.3, 1) end
    -- with the profession open, plan fresh; otherwise show the saved plan
    local name, rank, maxRank = OpenProfession()
    local plan = db.craft.goalPlan
    if name and rank and W:IsShown() then
        local goal = GoalFor(name, rank, maxRank)
        plan = GoalPlan(rank, goal, maxRank)
        plan.prof, plan.goal, plan.rank, plan.cap, plan.t = name, goal, rank, maxRank, time()
        db.craft.goalPlan = plan
    end
    if not plan or not plan.prof then
        GP.box:SetText("")
        GP.sum:SetText("Open a profession and type the skill you want to reach.")
        for _, row in ipairs(GP.rows) do row:Hide() end
        GP.buyHead:Hide() GP.buyBtn:Hide() GP.shopBtn:Hide() GP.foot:SetText("")
        GP:SetHeight(80)
        return
    end
    if not GP.box:HasFocus() then GP.box:SetText(tostring(plan.goal)) end
    GP.title:SetText("Level " .. plan.prof .. " to")
    local lines = {}
    local live = name == plan.prof and W:IsShown()
    lines[#lines + 1] = ("Skill %d -> |cffffd200%d|r%s"):format(plan.rank, plan.goal, live and "" or " |cff888888(saved plan - open the profession to update)|r")
    if plan.cap and plan.cap > 0 and plan.goal > plan.cap then
        lines[#lines + 1] = ("|cffff8888Your cap is %d - visit a trainer to go past it.|r"):format(plan.cap)
    end
    if #plan.runs > 0 then
        local parts = {}
        for _, run in ipairs(plan.runs) do parts[#parts + 1] = ("%dx %s"):format(run.n, run.name) end
        lines[#lines + 1] = ("|cff66ccffCraft:|r %s  |cffaaaaaa(about %d crafts)|r"):format(table.concat(parts, ", then "), plan.crafts)
    end
    local target = (plan.cap and plan.cap > 0) and math.min(plan.goal, plan.cap) or plan.goal
    if plan.final < target - 0.5 then
        local why = next(plan.blocked or {}) and " - the rest needs materials with no known price (scan the auction house with the Treasurer)"
            or " - nothing else you know gives points past that"
        lines[#lines + 1] = ("|cffff8888This only gets you to about %d%s.|r"):format(math.floor(plan.final), why)
    end
    GP.sum:SetText(table.concat(lines, "\n"))
    -- shopping list
    local list = StillToBuy(plan)
    local anchor, n, total, vendorHere = GP.sum, 0, 0, false
    GP.buyHead:ClearAllPoints()
    GP.buyHead:SetPoint("TOPLEFT", GP.sum, "BOTTOMLEFT", 0, -8)
    GP.buyHead:SetShown(true)
    if #list == 0 then
        GP.buyHead:SetText(#plan.runs > 0 and "|cff33ff33You have everything - just craft.|r" or "")
    else
        GP.buyHead:SetText("Buy")
        anchor = GP.buyHead
        for i, e in ipairs(list) do
            if i > 14 then break end
            n = n + 1
            local row = GoalRow(n)
            row.e = e
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
            row:SetPoint("RIGHT", GP, "RIGHT", -10, 0)
            row.icon:SetTexture(GetItemIcon and GetItemIcon(e.id) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)))
            local where = e.src == "vendor" and "|cffaaaaaavendor|r" or (e.src == "ah-old" and "|cffaaaaaaAH (old price)|r" or "|cffaaaaaaAH|r")
            if MerchantOpen() and merchantHas[e.id] then where = "|cff33ff33sold here|r" vendorHere = true end
            row.text:SetText(("%dx %s  %s"):format(e.qty, ItemName(e.id), where))
            row.val:SetText(e.price and Money(e.price * e.qty) or "?")
            row:Show()
            anchor = row
            total = total + (e.price or 0) * e.qty
        end
    end
    for i = n + 1, #GP.rows do GP.rows[i]:Hide() end
    GP.buyBtn:ClearAllPoints()
    GP.buyBtn:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
    GP.buyBtn:SetShown(vendorHere)
    local canShop = ns.ShopAdd ~= nil and #list > 0
    GP.shopBtn:ClearAllPoints()
    GP.shopBtn:SetPoint("TOPLEFT", vendorHere and GP.buyBtn or anchor, "BOTTOMLEFT", 0, vendorHere and -4 or -8)
    GP.shopBtn:SetShown(canShop)
    local last = canShop and GP.shopBtn or (vendorHere and GP.buyBtn) or anchor
    GP.foot:ClearAllPoints()
    GP.foot:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
    GP.foot:SetPoint("RIGHT", GP, "RIGHT", -10, 0)
    GP.foot:SetText(#list > 0 and (("About %s in all. Skill-ups are random, so grab a spare or two. %s"):format(Money(total),
        AHOpen() and "Click an item to find it in the Buy tab." or "This list comes back up at vendors and the auction house."))
        or (plan.guessed and "Some recipes' color changes are guesses until the helper has seen them - the plan firms up as you level." or ""))
    local h = 46 + (GP.sum:GetStringHeight() or 14) + 20 + n * 20 + (vendorHere and 30 or 0) + (canShop and 28 or 0) + (GP.foot:GetStringHeight() or 12) + 10
    GP:SetHeight(math.max(90, h))
end

function ns.ShowCraftGoal(on)
    if on == nil then on = not GP:IsShown() end
    if not on then GP:Hide() return end
    GP.closedHere = false
    PlaceGoal()
    GP:Show()
    ns.Guard("Crafting", GoalRefresh)
end

-- at a vendor or the auction house: bring the list back while there's still something on it
local function GoalAtShop()
    if not (db and db.craft.enabled and db.craft.goalPlan) or GP.closedHere then return end
    if #StillToBuy(db.craft.goalPlan) == 0 then return end
    PlaceGoal()
    GP:Show()
    ns.Guard("Crafting", GoalRefresh)
end

local goalBtn = SmallBtn(W, 64, 22, "Level to", function() ns.ShowCraftGoal() end,
    "Pick the skill you want to reach: it lists exactly what to craft and what to buy (vendor and auction house) to get there.")
goalBtn:SetPoint("RIGHT", close, "LEFT", -4, 0)
W.goalBtn = goalBtn


local function ProfFrame() return ProfessionsFrame or TradeSkillFrame end
local function Tabbed() return db.craft.dock ~= "side" and ProfFrame() ~= nil end

-- the profession window's own tabs (newer window: its tab system; older: none)
local function ProfTabs(pf)
    local list = {}
    local ts = pf.TabSystem
    if type(ts) == "table" then
        if type(ts.tabs) == "table" then for _, t in ipairs(ts.tabs) do if type(t) == "table" and t:IsShown() then list[#list + 1] = t end end end
        if #list == 0 and ts.GetChildren then for _, t in ipairs({ ts:GetChildren() }) do if t:IsShown() then list[#list + 1] = t end end end
    end
    if #list == 0 and pf.GetName and pf:GetName() then
        for i = 1, 4 do local t = _G[pf:GetName() .. "Tab" .. i] if t then list[#list + 1] = t end end
    end
    return list
end

local profTab, tabsHooked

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

local function StyleProfTabs()
    local pf = ProfFrame()
    if not pf then return end
    local ours = W:IsShown() and W.docked
    if db.craft.skin then
        local sel = type(pf.TabSystem) == "table" and pf.TabSystem.selectedTabID or nil
        for i, t in ipairs(ProfTabs(pf)) do
            ns.StyleTab(t, not ours and (sel == nil and i == 1 or sel == (t.tabID or i)))
        end
    end
    if profTab then profTab:SetActive(ours) end
end

local function Dock()
    local pf = ProfFrame()
    W:ClearAllPoints()
    W.docked = false
    if Tabbed() and pf:IsShown() then
        -- inside the profession window, under its title bar, over the recipe list
        if W:GetParent() ~= pf then W:SetParent(pf) W:SetFrameStrata("HIGH") end
        W:SetPoint("TOPLEFT", pf, "TOPLEFT", 4, -24)
        W:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -4, 4)
        W:SetFrameLevel(pf:GetFrameLevel() + 300)
        W.docked = true
        return
    end
    if W:GetParent() ~= UIParent then W:SetParent(UIParent) W:SetFrameStrata("HIGH") end
    if W.moved then return end
    if pf and pf:IsShown() then
        W:SetPoint("TOPLEFT", pf, "TOPRIGHT", 6, 0)
    else
        W:SetPoint("CENTER", UIParent, "CENTER", 300, 60)
    end
end

function ns.ShowCraftHelper(on)
    if on == nil then on = not W:IsShown() end
    if on then
        Dock()
        W:Show()
        Refresh()
    else
        W:Hide()
    end
    StyleProfTabs()
end

-- our tab: a square icon tab, stacked above the profession tabs on the window's right edge
local function MakeSideTab(pf)
    local b = CreateFrame("Button", "UglyUICraftTab", pf)
    b.uglyOwn = true
    b:SetSize(40, 40)
    b:SetFrameStrata("HIGH")
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", -2, 2)
    b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(ns.MEDIA .. "MinimapIcon.tga")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(ns.SOFT)
    hl:SetBlendMode("ADD")
    function b:SetActive(on)
        local r, g, bb = ns.BorderRGB()
        if on then
            self.edge:SetColorTexture(r, g, bb, 1)
            self.icon:SetVertexColor(1, 1, 1)
        else
            self.edge:SetColorTexture(0, 0, 0, 0.9)
            self.icon:SetVertexColor(0.7, 0.7, 0.7)
        end
    end
    b:SetActive(false)
    return b
end

local function PlaceProfTab()
    local pf = ProfFrame()
    if not (pf and profTab) then return end
    local side = EdgeTabs(pf)
    profTab:ClearAllPoints()
    if #side > 0 then
        -- above the top profession tab, same size, same spacing as the tabs use
        local first = side[1]
        local w, h = first:GetSize()
        profTab:SetSize(w, h)
        local gap = 6
        if #side > 1 then gap = math.max(2, (first:GetBottom() or 0) - (side[2]:GetTop() or 0)) end
        profTab:SetPoint("BOTTOMLEFT", first, "TOPLEFT", 0, gap)
    else
        profTab:SetSize(40, 40)
        profTab:SetPoint("TOPLEFT", pf, "TOPRIGHT", 2, -22)
    end
end

local function BuildProfTab()
    local pf = ProfFrame()
    if not pf then return end
    if db.craft.skin then ns.SkinWindow(pf, W) end
    if not profTab then
        profTab = MakeSideTab(pf)
        profTab:SetScript("OnClick", function()
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            ns.ShowCraftHelper(not (W:IsShown() and W.docked))
        end)
        profTab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Ugly crafting", 1, 0.82, 0)
            GameTooltip:AddLine("The cheapest skill-ups you can craft from what's in your bags, with a Craft button. "
                .. "Click again to go back to the recipe list.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        profTab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    PlaceProfTab()
    C_Timer.After(0.3, function() ns.Guard("Crafting", PlaceProfTab) end)   -- the profession tabs may come in late
    profTab:SetShown(Tabbed())
    if not tabsHooked then
        tabsHooked = true
        for _, t in ipairs(ProfTabs(pf)) do
            t:HookScript("OnClick", function() if W.docked then W:Hide() end StyleProfTabs() end)
        end
        pf:HookScript("OnHide", function() W:Hide() end)
    end
    StyleProfTabs()
end

---------------------------------------------------------------------------
-- Buttons: "Ugly crafting" on the profession window, and next to each profession in the book
---------------------------------------------------------------------------
local openWanted = false
local lazyBtn

local function AddLazyButton()
    local pf = ProfessionsFrame or TradeSkillFrame
    if Tabbed() then BuildProfTab() if lazyBtn then lazyBtn:Hide() end return end
    if profTab then profTab:Hide() end
    if lazyBtn then lazyBtn:Show() return end
    if not pf then return end
    lazyBtn = SmallBtn(pf, 110, 20, "|cffff4fd8Ugly|r crafting", function() ns.ShowCraftHelper() end,
        "UglyUI: show what to craft for the cheapest skill points from what's in your bags.")
    lazyBtn:SetFrameLevel(pf:GetFrameLevel() + 20)
    lazyBtn:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -60, -2)
    local r, g, b = ns.BorderRGB()
    lazyBtn.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
end

-- In the professions book: a small UglyUI crest next to each crafting profession. It's a secure spell
-- button that opens that profession (same as clicking its icon) and then shows the helper.
local bookButtons = {}
local function BookButton(i, holder)
    local b = bookButtons[i]
    if not b then
        b = CreateFrame("Button", "UglyUICraftOpen" .. i, holder, "SecureActionButtonTemplate")
        b:SetSize(26, 26)
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("type", "spell")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture(ns.MEDIA .. "MinimapIcon.tga")
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(ns.SOFT)
        hl:SetBlendMode("ADD")
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Ugly crafting: " .. (self:GetAttribute("spell") or ""), 1, 0.82, 0)
            GameTooltip:AddLine("Opens this profession with the crafting helper next to it.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:HookScript("PostClick", function() openWanted = true end)
        bookButtons[i] = b
    end
    return b
end

-- professions that don't open a crafting window
local NO_WINDOW = { Herbalism = true, Skinning = true, Fishing = true, Archaeology = true, Mining = true }

local function HolderName(holder)
    for _, key in ipairs({ "professionName", "name", "Name" }) do
        local fs = holder[key]
        if type(fs) == "table" and fs.GetText then
            local ok, t = pcall(fs.GetText, fs)
            if ok and type(t) == "string" and t ~= "" then return t end
        end
    end
    local n = holder.GetName and holder:GetName()
    local fs = n and (_G[n .. "Name"] or _G[n .. "ProfessionName"])
    if fs and fs.GetText then return fs:GetText() end
end

-- Crests next to your main professions and the secondary ones (Cooking, First Aid).
local function UpdateBookButtons()
    if InCombatLockdown() or not GetProfessions then return end
    local profs = { GetProfessions() }
    local names = {}
    for i = 1, 8 do
        local idx = profs[i]
        if idx then names[#names + 1] = (GetProfessionInfo(idx)) end
    end
    local holders = { _G.PrimaryProfession1, _G.PrimaryProfession2, _G.SecondaryProfession1, _G.SecondaryProfession2,
                      _G.SecondaryProfession3, _G.SecondaryProfession4 }
    local fallback = { profs[1], profs[2], profs[3], profs[4], profs[5], profs[6] }
    for i = 1, 6 do
        local holder = holders[i]
        local b = bookButtons[i]
        local name
        if holder and holder:IsShown() then
            name = HolderName(holder)
            if not name and fallback[i] then name = (GetProfessionInfo(fallback[i])) end
        end
        -- only names you actually have, and only ones with a crafting window
        local known = false
        for _, n in ipairs(names) do if n == name then known = true end end
        if holder and name and known and not NO_WINDOW[name] and db.craft.enabled then
            b = BookButton(i, holder)
            b:SetAttribute("spell", name)
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, -4)
            b:Show()
        elseif b then
            b:Hide()
        end
    end
end

---------------------------------------------------------------------------
-- Leftovers: at a vendor, put your armor kits on your gear, then sell the rest of what you crafted
---------------------------------------------------------------------------
local KITS = { "Rugged Armor Kit", "Thick Armor Kit", "Heavy Armor Kit", "Medium Armor Kit", "Light Armor Kit" }  -- best first
local KIT_SLOTS = { { 5, "Chest" }, { 7, "Legs" }, { 10, "Hands" }, { 8, "Feet" } }
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
}

local CT = C_Container
local function NumSlots(bag) return (CT and CT.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0 end
local function SlotItem(bag, slot)
    if CT and CT.GetContainerItemInfo then
        local t = CT.GetContainerItemInfo(bag, slot)
        if t then return t.itemID, t.stackCount or 1, t.hyperlink, t.isLocked end
        return
    end
    local _, count, locked, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    return id, count or 1, link, locked
end
local function EachBagItem(fn)
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count, link, locked = SlotItem(bag, slot)
            if id then fn(bag, slot, id, count, link, locked) end
        end
    end
end

local function SlotEnchanted(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link then return nil end   -- nothing worn there
    local enchant = link:match("item:%d+:(%d*)")
    return enchant ~= nil and enchant ~= "" and enchant ~= "0"
end

-- the best kit you have and the first worn piece it can go on
local function NextKit()
    local have = {}
    EachBagItem(function(_, _, id, count)
        local n = ItemNameOrNil(id)   -- not loaded yet: counted on the next refresh
        if n then have[n] = (have[n] or 0) + count end
    end)
    for _, kit in ipairs(KITS) do
        if (have[kit] or 0) > 0 then
            for _, s in ipairs(KIT_SLOTS) do
                if SlotEnchanted(s[1]) == false then return kit, s[1], s[2], have[kit] end
            end
            return nil
        end
    end
end

local function ItemLevel(linkOrID)
    if not GII then return 0 end
    return tonumber((select(4, GII(linkOrID)))) or 0
end

-- would this be better than what you're wearing? (empty slot or higher item level = maybe)
local function MaybeUpgrade(id, link)
    -- with the Gear module on, use real stat scores for your spec
    if ns.GearCompare then
        local status, wait = ns.GearCompare(link or id)
        if wait == "loading" then return true end      -- stats still loading: keep it for now
        if status then return status == "upgrade" or status == "later" end
    end
    local loc = GII and select(9, GII(link or id))
    local slots = loc and EQUIP_SLOTS[loc]
    if not slots then return false end
    local mine = ItemLevel(link or id)
    for _, s in ipairs(slots) do
        local worn = GetInventoryItemLink("player", s)
        if not worn or ItemLevel(worn) < mine then return true end
    end
    return false
end

local function Equippable(id)
    local f = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
    local ok, yes = pcall(f, id)
    return ok and yes
end

-- what can go: things your professions make that aren't ingredients for your recipes, aren't food /
-- bandages / potions (only gear and armor kits), aren't marked keep, and aren't possible upgrades.
local function SellList()
    local sell, upgrades, total = {}, {}, 0
    local kitLeft = NextKit() ~= nil
    EachBagItem(function(bag, slot, id, count, link, locked)
        if locked or not db.craft.made[id] or db.craft.reagents[id] or db.craft.keep[id] then return end
        local name = ItemNameOrNil(id)
        if not name then return end                       -- not loaded yet: decided on the next refresh
        local isKit = name:find("Armor Kit$")
        if not (isKit or Equippable(id)) then return end
        if isKit and kitLeft then return end              -- still has somewhere to go
        if not isKit and MaybeUpgrade(id, link) then upgrades[#upgrades + 1] = link or name return end
        local price = SellPrice(id)
        if price <= 0 then return end
        sell[#sell + 1] = { bag = bag, slot = slot, link = link or name, count = count }
        total = total + price * count
    end)
    return sell, total, upgrades
end

-- crafted pieces in your bags that beat what you wear (needs the Gear module's scores)
local function EquipList()
    local out = {}
    if not ns.GearCompare then return out end
    EachBagItem(function(bag, slot, id, count, link, locked)
        if locked or not db.craft.made[id] or not link then return end
        local status, pct = ns.GearCompare(link)
        if status == "upgrade" then out[#out + 1] = { link = link, pct = pct, id = id } end
    end)
    table.sort(out, function(a, b) return a.pct > b.pct end)
    return out
end

local equipping = 0   -- time we started equipping: auto-confirm the "this will bind" popup for our own clicks
local LP = CreateFrame("Frame", "UglyUICraftLeftovers", UIParent)
LP:SetSize(240, 96)
LP:SetFrameStrata("HIGH")
LP:Hide()
LP.edge = LP:CreateTexture(nil, "BACKGROUND", nil, -2)
LP.edge:SetAllPoints()
LP.bg = LP:CreateTexture(nil, "BACKGROUND", nil, -1)
LP.bg:SetPoint("TOPLEFT", 2, -2)
LP.bg:SetPoint("BOTTOMRIGHT", -2, 2)
LP.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
LP.title = LP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
LP.title:SetPoint("TOPLEFT", 10, -8)
LP.title:SetText("Crafting leftovers")

-- secure: applying an item to your gear has to come from your own click
local kitBtn = CreateFrame("Button", "UglyUICraftKitButton", LP, "SecureActionButtonTemplate")
kitBtn:SetSize(220, 24)
kitBtn:SetPoint("TOPLEFT", 10, -28)
kitBtn:RegisterForClicks("AnyUp", "AnyDown")
kitBtn:SetAttribute("type", "macro")
kitBtn.bg = kitBtn:CreateTexture(nil, "BACKGROUND")
kitBtn.bg:SetAllPoints()
kitBtn.t = kitBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
kitBtn.t:SetPoint("CENTER")
do local hl = kitBtn:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.15) end
kitBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Put an armor kit on your gear", 1, 0.82, 0)
    GameTooltip:AddLine("Uses your best kit on a chest, legs, hands or feet piece with no enchant yet. One kit per click. "
        .. "It never replaces an enchant you already have.", 1, 1, 1, true)
    GameTooltip:Show()
end)
kitBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local equipBtn = SmallBtn(LP, 220, 24, "Equip", nil)
local sellBtn = SmallBtn(LP, 220, 24, "Sell", nil)
sellBtn:SetPoint("TOPLEFT", kitBtn, "BOTTOMLEFT", 0, -6)
LP.note = LP:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
LP.note:SetPoint("TOPLEFT", sellBtn, "BOTTOMLEFT", 0, -5)
LP.note:SetWidth(220)
LP.note:SetJustifyH("LEFT")

local function UpdateLeftovers()
    if not db or not db.craft.enabled or not db.craft.leftovers or not MerchantOpen() then
        if not InCombatLockdown() then LP:Hide() end
        return
    end
    if InCombatLockdown() then return end
    local r, g, b = ns.BorderRGB()
    LP.edge:SetColorTexture(r, g, b, 0.95)
    kitBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    sellBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)

    local kit, slot, slotName, kitCount = NextKit()
    if kit then
        kitBtn:SetAttribute("macrotext", ("/use %s\n/use %d"):format(kit, slot))
        kitBtn.t:SetText(("Apply %s -> %s (%d)"):format(kit, slotName, kitCount))
        kitBtn:Show()
    else
        kitBtn:Hide()
    end

    local equip = EquipList()
    equipBtn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
    local anchor = kit and kitBtn or nil
    equipBtn:ClearAllPoints()
    if #equip > 0 then
        if anchor then equipBtn:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6) else equipBtn:SetPoint("TOPLEFT", 10, -28) end
        equipBtn.t:SetText(("Equip %d crafted upgrade%s"):format(#equip, #equip == 1 and "" or "s"))
        equipBtn.list = equip
        equipBtn:Show()
        anchor = equipBtn
    else
        equipBtn.list = nil
        equipBtn:Hide()
    end
    local sell, total, upgrades = SellList()
    sellBtn:ClearAllPoints()
    if anchor then sellBtn:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6) else sellBtn:SetPoint("TOPLEFT", 10, -28) end
    sellBtn.t:SetText(#sell > 0 and ("Sell %d crafted leftovers (%s)"):format(#sell, Money(total)) or "Nothing crafted to sell")
    sellBtn:SetEnabled(#sell > 0)
    sellBtn:SetAlpha(#sell > 0 and 1 or 0.4)
    sellBtn.list = sell
    local note = {}
    if kit or #equip > 0 then note[#note + 1] = "Top to bottom: kits, then upgrades, then sell." end
    if #upgrades > 0 and #equip == 0 then note[#note + 1] = "|cff66ff66Kept - might be upgrades:|r " .. table.concat(upgrades, ", ") end
    LP.note:SetText(table.concat(note, "\n"))
    if not kit and #equip == 0 and #sell == 0 and #upgrades == 0 then LP:Hide() return end
    LP:SetHeight(28 + (kit and 30 or 0) + (#equip > 0 and 30 or 0) + 30 + (LP.note:GetStringHeight() or 0) + 10)
    -- close with the vendor window (not parented to it: the kit button is a secure button)
    if not LP.hooked then
        LP.hooked = true
        MerchantFrame:HookScript("OnHide", function() if not InCombatLockdown() then LP:Hide() end end)
    end
    LP:ClearAllPoints()
    LP:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, 0)
    LP:Show()
end
ns.CraftLeftovers = UpdateLeftovers

equipBtn:SetScript("OnClick", function(self)
    if InCombatLockdown() or not self.list then return end
    local equipFn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    equipping = GetTime()
    -- best first; a slot only takes one, so later ones for the same slot are re-checked next time
    local used = {}
    for _, it in ipairs(self.list) do
        local _, _, _, _, slot = ns.GearCompare(it.link)
        local loc = GII and select(9, GII(it.link))
        local key = (loc == "INVTYPE_FINGER" or loc == "INVTYPE_TRINKET" or loc == "INVTYPE_WEAPON") and it.link or (slot or it.link)
        if not used[key] then
            used[key] = true
            pcall(equipFn, it.link, slot)
            ns.P(("equipped %s (+%d%%)."):format(it.link, math.floor(it.pct + 0.5)))
        end
    end
end)
equipBtn:SetScript("OnEnter", function(self)
    if not self.list then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Crafted upgrades for " .. ((ns.GearSpec and ns.GearSpec()) or "you"), 1, 0.82, 0)
    for _, it in ipairs(self.list) do GameTooltip:AddDoubleLine(it.link, ("+%d%%"):format(math.floor(it.pct + 0.5)), 1, 1, 1, 0.2, 1, 0.2) end
    GameTooltip:AddLine("Scored with your weights on the Gear tab. What you take off goes to your bags.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
equipBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

sellBtn:SetScript("OnClick", function(self)
    local list = self.list
    if not (list and #list > 0 and MerchantOpen()) then return end
    local sellFn = (CT and CT.UseContainerItem) or UseContainerItem
    for i, it in ipairs(list) do
        C_Timer.After((i - 1) * 0.15, function()
            if MerchantOpen() then pcall(sellFn, it.bag, it.slot) end
        end)
    end
    ns.P(("selling %d crafted leftovers. Changed your mind? They're in the vendor's Buyback tab."):format(#list))
end)
sellBtn:SetScript("OnEnter", function(self)
    if not (self.list and #self.list > 0) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Will sell:", 1, 0.82, 0)
    for i, it in ipairs(self.list) do
        if i > 20 then GameTooltip:AddLine(("...and %d more"):format(#self.list - 20), 0.7, 0.7, 0.7) break end
        GameTooltip:AddLine((it.count > 1 and (it.count .. "x ") or "") .. it.link, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Only gear and armor kits your professions made that no recipe of yours uses. Food, bandages, "
        .. "potions and materials are never sold. Keep something: /ucraft keep [shift-click the item].", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
sellBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local pendingRefresh = false
local SoonRefresh
function ns.CraftRefresh() if W:IsShown() or LP:IsShown() then SoonRefresh() end end   -- the Gear module: stats finished loading
function SoonRefresh()
    if pendingRefresh then return end
    pendingRefresh = true
    C_Timer.After(0.3, function()
        pendingRefresh = false
        ns.Guard("Crafting", Refresh)
        if MerchantOpen() then ns.Guard("Crafting", UpdateLeftovers) end
    end)
end

ev:SetScript("OnEvent", function(_, event, arg1)
    if not db or not db.craft.enabled then return end
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_ProfessionsBook" then
            if ProfessionsBookFrame then ProfessionsBookFrame:HookScript("OnShow", function()
                ns.Guard("Crafting", UpdateBookButtons)
                C_Timer.After(0.1, function() ns.Guard("Crafting", UpdateBookButtons) end)
            end) end
            ns.Guard("Crafting", UpdateBookButtons)
        elseif arg1 == "Blizzard_Professions" or arg1 == "Blizzard_TradeSkillUI" then
            ns.Guard("Crafting", AddLazyButton)
        end
    elseif event == "TRADE_SKILL_SHOW" then
        ns.Guard("Crafting", AddLazyButton)
        local want = openWanted or (Tabbed() and db.craft.openTab) or (not Tabbed() and db.craft.autoShow)
        openWanted = false
        if want then C_Timer.After(0.2, function() ns.ShowCraftHelper(true) end) end
    elseif event == "TRADE_SKILL_CLOSE" then
        W:Hide()
        if GP:IsShown() and not GP.moved then GP:Hide() end
    elseif event == "AUCTION_HOUSE_SHOW" then
        GP.closedHere = false
        C_Timer.After(1.0, function() ns.Guard("Crafting", GoalAtShop) end)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if GP:IsShown() and not W:IsShown() then GP:Hide() end
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        ns.Guard("Crafting", ScanMerchant)
        if event == "MERCHANT_SHOW" then
            C_Timer.After(0.1, function() ns.Guard("Crafting", UpdateLeftovers) end)
            GP.closedHere = false
            C_Timer.After(1.0, function() ns.Guard("Crafting", GoalAtShop) end)
        end
        SoonRefresh()
    elseif event == "MERCHANT_CLOSED" then
        wipe(merchantHas)
        if GP:IsShown() and not W:IsShown() then GP:Hide() end
        if not InCombatLockdown() then LP:Hide() end
        SoonRefresh()
    elseif (event == "EQUIP_BIND_CONFIRM" or event == "AUTOEQUIP_BIND_CONFIRM") and GetTime() - equipping < 3 then
        -- you clicked "Equip crafted upgrades": these are your own crafts, so say yes to "this will bind"
        if EquipPendingItem then pcall(EquipPendingItem, arg1) end
        if StaticPopup_Hide then StaticPopup_Hide("EQUIP_BIND") StaticPopup_Hide("AUTOEQUIP_BIND") end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        if LP:IsShown() or MerchantOpen() then ns.Guard("Crafting", UpdateLeftovers) end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if arg1 and waitingItems[arg1] then
            waitingItems[arg1] = nil
            SoonRefresh()
        end
    elseif event == "SKILL_LINES_CHANGED" then
        if not InCombatLockdown() then ns.Guard("Crafting", UpdateBookButtons) end
        SoonRefresh()
    else
        SoonRefresh()
    end
end)

SLASH_UGLYUICRAFT1 = "/ucraft"
SlashCmdList.UGLYUICRAFT = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    if cmd and cmd:lower() == "keep" then
        local id = tonumber(rest:match("item:(%d+)") or rest:match("^(%d+)$") or "")
        if not id then ns.P("/ucraft keep [shift-click an item] - toggles never selling it.") return end
        db.craft.keep[id] = not db.craft.keep[id] or nil
        ns.P(("%s will %s."):format(ItemName(id), db.craft.keep[id] and "never be sold" or "be sold with the leftovers again"))
        if MerchantOpen() then ns.Guard("Crafting", UpdateLeftovers) end
        return
    end
    if cmd and cmd:lower() == "goal" then
        local v = tonumber(rest)
        ns.ShowCraftGoal(true)
        if v then SetGoal(v) end
        return
    end
    ns.ShowCraftHelper()
end

---------------------------------------------------------------------------
-- Cost to craft, on item tooltips. Opening a profession saves its recipes (for all your characters):
--   db.craft.book[item made][recipeID] = { q = how many it makes, { amount, itemID, other itemID that also works... }, ... }
---------------------------------------------------------------------------
do
local unread = true      -- this profession window's recipes still need saving
local queued, last
local function SaveRecipes()
    if not (db and TS and TS.GetAllRecipeIDs and TS.GetRecipeInfo and TS.GetRecipeSchematic) then return end
    -- somebody else's profession, opened from a chat link or the guild list
    if TS.IsTradeSkillLinked and ns.Truthy(TS.IsTradeSkillLinked()) then return end
    if TS.IsTradeSkillGuild and ns.Truthy(TS.IsTradeSkillGuild()) then return end
    local ok, ids = pcall(TS.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" or not ids[1] then return end
    local which = #ids .. ":" .. tostring(ids[1])          -- another profession in the same window
    if which == last and not unread then return end
    last = which
    for _, id in ipairs(ids) do
        local okI, info = pcall(TS.GetRecipeInfo, id)
        if okI and info and info.learned and not info.disabled and not info.isRecraft and not info.isDummyRecipe
            and not info.isGatheringRecipe and not info.isSalvageRecipe then
            local okS, sch = pcall(TS.GetRecipeSchematic, id, false)
            local out = okS and sch and sch.outputItemID
            if out and sch.reagentSlotSchematics then
                local rec = { q = math.max(1, tonumber(sch.quantityMin) or 1) }
                for _, slot in ipairs(sch.reagentSlotSchematics) do
                    local amount = slot.quantityRequired
                    if (slot.reagentType == 1 or slot.required) and amount and amount > 0 and slot.reagents then
                        local need = { amount }
                        for _, r in ipairs(slot.reagents) do
                            need[#need + 1] = r.itemID or (r.reagent and r.reagent.itemID)
                        end
                        if need[2] then rec[#rec + 1] = need end
                    end
                end
                if rec[1] then
                    db.craft.book[out] = db.craft.book[out] or {}
                    db.craft.book[out][id] = rec
                    unread = false
                end
            end
        end
    end
end
local function SaveSoon()
    if queued then return end
    queued = true
    C_Timer.After(0.6, function() queued = false ns.Guard("Crafting", SaveRecipes) end)
end
local bf = CreateFrame("Frame")
bf:SetScript("OnEvent", function(_, event)
    if not (db and db.craft.enabled) then return end
    if event ~= "TRADE_SKILL_LIST_UPDATE" then unread = true end   -- a window opened, or you learned a recipe
    SaveSoon()
end)
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
    pcall(bf.RegisterEvent, bf, e)
end

-- what making one costs: copper, whatever has no price ({ itemID -> amount }, nil when it's all known), and
-- whether an old auction price is in there. Materials you can make yourself count at whichever is cheaper,
-- buying or making them. nil = nobody of yours can make it.
local busy = {}
function ns.CraftCost(id, depth)
    local recipes = db and db.craft.enabled and type(db.craft.book) == "table" and db.craft.book[id]
    depth = depth or 0
    if not recipes or busy[id] or depth > 3 then return nil end
    busy[id] = true
    local cost, missing, old, holes
    for _, rec in pairs(recipes) do
        local c, m, o, h = 0, nil, false, 0
        for _, need in ipairs(rec) do
            local best, bestOld
            for i = 2, #need do
                local p, src = BuyPrice(need[i])
                if p and p <= 0 then p = nil end      -- the game hasn't loaded the item yet
                local pOld = src == "ah-old"
                local mk, mkMissing, mkOld = ns.CraftCost(need[i], depth + 1)
                if mk and not mkMissing and (not p or mk < p) then p, pOld = mk, mkOld end
                if p and (not best or p < best) then best, bestOld = p, pOld end
            end
            if best then c, o = c + best * need[1], o or bestOld
            else m = m or {} m[need[2]] = (m[need[2]] or 0) + need[1] h = h + 1 end
        end
        c = c / rec.q
        if not cost or h < holes or (h == holes and c < cost) then cost, missing, old, holes = c, m, o, h end
    end
    busy[id] = nil
    return cost, missing, old
end

-- the best thing to do with one of this material besides selling it: what it brings per unit once crafted (copper, after
-- paying for the other materials), what to make, and "auction" or "vendor". nil = nothing we know prices for.
function ns.CraftUse(id)
    if not (db and db.craft.enabled and type(db.craft.book) == "table") then return nil end
    local best, bestOut, how
    for out, recipes in pairs(db.craft.book) do
        local vendor, bind = SellPrice(out), select(14, GII(out))
        local ah, _, stale
        if ns.AHPrice and bind ~= 1 then ah, _, stale = ns.AHPrice(out) end
        local brings = ah and not stale and ah * 0.95 or 0
        local way = brings > vendor and "auction" or "vendor"
        brings = math.max(brings, vendor)
        for _, rec in pairs(brings > 0 and recipes or {}) do
            local mine, other = 0, 0
            for _, need in ipairs(rec) do
                local this
                for i = 2, #need do if need[i] == id then this = true end end
                if this then mine = mine + need[1] else
                    local p
                    for i = 2, #need do
                        local b = BuyPrice(need[i])
                        if b and b > 0 and (not p or b < p) then p = b end
                    end
                    other = other and p and other + p * need[1] or nil
                end
            end
            if mine > 0 and other then
                local each = (brings * rec.q - other) / mine
                if each > 0 and (not best or each > best) then best, bestOut, how = each, out, way end
            end
        end
    end
    return best, bestOut, how
end

local LABEL = "|cff33ccffUglyUI|r "
local function AddCost(tip, data)
    if not (db and db.craft.enabled and db.craft.tooltip ~= false) or not tip.GetItem then return end
    local _, link = tip:GetItem()
    link = ns.Known(link)
    local id = link and tonumber(link:match("item:(%d+)")) or (data and tonumber(ns.Known(data.id)))
    local cost, missing, old = ns.CraftCost(id or 0)
    if not cost then return end
    local function Line(l, r) tip:AddDoubleLine(LABEL .. l, r, 1, 1, 1, 1, 1, 1) end
    if missing then
        local names = {}
        for m, n in pairs(missing) do names[#names + 1] = (n > 1 and n .. " " or "") .. ItemName(m) end
        table.sort(names)
        for i = #names, 4, -1 do names[i] = nil names[4] = "..." end
        Line("Cost to craft", cost > 0 and "more than " .. Money(cost) or "|cff888888no prices yet|r")
        tip:AddLine("No price for " .. table.concat(names, ", "), 0.53, 0.53, 0.53, true)
    else
        Line("Cost to craft", Money(cost) .. (old and " |cff888888(old prices)|r" or ""))
        local p, _, stale
        if ns.AHPrice then p, _, stale = ns.AHPrice(id) end
        if p and not stale and not old and select(14, GII(id)) ~= 1 then
            local gain = math.floor(p * 0.95 - cost + 0.5)    -- after the auction house's cut
            Line("Craft and auction it", gain >= 1 and "|cff33ff33+|r" .. Money(gain)
                or gain <= -1 and "|cffff6666-|r" .. Money(-gain) or "|cff888888breaks even|r")
        end
    end
    tip:Show()
end
function ns.HookCraftTips()
    ns.HookCraftTips = function() end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            if tip == GameTooltip or tip == ItemRefTooltip then ns.Guard("Crafting", AddCost, tip, data) end
        end)
    else
        for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tip and tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self) ns.Guard("Crafting", AddCost, self) end) end
        end
    end
end

-- for the Treasurer's "Craft mats" scan: every material your recipes use that can be on the auction house
-- (vendor goods and soulbound things left out), or with made = true the things you can make.
-- Also says how many are left out because the game is still loading them.
function ns.CraftScanList(made)
    local list, seen, loading = {}, {}, 0
    local function Add(id)
        if seen[id] or (not made and IsVendor(id)) then return end
        seen[id] = true
        local name = ItemNameOrNil(id)
        if not name then loading = loading + 1 return end
        local class, _, bind = select(12, GII(id))
        if class == 12 or bind == 1 or bind == 4 then return end
        list[#list + 1] = { id = id, name = name }
    end
    for out, recipes in pairs(db and db.craft.enabled and db.craft.book or {}) do
        if made then Add(out) else
            for _, rec in pairs(recipes) do
                for _, need in ipairs(rec) do for i = 2, #need do Add(need[i]) end end
            end
        end
    end
    return list, loading
end
end

local function Tables()
    db.craft.book = type(db.craft.book) == "table" and db.craft.book or {}          -- item -> the recipes that make it
    db.craft.vendor = type(db.craft.vendor) == "table" and db.craft.vendor or {}    -- itemID -> vendor buy price
    db.craft.learned = type(db.craft.learned) == "table" and db.craft.learned or {}  -- recipeID -> {y,g,x} seen
    db.craft.seen = type(db.craft.seen) == "table" and db.craft.seen or {}          -- recipeID -> last color + skill
    db.craft.made = type(db.craft.made) == "table" and db.craft.made or {}          -- items your recipes make
    db.craft.reagents = type(db.craft.reagents) == "table" and db.craft.reagents or {} -- items your recipes use
    db.craft.keep = type(db.craft.keep) == "table" and db.craft.keep or {}          -- never sell these
    db.craft.sold = type(db.craft.sold) == "table" and db.craft.sold or {}          -- recipe -> {vendor,zone,favor} seen for sale
    db.craft.patternIDs = type(db.craft.patternIDs) == "table" and db.craft.patternIDs or {} -- recipe -> pattern itemID
end

function M.init()
    db = ns.GetDB()
    Tables()
    ns.HookCraftTips()
    for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE",
                         "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "BANKFRAME_OPENED",
                         "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED",
                         "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "EQUIP_BIND_CONFIRM", "AUTOEQUIP_BIND_CONFIRM",
                         "GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
    -- the book / profession window may already be loaded
    if ProfessionsBookFrame then
        ProfessionsBookFrame:HookScript("OnShow", function() ns.Guard("Crafting", UpdateBookButtons) end)
    end
    if ProfessionsFrame or TradeSkillFrame then ns.Guard("Crafting", AddLazyButton) end
end

function M.apply()
    db = ns.GetDB()
    Tables()
    if not db.craft.enabled then W:Hide() end
    ns.Guard("Crafting", UpdateBookButtons)
    if W:IsShown() then ns.Guard("Crafting", Refresh) end
end

function M.resetPositions()
    W.moved = nil
    db = ns.GetDB()
    Tables()
    db.craft.scale = 1
end
