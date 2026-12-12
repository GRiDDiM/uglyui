-- UglyUI - Games
-- Little games for raid breaks and long flights. First up: a runner with two worlds -
--   Blackrock Lava Run: jump lava pits, fire jets that flare on a rhythm and falling rocks.
--   Teldrassil Treetops: hop the gaps between branches, thorns and swooping owls.
-- The runner is your own character (a 3D model of you), with an icon if the model can't load.
-- It speeds up the longer you last, keeps your best score per world, and pauses itself when combat starts.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "games",
    defaults = {
        best  = {},          -- [world] = best score
        runs  = {},          -- [world] = games played
        model = true,        -- show your character (off = an icon)
        world = "lava",
    },
}
ns.RegisterModule(M)

---------------------------------------------------------------------------
-- Worlds
---------------------------------------------------------------------------
local WORLDS = {
    lava = {
        name = "Blackrock Lava Run", short = "Lava Run",
        icon = "Interface\\Icons\\Spell_Fire_Volcano",
        skyTop = { 0.10, 0.03, 0.02 }, skyBottom = { 0.32, 0.08, 0.02 },
        floor = { 0.22, 0.17, 0.15 }, floorTop = { 0.45, 0.36, 0.30 },
        pit = { 1, 0.35, 0.05 }, pitGlow = { 1, 0.8, 0.2 },
        far = { 0.16, 0.06, 0.04 },
        particle = { 1, 0.55, 0.1 }, particleUp = true,
        block = { "Interface\\Icons\\INV_Stone_15", "Molten rock" },
        jet = { "Interface\\Icons\\Spell_Fire_Fire", "Fire jet" },
        flyer = { "Interface\\Icons\\INV_Stone_10", "Falling rock" },
        fallText = "Into the lava!",
        fallback = "Interface\\Icons\\INV_Hammer_09",
    },
    tree = {
        name = "Teldrassil Treetops", short = "Treetops",
        icon = "Interface\\Icons\\INV_Misc_Herb_Felblossom",
        skyTop = { 0.02, 0.04, 0.12 }, skyBottom = { 0.08, 0.16, 0.24 },
        floor = { 0.30, 0.20, 0.10 }, floorTop = { 0.30, 0.55, 0.20 },
        pit = { 0.02, 0.06, 0.08 }, pitGlow = { 0.3, 0.6, 0.9 },
        far = { 0.05, 0.10, 0.12 },
        particle = { 0.55, 0.85, 0.35 }, particleUp = false,
        block = { "Interface\\Icons\\INV_Misc_Thornmantle_01", "Thorns" },
        jet = { "Interface\\Icons\\Spell_Nature_NaturesBlessing", "Wisp" },
        flyer = { "Interface\\Icons\\Ability_EyeOfTheOwl", "Owl" },
        fallText = "Down from the treetops!",
        fallback = "Interface\\Icons\\Ability_Druid_Dash",
    },
}
local WORLD_ORDER = { "lava", "tree" }
ns.GAME_WORLDS = WORLDS

local COINS = {
    { "Interface\\MoneyFrame\\UI-CopperIcon", 1 },
    { "Interface\\MoneyFrame\\UI-SilverIcon", 5 },
    { "Interface\\MoneyFrame\\UI-GoldIcon", 25 },
}

