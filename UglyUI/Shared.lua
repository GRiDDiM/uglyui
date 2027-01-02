-- UglyUI - shared core pieces: the module list + loader, sounds & announcer voice, the big
-- banner, theme art lookups and small helpers that the optional modules lean on.

local ADDON, ns = ...
local P = ns.P

---------------------------------------------------------------------------
-- Optional modules. Each one is its own small load-on-demand addon folder (UglyUI_Xxx) that only
-- loads when it's switched on, so turning features off really makes UglyUI lighter.
--   data = the settings table whose 'enabled' flag goes with the module
---------------------------------------------------------------------------
ns.MODULE_LIST = {
    { key = "frames", cat = "frames",   addon = "UglyUI_UnitFrames",    name = "Unit frames",      data = "frames",   default = false,
      icon = "Interface\\Icons\\INV_Misc_Head_Human_01", desc = "Player, target, target-of-target and party frames in your theme." },
    { key = "minimap", cat = "map",  addon = "UglyUI_Minimap",       name = "Minimap style",    data = "mmap",     default = false,
      icon = "Interface\\Icons\\INV_Misc_Map_01", desc = "Reshape the minimap with a themed border, glow and wheel zoom." },
    { key = "drawer", cat = "map", under = "minimap",   addon = "UglyUI_MinimapDrawer", name = "Button drawer", data = "drawer", default = true,
      icon = "Interface\\Icons\\INV_Misc_Bag_10", desc = "Tucks every other minimap button into one pop-out drawer on the UglyUI button." },
    { key = "viewport", cat = "look", addon = "UglyUI_Viewport",      name = "Screen edge art",  data = "viewport", default = true,
      icon = "Interface\\Icons\\Spell_Nature_LightningShield", desc = "Glow, neon lines and theme art around the edges of your screen." },
    { key = "xpbar", cat = "quests", under = "xpfarm",    addon = "UglyUI_XPBar",         name = "Energy XP bar",    data = "xp",       default = true,
      icon = "Interface\\Icons\\Spell_Lightning_LightningBolt01", desc = "The animated energy-tube XP / reputation bar." },
    { key = "ticker", cat = "combat",   addon = "UglyUI_Ticker",        name = "Combat ticker",    data = "ticker",   default = false,
      icon = "Interface\\Icons\\INV_Scroll_03", desc = "A scrolling strip of what you cast and which button fired it." },
    { key = "macros", cat = "bars",   addon = "UglyUI_Macros",        name = "Macro sequences",  default = true,
      icon = "Interface\\Icons\\INV_Misc_Book_11", desc = "Drag-and-drop macro sequence builder with warnings." },
    { key = "helpers", cat = "bars",  addon = "UglyUI_Helpers",       name = "Class helpers",    default = true,
      icon = "Interface\\Icons\\Spell_Nature_StoneSkinTotem", desc = "Timers, trackers and reminders set up per spec (procs, target debuffs, ready alerts, cooldown HUD, totems, poisons), plus racials, interrupt and low health alerts." },
    { key = "fanfare", cat = "look",  addon = "UglyUI_Fanfare",       name = "Fanfare",          default = true,
      icon = "Interface\\Icons\\INV_Misc_Horn_01", desc = "Victory screens, level-up toasts, crit banners, combos and high scores." },
    { key = "chat", cat = "social",     addon = "UglyUI_Chat",          name = "Whisper windows",  data = "chat",     default = true,
      icon = "Interface\\Icons\\INV_Letter_15", desc = "Each whisper conversation in its own little chat window, with history." },
    { key = "hazards", cat = "combat",  addon = "UglyUI_Hazards",       name = "Hazard alarms",    data = "hazard",   default = true,
      icon = "Interface\\Icons\\Spell_Fire_Fire", desc = "Loud 'GET OUT!' warnings when you stand in bad stuff or take a big hit." },
    { key = "plates", cat = "frames",   addon = "UglyUI_Nameplates",    name = "Nameplates",       data = "plates",   default = true,
      icon = "Interface\\Icons\\Ability_Warrior_BattleShout", desc = "Themed health bars over enemies, quest mob icons and quest sparkles." },
    { key = "spot", cat = "combat",     addon = "UglyUI_Spotlight",     name = "Markers",          data = "spot",     default = true,
      icon = "Interface\\Icons\\Ability_Hunter_SniperShot", desc = "An arrow, outline or spotlight on your own character, a reticle over your target, and role marks on your group, so you can find everyone when the screen gets busy. /umark" },
    { key = "fct", cat = "combat",      addon = "UglyUI_CombatText",    name = "Combat text",      data = "fct",      default = true,
      icon = "Interface\\Icons\\Ability_Warrior_Revenge", desc = "Floating damage and heal numbers with Minimal / Basic / Extravagant presets." },
    { key = "arrow", cat = "map",    addon = "UglyUI_Waypoint",      name = "Waypoint arrow",   data = "arrow",    default = true,
      icon = "Interface\\Icons\\INV_Misc_Spyglass_02", desc = "A floating arrow that points at your map pin or the nearest quest." },
    { key = "quests", cat = "quests",   addon = "UglyUI_Quests",        name = "Quest tracker",    data = "quests",   default = true,
      icon = "Interface\\Icons\\INV_Misc_Book_08", desc = "A themed quest tracker instead of Blizzard's: click a quest to point the waypoint arrow at it, blue objective areas on the world map." },
    { key = "worldmap", cat = "map", addon = "UglyUI_WorldMap",      name = "World map",        data = "worldmap", default = true,
      icon = "Interface\\Icons\\INV_Misc_Map02", desc = "World map tweaks: size, move it, see-through while you walk, coordinates, a themed frame and a box to drop map pins." },
    { key = "buffs", cat = "frames", addon = "UglyUI_Buffs",         name = "Buffs",            data = "buffs",    default = true,
      icon = "Interface\\Icons\\Spell_Holy_WordFortitude", desc = "Bigger, easier to read buff and debuff icons with big timers, blinking before they run out, and your weapon imbues." },
    { key = "chatpane", cat = "social", addon = "UglyUI_ChatPane",   name = "Chat pane",        data = "chatpane", default = true,
      icon = "Interface\\Icons\\INV_Letter_02", desc = "Themed main chat: backdrop, tabs, input box, short channel names, timestamps, bigger text and a copy button." },
    { key = "losers", cat = "social", addon = "UglyUI_Losers",      name = "Total Losers",     data = "losers",   default = true,
      icon = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras", desc = "An ignore list that doubles down: right-click someone and mark them a Total Loser - ignored, chat hidden, their invites, trades and duels turned down, and a red tag in their tooltip and over their head. /loser" },
    { key = "cool",   cat = "social", addon = "UglyUI_Cool",        name = "Super Cool",       data = "cool",     default = true,
      icon = "Interface\\Icons\\INV_ValentinesCandy", desc = "The opposite of Total Losers: remember people who helped you out, friends list or not. Right-click someone to mark them, write down why, and get a heads-up when you run into them again. /cool" },
    { key = "summons", cat = "social", addon = "UglyUI_Summons",     name = "Ugly Summons",     data = "summons",  default = true,
      icon = "Interface\\Icons\\Spell_Shadow_Twilight", desc = "Find a Warlock who can summon you where you want to go: the place, the price and how long you'd travel yourself. Warlocks: open up, set a price (or free) and get a one-click Summon button. /usummon" },
    { key = "eats",    cat = "social", addon = "UglyUI_Eats",        name = "Ugly Eats",        data = "eats",     default = true,
      icon = "Interface\\Icons\\INV_Drink_18", desc = "Order conjured water and food from Mages near you. Mages: take orders at your price, with an arrow to each customer. /ueats" },
    { key = "services", cat = "social", addon = "UglyUI_Services",   name = "Ugly Services",    data = "services", default = true,
      icon = "Interface\\Icons\\Trade_LeatherWorking", desc = "Crafters, enchanters, healers for hire, portals, lockpicking, Water Walking... Find someone, or offer what you do. /uservices" },
    { key = "friends", cat = "social", addon = "UglyUI_Friends",     name = "Friends list",     data = "friends",  default = true,
      icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", desc = "The friends window in your theme: names in class colors, a readable level / class / zone line, online dots and an online count." },
    { key = "talents",  addon = "UglyUI_Talents",       name = "Talents", cat = "bags", data = "talents", default = true,
      icon = "Interface\\Icons\\Ability_Marksmanship", desc = "All three talent trees in one themed window, a planner to try builds before spending, and a glowing suggested next point from a popular leveling build or your own." },
    { key = "craft",    addon = "UglyUI_Crafting",      name = "Crafting helper", cat = "bags", data = "craft", default = true,
      icon = "Interface\\Icons\\Trade_LeatherWorking", desc = "Lazy profession leveling: picks the cheapest skill-up you can craft from your bags, with a one-click Craft button." },
    { key = "bags",     addon = "UglyUI_Bags",          name = "Bags", cat = "bags", data = "bags", default = true,
      icon = "Interface\\Icons\\INV_Misc_Bag_08", desc = "All your bags in one window with your bag slots on top (drag a new bag in to equip it), search, sort, gold on every character, and a 'bags almost full' warning." },
    { key = "treasurer", addon = "UglyUI_Treasurer",   name = "Treasurer", cat = "bags", data = "treasurer", default = true,
      icon = "Interface\\Icons\\INV_Misc_Coin_02", desc = "Money from your bags: auction prices for what you carry, what to auction vs vendor, one-click posting, and gray junk sold at vendors." },
    { key = "gear",     addon = "UglyUI_Gear",          name = "Gear & upgrades", cat = "bags", data = "gear", default = true,
      icon = "Interface\\Icons\\INV_Chest_Chain_05", desc = "Upgrade arrows on your bag items, an upgrade line in tooltips and the best quest reward picked out, scored with stat weights for your spec." },
    { key = "meter",    addon = "UglyUI_Meter",         name = "Damage meter", cat = "combat", data = "meter", default = true,
      icon = "Interface\\Icons\\Ability_DualWield", desc = "Damage, DPS, healing, HPS, damage taken, interrupts and dispels for you and your group, from the game's own fight totals." },
    { key = "goals",    addon = "UglyUI_Goals",         name = "Attunements", cat = "quests", under = "quests", data = "goals", default = true,
      icon = "Interface\\Icons\\INV_Misc_Book_09", desc = "Attunements and keys, your class's important quests and class mounts: done, in progress, or where they start. Plus the new zones and dungeons of WoW Forever, and when to go. /uattune, /uplaces" },
    { key = "gold",     addon = "UglyUI_Gold",          name = "Gold farming", cat = "bags", under = "treasurer", data = "gold", default = true, from = "goals",
      icon = "Interface\\Icons\\INV_Misc_Coin_01", desc = "Where to farm at your level, which dungeons pay best solo and in a group, and a savings bar for training and riding. /ugold" },
    { key = "mission",  addon = "UglyUI_Mission",       name = "Missions", cat = "quests", data = "mission", default = true,
      icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath", desc = "Pick one goal - a level, gold, quests, materials, flight points, a dungeon - and an overlay holds your hand until you hit it: GO TO this place FOR that, a goal bar, and breadcrumb dots on your maps. /umission" },
    { key = "xpfarm",   addon = "UglyUI_XPFarm",        name = "XP & focus", cat = "quests", data = "xpfarm", default = true,
      icon = "Interface\\Icons\\Spell_Holy_BlessingOfStrength", desc = "Quests all over the world? Focus on one zone and the tracker and arrow stick to it until it's done. Plus grind spots, dungeon quest XP and XP an hour. /uxp, /ufocus" },
    { key = "sidebars", addon = "UglyUI_Sidebars",      name = "Sidebars", cat = "bars", data = "sidebars", default = true,
      icon = "Interface\\Icons\\INV_Misc_Book_11", desc = "Up to three extra action bars that work with any bar layout: how many buttons, vertical or horizontal, size, spacing and where they go. Off until you turn one on." },
    { key = "rotation", addon = "UglyUI_Rotation",      name = "Rotation helper", cat = "bars", data = "rotation", default = true,
      icon = "Interface\\Icons\\INV_Misc_Book_07", desc = "What to press for your spec in each situation, what changes once you train, macros that write and update themselves, and one button that puts it all on your bars. /urot" },
    { key = "games",    addon = "UglyUI_Games",         name = "Games", cat = "look", data = "games", default = true,
      icon = "Interface\\Icons\\Spell_Fire_Volcano", desc = "Little games for raid breaks: Blackrock Lava Run and Teldrassil Treetops, starring your own character. /ugames" },
    { key = "panic",    addon = "UglyUI_Panic",         name = "PANIC bar", cat = "bars", data = "panic", default = true,
      icon = "Interface\\Icons\\INV_Misc_Bomb_04", desc = "A PANIC button in the corner that pops out a bar of emergency stuff: hearthstone, healthstone, potions..." },
    { key = "fish",     addon = "UglyUI_Fishing",       name = "Fishing", cat = "bags", data = "fish", default = true,
      icon = "Interface\\Icons\\Trade_Fishing", desc = "With a fishing pole on: double right-click to cast, a louder splash, auto loot, a lure timer with one-click lure, and a catch log for every zone. /ufish" },
    { key = "pets",     addon = "UglyUI_Pets",          name = "Ugly Pets", cat = "look", data = "pets", default = true,
      icon = "Interface\\Icons\\Ability_Hunter_BeastCall", desc = "A little pet that tags along behind you: Uggo, a corgi, a chonky cat, a baby dragon and more. It fades out while you swim, indoors and in fights. Pick one in /ugly > Pets. /upets" },
    { key = "uggo",     addon = "UggoAI",               name = "Uggo (helper bot)", cat = "bars", data = "uggo", default = true, optional = "Ugly Uggo AI",
      icon = "Interface\\Icons\\INV_Gizmo_02", desc = "A little helper robot: click What now? for the one thing to do next, type a question in plain words, and get a one-line tip the first time you meet something new. Separate download: Ugly Uggo AI on CurseForge. /uggo" },
}
-- categories for the Modules tab, in order
ns.MODULE_CATS = {
    { key = "bars",   name = "Action bars & class" },
    { key = "quests", name = "Quests & XP" },
    { key = "bags",   name = "Bags, gold & gear" },
    { key = "frames", name = "Unit frames & nameplates" },
    { key = "combat", name = "Combat info" },
    { key = "map",    name = "Map & arrow" },
    { key = "look",   name = "Look & fun" },
    { key = "social", name = "Social" },
}
local BY_KEY = {}
for _, m in ipairs(ns.MODULE_LIST) do BY_KEY[m.key] = m end
ns.MODULE_BY_KEY = BY_KEY

local function DB() return ns.GetDB() end
local LoadAddOnFn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
local IsLoadedFn  = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local EnableFn    = (C_AddOns and C_AddOns.EnableAddOn) or EnableAddOn
ns.needReload = false

-- settings table for a key, created if it isn't there yet (module not loaded)
function ns.Sub(key)
    local db = DB()
    if type(db[key]) ~= "table" then db[key] = {} end
    return db[key]
end
-- set "a.b.c" = v, creating tables on the way
function ns.SetPath(path, v)
    local t, last = DB(), nil
    for part in path:gmatch("[^%.]+") do
        if last then
            if type(t[last]) ~= "table" then t[last] = {} end
            t = t[last]
        end
        last = part
    end
    t[last] = v
end

function ns.ModuleLoaded(key)
    local m = BY_KEY[key]
    if not m then return false end
    local ok, loaded = pcall(IsLoadedFn, m.addon)
    return ok and loaded and true or false
end
function ns.ModuleOn(key)
    local db = DB()
    return db and db.modules and db.modules[key] and true or false
end

-- is a module's addon folder there at all? (optional ones like Uggo are their own download)
local GetInfoFn = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
function ns.AddonInstalled(name)
    if not GetInfoFn then return true end
    local ok, _, _, _, _, reason = pcall(GetInfoFn, name)
    return ok and reason ~= "MISSING" and true or false
end
function ns.UggoInstalled() return ns.AddonInstalled("UggoAI") end

local function TryLoad(m)
    if ns.ModuleLoaded(m.key) then return true end
    if m.optional and not ns.AddonInstalled(m.addon) then
        -- a separate download that isn't installed: say so once, not every login
        local db = DB()
        db.optionalNoted = type(db.optionalNoted) == "table" and db.optionalNoted or {}
        if not db.optionalNoted[m.key] then
            db.optionalNoted[m.key] = true
            P(("%s is a separate addon now: get |cffffd200%s|r on CurseForge to have him back."):format(m.name, m.optional))
        end
        return false
    end
    local ok, loaded, reason = pcall(LoadAddOnFn, m.addon)
    if ok and not loaded and reason == "DISABLED" and EnableFn then
        pcall(EnableFn, m.addon, UnitName("player"))
        pcall(EnableFn, m.addon)
        ok, loaded, reason = pcall(LoadAddOnFn, m.addon)
    end
    if ok and loaded then return true end
    local why = reason == "MISSING" and ("the " .. m.addon .. " folder is missing from Interface\\AddOns")
             or reason == "DISABLED" and "it's disabled in the AddOns list"
             or reason == "INTERFACE_VERSION" and "it's marked out of date - tick 'Load out of date AddOns'"
             or tostring(reason or "unknown reason")
    P(("couldn't load the %s module: %s."):format(m.name, why))
    return false
end

-- first run: start from what you already had turned on
-- a module you haven't decided on yet starts from its default (or from what you already had turned on)
local function Seed(db, m)
    local on = m.default
    local d = m.data and db[m.data]
    if type(d) == "table" and d.enabled ~= nil then
        on = d.enabled and true or false
    elseif m.data then
        ns.Sub(m.data).enabled = on   -- module loaded = feature showing
    end
    db.modules[m.key] = on
end

-- called by Core on PLAYER_LOGIN, before modules start
function ns.LoadModules()
    local db = DB()
    if type(db.modules) ~= "table" then db.modules = {} end
    -- once (1.5.9): the setup used to leave working features like the gear check, quests and bags off on the
    -- Minimal and Balanced looks. Turn those back on; the look only decides the visual and sound modules now.
    if not db.functionalOn and next(db.modules) ~= nil then
        local turned = {}
        for _, m in ipairs(ns.MODULE_LIST) do
            if m.default and db.modules[m.key] == false and not (ns.VISUAL_MODULES and ns.VISUAL_MODULES[m.key]) then
                db.modules[m.key] = true
                if m.data then ns.Sub(m.data).enabled = true end
                turned[#turned + 1] = m.name
            end
        end
        if #turned > 0 then
            C_Timer.After(8, function()
                P("turned on: " .. table.concat(turned, ", ") .. ". Switch any of them off in /ugly > Modules.")
            end)
        end
    end
    db.functionalOn = true
    for _, m in ipairs(ns.MODULE_LIST) do
        -- split off from a module you had switched off: stays off
        if m.from and db.modules[m.key] == nil and db.modules[m.from] == false then
            db.modules[m.key] = false
            if m.data then ns.Sub(m.data).enabled = false end
        end
        if db.modules[m.key] == nil then Seed(db, m) end
        if db.modules[m.key] then TryLoad(m) end
    end
end

-- switch a module on/off from the settings. On loads it right away; off needs a /reload to unload.
function ns.SetModule(key, on)
    local db, m = DB(), BY_KEY[key]
    if not m then return end
    if on and InCombatLockdown() and not ns.ModuleLoaded(key) then
        P("modules can't be loaded during combat - switch it on again after the fight.")
        if ns.RefreshConfig then ns.RefreshConfig() end
        return
    end
    db.modules = db.modules or {}
    db.modules[key] = on and true or false
    if m.data then ns.Sub(m.data).enabled = on and true or false end
    if on then
        if TryLoad(m) and ns.RefreshConfigTabs then ns.RefreshConfigTabs() end
    elseif ns.ModuleLoaded(key) then
        ns.needReload = true
    end
    ns.SafeApply()
end

function ns.LoadedModuleCount()
    local n = 0
    for _, m in ipairs(ns.MODULE_LIST) do if ns.ModuleLoaded(m.key) then n = n + 1 end end
    return n, #ns.MODULE_LIST
end

---------------------------------------------------------------------------
-- Sounds & announcer voice (settings live in db.fun, shared with the Fanfare module)
---------------------------------------------------------------------------
ns.RegisterModule({
    key = "fun",
    defaults = {
        voice  = { enabled = false, outdoors = "arena", dungeons = "monster", raids = "demon", hype = true, volume = 80, rate = 1, voice = 1,
                   crits = true, combos = true, finish = true, levelup = true, victory = true, highscore = true, comic = true, comicSize = 1 },
        sounds = { enabled = true, clicks = false, procs = true, warnings = false, crits = true,
                   levelup = true, victory = true, combos = true },
    },
})

local SND = ns.MEDIA .. "sounds\\"
local function F() local db = DB() return db and db.fun end

function ns.SfxEnabled(cat)
    local S = F() and F().sounds
    return S and S.enabled and (cat == nil or S[cat])
end

local lastSfx = {}
function ns.Sfx(name, cat)
    if not ns.SfxEnabled(cat) then return end
    local now = GetTime()
    if lastSfx[name] and now - lastSfx[name] < 0.08 then return end
    lastSfx[name] = now
    pcall(PlaySoundFile, SND .. name .. ".ogg", "Master")
end

local function Voices()
    if C_VoiceChat and C_VoiceChat.GetTtsVoices then
        local ok, v = pcall(C_VoiceChat.GetTtsVoices)
        if ok and type(v) == "table" then return v end
    end
    return {}
end
ns.TtsVoices = Voices

-- The announcer gets more worked up the longer you play: a point a minute, half a point a kill, one per combo call.
-- 1 = warming up, 2 = into it, 3 = lost it. Dungeons and raids start at 2. Kept over a /reload, back to zero when you log in.
local HYPE2, HYPE3 = 30, 90
local hypeSeen
local function HypeState()
    local d = _G.UglyUICharDB
    if not d then return { p = 0 } end
    if type(d.hype) ~= "table" then d.hype = { p = 0 } end
    return d.hype
end
local function Place()
    local _, kind
    if IsInInstance then _, kind = IsInInstance() end
    return kind == "raid" and "raids" or kind == "party" and "dungeons" or "outdoors"
end
function ns.HypeLevel()
    local V = F() and F().voice
    if not V or V.hype == false then return 2 end
    local p = HypeState().p or 0
    local l = p >= HYPE3 and 3 or p >= HYPE2 and 2 or 1
    return math.max(l, Place() ~= "outdoors" and 2 or 1)
end
function ns.Hype(n)
    local h = HypeState()
    h.p = (h.p or 0) + n
    local V = F() and F().voice
    local l = h.p >= HYPE3 and 3 or h.p >= HYPE2 and 2 or 1
    if hypeSeen and l > hypeSeen and V and V.enabled and V.hype ~= false and ns.Banner then
        ns.Banner(l == 3 and "THE CROWD GOES WILD" or "THE CROWD IS WARMING UP", 1, 0.5, 0.1, "the announcer just turned it up")
    end
    hypeSeen = l
end
do
    local ev, t = CreateFrame("Frame"), 0
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:SetScript("OnEvent", function(_, _, login) if login == true then HypeState().p = 0 hypeSeen = 1 end end)
    ev:SetScript("OnUpdate", function(_, dt)
        t = t + dt
        if t < 60 then return end
        t = 0
        if not (UnitIsAFK and ns.Truthy(UnitIsAFK("player"))) then ns.Hype(1) end
    end)
end

-- The recorded voices are an addon of their own, Ugly Announcer Pack: it hands over a function (line, voice, level) -> sound
-- file, or nil when it doesn't have that line. Without it, the robot does the talking.
-- One line at a time: a new one cuts the old one off, but crits only speak up when it's been quiet for a bit.
ns.ANNOUNCERS = { "arena", "monster", "demon", "robot" }
function ns.AnnouncerPack(find) ns.announcerFile = find end
local lastLine, lineHandle, lastKO = -99, nil, -99
local function Recorded(text, cat, who, test)
    if not ns.announcerFile then return false end
    local now, lv = GetTime(), test or ns.HypeLevel()
    local line = text:lower():gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
    local file = ns.announcerFile(line, who, lv)
    if not file then return false end
    if cat == "crits" and now - lastLine < (lv == 1 and 4 or lv == 2 and 2.5 or 1.5) and now >= lastLine then return true, true end
    if cat == "victory" and text ~= "Game over" and now - lastKO < 3 and now >= lastKO then return true, true end   -- the finisher said it better
    local ok, will, handle = pcall(PlaySoundFile, file, "Master")
    if not (ok and will) then return false end
    if lineHandle and StopSound then pcall(StopSound, lineHandle, 80) end
    lastLine, lineHandle = now, handle
    if cat == "finish" then lastKO = now end
    return true
end

-- the comic book bubble (Comic.lua). Leveling up already has its own window; the bubble is for when that's off.
local function Bubble(text, cat, test)
    local L = F().levelup
    if not ns.Comic or (cat == "levelup" and not test and L and L.enabled) then return end
    ns.Comic(text, cat, test or ns.HypeLevel())
end

-- what happened, for the Test button: "recorded", "robot", or why it stayed quiet
function ns.Say(text, cat, test, who)   -- test = how worked up (1-3), who = which voice
    local V = F() and F().voice
    if not V or not (V.enabled or test) or (cat and not V[cat]) then return "off" end
    if cat == "combos" then ns.Hype(1) end
    who = who or V[Place()] or "monster"
    if who ~= "robot" then
        local said, quiet = Recorded(text, cat, who, test)
        if said and not quiet then Bubble(text, cat, test) end
        if said then return "recorded" end
    end
    if not (C_VoiceChat and C_VoiceChat.SpeakText) then return "none" end
    local list = Voices()
    local v = list[V.voice] or list[1]
    if not v then return "novoice" end
    -- the game dropped the "where to play it" argument: id, text, speed, volume, over other speech
    local ok = pcall(C_VoiceChat.SpeakText, v.voiceID, text, V.rate, V.volume, true)
    if ok then Bubble(text, cat, test) end
    return ok and "robot" or "none"
end

---------------------------------------------------------------------------
-- Big center banner (crits, combos, level up, high score, alarms)
---------------------------------------------------------------------------
local banner = CreateFrame("Frame", "UglyUIBanner", UIParent)
banner:SetSize(600, 80)
banner:SetPoint("TOP", 0, -170)
banner:SetFrameStrata("HIGH")
banner:Hide()
banner.text = banner:CreateFontString(nil, "OVERLAY")
banner.text:SetPoint("CENTER")
banner.sub = banner:CreateFontString(nil, "OVERLAY")
banner.sub:SetPoint("TOP", banner.text, "BOTTOM", 0, -2)
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
banner.text:SetFont(font, 40, "THICKOUTLINE")
banner.sub:SetFont(font, 18, "OUTLINE")

function ns.Banner(text, r, g, b, sub)
    banner.text:SetText(text)
    banner.text:SetTextColor(r or 1, g or 0.85, b or 0.2)
    banner.sub:SetText(sub or "")
    local V = F() and F().voice
    local lv = V and V.enabled and ns.HypeLevel() or 2
    banner.big = lv == 3 and 1.3 or lv == 1 and 0.9 or 1   -- bigger when the announcer is worked up
    banner.t = 0
    banner:SetAlpha(1)
    banner:Show()
end
banner:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local t = self.t
    self:SetScale((t < 0.15 and (1.6 - t / 0.15 * 0.6) or 1) * (self.big or 1))
    if t > 1.1 then self:SetAlpha(math.max(0, 1 - (t - 1.1) / 0.5)) end
    if t > 1.6 then self:Hide() end
end)

---------------------------------------------------------------------------
-- Theme art lookups (used by the screen-edge art and the XP bar)
---------------------------------------------------------------------------
ns.VIEWPORT_STYLES = { "glow", "line", "both" }
ns.VIEWPORT_COLORS = { "border", "class", "cyan", "purple", "shaman", "gold", "red", "green",
                       "nature", "fire", "ice", "shadow", "light", "beige", "neon", "console", "lavender", "money", "puke", "xmas", "rose", "pastel", "usa", "pumpkin", "clover", "harvest", "white" }
ns.EDGE_ART = { "none", "lightning", "nature", "fire", "ice", "shadow", "light", "neon", "console", "market", "ugly",
                "xmas", "vday", "patrick", "easter", "july", "halloween", "harvest" }
-- art with its own colors baked in (drawn as is, not tinted with your color)
local BAKED = { neon = true, console = true, market = true, ugly = true,
                xmas = true, vday = true, patrick = true, easter = true, july = true, halloween = true, harvest = true }

local ONE_V = { Xmas = true, Vday = true, Easter = true, July = true, Halloween = true, Patrick = true, Harvest = true }

-- texture paths for an art style: strip(variant, vertical), corner
function ns.ArtTexture(art, variant, vertical)
    if art == "lightning" then
        return ns.MEDIA .. (vertical and "BoltV" or "BoltH") .. (((variant - 1) % 3) + 1) .. ".tga"
    end
    local name = art:gsub("^%l", string.upper)
    -- these themes' two vertical strips were identical, so only V1 ships
    if vertical and ONE_V[name] then variant = 1 end
    return ns.MEDIA .. "Edge" .. name .. (vertical and "V" or "H") .. (((variant - 1) % 2) + 1) .. ".tga"
end
function ns.ArtCorner(art)
    if art == "lightning" then return ns.MEDIA .. "BoltCorner.tga" end
    return ns.MEDIA .. "Edge" .. art:gsub("^%l", string.upper) .. "Corner.tga"
end
function ns.ArtBlend(art) return (art == "shadow" or (BAKED[art] and art ~= "neon")) and "BLEND" or "ADD" end
-- neon and console art carry their own colors instead of being tinted
function ns.ArtBaked(art) return BAKED[art] or false end

local _, CLASS = UnitClass("player")
ns.HELPER_CLASS = CLASS

---------------------------------------------------------------------------
-- Skinning Blizzard windows (profession window etc.): our backdrop, inner borders tinted in your color
---------------------------------------------------------------------------
local skinFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

function ns.TintTree(frame, r, g, b, depth, skip)
    depth = depth or 1
    if depth > 4 or type(frame) ~= "table" or not frame.GetChildren or frame == skip then return end
    local nine = frame.NineSlice
    if type(nine) == "table" and nine.GetRegions then
        for _, rg in ipairs({ nine:GetRegions() }) do if rg.SetVertexColor then rg:SetVertexColor(r, g, b) end end
    end
    local bgTex = frame.Background or frame.Bg
    if type(bgTex) == "table" and bgTex.SetVertexColor and bgTex.GetObjectType and bgTex:GetObjectType() == "Texture" then
        bgTex:SetVertexColor(0.28, 0.28, 0.33)
    end
    for _, c in ipairs({ frame:GetChildren() }) do ns.TintTree(c, r, g, b, depth + 1, skip) end
end

-- f.uglySkin holds our pieces; call again any time to recolor. skip = a frame of ours not to tint
function ns.SkinWindow(f, skip)
    if type(f) ~= "table" or not f.CreateTexture then return end
    local r, g, b = ns.BorderRGB()
    local s = f.uglySkin
    if not s then
        s = {}
        f.uglySkin = s
        s.glow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        s.glow:SetTexture(ns.SOFT)
        s.glow:SetBlendMode("ADD")
        s.glow:SetPoint("TOPLEFT", -40, 40)
        s.glow:SetPoint("BOTTOMRIGHT", 40, -40)
        s.edge = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        s.edge:SetAllPoints()
        s.bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
        s.bg:SetPoint("TOPLEFT", 2, -2)
        s.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        s.head = f:CreateTexture(nil, "BACKGROUND", nil, -5)
        s.head:SetPoint("TOPLEFT", 2, -2)
        s.head:SetPoint("TOPRIGHT", -2, -2)
        s.head:SetHeight(22)
        s.line = f:CreateTexture(nil, "BACKGROUND", nil, -4)
        s.line:SetPoint("TOPLEFT", s.head, "BOTTOMLEFT")
        s.line:SetPoint("TOPRIGHT", s.head, "BOTTOMRIGHT")
        s.line:SetHeight(1)
        for _, t in pairs(s) do t.ugly = true end
        for _, k in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "PortraitContainer", "portrait" }) do
            local o = f[k]
            if type(o) == "table" and o.SetAlpha then o:SetAlpha(0) end
        end
        if type(f.TitleContainer) == "table" and f.TitleContainer.GetRegions then
            for _, rg in ipairs({ f.TitleContainer:GetRegions() }) do if rg:GetObjectType() == "Texture" then rg:SetAlpha(0) end end
        end
        for _, rg in ipairs({ f:GetRegions() }) do
            if rg:GetObjectType() == "Texture" and not rg.ugly and rg:GetDrawLayer() ~= "OVERLAY" then rg:SetAlpha(0) end
        end
    end
    s.glow:SetVertexColor(r, g, b, 0.15)
    s.edge:SetColorTexture(r, g, b, 0.9)
    s.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    s.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    s.line:SetColorTexture(r, g, b, 0.9)
    for _, c in ipairs({ f:GetChildren() }) do if c ~= skip then ns.TintTree(c, r * 0.8, g * 0.8, b * 0.8, 1, skip) end end
end

-- a Blizzard tab in our look: dark plate, colored line on the active one
function ns.StyleTab(t, active)
    if type(t) ~= "table" or not t.CreateTexture then return end
    local r, g, b = ns.BorderRGB()
    if not t.uglyLine then
        t.uglyLine = t:CreateTexture(nil, "OVERLAY")
        t.uglyLine:SetPoint("TOPLEFT", 8, -2)
        t.uglyLine:SetPoint("TOPRIGHT", -8, -2)
        t.uglyLine:SetHeight(2)
        t.uglyBg = t:CreateTexture(nil, "BACKGROUND", nil, -8)
        t.uglyBg:SetPoint("TOPLEFT", 4, 0)
        t.uglyBg:SetPoint("BOTTOMRIGHT", -4, 4)
        t.uglyLine.ugly, t.uglyBg.ugly = true, true
    end
    for _, rg in ipairs({ t:GetRegions() }) do
        if rg:GetObjectType() == "Texture" and not rg.ugly then rg:SetAlpha(0) end
    end
    t.uglyLine:SetColorTexture(r, g, b, 1)
    t.uglyLine:SetShown(active and true or false)
    t.uglyBg:SetColorTexture(0.03, 0.03, 0.05, active and 0.97 or 0.85)
    local fs = t.Text
    if type(fs) ~= "table" then fs = t.GetFontString and t:GetFontString() end
    if type(fs) == "table" and fs.SetFont then
        fs:SetFont(skinFont, 11, "OUTLINE")
        if active then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.6, 0.6, 0.65) end
    end
