-- UglyUI - New places: the zones and dungeons WoW Forever added, treated like attunements: when it's your time to go,
-- how you get there, which quests lead there, and whether you've been. Nobody should level right past a whole new
-- zone because the game never mentioned it.
-- This file has the list, what counts as "been there", and the big card that announces a place. The rest uses it:
-- Missions (takes you there), Attunements (the checklist), the world map (NEW labels) and Uggo.
-- Sources, Dec 2026: Wowhead's Forever zone, dungeon and quest guides, plus player guides. /uplaces

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "places",
    defaults = {
        card     = true,   -- the card when a new zone fits your level
        dungeons = true,   -- ... and for new dungeons
        found    = true,   -- ... and when you walk into a new zone yourself
        mission  = true,   -- level and quest missions send you to a new zone when your quests run out
    },
}
ns.RegisterModule(M)

---------------------------------------------------------------------------
-- The list. lo-hi = when to send you there; range = what the place is made for.
-- how / stop / arrive: A = Alliance, H = Horde. stop = { name, zone, x, y }
-- quests = the ones that lead there (zones) or that you need before going in (dungeons), only those that start outside:
--   { quest id, name, side ("" = both), level, who, zone, x, y, pre = quest that has to be done first, need = said in words,
--     lead = only leads to the real quest }
-- proof = quests from there: one done means you've been
---------------------------------------------------------------------------
ns.PLACES = {
    { key = "riverglades", name = "The Riverglades", zone = "Riverglades", kind = "zone", lo = 36, hi = 45, range = "36-44", size = 150,
      icon = "Interface\\Icons\\INV_Misc_Herb_16", fp = { A = "Farholde Keep", H = "Rog'mar" },
      why = "A whole new zone with 150+ quests, right where the old zones start running dry. It has its own dungeon too: Krol'dok Stronghold, 40-45.",
      how = { A = "Ride north from Lakeshire in Redridge and take the road that forks right just before the Burning Steppes gate. Or take the goblin boat from Steamwheedle Port in Tanaris.",
              H = "Ride north from Stonard in the Swamp of Sorrows, or take the goblin boat from Steamwheedle Port in Tanaris." },
      stop = { A = { "Farholde Keep", "Riverglades", 66.6, 81 }, H = { "Rog'mar", "Riverglades", 59.4, 45.6 } },
      arrive = { A = { "Get the flight point (Gretchen Mayberry, west side)", "Demar Brant and Ashe Amberhall have the first quests", "More quests on the road: Southern Watch, Meadowsbrook, Wheeler's Grange" },
                 H = { "Get the flight point (Grakna)", "Krom'rosh and Tran'gul have the first quests", "More quests: Sunnyglade, Na'zok's camp, Powderfuse Port" } },
      proof = { 94877, 94879, 94881, 94982, 94983, 94984, 94744, 94968, 94972, 94975 },
      quests = {
        { 95315, "The Riverglades Report", "A", 36, "Captain Nials", "Arathi Highlands", 45.8, 47.6 },
        { 94841, "Lost Shipping Crate", "A", 36, "the crate at Nijel's Point", "Desolace", 64.7, 10.5, alt = 93443 },
        { 93443, "Lost Shipping Crate", "A", 36, "the crate by the Duskwood border", "Stranglethorn Vale", 38, 3, alt = 94841 },
        { 94929, "Deliver the Second Shipment", "A", 36, "Watcher Biggs", "Swamp of Sorrows", 26.8, 59.6, pre = 1398 },
        { 95144, "Overseas Delivery", "", 36, "Innkeeper Fizzgrimble", "Tanaris", 52.6, 28 },
        { 97332, "Twice Misplaced Trust", "", 36, "Wharfmaster Lozgil", "Stranglethorn Vale", 26.4, 73.6, pre = 97328 },
        { 95143, "Finding Tan'jani", "H", 36, "Tor'gan", "Arathi Highlands", 74.6, 36.6 },
        { 95141, "Report to Rog'mar", "H", 38, "Commander Aggro'gosh", "Stranglethorn Vale", 32.2, 28.8 },
        { 94895, "Lost Shipping Crate", "H", 36, "the crate in Shadowprey Village", "Desolace", 23.5, 72.5 },
        { 94930, "Lost Shipping Crate", "H", 36, "the crate at Freewind Post", "Thousand Needles", 45.3, 49.2 },
      } },
    { key = "shendralas", name = "Shen'dralas", zone = "Shen'dralas", kind = "zone", lo = 40, hi = 46, range = "38-45", size = 37,
      icon = "Interface\\Icons\\INV_Misc_Gem_Crystal_03",
      why = "A hidden zone behind Desolace: ruins of the old highborne and a centaur war, with about 37 quests. Most are level 42-43.",
      how = { A = "Fly to Nijel's Point in Desolace, ride south past the Kodo Graveyard to the bottom of the zone, then south-east into the Valley of Bones. There's no flight point in there.",
              H = "Fly to Shadowprey Village in Desolace, ride east along the bottom of the zone, then south-east into the Valley of Bones. There's no flight point in there." },
      stop = { A = { "Evenshade's Overlook", "Shen'dralas", 35.1, 46.4 }, H = { "Evenshade's Overlook", "Shen'dralas", 35.1, 46.4 } },
      arrive = { A = { "Mordent Evenshade's quests need no reputation", "Touch the pylon at 43.6, 34.3 for Strange Pylons", "More quests: Mithera (53, 76) and Vindael (42, 79)" } },
      care = "Tough centaur patrols (level 45 elites) guard the valley: stick to the edge.",
      quests = {
        { nil, "Valley of Bones", "", 35, "Warug or Uthek the Wise, your centaur clan's leader", need = "Friendly with the Magram or Gelkis centaurs", lead = true },
      } },
    { key = "hyjal", name = "Mount Hyjal", zone = "Mount Hyjal", kind = "zone", lo = 55, hi = 60, range = "55-60", size = 153,
      icon = "Interface\\Icons\\INV_Misc_Herb_DreamFoil", fp = { A = "Tainted Foothills", H = "Tainted Foothills" },
      why = "The new endgame zone: about 150 quests, two 18-slot bags, new reputations, and the doors to the Hyjal Summit and Barrow Deeps raids.",
      how = { A = "On foot the first time: from Everlook in Winterspring ride south into Darkwhisper Gorge, then west to the tunnel at its far end. After that you can fly in." },
      stop = { A = { "the Tainted Foothills", "Mount Hyjal", 55.1, 82.5 } },
      arrive = { A = { "Get the flight point (Bluebell)", "Fraxinus is close by, at 53.4, 84.3", "Ketharas, in the cave at 73.3, 81.9, has a stack of quests" } },
      care = "The gorge is full of level 57-60 elites. Evie Whirlbrew in Everlook makes a shrouding potion to sneak past them.",
      quests = {
        { 92859, "Shroud of the Winter Wilds", "", 55, "Evie Whirlbrew", "Winterspring", 60.8, 37.8 },
        { nil, "The Source of the Corruption", "", 55, "Greta Mosshoof", "Felwood", 51.2, 82.1 },
        { 91877, "Demon Hunter's Hunter", "", 55, "Loramus Thalipedes", "Azshara", 60.8, 66.4 },
        { 92842, "A Cousin Abroad", "A", 55, "Argent Officer Pureheart", "Western Plaguelands", 43, 83.6 },
        { 97319, "A Cousin Abroad", "H", 55, "Argent Officer Garush", "Tirisfal Glades", 83.2, 68.5 },
      } },

    -- the nine new dungeons (doors and levels are in ns.DUNGEON_ENTRANCES)
    { key = "thanes", name = "The Hall of Thanes", dungeon = "Hall of Thanes", kind = "dungeon", lo = 13, hi = 19, range = "13-18", quiet = "H",
      icon = "Interface\\Icons\\INV_Hammer_20", why = "Old Ironforge has opened up, right under the throne room.",
      quests = {
        { 96403, "Important Heirlooms", "", 10, "Thom Filch", "Ironforge", 32.6, 44.6 },
        { 96394, "The Restless Dead", "A", 10, "Afadra Dunwall", "Ironforge", 32.8, 48 },
        { 96393, "Old Ironforge Incursion", "A", 9, "Earthseer Farsen", "Dun Morogh", 64.8, 58.4, pre = 96391 },
      } },
    { key = "lordaeron", name = "Ruins of Lordaeron", dungeon = "Ruins of Lordaeron", kind = "dungeon", lo = 15, hi = 21, range = "15-20", quiet = "A",
      icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", why = "The fallen city above the Undercity is a dungeon now.",
      quests = {
        { 92421, "Light's Justice", "H", 15, "Morbin Lightbane", "Undercity", 57.8, 89.8 },
        { 92401, "A Frightened Request", "H", 15, "Tabitha Heartweaver", "Silverpine Forest", 44.6, 42.8 },
        { 92422, "The Wrath of Rath'mael", "H", 15, "Deathguard Linnea", "Tirisfal Glades", 65.6, 60.2, pre = 99156 },
        { 95216, "The New Plague", "H", 15, "Apothecary Renferrel", "Silverpine Forest", 42.8, 40.8, pre = 451 },
      } },
    { key = "excavation", name = "Excavation Site: Wetlands", dungeon = "Excavation Site", kind = "dungeon", lo = 24, hi = 30, range = "24-29",
      icon = "Interface\\Icons\\INV_Pick_02", why = "The dig above Whelgar's site broke into something old. Most of its quests are for the Alliance.",
      quests = {
        { 95772, "Songblade Search", "A", 24, "Dorin Songblade", "Redridge Mountains", 25.6, 46.6 },
        { 98815, "Highland Hides", "A", 24, "James Halloran", "Wetlands", 8.6, 55.7, pre = 484 },
        { 95646, "Horrors in the Highland", "A", 24, "Rethiel the Greenwarden", "Wetlands", 56.3, 40.4, pre = 463 },
        { 95647, "Lost in the Thicket Things", "A", 24, "Caitlin Grassman", "Wetlands", 11.9, 58.8, pre = 95737 },
        { 95697, "Changing Tastes", "H", 24, "Borstan", "Orgrimmar", 57.4, 53.4 },
        { 95663, "Dragonmaw Rumors", "H", 24, "Zaruk", "Arathi Highlands", 74, 36, lead = true },
        { 95682, "Open the Maw", "H", 24, "Deathstalker Agent", "Wetlands", 51.4, 59.2, pre = 95663 },
      } },
    { key = "dalaran", name = "City of Dalaran", dungeon = "City of Dalaran", kind = "dungeon", lo = 28, hi = 34, range = "28-33",
      icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran", why = "Dalaran's bubble is gone and the city is a dungeon. One person in the group needs the sewer key.",
      quests = {
        { 92432, "An Alarming Request", "A", 30, "Emissary Jacques", "Hillsbrad Foothills", 48.3, 60.1, lead = true },
        { 92489, "Power Overwhelming", "A", 24, "High Sorcerer Andromath", "Stormwind City", 49, 88 },
        { 92456, "A Green Sample", "A", 24, "Shylamiir", "Stormwind City", 32, 63 },
        { 544, "Prison Break In", "H", 30, "Magus Wordeen Voidglare", "Hillsbrad Foothills", 61.6, 20.9, lead = true },
        { 96986, "The Grave Knight", "H", 24, "Melisara", "Hillsbrad Foothills", 62.6, 20.7 },
        { 96988, "Source of Power", "H", 24, "Doctor Martin Felben", "Undercity", 46.6, 74.1 },
      } },
    { key = "drowned", name = "The Drowned City", dungeon = "The Drowned City", kind = "dungeon", lo = 35, hi = 41, range = "35-40",
      icon = "Interface\\Icons\\INV_Misc_Fish_30", why = "A troll city under the sea west of Grom'gol. You swim down to the door, but it's dry inside.",
      quests = {
        { 95789, "Shady Saltseers", "", 34, "Krazek", "Stranglethorn Vale", 27, 77.2 },
        { 95791, "The Saltseer Captain", "", 34, "Krazek", "Stranglethorn Vale", 27, 77.2 },
        { 97130, "Ancient Gurubashi Secrets", "A", 34, "Archmage Timear", "Alterac Mountains", 15.6, 73.6 },
        { 95788, "Magics of the Drowned City", "A", 30, "Loremaster Dibbs", "Hillsbrad Foothills", 50.6, 57, pre = 205 },
        { 95787, "Take Two With Water", "A", 30, "Loremaster Dibbs", "Hillsbrad Foothills", 50.6, 57, pre = 205 },
        { 95775, "The Drowned City", "H", 30, "Kin'weelay", "Stranglethorn Vale", 32.2, 27.8, pre = 629 },
        { 95776, "The Only Good Brinescale...", "H", 30, "Commander Aggro'gosh", "Stranglethorn Vale", 32.2, 28.8, pre = 629 },
        { 96774, "Ancient Gurubashi Idol", "H", 30, "Mazu'kon", "Mulgore", 32.5, 20.6 },
      } },
    { key = "kroldok", name = "Krol'dok Stronghold", dungeon = "Krol'dok Stronghold", kind = "dungeon", lo = 40, hi = 46, range = "40-45",
      icon = "Interface\\Icons\\INV_Misc_Head_Tauren_01", why = "The ogre fortress in the Riverglades, with the Twilight's Hammer moving in. The way in is a cave west of the shut gate.",
      quests = {
        { 96771, "Vengeance of the Highborne", "A", 37, "Ranath Nightstride", "Alterac Mountains", 17.8, 66 },
        { 94982, "Eye of Mugg", "A", 40, "Demar Brant", "Riverglades", 66.6, 81, pre = 94877 },
        { 94984, "Tome of Twilight", "A", 39, "Ashe Amberhall", "Riverglades", 66.6, 81, pre = 94877 },
        { 94983, "Twilight Mementos", "A", 38, "Sergeant Riftan", "Riverglades", 30.6, 49, pre = 94877 },
        { 94968, "Eye of Mugg", "H", 38, "Krom'rosh", "Riverglades", 59.4, 45.6, pre = 94744 },
        { 94972, "Tome of Twilight", "H", 38, "Tran'gul", "Riverglades", 59.4, 44, pre = 94744 },
        { 94975, "A Token of Vengeance", "H", 38, "Da'grosh", "Riverglades", 33.4, 38, pre = 94744 },
      } },
    { key = "alcaz", name = "Alcaz Prison", dungeon = "Alcaz Prison", kind = "dungeon", lo = 48, hi = 54, range = "48-53",
      icon = "Interface\\Icons\\INV_Misc_Key_03", why = "Somebody is keeping secret prisoners on Alcaz Island, off Dustwallow Marsh. The door is in the keep's basement.",
      quests = {
        { 95194, "Our Man in Theramore", "A", 48, "Master Mathias Shaw", "Stormwind City", 78.3, 70.7, lead = true },
        { 96381, "A Bit of Wet Work", "A", 48, "Sully McCleary", "Dustwallow Marsh", 63.4, 42.4, pre = 95194 },
        { 95262, "The Secret Prison", "A", 48, "Sully McCleary", "Dustwallow Marsh", 63.4, 42.4, pre = 95194 },
        { 96772, "The Dragon's Journal", "A", 46, "Archmage Lan'dalock", "Alterac Mountains", 15.6, 73.6 },
        { 95283, "The Missing Kor'kron", "H", 48, "Eitrigg in Orgrimmar", lead = true },
        { 95309, "No Orc Left Behind", "H", 48, "Sergeant Ulka", "Dustwallow Marsh", 70.3, 19, pre = 95283 },
        { 96332, "A Little Payback", "H", 48, "Sergeant Ulka", "Dustwallow Marsh", 70.3, 19, pre = 95283 },
        { 96334, "Blood Red Bandanas", "H", 48, "Sergeant Ulka", "Dustwallow Marsh", 70.3, 19, pre = 95283 },
      } },
    { key = "blackmaw", name = "Blackmaw Hold", dungeon = "Blackmaw Hold", kind = "dungeon", lo = 55, hi = 60, range = "55-60",
      icon = "Interface\\Icons\\INV_Misc_MonsterClaw_04", why = "The furbolg gate in Azshara that was sealed for years is open. Azshara got dozens of new quests around it as well.",
      quests = {
        { 92345, "Beneath Nordrassil", "A", 45, "Commander Truesong", "Azshara", 11.8, 78.3, lead = true },
        { 92344, "Get to the Roots of It", "A", 45, "Mathrengyl Bearwalker", "Darnassus", 35.2, 8, pre = 92345 },
        { 97173, "Blackmaw Magic", "A", 52, "Archmage Timear", "Alterac Mountains", 15.4, 74 },
        { 92346, "Beneath Nordrassil", "H", 45, "Jediga", "Azshara", 22.6, 51.4, lead = true },
        { 92343, "Get to the Roots of It", "H", 45, "Nara Wildmane", "Thunder Bluff", 75.6, 31.2, pre = 92346 },
        { 97198, "Blackmaw Magic", "H", 52, "Muln Earthfury", "Mulgore", 33.4, 22.4 },
        { 92069, "Claws That Rend, Tusks that Gore", "", 45, "Ogtinc", "Azshara", 42.4, 42.7 },
        { 92066, "The Twin Bears", "", 47, "Lorekeeper Nok", "Azshara", 41.4, 20, need = "Neutral with Timbermaw Hold" },
        { 92065, "Blackmaw Reclamation", "", 47, "Gatekeeper Rageroar", "Azshara", 42.4, 20.2, pre = 86814 },
      } },
    { key = "terrace", name = "The Shaper's Terrace", dungeon = "Shaper's Terrace", kind = "dungeon", lo = 58, hi = 60, range = "58-60",
      icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01", why = "A titan facility full of dinosaurs above Marshal's Refuge. Bring power crystals: 15 of one color calls an extra boss.",
      quests = {
        { nil, "Panic at the Digsite", "A", 55, "Curator Thorius", "Ironforge", 71.4, 16.2 },
        { nil, "Mapping the Way Forward", "A", 55, "Curator Thorius", "Ironforge", 71.4, 16.2 },
        { nil, "Crystalline Elements", "H", 55, "Mayena Earthseeker", "Mulgore", 34.8, 22.1 },
      } },
}

