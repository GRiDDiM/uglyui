-- UglyUI - welcome screen + first-time quick setup
-- Steps: welcome -> how you play -> theme -> style level -> class helpers -> macros -> done

local ADDON, ns = ...
local db

local M = { key = "welcome" }
ns.RegisterModule(M)

local W, H = 660, 600
local f = CreateFrame("Frame", "UglyUIWelcome", UIParent)
f:SetSize(W, H)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetFrameLevel(50)
f:EnableMouse(true)
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:SetClampedToScreen(true)
f:Hide()
tinsert(UISpecialFrames, "UglyUIWelcome")

local glow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
glow:SetTexture(ns.SOFT)
glow:SetBlendMode("ADD")
glow:SetPoint("TOPLEFT", -70, 70)
glow:SetPoint("BOTTOMRIGHT", 70, -70)
local edge = f:CreateTexture(nil, "BACKGROUND", nil, -6)
edge:SetAllPoints()
local body = f:CreateTexture(nil, "BACKGROUND", nil, -5)
body:SetPoint("TOPLEFT", 2, -2)
body:SetPoint("BOTTOMRIGHT", -2, 2)
body:SetColorTexture(0.025, 0.02, 0.045, 0.97)

local art = f:CreateTexture(nil, "ARTWORK")
art:SetTexture(ns.MEDIA .. "LogoScene.tga")
art:SetPoint("TOPLEFT", 2, -2)
art:SetPoint("TOPRIGHT", -2, -2)
art:SetHeight((W - 4) / 2)
local artFade = f:CreateTexture(nil, "ARTWORK", nil, 1)
artFade:SetPoint("BOTTOMLEFT", art, "BOTTOMLEFT")
artFade:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT")
artFade:SetHeight(40)
artFade:SetColorTexture(0.025, 0.02, 0.045, 1)
if artFade.SetGradient and CreateColor then
    pcall(artFade.SetGradient, artFade, "VERTICAL", CreateColor(0.025, 0.02, 0.045, 1), CreateColor(0.025, 0.02, 0.045, 0))
end

local close = CreateFrame("Button", nil, f)
close:SetSize(24, 24)
close:SetPoint("TOPRIGHT", -8, -8)
close:SetFrameLevel(f:GetFrameLevel() + 10)
close.bg = close:CreateTexture(nil, "BACKGROUND")
close.bg:SetAllPoints()
close.bg:SetColorTexture(0, 0, 0, 0.6)
close.t = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
close.t:SetPoint("CENTER")
close.t:SetText("X")
close:SetScript("OnClick", function() f:Hide() end)

-- content area below the art
local content = CreateFrame("Frame", nil, f)
content:SetPoint("TOPLEFT", 24, -(W / 2) - 2)
content:SetPoint("BOTTOMRIGHT", -24, 56)
local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 0, 0)
local stepText = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
stepText:SetPoint("TOPRIGHT", 0, -2)

local pages = {}
local current = 1
local choice = { layout = "mouse", withMouse = false, hideBlizz = true, sidebars = "none", theme = "lightning", style = "balanced",
                 helpers = { totems = true, imbue = true, procs = true, hud = true }, macrosNow = false,
                 modules = {} }

-- small widgets -------------------------------------------------------------
local themed = {}
local function Accent(t, kind) themed[#themed + 1] = { t, kind } return t end
local function Repaint()
    local r, g, b = ns.BorderRGB()
    edge:SetColorTexture(r, g, b, 0.9)
    glow:SetVertexColor(r, g, b, 0.3)
    for _, x in ipairs(themed) do
        local o, k = x[1], x[2]
        if k == "edge" then o:SetColorTexture(r, g, b, 0.9)
        elseif k == "sel" then o:SetColorTexture(r, g, b, 0.25)
        elseif k == "text" then o:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4)) end
    end
end

