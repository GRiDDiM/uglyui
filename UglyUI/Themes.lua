-- UglyUI - theme presets, layout modes and saved profiles

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Themes: colors, shapes, underlays, screen-edge art and the XP bar
---------------------------------------------------------------------------
ns.THEMES = {
    { key = "lightning", name = "Lightning", icon = "Interface\\Icons\\Spell_Nature_Lightning",
      desc = "Electric cyan, diamonds, crackling bolts on the screen edges.",
      color = "cyan", rested = "purple", art = "lightning", underlay = "glow", border = 3,
      shapes = { pad = "diamond", wheel = "arrow", mid = "diamond", touch = "diamond", portrait = "diamond", minimap = "octagon", std = "diamond" },
      vp = { style = "both", pulse = true, crackle = true } },
    { key = "nature", name = "Nature", icon = "Interface\\Icons\\Spell_Nature_HealingTouch",
      desc = "Leafy greens, soft rounded buttons, vines creeping along the edges.",
      color = "nature", rested = "gold", art = "nature", underlay = "shadow", border = 3,
      shapes = { pad = "rounded", wheel = "pill", mid = "circle", touch = "rounded", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = true, crackle = false } },
    { key = "fire", name = "Fire", icon = "Interface\\Icons\\Spell_Fire_FlameShock",
      desc = "Burning orange, hexagons, flames licking down from the edges.",
      color = "fire", rested = "gold", art = "fire", underlay = "glow", border = 3,
      shapes = { pad = "hexagon", wheel = "diamond", mid = "hexagon", touch = "hexagon", portrait = "hexagon", minimap = "circle", std = "hexagon" },
      vp = { style = "both", pulse = true, crackle = true } },
    { key = "ice", name = "Ice", icon = "Interface\\Icons\\Spell_Frost_FrostBolt02",
      desc = "Pale frost blue, crisp octagons, icicles and frost crystals.",
      color = "ice", rested = "white", art = "ice", underlay = "discs", border = 2,
      shapes = { pad = "octagon", wheel = "hexagon", mid = "octagon", touch = "octagon", portrait = "octagon", minimap = "octagon", std = "octagon" },
      vp = { style = "line", pulse = false, crackle = false } },
    { key = "shadow", name = "Shadow", icon = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
      desc = "Void purple, dark plates, smoke curling in from the edges.",
      color = "shadow", rested = "purple", art = "shadow", underlay = "discs", border = 2,
      shapes = { pad = "octagon", wheel = "arrow", mid = "circle", touch = "circle", portrait = "circle", minimap = "circle", std = "octagon" },
      vp = { style = "glow", pulse = true, crackle = false } },
    { key = "light", name = "Light", icon = "Interface\\Icons\\Spell_Holy_HolyBolt",
      desc = "Warm holy gold, round buttons, light rays and sparkles.",
      color = "light", rested = "gold", art = "light", underlay = "glow", border = 3,
      shapes = { pad = "circle", wheel = "oval", mid = "circle", touch = "circle", portrait = "circle", minimap = "circle", std = "circle" },
      vp = { style = "glow", pulse = true, crackle = false } },
    { key = "neon", name = "Retro Neon", icon = "Interface\\Icons\\Spell_Nature_StarFall",
      desc = "80s arcade: hot pink and cyan, chunky squares, a glowing grid floor on the edges.",
      color = "neon", rested = "purple", xpColor = "cyan", art = "neon", underlay = "glow", border = 2,
      shapes = { pad = "square", wheel = "diamond", mid = "square", touch = "square", portrait = "square", minimap = "square", std = "square" },
      vp = { style = "both", pulse = true, crackle = false } },
    { key = "console", name = "Starship Console", icon = "Interface\\Icons\\INV_Gizmo_02",
      desc = "Sci-fi bridge console: soft orange and lavender panels, rounded pills, elbow-shaped corners.",
      color = "console", rested = "lavender", xpColor = "console", art = "console", underlay = "panel", border = 2,
      shapes = { pad = "rounded", wheel = "pill", mid = "rounded", touch = "rounded", portrait = "rounded", minimap = "rounded", std = "rounded" },
      vp = { style = "line", pulse = false, crackle = false, alpha = 0.25 } },
    { key = "market", name = "Wall Street", icon = "Interface\\Icons\\INV_Misc_Coin_02",
      desc = "Trading floor: money green and gold, crisp squares, a stock ticker, candlestick charts and price ladders on the edges.",
      color = "money", rested = "gold", xpColor = "money", art = "market", underlay = "panel", border = 2,
      shapes = { pad = "square", wheel = "rounded", mid = "square", touch = "square", portrait = "square", minimap = "square", std = "square" },
      vp = { style = "line", pulse = false, crackle = false, alpha = 0.25, lineSize = 1 } },
    { key = "ugly", name = "Really Ugly", icon = "Interface\\Icons\\Spell_Shadow_CreepingPlague",
      desc = "On purpose. Puke green and hot pink, chunky borders, every shape at once, wobbly clip-art edges. Your eyes will hate it.",
      color = "puke", rested = "neon", xpColor = "puke", art = "ugly", underlay = "glow", border = 6,
      shapes = { pad = "diamond", wheel = "arrow", mid = "hexagon", touch = "octagon", portrait = "diamond", minimap = "hexagon", std = "hexagon" },
      vp = { style = "both", pulse = true, crackle = true, alpha = 0.5, lineSize = 5 } },
    { key = "xmas", name = "Christmas", icon = "Interface\\Icons\\INV_Holiday_Christmas_Present_01",
      desc = "Twinkling string lights and pine garland up top, snow, presents and candy canes below, holly in the corners.",
      color = "xmas", rested = "green", xpColor = "xmas", art = "xmas", underlay = "glow", border = 3,
      shapes = { pad = "circle", wheel = "oval", mid = "circle", touch = "circle", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = true, crackle = true, alpha = 0.3 } },
    { key = "vday", name = "Valentine's", icon = "Interface\\Icons\\INV_ValentinesCandy",
      desc = "Rose pink, soft rounded buttons, hanging hearts, a heart-ribbon vine and cupid's arrow in the corners.",
      color = "rose", rested = "red", xpColor = "rose", art = "vday", underlay = "glow", border = 3,
      shapes = { pad = "rounded", wheel = "pill", mid = "circle", touch = "rounded", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = true, crackle = false, alpha = 0.3 } },
    { key = "patrick", name = "St. Patrick's Day", icon = "Interface\\Icons\\INV_Misc_Coin_02",
      desc = "Emerald green and gold: hanging clovers and lucky coins, pots of gold in the grass, a rainbow in the corners.",
      color = "clover", rested = "gold", xpColor = "clover", art = "patrick", underlay = "glow", border = 3,
      shapes = { pad = "circle", wheel = "pill", mid = "circle", touch = "circle", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = true, crackle = false, alpha = 0.3 } },
    { key = "easter", name = "Easter", icon = "Interface\\Icons\\INV_Egg_03",
      desc = "Pastel bunting, painted eggs hiding in the grass, flower vines down the sides.",
      color = "pastel", rested = "lavender", xpColor = "pastel", art = "easter", underlay = "shadow", border = 2,
      shapes = { pad = "circle", wheel = "oval", mid = "circle", touch = "circle", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = false, crackle = false, alpha = 0.25 } },
    { key = "july", name = "4th of July", icon = "Interface\\Icons\\INV_Misc_MissileSmall_Red",
      desc = "Red, white and blue: flag bunting and stars, fireworks bursting along the bottom and in the corners.",
      color = "usa", rested = "red", xpColor = "usa", art = "july", underlay = "glow", border = 2,
      shapes = { pad = "diamond", wheel = "diamond", mid = "diamond", touch = "diamond", portrait = "circle", minimap = "circle", std = "square" },
      vp = { style = "both", pulse = true, crackle = true, alpha = 0.3, lineSize = 1 } },
    { key = "halloween", name = "Halloween", icon = "Interface\\Icons\\INV_Misc_Bag_28_Halloween",
      desc = "Pumpkin orange and night purple: cobwebs and dangling spiders up top, jack-o'-lanterns below, bats and webs in the corners.",
      color = "pumpkin", rested = "purple", xpColor = "pumpkin", art = "halloween", underlay = "discs", border = 3,
      shapes = { pad = "hexagon", wheel = "arrow", mid = "hexagon", touch = "hexagon", portrait = "hexagon", minimap = "circle", std = "hexagon" },
      vp = { style = "glow", pulse = true, crackle = true, alpha = 0.35 } },
    { key = "harvest", name = "Thanksgiving", icon = "Interface\\Icons\\INV_Misc_Food_15",
      desc = "Harvest gold and maple red: a garland of autumn leaves up top, pumpkins, corn and wheat below.",
      color = "harvest", rested = "bronze", xpColor = "harvest", art = "harvest", underlay = "shadow", border = 3,
      shapes = { pad = "rounded", wheel = "rounded", mid = "rounded", touch = "rounded", portrait = "circle", minimap = "circle", std = "rounded" },
      vp = { style = "glow", pulse = false, crackle = false, alpha = 0.28 } },
    { key = "beige", name = "Boring Beige", icon = "Interface\\Icons\\INV_Misc_Note_01",
      desc = "Calm and plain: square buttons, flat panels, a thin line, no effects.",
      color = "beige", rested = "bronze", art = "none", underlay = "none", border = 2,
      shapes = { pad = "square", wheel = "rounded", mid = "square", touch = "square", portrait = "square", minimap = "square", std = "square" },
      vp = { style = "line", pulse = false, crackle = false, alpha = 0.2, lineSize = 1 } },
}

