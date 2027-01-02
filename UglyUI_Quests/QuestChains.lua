-- UglyUI - Quest chains: which quests are worth doing for where they lead
-- A quest is "important" when it is a dungeon or raid quest, an attunement / key quest, a class quest, part of the Cozy
-- Sleeping Bag chain, or any quest earlier in a chain that ends in one (follow-ups, breadcrumbs and prerequisites all
-- count). Every other quest is "skippable": you lose its XP and reward, but it never locks you out of any of those.
-- Profession quests are never called skippable.
--
-- The WoW Forever list ships with UglyUI (QuestImportant.lua), so the labels work on their own. If the quest database
-- addon your quest helper installs is loaded, its chain links are walked too (read through its public API), which
-- catches quests added after that list was made. That map is built once per session in the background.

local ns = UglyUI
if not ns then return end

-- dungeon and raid areas (positive zoneOrSort values): classic, plus later ones in case WoW Forever adds them
local DUNGEONS = {
    [133] = "Gnomeregan", [721] = "Gnomeregan", [10030] = "Gnomeregan", [10031] = "Gnomeregan", [10032] = "Gnomeregan",
    [209] = "Shadowfang Keep", [10014] = "Shadowfang Keep", [10015] = "Shadowfang Keep", [10016] = "Shadowfang Keep",
    [10017] = "Shadowfang Keep", [10018] = "Shadowfang Keep", [10019] = "Shadowfang Keep",
    [491] = "Razorfen Kraul", [1717] = "Razorfen Kraul",
    [717] = "The Stockade", [718] = "Wailing Caverns",
    [719] = "Blackfathom Deeps", [10020] = "Blackfathom Deeps", [10021] = "Blackfathom Deeps",
    [722] = "Razorfen Downs",
    [796] = "Scarlet Monastery", [6109] = "Scarlet Monastery", [6386] = "Scarlet Monastery",
    [10008] = "Scarlet Monastery", [10009] = "Scarlet Monastery", [10010] = "Scarlet Monastery",
    [978] = "Zul'Farrak", [1176] = "Zul'Farrak",
    [1337] = "Uldaman", [1517] = "Uldaman", [10033] = "Uldaman",
    [1417] = "Sunken Temple", [1477] = "Sunken Temple",
    [1581] = "The Deadmines", [10029] = "The Deadmines",
    [1583] = "Blackrock Spire", [10003] = "Blackrock Spire", [10004] = "Blackrock Spire", [10005] = "Blackrock Spire",
    [10006] = "Blackrock Spire", [10007] = "Blackrock Spire",
    [1584] = "Blackrock Depths", [1585] = "Blackrock Depths",
    [1977] = "Zul'Gurub", [2017] = "Stratholme", [10001] = "Stratholme",
    [2057] = "Scholomance", [10011] = "Scholomance", [10012] = "Scholomance", [10013] = "Scholomance",
    [2100] = "Maraudon", [10000] = "Maraudon",
    [2159] = "Onyxia's Lair", [2437] = "Ragefire Chasm",
    [2557] = "Dire Maul", [10022] = "Dire Maul", [10023] = "Dire Maul", [10024] = "Dire Maul", [10025] = "Dire Maul",
    [10026] = "Dire Maul", [10027] = "Dire Maul",
    [2677] = "Blackwing Lair", [2717] = "Molten Core",
    [3428] = "Temple of Ahn'Qiraj", [10040] = "Temple of Ahn'Qiraj", [10041] = "Temple of Ahn'Qiraj",
    [3429] = "Ruins of Ahn'Qiraj",
    [3456] = "Naxxramas", [10062] = "Naxxramas", [10063] = "Naxxramas", [10064] = "Naxxramas", [10065] = "Naxxramas",
    [10066] = "Naxxramas",
    -- new in WoW Forever
    [16544] = "City of Dalaran", [16560] = "City of Dalaran", [16550] = "The Drowned City", [16554] = "Blackmaw Hold",
    [16611] = "Ruins of Lordaeron", [16620] = "Alcaz Prison", [16732] = "Excavation Site: Wetlands",
    [16842] = "Krol'dok Stronghold", [16919] = "The Hall of Thanes", [16597] = "Hyjal Summit", [16871] = "The Barrow Deeps",
}
local LATER = {   -- later-expansion instances: count them as dungeons, without a name
    206, 1196, 2366, 2367, 3457, 3562, 3606, 3607, 3713, 3714, 3715, 3716, 3717, 3789, 3790, 3791, 3792, 3805, 3836,
    3845, 3847, 3848, 3849, 3923, 3959, 4075, 4100, 4131, 4196, 4228, 4264, 4265, 4272, 4273, 4277, 4415, 4416, 4493,
    4494, 4500, 4603, 4657, 4722, 4723, 4809, 4812, 4813, 4820,
}
for _, id in ipairs(LATER) do DUNGEONS[id] = DUNGEONS[id] or "a dungeon" end