local function Btn(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local e = Accent(b:CreateTexture(nil, "BACKGROUND", nil, -2), "edge")
    e:SetAllPoints()
    local bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.06, 0.05, 0.1, 0.95)
    b.sel = Accent(b:CreateTexture(nil, "BORDER"), "sel")
    b.sel:SetPoint("TOPLEFT", 1, -1)
    b.sel:SetPoint("BOTTOMRIGHT", -1, 1)
    b.sel:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.label:SetPoint("CENTER")
    b.label:SetText(label or "")
    b:SetScript("OnClick", onClick)
    return b
end

-- a selectable card: icon + name + description
local function Card(parent, w, h, icon, name, desc, onClick)
    local b = Btn(parent, w, h, "", onClick)
    if icon then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(h - 16, h - 16)
        b.icon:SetPoint("LEFT", 8, 0)
        b.icon:SetTexture(icon)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b.name = Accent(b:CreateFontString(nil, "OVERLAY", "GameFontNormal"), "text")
    b.name:SetPoint("TOPLEFT", icon and (h - 2) or 10, -8)
    b.name:SetText(name)
    b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.desc:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.desc:SetPoint("RIGHT", -8, 0)
    b.desc:SetJustifyH("LEFT")
    b.desc:SetText(desc or "")
    return b
end

local function Check(parent, label, desc, get, set)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(18, 18)
    local e = Accent(cb:CreateTexture(nil, "BACKGROUND", nil, -2), "edge")
    e:SetAllPoints()
    local bg = cb:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.06, 0.05, 0.1, 1)
    local chk = cb:CreateTexture(nil, "ARTWORK")
    chk:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    chk:SetPoint("TOPLEFT", -4, 4)
    chk:SetPoint("BOTTOMRIGHT", 4, -4)
    cb:SetCheckedTexture(chk)
    cb.t = cb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cb.t:SetPoint("TOPLEFT", cb, "TOPRIGHT", 8, 1)
    cb.t:SetText(label)
    cb.t:SetWidth(540)
    cb.t:SetJustifyH("LEFT")
    cb.d = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.d:SetPoint("TOPLEFT", cb.t, "BOTTOMLEFT", 0, -2)
    cb.d:SetWidth(540)
    cb.d:SetJustifyH("LEFT")
    cb.d:SetText(desc)
    cb:SetHitRectInsets(0, -400, -2, -14)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.Sync = function(self) self:SetChecked(get()) end
    return cb
end

local function Text(parent, y, text, template)
    local t = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    t:SetPoint("TOPLEFT", 0, y)
    t:SetPoint("RIGHT", 0, 0)
    t:SetJustifyH("LEFT")
    t:SetSpacing(3)
    t:SetText(text)
    return t
end

