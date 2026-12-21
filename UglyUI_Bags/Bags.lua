-- UglyUI - Bags
-- One window for all your bags (instead of Blizzard's separate or combined bags):
--   * your bag slots across the top - drag a new bag onto one to equip it, hover one to light up its slots
--   * search box, sort button, free slots, your gold (hover: every character's gold + total)
--   * a small "bags almost full" warning in the lower right when you're running out of room
-- Opens with your normal bag key. The bank is left to Blizzard's window for now.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "bags",
    defaults = {
        enabled   = true,
        columns   = 10,
        scale     = 1,
        showSlots = true,     -- bag slot strip at the top
        warn      = true,     -- "bags almost full" warning
        warnAt    = 4,        -- free slots left when the warning shows
        questIcons = true,    -- a "!" on items that start a quest, a "?" badge + gold border on other quest items
        bankIcons = true,     -- while the bank is open, a bank badge on things you could put away
        trashIcons = true,    -- when bags are nearly full, a copper coin on grey junk that's worth almost nothing
        trashAt   = 2,        -- ...at this many free slots or fewer
        trashMax  = 100,      -- ...worth this much or less (copper, whole stack); if nothing is, the cheapest grey item
        trashFood = true,     -- ...and food, drink and bandages you've outgrown (10+ levels below you, cheap)
        altCompare = true,    -- Alt on a ring/trinket/one-hand: compare with one slot (tap Alt to switch); Alt-right-click equips there
        bankRules = {         -- which things count (it's a matter of taste, so each rule can be switched off)
            patterns  = true, -- recipes / patterns for your professions that your skill can't use yet
            otherProf = false,-- recipes for professions you don't have (often better sold)
            later     = true, -- gear for a later level
            unusedMats = true,-- trade goods none of your recipes use
            boundGear = true, -- soulbound gear that isn't an upgrade (can't go on the auction house)
        },
        alts      = {},       -- ["Name-Realm"] = { gold, class, level, t }
        ignore    = {},       -- [bag] = true: the Sort button leaves this bag alone
        assign    = {},       -- [bag] = "equip" | "consumable" | "trade" | "junk" | "quest": sorting fills it with those first
        point     = nil,      -- saved window position
        warnPoint = nil,
    },
}
ns.RegisterModule(M)

local CT = C_Container
local FIRST_BAG = 0
local LAST_BAG = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
local SIZE, GAP = 37, 4

local function NumSlots(bag) return ((CT and CT.GetContainerNumSlots) or GetContainerNumSlots)(bag) or 0 end
local function ItemInfo(bag, slot)
    if CT and CT.GetContainerItemInfo then
        local t = CT.GetContainerItemInfo(bag, slot)
        if t then return t.iconFileID, t.stackCount, t.isLocked, t.quality, t.hyperlink, t.itemID end
        return
    end
    local icon, count, locked, quality, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    return icon, count, locked, quality, link, id
end
local function FreeSlots(bag)
    local f = (CT and CT.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local free, family = f(bag)
    return free or 0, family or 0
end
local function BagInvID(bag)
    if bag == 0 then return nil end
    local f = (CT and CT.ContainerIDToInventoryID) or ContainerIDToInventoryID
    local ok, id = pcall(f, bag)
    return ok and id or nil
end

local function Money(c)
    c = math.floor(c or 0)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 or g > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    out[#out + 1] = cp .. "|cffeda55fc|r"
    return table.concat(out, " ")
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIBags", UIParent)
W:SetFrameStrata("MEDIUM")
W:SetToplevel(true)
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:Hide()
tinsert(UISpecialFrames, "UglyUIBags")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
W.title:SetPoint("TOPLEFT", 10, -9)
W.title:SetText("Bags")
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", function(self) self:StartMoving() end)
W:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.bags.point = { p, rp, x, y }
end)

local function SmallBtn(parent, w, h, text, onClick, tip)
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

local close = SmallBtn(W, 20, 20, "X", function() W:Hide() end, "Close (Esc or your bag key)")
close:SetPoint("TOPRIGHT", -5, -5)
local slotsToggle = SmallBtn(W, 44, 20, "Bags", nil, "Show or hide your bag slots. Drag a new bag onto a slot to equip it.")
slotsToggle:SetPoint("RIGHT", close, "LEFT", -4, 0)
---------------------------------------------------------------------------
-- Sorting: our own, so the result reads left to right, top to bottom in this window -
-- gear, then potions & food, trade goods, recipes, quest items, the rest, gray junk last.
-- Profession bags (leatherworking, herbs, enchanting...) get filled first with what fits in them.
-- Stacks get merged first. One swap at a time (the game needs a moment per move).
---------------------------------------------------------------------------
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GIF = (C_Item and C_Item.GetItemFamily) or GetItemFamily
local CLASS_ORDER = { [2] = 1, [4] = 2, [0] = 3, [7] = 4, [5] = 5, [9] = 6, [12] = 7, [15] = 8, [1] = 9, [6] = 10, [11] = 11, [13] = 12 }
local ASSIGN = {
    { key = "equip", name = "Equipment", flag = "ClassEquipment", fallback = 2,
      test = function(c) return c == 2 or c == 4 end },
    { key = "consumable", name = "Consumables", flag = "ClassConsumables", fallback = 4, test = function(c) return c == 0 end },
    { key = "trade", name = "Trade goods", flag = "ClassProfessionGoods", fallback = 8, test = function(c) return c == 7 or c == 5 end },
    { key = "quest", name = "Quest items", flag = "ClassQuestItems", fallback = 32, test = function(c) return c == 12 end },
    { key = "junk", name = "Junk", flag = "ClassJunk", fallback = 16, test = function(_, q) return q == 0 end },
}
local function Flag(name, fallback) return (Enum and Enum.BagSlotFlags and Enum.BagSlotFlags[name]) or fallback end

-- can this item go in a bag of this family? (0 = normal bag, anything goes)
local function Fits(item, family)
    if (family or 0) == 0 then return true end
    if not item then return true end
    if item.classID == 1 then return false end   -- bags never go inside special bags
    local ok, f = pcall(GIF, item.id)
    f = ok and tonumber(f) or 0
    return bit.band(f, family) ~= 0
end

local sorting
local function SortKey(id, count, quality)
    local name, _, q, ilvl, _, _, _, _, _, _, _, classID, subID = GII(id)
    q = quality or q or 1
    local junk = q == 0 and 1 or 0
    return { junk, CLASS_ORDER[classID or 15] or 20, subID or 0, -(q or 0), -(ilvl or 0), name or "", -(count or 1), id }, classID, q
end
local function Less(a, b)
    for k = 1, #a.key do
        if a.key[k] ~= b.key[k] then return a.key[k] < b.key[k] end
    end
    return false
end

-- the bags we may move things in, as an ordered list of { bag, slot, family }
local function SortSlots()
    local list = {}
    for bag = FIRST_BAG, LAST_BAG do
        local _, family = FreeSlots(bag)
        if not db.bags.ignore[bag] then
            for slot = 1, NumSlots(bag) do list[#list + 1] = { bag = bag, slot = slot, family = family or 0 } end
        end
    end
    return list
end

local function Busy()
    if CursorHasItem and CursorHasItem() then return true end
    for bag = FIRST_BAG, LAST_BAG do
        for slot = 1, NumSlots(bag) do
            local _, _, locked = ItemInfo(bag, slot)
            if locked then return true end
        end
    end
end

local function pickup(bag, slot) local f = (CT and CT.PickupContainerItem) or PickupContainerItem return f(bag, slot) end

-- one step: merge two partial stacks, or move one item where it belongs. false = done.
local function SortStep()
    local slots = SortSlots()
    local items = {}
    for _, p in ipairs(slots) do
        local _, count, _, quality, _, id = ItemInfo(p.bag, p.slot)
        if id then
            local key, classID, q = SortKey(id, count, quality)
            p.item = { id = id, count = count or 1, key = key, classID = classID, q = q }
            items[#items + 1] = p.item
        else
            p.item = nil
        end
    end
    -- merge partial stacks of the same thing
    local seen = {}
    for _, p in ipairs(slots) do
        local it = p.item
        if it then
            local max = select(8, GII(it.id)) or 1
            if max > 1 and it.count < max then
                local other = seen[it.id]
                if other then
                    pickup(p.bag, p.slot)
                    pickup(other.bag, other.slot)
                    return true
                end
                seen[it.id] = p
            end
        end
    end
    -- where everything should go: profession bags take what fits them, assigned bags take their kind,
    -- the rest fills the normal bags
    table.sort(items, Less)
    local target, used = {}, {}
    local function take(test)
        for k, it in ipairs(items) do
            if not used[k] and (not test or test(it)) then used[k] = true return it end
        end
    end
    for _, p in ipairs(slots) do
        if p.family ~= 0 then
            target[p] = take(function(it) return Fits(it, p.family) end) or false
        end
    end
    for _, p in ipairs(slots) do
        local a = db.bags.assign[p.bag]
        if a and p.family == 0 then
            for _, def in ipairs(ASSIGN) do
                if def.key == a then target[p] = take(function(it) return def.test(it.classID, it.q) end) or false end
            end
        end
    end
    for _, p in ipairs(slots) do if target[p] == nil then target[p] = take() or false end end
    -- assigned bags that ran out of their kind take leftovers at the end (profession bags don't)
    for _, p in ipairs(slots) do
        if target[p] == false and p.family == 0 then local it = take() if it then target[p] = it end end
    end
    -- first slot holding the wrong thing: bring the right thing there (only if what's there fits where it goes)
    local function same(a, b) return a and b and a.id == b.id and a.count == b.count end
    for i, p in ipairs(slots) do
        local want = target[p]
        if want and not same(p.item, want) then
            for j = 1, #slots do
                local q = slots[j]
                if j ~= i and same(q.item, want) and not same(target[q], q.item) and Fits(p.item, q.family) then
                    pickup(q.bag, q.slot)
                    pickup(p.bag, p.slot)
                    if CursorHasItem and CursorHasItem() then pickup(q.bag, q.slot) end   -- the swapped item goes back where q was
                    return true
                end
            end
        end
    end
    return false
end

local sorter = CreateFrame("Frame", "UglyUIBagSorter")
sorter:Hide()
sorter:SetScript("OnUpdate", function(self, dt)
    self.t = (self.t or 0) + dt
    if self.t < 0.12 then return end
    self.t = 0
    if InCombatLockdown() then sorting = nil self:Hide() ns.P("sorting stopped - you're in combat.") return end
    if Busy() then
        self.wait = (self.wait or 0) + 1
        if self.wait > 60 then sorting = nil self:Hide() ClearCursor() end
        return
    end
    self.wait = 0
    sorting.steps = sorting.steps + 1
    if sorting.steps > 400 or not SortStep() then
        sorting = nil
        self:Hide()
        if ns.BagsRefresh then ns.BagsRefresh() end
    end
end)

local function StartSort()
    if InCombatLockdown() then ns.P("can't sort in combat.") return end
    if sorting then sorting = nil sorter:Hide() return end
    sorting = { steps = 0 }
    sorter.t, sorter.wait = 0, 0
    sorter:Show()
end

ns.BagsSort = StartSort
local sortBtn = SmallBtn(W, 40, 20, "Sort", function() StartSort() end,
    "Sort your bags: gear, then consumables, trade goods, recipes, quest items, the rest, gray junk last - and merges stacks. "
    .. "Profession bags get filled with what belongs in them. "
    .. "Right-click a bag slot at the top to keep a bag out of sorting or give it a kind of item.")
sortBtn:SetPoint("RIGHT", slotsToggle, "LEFT", -4, 0)
-- "Bank marked": only while your bank is open (its click is set up with the bank badges further down)
local bankBtn = SmallBtn(W, 92, 20, "Bank marked", nil,
    "Moves everything with a bank badge into your bank. Choose which kinds get a badge on the Bags settings tab.")
bankBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
bankBtn:Hide()

-- search
local search = CreateFrame("EditBox", "UglyUIBagsSearch", W, "InputBoxTemplate")
search:SetSize(110, 18)
search:SetAutoFocus(false)
search:SetPoint("RIGHT", sortBtn, "LEFT", -10, 0)
search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
search.hint:SetPoint("LEFT", 2, 0)
search.hint:SetText("Search")

-- bag slot strip
local strip = CreateFrame("Frame", nil, W)
strip:SetHeight(30)
local bagSlots = {}

-- footer: free slots + gold
W.free = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
W.free:SetPoint("BOTTOMLEFT", 10, 8)
local gold = CreateFrame("Button", nil, W)
gold:SetSize(160, 16)
gold:SetPoint("BOTTOMRIGHT", -10, 6)
gold.t = gold:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
gold.t:SetPoint("RIGHT")
gold.t:SetJustifyH("RIGHT")

---------------------------------------------------------------------------
-- Item buttons (Blizzard's own bag button template, so clicking, dragging, using, selling and
-- tooltips all work exactly like normal bags)
---------------------------------------------------------------------------
local bagFrames, buttons = {}, {}   -- bagFrames[bag] = holder (ID = bag); buttons[bag][slot]
local order = {}                    -- all buttons in display order

local function BagFrame(bag)
    local f = bagFrames[bag]
    if f then return f end
    f = CreateFrame("Frame", "UglyUIBagsBag" .. (bag + 1), W)
    f:SetID(bag)
    f:SetAllPoints(W)
    function f:GetBagID() return bag end   -- our own frame: the template asks its parent for the bag
    bagFrames[bag] = f
    buttons[bag] = {}
    return f
end

---------------------------------------------------------------------------
-- Alt compare: hover a ring, trinket or one-hand weapon and press Alt to compare it with just ONE of the two
-- slots; press Alt again for the other. Alt-right-click puts it in the slot you were looking at (out of combat).
---------------------------------------------------------------------------
local PAIRS = { INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 } }
local PAIR_NAME = { [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2", [16] = "Main hand", [17] = "Off hand" }
local altPick = {}        -- [equip type] = 1 or 2: the slot you last looked at
local altHover, altOn     -- the bag button under the mouse; true while Alt compare is showing
local altWant             -- Alt is held over a pair item: keep the comparison up
local function PairFor(b)
    if not (b and b.uglyBag and b.GetID) then return end
    local link = CT and CT.GetContainerItemLink and CT.GetContainerItemLink(b.uglyBag, b:GetID())
    if not link then return end
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, equipLoc = pcall(inst, link)
    local pair = ok and PAIRS[equipLoc]
    if pair then return pair, equipLoc, link end
end
local function HideCompare()
    altOn = false
    for _, t in ipairs({ _G.ShoppingTooltip1, _G.ShoppingTooltip2 }) do if t then t:Hide() end end
end
local function ShowCompare(b)
    local pair, loc = PairFor(b)
    if not (pair and GameTooltip:IsOwned(b)) then return end
    local slot = pair[altPick[loc] or 1]
    local st = _G.ShoppingTooltip1
    if not st then return end
    if _G.ShoppingTooltip2 then _G.ShoppingTooltip2:Hide() end
    st:SetOwner(GameTooltip, "ANCHOR_NONE")
    st:ClearAllPoints()
    st:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 2, 0)
    if GetInventoryItemLink("player", slot) then
        st:SetInventoryItem("player", slot)
    else
        st:AddLine("Empty", 0.6, 0.6, 0.6)
    end
    st:AddLine(("|cff33ccffUglyUI:|r comparing with %s - tap Alt for %s. Alt-right-click puts it here."):format(
        PAIR_NAME[slot], PAIR_NAME[pair[(altPick[loc] or 1) % 2 + 1]]), 1, 1, 1, true)
    st:Show()
    altOn = true
end
local altEv = CreateFrame("Frame")
altEv:RegisterEvent("MODIFIER_STATE_CHANGED")
altEv:SetScript("OnEvent", function(_, _, key, down)
    if key ~= "LALT" and key ~= "RALT" then return end
    local b = altHover
    if not (b and b:IsVisible() and db and db.bags.altCompare ~= false) then return end
    local _, loc = PairFor(b)
    if not loc then return end
    if down == 1 then
        if altOn then altPick[loc] = (altPick[loc] or 1) % 2 + 1 end   -- each new press flips to the other slot
        altWant = true
        ShowCompare(b)
    else
        altWant = false
        HideCompare()
    end
end)
-- the game refreshes the item tooltip a few times a second (and clears comparison tooltips when it does):
-- keep ours up while Alt is held
altEv.t = 0
altEv:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    if self.t < 0.05 then return end
    self.t = 0
    if not altWant then return end
    local b = altHover
    if not (b and b:IsVisible() and IsAltKeyDown()) then altWant = false HideCompare() return end
    local st1, st2 = _G.ShoppingTooltip1, _G.ShoppingTooltip2
    if not (st1 and st1:IsShown() and st1:GetOwner() == GameTooltip) or (st2 and st2:IsShown()) then ShowCompare(b) end
end)

local function AltEquip(b)
    local pair, loc = PairFor(b)
    if not pair then return false end
    if InCombatLockdown() then ns.P("can't swap gear in combat.") return true end
    local slot = pair[altPick[loc] or 1]
    ClearCursor()
    if CT and CT.PickupContainerItem then CT.PickupContainerItem(b.uglyBag, b:GetID()) else PickupContainerItem(b.uglyBag, b:GetID()) end
    PickupInventoryItem(slot)
    if CursorHasItem() then ClearCursor() end
    ns.P(("put it in %s."):format(PAIR_NAME[slot]))
    return true
end
local function AltCompareSetup(b, bag)
    b.uglyBag = bag
    b:HookScript("OnEnter", function(self)
        altHover = self
        if IsAltKeyDown() and db and db.bags.altCompare ~= false and PairFor(self) then altWant = true C_Timer.After(0, function() if altHover == self then ShowCompare(self) end end) end
    end)
    b:HookScript("OnLeave", function(self) if altHover == self then altHover = nil end altWant = false HideCompare() end)
    local orig = b:GetScript("OnClick")
    b:SetScript("OnClick", function(self, btn, ...)
        if btn == "RightButton" and IsAltKeyDown() and db and db.bags.altCompare ~= false and not CursorHasItem() and AltEquip(self) then return end
        if orig then return orig(self, btn, ...) end
    end)
end

local function ItemButton(bag, slot)
    local b = buttons[bag] and buttons[bag][slot]
    if b then return b end
    local parent = BagFrame(bag)
    local ok
    ok, b = pcall(CreateFrame, "ItemButton", ("UglyUIBagsItem%d_%d"):format(bag + 1, slot), parent, "ContainerFrameItemButtonTemplate")
    if not ok or not b then
        b = CreateFrame("Button", ("UglyUIBagsItem%d_%d"):format(bag + 1, slot), parent, "ContainerFrameItemButtonTemplate")
    end
    b:SetID(slot)
    if b.SetBagID then pcall(b.SetBagID, b, bag) end
    b:SetSize(SIZE, SIZE)
    -- plain dark slot instead of the template's bluish slot art
    local nt = b.GetNormalTexture and b:GetNormalTexture()
    if nt then nt:SetAlpha(0) end
    b.uglySlot = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.uglySlot:SetAllPoints()
    b.uglySlot:SetColorTexture(0.06, 0.06, 0.09, 0.9)
    for _, k in ipairs({ "NewItemTexture", "BattlepayItemTexture" }) do
        local t = b[k]
        if type(t) == "table" and t.Show then hooksecurefunc(t, "Show", function(self) self:Hide() end) end
    end
    pcall(AltCompareSetup, b, bag)
    buttons[bag][slot] = b
    return b
end

-- the template's "new item" glow (and friends): Blizzard's bags clear the new flag when they close,
-- ours didn't, so the glow kept coming back. Hide it and clear the flag.
local NOISE = { "NewItemTexture", "BattlepayItemTexture", "ExtendedSlot", "ItemContextOverlay", "flash" }
local function Quiet(b, bag, slot)
    for _, k in ipairs(NOISE) do local t = b[k] if type(t) == "table" and t.Hide then t:Hide() end end
    for _, k in ipairs({ "flashAnim", "newitemglowAnim" }) do
        local a = b[k] if type(a) == "table" and a.Stop then a:Stop() end
    end
    local nt = b.GetNormalTexture and b:GetNormalTexture()
    if nt then nt:SetAlpha(0) end
    if C_NewItems and C_NewItems.IsNewItem and C_NewItems.RemoveNewItem then
        local ok, new = pcall(C_NewItems.IsNewItem, bag, slot)
        if ok and new then pcall(C_NewItems.RemoveNewItem, bag, slot) end
    end
end

-- Quest badge: "!" = starts a quest you don't have yet, gold "?" = quest item (or one you're already on)
local QUEST_BANG = "Interface\\GossipFrame\\AvailableQuestIcon"
local QUEST_ITEM = "Interface\\GossipFrame\\ActiveQuestIcon"
local function QuestState(bag, slot, id)
    if CT and CT.GetContainerItemQuestInfo then
        local ok, info = pcall(CT.GetContainerItemQuestInfo, bag, slot)
        if ok and type(info) == "table" then
            if info.questID and not info.isActive then return "start" end
            if info.isQuestItem or info.questID then return "quest" end
        end
    elseif GetContainerItemQuestInfo then
        local ok, isQuest, questID, isActive = pcall(GetContainerItemQuestInfo, bag, slot)
        if ok then
            if questID and not isActive then return "start" end
            if isQuest or questID then return "quest" end
        end
    end
    if id and GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(GetItemInfoInstant, id)
        if ok and classID == 12 then return "quest" end   -- Quest item class
    end
end
---------------------------------------------------------------------------
-- Bank badges: while your bank is open, mark things you don't need to carry (each rule can be turned off)
---------------------------------------------------------------------------
local bankOpen = false
local BANK_ICON = "Interface\\Minimap\\Tracking\\Banker"
-- never: hearthstone and gathering / crafting tools
local KEEP = { [6948] = true, [7005] = true, [2901] = true, [5956] = true, [6219] = true, [6256] = true, [12709] = true }

local scanTip
local function TooltipLines(bag, slot)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do if type(l.leftText) == "string" then out[#out + 1] = l.leftText end end
            return out
        end
    end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "UglyUIBagsScanTip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    end
    scanTip:ClearLines()
    if not pcall(scanTip.SetBagItem, scanTip, bag, slot) then return out end
    for i = 1, scanTip:NumLines() do
        local fs = _G["UglyUIBagsScanTipTextLeft" .. i]
        local t = fs and fs:GetText()
        if t then out[#out + 1] = t end
    end
    return out
end

local function MyProfessions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        for _, idx in ipairs({ GetProfessions() }) do
            if idx then
                local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                if ok and name then out[name] = rank or 0 end
            end
        end
    end
    return out
end

local function IsBound(bag, slot)
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        if ok and loc then
            local ok2, b = pcall(C_Item.IsBound, loc)
            if ok2 then return b and true or false end
        end
    end
    for _, t in ipairs(TooltipLines(bag, slot)) do if t == (ITEM_SOULBOUND or "Soulbound") then return true end end
    return false
end

-- why this could go in the bank, or nil
local function BankReason(bag, slot, id, link)
    if not (bankOpen and id and db and db.bags.bankIcons) or KEEP[id] then return nil end
    local R = db.bags.bankRules or {}
    if QuestState(bag, slot, id) then return nil end
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, equipLoc, _, classID = pcall(inst, id)
    if not ok then return nil end
    if classID == 9 and (R.patterns or R.otherProf) then
        -- "Requires Leatherworking (150)", unless you already know it
        local prof, need
        for _, t in ipairs(TooltipLines(bag, slot)) do
            if t == (ITEM_SPELL_KNOWN or "Already known") then return nil end
            local p, n = t:match("^Requires (.-) %((%d+)%)$")
            if p then prof, need = p, tonumber(n) end
        end
        if prof then
            local mine = MyProfessions()[prof]
            if mine and R.patterns and mine < need then
                return ("a %s recipe you can't use yet (needs %d, you have %d)"):format(prof, need, mine)
            elseif not mine and R.otherProf then
                return ("a recipe for %s, which you don't have"):format(prof)
            end
        end
        return nil
    end
    if (classID == 2 or classID == 4) and equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_BAG" then
        local status = ns.GearCompare and link and ns.GearCompare(link)
        local minLevel = GII and select(5, GII(link or id)) or 0
        if R.later and (status == "later" or (tonumber(minLevel) or 0) > (UnitLevel("player") or 1)) then
            return "gear for a later level"
        end
        if R.boundGear and status ~= "upgrade" and status ~= "later" and IsBound(bag, slot) then
            return "soulbound and not an upgrade (it can't go on the auction house)"
        end
        return nil
    end
    if (classID == 7 or classID == 5) and R.unusedMats then
        local C = db.craft
        -- only once the crafting helper has seen your recipes, so nothing gets marked by mistake
        if C and type(C.reagents) == "table" and next(C.reagents) then
            if C.reagents[id] or (C.made and C.made[id]) then return nil end
            return "a trade good none of your recipes use"
        end
    end
    return nil
end

local function BankBadge(b, bag, slot, id, link)
    local why = BankReason(bag, slot, id, link)
    b.uglyBankReason = why
    if not why then
        if b.uglyBank then b.uglyBank:Hide() b.uglyBankHalo:Hide() end
        return
    end
    if not b.uglyBank then
        b.uglyBankHalo = b:CreateTexture(nil, "OVERLAY", nil, 6)
        b.uglyBankHalo:SetTexture(ns.SOFT)
        b.uglyBankHalo:SetVertexColor(0, 0, 0, 0.9)
        b.uglyBankHalo:SetSize(26, 26)
        b.uglyBank = b:CreateTexture(nil, "OVERLAY", nil, 7)
        b.uglyBank:SetSize(16, 16)
        b.uglyBank:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -2, -2)
        b.uglyBank:SetTexture(BANK_ICON)
        b.uglyBankHalo:SetPoint("CENTER", b.uglyBank, "CENTER")
        b:HookScript("OnEnter", function(self)
            if self.uglyBankReason and bankOpen and GameTooltip:IsOwned(self) then
                GameTooltip:AddLine("|cff66ccffUglyUI: bank this|r - " .. self.uglyBankReason, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
    end
    b.uglyBank:Show()
    b.uglyBankHalo:Show()
end

-- "Bank marked": move every badged item into the bank, one at a time (the game drops item moves sent too fast)
local dumping = false
local function MarkedSlots()
    local list = {}
    for bag = FIRST_BAG, LAST_BAG do
        for slot = 1, NumSlots(bag) do
            local _, _, locked, _, link, id = ItemInfo(bag, slot)
            if id and not locked and BankReason(bag, slot, id, link) then list[#list + 1] = { bag = bag, slot = slot, id = id } end
        end
    end
    return list
end
local function DumpToBank()
    if dumping or not bankOpen then return end
    if InCombatLockdown() then ns.P("can't move items to the bank in combat.") return end
    local list = MarkedSlots()
    if #list == 0 then ns.P("nothing is marked to bank.") return end
    dumping = true
    local use = (CT and CT.UseContainerItem) or UseContainerItem
    local i, moved = 0, 0
    local function Step()
        i = i + 1
        local it = list[i]
        if not it or not bankOpen then
            dumping = false
            ns.P(("moved %d item%s to the bank."):format(moved, moved == 1 and "" or "s"))
            return
        end
        local _, _, _, _, _, id = ItemInfo(it.bag, it.slot)
        if id == it.id then
            pcall(use, it.bag, it.slot)          -- with the bank open, this puts it in the bank
            C_Timer.After(0.3, function()
                local _, _, _, _, _, still = ItemInfo(it.bag, it.slot)
                if still == it.id then
                    dumping = false
                    ns.P(("moved %d item%s - the bank looks full."):format(moved, moved == 1 and "" or "s"))
                    return
                end
                moved = moved + 1
                Step()
            end)
        else
            Step()
        end
    end
    Step()
end
bankBtn:SetScript("OnClick", DumpToBank)

-- show the button (with a count) only while the bank is open
local function UpdateBankButton()
    local show = bankOpen and db and db.bags.bankIcons
    bankBtn:SetShown(show and true or false)
    search:ClearAllPoints()
    search:SetPoint("RIGHT", show and bankBtn or sortBtn, "LEFT", -10, 0)
    if show then
        local n = #MarkedSlots()
        bankBtn.t:SetText(n > 0 and ("Bank marked (%d)"):format(n) or "Bank marked")
        bankBtn:SetWidth(n > 9 and 112 or 104)
        bankBtn:SetAlpha(n > 0 and 1 or 0.5)
    end
end

local function QuestBadge(b, bag, slot, id)
    local st = id and db and db.bags.questIcons and QuestState(bag, slot, id)
    if not st then
        if b.uglyQuest then b.uglyQuest:Hide() b.uglyQuestEdge:Hide() b.uglyQuestHalo:Hide() b.uglyQuestShadow:Hide() end
        return
    end
    if not b.uglyQuest then
        b.uglyQuestEdge = b:CreateTexture(nil, "OVERLAY", nil, 5)
        b.uglyQuestEdge:SetAllPoints()
        b.uglyQuestEdge:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.uglyQuestEdge:SetBlendMode("ADD")
        b.uglyQuestEdge:SetPoint("TOPLEFT", -12, 12)
        b.uglyQuestEdge:SetPoint("BOTTOMRIGHT", 12, -12)
        b.uglyQuest = b:CreateTexture(nil, "OVERLAY", nil, 7)
        b.uglyQuest:SetSize(18, 18)
        b.uglyQuest:SetPoint("TOPRIGHT", b, "TOPRIGHT", 3, 3)
        -- a dark halo and a black copy nudged down-right, so the mark reads on any item icon
        b.uglyQuestHalo = b:CreateTexture(nil, "OVERLAY", nil, 6)
        b.uglyQuestHalo:SetTexture(ns.SOFT)
        b.uglyQuestHalo:SetVertexColor(0, 0, 0, 0.95)
        b.uglyQuestHalo:SetSize(30, 30)
        b.uglyQuestHalo:SetPoint("CENTER", b.uglyQuest, "CENTER", 0, 0)
        b.uglyQuestShadow = b:CreateTexture(nil, "OVERLAY", nil, 6)
        b.uglyQuestShadow:SetSize(18, 18)
        b.uglyQuestShadow:SetPoint("CENTER", b.uglyQuest, "CENTER", 1.5, -1.5)
        b.uglyQuestShadow:SetVertexColor(0, 0, 0, 1)
    end
    b.uglyQuest:SetTexture(st == "start" and QUEST_BANG or QUEST_ITEM)
    b.uglyQuestShadow:SetTexture(st == "start" and QUEST_BANG or QUEST_ITEM)
    b.uglyQuestHalo:Show()
    b.uglyQuestShadow:Show()
    b.uglyQuestEdge:SetVertexColor(1, 0.82, 0, st == "start" and 0.9 or 0.6)
    b.uglyQuest:Show()
    b.uglyQuestEdge:Show()
end

---------------------------------------------------------------------------
-- Trash badges: bags nearly full and no time for a vendor? A copper coin on grey junk that's worth next to nothing
---------------------------------------------------------------------------
local TRASH_ICON = "Interface\\MoneyFrame\\UI-CopperIcon"
local trashSlots, trashCheapest = {}, nil   -- ["bag:slot"] = stack value in copper (filled by ScanTrash below)
local trashWhy = {}                         -- ["bag:slot"] = "food" | "bandage" for outgrown consumables

local function TrashBadge(b, bag, slot)
    local key = bag .. ":" .. slot
    local val = trashSlots[key]
    b.uglyTrash = val and { val = val, cheapest = key == trashCheapest, why = trashWhy[key] } or nil
    if not val then
        if b.uglyTrashIcon then b.uglyTrashIcon:Hide() b.uglyTrashHalo:Hide() end
        return
    end
    if not b.uglyTrashIcon then
        b.uglyTrashHalo = b:CreateTexture(nil, "OVERLAY", nil, 6)
        b.uglyTrashHalo:SetTexture(ns.SOFT)
        b.uglyTrashHalo:SetVertexColor(0, 0, 0, 0.9)
        b.uglyTrashHalo:SetSize(24, 24)
        b.uglyTrashIcon = b:CreateTexture(nil, "OVERLAY", nil, 7)
        b.uglyTrashIcon:SetSize(15, 15)
        b.uglyTrashIcon:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
        b.uglyTrashIcon:SetTexture(TRASH_ICON)
        b.uglyTrashHalo:SetPoint("CENTER", b.uglyTrashIcon, "CENTER")
        b:HookScript("OnEnter", function(self)
            local t = self.uglyTrash
            if t and GameTooltip:IsOwned(self) then
                local what = (t.why == "food" and ", food or drink you've outgrown") or (t.why == "bandage" and ", a bandage you've outgrown")
                    or (t.cheapest and ", the cheapest junk you have") or ""
                GameTooltip:AddLine("|cffff6666UglyUI: safe to toss|r - worth " .. Money(t.val)
                    .. what .. ". Drag it out of your bags to destroy it.", 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
    end
    b.uglyTrashIcon:Show()
    b.uglyTrashHalo:Show()
end

-- Treasurer letters: the last auction scan's call on each item - A auction, V vendor, T try at the auction house
local MARK_COLOR = { A = { 0.3, 1, 0.35 }, V = { 1, 0.82, 0.2 }, T = { 0.35, 0.75, 1 } }
local MARK_TIP = { A = "auction it", V = "vendor it", T = "try it at the auction house (nobody's selling)" }
local function MarkBadge(b, id)
    local m = id and ns.TreasurerMark and ns.TreasurerMark(id)
    b.uglyMark = m
    if not m then if b.uglyMarkText then b.uglyMarkText:Hide() end return end
    if not b.uglyMarkText then
        b.uglyMarkText = b:CreateFontString(nil, "OVERLAY")
        b.uglyMarkText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 22, "THICKOUTLINE")
        b.uglyMarkText:SetPoint("CENTER", b, "CENTER", 0, 1)
        b.uglyMarkText:SetShadowColor(0, 0, 0, 1)
        b.uglyMarkText:SetShadowOffset(1, -1)
        b:HookScript("OnEnter", function(self)
            if self.uglyMark and GameTooltip:IsOwned(self) then
                GameTooltip:AddLine("|cff33ccffUglyUI Treasurer:|r " .. (MARK_TIP[self.uglyMark] or ""), 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
    end
    local c = MARK_COLOR[m]
    b.uglyMarkText:SetText(m)
    b.uglyMarkText:SetTextColor(c[1], c[2], c[3], 0.95)
    b.uglyMarkText:Show()
end

local function UpdateButton(b, bag, slot)
    local icon, count, locked, quality, link, id = ItemInfo(bag, slot)
    if SetItemButtonTexture then SetItemButtonTexture(b, icon) elseif b.icon then b.icon:SetTexture(icon) end
    if SetItemButtonCount then SetItemButtonCount(b, count or 0) end
    if SetItemButtonDesaturated then SetItemButtonDesaturated(b, locked) end
    if b.SetItemButtonQuality then pcall(b.SetItemButtonQuality, b, quality, link)
    elseif SetItemButtonQuality then pcall(SetItemButtonQuality, b, quality, link) end
    -- cooldown
    local cd = b.Cooldown
    if type(cd) ~= "table" then local n = b:GetName() cd = n and _G[n .. "Cooldown"] end
    if type(cd) ~= "table" then cd = nil end
    if cd and id then
        local f = (CT and CT.GetContainerItemCooldown) or GetContainerItemCooldown
        local start, dur, enable = f(bag, slot)
        if CooldownFrame_Set then CooldownFrame_Set(cd, start or 0, dur or 0, enable) end
    elseif cd then
        cd:Hide()
    end
    -- search: dim what doesn't match
    local q = search:GetText()
    if q and q ~= "" then
        local name = link and (link:match("%[(.-)%]") or "") or ""
        b:SetAlpha(name:lower():find(q:lower(), 1, true) and 1 or 0.2)
    else
        b:SetAlpha(1)
    end
    pcall(Quiet, b, bag, slot)
    pcall(QuestBadge, b, bag, slot, id)
    pcall(BankBadge, b, bag, slot, id, link)
    pcall(TrashBadge, b, bag, slot)
    pcall(MarkBadge, b, id)
    if b.UpdateTooltip and GameTooltip:IsOwned(b) then pcall(b.UpdateTooltip, b) end
end

function ns.EachUglyBagButton(fn)
    if not W:IsShown() then return end
    for _, b in ipairs(order) do if b:IsShown() then fn(b) end end
end

---------------------------------------------------------------------------
-- Bag slots
---------------------------------------------------------------------------
local highlightBag
local function BagSlot(i, bag)
    local s = bagSlots[i]
    if s then return s end
    s = CreateFrame("Button", nil, strip)
    s:SetSize(26, 26)
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    s:RegisterForDrag("LeftButton")
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.border = s:CreateTexture(nil, "BACKGROUND")
    s.border:SetPoint("TOPLEFT", -1, 1)
    s.border:SetPoint("BOTTOMRIGHT", 1, -1)
    s.border:SetColorTexture(0, 0, 0, 1)
    s.count = s:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    s.count:SetPoint("BOTTOMRIGHT", -1, 1)
    local hl = s:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    local function Put(self, btn)
        if btn == "RightButton" and not CursorHasItem() then ns.BagMenu(self) return end
        local inv = BagInvID(self.bag)
        if not inv or InCombatLockdown() then return end
        if CursorHasItem() then PutItemInBag(inv) else PickupBagFromSlot(inv) end
    end
    s:SetScript("OnClick", Put)
    s:SetScript("OnReceiveDrag", Put)
    s:SetScript("OnDragStart", function(self)
        local inv = BagInvID(self.bag)
        if inv and not InCombatLockdown() then PickupBagFromSlot(inv) end
    end)
    s:SetScript("OnEnter", function(self)
        highlightBag = self.bag
        ns.BagsRefresh()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local inv = BagInvID(self.bag)
        if self.bag == 0 then
            GameTooltip:AddLine(BACKPACK_TOOLTIP or "Backpack", 1, 1, 1)
        elseif inv and GetInventoryItemLink("player", inv) then
            GameTooltip:SetInventoryItem("player", inv)
        else
            GameTooltip:AddLine("Empty bag slot", 1, 1, 1)
            GameTooltip:AddLine("Drag a bag here to equip it.", 0.7, 0.7, 0.7, true)
        end
        local a = db.bags.assign[self.bag]
        for _, def in ipairs(ASSIGN) do if def.key == a then GameTooltip:AddLine("Holds: " .. def.name, 0.4, 0.9, 1) end end
        if db.bags.ignore[self.bag] then GameTooltip:AddLine("Left out of sorting", 1, 0.6, 0.3) end
        GameTooltip:AddLine("Right-click: bag settings", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function()
        highlightBag = nil
        GameTooltip:Hide()
        ns.BagsRefresh()
    end)
    bagSlots[i] = s
    return s
end

local function UpdateStrip()
    local x = 0
    for i, bag in ipairs((function() local t = {} for b = FIRST_BAG, LAST_BAG do t[#t + 1] = b end return t end)()) do
        local s = BagSlot(i, bag)
        s.bag = bag
        local inv = BagInvID(bag)
        local tex = (bag == 0) and "Interface\\Buttons\\Button-Backpack-Up"
            or (inv and GetInventoryItemTexture("player", inv)) or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
        s.icon:SetTexture(tex)
        local n = NumSlots(bag)
        s.count:SetText(n > 0 and n or "")
        s:ClearAllPoints()
        s:SetPoint("LEFT", strip, "LEFT", x, 0)
        s:Show()
        x = x + 30
    end
end


---------------------------------------------------------------------------
-- Small pop-up menu for the bag settings (right-click a bag slot).
-- Bag settings: leave it out of sorting, or give it a kind of item.
-- Uses the game's own bag flags too when it has them, so new loot heads there.
---------------------------------------------------------------------------
local bm = CreateFrame("Frame", "UglyUIBagMenu", UIParent)
bm:SetFrameStrata("DIALOG")
bm:SetSize(190, 10)
bm:EnableMouse(true)
bm:Hide()
bm.bg = bm:CreateTexture(nil, "BACKGROUND") bm.bg:SetAllPoints() bm.bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
bm.edge = bm:CreateTexture(nil, "BORDER") bm.edge:SetPoint("TOPLEFT") bm.edge:SetPoint("TOPRIGHT") bm.edge:SetHeight(2)
bm.items = {}
tinsert(UISpecialFrames, "UglyUIBagMenu")
bm:SetScript("OnUpdate", function(self, dt)
    if self:IsMouseOver(10, -10, -10, 10) then self.away = 0 return end
    self.away = (self.away or 0) + dt
    if self.away > 1.2 then self:Hide() end
end)

local function SetGameFlag(bag, flagName, fallback, on)
    if not (CT and CT.SetBagSlotFlag) then return end
    if bag == 0 then return end   -- the backpack has no assignment flags
    pcall(CT.SetBagSlotFlag, bag, Flag(flagName, fallback), on and true or false)
end

-- rows: { head = "Title" } or { text = "Label", on = checked, fn = onClick }
local function ShowMenu(anchor, rows)
    local r, g, b = ns.BorderRGB()
    bm.edge:SetColorTexture(r, g, b, 1)
    local y = -6
    for i, row in ipairs(rows) do
        local it = bm.items[i]
        if not it then
            it = CreateFrame("Button", nil, bm)
            it:SetSize(186, 20)
            it.t = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            it.t:SetPoint("LEFT", 24, 0)
            it.check = it:CreateTexture(nil, "OVERLAY")
            it.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            it.check:SetSize(18, 18)
            it.check:SetPoint("LEFT", 4, 0)
            it.hl = it:CreateTexture(nil, "HIGHLIGHT") it.hl:SetAllPoints() it.hl:SetColorTexture(1, 1, 1, 0.1)
            bm.items[i] = it
        end
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", 2, y)
        if row.head then
            it.t:SetText(row.head:upper())
            it.t:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
            it.t:ClearAllPoints() it.t:SetPoint("LEFT", 6, 0)
            it.check:Hide()
            it:SetScript("OnClick", nil)
            it.hl:Hide()
        else
            it.t:SetText(row.text)
            it.t:SetTextColor(1, 1, 1)
            it.t:ClearAllPoints() it.t:SetPoint("LEFT", 24, 0)
            it.check:SetShown(row.on and true or false)
            it.hl:Show()
            it:SetScript("OnClick", function() row.fn() bm:Hide() if ns.BagsRefresh then ns.BagsRefresh() end end)
        end
        it:Show()
        y = y - 20
    end
    for i = #rows + 1, #bm.items do bm.items[i]:Hide() end
    bm:SetHeight(-y + 6)
    bm:ClearAllPoints()
    bm:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    bm.away = 0
    bm:Show()
end

function ns.BagMenu(anchor)
    local bag = anchor.bag
    local B = db.bags
    local rows = {}
    rows[#rows + 1] = { head = (bag == 0) and (BACKPACK_TOOLTIP or "Backpack") or ("Bag " .. bag) }
    rows[#rows + 1] = { text = "Leave out of sorting", on = B.ignore[bag], fn = function()
        B.ignore[bag] = not B.ignore[bag] or nil
        if bag == 0 and CT and CT.SetBackpackAutosortDisabled then pcall(CT.SetBackpackAutosortDisabled, B.ignore[bag] and true or false)
        else SetGameFlag(bag, "DisableAutoSort", 1, B.ignore[bag]) end
    end }
    local _, family = FreeSlots(bag)
    if bag ~= 0 and family == 0 then   -- profession bags already know what they hold
        rows[#rows + 1] = { head = "This bag holds" }
        for _, def in ipairs(ASSIGN) do
            rows[#rows + 1] = { text = def.name, on = B.assign[bag] == def.key, fn = function()
                local on = B.assign[bag] ~= def.key
                for _, d in ipairs(ASSIGN) do SetGameFlag(bag, d.flag, d.fallback, false) end
                B.assign[bag] = on and def.key or nil
                if on then SetGameFlag(bag, def.flag, def.fallback, true) end
            end }
        end
    end
    ShowMenu(anchor, rows)
end

---------------------------------------------------------------------------
-- Layout + refresh
---------------------------------------------------------------------------
local needLayout = true

local function Layout()
    if InCombatLockdown() then needLayout = true return end
    needLayout = false
    wipe(order)
    local cols = math.max(4, math.min(24, db.bags.columns or 10))
    local top = 32 + (db.bags.showSlots and 34 or 0)
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", 10, -30)
    strip:SetPoint("RIGHT", -10, 0)
    strip:SetShown(db.bags.showSlots and true or false)
    local i = 0
    for bag = FIRST_BAG, LAST_BAG do
        local n = NumSlots(bag)
        for slot = 1, n do
            local b = ItemButton(bag, slot)
            local col, row = i % cols, math.floor(i / cols)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", W, "TOPLEFT", 10 + col * (SIZE + GAP), -top - row * (SIZE + GAP))
            b:Show()
            order[#order + 1] = b
            i = i + 1
        end
        -- hide buttons from a bigger bag that was swapped out
        for slot = n + 1, #(buttons[bag] or {}) do buttons[bag][slot]:Hide() end
    end
    local rows = math.max(1, math.ceil(i / cols))
    W:SetSize(20 + cols * (SIZE + GAP) - GAP, top + rows * (SIZE + GAP) - GAP + 30)
end

local function SaveGold()
    local name, realm = UnitName("player"), GetRealmName()
    if not name then return end
    db.bags.alts[name .. "-" .. (realm or "")] = {
        gold = GetMoney(), class = select(2, UnitClass("player")), level = UnitLevel("player"), t = time and time() or 0,
    }
end

local function CountFree()
    local free, total = 0, 0
    for bag = FIRST_BAG, LAST_BAG do
        local f, family = FreeSlots(bag)
        if (family or 0) == 0 then free = free + f end   -- special bags (ammo, herbs...) don't count
        total = total + NumSlots(bag)
    end
    return free, total
end

-- which slots get the coin: grey items worth trashMax or less, or if none are, the single cheapest grey item
-- outgrown food/drink and bandages: item level 10+ below yours and the stack sells for under 10 silver
local function OutgrownConsumable(link, id, count)
    local _, _, _, ilvl, _, _, _, _, _, _, price, classID, subID = GII(link or id)
    if classID ~= 0 or type(ilvl) ~= "number" or type(price) ~= "number" then return nil end
    local why = (subID == 5 and "food") or (subID == 7 and "bandage")
    if not why then return nil end
    local lvl = UnitLevel("player") or 1
    if ilvl > lvl - 10 then return nil end
    local val = price * (count or 1)
    if val > 1000 then return nil end
    return why, val
end

local function ScanTrash()
    wipe(trashSlots)
    wipe(trashWhy)
    trashCheapest = nil
    local B = db.bags
    if not B.trashIcons or CountFree() > (B.trashAt or 2) then return end
    local cheapVal, greyMarked
    for bag = FIRST_BAG, LAST_BAG do
        for slot = 1, NumSlots(bag) do
            local _, count, _, quality, link, id = ItemInfo(bag, slot)
            if id and quality == 0 and not KEEP[id] and not QuestState(bag, slot, id) then
                local price = select(11, GII(link or id))   -- nil until the game has the item loaded
                if type(price) == "number" then
                    local key, val = bag .. ":" .. slot, price * (count or 1)
                    if val <= (B.trashMax or 100) then trashSlots[key] = val greyMarked = true end
                    if not cheapVal or val < cheapVal then trashCheapest, cheapVal = key, val end
                end
            elseif id and B.trashFood ~= false and quality and quality <= 1 and not KEEP[id] and not QuestState(bag, slot, id) then
                local ok, why, val = pcall(OutgrownConsumable, link, id, count)
                if ok and why then
                    local key = bag .. ":" .. slot
                    trashSlots[key], trashWhy[key] = val, why
                end
            end
        end
    end
    if trashCheapest and not greyMarked then trashSlots[trashCheapest] = cheapVal end
end

local Warn   -- below

function ns.BagsRefresh()
    if not db then return end
    if W:IsShown() then
        if needLayout then Layout() end
        local r, g, b = ns.BorderRGB()
        W.edge:SetColorTexture(r, g, b, 0.95)
        for _, btn in ipairs({ close, slotsToggle, sortBtn, bankBtn }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
        pcall(UpdateBankButton)
        pcall(ScanTrash)
        W:SetScale(db.bags.scale or 1)
        for bag = FIRST_BAG, LAST_BAG do
            for slot = 1, NumSlots(bag) do
                local btn = buttons[bag] and buttons[bag][slot]
                if btn then
                    UpdateButton(btn, bag, slot)
                    if highlightBag and highlightBag ~= bag then btn:SetAlpha(0.25) end
                end
            end
        end
        if db.bags.showSlots then UpdateStrip() end
        local free, total = CountFree()
        W.free:SetText(("%d / %d free"):format(free, total))
        gold.t:SetText(Money(GetMoney()))
        if ns.GearArrows then ns.GearArrows() end
    end
    Warn()
end

local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.05, function() pending = false ns.Guard("Bags", ns.BagsRefresh) end)
end

search:SetScript("OnTextChanged", function(self)
    self.hint:SetShown(self:GetText() == "" and not self:HasFocus())
    Soon()
end)
search:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
search:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
slotsToggle:SetScript("OnClick", function()
    db.bags.showSlots = not db.bags.showSlots
    needLayout = true
    Soon()
end)

-- gold of every character
gold:SetScript("OnEnter", function(self)
    SaveGold()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Gold on your characters", 1, 0.82, 0)
    local list, total = {}, 0
    for who, t in pairs(db.bags.alts) do list[#list + 1] = { who = who, t = t } total = total + (t.gold or 0) end
    table.sort(list, function(a, b) return (a.t.gold or 0) > (b.t.gold or 0) end)
    for _, e in ipairs(list) do
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.t.class or ""]
        local name = e.who:match("^[^-]+") or e.who
        GameTooltip:AddDoubleLine(("%s |cff888888%d|r"):format(name, e.t.level or 0), Money(e.t.gold),
            c and c.r or 1, c and c.g or 1, c and c.b or 1, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Total", Money(total), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddLine("Characters show up here after you log in on them once.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
gold:SetScript("OnLeave", function() GameTooltip:Hide() end)

function ns.ShowBags(on)
    if on == nil then on = not W:IsShown() end
    if on then
        W:ClearAllPoints()
        local p = db.bags.point
        if p then W:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else W:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 120) end
        needLayout = true
        W:Show()
        ns.BagsRefresh()
    else
        W:Hide()
    end
end
W:SetScript("OnHide", function() search:ClearFocus() if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_BACKPACK_CLOSE) end end)
W:SetScript("OnShow", function() if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_BACKPACK_OPEN) end end)

---------------------------------------------------------------------------
-- "Bags almost full" warning (lower right; click it to open your bags, Shift+drag to move it)
---------------------------------------------------------------------------
local warn = CreateFrame("Button", "UglyUIBagsWarning", UIParent)
warn:SetSize(170, 22)
warn:SetFrameStrata("MEDIUM")
warn:SetMovable(true)
warn:SetClampedToScreen(true)
warn:RegisterForDrag("LeftButton")
warn:Hide()
warn.bg = warn:CreateTexture(nil, "BACKGROUND")
warn.bg:SetAllPoints()
warn.bg:SetColorTexture(0, 0, 0, 0.6)
warn.t = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
warn.t:SetPoint("CENTER")
warn:SetScript("OnClick", function() ns.ShowBags(true) end)
warn:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
warn:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.bags.warnPoint = { p, rp, x, y }
end)
warn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:AddLine("Click: open bags. Shift+drag: move this.", 1, 1, 1)
    GameTooltip:Show()
end)
warn:SetScript("OnLeave", function() GameTooltip:Hide() end)
local pulse = warn.CreateAnimationGroup and warn:CreateAnimationGroup()
if pulse then
    pulse:SetLooping("BOUNCE")
    local a = pulse:CreateAnimation("Alpha")
    if a then a:SetFromAlpha(1) a:SetToAlpha(0.45) a:SetDuration(0.8) end
end
local function Pulse(on) if pulse then if on then pulse:Play() else pulse:Stop() end end end

Warn = function()
    if not (db.bags.enabled and db.bags.warn) then warn:Hide() return end
    local free = CountFree()
    if free > (db.bags.warnAt or 4) then warn:Hide() Pulse(false) return end
    warn:ClearAllPoints()
    local p = db.bags.warnPoint
    if p then warn:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else warn:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 210) end
    if free == 0 then
        warn.t:SetText("|cffff4444Bags full!|r")
    else
        warn.t:SetText(("|cffffd200Bags almost full: %d free|r"):format(free))
    end
    warn:SetWidth((warn.t:GetStringWidth() or 150) + 20)
    warn:Show()
    if free == 0 then Pulse(true) else Pulse(false) warn:SetAlpha(1) end
end

---------------------------------------------------------------------------
-- Taking over the bags: Blizzard's windows for your own bags stay closed, ours opens instead.
-- (Bank bags still use Blizzard's windows.)
---------------------------------------------------------------------------
local function OurBagFrame(f)
    if f == _G.ContainerFrameCombinedBags then return true end
    local id = f.GetBagID and select(2, pcall(f.GetBagID, f)) or f:GetID()
    id = tonumber(id)
    return id and id >= FIRST_BAG and id <= LAST_BAG
end

local hooked = {}
local function HookBlizzardBags()
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
    frames[#frames + 1] = _G.ContainerFrameCombinedBags
    for _, f in ipairs(frames) do
        if f and not hooked[f] then
            hooked[f] = true
            f:HookScript("OnShow", function(self)
                if db and db.bags.enabled and OurBagFrame(self) then
                    self:Hide()
                    ns.ShowBags(true)
                end
            end)
        end
    end
    if hooked.fn then return end
    hooked.fn = true
    -- things that open or close all bags (vendor, mailbox, bank, Esc...) open / close ours too
    local function open() if db and db.bags.enabled then ns.ShowBags(true) end end
    local function closeAll() if db and db.bags.enabled then ns.ShowBags(false) end end
    for name, fn in pairs({ OpenAllBags = open, CloseAllBags = closeAll, CloseBackpack = closeAll }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, fn) end
    end
end

-- Your bag keys (Open All Bags / Toggle Backpack) toggle our window directly.
local toggler = CreateFrame("Button", "UglyUIBagsToggle", UIParent)
toggler:SetScript("OnClick", function() ns.ShowBags() end)
local bound, lastKeys = false, nil
local function BindKeys()
    if InCombatLockdown() then bound = false return end
    local keys = {}
    if db and db.bags.enabled then
        for _, action in ipairs({ "OPENALLBAGS", "TOGGLEBACKPACK" }) do
            for _, key in ipairs({ GetBindingKey(action) }) do keys[#keys + 1] = key end
        end
    end
    local sig = table.concat(keys, ",")
    if bound and sig == lastKeys then return end   -- nothing changed (setting them fires UPDATE_BINDINGS again)
    ClearOverrideBindings(toggler)
    for _, key in ipairs(keys) do SetOverrideBindingClick(toggler, false, key, "UglyUIBagsToggle", "LeftButton") end
    bound, lastKeys = true, sig
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if not (db and db.bags.enabled) then return end
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    end
    if event == "PLAYER_MONEY" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_ENTERING_WORLD" then
        SaveGold()
        if event == "PLAYER_ENTERING_WORLD" then HookBlizzardBags() BindKeys() needLayout = true end
    elseif event == "UPDATE_BINDINGS" then
        BindKeys()
    elseif event == "BAG_UPDATE" or event == "PLAYERBAGSLOTS_CHANGED" or event == "BAG_CONTAINER_UPDATE" then
        needLayout = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        if needLayout and W:IsShown() then Layout() end
        if not bound then BindKeys() end
    end
    Soon()
end)

function M.init()
    db = ns.GetDB()
    db.bags.alts = type(db.bags.alts) == "table" and db.bags.alts or {}
    db.bags.ignore = type(db.bags.ignore) == "table" and db.bags.ignore or {}
    db.bags.assign = type(db.bags.assign) == "table" and db.bags.assign or {}
    for _, e in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYERBAGSLOTS_CHANGED",
                         "BAG_CONTAINER_UPDATE", "PLAYER_MONEY", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
                         "PLAYER_REGEN_ENABLED", "INVENTORY_SEARCH_UPDATE", "GET_ITEM_INFO_RECEIVED", "UPDATE_BINDINGS",
                         "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    HookBlizzardBags()
    SaveGold()
    SLASH_UGLYUIBAGS1 = "/ubags"
    SlashCmdList.UGLYUIBAGS = function() ns.ShowBags() end
end

function M.apply()
    db = ns.GetDB()
    needLayout = true
    bound = false
    BindKeys()
    if not db.bags.enabled then W:Hide() warn:Hide() return end
    Soon()
end

function M.resetPositions()
    db = ns.GetDB()
    db.bags.point, db.bags.warnPoint = nil, nil
    if W:IsShown() then ns.ShowBags(true) end
    Warn()
end
