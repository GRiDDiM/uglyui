-- UglyUI - Holidays: decorations that come and go with the calendar, on top of whatever theme you use.
-- Falling snow / confetti / fireworks live here; Uggo, Ugly Pets, the pet battles and the screen edges ask
-- ns.HolidayKey(part) what to wear today.
--   db.holiday.mode: "Auto" (by your computer's date), "Off", or a holiday's name to keep it up all the time
-- A holiday's THEME (Christmas, Valentine's, St. Patrick's, Easter, 4th of July, Halloween, Thanksgiving) is switched on once per holiday (Auto only), and your old look comes
-- back when it's over, unless you picked a theme yourself in between.
--
-- Adding a holiday: give its row in HOLIDAYS a "from/to" date (then Auto uses it) and an "fx" kind. Its key is what
-- the other addons look up: UggoAI (Uggo.lua, HOLIDAY_LOOK), UglyUI_Pets (Pets.lua, HATS), UglyPets_Pack (Battle.lua, HOLIDAY_ARENA).
-- /uholiday [auto|off|christmas|halloween|pirate|...|undo]

local ADDON, ns = ...

-- Easter moves: Good Friday to Easter Monday, worked out for the year (the usual Gregorian sum)
local easter = {}
local function EasterDays(y)
    if not easter[y] then
        local a, b, c = y % 19, math.floor(y / 100), y % 100
        local h = (19 * a + b - math.floor(b / 4) - math.floor((b - math.floor((b + 8) / 25) + 1) / 3) + 15) % 30
        local l = (32 + 2 * (b % 4) + 2 * math.floor(c / 4) - h - c % 4) % 7
        local n = h + l - 7 * math.floor((a + 11 * h + 22 * l) / 451) + 114
        local noon = time({ year = y, month = math.floor(n / 31), day = n % 31 + 1, hour = 12 })
        local f, m = date("*t", noon - 2 * 86400), date("*t", noon + 86400)
        easter[y] = { f.month * 100 + f.day, m.month * 100 + m.day }
    end
    return easter[y][1], easter[y][2]
end

-- Thanksgiving is the fourth Thursday of November: from that Monday to the day after
local function TurkeyDays(y)
    local first = date("*t", time({ year = y, month = 11, day = 1, hour = 12 })).wday   -- 1 = Sunday
    local thu = 22 + (5 - first) % 7
    return 1100 + thu - 3, 1100 + thu + 1
end

local HOLIDAYS = {   -- from / to = month * 100 + day, or days = function(year) for one that moves. theme = switched on once
    { key = "xmas",      name = "Christmas",      from = 1224, to = 1230, fx = "snow", art = "xmas", theme = "xmas" },
    { key = "nye",       name = "New Year's Eve", from = 1231, to = 1231, fx = "party", fireworks = true },
    { key = "newyear",   name = "New Year's Day", from = 101,  to = 101,  fx = "party", fireworks = true },
    { key = "vday",      name = "Valentine's",    from = 212,  to = 214,  fx = "hearts", art = "vday", theme = "vday" },
    { key = "patrick",   name = "St. Patrick's Day", from = 315, to = 317, fx = "clovers", art = "patrick", theme = "patrick" },
    { key = "easter",    name = "Easter",         days = EasterDays,      fx = "petals", art = "easter", theme = "easter" },   -- (before April Fools: they can meet)
    { key = "fools",     name = "April Fools",    from = 401,  to = 401,  fx = "fools" },
    { key = "may",       name = "May Day",        from = 501,  to = 501,  fx = "may" },
    { key = "july",      name = "4th of July",    from = 702,  to = 704,  fx = "july", fireworks = true, art = "july", theme = "july" },
    { key = "pirate",    name = "Talk Like a Pirate Day", from = 919, to = 919, fx = "pirate" },
    { key = "halloween", name = "Halloween",      from = 1025, to = 1031, fx = "spooky", art = "halloween", theme = "halloween" },
    { key = "turkey",    name = "Thanksgiving",   days = TurkeyDays,      fx = "leaves", art = "harvest", theme = "harvest" },
}
ns.HOLIDAY_MODES = { "Auto", "Off" }
for _, h in ipairs(HOLIDAYS) do ns.HOLIDAY_MODES[#ns.HOLIDAY_MODES + 1] = h.name end

local M = {
    key = "holiday",
    defaults = {
        mode     = "Auto",
        theme    = true,     -- Auto: switch to a holiday's theme once, when it starts
        edges    = true,     -- a holiday you picked yourself also decorates the screen edges
        falling  = true,     -- snow, confetti, fireworks, hearts, petals
        amount   = 1,
        inCombat = false,    -- keep things falling in combat
        uggo     = true,     -- Uggo dresses up (Ugly Uggo AI)
        jokes    = true,     -- April Fools: Uggo hangs upside down, pets moonwalk (looks only, nothing that matters in a fight)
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

local function IsOn(h, d, year)
    local from, to = h.from, h.to
    if h.days then from, to = h.days(year) end
    return from and d >= from and d <= to
end

local cur            -- today's row in HOLIDAYS, or nil
local function Work()
    local mode = H().mode
    if mode == "Off" then return nil end
    local d, year = Today()
    for _, h in ipairs(HOLIDAYS) do
        if mode == h.name or (mode == "Auto" and IsOn(h, d, year)) then return h end
    end
end

-- the holiday right now ("xmas", "nye", ...) or nil. part = "uggo" / "pets": nil too when that one is switched off
function ns.HolidayKey(part)
    if not cur or (part and H()[part] == false) then return nil end
    return cur.key
end
-- April Fools jokes: on that day (or while you keep it up), unless switched off
function ns.HolidayJokes(part)
    return ns.HolidayKey(part) == "fools" and H().jokes ~= false
end
-- which day of the holiday it is (1, 2, 3...), or nil when it's only up because you picked it
function ns.HolidayDay()
    local d, year = Today()
    if not cur or not IsOn(cur, d, year) then return nil end
    local from = cur.from
    if cur.days then from = cur.days(year) end
    local a = time({ year = year, month = math.floor(from / 100), day = from % 100, hour = 12 })
    local b = time({ year = year, month = math.floor(d / 100), day = d % 100, hour = 12 })
    return math.floor((b - a) / 86400 + 0.5) + 1
end
-- screen-edge art: a holiday you picked yourself goes over any theme. On Auto your theme keeps its own edges.
function ns.HolidayArt()
    local o = H()
    if cur and cur.art and o.edges and o.mode ~= "Auto" then return cur.art end
end
local watchers = {}
function ns.HolidayWatch(fn) watchers[#watchers + 1] = fn end   -- fn(newKey, oldKey) when the holiday changes

---------------------------------------------------------------------------
-- Falling things: snow, confetti with fireworks, hearts, blossoms, clovers, bats, leaves... Behind every window, never clickable.
---------------------------------------------------------------------------
local BITS, BITS2, WHITE = ns.MEDIA .. "HolidayBits.tga", ns.MEDIA .. "HolidayBits2.tga", "Interface\\Buttons\\WHITE8X8"
local BITS3, BITS4 = ns.MEDIA .. "HolidayBits3.tga", ns.MEDIA .. "HolidayBits4.tga"
local HOW_MANY = { snow = 55, party = 34, hearts = 30, petals = 36, clovers = 32, fools = 34, may = 36, july = 36, pirate = 26, spooky = 30, leaves = 32 }
local LOVE = { { 1, 0.25, 0.35 }, { 1, 0.5, 0.65 }, { 0.9, 0.12, 0.25 }, { 1, 0.72, 0.8 } }
local SPRING = { { 1, 0.75, 0.85 }, { 1, 0.95, 0.65 }, { 0.75, 0.9, 1 }, { 0.8, 1, 0.75 }, { 0.87, 0.77, 1 } }
local PARTY = { { 1, 0.35, 0.6 }, { 0.35, 0.8, 1 }, { 1, 0.85, 0.3 }, { 0.55, 0.92, 0.45 }, { 0.75, 0.5, 1 }, { 1, 0.6, 0.2 } }
local USA = { { 1, 0.25, 0.3 }, { 1, 1, 1 }, { 0.35, 0.55, 1 } }
local GREENS = { { 0.35, 0.85, 0.4 }, { 0.2, 0.7, 0.3 }, { 0.55, 0.95, 0.5 } }
local FALL = { { 0.9, 0.35, 0.12 }, { 0.97, 0.62, 0.15 }, { 0.78, 0.2, 0.14 }, { 1, 0.8, 0.25 }, { 0.65, 0.38, 0.18 } }
local NIGHT = { { 1, 0.5, 0.1 }, { 0.6, 0.3, 0.85 }, { 0.85, 0.4, 0.1 } }
local GOLD, BATS, PLAIN = { { 1, 0.8, 0.25 } }, { { 0.32, 0.22, 0.42 }, { 0.22, 0.16, 0.3 } }, { { 1, 1, 1 } }
-- what's in the air: chance, sheet, picture on it (nil = confetti), colors, size from / to, speed from / to, and how it moves:
-- flip = flutters or spins like a coin, up = rises, flap = a bat, crossing the screen
local AIR = {
    clovers = { { 0.72, BITS3, 1, GREENS, 12, 22, 24, 48, flip = true }, { 1, BITS3, 2, GOLD, 9, 14, 55, 85, flip = true } },
    fools   = { { 0.85, nil, nil, PARTY, 5, 9, 45, 95, up = true }, { 1, BITS4, 4, PLAIN, 18, 26, 30, 55, up = true } },   -- it all falls the wrong way
    may     = { { 0.6, BITS2, 3, SPRING, 11, 20, 22, 46, flip = true }, { 1, BITS2, 2, SPRING, 9, 16, 24, 50, flip = true } },
    july    = { { 0.6, nil, nil, USA, 5, 9, 45, 95 }, { 1, BITS4, 1, USA, 9, 16, 30, 60, flip = true } },
    pirate  = { { 0.78, BITS3, 2, GOLD, 10, 17, 45, 85, flip = true }, { 1, BITS4, 3, PLAIN, 13, 19, 30, 50 } },
    spooky  = { { 0.2, BITS3, 4, BATS, 20, 40, 30, 80, flap = true }, { 0.52, BITS4, 2, PLAIN, 11, 17, 40, 70 }, { 1, BITS3, 3, NIGHT, 12, 20, 22, 46, flip = true } },
    leaves  = { { 1, BITS3, 3, FALL, 12, 25, 22, 52, flip = true } },
}
local f = CreateFrame("Frame", "UglyUIHoliday", UIParent)
f:SetAllPoints(UIParent)
f:SetFrameStrata("BACKGROUND")
f:SetFrameLevel(1)
f:EnableMouse(false)
f:Hide()
local bits, sparks = {}, {}
local kind, W, HT, alpha, wantA, nextBoom = nil, 1, 1, 0, 1, 2

local function Rnd(a, b) return a + math.random() * (b - a) end
local function Bit(t, k, file) t:SetTexture(file or BITS) t:SetTexCoord((k - 1) / 4 + 0.004, k / 4 - 0.004, 0.01, 0.99) end

local function Drop(b, fresh)
    b.x, b.y = Rnd(0, W), fresh and Rnd(0, HT) or HT + Rnd(5, 60)
    b.up, b.flip, b.flap = false, false, nil
    b.sway, b.rate, b.t = Rnd(8, 26), Rnd(0.5, 1.3), Rnd(0, 6)
    if b.spin and b.tex.SetRotation then b.tex:SetRotation(0) end   -- (only confetti turns)
    b.spin = nil
    if AIR[kind] then
        local roll, a = math.random(), nil
        for _, row in ipairs(AIR[kind]) do if not a and roll <= row[1] then a = row end end
        local c = a[4][math.random(#a[4])]
        b.size, b.v, b.a = Rnd(a[5], a[6]), Rnd(a[7], a[8]), Rnd(0.6, 0.9)
        b.up, b.flip = a.up or false, a.flip or false
        if a[2] then Bit(b.tex, a[3], a[2])
        else
            b.spin = Rnd(-3, 3)
            b.tex:SetTexture(WHITE)
            b.tex:SetTexCoord(0, 1, 0, 1)
        end
        if a.flap then               -- bats cross the screen instead of falling
            b.flap = math.random(2) == 1 and 1 or -1
            b.y = Rnd(0.45, 0.95) * HT
            if not fresh then b.x = b.flap > 0 and -Rnd(20, 200) or W + Rnd(20, 200) end
        elseif b.up and not fresh then b.y = -Rnd(5, 60) end
        b.tex:SetVertexColor(c[1], c[2], c[3])
        b.tex:SetSize(b.size, b.size)
        return
    end
    if kind == "snow" then
        local near = math.random()                       -- 0 = far away: small, slow and faint
        b.size, b.v, b.a = 5 + near * 13, 22 + near * 42, 0.3 + near * 0.5
        Bit(b.tex, near < 0.55 and 1 or math.random(2, 3))
        b.tex:SetVertexColor(1, 1, 1)
        b.tex:SetSize(b.size, b.size)
    elseif kind == "hearts" or kind == "petals" then
        local love, roll = kind == "hearts", math.random()
        local c = love and LOVE[math.random(#LOVE)] or SPRING[math.random(#SPRING)]
        local cell = love and (roll < 0.55 and 1 or 2) or (roll < 0.5 and 3 or roll < 0.85 and 2 or 4)
        b.size, b.v, b.a = Rnd(10, 20), Rnd(22, 48), Rnd(0.5, 0.85)
        b.up = cell == 1             -- hearts float up, petals and blossoms drift down, eggs drop a bit quicker
        b.flip = cell == 2 or cell == 3
        if cell == 4 then b.size, b.v, b.sway = Rnd(14, 20), Rnd(50, 75), Rnd(2, 6) end
        if b.up and not fresh then b.y = -Rnd(5, 60) end
        Bit(b.tex, cell, BITS2)
        b.tex:SetVertexColor(c[1], c[2], c[3])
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
    local set = kind == "july" and USA or PARTY
    local c, big = set[math.random(#set)], Rnd(110, 210)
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
            b.t = b.t + dt
            if b.flap then
                b.x = b.x + b.flap * b.v * dt
                if b.x < -210 or b.x > W + 210 then Drop(b) end
            else b.y = b.y + (b.up and b.v or -b.v) * dt end
            if (b.up and b.y > HT + 20) or (not b.up and b.y < -20) then Drop(b) end
            if b.flap then           -- wings
                b.tex:SetSize(b.size, b.size * (0.55 + 0.45 * math.sin(b.t * 11)))
            elseif b.flip then           -- petals flutter
                b.tex:SetSize(b.size * (0.45 + 0.55 * math.abs(math.cos(b.t * 1.6))), b.size)
            elseif b.spin then       -- confetti tumbles
                b.tex:SetSize(b.size, b.size * (0.25 + 0.75 * math.abs(math.cos(b.t * 3))))
                if b.tex.SetRotation then b.tex:SetRotation(b.t * b.spin) end
            end
            local wave = math.sin(b.t * b.rate) * b.sway
            b.tex:SetPoint("CENTER", self, "BOTTOMLEFT", b.flap and b.x or b.x + wave, b.flap and b.y + wave or b.y)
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
    local n = math.floor((HOW_MANY[kind] or 34) * (tonumber(o.amount) or 1) + 0.5)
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
-- A holiday's theme, once per holiday (o.themed[key] = the year it was done)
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
    o.themed = type(o.themed) == "table" and o.themed or {}
    if o.themeYear then o.themed.xmas = o.themeYear o.themeYear = nil end   -- how 1.5.20 kept it
    -- when it's over your old look comes back, if you're still on the theme we put up (Christmas stays until New Year's Day is over)
    if o.before then
        local was = o.before.holiday or "xmas"
        local row
        for _, h in ipairs(HOLIDAYS) do if h.key == was then row = h end end
        if was == "xmas" and (d >= 1224 or d <= 101) or (was ~= "xmas" and row and IsOn(row, d, year)) then return end
        if db.theme == (row and row.theme) then
            if ns.HolidayRestore() then ns.P((was == "xmas" and "the holidays are" or row.name .. " is") .. " over, so your old look is back.") end
        else o.before = nil end
        return
    end
    if o.mode ~= "Auto" or not o.theme or not cur or not cur.theme or o.themed[cur.key] == year then return end
    if freshInstall or db.theme == cur.theme then o.themed[cur.key] = year return end   -- just picking a theme in the setup, or already there
    if not db.setupDone or db.styleLevel == "minimal" or InCombatLockdown() then return end
    o.themed[cur.key] = year
    local before = { holiday = cur.key }
    for _, path in ipairs(LOOK) do before[path] = Peek(path) end
    ours = true
    ns.Try("holiday theme", ns.ApplyTheme, cur.theme)
    ours = false
    o.before = before
    ns.P((cur.key == "xmas" and "Merry Christmas! You're on the Christmas theme until New Year's."
        or ("Happy %s! You're on the %s theme until it's over."):format(cur.key == "vday" and "Valentine's Day" or cur.name, cur.name)) .. " Want your old look back now? |cffffd200/uholiday undo|r, "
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
        local also = { xmas = "Christmas", nye = "New Year's Eve", newyear = "New Year's Day", july4 = "4th of July", july = "4th of July",
            patrick = "St. Patrick's Day", patricks = "St. Patrick's Day", stpaddys = "St. Patrick's Day", fools = "April Fools", pirate = "Talk Like a Pirate Day", turkey = "Thanksgiving" }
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
