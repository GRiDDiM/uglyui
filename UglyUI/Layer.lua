-- UglyUI - Layer
-- Which layer of the zone you're on, read-only: every NPC's ID carries the number of the zone copy (layer) it
-- lives in, so UglyUI reads it off whatever you target, mouse over or see a nameplate for. Nothing is sent,
-- no invites, no swapping.
-- The game doesn't say which layer number that is, so each zone's layers get letters in the order you meet
-- them: A, B, C... (server restarts renumber them, so old ones are forgotten after a few days).
-- Shows as a small tag at the bottom of the minimap; hover it for details. /ulayer says it in chat.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "layer",
    defaults = {
        enabled = true,    -- the tag on the minimap
        chat    = false,   -- a chat line when your layer changes in the same zone
        seen    = {},      -- ["Realm:mapID"] = { { id = "zoneUID", t = time }, ... }
    },
}
ns.RegisterModule(M)

local FORGET = 3 * 24 * 3600
local cur = { zone = nil, id = nil, pending = nil, pendingN = 0, t = 0 }

local function L() return db and db.layer end
local function Now() return time and time() or 0 end

local function ZoneKey()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local realm = GetRealmName and GetRealmName() or ""
    return realm .. ":" .. tostring(map or (GetRealZoneText and GetRealZoneText()) or "?"), map
end

local function ZoneName()
    return (GetRealZoneText and GetRealZoneText()) or "this zone"
end

-- the letter for a layer ID in a zone (A for the first one you met there), adding it if it's new
local function Letter(zk, id, add)
    local S = L()
    local list = S.seen[zk]
    if not list then
        if not add then return end
        list = {}
        S.seen[zk] = list
    end
    for i, e in ipairs(list) do
        if e.id == id then
            if add then e.t = Now() end
            return string.char(64 + i), i
        end
    end
    if not add then return end
    if #list >= 26 then table.remove(list, 1) end
    list[#list + 1] = { id = id, t = Now() }
    return string.char(64 + #list), #list
end

local function Prune()
    local S = L()
    for zk, list in pairs(S.seen) do
        for i = #list, 1, -1 do if Now() - (list[i].t or 0) > FORGET then table.remove(list, i) end end
        if #list == 0 then S.seen[zk] = nil end
    end
end

---------------------------------------------------------------------------
-- The tag
---------------------------------------------------------------------------
local tag

local function Tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Layer")
    local zk = ZoneKey()
    if cur.id and cur.zone == zk then
        GameTooltip:AddDoubleLine(ZoneName(), "Layer " .. (Letter(zk, cur.id) or "?"), 1, 1, 1, 0.4, 0.9, 1)
        GameTooltip:AddDoubleLine("Layer ID", cur.id, 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    else
        GameTooltip:AddLine("Not known yet - target or mouse over any NPC.", 1, 1, 1, true)
    end
    local list = L().seen[zk]
    if list and #list > 1 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Layers you've been on here:", 0.7, 0.7, 0.7)
        for i, e in ipairs(list) do
            GameTooltip:AddDoubleLine("  " .. string.char(64 + i), e.id .. (e.id == cur.id and "  (now)" or ""), 1, 1, 1, 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Read off nearby NPCs. Letters are per zone, in the order you met each layer - "
        .. "the game doesn't give layers real numbers.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function Show()
    if not (db and L().enabled and Minimap) then if tag then tag:Hide() end return end
    if not tag then
        tag = CreateFrame("Frame", "UglyUILayerTag", Minimap)
        tag:SetSize(60, 14)
        tag:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, 6)
        tag:SetFrameLevel(Minimap:GetFrameLevel() + 8)
        tag.text = tag:CreateFontString(nil, "OVERLAY")
        tag.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
        tag.text:SetPoint("CENTER")
        tag:EnableMouse(true)
        tag:SetScript("OnEnter", Tip)
        tag:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local inInst = IsInInstance and IsInInstance()
    if inInst then tag:Hide() return end
    local zk = ZoneKey()
    if cur.id and cur.zone == zk then
        tag.text:SetText("|cff66ccffLayer " .. (Letter(zk, cur.id) or "?") .. "|r")
    else
        tag.text:SetText("|cff888888Layer ?|r")
    end
    tag:SetWidth(math.max(40, tag.text:GetStringWidth() + 8))
    tag:Show()
end

---------------------------------------------------------------------------
-- Reading NPC IDs
---------------------------------------------------------------------------
local function FromGUID(guid)
    guid = ns.Known(guid)
    if type(guid) ~= "string" then return end
    local kind, _, _, _, zoneUID = strsplit("-", guid)
    if (kind == "Creature" or kind == "Vehicle") and zoneUID and zoneUID ~= "" and zoneUID ~= "0" then return zoneUID end
end

local function Saw(unit)
    if not db or (IsInInstance and IsInInstance()) then return end
    local id = FromGUID(UnitGUID(unit))
    if not id then return end
    local zk = ZoneKey()
    if cur.zone ~= zk then
        cur.zone, cur.id, cur.pending, cur.pendingN = zk, nil, nil, 0
    end
    if id == cur.id then cur.pending, cur.pendingN = nil, 0 return end
    if not cur.id then
        cur.id = id
        Letter(zk, id, true)
        Show()
        return
    end
    -- a different layer ID: only believe it after two sightings (an odd NPC near a zone border can differ)
    if cur.pending == id then cur.pendingN = cur.pendingN + 1 else cur.pending, cur.pendingN = id, 1 end
    if cur.pendingN < 2 then return end
    local old = Letter(zk, cur.id) or "?"
    cur.id, cur.pending, cur.pendingN = id, nil, 0
    local new = Letter(zk, id, true)
    if L().chat then ns.P(("layer changed in %s: %s -> %s."):format(ZoneName(), old, new)) end
    Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_TARGET_CHANGED",
                     "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, unit)
    if not db then return end
    if e == "PLAYER_TARGET_CHANGED" then ns.Try("Layer", Saw, "target")
    elseif e == "UPDATE_MOUSEOVER_UNIT" then ns.Try("Layer", Saw, "mouseover")
    elseif e == "NAME_PLATE_UNIT_ADDED" then if unit then ns.Try("Layer", Saw, unit) end
    else
        if ZoneKey() ~= cur.zone then cur.zone, cur.id, cur.pending, cur.pendingN = nil, nil, nil, 0 end
        ns.Try("Layer", Show)
    end
end)

SLASH_UGLYUILAYER1 = "/ulayer"
SlashCmdList.UGLYUILAYER = function()
    if not db then return end
    local zk = ZoneKey()
    if cur.id and cur.zone == zk then
        local list = L().seen[zk] or {}
        ns.P(("%s: layer %s (ID %s) - %d layer%s seen here."):format(ZoneName(), Letter(zk, cur.id) or "?", cur.id,
            #list, #list == 1 and "" or "s"))
    else
        ns.P("layer not known yet - target or mouse over any NPC.")
    end
end

function M.apply()
    db = ns.GetDB()
    if type(L().seen) ~= "table" then L().seen = {} end
    if not L().chatOff then L().chatOff, L().chat = true, false end   -- was on by default: off once, then it stays as picked
    if not M.pruned then M.pruned = true Prune() end
    Show()
end