end

-- our own tab, in the same look: returns a button with :SetActive(on)
function ns.MakeTab(parent, name, label, icon, w)
    local tab = CreateFrame("Button", name, parent)
    tab:SetSize(w or 118, 32)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetPoint("TOPLEFT", 4, 0)
    tab.bg:SetPoint("BOTTOMRIGHT", -4, 4)
    tab.line = tab:CreateTexture(nil, "OVERLAY")
    tab.line:SetPoint("TOPLEFT", 8, -2)
    tab.line:SetPoint("TOPRIGHT", -8, -2)
    tab.line:SetHeight(2)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetTexture(icon)
    tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.icon:SetSize(16, 16)
    tab.icon:SetPoint("LEFT", 12, 2)
    tab.text = tab:CreateFontString(nil, "OVERLAY")
    tab.text:SetFont(skinFont, 11, "OUTLINE")
    tab.text:SetPoint("LEFT", tab.icon, "RIGHT", 5, 0)
    tab.text:SetText(label)
    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, 0)
    hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetColorTexture(1, 1, 1, 0.08)
    function tab:SetActive(on)
        local r, g, b = ns.BorderRGB()
        self.bg:SetColorTexture(0.03, 0.03, 0.05, on and 0.97 or 0.85)
        self.line:SetColorTexture(r, g, b, 1)
        self.line:SetShown(on and true or false)
        self.text:SetTextColor(on and 1 or 0.75, on and 0.85 or 0.75, on and 0.3 or 0.7)
    end
    tab:SetActive(false)
    return tab
