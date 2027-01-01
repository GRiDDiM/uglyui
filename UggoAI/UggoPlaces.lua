-- Ugly Uggo AI - what he knows about the new zones and dungeons (the list itself is UglyUI/Places.lua): when to go, how to
-- get there, which quests to bring, and offering to take you. Uggo.lua asks here before his general answers.

local ns = UglyUI
if not ns then return end

local WORDS = {   -- what people call them
    riverglades = { "riverglade", "river glade", "farholde", "rog'mar", "rogmar", "powderfuse" },
    shendralas = { "shen'dralas", "shendralas", "shen dralas", "shendralar", "valley of bones", "evenshade" },
    hyjal = { "hyjal", "darkwhisper" },
    thanes = { "hall of thanes", "halls of thanes", "old ironforge" }, lordaeron = { "ruins of lordaeron", "lordaeron ruins" },
    excavation = { "excavation site", "wetlands dungeon" }, dalaran = { "city of dalaran", "dalaran dungeon" },
    drowned = { "drowned city" }, kroldok = { "krol'dok", "kroldok", "krol dok" }, alcaz = { "alcaz" },
    blackmaw = { "blackmaw" }, terrace = { "shaper's terrace", "shapers terrace", "shaper terrace" },
}
-- things about a zone that other answers know better
local OTHER = { "writ", "vendor", "recipe", "herb", "mining", "ore", "fish", "rare", "boss", "loot", "drop", "summit", "raid", "bag", "reputation", " rep ", "trainer", "gold", "farm" }
local WANT = { "where", "how", "what", "when", "level", "start", "quest", "should", "worth", "tell me", "about", "go to", "get to", "take me", "find", "new", "entrance", "breadcrumb" }
local QUESTY = { "quest", "before", "bring", "prepare", "ready for", "breadcrumb", "lead", "grab", "pick up", "take me", "when should", "what level" }
local GENERAL = { "new zone", "new area", "new place", "new dungeon", "new content", "new stuff", "what's new", "whats new", "added in forever", "forever added", "missing out" }
local WHERE = { "where should i go", "where do i go", "where to go", "where should i quest", "where do i quest", "where to quest", "where should i level", "where do i level",
    "where to level", "what zone", "which zone", "best zone", "next zone", "zone for my level", "where next", "where should i be" }

local function Has(low, list) for _, w in ipairs(list) do if low:find(w, 1, true) then return true end end end
local function Act(p, text) return { text or "Take me there", function() ns.PlaceGo(p) end } end
local function List() return { "New places list", function() if ns.ShowPlaces then ns.ShowPlaces() else SlashCmdList.UGLYUIPLACES() end end } end

local function QuestLines(p)
    local out = {}
    for _, x in ipairs(ns.PlaceQuests(p)) do
        local q = x.q
        if x.st ~= "done" then
            out[#out + 1] = ("- %s: %s%s"):format(q[2], x.st == "log" and "you have it" or q[5] .. (q[6] and (", %s %.1f, %.1f"):format(q[6], q[7], q[8]) or ""),
                x.miss and (" (" .. x.miss .. ")") or "")
        end
    end
    return out
end

local function When(p, st)
    local lvl = UnitLevel("player") or 1
    return st == "been" and "You've already been there." or st == "now" and ("You're %d, so now is the time!"):format(lvl)
        or st == "later" and ("Come back at level %d."):format(p.lo) or "You've outgrown it, though its quests still give some gold."
end

