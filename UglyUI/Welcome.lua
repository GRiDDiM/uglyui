-- UglyUI - welcome screen + first-time quick setup
-- Welcome (new to WoW?) -> what addons are (new players) -> tour (unless skipped) -> setup:
-- how you play -> sidebars -> fill bars -> theme -> flair -> features -> class helpers -> macros -> done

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
                 helpers = { totems = true, imbue = true, procs = true, hud = true }, macrosNow = false, fillBars = true, path = "tour",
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

-- kind: "intro" (the first screen), "addons" (new players only), "tour" (unless skipped), "setup"
local function Page(titleText, build, kind)
    local p = CreateFrame("Frame", nil, content)
    p:SetPoint("TOPLEFT", 0, -28)
    p:SetPoint("BOTTOMRIGHT")
    p.title = titleText
    p.kind = kind or "setup"
    p.sync = {}
    build(p)
    p:Hide()
    pages[#pages + 1] = p
    return p
end

-- pages ----------------------------------------------------------------------
local ShowNext   -- set up with the navigation below
Page("Welcome to UglyUI!", function(p)
    Text(p, 0, "Thanks for installing! Before we set things up: are you new to World of Warcraft?", "GameFontHighlight")
    local opts = {
        { "new", "I'm new to WoW", "What addons are, then a tour of everything UglyUI does.", "Interface\\Icons\\INV_Misc_Book_09" },
        { "tour", "I've played before", "A quick tour of UglyUI's features, then setup.", "Interface\\Icons\\INV_Misc_Spyglass_02" },
        { "setup", "Skip to setup", "I know my way around - straight to setting up my bars.", "Interface\\Icons\\INV_Gizmo_01" },
    }
    local cards = {}
    for i, o in ipairs(opts) do
        local c = Card(p, 200, 84, o[4], o[2], o[3], function()
            choice.path = o[1]
            for _, x in ipairs(cards) do x.sel:SetShown(x.key == o[1]) end
            if ShowNext then ShowNext() end
        end)
        c.key = o[1]
        c:SetPoint("TOPLEFT", (i - 1) * 206, -30)
        -- small icon with the name beside it, description underneath across the whole card
        c.icon:SetSize(30, 30)
        c.icon:ClearAllPoints()
        c.icon:SetPoint("TOPLEFT", 8, -8)
        c.name:ClearAllPoints()
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
        c.name:SetPoint("RIGHT", -6, 0)
        c.name:SetJustifyH("LEFT")
        c.desc:ClearAllPoints()
        c.desc:SetPoint("TOPLEFT", 8, -44)
        c.desc:SetPoint("RIGHT", -8, 0)
        cards[i] = c
    end
    Text(p, -124, "You can skip the tour any time, and |cffffd200/ugly setup|r brings you back here later.", "GameFontDisableSmall")
    p.sync[1] = function() for _, x in ipairs(cards) do x.sel:SetShown(x.key == choice.path) end end
end, "intro")

Page("What's an addon?", function(p)
    Text(p, 0, "Addons are small add-ons to the game that players install themselves, for example with the CurseForge app. "
        .. "They change what's on your screen: easier action bars, a smarter quest tracker, bag sorting, maps that show "
        .. "where to go. They can't play the game for you - they show you information and give you better buttons. "
        .. "Blizzard allows them, and most players use at least a few.", "GameFontHighlightSmall")
    Text(p, -78, "|cffffd200UglyUI|r is one addon made of many parts called |cffffd200modules|r. Each one improves or replaces "
        .. "a piece of the normal game screen, and you can turn any of them on or off in |cffffd200/ugly|r > Modules.", "GameFontHighlightSmall")
    Text(p, -124, "Handy to know: |cffffd200/reload|r reloads your screen if anything looks stuck, |cffffd200/ugly|r opens "
        .. "UglyUI's settings, and |cffffd200/ugly setup|r brings you back to this setup.", "GameFontDisableSmall")
end, "addons")

Page("Tour: your bars", function(p)
    Text(p, 0, "Your spells live on |cffffd200action bars|r. UglyUI gives you four ways to lay them out - pick one in setup:\n"
        .. "|cffffd200Mouse UI|r - spells on the mouse wheel and middle button, with Ctrl / Alt layers.\n"
        .. "|cffffd200Pad UI|r - controller-style D-pad and face buttons (works with or without a controller).\n"
        .. "|cffffd200Touch UI|r - on-screen sticks and tap buttons for touchscreens.   |cffffd200Standard|r - Blizzard's usual bars, in your style.\n"
        .. "|cffffd200Sidebars|r add extra bars for food, mounts and odds and ends. |cffffd200Fill my bars|r puts your spells on "
        .. "for you, |cffffd200Keybind mode|r lets you hover a button and press a key, and the red |cffffd200PANIC|r button "
        .. "in the corner pops out your hearthstone, potions and other emergency stuff.", "GameFontHighlightSmall")
end, "tour")

Page("Tour: questing", function(p)
    Text(p, 0, "|cffffd200Quest tracker|r - your quests by zone, with progress bars. Click a quest and the |cffffd200waypoint "
        .. "arrow|r points the way. Blue areas on the world map show where to go, gold ones where to hand in.\n"
        .. "|cffffd200Quest log|r - each zone shows how many quests you have there. A gold star marks the zone worth the most "
        .. "XP right now, and a blue \194\187 marks a zone a quest is sending you to (\"new\" if you've never been).\n"
        .. "|cffffd200Grouping|r - LFG / LFM buttons on a quest post it in chat for you. The |cffffd200Group quests|r button "
        .. "lists quests that need a group, and the |cffffd200group radar|r (/ugr) spots people looking for one.\n"
        .. "Quests can be picked up and handed in automatically - hold Shift to do it yourself.", "GameFontHighlightSmall")
end, "tour")

Page("Tour: getting stronger", function(p)
    Text(p, 0, "|cffffd200Gear|r - green arrows on items in your bags that are upgrades for you, and the best quest reward "
        .. "picked out for you. The |cffffd200gear check|r (/ucheck) shows your GearScore, UglyScore and which dungeons "
        .. "you're ready for - and on every level up, |cffffd200Ding!|r tells your guild.\n"
        .. "|cffffd200Talents|r - all three trees in one window, with a glowing suggestion for your next point.\n"
        .. "|cffffd200Rotation helper|r (/urot) - what to press and in what order, and macros that write themselves "
        .. "for every class. |cffffd200Class helpers|r track your buffs, procs, totems or poisons for you.\n"
        .. "|cffffd200Attunements|r (/uattune) - attunements, class quests and mounts, and where each one starts.\n"
        .. "|cffffd200Missions|r (/umission) - pick one goal and an overlay walks you to it, step by step.\n"
        .. "|cffffd200XP & focus|r (/uxp) - quests all over the place? |cffffd200/ufocus|r picks one zone and hides the rest until it's done.",
        "GameFontHighlightSmall")
end, "tour")

Page("Tour: gold, bags & crafting", function(p)
    Text(p, 0, "|cffffd200Bags|r - all your bags in one window with search, sorting, and the gold on every one of your characters.\n"
        .. "|cffffd200Treasurer|r - auction house prices for what you carry, what to auction and what to sell to a vendor, "
        .. "one-click posting, and gray junk sold automatically at vendors. At the mailbox it adds up the gold waiting in "
        .. "your mail and can take it all in one click.\n"
        .. "|cffffd200Crafting helper|r - levels your profession the lazy way: it picks the cheapest skill-up you can "
        .. "make from what's in your bags, with one Craft button.\n"
        .. "|cffffd200Gold farming|r (/ugold) - where to farm at your level, which dungeons pay, and saving up for riding.", "GameFontHighlightSmall")
end, "tour")

Page("Tour: staying alive & everything else", function(p)
    Text(p, 0, "|cffffd200Hazard alarms|r shout \"GET OUT!\" when you stand in something bad. Bigger |cffffd200buff|r icons with "
        .. "timers, floating |cffffd200combat text|r, enemy |cffffd200nameplates|r with quest icons, and a |cffffd200damage meter|r.\n"
        .. "|cffffd200Whisper windows|r keep each private conversation in its own little window, and the main chat gets "
        .. "bigger text and short channel names.\n"
        .. "For fun: |cffffd200fanfare|r for crits, combos and level-ups, and |cffffd200games|r for raid breaks (/ugames).\n"
        .. "Stuck? Ask |cffffd200Uggo|r, the little robot helper. Everything else lives in |cffffd200/ugly|r. Now let's set up your bars!",
        "GameFontHighlightSmall")
end, "tour")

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

Page("Fill your bars?", function(p)
    Text(p, 0, "UglyUI can put your spells on the bars you just picked: the spells you know right now at your level, "
        .. "most useful first, on the empty buttons. Nothing already on a button is moved or replaced.", "GameFontHighlightSmall")
    local yes = Card(p, 300, 52, "Interface\\Icons\\INV_Misc_Book_09", "Fill them for me", "Your class spells, best first, on the empty buttons.",
        function() choice.fillBars = true p.sync[1]() end)
    yes:SetPoint("TOPLEFT", 0, -50)
    local no = Card(p, 300, 52, "Interface\\Icons\\INV_Misc_PocketWatch_01", "I'll do it myself", "Drag spells from your spellbook (P) onto the bars.",
        function() choice.fillBars = false p.sync[1]() end)
    no:SetPoint("TOPLEFT", 312, -50)
    Text(p, -118, "You get the rotation helper's order (your main attacks first). After that come your other "
        .. "class spells before the rest. After you level up and learn new spells, |cffffd200Fill my bars|r on the General "
        .. "tab (/ugly) or |cffffd200/ufill|r adds the new ones to empty buttons.", "GameFontDisableSmall")
    p.sync[1] = function() yes.sel:SetShown(choice.fillBars) no.sel:SetShown(not choice.fillBars) end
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
            .. "Your class gets a HUD with your next 4 casts, buffs and procs, reminders and a class bar, all set up already. Change them in /ugly > Helpers.")
        return
    end
    local items
    if ns.HELPER_CLASS == "ROGUE" then
        Text(p, 0, "Rogue helpers - small built-in trackers and reminders. Tick the ones you want:", "GameFontHighlightSmall")
        items = {
            { "imbue", "Poison tracker", "Main/off hand poison time and charges. Pulses when one is missing. Click it to apply the poison from your bags." },
            { "procs", "Buffs, procs & Slice and Dice reminder", "Slice and Dice, Adrenaline Rush, Blade Flurry and more, plus a big reminder when Slice and Dice falls off in a fight." },
            { "hud", "Combat HUD", "Energy bar, combo points and your next 4 casts: press the big icon, the rest is what comes after." },
        }
    else
        Text(p, 0, "Shaman helpers - small built-in trackers and reminders. Tick the ones you want:", "GameFontHighlightSmall")
        items = {
            { "totems", "Totem timers", "Your four totems with time left. Right-click one to dismiss it." },
            { "imbue", "Weapon imbue tracker", "Shows Flametongue/Windfury time left, pulses and warns when it drops. Click it to reapply." },
            { "procs", "Buffs, procs & shield reminder", "Flurry, Clearcasting and more, plus a big 'SHIELD DOWN' when Lightning Shield falls off." },
            { "hud", "Combat HUD", "Mana bar plus your next 4 casts: press the big icon, the rest is what comes after." },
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
    Text(p, -110, "Stuck or not sure what to do? Click |cffffd200Uggo|r, the little robot - or type |cffffd200/uggo|r and a question.",
        "GameFontHighlightSmall")
    Text(p, -136, "Have fun out there. Stay ugly.", "GameFontNormal")
end)

---------------------------------------------------------------------------
-- Fill my bars: the spells you know, most useful first, onto the empty buttons of the bars you use.
-- Never moves or replaces anything; spells already on a bar are skipped. Out of combat only.
---------------------------------------------------------------------------
local BOOK = BOOKTYPE_SPELL or "spell"
local function P(msg) ns.P(msg) end
local SKIP_SPELLS = {}
for _, n in ipairs({ "Attack", "Auto Attack", "First Aid", "Cooking", "Fishing", "Alchemy", "Blacksmithing", "Enchanting",
    "Engineering", "Herbalism", "Find Herbs", "Mining", "Find Minerals", "Smelting", "Skinning", "Tailoring",
    "Leatherworking", "Disenchant", "Jewelcrafting", "Prospecting", "Inscription", "Milling", "Basic Campfire",
    "Survey", "Archaeology", "Riding", "Track Humanoids" }) do SKIP_SPELLS[n] = true end

local function SpellName(id)
    if not id then return end
    if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id) if ok and n then return n end end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- every active spell in your spellbook, highest rank only, in spellbook order (class tabs, then General)