end

---------------------------------------------------------------------------
-- Resize grips: a drag corner (bottom-right) on UglyUI's windows and panels AND Blizzard's (character, spellbook,
-- vendor, quest log, map...). Dragging it makes the whole panel bigger or smaller (scale, so nothing inside has to
-- re-lay itself out); right-click it for normal size. Sizes are saved per panel in db.panelScale.
-- Our own panels: a module's own scale setting still works - ours multiplies it.
-- Blizzard's panels: nothing is written into Blizzard's frames (that can taint them); we keep our notes in a
-- table of our own, only add a child button, and only change sizes out of combat.
-- Turn the corners off: /ugly > General > "Resize grips on windows".
---------------------------------------------------------------------------
local GRIP_PANELS = {
    "UglyUIConfig", "UglyUIBags", "UglyUIUggo", "UglyUIUggoLink", "UglyUIQuests", "UglyUITalents",
    "UglyUITreasurer", "UglyUITreasurerVendor", "UglyUITreasurerMail", "UglyUIMailGold",
    "UglyUICraftHelper", "UglyUICraftLeftovers", "UglyUIFishing", "UglyUIGames", "UglyUIGoalsFrame", "UglyUIGoldFrame", "UglyUIXPFrame", "UglyUIMissionPick",
    "UglyUIBoard", "UglyUIRotation", "UglyUIMeter", "UglyUILoserList", "UglyUILeetFrame", "UglyUIGroupRadar",
    "UglyUIAdvertise", "UglyUIGearCheck", "UglyUIQuickAccess", "UglyUIChatCopy", "UglyUIWhatsNew", "UglyUIWelcome",
}
-- Blizzard windows (whichever this client has; the ones that load later are picked up when they appear)
local BLIZZ_PANELS = {
    "CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame", "PlayerTalentFrame", "TalentFrame", "ClassTalentFrame",
    "QuestLogFrame", "QuestFrame", "GossipFrame", "MerchantFrame", "ClassTrainerFrame", "TradeSkillFrame", "CraftFrame",
    "ProfessionsFrame", "MailFrame", "OpenMailFrame", "BankFrame", "AuctionFrame", "AuctionHouseFrame",
    "FriendsFrame", "GuildFrame", "CommunitiesFrame", "LFGParentFrame", "PVEFrame", "PVPFrame", "PVPParentFrame",
    "HonorFrame", "BattlefieldFrame", "TradeFrame", "TaxiFrame", "FlightMapFrame", "LootFrame", "DressUpFrame",
    "InspectFrame", "MacroFrame", "KeyBindingFrame", "SettingsPanel", "GameMenuFrame", "HelpFrame",
    "CollectionsJournal", "AchievementFrame", "EncounterJournal", "PetStableFrame", "StableFrame", "ItemTextFrame",
    "TabardFrame", "GuildRegistrarFrame", "PetitionFrame", "ItemSocketingFrame", "WorldMapFrame",
    "ChannelFrame", "TimeManagerFrame", "CalendarFrame", "ReputationFrame", "TokenFrame",
}
-- Blizzard windows UglyUI already has a size setting for: the corner drives that setting instead
local GRIP_PATH = { WorldMapFrame = "worldmap.scale" }
local GRIP_MIN, GRIP_MAX = 0.5, 2
local grips = {}   -- [name] = { f = frame, g = grip button, blizz = true/nil, base = module's own scale }

local function GripDB() local d = ns.GetDB and ns.GetDB() if d then d.panelScale = d.panelScale or {} end return d end
local function GetPath(d, path)
    local t = d
    for k in path:gmatch("[^%.]+") do if type(t) ~= "table" then return end t = t[k] end
    return t
end
local function Factor(name)
    local d = GripDB()
    if not d then return 1 end
    local v
    if GRIP_PATH[name] then v = GetPath(d, GRIP_PATH[name]) else v = d.panelScale[name] end
    return (type(v) == "number" and v >= GRIP_MIN and v <= GRIP_MAX) and v or 1
end
local function SetFactor(name, v)
    local d = GripDB()
    if not d then return end
    if GRIP_PATH[name] then
        if ns.SetPath then ns.SetPath(GRIP_PATH[name], v or 1) end
    else
        d.panelScale[name] = v
    end
end

local function CanScale(f) return not (InCombatLockdown() and f:IsProtected()) end
local function ApplyFactor(name)
    local G = grips[name]
    if not G or not CanScale(G.f) then return end
    if G.blizz then
        -- never touch a Blizzard window you haven't resized (other addons may size it)
        if Factor(name) == 1 and not G.touched then return end
        local v = Factor(name)
        if name == "WorldMapFrame" and ns.WorldMapFit then v = ns.WorldMapFit(v) end
        G.f:SetScale(v)
    else G.raw(G.f, (G.base or 1) * Factor(name)) end
end

-- Blizzard windows: drag them by the title bar (top 28 px). Where you put one is saved and put back whenever the
-- game opens or re-arranges its windows. Never in combat. The world map has its own mover (World map page).
local NO_DRAG = { WorldMapFrame = true }
local function DragOK() local d = GripDB() return d and d.dragBlizz ~= false end
local function RestorePos(name)
    local G = grips[name]
    local d = GripDB()
    local pos = d and d.panelPos and d.panelPos[name]
    if not (G and G.blizz and pos and DragOK() and G.f:IsShown()) or G.moving or not CanScale(G.f) then return end
    G.f:ClearAllPoints()
    G.f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
end
local function SetupDrag(name, G)
    local f = G.f
    if NO_DRAG[name] or not f.RegisterForDrag or not f.StartMoving then return end
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:HookScript("OnDragStart", function(self)
        if not DragOK() or not CanScale(self) then return end
        local top = self:GetTop()
        local _, cy = GetCursorPosition()
        cy = cy / self:GetEffectiveScale()
        if not top or top - cy > 28 then return end   -- only the title bar
        G.moving = true
        self:StartMoving()
    end)
    f:HookScript("OnDragStop", function(self)
        if not G.moving then return end
        G.moving = false
        self:StopMovingOrSizing()
        if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end   -- we keep the spot, not the game's layout cache
        local p, _, rp, x, y = self:GetPoint(1)
        local d = GripDB()
        if d and p then d.panelPos = d.panelPos or {} d.panelPos[name] = { p, rp, x, y } end
    end)
    f:HookScript("OnShow", function() C_Timer.After(0, function() RestorePos(name) end) end)
end
-- the game re-arranges its side-by-side windows whenever one opens or closes: put the moved ones back after it
if type(UpdateUIPanelPositions) == "function" then
    hooksecurefunc("UpdateUIPanelPositions", function()
        for name, G in pairs(grips) do if G.blizz then RestorePos(name) end end
    end)
end

local function SetupGrip(name, blizz)
    local f = _G[name]
    if grips[name] or type(f) ~= "table" or type(f.SetScale) ~= "function" or not f.CreateTexture then return end
    if blizz and InCombatLockdown() then return end   -- try again after the fight
    local G = { f = f, blizz = blizz }
    grips[name] = G
    if not blizz then
        -- the module keeps calling SetScale with its own setting: treat that as the base and add our factor on top
        G.raw, G.base = f.SetScale, f:GetScale()
        f.SetScale = function(self, sc)
            G.base = sc
            if CanScale(self) then G.raw(self, sc * Factor(name)) end
        end
    else
        -- Blizzard can re-show a window with its old size: put ours back when it opens
        f:HookScript("OnShow", function() ApplyFactor(name) end)
        pcall(SetupDrag, name, G)
    end
    local g = CreateFrame("Button", nil, f)
    G.g = g
    g:SetSize(16, 16)
    g:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    g:SetFrameStrata(f:GetFrameStrata())
    g:SetFrameLevel(f:GetFrameLevel() + 30)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:RegisterForClicks("RightButtonUp")
    local drag
    g:SetScript("OnMouseDown", function(self, btn)
        if btn ~= "LeftButton" then return end
        if not CanScale(f) then ns.P("can't resize that window in combat.") return end
        local x, y = GetCursorPosition()
        drag = { x = x, y = y, f0 = Factor(name), w = math.max(80, f:GetWidth() * f:GetEffectiveScale()) }
        self:SetScript("OnUpdate", function()
            if not drag or not CanScale(f) then self:SetScript("OnUpdate", nil) return end
            local cx, cy = GetCursorPosition()
            -- right and down = bigger, left and up = smaller
            local v = drag.f0 * (1 + ((cx - drag.x) + (drag.y - cy)) / (2 * drag.w))
            v = math.floor(math.max(GRIP_MIN, math.min(GRIP_MAX, v)) * 100 + 0.5) / 100
            if v ~= Factor(name) then G.touched = true SetFactor(name, v) ApplyFactor(name) end
        end)
    end)
    g:SetScript("OnMouseUp", function(self) drag = nil self:SetScript("OnUpdate", nil) end)
    g:SetScript("OnClick", function()
        G.touched = true
        SetFactor(name, nil)
        ApplyFactor(name)
    end)
    g:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Resize")
        GameTooltip:AddLine(("Drag to make this window bigger or smaller (now %d%%). Right-click: normal size."):format(Factor(name) * 100), 1, 1, 1, true)
        GameTooltip:AddLine("Hide these corners: /ugly > General > Resize grips on windows", 0.7, 0.7, 0.75, true)
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local d = GripDB()
    g:SetShown(not d or d.resizeGrips ~= false)
    ApplyFactor(name)   -- (Blizzard's windows stay as they are until you resize them)
end

-- show / hide the corners and re-apply sizes (settings change, profile switch, "Reset positions & size")
function ns.ApplyPanelGrips()
    local d = GripDB()
    for name, G in pairs(grips) do
        if G.g then G.g:SetShown(not d or d.resizeGrips ~= false) end
        ApplyFactor(name)
        RestorePos(name)
    end
end

-- many panels are made only when first opened (or by an addon that loads later): look for them now and then
local gripScan = CreateFrame("Frame")
gripScan.t = 0
gripScan:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    if self.t < 2 then return end
    self.t = 0
    local d = ns.GetDB and ns.GetDB()
    if not d then return end
    for _, name in ipairs(GRIP_PANELS) do if not grips[name] then pcall(SetupGrip, name, false) end end
    for _, name in ipairs(BLIZZ_PANELS) do if not grips[name] then pcall(SetupGrip, name, true) end end
    -- keep the corners in step with the setting even if it was changed somewhere we don't hear about
    local want = d.resizeGrips ~= false
    if self.want ~= want then self.want = want ns.ApplyPanelGrips() end
end)

---------------------------------------------------------------------------
-- Dungeon and raid entrances (WoW Forever, Dec 2026): name, zone, x, y, levels, kind, words players use, a short note.
-- Used by the world map's swirl markers (WorldMap.lua) and by Uggo ("where is Deadmines?").
-- Coordinates are about where the door is, from community entrance lists (almostgaming.com/forever, Warcraft Tavern,
-- Icy Veins) plus the few the Forever client marks itself; classic ones from the old entrance spots.
---------------------------------------------------------------------------
ns.DUNGEON_ENTRANCES = {
    { "Ragefire Chasm", "Orgrimmar", 52.0, 49.0, 13, 18, "dungeon", "ragefire rfc", "In the Cleft of Shadow." },
    { "Hall of Thanes", "Ironforge", 43.0, 53.5, 13, 18, "dungeon", "hall of thanes thanes", "Inside Ironforge, under the High Seat." },
    { "Ruins of Lordaeron", "Tirisfal Glades", 65.0, 70.0, 15, 20, "dungeon", "ruins of lordaeron lordaeron ruins", "In the ruined city above the Undercity." },
    { "The Deadmines", "Westfall", 42.5, 71.5, 16, 24, "dungeon", "deadmines dead mines vancleef van cleef", "Moonbrook: into the big house, down the stairs and follow the mine tunnel." },
    { "Wailing Caverns", "The Barrens", 46.0, 36.3, 17, 25, "dungeon", "wailing caverns wc", "The cave mouth is in the cliff above the oasis - take the path up." },
    { "Shadowfang Keep", "Silverpine Forest", 44.8, 67.8, 18, 28, "dungeon", "shadowfang sfk", "The castle above Pyrewood village." },
    { "Blackfathom Deeps", "Ashenvale", 14.2, 13.9, 22, 30, "dungeon", "blackfathom bfd", "Zoram Strand coast, partly underwater by the temple ruins." },
    { "The Stockade", "Stormwind City", 51.0, 68.0, 24, 30, "dungeon", "stockade stockades stocks", "Inside Stormwind, by the canal." },
    { "Razorfen Kraul", "The Barrens", 42.5, 89.0, 24, 32, "dungeon", "razorfen kraul rfk kraul", "Big bramble entrance at the south-west edge of the Barrens." },
    { "Excavation Site", "Wetlands", 47.9, 56.4, 24, 29, "dungeon", "excavation site excavation dig site", "Above Whelgar's Excavation Site." },
    { "Gnomeregan", "Dun Morogh", 30.5, 36.5, 25, 34, "dungeon", "gnomeregan gnomer", "Go in the big gnome city door and follow the tunnel to the portal." },
    { "Scarlet Monastery", "Tirisfal Glades", 83.0, 33.0, 26, 45, "dungeon", "scarlet monastery sm graveyard library armory cathedral", "Four wings: Graveyard, Library, Armory, Cathedral." },
    { "City of Dalaran", "Alterac Mountains", 8.0, 61.2, 28, 33, "dungeon", "dalaran", "One Dalaran Sewer Key opens the gate for the whole group." },
    { "Razorfen Downs", "The Barrens", 50.0, 92.5, 34, 44, "dungeon", "razorfen downs rfd downs", "Southern edge of the Barrens, by the Great Lift." },
    { "Uldaman", "Badlands", 43.5, 11.5, 35, 45, "dungeon", "uldaman uld", "Cave in the northern mountains of the Badlands." },
    { "The Drowned City", "Stranglethorn Vale", 21.4, 27.9, 35, 40, "dungeon", "drowned city drowned", "Underwater at Sunken Hollow, west of Grom'gol - dive down." },
    { "Krol'dok Stronghold", "Riverglades", 37.5, 37.4, 40, 45, "dungeon", "krol'dok kroldok krol dok", "The cave west of the fortress gates." },
    { "Zul'Farrak", "Tanaris", 39.0, 20.5, 42, 50, "dungeon", "zul'farrak zulfarrak zul farrak zf", "Troll city in north-west Tanaris." },
    { "Maraudon", "Desolace", 29.2, 62.5, 42, 52, "dungeon", "maraudon mara", "Down in the centaur valley in western Desolace." },
    { "Sunken Temple", "Swamp of Sorrows", 69.6, 53.4, 45, 55, "dungeon", "sunken temple atal'hakkar atalhakkar temple of atal st", "In the Pool of Tears - swim down to the temple." },
    { "Blackrock Mountain", "Searing Gorge", 35.0, 84.5, 48, 60, "hub", "blackrock depths brd blackrock spire lbrs ubrs blackrock mountain brm",
      "Blackrock Depths (48-58) at the bottom, Lower and Upper Blackrock Spire (53-60) at the top." },
    { "Blackrock Mountain", "Burning Steppes", 29.4, 38.3, 48, 60, "hub", "", "Blackrock Depths (48-58) at the bottom, Lower and Upper Blackrock Spire (53-60) at the top." },
    { "Alcaz Prison", "Dustwallow Marsh", 75.3, 14.1, 48, 53, "dungeon", "alcaz prison alcaz", "In the keep's basement on Alcaz Island - swim over." },
    { "Dire Maul", "Feralas", 59.0, 43.3, 54, 60, "dungeon", "dire maul dm east dm west dm north", "Ruined elf city in the middle of Feralas: East, West and North wings." },
    { "Stratholme", "Eastern Plaguelands", 31.3, 15.7, 55, 60, "dungeon", "stratholme strat", "Main gate. The service gate (undead side) is further east." },
    { "Stratholme service gate", "Eastern Plaguelands", 47.9, 23.9, 55, 60, "dungeon", "", "The undead side of Stratholme." },
    { "Blackmaw Hold", "Azshara", 39.0, 33.1, 55, 60, "dungeon", "blackmaw hold blackmaw", "Furbolg hold in northern Azshara. Also a way into the Barrow Deeps raid." },
    { "Scholomance", "Western Plaguelands", 69.8, 74.5, 57, 60, "dungeon", "scholomance scholo", "On Caer Darrow island - wade across. Needs the Skeleton Key." },
    { "Shaper's Terrace", "Un'Goro Crater", 48.1, 6.1, 58, 60, "dungeon", "shaper's terrace shapers terrace shaper terrace", "Hill above Marshal's Refuge. Bring the power crystals from around Un'Goro." },
    { "Onyxia's Lair", "Dustwallow Marsh", 52.6, 76.8, 60, 60, "raid", "onyxia ony onyxia's lair", "40-player raid in the Wyrmbog. Everyone needs the Drakefire Amulet." },
    { "Barrow Deeps", "Mount Hyjal", 68.9, 62.5, 60, 60, "raid", "barrow deeps barrow", "10-player raid. Other ways in: Winterspring, and from inside Blackmaw Hold." },
    { "Hyjal Summit", "Mount Hyjal", 89.0, 32.0, 60, 60, "raid", "hyjal summit", "20-player raid near the Summit of Eternity. No attunement." },
}

-- a zone's map id from its name (cached; looks through the game's maps once per name)
local zoneIds = {}
function ns.ZoneMapID(name)
    if not name then return end
    if zoneIds[name] ~= nil then return zoneIds[name] or nil end
    local function Plain(s) return (s:lower():gsub("[^%a]", ""):gsub("^the", "")) end
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone
    for m = 1, 3000 do   -- one look through all maps remembers every zone, not just this one
        local i = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
        if i and i.name and not zoneIds[i.name] and (not ZONE or i.mapType == ZONE or i.mapType == (Enum.UIMapType.City or -1)) then zoneIds[i.name] = m end
    end
    if not zoneIds[name] then   -- "The Riverglades" / "Riverglades", "Shen'dralas" / "Shen'Dralas"
        local want, hit = Plain(name), nil
        for n, m in pairs(zoneIds) do if m and Plain(n) == want then hit = m end end
        zoneIds[name] = hit
    end
    zoneIds[name] = zoneIds[name] or false
    return zoneIds[name] or nil
