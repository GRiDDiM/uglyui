-- UglyUI - Hazard alarms
-- WoW Forever doesn't let addons read the combat log, so hazards are recognised from the damage
-- you take: repeated magic/elemental ticks (standing in fire, poison, void zones) -> GET OUT!,
-- big damage spikes -> HEAVY DAMAGE!, plus breath/fatigue timers and a custom debuff list.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "hazard",
    defaults = {
        enabled   = true,
        sound     = true,
        flash     = true,
        ticks     = 3,        -- magic/elemental hits within 3 seconds
        spikePct  = 20,       -- percent of max health lost within 1.5 seconds
        breath    = true,
        ignoreDots = true,    -- damage-over-time debuffs on you (poison, burning...) don't count as standing in something
        debuffs   = "",       -- extra dangerous debuffs, comma separated
    },
}
ns.RegisterModule(M)

local hits = {}
local lastAlarm = {}
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- red edge flash
local flash = CreateFrame("Frame", "UglyUIHazardFlash", UIParent)
flash:SetAllPoints()
flash:SetFrameStrata("HIGH")
flash:EnableMouse(false)
flash:Hide()
local edges = {}
for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", "EdgeH.tga", { 0, 1, 0, 1 }, true },
                        { "BOTTOMLEFT", "BOTTOMRIGHT", "EdgeH.tga", { 0, 1, 1, 0 }, true },
                        { "TOPLEFT", "BOTTOMLEFT", "EdgeV.tga", { 0, 1, 0, 1 }, false },
                        { "TOPRIGHT", "BOTTOMRIGHT", "EdgeV.tga", { 1, 0, 0, 1 }, false } }) do
    local t = flash:CreateTexture(nil, "OVERLAY")
    t:SetTexture(ns.MEDIA .. spec[3])
    t:SetTexCoord(unpack(spec[4]))
    t:SetBlendMode("ADD")
    t:SetPoint(spec[1])
    t:SetPoint(spec[2])
    if spec[5] then t:SetHeight(140) else t:SetWidth(140) end
    edges[i] = t
end
local warnText = flash:CreateFontString(nil, "OVERLAY")
warnText:SetFont(font, 46, "THICKOUTLINE")
warnText:SetPoint("CENTER", 0, 140)
flash:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local a = math.max(0, 1 - self.t / 1.4) * (0.6 + 0.4 * math.abs(math.sin(self.t * 12)))
    for _, e in ipairs(edges) do e:SetVertexColor(self.r, self.g, self.b, a) end
    warnText:SetAlpha(math.min(1, a * 1.6))
    if self.t > 1.4 then self:Hide() end
end)

local function Alarm(kind, text, r, g, b, sound)
    local now = GetTime()
    if lastAlarm[kind] and now - lastAlarm[kind] < 2.5 then return end
    lastAlarm[kind] = now
    local H = db.hazard
    if H.flash then
        flash.r, flash.g, flash.b, flash.t = r, g, b, 0
        warnText:SetText(text)
        warnText:SetTextColor(r, g, b)
        flash:Show()
    end
    if H.sound then pcall(PlaySoundFile, ns.MEDIA .. "sounds\\" .. sound .. ".ogg", "Master") end
    if ns.Say then ns.Say(text:lower():gsub("^%l", string.upper), nil) end
end

-- a plain number, or 0. Hit amounts can be "secret" (tonumber hands the secret straight back,
-- and adding it up is what errors), so those count as 0.
local function Num(v)
    if ns.IsSecret(v) then return 0 end
    local ok, n = pcall(function() return tonumber(v) or 0 end)
    if not ok or ns.IsSecret(n) then return 0 end
    return n
end

-- Debuffs on you that tick damage by themselves (poison, burning, curses). Their ticks look exactly like
-- standing in fire, so they're told apart by their timer: a damage-over-time debuff counts down from when
-- it landed, while fire on the ground gives no debuff or one that keeps getting refreshed while you stand in it.
local dots = {}   -- [aura] = { exp, dur, moved, secret }
local function ScanDots()
    local seen = {}
    pcall(function()
        for i = 1, 40 do
            local name, dur, exp, id
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local d = C_UnitAuras.GetAuraDataByIndex("player", i, "HARMFUL")
                if not d then break end
                name, dur, exp, id = d.name, d.duration, d.expirationTime, d.auraInstanceID
            else
                local _
                name, _, _, _, dur, exp = UnitAura("player", i, "HARMFUL")
                if not name then break end
            end
            local key = (id and not ns.IsSecret(id) and id) or (name and not ns.IsSecret(name) and name) or i
            seen[key] = true
            local secret = ns.IsSecret(dur) or ns.IsSecret(exp)
            local e = dots[key]
            if not e then
                dots[key] = { exp = Num(exp), dur = Num(dur), moved = false, secret = secret }
            elseif not secret then
                local x = Num(exp)
                if x > e.exp + 0.3 then e.moved = true end   -- timer pushed back = being refreshed
                e.exp = x
            end
        end
    end)
    for k in pairs(dots) do if not seen[k] then dots[k] = nil end end
