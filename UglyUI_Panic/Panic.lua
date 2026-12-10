-- UglyUI - PANIC bar
-- A big PANIC button in the corner. Click it (or its keybind) and a row of action buttons slides
-- out along the bottom of the screen: hearthstone, healthstone, potions, bandages, escape spells -
-- the stuff you don't keep on your bars but go hunting for when things go wrong.
--
-- Clicking works in combat (it's a secure toggle). WoW doesn't let addons open a bar by
-- themselves during combat, so at low health the button glows and pulses instead; out of combat
-- the bar opens on its own.
--
-- The buttons are normal action slots, so drag anything onto them. By default they use the
-- slots of Blizzard's "Action Bar 8" (169-180), which nothing else in UglyUI touches.

local ns = UglyUI
if not ns then return end
local db
local Known = ns.Known
local _, CLASS = UnitClass("player")

local MAX_BUTTONS = 12

local M = {
    key = "panic",
    defaults = {
        enabled    = true,
        count      = 12,
        size       = 40,
        spacing    = 4,
        scale      = 1,
        direction  = "right",     -- which way the bar opens from the PANIC button
        point      = { "BOTTOMLEFT", "BOTTOMLEFT", 14, 14 },
        start      = 0,           -- 0 = pick free slots automatically
        lowHP      = 25,          -- percent
        autoOpen   = true,        -- open by itself at low health (out of combat)
        glow       = true,        -- pulse the PANIC button at low health (any time)
        alertSound = false,
        banner     = false,
        hoverOpen  = false,
        key        = "",
    },
}
ns.RegisterModule(M)
ns.PANIC_DIRECTIONS = { "right", "up", "left" }

---------------------------------------------------------------------------
-- Which action slots to use
---------------------------------------------------------------------------
local function DetectStart()
    for _, n in ipairs({ "MultiBar7Button1", "MultiBar6Button1", "MultiBar5Button1" }) do
        local b = _G[n]
        local a = b and (b.action or (b.GetAttribute and b:GetAttribute("action")))
        a = Known(a)
        if type(a) == "number" and a > 120 then return a, n end
    end
end

local function StartSlot()
    local P = db.panic
    if (P.start or 0) > 0 then return P.start, "custom" end
    local s, from = DetectStart()
    if s then return s, from end
    return 37, nil    -- older clients without the extra bars: Blizzard's "Right bar 2" slots
end
function ns.PanicSlots()
    if not db then return "?" end
    local s, from = StartSlot()
    return ("%d-%d"):format(s, s + MAX_BUTTONS - 1), from
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local panic = CreateFrame("Button", "UglyUIPanicButton", UIParent,
    "SecureHandlerClickTemplate, SecureHandlerEnterLeaveTemplate")
panic:SetSize(56, 56)
panic:SetMovable(true)
panic:SetClampedToScreen(true)
panic:RegisterForClicks("AnyUp")
panic:SetFrameStrata("MEDIUM")
panic:Hide()

panic.glow = panic:CreateTexture(nil, "BACKGROUND", nil, -7)
panic.glow:SetTexture(ns.SOFT)
panic.glow:SetBlendMode("ADD")
panic.glow:SetPoint("CENTER")
panic.glow:SetSize(120, 120)
panic.glow:SetVertexColor(1, 0.15, 0.1, 0)
panic.ring = ns.MaskedTex(panic, "BACKGROUND", "circle")
panic.inner = ns.MaskedTex(panic, "BORDER", "circle")
panic.face = ns.MaskedTex(panic, "ARTWORK", "circle")
panic.hl = ns.MaskedTex(panic, "HIGHLIGHT", "circle")
panic.hl:SetColorTexture(1, 1, 1, 0.15)
panic.hl:SetBlendMode("ADD")
panic.text = panic:CreateFontString(nil, "OVERLAY")
panic.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "THICKOUTLINE")
panic.text:SetPoint("CENTER", 0, 1)
panic.text:SetText("PANIC")
panic.text:SetTextColor(1, 0.95, 0.85)
panic.key = panic:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
panic.key:SetPoint("BOTTOM", 0, 6)