end

-- drop a map pin on an entrance and point the waypoint arrow at it; true when it worked
-- The City of Dalaran's sewer key: what to do next for your character. Alliance start in Southshore, Horde in
-- Tarren Mill; both end at the Image of Archmage Modera by the sewer gate, who hands over the key with
-- "Heart of Disruption". Returns { have = true/nil, text =, who =, pin = { name, zone, x, y } }.
local DALARAN = { key = 277507, heart = { 92458, 96984 } }
function ns.DalaranStep()
    local function log(id)
        local ok, i = pcall(function() return C_QuestLog.GetLogIndexForQuestID(id) end)
        return ok and i ~= nil and i > 0
    end
    local function done(id)
        local ok, v = pcall(function() return C_QuestLog.IsQuestFlaggedCompleted(id) end)
        return ok and v and true or false
    end
    local modera = { "Image of Archmage Modera", "Silverpine Forest", 68.6, 45.2 }
    local have = false
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(count, DALARAN.key, true)
    if ok and (tonumber(n) or 0) > 0 then have = true end
    for _, id in ipairs(DALARAN.heart) do if log(id) then have = true end end
    if have then
        return { have = true, who = "the sewer gate", pin = modera,
            text = "You have the Dalaran Sewer Key! The gate is by the Image of Archmage Modera, on the lake shore at Dalaran's northwest wall." }
    end
    local gate = "the Image of Archmage Modera by the sewer gate at Dalaran's northwest wall (Silverpine Forest 68.6, 45.2) and take Heart of Disruption. She gives you the key with it"
    local from = (UnitLevel("player") or 1) < 30 and " The first quest needs level 30." or ""
    if UnitFactionGroup("player") == "Horde" then
        if log(92434) or done(92434) then return { who = "Modera", pin = modera, text = "Next: talk to " .. gate .. "." } end
        return { who = "the quest giver", pin = { "Magus Wordeen Voidglare", "Hillsbrad Foothills", 61.6, 20.9 },
            text = "Start with Magus Wordeen Voidglare in Tarren Mill (Hillsbrad Foothills 61.6, 20.9): do Prison Break In, Key to the City, "
                .. "Dalaran Patrols, then Blood in the Streets. After that talk to " .. gate .. "." .. from }
    end
    if log(92432) or done(92432) then return { who = "Modera", pin = modera, text = "Next: talk to " .. gate .. "." } end
    return { who = "the quest giver", pin = { "Emissary Jacques", "Hillsbrad Foothills", 48.3, 60.1 },
        text = "Start with Emissary Jacques in the Southshore town hall (Hillsbrad Foothills 48.3, 60.1) and take An Alarming Request. Then talk to "
            .. gate .. "." .. from }
