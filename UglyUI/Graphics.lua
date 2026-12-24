-- UglyUI - Graphics presets
-- One click sets the game's graphics: Potato (everything lowest), Balanced, Superb, or Auto, which watches
-- your frame rate and steps the graphics down when it drops under your target and back up when there's room.
-- Before the first change UglyUI saves your own settings; picking "My own settings" (or /ugfx off) puts
-- them back. Changes wait until you're out of combat, so a fight never hitches.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "graphics",
    defaults = {
        preset  = "mine",   -- mine / potato / balanced / superb / auto
        target  = 60,       -- Auto: the frame rate to hold
        chat    = true,     -- Auto: a chat line when it steps up or down
        raid    = true,     -- also set the separate raid & battleground graphics
        level   = 6,        -- Auto: where it is now, 1 (potato) to 10 (superb)
        applied = nil,      -- the preset last put into the game
        saved   = nil,      -- the player's own settings, from before UglyUI changed anything
    },
}
ns.RegisterModule(M)

ns.GRAPHICS_PRESETS = { "mine", "potato", "balanced", "superb", "auto" }
ns.GRAPHICS_NAMES = { mine = "My own settings", potato = "Potato", balanced = "Balanced", superb = "Superb", auto = "Auto" }

-- each setting: { cvar, potato, balanced, superb } (the game's own scales; Auto slides between potato and superb)
local SETTINGS = {
    { "graphicsTextureResolution", 0, 1, 2 },
    { "graphicsShadowQuality",     0, 2, 5 },
    { "graphicsLiquidDetail",      0, 1, 3 },
    { "graphicsParticleDensity",   0, 3, 5 },
    { "graphicsSSAO",              0, 1, 4 },
    { "graphicsDepthEffects",      0, 1, 3 },
    { "graphicsComputeEffects",    0, 1, 4 },
    { "graphicsOutlineMode",       1, 2, 2 },   -- keep target outlines even on potato
    { "graphicsViewDistance",      0, 5, 9 },
    { "graphicsEnvironmentDetail", 0, 5, 9 },
    { "graphicsGroundClutter",     0, 4, 9 },
    { "graphicsSpellDensity",      0, 1, 2 },
    { "graphicsProjectedTextures", 0, 1, 1 },
}
local QUALITY = { potato = 1, balanced = 5, superb = 10 }   -- the game's overall quality slider
local COL = { potato = 2, balanced = 3, superb = 4 }

local function G() return db and db.graphics end

local function GetCV(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    return GetCVar and GetCVar(name)
end
local function SetCV(name, v)
    if GetCV(name) == nil then return end            -- not a setting in this client: skip it
    local ok = pcall(function()
        if C_CVar and C_CVar.SetCVar then C_CVar.SetCVar(name, tostring(v)) else SetCVar(name, tostring(v)) end
    end)
    return ok
end

local function AllNames()
    local list = { "graphicsQuality", "RAIDgraphicsQuality" }
    for _, s in ipairs(SETTINGS) do list[#list + 1] = s[1]; list[#list + 1] = "RAID" .. s[1] end
    return list
end

-- remember the player's own settings once, before the first change
local function Snapshot()
    local S = G()
    if S.saved then return end
    local saved = {}
    for _, n in ipairs(AllNames()) do
        local v = GetCV(n)
        if v ~= nil then saved[n] = v end
    end
    S.saved = saved
end

local function Restore()
    local S = G()
    if not S.saved then return false end
    for n, v in pairs(S.saved) do SetCV(n, v) end
    S.saved = nil
    return true
end

local function Put(name, v)
    SetCV(name, v)
    if G().raid then SetCV("RAID" .. name, v) end
end

-- level 1..10: 1 = potato, 10 = superb, in between slides each setting along
local function ApplyLevel(level)
    level = math.max(1, math.min(10, level))
    local t = (level - 1) / 9
    for _, s in ipairs(SETTINGS) do
        Put(s[1], math.floor(s[2] + (s[4] - s[2]) * t + 0.5))
    end
    Put("graphicsQuality", level)
end

local function ApplyPreset(p)
    if p == "auto" then return ApplyLevel(G().level) end
    local c = COL[p]
    for _, s in ipairs(SETTINGS) do Put(s[1], s[c]) end
    Put("graphicsQuality", QUALITY[p])
end

local function Say(msg)
    if ns.Print then ns.Print(msg) else print("|cff00ccffUglyUI|r " .. msg) end
end

---------------------------------------------------------------------------
-- Auto: watch the frame rate
---------------------------------------------------------------------------
local samples, nS = {}, 0
local calm = 0            -- time since entering the world, loading hitches don't count
local upStreak = 0
local lastUp = { level = nil, t = 0 }
local ceiling, ceilingUntil = 10, 0
local tick, evalT = 0, 0

local function AvgFPS()
    if nS == 0 then return end
    local sum = 0
    for i = 1, nS do sum = sum + samples[i] end
    return sum / nS
end

local function Step(dir, fps)
    local S = G()
    local now = GetTime()
    local new = S.level + dir
    if new < 1 or new > 10 then return end
    if dir > 0 then
        if new > ceiling and now < ceilingUntil then return end
        lastUp.level, lastUp.t = new, now
    elseif lastUp.level == S.level and now - lastUp.t < 90 then
        -- it just went up to this level and couldn't hold it: stay below for a while
        ceiling, ceilingUntil = S.level - 1, now + 600
    end
    S.level = new
    ApplyLevel(new)
    samples, nS = {}, 0
    if S.chat then
        Say(("graphics %s to %d/10 (%d fps, target %d)."):format(dir < 0 and "down" or "up", new, math.floor(fps + 0.5), S.target))
    end
end

local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, el)
    local S = G()
    if not S or S.preset ~= "auto" then return end
    calm = calm + el
    tick = tick + el
    if tick < 1 then return end
    tick = 0
    if calm < 15 then return end
    nS = math.min(nS + 1, 10)
    table.insert(samples, 1, GetFramerate())
    samples[11] = nil
    evalT = evalT + 1
    if evalT < 10 or nS < 10 then return end
    evalT = 0
    if InCombatLockdown() or UnitAffectingCombat("player") then return end
    local fps = AvgFPS()
    if not fps then return end
    if fps < S.target - 5 then
        upStreak = 0
        Step(-1, fps)
    elseif fps > S.target + 20 then
        upStreak = upStreak + 1
        if upStreak >= 3 then upStreak = 0; Step(1, fps) end    -- 30 seconds of room before going up
    else
        upStreak = 0
    end
end)

---------------------------------------------------------------------------
-- Applying
---------------------------------------------------------------------------
local pending = false
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")

local function Sync()
    local S = G()
    if not S or S.applied == S.preset then return end
    if InCombatLockdown() then pending = true return end
    pending = false
    if S.preset == "mine" then
        if Restore() then Say("graphics: your own settings are back.") end
    else
        Snapshot()
        ApplyPreset(S.preset)
        if S.preset == "auto" then samples, nS, upStreak = {}, 0, 0 end
        Say("graphics: " .. ns.GRAPHICS_NAMES[S.preset] .. (S.preset == "auto" and (" (holding " .. S.target .. " fps)") or "") .. ".")
    end
    S.applied = S.preset
end

ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_ENTERING_WORLD" then calm = 0; samples, nS = {}, 0 end
    if e == "PLAYER_REGEN_ENABLED" and not pending then return end
    Sync()
end)

