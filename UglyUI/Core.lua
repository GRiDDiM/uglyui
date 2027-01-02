-- UglyUI - Core (formerly PadStyleBars)
-- Controller-style, mouse-wheel and touchpad-style action bars for WoW Forever, plus
-- optional modules (ticker, unit frames, minimap, viewport). The controller bar reads the
-- same action slots as Blizzard's Gamepad UI so your hotbars stay put when you switch.

local ADDON, ns = ...
ns.ADDON = ADDON
ns.modules = {}
UglyUI = ns   -- the optional UglyUI_* module addons find the core through this

-- Modules register as their file loads. Optional modules can load late (switched on from the
-- Modules tab), so fill in their settings and start them right away when that happens.
-- Listen to a unit event for just the units we use (UNIT_HEALTH, UNIT_AURA... fire for every party
-- member and nameplate otherwise). Falls back to a plain registration on clients without it.
function ns.RegUnit(frame, event, ...)
    if frame.RegisterUnitEvent and pcall(frame.RegisterUnitEvent, frame, event, ...) then return end
    pcall(frame.RegisterEvent, frame, event)
end

function ns.RegisterModule(m)
    ns.modules[#ns.modules + 1] = m
    local db = ns.GetDB and ns.GetDB()
    if db and m.defaults then
        if type(db[m.key]) ~= "table" then db[m.key] = {} end
        ns.CopyDefaults(m.defaults, db[m.key])
    end
    if ns.loggedIn then
        if m.init then ns.Try(m.key or "module", m.init) end
        ns.SafeApply()
    end
end

---------------------------------------------------------------------------
-- Constants
---------------------------------------------------------------------------
local NUM_PAD    = 8   -- Up, Right, Down, Left, Y, B, X, A
local NUM_PAGES  = 4   -- base, LT, RT, LT+RT
local NUM_SETS   = 3
local NUM_MOUSE  = 12  -- wheel up / middle / wheel down  x  (plain, ctrl, alt, ctrl+alt)
ns.NUM_PAD, ns.NUM_PAGES, ns.NUM_SETS, ns.NUM_MOUSE = NUM_PAD, NUM_PAGES, NUM_SETS, NUM_MOUSE
ns.PAGE_NAMES = { "", "LT + ", "RT + ", "LT+RT + ", "Stealth + " }
local STEALTH_PAGE = 5   -- extra controller layer used while a rogue is stealthed
ns.STEALTH_PAGE = STEALTH_PAGE
local _, PLAYER_CLASS = UnitClass("player")
ns.PLAYER_CLASS = PLAYER_CLASS

local MEDIA  = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
ns.MEDIA = MEDIA
local ARROW  = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local SHAPES = {
    circle     = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
    square     = "Interface\\Buttons\\WHITE8X8",
    rounded    = MEDIA .. "Rounded.tga",
    hexagon    = MEDIA .. "Hexagon.tga",
    octagon    = MEDIA .. "Octagon.tga",
    diamond    = MEDIA .. "Diamond.tga",
    pill       = MEDIA .. "Pill.tga",
    ring       = MEDIA .. "Ring.tga",
    arrowUp    = MEDIA .. "ArrowUp.tga",
    arrowDown  = MEDIA .. "ArrowDown.tga",
    wedgeUp    = MEDIA .. "WedgeUp.tga",
    wedgeDown  = MEDIA .. "WedgeUp.tga",     -- same image as up
    wedgeLeft  = MEDIA .. "WedgeLeft.tga",
    wedgeRight = MEDIA .. "WedgeLeft.tga",   -- same image as left
}
ns.SHAPES = SHAPES
local SOFT = MEDIA .. "Soft.tga"
ns.SOFT = SOFT

ns.BUTTON_SHAPES = { "circle", "rounded", "square", "hexagon", "octagon", "diamond" }
ns.WHEEL_STYLES  = { "oval", "arrow", "pill", "rounded", "diamond", "hexagon" }
ns.UNDERLAYS     = { "none", "discs", "shadow", "glow", "panel" }
ns.BORDER_COLORS = { "silver", "gold", "bronze", "class", "shaman", "cyan", "purple",
                     "nature", "fire", "ice", "shadow", "light", "beige", "neon", "console", "lavender", "money", "puke", "xmas", "rose", "pastel", "usa", "pumpkin", "clover", "harvest", "black", "white" }
local COLORS = {
    silver = { 0.55, 0.58, 0.66 }, gold   = { 0.85, 0.68, 0.20 }, bronze = { 0.62, 0.43, 0.25 },
    shaman = { 0.00, 0.44, 0.87 }, cyan   = { 0.10, 0.85, 1.00 }, purple = { 0.62, 0.30, 1.00 },
    red    = { 1.00, 0.20, 0.15 }, green  = { 0.25, 0.95, 0.40 }, black  = { 0, 0, 0 },
    white  = { 1, 1, 1 },
    nature = { 0.35, 0.85, 0.30 }, fire   = { 1.00, 0.45, 0.10 }, ice   = { 0.60, 0.88, 1.00 },
    shadow = { 0.55, 0.25, 0.85 }, light  = { 1.00, 0.88, 0.55 }, beige = { 0.76, 0.68, 0.54 },
    neon   = { 1.00, 0.15, 0.75 }, console = { 1.00, 0.60, 0.20 }, lavender = { 0.75, 0.60, 1.00 },
    money  = { 0.25, 0.90, 0.45 }, puke   = { 0.62, 0.70, 0.08 },
    xmas   = { 0.90, 0.16, 0.20 }, rose   = { 1.00, 0.35, 0.62 }, pastel = { 0.55, 0.90, 0.78 },
    usa    = { 0.30, 0.50, 1.00 }, pumpkin = { 1.00, 0.50, 0.05 },
    clover = { 0.20, 0.80, 0.35 }, harvest = { 0.90, 0.55, 0.16 },
}
ns.COLORS = COLORS

local PAD_LAYOUT = {
    { cluster = -1, dx =  0, dy =  1, glyph = "UP",    name = "D-pad Up" },
    { cluster = -1, dx =  1, dy =  0, glyph = "RIGHT", name = "D-pad Right" },
    { cluster = -1, dx =  0, dy = -1, glyph = "DOWN",  name = "D-pad Down" },
    { cluster = -1, dx = -1, dy =  0, glyph = "LEFT",  name = "D-pad Left" },
    { cluster =  1, dx =  0, dy =  1, glyph = "Y",     name = "Y" },
    { cluster =  1, dx =  1, dy =  0, glyph = "B",     name = "B" },
    { cluster =  1, dx = -1, dy =  0, glyph = "X",     name = "X" },
    { cluster =  1, dx =  0, dy = -1, glyph = "A",     name = "A" },
}
ns.PAD_LAYOUT = PAD_LAYOUT

-- Mouse columns: plain on top, Ctrl lower-left, Alt lower-right, Ctrl+Alt below the middle.
local MOUSE_COLS = {
    plain   = { x =  0, y =  1, label = nil },
    ctrl    = { x = -1, y =  0, label = "CTRL" },
    alt     = { x =  1, y =  0, label = "ALT" },
    ctrlalt = { x =  0, y = -1, label = "CTRL+ALT" },
}
local MOUSE_LAYOUT = {}
for _, c in ipairs({ { "plain", "" }, { "ctrl", "Ctrl + " }, { "alt", "Alt + " }, { "ctrlalt", "Ctrl+Alt + " } }) do
    for _, r in ipairs({ { 1, "Wheel Up" }, { 0, "Middle Button" }, { -1, "Wheel Down" } }) do
        MOUSE_LAYOUT[#MOUSE_LAYOUT + 1] = { col = c[1], row = r[1], name = c[2] .. r[2] }
    end
end
ns.MOUSE_LAYOUT = MOUSE_LAYOUT

local FACE_COLORS = {
    Y = { 1.00, 0.82, 0.10 }, B = { 0.95, 0.30, 0.25 },
    X = { 0.30, 0.60, 1.00 }, A = { 0.40, 0.85, 0.40 },
}
local ARROW_ROT = { RIGHT = 0, UP = math.pi / 2, LEFT = math.pi, DOWN = -math.pi / 2 }

local SIZES = {
    normal  = { btn = 50, spread = 54, clusterX = 150, badge = 18,
                ovalW = 40, ovalH = 54, circle = 42, gap = 3 },
    compact = { btn = 36, spread = 39, clusterX = 108, badge = 13,
                ovalW = 30, ovalH = 42, circle = 32, gap = 2 },
}

local DEFAULTS = {
    version     = 10,
    showPad     = true,
    showMouse   = true,
    mouseSets   = { plain = true, ctrl = true, alt = true, ctrlalt = true },
    padLayers   = { lt = true, rt = true, both = true },
    compact     = false,
    locked      = true,
    set         = 1,
    padPoint    = { "BOTTOM", "BOTTOM", 0, 110 },
    mousePoint  = { "BOTTOM", "BOTTOM", 0, 110 },
    padScale    = 1,
    mouseScale  = 0.85,
    padSpacing  = 0,
    mouseSpacing = 0,
    keys        = { "1", "2", "3", "4", "5", "6", "7", "" },
    padKeys     = { "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT", "PAD4", "PAD2", "PAD3", "PAD1" },
    mouseKeys   = { "MOUSEWHEELUP", "BUTTON3", "MOUSEWHEELDOWN",
                    "CTRL-MOUSEWHEELUP", "CTRL-BUTTON3", "CTRL-MOUSEWHEELDOWN",
                    "ALT-MOUSEWHEELUP", "ALT-BUTTON3", "ALT-MOUSEWHEELDOWN",
                    "ALT-CTRL-MOUSEWHEELUP", "ALT-CTRL-BUTTON3", "ALT-CTRL-MOUSEWHEELDOWN" },
    modLT       = "SHIFT",
    modRT       = "CTRL",
    setNextKey  = "",
    setPrevKey  = "",
    autoHide    = false,
    overrideGamepad = false,
    jumpOnEmptyA = true,
    gamepadCVar = "GamePadEnable",
    hideMainBar = false, hideBottomBars = false, hideSideBars = false,
    hideMicroMenu = false, hideBags = false, hideArt = false, hideXPBar = false, hideTracker = false,
    showGlyphs  = true,
    showKeys    = true,
    themeShapes = true,
    flashOnPress = true,
    quietNotReady = true,  -- hide "Spell is not ready yet" style errors and their voice line
    quietResource = false, -- also hide "Not enough energy / rage / mana"
    resizeGrips = true,    -- a drag corner on UglyUI's windows and panels (see Shared.lua)
    panelScale  = {},      -- [frame name] = size you dragged it to (1 = normal)
    dragBlizz   = true,    -- drag Blizzard's windows by their title bar (see Shared.lua)
    panelPos    = {},      -- [frame name] = { point, relativePoint, x, y } where you dragged it
    fadePad     = false,
    fadeMouse   = false,
    fadeAlpha   = 0.25,
    padShape    = "circle",
    mouseStyle  = "oval",
    midShape    = "circle",
    borderSize  = 3,
    borderColor = "silver",
    borderAlpha = 0.95,
    iconInset   = 1,
    underlay    = "none",
    underlayAlpha = 0.6,
    minimap     = { hide = false, angle = 215 },
    map         = {},
    aStart      = 97,       -- A button slots 97..108
    mouseStart  = 109,      -- mouse bar slots 109..120
    stealthPage = true,     -- rogues: controller bar switches to the stealth layer in stealth
    stealthStart = 73,      -- stealth layer slots 73..80 (= Blizzard's rogue stealth bar)
    savedCVars  = {},
}

local db
function ns.GetDB() return db end

local function P(...) print("|cff33ccffUglyUI:|r", ...) end
ns.P = P

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end
ns.CopyDefaults = CopyDefaults

-- Run a step and report errors in chat instead of breaking everything after it.
-- With debug mode on they only go to the debug log.
local function Try(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        if ns.LogError then ns.LogError(label, err) end
        if not (ns.DebugEnabled and ns.DebugEnabled()) then P("|cffff5555" .. label .. " error:|r " .. tostring(err)) end
    end
    return ok
end
ns.Try = Try

---------------------------------------------------------------------------
-- Secret-safe helpers. In dungeons WoW hands addons "secret" numbers for health, power,
-- names and so on: they can be shown on bars and text, but comparing them or doing math on
-- them is an error. These helpers never do either with a secret.
---------------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
function ns.IsSecret(v) return issecret(v) and true or false end
-- the value if it's a plain one, otherwise nil
function ns.Known(v) if issecret(v) then return nil end return v end
-- true/false only when the value is a plain boolean-ish value
function ns.Truthy(v) if issecret(v) then return nil end return v and true or false end

-- fill a StatusBar with cur/max, secret or not
function ns.SetBar(sb, cur, max)
    if max == nil or cur == nil then return end
    if not issecret(max) and (type(max) ~= "number" or max <= 0) then max = 1 end
    pcall(sb.SetMinMaxValues, sb, 0, max)
    pcall(sb.SetValue, sb, cur)
end

local function Short(v)
    if v >= 1e6 then return ("%.1fm"):format(v / 1e6) elseif v >= 1e4 then return ("%.1fk"):format(v / 1e3) end
    return tostring(math.floor(v + 0.5))
end
ns.ShortNumber = Short

-- percent for unit health / power, as plain number or nil (secret)
local function PlainPct(cur, max)
    if issecret(cur) or issecret(max) or type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return cur / max * 100
end
ns.PlainPct = PlainPct

-- Write "1.2k  68%"-style text. mode = "none" | "value" | "percent" | "both".
-- kind = "health" or "power". Falls back to WoW's own secret-friendly helpers in dungeons.
function ns.UnitBarText(fs, unit, kind, mode, cur, max, powerType)
    if mode == "none" then fs:SetText("") return end
    local pct = PlainPct(cur, max)
    if pct then
        local p = math.floor(pct + 0.5) .. "%"
        if mode == "percent" then fs:SetText(p)
        elseif mode == "value" then fs:SetText(Short(cur))
        else fs:SetText(Short(cur) .. "  " .. p) end
        return
    end
    -- secret values: hand them straight to the font string
    local ok = false
    if mode ~= "value" then
        local fn = (kind == "health") and UnitHealthPercent or UnitPowerPercent
        local curve = CurveConstants and CurveConstants.ScaleTo100
        if fn and curve then
            ok = pcall(function()
                local v
                if kind == "health" then v = fn(unit, true, curve) else v = fn(unit, powerType, true, curve) end
                if mode == "both" and AbbreviateLargeNumbers then
                    fs:SetFormattedText("%s  %.0f%%", AbbreviateLargeNumbers(cur), v)
                else
                    fs:SetFormattedText("%.0f%%", v)
                end
            end)
        end
    end
    if not ok then
        ok = pcall(function()
            if AbbreviateLargeNumbers then fs:SetText(AbbreviateLargeNumbers(cur)) else fs:SetFormattedText("%d", cur) end
        end)
    end
    if not ok then fs:SetText("") end
end

local function SZ() return SIZES[db.compact and "compact" or "normal"] end
ns.SZ = SZ

local function PadSlot(set, page, i)
    if page == STEALTH_PAGE then return (db.stealthStart or 73) + i - 1 end
    if i == 8 then return db.aStart + (set - 1) * NUM_PAGES + (page - 1) end
    local m = db.map[set] and db.map[set][page]
    local start = m or ((set - 1) * 7 * NUM_PAGES + (page - 1) * 7 + 1)
    return start + i - 1
end
ns.PadSlot = PadSlot

-- name -> r, g, b  ("border" = the button border color, "class" = your class color)
function ns.ColorRGB(name)
    if name == "border" then name = db.borderColor end
    if name == "class" then
        local _, class = UnitClass("player")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
        name = "silver"
    end
    local c = COLORS[name] or COLORS.silver
    return c[1], c[2], c[3]
end
local function BorderRGB() return ns.ColorRGB(db.borderColor) end
ns.BorderRGB = BorderRGB

function ns.SpellInfo(id)
    if not id then return end
    local name, icon
    if C_Spell and C_Spell.GetSpellName then
        name = C_Spell.GetSpellName(id)
        icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    elseif GetSpellInfo then
        local n, _, ic = GetSpellInfo(id)
        name, icon = n, ic
    end
    return name, icon
end

---------------------------------------------------------------------------
-- Key helpers
---------------------------------------------------------------------------
local MOD_ORDER = { ALT = 1, CTRL = 2, SHIFT = 3 }
ns.MOD_ORDER = MOD_ORDER

local function Combo(mods, key)
    local list = {}
    for _, m in ipairs(mods) do list[#list + 1] = m end
    table.sort(list, function(a, b) return (MOD_ORDER[a] or 9) < (MOD_ORDER[b] or 9) end)
    if #list == 0 then return key end
    return table.concat(list, "-") .. "-" .. key
end
ns.Combo = Combo

local function HasModifier(key)
    return key:find("^ALT%-") or key:find("^CTRL%-") or key:find("^SHIFT%-")
end
ns.HasModifier = HasModifier


-- "ALT-CTRL-MOUSEWHEELUP" -> "Ctrl + Alt + Wheel Up" (for tooltips)
local PRETTY_KEYS = {
    MOUSEWHEELUP = "Wheel Up", MOUSEWHEELDOWN = "Wheel Down", BUTTON1 = "Left Click", BUTTON2 = "Right Click",
    BUTTON3 = "Middle Click", BUTTON4 = "Mouse 4", BUTTON5 = "Mouse 5",
    PADDUP = "D-pad Up", PADDDOWN = "D-pad Down", PADDLEFT = "D-pad Left", PADDRIGHT = "D-pad Right",
    PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
    PADLTRIGGER = "LT", PADRTRIGGER = "RT", SPACE = "Space", ESCAPE = "Esc",
}
local PRETTY_MODS = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift" }
function ns.PrettyKey(key)
    if not key or key == "" then return nil end
    local mods, base = {}, key
    while true do
        local m, rest = base:match("^(%u+)%-(.+)$")
        if m and PRETTY_MODS[m] then mods[#mods + 1] = m base = rest else break end
    end
    table.sort(mods, function(a, b) return (MOD_ORDER[a] or 9) > (MOD_ORDER[b] or 9) end)   -- Shift, Ctrl, Alt
    local pretty = PRETTY_KEYS[base] or (base:match("^NUMPAD(.+)") and ("Num " .. base:match("^NUMPAD(.+)"))) or base
    local out = {}
    for _, m in ipairs(mods) do out[#out + 1] = PRETTY_MODS[m] end
    out[#out + 1] = pretty
    return table.concat(out, " + ")
end

local SHORT = {
    { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" }, { "BUTTON", "M" }, { "NUMPAD", "N" },
    { "ALT%-", "a" }, { "CTRL%-", "c" }, { "SHIFT%-", "s" },
    { "PADDUP", "dU" }, { "PADDDOWN", "dD" }, { "PADDLEFT", "dL" }, { "PADDRIGHT", "dR" },
    { "PADLSHOULDER", "LB" }, { "PADRSHOULDER", "RB" },
    { "PADLTRIGGER", "LT" }, { "PADRTRIGGER", "RT" },
    { "PAD1", "A" }, { "PAD2", "B" }, { "PAD3", "X" }, { "PAD4", "Y" },
}
function ns.ShortKey(key)
    if not key or key == "" then return "" end
    for _, s in ipairs(SHORT) do key = key:gsub(s[1], s[2]) end
    return key
end

---------------------------------------------------------------------------
-- Shared visuals
---------------------------------------------------------------------------
local function MaskedTex(frame, layer, shape, sub)
    local tex = frame:CreateTexture(nil, layer, nil, sub or 0)
    local m = frame:CreateMaskTexture()
    m:SetTexture(SHAPES[shape] or shape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
    tex.mask = m
    return tex
end
ns.MaskedTex = MaskedTex

local function Inset(tex, frame, n)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", n, -n)
    tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -n, n)
end
ns.Inset = Inset

local function SetMaskShape(tex, shape)
    tex.mask:SetTexture(SHAPES[shape] or shape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
end
ns.SetMaskShape = SetMaskShape

local function MakeBadge(parent, glyph)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(18, 18)
    local bg = MaskedTex(f, "ARTWORK", "circle")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    if ARROW_ROT[glyph] then
        local a = f:CreateTexture(nil, "OVERLAY")
        a:SetTexture(ARROW)
        a:SetPoint("TOPLEFT", 2, -2)
        a:SetPoint("BOTTOMRIGHT", -2, 2)
        a:SetRotation(ARROW_ROT[glyph])
        a:SetVertexColor(0.9, 0.9, 0.95)
    else
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("CENTER", 0.5, 0)
        t:SetText(glyph)
        local c = FACE_COLORS[glyph] or { 0.9, 0.9, 0.95 }
        t:SetTextColor(c[1], c[2], c[3])
    end
    return f
end
ns.MakeBadge = MakeBadge

---------------------------------------------------------------------------
-- Generic action button
---------------------------------------------------------------------------
local allButtons, padButtons, mouseButtons = {}, {}, {}
ns.allButtons, ns.padButtons, ns.mouseButtons = allButtons, padButtons, mouseButtons

local function ActionCooldown(slot)
    local ok, a, b, c, d = pcall(GetActionCooldown, slot)
    if not ok then return end
    if type(a) == "table" then return a.startTime, a.duration, a.isEnabled, a.modRate end
    return a, b, c, d
end

local function UpdateCooldown(b)
    local slot = b.slot
    if not slot or not HasAction(slot) then b.cd:Clear() return end
    local start, duration, enable, modRate = ActionCooldown(slot)
    if ns.IsSecret(duration) or ns.IsSecret(start) then
        -- dungeon-hidden numbers: hand them to the cooldown swipe as they are (it can show them, we can't compare them)
        if not pcall(b.cd.SetCooldown, b.cd, start, duration, modRate) then b.cd:Clear() end
        return
    end
    if ns.IsSecret(enable) then enable = true end
    if start and duration and duration > 0 and (enable == true or enable == 1) then
        b.cd:SetCooldown(start, duration, modRate)
    else
        b.cd:Clear()
    end
end

local function UpdateUsable(b)
    local slot = b.slot
    if not slot or not HasAction(slot) then return end
    local usable, noMana = IsUsableAction(slot)
    if b.outOfRange then b.icon:SetVertexColor(0.85, 0.25, 0.25)
    elseif usable then b.icon:SetVertexColor(1, 1, 1)
    elseif noMana then b.icon:SetVertexColor(0.4, 0.45, 1)
    else b.icon:SetVertexColor(0.4, 0.4, 0.4) end
end

local function UpdateCount(b)
    local slot = b.slot
    if slot and HasAction(slot) and (IsConsumableAction(slot) or IsStackableAction(slot)) then
        local c = GetActionCount(slot) or 0
        if ns.IsSecret(c) then pcall(b.count.SetText, b.count, c) return end
        b.count:SetText(c > 999 and "*" or c)
    else
        b.count:SetText("")
    end
end

local function UpdateState(b)
    if not db then return end
    local slot = b.slot
    local active = slot and HasAction(slot) and (IsCurrentAction(slot) or IsAutoRepeatAction(slot))
    if active then
        if db.borderColor == "gold" then b.ring:SetColorTexture(1, 1, 1, 1)
        else b.ring:SetColorTexture(1, 0.82, 0, 1) end
    else
        local r, g, bl = BorderRGB()
        b.ring:SetColorTexture(r, g, bl, db.borderAlpha)
    end
end

local function UpdateButton(b)
    local slot = b:GetAttribute("action")
    b.slot = slot
    local tex = slot and GetActionTexture(slot)
    if tex then
        b.icon:SetTexture(tex)
        b.icon:Show()
        b:SetAlpha(1)
        if b.emptyText then b.emptyText:Hide() end
    else
        b.icon:Hide()
        b:SetAlpha(0.65)
        if b.emptyText then b.emptyText:SetShown(db and db.overrideGamepad and db.jumpOnEmptyA) end
    end
    b.outOfRange = false
    UpdateCooldown(b)
    UpdateUsable(b)
    UpdateCount(b)
    UpdateState(b)
end
ns.UpdateButton = UpdateButton

local function UpdateAll() for _, b in ipairs(allButtons) do UpdateButton(b) end end
ns.UpdateAll = UpdateAll

-- Shape, border thickness and icon inset for one button (out of combat).
local function StyleButton(b, shape, w, h)
    b:SetSize(w, h)
    if b.shape ~= shape then
        b.shape = shape
        for _, t in ipairs(b.masked) do SetMaskShape(t, shape) end
        if b.cd.SetSwipeTexture then b.cd:SetSwipeTexture(SHAPES[shape] or SHAPES.circle) end
    end
    local border = db.borderSize
    local iconInset = border + db.iconInset
    b.ring:SetShown(border > 0)
    Inset(b.ring, b, 0)
    Inset(b.inner, b, border)
    Inset(b.icon, b, iconInset)
    Inset(b.hl, b, iconInset)
    Inset(b.flash, b, iconInset)
    b.cd:ClearAllPoints()
    b.cd:SetPoint("TOPLEFT", iconInset, -iconInset)
    b.cd:SetPoint("BOTTOMRIGHT", -iconInset, iconInset)

    local iw, ih = w - iconInset * 2, h - iconInset * 2
    local xs, ys = 0.86, 0.86
    if ih > iw then xs = 0.86 * iw / ih elseif iw > ih then ys = 0.86 * ih / iw end
    b.icon:SetTexCoord(0.5 - xs / 2, 0.5 + xs / 2, 0.5 - ys / 2, 0.5 + ys / 2)
end
ns.StyleButton = StyleButton

-- press flash + "which button fired" for the ticker
local flashing = {}
ns.lastPress = { label = nil, t = 0 }

local function OnPostClick(self)
    if not db then return end
    local label = self.GetPressLabel and self:GetPressLabel() or (self.info and self.info.name)
    ns.lastPress.label, ns.lastPress.t = label, GetTime()
    if ns.Sfx then ns.Sfx("click", "clicks") end
    if db.flashOnPress and self.slot and HasAction(self.slot) then
        self.flashT = 0.3
        flashing[self] = true
    end
end

-- Keybinds "click" our buttons with this made-up mouse button instead of LeftButton, so the rule
-- below (Alt + left click does nothing) only stops real mouse clicks, never your Alt keybinds.
local KEYBIND_BUTTON = "Keybind"
ns.KEYBIND_BUTTON = KEYBIND_BUTTON

local function CreateActionButton(name, parent, slot, info, kind, index)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    b:SetSize(50, 50)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:RegisterForDrag("LeftButton")
    b:SetAttribute("type", "action")
    -- Alt + left mouse is how you drag things off the bars, so it must not fire the button too
    -- (that used to burn cooldowns and items). "noop" isn't a real action type, so nothing happens.
    b:SetAttribute("alt-type1", "noop")
    b:SetAttribute("alt-ctrl-type1", "noop")
    b:SetAttribute("alt-shift-type1", "noop")
    b:SetAttribute("action", slot)
    b:SetAttribute("checkselfcast", true)
    b:SetAttribute("checkfocuscast", true)
    b.kind, b.index, b.info = kind, index, info

    b.ring  = MaskedTex(b, "BACKGROUND", "circle")
    b.inner = MaskedTex(b, "BORDER", "circle")
    b.inner:SetColorTexture(0.04, 0.04, 0.05, 0.9)
    b.icon  = MaskedTex(b, "ARTWORK", "circle")
    b.hl    = MaskedTex(b, "HIGHLIGHT", "circle")
    b.hl:SetColorTexture(1, 1, 1, 0.18)
    b.hl:SetBlendMode("ADD")
    b.flash = MaskedTex(b, "OVERLAY", "circle")
    b.flash:SetColorTexture(1, 1, 1, 1)
    b.flash:SetBlendMode("ADD")
    b.flash:SetAlpha(0)
    b.masked = { b.ring, b.inner, b.icon, b.hl, b.flash }
    b.shape = "circle"
    for _, t in ipairs(b.masked) do Inset(t, b, 0) end

    local cd = CreateFrame("Cooldown", name .. "Cooldown", b, "CooldownFrameTemplate")
    cd:SetAllPoints()
    cd:SetDrawEdge(false)
    if cd.SetSwipeTexture then cd:SetSwipeTexture(SHAPES.circle) end
    b.cd = cd

    local overlay = CreateFrame("Frame", nil, b)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(cd:GetFrameLevel() + 2)
    b.overlay = overlay

    b.hotkey = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.hotkey:SetPoint("BOTTOM", 0, 5)
    b.count = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("TOPRIGHT", -7, -6)

    b:HookScript("OnAttributeChanged", function(self, attr)
        if attr == "action" then UpdateButton(self) end
    end)
    b:HookScript("PostClick", OnPostClick)
    b:SetScript("OnEnter", function(self)
        local bind = ns.ButtonBindText and ns.ButtonBindText(self)
        local has = self.slot and HasAction(self.slot)
        if not has and not bind then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if has then GameTooltip:SetAction(self.slot) else GameTooltip:AddLine("Empty", 0.7, 0.7, 0.7) end
        if bind then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Key", "|cffffd200" .. bind .. "|r", 0.6, 0.8, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not self.slot then return end
        if not db.locked or IsAltKeyDown() then PickupAction(self.slot) end
    end)
    b:SetScript("OnReceiveDrag", function(self)
        if InCombatLockdown() or not self.slot then return end
        PlaceAction(self.slot)
    end)

    allButtons[#allButtons + 1] = b
    return b
end
ns.CreateActionButton = CreateActionButton

---------------------------------------------------------------------------
-- Underlay art (behind clusters / columns)
---------------------------------------------------------------------------
local function CreateUnderlay(bar, shape)
    local u = {}
    u.solid = MaskedTex(bar, "BACKGROUND", shape, -6)
    u.soft = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    u.soft:SetTexture(SOFT)
    return u
end
ns.CreateUnderlay = CreateUnderlay

local function PlaceUnderlay(u, bar, x, y, w, h, hidden)
    local style = db.underlay
    local a = db.underlayAlpha
    u.solid:ClearAllPoints()
    u.solid:SetPoint("CENTER", bar, "CENTER", x, y)
    u.solid:SetSize(w, h)
    u.soft:ClearAllPoints()
    u.soft:SetPoint("CENTER", bar, "CENTER", x, y)
    u.soft:SetSize(w * 1.6, h * 1.6)
    u.solid:SetShown(not hidden and style == "discs")
    u.soft:SetShown(not hidden and (style == "shadow" or style == "glow"))
    u.solid:SetColorTexture(0.02, 0.02, 0.03, a)
    if style == "glow" then
        local r, g, b = BorderRGB()
        u.soft:SetVertexColor(r, g, b, a)
        u.soft:SetBlendMode("ADD")
    else
        u.soft:SetVertexColor(0, 0, 0, a)
        u.soft:SetBlendMode("BLEND")
    end
end
ns.PlaceUnderlay = PlaceUnderlay

local function CreatePanel(bar)
    local p = MaskedTex(bar, "BACKGROUND", "rounded", -8)
    p:SetAllPoints()
    return p
end
ns.CreatePanel = CreatePanel

local function StylePanel(p)
    p:SetShown(db.underlay == "panel")
    p:SetColorTexture(0.02, 0.02, 0.03, db.underlayAlpha)
end
ns.StylePanel = StylePanel

---------------------------------------------------------------------------
-- Movers & fading
---------------------------------------------------------------------------
local movers = {}
-- setter(pointTable) saves the new position
local function CreateMover(bar, label, setter)
    local m = CreateFrame("Frame", nil, bar)
    m:SetAllPoints()
    m:SetFrameLevel(bar:GetFrameLevel() + 30)
    m.bg = m:CreateTexture(nil, "BACKGROUND")
    m.bg:SetAllPoints()
    m.bg:SetColorTexture(0.2, 0.8, 0.4, 0.18)
    m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    m.text:SetPoint("BOTTOM", m, "TOP", 0, 2)
    m.text:SetText(label)
    m:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" and not InCombatLockdown() then bar:StartMoving() end
    end)
    m:SetScript("OnMouseUp", function()
        bar:StopMovingOrSizing()
        local p, _, rp, x, y = bar:GetPoint()
        setter({ p, rp, x, y })
    end)
    movers[#movers + 1] = m
    m:Hide()
    return m
end
ns.CreateMover = CreateMover

local function UpdateMovers()
    for _, m in ipairs(movers) do
        m:SetShown(not db.locked)
        m:EnableMouse(not db.locked)
    end
end

-- bars that can fade out of combat: { frame = f, enabled = function() return bool end }
ns.fadeBars = {}
local function UpdateFade()
    local inCombat = InCombatLockdown() or UnitAffectingCombat("player")
    for _, fb in ipairs(ns.fadeBars) do
        local f = fb.frame
        local a = 1
        if fb.enabled() and not inCombat and db.locked and not f:IsMouseOver() then a = db.fadeAlpha end
        if f:GetAlpha() ~= a then f:SetAlpha(a) end
    end
end

---------------------------------------------------------------------------
-- Controller bar (secure header pages layers/sets, works in combat)
---------------------------------------------------------------------------
local padBar = CreateFrame("Frame", "UglyUIHeader", UIParent, "SecureHandlerStateTemplate")
padBar:SetMovable(true)
padBar:SetClampedToScreen(true)
padBar:SetAttribute("state-page", 1)
padBar:SetAttribute("state-set", 1)
padBar:SetAttribute("refresh", [[
    local page = tonumber(self:GetAttribute("state-page")) or 1
    local set  = tonumber(self:GetAttribute("state-set")) or 1
    for i = 1, #buttons do
        buttons[i]:SetAttribute("action", self:GetAttribute("map-" .. set .. "-" .. page .. "-" .. i))
    end
]])
padBar:SetAttribute("_onstate-page", [[ self:RunAttribute("refresh") ]])
padBar:SetAttribute("_onstate-set",  [[ self:RunAttribute("refresh") ]])
ns.padBar = padBar
padBar.panel = CreatePanel(padBar)
padBar.underlays = { CreateUnderlay(padBar, "circle"), CreateUnderlay(padBar, "circle") }

local function PadPressLabel(self)
    local page = tonumber(padBar:GetAttribute("state-page")) or 1
    return ns.PAGE_NAMES[page] .. self.info.name
end

for i, info in ipairs(PAD_LAYOUT) do
    local b = CreateActionButton("UglyUIButton" .. i, padBar, i, info, "pad", i)
    b.badge = MakeBadge(b.overlay, info.glyph)
    b.GetPressLabel = PadPressLabel
    if info.glyph == "A" then
        b.emptyText = b.overlay:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        b.emptyText:SetPoint("CENTER")
        b.emptyText:SetText("Jump")
    end
    padBar:SetFrameRef("btn" .. i, b)
    padButtons[i] = b
end
padBar:Execute(([[
    buttons = newtable()
    for i = 1, %d do buttons[i] = self:GetFrameRef("btn" .. i) end
]]):format(NUM_PAD))

-- Centre indicator
local indicator = CreateFrame("Frame", nil, padBar)
indicator:SetSize(120, 60)
indicator:SetPoint("CENTER")
local triggerPips = {}
for idx, label in ipairs({ "LT", "RT" }) do
    local f = CreateFrame("Frame", nil, indicator)
    f:SetSize(36, 18)
    f:SetPoint("CENTER", (idx == 1) and -22 or 22, 8)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.text:SetPoint("CENTER")
    f.text:SetText(label)
    triggerPips[idx] = f
end
local setText = indicator:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
setText:SetPoint("CENTER", 0, -12)

local function UpdateIndicator()
    local page = tonumber(padBar:GetAttribute("state-page")) or 1
    local set  = tonumber(padBar:GetAttribute("state-set")) or 1
    local on = { page == 2 or page == 4, page == 3 or page == 4 }
    if page == STEALTH_PAGE then setText:SetText("|cffb28cffSTEALTH|r") end
    for idx, f in ipairs(triggerPips) do
        if on[idx] then
            f.bg:SetColorTexture(1, 0.82, 0, 0.9)
            f.text:SetTextColor(0, 0, 0)
        else
            f.bg:SetColorTexture(0.1, 0.1, 0.12, 0.8)
            f.text:SetTextColor(0.7, 0.7, 0.75)
        end
    end
    if page ~= STEALTH_PAGE then setText:SetText(db.compact and tostring(set) or ("Set " .. set)) end
    if ns.OnPageChanged then ns.OnPageChanged(page, set) end
end

padBar:HookScript("OnAttributeChanged", function(_, attr, value)
    if not db then return end
    if attr == "state-page" or attr == "state-set" then
        if attr == "state-set" then db.set = tonumber(value) or 1 end
        UpdateIndicator()
    end
end)

-- Set switching (secure). Also keeps the touchpad (header2) on the same set.
local setBtn = CreateFrame("Button", "UglyUISetButton", UIParent, "SecureHandlerClickTemplate")
setBtn:RegisterForClicks("AnyDown")
setBtn:SetFrameRef("header", padBar)
setBtn:SetAttribute("_onclick", ([[
    local h = self:GetFrameRef("header")
    local s = tonumber(h:GetAttribute("state-set")) or 1
    if button == "RightButton" then s = s - 1 else s = s + 1 end
    if s > %d then s = 1 elseif s < 1 then s = %d end
    h:SetAttribute("state-set", s)
    local h2 = self:GetFrameRef("header2")
    if h2 then h2:SetAttribute("state-set", s) end
]]):format(NUM_SETS, NUM_SETS))
ns.setBtn = setBtn


-- the key(s) that fire a button right now, in words (nil = none)
function ns.ButtonBindText(b)
    if not db then return end
    local P = ns.PrettyKey
    local kind, i = b.kind, b.index
    local keys = {}
    local function add(k) local t = P(k) if t then keys[#keys + 1] = t end end
    if kind == "pad" then
        local page = tonumber(padBar:GetAttribute("state-page")) or 1
        local layer = ({ [2] = { db.modLT }, [3] = { db.modRT }, [4] = { db.modLT, db.modRT } })[page] or {}
        local function layered(k)
            if not k or k == "" then return end
            if #layer > 0 and not HasModifier(k) then add(Combo(layer, k)) else add(k) end
        end
        layered(db.keys[i])
        if db.overrideGamepad then layered(db.padKeys[i]) end
        if page == STEALTH_PAGE and #keys > 0 then keys[#keys] = keys[#keys] .. " (stealthed)" end
    elseif kind == "mouse" then
        add(db.mouseKeys[i])
    elseif kind == "touch" then
        add(db.touch and db.touch.keys and db.touch.keys[i])
    elseif kind == "std" and b.def and b.def.bind then
        for _, k in ipairs({ GetBindingKey(b.def.bind:format(i)) }) do add(k) end
    elseif kind == "panic" then
        return nil
    end
    if #keys == 0 then return nil end
    return table.concat(keys, "  or  ")
end

---------------------------------------------------------------------------
-- Mouse bar
---------------------------------------------------------------------------
local mouseBar = CreateFrame("Frame", "UglyUIMouseBar", UIParent)
mouseBar:SetMovable(true)
mouseBar:SetClampedToScreen(true)
ns.mouseBar = mouseBar
mouseBar.panel = CreatePanel(mouseBar)
mouseBar.underlays = {}
mouseBar.labels = {}
for col, c in pairs(MOUSE_COLS) do
    mouseBar.underlays[col] = CreateUnderlay(mouseBar, "pill")
    if c.label then
        local t = mouseBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetText(c.label)
        mouseBar.labels[col] = t
    end
end

for j, info in ipairs(MOUSE_LAYOUT) do
    local b = CreateActionButton("UglyUIMouseButton" .. j, mouseBar, 108 + j, info, "mouse", j)
    if info.row == 0 then
        b.badge = MakeBadge(b.overlay, "M")
    else
        b.badge = MakeBadge(b.overlay, info.row == 1 and "UP" or "DOWN")
    end
    mouseButtons[j] = b
end

CreateMover(padBar, "Controller bar", function(p) db.padPoint = p end)
CreateMover(mouseBar, "Mouse bar", function(p) db.mousePoint = p end)
ns.fadeBars[#ns.fadeBars + 1] = { frame = padBar, enabled = function() return db.fadePad end }
ns.fadeBars[#ns.fadeBars + 1] = { frame = mouseBar, enabled = function() return db.fadeMouse end }

---------------------------------------------------------------------------
-- Layout (sizes / positions / looks; out of combat)
---------------------------------------------------------------------------
local WHEEL_SHAPES = {
    oval    = { "circle", "circle" },
    arrow   = { "arrowUp", "arrowDown" },
    pill    = { "pill", "pill" },
    rounded = { "rounded", "rounded" },
    diamond = { "diamond", "diamond" },
    hexagon = { "hexagon", "hexagon" },
}

local function LayoutPad()
    local s = SZ()
    local spread = s.spread + db.padSpacing
    local clusterX = s.clusterX + db.padSpacing * 2
    local clusterSize = spread * 2 + s.btn + 14
    padBar:SetSize(clusterX * 2 + clusterSize + 10, clusterSize + 16)

    for _, b in ipairs(padButtons) do
        local info = b.info
        StyleButton(b, db.padShape, s.btn, s.btn)
        b:ClearAllPoints()
        b:SetPoint("CENTER", padBar, "CENTER", info.cluster * clusterX + info.dx * spread, info.dy * spread)
        b.badge:SetSize(s.badge, s.badge)
        b.badge:ClearAllPoints()
        b.badge:SetPoint("CENTER", b, "CENTER", info.dx * (s.btn * 0.5 + 1), info.dy * (s.btn * 0.5 + 1))
        b.badge:SetShown(db.showGlyphs)
    end
    for idx, u in ipairs(padBar.underlays) do
        PlaceUnderlay(u, padBar, (idx == 1 and -1 or 1) * clusterX, 0, clusterSize, clusterSize)
    end
    StylePanel(padBar.panel)
    indicator:SetScale(db.compact and 0.8 or 1)
end

local function LayoutMouse()
    local s = SZ()
    local g = s.gap + db.mouseSpacing
    local colH = s.ovalH * 2 + s.circle + g * 2
    local colW = math.max(s.ovalW, s.circle)
    local sideX = colW + g * 2 + 4
    local rowY = s.circle / 2 + g + s.ovalH / 2
    local shapes = WHEEL_SHAPES[db.mouseStyle] or WHEEL_SHAPES.oval

    local function ColCenter(col)
        local c = MOUSE_COLS[col]
        return c.x * sideX, c.y * (colH / 2 + g + 1)
    end
    local function ColShown(col) return db.mouseSets[col] and true or false end

    local minX, maxX, minY, maxY = 0, 0, 0, 0
    local any = false
    for col in pairs(MOUSE_COLS) do
        if ColShown(col) then
            local cx, cy = ColCenter(col)
            if not any then minX, maxX, minY, maxY = cx, cx, cy, cy any = true end
            minX, maxX = math.min(minX, cx - colW / 2), math.max(maxX, cx + colW / 2)
            minY, maxY = math.min(minY, cy - colH / 2), math.max(maxY, cy + colH / 2)
        end
    end
    local labelRoom = db.compact and 0 or 14
    if ColShown("ctrlalt") then minY = minY - labelRoom end
    if ColShown("ctrl") or ColShown("alt") then maxY = math.max(maxY, colH / 2 + labelRoom) end
    local ox, oy = -(minX + maxX) / 2, -(minY + maxY) / 2
    mouseBar:SetSize(math.max(40, maxX - minX + 24), math.max(40, maxY - minY + 24))

    for _, b in ipairs(mouseButtons) do
        local info = b.info
        local cx, cy = ColCenter(info.col)
        local w, h, shape
        if info.row == 0 then
            w, h, shape = s.circle, s.circle, db.midShape
        else
            w, h = s.ovalW, s.ovalH
            shape = (info.row == 1) and shapes[1] or shapes[2]
        end
        StyleButton(b, shape, w, h)
        b:ClearAllPoints()
        b:SetPoint("CENTER", mouseBar, "CENTER", cx + ox, cy + info.row * rowY + oy)
        b:SetShown(ColShown(info.col))
        b.badge:SetSize(s.badge, s.badge)
        b.badge:ClearAllPoints()
        if info.row == 0 then
            b.badge:SetPoint("CENTER", b, "TOPLEFT", s.badge * 0.35, -s.badge * 0.35)
        else
            b.badge:SetPoint("CENTER", b, info.row == 1 and "TOP" or "BOTTOM", 0, info.row)
        end
        b.badge:SetShown(db.showGlyphs and (info.row == 0 or db.mouseStyle ~= "arrow"))
    end

    for col, u in pairs(mouseBar.underlays) do
        local cx, cy = ColCenter(col)
        PlaceUnderlay(u, mouseBar, cx + ox, cy + oy, colW + 12, colH + 12, not ColShown(col))
    end
    for col, t in pairs(mouseBar.labels) do
        local cx, cy = ColCenter(col)
        t:ClearAllPoints()
        if col == "ctrlalt" then
            t:SetPoint("TOP", mouseBar, "CENTER", cx + ox, cy - colH / 2 + oy - 2)
        else
            t:SetPoint("BOTTOM", mouseBar, "CENTER", cx + ox, cy + colH / 2 + oy + 2)
        end
        t:SetShown(not db.compact and ColShown(col))
    end
    StylePanel(mouseBar.panel)
end

local function UpdateLabels()
    for i, b in ipairs(padButtons) do
        b.hotkey:SetText(db.showKeys and ns.ShortKey(db.keys[i]) or "")
    end
    for j, b in ipairs(mouseButtons) do
        b.hotkey:SetText(db.showKeys and ns.ShortKey(db.mouseKeys[j]) or "")
    end
    if ns.UpdateTouchLabels then ns.UpdateTouchLabels() end
end

---------------------------------------------------------------------------
-- Gamepad detection / takeover
---------------------------------------------------------------------------
-- "Is Blizzard's controller UI actually in use?" The enable cvar alone isn't enough: WoW Forever
-- leaves it on even with no controller plugged in, which used to hide the controller bar.
local function GamepadOn()
    local ok, v = pcall(GetCVarBool, db.gamepadCVar)
    if not (ok and v) then return false end
    if C_GamePad and C_GamePad.GetAllDeviceIDs then
        local okIds, ids = pcall(C_GamePad.GetAllDeviceIDs)
        if okIds and type(ids) == "table" and #ids == 0 then return false end
    end
    return true
end
ns.GamepadOn = GamepadOn

local hiddenParent = CreateFrame("Frame", nil, UIParent)
hiddenParent:Hide()
ns.hiddenParent = hiddenParent

local hudHidden = {}
local function FindGamepadHUDRoots()
    local roots = {}
    local f = EnumerateFrames()
    while f do
        local ok, isPad = pcall(function()
            if f.IsForbidden and f:IsForbidden() then return false end
            local dbg = f:GetDebugName()
            if type(dbg) ~= "string" or dbg:find("UglyUI") then return false end
            local l = dbg:lower()
            if not (l:find("pad") or l:find("controller") or l:find("console")) then return false end
            local a = f.action or (f.GetAttribute and f:GetAttribute("action"))
            return type(a) == "number"
        end)
        if ok and isPad then
            local node = f
            while true do
                local p = node:GetParent()
                if not p or p == UIParent then break end
                local pn = p:GetName() or ""
                if pn:find("Container") or pn:find("Manager") then break end
                node = p
            end
            roots[node] = true
        end
        f = EnumerateFrames(f)
    end
    return roots
end

local function ApplyGamepadHUD(hide)
    if hide then
        for root in pairs(FindGamepadHUDRoots()) do
            if not hudHidden[root] then
                hudHidden[root] = root:GetParent()
                if pcall(root.SetParent, root, hiddenParent) then
                    P("hid Blizzard controller bar: " .. tostring(root:GetDebugName()))
                end
            end
        end
    else
        for root, parent in pairs(hudHidden) do
            pcall(root.SetParent, root, parent)
            hudHidden[root] = nil
        end
    end
end

local EMULATE = { SHIFT = "GamePadEmulateShift", CTRL = "GamePadEmulateCtrl", ALT = "GamePadEmulateAlt" }
local function SetCVarIfDifferent(cv, v)
    local ok, cur = pcall(GetCVar, cv)
    if ok and cur ~= nil and cur ~= v then pcall(SetCVar, cv, v) end
end

local function ApplyTriggerEmulation(on)
    local saved = db.savedCVars
    if on then
        for _, cv in pairs(EMULATE) do
            if saved[cv] == nil then
                local ok, v = pcall(GetCVar, cv)
                if ok and v ~= nil then saved[cv] = v end
            end
        end
        for mod, cv in pairs(EMULATE) do
            local want = (mod == db.modLT and "PADLTRIGGER") or (mod == db.modRT and "PADRTRIGGER") or saved[cv]
            if want then SetCVarIfDifferent(cv, want) end
        end
    else
        for cv, v in pairs(saved) do SetCVarIfDifferent(cv, v) end
        wipe(saved)
    end
end

---------------------------------------------------------------------------
-- Hiding Blizzard UI pieces
---------------------------------------------------------------------------
local HIDE_GROUPS = {
    hideMainBar = { frames = {
        "MainMenuBar", "MainActionBar", "StanceBar", "StanceBarFrame", "PossessBarFrame", "PossessActionBar",
    } },
    hideBottomBars = { frames = { "MultiBarBottomLeft", "MultiBarBottomRight" } },
    hideSideBars = { frames = { "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" } },
    hideMicroMenu = { frames = { "MicroMenuContainer", "MicroMenu" }, microButtons = true },
    hideBags = { frames = {
        "BagsBar", "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
        "CharacterBag3Slot", "CharacterReagentBag0Slot", "BagBarExpandToggle", "KeyRingButton",
    } },
    hideXPBar = { frames = {
        "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer", "StatusTrackingBarManager",
        "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar",
    } },
    hideArt = {
        frames = { "ActionBarUpButton", "ActionBarDownButton" },
        regions = {
            "MainMenuBar.EndCaps", "MainMenuBar.BorderArt", "MainMenuBar.Background", "MainMenuBar.ActionBarPageNumber",
            "MainActionBar.EndCaps", "MainActionBar.BorderArt", "MainActionBar.Background", "MainActionBar.ActionBarPageNumber",
            "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap", "MainMenuBarPageNumber",
            "MainMenuBarArtFrame.LeftEndCap", "MainMenuBarArtFrame.RightEndCap", "MainMenuBarArtFrame.PageNumber",
            "MainMenuBarArtFrameBackground", "MainMenuBarTexture0", "MainMenuBarTexture1",
            "MainMenuBarTexture2", "MainMenuBarTexture3",
        },
    },
}

local function Resolve(path)
    local obj = _G
    for part in path:gmatch("[^%.]+") do
        if type(obj) ~= "table" then return nil end
        obj = obj[part]
    end
    if type(obj) == "table" and obj.GetObjectType then return obj end
end
ns.Resolve = Resolve

local reparented, faded = {}, {}

local function HideFrame(f, hide)
    if not f or not f.SetParent then return end
    if hide and (not reparented[f] or f:GetParent() ~= hiddenParent) then   -- the game may have put it back since
        local parent = f:GetParent()
        if pcall(f.SetParent, f, hiddenParent) then reparented[f] = parent or UIParent end
    elseif not hide and reparented[f] then
        pcall(f.SetParent, f, reparented[f])
        reparented[f] = nil
    end
end
ns.HideFrame = HideFrame

-- The game's quest tracker. Its layout code puts the tracker back on screen now and then (zoning, new quests,
-- the map), so once it's hidden we watch it and take it away again.
-- db.hideTracker = hidden whatever else is on; quests.hideBlizz = hidden while our own tracker is there.
do
    local TRACKERS = { "ObjectiveTrackerFrame", "WatchFrame", "QuestWatchFrame" }
    local want, hooked, clear, soon, late = false, {}, {}, false, false
    local Sweep
    local function Back(f)
        if not want or f:GetParent() == hiddenParent then return end
        clear[f] = true
        pcall(f.SetAlpha, f, 0)   -- right away, also in combat; the real hiding follows
        if soon then return end
        soon = true
        C_Timer.After(0.1, function() soon = false Sweep() end)
    end
    function Sweep()
        if InCombatLockdown() then late = true return end
        late = false
        for _, n in ipairs(TRACKERS) do
            local f = _G[n]
            if type(f) == "table" and f.SetParent then
                if want and not hooked[f] then
                    hooked[f] = true
                    pcall(hooksecurefunc, f, "SetParent", Back)
                    pcall(f.HookScript, f, "OnShow", Back)
                end
                HideFrame(f, want)
                if not want and clear[f] then clear[f] = nil pcall(f.SetAlpha, f, 1) end
            end
        end
    end
    function ns.TrackerHidden()
        if not db then return false end
        if db.hideTracker then return true end
        local Q = db.quests
        return Q and Q.enabled and Q.hideBlizz and ns.ModuleLoaded and ns.ModuleLoaded("quests") and true or false
    end
    function ns.HideTracker()
        want = ns.TrackerHidden()
        Sweep()
    end
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_REGEN_ENABLED")
    w:RegisterEvent("PLAYER_ENTERING_WORLD")
    w:SetScript("OnEvent", function(_, e)
        if e == "PLAYER_REGEN_ENABLED" then
            if late then Sweep() end
        else
            C_Timer.After(1, function() if db then ns.HideTracker() end end)
        end
    end)
end

local function FadeRegion(r, hide)
    if not r or not r.SetAlpha then return end
    if hide and not faded[r] then
        faded[r] = r:GetAlpha() or 1
        r:SetAlpha(0)
    elseif not hide and faded[r] then
        r:SetAlpha(faded[r])
        faded[r] = nil
    end
end
ns.FadeRegion = FadeRegion

local function ApplyBlizzard()
    for key, group in pairs(HIDE_GROUPS) do
        local hide = db[key] and true or false
        if key == "hideXPBar" and db.xp and db.xp.enabled and db.xp.hideBlizzard then hide = true end
        local S = db.std
        if S and S.enabled and S.hideBlizzard then
            if key == "hideMainBar" and S.bars.main then hide = true end
            if key == "hideBottomBars" and (S.bars.bottomLeft or S.bars.bottomRight) then hide = true end
            if key == "hideSideBars" and (S.bars.right or S.bars.right2) then hide = true end
            if key == "hideArt" and S.bars.main then hide = true end
        end
        for _, n in ipairs(group.frames or {}) do HideFrame(Resolve(n), hide) end
        for _, n in ipairs(group.regions or {}) do FadeRegion(Resolve(n), hide) end
        if group.microButtons and type(MICRO_BUTTONS) == "table" then
            for _, n in ipairs(MICRO_BUTTONS) do HideFrame(_G[n], hide) end
        end
    end
    ns.HideTracker()
end

---------------------------------------------------------------------------
-- Bindings
---------------------------------------------------------------------------
local bindOwner = CreateFrame("Frame", "UglyUIBindOwner", UIParent)
local state = { padShown = false, mouseShown = false, touchShown = false }
ns.state = state

local function LayerMods()
    local out = {}
    if db.padLayers.lt then out[#out + 1] = { db.modLT } end
    if db.padLayers.rt then out[#out + 1] = { db.modRT } end
    if db.padLayers.both then out[#out + 1] = { db.modLT, db.modRT } end
    return out
end

local function BindLayered(key, buttonName)
    SetOverrideBindingClick(bindOwner, true, key, buttonName, KEYBIND_BUTTON)
    if HasModifier(key) then return end
    for _, mods in ipairs(LayerMods()) do
        SetOverrideBindingClick(bindOwner, true, Combo(mods, key), buttonName, KEYBIND_BUTTON)
    end
end

local function ApplyBindings()
    if InCombatLockdown() then return end
    ClearOverrideBindings(bindOwner)

    if state.padShown then
        for i = 1, NUM_PAD do
            local bn = "UglyUIButton" .. i
            local key = db.keys[i]
            if key and key ~= "" then BindLayered(key, bn) end

            local pk = db.padKeys[i]
            if db.overrideGamepad and pk and pk ~= "" then
                BindLayered(pk, bn)
                if i == 8 and db.jumpOnEmptyA and not HasAction(PadSlot(db.set or 1, 1, 8)) then
                    SetOverrideBinding(bindOwner, true, pk, "JUMP")
                end
            end
        end
        if db.setNextKey ~= "" then
            SetOverrideBindingClick(bindOwner, true, db.setNextKey, "UglyUISetButton", "LeftButton")
        end
        if db.setPrevKey ~= "" then
            SetOverrideBindingClick(bindOwner, true, db.setPrevKey, "UglyUISetButton", "RightButton")
        end
    end

    if state.touchShown and db.touch and ns.TOUCH_MAX then
        local per = db.touch.perSide or 6
        for g = 1, ns.TOUCH_MAX do
            local key = db.touch.keys[g]
            local i = (g - 1) % (ns.TOUCH_MAX / 2) + 1
            if key and key ~= "" and i <= per then
                SetOverrideBindingClick(bindOwner, true, key, "UglyUITouchButton" .. g, KEYBIND_BUTTON)
            end
        end
    end

    if state.mouseShown then
        for j = 1, NUM_MOUSE do
            local key = db.mouseKeys[j]
            if db.mouseSets[MOUSE_LAYOUT[j].col] and key and key ~= "" then
                SetOverrideBindingClick(bindOwner, true, key, "UglyUIMouseButton" .. j, KEYBIND_BUTTON)
            end
        end
    end
end
ns.ApplyBindings = ApplyBindings

local function StealthLayerOn()
    return db.stealthPage and PLAYER_CLASS == "ROGUE"
end
ns.StealthLayerOn = StealthLayerOn

local function Driver()
    local lt, rt = db.modLT:lower(), db.modRT:lower()
    local parts = {}
    if StealthLayerOn() then parts[#parts + 1] = ("[stealth,nomod] %d"):format(STEALTH_PAGE) end
    if db.padLayers.both then parts[#parts + 1] = ("[mod:%s,mod:%s] 4"):format(lt, rt) end
    if db.padLayers.rt then parts[#parts + 1] = ("[mod:%s] 3"):format(rt) end
    if db.padLayers.lt then parts[#parts + 1] = ("[mod:%s] 2"):format(lt) end
    parts[#parts + 1] = "1"
    return table.concat(parts, "; ")
end
ns.Driver = Driver

-- Why is the controller bar hidden? (shown in the settings window)
function ns.PadStatus()
    if not db.showPad then return "|cffff5555hidden|r - 'Show controller bar' is off" end
    if db.autoHide and not db.overrideGamepad and GamepadOn() then
        return "|cffff5555hidden|r - 'Hide this bar when controller UI is on' is checked and a controller is active"
    end
    if not padBar:IsVisible() then return "|cffffaa00should show but isn't visible|r - try Reset positions" end
    return "|cff55ff55visible|r"
end

---------------------------------------------------------------------------
-- Apply everything (out of combat; queued otherwise)
---------------------------------------------------------------------------
local pending = false

local function Apply()
    Try("controller layout", LayoutPad)
    Try("mouse layout", LayoutMouse)

    Try("positions", function()
        local pp, mp = db.padPoint, db.mousePoint
        padBar:SetScale(db.padScale)
        padBar:ClearAllPoints()
        padBar:SetPoint(pp[1], UIParent, pp[2], pp[3], pp[4])
        mouseBar:SetScale(db.mouseScale)
        mouseBar:ClearAllPoints()
        mouseBar:SetPoint(mp[1], UIParent, mp[2], mp[3], mp[4])
    end)

    Try("paging", function()
        for s = 1, NUM_SETS do
            for pg = 1, NUM_PAGES do
                for i = 1, NUM_PAD do
                    padBar:SetAttribute("map-" .. s .. "-" .. pg .. "-" .. i, PadSlot(s, pg, i))
                end
            end
            for i = 1, NUM_PAD do
                padBar:SetAttribute("map-" .. s .. "-" .. STEALTH_PAGE .. "-" .. i, PadSlot(s, STEALTH_PAGE, i))
            end
        end
        for j, b in ipairs(mouseButtons) do b:SetAttribute("action", db.mouseStart + j - 1) end
        padBar:SetAttribute("state-set", db.set or 1)
        UnregisterStateDriver(padBar, "page")
        RegisterStateDriver(padBar, "page", Driver())
        padBar:Execute([[ self:RunAttribute("refresh") ]])
    end)

    state.padShown = db.showPad and not (db.autoHide and not db.overrideGamepad and GamepadOn())
    state.mouseShown = db.showMouse
    state.touchShown = db.touch and db.touch.show or false
    padBar:SetShown(state.padShown)
    mouseBar:SetShown(state.mouseShown)

    for _, m in ipairs(ns.modules) do
        if m.apply then Try(m.key or "module", m.apply) end
    end

    Try("bindings", ApplyBindings)
    Try("blizzard ui", ApplyBlizzard)
    Try("controller cvars", ApplyTriggerEmulation, db.overrideGamepad)
    Try("controller takeover", ApplyGamepadHUD, db.overrideGamepad)

    UpdateMovers()
    Try("labels", UpdateLabels)
    UpdateIndicator()
    UpdateAll()
    UpdateFade()
    if ns.QuietErrors then Try("quiet errors", ns.QuietErrors) end
    if ns.RefreshConfig then Try("settings window", ns.RefreshConfig) end
end

local function SafeApply()
    if InCombatLockdown() then
        if not pending then P("will apply changes after combat.") end
        pending = true
        return
    end
    pending = false
    Apply()
end
ns.SafeApply = SafeApply

local scheduled = false
local function ScheduleApply()
    if scheduled then return end
    scheduled = true
    C_Timer.After(0.5, function() scheduled = false; SafeApply() end)
end

function ns.ResetPositions()
    db.padPoint = CopyTable(DEFAULTS.padPoint)
    db.mousePoint = CopyTable(DEFAULTS.mousePoint)
    db.padScale, db.mouseScale = DEFAULTS.padScale, DEFAULTS.mouseScale
    db.padSpacing, db.mouseSpacing = 0, 0
    db.panelScale = {}
    db.panelPos = {}
    if ns.ApplyPanelGrips then ns.ApplyPanelGrips() end
    for _, m in ipairs(ns.modules) do
        if m.resetPositions then Try(m.key, m.resetPositions) end
    end
    SafeApply()
end

-- fill in any missing settings (used after loading a profile)
function ns.FillDefaults()
    CopyDefaults(DEFAULTS, db)
    for _, m in ipairs(ns.modules) do
        if m.defaults then
            if type(db[m.key]) ~= "table" then db[m.key] = {} end
            CopyDefaults(m.defaults, db[m.key])
        end
    end
end

function ns.ResetAll()
    local mm, hs, sd, mods = db.minimap, db.highscores, db.setupDone, db.modules
    local hol = type(db.holiday) == "table" and db.holiday or {}   -- a holiday's theme still only switches on once
    wipe(db)
    db.highscores, db.setupDone, db.modules = hs, sd, mods
    db.holiday = { themeYear = hol.themeYear, themed = hol.themed }
    CopyDefaults(DEFAULTS, db)
    for _, m in ipairs(ns.modules) do
        if m.defaults then
            if type(db[m.key]) ~= "table" then db[m.key] = {} end   -- two modules can share a key
            CopyDefaults(m.defaults, db[m.key])
        end
    end
    db.minimap = mm
    ns.LinkShared()
    SafeApply()
end

---------------------------------------------------------------------------
-- Character-only settings. Some things are about all your characters (auction prices, every character's
-- gold, quest givers you've met, high scores...): those always live in the shared settings, even when
-- this character has its own.
---------------------------------------------------------------------------
local SHARED = {
    { "highscores" },
    { "treasurer", "prices" }, { "treasurer", "empty" }, { "treasurer", "tries" }, { "treasurer", "pending" },
    { "treasurer", "mailSeen" }, { "treasurer", "bad" }, { "treasurer", "allow" }, { "treasurer", "bankAlt" },
    { "treasurer", "noMail" }, { "treasurer", "flips" }, { "treasurer", "okPost" },
    { "bags", "alts" },
    { "quests", "givers_db" }, { "quests", "enders_db" },
    { "craft", "vendor" }, { "craft", "learned" },
    { "talents", "build" }, { "talents", "mine" }, { "talents", "plans" },
}
function ns.LinkShared()
    if not ns.charMode then return end
    local g = ns.globalDB
    for _, path in ipairs(SHARED) do
        local gt, ct = g, db
        for i = 1, #path - 1 do
            local k = path[i]
            if type(gt[k]) ~= "table" then gt[k] = {} end
            if type(ct[k]) ~= "table" then ct[k] = {} end
            gt, ct = gt[k], ct[k]
        end
        local last = path[#path]
        if type(gt[last]) ~= "table" then gt[last] = type(ct[last]) == "table" and ct[last] or {} end
        ct[last] = gt[last]
    end
end
-- the shared bits aren't written into the character's file too (they'd just be a stale copy)
local logout = CreateFrame("Frame")
logout:RegisterEvent("PLAYER_LOGOUT")
logout:SetScript("OnEvent", function()
    if not (ns.charMode and db) then return end
    for _, path in ipairs(SHARED) do
        local ct = db
        for i = 1, #path - 1 do ct = type(ct) == "table" and ct[path[i]] or nil end
        if type(ct) == "table" then ct[path[#path]] = nil end
    end
end)

-- switch this character between the shared settings and its own (takes a /reload)
function ns.SetCharSettings(on)
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    if on then
        if type(UglyUICharDB.settings) ~= "table" then
            -- start from what you have now
            local function copy(v) if type(v) ~= "table" then return v end local o = {} for a, b in pairs(v) do o[a] = copy(b) end return o end
            UglyUICharDB.settings = copy(ns.globalDB or db)
        end
        UglyUICharDB.useChar = true
    else
        UglyUICharDB.useChar = false
    end
end
function ns.CharSettingsOn() return type(UglyUICharDB) == "table" and UglyUICharDB.useChar and true or false end
function ns.CharSettingsLive() return ns.charMode and true or false end
function ns.ForgetCharSettings()
    if type(UglyUICharDB) == "table" then UglyUICharDB.settings = nil UglyUICharDB.useChar = false end
end

---------------------------------------------------------------------------
-- Detect: report which action slots / frames the Gamepad UI uses
---------------------------------------------------------------------------
local function DescribeSlot(slot)
    if not HasAction(slot) then return "empty" end
    local kind, id = GetActionInfo(slot)
    local name
    if kind == "spell" then
        name = ns.SpellInfo(id)
    elseif kind == "item" then
        name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    elseif kind == "macro" then
        name = GetMacroInfo and GetMacroInfo(id)
    end
    return (kind or "?") .. ":" .. tostring(name or id)
end

function ns.Detect()
    local result = { when = date("%Y-%m-%d %H:%M"), gamepadOn = GamepadOn(), buttons = {}, slots = {}, cvars = {} }
    local f = EnumerateFrames()
    while f do
        local ok, line = pcall(function()
            if f.IsForbidden and f:IsForbidden() then return end
            local dbg = f:GetDebugName()
            if type(dbg) ~= "string" or dbg:find("UglyUI") then return end
            local l = dbg:lower()
            if not (l:find("pad") or l:find("controller") or l:find("console")) then return end
            local action = f.action or (f.GetAttribute and f:GetAttribute("action"))
            if type(action) ~= "number" then return end
            return ("%s -> slot %d [%s] %s"):format(dbg, action, f:IsVisible() and "visible" or "hidden", DescribeSlot(action))
        end)
        if ok and line then table.insert(result.buttons, line) end
        f = EnumerateFrames(f)
    end
    for slot = 1, 120 do
        if HasAction(slot) then table.insert(result.slots, ("%d = %s"):format(slot, DescribeSlot(slot))) end
    end
    local ok, cmds = pcall(ConsoleGetAllCommands)
    if ok and type(cmds) == "table" then
        for _, c in ipairs(cmds) do
            local n = c.command
            if type(n) == "string" and (n:lower():find("pad") or n:lower():find("controller")) then
                local okv, v = pcall(GetCVar, n)
                table.insert(result.cvars, n .. " = " .. tostring(okv and v or "?"))
            end
        end
    end
    db.detect = result
    P(("detect: %d gamepad buttons, %d filled slots, %d gamepad cvars. Gamepad UI on: %s")
        :format(#result.buttons, #result.slots, #result.cvars, tostring(result.gamepadOn)))
    for i = 1, math.min(#result.buttons, 12) do P("  " .. result.buttons[i]) end
    if #result.buttons == 0 then P("No gamepad buttons found - turn the Gamepad UI ON and run detect again.") end
    P("Type /reload to write the full report to WTF\\...\\SavedVariables\\UglyUI.lua")
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local BIND_NAMES = { up = 1, right = 2, down = 3, left = 4, y = 5, b = 6, x = 7, a = 8 }

local function Help()
    P("type /ugly (or /uglyui) with no arguments to open the settings window.")
    print("  /ugly setup | modules | welcome | unlock | lock | reset | detect | status | minimap | tickertest | fanfare | gameover")
    print("  /ugly debug [on|off]  - quietly log errors instead of showing them   /ugly log [save|clear]  - show / save to disk / clear the log")
    print("  /uw <name> opens a whisper window   /uway <x> <y> pins a spot on your map")
    print("  /ugly bind <up|right|down|left|y|b|x|a> <KEY>   /ugly bind setnext <KEY>")
    print("  /ugly mods <LT> <RT>    /ugly map <set> <layer> <firstSlot>")
end

local function OnOff(v, cur)
    if v == "on" then return true elseif v == "off" then return false end
    return not cur
end

SLASH_UGLYUI1 = "/ugly"
SLASH_UGLYUI2 = "/uglyui"
SLASH_UGLYUI3 = "/psb"            -- old name still works
SlashCmdList.UGLYUI = function(msg)
    local args = {}
    for w in (msg or ""):gmatch("%S+") do args[#args + 1] = w end
    local cmd = (args[1] or ""):lower()

    if cmd == "" or cmd == "config" or cmd == "options" then
        if ns.ToggleConfig then ns.ToggleConfig() end
        return
    elseif cmd == "help" or cmd == "faq" then
        if ns.OpenConfigTab then ns.OpenConfigTab("Help / FAQ") else Help() end
        return
    elseif cmd == "commands" then
        Help() return
    elseif cmd == "modules" then
        if ns.OpenConfigTab then ns.OpenConfigTab("Modules") end
        return
    elseif cmd == "setup" or cmd == "welcome" then
        if ns.ShowWelcome then ns.ShowWelcome(cmd == "setup") end
        return
    elseif cmd == "buffs" then
        P(ns.BuffsStatus and ns.BuffsStatus() or "the Buffs module isn't loaded.")
        return
    elseif cmd == "talents" or cmd == "talent" then
        if (args[2] or ""):lower() == "probe" and ns.TalentsProbe then ns.TalentsProbe() return end
        if ns.ToggleTalents then ns.ToggleTalents() else P("turn on the Talents module (Modules tab) first.") end
        return
    elseif cmd == "levelup" then
        if ns.ShowLastLevelUp then ns.ShowLastLevelUp() end
        return
    elseif cmd == "gameover" then
        if ns.GameOverTest then ns.GameOverTest() end
        return
    elseif cmd == "fanfare" then
        if ns.FanfareTest then ns.FanfareTest() end
        return
    elseif cmd == "craft" or cmd == "crafting" then
        if ns.ShowCraftHelper then ns.ShowCraftHelper() else P("turn on the Crafting helper module (Modules tab) first.") end
        return
    elseif cmd == "debug" then
        local v = (args[2] or ""):lower()
        if v == "on" then ns.SetDebug(true) elseif v == "off" then ns.SetDebug(false) else ns.SetDebug(not ns.DebugEnabled()) end
        return
    elseif cmd == "log" or cmd == "errors" then
        local sub = (args[2] or ""):lower()
        if sub == "clear" then ns.ClearDebugLog()
        elseif sub == "save" then ns.SaveDebugLog()
        else ns.ShowDebugLog() end
        return
    elseif cmd == "unlock" then
        db.locked = false
    elseif cmd == "lock" then
        db.locked = true
    elseif cmd == "tickertest" then
        if ns.TickerTest then ns.TickerTest() end
        return
    elseif cmd == "bind" and args[2] and args[3] then
        local which, key = args[2]:lower(), args[3]:upper()
        if key == "NONE" then key = "" end
        if which == "setnext" then db.setNextKey = key
        elseif which == "setprev" then db.setPrevKey = key
        else
            local idx = BIND_NAMES[which] or tonumber(which)
            if not idx or idx < 1 or idx > NUM_PAD then P("unknown button: " .. which) return end
            db.keys[idx] = key
        end
    elseif cmd == "mods" and args[2] and args[3] then
        local lt, rt = args[2]:upper(), args[3]:upper()
        if not MOD_ORDER[lt] or not MOD_ORDER[rt] or lt == rt then
            P("mods must be two different of ALT, CTRL, SHIFT") return
        end
        db.modLT, db.modRT = lt, rt
    elseif cmd == "map" and tonumber(args[2]) and tonumber(args[3]) and tonumber(args[4]) then
        local s, pg, start = tonumber(args[2]), tonumber(args[3]), tonumber(args[4])
        if s < 1 or s > NUM_SETS or pg < 1 or pg > NUM_PAGES or start < 1 or start + 6 > 120 then
            P("out of range") return
        end
        db.map[s] = db.map[s] or {}
        db.map[s][pg] = start
    elseif cmd == "minimap" then
        db.minimap.hide = OnOff(args[2], db.minimap.hide)
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        return
    elseif cmd == "cvar" and args[2] then
        db.gamepadCVar = args[2]
    elseif cmd == "detect" then
        ns.Detect() return
    elseif cmd == "status" then
        P("controller bar: " .. ns.PadStatus())
        P(("mouse bar %s, touchpad %s, override %s"):format(tostring(mouseBar:IsVisible()),
            tostring(state.touchShown), tostring(db.overrideGamepad)))
        local okc, cv = pcall(GetCVar, db.gamepadCVar)
        P(("gamepad cvar %s = %s | GamepadOn() = %s"):format(db.gamepadCVar, tostring(okc and cv), tostring(GamepadOn())))
        return
    elseif cmd == "reset" then
        ns.ResetAll() return
    else
        Help() return
    end
    SafeApply()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local function Reg(e) pcall(ev.RegisterEvent, ev, e) end
for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD",
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_USABLE", "ACTIONBAR_UPDATE_STATE",
    "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED",
    "BAG_UPDATE_DELAYED", "UPDATE_SHAPESHIFT_FORM", "CVAR_UPDATE",
    "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED",
}) do Reg(e) end
ns.RegUnit(ev, "UNIT_POWER_FREQUENT", "player")   -- only the player's power matters for usable buttons

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            -- one-time import from the old PadStyleBars name
            if not UglyUIDB and PadStyleBarsDB then UglyUIDB = PadStyleBarsDB end
            if not UglyUIProfiles and PadStyleBarsProfiles then UglyUIProfiles = PadStyleBarsProfiles end
            PadStyleBarsDB, PadStyleBarsProfiles = nil, nil
            UglyUIDB = UglyUIDB or {}
            ns.globalDB = UglyUIDB
            -- this character can have its own settings instead of the shared ones (Profiles tab)
            if type(UglyUICharDB) == "table" and UglyUICharDB.useChar and type(UglyUICharDB.settings) == "table" then
                db = UglyUICharDB.settings
                ns.charMode = true
                ns.LinkShared()
            else
                db = UglyUIDB
            end
            if ns.MergeRealms then ns.MergeRealms() end   -- saved under the old realm name
            local v = db.version or 0
            if v < 3 then
                if db.point then db.padPoint = db.point; db.point = nil end
                if db.scale then db.padScale = db.scale; db.scale = nil end
                db.autoHide = false
            end
            if v < 4 then
                if db.hideBlizzard then db.hideMainBar = true; db.hideBottomBars = true end
                db.hideBlizzard = nil
                db.mousePoint, db.mouseScale, db.padPoint = nil, nil, nil
            end
            if v < 5 then
                db.mouseSets = db.mouseSets or {}
                if db.showCtrlAlt == false then db.mouseSets.ctrlalt = false end
                db.showCtrlAlt = nil
            end
            if v < 6 then db.autoHide = false end   -- the old check hid the bar by mistake
            if v < 7 then
                -- new default layout: mouse bar lower, helpers arranged around it (only if you never moved them)
                local function same(a, b) return type(a) == "table" and a[1] == b[1] and a[3] == b[3] and a[4] == b[4] end
                if same(db.mousePoint, { "BOTTOM", "BOTTOM", 0, 305 }) then db.mousePoint = nil end
                local H = db.helpers
                if type(H) == "table" then
                    for k, old in pairs({ totems = { "BOTTOM", "BOTTOM", -170, 250 }, imbue = { "BOTTOM", "BOTTOM", 170, 250 },
                                          procs = { "CENTER", "CENTER", 0, -120 }, hud = { "CENTER", "CENTER", 0, -170 } }) do
                        if type(H[k]) == "table" and same(H[k].point, old) then H[k].point = nil end
                    end
                end
            end
            if v < 8 then
                -- 1.4: the imbue "warning" ping is off unless you turn it back on
                if type(db.fun) == "table" and type(db.fun.sounds) == "table" then db.fun.sounds.warnings = false end
                if type(db.helpers) == "table" and type(db.helpers.imbue) == "table" then db.helpers.imbue.sound = false end
            end
            if v < 9 then
                -- 1.4: button click sounds off too (Extravagant used to turn them on)
                if type(db.fun) == "table" and type(db.fun.sounds) == "table" then db.fun.sounds.clicks = false end
            end
            if v < 10 then
                -- 1.5.1: Boring Beige lost its black panel behind the bars
                if db.theme == "beige" and db.underlay == "panel" then db.underlay = "none" end
            end
            db.version = 10
            CopyDefaults(DEFAULTS, db)
            for _, m in ipairs(ns.modules) do
                if m.defaults then
                    if type(db[m.key]) ~= "table" then db[m.key] = {} end
                    CopyDefaults(m.defaults, db[m.key])
                end
            end
        end
        return
    end
    if not db then return end

    if event == "PLAYER_LOGIN" then
        -- Blizzard's Edit Mode shows UglyUI's movers too
        if EditModeManagerFrame and EditModeManagerFrame.HookScript then
            EditModeManagerFrame:HookScript("OnShow", function()
                if db.locked then db.locked = false db.editModeUnlocked = true SafeApply() end
            end)
            EditModeManagerFrame:HookScript("OnHide", function()
                if db.editModeUnlocked then db.locked = true db.editModeUnlocked = nil end
                ScheduleApply()   -- Edit Mode can bring hidden Blizzard bars back
            end)
        end
        if ns.LoadModules then Try("modules", ns.LoadModules) end
        if ns.AddBlizzardMenus then Try("blizzard menus", ns.AddBlizzardMenus) end
        for _, m in ipairs(ns.modules) do
            if m.init then Try(m.key or "module", m.init) end
        end
        ns.loggedIn = true
        SafeApply()
        if ns.CreateMinimapButton then Try("minimap button", ns.CreateMinimapButton) end
        P("loaded. Type /ugly to open settings.")
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then SafeApply() end
        UpdateFade()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.ExitBindMode then ns.ExitBindMode() end
        UpdateFade()
    elseif event == "CVAR_UPDATE" then
        local n = type(arg1) == "string" and arg1:lower() or ""
        if not n:find("emulate") and (n == db.gamepadCVar:lower() or n:find("gamepad")) then ScheduleApply() end
    elseif event:find("^GAME_PAD") then
        ScheduleApply()
    elseif event == "PLAYER_ENTERING_WORLD" then
        UpdateAll()
        ScheduleApply()   -- re-hide Blizzard pieces that reappear after loading screens
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        UpdateAll()
        if db.overrideGamepad and not InCombatLockdown() then ApplyBindings() end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        UpdateAll()
    elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
        for _, b in ipairs(allButtons) do UpdateCooldown(b) end
    elseif event == "ACTIONBAR_UPDATE_STATE" then
        for _, b in ipairs(allButtons) do UpdateState(b) end
    elseif event == "BAG_UPDATE_DELAYED" then
        for _, b in ipairs(allButtons) do UpdateCount(b) end
    elseif event == "UNIT_POWER_FREQUENT" then
        if arg1 == "player" then for _, b in ipairs(allButtons) do UpdateUsable(b) end end
    else
        for _, b in ipairs(allButtons) do UpdateUsable(b) end
    end
end)

-- Range check, press flashes, fading
local ticker = CreateFrame("Frame")
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, dt)
    for b in pairs(flashing) do
        b.flashT = b.flashT - dt
        if b.flashT <= 0 then
            b.flash:SetAlpha(0)
            flashing[b] = nil
        else
            b.flash:SetAlpha(b.flashT / 0.3 * 0.6)
        end
    end

    elapsed = elapsed + dt
    if elapsed < 0.2 or not db then return end
    elapsed = 0
    UpdateFade()
    local hasTarget = UnitExists("target")
    for _, b in ipairs(allButtons) do
        if b:IsVisible() then
            local slot = b.slot
            local oor = false
            if hasTarget and slot and HasAction(slot) and ActionHasRange(slot) then
                oor = (IsActionInRange(slot) == false)
            end
            if oor ~= b.outOfRange then
                b.outOfRange = oor
                b.hotkey:SetTextColor(oor and 1 or 0.75, oor and 0.2 or 0.75, oor and 0.2 or 0.75)
                UpdateUsable(b)
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Quiet errors: drop the spammy "not ready yet" red text and voice line, keep every other error.
-- We take UI_ERROR_MESSAGE from Blizzard's error frame and hand it back everything we don't filter.
---------------------------------------------------------------------------
do
    local NOT_READY = { "ERR_SPELL_COOLDOWN", "ERR_ABILITY_COOLDOWN", "ERR_ITEM_COOLDOWN", "SPELL_FAILED_NOT_READY",
                        "ERR_OUT_OF_RAGE_COOLDOWN" }
    local RESOURCE = { "ERR_OUT_OF_ENERGY", "ERR_OUT_OF_RAGE", "ERR_OUT_OF_MANA", "ERR_OUT_OF_FOCUS", "ERR_OUT_OF_RUNIC_POWER",
                       "SPELL_FAILED_NO_COMBO_POINTS", "ERR_NO_ATTACK_TARGET" }
    local function Texts(list)
        local t = {}
        for _, k in ipairs(list) do local v = _G[k] if type(v) == "string" then t[v] = true end end
        return t
    end
    local notReady, resource
    local taken
    local q = CreateFrame("Frame")
    local function Blocked(msg)
        if type(msg) ~= "string" or (ns.IsSecret and ns.IsSecret(msg)) then return false end
        local db = ns.GetDB and ns.GetDB()
        if not db then return false end
        notReady = notReady or Texts(NOT_READY)
        resource = resource or Texts(RESOURCE)
        if db.quietNotReady and (notReady[msg] or msg:find("not ready yet", 1, true)) then return true end
        if db.quietResource and resource[msg] then return true end
        return false
    end
    q:SetScript("OnEvent", function(_, event, ...)
        local msg = select(2, ...)
        if type(select(1, ...)) == "string" then msg = select(1, ...) end   -- older clients: (message, r, g, b)
        local ok, blocked = pcall(Blocked, msg)
        if ok and blocked then return end
        local h = UIErrorsFrame and UIErrorsFrame:GetScript("OnEvent")
        if h then h(UIErrorsFrame, event, ...) end
    end)
    function ns.QuietErrors()
        local db = ns.GetDB and ns.GetDB()
        local want = db and (db.quietNotReady or db.quietResource)
        if not UIErrorsFrame then return end
        if want and not taken then
            taken = true
            UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
            q:RegisterEvent("UI_ERROR_MESSAGE")
        elseif not want and taken then
            taken = false
            q:UnregisterEvent("UI_ERROR_MESSAGE")
            UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
        end
    end
end