end

function ns.PinDungeon(e)
    local m = e and ns.ZoneMapID(e[2])
    if not (m and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(m, e[3] / 100, e[4] / 100))
    if not ok then return false end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    if ns.ArrowSetQuest then pcall(ns.ArrowSetQuest, nil) end
    if ns.ArrowPointPin then pcall(ns.ArrowPointPin) end
    return true
end

-- The last bag you carry. The reagent bag has a slot of its own after the four normal ones, so counting to 4 misses it.
function ns.LastBag()
    local normal = NUM_BAG_SLOTS or 4
    local last = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, normal + (NUM_REAGENTBAG_SLOTS or 0))
    local reagent = CharacterReagentBag0Slot and Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent then last = math.max(last, reagent) end
    return last
end

-- Players are "First Surname" in WoW Forever. UnitName gives the two apart, chat gives "First Surname" or "First-Surname",
-- sometimes with a realm behind it. PersonName = how to show it, PersonKey = the same key for all of them.
function ns.PersonName(name, surname)
    name, surname = ns.Known(name), ns.Known(surname)
    if type(name) ~= "string" then return end
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if type(surname) == "string" and surname ~= "" and not name:find("[%s%-]") then name = name .. " " .. surname end
    local t = {}
    for w in name:gmatch("[^%s%-]+") do t[#t + 1] = w end
    if t[1] then return t[2] and t[1] .. " " .. t[2] or t[1] end
end
function ns.PersonKey(name, surname) local n = ns.PersonName(name, surname) return n and n:lower() end

-- Things you work with and shouldn't sell: mining picks, skinning knives, hammers, spanners, enchanting rods, fishing poles.
-- "Leave my tools alone" in the Treasurer settings turns it off.
local TOOL_IDS = { [2901] = true, [7005] = true, [5956] = true, [6219] = true, [10498] = true, [6948] = true, [4471] = true, [9149] = true,
                   [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, [12709] = true, [5060] = true, [20815] = true,
                   [6256] = true, [6365] = true, [6366] = true, [6367] = true, [12225] = true, [19022] = true, [19970] = true }
local TOOL_WORDS = { "skinning knife", "mining pick", "blacksmith hammer", "blacksmith's hammer", "arclight spanner", "micro%-adjustor", "fishing pole",
                     "army knife", "philosopher's stone", "^runed .+ rod$" }
local toolSeen = {}
function ns.IsTool(id)   -- a tool that's not for sale
    local db = ns.GetDB()
    if db and type(db.treasurer) == "table" and db.treasurer.keepTools == false then return id == 6948 end
    return ns.IsToolItem(id)
end
function ns.IsToolItem(id)   -- a tool, whatever that setting says
    if not id then return false end
    if TOOL_IDS[id] then return true end
    if toolSeen[id] ~= nil then return toolSeen[id] end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, _, _, _, _, _, _, _, _, _, _, class, sub = info(id)
    if not name then return false end   -- not loaded yet: ask again next time
    local yes = class == 19 or (class == 2 and sub == 20)   -- profession gear, fishing poles
    name = name:lower()
    for _, w in ipairs(TOOL_WORDS) do if name:find(w) then yes = true end end
    toolSeen[id] = yes
    return yes
end

-- WoW Forever stopped telling addons the realm's name (Nov 20 2026), so "Name-Realm" became "Name-" and everything saved
-- per character started over. Once per character: move the old entry to the new name. What's newer wins, high scores keep
-- the best. Two old characters with the same name on different realms are left alone: no telling whose is whose.
local function Empty(v) return v == nil or (type(v) == "table" and next(v) == nil) end
local function Keep(new, old) if Empty(new) then return old end return new end
local function Best(new, old)
    if type(new) ~= "table" or type(old) ~= "table" then return Keep(new, old) end
    local function N(v) return tonumber(v) or 0 end
    new.score, new.combo = math.max(N(new.score), N(old.score)), math.max(N(new.combo), N(old.combo))
    new.deaths = N(new.deaths) + N(old.deaths)
    return new
end
local function Newest(new, old)
    if type(new) ~= "table" or type(old) ~= "table" then return Keep(new, old) end
    return (old.t or 0) > (new.t or 0) and old or new
end
local PER_CHAR = {
    { Newest, "bags", "alts" }, { Best, "highscores" }, { Keep, "talents", "plans" }, { Keep, "talents", "build" }, { Keep, "talents", "mine" },
    { Keep, "gear", "sets" }, { Keep, "gear", "lastSet" }, { Keep, "panic", "filledFor" }, { Keep, "panic", "removed" },
    { Keep, "treasurer", "shopping" }, { Keep, "treasurer", "recent" }, { Keep, "treasurer", "writDone" }, { Keep, "worldmap", "fpKnown" }, { Keep, "worldmap", "fpSeen" },
}
local function MergeOne(d)
    for _, p in ipairs(PER_CHAR) do
        local t = d
        for i = 2, #p do t = type(t) == "table" and t[p[i]] or nil end
        if type(t) == "table" then
            local old = {}   -- [name] = its key with a realm, false = more than one
            for k in pairs(t) do
                local name = type(k) == "string" and k:match("^([^%-]+)%-.+$")
                if name then old[name] = old[name] == nil and k or false end
            end
            for name, k in pairs(old) do
                if k then
                    t[name .. "-"], t[k] = p[1](t[name .. "-"], t[k]), nil
                end
            end
        end
    end
    local b = type(d.treasurer) == "table" and d.treasurer.bankAlt   -- by realm only
    if type(b) == "table" then
        local k = next(b)
        if b[""] == nil and k and next(b, k) == nil then b[""], b[k] = b[k], nil
        elseif b[""] ~= nil then for r in pairs(b) do if r ~= "" then b[r] = nil end end end
    end
end
function ns.MergeRealms()
    if not GetRealmName or GetRealmName() ~= "" then return end
    local done = {}
    local function Do(d) if type(d) == "table" and not done[d] then done[d] = true pcall(MergeOne, d) end end
    Do(UglyUIDB)
    Do(type(UglyUICharDB) == "table" and UglyUICharDB.settings)
    for name, d in pairs(type(UglyUIProfiles) == "table" and UglyUIProfiles or {}) do if name ~= "__chars" then Do(d) end end
end
