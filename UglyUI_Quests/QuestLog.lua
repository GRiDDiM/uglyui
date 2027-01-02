-- UglyUI - Quest log zones
-- Adds to the zone headers in the game's quest log (and the UglyUI tracker):
--   * how many quests you have in each zone, and how many are ready to turn in
--   * a highlight on the zone that's worth the most XP for you right now
--   * breadcrumb quests: "»" on the zone a quest sends you to, "new" if you've never been there
-- Settings: /ugly > Quests > Quest log

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "quests",   -- shares the Quests settings table
    defaults = {
        logCounts    = true,   -- "4" on each zone header
        logReady     = true,   -- "+1 done" for quests ready to turn in
        logTips      = true,   -- tooltip on zone headers
        logFocus     = true,   -- highlight the best XP zone
        logSkipGroup = true,   -- dungeons, raids and battlegrounds can't be the focus
        logHere      = 30,     -- % bonus for the zone you're standing in (no travel)
        logTracker   = true,   -- star / breadcrumb marks in the UglyUI tracker too
        logBread     = true,   -- breadcrumb marks
        logMap       = true,   -- focus + breadcrumb marks on continent maps
        lfgButtons   = true,   -- LFG / LFM buttons on quest details in the quest log
        lfgChannel   = "auto", -- "auto" (Trade in a capital, else General), "general", "trade", "lfg"
        lfgMe        = true,   -- "- lvl 21 Shaman" on LFG posts
        lfmTank      = true,
        lfmHeal      = true,
        lfmDps       = 2,
        radar        = true,   -- watch chat for people grouping for your quests
        radarPop     = true,   -- open the radar when someone shows up
        radarSound   = true,
        radarPoint   = nil,
        lfgFinder    = true,   -- "Group quests" button on the quest log (the panel itself starts closed)
        skip         = {},     -- quests you chose to skip: [questID] = title. Left out of counts, focus and the tracker,
                               -- never auto-accepted again
        skipHints    = true,   -- point out quests that look worth skipping (gray, or for a dungeon you've outgrown)
        skipChains   = true,   -- ...and quests that don't lead to any dungeon quest or attunement ("skippable")
        skipTags     = true,   -- a "skip?" tag on those quests' rows in the quest log
        skipBoxes    = true,   -- a skip checkbox on each zone header (the whole zone at once)
        dropped      = {},     -- skipped quests you abandoned: [questID] = { t = title, l = level, at = time(), g = giver }
        logDungeons  = true,   -- purple bar + skull on dungeon / raid headers (quest log and tracker)
        logDiffColor = true,   -- zone names in the quest log take the color of their quests' average difficulty
    },
}
ns.RegisterModule(M)

local STAR  = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:13:13:0:0|t"
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t"
local CRUMB = "|cff55ccff»|r"
local SKULL = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0|t"