-- attunements and keys (by title, since the chains around them are long): Onyxia, Molten Core, Blackwing Lair,
-- Upper Blackrock Spire, Scholomance, Naxxramas, Ahn'Qiraj
local ATTUNE = {}
for _, t in ipairs({
    "Dragonkin Menace", "The True Masters", "Marshal Windsor", "Abandoned Hope", "A Crumpled Up Note", "A Shred of Hope",
    "Jail Break!", "Stormwind Rendezvous", "The Great Masquerade", "The Dragon's Eye", "Drakefire Amulet",
    "Warlord's Command", "Eitrigg's Wisdom", "For The Horde!", "What the Wind Carries", "The Champion of the Horde",
    "The Testament of Rexxar", "Oculus Illusions", "Emberstrife", "The Test of Skulls, Scryer",
    "The Test of Skulls, Somnus", "The Test of Skulls, Chronalis", "The Test of Skulls, Axtroz", "Ascension...",
    "Blood of the Black Dragon Champion",
    "Attunement to the Core", "Blackhand's Command", "Seal of Ascension", "The Key to Scholomance",
    "The Dread Citadel - Naxxramas", "The Scepter of the Shifting Sands",
}) do ATTUNE[t] = true end

local state = "idle"          -- idle / building / ready / none (no database)
local keep = {}               -- [questID] = the dungeon or attunement it leads to (a name)
local known = {}              -- [questID] = true for every quest the database knows
local exempt = {}             -- [questID] = "class" / "profession"
local nQuests, nKeep = 0, 0

local function DBQ() return _G.QuestDB end

local function List(v)
    if type(v) == "number" then return { v } end
    return type(v) == "table" and v or nil
end