local BY, CRUMB = {}, {}
for _, p in ipairs(ns.PLACES) do
    BY[p.key] = p
    for _, f in ipairs({ "how", "stop", "arrive" }) do if p[f] then p[f].H = p[f].H or p[f].A end end
    for _, q in ipairs(p.quests) do if q[1] then CRUMB[q[1]] = p end end
    if p.dungeon then
        for _, e in ipairs(ns.DUNGEON_ENTRANCES or {}) do if e[1] == p.dungeon then p.door = e end end
    end
end
function ns.PlaceOf(key) return BY[key] end
-- the new place a quest leads to: name, place
function ns.PlaceQuest(id) local p = id and CRUMB[id] if p then return p.name, p end end

---------------------------------------------------------------------------
-- Where you stand with each one
---------------------------------------------------------------------------
local function Level() return ns.Known(UnitLevel("player")) or 1 end
local function Side() return UnitFactionGroup("player") == "Horde" and "H" or "A" end
ns.PlaceSide = Side
local function Char(k)
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    if type(UglyUICharDB[k]) ~= "table" then UglyUICharDB[k] = {} end
    return UglyUICharDB[k]
end
local function Been() return Char("places") end
local function Told() return Char("placesTold") end
local function Never() return Char("placesNever") end
local function Plain(s) return (tostring(s or ""):lower():gsub("[^%a]", ""):gsub("^the", "")) end