---------------------------------------------------------------------------
-- What is a zone (and what isn't)
---------------------------------------------------------------------------
local ZONE_LEVELS = {
    ["Elwynn Forest"] = { 1, 10 }, ["Dun Morogh"] = { 1, 10 }, ["Teldrassil"] = { 1, 10 }, ["Durotar"] = { 1, 10 },
    ["Mulgore"] = { 1, 10 }, ["Tirisfal Glades"] = { 1, 10 }, ["Westfall"] = { 10, 20 }, ["Loch Modan"] = { 10, 20 },
    ["Darkshore"] = { 10, 20 }, ["The Barrens"] = { 10, 25 }, ["Silverpine Forest"] = { 10, 20 },
    ["Redridge Mountains"] = { 15, 25 }, ["Stonetalon Mountains"] = { 15, 27 }, ["Ashenvale"] = { 18, 30 },
    ["Duskwood"] = { 18, 30 }, ["Hillsbrad Foothills"] = { 20, 30 }, ["Wetlands"] = { 20, 30 },
    ["Thousand Needles"] = { 25, 35 }, ["Alterac Mountains"] = { 30, 40 }, ["Arathi Highlands"] = { 30, 40 },
    ["Desolace"] = { 30, 40 }, ["Stranglethorn Vale"] = { 30, 45 }, ["Dustwallow Marsh"] = { 35, 45 },
    ["Badlands"] = { 35, 45 }, ["Swamp of Sorrows"] = { 35, 45 }, ["Feralas"] = { 40, 50 }, ["Tanaris"] = { 40, 50 },
    ["The Hinterlands"] = { 40, 50 }, ["Searing Gorge"] = { 43, 50 }, ["Azshara"] = { 45, 55 },
    ["Blasted Lands"] = { 45, 55 }, ["Un'Goro Crater"] = { 48, 55 }, ["Felwood"] = { 48, 55 },
    ["Burning Steppes"] = { 50, 58 }, ["Western Plaguelands"] = { 51, 58 }, ["Eastern Plaguelands"] = { 53, 60 },
    ["Winterspring"] = { 53, 60 }, ["Deadwind Pass"] = { 55, 60 }, ["Moonglade"] = { 55, 60 }, ["Silithus"] = { 55, 60 },
}
local CITIES = { "Stormwind City", "Ironforge", "Darnassus", "Orgrimmar", "Thunder Bluff", "Undercity" }

-- towns and places a quest text names instead of the zone
local PLACES = {
    ["Darkshire"] = "Duskwood", ["Raven Hill"] = "Duskwood", ["Lakeshire"] = "Redridge Mountains",
    ["Sentinel Hill"] = "Westfall", ["Moonbrook"] = "Westfall", ["Goldshire"] = "Elwynn Forest",
    ["Menethil Harbor"] = "Wetlands", ["Menethil"] = "Wetlands", ["Thelsamar"] = "Loch Modan", ["Kharanos"] = "Dun Morogh",
    ["Southshore"] = "Hillsbrad Foothills", ["Tarren Mill"] = "Hillsbrad Foothills", ["Refuge Pointe"] = "Arathi Highlands",
    ["Hammerfall"] = "Arathi Highlands", ["Booty Bay"] = "Stranglethorn Vale", ["Grom'gol"] = "Stranglethorn Vale",
    ["Rebel Camp"] = "Stranglethorn Vale", ["Nesingwary"] = "Stranglethorn Vale",
    ["Nethergarde Keep"] = "Blasted Lands", ["Stonard"] = "Swamp of Sorrows", ["Kargath"] = "Badlands",
    ["Thorium Point"] = "Searing Gorge", ["Morgan's Vigil"] = "Burning Steppes", ["Chillwind Camp"] = "Western Plaguelands",
    ["Light's Hope"] = "Eastern Plaguelands", ["Aerie Peak"] = "The Hinterlands", ["Revantusk"] = "The Hinterlands",
    ["Auberdine"] = "Darkshore", ["Astranaar"] = "Ashenvale", ["Splintertree"] = "Ashenvale", ["Dolanaar"] = "Teldrassil",
    ["Stonetalon Peak"] = "Stonetalon Mountains", ["Sun Rock Retreat"] = "Stonetalon Mountains",
    ["Nijel's Point"] = "Desolace", ["Shadowprey Village"] = "Desolace", ["Theramore"] = "Dustwallow Marsh",
    ["Brackenwall"] = "Dustwallow Marsh", ["Ratchet"] = "The Barrens", ["The Crossroads"] = "The Barrens",
    ["Camp Taurajo"] = "The Barrens", ["Freewind Post"] = "Thousand Needles", ["Gadgetzan"] = "Tanaris",
    ["Feathermoon"] = "Feralas", ["Camp Mojache"] = "Feralas", ["Marshal's Refuge"] = "Un'Goro Crater",
    ["Everlook"] = "Winterspring", ["Talonbranch Glade"] = "Felwood", ["Bloodvenom Post"] = "Felwood",
    ["Cenarion Hold"] = "Silithus", ["Bloodhoof Village"] = "Mulgore", ["Razor Hill"] = "Durotar",
    ["Sen'jin Village"] = "Durotar", ["Brill"] = "Tirisfal Glades", ["The Sepulcher"] = "Silverpine Forest",
    ["Stormwind"] = "Stormwind City", ["Hinterlands"] = "The Hinterlands", ["Barrens"] = "The Barrens",
}

-- quest log headers that are instances or battlegrounds
local GROUP_HEADERS = {}
for _, n in ipairs({ "Ragefire Chasm", "Wailing Caverns", "The Deadmines", "Deadmines", "Shadowfang Keep",
    "Blackfathom Deeps", "The Stockade", "Stormwind Stockade", "Gnomeregan", "Razorfen Kraul", "Scarlet Monastery",
    "Razorfen Downs", "Uldaman", "Zul'Farrak", "Maraudon", "Sunken Temple", "The Temple of Atal'Hakkar",
    "Blackrock Depths", "Blackrock Spire", "Lower Blackrock Spire", "Upper Blackrock Spire", "Dire Maul",
    "Scholomance", "Stratholme", "Molten Core", "Onyxia's Lair", "Blackwing Lair", "Zul'Gurub", "Ruins of Ahn'Qiraj",
    "Ahn'Qiraj", "Temple of Ahn'Qiraj", "Naxxramas", "Warsong Gulch", "Arathi Basin", "Alterac Valley",
    "Battlegrounds", "Dungeon", "Dungeons", "Raid", "Raids" }) do GROUP_HEADERS[n] = true end

-- dungeon and raid headers (not battlegrounds or the generic group headers): marked purple
local NOT_DUNGEON = { ["Warsong Gulch"] = true, ["Arathi Basin"] = true, ["Alterac Valley"] = true, ["Battlegrounds"] = true }
local function DNorm(n) return ((n or ""):lower():gsub("^the ", ""):gsub("[^%a]", "")) end
local dungeonNames
local function IsDungeonHeader(name)
    if not name or NOT_DUNGEON[name] then return false end
    if GROUP_HEADERS[name] then return true end
    if not dungeonNames then   -- plus every instance the gear check knows (WoW Forever's own ones too)
        dungeonNames = {}
        for _, d in ipairs(ns.GEAR_CHECK_INSTANCES or {}) do dungeonNames[DNorm(d[1])] = true end
    end
    return dungeonNames[DNorm(name)] or false
end

-- class, profession and event headers: counted, but never the focus
local OTHER_HEADERS = {}
for _, n in ipairs({ "First Aid", "Cooking", "Fishing", "Alchemy", "Blacksmithing", "Enchanting", "Engineering",
    "Herbalism", "Leatherworking", "Mining", "Skinning", "Tailoring", "Seasonal", "Special", "Miscellaneous",
    "Epic", "Reputation", "Darkmoon Faire", "Lunar Festival", "Hallow's End", "Winter Veil", "Midsummer" }) do
    OTHER_HEADERS[n] = true
end
for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    for _, n in pairs(t) do OTHER_HEADERS[n] = true end
end

-- quest tags that mean "not a solo quest"
local TAG_GROUP, TAG_PVP, TAG_RAID, TAG_DUNGEON = 1, 41, 62, 81

---------------------------------------------------------------------------
-- Zone name -> map ID (for "have I been there?")
---------------------------------------------------------------------------
local zoneMaps
local function ZoneMaps()
    if zoneMaps then return zoneMaps end
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not (m and C_Map.GetMapInfo and C_Map.GetMapChildrenInfo) then return {} end
    local top, guard = m, 0
    while guard < 8 do
        guard = guard + 1
        local info = C_Map.GetMapInfo(top)
        if not info or not info.parentMapID or info.parentMapID == 0 then break end
        top = info.parentMapID
    end
    local out = {}
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, top, ZONE, true)
    if ok and type(kids) == "table" then
        for _, k in ipairs(kids) do if k.name and not out[k.name] then out[k.name] = k.mapID end end
    end
    if next(out) then zoneMaps = out end
    return out
end

local function ZoneRange(name)
    local id = ZoneMaps()[name]
    if id and C_Map.GetMapLevels then
        local ok, lo, hi = pcall(C_Map.GetMapLevels, id)
        if ok and type(lo) == "number" and type(hi) == "number" and hi > 0 then return lo, hi end
    end
    local t = ZONE_LEVELS[name]
    if t then return t[1], t[2] end
end

local isCity = {}
for _, c in ipairs(CITIES) do isCity[c] = true end

-- true = never been there, false = been there, nil = can't tell
local function NeverVisited(name)
    if isCity[name] then return false end
    if name == (GetRealZoneText and GetRealZoneText()) then return false end
    local id = ZoneMaps()[name]
    if not (id and C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures) then return nil end
    local ok, t = pcall(C_MapExplorationInfo.GetExploredMapTextures, id)
    if not ok or type(t) ~= "table" then return nil end
    return #t == 0
end

---------------------------------------------------------------------------
-- Reading the log
---------------------------------------------------------------------------
local function NumEntries()
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then return (C_QuestLog.GetNumQuestLogEntries()) or 0 end
    return GetNumQuestLogEntries and (GetNumQuestLogEntries()) or 0
end

local function Entry(i)
    if C_QuestLog and C_QuestLog.GetInfo then
        local t = C_QuestLog.GetInfo(i)
        if not t then return end
        local done = t.questID and C_QuestLog.IsComplete and C_QuestLog.IsComplete(t.questID)
        return t.title, t.level, t.isHeader, t.questID, done, t.isHidden
    elseif GetQuestLogTitle then
        local title, level, _, isHeader, _, isComplete, _, qid = GetQuestLogTitle(i)
        return title, level, isHeader, qid, isComplete == 1
    end
end

-- objectives: count, fraction done
local function Progress(qid, i)
    local n, sum = 0, 0
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                if o.text and o.text ~= "" then
                    n = n + 1
                    if o.finished then sum = sum + 1
                    elseif o.numRequired and o.numRequired > 0 then sum = sum + (o.numFulfilled or 0) / o.numRequired end
                end
            end
            return n, n > 0 and sum / n or 0
        end
    end
    if GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for j = 1, GetNumQuestLeaderBoards(i) or 0 do
            local text, _, finished = GetQuestLogLeaderBoard(j, i)
            if text then
                n = n + 1
                local have, need = text:match("(%d+)%s*/%s*(%d+)")
                if finished then sum = sum + 1
                elseif have and tonumber(need) > 0 then sum = sum + tonumber(have) / tonumber(need) end
            end
        end
    end
    return n, n > 0 and sum / n or 0
end

local function Tag(qid)
    if C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local ok, t = pcall(C_QuestLog.GetQuestTagInfo, qid)
        if ok and type(t) == "table" then return t.tagID end
    end
    if GetQuestTagInfo then
        local ok, id = pcall(GetQuestTagInfo, qid)
        if ok then return type(id) == "table" and id.tagID or id end
    end
end

-- rough classic quest XP when the game won't say
local function EstimateXP(level, p)
    level = (level and level > 0) and level or p
    local xp = 100 + 60 * level + 1.2 * level * level
    local under = p - level
    -- quests pay in full until you're 5 levels above them, then 20% less per level
    if under >= 10 then xp = xp * 0.1
    elseif under >= 6 then xp = xp * (1 - 0.2 * (under - 5)) end
    return math.floor(xp)
end

local function ApiXP(qid)
    if not GetQuestLogRewardXP then return end
    local ok, xp = pcall(GetQuestLogRewardXP, qid)
    if ok and type(xp) == "number" and xp > 0 then return xp end
end

---------------------------------------------------------------------------
-- Breadcrumbs: quests with nothing to do but "go talk to someone, somewhere"
---------------------------------------------------------------------------
local destCache, textSeen = {}, {}   -- [qid] = zone or false; [text] = qid (catches APIs that ignore the index)
local NAMES                           -- every name we look for, longest first

local function Names()
    if NAMES then return NAMES end
    local set = {}
    for z in pairs(ZONE_LEVELS) do set[z] = z end
    for _, c in ipairs(CITIES) do set[c] = c end
    for p, z in pairs(PLACES) do set[p] = z end
    for z in pairs(ZoneMaps()) do if not set[z] then set[z] = z end end
    local list = {}
    for k, v in pairs(set) do list[#list + 1] = { k:lower(), v } end
    table.sort(list, function(a, b) return #a[1] > #b[1] end)
    if zoneMaps then NAMES = list end
    return list
end

-- first zone (or town) named in the text
local function FindZone(text)
    if type(text) ~= "string" or text == "" then return end
    text = text:lower()
    local best, at
    for _, e in ipairs(Names()) do
        local s = text:find(e[1], 1, true)
        if s and (not at or s < at) then best, at = e[2], s end
    end
    return best
end

local function MapName(map)
    local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    if info and info.mapType == ZONE then return info.name end
end

local function Destination(qid, i, title)
    if destCache[qid] ~= nil then return destCache[qid] or nil end
    local dest
    if GetQuestLogQuestText then
        local ok, desc, obj = pcall(GetQuestLogQuestText, i)
        if ok and (obj or desc) then
            local key = (obj or "") .. "|" .. (desc or "")
            if textSeen[key] and textSeen[key] ~= qid then
                key = nil   -- the game handed back another quest's text: don't trust it
            else
                textSeen[key] = qid
                dest = FindZone(obj) or FindZone(title) or FindZone(desc)
            end
        end
    end
    dest = dest or FindZone(title)
    if not dest and C_QuestLog.GetNextWaypoint then
        local ok, map = pcall(C_QuestLog.GetNextWaypoint, qid)
        if ok then dest = MapName(map) end
    end
    if not dest and db and db.quests.enders_db and db.quests.enders_db[qid] then
        dest = MapName(db.quests.enders_db[qid].m)
    end
    destCache[qid] = dest or false
    return dest
end

---------------------------------------------------------------------------
-- The analysis
---------------------------------------------------------------------------
local info = { zones = {}, byName = {}, crumbs = {}, focus = nil, skipped = {}, hints = {} }
local skippedList = {}
local dirty = true
local lastFocus

-- difficulty of one quest: 4 red, 3 orange, 2 yellow, 1 green, 0 grey (same rules as the level colors)
local DIFF_RGB = {
    [0] = { 0.6, 0.6, 0.6 }, [1] = { 0.35, 0.95, 0.35 }, [2] = { 1, 0.9, 0.2 }, [3] = { 1, 0.55, 0.2 }, [4] = { 1, 0.25, 0.2 },
}
local function Difficulty(level, p)
    if not level or level <= 0 then return end
    local d = level - p
    if d >= 5 then return 4 elseif d >= 3 then return 3 elseif d >= -2 then return 2 end
    local trivial = ns.QuestIsTrivialLevel and ns.QuestIsTrivialLevel(level)
    return trivial and 0 or 1
end

local function Analyze()
    dirty = false
    local Q = db.quests
    local p = UnitLevel("player") or 1
    local here = GetRealZoneText and GetRealZoneText() or ""
    local zones, byName, crumbs = {}, {}, {}
    local cur
    local quests = {}
    skippedList = {}
    for i = 1, NumEntries() do
        local title, level, isHeader, qid, done, hidden = Entry(i)
        if isHeader then
            cur = byName[title or "?"]
            if not cur then
                cur = { name = title or "?", n = 0, ready = 0, xp = 0, score = 0, lo = nil, hi = nil,
                        crumbsIn = {}, crumbsOut = {}, group = 0 }
                zones[#zones + 1] = cur
                byName[cur.name] = cur
            end
        elseif qid and title and not hidden then
            if not cur then
                cur = { name = "Quests", n = 0, ready = 0, xp = 0, score = 0, crumbsIn = {}, crumbsOut = {}, group = 0 }
                zones[#zones + 1] = cur byName[cur.name] = cur
            end
            local nObj, frac = Progress(qid, i)
            if not done and nObj > 0 and frac >= 1 then done = true end
            local q = { id = qid, i = i, title = title, level = level, done = done, nObj = nObj, frac = frac,
                        zone = cur, tag = Tag(qid), api = ApiXP(qid) }
            if Q.skip and Q.skip[qid] then
                q.skipped = true
                skippedList[#skippedList + 1] = q
            else
            quests[#quests + 1] = q
            cur.n = cur.n + 1
            if done then cur.ready = cur.ready + 1 end
            local df = Difficulty(level, p)
            if df then
                -- quests still to do decide the color; finished ones only count when that's all there is
                if done then cur.dSumDone = (cur.dSumDone or 0) + df cur.dNDone = (cur.dNDone or 0) + 1
                else cur.dSum = (cur.dSum or 0) + df cur.dN = (cur.dN or 0) + 1 end
            end
            if level and level > 0 then
                cur.lo = math.min(cur.lo or level, level)
                cur.hi = math.max(cur.hi or level, level)
            end
            if q.tag == TAG_DUNGEON or q.tag == TAG_RAID or q.tag == TAG_PVP then cur.group = cur.group + 1 end
            -- breadcrumb: nothing to kill or collect, not done yet
            if Q.logBread and not done and nObj == 0 then
                local dest = Destination(qid, i, title)
                if dest then
                    q.crumb = dest
                    crumbs[#crumbs + 1] = q
                end
            end
            end   -- not skipped
        end
    end

    -- the game's XP numbers, unless it gave the same number for everything (old API reading the selected quest)
    local first, same, nApi = nil, true, 0
    for _, q in ipairs(quests) do
        if q.api then nApi = nApi + 1 if first and q.api ~= first then same = false end first = first or q.api end
    end
    local useApi = nApi > 0 and not (same and nApi > 2)

    for _, q in ipairs(quests) do
        local xp = (useApi and q.api) or EstimateXP(q.level, p)
        q.xp = xp
        local z = q.zone
        local w = q.done and 1.15 or (0.5 + 0.5 * q.frac)
        local d = (q.level or p) - p
        if d >= 5 then w = w * 0.1 elseif d >= 3 then w = w * 0.7 end
        if q.tag == TAG_GROUP then w = w * 0.6 end
        if q.tag == TAG_DUNGEON or q.tag == TAG_RAID or q.tag == TAG_PVP then w = 0 end
        if not q.done then z.xp = z.xp + xp end
        if q.crumb and q.crumb ~= z.name then
            -- the XP waits where the breadcrumb ends
            local dz = byName[q.crumb]
            if dz then dz.score = dz.score + xp * 0.8 end
        else
            z.score = z.score + xp * w
        end
    end

    for _, q in ipairs(crumbs) do
        local dz = byName[q.crumb]
        if dz then dz.crumbsIn[#dz.crumbsIn + 1] = q end
        if q.crumb ~= q.zone.name then q.zone.crumbsOut[#q.zone.crumbsOut + 1] = q end
    end

    -- pick the focus
    local best
    for _, z in ipairs(zones) do
        z.isGroup = GROUP_HEADERS[z.name] or (z.n > 0 and z.group * 2 >= z.n)
        z.isOther = OTHER_HEADERS[z.name]
        z.isDungeon = IsDungeonHeader(z.name)
        local s, n = z.dSum, z.dN
        if not n or n == 0 then s, n = z.dSumDone, z.dNDone end
        z.diff = (n and n > 0) and math.floor(s / n + 0.5) or nil
        z.rlo, z.rhi = ZoneRange(z.name)
        z.new = (#z.crumbsIn > 0) and NeverVisited(z.name) or nil
        if z.name == here then z.score = z.score * (1 + (Q.logHere or 30) / 100) end
        if z.rhi and z.rhi < p - 2 then z.score = z.score * 0.8 end
        if z.rlo and z.rlo > p + 3 then z.score = z.score * 0.6 end
        local can = z.score > 0 and not z.isOther and not (Q.logSkipGroup and z.isGroup)
        if can and (not best or z.score > best.score) then best = z end
    end
    -- don't flip-flop between two close zones
    local keep = lastFocus and byName[lastFocus]
    if best and keep and keep ~= best and keep.score > 0 and keep.score * 1.1 >= best.score
       and not keep.isOther and not (Q.logSkipGroup and keep.isGroup) then best = keep end
    -- you picked one yourself (/ufocus), or a quest mission is working through one
    local mine = ns.FocusZone and ns.FocusZone() or ns.MissionZone and ns.MissionZone()
    if mine and byName[mine] and byName[mine].n > 0 then best = byName[mine] end
    local changed = (best and best.name) ~= lastFocus
    lastFocus = best and best.name
    -- quests that look worth skipping, and why
    local hints = {}
    for _, q in ipairs(quests) do
        q.hint = ns.QuestSkipHint and ns.QuestSkipHint(q, p) or nil
        if q.hint then hints[#hints + 1] = q end
    end
    info = { zones = zones, byName = byName, crumbs = crumbs, focus = Q.logFocus and best or nil, quests = quests,
             skipped = skippedList, hints = hints }
    if changed and ns.QuestsChanged then ns.QuestsChanged() end
    return info
end

local function Info()
    if not db then return info end
    if dirty then ns.Try("Quest log", Analyze) end
    return info
end
ns.QuestZoneInfo = Info

-- crumbs that end in a zone with no header of its own
local function OrphanCrumb(name)
    local I = Info()
    if I.byName[name] then return end
    for _, q in ipairs(I.crumbs) do if q.crumb == name then return q end end
end

---------------------------------------------------------------------------
-- Marks other parts of UglyUI use
---------------------------------------------------------------------------
-- prefix for zone rows in the UglyUI tracker
function ns.QuestZoneMark(name)
    if not (db and db.quests.logTracker) then return "" end
    local I = Info()
    local z = I.byName[name]
    if not z then return "" end
    local s = ""
    if I.focus == z then s = STAR .. " " end
    if db.quests.logBread and #z.crumbsIn > 0 then s = s .. CRUMB .. " " end
    if db.quests.logDungeons and z.isDungeon then s = s .. SKULL .. " |cffc58cff" end   -- the name after it turns purple
    return s
end

-- extra line under a zone's level range on continent maps
function ns.QuestZoneMapTag(name)
    if not (db and db.quests.logMap) then return "" end
    local I = Info()
    local z = I.byName[name]
    local parts = {}
    if z and I.focus == z then parts[#parts + 1] = STAR end
    if db.quests.logBread then
        local crumb = (z and #z.crumbsIn > 0) or OrphanCrumb(name)
        if crumb then
            parts[#parts + 1] = NeverVisited(name) and (CRUMB .. " |cff55ccffnew|r") or CRUMB
        end
    end
    if #parts == 0 then return "" end
    return "\n" .. table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- The game's quest log: decorate the zone headers
---------------------------------------------------------------------------
local function HeaderFrames()
    local out = {}
    local sf = _G.QuestScrollFrame
    if sf then
        for _, key in ipairs({ "headerFramePool", "campaignHeaderFramePool", "campaignHeaderMinimalFramePool" }) do
            local pool = sf[key]
            if pool and pool.EnumerateActive then for f in pool:EnumerateActive() do out[#out + 1] = f end end
        end
        if #out == 0 then
            local function walk(fr, depth)
                for _, c in ipairs({ fr:GetChildren() }) do
                    if c.questLogIndex then out[#out + 1] = c
                    elseif depth < 4 then walk(c, depth + 1) end
                end
            end
            walk(sf, 1)
        end
    end
    -- the old quest log window
    for k = 1, (QUESTS_DISPLAYED or 27) do
        local b = _G["QuestLogTitle" .. k] or _G["QuestLogListScrollFrameButton" .. k]
        if not b then break end
        if b:IsShown() then out[#out + 1] = b end
    end
    return out
end

local function HeaderName(f)
    local idx = f.questLogIndex or (f.GetID and f:GetID())
    if idx and idx > 0 then
        local title, _, isHeader = Entry(idx)
        if isHeader then return title end
        if title and not f.questLogIndex then return end   -- an old-log quest row, not a header
    end
    local fs = f.ButtonText or f.Text or (f.GetFontString and f:GetFontString())
    local t = fs and fs.GetText and fs:GetText()
    if t then return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
end

local function Tooltip(f)
    if not (db and db.quests.logTips) then return end
    local z = f.uuiZoneName and Info().byName[f.uuiZoneName]
    if not z then return end
    if not GameTooltip:IsOwned(f) then GameTooltip:SetOwner(f, "ANCHOR_RIGHT") GameTooltip:ClearLines() GameTooltip:AddLine(z.name) end
    local I = Info()
    local line = ("%d quest%s"):format(z.n, z.n == 1 and "" or "s")
    if z.ready > 0 then line = line .. (", |cff44ff66%d ready to turn in|r"):format(z.ready) end
    GameTooltip:AddLine(line, 1, 1, 1)
    if z.lo then GameTooltip:AddLine(("Quest levels %s"):format(z.lo == z.hi and z.lo or (z.lo .. "-" .. z.hi)), 0.8, 0.8, 0.8) end
    if z.rlo then GameTooltip:AddLine(("Zone levels %d-%d"):format(z.rlo, z.rhi), 0.8, 0.8, 0.8) end
    if z.xp > 0 then GameTooltip:AddLine(("About %s XP left here"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(z.xp) or z.xp), 0.6, 0.8, 1) end
    if I.focus == z then
        GameTooltip:AddLine(STAR .. " Best XP right now", 1, 0.82, 0)
    elseif z.isGroup then
        GameTooltip:AddLine("Dungeon / group content - not picked as the focus", 0.6, 0.6, 0.6)
    elseif z.isOther then
        GameTooltip:AddLine("Not a zone - not picked as the focus", 0.6, 0.6, 0.6)
    end
    for _, q in ipairs(z.crumbsIn) do
        GameTooltip:AddLine(("%s Breadcrumb: %s"):format(CRUMB, q.title), 0.35, 0.8, 1, true)
    end
    if z.new then GameTooltip:AddLine("You haven't been here yet", 0.35, 0.8, 1) end
    for _, q in ipairs(z.crumbsOut) do
        local nv = NeverVisited(q.crumb)
        GameTooltip:AddLine(("%s %s sends you to %s%s"):format(CRUMB, q.title, q.crumb, nv and " (new zone)" or ""), 0.35, 0.8, 1, true)
    end
    GameTooltip:Show()
end

local function Deco(f)
    local d = f.uuiZone
    if d then return d end
    d = CreateFrame("Frame", nil, f)
    d:SetAllPoints()
    d:SetFrameLevel(f:GetFrameLevel() + 2)
    d.fill = d:CreateTexture(nil, "BACKGROUND")
    d.fill:SetPoint("TOPLEFT", 1, -1) d.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    d.fill:SetColorTexture(1, 0.82, 0, 1)
    d.fill:SetBlendMode("ADD")
    d.edge = d:CreateTexture(nil, "ARTWORK")
    d.edge:SetPoint("TOPLEFT", 0, -1) d.edge:SetPoint("BOTTOMLEFT", 0, 1) d.edge:SetWidth(3)
    d.star = d:CreateTexture(nil, "OVERLAY")
    d.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    d.skull = d:CreateTexture(nil, "OVERLAY")
    d.skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    d.skull:SetSize(14, 14)
    d.skull:SetPoint("RIGHT", d, "LEFT", -2, 0)
    d.skull:Hide()
    d.star:SetSize(14, 14)
    d.star:SetPoint("RIGHT", d, "LEFT", -2, 0)
    d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.text:SetJustifyH("RIGHT")
    local anchor = f.CollapseButton
    if anchor then d.text:SetPoint("RIGHT", anchor, "LEFT", -6, 0) else d.text:SetPoint("RIGHT", d, "RIGHT", -26, 0) end
    f.uuiZone = d
    if f.HookScript then
        f:HookScript("OnEnter", function(self) ns.Try("Quest log", Tooltip, self) end)
        f:HookScript("OnLeave", function(self) if self.uuiZoneName and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    end
    return d
end

-- quest rows: a "skip?" tag on quests that look worth skipping, and why in their tooltip
local function QuestRows()
    local out = {}
    local sf = _G.QuestScrollFrame
    if sf then
        for _, key in ipairs({ "titleFramePool", "questTitleFramePool" }) do
            local pool = sf[key]
            if pool and pool.EnumerateActive then
                for f in pool:EnumerateActive() do if f.questID then out[#out + 1] = { f, f.questID } end end
            end
        end
        if #out == 0 then
            local function walk(fr, depth)
                for _, c in ipairs({ fr:GetChildren() }) do
                    if c.questID and c:IsShown() then out[#out + 1] = { c, c.questID }
                    elseif depth < 4 then walk(c, depth + 1) end
                end
            end
            walk(sf, 1)
        end
    end
    for k = 1, (QUESTS_DISPLAYED or 27) do
        local b = _G["QuestLogTitle" .. k] or _G["QuestLogListScrollFrameButton" .. k]
        if not b then break end
        if b:IsShown() and b.GetID then
            local _, _, isHeader, qid = Entry(b:GetID())
            if qid and not isHeader then out[#out + 1] = { b, qid } end
        end
    end
    return out
end

local function RowTip(self)
    if not GameTooltip:IsOwned(self) then return end
    if self.uuiSkipped then
        GameTooltip:AddLine("On your Skip list (left out of the tracker). Unskip it in the Skip list or its details.", 0.7, 0.7, 0.7, true)
    elseif self.uuiSkipWhy then
        GameTooltip:AddLine("Skip? " .. self.uuiSkipWhy, 1, 0.6, 0.25, true)
        GameTooltip:AddLine("Open the Skip list (map's top bar) to skip it. The checkmark on this row only tracks the quest.", 0.6, 0.6, 0.65, true)
    else return end
    GameTooltip:Show()
end

-- every quest in the log by id (skipped ones too), so the skip boxes can find titles and zones
local function AllById()
    local I, out = Info(), {}
    for _, q in ipairs(I.quests or {}) do out[q.id] = q end
    for _, q in ipairs(I.skipped or {}) do out[q.id] = q end
    return out
end

-- a small orange-tinted skip checkbox: checked = on the skip list. Kept apart from the game's own
-- tracking checkmark, which only tracks / untracks and never touches the skip list.
local function SkipBox(parent, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(18, 18)
    c:SetFrameLevel(parent:GetFrameLevel() + 6)
    local ck = c.GetCheckedTexture and c:GetCheckedTexture()
    if ck then ck:SetVertexColor(1, 0.55, 0.2) end
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Skip list")
        GameTooltip:AddLine(type(tip) == "function" and tip(self) or tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function DecorateRows()
    local Q = db.quests
    local byId = {}
    if Q.skipTags and Q.skipHints then
        for _, q in ipairs(Info().quests or {}) do if q.hint then byId[q.id] = q.hint end end
    end
    for _, r in ipairs(QuestRows()) do
        local f, qid = r[1], r[2]
        local why = byId[qid]
        local skipped = Q.skipTags and Q.skip[qid] and true or false
        f.uuiSkipWhy = why
        f.uuiSkipped = skipped
        if f.uuiSkipBox then f.uuiSkipBox:Hide() end   -- old per-row box (two checkboxes per quest was confusing)
        if (why or skipped) and not f.uuiSkipTag then
            local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            t:SetPoint("RIGHT", f, "RIGHT", -4, 0)
            f.uuiSkipTag = t
            if f.HookScript then f:HookScript("OnEnter", function(self) ns.Try("Quest log", RowTip, self) end) end
        end
        if f.uuiSkipTag then
            if skipped then
                f.uuiSkipTag:SetText("skipped") f.uuiSkipTag:SetTextColor(0.6, 0.6, 0.6)
            elseif why then
                f.uuiSkipTag:SetText("skip list?") f.uuiSkipTag:SetTextColor(1, 0.55, 0.2)
            end
            f.uuiSkipTag:SetShown(skipped or (why and true) or false)
        end
    end
end

-- zone header boxes: checked when every quest under that header is skipped; clicking skips / unskips them all
local function HeaderBoxClick(self)
    local name = self.uuiZoneName
    if not name then return end
    local list = {}
    for _, q in pairs(AllById()) do if q.zone and q.zone.name == name then list[#list + 1] = q end end
    if ns.QuestSkipSet then ns.QuestSkipSet(list, self:GetChecked() and true or false, name) end
end

local function DecorateHeaderBox(f, name)
    local Q = db.quests
    local total, skipped = 0, 0
    if Q.skipBoxes and name then
        for _, q in pairs(AllById()) do
            if q.zone and q.zone.name == name then
                total = total + 1
                if Q.skip[q.id] then skipped = skipped + 1 end
            end
        end
    end
    if total == 0 then
        if f.uuiSkipBox then f.uuiSkipBox:Hide() end
        return false
    end
    if not f.uuiSkipBox then
        local c = SkipBox(f, function(self)
            return (self:GetChecked() and "Every quest here is skipped. Untick to bring them all back."
                or "Tick to skip every quest under this header.")
                .. " Skipping only hides quests from your tracker - nothing is abandoned."
        end)
        local anchor = f.CollapseButton
        if anchor then c:SetPoint("RIGHT", anchor, "LEFT", -2, 0) else c:SetPoint("RIGHT", f, "RIGHT", -4, 0) end
        c:SetScript("OnClick", HeaderBoxClick)
        f.uuiSkipBox = c
    end
    local c = f.uuiSkipBox
    c.uuiZoneName = name
    c:SetChecked(skipped == total)
    c:SetAlpha((skipped > 0 and skipped < total) and 0.6 or 1)   -- some skipped: dimmed, unchecked
    c:Show()
    return true
end

-- the zone name's own text, colored by difficulty (put back when the setting is off)
local function HeaderFS(f) return f.ButtonText or f.Text or (f.GetFontString and f:GetFontString()) end
local function ColorHeader(f, z)
    local fs = HeaderFS(f)
    if not (fs and fs.SetTextColor) then return end
    local c = db.quests.logDiffColor and z and z.diff and DIFF_RGB[z.diff]
    if c then
        if not f.uuiOrigRGB then f.uuiOrigRGB = { fs:GetTextColor() } end
        f.uuiDiffRGB = c
        fs:SetTextColor(c[1], c[2], c[3])
    else
        f.uuiDiffRGB = nil
        if f.uuiOrigRGB then fs:SetTextColor(unpack(f.uuiOrigRGB)) f.uuiOrigRGB = nil end
    end
end
local function ReColor(f)
    local c = f.uuiDiffRGB
    local fs = c and HeaderFS(f)
    if fs then fs:SetTextColor(c[1], c[2], c[3]) end
end

local function Decorate()
    if not db then return end
    local Q = db.quests
    local I = Info()
    local on = Q.logCounts or Q.logReady or Q.logFocus or Q.logBread or Q.logDungeons
    for _, f in ipairs(HeaderFrames()) do
        local hname = HeaderName(f)
        local box = DecorateHeaderBox(f, hname and I.byName[hname] and hname)
        ColorHeader(f, hname and I.byName[hname])
        if not f.uuiColorHook and f.HookScript then
            f.uuiColorHook = true
            -- hovering repaints the header text; put our color back after
            f:HookScript("OnLeave", ReColor)
            f:HookScript("OnEnter", function(self) C_Timer.After(0, function() ReColor(self) end) end)
        end
        local name = on and hname
        local z = name and I.byName[name]
        f.uuiZoneName = z and name or nil
        if not z then
            if f.uuiZone then f.uuiZone:Hide() end
        else
            local d = Deco(f)
            -- counts sit left of the skip box when it's there
            d.text:ClearAllPoints()
            local anc = (box and f.uuiSkipBox) or f.CollapseButton
            if anc then d.text:SetPoint("RIGHT", anc, "LEFT", -4, 0) else d.text:SetPoint("RIGHT", d, "RIGHT", -26, 0) end
            local parts = {}
            if Q.logBread then
                if #z.crumbsIn > 0 then parts[#parts + 1] = z.new and (CRUMB .. " |cff55ccffnew|r") or CRUMB end
                for _, q in ipairs(z.crumbsOut) do
                    if not I.byName[q.crumb] then parts[#parts + 1] = ("%s |cff55ccff%s|r"):format(CRUMB, q.crumb) break end
                end
            end
            if Q.logReady and z.ready > 0 then parts[#parts + 1] = CHECK .. "|cff44ff66" .. z.ready .. "|r" end
            if Q.logCounts then parts[#parts + 1] = "|cffd8d8d8" .. z.n .. "|r" end
            d.text:SetText(table.concat(parts, "  "))
            local focus = I.focus == z
            local crumb = Q.logBread and #z.crumbsIn > 0
            local dungeon = Q.logDungeons and z.isDungeon
            d.skull:SetShown(dungeon and not focus)
            if dungeon and not focus then
                d.fill:SetVertexColor(0.7, 0.35, 1) d.fill:SetAlpha(0.14)
                d.edge:SetColorTexture(0.75, 0.45, 1, 0.95)
                d.fill:Show() d.edge:Show() d.star:Hide()
            elseif focus then
                d.fill:SetVertexColor(1, 0.82, 0) d.fill:SetAlpha(0.16)
                d.edge:SetColorTexture(1, 0.82, 0, 0.95)
                d.fill:Show() d.edge:Show() d.star:Show()
            elseif crumb then
                d.fill:SetVertexColor(0.3, 0.75, 1) d.fill:SetAlpha(0.08)
                d.edge:SetColorTexture(0.33, 0.8, 1, 0.8)
                d.fill:Show() d.edge:Show() d.star:Hide()
            else
                d.fill:Hide() d.edge:Hide() d.star:Hide()
            end
            d:Show()
        end
    end
    DecorateRows()
end

local pending
local function Soon()
    dirty = true
    if pending then return end
    pending = true
    C_Timer.After(0.15, function()
        pending = nil
        if not db then return end
        Info()
        local log = _G.QuestMapFrame or _G.QuestLogFrame
        if log and log:IsVisible() then ns.Try("Quest log", Decorate) end
    end)
end
ns.QuestLogZonesChanged = Soon

local hooked
function ns.QuestLogRefresh()
    dirty = true
    Soon()
    if ns.QuestsChanged then ns.QuestsChanged() end
end

local function Hook()
    if hooked then return end
    hooked = true
    for _, fn in ipairs({ "QuestLogQuests_Update", "QuestLog_Update" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, function() ns.Try("Quest log", Decorate) end) end
    end
    for _, n in ipairs({ "QuestMapFrame", "QuestLogFrame" }) do
        local f = _G[n]
        if f and f.HookScript then f:HookScript("OnShow", function() C_Timer.After(0, function() ns.Try("Quest log", Decorate) end) end) end
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA",
                     "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1)
    if e == "QUEST_REMOVED" or e == "QUEST_TURNED_IN" then if a1 then destCache[a1] = nil end end
    if e == "ADDON_LOADED" then Hook() end
    if e == "PLAYER_ENTERING_WORLD" then NAMES = nil end
    Soon()
end)

---------------------------------------------------------------------------
-- Group up: LFG / LFM posts for a quest, a role picker, a "group radar" that watches chat
-- for people grouping for your quests, and a panel beside the game's group finder.
-- Chat posts have to come straight from a click (the game requires it), so every post
-- happens inside a button's OnClick.
---------------------------------------------------------------------------
local ROLE_TEXT = { tank = "tank", heal = "heals" }

local function QuestLink(q)
    if GetQuestLink then
        local ok, l = pcall(GetQuestLink, q.id)
        if ok and type(l) == "string" and l ~= "" then return l end
    end
    return "[" .. (q.title or "?") .. "]"
end

local function FindChannel(pattern)
    for i = 1, 20 do
        local id, name = GetChannelName(i)
        if id and id > 0 and type(name) == "string" and name:lower():find(pattern) then return id, name end
    end
end

local function InCity()
    local z = GetRealZoneText and GetRealZoneText() or ""
    return isCity[z] or isCity[GetZoneText and GetZoneText() or ""] or false
end

local function PickChannel()
    local mode = db.quests.lfgChannel or "auto"
    local id, name
    if mode == "trade" or (mode == "auto" and InCity()) then
        id, name = FindChannel("^trade %-")
        if not id then id, name = FindChannel("^trade$") end
    end
    if not id and mode == "lfg" then id, name = FindChannel("^lookingforgroup") end
    if not id then id, name = FindChannel("^general") end
    return id, name
end

local function ChannelLabel()
    local _, name = PickChannel()
    return name and (name:match("^([^%-]+)") or name):gsub("%s+$", "") or "chat"
end

local lastPost = 0
local function Post(msg)
    local id, name = PickChannel()
    if not id then ns.P("couldn't find the General or Trade channel - join one and try again.") return end
    local wait = 15 - (GetTime() - lastPost)
    if wait > 0 then ns.P(("wait %d more seconds before posting again."):format(math.ceil(wait))) return end
    lastPost = GetTime()
    SendChatMessage(msg, "CHANNEL", nil, id)
    -- echo it: a chat tab that doesn't show General would make the post look like it never happened
    local label = type(name) == "string" and ((name:match("^([^%-]+)") or name):gsub("%s+$", "")) or "chat"
    ns.P(("posted in %s (/%d): %s"):format(label, id, msg))
end

ns.ChatAdvert, ns.ChatAdvertLabel = Post, ChannelLabel   -- the services board posts through this too

local function LevelTag(q) return (q.level and q.level > 0) and (" (" .. q.level .. ")") or "" end

function ns.QuestLFG(q)
    if not (q and q.id) then return end
    Post("LFG " .. QuestLink(q))
end

local function NeedText()
    local Q, need = db.quests, {}
    if Q.lfmTank then need[#need + 1] = ROLE_TEXT.tank end
    if Q.lfmHeal then need[#need + 1] = ROLE_TEXT.heal end
    local d = tonumber(Q.lfmDps) or 0
    if d > 0 then need[#need + 1] = (d == 1 and "1 dps" or (d .. " dps")) end
    if #need == 0 then return " - all welcome, /w me" end
    return " - need " .. table.concat(need, ", ") .. ", /w me"
end

-- the role picker
local LFM = CreateFrame("Frame", "UglyUILFMPicker", UIParent)
LFM:SetSize(220, 150)
LFM:SetFrameStrata("DIALOG")
LFM:SetClampedToScreen(true)
LFM:EnableMouse(true)
LFM:SetMovable(true)
LFM:RegisterForDrag("LeftButton")
LFM:SetScript("OnDragStart", LFM.StartMoving)
LFM:SetScript("OnDragStop", LFM.StopMovingOrSizing)
LFM:Hide()
tinsert(UISpecialFrames, "UglyUILFMPicker")
LFM.edge = LFM:CreateTexture(nil, "BACKGROUND", nil, -2) LFM.edge:SetAllPoints()
LFM.bg = LFM:CreateTexture(nil, "BACKGROUND", nil, -1)
LFM.bg:SetPoint("TOPLEFT", 1, -1) LFM.bg:SetPoint("BOTTOMRIGHT", -1, 1)
LFM.title = LFM:CreateFontString(nil, "OVERLAY", "GameFontNormal")
LFM.title:SetPoint("TOPLEFT", 10, -8)
LFM.title:SetText("Looking for more")
LFM.quest = LFM:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
LFM.quest:SetPoint("TOPLEFT", 10, -26) LFM.quest:SetPoint("RIGHT", -10, 0)
LFM.quest:SetJustifyH("LEFT") LFM.quest:SetWordWrap(false)
LFM.close = CreateFrame("Button", nil, LFM, "UIPanelCloseButton")
LFM.close:SetPoint("TOPRIGHT", 2, 2)
local function RoleCheck(label, key, y)
    local c = CreateFrame("CheckButton", nil, LFM, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", 8, y)
    c.t = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.t:SetText(label)
    c:SetScript("OnClick", function(self) db.quests[key] = self:GetChecked() and true or false end)
    c.key = key
    return c
end
LFM.tank = RoleCheck("Tank", "lfmTank", -42)
LFM.heal = RoleCheck("Heals", "lfmHeal", -66)
LFM.dpsT = LFM:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
LFM.dpsT:SetPoint("TOPLEFT", 14, -98)
local function DpsButton(txt, x, d)
    local b = CreateFrame("Button", nil, LFM, "UIPanelButtonTemplate")
    b:SetSize(22, 20)
    b:SetPoint("TOPLEFT", x, -94)
    b:SetText(txt)
    b:SetScript("OnClick", function()
        db.quests.lfmDps = math.max(0, math.min(3, (tonumber(db.quests.lfmDps) or 0) + d))
        LFM.dpsT:SetText("DPS: " .. db.quests.lfmDps)
    end)
end
DpsButton("-", 90, -1)
DpsButton("+", 114, 1)
LFM.post = CreateFrame("Button", nil, LFM, "UIPanelButtonTemplate")
LFM.post:SetSize(200, 22)
LFM.post:SetPoint("BOTTOM", 0, 8)
LFM.post:SetScript("OnClick", function()
    local q = LFM.q
    if q then Post("LFM " .. QuestLink(q) .. LevelTag(q) .. NeedText()) end
    LFM:Hide()
end)

function ns.QuestLFMPicker(q, anchor)
    if not (q and q.id) then return end
    LFM.q = q
    local r, g, b = ns.BorderRGB()
    LFM.edge:SetColorTexture(r, g, b, 0.95)
    LFM.bg:SetColorTexture(0.025, 0.025, 0.04, 0.97)
    LFM.quest:SetText(q.title or "")
    LFM.tank:SetChecked(db.quests.lfmTank and true or false)
    LFM.heal:SetChecked(db.quests.lfmHeal and true or false)
    LFM.dpsT:SetText("DPS: " .. (tonumber(db.quests.lfmDps) or 0))
    LFM.post:SetText("Post in " .. ChannelLabel())
    LFM:ClearAllPoints()
    if anchor then LFM:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0) else LFM:SetPoint("CENTER") end
    LFM:Show()
end

local function QuestByID(qid)
    if not qid or qid == 0 then return end
    for _, q in ipairs(Info().quests or {}) do if q.id == qid then return q end end
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
    if title then return { id = qid, title = title } end
end

---------------------------------------------------------------------------
-- LFG / LFM buttons on the quest details in the game's quest log
---------------------------------------------------------------------------
local function SelectedQuest()
    local df = _G.QuestMapFrame and QuestMapFrame.DetailsFrame
    local qid = df and df.questID
    if (not qid or qid == 0) and C_QuestLog and C_QuestLog.GetSelectedQuest then qid = C_QuestLog.GetSelectedQuest() end
    if (not qid or qid == 0) and GetQuestLogSelection and GetQuestLogTitle then
        local i = GetQuestLogSelection()
        if i and i > 0 then
            local title, level, _, isHeader, _, _, _, id = GetQuestLogTitle(i)
            if not isHeader and id then return { id = id, title = title, level = level } end
        end
    end
    return QuestByID(qid)
end

-- Advertise: pick the quest, click Advertise, pick what you're after - it posts right away.
--   "LFG [quest]"  or  "LFM healer [quest]" (tank / dps / any)
local ADV = CreateFrame("Frame", "UglyUIAdvertise", UIParent)
ADV:SetSize(176, 10)
ADV:SetFrameStrata("DIALOG")
ADV:SetClampedToScreen(true)
ADV:EnableMouse(true)
ADV:Hide()
tinsert(UISpecialFrames, "UglyUIAdvertise")
ADV.edge = ADV:CreateTexture(nil, "BACKGROUND", nil, -2) ADV.edge:SetAllPoints()
ADV.bg = ADV:CreateTexture(nil, "BACKGROUND", nil, -1)
ADV.bg:SetPoint("TOPLEFT", 1, -1) ADV.bg:SetPoint("BOTTOMRIGHT", -1, 1)
ADV.title = ADV:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
ADV.title:SetPoint("TOPLEFT", 8, -7) ADV.title:SetPoint("RIGHT", -8, 0)
ADV.title:SetJustifyH("LEFT") ADV.title:SetWordWrap(false)
local ADV_CHOICES = {
    { "LFG - I need a group", "LFG" },
    { "LFM - need a healer", "LFM healer" },
    { "LFM - need a tank", "LFM tank" },
    { "LFM - need dps", "LFM dps" },
    { "LFM - anyone", "LFM" },
}
ADV.btns = {}
for i, c in ipairs(ADV_CHOICES) do
    local b = CreateFrame("Button", nil, ADV, "UIPanelButtonTemplate")
    b:SetSize(160, 20)
    b:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 22)
    b:SetText(c[1])
    b:SetScript("OnClick", function()
        local q = ADV.q
        ADV:Hide()
        if q then Post(c[2] .. " " .. QuestLink(q)) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Post in " .. ChannelLabel())
        GameTooltip:AddLine(c[2] .. " [" .. ((ADV.q and ADV.q.title) or "quest") .. "]", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ADV.btns[i] = b
end
ADV:SetHeight(24 + #ADV_CHOICES * 22 + 6)

function ns.QuestAdvertise(q, anchor)
    if not (q and q.id) then ns.P("pick a quest in your quest log first.") return end
    if ADV:IsShown() and ADV.q == q then ADV:Hide() return end
    ADV.q = q
    local r, g, b = ns.BorderRGB()
    ADV.edge:SetColorTexture(r, g, b, 0.95)
    ADV.bg:SetColorTexture(0.025, 0.025, 0.04, 0.97)
    ADV.title:SetText("Advertise in " .. ChannelLabel() .. ": " .. (q.title or ""))
    ADV:ClearAllPoints()
    if anchor then ADV:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4) else ADV:SetPoint("CENTER") end
    ADV:Show()
end

local detailBtns
-- the game's "Rewards" heading on the quest details page (nil when this quest shows none)
local rewardsLabel
local function RewardsLabel(host)
    local function Is(r)
        if not (r and r.GetObjectType and r:GetObjectType() == "FontString") then return false end
        local s = r:GetText()
        if not s or (issecretvalue and issecretvalue(s)) then return false end
        return s == (REWARDS or "Rewards") or s == (QUEST_REWARDS or "Rewards") or s == "Rewards" or s == "Rewards:"
    end
    if rewardsLabel and rewardsLabel:IsVisible() then return rewardsLabel end
    local function Find(f, depth)
        for _, r in ipairs({ f:GetRegions() }) do if Is(r) and r:IsVisible() then return r end end
        if depth <= 0 then return end
        for _, c in ipairs({ f:GetChildren() }) do
            if c:IsVisible() then
                local r = Find(c, depth - 1)
                if r then return r end
            end
        end
    end
    local ok, found = pcall(Find, host, 5)
    rewardsLabel = ok and found or nil
    return rewardsLabel
end
-- the important / skippable tag: next to "Rewards"; on quests without rewards, up in the button row
local function PlaceChain(host)
    local c = detailBtns and detailBtns.chain
    if not c or not c.tag then return end
    local label = RewardsLabel(host)
    c:ClearAllPoints()
    if label then
        local parent = label:GetParent()
        c:SetParent(parent)
        c:SetFrameLevel(parent:GetFrameLevel() + 5)
        local sw, w = label:GetStringWidth() or 60, label:GetWidth() or 0
        local x = sw                                  -- where the word itself ends
        local j = label:GetJustifyH()
        if w > sw then
            if j == "CENTER" then x = (w + sw) / 2 elseif j == "RIGHT" then x = w end
        end
        c:SetPoint("LEFT", label, "LEFT", x + 10, 0)
        c:SetWidth(90)
        c.text:SetText(c.tag)
    else
        local ask = detailBtns.uggo and detailBtns.uggo:IsShown()
        c:SetParent(host)
        c:SetFrameLevel(host:GetFrameLevel() + 20)
        c:SetPoint("LEFT", ask and detailBtns.uggo or detailBtns.skip, "RIGHT", ask and 4 or 6, 0)
        c:SetWidth(ask and 14 or 90)
        c.text:SetText(ask and c.short or c.tag)      -- the row is narrow with Ask Uggo in it
    end
end
local function DetailButtons()
    local df = _G.QuestMapFrame and QuestMapFrame.DetailsFrame
    local host = df or _G.QuestLogFrame
    if not host then return end
    if not detailBtns then
        local function Btn(txt, tip)
            local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
            b:SetSize(56, 22)
            b:SetText(txt)
            b:SetFrameLevel(host:GetFrameLevel() + 20)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(txt)
                GameTooltip:AddLine(tip:format(ChannelLabel()), 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            return b
        end
        detailBtns = {
            lfg = Btn("Advertise", "Post 'LFG [this quest]' or 'LFM healer / tank / dps [this quest]' in %s."),
        }
        detailBtns.lfg:SetWidth(84)
        detailBtns.lfg:SetScript("OnClick", function(self) ns.QuestAdvertise(SelectedQuest(), self) end)
        -- up in the details header, right of the Back button: the bottom row is busy (Abandon / Share / Track)
        local back = df and (df.BackButton or (df.BackFrame and df.BackFrame.BackButton))
        local below = df and (df.AbandonButton or df.ShareButton)
        if back then
            detailBtns.lfg:SetPoint("LEFT", back, "RIGHT", 6, 0)
            detailBtns.lfg:SetFrameLevel(back:GetFrameLevel() + 5)
        elseif below then
            detailBtns.lfg:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 4)
        elseif _G.QuestLogFrameAbandonButton then
            detailBtns.lfg:SetPoint("BOTTOMLEFT", QuestLogFrameAbandonButton, "TOPLEFT", 0, 4)
        else
            detailBtns.lfg:SetPoint("TOPRIGHT", host, "TOPRIGHT", -66, -6)
        end
    end
    local on = db.quests.lfgButtons
    detailBtns.lfg:SetShown(on)
    if not on then ADV:Hide() end
    if not detailBtns.skip then
        local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
        b:SetSize(64, 22)
        b:SetFrameLevel(host:GetFrameLevel() + 20)
        b:SetPoint("LEFT", detailBtns.lfg, "RIGHT", 4, 0)
        b:SetScript("OnClick", function(self)
            local q = SelectedQuest()
            if q then ns.QuestSkipToggle(q) end
            self:GetScript("OnShow")(self)
        end)
        b:SetScript("OnShow", function(self)
            local q = SelectedQuest()
            self:SetText(q and db.quests.skip[q.id] and "Unskip" or "Skip")
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Skip this quest")
            GameTooltip:AddLine("It drops out of your tracker, zone counts and focus, and won't be auto-accepted again. "
                .. "The Skip list at the bottom of your quests can abandon all skipped quests at once.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        detailBtns.skip = b
    end
    detailBtns.skip:SetShown(true)
    detailBtns.skip:GetScript("OnShow")(detailBtns.skip)
    -- "Ask Uggo": only when Uggo is on and has notes on this quest (UggoAI\UggoQuestNotes.lua)
    if not detailBtns.uggo then
        local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
        b:SetSize(66, 22)
        b:SetText("Ask Uggo")
        b:SetFrameLevel(host:GetFrameLevel() + 20)
        b:SetPoint("LEFT", detailBtns.skip, "RIGHT", 4, 0)
        b:SetScript("OnClick", function() if ns.UggoAskQuest then ns.UggoAskQuest(SelectedQuest()) end end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Ask Uggo")
            GameTooltip:AddLine("Uggo has notes on this quest: where to hand it in and how to do it.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        detailBtns.uggo = b
    end
    local sel = SelectedQuest()
    local ask = sel and ns.UggoHasQuest and ns.UggoHasQuest(sel.id) or false
    detailBtns.uggo:SetShown(ask)
    -- the header row is narrow: tighten the other buttons while Ask Uggo is there
    detailBtns.lfg:SetWidth(ask and 72 or 84)
    detailBtns.skip:SetWidth(ask and 52 or 64)
    -- where this quest leads: "important" (a dungeon, raid, attunement, class or sleeping bag quest, or on the way to
    -- one) or "skippable"
    if not detailBtns.chain then
        local c = CreateFrame("Frame", nil, host)
        c:SetSize(90, 22)
        c:SetPoint("LEFT", detailBtns.skip, "RIGHT", 6, 0)
        c:SetFrameLevel(detailBtns.skip:GetFrameLevel())
        c.text = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        c.text:SetPoint("LEFT") c.text:SetJustifyH("LEFT")
        c:EnableMouse(true)
        c:SetScript("OnEnter", function(self)
            if not self.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.head or "")
            GameTooltip:AddLine(self.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        detailBtns.chain = c
    end
    local c, q = detailBtns.chain, sel
    local what, where
    if q and db.quests.skipChains and ns.QuestChain then
        what, where = ns.QuestChain(q.id, q.title, q.zone and q.zone.name, q.tag)
    end
    if what == "skippable" then
        c.tag, c.short = "|cffff8c33skippable|r", "|cffff8c33-|r"
        c.head = "Skippable"
        c.tip = "This quest isn't a dungeon, raid, attunement, class or sleeping bag quest, and doesn't lead to one. "
            .. "Skipping it only costs its XP and reward."
    elseif what == "keep" then
        c.tag, c.short = "|cffffd100important|r", "|cffffd100!|r"
        c.head = "Important"
        local w = where or "a dungeon"
        local article = w:match("^an? ") or w:match("^the ") or w:match("^your ")
        c.tip = "It is, or leads to, " .. (article and w or ("a quest for " .. w)) .. ". Worth doing."
    else
        c.text:SetText("") c.tip, c.tag = nil, nil
    end
    c:SetShown(what == "skippable" or what == "keep")
    PlaceChain(host)
    C_Timer.After(0.1, function() ns.Try("Quest log", PlaceChain, host) end)   -- once the game has laid out the rewards
end
ns.QuestSelected = function() return SelectedQuest() end

---------------------------------------------------------------------------
-- Group radar: people in chat looking for a group for one of your quests or dungeons
---------------------------------------------------------------------------
local ABBR = {
    ["The Deadmines"] = { "deadmines", "vc" }, ["Deadmines"] = { "deadmines", "vc" }, ["Wailing Caverns"] = { "wc" },
    ["Ragefire Chasm"] = { "rfc" }, ["Shadowfang Keep"] = { "sfk" }, ["Blackfathom Deeps"] = { "bfd" },
    ["The Stockade"] = { "stocks", "stockade" }, ["Stormwind Stockade"] = { "stocks", "stockade" },
    ["Gnomeregan"] = { "gnomer", "gnome" }, ["Razorfen Kraul"] = { "rfk" }, ["Scarlet Monastery"] = { "sm", "cath", "armory" },
    ["Razorfen Downs"] = { "rfd" }, ["Uldaman"] = { "ulda", "uld" }, ["Zul'Farrak"] = { "zf" }, ["Maraudon"] = { "mara" },
    ["Sunken Temple"] = { "sunken" }, ["Blackrock Depths"] = { "brd" }, ["Lower Blackrock Spire"] = { "lbrs" },
    ["Upper Blackrock Spire"] = { "ubrs" }, ["Blackrock Spire"] = { "lbrs", "ubrs" }, ["Dire Maul"] = { "dire maul" },
    ["Scholomance"] = { "scholo" }, ["Stratholme"] = { "strat" },
}

local radarKeys, radarDirty = {}, true
local function RadarKeys()
    if not radarDirty and not dirty then return radarKeys end
    radarDirty = false
    local I = Info()
    local keys = {}   -- { pattern, label, plain }
    for _, q in ipairs(I.quests or {}) do
        if q.title and #q.title >= 5 then keys[#keys + 1] = { q.title:lower(), q.title, true, q = q } end
    end
    for _, z in ipairs(I.zones or {}) do
        if z.isGroup and z.n > 0 then
            keys[#keys + 1] = { z.name:lower(), z.name, true }
            for _, a in ipairs(ABBR[z.name] or {}) do keys[#keys + 1] = { "%f[%w]" .. a .. "%f[%W]", z.name, false } end
        end
    end
    radarKeys = keys
    return keys
end

local radar = {}   -- { who, text, kind, what, t }
local RF          -- radar window, made on first use

local function LFKind(low)
    if low:find("%f[%w]lf%d*m%f[%W]") or low:find("%f[%w]lfm") or low:find("%f[%w]need%f[%W]") then return "LFM" end
    if low:find("%f[%w]lfg%f[%W]") or low:find("%f[%w]lf%f[%W]") or low:find("looking for") or low:find("%f[%w]lf%d%f[%W]") then return "LFG" end
end

local function ShortName(who) return (who or ""):match("^([^%-]+)") or who end

local RadarRefresh
local function RadarMatch(text, who, ev, chanIndex, guid)
    if not (db and db.quests.radar) or type(text) ~= "string" or (ns.IsSecret and ns.IsSecret(text)) then return end
    -- skip your own posts (by GUID: a name with spaces or a realm can fool a plain name check)
    if type(guid) == "string" and guid ~= "" and guid == UnitGUID("player") then return end
    if ShortName(who) == UnitName("player") or who == (GetUnitName and GetUnitName("player", true)) then return end
    local low = text:lower()
    local kind = LFKind(low)
    if not kind then return end
    local what, quest
    local qid = tonumber(text:match("|Hquest:(%d+)"))
    if qid then local q = QuestByID(qid) if q and Info().quests and q.zone then what, quest = q.title, q end end
    if not what then
        for _, k in ipairs(RadarKeys()) do
            if low:find(k[1], 1, k[3]) then what, quest = k[2], k.q break end
        end
    end
    if not what then return end
    local now = GetTime()
    local fresh = true
    for j = #radar, 1, -1 do
        local e = radar[j]
        if e.who == who and e.what == what and now - e.t < 300 then fresh = false end   -- same person reposting
        if e.who == who or now - e.t > 900 then table.remove(radar, j) end
    end
    -- where they said it, so Reply answers in the same place (General /1, Trade, say, yell)
    local where
    if ev == "CHAT_MSG_CHANNEL" then where = tonumber(chanIndex)
    elseif ev == "CHAT_MSG_YELL" then where = "YELL" else where = "SAY" end
    table.insert(radar, 1, { who = who, text = text, kind = kind, what = what, q = quest, where = where, t = now })
    while #radar > 12 do table.remove(radar) end
    if fresh then
        if db.quests.radarSound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
        if db.quests.radarPop and not InCombatLockdown() and RF == nil then RadarRefresh(true)
        elseif RF and (RF:IsShown() or (db.quests.radarPop and not InCombatLockdown())) then RadarRefresh(true) end
    end
    if ns.QuestFinderRefresh then ns.QuestFinderRefresh() end
end

local function Whisper(who)
    if ChatFrameUtil and ChatFrameUtil.SendTell then pcall(ChatFrameUtil.SendTell, who)
    elseif ChatFrame_SendTell then pcall(ChatFrame_SendTell, who) end
end
local function Invite(who)
    if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, who)
    elseif InviteUnit then pcall(InviteUnit, who) end
end

-- answer them in the channel they posted in. Has to run from a click (the game requires it).
local lastReply = 0
local function ReplyText(e)
    local name = ShortName(e.who)
    local thing = e.q and QuestLink(e.q) or e.what
    local me = ("lvl %d %s"):format(UnitLevel("player") or 0, UnitClass("player") or "")
    if e.kind == "LFM" then
        return ("%s - I'm on %s too, can I join? (%s)"):format(name, thing, me)
    end
    return ("%s - I'm on %s too, want to group? I can invite you. (%s)"):format(name, thing, me)
end
local function WhereLabel(e)
    if e.where == "SAY" then return "say" elseif e.where == "YELL" then return "yell" end
    local _, name = GetChannelName(e.where or 0)
    return type(name) == "string" and ((name:match("^([^%-]+)") or name):gsub("%s+$", "")) or ("/" .. tostring(e.where))
end
local function Reply(e)
    local wait = 15 - (GetTime() - lastReply)
    if wait > 0 then ns.P(("wait %d more seconds before posting again."):format(math.ceil(wait))) return end
    local msg = ReplyText(e)
    if e.where == "SAY" or e.where == "YELL" then
        SendChatMessage(msg, e.where)
    else
        local id = tonumber(e.where)
        if not id or (GetChannelName(id) or 0) == 0 then ns.P("you've left the channel they posted in.") return end
        SendChatMessage(msg, "CHANNEL", nil, id)
    end
    lastReply = GetTime()
    ns.P(("posted in %s: %s"):format(WhereLabel(e), msg))
end

local function MakeRadar()
    RF = CreateFrame("Frame", "UglyUIGroupRadar", UIParent)
    RF:SetSize(390, 46)
    RF:SetFrameStrata("HIGH")
    RF:SetClampedToScreen(true)
    RF:EnableMouse(true)
    RF:SetMovable(true)
    RF:RegisterForDrag("LeftButton")
    RF:SetScript("OnDragStart", RF.StartMoving)
    RF:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        db.quests.radarPoint = { p, rp, x, y }
    end)
    RF.edge = RF:CreateTexture(nil, "BACKGROUND", nil, -2) RF.edge:SetAllPoints()
    RF.bg = RF:CreateTexture(nil, "BACKGROUND", nil, -1)
    RF.bg:SetPoint("TOPLEFT", 1, -1) RF.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    RF.title = RF:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    RF.title:SetPoint("TOPLEFT", 10, -7)
    RF.title:SetText("Group radar")
    RF.close = CreateFrame("Button", nil, RF, "UIPanelCloseButton")
    RF.close:SetPoint("TOPRIGHT", 2, 2)
    RF.empty = RF:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    RF.empty:SetPoint("TOPLEFT", 10, -26)
    RF.empty:SetText("Nobody in chat is grouping for your quests yet.")
    RF.rows = {}
    tinsert(UISpecialFrames, "UglyUIGroupRadar")
    local p = db.quests.radarPoint
    if p then RF:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else RF:SetPoint("TOP", UIParent, "TOP", 0, -160) end
end

local function RadarRow(i)
    local r = RF.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, RF)
    r:SetSize(370, 20)
    r:SetPoint("TOPLEFT", 10, -26 - (i - 1) * 22)
    r:EnableMouse(true)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT")
    r.text:SetPoint("RIGHT", -166, 0)
    r.text:SetJustifyH("LEFT") r.text:SetWordWrap(false)
    r.w = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.w:SetSize(58, 18) r.w:SetPoint("RIGHT", -52, 0) r.w:SetText("Whisper")
    r.inv = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.inv:SetSize(50, 18) r.inv:SetPoint("RIGHT") r.inv:SetText("Invite")
    r.rep = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.rep:SetSize(50, 18) r.rep:SetPoint("RIGHT", r.w, "LEFT", -4, 0) r.rep:SetText("Reply")
    r.rep:SetScript("OnClick", function(self) Reply(self:GetParent().e) end)
    r.rep:SetScript("OnEnter", function(self)
        local e = self:GetParent().e
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Reply in " .. WhereLabel(e))
        GameTooltip:AddLine(ReplyText(e), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.rep:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for _, b in ipairs({ r.w, r.inv }) do
        b:SetScript("OnEnter", function(self)
            local e = self:GetParent().e
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self == r.w then GameTooltip:AddLine("Whisper " .. ShortName(e.who))
            else GameTooltip:AddLine("Invite " .. ShortName(e.who) .. " to your group")
                GameTooltip:AddLine("Goes by name - no need to target them.", 0.8, 0.8, 0.85) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    r.w:SetScript("OnClick", function(self) Whisper(self:GetParent().e.who) end)
    r.inv:SetScript("OnClick", function(self) Invite(self:GetParent().e.who) end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ShortName(self.e.who))
        GameTooltip:AddLine(self.e.text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    RF.rows[i] = r
    return r
end

RadarRefresh = function(show)
    if not RF then MakeRadar() end
    local r, g, b = ns.BorderRGB()
    RF.edge:SetColorTexture(r, g, b, 0.95)
    RF.bg:SetColorTexture(0.025, 0.025, 0.04, 0.95)
    local now = GetTime()
    local n = 0
    for _, e in ipairs(radar) do
        if now - e.t <= 900 and n < 8 then
            n = n + 1
            local row = RadarRow(n)
            row.e = e
            local age = now - e.t
            row.text:SetText(("|cffffd200%s|r %s %s |cff888888%s|r"):format(ShortName(e.who),
                e.kind == "LFM" and "|cff66ccffLFM|r" or "|cff44ff66LFG|r", e.what,
                age < 60 and "now" or (math.floor(age / 60) .. "m")))
            -- they need people: whisper them. They want a group: invite them.
            row.w:SetEnabled(true)
            row.inv:SetEnabled(e.kind ~= "LFM")
            row:Show()
        end
    end
    for i = n + 1, #RF.rows do RF.rows[i]:Hide() end
    RF.empty:SetShown(n == 0)
    RF:SetHeight(32 + math.max(1, n) * 22)
    if show then RF:Show() end
end

function ns.QuestRadarToggle()
    if RF and RF:IsShown() then RF:Hide() else RadarRefresh(true) end
end

local radarEv = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do pcall(radarEv.RegisterEvent, radarEv, e) end
radarEv:SetScript("OnEvent", function(_, ev, text, who, _, _, _, _, _, chanIndex, _, _, _, guid)
    if db then pcall(RadarMatch, text, who, ev, chanIndex, guid) end
end)
-- ages tick over while it's open
C_Timer.NewTicker(30, function() if RF and RF:IsShown() then pcall(RadarRefresh) end end)

SLASH_UGLYUIRADAR1 = "/ugr"
SlashCmdList.UGLYUIRADAR = function() ns.QuestRadarToggle() end

---------------------------------------------------------------------------
-- On the quest log: a "Group quests" button that opens a panel on the log pane's edge with your
-- group / dungeon quests and LFG / LFM / Find for each. Closed until you open it.
---------------------------------------------------------------------------
local FP, gqBtn

local function LogHost() return _G.QuestMapFrame or _G.QuestLogFrame end

local function GroupQuests()
    local out = {}
    for _, q in ipairs(Info().quests or {}) do
        if q.tag == TAG_GROUP or q.tag == TAG_DUNGEON or q.tag == TAG_RAID or (q.zone and q.zone.isGroup) then out[#out + 1] = q end
    end
    return out
end

local function SearchBox()
    local sp = _G.LFGListFrame and LFGListFrame.SearchPanel
    if sp and sp.SearchBox and sp:IsVisible() then return sp.SearchBox, sp end
end

local function MakeFinder()
    FP = CreateFrame("Frame", "UglyUIFinderPanel", LogHost() or UIParent)
    FP:SetSize(280, 60)
    FP:SetFrameStrata("HIGH")
    FP:SetClampedToScreen(true)
    FP.close = CreateFrame("Button", nil, FP, "UIPanelCloseButton")
    FP.close:SetPoint("TOPRIGHT", 2, 2)
    FP.close:SetScript("OnClick", function() FP:Hide() end)
    FP:EnableMouse(true)
    FP:Hide()
    FP.edge = FP:CreateTexture(nil, "BACKGROUND", nil, -2) FP.edge:SetAllPoints()
    FP.bg = FP:CreateTexture(nil, "BACKGROUND", nil, -1)
    FP.bg:SetPoint("TOPLEFT", 1, -1) FP.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    FP.title = FP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    FP.title:SetPoint("TOPLEFT", 10, -7)
    FP.title:SetText("Your group quests")
    FP.empty = FP:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    FP.empty:SetPoint("TOPLEFT", 10, -26) FP.empty:SetPoint("RIGHT", -10, 0)
    FP.empty:SetJustifyH("LEFT")
    FP.empty:SetText("No group or dungeon quests in your log.")
    FP.radar = CreateFrame("Button", nil, FP, "UIPanelButtonTemplate")
    FP.radar:SetSize(130, 20)
    FP.radar:SetPoint("BOTTOMLEFT", 8, 8)
    FP.radar:SetScript("OnClick", function() ns.QuestRadarToggle() end)
    FP.rows = {}
end

local function FinderRow(i)
    local r = FP.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, FP)
    r:SetSize(262, 20)
    r:SetPoint("TOPLEFT", 10, -26 - (i - 1) * 22)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT") r.text:SetPoint("RIGHT", -128, 0)
    r.text:SetJustifyH("LEFT") r.text:SetWordWrap(false)
    local function B(txt, w, x)
        local b = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        b:SetSize(w, 18) b:SetPoint("RIGHT", x, 0) b:SetText(txt)
        return b
    end
    r.find = B("Find", 40, 0)
    r.lfm = B("LFM", 40, -42)
    r.lfg = B("LFG", 40, -84)
    r.lfg:SetScript("OnClick", function(self) ns.QuestLFG(self:GetParent().q) end)
    r.lfm:SetScript("OnClick", function(self) ns.QuestAdvertise(self:GetParent().q, self) end)
    r.find:SetScript("OnClick", function(self)
        local q = self:GetParent().q
        local box, sp = SearchBox()
        if not box then return end
        box:SetText((q.zone and q.zone.isGroup) and q.zone.name or q.title)
        if LFGListSearchPanel_DoSearch then pcall(LFGListSearchPanel_DoSearch, sp) end
    end)
    FP.rows[i] = r
    return r
end

function ns.QuestFinderRefresh()
    if not (FP and FP:IsShown()) then return end
    local r, g, b = ns.BorderRGB()
    FP.edge:SetColorTexture(r, g, b, 0.95)
    FP.bg:SetColorTexture(0.025, 0.025, 0.04, 0.95)
    local list = GroupQuests()
    local hasBox = SearchBox() ~= nil
    local n = 0
    for _, q in ipairs(list) do
        if n < 10 then
            n = n + 1
            local row = FinderRow(n)
            row.q = q
            local lr, lg, lb = 1, 0.82, 0
            if ns.QuestLevelColor and q.level then lr, lg, lb = ns.QuestLevelColor(q.level)
            elseif GetQuestDifficultyColor and q.level then local c = GetQuestDifficultyColor(q.level) if c then lr, lg, lb = c.r, c.g, c.b end end
            row.text:SetText(("|cff%02x%02x%02x%s%s|r"):format(lr * 255, lg * 255, lb * 255,
                q.level and ("[" .. q.level .. "] ") or "", q.title))
            row.find:SetShown(hasBox)
            row:Show()
        end
    end
    for i = n + 1, #FP.rows do FP.rows[i]:Hide() end
    FP.empty:SetShown(n == 0)
    local live = 0
    for _, e in ipairs(radar) do if GetTime() - e.t <= 900 then live = live + 1 end end
    FP.radar:SetText(live > 0 and ("Group radar (" .. live .. ")") or "Group radar")
    FP:SetHeight(26 + math.max(1, n) * 22 + 34)
end

-- on the log pane's outer edge; over the map's left side when there's no room on the right
local function ShowFinder()
    local host = LogHost()
    if not host then return end
    if not FP then MakeFinder() end
    FP:SetParent(host)
    FP:SetFrameStrata("HIGH")
    FP:ClearAllPoints()
    local right, sw = host:GetRight(), UIParent:GetRight()
    local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if right and sw and right * scale + 290 > sw then
        local list = _G.QuestScrollFrame or host
        FP:SetPoint("TOPRIGHT", list, "TOPLEFT", -6, 0)
    else
        FP:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    end
    FP:Show()
    ns.QuestFinderRefresh()
end

function ns.QuestGroupPanelToggle()
    if FP and FP:IsShown() then FP:Hide() else ShowFinder() end
end

-- the button that opens it, at the bottom of the quest list
local function GroupButton()
    local host = LogHost()
    if not host then return end
    if not gqBtn then
        local list = _G.QuestScrollFrame or host
        gqBtn = CreateFrame("Button", "UglyUIGroupQuestsButton", host, "UIPanelButtonTemplate")
        gqBtn:SetSize(104, 20)
        gqBtn:SetText("Group quests")
        local nav = host == _G.QuestMapFrame and _G.WorldMapFrame and WorldMapFrame.NavBar
        if nav then
            -- right end of the map's breadcrumb bar (left of Skip list): clear of the quest list and the Abandon / Share / Track row
            gqBtn:SetPoint("RIGHT", nav, "RIGHT", -102, 0)
            gqBtn:SetFrameLevel(nav:GetFrameLevel() + 10)
        else
            gqBtn:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 4, 4)
            gqBtn:SetFrameLevel(host:GetFrameLevel() + 30)
        end
        gqBtn:SetScript("OnClick", function() ns.QuestGroupPanelToggle() end)
        gqBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Group quests")
            GameTooltip:AddLine("Your group and dungeon quests, with LFG / LFM buttons for each, and the group radar.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        gqBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    gqBtn:SetShown(db.quests.lfgFinder and true or false)
    if not db.quests.lfgFinder and FP then FP:Hide() end
end

local groupEv = CreateFrame("Frame")
groupEv:RegisterEvent("ADDON_LOADED")
groupEv:RegisterEvent("QUEST_LOG_UPDATE")
groupEv:SetScript("OnEvent", function(_, e)
    if not db then return end
    if e == "ADDON_LOADED" then return end
    radarDirty = true
    if FP and FP:IsShown() then C_Timer.After(0.3, function() ns.Try("Quest log", ns.QuestFinderRefresh) end) end
end)

function M.apply()
    db = ns.GetDB()
    Hook()
    GroupButton()
    radarDirty = true
    if _G.QuestMapFrame and QuestMapFrame.DetailsFrame and not M.detailHooked then
        M.detailHooked = true
        QuestMapFrame.DetailsFrame:HookScript("OnShow", function() ns.Try("Quest log", DetailButtons) end)
        -- going straight from one quest's details to another doesn't re-show the frame
        if type(QuestMapFrame_ShowQuestDetails) == "function" then
            hooksecurefunc("QuestMapFrame_ShowQuestDetails", function()
                C_Timer.After(0, function() ns.Try("Quest log", DetailButtons) end)
            end)
        end
        QuestMapFrame:HookScript("OnHide", function() if FP then FP:Hide() end end)
    elseif _G.QuestLogFrame and not M.detailHooked then
        M.detailHooked = true
        QuestLogFrame:HookScript("OnShow", function() ns.Try("Quest log", DetailButtons) end)
        QuestLogFrame:HookScript("OnHide", function() if FP then FP:Hide() end end)
    end
    if detailBtns then DetailButtons() end
    if FP and FP:IsShown() then ns.QuestFinderRefresh() end
    wipe(destCache) wipe(textSeen)
    dirty = true
    Soon()
end