local function Build()
    local Q = DBQ()
    if not (Q and Q.GetAllIds and Q.Get) then state = "none" return end
    state = "building"
    local ok, ids = pcall(Q.GetAllIds)
    if not ok or type(ids) ~= "table" then state = "none" return end
    local back = {}           -- back[Y] = { X, ... }: X leads to Y
    local seeds = {}
    local function Link(x, y)
        if not y or y == x then return end
        local b = back[y]
        if not b then b = {} back[y] = b end
        b[#b + 1] = x
    end
    local function F(id, k) local ok2, v = pcall(Q.Get, id, k) return ok2 and v or nil end
    local co = coroutine.create(function()
        for n, id in ipairs(ids) do
            known[id] = true
            local zs = F(id, "zoneOrSort")
            if zs and zs > 0 and DUNGEONS[zs] then seeds[#seeds + 1] = { id, DUNGEONS[zs] } end
            if (F(id, "requiredClasses") or 0) > 0 then seeds[#seeds + 1] = { id, "a class quest" }
            elseif F(id, "requiredSkill") then exempt[id] = "profession" end
            local baked = ns.QuestImportant and ns.QuestImportant(id)
            if baked then seeds[#seeds + 1] = { id, baked } end
            Link(id, F(id, "nextQuestInChain"))
            Link(id, F(id, "breadcrumbForQuestId"))
            for _, c in ipairs(List(F(id, "childQuests")) or {}) do Link(id, c) end
            for _, p in ipairs(List(F(id, "preQuestSingle")) or {}) do Link(math.abs(p), id) end
            for _, p in ipairs(List(F(id, "preQuestGroup")) or {}) do Link(math.abs(p), id) end
            if n % 250 == 0 then coroutine.yield() end
        end
        nQuests = #ids
        -- attunement and key quests, by title (build the name index a slice at a time, not in one hitch)
        if Q.BuildNameIndexAsync then Q.BuildNameIndexAsync(250) end   -- yields inside our coroutine (no pcall: 5.1 can't yield across it)
        for t in pairs(ATTUNE) do
            local okN, hit = pcall(Q.IdsByName, t)
            if okN and type(hit) == "table" then
                for _, id in ipairs(hit) do seeds[#seeds + 1] = { id, "an attunement (" .. t .. ")" } end
            end
            coroutine.yield()
        end
        -- walk every chain backwards from its dungeon / attunement end
        local queue, head = {}, 1
        for _, s in ipairs(seeds) do
            if not keep[s[1]] then keep[s[1]] = s[2] queue[#queue + 1] = s[1] end
        end
        while head <= #queue do
            local y = queue[head] head = head + 1
            for _, x in ipairs(back[y] or {}) do
                if not keep[x] then keep[x] = keep[y] queue[#queue + 1] = x end
            end
            if head % 500 == 0 then coroutine.yield() end
        end
        nKeep = #queue
    end)
    local f = CreateFrame("Frame")
    f:SetScript("OnUpdate", function(self)
        local okC, err = coroutine.resume(co)
        if not okC then
            self:SetScript("OnUpdate", nil)
            state = "none"
            if ns.Debug then ns.Debug("quest chains: " .. tostring(err)) end
        elseif coroutine.status(co) == "dead" then
            self:SetScript("OnUpdate", nil)
            state = "ready"
            if ns.QuestLogRefresh then ns.QuestLogRefresh() end
            if ns.QuestSkipRefresh then ns.QuestSkipRefresh() end
        end
    end)
end

local CLASS_HEADERS
local function IsClassHeader(h)
    if not h then return end
    if not CLASS_HEADERS then
        CLASS_HEADERS = {}
        for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
            for _, n in pairs(t) do CLASS_HEADERS[n] = true end
        end
    end
    return CLASS_HEADERS[h]
end

-- What a quest leads to:
--   "keep", <name>   - important: a dungeon / raid / attunement / class / sleeping bag quest, or part of a chain to one
--   "skippable"      - leads to none of them
--   nil              - unknown (a profession quest, or the quest database is still being read)
-- header (optional) is the quest log header the quest sits under; tag is the quest's tag (81 dungeon, 62 raid).
function ns.QuestChain(qid, title, header, tag)
    if not qid then return end
    if ns.QuestMarked and ns.QuestMarked(qid) then return "keep", "a quest you marked as important" end
    local baked = ns.QuestImportant and ns.QuestImportant(qid)
    if baked then return "keep", baked end
    local mount = ns.QuestMount and ns.QuestMount(title)
    if mount then return "keep", mount end
    if title and ATTUNE[title] then return "keep", "an attunement (" .. title .. ")" end
    if IsClassHeader(header) then return "keep", "a class quest" end
    if tag == 81 then return "keep", header or "a dungeon" end
    if tag == 62 then return "keep", header or "a raid" end
    if state == "ready" then
        if keep[qid] then return "keep", keep[qid] end
        if exempt[qid] then return end
        return "skippable"
    end
    if state == "building" or state == "idle" then return end
    return "skippable"   -- no quest database: the shipped list decides
end

function ns.QuestChainsReady() return state == "ready" end
function ns.QuestChainsState() return state, nQuests, nKeep end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    -- give the login rush a few seconds first
    C_Timer.After(6, function()
        if state == "idle" and ns.GetDB and ns.GetDB().quests.skipChains ~= false then ns.Try("Quest log", Build) end
    end)
end)
-- loaded on demand after login: PLAYER_ENTERING_WORLD may already be past
if IsLoggedIn and IsLoggedIn() then ev:GetScript("OnEvent")(ev) end

-- /ucheck-style probe: /uq chains
function ns.QuestChainsProbe()
    local st, n, k = ns.QuestChainsState()
    ns.P(("quest chains: %s - %d quests known, %d important (dungeon, raid, attunement, class or sleeping bag)."):format(st, n, k))
end

-- /uq chains: how far the chain map got
do
    local old = SlashCmdList and SlashCmdList.UGLYUIQUESTS
    if old then
        SlashCmdList.UGLYUIQUESTS = function(msg)
            if (msg or ""):lower():match("^%s*chains%s*$") then ns.QuestChainsProbe() else old(msg) end
        end
    end
end
