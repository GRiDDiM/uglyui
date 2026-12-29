-- UglyUI - Uggo's quest notes: who you hand a quest in to, where, and how to do it.
-- The notes are in UggoQuests.lua (generated); spots your own characters have seen (UglyUI's quest module) win over them.
-- "Ask Uggo" on the quest details page (UglyUI_Quests\QuestLog.lua), /uggo quests, or just ask him about a quest by name.

local ns = UglyUI
if not ns then return end

local function DB() return ns.GetDB and ns.GetDB() end
local function On() local db = DB() return db and db.uggo and db.uggo.enabled ~= false end

local function MapName(m)
    local i = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    return i and i.name
end

-- a spot your characters have seen { m, x, y, n }  ->  { who, zone, x, y }
local function Seen(list, id)
    local g = list and list[id]
    local zone = g and g.n and MapName(g.m)
    if zone and g.x and g.y then return { g.n, zone, g.x * 100, g.y * 100 } end
end

local function Info(id)
    local db = DB()
    local d = (ns.UGGO_QUESTS or {})[id] or {}
    local Q = db and db.quests or {}
    local own = Q.givers_db and Q.givers_db[id]
    local r = { t = d.t or (own and own.t), l = d.l, h = d.h, s = Seen(Q.givers_db, id) or d.s, e = Seen(Q.enders_db, id) or d.e }
    if r.e or r.h then return r end
end

function ns.UggoHasQuest(id) return (id and On() and Info(id)) and true or false end

local function InLog(id)
    return C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) and true or false
end

local function Place(s)
    local at = s[3] and s[4] and (" (%d, %d)"):format(math.floor(s[3] + 0.5), math.floor(s[4] + 0.5)) or ""
    return ("%s in %s%s"):format(s[1], s[2], at)
end

-- the hand-in in a few words, for the "New quest" message
function ns.UggoQuestHandIn(id)
    local r = On() and Info(id)
    return r and r.e and ("hand in to " .. Place(r.e)) or nil
end

local function Pin(s)
    if s and s[3] and s[4] and ns.PinDungeon and ns.PinDungeon({ s[1], s[2], s[3], s[4] }) then
        ns.P(("pinned %s - follow the arrow."):format(Place(s)))
    else
        ns.P("I couldn't pin that spot on your map.")
    end
end

