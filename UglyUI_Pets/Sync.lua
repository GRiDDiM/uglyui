-- UglyUI - Ugly Pets sync: UglyUI players quietly say hi to each other with hidden addon messages
-- (prefix "UglyPets"; nobody sees them in chat) and share which pet they walk with. Players who run UglyUI get their
-- pet drawn next to their friendly nameplate. Battle messages (B*) are handed to the Ugly Pets Pack when it's installed.
--   HI|ver|pet|style|pack   hello (guild, group, or a whisper to someone you target or see)
--   HY|ver|pet|style|pack   hello back (whisper)
-- /upets who lists the UglyUI players seen this session. /upets battle and /upets practice need the pack.
local ns = UglyUI
if not ns then return end

local PREFIX, VER = "UglyPets", 1
local users, replied, greeted = {}, {}, {}
ns.PetsUsers = users
local lastHello, lastSent = "", 0

local function N(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if canaccessvalue and not canaccessvalue(v) then return nil end
    return v
end
local function Opt()
    local db = ns.GetDB and ns.GetDB()
    return db and type(db.pets) == "table" and db.pets or {}
end
local function Short(full) return full and (Ambiguate and Ambiguate(full, "none") or full:gsub("%-.*$", "")) end
local function Me() return N(UnitName("player")) end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
elseif RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(PREFIX) end

local function Send(text, chan, target)
    local f = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if f then pcall(f, PREFIX, text, chan, target) end
end
ns.PetsSend = Send

local function Hello(tag)
    local o = Opt()
    return ("%s|%d|%s|%s|%d"):format(tag or "HI", VER, o.pet or "uggo", o.style == "classic" and "c" or "w", ns.PETS_PACK and 1 or 0)
end

local function Broadcast()
    local msg = Hello()
    lastHello, lastSent = msg, GetTime()
    if IsInGuild and IsInGuild() then Send(msg, "GUILD") end
    if IsInRaid and IsInRaid() then Send(msg, "RAID")
    elseif IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then Send(msg, "INSTANCE_CHAT")
    elseif IsInGroup and IsInGroup() then Send(msg, "PARTY") end
end

-- whisper hello to one player (someone you target or whose nameplate shows), at most every 10 minutes each.
-- A whisper to someone the game can't reach (another realm, phased, just logged off) makes it print
-- "No player named X is currently playing" - in a city that was a stream of lines. So: nameplate hellos are
-- skipped while resting (cities, inns), at most 6 a minute go out, and that system line is hidden for anyone we
-- just whispered (and they're left alone for an hour).
local queue, qTicker = {}, nil
local sentTo = {}        -- [name as whispered, lower case] = time: for hiding the "not playing" line
local plateBudget, budgetAt = 6, 0
local function Greet(full, fromPlate)
    local who = Short(full)
    if not who or who == Me() then return end
    local now = GetTime()
    if greeted[who] and now - greeted[who] < 600 then return end
    if fromPlate then
        if IsResting and IsResting() then return end
        if now - budgetAt > 60 then budgetAt, plateBudget = now, 6 end
        if plateBudget <= 0 then return end
        plateBudget = plateBudget - 1
    end
    greeted[who] = now
    queue[#queue + 1] = full
    if not qTicker then
        qTicker = C_Timer.NewTicker(1.5, function()
            local t = table.remove(queue, 1)
            if t then
                sentTo[t:lower()] = GetTime()
                sentTo[(Short(t) or t):lower()] = GetTime()
                Send(Hello(), "WHISPER", t)
            end
            if #queue == 0 and qTicker then qTicker:Cancel() qTicker = nil end
        end)
    end
end

---------------------------------------------------------------------------
-- other players' pets beside their nameplates
---------------------------------------------------------------------------
local pool, shown = {}, {}
local ANG = 16
local function PetDef(info)
    local by = ns.PETS_BY_KEY or {}
    local def = by[info.pet] or by.uggo
    if def and info.style ~= "c" and type(def.wow) == "table" and def.wow.idle then
        return def.wow.idle, def.wow.feet or def.feet
    end
    return def and def.idle, def and def.feet
end
local function GetFrame()
    local f = table.remove(pool)
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(44, 44)
    f:SetFrameStrata("BACKGROUND")
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetSize(44, 44)
    f.tex:SetPoint("BOTTOM")
    f.hat, f.extra = f:CreateTexture(nil, "ARTWORK", nil, 2), f:CreateTexture(nil, "ARTWORK", nil, 1)
    f:SetScript("OnUpdate", function(self, el)
        self.t = (self.t or 0) + el
        self.tex:SetPoint("BOTTOM", 0, math.abs(math.sin(self.t * 3)) * 3)
    end)
    return f
end
local function Detach(unit)
    local f = shown[unit]
    if not f then return end
    f:Hide() f:ClearAllPoints()
    shown[unit] = nil
    pool[#pool + 1] = f
end
local function Attach(unit)
    Detach(unit)
    if Opt().showOthers == false then return end
    local full = N(GetUnitName(unit, true))
    local info = full and users[Short(full)]
    if not info then return end
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
    local sheet, feet = PetDef(info)
    if not sheet then return end
    local f = GetFrame()
    local ok = pcall(f.SetPoint, f, "BOTTOMLEFT", plate, "BOTTOMRIGHT", -8, -10)
    if not ok then pool[#pool + 1] = f return end
    f.tex:SetTexture(sheet)
    local hy = 0.5 / 128
    f.tex:SetTexCoord(8 / ANG + 0.5 / 2048, 9 / ANG - 0.5 / 2048, hy, 1 - hy)   -- facing the camera
    local by = ns.PETS_BY_KEY or {}
    if ns.PetsDress then ns.PetsDress(f.hat, f.extra, by[info.pet] or by.uggo, 8, 0, f.tex, 44) end
    f:Show()
    shown[unit] = f
end
local function RefreshPlates()
    for unit in pairs(shown) do Detach(unit) end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) and UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then Attach(unit) end
    end
end
ns.PetsRefreshOthers = RefreshPlates

---------------------------------------------------------------------------
-- messages
---------------------------------------------------------------------------
local function Split(s)
    local t = {}
    for part in (s .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
    return t
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("NAME_PLATE_UNIT_ADDED")
ev:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
local rosterAt = 0
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "CHAT_MSG_ADDON" then
        local prefix, text, chan, sender = a1, a2, a3, a4
        if prefix ~= PREFIX or type(text) ~= "string" or not sender then return end
        local who = Short(sender)
        if who == Me() then return end
        local f = Split(text)
        local cmd = f[1]
        if cmd == "HI" or cmd == "HY" then
            users[who] = { pet = f[3] or "uggo", style = f[4] or "w", pack = f[5] == "1", ver = tonumber(f[2]) or 0,
                           sender = sender, t = GetTime() }
            if cmd == "HI" and (not replied[who] or GetTime() - replied[who] > 300) then
                replied[who] = GetTime()
                Send(Hello("HY"), "WHISPER", sender)
            end
            RefreshPlates()
            if ns.RefreshConfig then pcall(ns.RefreshConfig) end   -- the Pets page's battle list
        elseif cmd and cmd:sub(1, 1) == "B" then
            if ns.PetsBattleMsg then ns.PetsBattleMsg(cmd, f, sender, who)
            elseif cmd == "BC" then Send("BD|" .. (f[2] or "") .. "|nopack", "WHISPER", sender) end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(8, Broadcast)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if GetTime() - rosterAt > 10 then rosterAt = GetTime() C_Timer.After(2, Broadcast) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") and UnitIsFriend("player", "target") then
            local full = N(GetUnitName("target", true))
            if full then Greet(full) end
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local unit = a1
        if UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") and UnitIsFriend("player", unit) then
            local full = N(GetUnitName(unit, true))
            if full and not users[Short(full)] then Greet(full, true) end
            Attach(unit)
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        Detach(a1)
    end
end)

-- hide "No player named X is currently playing" when X is someone we just sent a hidden hello to
if ChatFrame_AddMessageEventFilter and type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" then
    local pat = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return false end
        local name = msg:match(pat)
        if not name then return false end
        name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("[%[%]]", "")
        local key = name:lower()
        local t = sentTo[key] or sentTo[(Short(name) or name):lower()]
        if t and GetTime() - t < 30 then
            greeted[Short(name) or name] = GetTime() + 3000   -- unreachable: leave them alone for about an hour
            return true
        end
        return false
    end)
end

-- say hi again when you switch pets or styles
C_Timer.NewTicker(20, function() if Hello() ~= lastHello and GetTime() - lastSent > 15 then Broadcast() end end)

-- the Ugly Pets Pack (extra pets + battles) loads on demand with this module
C_Timer.After(0, function()
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if load then pcall(load, "UglyPets_Pack") end
end)

---------------------------------------------------------------------------
-- /upets who | battle [name] | practice
---------------------------------------------------------------------------
local NEED_PACK = "Pet battles need the |cffffd200Ugly Pets Pack|r addon (more pets + battles). Get it where you got UglyUI."
function ns.PetsSyncCommand(cmd, rest)
    if cmd == "who" then
        local n = 0
        for who, u in pairs(users) do
            local def = ns.PETS_BY_KEY and ns.PETS_BY_KEY[u.pet]
            ns.P(("%s - %s%s"):format(who, def and def.name or u.pet, u.pack and " (can battle)" or ""))
            n = n + 1
        end
        if n == 0 then ns.P("No UglyUI players seen yet. They say hi when you target them, group up or share a guild.") end
        return true
    elseif cmd == "battle" or cmd == "duel" then
        if ns.PetBattleChallenge then ns.PetBattleChallenge(rest) else ns.P(NEED_PACK) end
        return true
    elseif cmd == "practice" then
        if ns.PetBattlePractice then ns.PetBattlePractice() else ns.P(NEED_PACK) end
        return true
    elseif cmd == "others" then
        local o = Opt()
        o.showOthers = o.showOthers == false
        ns.P("Other players' pets by their nameplates: " .. (o.showOthers and "on" or "off"))
        RefreshPlates()
        return true
    end
end
local base = SlashCmdList.UGLYUIPETS
if base then
    SlashCmdList.UGLYUIPETS = function(msg)
        local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
        if ns.PetsSyncCommand(cmd:lower(), rest) then return end
        return base(msg)
    end
end