---------------------------------------------------------------------------
-- Tuning (pixels, seconds)
---------------------------------------------------------------------------
local SW, SH = 600, 260          -- stage size
local FLOOR_Y = 46               -- top of the floor
local PX, PW, PH = 110, 26, 44   -- player x, hitbox width, height
local GRAVITY, HOLD_GRAVITY, JUMP_V = 2000, 1300, 560   -- tap = ~78 px high, hold = ~120
local START_SPEED, MAX_SPEED, ACCEL = 240, 560, 7

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIGames", UIParent)
W:SetSize(SW + 24, SH + 96)
W:SetPoint("CENTER", 0, 80)
W:SetFrameStrata("HIGH")
W:SetToplevel(true)
W:SetMovable(true)
W:SetClampedToScreen(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIGames")

W.bg = W:CreateTexture(nil, "BACKGROUND")
W.bg:SetAllPoints()
W.bg:SetColorTexture(0.04, 0.04, 0.06, 0.96)
W.edge = W:CreateTexture(nil, "BORDER")
W.edge:SetPoint("TOPLEFT", -1, 1)
W.edge:SetPoint("BOTTOMRIGHT", 1, -1)

local title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 12, -10)
local hud = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
hud:SetPoint("TOPRIGHT", -40, -13)

local close = CreateFrame("Button", nil, W, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- stage: everything is clipped to it
local stage = CreateFrame("Frame", nil, W)
stage:SetSize(SW, SH)
stage:SetPoint("TOP", 0, -38)
stage:SetClipsChildren(true)

local function Tex(layer, sub)
    local t = stage:CreateTexture(nil, layer, nil, sub or 0)
    t:Hide()
    return t
end

local sky = stage:CreateTexture(nil, "BACKGROUND", nil, -8)
sky:SetAllPoints()
sky:SetColorTexture(1, 1, 1, 1)
local lava = stage:CreateTexture(nil, "BACKGROUND", nil, -2)
lava:SetPoint("BOTTOMLEFT")
lava:SetPoint("BOTTOMRIGHT")
lava:SetHeight(FLOOR_Y - 14)
lava:SetColorTexture(1, 1, 1, 1)

-- bottom bar: buttons
local function Button(text, w, onClick)
    local b = CreateFrame("Button", nil, W, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- message in the middle of the stage (start, paused, game over)
local banner = CreateFrame("Frame", nil, stage)
banner:SetAllPoints()
banner:SetFrameLevel(stage:GetFrameLevel() + 20)
banner.shade = banner:CreateTexture(nil, "BACKGROUND")
banner.shade:SetAllPoints()
banner.shade:SetColorTexture(0, 0, 0, 0.55)
banner.big = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
banner.big:SetPoint("CENTER", 0, 34)
banner.small = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
banner.small:SetPoint("TOP", banner.big, "BOTTOM", 0, -10)
banner.small:SetWidth(SW - 60)

---------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------
local hero = CreateFrame("PlayerModel", nil, stage)
hero:SetSize(70, 90)
hero:SetFrameLevel(stage:GetFrameLevel() + 5)
local heroIcon = stage:CreateTexture(nil, "ARTWORK", nil, 4)
heroIcon:SetSize(PW + 8, PW + 8)
heroIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
heroIcon:Hide()
local useModel = false
local heroAnim

local function HeroAnim(id)
    if useModel and heroAnim ~= id then
        heroAnim = id
        pcall(hero.SetAnimation, hero, id)
    end
end

local function SetupHero()
    useModel = false
    heroAnim = nil
    if db.games.model then
        local ok = pcall(function()
            hero:ClearModel()
            hero:SetUnit("player")
            hero:SetFacing(math.pi / 2)
            hero:SetPortraitZoom(0)
            hero:SetCamDistanceScale(1.2)
        end)
        useModel = ok
    end
    hero:SetShown(useModel)
    heroIcon:SetShown(not useModel)
end

---------------------------------------------------------------------------
-- Game state
---------------------------------------------------------------------------
local G = {}         -- current run
local world          -- WORLDS[...]
local floors, things, coins, sparks = {}, {}, {}, {}
local pool = { floor = {}, edge = {}, thing = {}, coin = {}, spark = {}, glow = {} }
local farRocks = {}
local state = "menu"  -- menu, ready, run, pause, over

local function Take(kind, layer, sub)
    local t = table.remove(pool[kind])
    if not t then t = Tex(layer, sub) end
    t:Show()
    return t
end
local function Give(kind, t)
    t:Hide()
    t:ClearAllPoints()
    pool[kind][#pool[kind] + 1] = t
end

local function Clear()
    for _, f in ipairs(floors) do Give("floor", f.tex) Give("edge", f.edge) end
    for _, o in ipairs(things) do Give("thing", o.tex) if o.glow then Give("glow", o.glow) end end
    for _, c in ipairs(coins) do Give("coin", c.tex) end
    for _, s in ipairs(sparks) do Give("spark", s.tex) end
    wipe(floors) wipe(things) wipe(coins) wipe(sparks)
end

local function Paint(t, c, a) t:SetColorTexture(c[1], c[2], c[3], a or 1) end

-- vertical gradient bottom -> top, falling back to a flat color on clients without the newer API
local function Grad(t, b, tp, ab, at)
    if CreateColor and pcall(t.SetGradient, t, "VERTICAL", CreateColor(b[1], b[2], b[3], ab or 1), CreateColor(tp[1], tp[2], tp[3], at or 1)) then return end
    t:SetColorTexture((b[1] + tp[1]) / 2, (b[2] + tp[2]) / 2, (b[3] + tp[3]) / 2, ab or 1)
end

local function AddFloor(x1, x2)
    local f = { x1 = x1, x2 = x2 }
    f.tex = Take("floor", "BORDER", 0)
    Paint(f.tex, world.floor)
    f.edge = Take("edge", "BORDER", 1)
    Paint(f.edge, world.floorTop)
    floors[#floors + 1] = f
end

local function AddThing(kind, x, y, w, h, extra)
    local o = { kind = kind, x = x, y = y, w = w, h = h }
    for k, v in pairs(extra or {}) do o[k] = v end
    o.tex = Take("thing", "ARTWORK", 2)
    local art = world[kind]
    o.tex:SetTexture(art[1])
    o.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    o.name = art[2]
    if kind == "jet" then
        o.glow = Take("glow", "ARTWORK", 1)
        o.glow:SetColorTexture(world.pitGlow[1], world.pitGlow[2], world.pitGlow[3], 0.35)
    end
    things[#things + 1] = o
end

local function AddCoin(x, y)
    local r = math.random()
    local kind = (r < 0.08) and 3 or ((r < 0.33) and 2 or 1)
    local c = { x = x, y = y, value = COINS[kind][2], bob = math.random() * 6 }
    c.tex = Take("coin", "ARTWORK", 3)
    c.tex:SetTexture(COINS[kind][1])
    c.tex:SetSize(kind == 3 and 18 or 15, kind == 3 and 18 or 15)
    coins[#coins + 1] = c
end

-- build the course ahead of the camera: floor runs with gaps that are always jumpable at the current speed
local function Generate()
    while G.genX < G.cam + SW + 260 do
        -- a plain tap jump stays in the air ~0.56 s, so gaps stay under 80% of what a tap covers
        local maxGap = math.min(150, G.speed * (2 * JUMP_V / GRAVITY) * 0.8)
        local minGap = math.min(maxGap, 46 + G.dist / 400)
        local runLen = math.random(150, 420) - math.min(80, G.dist / 300)
        local x1 = G.genX
        local x2 = x1 + math.max(140, runLen, G.speed * 1.4)   -- long enough for land - hop - jump at high speed
        AddFloor(x1, x2)
        -- hazards on this run, a full jump away from both ledges, so jumping one never lands you in a gap
        local reach = G.speed * (2 * JUMP_V / GRAVITY)
        local x = x1 + math.max(120, reach * 0.9)
        while x < x2 - reach * 1.15 - 20 do
            local r = math.random()
            local level = math.min(1, G.dist / 6000)
            if r < 0.22 + level * 0.18 then
                AddThing("block", x, FLOOR_Y, 24, 24 + math.random(0, 10))
                x = x + 150
            elseif r < 0.36 + level * 0.2 then
                AddThing("jet", x, FLOOR_Y, 22, 70, { period = 1.6 - level * 0.4, phase = math.random() * 2 })
                x = x + 170
            elseif r < 0.44 + level * 0.15 and G.dist > 800 then
                AddThing("flyer", x + 40, FLOOR_Y + 62 + math.random(0, 24), 24, 22, { drift = math.random(40, 90) })
                x = x + 190
            else
                x = x + 110
            end
            if math.random() < 0.55 then
                local cy = FLOOR_Y + (math.random() < 0.5 and 18 or 90)
                for k = 0, math.random(0, 3) do AddCoin(x - 60 + k * 22, cy) end
            end
        end
        -- coins arcing over the gap
        local gap = math.random(math.floor(minGap), math.floor(maxGap))
        if math.random() < 0.6 then
            for k = 1, 3 do AddCoin(x2 + gap * k / 4 - 6, FLOOR_Y + 50 + math.sin(k / 4 * math.pi) * 40) end
        end
        G.genX = x2 + gap
    end
end

local function FloorUnder(x)
    for _, f in ipairs(floors) do
        if x + PW * 0.5 > f.x1 + 4 and x - PW * 0.5 < f.x2 - 4 then return f end
    end
end

local function Overlap(ax, ay, aw, ah, bx, by, bw, bh)
    return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end

local function JetActive(o, t)
    local p = ((t + o.phase) % o.period) / o.period
    return p > 0.45, p
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function Place(t, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", x, y)
    if w then t:SetSize(w, h) end
end

local function Draw()
    local cam = G.cam
    local t = G.time
    -- lava / abyss glow
    local pulse = 0.75 + 0.25 * math.sin(t * 3)
    if t - (G.lavaT or -1) > 0.05 then   -- no need to recolor every frame
        G.lavaT = t
        Grad(lava, { world.pit[1] * pulse, world.pit[2] * pulse, world.pit[3] }, { world.pitGlow[1] * pulse, world.pitGlow[2] * pulse, world.pitGlow[3] }, 1, 0.9)
    end
    -- far rocks / trunks (slow parallax)
    for i, r in ipairs(farRocks) do
        local x = ((r.x - cam * 0.25) % (SW + 120)) - 60
        Place(r.tex, x, FLOOR_Y - 10, r.w, r.h)
    end
    for i = #floors, 1, -1 do
        local f = floors[i]
        local x1, x2 = f.x1 - cam, f.x2 - cam
        if x2 < -10 then
            Give("floor", f.tex) Give("edge", f.edge)
            table.remove(floors, i)
        else
            Place(f.tex, x1, 0, x2 - x1, FLOOR_Y - 4)
            Place(f.edge, x1, FLOOR_Y - 5, x2 - x1, 5)
        end
    end
    for i = #things, 1, -1 do
        local o = things[i]
        local x = o.x - cam
        if x < -60 then
            Give("thing", o.tex) if o.glow then Give("glow", o.glow) end
            table.remove(things, i)
        elseif o.kind == "jet" then
            local on, p = JetActive(o, t)
            local h = on and (o.h * math.min(1, (p - 0.45) * 6)) or 10
            Place(o.tex, x, o.y, o.w, math.max(10, h))
            o.tex:SetAlpha(on and 1 or 0.45)
            Place(o.glow, x - 6, o.y, o.w + 12, math.max(10, h) + 8)
            o.glow:SetShown(on)
            o.curH = on and h or 0
        else
            Place(o.tex, x, o.y, o.w, o.h)
        end
    end
    for i = #coins, 1, -1 do
        local c = coins[i]
        local x = c.x - cam
        if x < -20 or c.got then
            Give("coin", c.tex)
            table.remove(coins, i)
        else
            Place(c.tex, x, c.y + math.sin(t * 4 + c.bob) * 3)
        end
    end
    for i = #sparks, 1, -1 do
        local s = sparks[i]
        s.life = s.life - G.dt
        if s.life <= 0 then
            Give("spark", s.tex)
            table.remove(sparks, i)
        else
            s.x, s.y = s.x + s.vx * G.dt, s.y + s.vy * G.dt
            Place(s.tex, s.x, s.y, s.size, s.size)
            s.tex:SetAlpha(math.min(1, s.life * 1.5))
        end
    end
    -- the hero: feet at G.y
    local hx, hy = PX - 35, G.y - 14
    if useModel then
        hero:ClearAllPoints()
        hero:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", hx, hy)
    else
        Place(heroIcon, PX - (PW + 8) / 2, G.y)
    end
    hud:SetText(("|cffffd200%d|r   |TInterface\\MoneyFrame\\UI-GoldIcon:0|t %d   |cffaaaaaabest %d|r"):format(
        G.score, G.coins, db.games.best[G.world] or 0))
end

local function Spark(x, y, color, n, up)
    for _ = 1, n do
        local s = { x = x, y = y, vx = math.random(-60, 60), vy = up and math.random(30, 120) or math.random(-110, -30),
                    life = 0.4 + math.random() * 0.6, size = math.random(2, 4) }
        s.tex = Take("spark", "OVERLAY", 0)
        s.tex:SetColorTexture(color[1], color[2], color[3], 1)
        sparks[#sparks + 1] = s
    end
end

---------------------------------------------------------------------------
-- Flow
---------------------------------------------------------------------------
local Banner, StartRun, GameOver

local function Score() return math.floor(G.dist / 10) + G.coins end

local function Brag(channel)
    local w = WORLDS[G.world or db.games.world]
    local best = db.games.best[G.world or db.games.world] or 0
    local msg = ("[UglyUI %s] %s scored %d (best %d)!"):format(w.short, UnitName("player") or "I", G.score or 0, best)
    pcall(SendChatMessage, msg, channel)
end

local bragParty, bragSay, playBtn, worldBtn

local function BragButtons()
    local inGroup = IsInGroup and IsInGroup()
    local raid = IsInRaid and IsInRaid()
    bragParty:SetText(raid and "Brag in raid" or "Brag in party")
    bragParty:SetShown(state == "over" and inGroup and true or false)
    bragSay:SetShown(state == "over")
end

function Banner(big, small)
    banner.big:SetText(big or "")
    banner.small:SetText(small or "")
    banner:SetShown(big ~= nil)
    BragButtons()
end

local function NewRun()
    world = WORLDS[db.games.world] or WORLDS.lava
    Clear()
    G = { world = db.games.world, cam = 0, genX = 0, dist = 0, coins = 0, score = 0, time = 0, dt = 0,
          speed = START_SPEED, y = FLOOR_Y, vy = 0, onGround = true, holding = false }
    sky:SetColorTexture(1, 1, 1, 1)
    Grad(sky, world.skyBottom, world.skyTop)
    for _, r in ipairs(farRocks) do Paint(r.tex, world.far, 0.9) end
    heroIcon:SetTexture(world.fallback)
    title:SetText("|cffff8833" .. world.name .. "|r")
    AddFloor(-200, 460)     -- a safe start
    G.genX = 460 + 70
    Generate()
    SetupHero()
    HeroAnim(0)
    Draw()
end

function StartRun()
    if state ~= "ready" and state ~= "pause" then return end
    state = "run"
    Banner(nil)
    HeroAnim(5)
    stage:EnableKeyboard(true)
end

local function Pause(why)
    if state ~= "run" then return end
    state = "pause"
    HeroAnim(0)
    Banner("Paused", why or "Space or click to keep going.")
end

function GameOver(how)
    state = "over"
    HeroAnim(1)
    ns.Sfx("defeat")
    G.score = Score()
    local key = G.world
    db.games.runs[key] = (db.games.runs[key] or 0) + 1
    local best = db.games.best[key] or 0
    local line
    if G.score > best then
        db.games.best[key] = G.score
        line = ("|cff55ff55New best!|r %d"):format(G.score)
        C_Timer.After(0.6, function() ns.Sfx("highscore") end)
    else
        line = ("Score %d   (best %d)"):format(G.score, best)
    end
    Banner(how, line .. "\n\nSpace or click to run again.")
    Draw()
end

local function Ready()
    NewRun()
    state = "ready"
    Banner(world.name, "Space, W, Up or click to jump - hold it to jump higher.\nGrab coins, dodge everything else.")
end

local function Jump()
    if state == "ready" or state == "pause" then StartRun() end
    if state == "over" then Ready() StartRun() return end
    if state ~= "run" then return end
    G.holding = true
    if G.onGround then
        G.vy = JUMP_V
        G.onGround = false
        HeroAnim(38)
        ns.Sfx("click")
        Spark(PX, G.y, world.floorTop, 5, true)
    end
end

local function Release() G.holding = false end

local function Step(dt)
    dt = math.min(dt, 0.05)
    G.dt, G.time = dt, G.time + dt
    G.speed = math.min(MAX_SPEED, G.speed + ACCEL * dt)
    local move = G.speed * dt
    G.cam, G.dist = G.cam + move, G.dist + move
    -- vertical
    local g = (G.holding and G.vy > 0) and HOLD_GRAVITY or GRAVITY
    G.vy = G.vy - g * dt
    local newY = G.y + G.vy * dt
    local px = G.cam + PX
    local f = FloorUnder(px)
    if f and G.y >= FLOOR_Y - 2 and newY <= FLOOR_Y then
        newY, G.vy = FLOOR_Y, 0
        if not G.onGround then HeroAnim(5) end
        G.onGround = true
    else
        G.onGround = false
    end
    G.y = newY
    -- below the floor tops: either in a gap (falling) or slammed into the next ledge - both end the run
    if G.y < -30 or (f and G.y < FLOOR_Y - 6) then GameOver(world.fallText) return end
    -- hazards (a slightly forgiving hitbox)
    local hx, hy, hw, hh = px - PW / 2 + 3, G.y + 2, PW - 6, PH - 6
    for _, o in ipairs(things) do
        -- rocks / owls come at you once they're on screen, sinking toward the floor
        if o.kind == "flyer" and o.x - G.cam < SW + 40 then
            o.x = o.x - (o.drift or 50) * dt
            o.y = math.max(FLOOR_Y + 30, o.y - (o.drift or 50) * dt * 0.4)
        end
        local h = o.kind == "jet" and (o.curH or 0) or o.h
        if h > 4 and Overlap(hx, hy, hw, hh, o.x + 3, o.y, o.w - 6, h - 3) then
            GameOver(("Hit by %s!"):format((o.name or "something"):lower()))
            return
        end
    end
    for _, c in ipairs(coins) do
        if not c.got and math.abs(c.x - px) < 18 and c.y > G.y - 10 and c.y < G.y + PH then
            c.got = true
            G.coins = G.coins + c.value
            ns.Sfx("proc")
            Spark(c.x - G.cam, c.y, { 1, 0.85, 0.3 }, 4, true)
        end
    end
    -- ambient embers / leaves
    if math.random() < dt * 14 then
        Spark(math.random(0, SW), world.particleUp and math.random(0, 30) or SH - 4, world.particle, 1, world.particleUp)
    end
    G.score = Score()
    Generate()
end

stage:SetScript("OnUpdate", function(_, elapsed)
    if state == "run" then
        Step(elapsed)
        if state == "run" then Draw() end
    elseif state == "ready" or state == "pause" or state == "over" then
        G.time = (G.time or 0) + elapsed
        G.dt = elapsed
        Draw()
    end
end)

-- keyboard: only while the window is open and you're not in combat (the game must never eat your keys in a fight)
local JUMP_KEYS = { SPACE = true, W = true, UP = true }
stage:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    if JUMP_KEYS[key] then
        self:SetPropagateKeyboardInput(false)
        Jump()
    elseif key == "ESCAPE" then
        self:SetPropagateKeyboardInput(false)
        if state == "run" then Pause() else W:Hide() end
    elseif key == "P" then
        self:SetPropagateKeyboardInput(false)
        if state == "run" then Pause() elseif state == "pause" then StartRun() end
    else
        self:SetPropagateKeyboardInput(true)
    end
end)
stage:SetScript("OnKeyUp", function(self, key)
    if JUMP_KEYS[key] then Release() end
end)
stage:EnableMouse(true)
stage:SetScript("OnMouseDown", function() Jump() end)
stage:SetScript("OnMouseUp", Release)

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
worldBtn = Button("World", 150, function()
    local idx = 1
    for i, k in ipairs(WORLD_ORDER) do if k == db.games.world then idx = i end end
    db.games.world = WORLD_ORDER[idx % #WORLD_ORDER + 1]
    worldBtn:SetText(WORLDS[db.games.world].short)
    Ready()
end)
worldBtn:SetPoint("BOTTOMLEFT", 12, 12)
playBtn = Button("Play", 90, function() if state == "run" then Pause() else Jump() end end)
playBtn:SetPoint("LEFT", worldBtn, "RIGHT", 6, 0)
bragParty = Button("Brag in party", 120, function() Brag((IsInRaid and IsInRaid()) and "RAID" or "PARTY") end)
bragParty:SetPoint("BOTTOMRIGHT", -12, 12)
-- game scores go to /say, never guild chat (guilds asked us to keep them out)
bragSay = Button("Brag in say", 120, function() Brag("SAY") end)
bragSay:SetPoint("RIGHT", bragParty, "LEFT", -6, 0)
local tip = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
tip:SetPoint("LEFT", playBtn, "RIGHT", 10, 0)
tip:SetText("Space / W / Up / click: jump   P: pause   Esc: close")

---------------------------------------------------------------------------
-- Show / hide, combat
---------------------------------------------------------------------------
for i = 1, 7 do
    local r = { x = i * 110 + math.random(0, 50), w = math.random(30, 70), h = math.random(60, 150) }
    r.tex = stage:CreateTexture(nil, "BACKGROUND", nil, -4)
    farRocks[i] = r
end

W:SetScript("OnShow", function()
    db = ns.GetDB()
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.9)
    worldBtn:SetText(WORLDS[db.games.world] and WORLDS[db.games.world].short or "World")
    Ready()
    stage:EnableKeyboard(not InCombatLockdown())
end)
W:SetScript("OnHide", function()
    if state == "run" then Pause() end
    if not InCombatLockdown() then stage:EnableKeyboard(false) end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_REGEN_DISABLED" then
        if state == "run" then Pause("Paused for combat. Go get 'em.") end
        stage:EnableKeyboard(false)
    elseif W:IsShown() then
        stage:EnableKeyboard(true)
    end
end)

function ns.ShowGames(worldKey)
    db = ns.GetDB()
    if worldKey and WORLDS[worldKey] then db.games.world = worldKey end
    if W:IsShown() and not worldKey then W:Hide() else W:Show() if worldKey then Ready() end end
end

-- for tests: the current run and course
function ns.GamesDebug() return G, floors, things, coins, state, Jump, Release, Step, Ready end

function M.apply()
    db = ns.GetDB()
end

SLASH_UGLYUIGAMES1 = "/ugames"
SLASH_UGLYUIGAMES2 = "/ugame"
SlashCmdList.UGLYUIGAMES = function(msg)
    msg = (msg or ""):lower()
    if msg:find("lava") then ns.ShowGames("lava")
    elseif msg:find("tree") then ns.ShowGames("tree")
    else ns.ShowGames() end
end