local bar = CreateFrame("Frame", "UglyUIPanicBar", UIParent, "SecureHandlerStateTemplate, SecureHandlerEnterLeaveTemplate")
bar:SetFrameStrata("MEDIUM")
bar:EnableMouse(true)
bar:Hide()
bar.panel = ns.CreatePanel(bar)
bar.hint = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
bar.hint:SetPoint("BOTTOM", bar, "TOP", 0, 4)
bar.hint:SetText("Drag your emergency stuff here - hearthstone, healthstone, potions, escapes")

-- invisible strip over the gap between the PANIC button and the bar, so moving the mouse from
-- one to the other doesn't count as "left" (hover-open used to snap shut there)
local bridge = CreateFrame("Frame", "UglyUIPanicBridge", bar, "SecureHandlerEnterLeaveTemplate")
bridge:EnableMouse(true)

local buttons = {}
for i = 1, MAX_BUTTONS do
    local b = ns.CreateActionButton("UglyUIPanicButton" .. i, bar, 168 + i, { name = "PANIC " .. i }, "panic", i)
    buttons[i] = b
end

-- secure toggle: works in combat
panic:SetFrameRef("bar", bar)
bar:SetFrameRef("panic", panic)
bridge:SetFrameRef("bar", bar)
bridge:SetFrameRef("panic", panic)
bridge:SetAttribute("_onleave", [[
    local bar, p = self:GetFrameRef("bar"), self:GetFrameRef("panic")
    if p:GetAttribute("hoveropen") and not p:GetAttribute("pinned")
        and not bar:IsUnderMouse(true) and not p:IsUnderMouse(true) then bar:Hide() end
]])
-- With hover-open on, mousing over already opened the bar, so a plain toggle would close it again.
-- Instead a click "pins" it open (it stays when you move away); the next click unpins and closes it.
panic:SetAttribute("_onclick", [[
    local bar = self:GetFrameRef("bar")
    if self:GetAttribute("hoveropen") then
        if self:GetAttribute("pinned") and bar:IsShown() then
            self:SetAttribute("pinned", nil)
            bar:Hide()
        else
            self:SetAttribute("pinned", true)
            bar:Show()
        end
    elseif bar:IsShown() then
        bar:Hide()
    else
        bar:Show()
    end
]])
panic:SetAttribute("_onenter", [[
    if self:GetAttribute("hoveropen") then self:GetFrameRef("bar"):Show() end
]])
bar:SetAttribute("_onleave", [[
    local p = self:GetFrameRef("panic")
    if p:GetAttribute("hoveropen") and not p:GetAttribute("pinned")
        and not self:IsUnderMouse(true) and not p:IsUnderMouse(true) then self:Hide() end
]])
panic:SetAttribute("_onleave", [[
    local bar = self:GetFrameRef("bar")
    if self:GetAttribute("hoveropen") and not self:GetAttribute("pinned")
        and not bar:IsUnderMouse(true) and not self:IsUnderMouse(true) then bar:Hide() end
]])