function ns.ApplyTheme(key)
    local db = ns.GetDB()
    local th
    for _, t in ipairs(ns.THEMES) do if t.key == key then th = t end end
    if not th then return end
    db.theme = key
    db.borderColor = th.color
    db.borderSize = th.border
    db.underlay = th.underlay
    if db.themeShapes ~= false then
        local s = th.shapes
        db.padShape, db.mouseStyle, db.midShape = s.pad, s.wheel, s.mid
        db.touch.arcShape, ns.Sub("frames").portraitShape, ns.Sub("mmap").shape, db.std.shape = s.touch, s.portrait, s.minimap, s.std
    end
    local V = ns.Sub("viewport")
    V.color, V.art = "border", th.art
    V.bolts, V.corners = th.art ~= "none", th.art ~= "none"
    V.style, V.pulse, V.crackle = th.vp.style, th.vp.pulse, th.vp.crackle
    V.alpha = th.vp.alpha or 0.35
    V.lineSize = th.vp.lineSize or 2
    local X = ns.Sub("xp")
    X.color, X.restedColor, X.art = th.xpColor or "border", th.rested, th.art
    X.lightning = th.art ~= "none"
    ns.Sub("ticker").lineColor = "border"
    ns.P("theme: " .. th.name)
    ns.SafeApply()