local function QuestDone(id)
    if not id then return false end
    local f = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if not f then return false end
    local ok, v = pcall(f, id)
    return ok and ns.Truthy(v) and true or false
end
local function LogTitles()
    local by = {}
    for _, q in ipairs((ns.QuestZoneInfo and ns.QuestZoneInfo() or {}).quests or {}) do by[q.id] = true if q.title then by[q.title] = true end end
    return by
end
-- "done", "log" (you have it), "ready" (go get it), "wait" (something comes first), "low" (level); 2nd: what's missing
local function QuestState(q, have, lvl)
    if QuestDone(q[1]) or q.alt and QuestDone(q.alt) or not q[1] and Char("placesGot")[q[2]] then return "done" end
    if q[1] and have[q[1]] or q.alt and have[q.alt] or not q[1] and have[q[2]] then return "log" end
    if lvl < q[4] then return "low", "level " .. q[4] end
    if q.pre and not QuestDone(q.pre) then
        local ok, t = pcall(function() return C_QuestLog.GetTitleForQuestID(q.pre) end)
        t = ok and ns.Known(t) or nil
        return "wait", t and ("after \"" .. t .. "\"") or "after another quest"
    end
    if q.need then return "wait", "needs " .. q.need end
    return "ready"
end
-- the quests for your side: { { q = entry, st = state, miss = text }, ... }
function ns.PlaceQuests(p)
    local side, lvl, have, out = Side(), Level(), LogTitles(), {}
    for _, q in ipairs(p.quests) do
        if q[3] == "" or q[3] == side then
            local st, miss = QuestState(q, have, lvl)
            out[#out + 1] = { q = q, st = st, miss = miss }
        end
    end
    return out
end

-- "been", "now" (go!), "later" (too low) or "past" (you've outgrown it)
function ns.PlaceState(p)
    local B = Been()
    if B[p.key] then return "been" end
    for _, id in ipairs(p.proof or {}) do if QuestDone(id) then B[p.key] = true return "been" end end
    if p.kind == "dungeon" then
        for _, q in ipairs(p.quests) do if not q.lead and q[1] and QuestDone(q[1]) then B[p.key] = true return "been" end end
    end
    local fp = p.fp and p.fp[Side()]
    local F = fp and ns.MissionBrain and ns.MissionBrain.Flights
    if F then
        local ok, st = pcall(F.State)
        if ok and st and st.have[fp] then B[p.key] = true return "been" end
    end
    local lvl = Level()
    return lvl < p.lo and "later" or lvl > p.hi and "past" or "now"
end
function ns.PlaceBeen(p) Been()[p.key] = Been()[p.key] or (time and time()) or true end
function ns.PlaceNever(p, on) Never()[p.key] = on ~= false and true or nil end
-- the one to go to next (kind = "zone" / "dungeon"), or nil. Biggest first
function ns.PlaceNext(kind)
    local best
    for _, p in ipairs(ns.PLACES) do
        if (not kind or p.kind == kind) and p.quiet ~= Side() and not Never()[p.key] and ns.PlaceState(p) == "now"
            and (not best or (p.size or p.lo) > (best.size or best.lo)) then best = p end
    end
    return best
end
-- how to get in, in words
function ns.PlaceHow(p)
    if p.how then return p.how[Side()] end
    local e = p.door
    return e and ("%s, about %.1f, %.1f. %s"):format(e[2], e[3], e[4], e[9] or "") or ""
end
-- where the pin goes
function ns.PlacePin(p)
    if p.stop then return p.stop[Side()] end
    return p.door
end
-- go there: the mission that takes you door to door, or a map pin when Missions is switched off
function ns.PlaceGo(p)
    local d = db or ns.GetDB()
    if ns.MissionStart and ns.MissionBrain and ns.MissionBrain.KINDS.place and d.mission and d.mission.enabled ~= false then
        ns.MissionStart("place", { place = p.key })
        return true
    end
    local pin = ns.PlacePin(p)
    if pin and ns.PinDungeon and ns.PinDungeon(pin) then
        ns.P(("pinned |cffffd200%s|r. %s"):format(p.name, ns.PlaceHow(p)))
        return true
    end
    ns.P(("|cffffd200%s|r: %s"):format(p.name, ns.PlaceHow(p)))
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
local W, shown
local function Label(parent, size, flags)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
    t:SetShadowColor(0, 0, 0, 1)
    t:SetShadowOffset(1, -1)
    return t
end
local function Button(w, text, onClick)
    local b = CreateFrame("Button", nil, W)
    b:SetSize(w, 28)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetAllPoints()
    b.edge:SetColorTexture(0.35, 0.35, 0.4, 1)
    b.bg = b:CreateTexture(nil, "BORDER")
    b.bg:SetPoint("TOPLEFT", 1, -1)
    b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    b.bg:SetColorTexture(0.09, 0.09, 0.12, 1)
    b.t = Label(b, 13)
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    b:SetScript("OnClick", onClick)
    return b
end
local function BuildCard()
    W = CreateFrame("Frame", "UglyUIPlaceCard", UIParent)
    W:SetSize(480, 300)
    W:SetPoint("CENTER", 0, 90)
    W:SetFrameStrata("DIALOG")
    W:SetToplevel(true)
    W:SetClampedToScreen(true)
    W:SetMovable(true)
    W:EnableMouse(true)
    W:RegisterForDrag("LeftButton")
    W:SetScript("OnDragStart", W.StartMoving)
    W:SetScript("OnDragStop", W.StopMovingOrSizing)
    W:Hide()
    tinsert(UISpecialFrames, "UglyUIPlaceCard")
    W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -3)
    W.edge:SetAllPoints()
    W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -2)
    W.bg:SetPoint("TOPLEFT", 2, -2)
    W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
    W.top = W:CreateTexture(nil, "BACKGROUND", nil, -1)
    W.top:SetPoint("TOPLEFT", 2, -2)
    W.top:SetPoint("TOPRIGHT", -2, -2)
    W.top:SetHeight(76)
    W.icon = W:CreateTexture(nil, "ARTWORK")
    W.icon:SetSize(52, 52)
    W.icon:SetPoint("TOPLEFT", 14, -14)
    W.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.tag = Label(W, 12, "OUTLINE")
    W.tag:SetPoint("TOPLEFT", 78, -14)
    W.title = Label(W, 24, "THICKOUTLINE")
    W.title:SetPoint("TOPLEFT", 78, -30)
    W.lvl = Label(W, 13, "OUTLINE")
    W.lvl:SetPoint("TOPLEFT", 78, -58)
    W.lvl:SetTextColor(0.85, 0.85, 0.9)
    W.body = Label(W, 13)
    W.body:SetPoint("TOPLEFT", 16, -88)
    W.body:SetWidth(448)
    W.body:SetJustifyH("LEFT")
    W.body:SetSpacing(3)
    W.go = Button(170, "TAKE ME THERE", function() W:Hide() if shown then ns.PlaceNever(shown, false) ns.PlaceGo(shown) end end)
    W.go:SetPoint("BOTTOMLEFT", 14, 14)
    W.map = Button(96, "Show me", function()
        local pin = shown and ns.PlacePin(shown)
        local m = pin and ns.ZoneMapID and ns.ZoneMapID(pin[2])
        if pin and ns.PinDungeon and ns.PinDungeon(pin) then ns.P(("pinned %s: %s, %.1f, %.1f."):format(pin[1], pin[2], pin[3], pin[4])) end
        if m and WorldMapFrame and not InCombatLockdown() then ShowUIPanel(WorldMapFrame) pcall(WorldMapFrame.SetMapID, WorldMapFrame, m) end
    end)
    W.map:SetPoint("LEFT", W.go, "RIGHT", 6, 0)
    W.later = Button(76, "Later", function() W:Hide() end)
    W.later:SetPoint("LEFT", W.map, "RIGHT", 6, 0)
    W.no = Button(92, "Not for me", function()
        W:Hide()
        if shown then ns.PlaceNever(shown) ns.P(("won't bring up |cffffd200%s|r again. It stays on the list: |cffffd200/uplaces|r"):format(shown.name)) end
    end)
    W.no:SetPoint("LEFT", W.later, "RIGHT", 6, 0)