panic:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
    GameTooltip:AddLine("PANIC!", 1, 0.3, 0.2)
    if self:GetAttribute("hoveropen") then
        GameTooltip:AddLine("Hovering opens your emergency bar. Click to keep it open, click again to close. Works in combat.", 1, 1, 1, true)
    else
        GameTooltip:AddLine("Click to open or close your emergency bar. Works in combat.", 1, 1, 1, true)
    end
    GameTooltip:AddLine("Drag anything onto its buttons. Hold Alt to drag one off.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
panic:HookScript("OnLeave", function() GameTooltip:Hide() end)
bar:HookScript("OnShow", function() if ns.UpdateAll then ns.UpdateAll() end if ns.Sfx then ns.Sfx("click", "clicks") end end)

ns.CreateMover(panic, "PANIC", function(p) db.panic.point = p end)

local bindOwner = CreateFrame("Frame", "UglyUIPanicBindOwner", UIParent)

---------------------------------------------------------------------------
-- Layout (out of combat)
---------------------------------------------------------------------------
local function Layout()
    local P = db.panic
    local r, g, b = ns.BorderRGB()
    local bs = math.max(1, db.borderSize)

    panic:SetScale(P.scale)
    panic:ClearAllPoints()
    panic:SetPoint(P.point[1], UIParent, P.point[2], P.point[3], P.point[4])
    ns.Inset(panic.ring, panic, 0)
    ns.Inset(panic.inner, panic, bs)
    ns.Inset(panic.face, panic, bs + 2)
    ns.Inset(panic.hl, panic, bs)
    panic.ring:SetColorTexture(1, 0.2, 0.15, 1)
    panic.inner:SetColorTexture(0.05, 0.02, 0.02, 0.95)
    panic.face:SetColorTexture(0.55, 0.06, 0.04, 1)
    panic.key:SetText(P.key ~= "" and ns.ShortKey(P.key) or "")

    local n = math.max(1, math.min(MAX_BUTTONS, P.count))
    local size, gap = P.size, P.spacing
    local start = StartSlot()
    local vertical = P.direction == "up"
    local length = n * size + (n - 1) * gap + 12
    if vertical then bar:SetSize(size + 12, length) else bar:SetSize(length, size + 12) end
    bar:SetScale(P.scale)
    bar:ClearAllPoints()
    bridge:ClearAllPoints()
    if P.direction == "up" then
        bar:SetPoint("BOTTOM", panic, "TOP", 0, 6)
        bridge:SetPoint("BOTTOM", panic, "TOP", 0, -2)
        bridge:SetPoint("TOP", bar, "BOTTOM", 0, 2)
        bridge:SetWidth(panic:GetWidth())
    elseif P.direction == "left" then
        bar:SetPoint("RIGHT", panic, "LEFT", -6, 0)
        bridge:SetPoint("RIGHT", panic, "LEFT", 2, 0)
        bridge:SetPoint("LEFT", bar, "RIGHT", -2, 0)
        bridge:SetHeight(panic:GetHeight())
    else
        bar:SetPoint("LEFT", panic, "RIGHT", 6, 0)
        bridge:SetPoint("LEFT", panic, "RIGHT", -2, 0)
        bridge:SetPoint("RIGHT", bar, "LEFT", 2, 0)
        bridge:SetHeight(panic:GetHeight())
    end
    for i, btn in ipairs(buttons) do
        btn:SetAttribute("action", start + i - 1)
        ns.StyleButton(btn, db.padShape or "circle", size, size)
        btn:ClearAllPoints()
        local off = 6 + (i - 1) * (size + gap)
        if vertical then
            btn:SetPoint("BOTTOM", bar, "BOTTOM", 0, off)
        elseif P.direction == "left" then
            btn:SetPoint("RIGHT", bar, "RIGHT", -off, 0)
        else
            btn:SetPoint("LEFT", bar, "LEFT", off, 0)
        end
        btn:SetShown(i <= n)
        btn.hotkey:SetText("")
    end
    ns.StylePanel(bar.panel)
    bar.panel:SetShown(true)
    bar.panel:SetColorTexture(0.02, 0.02, 0.03, 0.75)

    -- empty bar? show the hint
    local any = false
    for i = 1, n do if HasAction(start + i - 1) then any = true end end
    bar.hint:SetShown(not any)

    panic:SetAttribute("hoveropen", P.hoverOpen and true or nil)
    ClearOverrideBindings(bindOwner)
    if P.key and P.key ~= "" then SetOverrideBindingClick(bindOwner, true, P.key, "UglyUIPanicButton", "LeftButton") end
end

---------------------------------------------------------------------------
-- Low health
---------------------------------------------------------------------------
local low, autoOpened, t = false, false, 0

local function HealthPct()
    local cur, max = Known(UnitHealth("player")), Known(UnitHealthMax("player"))
    if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return cur / max * 100
end

local function CheckHealth()
    local P = db.panic
    local pct = HealthPct()
    if not pct or UnitIsDeadOrGhost("player") then
        low = false
        return
    end
    local nowLow = pct <= P.lowHP
    if nowLow and not low then
        if P.alertSound then pcall(PlaySoundFile, ns.MEDIA .. "sounds\\alarm_low.ogg", "Master") end
        if P.banner and ns.Banner then ns.Banner("PANIC!", 1, 0.25, 0.15, "your emergency bar is in the corner") end
    end
    low = nowLow
    if InCombatLockdown() then return end
    if low and P.autoOpen and not bar:IsShown() then
        bar:Show()
        autoOpened = true
    elseif autoOpened and pct >= math.min(100, P.lowHP + 30) and bar:IsShown() then
        bar:Hide()
        autoOpened = false
    end
end

local pulser = CreateFrame("Frame")
pulser:SetScript("OnUpdate", function(_, dt)
    if not db or not panic:IsShown() then return end
    t = t + dt
    if low and db.panic.glow then
        local a = 0.45 + 0.45 * math.abs(math.sin(t * 6))
        panic.glow:SetVertexColor(1, 0.15, 0.1, a)
        panic.text:SetTextColor(1, 0.4 + 0.6 * a, 0.3)
    else
        panic.glow:SetVertexColor(1, 0.15, 0.1, 0.12)
        panic.text:SetTextColor(1, 0.95, 0.85)
    end
end)

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit)
    if not db or not db.panic.enabled then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if unit == "player" then ns.Guard("PANIC bar", CheckHealth) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.Guard("PANIC bar", CheckHealth)
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        if bar.hint:IsShown() and not InCombatLockdown() then ns.Guard("PANIC bar", Layout) end
    end