end

---------------------------------------------------------------------------
-- Layout modes (which bars are shown)
---------------------------------------------------------------------------
ns.LAYOUT_MODES = {
    { key = "controller", name = "Controller", pad = true,  mouse = false, touch = false, std = false },
    { key = "mouse",      name = "Mouse",      pad = false, mouse = true,  touch = false, std = false },
    { key = "both",       name = "Controller + Mouse", pad = true, mouse = true, touch = false, std = false },
    { key = "touch",      name = "Touchpad",   pad = false, mouse = false, touch = true,  std = false },
    { key = "standard",   name = "Standard",   pad = false, mouse = false, touch = false, std = true },
    { key = "stdmouse",   name = "Standard + Mouse", pad = false, mouse = true, touch = false, std = true },
    { key = "none",       name = "Nothing (alts)", pad = false, mouse = false, touch = false, std = false, bare = true },
}
local BLIZZ_BARS = { "hideMainBar", "hideBottomBars", "hideSideBars", "hideArt" }

function ns.ApplyLayoutMode(key)
    local db = ns.GetDB()
    for _, m in ipairs(ns.LAYOUT_MODES) do
        if m.key == key then
            db.showPad, db.showMouse, db.touch.show, db.std.enabled = m.pad, m.mouse, m.touch, m.std
            -- "Nothing": Blizzard's bars go too (bank alts, crafters). Leaving it gives them back.
            if m.bare then
                for _, k in ipairs(BLIZZ_BARS) do db[k] = true end
                db.bareLayout = true
            elseif db.bareLayout then
                for _, k in ipairs(BLIZZ_BARS) do db[k] = false end
                db.bareLayout = nil
            end
            if m.std and m.mouse then
                -- keep the mouse bar clear of the standard bars
                db.mousePoint = { "BOTTOMRIGHT", "BOTTOMRIGHT", -260, 30 }
            elseif m.pad and m.mouse then
                db.mousePoint = { "BOTTOM", "BOTTOM", 340, 110 }   -- beside the controller bar
            elseif m.mouse then
                db.mousePoint = { "BOTTOM", "BOTTOM", 0, 110 }
            end
            ns.P("layout: " .. m.name)
        end
    end
    ns.SafeApply()
