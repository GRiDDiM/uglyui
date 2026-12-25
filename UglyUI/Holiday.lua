-- UglyUI - Holidays: decorations that come and go with the calendar, on top of whatever theme you use.
-- Falling snow / confetti / fireworks live here; Uggo, Ugly Pets, the pet battles and the screen edges ask
-- ns.HolidayKey(part) what to wear today.
--   db.holiday.mode: "Auto" (by your computer's date), "Off", or a holiday's name to keep it up all the time
-- The Christmas THEME is switched on once per Christmas (Auto only), and your old look comes back after New Year's
-- unless you picked a theme yourself in between.
--
-- Adding a holiday: give its row in HOLIDAYS a "from/to" date (then Auto uses it) and an "fx" kind. Its key is what
-- the other addons look up: UggoAI (Uggo.lua, HOLIDAY_LOOK), UglyUI_Pets (Pets.lua, HATS), UglyPets_Pack (Battle.lua, HOLIDAY_ARENA).
-- /uholiday [auto|off|christmas|...|undo]

local ADDON, ns = ...

local HOLIDAYS = {   -- from / to = month * 100 + day
    { key = "xmas",      name = "Christmas",      from = 1224, to = 1230, fx = "snow", art = "xmas" },
    { key = "nye",       name = "New Year's Eve", from = 1231, to = 1231, fx = "party", fireworks = true },
    { key = "newyear",   name = "New Year's Day", from = 101,  to = 101,  fx = "party", fireworks = true },
    -- screen edges only for now: these get outfits and effects when their day comes around
    { key = "vday",      name = "Valentine's",    art = "vday" },
    { key = "easter",    name = "Easter",         art = "easter" },
    { key = "july",      name = "4th of July",    art = "july" },
    { key = "halloween", name = "Halloween",      art = "halloween" },
}
ns.HOLIDAY_MODES = { "Auto", "Off" }
for _, h in ipairs(HOLIDAYS) do ns.HOLIDAY_MODES[#ns.HOLIDAY_MODES + 1] = h.name end

local M = {
    key = "holiday",
    defaults = {
        mode     = "Auto",
        theme    = true,     -- Auto: switch to the Christmas theme once each Christmas
        edges    = true,     -- a holiday you picked yourself also decorates the screen edges
        falling  = true,     -- snow, confetti, fireworks
        amount   = 1,
        inCombat = false,    -- keep things falling in combat
        uggo     = true,     -- Uggo dresses up (Ugly Uggo AI)
        pets     = true,     -- pets wear hats, battles get the holiday arena
    },
}

local function H()
    local db = ns.GetDB()
    return db and type(db.holiday) == "table" and db.holiday or M.defaults
end
local function Today()
    local t = date("*t")
    return t.month * 100 + t.day, t.year
end

local cur            -- today's row in HOLIDAYS, or nil
local function Work()
    local mode = H().mode
    if mode == "Off" then return nil end
    local d = Today()
    for _, h in ipairs(HOLIDAYS) do
        if mode == h.name or (mode == "Auto" and h.from and d >= h.from and d <= h.to) then return h end
    end
end

-- the holiday right now ("xmas", "nye", ...) or nil. part = "uggo" / "pets": nil too when that one is switched off
function ns.HolidayKey(part)
    if not cur or (part and H()[part] == false) then return nil end
    return cur.key
end
-- screen-edge art: a holiday you picked yourself goes over any theme. On Auto your theme keeps its own edges.
function ns.HolidayArt()
    local o = H()
    if cur and cur.art and o.edges and o.mode ~= "Auto" then return cur.art end
end
local watchers = {}
function ns.HolidayWatch(fn) watchers[#watchers + 1] = fn end   -- fn(newKey, oldKey) when the holiday changes

---------------------------------------------------------------------------
-- Falling things: snow, or confetti with fireworks. Behind every window, never clickable.
---------------------------------------------------------------------------
local BITS, WHITE = ns.MEDIA .. "HolidayBits.tga", "Interface\\Buttons\\WHITE8X8"
local PARTY = { { 1, 0.35, 0.6 }, { 0.35, 0.8, 1 }, { 1, 0.85, 0.3 }, { 0.55, 0.92, 0.45 }, { 0.75, 0.5, 1 }, { 1, 0.6, 0.2 } }
local f = CreateFrame("Frame", "UglyUIHoliday", UIParent)
f:SetAllPoints(UIParent)
f:SetFrameStrata("BACKGROUND")
f:SetFrameLevel(1)
f:EnableMouse(false)
f:Hide()
local bits, sparks = {}, {}
local kind, W, HT, alpha, wantA, nextBoom = nil, 1, 1, 0, 1, 2

local function Rnd(a, b) return a + math.random() * (b - a) end
local function Bit(t, k) t:SetTexture(BITS) t:SetTexCoord((k - 1) / 4 + 0.004, k / 4 - 0.004, 0.01, 0.99) end

local function Drop(b, fresh)
    b.x, b.y = Rnd(0, W), fresh and Rnd(0, HT) or HT + Rnd(5, 60)
    b.sway, b.rate, b.t = Rnd(8, 26), Rnd(0.5, 1.3), Rnd(0, 6)
    if kind == "snow" then
        local near = math.random()                       -- 0 = far away: small, slow and faint
        b.size, b.v, b.a = 5 + near * 13, 22 + near * 42, 0.3 + near * 0.5
        if b.tex.SetRotation then b.tex:SetRotation(0) end
        Bit(b.tex, near < 0.55 and 1 or math.random(2, 3))
        b.tex:SetVertexColor(1, 1, 1)
        b.tex:SetSize(b.size, b.size)
    else
        local c = PARTY[math.random(#PARTY)]
        b.size, b.v, b.a, b.spin = Rnd(5, 9), Rnd(45, 95), 0.85, Rnd(-3, 3)
        b.tex:SetTexture(WHITE)
        b.tex:SetTexCoord(0, 1, 0, 1)
        b.tex:SetVertexColor(c[1], c[2], c[3])
    end
end

local function Boom()
    local x, y, n = Rnd(0.12, 0.88) * W, Rnd(0.62, 0.9) * HT, 0
    local c, big = PARTY[math.random(#PARTY)], Rnd(110, 210)
    for i = 1, 80 do
        local s = sparks[i]
        if not s then
            s = { tex = f:CreateTexture(nil, "ARTWORK", nil, 1) }
            s.tex:SetBlendMode("ADD")
            Bit(s.tex, 4)
            sparks[i] = s
        end
        if not s.life then
            n = n + 1
            local a, v = n / 26 * math.pi * 2, big * (n % 2 == 0 and 1 or 0.6)
            s.x, s.y, s.vx, s.vy, s.life, s.t = x, y, math.cos(a) * v, math.sin(a) * v, Rnd(1.1, 1.6), 0
            s.tex:SetVertexColor(c[1], c[2], c[3])
            s.tex:Show()
            if n >= 26 then break end
        end
    end
end

f:SetScript("OnUpdate", function(self, dt)
    dt = math.min(dt, 0.1)
    if alpha ~= wantA then
        alpha = wantA > alpha and math.min(wantA, alpha + dt) or math.max(wantA, alpha - dt * 2)
        self:SetAlpha(alpha)
        if alpha <= 0 and wantA == 0 then self:Hide() return end
    end
    for _, b in ipairs(bits) do
        if b.on then
            b.t, b.y = b.t + dt, b.y - b.v * dt
            if b.y < -20 then Drop(b) end
            if kind ~= "snow" then   -- confetti tumbles
                b.tex:SetSize(b.size, b.size * (0.25 + 0.75 * math.abs(math.cos(b.t * 3))))
                if b.tex.SetRotation then b.tex:SetRotation(b.t * b.spin) end
            end
            b.tex:SetPoint("CENTER", self, "BOTTOMLEFT", b.x + math.sin(b.t * b.rate) * b.sway, b.y)
            b.tex:SetAlpha(b.a)
        end
    end
    if cur and cur.fireworks then
        nextBoom = nextBoom - dt
        if nextBoom <= 0 then nextBoom = Rnd(2.5, 7) Boom() end
    end
    for _, s in ipairs(sparks) do
        if s.life then
            s.t = s.t + dt
            local left = 1 - s.t / s.life
            if left <= 0 then s.life = nil s.tex:Hide()
            else
                local drag = 1 - dt * 1.6
                s.vx, s.vy = s.vx * drag, s.vy * drag - 45 * dt
                s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
                s.tex:SetSize(6 + 12 * left, 6 + 12 * left)
                s.tex:SetPoint("CENTER", self, "BOTTOMLEFT", s.x, s.y)
                s.tex:SetAlpha(left)
            end
        end
    end
end)

local function Falling()
    local db, o = ns.GetDB(), H()
    -- Minimal flair means no screen effects, so there nothing falls unless you picked the holiday yourself
    local on = cur and cur.fx and o.falling and not (o.mode == "Auto" and db and db.styleLevel == "minimal")
    if not on then f:Hide() kind = nil return end
    W, HT = UIParent:GetWidth(), UIParent:GetHeight()
    local changed = kind ~= cur.fx
    kind = cur.fx
    local n = math.floor((kind == "snow" and 55 or 34) * (tonumber(o.amount) or 1) + 0.5)
    for i = 1, math.max(n, #bits) do
        local b = bits[i]
        if not b then b = { tex = f:CreateTexture(nil, "ARTWORK") } bits[i] = b end
        local want = i <= n
        if want and (changed or not b.on) then Drop(b, true) end
        b.on = want
        b.tex:SetShown(want)
    end
    local fight = not o.inCombat and UnitAffectingCombat and UnitAffectingCombat("player")
    wantA = (fight and not ns.IsSecret(fight)) and 0 or 1
    if wantA == 1 then f:Show() end
end

---------------------------------------------------------------------------
-- The Christmas theme, once per Christmas
---------------------------------------------------------------------------
local LOOK = { "theme", "borderColor", "borderSize", "underlay", "padShape", "mouseStyle", "midShape", "touch.arcShape",
    "frames.portraitShape", "mmap.shape", "std.shape", "viewport.color", "viewport.art", "viewport.bolts", "viewport.corners",
    "viewport.style", "viewport.pulse", "viewport.crackle", "viewport.alpha", "viewport.lineSize",
    "xp.color", "xp.restedColor", "xp.art", "xp.lightning", "ticker.lineColor" }
local function Peek(path)
    local t = ns.GetDB()
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end

local ours = false
local baseApply = ns.ApplyTheme
function ns.ApplyTheme(key, ...)
    if not ours then H().before = nil end   -- you picked a theme yourself: nothing to put back later
    return baseApply(key, ...)
end

function ns.HolidayHasOldLook() return type(H().before) == "table" end
function ns.HolidayRestore()
    local o = H()
    local before = o.before
    o.before = nil
    if type(before) ~= "table" then return false end
    for _, path in ipairs(LOOK) do ns.SetPath(path, before[path]) end
    ns.SafeApply()
    if ns.RefreshConfig then ns.RefreshConfig() end
    return true
end

local freshInstall = false
local function ThemeOnce()
    local db, o = ns.GetDB(), H()
    if not db then return end
    local d, year = Today()
    -- after New Year's Day: your old look comes back, if you're still on the Christmas one we put up
    if o.before and not (d >= 1224 or d <= 101) then
        if db.theme == "xmas" then
            if ns.HolidayRestore() then ns.P("the holidays are over, so your old look is back.") end
        else o.before = nil end
        return
    end
    if o.mode ~= "Auto" or not o.theme or not cur or cur.key ~= "xmas" or o.themeYear == year then return end
    if freshInstall or db.theme == "xmas" then o.themeYear = year return end   -- just picking a theme in the setup, or already there
    if not db.setupDone or db.styleLevel == "minimal" or InCombatLockdown() then return end
    o.themeYear = year
    local before = {}
    for _, path in ipairs(LOOK) do before[path] = Peek(path) end
    ours = true
    ns.Try("holiday theme", ns.ApplyTheme, "xmas")
    ours = false
    o.before = before
    ns.P("Merry Christmas! You're on the Christmas theme until New Year's. Want your old look back now? |cffffd200/uholiday undo|r, "
        .. "or pick any theme. More in |cffffd200/ugly|r > Themes > Holidays.")
    if ns.RefreshConfig then ns.RefreshConfig() end
end

---------------------------------------------------------------------------
-- Keeping up with the date
---------------------------------------------------------------------------
local function Update()
    local old = cur
    cur = Work()
    if old ~= cur then
        for _, fn in ipairs(watchers) do ns.Try("holiday", fn, cur and cur.key, old and old.key) end
        return true
    end
end

function M.init()
    local db = ns.GetDB()
    freshInstall = not (db and db.setupDone)
    Update()
    C_Timer.After(5, ThemeOnce)
    -- also catches midnight, so New Year's starts on the dot (give or take 10 seconds)
    C_Timer.NewTicker(10, function()
        if Update() then ns.SafeApply() end
        ThemeOnce()
    end)
end
function M.apply()
    Update()
    Falling()
end
ns.RegisterModule(M)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
    if not (cur and cur.fx) then return end
    if e == "PLAYER_REGEN_DISABLED" then if not H().inCombat then wantA = 0 end
    else Falling() end
end)

SLASH_UGLYUIHOLIDAY1 = "/uholiday"
SlashCmdList.UGLYUIHOLIDAY = function(msg)
    local q = (msg or ""):lower():gsub("[^%w]", "")
    if q == "undo" then
        ns.P(ns.HolidayRestore() and "your old look is back." or "nothing to undo: you're on a look you picked yourself.")
        return
    end
    local hit
    if q ~= "" then
        local also = { xmas = "Christmas", nye = "New Year's Eve", newyear = "New Year's Day", july4 = "4th of July", july = "4th of July" }
        hit = also[q]
        for _, name in ipairs(ns.HOLIDAY_MODES) do
            if not hit and name:lower():gsub("[^%w]", ""):sub(1, #q) == q then hit = name end
        end
    end
    if hit then
        H().mode = hit
        ns.SafeApply()
        if ns.RefreshConfig then ns.RefreshConfig() end
        ns.P("holidays: " .. hit .. ".")
    else
        ns.P(("holidays: %s%s. |cffffd200/uholiday|r auto, off, undo, or one to keep up: %s"):format(H().mode,
            H().mode == "Auto" and (cur and (" (now: " .. cur.name .. ")") or " (nothing today)") or "",
            table.concat(ns.HOLIDAY_MODES, ", ", 3)))
    end
end
