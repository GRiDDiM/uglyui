-- UglyUI - floating combat text
-- Damage you deal pops off your target (above its nameplate when one is showing), damage and
-- heals you take float up beside your character. Three presets: Minimal, Basic, Extravagant.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "fct",
    defaults = {
        enabled      = true,
        preset       = "basic",   -- minimal, basic, extravagant
        outgoing     = true,
        incoming     = true,
        heals        = true,
        misses       = true,
        schoolColors = true,
        fontSize     = 20,
        critScale    = 1.6,
        shake        = false,
        icons        = false,
        merge        = false,     -- add up fast hits into one number
        hideBlizzard = true,      -- no double numbers (your old setting comes back if you turn this off)
        point        = { "CENTER", "CENTER", 0, 60 },
    },
}
ns.RegisterModule(M)

ns.FCT_PRESETS = { "minimal", "basic", "extravagant" }
local PRESET = {
    minimal     = { outgoing = true, incoming = false, heals = false, misses = false, schoolColors = false,
                    fontSize = 16, critScale = 1.3, shake = false, icons = false, merge = true },
    basic       = { outgoing = true, incoming = true, heals = true, misses = true, schoolColors = true,
                    fontSize = 20, critScale = 1.6, shake = false, icons = false, merge = false },
    extravagant = { outgoing = true, incoming = true, heals = true, misses = true, schoolColors = true,
                    fontSize = 26, critScale = 2.2, shake = true, icons = true, merge = false },
}
function ns.ApplyFCTPreset(key)
    db = ns.GetDB()
    local p = PRESET[key]
    if not p then return end
    for k, v in pairs(p) do db.fct[k] = v end
    db.fct.preset = key
    ns.SafeApply()
end

local SCHOOL = {
    [1] = { 1, 0.95, 0.75 },  [2] = { 1, 0.9, 0.5 },   [4] = { 1, 0.5, 0.1 },  [8] = { 0.4, 1, 0.3 },
    [16] = { 0.5, 0.85, 1 },  [32] = { 0.7, 0.45, 1 }, [64] = { 1, 0.5, 1 },
}
local MISS_WORDS = { MISS = "Miss", DODGE = "Dodge", PARRY = "Parry", BLOCK = "Block", RESIST = "Resist",
                     ABSORB = "Absorb", IMMUNE = "Immune", EVADE = "Evade", DEFLECT = "Deflect", REFLECT = "Reflect" }
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- anchor for incoming text (movable)
local anchor = CreateFrame("Frame", "UglyUICombatTextAnchor", UIParent)
anchor:SetSize(120, 40)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)
ns.CreateMover(anchor, "Combat text", function(p) db.fct.point = p end)

---------------------------------------------------------------------------
-- Text pool
---------------------------------------------------------------------------
local pool, live = {}, {}
local function Get()
    local f = tremove(pool)
    if not f then
        f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(1, 1)
        f:SetFrameStrata("HIGH")
        f.text = f:CreateFontString(nil, "OVERLAY")
        f.text:SetPoint("CENTER")
        f.icon = f:CreateTexture(nil, "OVERLAY")
        f.icon:SetSize(18, 18)
        f.icon:SetPoint("RIGHT", f.text, "LEFT", -3, 0)
        f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    return f
end

local function Spawn(text, r, g, b, crit, side, icon, onPlate)
    local C = db.fct
    local f = Get()
    f.text:SetFont(font, C.fontSize, crit and "THICKOUTLINE" or "OUTLINE")
    f.text:SetText(text)
    f.text:SetTextColor(r, g, b)
    f.icon:SetShown(C.icons and icon ~= nil)
    if icon then f.icon:SetTexture(icon) end
    f.crit, f.t, f.side = crit, 0, side
    f.life = crit and 1.6 or 1.2
    f.dx = (math.random() - 0.5) * 30 + (side == "in" and -40 or 0)
    f.plate = onPlate
    f.baseX, f.baseY = 0, 0
    f:ClearAllPoints()
    if onPlate then
        f:SetPoint("BOTTOM", onPlate, "TOP", 0, 6)
    elseif side == "in" then
        f:SetPoint("CENTER", anchor, "CENTER", -60, 0)
    else
        f:SetPoint("CENTER", anchor, "CENTER", 60, 30)
    end
    f:Show()
    live[f] = true
end