end

---------------------------------------------------------------------------
-- Profiles (account-wide, stored separately so "Reset all" never deletes them)
---------------------------------------------------------------------------
local SKIP = { detect = true, savedCVars = true, highscores = true, setupDone = true, modules = true, holiday = true }

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = DeepCopy(x) end
    return out
end

local function Store()
    UglyUIProfiles = UglyUIProfiles or {}
    return UglyUIProfiles
end

function ns.ProfileNames()
    local names = {}
    for n in pairs(Store()) do if n:sub(1, 2) ~= "__" then names[#names + 1] = n end end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

function ns.SaveProfile(name)
    name = name and name:match("^%s*(.-)%s*$")
    if not name or name == "" then ns.P("type a profile name first.") return end
    local snap = {}
    for k, v in pairs(ns.GetDB()) do
        if not SKIP[k] then snap[k] = DeepCopy(v) end
    end
    Store()[name] = snap
    ns.P("saved profile '" .. name .. "'.")
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.LoadProfile(name, quiet)
    local snap = Store()[name]
    if not snap then return end
    if InCombatLockdown() then ns.P("can't load a profile in combat.") return end
    local db = ns.GetDB()
    local keep = { detect = db.detect, savedCVars = db.savedCVars, highscores = db.highscores, setupDone = db.setupDone,
                   modules = db.modules, holiday = db.holiday }
    if keep.holiday then keep.holiday.before = nil end   -- the profile brings its own look
    wipe(db)
    for k, v in pairs(snap) do db[k] = DeepCopy(v) end
    for k, v in pairs(keep) do db[k] = v end
    ns.FillDefaults()
    if ns.LinkShared then ns.LinkShared() end
    if not quiet then ns.P("loaded profile '" .. name .. "'.") end
    ns.SafeApply()
end

function ns.DeleteProfile(name)
    Store()[name] = nil
    ns.P("deleted profile '" .. name .. "'.")
    if ns.RefreshConfig then ns.RefreshConfig() end
end

---------------------------------------------------------------------------
-- Per-character auto-load
---------------------------------------------------------------------------
function ns.CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
local function CharMap()
    local st = Store()
    st.__chars = st.__chars or {}
    return st.__chars
end
function ns.GetCharProfile() return CharMap()[ns.CharKey()] end
function ns.SetCharProfile(name)
    CharMap()[ns.CharKey()] = name
    ns.P(name and ("this character will load '" .. name .. "' at login.") or "this character no longer auto-loads a profile.")
    if ns.RefreshConfig then ns.RefreshConfig() end
end
ns.RegisterModule({ key = "charprofile", init = function()
    local name = CharMap()[ns.CharKey()]
    if name and Store()[name] then ns.LoadProfile(name, true) ns.P("loaded '" .. name .. "' for this character.") end
end })

---------------------------------------------------------------------------
-- Style levels (also used by the quick setup)
---------------------------------------------------------------------------
ns.STYLE_LEVELS = {
    { key = "minimal", name = "Minimal", desc = "Compact bars, no screen effects, quiet. Just the essentials." },
    { key = "balanced", name = "Balanced", desc = "Normal size, soft edge glow, energy XP bar, victory screens and key sounds." },
    { key = "extravagant", name = "Extravagant", desc = "Everything on: edge art and crackle, ticker, score HUD, announcer voice, all the fanfare." },
}
-- The flair level only decides the look-and-sound modules. Everything that does a job (gear check,
-- quests, bags, Treasurer, helpers...) always follows its own default, whatever the flair level.
local VISUAL_MODULES = { viewport = true, fanfare = true, xpbar = true, ticker = true, minimap = true,
                         frames = true, plates = true, fct = true, chatpane = true, friends = true }
ns.VISUAL_MODULES = VISUAL_MODULES
-- which look-and-sound modules each flair level loads (all of them for Extravagant)
local STYLE_MODULES = {
    minimal  = { xpbar = true },
    balanced = { viewport = true, fanfare = true, frames = true, minimap = true, plates = true, fct = true, xpbar = true,
                 chatpane = true, friends = true },
}
function ns.StyleModules(key)
    local out, set = {}, STYLE_MODULES[key]
    for _, m in ipairs(ns.MODULE_LIST or {}) do
        if VISUAL_MODULES[m.key] then out[m.key] = (set == nil) or set[m.key] or false
        else out[m.key] = m.default and true or false end
    end
    return out
end

function ns.ApplyStyleLevel(key, keepModules)
    local db = ns.GetDB()
    local min, ext = key == "minimal", key == "extravagant"
    local S = ns.SetPath
    db.compact = min
    db.flashOnPress = not min
    local V = ns.Sub("viewport")
    S("viewport.enabled", not min)
    V.bolts, V.corners = ext or (V.art or "none") ~= "none", ext and (V.art or "none") ~= "none"
    V.crackle = ext and V.crackle
    S("xp.enabled", true)
    S("xp.lightning", not min) S("xp.animate", not min) S("xp.spark", not min)
    S("ticker.enabled", ext)
    S("frames.enabled", not min)
    S("mmap.enabled", not min)
    S("mmap.glow", ext)
    S("fun.summary.enabled", not min)
    S("fun.levelup.enabled", true)
    S("fun.crit.banner", not min) S("fun.crit.sound", not min)
    S("fun.sounds.enabled", not min)
    -- (button click sounds stay off no matter the flair level - turn them on in Sound & Voice if you want them)
    S("fun.voice.enabled", ext)
    S("fun.score.enabled", not min)
    S("fun.score.hud", ext)
    S("helpers.totems.enabled", true) S("helpers.imbue.enabled", true) S("helpers.procs.enabled", true)
    S("helpers.hud.enabled", not min)
    S("plates.enabled", not min)
    S("fct.enabled", not min)
    S("fct.preset", ext and "extravagant" or "minimal")
    S("hazard.enabled", true)
    S("arrow.enabled", true)
    S("chat.enabled", true)
    S("drawer.enabled", true)
    -- which optional modules load (unless the caller picks them itself)
    if not keepModules and ns.MODULE_LIST then
        local want = ns.StyleModules(key)
        for _, m in ipairs(ns.MODULE_LIST) do
            -- changing the flair level later only swaps look-and-sound modules; it never turns off a working feature
            if VISUAL_MODULES[m.key] and (db.modules and db.modules[m.key] or false) ~= want[m.key] then
                ns.SetModule(m.key, want[m.key])
            end
        end
    end
    if ns.ApplyFCTPreset then ns.ApplyFCTPreset(ext and "extravagant" or (min and "minimal" or "basic")) end
    db.styleLevel = key
    ns.SafeApply()
end

---------------------------------------------------------------------------
-- Import / export strings (safe: our own format, never executed as code)
---------------------------------------------------------------------------
local function Ser(v, out)
    local t = type(v)
    if t == "string" then out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "number" then out[#out + 1] = "n" .. tostring(v) .. ";"
    elseif t == "boolean" then out[#out + 1] = v and "T" or "F"
    elseif t == "table" then
        out[#out + 1] = "{"
        for k, x in pairs(v) do
            if type(k) == "string" or type(k) == "number" then Ser(k, out) Ser(x, out) end
        end
        out[#out + 1] = "}"
    end
end
local function Deser(str)
    local pos = 1
    local function val()
        local c = str:sub(pos, pos)
        if c == "s" then
            local colon = str:find(":", pos, true)
            local len = tonumber(str:sub(pos + 1, colon - 1))
            local v = str:sub(colon + 1, colon + len)
            pos = colon + len + 1
            return v
        elseif c == "n" then
            local semi = str:find(";", pos, true)
            local v = tonumber(str:sub(pos + 1, semi - 1))
            pos = semi + 1
            return v
        elseif c == "T" then pos = pos + 1 return true
        elseif c == "F" then pos = pos + 1 return false
        elseif c == "{" then
            pos = pos + 1
            local t = {}
            while str:sub(pos, pos) ~= "}" do
                if pos > #str then error("bad data") end
                local k = val()
                t[k] = val()
            end
            pos = pos + 1
            return t
        end
        error("bad data")
    end
    return val()
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function Enc(data)
    return ((data:gsub(".", function(x)
        local r, b = "", x:byte()
        for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
        if #x < 6 then return "" end
        local c = 0
        for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
        return B64:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#data % 3 + 1])
end
local function Dec(data)
    data = data:gsub("[^" .. B64 .. "=]", "")
    return (data:gsub(".", function(x)
        if x == "=" then return "" end
        local r, f = "", (B64:find(x, 1, true) - 1)
        for i = 6, 1, -1 do r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(x)
        if #x ~= 8 then return "" end
        local c = 0
        for i = 1, 8 do c = c + (x:sub(i, i) == "1" and 2 ^ (8 - i) or 0) end
        return string.char(c)
    end))
end

function ns.ExportString(kind, data)
    local out = {}
    Ser(data, out)
    return "UGLY1:" .. kind .. ":" .. Enc(table.concat(out))
end

function ns.ExportCurrentProfile()
    local snap = {}
    for k, v in pairs(ns.GetDB()) do if not SKIP[k] then snap[k] = DeepCopy(v) end end
    return ns.ExportString("P", snap)
end

function ns.ImportString(str)
    str = (str or ""):gsub("%s", "")
    local kind, payload = str:match("^UGLY1:(%a):(.+)$")
    if not kind then ns.P("that doesn't look like an UglyUI string.") return end
    local ok, data = pcall(function() return Deser(Dec(payload)) end)
    if not ok or type(data) ~= "table" then ns.P("couldn't read that string (it may be cut off).") return end
    if kind == "P" then
        local n, base = 1, "Imported"
        while Store()[base .. " " .. n] do n = n + 1 end
        Store()[base .. " " .. n] = data
        ns.P("imported a profile as '" .. base .. " " .. n .. "' - load it from the Profiles tab.")
    elseif kind == "M" then
        local m = ns.Sub("macros")
        m.list = m.list or {}
        data.name = (data.name or "Imported"):sub(1, 16)
        table.insert(m.list, data)
        m.current = #m.list
        if not ns.ModuleLoaded("macros") then ns.P("turn on the Macro sequences module (Modules tab) to edit it.") end
        ns.P("imported macro sequence '" .. data.name .. "'.")
    else
        ns.P("unknown UglyUI string type.")
    end
    if ns.RefreshConfig then ns.RefreshConfig() end
end