local function Page(titleText, build)
    local p = CreateFrame("Frame", nil, content)
    p:SetPoint("TOPLEFT", 0, -28)
    p:SetPoint("BOTTOMRIGHT")
    p.title = titleText
    p.sync = {}
    build(p)
    p:Hide()
    pages[#pages + 1] = p
    return p
end

-- pages ----------------------------------------------------------------------
Page("Welcome to UglyUI!", function(p)
    Text(p, 0, "Thanks for installing! UglyUI rebuilds your action bars around the way |cffffd200you|r actually play:")
    Text(p, -32,
        "|cffffd200Mouse UI|r  - wheel up / middle click / wheel down, plus Ctrl, Alt and Ctrl+Alt layers\n"
        .. "|cffffd200Pad UI|r  - controller-style D-pad and face buttons with LT/RT layers (works with or without a controller)\n"
        .. "|cffffd200Touch UI|r  - on-screen movement and camera sticks with tap buttons, for touchscreens\n"
        .. "|cffffd200Standard|r  - Blizzard's usual bar layout, drawn in your style", "GameFontHighlightSmall")
    Text(p, -110, "Plus themes, a combat ticker, an energy XP bar, class helpers, a macro sequence editor, "
        .. "and arcade fanfare (combos, high scores, victory screens). The quick setup takes about a minute.",
        "GameFontDisableSmall")
end)

Page("How do you want to play?", function(p)
    local opts = {
        { "mouse", "Mouse UI", "Spells on your mouse wheel and middle button, with modifier layers.", "Interface\\Icons\\Spell_Nature_Lightning" },
        { "pad", "Pad UI", "Controller-style diamonds. Keyboard keys + Shift/Ctrl layers, or a real controller.", "Interface\\Icons\\INV_Gizmo_01" },
        { "touch", "Touch UI", "Movement and camera sticks plus tap buttons - great on a touchscreen laptop.", "Interface\\Icons\\Ability_Hunter_Pathfinding" },
        { "standard", "Standard / Basic", "Blizzard's normal bar layout with UglyUI's look. Uses your keybinds.", "Interface\\Icons\\INV_Misc_Bag_08" },
    }
    local cards = {}
    for i, o in ipairs(opts) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local c = Card(p, 300, 58, o[4], o[2], o[3], function() choice.layout = o[1] for _, x in ipairs(cards) do x.sel:SetShown(x.key == o[1]) end p.sync[1]() end)
        c.key = o[1]
        c:SetPoint("TOPLEFT", col * 312, -row * 66)
        cards[i] = c
    end
    local cb = Check(p, "Add the mouse-wheel bar too", "Use the Mouse UI alongside the Pad or Standard bars.",
        function() return choice.withMouse end, function(v) choice.withMouse = v end)
    cb:SetPoint("TOPLEFT", 0, -140)
    cb.t:SetWidth(270)
    cb.d:SetWidth(270)
    local hb = Check(p, "Hide Blizzard's bars", "Hides the default action bars, micro menu and bag bar. Keybinds like B (bags) and P (spellbook) still work.",
        function() return choice.hideBlizz end, function(v) choice.hideBlizz = v end)
    hb:SetPoint("TOPLEFT", 312, -140)
    hb.t:SetWidth(270)
    hb.d:SetWidth(270)
    p.sync[1] = function()
        for _, x in ipairs(cards) do x.sel:SetShown(x.key == choice.layout) end
        cb:SetShown(choice.layout == "pad" or choice.layout == "standard")
        cb:Sync()
        hb:Sync()
    end
end)

Page("Want some sidebars?", function(p)
    Text(p, 0, "Sidebars are extra action bars that sit next to whichever layout you picked - handy for food, mounts, "
        .. "professions and anything else that doesn't fit. Bind keys to them under Action Bar 6/7/8 in the game's Key Bindings.",
        "GameFontHighlightSmall")
    local opts = {
        { "none", "No sidebars", "Add them any time on the Sidebars tab (/ugly).", "Interface\\Icons\\INV_Misc_PocketWatch_01" },
        { "right1", "One on the right", "A column of 12 buttons at the right edge of the screen.", "Interface\\Icons\\INV_Misc_Book_11" },
        { "right2", "Two on the right", "Two columns of 12 at the right edge, like Blizzard's right bars.", "Interface\\Icons\\INV_Misc_Book_09" },
        { "bottom", "One along the bottom", "A row of 12 buttons above your main bars.", "Interface\\Icons\\INV_Misc_Book_08" },
    }
    local cards = {}
    for i, o in ipairs(opts) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local c = Card(p, 300, 52, o[4], o[2], o[3], function() choice.sidebars = o[1] p.sync[1]() end)
        c.key = o[1]
        c:SetPoint("TOPLEFT", col * 312, -44 - row * 60)
        cards[i] = c
    end
    Text(p, -172, "Change how many buttons, vertical or horizontal, size and position on the Sidebars tab afterwards.",
        "GameFontDisableSmall")
    p.sync[1] = function() for _, x in ipairs(cards) do x.sel:SetShown(x.key == choice.sidebars) end end
end)

Page("Pick a theme", function(p)
    local cards = {}
    for i, th in ipairs(ns.THEMES) do
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        local c = Card(p, 149, 36, th.icon, th.name, nil, function()
            choice.theme = th.key
            ns.ApplyTheme(th.key)
            for _, x in ipairs(cards) do x.sel:SetShown(x.key == th.key) end
            Repaint()
        end)
        c.key = th.key
        c:SetPoint("TOPLEFT", col * 154, -row * 40)
        c.name:ClearAllPoints()
        c.name:SetPoint("LEFT", 36, 0)
        c.name:SetPoint("RIGHT", -4, 0)
        c.name:SetJustifyH("LEFT")
        c.name:SetWordWrap(false)
        local r, g, b = ns.ColorRGB(th.color)
        c.name:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(th.name, 1, 0.82, 0)
            GameTooltip:AddLine(th.desc, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cards[i] = c
    end
    Text(p, -math.ceil(#ns.THEMES / 4) * 40 - 4, "Clicking a theme applies it right away so you can see it behind this window. You can change it any time.",
        "GameFontDisableSmall")
    p.sync[1] = function() for _, x in ipairs(cards) do x.sel:SetShown(x.key == choice.theme) end end
end)

Page("How much flair?", function(p)
    local cards = {}
    local icons = { minimal = "Interface\\Icons\\INV_Misc_Note_01", balanced = "Interface\\Icons\\Spell_Nature_LightningShield",
                    extravagant = "Interface\\Icons\\Spell_Fire_SelfDestruct" }
    for i, s in ipairs(ns.STYLE_LEVELS) do
        local c = Card(p, 612, 46, icons[s.key], s.name, s.desc, function()
            choice.style = s.key
            choice.modules = ns.StyleModules(s.key)
            for _, x in ipairs(cards) do x.sel:SetShown(x.key == s.key) end
        end)
        c.key = s.key
        c:SetPoint("TOPLEFT", 0, -(i - 1) * 52)
        cards[i] = c
    end
    Text(p, -164, "Next you can fine-tune which features load. Every effect can still be switched on or off in the settings.",
        "GameFontDisableSmall")
    p.sync[1] = function() for _, x in ipairs(cards) do x.sel:SetShown(x.key == choice.style) end end
end)

Page("Pick your features", function(p)
    Text(p, 0, "UglyUI is a light core (bars, themes, profiles) plus optional features. Features you leave off don't load "
        .. "at all, so they cost nothing. Your flair level picked a starting set - change anything:", "GameFontHighlightSmall")
    local boxes = {}
    for i, m in ipairs(ns.MODULE_LIST) do
        local cb = Check(p, m.name, "", function() return choice.modules[m.key] end, function(v) choice.modules[m.key] = v end)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        cb:SetPoint("TOPLEFT", col * 212, -44 - row * 26)
        cb:SetHitRectInsets(0, -170, -2, -2)
        cb.d:Hide()
        cb.t:SetWidth(178)
        cb.t:SetWordWrap(false)
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(m.name)
            GameTooltip:AddLine(m.desc, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        boxes[i] = cb
    end
    Text(p, -44 - math.ceil(#ns.MODULE_LIST / 3) * 26 - 4,
        "Hover a feature for details. Change these any time on the Modules tab (/ugly modules).", "GameFontDisableSmall")
    p.sync[1] = function() for _, cb in ipairs(boxes) do cb:Sync() end end
end)

Page("Your class helpers", function(p)
    if ns.HELPER_CLASS ~= "SHAMAN" and ns.HELPER_CLASS ~= "ROGUE" then
        Text(p, 0, "Helpers are little class tools - timers, trackers and reminders that watch your buffs, cooldowns and totems for you.\n\n"
            .. "Shaman and Rogue helpers are in; helpers for your class are on the way. Nothing to set up here yet!")
        return
    end
    local items
    if ns.HELPER_CLASS == "ROGUE" then
        Text(p, 0, "Rogue helpers - small built-in trackers and reminders. Tick the ones you want:", "GameFontHighlightSmall")
        items = {
            { "imbue", "Poison tracker", "Main/off hand poison time and charges. Pulses when one is missing. Click it to apply the poison from your bags." },
            { "procs", "Buffs, procs & Slice and Dice reminder", "Slice and Dice, Adrenaline Rush, Blade Flurry and more, plus a big reminder when Slice and Dice falls off in a fight." },
            { "hud", "Combat HUD", "Energy bar, combo points and cooldowns for Kick, Evasion, Vanish and other key abilities." },
        }
    else
        Text(p, 0, "Shaman helpers - small built-in trackers and reminders. Tick the ones you want:", "GameFontHighlightSmall")
        items = {
            { "totems", "Totem timers", "Your four totems with time left. Right-click one to dismiss it." },
            { "imbue", "Weapon imbue tracker", "Shows Flametongue/Windfury time left, pulses and warns when it drops. Click it to reapply." },
            { "procs", "Buffs, procs & shield reminder", "Flurry, Clearcasting and more, plus a big 'SHIELD DOWN' when Lightning Shield falls off." },
            { "hud", "Combat HUD", "Mana bar plus cooldowns for your shocks, Stormstrike and other key spells." },
        }
    end
    local boxes = {}
    for i, it in ipairs(items) do
        local cb = Check(p, it[2], it[3], function() return choice.helpers[it[1]] end, function(v) choice.helpers[it[1]] = v end)
        cb:SetPoint("TOPLEFT", 0, -22 - (i - 1) * 40)
        boxes[i] = cb
    end
    p.sync[1] = function() for _, cb in ipairs(boxes) do cb:Sync() end end
end)

Page("Macro sequences", function(p)
    Text(p, 0, "UglyUI has a built-in |cffffd200macro sequence editor|r: drag spells from your spellbook into a little "
        .. "action bar, tick options like #showtooltip, /startattack and reset rules, and it writes the /castsequence "
        .. "macro for you - with warnings when a cooldown would stall it or the macro gets too long. Then click any button "
        .. "on your bars to put the macro there.")
    local now = Card(p, 300, 52, "Interface\\Icons\\INV_Misc_Book_11", "Set one up now", "Opens the editor when you finish.",
        function() choice.macrosNow = true p.sync[1]() end)
    now:SetPoint("TOPLEFT", 0, -92)
    local later = Card(p, 300, 52, "Interface\\Icons\\INV_Misc_PocketWatch_01", "Maybe later", "It's always on the Macros tab (/ugly).",
        function() choice.macrosNow = false p.sync[1]() end)
    later:SetPoint("TOPLEFT", 312, -92)
    p.sync[1] = function() now.sel:SetShown(choice.macrosNow) later.sel:SetShown(not choice.macrosNow) end
end)

Page("You're all set!", function(p)
    Text(p, 0,
        "|cffffd200/ugly|r opens the settings any time (or click the minimap button).\n"
        .. "|cffffd200Right-click the minimap button|r to unlock - then drag any bar or frame where you want it.\n"
        .. "|cffffd200Keybind mode|r (General tab): hover a button and press a key, scroll or click.\n"
        .. "|cffffd200Profiles tab|r saves your whole setup - and can give each character its own.\n"
        .. "|cffffd200Modules tab|r turns features on and off - off means they don't load at all.\n"
        .. "|cffffd200Fanfare tab|r tunes combos, high scores, victory screens and the announcer.", "GameFontHighlightSmall")
    Text(p, -110, "Have fun out there. Stay ugly.", "GameFontNormal")
end)

-- navigation -----------------------------------------------------------------
local back = Btn(f, 110, 28, "Back", function() end)
back:SetPoint("BOTTOMLEFT", 24, 16)
local nextB = Btn(f, 150, 28, "Next", function() end)
nextB:SetPoint("BOTTOMRIGHT", -24, 16)
local skip = Btn(f, 110, 28, "Skip setup", function() end)
skip:SetPoint("BOTTOM", 0, 16)

local function Finish()
    db = ns.GetDB()
    local layout = choice.layout
    if layout == "mouse" then ns.ApplyLayoutMode("mouse")
    elseif layout == "pad" then ns.ApplyLayoutMode(choice.withMouse and "both" or "controller")
    elseif layout == "touch" then ns.ApplyLayoutMode("touch")
    else ns.ApplyLayoutMode(choice.withMouse and "stdmouse" or "standard") end
    ns.ApplyTheme(choice.theme)
    ns.ApplyStyleLevel(choice.style, true)
    if choice.sidebars ~= "none" then choice.modules.sidebars = true end
    for _, m in ipairs(ns.MODULE_LIST) do
        local want = choice.modules[m.key] and true or false
        if (db.modules and db.modules[m.key] or false) ~= want then ns.SetModule(m.key, want) end
    end
    if ns.ApplyFCTPreset then
        ns.ApplyFCTPreset(choice.style == "extravagant" and "extravagant" or (choice.style == "minimal" and "minimal" or "basic"))
    end
    if ns.HELPER_CLASS == "SHAMAN" or ns.HELPER_CLASS == "ROGUE" then
        for k, v in pairs(choice.helpers) do ns.SetPath("helpers." .. k .. ".enabled", v) end
    end
    if choice.sidebars ~= "none" then
        -- the Sidebars module fills in the rest of its settings when it loads; only what was picked is set here
        db.sidebars = type(db.sidebars) == "table" and db.sidebars or {}
        db.sidebars.bars = type(db.sidebars.bars) == "table" and db.sidebars.bars or {}
        for n = 1, 3 do db.sidebars.bars[n] = type(db.sidebars.bars[n]) == "table" and db.sidebars.bars[n] or {} end
        local B = db.sidebars.bars
        if choice.sidebars == "bottom" then
            B[3].on, B[3].vertical = true, false
            db.sidebars.edit = "3"
        else
            B[1].on, B[1].vertical = true, true
            if choice.sidebars == "right2" then B[2].on, B[2].vertical = true, true end
            db.sidebars.edit = "1"
        end
    end
    if choice.hideBlizz then
        db.hideMainBar, db.hideBottomBars, db.hideSideBars, db.hideArt = true, true, true, true
        db.hideMicroMenu, db.hideBags = true, true
    end
    db.setupDone = true
    ns.SafeApply()
    ns.Sfx("start")
    f:Hide()
    if choice.macrosNow and ns.OpenConfigTab then ns.OpenConfigTab("Macros") end
end

local function Show(i)
    current = i
    for k, p in ipairs(pages) do p:SetShown(k == i) end
    local p = pages[i]
    title:SetText(p.title)
    stepText:SetText(i == 1 and "" or ("Step %d of %d"):format(i - 1, #pages - 1))
    for _, s in ipairs(p.sync) do s() end
    back:SetShown(i > 1)
    skip:SetShown(i < #pages)
    nextB.label:SetText(i == 1 and "Quick setup" or (i == #pages and "Let's go!" or "Next"))
    Repaint()
end
back:SetScript("OnClick", function() Show(math.max(1, current - 1)) end)
nextB:SetScript("OnClick", function()
    if current == #pages then Finish() else Show(current + 1) end
end)
skip:SetScript("OnClick", function()
    db = ns.GetDB()
    db.setupDone = true
    f:Hide()
    ns.P("setup skipped - type /ugly setup to run it later.")
end)
Accent(title, "text")

function ns.ShowWelcome(startAtSetup)
    db = ns.GetDB()
    choice.theme = db.theme or "lightning"
    choice.style = db.styleLevel or "balanced"
    if (ns.HELPER_CLASS == "SHAMAN" or ns.HELPER_CLASS == "ROGUE") and type(db.helpers) == "table" then
        for k in pairs(choice.helpers) do
            if type(db.helpers[k]) == "table" then choice.helpers[k] = db.helpers[k].enabled end
        end
    end
    choice.modules = {}
    for _, m in ipairs(ns.MODULE_LIST) do
        if db.modules then choice.modules[m.key] = db.modules[m.key] and true or false end
    end
    if not db.modules or not db.setupDone then choice.modules = ns.StyleModules(choice.style) end
    f:Show()
    Show(startAtSetup and 2 or 1)
end

function M.init()
    db = ns.GetDB()
    if not db.setupDone then C_Timer.After(2.5, function() ns.ShowWelcome() end) end
end