end
-- why: "new" (it's your time), "found" (you just walked in) or nil (you opened it)
function ns.PlaceCard(p, why)
    if type(p) == "string" then p = BY[p] end
    if not p then return end
    if not W then BuildCard() end
    shown = p
    local st = ns.PlaceState(p)
    local r, g, b = 1, 0.75, 0.2
    if p.kind == "dungeon" then r, g, b = 0.7, 0.5, 1 end
    W.edge:SetColorTexture(r, g, b, 1)
    W.top:SetColorTexture(r * 0.22, g * 0.22, b * 0.22, 1)
    W.icon:SetTexture(p.icon)
    W.tag:SetText(why == "found" and "YOU FOUND A NEW ZONE" or p.kind == "zone" and "NEW ZONE IN WOW FOREVER" or "NEW DUNGEON IN WOW FOREVER")
    W.tag:SetTextColor(r, g, b)
    W.title:SetText(p.name:upper())
    local lvl = Level()
    W.lvl:SetText(("Level %s%s"):format(p.range, why == "new" and (" - you're %d, it's time!"):format(lvl) or st == "been" and " - you've been there"
        or st == "later" and (" - come back at %d"):format(p.lo) or st == "past" and " - you've outgrown it" or ""))
    local t = { p.why }
    if why ~= "found" then t[#t + 1] = "|cffffd200Getting there:|r " .. ns.PlaceHow(p) end
    if p.care and why ~= "found" then t[#t + 1] = "|cffff8866Careful:|r " .. p.care end
    if why == "found" then
        t[#t + 1] = "|cffffd200Start at " .. p.stop[Side()][1] .. ":|r"
        for _, l in ipairs(p.arrive[Side()]) do t[#t + 1] = "- " .. l end
    else
        local list, names = ns.PlaceQuests(p), {}
        for _, x in ipairs(list) do
            if #names < 4 and x.st ~= "done" then
                names[#names + 1] = x.st == "log" and ("|cff66ff66%s|r (you have it)"):format(x.q[2])
                    or ("%s - %s%s%s"):format(x.q[2], x.q[5], x.q[6] and (", " .. x.q[6]) or "", x.miss and (" |cff999999(" .. x.miss .. ")|r") or "")
            end
        end
        if #names > 0 then
            t[#t + 1] = p.kind == "zone" and "|cffffd200Quests that lead there|r (nice to have, not needed):" or "|cffffd200Grab these first:|r"
            for _, n in ipairs(names) do t[#t + 1] = "- " .. n end
        end
    end
    W.body:SetText(table.concat(t, "\n"))
    W.go.t:SetText(why == "found" and "SHOW ME THE QUESTS" or p.kind == "dungeon" and "GET ME READY" or "TAKE ME THERE")
    W.go.edge:SetColorTexture(r, g, b, 1)
    W.go.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
    W.no:SetShown(why ~= "found")
    W:SetHeight(100 + (W.body:GetStringHeight() or 120) + 52)
    W:Show()
    W:Raise()
    if ns.ToFront then ns.ToFront(W) end
    if why and ns.Sfx then ns.Sfx("levelup") end
end

---------------------------------------------------------------------------
-- When to show it: level ups, login, and walking into a new zone. One card at a time, never in a fight or a dungeon
---------------------------------------------------------------------------
local quietUntil = 0
local function Busy()
    if InCombatLockdown() or (UnitIsDeadOrGhost and ns.Truthy(UnitIsDeadOrGhost("player"))) then return true end
    local ok, inside = pcall(IsInInstance)
    return ok and inside or (W and W:IsShown()) or false
end
local function Offer()
    db = db or ns.GetDB()
    local O = db.places
    if not O or Busy() or GetTime() < quietUntil then return end
    local mis = type(UglyUICharDB) == "table" and UglyUICharDB.mission
    if type(mis) == "table" and mis.kind == "place" then return end   -- already on the way to one
    for _, kind in ipairs({ "zone", "dungeon" }) do
        if (kind == "zone" and O.card) or (kind == "dungeon" and O.dungeons) then
            local best
            for _, p in ipairs(ns.PLACES) do
                if p.kind == kind and p.quiet ~= Side() and not Told()[p.key] and not Never()[p.key] and ns.PlaceState(p) == "now"
                    and (not best or (p.size or p.lo) > (best.size or best.lo)) then best = p end
            end
            if best then
                Told()[best.key] = true
                quietUntil = GetTime() + 900   -- the next one can wait
                ns.PlaceCard(best, "new")
                return
            end
        end
    end
end
local function Where()
    local ok, inside = pcall(IsInInstance)
    if ok and inside then
        local ok2, name = pcall(GetInstanceInfo)
        name = ok2 and Plain(ns.Known(name)) or ""
        for _, p in ipairs(ns.PLACES) do if p.dungeon and name ~= "" and (name == Plain(p.dungeon) or name == Plain(p.name)) then ns.PlaceBeen(p) end end
        return
    end
    if UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) then return end   -- just flying over
    local z = Plain(GetRealZoneText and GetRealZoneText())
    for _, p in ipairs(ns.PLACES) do
        if p.zone and z == Plain(p.zone) then
            local first = ns.PlaceState(p) ~= "been"
            if first and Level() >= p.lo - 3 and Level() <= p.hi then
                local mis = type(UglyUICharDB) == "table" and UglyUICharDB.mission
                local onWay = type(mis) == "table" and mis.kind == "place" and mis.place == p.key
                if not onWay then
                    if Busy() then return end   -- say it in a moment
                    ns.PlaceBeen(p)
                    Told()[p.key] = true
                    if db.places.found then ns.PlaceCard(p, "found") end
                end
            end
        end
    end
end
local function Look() db = db or ns.GetDB() if not (db and db.places) then return end pcall(Where) Offer() end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if e == "PLAYER_LEVEL_UP" then quietUntil = 0 C_Timer.After(6, Look) return end   -- after the level up fanfare
    if e == "PLAYER_ENTERING_WORLD" then C_Timer.After(12, Look) return end
    if e == "QUEST_ACCEPTED" then   -- the ones whose number we don't know are remembered by name
        local id = a2 or a1
        local ok, t = pcall(function() return C_QuestLog.GetTitleForQuestID(id) end)
        t = ok and ns.Known(t)
        if t then for _, p in ipairs(ns.PLACES) do for _, q in ipairs(p.quests) do if not q[1] and q[2] == t then Char("placesGot")[t] = true end end end end
        return
    end
    C_Timer.After(3, Look)
end)
for _, e in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_CONTROL_GAINED", "QUEST_ACCEPTED" }) do
    pcall(ev.RegisterEvent, ev, e)
end

SLASH_UGLYUIPLACES1 = "/uplaces"
SlashCmdList.UGLYUIPLACES = function()
    if ns.ShowPlaces then ns.ShowPlaces() return end
    for _, p in ipairs(ns.PLACES) do   -- the Attunements module is off: say it in chat
        local st = ns.PlaceState(p)
        ns.P(("%s (%s): %s"):format(p.name, p.range, st == "been" and "been there" or st == "now" and "|cff66ff66go now!|r" or st == "later" and "later" or "outgrown"))
    end
end

function M.init() db = ns.GetDB() end
function M.apply() db = ns.GetDB() end
