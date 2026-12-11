-- UglyUI - Sidebars
-- Up to three extra action bars that sit alongside any bar layout (controller, mouse, touchpad or
-- standard bars). Each one: on/off, how many buttons, vertical or horizontal, how many rows/columns,
-- button size, spacing, shape, scale, fade, and drag it anywhere while your bars are unlocked.
--
-- They use Blizzard's action bars 6, 7 and 8 (action slots 145-180), which none of UglyUI's layouts
-- use, so nothing clashes - and the keys you bind to "Action Bar 6/7/8" in the game's Key Bindings
-- press them.

local ns = UglyUI
if not ns then return end
local db

local SETS = {
    { start = 145, bind = "MULTIACTIONBAR5BUTTON%d", name = "Sidebar 1", blizz = "Action Bar 6" },
    { start = 157, bind = "MULTIACTIONBAR6BUTTON%d", name = "Sidebar 2", blizz = "Action Bar 7" },
    { start = 169, bind = "MULTIACTIONBAR7BUTTON%d", name = "Sidebar 3", blizz = "Action Bar 8" },
}
ns.SIDEBAR_SETS = SETS

local function BarDefaults(vertical, point)
    return {
        on       = false,
        buttons  = 12,          -- 1..12
        lines    = 1,           -- columns when vertical, rows when horizontal
        vertical = vertical,
        size     = 36,
        spacing  = 4,
        scale    = 1,
        shape    = "rounded",
        fade     = false,       -- fade out of combat like the other bars
        point    = point,
    }
end

local M = {
    key = "sidebars",
    defaults = {
        edit = "1",             -- which sidebar the settings page is showing
        bars = {
            BarDefaults(true,  { "RIGHT", "RIGHT", -8, 0 }),
            BarDefaults(true,  { "RIGHT", "RIGHT", -54, 0 }),
            BarDefaults(false, { "BOTTOM", "BOTTOM", 0, 170 }),
        },
    },
}
ns.RegisterModule(M)

local bindOwner = CreateFrame("Frame", "UglyUISidebarBindOwner", UIParent)
local bars = {}

-- buttons are secure, so they're made once (out of combat) and only shown, hidden and moved after that
local function Build()
    if bars[1] or InCombatLockdown() then return end
    for n, set in ipairs(SETS) do
        local f = CreateFrame("Frame", "UglyUISidebar" .. n, UIParent)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f.set, f.n = set, n
        f.buttons = {}
        f.panel = ns.CreatePanel(f)
        for i = 1, 12 do
            -- "std" kind: like the standard bars, keys come from the game's Key Bindings (tooltips, bind mode)
            local b = ns.CreateActionButton("UglyUISidebar" .. n .. "Button" .. i, f, set.start + i - 1,
                { name = set.name .. " " .. i }, "std", i)
            b.def = { bind = set.bind, name = set.name }
            f.buttons[i] = b
        end
        f:Hide()
        ns.CreateMover(f, set.name, function(p) db.sidebars.bars[n].point = p end)
        ns.fadeBars[#ns.fadeBars + 1] = { frame = f, enabled = function() return db.sidebars.bars[n].fade end }
        bars[n] = f
    end
end

local function Clamp(v, lo, hi, def)
    v = tonumber(v) or def
    return math.max(lo, math.min(hi, math.floor(v + 0.5)))
end

local function Layout(f, S)
    local count = Clamp(S.buttons, 1, 12, 12)
    local lines = Clamp(S.lines, 1, count, 1)
    local along = math.ceil(count / lines)            -- buttons in each column (vertical) or row (horizontal)
    local cols, rows
    if S.vertical then cols, rows = lines, along else cols, rows = along, lines end
    local size, gap = S.size or 36, S.spacing or 4
    f:SetScale(S.scale or 1)
    f:SetSize(cols * size + (cols - 1) * gap + 12, rows * size + (rows - 1) * gap + 12)
    local p = S.point or M.defaults.bars[f.n].point
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    for i, b in ipairs(f.buttons) do
        if i <= count then
            local k = i - 1
            local col, row
            if S.vertical then col, row = math.floor(k / along), k % along
            else col, row = k % along, math.floor(k / along) end
            ns.StyleButton(b, S.shape or "rounded", size, size)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 6 + col * (size + gap), -6 - row * (size + gap))
            local key = GetBindingKey(f.set.bind:format(i))
            b.hotkey:SetText((db.showKeys and key) and ns.ShortKey(key) or "")
            b:Show()
        else
            b:Hide()
        end
    end
    ns.StylePanel(f.panel)
end

-- the keys you bound to Blizzard's action bars 6-8 press these buttons instead
local function ApplyBindings()
    if InCombatLockdown() then return end
    ClearOverrideBindings(bindOwner)
    for n, f in ipairs(bars) do
        local S = db.sidebars.bars[n]
        if S.on then
            for i = 1, Clamp(S.buttons, 1, 12, 12) do
                for _, k in ipairs({ GetBindingKey(f.set.bind:format(i)) }) do
                    SetOverrideBindingClick(bindOwner, true, k, f.buttons[i]:GetName(), ns.KEYBIND_BUTTON or "LeftButton")
                end
            end
        end
    end
end

local lastSig
local function Signature()
    local parts = {}
    for _, set in ipairs(SETS) do
        for i = 1, 12 do parts[#parts + 1] = table.concat({ GetBindingKey(set.bind:format(i)) }, ",") end
    end
    return table.concat(parts, ";")
end

function M.apply()
    db = ns.GetDB()
    if InCombatLockdown() then return end   -- SafeApply runs us again after combat
    Build()
    for n, f in ipairs(bars) do
        local S = db.sidebars.bars[n]
        f:SetShown(S.on and true or false)
        if S.on then Layout(f, S) end
    end
    ApplyBindings()
    lastSig = Signature()
end

function M.resetPositions()
    db = ns.GetDB()
    for n, S in ipairs(db.sidebars.bars) do
        S.point = CopyTable(M.defaults.bars[n].point)
        S.scale = 1
    end
end

-- keep keys in sync when they're changed in the game's Key Bindings window
local ev = CreateFrame("Frame")
ev:RegisterEvent("UPDATE_BINDINGS")
ev:SetScript("OnEvent", function()
    if not db or InCombatLockdown() then return end
    local sig = Signature()
    if sig == lastSig then return end
    lastSig = sig
    M.apply()
end)

SLASH_UGLYUISIDEBARS1 = "/usb"
SlashCmdList.UGLYUISIDEBARS = function(msg)
    db = ns.GetDB()
    local n = tonumber((msg or ""):match("%d"))
    if n and db.sidebars.bars[n] then
        local S = db.sidebars.bars[n]
        S.on = not S.on
        ns.P(("sidebar %d: %s"):format(n, S.on and "on" or "off"))
        ns.SafeApply()
        if ns.RefreshConfig then ns.RefreshConfig() end
    else
        ns.P("/usb 1, /usb 2 or /usb 3 turns a sidebar on or off. Everything else: /ugly > Sidebars.")
    end
end
