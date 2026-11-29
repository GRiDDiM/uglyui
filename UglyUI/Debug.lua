-- UglyUI - Debug log
-- Loads first so it can catch errors from everything after it. While debug mode is on:
--   * Lua errors go into a log instead of popping up on screen (no "your interface is
--     experiencing a lot of errors" nag either)
--   * "blocked" / "only the Blizzard UI can do that" messages are logged instead of shown
--   * the zone, instance and combat state are written next to each entry
-- The log is saved in WTF\Account\<account>\SavedVariables\UglyUI.lua (UglyUIDebugLog) when you
-- log out or /reload, and /ugly log shows it in a box you can copy from.

local ADDON, ns = ...

local MAX_ENTRIES = 250
local STACK_LINES = 10

local store            -- UglyUIDebugLog once saved variables are in
local early = {}       -- anything caught before that
local index = {}       -- key -> entry (dedupe)
local enabled = false
local origHandler = geterrorhandler and geterrorhandler()
local savedScriptErrors

local function Entries() return store and store.entries or early end

local function SafeCall(fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

local function Where()
    local zone = SafeCall(GetRealZoneText) or "?"
    local inInst, kind = false, nil
    local ok, a, b = pcall(IsInInstance)
    if ok then inInst, kind = a, b end
    local combat = SafeCall(InCombatLockdown)
    return ("%s%s%s"):format(tostring(zone), inInst and (" [" .. tostring(kind) .. "]") or "", combat and ", in combat" or "")
end

local function TrimStack(stack)
    if type(stack) ~= "string" then return nil end
    local out, n = {}, 0
    for line in stack:gmatch("[^\n]+") do
        n = n + 1
        if n > STACK_LINES then break end
        out[#out + 1] = line
    end
    return table.concat(out, "\n")
end

local function IsOurs(msg, stack)
    return (msg and msg:find("UglyUI", 1, true)) or (stack and stack:find("UglyUI", 1, true)) and true or false
end

local function Record(kind, msg, stack)
    msg = tostring(msg or "?")
    local key = kind .. "|" .. msg
    local e = index[key]
    if e then
        e.count = e.count + 1
        e.last = date("%H:%M:%S")
        return e
    end
    local list = Entries()
    if #list >= MAX_ENTRIES then
        local old = table.remove(list, 1)
        if old then index[old.key] = nil end
    end
    e = {
        key = key, kind = kind, msg = msg, stack = TrimStack(stack), count = 1,
        first = date("%Y-%m-%d %H:%M:%S"), last = date("%H:%M:%S"), where = Where(),
        ours = IsOurs(msg, stack) and true or false,
    }
    list[#list + 1] = e
    index[key] = e
    return e
end

---------------------------------------------------------------------------
-- Lua error handler
---------------------------------------------------------------------------
local inHandler = false
local function Handler(msg, ...)
    if not inHandler then
        inHandler = true
        local stack = debugstack and SafeCall(debugstack, 3) or nil
        pcall(Record, "error", msg, stack)
        inHandler = false
    end
    if enabled then return end             -- swallowed: logged, nothing on screen
    if origHandler then return origHandler(msg, ...) end
end

local function InstallHandler()
    if not seterrorhandler then return end
    local cur = geterrorhandler()
    if cur ~= Handler then
        origHandler = cur
        seterrorhandler(Handler)
    end
end
InstallHandler()

---------------------------------------------------------------------------
-- On / off
---------------------------------------------------------------------------
local function ApplySuppression()
    if enabled then
        local ok, v = pcall(GetCVar, "scriptErrors")
        if ok and v ~= nil and savedScriptErrors == nil then
            savedScriptErrors = v
            if store then store.savedScriptErrors = v end
        end
        pcall(SetCVar, "scriptErrors", "0")
        -- the "<addon> has been blocked from an action only available to the Blizzard UI" popup
        if UIParent then pcall(UIParent.UnregisterEvent, UIParent, "ADDON_ACTION_FORBIDDEN") end
        InstallHandler()
    else
        local restore = savedScriptErrors or (store and store.savedScriptErrors)
        if restore ~= nil then pcall(SetCVar, "scriptErrors", restore) end
        savedScriptErrors = nil
        if store then store.savedScriptErrors = nil end
        if UIParent then pcall(UIParent.RegisterEvent, UIParent, "ADDON_ACTION_FORBIDDEN") end
    end
end

function ns.DebugEnabled() return enabled end

function ns.SetDebug(on)
    enabled = on and true or false
    if store then store.enabled = enabled end
    ApplySuppression()
    if enabled then
        Record("note", "debug mode on (" .. Where() .. ")")
    end
    if ns.P then
        ns.P(enabled and "debug mode |cff55ff55ON|r - errors are logged quietly. /ugly log shows them."
            or "debug mode |cffff5555OFF|r - errors show normally again. Type |cffffd200/ugly log save|r to write the log to disk now.")
    end
    if ns.RefreshConfig then pcall(ns.RefreshConfig) end
end

function ns.ClearDebugLog()
    wipe(index)
    if store then wipe(store.entries) else wipe(early) end
    if ns.P then ns.P("debug log cleared.") end
    if ns.RefreshConfig then pcall(ns.RefreshConfig) end
end

function ns.DebugCount()
    local errs, ours = 0, 0
    for _, e in ipairs(Entries()) do
        if e.kind ~= "note" then
            errs = errs + 1
            if e.ours then ours = ours + 1 end
        end
    end
    return errs, ours
end

-- something a module caught itself (pcall) - logged, never thrown
function ns.LogError(label, err)
    pcall(Record, "caught", tostring(label) .. ": " .. tostring(err), debugstack and SafeCall(debugstack, 3) or nil)
end

function ns.DebugNote(text) pcall(Record, "note", text) end

-- Run fn safely. Errors go to the log; with debug off you also get one chat line per problem.
local told = {}
function ns.Guard(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local e = Record("caught", tostring(label) .. ": " .. tostring(err), debugstack and SafeCall(debugstack, 2) or nil)
        if not enabled and not told[e.key] and ns.P then
            told[e.key] = true
            ns.P("|cffff5555" .. tostring(label) .. " hit an error.|r Turn on /ugly debug to log the details.")
        end
    end
    return ok, err
end

---------------------------------------------------------------------------
-- Report text
---------------------------------------------------------------------------
local KIND_LABEL = { error = "LUA ERROR", caught = "CAUGHT", blocked = "BLOCKED", forbidden = "BLIZZARD-ONLY",
                     warning = "WARNING", note = "NOTE" }

function ns.DebugLogText()
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ver = SafeCall(getMeta, ADDON, "Version") or "?"
    local build, _, _, iface = "?", nil, nil, "?"
    if GetBuildInfo then
        local ok, a, b, c, d = pcall(GetBuildInfo)
        if ok then build, iface = tostring(a) .. " (" .. tostring(b) .. ")", tostring(d) end
    end
    local _, class = UnitClass("player")
    local lines = {
        ("UglyUI %s debug log  |  client %s  interface %s  |  %s level %s  |  %s"):format(
            ver, build, iface, tostring(class), tostring(UnitLevel("player")), date("%Y-%m-%d %H:%M")),
        "",
    }
    local errs, ours = ns.DebugCount()
    lines[#lines + 1] = ("%d problems logged, %d of them mention UglyUI."):format(errs, ours)
    lines[#lines + 1] = ""
    for i, e in ipairs(Entries()) do
        local head = ("#%d %s%s  x%d  %s - %s  (%s)"):format(i, KIND_LABEL[e.kind] or e.kind, e.ours and " [UglyUI]" or "",
            e.count, e.first, e.last, e.where or "?")
        lines[#lines + 1] = head
        lines[#lines + 1] = "   " .. e.msg
        if e.stack and e.kind ~= "note" then
            for l in e.stack:gmatch("[^\n]+") do lines[#lines + 1] = "      " .. l end
        end
        lines[#lines + 1] = ""
    end
    if errs == 0 then lines[#lines + 1] = "Nothing logged yet." end
    return table.concat(lines, "\n")
end

-- WoW only writes saved variables to disk on /reload or logout, so "save now" = reload.
function ns.SaveDebugLog()
    if InCombatLockdown() then
        if ns.P then ns.P("can't reload in combat - type /ugly log save after the fight.") end
        return
    end
    if store then store.savedAt = date("%Y-%m-%d %H:%M:%S") end
    ReloadUI()
end

function ns.ShowDebugLog()
    local text = ns.DebugLogText()
    if ns.ShowCopyBox then
        ns.ShowCopyBox("UglyUI debug log - Ctrl+A then Ctrl+C to copy, paste it to Claude", text)
    else
        print(text)
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ADDON_ACTION_BLOCKED",
                     "ADDON_ACTION_FORBIDDEN", "LUA_WARNING" }) do
    pcall(ev.RegisterEvent, ev, e)
end

ev:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        UglyUIDebugLog = type(UglyUIDebugLog) == "table" and UglyUIDebugLog or {}
        store = UglyUIDebugLog
        store.entries = type(store.entries) == "table" and store.entries or {}
        wipe(index)
        for _, e in ipairs(store.entries) do if e.key then index[e.key] = e end end
        for _, e in ipairs(early) do
            local have = index[e.key]
            if have then have.count = have.count + e.count
            else
                store.entries[#store.entries + 1] = e
                index[e.key] = e
            end
        end
        wipe(early)
        while #store.entries > MAX_ENTRIES do
            local old = table.remove(store.entries, 1)
            index[old.key] = nil
        end
        savedScriptErrors = store.savedScriptErrors
        enabled = store.enabled and true or false
        ApplySuppression()
    elseif event == "PLAYER_LOGIN" then
        if enabled then ApplySuppression() end   -- another addon may have set its own error handler
    elseif event == "PLAYER_ENTERING_WORLD" then
        if enabled then pcall(Record, "note", "entered " .. Where() .. " at " .. date("%H:%M:%S")) end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local kind = event == "ADDON_ACTION_BLOCKED" and "blocked" or "forbidden"
        local msg = ("%s tried to call %s"):format(tostring(a1), tostring(a2))
        local e = Record(kind, msg, debugstack and SafeCall(debugstack, 2) or nil)
        if e and type(a1) == "string" and a1:find("^UglyUI") then e.ours = true end
    elseif event == "LUA_WARNING" then
        local text = type(a2) == "string" and a2 or a1
        if enabled then pcall(Record, "warning", tostring(text)) end
    end
end)