local function About(p, quests)
    local st = ns.PlaceState(p)
    local t = { ("Beep! %s, level %s. %s %s"):format(p.name, p.range, p.why, When(p, st)) }
    if not quests or p.kind == "zone" then t[#t + 1] = "Getting there: " .. ns.PlaceHow(p) end
    if p.care then t[#t + 1] = "Careful: " .. p.care end
    if p.kind == "zone" and quests then for _, l in ipairs(p.arrive[ns.PlaceSide()]) do t[#t + 1] = "- " .. l end end
    if p.kind == "dungeon" and quests then
        local l = QuestLines(p)
        if #l > 0 then t[#t + 1] = "Quests to grab first:" for i = 1, math.min(5, #l) do t[#t + 1] = l[i] end
        else t[#t + 1] = "You have every quest I know that starts outside. More can start inside." end
    end
    return table.concat(t, "\n"), { Act(p, p.kind == "dungeon" and "Get me ready" or nil), List() }
end

-- the general "what's new" / "where should I go": the place for your level first, then what comes later
local function Overview(where)
    local z, d = ns.PlaceNext("zone"), ns.PlaceNext("dungeon")
    local t, acts = {}, {}
    if z then
        t[1] = ("Beep! Go see %s (level %s), new in WoW Forever. %s\nGetting there: %s"):format(z.name, z.range, z.why, ns.PlaceHow(z))
        acts[1] = Act(z)
    elseif where then return end   -- his usual zone answer does this better
    if d then
        t[#t + 1] = ("%s dungeon that fits you: %s (%s)."):format(z and "New" or "Beep! A new", d.name, d.range)
        if not acts[1] then acts[1] = Act(d, "Get me ready") end
    end
    if not where or #t == 0 then
        local later = {}
        for _, p in ipairs(ns.PLACES) do
            if ns.PlaceState(p) == "later" then later[#later + 1] = p end
        end
        table.sort(later, function(a, b) return a.lo < b.lo end)
        for i, p in ipairs(later) do later[i] = i <= 4 and ("%s at %d"):format(p.name, p.lo) or nil end
        if #later > 0 then t[#t + 1] = (t[1] and "" or "Beep! ") .. "Coming up: " .. table.concat(later, ", ") .. "." end
        if #t == 0 then t[1] = "Beep! You've seen everything new for your level. Nice." end
    end
    acts[#acts + 1] = List()
    return table.concat(t, "\n"), acts
end

function ns.UggoPlaceAsk(low)
    if not ns.PLACES then return end
    low = low:gsub("’", "'")
    local n = select(2, low:gsub("%S+", ""))
    local hit
    for key, list in pairs(WORDS) do if Has(low, list) then hit = ns.PlaceOf(key) if hit and hit.kind == "dungeon" then break end end end
    if hit then
        local padded = " " .. low .. " "
        if hit.kind == "zone" then
            if Has(padded, OTHER) or not (n <= 3 or Has(low, WANT)) then return end
            return About(hit, low:find("quest", 1, true) or low:find("start", 1, true) or ns.PlaceState(hit) == "been")
        end
        if hit.key == "dalaran" and low:find("key", 1, true) then return end   -- he has a whole answer for the sewer key
        if Has(low, QUESTY) then return About(hit, true) end   -- "where is ..." has its own answer, with the door
        return
    end
    if Has(low, GENERAL) then return Overview(false) end
    if Has(low, WHERE) then return Overview(true) end
end

-- for What now?: a new place that's waiting for you (score, key, text, buttons)
function ns.UggoPlacePick(ctx)
    if not ns.PLACES or ctx == "dungeon" then return end
    local mis = type(UglyUICharDB) == "table" and UglyUICharDB.mission
    if type(mis) == "table" and mis.kind == "place" then return end
    local p = ns.PlaceNext("zone")
    if p then return 88, "place" .. p.key, ("You've never been to %s: a new zone for level %s, and it's time."):format(p.name, p.range), { Act(p) } end
    p = ns.PlaceNext("dungeon")
    if p then return 44, "place" .. p.key, ("New dungeon for your level: %s (%s). I can round up its quests with you."):format(p.name, p.range), { Act(p, "Get me ready") } end
end

-- a dungeon just opened up at your level: where its quests are, instead of "ask your guild"
function ns.UggoPlaceDungeon(name)
    for _, p in ipairs(ns.PLACES or {}) do
        if p.kind == "dungeon" and (name == p.dungeon or name == p.name or ("The " .. name) == p.name) then
            local l = QuestLines(p)
            local t = ("%s is open to you now (%s), new in WoW Forever! %s"):format(p.name, p.range, p.why)
            if #l > 0 then t = t .. "\nQuests to grab first:\n" .. table.concat(l, "\n", 1, math.min(3, #l)) end
            return t, { Act(p, "Get me ready") }
        end
    end
end

---------------------------------------------------------------------------
-- Strahnbrad Mystery (quest 95534): nothing in the game says you have to set the two bellows on fire, and every class does
-- that differently. What worked is from players' reports (Dec 2026). He answers for your class, or the one you ask about
---------------------------------------------------------------------------
local MYSTERY = 95534
local FORGE = { "the old forge in Strahnbrad", "Alterac Mountains", 60, 45.5 }
local BELLOWS = {
    MAGE = "Flamestrike on both bellows, one right after the other. A campfire on top of one counts as well. Interrupt him with Counterspell.",
    WARLOCK = "Rain of Fire right between the two bellows. Or stand on them and use Hellfire.",
    HUNTER = "an Explosive or Immolation Trap on top of one bellows, then another on the second. Get up on the ledge to place them.",
    SHAMAN = "Magma Totem between the two bellows, or up on their ledge. Searing Totem and then Fire Nova works too. Interrupt him with Earth Shock.",
    PALADIN = "Consecration worked for some. Otherwise dynamite, a weapon that procs fire like Verigan's Fist (hit something next to the bellows), or pull a Syndicate Wizard there and let his fireballs do it.",
    PRIEST = "none of your spells do it: Holy Fire counts as holy. Shoot a fire wand from up close, throw dynamite, or pull a Syndicate Wizard to the bellows and let his fireballs hit them.",
    DRUID = "no spell of yours is fire, so throw dynamite right on top of each bellows. SAF-T Dynamite is cheap at the auction house.",
    ROGUE = "throw dynamite on each bellows, or fight something next to them with a fire weapon like the Torturing Poker or a Fiery Blaze enchant. Interrupt him with Kick.",
    WARRIOR = "throw dynamite on each bellows, or one stick right between them. Ez-Throw and SAF-T Dynamite both worked. Interrupt him with Pummel or Shield Bash.",
}
local ORDER = { "MAGE", "WARLOCK", "HUNTER", "SHAMAN", "PALADIN", "PRIEST", "DRUID", "ROGUE", "WARRIOR" }
local function Class() return (select(2, UnitClass("player"))) end
local function Cap(c) return c:sub(1, 1) .. c:sub(2):lower() end

-- the quest log's Ask Uggo and the mission use this one: short, for your own class
if ns.UGGO_QUESTS then
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    local d = ns.UGGO_QUESTS[MYSTERY] or {}
    d.t, d.l = d.t or "Strahnbrad Mystery", d.l or 36
    d.e = d.e or (horde and { "Shara Blazen", "Hillsbrad Foothills", 63.7, 21.2 } or { "Kundric Zanden", "Hillsbrad Foothills", 48.6, 59 })
    d.h = "Go to the old forge in Strahnbrad (60, 45) and hit both bellows with fire, seconds apart and from up close. For you: "
        .. (BELLOWS[Class() or ""] or "any fire damage will do.") .. " An Ancient Fire Elemental (level 35, immune to fire) comes out: kill it."
    ns.UGGO_QUESTS[MYSTERY] = d
end

local function Mystery(low)
    local mine = Class()
    if Has(low, { "each class", "every class", "all class", "other class", "any class" }) then
        local t = { "Beep! Lighting the bellows in Strahnbrad, class by class:" }
        for _, c in ipairs(ORDER) do t[#t + 1] = "|cffffd200" .. Cap(c) .. ":|r " .. BELLOWS[c]:gsub(" Interrupt him with [^%.]+%.", "") end
        return table.concat(t, "\n")
    end
    local who = mine
    for _, c in ipairs(ORDER) do if low:find("%f[%a]" .. c:lower() .. "s?%f[%A]") then who = c end end
    local on = C_QuestLog and C_QuestLog.IsOnQuest and select(2, pcall(C_QuestLog.IsOnQuest, MYSTERY))
    local t = { "Beep! The fiery mystery is at the old forge in Strahnbrad, Alterac Mountains (60, 45). Hit both bellows with fire damage, seconds apart and from up close. Clicking them does nothing." }
    if not ns.Truthy(on) then t[#t + 1] = "You need the quest first: Syndicate Wizards and Argus Shadow Mages around there drop a Singed Note that starts it." end
    t[#t + 1] = ("|cffffd200%s:|r %s"):format(who == mine and "For you" or Cap(who), BELLOWS[who] or "any fire damage will do.")
    t[#t + 1] = "A flare means a bellows caught. You may need to do it twice, and right after somebody else did it you can have to wait up to 10 minutes. Then kill the Ancient Fire Elemental: level 35, hits hard, immune to fire. Clear the Syndicate around the forge first."
    return table.concat(t, "\n"), { { "Show me the forge", function() if ns.PinDungeon then ns.PinDungeon(FORGE) end end } }
end

local askQuest = ns.UggoQuestAsk
function ns.UggoQuestAsk(low)
    local q = low:lower()
    if Has(q, { "fiery mystery", "bellows", "singed note", "ancient fire elemental" }) or (q:find("mystery", 1, true) and q:find("str%a*brad")) then
        local db = ns.GetDB and ns.GetDB()
        if db and db.uggo and db.uggo.enabled ~= false then return Mystery(q) end
    end
    if askQuest then return askQuest(low) end
end