end)

---------------------------------------------------------------------------
-- One-click fill: puts the usual emergency stuff from your bags and spellbook into empty slots
---------------------------------------------------------------------------
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local PickupItemFn = (C_Item and C_Item.PickupItem) or PickupItem
local PickupSpellFn = (C_Spell and C_Spell.PickupSpell) or PickupSpell

local ITEM_PATTERNS = { "Hearthstone", "Healthstone", "Healing Potion", "Mana Potion", "Bandage",
                        "Free Action Potion", "Swiftness Potion", "Invisibility Potion" }
local CLASS_SPELLS = {
    SHAMAN = { "Astral Recall", "Healing Wave", "Ghost Wolf", "Grounding Totem" },
    ROGUE  = { "Vanish", "Evasion", "Sprint", "Blind", "Gouge" },
}
-- racial abilities worth having in a pinch (only the ones your character actually knows get added)
local RACIALS = { "Blood Fury", "Berserking", "War Stomp", "Will of the Forsaken", "Stoneform", "Escape Artist",
                  "Shadowmeld", "Perception", "Gift of the Naaru", "Arcane Torrent", "Darkflight", "Rocket Jump",
                  "Quaking Palm" }

-- macros that work even when you don't have the item yet (they pick whatever rank you carry).
-- "find" is the text that means it's already on the bar.
local PANIC_MACROS = {
    { name = "Ugly Healthstone", find = "healthstone", body = "#showtooltip\n/use Major Healthstone\n/use Greater Healthstone\n"
        .. "/use Healthstone\n/use Lesser Healthstone\n/use Minor Healthstone" },
    { name = "Ugly Mage Water", find = "conjured", body = "#showtooltip\n/use Conjured Crystal Water\n/use Conjured Sparkling Water\n"
        .. "/use Conjured Mineral Water\n/use Conjured Spring Water\n/use Conjured Purified Water\n"
        .. "/use Conjured Fresh Water\n/use Conjured Water", findExtra = { "water" } },
    { name = "Ugly Mage Food", find = "conjured", body = "#showtooltip\n/use Conjured Cinnamon Roll\n/use Conjured Sweet Roll\n"
        .. "/use Conjured Sourdough\n/use Conjured Pumpernickel\n/use Conjured Rye\n/use Conjured Bread\n"
        .. "/use Conjured Muffin", findExtra = { "muffin", "bread", "rye", "pumpernickel", "sourdough", "sweet roll", "cinnamon roll" } },
}

local function KnowsSpell(name)
    local id
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(name)
        id = info and info.spellID
        if not info then return false end
    elseif GetSpellInfo then
        local n, _, _, _, _, _, sid = GetSpellInfo(name)
        if not n then return false end
        id = sid
    else
        return false
    end
    if id and IsPlayerSpell then return IsPlayerSpell(id) and true or false end
    return true
