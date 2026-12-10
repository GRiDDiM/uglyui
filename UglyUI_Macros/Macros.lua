-- UglyUI - macro sequence editor (logic)
-- Sequences are lists of spells/items plus options. They build a /castsequence macro,
-- get analysed for problems (cooldown stalls, shared cooldowns, length, resets...), and can be
-- saved as a real WoW macro and dropped onto any UglyUI button.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "macros",
    defaults = { list = {}, current = 1 },
}
ns.RegisterModule(M)

ns.MACRO_SLOTS = 12
ns.MACRO_TARGETS = { "target", "mouseover", "enemy", "self", "focus" }
local TARGET_COND = {
    target    = "",
    mouseover = "[@mouseover,harm,nodead][]",
    enemy     = "[harm,nodead]",
    self      = "[@player]",
    focus     = "[@focus,exists,nodead][]",
}
ns.MACRO_TARGET_TIPS = {
    target    = "Your current target.",
    mouseover = "Whatever enemy your mouse is over, otherwise your target.",
    enemy     = "Only fires on a living hostile target.",
    self      = "Always casts on yourself (heals, shields).",
    focus     = "Your focus if you have one, otherwise your target.",
}

local OPT_DEFAULTS = {
    showtooltip = true, startattack = false, targetNearest = false, stopcasting = false,
    trinket1 = false, trinket2 = false, ranks = false, perChar = true,
    target = "target", resetTarget = true, resetCombat = true, resetSecs = 0, resetShift = false,
}

function ns.MacroDB()
    db = ns.GetDB()
    local L = db.macros.list
    if #L == 0 then ns.NewSequence() end
    if db.macros.current > #L then db.macros.current = #L end
    return db.macros
end

function ns.CurrentSequence()
    local m = ns.MacroDB()
    local s = m.list[m.current]
    s.opts = s.opts or {}
    ns.CopyDefaults(OPT_DEFAULTS, s.opts)
    s.spells = s.spells or {}
    return s
end

function ns.NewSequence()
    db = ns.GetDB()
    local L = db.macros.list
    local n = #L + 1
    L[n] = { name = "Ugly Seq " .. n, spells = {}, opts = CopyTable(OPT_DEFAULTS) }
    db.macros.current = n
    return L[n]
end