function M.init() db = ns.GetDB() end
function M.apply()
    db = ns.GetDB()
    Sync()
end

function ns.GraphicsSet(p)
    local S = G()
    if not S or not ns.GRAPHICS_NAMES[p] then return end
    S.preset = p
    Sync()
end

-- put Auto back in the middle and re-apply (Config button)
function ns.GraphicsReapply()
    local S = G()
    if not S then return end
    if S.preset == "auto" then S.level = 6 end
    ceiling, ceilingUntil = 10, 0
    S.applied = nil
    Sync()
end

function ns.GraphicsStatus()
    local S = G()
    if not S then return "" end
    local fps = GetFramerate and math.floor(GetFramerate() + 0.5) or 0
    if S.preset == "auto" then
        return ("Now: Auto, level %d/10 - %d fps (target %d)"):format(S.level, fps, S.target)
    end
    return ("Now: %s - %d fps"):format(ns.GRAPHICS_NAMES[S.preset] or S.preset, fps)
end

SLASH_UGLYGFX1 = "/ugfx"
SlashCmdList.UGLYGFX = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "off" or msg == "restore" then msg = "mine" end
    if ns.GRAPHICS_NAMES[msg] then
        ns.GraphicsSet(msg)
        if ns.SafeApply then ns.SafeApply() end
    else
        Say(ns.GraphicsStatus() .. ". Use /ugfx potato, balanced, superb, auto or off.")
    end
end