local function Spellbook()
    local order, byName = {}, {}
    local function add(e)
        if not e.name or SKIP_SPELLS[e.name] then return end
        if byName[e.name] then
            for k, v in pairs(e) do byName[e.name][k] = v end   -- a later rank replaces the earlier one
        else
            byName[e.name] = e
            order[#order + 1] = e
        end
    end
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local SPELL = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
        for t = 1, SB.GetNumSpellBookSkillLines() or 0 do
            local li = SB.GetSpellBookSkillLineInfo(t)
            if li and not li.shouldHide and not (li.offSpecID and li.offSpecID ~= 0) then
                for k = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
                    local ok, it = pcall(SB.GetSpellBookItemInfo, k, bank)
                    if ok and it and it.itemType == SPELL and not it.isPassive and not it.isOffSpec and it.spellID then
                        add({ id = it.spellID, name = it.name, tab = t, index = k, bank = bank })
                    end
                end
            end
        end
    elseif GetNumSpellTabs then
        for t = 1, GetNumSpellTabs() or 0 do
            local _, _, offset, num = GetSpellTabInfo(t)
            for k = (offset or 0) + 1, (offset or 0) + (num or 0) do
                local kind, id = GetSpellBookItemInfo(k, BOOK)
                local passive = IsPassiveSpell and IsPassiveSpell(k, BOOK)
                if kind == "SPELL" and id and not passive then
                    add({ id = id, name = GetSpellBookItemName(k, BOOK), tab = t, index = k, bank = BOOK })
                end
            end
        end
    end
    return order, byName
end

-- the order to place them in: the rotation helper's picks for your class first, then class spells, then the rest
local function FillOrder()
    local order, byName = Spellbook()
    local out, used = {}, {}
    local function take(e) if e and not used[e.name] then used[e.name] = true out[#out + 1] = e end end
    local R = ns.ROTATIONS and ns.ROTATIONS[ns.PLAYER_CLASS]
    if R and R.specs then
        local spec = (ns.WornSpecSet and ns.WornSpecSet()) or (ns.GearSpec and ns.GearSpec() ~= "" and ns.GearSpec()) or R.default
        local sets = R.specs[spec] or R.specs[R.default] or {}
        for _, set in ipairs(sets) do
            for _, step in ipairs(set.steps or {}) do
                local names = type(step[1]) == "table" and step[1] or { step[1] }
                for _, n in ipairs(names) do if byName[n] then take(byName[n]) break end end
            end
        end
    end
    for _, e in ipairs(order) do if e.tab ~= 1 then take(e) end end   -- class tabs
    for _, e in ipairs(order) do take(e) end                          -- General: racials and the like
    return out
end

-- the empty-able buttons of the bars you use, most reachable first
local function FillSlots()
    local db, slots = ns.GetDB(), {}
    local function add(s) if s then slots[#slots + 1] = s end end
    if db.showPad and ns.PadSlot then
        for page = 1, (ns.NUM_PAGES or 4) do
            for i = 1, 7 do add(ns.PadSlot(db.set or 1, page, i)) end   -- A (8) stays jump
        end
    end
    if db.std and db.std.enabled and ns.STD_BARS then
        for _, def in ipairs(ns.STD_BARS) do
            if db.std.bars and db.std.bars[def.key] then for i = 1, 12 do add(def.start + i - 1) end end
        end
    end
    if db.touch and db.touch.show and ns.TouchSlot then for g = 1, 20 do add(ns.TouchSlot(g)) end end
    if db.showMouse then
        for j, info in ipairs(ns.MOUSE_LAYOUT) do      -- only the sets you can see (Ctrl+Alt may be off)
            if db.mouseSets[info.col] then add((db.mouseStart or 109) + j - 1) end
        end
    end
    local sb = db.sidebars and db.sidebars.bars
    if sb and ns.ModuleOn and ns.ModuleOn("sidebars") then
        local starts = { 145, 157, 169 }
        for n = 1, 3 do
            local S = sb[n]
            if type(S) == "table" and S.on then
                for i = 1, math.max(1, math.min(12, tonumber(S.buttons) or 12)) do add(starts[n] + i - 1) end
            end
        end
    end
    return slots
end

local function Pickup(e)
    ClearCursor()
    if C_Spell and C_Spell.PickupSpell then pcall(C_Spell.PickupSpell, e.id)
    elseif PickupSpell then pcall(PickupSpell, e.id) end
    if not (GetCursorInfo and GetCursorInfo()) then
        if C_SpellBook and C_SpellBook.PickupSpellBookItem then pcall(C_SpellBook.PickupSpellBookItem, e.index, e.bank)
        elseif PickupSpellBookItem then pcall(PickupSpellBookItem, e.index, e.bank) end
    end
    return GetCursorInfo and GetCursorInfo() == "spell"
end

-- for the rotation helper's "put it on my bars"
ns.FillSpellbook, ns.FillPickup, ns.FillSlots, ns.FillSpellName = Spellbook, Pickup, FillSlots, SpellName

function ns.FillBars(verbose)
    if InCombatLockdown() then P("can't fill your bars in combat - try again after the fight.") return 0 end
    local onBar = {}
    for s = 1, 180 do
        local kind, id = GetActionInfo(s)
        if kind == "spell" and id then local n = SpellName(id) if n then onBar[n] = true end end
    end
    local queue = {}
    for _, e in ipairs(FillOrder()) do if not onBar[e.name] then queue[#queue + 1] = e end end
    local placed, names, q = 0, {}, 1
    for _, slot in ipairs(FillSlots()) do
        if q > #queue then break end
        if not HasAction(slot) then
            while q <= #queue do
                local e = queue[q]
                q = q + 1
                if Pickup(e) then
                    PlaceAction(slot)
                    ClearCursor()
                    if HasAction(slot) then placed = placed + 1 names[#names + 1] = e.name break end
                end
            end
        end
    end
    ClearCursor()
    if verbose then
        if placed > 0 then
            P(("put %d spell%s on your bars: %s."):format(placed, placed == 1 and "" or "s", table.concat(names, ", ")))
        elseif #queue == 0 then
            P("every spell you know is already on your bars.")
        else
            P("no empty buttons left on your bars - turn on a sidebar (/ugly > Sidebars) for more room.")
        end
    end
    return placed
end

SLASH_UGLYUIFILL1 = "/ufill"
SlashCmdList.UGLYUIFILL = function() ns.FillBars(true) end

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
    -- a moment later, once the bars (and sidebars) the setup turned on have been built
    if choice.fillBars and ns.FillBars then C_Timer.After(1.5, function() ns.FillBars(true) end) end
    if choice.macrosNow and ns.OpenConfigTab then ns.OpenConfigTab("Macros") end
end

local function Visible(p)
    if p.kind == "addons" then return choice.path == "new" end
    if p.kind == "tour" then return choice.path == "new" or choice.path == "tour" end
    return true
end
-- the next (dir = 1) or previous (dir = -1) page this player sees
local function Step(i, dir)
    local j = i + dir
    while pages[j] and not Visible(pages[j]) do j = j + dir end
    return pages[j] and j or i
end
local function FirstSetup()
    for k, p in ipairs(pages) do if p.kind == "setup" then return k end end
    return 1
end
-- "Tour 2 of 5" / "Step 3 of 9": counts only the pages this player sees of that part
local function Progress(i)
    local kind = pages[i].kind
    if kind == "intro" then return "" end
    local tourish = (kind == "addons" or kind == "tour")
    local n, at = 0, 0
    for k, p in ipairs(pages) do
        local same = tourish and (p.kind == "addons" or p.kind == "tour") or (not tourish and p.kind == "setup")
        if same and Visible(p) then n = n + 1 if k == i then at = n end end
    end
    return (tourish and "Tour %d of %d" or "Step %d of %d"):format(at, n)
end

local function Show(i)
    current = i
    for k, p in ipairs(pages) do p:SetShown(k == i) end
    local p = pages[i]
    title:SetText(p.title)
    stepText:SetText(Progress(i))
    for _, s in ipairs(p.sync) do s() end
    back:SetShown(i > 1)
    local inTour = p.kind == "addons" or p.kind == "tour"
    skip:SetShown(p.kind ~= "intro" and i < #pages)
    skip.label:SetText(inTour and "Skip tour" or "Skip setup")
    local nextIsSetup = inTour and pages[Step(i, 1)].kind == "setup"
    nextB.label:SetText(i == #pages and "Let's go!" or (nextIsSetup and "On to setup" or "Next"))
    Repaint()
end
ShowNext = function() Show(Step(current, 1)) end
back:SetScript("OnClick", function() Show(Step(current, -1)) end)
nextB:SetScript("OnClick", function()
    if current == #pages then Finish() else Show(Step(current, 1)) end
end)
skip:SetScript("OnClick", function()
    local kind = pages[current].kind
    if kind == "addons" or kind == "tour" then Show(FirstSetup()) return end   -- skip the tour, keep the setup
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
    Show(startAtSetup and FirstSetup() or 1)
end

function M.init()
    db = ns.GetDB()
    if not db.setupDone then C_Timer.After(2.5, function() ns.ShowWelcome() end) end
end