function ns.DeleteSequence()
    local m = ns.MacroDB()
    table.remove(m.list, m.current)
    if #m.list == 0 then ns.NewSequence() end
    m.current = math.max(1, math.min(m.current, #m.list))
end

---------------------------------------------------------------------------
-- Spell / item info
---------------------------------------------------------------------------
local function SpellData(id)
    local d = { id = id }
    d.name, d.icon = ns.SpellInfo(id)
    d.rank = GetSpellSubtext and GetSpellSubtext(id) or nil
    local castMS = 0
    if C_Spell and C_Spell.GetSpellInfo then
        local i = C_Spell.GetSpellInfo(id)
        castMS = i and i.castTime or 0
    elseif GetSpellInfo then
        castMS = select(4, GetSpellInfo(id)) or 0
    end
    d.cast = (castMS or 0) / 1000
    d.cd, d.gcd = 0, 1.5
    if GetSpellBaseCooldown then
        local ok, cd, gcd = pcall(GetSpellBaseCooldown, id)
        if ok then d.cd = (cd or 0) / 1000; if gcd then d.gcd = gcd / 1000 end end
    end
    local ok, costs = pcall(function()
        return (C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id))
            or (GetSpellPowerCost and GetSpellPowerCost(id))
    end)
    if ok and type(costs) == "table" and costs[1] then d.cost, d.costType = costs[1].cost, costs[1].name end
    d.known = (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false
    return d
end

local function ItemData(id)
    local d = { id = id, item = true, cast = 0, cd = 0, gcd = 0, known = true }
    d.name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    if not d.name then
        -- not loaded yet: ask for it; the macro uses item:ID meanwhile, which the game accepts too
        d.loading = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    d.icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    return d
end

function ns.EntryData(e)
    if not e then return end
    if e.kind == "item" then return ItemData(e.id) end
    return SpellData(e.id)
end

-- what's on the cursor right now, as a sequence entry
function ns.CursorEntry()
    local kind, a, b, c = GetCursorInfo()
    if kind == "spell" then
        local id = c
        if not id and a and GetSpellBookItemInfo then id = select(2, GetSpellBookItemInfo(a, b)) end
        if id then return { kind = "spell", id = id } end
    elseif kind == "item" then
        return { kind = "item", id = a }
    elseif kind == "macro" then
        ns.P("macros can't go inside a cast sequence - drag spells or items.")
    end
end

function ns.PickupEntry(e)
    if not e then return end
    if e.kind == "item" then
        if C_Item and C_Item.PickupItem then pcall(C_Item.PickupItem, e.id) elseif PickupItem then pcall(PickupItem, e.id) end
    else
        if C_Spell and C_Spell.PickupSpell then pcall(C_Spell.PickupSpell, e.id) elseif PickupSpell then pcall(PickupSpell, e.id) end
    end
end

---------------------------------------------------------------------------
-- Build the macro text
---------------------------------------------------------------------------
local function EntryText(e, o)
    local d = ns.EntryData(e)
    if d and d.item and not d.name and d.id then return "item:" .. d.id end   -- name still loading
    if not d or not d.name then return nil end
    if not d.item and o.ranks and d.rank and d.rank:find("%d") then return d.name .. "(" .. d.rank .. ")" end
    return d.name
end

function ns.BuildMacro(s)
    local o = s.opts
    local lines = {}
    local names = {}
    for _, e in ipairs(s.spells) do
        local t = EntryText(e, o)
        if t then names[#names + 1] = t end
    end
    if o.showtooltip then lines[#lines + 1] = "#showtooltip" end
    if o.stopcasting then lines[#lines + 1] = "/stopcasting" end
    if o.targetNearest then lines[#lines + 1] = "/targetenemy [noharm][dead]" end
    if o.startattack then lines[#lines + 1] = "/startattack" end
    if o.trinket1 then lines[#lines + 1] = "/use 13" end
    if o.trinket2 then lines[#lines + 1] = "/use 14" end

    local cond = TARGET_COND[o.target] or ""
    if #names == 1 then
        lines[#lines + 1] = "/cast " .. (cond ~= "" and (cond .. " ") or "") .. names[1]
    elseif #names > 1 then
        local reset = {}
        if o.resetTarget then reset[#reset + 1] = "target" end
        if o.resetCombat then reset[#reset + 1] = "combat" end
        if o.resetShift then reset[#reset + 1] = "shift" end
        if (o.resetSecs or 0) > 0 then reset[#reset + 1] = tostring(o.resetSecs) end
        local parts = { "/castsequence" }
        if cond ~= "" then parts[#parts + 1] = cond end
        if #reset > 0 then parts[#parts + 1] = "reset=" .. table.concat(reset, "/") end
        parts[#parts + 1] = table.concat(names, ", ")
        lines[#lines + 1] = table.concat(parts, " ")
    end
    local body = table.concat(lines, "\n")
    return body, #body
end

---------------------------------------------------------------------------
-- Analysis: the "sequence plan" shown under the editor
---------------------------------------------------------------------------
local function IsShock(name) return name and name:find("Shock$") ~= nil end

function ns.AnalyzeSequence(s)
    local o = s.opts
    local out, warn, tips = {}, {}, {}
    local body, len = ns.BuildMacro(s)
    local entries = {}
    for _, e in ipairs(s.spells) do
        local d = ns.EntryData(e)
        if d and d.item and not d.name then d.name = "item (loading...)" end   -- keep the step, name comes later
        if d and d.name then entries[#entries + 1] = d end
    end

    -- step list with timing
    local t, starts = 0, {}
    local maxMana = ns.Known(UnitPowerMax("player", 0) or 0) or 0
    local manaLoop = 0
    for i, d in ipairs(entries) do
        local step = d.item and 0 or math.max(d.cast, (d.gcd or 0) > 0 and d.gcd or 0)
        starts[i] = t
        t = t + step
        if d.costType == "MANA" or (d.cost and not d.costType) then manaLoop = manaLoop + (d.cost or 0) end
        local bits = {}
        if d.item then bits[#bits + 1] = "item"
        else
            bits[#bits + 1] = d.cast > 0 and ("%.1fs cast"):format(d.cast) or "instant"
            if (d.gcd or 0) == 0 then bits[#bits + 1] = "no GCD" end
        end
        if d.cd > 0 then bits[#bits + 1] = ("%gs cooldown"):format(d.cd) end
        if d.cost and d.cost > 0 then bits[#bits + 1] = d.cost .. " " .. (d.costType or "mana"):lower() end
        local rank = (o.ranks and d.rank and d.rank ~= "") and (" (" .. d.rank .. ")") or ""
        out[#out + 1] = ("%d. |T%s:14|t |cffffffff%s|r%s  |cff999999- %s|r"):format(i, tostring(d.icon or 134400),
            d.name, rank, table.concat(bits, ", "))
        if not d.known then warn[#warn + 1] = d.name .. " isn't in your spellbook - that step will never cast and the sequence gets stuck there." end
        if d.cast > 0 then
            tips[#tips + 1] = d.name .. " has a cast time: if it's interrupted or you move, the sequence stays on that step until it finishes."
        end
    end
    local loop = t

    -- cooldown stalls (shocks share one cooldown)
    local groups = {}
    for i, d in ipairs(entries) do
        if d.cd > 0 then
            local key = IsShock(d.name) and "Shocks" or d.name
            groups[key] = groups[key] or { cd = 0, at = {} }
            groups[key].cd = math.max(groups[key].cd, d.cd)
            table.insert(groups[key].at, i)
        end
    end
    local wait = 0
    for key, g in pairs(groups) do
        local worst = 0
        for k, i in ipairs(g.at) do
            local nextI = g.at[k % #g.at + 1]
            local gap = (starts[nextI] - starts[i]) % (loop > 0 and loop or 1)
            if #g.at == 1 or gap <= 0 then gap = loop end
            if gap < g.cd then worst = math.max(worst, g.cd - gap) end
        end
        if worst > 0.05 then
            wait = wait + worst
            if key == "Shocks" then
                warn[#warn + 1] = ("Your shocks share one %gs cooldown. With them this close together the sequence waits about %.1fs each loop. Space them out or keep only one shock."):format(g.cd, worst)
            else
                warn[#warn + 1] = ("%s has a %gs cooldown but comes round again after %.1fs, so the sequence stalls about %.1fs on it each loop. Put it in its own /cast line, add more spells between, or use reset=%d so it starts over instead."):format(key, g.cd, g.cd - worst, worst, math.ceil(g.cd))
            end
        end
        if g.cd >= 30 then
            tips[#tips + 1] = key .. " is a long cooldown: most players keep those on a separate button so the sequence isn't held up."
        end
    end

    -- general checks
    if #entries == 0 then warn[#warn + 1] = "Drag spells from your spellbook onto the slots above." end
    if #entries == 1 then tips[#tips + 1] = "Only one spell, so this builds a plain /cast macro." end
    if len > 255 then
        warn[#warn + 1] = ("The macro is %d characters - WoW's limit is 255. Turn off spell ranks, drop trinket lines, or remove a step."):format(len)
    end
    if #entries > 1 and not (o.resetTarget or o.resetCombat or o.resetShift or (o.resetSecs or 0) > 0) then
        warn[#warn + 1] = "No reset option: if a step fails mid-fight the sequence stays out of order until it loops. Tick reset on target or combat."
    end
    if (o.resetSecs or 0) > 0 and o.resetSecs < 3 then
        warn[#warn + 1] = ("reset=%d is very short - pausing for a moment between presses will restart the sequence."):format(o.resetSecs)
    end
    if o.stopcasting then
        tips[#tips + 1] = "/stopcasting cancels your own cast if you press the button again mid-cast - good for interrupting a filler, bad if you spam the button."
    end
    if o.trinket1 or o.trinket2 then
        tips[#tips + 1] = "Trinket lines fire on every press; they're off the global cooldown so they don't slow the sequence."
    end
    if o.startattack and o.target == "self" then
        warn[#warn + 1] = "/startattack with a self-cast target: you'll start swinging at your target while casting on yourself."
    end
    if maxMana > 0 and manaLoop > 0 then
        local pct = manaLoop / maxMana * 100
        local line = ("One loop costs about %d mana (%d%% of your max)."):format(manaLoop, pct)
        if pct > 40 then warn[#warn + 1] = line .. " You'll run dry quickly spamming this." else tips[#tips + 1] = line end
    end

    local plan = {}
    plan[#plan + 1] = "|cffffd100Steps|r"
    for _, l in ipairs(out) do plan[#plan + 1] = l end
    if #entries > 1 then
        plan[#plan + 1] = (" |cff999999One full loop: about %.1fs of casting%s.|r"):format(loop,
            wait > 0 and (" + %.1fs waiting on cooldowns"):format(wait) or "")
    end
    if #warn > 0 then
        plan[#plan + 1] = " "
        plan[#plan + 1] = "|cffff6666Warnings|r"
        for _, w in ipairs(warn) do plan[#plan + 1] = "|cffff9999- " .. w .. "|r" end
    end
    if #tips > 0 then
        plan[#plan + 1] = " "
        plan[#plan + 1] = "|cff88ccffNotes|r"
        for _, w in ipairs(tips) do plan[#plan + 1] = "|cffbbddff- " .. w .. "|r" end
    end
    plan[#plan + 1] = " "
    plan[#plan + 1] = "|cffffd100Macro text|r"
    plan[#plan + 1] = "|cffdddddd" .. (body ~= "" and body or "(empty)") .. "|r"
    return table.concat(plan, "\n"), len, #warn
end

---------------------------------------------------------------------------
-- Save as a real macro, pick it up, or place it on a UglyUI button
---------------------------------------------------------------------------
local function MacroName(s)
    local n = (s.name or "Ugly"):sub(1, 16)
    return n
end

function ns.SaveSequenceMacro(s)
    if InCombatLockdown() then ns.P("can't save macros in combat.") return end
    local body, len = ns.BuildMacro(s)
    if len == 0 then ns.P("nothing to save yet.") return end
    if len > 255 then ns.P("macro is too long (" .. len .. "/255).") return end
    local name = MacroName(s)
    local idx = GetMacroIndexByName(name)
    local icon = "INV_MISC_QUESTIONMARK"
    local ok, err
    if idx and idx > 0 then
        ok, err = pcall(EditMacro, idx, name, icon, body)
    else
        ok, err = pcall(CreateMacro, name, icon, body, s.opts.perChar and true or nil)
    end
    if ok then
        ns.P("saved macro '" .. name .. "'.")
    else
        ns.P("couldn't save the macro (your macro slots may be full): " .. tostring(err))
    end
end

function ns.PickupSequenceMacro(s)
    if InCombatLockdown() then return end
    local idx = GetMacroIndexByName(MacroName(s))
    if not idx or idx == 0 then ns.SaveSequenceMacro(s) idx = GetMacroIndexByName(MacroName(s)) end
    if idx and idx > 0 then PickupMacro(idx) end
end

-- click any UglyUI button to drop the macro onto it
local assignOverlays, assignFrom = {}, nil
local function EndAssign()
    for _, o in ipairs(assignOverlays) do o:Hide() end
    assignFrom = nil
end
function ns.AssignSequenceMacro(s)
    if InCombatLockdown() then return end
    local idx = GetMacroIndexByName(MacroName(s))
    if not idx or idx == 0 then ns.SaveSequenceMacro(s) idx = GetMacroIndexByName(MacroName(s)) end
    if not idx or idx == 0 then return end
    assignFrom = idx
    for i = #assignOverlays + 1, #ns.allButtons do
        local b = ns.allButtons[i]
        local o = CreateFrame("Button", nil, b)
        o:SetAllPoints()
        o:SetFrameLevel(b:GetFrameLevel() + 45)
        o:RegisterForClicks("AnyUp")
        o.tex = o:CreateTexture(nil, "OVERLAY")
        o.tex:SetAllPoints()
        o.tex:SetColorTexture(1, 0.8, 0.1, 0.35)
        o:SetScript("OnClick", function(_, btn)
            if btn == "LeftButton" and assignFrom and b.slot and not InCombatLockdown() then
                PickupMacro(assignFrom)
                PlaceAction(b.slot)
                ClearCursor()
                ns.P("macro placed.")
            end
            EndAssign()
        end)
        o:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Left-click: put the macro here", 1, 0.82, 0)
            GameTooltip:AddLine("Right-click: cancel", 1, 1, 1)
            GameTooltip:Show()
        end)
        o:SetScript("OnLeave", function() GameTooltip:Hide() end)
        o:Hide()
        assignOverlays[i] = o
    end
    for i, o in ipairs(assignOverlays) do o:SetShown(ns.allButtons[i]:IsVisible()) end
    ns.P("click any highlighted button to put the macro there (right-click to cancel).")
end

function M.apply() db = ns.GetDB() end