local updater = CreateFrame("Frame")
updater:SetScript("OnUpdate", function(_, dt)
    local C = db and db.fct
    for f in pairs(live) do
        f.t = f.t + dt
        local p = f.t / f.life
        if p >= 1 or (f.plate and not f.plate:IsVisible()) then
            f:Hide()
            live[f] = nil
            pool[#pool + 1] = f
        else
            local s = 1
            if f.crit then
                s = f.t < 0.12 and (C.critScale + 0.6 - f.t / 0.12 * 0.6) or C.critScale
            end
            f:SetScale(s)
            local up = 70 * p
            local sx = (f.crit and C.shake and f.t < 0.3) and (math.random() - 0.5) * 8 or 0
            f.text:ClearAllPoints()
            f.text:SetPoint("CENTER", f, "CENTER", (f.dx * p + sx) / s, up / s)
            f:SetAlpha(p < 0.7 and 1 or (1 - (p - 0.7) / 0.3))
        end
    end
end)

---------------------------------------------------------------------------
-- Who did it? (the combat log is off-limits, so we attribute hits on your target to you
-- when you're solo, or when you cast / auto-attacked a moment ago)
---------------------------------------------------------------------------
local lastAct, lastIcon = 0, nil
local function Mine()
    if not IsInGroup() then return true end
    if GetTime() - lastAct < 1.2 then return true end
    return IsCurrentSpell and IsCurrentSpell(6603) or false
end

local merged = { amount = 0, crit = false, t = 0 }
local function FlushMerge()
    if merged.amount > 0 then
        local c = merged.color
        Spawn(tostring(merged.amount), c[1], c[2], c[3], merged.crit, "out", merged.icon, merged.plate)
    end
    merged.amount, merged.crit, merged.t = 0, false, 0
end

-- In dungeons WoW hands over hit numbers (and sometimes the hit type) as "secret" values: we can
-- show them but not compare or add them up. Secret hits are shown as-is, without merging.
local IsSecret, Known = ns.IsSecret, ns.Known

local function Outgoing(action, desc, amount, school)
    local C = db.fct
    if not C.outgoing or IsSecret(action) then return end
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
    if plate and plate.IsForbidden and plate:IsForbidden() then plate = nil end
    if action == "WOUND" and amount ~= nil and IsSecret(amount) then
        Spawn(amount, 1, 1, 1, false, "out", lastIcon, plate)
    elseif action == "WOUND" and amount and amount > 0 then
        local crit = (not IsSecret(desc)) and desc == "CRITICAL"
        local c = (C.schoolColors and SCHOOL[Known(school) or 1]) or { 1, 1, 1 }
        if crit and not C.schoolColors then c = { 1, 0.85, 0.2 } end
        if C.merge then
            if merged.amount == 0 then
                merged.color, merged.icon, merged.plate = c, lastIcon, plate
                C_Timer.After(0.35, FlushMerge)
            end
            merged.amount = merged.amount + amount
            merged.crit = merged.crit or crit
            return
        end
        Spawn((crit and C.preset == "extravagant") and (amount .. "!") or tostring(amount), c[1], c[2], c[3], crit, "out",
              lastIcon, plate)
    elseif MISS_WORDS[action] and C.misses then
        Spawn(MISS_WORDS[action], 0.75, 0.75, 0.75, false, "out", nil, plate)
    end
end

local function Incoming(action, desc, amount, school)
    local C = db.fct
    if IsSecret(action) then return end
    local crit = (not IsSecret(desc)) and desc == "CRITICAL"
    if IsSecret(amount) then
        if action == "WOUND" and C.incoming then Spawn(amount, 1, 0.25, 0.2, false, "in")
        elseif action == "HEAL" and C.heals then Spawn(amount, 0.3, 1, 0.4, false, "in") end
        return
    end
    if action == "WOUND" and amount and amount > 0 and C.incoming then
        Spawn("-" .. amount, 1, 0.25, 0.2, crit, "in")
    elseif action == "HEAL" and amount and amount > 0 and C.heals then
        Spawn("+" .. amount, 0.3, 1, 0.4, crit, "in")
    elseif MISS_WORDS[action] and C.incoming and C.misses then
        Spawn(MISS_WORDS[action], 0.8, 0.8, 1, false, "in")
    end
end

---------------------------------------------------------------------------
-- Blizzard's own combat text (optional off switch, restored when you turn it back on)
---------------------------------------------------------------------------
local CVARS = { "floatingCombatTextCombatDamage", "enableFloatingCombatText", "floatingCombatTextCombatHealing" }
local function SyncBlizzard()
    if InCombatLockdown() or not (C_CVar and C_CVar.GetCVar) then return end
    local C = db.fct
    local want = C.enabled and C.hideBlizzard
    if want and not C.savedCVars then
        C.savedCVars = {}
        for _, cv in ipairs(CVARS) do
            local ok, v = pcall(C_CVar.GetCVar, cv)
            if ok and v then C.savedCVars[cv] = v pcall(C_CVar.SetCVar, cv, "0") end
        end
    elseif not want and C.savedCVars then
        for cv, v in pairs(C.savedCVars) do pcall(C_CVar.SetCVar, cv, v) end
        C.savedCVars = nil
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit, a2, a3, a4, a5)
    if not db or not db.fct.enabled then return end
    if event == "UNIT_COMBAT" then
        if unit == "target" and ns.Truthy(UnitIsUnit("target", "player")) ~= true and Mine() then
            ns.Guard("Combat text", Outgoing, a2, a3, a4, a5)
        elseif unit == "player" then
            ns.Guard("Combat text", Incoming, a2, a3, a4, a5)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit == "player" then
            lastAct = GetTime()
            local spellID = a4 or a3
            local tex = spellID and GetSpellTexture and GetSpellTexture(spellID)
            lastIcon = tex
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        SyncBlizzard()
    end
end)

function M.apply()
    db = ns.GetDB()
    local C = db.fct
    if C.enabled then
        pcall(ev.RegisterEvent, ev, "UNIT_COMBAT")
        pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        ev:UnregisterAllEvents()
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    SyncBlizzard()
    local p = C.point
    anchor:ClearAllPoints()
    anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function M.resetPositions()
    ns.GetDB().fct.point = CopyTable(M.defaults.point)
end

function ns.CombatTextTest()
    db = ns.GetDB()
    local C = db.fct
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
    if plate and plate.IsForbidden and plate:IsForbidden() then plate = nil end
    local seq = {
        function() Spawn("312", 1, 0.95, 0.75, false, "out", nil, plate) end,
        function() Spawn("587", 0.4, 1, 0.3, false, "out", nil, plate) end,
        function() Spawn(C.preset == "extravagant" and "1,284!" or "1284", 0.4, 1, 0.3, true, "out", nil, plate) end,
        function() Spawn("Dodge", 0.75, 0.75, 0.75, false, "out", nil, plate) end,
        function() Spawn("-96", 1, 0.25, 0.2, false, "in") end,
        function() Spawn("+240", 0.3, 1, 0.4, false, "in") end,
    }
    for i, fn in ipairs(seq) do C_Timer.After((i - 1) * 0.25, fn) end
end