end

-- make (or reuse) one of our macros; returns its index
local function EnsureMacro(m)
    if not (GetMacroIndexByName and CreateMacro) then return nil end
    local idx = GetMacroIndexByName(m.name)
    if idx and idx > 0 then return idx end
    local ok, newIdx = pcall(CreateMacro, m.name, "INV_MISC_QUESTIONMARK", m.body, nil)
    if ok and newIdx and newIdx > 0 then return newIdx end
    ns.P("couldn't create the '" .. m.name .. "' macro - your general macro slots may be full.")
end

-- items whose info the game hasn't loaded yet: ask for them, and PanicFill tries again once
local itemsLoading = false
local function RequestItem(idOrLink)
    itemsLoading = true
    local id = tonumber(idOrLink) or (type(idOrLink) == "string" and tonumber(idOrLink:match("item:(%d+)")))
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

local function BestItems()
    local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    local found = {}
    if not numSlots or not itemLink then return found end
    for bag = 0, 4 do
        for slot = 1, (numSlots(bag) or 0) do
            local link = itemLink(bag, slot)
            if link then
                local name, _, _, ilvl, minLevel = GII(link)
                local id = link:match("item:(%d+)")
                if not name then RequestItem(link) end
                if name then
                    for pi, pat in ipairs(ITEM_PATTERNS) do
                        if name:find(pat, 1, true) then
                            local score = (minLevel or 0) * 1000 + (ilvl or 0)
                            local cur = found[pi]
                            if not cur or score > cur.score then found[pi] = { id = tonumber(id), name = name, score = score } end
                        end
                    end
                end
            end
        end
    end
    return found
end