end

local function ActiveDots()
    local n, now = 0, GetTime()
    for _, e in pairs(dots) do
        -- a timer we can't read could be either, so it counts; short or refreshed ones look like ground effects
        if e.secret or (e.dur >= 4 and not e.moved and e.exp > now) then n = n + 1 end
    end
    return n
end

local function OnDamage(amount, school)
    local now = GetTime()
    -- your own health as a backup for when the hit amounts are hidden
    local hp = ns.Known(UnitHealth("player"))
    hits[#hits + 1] = { t = now, amt = Num(amount), magic = (Num(school) ~= 1 and Num(school) ~= 0),
                        hp = type(hp) == "number" and hp or nil }
    while hits[1] and now - hits[1].t > 3 do table.remove(hits, 1) end
    local H = db.hazard
    local magic, burst, topHP = 0, 0, nil
    for _, h in ipairs(hits) do
        if h.magic then magic = magic + 1 end
        if now - h.t <= 1.5 then
            burst = burst + h.amt
            if h.hp and (not topHP or h.hp > topHP) then topHP = h.hp end
        end
    end
    if topHP and hp then burst = math.max(burst, topHP - hp) end
    -- each damage-over-time debuff can tick up to ~3 times in the 3 second window: those ticks don't count,
    -- so poison alone stays quiet but poison plus fire on the ground still sets it off
    local need = H.ticks
    if H.ignoreDots ~= false then ScanDots() need = need + 3 * ActiveDots() end
    if magic >= need then Alarm("ticks", "GET OUT!", 1, 0.2, 0.1, "alarm_high") end
    local max = ns.Known(UnitHealthMax("player")) or 0
    local ok, spike = pcall(function() return max > 0 and burst / max * 100 >= H.spikePct end)
    if ok and spike then Alarm("spike", "HEAVY DAMAGE!", 1, 0.55, 0.1, "alarm_low") end
end

local function CheckDebuffs()
    local list = {}
    for n in (db.hazard.debuffs or ""):gmatch("[^,]+") do
        n = n:match("^%s*(.-)%s*$")
        if n ~= "" then list[n] = true end
    end
    if not next(list) then return end
    pcall(function()
        for i = 1, 40 do
            local name
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local d = C_UnitAuras.GetAuraDataByIndex("player", i, "HARMFUL")
                if not d then break end
                name = d.name
            else
                name = UnitAura("player", i, "HARMFUL")
                if not name then break end
            end
            if list[name] then Alarm("debuff:" .. name, name:upper() .. "!", 0.7, 0.3, 1, "alarm_high") end
        end
    end)
end

-- breath / fatigue
local mirror = {}
local mirrorWatch = CreateFrame("Frame")
mirrorWatch:Hide()
mirrorWatch:SetScript("OnUpdate", function(self)
    if not db.hazard.breath then return end
    for timer in pairs(mirror) do
        local ok, value = pcall(GetMirrorTimerProgress, timer)
        local max = mirror[timer]
        if ok and value and max and max > 0 then
            local frac = value / max
            if timer == "BREATH" and frac < 0.3 then Alarm("breath", "AIR!", 0.3, 0.7, 1, "alarm_high")
            elseif timer == "EXHAUSTION" and frac < 0.5 then Alarm("fatigue", "TURN BACK!", 1, 0.85, 0.2, "alarm_low") end
        end
    end
end)

local ev = CreateFrame("Frame")
local registered = false
ev:SetScript("OnEvent", function(_, event, ...)
    if not db or not db.hazard.enabled then return end
    if event == "UNIT_COMBAT" then
        local unit, action, _, amount, school = ...
        if ns.IsSecret(action) then return end
        if unit == "player" and action == "WOUND" then ns.Guard("Hazard alarms", OnDamage, amount, school) end
    elseif event == "UNIT_AURA" then
        if ... == "player" then ScanDots() CheckDebuffs() end
    elseif event == "MIRROR_TIMER_START" then
        local timer, value, max = ...
        mirror[timer] = max
        mirrorWatch:Show()
    elseif event == "MIRROR_TIMER_STOP" then
        mirror[...] = nil
        if not next(mirror) then mirrorWatch:Hide() end
    end
end)

function ns.HazardTest()
    db = ns.GetDB()
    lastAlarm = {}
    Alarm("test", "GET OUT!", 1, 0.2, 0.1, "alarm_high")
end

function M.apply()
    db = ns.GetDB()
    if not registered then
        for _, e in ipairs({ "MIRROR_TIMER_START", "MIRROR_TIMER_STOP" }) do pcall(ev.RegisterEvent, ev, e) end
        ns.RegUnit(ev, "UNIT_COMBAT", "player")
        ns.RegUnit(ev, "UNIT_AURA", "player")
        registered = true
    end
end