-- what's left: the objectives that aren't done yet
local function Left(id)
    local out = {}
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return out end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
        if o.text and o.text ~= "" and not o.finished then out[#out + 1] = o.text end
    end
    return out
end

-- text, buttons
local function Tell(id, title)
    local r = Info(id)
    if not r then return end
    local log = InLog(id)
    local done = log and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
    local lines, acts = {}, {}
    lines[1] = ("\"%s\"%s"):format(title or r.t or "That quest", r.l and (" (level %d)"):format(r.l) or "")
    if not log and r.s then lines[#lines + 1] = "Starts at: " .. Place(r.s) .. "." end
    if log and not done then
        local left = Left(id)
        if #left > 0 then lines[#lines + 1] = "Still to do: " .. table.concat(left, ", ") .. "." end
    end
    if r.h and not done then lines[#lines + 1] = r.h end
    if r.e then lines[#lines + 1] = (done and "It's done! Hand it in to " or "Hand it in to ") .. Place(r.e) .. "." end
    if not log and r.s and r.s[3] then acts[#acts + 1] = { "Pin the start", function() Pin(r.s) end } end
    if log and not done and ns.ArrowSetQuest then acts[#acts + 1] = { "Point the arrow", function() (ns.UggoPointQuest or ns.ArrowSetQuest)(id) end } end
    if r.e and r.e[3] then acts[#acts + 1] = { "Pin hand-in", function() Pin(r.e) end } end
    return table.concat(lines, "\n"), acts
end

-- the "Ask Uggo" button on the quest details page
function ns.UggoAskQuest(q)
    if not (q and q.id) then return end
    local text, acts = Tell(q.id, q.title)
    if not text then return end
    if InCombatLockdown() or not ns.UggoSayActs then ns.P("|cffffd200Uggo:|r " .. text) return end
    if ns.UggoShow then ns.UggoShow() end
    ns.UggoSayActs(text, acts, { open = true, q = q.title })
end

-- { { id, title } } for the quests in your log
local function LogQuests()
    local out = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return out end
    for i = 1, (C_QuestLog.GetNumQuestLogEntries()) or 0 do
        local t = C_QuestLog.GetInfo(i)
        if t and not t.isHeader and not t.isHidden and t.questID and t.questID > 0 then out[#out + 1] = { id = t.questID, title = t.title } end
    end
    return out
end

-- "where do I turn in Delivering Daffodils": the longest quest title he has notes on that's in the question
local INTENT = { "quest", "turn in", "turnin", "hand in", "handin", "complete", "finish", "how do i do", "how to do", "who gives", "start", "pick up" }
local function Norm(s) return " " .. (tostring(s or ""):lower():gsub("'", ""):gsub("[^%w]+", " "):gsub("^ ", ""):gsub(" $", "")) .. " " end
local titles
local function Titles()
    if titles then return titles end
    titles = {}
    for id, d in pairs(ns.UGGO_QUESTS or {}) do
        local n = Norm(d.t)
        if #n >= 7 then titles[n] = titles[n] or {} table.insert(titles[n], id) end
    end
    return titles
end
function ns.UggoQuestAsk(low)
    if not On() then return end
    local q = Norm(low)
    if q == " my quests " or q == " quest notes " then return ns.UggoQuestList(true) end
    local want = false
    for _, w in ipairs(INTENT) do if q:find(w, 1, true) then want = true break end end
    local best, ids
    for n, list in pairs(Titles()) do
        if (n == q or (want and q:find(n, 1, true))) and (not best or #n > #best) then best, ids = n, list end
    end
    if not ids then return end
    -- several quests can share a title (chains): the one in your log, then your faction's, then the first
    local mine = (UnitFactionGroup("player") or ""):sub(1, 1)
    local function Rank(id)
        local f = ns.UGGO_QUESTS[id].f
        return (InLog(id) and 0 or 10) + ((not f or f == mine) and 0 or 5)
    end
    local pick
    for _, id in ipairs(ids) do
        if not pick or Rank(id) < Rank(pick) or (Rank(id) == Rank(pick) and id < pick) then pick = id end
    end
    return Tell(pick)
end

-- /uggo quests: which quests in your log he has notes on
function ns.UggoQuestList(textOnly)
    local have, total = {}, 0
    for _, q in ipairs(LogQuests()) do
        total = total + 1
        if ns.UggoHasQuest(q.id) then have[#have + 1] = q.title end
    end
    local text = #have == 0 and ("I don't have notes on any of your %d quests yet."):format(total)
        or ("I have notes on %d of your %d quests: %s. Open one in your quest log and click Ask Uggo."):format(#have, total, table.concat(have, ", "))
    if textOnly then return text, { "questlog" } end
    ns.P("|cffffd200Uggo:|r " .. text)
end

-- after login or /reload: say which quests in your log he has new notes on (each quest once)
C_Timer.After(25, function()
    local db = DB()
    if not On() or not ns.UggoSayActs then return end
    db.uggo.questTold = db.uggo.questTold or {}
    local told, new = db.uggo.questTold, {}
    for _, q in ipairs(LogQuests()) do
        if (ns.UGGO_QUESTS or {})[q.id] and not told[q.id] then
            told[q.id] = true
            new[#new + 1] = q.title
        end
    end
    if #new == 0 or db.uggo.chat == "quiet" then return end
    local names = table.concat(new, ", ", 1, math.min(3, #new)) .. (#new > 3 and (" and %d more"):format(#new - 3) or "")
    ns.UggoSayActs(("Beep! I've got notes on %d quest%s in your log: %s. Open one and click Ask Uggo."):format(#new, #new == 1 and "" or "s", names),
        { "questlog" }, { key = "questnotes" })
end)

---------------------------------------------------------------------------
-- Help train him: facts about quests he has no notes on yet go in the training file (UggoTrainingDB, see /uggo share).
-- Same "Log questions he can't answer" setting. Only quest facts: titles, objectives, NPCs and where they stand.
--   quests: "id~level~faction~zone header~title~objectives~summary"
--   qspots: "E131~faction~level~zone~x~y~npc~title"   (E = hand-in, S = start)
---------------------------------------------------------------------------
local QUESTS_MAX, SPOTS_MAX = 300, 600
local function Field(s, n)
    if issecretvalue and issecretvalue(s) then return "" end
    s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", ""):gsub("[%c]+", " "):gsub("~", "-")
    local me = UnitName("player")
    if me and #me > 1 then   -- quest text can address you by name: leave it out
        local out, at = "", 1
        local from, to = s:find(me, 1, true)
        while from do
            out, at = out .. s:sub(at, from - 1) .. "adventurer", to + 1
            from, to = s:find(me, at, true)
        end
        s = out .. s:sub(at)
    end
    return (s:sub(1, n))
end
local seenQuests = {}   -- [id] = line, from your log since login
local function NoteQuests()
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return end
    local header = ""
    for i = 1, (C_QuestLog.GetNumQuestLogEntries()) or 0 do
        local t = C_QuestLog.GetInfo(i)
        if t and t.isHeader then header = t.title
        elseif t and not t.isHidden and t.questID and t.questID > 0 and t.title and not (ns.UGGO_QUESTS or {})[t.questID] then
            local objs, summary, ok, list = {}, nil, nil, nil
            if C_QuestLog.GetQuestObjectives then ok, list = pcall(C_QuestLog.GetQuestObjectives, t.questID) end
            for _, o in ipairs(ok and type(list) == "table" and list or {}) do objs[#objs + 1] = Field(o.text, 80) end
            if GetQuestLogQuestText then
                local ok2, _, s = pcall(GetQuestLogQuestText, i)
                summary = ok2 and s or nil
            end
            seenQuests[t.questID] = table.concat({ t.questID, tonumber(t.level) or 0, UnitFactionGroup("player") or "", Field(header, 60),
                Field(t.title, 100), Field(table.concat(objs, "; "), 280), Field(summary, 280) }, "~")
        end
    end
end
local function SaveFacts()
    local db = DB()
    local T = UggoTrainingDB
    if type(T) ~= "table" or not (db and db.uggo and db.uggo.logMissed ~= false) then return end
    pcall(NoteQuests)
    local quests, have = {}, {}
    for id, line in pairs(seenQuests) do have[id] = true quests[#quests + 1] = line end
    for _, line in ipairs(type(T.quests) == "table" and T.quests or {}) do   -- from earlier sessions, until he has notes on them
        local id = tonumber(tostring(line):match("^(%d+)~"))
        if id and not have[id] and not (ns.UGGO_QUESTS or {})[id] and #quests < QUESTS_MAX then have[id] = true quests[#quests + 1] = line end
    end
    -- the shared settings: with character-only settings, the character's copy of these is emptied on logout
    local Q = (ns.globalDB or db).quests or {}
    local spots = {}
    for key, list in pairs({ E = Q.enders_db or {}, S = Q.givers_db or {} }) do
        for id, g in pairs(list) do
            local d = (ns.UGGO_QUESTS or {})[id]
            local known = d and (key == "E" and d.e or d.s)
            local zone = MapName(g.m)
            if #spots < SPOTS_MAX and not (known and known[3]) and zone and g.n and g.x and g.y then
                local start = (Q.givers_db or {})[id] or {}
                spots[#spots + 1] = ("%s%d~%s~%d~%s~%.1f~%.1f~%s~%s"):format(key, id, start.f or "", tonumber(start.l) or 0,
                    Field(zone, 60), g.x * 100, g.y * 100, Field(g.n, 60), Field(start.t or (d and d.t), 100))
            end
        end
    end
    T.quests, T.qspots = quests, spots
end
C_Timer.After(20, function() if On() and ns.UggoTDB then pcall(ns.UggoTDB) end end)   -- brings an older log in first
local fev, fwait = CreateFrame("Frame"), false
for _, e in ipairs({ "QUEST_LOG_UPDATE", "PLAYER_LOGOUT" }) do fev:RegisterEvent(e) end
fev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGOUT" then pcall(SaveFacts) return end   -- fires on /reload too
    if fwait or InCombatLockdown() then return end
    fwait = true
    C_Timer.After(5, function() fwait = false pcall(NoteQuests) end)
end)