function ns.PanicFill(isRetry)
    if not db then return end
    if InCombatLockdown() then ns.P("can't fill the PANIC bar in combat.") return end
    itemsLoading = false
    if GetCursorInfo() then ClearCursor() end
    local start = StartSlot()
    local n = db.panic.count
    local free = {}
    for i = 1, n do if not HasAction(start + i - 1) then free[#free + 1] = start + i - 1 end end
    -- what's already on the bar (items, spells, and the text of any macros) so nothing goes on twice
    local itemText, spellNames = {}, {}
    for i = 1, MAX_BUTTONS do
        local slot = start + i - 1
        if HasAction(slot) then
            local ok, kind, id = pcall(GetActionInfo, slot)
            if ok and kind == "item" then
                local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GII and GII(id))
                if name then itemText[#itemText + 1] = name else RequestItem(id) end
            elseif ok and kind == "spell" then
                local name = ns.SpellInfo(id)
                if name then spellNames[name:lower()] = true end
            elseif ok and kind == "macro" then
                local body = GetMacroBody and GetMacroBody(id)
                if body then itemText[#itemText + 1] = body end
                local mname = GetMacroInfo and GetMacroInfo(id)
                if mname then itemText[#itemText + 1] = mname end
                -- spells cast by the macro count too
                if body then
                    for line in body:gmatch("[^\n]+") do
                        local sp = line:match("^/cast%s+(.+)$")
                        if sp then spellNames[(sp:gsub("%[.-%]%s*", ""):gsub("%(.-%)", ""):match("^%s*(.-)%s*$")):lower()] = true end
                    end
                end
            end
        end
    end
    local onBar = table.concat(itemText, "\n"):lower()
    local function HaveItem(pattern) return onBar:find(pattern:lower(), 1, true) ~= nil end

    local placed, skipped = 0, 0
    local function Place(pick)
        if #free == 0 then return false end
        pick()
        if GetCursorInfo() then
            PlaceAction(table.remove(free, 1))
            placed = placed + 1
            ClearCursor()
            return true
        end
        return false
    end
    local items = BestItems()
    if itemsLoading and not isRetry and C_Timer then
        -- some items weren't loaded yet; a second later the game has them, so nothing gets doubled up
        C_Timer.After(1, function() ns.Guard("PANIC bar", ns.PanicFill, true) end)
        return
    end
    -- 1. hearthstone first
    if items[1] and PickupItemFn then
        if HaveItem("Hearthstone") then skipped = skipped + 1
        elseif Place(function() pcall(PickupItemFn, items[1].id or items[1].name) end) then
            onBar = onBar .. "\nhearthstone"
        end
    end
    -- 2. healthstone / mage water / mage food macros
    for _, m in ipairs(PANIC_MACROS) do
        local key = m.name:lower()
        local have = onBar:find(key, 1, true) ~= nil
        if not have and m.findExtra then
            for _, w in ipairs(m.findExtra) do if onBar:find(w, 1, true) then have = true end end
        elseif not have then
            have = onBar:find(m.find, 1, true) ~= nil
        end
        if have then
            skipped = skipped + 1
        else
            local idx = EnsureMacro(m)
            if idx and PickupMacro and Place(function() PickupMacro(idx) end) then
                onBar = onBar .. "\n" .. key .. "\n" .. m.body:lower()
            end
        end
    end
    -- 3. your racial
    for _, sp in ipairs(RACIALS) do
        if KnowsSpell(sp) and PickupSpellFn then
            if spellNames[sp:lower()] then skipped = skipped + 1
            elseif Place(function() pcall(PickupSpellFn, sp) end) then spellNames[sp:lower()] = true end
        end
    end
    -- 4. potions, bandages and other useful items from your bags
    for pi, pattern in ipairs(ITEM_PATTERNS) do
        local it = pi > 1 and items[pi]
        if it and PickupItemFn then
            if HaveItem(pattern) then
                skipped = skipped + 1
            elseif Place(function() pcall(PickupItemFn, it.id or it.name) end) then
                onBar = onBar .. "\n" .. it.name:lower()
            end
        end
    end
    -- 5. class escapes and emergency spells
    for _, sp in ipairs(CLASS_SPELLS[CLASS] or {}) do
        if KnowsSpell(sp) and PickupSpellFn then
            if spellNames[sp:lower()] then
                skipped = skipped + 1
            elseif Place(function() pcall(PickupSpellFn, sp) end) then
                spellNames[sp:lower()] = true
            end
        end
    end
    ClearCursor()
    ns.P(("PANIC bar: added %d thing%s%s%s."):format(placed, placed == 1 and "" or "s",
        skipped > 0 and (", skipped %d already on it"):format(skipped) or "",
        #free == 0 and " (bar is full)" or ""))
    ns.SafeApply()
end

---------------------------------------------------------------------------
-- Module hooks
---------------------------------------------------------------------------
function M.init()
    db = ns.GetDB()
    for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "ACTIONBAR_SLOT_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ns.RegUnit(ev, "UNIT_HEALTH", "player")
    ns.RegUnit(ev, "UNIT_MAXHEALTH", "player")
    local s, from = StartSlot()
    if not from then
        ns.P(("PANIC bar is using action slots %d-%d. If those clash with something, pick other slots on the PANIC tab.")
            :format(s, s + MAX_BUTTONS - 1))
    end
    -- first time on this character with an empty bar: fill it once, a few seconds after login
    -- (action bars are per character, so this is remembered per character)
    local who = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
    db.panic.filledFor = db.panic.filledFor or {}
    if not db.panic.filledFor[who] then
        C_Timer.After(4, function()
            if InCombatLockdown() or db.panic.filledFor[who] then return end
            local start, empty = StartSlot(), true
            for i = 1, MAX_BUTTONS do if HasAction(start + i - 1) then empty = false end end
            db.panic.filledFor[who] = true
            if empty then ns.Guard("PANIC bar", ns.PanicFill) end
        end)
    end
end

function M.apply()
    db = ns.GetDB()
    local on = db.panic.enabled
    panic:SetShown(on and true or false)
    if not on then
        bar:Hide()
        ClearOverrideBindings(bindOwner)
        return
    end
    Layout()
    -- unlocked: show the bar so you can see where it goes
    if not db.locked then bar:Show() end
    ns.Guard("PANIC bar", CheckHealth)
end

function M.resetPositions()
    db = ns.GetDB()
    db.panic.point = CopyTable(M.defaults.point)
    db.panic.scale = 1
end
