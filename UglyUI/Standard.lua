-- UglyUI - Standard bars
-- Blizzard's usual action bar layout (main bar + bottom left/right + two right bars) rebuilt
-- with UglyUI buttons, so they get your shapes, borders, underlays and themes.
-- They use the same action slots as Blizzard's bars and pick up your existing keybinds.

local ADDON, ns = ...
local db

local BARS = {
    { key = "main",        name = "Main bar",          start = 1,  bind = "ACTIONBUTTON%d" },
    { key = "bottomLeft",  name = "Bottom left bar",   start = 61, bind = "MULTIACTIONBAR1BUTTON%d" },
    { key = "bottomRight", name = "Bottom right bar",  start = 49, bind = "MULTIACTIONBAR2BUTTON%d" },
    { key = "right",       name = "Right bar",         start = 25, bind = "MULTIACTIONBAR3BUTTON%d" },
    { key = "right2",      name = "Right bar 2",       start = 37, bind = "MULTIACTIONBAR4BUTTON%d" },
}
ns.STD_BARS = BARS

local M = {
    key = "std",
    defaults = {
        enabled      = false,
        hideBlizzard = true,
        bars         = { main = true, bottomLeft = true, bottomRight = false, right = false, right2 = false },
        perRow       = 12,
        rightVertical = true,
        size         = 40,
        spacing      = 4,
        scale        = 1,
        shape        = "rounded",
        fade         = false,
        points       = {
            main        = { "BOTTOM", "BOTTOM", 0, 14 },
            bottomLeft  = { "BOTTOM", "BOTTOM", 0, 60 },
            bottomRight = { "BOTTOM", "BOTTOM", 0, 106 },
            right       = { "RIGHT", "RIGHT", -8, 0 },
            right2      = { "RIGHT", "RIGHT", -54, 0 },
        },
    },
}
ns.RegisterModule(M)

local bindOwner = CreateFrame("Frame", "UglyUIStdBindOwner", UIParent)
local bars = {}

-- main bar pages like Blizzard's (Shift+mousewheel / page keys / stances)
local main = CreateFrame("Frame", "UglyUIStdMain", UIParent, "SecureHandlerStateTemplate")
main:SetAttribute("_onstate-page", [[
    local page = tonumber(newstate) or 1
    for i = 1, #buttons do buttons[i]:SetAttribute("action", (page - 1) * 12 + i) end
]])
bars.main = main

for _, def in ipairs(BARS) do
    local f = bars[def.key] or CreateFrame("Frame", "UglyUIStd" .. def.key, UIParent)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f.def = def
    f.buttons = {}
    f.panel = ns.CreatePanel(f)
    for i = 1, 12 do
        local name = "UglyUIStd" .. def.key .. "Button" .. i
        local b = ns.CreateActionButton(name, f, def.start + i - 1, { name = def.name .. " " .. i }, "std", i)
        b.def = def
        f.buttons[i] = b
        if def.key == "main" then f:SetFrameRef("b" .. i, b) end
    end
    bars[def.key] = f
    f:Hide()
    ns.CreateMover(f, def.name, function(p) db.std.points[def.key] = p end)
    ns.fadeBars[#ns.fadeBars + 1] = { frame = f, enabled = function() return db.std.fade end }
end
main:Execute([[
    buttons = newtable()
    for i = 1, 12 do buttons[i] = self:GetFrameRef("b" .. i) end
]])

local PAGE_DRIVER = "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; "
    .. "[actionbar:2] 2; [actionbar:3] 3; [actionbar:4] 4; [actionbar:5] 5; [actionbar:6] 6; 1"

local function KeyFor(def, i)
    return GetBindingKey(def.bind:format(i))
end

local function ApplyBindings()
    if InCombatLockdown() then return end
    ClearOverrideBindings(bindOwner)
    if not db.std.enabled then return end
    for _, def in ipairs(BARS) do
        if db.std.bars[def.key] then
            for i = 1, 12 do
                local keys = { GetBindingKey(def.bind:format(i)) }
                for _, k in ipairs(keys) do
                    SetOverrideBindingClick(bindOwner, true, k, bars[def.key].buttons[i]:GetName(), ns.KEYBIND_BUTTON or "LeftButton")
                end
            end
        end
    end
end

local function Layout(f)
    local S = db.std
    local def = f.def
    local size, gap = S.size, S.spacing
    local perRow = S.perRow
    if (def.key == "right" or def.key == "right2") and S.rightVertical then perRow = 1 end
    local rows = math.ceil(12 / perRow)
    f:SetScale(S.scale)
    f:SetSize(perRow * size + (perRow - 1) * gap + 12, rows * size + (rows - 1) * gap + 12)
    local p = S.points[def.key]
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    for i, b in ipairs(f.buttons) do
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        ns.StyleButton(b, S.shape, size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 6 + col * (size + gap), -6 - row * (size + gap))
        local key = KeyFor(def, i)
        b.hotkey:SetText((db.showKeys and key) and ns.ShortKey(key) or "")
    end
    ns.StylePanel(f.panel)
end

-- (our own override bindings also fire UPDATE_BINDINGS, so only react to real changes)
local lastSig
local function Signature()
    local parts = {}
    for _, def in ipairs(BARS) do
        for i = 1, 12 do parts[#parts + 1] = table.concat({ GetBindingKey(def.bind:format(i)) }, ",") end
    end
    return table.concat(parts, ";")
end
function M.apply()
    db = ns.GetDB()
    local S = db.std
    for _, def in ipairs(BARS) do
        local f = bars[def.key]
        local show = S.enabled and S.bars[def.key]
        f:SetShown(show and true or false)
        if show then Layout(f) end
    end
    if S.enabled and S.bars.main then
        UnregisterStateDriver(main, "page")
        RegisterStateDriver(main, "page", PAGE_DRIVER)
    else
        UnregisterStateDriver(main, "page")
    end
    ApplyBindings()
    lastSig = Signature()
end

function M.resetPositions()
    db = ns.GetDB()
    db.std.points = CopyTable(M.defaults.points)
    db.std.scale = 1
end

-- keep keybinds in sync when you change them in Blizzard's Key Bindings window
local ev = CreateFrame("Frame")
ev:RegisterEvent("UPDATE_BINDINGS")
ev:SetScript("OnEvent", function()
    if not (db and db.std.enabled) or InCombatLockdown() then return end
    local sig = Signature()
    if sig == lastSig then return end
    lastSig = sig
    M.apply()
end)
