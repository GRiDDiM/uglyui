-- Ugly Pets Pack - pet battles: the battle panel, challenges between UglyUI players, and practice vs the computer.
-- Only the picks travel (hidden addon whispers, prefix "UglyPets"); both clients run BattleEngine.lua with the same seed.
--   BC|id|pet|nonce        challenge          BA|id|pet|nonce   accept (both nonces make the seed)
--   BD|id|reason           decline            BP|id|round|pick  a pick for that round (0 = pass)
--   BF|id                  forfeit
-- The engine works out a whole round at once; the panel then plays its events one by one (attack animation,
-- effect, hit, numbers), so each pet's move lands on its own turn.
local ns = UglyUI
if not ns or not ns.PET_BATTLE or not ns.PetBattleEngine then return end
local B, E = ns.PET_BATTLE, ns.PetBattleEngine
local Send = ns.PetsSend or function() end
local ANG = 16
local TURN_TIME, OPP_TIME = 45, 120
local MEDIA = "Interface\\AddOns\\UglyPets_Pack\\media\\"
local FX, SFX = MEDIA .. "fx\\", MEDIA .. "sfx\\"

local PW, PH = 760, 572                -- panel
local AW, AH = 744, 372                -- arena (512x256 art, scaled up)
local GROUND = 60                      -- feet line above the arena's bottom edge
local SLOT_X = { 196, 548 }

local cur, pending, incoming       -- the battle, a challenge we sent, a challenge we got
local F                            -- the panel

local function Opt()
    local db = ns.GetDB and ns.GetDB()
    if not db then return {} end
    if type(db.pets) ~= "table" then db.pets = {} end
    return db.pets
end
local function MyPet()
    local k = Opt().pet or "uggo"
    return (B.PETS[k] and not B.PETS[k].boss) and k or "uggo"
end
local function PetName(key)
    local d = ns.PETS_BY_KEY and ns.PETS_BY_KEY[key]
    if d then return d.name end
    local b = B.PETS[key]
    return b and b.name or key
end
-- art for a pet or a boss (bosses aren't followable pets, so they're not in PETS_BY_KEY)
local function PetArt(key)
    local def = ns.PETS_BY_KEY and ns.PETS_BY_KEY[key]
    if ns.PetsLook and def then def = ns.PetsLook(def) end
    return def or (ns.PET_BOSS_ART and ns.PET_BOSS_ART[key])
end
-- your battle team: up to 3 pet keys, lead first (saved in db.pets.team)
local function MyTeam()
    local o = Opt()
    local t = E.Team(o.team or "")
    local clean = {}
    for _, k in ipairs(t) do if not B.PETS[k].boss and (not ns.PETS_BY_KEY or ns.PETS_BY_KEY[k]) then clean[#clean + 1] = k end end
    if #clean == 0 then
        local mine = MyPet()
        clean = { mine }
        local keys = {}
        for k, d in pairs(B.PETS) do if not d.boss and k ~= mine and (not ns.PETS_BY_KEY or ns.PETS_BY_KEY[k]) then keys[#keys + 1] = k end end
        table.sort(keys)
        for i = 1, math.min(2, #keys) do clean[#clean + 1] = keys[i] end
    end
    return clean
end
ns.PetBattleTeam = MyTeam
local function TeamNames(t)
    local n = {}
    for _, k in ipairs(t) do n[#n + 1] = PetName(k) end
    return table.concat(n, ", ")
end
local function Fam(fam) return ("|c%s%s|r"):format(B.COLORS[fam] or "ffffffff", fam) end
local function FamRGB(fam)
    local hex = B.COLORS[fam] or "ffffffff"
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end
local function Rand(n) return math.random(1, n) end

local lastSnd = {}
local function Snd(name)
    if not name or Opt().battleSound == false then return end
    local now = GetTime()
    if lastSnd[name] and now - lastSnd[name] < 0.06 then return end
    lastSnd[name] = now
    pcall(PlaySoundFile, SFX .. name .. ".ogg", "Master")
end

---------------------------------------------------------------------------
-- how each ability looks and sounds
--   move: melee (runs over and hits), leap, slide, proj (thrown/fired), beam, self (buff), multi (several jabs)
--   fx: projectile / beam texture, hit: impact texture, col: tint, snd: cast sound, hsnd: impact sound, spin: rotate in flight
---------------------------------------------------------------------------
local LOOK = {
    ["Zap"]                   = { move = "proj", fx = "orb", hit = "burst", col = { 0.55, 0.85, 1 }, snd = "zap", hsnd = "hit" },
    ["Overcharge Beam"]       = { move = "beam", fx = "beam", hit = "burst", col = { 0.45, 0.95, 1 }, snd = "beam", hsnd = "hit_heavy" },
    ["Repair Bot"]            = { move = "self", fx = "plus", col = { 0.5, 1, 0.6 }, snd = "heal", ring = true },
    ["Tiny Fists"]            = { move = "melee", hit = "pow", col = { 1, 0.85, 0.6 }, snd = "swing", hsnd = "hit" },
    ["Tantrum"]               = { move = "multi", hit = "pow", col = { 1, 0.6, 0.4 }, snd = "swing", hsnd = "hit" },
    ["Peekaboo"]              = { move = "self", fx = "sparkle", col = { 1, 0.9, 0.6 }, snd = "magic", hide = true },
    ["Bite"]                  = { move = "melee", hit = "burst", col = { 1, 0.75, 0.55 }, snd = "swing", hsnd = "bite" },
    ["Zoomies"]               = { move = "multi", hit = "burst", col = { 1, 0.9, 0.5 }, snd = "dodge", hsnd = "hit", fast = true },
    ["Puppy Eyes"]            = { move = "proj", fx = "heart", hit = "heart", col = { 1, 0.5, 0.7 }, snd = "hearts", slow = true, blend = "BLEND" },
    ["Scratch"]               = { move = "melee", hit = "slash", col = { 1, 1, 1 }, snd = "swing", hsnd = "slash" },
    ["Pounce"]                = { move = "leap", hit = "slash", col = { 1, 0.85, 0.6 }, snd = "swing", hsnd = "slash", big = true },
    ["Knock It Off The Table"]= { move = "melee", hit = "pow", col = { 1, 0.95, 0.5 }, snd = "swing", hsnd = "bonk", big = true },
    ["Tail Swipe"]            = { move = "melee", hit = "slash", col = { 1, 0.55, 0.25 }, snd = "swing", hsnd = "slash" },
    ["Little Flame"]          = { move = "proj", fx = "flame", hit = "flame", col = { 1, 1, 1 }, snd = "fire", hsnd = "fire", blend = "BLEND", arc = 40 },
    ["Roar"]                  = { move = "self", fx = "ring", col = { 1, 0.5, 0.15 }, snd = "roar", rings = 3, shake = true },
    ["Spore Puff"]            = { move = "proj", fx = "cloud", hit = "sparkle", col = { 0.9, 0.6, 1 }, snd = "spores", hsnd = "magic", slow = true },
    ["Mushroom Ring"]         = { move = "self", fx = "sparkle", col = { 0.55, 1, 0.5 }, snd = "heal", ring = true },
    ["Sleepy Spores"]         = { move = "proj", fx = "cloud", hit = "cloud", col = { 0.75, 0.7, 1 }, snd = "spores", hsnd = "sleep", slow = true },
    ["Peck"]                  = { move = "melee", hit = "burst", col = { 1, 0.95, 0.55 }, snd = "swing", hsnd = "hit" },
    ["Belly Slide"]           = { move = "slide", hit = "splat", col = { 0.55, 0.85, 1 }, snd = "splash", hsnd = "hit_heavy", big = true },
    ["Snowball"]              = { move = "proj", fx = "snowball", hit = "cloud", col = { 1, 1, 1 }, snd = "swing", hsnd = "snow", spin = true, arc = 70, blend = "BLEND" },
    ["Bone Bonk"]             = { move = "proj", fx = "bone", hit = "pow", col = { 1, 0.97, 0.88 }, snd = "swing", hsnd = "bonk", spin = true, arc = 60, blend = "BLEND" },
    ["Rattle"]                = { move = "melee", hit = "burst", col = { 0.75, 0.6, 1 }, snd = "rattle", hsnd = "hit" },
    ["Haunt"]                 = { move = "proj", fx = "ghost", hit = "ghost", col = { 0.8, 0.7, 1 }, snd = "ghost", hsnd = "ghost", slow = true, blend = "BLEND", wobble = true },
    ["Tongue Lash"]           = { move = "beam", fx = "beam", hit = "burst", col = { 1, 0.45, 0.6 }, snd = "bite", hsnd = "hit", short = true },
    ["Bubble Burst"]          = { move = "proj", fx = "bubble", hit = "bubble", col = { 0.6, 0.9, 1 }, snd = "bubble", hsnd = "splash", wobble = true },
    ["Swamp Mud"]             = { move = "proj", fx = "splat", hit = "splat", col = { 0.45, 0.33, 0.18 }, snd = "swing", hsnd = "mud", arc = 60, blend = "BLEND", spin = true },
    ["Squish"]                = { move = "melee", hit = "splat", col = { 0.5, 1, 0.4 }, snd = "mud", hsnd = "hit" },
    ["Acid Splash"]           = { move = "proj", fx = "splat", hit = "splat", col = { 0.65, 1, 0.2 }, snd = "acid", hsnd = "acid", arc = 50, blend = "BLEND" },
    ["Jelly Shield"]          = { move = "self", fx = "shield", col = { 0.5, 1, 0.5 }, snd = "shield", ring = true },
    -- the second ten
    ["Sword Swing"]           = { move = "melee", hit = "slash", col = { 0.9, 0.95, 1 }, snd = "swing", hsnd = "slash" },
    ["Heroic Charge"]         = { move = "slide", hit = "pow", col = { 1, 0.9, 0.5 }, snd = "swing", hsnd = "hit_heavy", big = true },
    ["Shield Wall"]           = { move = "self", fx = "shield", col = { 0.85, 0.85, 1 }, snd = "shield", ring = true },
    ["Frost Claw"]            = { move = "melee", hit = "slash", col = { 0.6, 0.9, 1 }, snd = "swing", hsnd = "slash" },
    ["Frost Breath"]          = { move = "beam", fx = "beam", hit = "cloud", col = { 0.6, 0.9, 1 }, snd = "snow", hsnd = "snow" },
    ["Ice Shell"]             = { move = "self", fx = "shield", col = { 0.55, 0.85, 1 }, snd = "shield", ring = true },
    ["Talon Swipe"]           = { move = "melee", hit = "slash", col = { 1, 0.9, 0.7 }, snd = "swing", hsnd = "slash" },
    ["Night Swoop"]           = { move = "leap", hit = "slash", col = { 0.75, 0.7, 1 }, snd = "dodge", hsnd = "hit_heavy", big = true },
    ["Hypnotize"]             = { move = "proj", fx = "ring", hit = "zzz", col = { 0.85, 0.6, 1 }, snd = "magic", hsnd = "sleep", slow = true, wobble = true, blend = "ADD" },
    ["Bandage Whip"]          = { move = "melee", hit = "slash", col = { 0.95, 0.9, 0.75 }, snd = "swing", hsnd = "hit" },
    ["Tomb Curse"]            = { move = "proj", fx = "ghost", hit = "ghost", col = { 0.5, 1, 0.4 }, snd = "ghost", hsnd = "ghost", slow = true, blend = "BLEND", wobble = true },
    ["Rewrap"]                = { move = "self", fx = "plus", col = { 0.95, 0.9, 0.7 }, snd = "heal", ring = true },
    ["Nibble"]                = { move = "melee", hit = "burst", col = { 1, 0.85, 0.6 }, snd = "swing", hsnd = "bite" },
    ["Hamster Wheel"]         = { move = "multi", hit = "pow", col = { 1, 0.8, 0.4 }, snd = "dodge", hsnd = "hit", fast = true },
    ["Stuff Cheeks"]          = { move = "self", fx = "plus", col = { 1, 0.85, 0.5 }, snd = "heal", ring = true },
    ["Sparkle Bolt"]          = { move = "proj", fx = "sparkle", hit = "sparkle", col = { 0.9, 0.7, 1 }, snd = "magic", hsnd = "magic", blend = "ADD" },
    ["Crystal Shard"]         = { move = "proj", fx = "orb", hit = "burst", col = { 0.6, 0.85, 1 }, snd = "zap", hsnd = "hit_heavy", spin = true },
    ["Pixie Dust"]            = { move = "proj", fx = "cloud", hit = "sparkle", col = { 1, 0.75, 1 }, snd = "spores", hsnd = "magic", slow = true },
    ["Rock Punch"]            = { move = "melee", hit = "pow", col = { 0.9, 0.8, 0.7 }, snd = "swing", hsnd = "hit_heavy" },
    ["Boulder Toss"]          = { move = "proj", fx = "splat", hit = "pow", col = { 0.55, 0.5, 0.45 }, snd = "swing", hsnd = "hit_heavy", arc = 80, spin = true, blend = "BLEND", big = true },
    ["Harden"]                = { move = "self", fx = "shield", col = { 0.8, 0.7, 0.55 }, snd = "shield", ring = true },
    ["Swipe"]                 = { move = "melee", hit = "slash", col = { 1, 1, 1 }, snd = "swing", hsnd = "slash" },
    ["Pickpocket"]            = { move = "melee", hit = "burst", col = { 1, 0.9, 0.4 }, snd = "dodge", hsnd = "hit" },
    ["Trash Toss"]            = { move = "proj", fx = "splat", hit = "splat", col = { 0.75, 0.85, 0.3 }, snd = "swing", hsnd = "mud", arc = 70, spin = true, blend = "BLEND" },
    ["Tentacle Slap"]         = { move = "melee", hit = "splat", col = { 0.8, 0.5, 0.9 }, snd = "swing", hsnd = "splash" },
    ["Eight Arm Flurry"]      = { move = "multi", hit = "splat", col = { 0.85, 0.55, 0.95 }, snd = "swing", hsnd = "splash", fast = true },
    ["Ink Cloud"]             = { move = "proj", fx = "cloud", hit = "cloud", col = { 0.2, 0.15, 0.3 }, snd = "splash", hsnd = "mud", slow = true, blend = "BLEND" },
    ["Pinch"]                 = { move = "melee", hit = "burst", col = { 1, 0.8, 0.4 }, snd = "swing", hsnd = "bonk" },
    ["Wind Up"]               = { move = "self", fx = "ring", col = { 1, 0.75, 0.3 }, snd = "buff", rings = 2 },
    ["Spark Shock"]           = { move = "beam", fx = "beam", hit = "burst", col = { 0.5, 0.9, 1 }, snd = "zap", hsnd = "zap", short = true },
    -- bosses
    ["Paw Smack"]             = { move = "melee", hit = "pow", col = { 1, 0.95, 0.85 }, snd = "swing", hsnd = "hit_heavy" },
    ["Belly Flop"]            = { move = "leap", hit = "pow", col = { 1, 1, 1 }, snd = "swing", hsnd = "hit_heavy", big = true, shake = true },
    ["Hairball"]              = { move = "proj", fx = "cloud", hit = "splat", col = { 0.45, 0.45, 0.5 }, snd = "mud", hsnd = "mud", arc = 40, blend = "BLEND" },
    ["Nap Time"]              = { move = "self", fx = "zzz", col = { 0.8, 0.8, 1 }, snd = "sleep", ring = true },
    ["Laser Eye"]             = { move = "beam", fx = "beam", hit = "burst", col = { 1, 0.25, 0.15 }, snd = "beam", hsnd = "hit" },
    ["Missile Barrage"]       = { move = "proj", fx = "orb", hit = "burst", col = { 1, 0.6, 0.2 }, snd = "zap", hsnd = "hit_heavy", arc = 60 },
    ["Overdrive"]             = { move = "self", fx = "ring", col = { 1, 0.3, 0.1 }, snd = "roar", rings = 3, shake = true },
    ["Repair Protocol"]       = { move = "self", fx = "plus", col = { 0.5, 1, 0.6 }, snd = "heal", ring = true },
    ["Royal Squish"]          = { move = "leap", hit = "splat", col = { 0.5, 1, 0.4 }, snd = "mud", hsnd = "hit_heavy", big = true },
    ["Acid Rain"]             = { move = "proj", fx = "splat", hit = "splat", col = { 0.65, 1, 0.2 }, snd = "acid", hsnd = "acid", arc = 120, blend = "BLEND" },
    ["Crown Slam"]            = { move = "leap", hit = "pow", col = { 1, 0.85, 0.3 }, snd = "swing", hsnd = "hit_heavy", big = true, shake = true },
    ["Royal Ooze"]            = { move = "self", fx = "sparkle", col = { 0.55, 1, 0.45 }, snd = "heal", ring = true },
}
local ADD = { glow = true, orb = true, burst = true, beam = true, sparkle = true, plus = true, ring = true, shield = true, bubble = true }
local function Look(name, typ)
    local l = LOOK[name]
    if l then return l end
    local r, g, b = FamRGB(typ)
    return { move = "melee", hit = "burst", col = { r, g, b }, snd = "swing", hsnd = "hit" }
end
local AURA_LOOK = {   -- what sits on a pet while an effect lasts, and the word that pops up when it lands
    shield  = { fx = "shield", col = { 0.5, 1, 0.5 }, a = 0.55, word = "Shielded!", snd = "shield" },
    stun    = { fx = "stars", col = { 1, 0.9, 0.4 }, a = 1, over = true, word = "Stunned!", snd = "stun" },
    sleep   = { fx = "zzz", col = { 0.8, 0.8, 1 }, a = 1, over = true, word = "Asleep!", snd = "sleep" },
    dmgUp   = { fx = "glow", col = { 1, 0.45, 0.1 }, a = 0.55, under = true, word = "Fired up!", snd = "buff" },
    hot     = { fx = "sparkle", col = { 0.5, 1, 0.5 }, a = 0.5, word = "Healing", snd = "heal" },
    dot     = { fx = "glow", col = { 0.8, 0.3, 1 }, a = 0.35, under = true, word = "Lingering!", snd = "debuff" },
    dodge   = { fx = "glow", col = { 1, 1, 0.7 }, a = 0.3, under = true, word = "Dodgy!", snd = "dodge" },
    dmgDown = { word = "Weakened!", snd = "debuff" },
    accDown = { word = "Blinded!", snd = "debuff" },
    vuln    = { word = "Exposed!", snd = "debuff" },
}

---------------------------------------------------------------------------
-- tiny animation driver: Anim(seconds, function(k 0..1, t), done)
---------------------------------------------------------------------------
local anims = {}
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, el)
    local live = false
    for a in pairs(anims) do
        a.t = a.t + el
        local k = math.min(1, a.t / a.dur)
        local ok = pcall(a.fn, k, a.t)
        if k >= 1 or not ok then
            anims[a] = nil
            if a.done then pcall(a.done) end
        else live = true end
    end
    if not live and not next(anims) then self:Hide() end
end)
local function Anim(dur, fn, done, delay)
    local a = { t = -(delay or 0), dur = math.max(0.01, dur), fn = function(k, t) if t >= 0 then fn(math.max(0, k), t) end end, done = done }
    anims[a] = true
    driver:Show()
    return a
end
local function StopAnims()
    local list = {}
    for a in pairs(anims) do list[#list + 1] = a end
    wipe(anims) driver:Hide()
    for _, a in ipairs(list) do if a.done then pcall(a.done) end end
end
local function EaseOut(k) return 1 - (1 - k) * (1 - k) end
local function EaseIn(k) return k * k end

---------------------------------------------------------------------------
-- panel
---------------------------------------------------------------------------
local toastFont = CreateFont("UglyPetsToastFont")
toastFont:SetFont(STANDARD_TEXT_FONT, 26, "THICKOUTLINE")
local numFont = CreateFont("UglyPetsNumberFont")
numFont:SetFont(STANDARD_TEXT_FONT, 30, "THICKOUTLINE")
local bigFont = CreateFont("UglyPetsBigFont")
bigFont:SetFont(STANDARD_TEXT_FONT, 54, "THICKOUTLINE")
local midFont = CreateFont("UglyPetsMidFont")
midFont:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")

local fxPool, textPool = {}, {}
local function GetFx(name, blend, layer)
    local t = table.remove(fxPool)
    if not t then t = F.stage:CreateTexture(nil, "OVERLAY") end
    t:SetDrawLayer(layer or "OVERLAY", 2)
    t:SetTexture(FX .. name)
    t:SetTexCoord(0, 1, 0, 1)
    t:SetBlendMode(blend or (ADD[name] and "ADD" or "BLEND"))
    t:SetRotation(0)
    t:SetVertexColor(1, 1, 1, 1) t:SetAlpha(1)
    t:ClearAllPoints() t:Show()
    return t
end
local function FreeFx(t) t:Hide() fxPool[#fxPool + 1] = t end
local function At(t, x, y, w, h) t:ClearAllPoints() t:SetPoint("CENTER", F.stage, "BOTTOMLEFT", x, y) t:SetSize(w, h or w) end

local function GetText(font)
    local h = table.remove(textPool)
    if not h then
        h = CreateFrame("Frame", nil, F.stage)
        h:SetSize(10, 10)
        h.fs = h:CreateFontString(nil, "OVERLAY")
        h.fs:SetPoint("CENTER")
    end
    h:SetFrameLevel(F.stage:GetFrameLevel() + 20)
    h.fs:SetFontObject(font or toastFont)
    h:SetScale(1) h:SetAlpha(1) h:ClearAllPoints() h:Show()
    return h
end
local function FreeText(h) h:Hide() textPool[#textPool + 1] = h end

-- a word or number that pops at (x, y) and floats up
local function Pop(x, y, text, r, g, b, font, opts)
    opts = opts or {}
    local h = GetText(font)
    h.fs:SetText(text) h.fs:SetTextColor(r, g, b)
    local rise, life = opts.rise or 46, opts.life or 1.1
    Anim(life, function(k)
        local s = k < 0.12 and (0.4 + 1.0 * (k / 0.12)) or (k < 0.22 and (1.4 - 0.4 * ((k - 0.12) / 0.1)) or 1)
        h:SetScale(s * (opts.scale or 1))
        h:ClearAllPoints()
        h:SetPoint("CENTER", F.stage, "BOTTOMLEFT", (x + (opts.dx or 0) * k) / h:GetScale(), (y + rise * EaseOut(k)) / h:GetScale())
        h:SetAlpha(k < 0.7 and 1 or (1 - (k - 0.7) / 0.3))
    end, function() FreeText(h) end, opts.delay)
end

local function Banner(text, r, g, b, font, life)
    local h = GetText(font or bigFont)
    h.fs:SetText(text) h.fs:SetTextColor(r, g, b)
    Anim(life or 1.2, function(k)
        local s = k < 0.15 and (2.2 - 1.2 * EaseOut(k / 0.15)) or 1
        h:SetScale(s)
        h:ClearAllPoints() h:SetPoint("CENTER", F.stage, "CENTER", 0, 30 / s)
        h:SetAlpha(k < 0.75 and 1 or (1 - (k - 0.75) / 0.25))
    end, function() FreeText(h) end)
end

local function Shake(power, dur)
    local base = F.stage
    Anim(dur or 0.35, function(k)
        local p = power * (1 - k)
        base:ClearAllPoints()
        base:SetPoint("TOP", F, "TOP", (math.random() * 2 - 1) * p, -8 + (math.random() * 2 - 1) * p)
    end, function() base:ClearAllPoints() base:SetPoint("TOP", F, "TOP", 0, -8) end)
end

local function ScreenFlash(r, g, b, a, dur)
    F.flash:SetColorTexture(r, g, b, 1)
    Anim(dur or 0.25, function(k) F.flash:SetAlpha((a or 0.6) * (1 - k)) end, function() F.flash:SetAlpha(0) end)
end

local function MakeBar(parent, right)
    local w = 250
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetSize(w + 4, 22)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        bar:SetBackdropColor(0, 0, 0, 0.7) bar:SetBackdropBorderColor(0, 0, 0, 0.9)
    end
    bar.lag = CreateFrame("StatusBar", nil, bar)
    bar.lag:SetPoint("TOPLEFT", 2, -2) bar.lag:SetPoint("BOTTOMRIGHT", -2, 2)
    bar.lag:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8") bar.lag:SetStatusBarColor(1, 0.95, 0.75, 0.9)
    bar.hp = CreateFrame("StatusBar", nil, bar)
    bar.hp:SetAllPoints(bar.lag)
    bar.hp:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    if right then bar.lag:SetReverseFill(true) bar.hp:SetReverseFill(true) end
    bar.text = bar.hp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.text:SetPoint("CENTER")
    bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    bar.name:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", bar, right and "TOPRIGHT" or "TOPLEFT", 0, 4)
    bar.fam = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.fam:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", bar.name, right and "BOTTOMLEFT" or "BOTTOMRIGHT", right and -6 or 6, 1)
    bar.auras = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.auras:SetPoint(right and "TOPRIGHT" or "TOPLEFT", bar, right and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4)
    bar.shown, bar.lagv, bar.max = 1, 1, 1
    bar:SetScript("OnUpdate", function(self, el)      -- health slides toward its value; the pale part catches up after
        local goal = self.goal or self.shown
        self.shown = self.shown + (goal - self.shown) * math.min(1, el * 9)
        if math.abs(goal - self.shown) < 0.5 then self.shown = goal end
        if self.lagv > self.shown then
            self.lagHold = (self.lagHold or 0) - el
            if self.lagHold <= 0 then self.lagv = math.max(self.shown, self.lagv - self.max * el * 0.6) end
        else self.lagv = self.shown end
        self.hp:SetMinMaxValues(0, self.max) self.hp:SetValue(self.shown)
        self.lag:SetMinMaxValues(0, self.max) self.lag:SetValue(self.lagv)
        local f = self.shown / self.max
        self.hp:SetStatusBarColor(f > 0.5 and (1 - f) * 2 * 0.9 + 0.1 or 0.95, f > 0.5 and 0.85 or math.max(0.15, f * 1.7), 0.15)
        self.text:SetText(("%d / %d"):format(math.floor(self.shown + 0.5), self.max))
    end)
    function bar:Set(v, max, instant)
        self.max = max
        if instant then self.shown, self.lagv = v, v end
        if v < (self.goal or v) then self.lagHold = 0.45 end
        self.goal = v
    end
    return bar
end

local function AbilityButton(i)
    local b = CreateFrame("Button", nil, F, "BackdropTemplate")
    b:SetSize(236, 54)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        b:SetBackdropColor(0.1, 0.1, 0.13, 1) b:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    end
    b.strip = b:CreateTexture(nil, "ARTWORK") b.strip:SetPoint("TOPLEFT", 2, -2) b.strip:SetPoint("BOTTOMLEFT", 2, 2) b.strip:SetWidth(8)
    b.key = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") b.key:SetPoint("TOPRIGHT", -6, -5) b.key:SetText(i)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") b.label:SetPoint("TOPLEFT", 18, -9) b.label:SetPoint("RIGHT", -20, 0) b.label:SetJustifyH("LEFT")
    b.info = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") b.info:SetPoint("BOTTOMLEFT", 18, 9) b.info:SetPoint("RIGHT", -6, 0) b.info:SetJustifyH("LEFT")
    b.cdShade = b:CreateTexture(nil, "OVERLAY") b.cdShade:SetPoint("TOPLEFT", 2, -2) b.cdShade:SetPoint("BOTTOMRIGHT", -2, 2) b.cdShade:SetColorTexture(0, 0, 0, 0.65)
    b.cd = b:CreateFontString(nil, "OVERLAY", "UglyPetsToastFont") b.cd:SetPoint("CENTER")
    b.hl = b:CreateTexture(nil, "HIGHLIGHT") b.hl:SetPoint("TOPLEFT", 2, -2) b.hl:SetPoint("BOTTOMRIGHT", -2, 2) b.hl:SetColorTexture(1, 1, 1, 0.08)
    b:SetScript("OnClick", function() ns.PetBattlePick(i) end)
    b:SetScript("OnEnter", function(self) ns.PetBattleTip(self, i) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.label:SetPoint("TOPLEFT", 19, -10) end end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("TOPLEFT", 18, -9) end)
    return b
end

local function SmallButton(text, w)
    local b = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
    b:SetSize(w or 90, 24) b:SetText(text)
    return b
end

local BuildResult
local function Build()
    if F then return end
    F = CreateFrame("Frame", "UglyPetBattleFrame", UIParent, "BackdropTemplate")
    F:SetSize(PW, PH)
    F:SetPoint("CENTER", 0, 40)
    F:SetFrameStrata("DIALOG") F:SetToplevel(true)
    F:SetMovable(true) F:EnableMouse(true) F:RegisterForDrag("LeftButton")
    F:SetScript("OnDragStart", F.StartMoving) F:SetScript("OnDragStop", F.StopMovingOrSizing)
    F:SetClampedToScreen(true)
    if F.SetBackdrop then
        F:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        F:SetBackdropColor(0.05, 0.05, 0.08, 1) F:SetBackdropBorderColor(0.55, 0.9, 0.4, 1)
    end
    -- the stage: arena art, pets and effects; clipped so effects stay inside, and shaken as one piece
    F.stage = CreateFrame("Frame", nil, F)
    F.stage:SetSize(AW, AH) F.stage:SetPoint("TOP", F, "TOP", 0, -8)
    if F.stage.SetClipsChildren then F.stage:SetClipsChildren(true) end
    F.arena = F.stage:CreateTexture(nil, "BACKGROUND", nil, 1)
    F.arena:SetAllPoints()
    F.vignette = F.stage:CreateTexture(nil, "BACKGROUND", nil, 2)
    F.vignette:SetPoint("TOPLEFT") F.vignette:SetPoint("TOPRIGHT") F.vignette:SetHeight(96)
    F.vignette:SetColorTexture(1, 1, 1, 1)
    if F.vignette.SetGradient and CreateColor then
        F.vignette:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.75))
    else F.vignette:SetColorTexture(0, 0, 0, 0.35) end
    F.flash = F.stage:CreateTexture(nil, "OVERLAY", nil, 7)
    F.flash:SetAllPoints() F.flash:SetColorTexture(1, 1, 1, 1) F.flash:SetAlpha(0)
    F.title = F.stage:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    F.title:SetPoint("TOP", F.stage, "TOP", 0, -8)
    F.sub = F.stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    F.sub:SetPoint("TOP", F.title, "BOTTOM", 0, -2)
    F.round = F.stage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    F.round:SetPoint("TOP", F.sub, "BOTTOM", 0, -4)
    F.bars = { MakeBar(F.stage, false), MakeBar(F.stage, true) }
    F.bars[1]:SetPoint("TOPLEFT", F.stage, "TOPLEFT", 14, -84)
    F.bars[2]:SetPoint("TOPRIGHT", F.stage, "TOPRIGHT", -14, -84)
    F.sprites, F.shadows, F.under, F.over, F.on = {}, {}, {}, {}, {}
    for i = 1, 2 do
        local sh = F.stage:CreateTexture(nil, "ARTWORK", nil, 1)
        sh:SetTexture(FX .. "glow") sh:SetVertexColor(0, 0, 0, 0.55)
        F.shadows[i] = sh
        F.under[i] = F.stage:CreateTexture(nil, "ARTWORK", nil, 2)
        local s = F.stage:CreateTexture(nil, "ARTWORK", nil, 4)
        s.slot = i
        F.sprites[i] = s
        F.on[i] = F.stage:CreateTexture(nil, "ARTWORK", nil, 6)     -- shield bubble etc.
        F.over[i] = F.stage:CreateTexture(nil, "OVERLAY", nil, 1)   -- stun stars over the head
    end
    -- team portraits under each health bar; yours are buttons: swap (uses your turn) or pick who comes in after a K.O.
    F.team = { {}, {} }
    for slot = 1, 2 do
        for i = 1, 3 do
            local b = CreateFrame("Button", nil, F.stage, "BackdropTemplate")
            b:SetSize(44, 44)
            b:SetFrameLevel(F.stage:GetFrameLevel() + 6)
            if slot == 1 then b:SetPoint("TOPLEFT", F.bars[1], "BOTTOMLEFT", (i - 1) * 50, -20)
            else b:SetPoint("TOPRIGHT", F.bars[2], "BOTTOMRIGHT", -(i - 1) * 50, -20) end
            if b.SetBackdrop then
                b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
                b:SetBackdropColor(0, 0, 0, 0.65)
            end
            b.pic = b:CreateTexture(nil, "ARTWORK") b.pic:SetPoint("TOPLEFT", 2, -2) b.pic:SetPoint("BOTTOMRIGHT", -2, 6)
            b.hp = b:CreateTexture(nil, "OVERLAY") b.hp:SetPoint("BOTTOMLEFT", 2, 2) b.hp:SetHeight(4)
            b.x = b:CreateFontString(nil, "OVERLAY", "UglyPetsToastFont") b.x:SetPoint("CENTER", 0, 2) b.x:SetText("|cffff3333X|r")
            b.glow = b:CreateTexture(nil, "BACKGROUND") b.glow:SetTexture(FX .. "glow") b.glow:SetBlendMode("ADD")
            b.glow:SetPoint("CENTER") b.glow:SetSize(84, 84) b.glow:SetVertexColor(1, 0.85, 0.2)
            b.slotIndex, b.screen = i, slot
            b:SetScript("OnClick", function(self) if self.screen == 1 then ns.PetBattleSwap(self.slotIndex) end end)
            b:SetScript("OnEnter", function(self) ns.PetBattleTeamTip(self) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:Hide()
            F.team[slot][i] = b
        end
    end
    F.close = CreateFrame("Button", nil, F, "UIPanelCloseButton")
    F.close:SetPoint("TOPRIGHT", 2, 2) F.close:SetFrameLevel(F.stage:GetFrameLevel() + 40)
    F.close:SetScript("OnClick", function() ns.PetBattleClose() end)
    F.abil = {}
    for i = 1, 3 do
        F.abil[i] = AbilityButton(i)
        F.abil[i]:SetPoint("TOPLEFT", F.stage, "BOTTOMLEFT", (i - 1) * 254, -10)
    end
    F.pass = SmallButton("Pass", 80) F.pass:SetPoint("TOPLEFT", F.abil[1], "BOTTOMLEFT", 0, -8)
    F.pass:SetScript("OnClick", function() ns.PetBattlePick(0) end)
    F.forfeit = SmallButton("Forfeit", 80) F.forfeit:SetPoint("LEFT", F.pass, "RIGHT", 6, 0)
    F.forfeit:SetScript("OnClick", function()
        if not cur then return end
        if cur.st.over then ns.PetBattleAgain() return end
        StaticPopup_Show("UGLYPETS_FORFEIT")
    end)
    F.sound = SmallButton("Sound: on", 96) F.sound:SetPoint("LEFT", F.forfeit, "RIGHT", 6, 0)
    F.sound:SetScript("OnClick", function()
        local o = Opt()
        o.battleSound = (o.battleSound == false) and true or false
        F.sound:SetText(o.battleSound == false and "Sound: off" or "Sound: on")
        if o.battleSound ~= false then Snd("select") end
    end)
    F.status = F:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    F.status:SetPoint("LEFT", F.sound, "RIGHT", 14, 0)
    F.status:SetPoint("RIGHT", F, "RIGHT", -10, 0) F.status:SetJustifyH("RIGHT")
    F.log = {}
    for i = 1, 3 do
        local fs = F:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", F.pass, "BOTTOMLEFT", 2, -8 - (i - 1) * 14)
        fs:SetPoint("RIGHT", F, "RIGHT", -220, 0) fs:SetJustifyH("LEFT")
        F.log[i] = fs
    end
    F.logo = F:CreateTexture(nil, "ARTWORK")
    F.logo:SetTexture(MEDIA .. "logo")
    F.logo:SetSize(184, 92)
    F.logo:SetPoint("BOTTOMRIGHT", F, "BOTTOMRIGHT", -12, 4)
    BuildResult()
    F:SetScript("OnHide", function() StopAnims() end)
    F:Hide()
end

local function Log(text)
    if not (F and cur) then return end
    cur.lines = cur.lines or {}
    table.insert(cur.lines, 1, text)
    for i = 1, 3 do F.log[i]:SetText(cur.lines[i] or "") F.log[i]:SetAlpha(i == 1 and 1 or 0.6) end
end

-- my pet on the left facing right, theirs on the right facing left
local function ScreenSlot(side) return side == cur.mySide and 1 or 2 end

---------------------------------------------------------------------------
-- pet sprites
---------------------------------------------------------------------------
local function PlaceSprite(slot, dx, dy)
    local s = F.sprites[slot]
    s.x, s.y = s.homeX + (dx or 0), s.homeY + (dy or 0)
    s:ClearAllPoints()
    s:SetPoint("BOTTOM", F.stage, "BOTTOMLEFT", s.x, s.y)
    local sh = F.shadows[slot]
    local lift = math.max(0, dy or 0)
    sh:ClearAllPoints()
    sh:SetPoint("CENTER", F.stage, "BOTTOMLEFT", s.x, GROUND + 4)
    sh:SetSize(s.size * 0.62 * (1 - math.min(0.5, lift / 200)), s.size * 0.16)
end
local function PetCenter(slot)
    local s = F.sprites[slot]
    return s.x, s.y + s.size * 0.42
end
-- one 128px cell of the sheet; rotation is done in texture space so only this cell is used
-- (Texture:SetRotation would reset the coords to the whole sheet)
local function FrameWalk(slot, frame)       -- frame 0..7 from the walk sheet, or nil for the idle pose
    local s = F.sprites[slot]
    local tw, th, y0
    if frame and s.walk then
        if s.cur ~= s.walk then s:SetTexture(s.walk) s.cur = s.walk end
        tw, th, y0 = 2048, 1024, (frame % 8) * 128
    else
        if s.cur ~= s.idle then s:SetTexture(s.idle) s.cur = s.idle end
        tw, th, y0 = 2048, 128, 0
        frame = nil
    end
    s.frame = frame
    local x0 = s.col * 128
    local a = s.rot or 0
    if a == 0 then
        s:SetTexCoord((x0 + 0.5) / tw, (x0 + 127.5) / tw, (y0 + 0.5) / th, (y0 + 127.5) / th)
        return
    end
    local cx, cy, c, sn = x0 + 64, y0 + 64, math.cos(a), math.sin(a)
    local function T(dx, dy) return (cx + dx * c - dy * sn) / tw, (cy + dx * sn + dy * c) / th end
    local ulx, uly = T(-63.5, -63.5)
    local llx, lly = T(-63.5, 63.5)
    local urx, ury = T(63.5, -63.5)
    local lrx, lry = T(63.5, 63.5)
    s:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end
local function SpriteRot(slot, a)
    local s = F.sprites[slot]
    s.rot = a
    FrameWalk(slot, s.frame)
end

local function SetSprite(slot, key)
    local s = F.sprites[slot]
    local def = PetArt(key) or { idle = "Interface\\AddOns\\UglyUI_Pets\\media\\uggo_wow_idle" }
    s.idle, s.walk = def.idle, def.walk
    s.col = slot == 1 and 12 or 4
    s.size = math.min(def.boss and 300 or 240, 170 * (def.height or 1) * (def.cellScale or 1.2))
    s:SetSize(s.size, s.size)
    s.homeX = SLOT_X[slot]
    s.homeY = GROUND - s.size * (def.feet or 0.1)
    s.rot, s.cur = 0, nil
    FrameWalk(slot, nil)
    PlaceSprite(slot, 0, 0)
    s:SetVertexColor(1, 1, 1) s:SetAlpha(1) s:Show() F.shadows[slot]:Show()
    s.busy, s.down = nil, nil
end

-- idle breathing so the pets don't look frozen
local function Breathe()
    if not F or not F:IsShown() then return end
    local t = GetTime()
    for i = 1, 2 do
        local s = F.sprites[i]
        if s.size and not s.busy and not s.down then
            local k = math.sin(t * 2.2 + i * 1.7) * 0.018
            s:SetSize(s.size * (1 - k * 0.5), s.size * (1 + k))
        end
    end
end

local function Flash(slot, r, g, b, dur)
    local s = F.sprites[slot]
    s:SetVertexColor(r, g, b)
    Anim(dur or 0.25, function(k) s:SetVertexColor(r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k) end,
        function() if not s.ghost then s:SetVertexColor(1, 1, 1) else s:SetVertexColor(0.75, 0.6, 1) end end)
end

local function Knock(slot, dist, dur)          -- recoil away from the hit
    local s = F.sprites[slot]
    local dir = slot == 1 and -1 or 1
    s.busy = true
    Anim(dur or 0.32, function(k)
        local off = (k < 0.25 and EaseOut(k / 0.25) or (1 - EaseIn((k - 0.25) / 0.75))) * dist * dir
        PlaceSprite(slot, off + (math.random() * 2 - 1) * 3 * (1 - k), 0)
    end, function() PlaceSprite(slot, 0, 0) s.busy = nil end)
end

-- the attacker's move; returns the seconds until the first hit should land
local function Move(slot, look, hits)
    local s = F.sprites[slot]
    local foe = 3 - slot
    local dir = slot == 1 and 1 or -1
    local gap = math.abs(SLOT_X[2] - SLOT_X[1]) - (s.size + F.sprites[foe].size) * 0.3
    local m = look.move
    s.busy = true
    if m == "melee" or m == "leap" or m == "slide" or m == "multi" then
        local out = look.fast and 0.18 or (m == "leap" and 0.34 or 0.26)
        local back = 0.3
        local hold = 0.12 + (m == "multi" and 0.3 * math.max(0, (hits or 1) - 1) or 0)
        local lift = m == "leap" and 70 or 0
        local low = m == "slide" and -6 or 0
        if m == "slide" then SpriteRot(slot, dir * -1.2) end
        Anim(out + hold + back, function(k, t)
            local p
            if t < out then p = EaseIn(t / out)
            elseif t < out + hold then p = 1
            else p = 1 - EaseOut((t - out - hold) / back) end
            local y = lift * math.sin(math.min(1, t / out) * math.pi) + low * p
            PlaceSprite(slot, dir * gap * p, (t < out) and y or 0)
            if m ~= "slide" then FrameWalk(slot, math.floor(t * 18)) end
        end, function()
            s.rot = 0 FrameWalk(slot, nil) PlaceSprite(slot, 0, 0) s.busy = nil
        end)
        Snd(look.snd)
        if look.shake then C_Timer.After(out, function() Shake(10, 0.45) end) end
        return out
    elseif m == "proj" then
        local sx, sy = PetCenter(slot)
        local tx, ty = PetCenter(foe)
        local fly = look.slow and 0.6 or 0.4
        -- wind-up: lean back, then forward
        Anim(0.4, function(k)
            local off = k < 0.4 and -10 * (k / 0.4) or -10 + 22 * math.min(1, (k - 0.4) / 0.2) * (1 - math.max(0, (k - 0.6) / 0.4))
            PlaceSprite(slot, dir * off, 0)
        end, function() PlaceSprite(slot, 0, 0) s.busy = nil end)
        local t = GetFx(look.fx, look.blend)
        local r, g, b = unpack(look.col)
        t:SetVertexColor(r, g, b)
        local size = (look.fx == "flame" or look.fx == "ghost") and 70 or (look.fx == "cloud" and 90 or 56)
        local trail = (look.fx == "orb" or look.fx == "bubble") and GetFx("glow", "ADD") or nil
        if trail then trail:SetVertexColor(r, g, b) end
        Anim(fly, function(k)
            local x = sx + (tx - sx) * k
            local y = sy + (ty - sy) * k + (look.arc or 12) * math.sin(k * math.pi) + (look.wobble and math.sin(k * 18) * 8 or 0)
            local grow = 0.6 + 0.4 * math.min(1, k * 3)
            At(t, x, y, size * grow)
            if look.spin then t:SetRotation(-dir * k * 9) end
            if look.fx == "flame" then t:SetRotation(dir * -1.4) end
            if trail then At(trail, x - dir * 18, y, size * 1.4) trail:SetAlpha(0.6) end
        end, function() FreeFx(t) if trail then FreeFx(trail) end end, 0.16)
        Snd(look.snd)
        return 0.16 + fly
    elseif m == "beam" then
        local sx, sy = PetCenter(slot)
        local tx, ty = PetCenter(foe)
        local charge = GetFx("glow", "ADD")
        local r, g, b = unpack(look.col)
        charge:SetVertexColor(r, g, b)
        Anim(0.28, function(k) At(charge, sx + dir * s.size * 0.2, sy, 30 + 70 * k) charge:SetAlpha(0.4 + 0.6 * k) end, function() FreeFx(charge) end)
        local beam = GetFx("beam", "ADD")
        beam:SetVertexColor(r, g, b)
        local x0 = sx + dir * s.size * 0.2
        local reach = look.short and 1 or 1
        Anim(0.45, function(k)
            local grow = math.min(1, k / 0.25)
            local x1 = x0 + (tx - x0) * grow * reach
            local len = math.abs(x1 - x0)
            beam:ClearAllPoints()
            beam:SetPoint("CENTER", F.stage, "BOTTOMLEFT", (x0 + x1) / 2, sy + (ty - sy) * 0.5 * grow)
            beam:SetSize(math.max(2, len), (look.short and 18 or 40) * (1 - 0.6 * math.max(0, (k - 0.6) / 0.4)))
            beam:SetAlpha(k < 0.7 and 1 or 1 - (k - 0.7) / 0.3)
            if dir < 0 then beam:SetTexCoord(1, 0, 0, 1) end
        end, function() FreeFx(beam) end, 0.25)
        Anim(0.7, function() PlaceSprite(slot, -dir * 6, 0) end, function() PlaceSprite(slot, 0, 0) s.busy = nil end)
        Snd(look.snd)
        return 0.25 + 0.12
    else  -- self
        local cx, cy = PetCenter(slot)
        local r, g, b = unpack(look.col)
        Anim(0.5, function(k) PlaceSprite(slot, 0, 14 * math.sin(k * math.pi)) end, function() PlaceSprite(slot, 0, 0) s.busy = nil end)
        local rings = look.rings or (look.ring and 1 or 0)
        for i = 1, rings do
            local ring = GetFx("ring", "ADD")
            ring:SetVertexColor(r, g, b)
            Anim(0.55, function(k) At(ring, cx, cy, 40 + 260 * EaseOut(k)) ring:SetAlpha(1 - k) end, function() FreeFx(ring) end, (i - 1) * 0.16)
        end
        if look.fx and look.fx ~= "ring" then
            local f = GetFx(look.fx)
            f:SetVertexColor(r, g, b)
            Anim(0.8, function(k) At(f, cx, cy + 50 * k, s.size * (0.7 + 0.3 * k)) f:SetAlpha(k < 0.6 and 1 or 1 - (k - 0.6) / 0.4) end, function() FreeFx(f) end)
        end
        local glow = GetFx("glow", "ADD")
        glow:SetVertexColor(r, g, b)
        Anim(0.6, function(k) At(glow, cx, cy, s.size * 1.3) glow:SetAlpha(0.8 * math.sin(k * math.pi)) end, function() FreeFx(glow) end)
        if look.hide then Anim(0.6, function(k) s:SetAlpha(1 - 0.6 * math.sin(k * math.pi)) end, function() s:SetAlpha(1) end) end
        if look.shake then Shake(7, 0.6) end
        Snd(look.snd)
        return 0.45
    end
end

local function Jab(slot, look)        -- extra hits of a multi-hit move
    local s = F.sprites[slot]
    local dir = slot == 1 and 1 or -1
    local gap = math.abs(SLOT_X[2] - SLOT_X[1]) - (s.size + F.sprites[3 - slot].size) * 0.3
    s.busy = true
    Anim(0.24, function(k) PlaceSprite(slot, dir * gap * (0.85 + 0.15 * math.sin(k * math.pi)), 0) FrameWalk(slot, math.floor(k * 8)) end)
    Snd(look.snd)
end

local function Impact(slot, look, big, crit)
    local x, y = PetCenter(slot)
    local name = look.hit or "burst"
    local t = GetFx(name)
    local r, g, b = unpack(look.col)
    if name == "pow" or name == "flame" then r, g, b = 1, 1, 1 end
    t:SetVertexColor(r, g, b)
    local size = (big or crit) and 170 or 130
    local rot = (math.random() - 0.5) * 0.8
    Anim(0.4, function(k)
        local s = k < 0.3 and (0.5 + 0.7 * (k / 0.3)) or 1.2
        At(t, x + (math.random() - 0.5) * 4, y, size * s)
        t:SetRotation(rot)
        t:SetAlpha(k < 0.5 and 1 or 1 - (k - 0.5) / 0.5)
    end, function() FreeFx(t) end)
    if name ~= "burst" then
        local b2 = GetFx("burst", "ADD")
        b2:SetVertexColor(r, g, b)
        Anim(0.22, function(k) At(b2, x, y, 90 + 80 * k) b2:SetAlpha(0.8 * (1 - k)) end, function() FreeFx(b2) end)
    end
end

-- what sits on each pet (shield bubble, stun stars...) and the effects list under the health bar
local AURA_NAMES = { dot = "lingering", hot = "healing", stun = "stunned", dodge = "dodgy", dmgUp = "fired up", dmgDown = "weakened",
                     accDown = "blinded", vuln = "exposed", shield = "shielded" }
local function AuraVisual(slot, kind, on, sleep)
    local key = (kind == "stun" and sleep) and "sleep" or kind
    local L = AURA_LOOK[key]
    if not (L and L.fx) then return end
    local s = F.sprites[slot]
    local tex = L.over and F.over[slot] or (L.under and F.under[slot] or F.on[slot])
    if not on then
        if tex.kind == key or (kind == "stun" and (tex.kind == "stun" or tex.kind == "sleep")) then tex:Hide() tex.kind = nil end
        return
    end
    tex.kind = key
    tex:SetTexture(FX .. L.fx)
    tex:SetRotation(0)
    tex:SetBlendMode(ADD[L.fx] and "ADD" or "BLEND")
    tex:SetVertexColor(L.col[1], L.col[2], L.col[3])
    tex:SetAlpha(L.a or 1)
    tex:Show()
end
local function AuraTick()
    if not (F and cur) then return end
    local t = GetTime()
    for slot = 1, 2 do
        local s = F.sprites[slot]
        if s.size then
            local cx, cy = s.x or s.homeX, (s.y or s.homeY)
            for _, tex in ipairs({ F.on[slot], F.under[slot], F.over[slot] }) do
                if tex:IsShown() then
                    if tex == F.over[slot] then
                        tex:ClearAllPoints() tex:SetPoint("CENTER", F.stage, "BOTTOMLEFT", cx, cy + s.size * 0.86 + math.sin(t * 3) * 3)
                        tex:SetSize(s.size * 0.55, s.size * 0.55)
                        tex:SetRotation(tex.kind == "stun" and t * 2.5 or math.sin(t * 2) * 0.15)
                    elseif tex == F.under[slot] then
                        tex:ClearAllPoints() tex:SetPoint("CENTER", F.stage, "BOTTOMLEFT", cx, cy + s.size * 0.4)
                        tex:SetSize(s.size * 1.25, s.size * 1.25)
                        tex:SetAlpha((AURA_LOOK[tex.kind] and AURA_LOOK[tex.kind].a or 0.5) * (0.75 + 0.25 * math.sin(t * 4)))
                    else
                        tex:ClearAllPoints() tex:SetPoint("CENTER", F.stage, "BOTTOMLEFT", cx, cy + s.size * 0.42)
                        tex:SetSize(s.size * 0.95, s.size * 0.95)
                        if tex.kind == "hot" then tex:SetRotation(t * 0.6) end
                    end
                end
            end
        end
    end
end

local function SyncAuras()
    if not (F and cur) then return end
    for side = 1, 2 do
        local slot = ScreenSlot(side)
        local p = cur.st.pets[side]
        local have = {}
        for _, a in ipairs(p.auras) do if a.turns > 0 then have[(a.kind == "stun" and a.sleep) and "sleep" or a.kind] = true end end
        for _, tex in ipairs({ F.on[slot], F.under[slot], F.over[slot] }) do
            if tex.kind and not have[tex.kind] then tex:Hide() tex.kind = nil end
        end
        for _, a in ipairs(p.auras) do if a.turns > 0 then AuraVisual(slot, a.kind, true, a.sleep) end end
        local list = {}
        for _, a in ipairs(p.auras) do
            if a.turns > 0 then
                local n = AURA_NAMES[a.kind] or a.kind
                list[#list + 1] = a.kind == "stun" and (a.sleep and "asleep" or n) or (n .. " " .. a.turns)
            end
        end
        if p.undead then list[#list + 1] = "|cffb090ffwon't stay down|r" end
        F.bars[slot].auras:SetText(table.concat(list, "  "))
    end
end

---------------------------------------------------------------------------
-- refresh buttons, bars, status
---------------------------------------------------------------------------
local function Refresh()
    if not (F and cur) then return end
    local st = cur.st
    for side = 1, 2 do
        local p = st.pets[side]
        local bar = F.bars[ScreenSlot(side)]
        if not cur.playing then cur.hpShow[side] = p.hp end
        bar:Set(cur.hpShow[side], p.maxhp)
        bar.name:SetText(side == cur.mySide and ("Your " .. PetName(p.key)) or (("%s's %s"):format(cur.oppName or "Computer", PetName(p.key))))
        bar.fam:SetText(Fam(p.fam))
    end
    local needPick = st.needSwap[cur.mySide] and not cur.playing and not st.over
    local me = (needPick and cur.repl and st.teams[cur.mySide][cur.repl]) or st.pets[cur.mySide]
    local foe = st.pets[3 - cur.mySide]
    local busy = cur.playing or st.over or (cur.picks[st.round] and cur.picks[st.round][cur.mySide] ~= nil) or (needPick and not cur.repl)
    -- team portraits
    for side = 1, 2 do
        local slot = ScreenSlot(side)
        local team = st.teams[side]
        for i = 1, 3 do
            local b, p = F.team[slot][i], team[i]
            if p and #team > 1 then
                local art = PetArt(p.key)
                if art then
                    b.pic:SetTexture(art.idle)
                    b.pic:SetTexCoord(8 / ANG + 12 / 2048, 9 / ANG - 12 / 2048, 8 / 128, 1 - 4 / 128)
                end
                local hp = (i == st.active[side] and cur.playing) and cur.hpShow[side] or p.hp
                local f = math.max(0, hp / p.maxhp)
                b.hp:SetWidth(math.max(1, 40 * f))
                b.hp:SetColorTexture(f > 0.5 and 0.2 or 0.9, f > 0.25 and 0.85 or 0.2, 0.2)
                b.pic:SetDesaturated(not p.alive) b.x:SetShown(not p.alive)
                local active = (i == st.active[side])
                local pickMe = side == cur.mySide and needPick and p.alive and i ~= st.active[side]
                local chosen = side == cur.mySide and needPick and cur.repl == i
                if b.SetBackdropBorderColor then
                    if chosen then b:SetBackdropBorderColor(1, 0.85, 0.2, 1)
                    elseif active and not needPick then b:SetBackdropBorderColor(0.55, 0.9, 0.4, 1)
                    else b:SetBackdropBorderColor(0.25, 0.25, 0.3, 1) end
                end
                b.glow:SetShown(pickMe and not cur.repl)
                b.glow:SetAlpha(0.35 + 0.25 * math.sin(GetTime() * 5))
                b:SetAlpha((active or pickMe or chosen or not p.alive) and 1 or 0.85)
                b:Show()
            else b:Hide() end
        end
    end
    for i = 1, 3 do
        local ab = me.d.abilities[i]
        local b = F.abil[i]
        local r, g, bl = FamRGB(ab.type)
        b.strip:SetColorTexture(r, g, bl, 1)
        b.label:SetText(ab.name)
        local info
        if ab.base then
            local d, mult = E.Damage(me, foe, ab.base, ab.type)
            info = ("~%d%s"):format(d, (ab.hits or 1) > 1 and (" x" .. ab.hits) or "")
            if mult > 1 then info = info .. "  |cff66ff66strong|r" elseif mult < 1 then info = info .. "  |cffff7777weak|r" end
            if (ab.acc or 100) < 100 then info = info .. ("  %d%%"):format(ab.acc) end
        else info = "|cff99ccffself|r" end
        b.info:SetText(Fam(ab.type) .. "   " .. info)
        local cd = me.cd[i] > 0 and me.cd[i] or 0
        b.cd:SetText(cd > 0 and cd or "") b.cdShade:SetShown(cd > 0)
        local usable = not busy and E.Usable(st, cur.mySide, i, me)
        b:SetEnabled(usable)
        b:SetAlpha(usable and 1 or (cd > 0 and 1 or 0.6))
        if b.SetBackdropBorderColor then b:SetBackdropBorderColor(usable and r or 0.25, usable and g or 0.25, usable and bl or 0.3, 1) end
    end
    F.pass:SetEnabled(not busy)
    F.forfeit:SetText("Forfeit")
    F.forfeit:SetShown(not st.over)          -- when it's over, the result screen has Again / Close
    F.forfeit:SetEnabled(not cur.playing)
    F.sound:SetText(Opt().battleSound == false and "Sound: off" or "Sound: on")
    F.round:SetText(st.over and "" or ("Round %d"):format(st.round))
    if st.over then
        local w = st.winner
        F.status:SetText(w == cur.mySide and "|cff66ff66You win!|r" or w == 0 and "Draw!" or "|cffff5555You lose.|r")
    elseif cur.playing then F.status:SetText("")
    elseif needPick and not cur.repl then F.status:SetText("|cffffd100Pick your next pet!|r")
    elseif busy then F.status:SetText("Waiting for " .. (cur.oppName or "the computer") .. "...")
    else F.status:SetText("|cffffd100Your move!|r") end
end

function ns.PetBattleTeamTip(b)
    if not cur then return end
    local side = b.screen == 1 and cur.mySide or (3 - cur.mySide)
    local p = cur.st.teams[side][b.slotIndex]
    if not p then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(PetName(p.key), 1, 1, 1)
    GameTooltip:AddLine(Fam(p.fam) .. ("   %d / %d"):format(p.hp, p.maxhp))
    if not p.alive then GameTooltip:AddLine("Knocked out", 1, 0.3, 0.3)
    elseif b.screen == 1 and b.slotIndex ~= cur.st.active[side] then
        GameTooltip:AddLine(cur.st.needSwap[side] and "Click to send this pet in next." or "Click to swap in (uses your turn).", 0.6, 0.9, 1)
    end
    for _, ab in ipairs(p.d.abilities) do GameTooltip:AddLine("  " .. ab.name, 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(B.PASSIVE[p.fam], 0.6, 0.8, 1, true)
    GameTooltip:Show()
end

function ns.PetBattleTip(btn, i)
    if not cur then return end
    local st = cur.st
    local me, foe = st.pets[cur.mySide], st.pets[3 - cur.mySide]
    if st.needSwap[cur.mySide] and cur.repl and st.teams[cur.mySide][cur.repl] then me = st.teams[cur.mySide][cur.repl] end
    local ab = me.d.abilities[i]
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:AddLine(ab.name, 1, 1, 1)
    GameTooltip:AddLine(Fam(ab.type) .. (ab.cd and ab.cd > 0 and ("   cooldown %d rounds"):format(ab.cd) or ""))
    if ab.base then
        local d, mult = E.Damage(me, foe, ab.base, ab.type)
        local tag = mult > 1 and " |cff66ff66(strong!)|r" or mult < 1 and " |cffff6666(weak)|r" or ""
        GameTooltip:AddLine(("About %d damage%s%s, %d%% to hit"):format(d, (ab.hits or 1) > 1 and (" x" .. ab.hits) or "", tag, ab.acc or 100), 1, 0.82, 0)
    end
    GameTooltip:AddLine(ab.desc, 0.9, 0.9, 0.9, true)
    local s, w = E.Matchup(ab.type)
    GameTooltip:AddLine(("Strong vs %s, weak vs %s"):format(Fam(s), Fam(w)), 0.7, 0.7, 0.7)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(PetName(me.key) .. " (" .. Fam(me.fam) .. "): " .. B.PASSIVE[me.fam], 0.6, 0.8, 1, true)
    GameTooltip:AddLine(PetName(foe.key) .. " (" .. Fam(foe.fam) .. "): " .. B.PASSIVE[foe.fam], 1, 0.7, 0.6, true)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- result screen
---------------------------------------------------------------------------
local STAT_ROWS = {
    { "dealt", "Damage dealt" }, { "taken", "Damage taken" }, { "healed", "Healing" }, { "best", "Biggest hit" },
    { "crits", "Critical hits" }, { "dodges", "Dodges" }, { "misses", "Misses" },
}
function BuildResult()
    local R = CreateFrame("Frame", nil, F)
    R:SetAllPoints(F.stage)
    R:SetFrameLevel(F.stage:GetFrameLevel() + 30)
    R:EnableMouse(true)
    R.bg = R:CreateTexture(nil, "BACKGROUND") R.bg:SetAllPoints() R.bg:SetColorTexture(0, 0, 0, 0.78)
    R.glow = R:CreateTexture(nil, "BORDER") R.glow:SetTexture(FX .. "glow") R.glow:SetBlendMode("ADD")
    R.glow:SetPoint("CENTER", R, "TOP", 0, -60) R.glow:SetSize(520, 200)
    R.title = R:CreateFontString(nil, "OVERLAY", "UglyPetsBigFont") R.title:SetPoint("TOP", 0, -26)
    R.sub = R:CreateFontString(nil, "OVERLAY", "UglyPetsMidFont") R.sub:SetPoint("TOP", R.title, "BOTTOM", 0, -6)
    R.pet = R:CreateTexture(nil, "ARTWORK") R.pet:SetSize(150, 150) R.pet:SetPoint("BOTTOMLEFT", 26, 40)
    R.petName = R:CreateFontString(nil, "OVERLAY", "GameFontNormal") R.petName:SetPoint("TOP", R.pet, "BOTTOM", 0, 2)
    R.hdrMe = R:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    R.hdrThem = R:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local x0, colW = 230, 130
    R.hdrMe:SetPoint("TOPRIGHT", R, "TOPLEFT", x0 + 160 + colW, -118)
    R.hdrThem:SetPoint("TOPRIGHT", R, "TOPLEFT", x0 + 160 + colW * 2, -118)
    R.rows = {}
    for i, row in ipairs(STAT_ROWS) do
        local y = -144 - (i - 1) * 22
        local l = R:CreateFontString(nil, "OVERLAY", "GameFontHighlight") l:SetPoint("TOPLEFT", R, "TOPLEFT", x0, y) l:SetText(row[2])
        local a = R:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge") a:SetPoint("TOPRIGHT", R, "TOPLEFT", x0 + 160 + colW, y + 2)
        local b = R:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge") b:SetPoint("TOPRIGHT", R, "TOPLEFT", x0 + 160 + colW * 2, y + 2)
        R.rows[i] = { l, a, b }
    end
    R.line = R:CreateTexture(nil, "ARTWORK") R.line:SetColorTexture(1, 1, 1, 0.2)
    R.line:SetPoint("TOPLEFT", R, "TOPLEFT", x0, -138) R.line:SetSize(160 + colW * 2, 1)
    R.record = R:CreateFontString(nil, "OVERLAY", "UglyPetsMidFont") R.record:SetPoint("BOTTOMRIGHT", -24, 18) R.record:SetJustifyH("RIGHT")
    R.again = CreateFrame("Button", nil, R, "UIPanelButtonTemplate") R.again:SetSize(120, 28) R.again:SetPoint("TOPRIGHT", R, "TOPRIGHT", -24, -16)
    R.again:SetScript("OnClick", function() ns.PetBattleAgain() end)
    R.closeBtn = CreateFrame("Button", nil, R, "UIPanelButtonTemplate") R.closeBtn:SetSize(120, 28) R.closeBtn:SetPoint("TOP", R.again, "BOTTOM", 0, -6)
    R.closeBtn:SetText("Close") R.closeBtn:SetScript("OnClick", function() ns.PetBattleClose() end)
    R:Hide()
    F.result = R
end

local function Confetti(r, g, b)
    for i = 1, 26 do
        local t = GetFx(i % 3 == 0 and "sparkle" or "glow", "ADD", "OVERLAY")
        t:SetDrawLayer("OVERLAY", 7)
        local cr = math.random() < 0.5 and 1 or r
        t:SetVertexColor(cr, math.random() < 0.5 and 0.9 or g, math.random() < 0.3 and 0.4 or b)
        local x0, sway, spd, sz = math.random(20, AW - 20), math.random(10, 40), 0.9 + math.random() * 0.8, math.random(10, 24)
        Anim(spd + 0.6, function(k) At(t, x0 + math.sin(k * 9 + i) * sway, AH + 20 - (AH + 60) * k, sz) t:SetRotation(k * 6) end, function() FreeFx(t) end, i * 0.05)
    end
end

local function ShowResult(winner, why)
    if not (F and cur) then return end
    local R = F.result
    local me = cur.mySide
    local won, draw = winner == me, winner == 0
    local o = Opt()
    if not cur.recorded then
        cur.recorded = true
        if cur.mode == "pvp" then
            o.battleWins = (o.battleWins or 0) + (won and 1 or 0)
            o.battleLosses = (o.battleLosses or 0) + ((not won and not draw) and 1 or 0)
            ns.P(("Pet battle vs %s: %s (record %d-%d)"):format(cur.oppName or "?", won and "you won" or draw and "draw" or "you lost",
                o.battleWins, o.battleLosses))
        elseif cur.boss then
            o.bossWins = type(o.bossWins) == "table" and o.bossWins or {}
            o.bossLosses = type(o.bossLosses) == "table" and o.bossLosses or {}
            o.bossWins[cur.boss] = (o.bossWins[cur.boss] or 0) + (won and 1 or 0)
            o.bossLosses[cur.boss] = (o.bossLosses[cur.boss] or 0) + ((not won and not draw) and 1 or 0)
        else
            o.practiceWins = (o.practiceWins or 0) + (won and 1 or 0)
            o.practiceLosses = (o.practiceLosses or 0) + ((not won and not draw) and 1 or 0)
        end
    end
    local st = cur.st
    if won then
        R.title:SetText("VICTORY!") R.title:SetTextColor(1, 0.85, 0.2) R.glow:SetVertexColor(1, 0.75, 0.2)
        Snd("victory") Confetti(1, 0.85, 0.3)
    elseif draw then
        R.title:SetText("DRAW") R.title:SetTextColor(0.85, 0.85, 0.9) R.glow:SetVertexColor(0.6, 0.6, 0.7)
        Snd("defeat")
    else
        R.title:SetText("DEFEAT") R.title:SetTextColor(1, 0.3, 0.25) R.glow:SetVertexColor(0.8, 0.15, 0.1)
        Snd("defeat")
    end
    local mine, theirs = st.pets[me], st.pets[3 - me]
    local opp = cur.oppName or "the computer"
    local sub
    if why == "forfeit-me" then sub = "You forfeited."
    elseif why == "forfeit-them" then sub = opp .. " forfeited."
    elseif why == "timeout" then sub = opp .. " stopped answering."
    elseif cur.boss and won then sub = ("You beat %s in %d rounds!"):format(PetName(cur.boss), math.max(1, st.round - 1))
    elseif cur.boss and not draw then sub = ("%s was too much this time (%d rounds)"):format(PetName(cur.boss), math.max(1, st.round - 1))
    elseif #st.teams[me] > 1 or #st.teams[3 - me] > 1 then
        local rounds = math.max(1, st.round - 1)
        if won then sub = ("Your team beat %s's team in %d rounds"):format(opp, rounds)
        elseif draw then sub = ("Nobody came out on top after %d rounds"):format(rounds)
        else sub = ("%s's team beat yours in %d rounds"):format(opp, rounds) end
    elseif won then sub = ("Your %s beat %s's %s in %d rounds"):format(PetName(mine.key), opp, PetName(theirs.key), math.max(1, st.round - 1))
    elseif draw then sub = ("Nobody came out on top after %d rounds"):format(math.max(1, st.round - 1))
    else sub = ("%s's %s beat your %s in %d rounds"):format(opp, PetName(theirs.key), PetName(mine.key), math.max(1, st.round - 1)) end
    R.sub:SetText((sub:gsub("^%l", string.upper)))
    local champ = (won or draw) and mine or theirs
    local def = PetArt(champ.key)
    if def then
        R.pet:SetTexture(def.idle)
        local col = 8
        R.pet:SetTexCoord(col / ANG + 0.5 / 2048, (col + 1) / ANG - 0.5 / 2048, 0.5 / 128, 1 - 0.5 / 128)
        R.pet:SetDesaturated(false)
    end
    R.petName:SetText((won or draw) and ("Your " .. PetName(mine.key)) or (PetName(theirs.key) .. " wins"))
    R.hdrMe:SetText("You") R.hdrThem:SetText(cur.oppName or "Computer")
    local S = cur.stats
    for i, row in ipairs(STAT_ROWS) do
        local a, b = S[me][row[1]] or 0, S[3 - me][row[1]] or 0
        R.rows[i][2]:SetText(a) R.rows[i][3]:SetText(b)
        local better = (row[1] == "taken" or row[1] == "misses") and (a < b) or (a > b)
        R.rows[i][2]:SetTextColor(better and 0.5 or 1, 1, better and 0.5 or 1)
        R.rows[i][3]:SetTextColor(1, 1, 1)
    end
    if cur.boss then
        local bw, bl = type(o.bossWins) == "table" and o.bossWins[cur.boss] or 0, type(o.bossLosses) == "table" and o.bossLosses[cur.boss] or 0
        R.record:SetText(("vs %s  |cffffffff%d - %d|r\nPvP record  |cffffffff%d - %d|r"):format(PetName(cur.boss), bw, bl, o.battleWins or 0, o.battleLosses or 0))
    else
        R.record:SetText(("PvP record  |cffffffff%d - %d|r\nPractice  |cffffffff%d - %d|r"):format(o.battleWins or 0, o.battleLosses or 0,
            o.practiceWins or 0, o.practiceLosses or 0))
    end
    R.again:SetText(cur.mode == "practice" and "Again" or "Rematch")
    R:Show() R:SetAlpha(0)
    Anim(0.35, function(k) R:SetAlpha(k) end)
    Anim(10, function(k, t)                       -- the champion bobs
        if not R:IsShown() then return end
        R.pet:ClearAllPoints()
        R.pet:SetPoint("BOTTOMLEFT", 26, 40 + math.abs(math.sin(t * ((won or draw) and 4 or 1.2))) * ((won or draw) and 16 or 3))
    end)
    Refresh()
end

---------------------------------------------------------------------------
-- playing a round's events
---------------------------------------------------------------------------
local function Who(side)
    local owner = side == cur.mySide and "Your" or ((cur.oppName or "Computer") .. "'s")
    return owner .. " " .. PetName(cur.st.pets[side].key)
end
local function Stat(side, k, v) local s = cur.stats[side] s[k] = (s[k] or 0) + (v or 1) end

-- shows one event; returns how long to wait before the next one
local function Show(e, nextE)
    local sl = e.side and ScreenSlot(e.side)
    local x, y
    if sl then x, y = PetCenter(sl) end
    if e.t == "round" then
        if e.round > 1 then Snd("round") end
        F.round:SetText(("Round %d"):format(e.round))
        local h = GetText(toastFont) h.fs:SetText(("Round %d"):format(e.round)) h.fs:SetTextColor(1, 0.82, 0.2)
        Anim(0.9, function(k) h:ClearAllPoints() h:SetPoint("CENTER", F.stage, "TOP", 0, -100) h:SetAlpha(math.sin(k * math.pi)) h:SetScale(1) end, function() FreeText(h) end)
        return 0.55
    elseif e.t == "use" then
        local ab = cur.st.pets[e.side].d.abilities[e.idx]
        local look = Look(e.name, e.typ)
        cur.act = { side = e.side, look = look, hits = 0, multi = (ab and (ab.hits or 1) > 1) or look.move == "multi" }
        Log(("%s uses |cffffffff%s|r!"):format(Who(e.side), e.name))
        local r, g, b = FamRGB(e.typ)
        local h = GetText(toastFont) h.fs:SetText(e.name) h.fs:SetTextColor(r, g, b)
        Anim(1.0, function(k) h:ClearAllPoints() h:SetPoint("CENTER", F.stage, "BOTTOMLEFT", x, y + F.sprites[sl].size * 0.72 + 10 * k) h:SetScale(0.8) h:SetAlpha(k < 0.75 and 1 or (1 - k) * 4) end, function() FreeText(h) end)
        return Move(sl, look, ab and ab.hits or (look.move == "multi" and 2 or 1)) + 0.02
    elseif e.t == "hit" or e.t == "dot" then
        cur.hpShow[e.side] = e.hp or cur.hpShow[e.side]
        Stat(e.side, "taken", e.amt) Stat(3 - e.side, "dealt", e.amt)
        local cs = cur.stats[3 - e.side]
        if e.amt > (cs.best or 0) then cs.best = e.amt end
        local strong, weak = (e.mult or 1) > 1, (e.mult or 1) < 1
        if e.t == "dot" then
            local look = LOOK[e.aura or ""] or { hit = "glow", col = { 0.8, 0.4, 1 } }
            local t = GetFx(look.hit == "flame" and "flame" or (look.hit == "ghost" and "ghost" or "glow"))
            t:SetVertexColor(unpack(look.col))
            Anim(0.6, function(k) At(t, x, y - 20 + 40 * k, 80) t:SetAlpha(1 - k) end, function() FreeFx(t) end)
            Flash(sl, 0.8, 0.5, 1)
            Snd(look.hsnd or "debuff")
            Pop(x, y + 20, "-" .. e.amt, 0.85, 0.55, 1, numFont, { scale = 0.8 })
            Log(("%s takes %d from %s."):format(Who(e.side), e.amt, e.aura or "lingering damage"))
            return 0.5
        end
        local act = cur.act or { look = Look("", e.typ), hits = 0 }
        act.hits = act.hits + 1
        if act.multi and act.hits > 1 and act.side then Jab(ScreenSlot(act.side), act.look) end
        Impact(sl, act.look, act.look.big, e.crit)
        Flash(sl, 1, 0.25, 0.25)
        Knock(sl, e.crit and 26 or (strong and 18 or 12))
        Snd(act.look.hsnd or "hit")
        if strong and not e.crit then Snd("hit_heavy") end
        local r, g, b = 1, 0.92, 0.35
        if e.crit then r, g, b = 1, 0.55, 0.1 elseif strong then r, g, b = 0.45, 1, 0.35 elseif weak then r, g, b = 0.75, 0.75, 0.75 end
        Pop(x + (math.random() - 0.5) * 30, y + 30, "-" .. e.amt, r, g, b, numFont, { scale = e.crit and 1.5 or (weak and 0.8 or 1.05) })
        if e.crit then
            Stat(3 - e.side, "crits")
            Banner("CRITICAL!", 1, 0.6, 0.1, toastFont, 0.9)
            Shake(10, 0.4) ScreenFlash(1, 0.9, 0.6, 0.45) Snd("crit")
        elseif strong then Pop(x, y + 78, "STRONG!", 0.45, 1, 0.35, toastFont, { delay = 0.05, scale = 0.85 }) Shake(4, 0.25)
        elseif weak then Pop(x, y + 78, "weak...", 0.7, 0.7, 0.7, toastFont, { delay = 0.05, scale = 0.7 }) end
        local tag = (e.crit and " |cffff9a1aCritical!|r" or "") .. (strong and " |cff66ff66Strong!|r" or weak and " |cffaaaaaaWeak.|r" or "")
        Log(("%d damage.%s"):format(e.amt, tag))
        return (act.multi and nextE and nextE.t ~= "use" and nextE.t ~= "round") and 0.3 or 0.55
    elseif e.t == "heal" then
        cur.hpShow[e.side] = e.hp or cur.hpShow[e.side]
        Stat(e.side, "healed", e.amt)
        local f = GetFx("plus")
        f:SetVertexColor(0.45, 1, 0.5)
        Anim(0.8, function(k) At(f, x, y + 50 * k, 110) f:SetAlpha(k < 0.6 and 1 or (1 - k) / 0.4) end, function() FreeFx(f) end)
        Flash(sl, 0.55, 1, 0.55, 0.35)
        Pop(x + 30, y + 20, "+" .. e.amt, 0.35, 1, 0.45, numFont, { scale = 0.9 })
        if e.why ~= "passive" and e.why ~= "drain" then Snd("heal") end
        if e.why == "passive" then Log(Who(e.side) .. (" heals %d (Humanoid)."):format(e.amt))
        elseif e.why == "drain" then Log(Who(e.side) .. (" drains %d health."):format(e.amt))
        else Log(Who(e.side) .. (" heals %d."):format(e.amt)) end
        return 0.45
    elseif e.t == "miss" then
        Stat(3 - e.side, "misses")
        Pop(x, y + 60, "MISS", 0.85, 0.85, 0.85, toastFont)
        Snd("miss")
        Log("It missed!")
        return 0.55
    elseif e.t == "dodge" then
        Stat(e.side, "dodges")
        local s = F.sprites[sl]
        local dir = sl == 1 and -1 or 1
        s.busy = true
        Anim(0.4, function(k) PlaceSprite(sl, dir * 40 * math.sin(k * math.pi), 24 * math.sin(k * math.pi)) s:SetAlpha(1 - 0.5 * math.sin(k * math.pi)) end,
            function() PlaceSprite(sl, 0, 0) s:SetAlpha(1) s.busy = nil end)
        Pop(x, y + 60, "DODGE!", 0.55, 0.9, 1, toastFont)
        Snd("dodge")
        Log(Who(e.side) .. " dodged!")
        return 0.55
    elseif e.t == "aura" then
        local sleep
        for _, a in ipairs(cur.st.pets[e.side].auras) do if a.kind == "stun" and a.sleep then sleep = true end end
        AuraVisual(sl, e.kind, true, sleep)
        local L = AURA_LOOK[(e.kind == "stun" and sleep) and "sleep" or e.kind]
        if L then
            local good = (e.kind == "shield" or e.kind == "dmgUp" or e.kind == "hot" or e.kind == "dodge")
            Pop(x, y + 70, L.word, good and 0.5 or 1, good and 1 or 0.55, good and 0.6 or 0.4, toastFont, { scale = 0.8, delay = 0.08 })
            if cur.act and cur.act.look.move ~= "self" then Snd(L.snd) end
        end
        return 0.4
    elseif e.t == "stunned" then
        AuraVisual(sl, "stun", false)
        local s = F.sprites[sl]
        s.busy = true
        Anim(0.6, function(k) SpriteRot(sl, math.sin(k * math.pi * 4) * 0.12) end, function() SpriteRot(sl, 0) s.busy = nil end)
        Pop(x, y + 70, e.sleep and "Zzz..." or "Stunned!", 1, 0.9, 0.4, toastFont, { scale = 0.85 })
        Snd(e.sleep and "sleep" or "stun")
        Log(Who(e.side) .. (e.sleep and " is fast asleep." or " is stunned and can't move."))
        return 0.8
    elseif e.t == "pass" then
        Pop(x, y + 60, "Waits", 0.8, 0.8, 0.8, toastFont, { scale = 0.75 })
        Log(Who(e.side) .. " waits.")
        return 0.55
    elseif e.t == "resist" or e.t == "immune" then
        Pop(x, y + 60, "IMMUNE", 0.75, 0.8, 1, toastFont, { scale = 0.85 })
        Snd("immune")
        if e.t == "resist" then Log(Who(e.side) .. " shrugs it off (" .. e.why .. ").") end
        return 0.45
    elseif e.t == "revive" then
        cur.hpShow[e.side] = e.hp or cur.hpShow[e.side]
        local s = F.sprites[sl]
        s.down = nil SpriteRot(sl, 0) s:SetAlpha(1) s:SetDesaturated(false) PlaceSprite(sl, 0, 0)
        local ring = GetFx("ring", "ADD") ring:SetVertexColor(0.4, 0.8, 1)
        Anim(0.7, function(k) At(ring, x, y, 60 + 240 * k) ring:SetAlpha(1 - k) end, function() FreeFx(ring) end)
        Flash(sl, 0.4, 0.8, 1, 0.6)
        Pop(x, y + 70, "REBOOT!", 0.45, 0.85, 1, toastFont)
        Snd("revive")
        Log(Who(e.side) .. " reboots with 20% health! (Mechanical)")
        return 1.0
    elseif e.t == "undead" then
        cur.hpShow[e.side] = 0
        local s = F.sprites[sl]
        s.ghost = true s:SetVertexColor(0.75, 0.6, 1) s:SetAlpha(0.75)
        Pop(x, y + 70, "WON'T STAY DOWN!", 0.75, 0.6, 1, toastFont, { scale = 0.8 })
        Snd("ghost")
        Log(Who(e.side) .. " refuses to stay down for one more round! (Undead)")
        return 1.0
    elseif e.t == "swap" then
        local s = F.sprites[sl]
        local dir = sl == 1 and -1 or 1
        cur.hpShow[e.side] = e.hp
        s.busy = true
        local key = e.key
        Anim(0.28, function(k) PlaceSprite(sl, dir * 200 * EaseIn(k), 0) s:SetAlpha(1 - k) end, function()
            SetSprite(sl, key)
            s:SetDesaturated(false) s.ghost = nil s.down = nil
            for _, tex in ipairs({ F.on[sl], F.under[sl], F.over[sl] }) do tex:Hide() tex.kind = nil end
            local p = cur.st.teams[e.side][e.to]
            F.bars[sl]:Set(e.hp, p.maxhp, true)
            F.bars[sl].name:SetText(e.side == cur.mySide and ("Your " .. PetName(key)) or (("%s's %s"):format(cur.oppName or "Computer", PetName(key))))
            F.bars[sl].fam:SetText(Fam(p.fam))
            s.busy = true
            Anim(0.4, function(k) PlaceSprite(sl, dir * 200 * (1 - EaseOut(k)), 0) s:SetAlpha(k) FrameWalk(sl, math.floor(k * 10)) end,
                function() FrameWalk(sl, nil) PlaceSprite(sl, 0, 0) s:SetAlpha(1) s.busy = nil end)
        end)
        Snd("swing")
        C_Timer.After(0.3, function() if cur then Pop(SLOT_X[sl], 230, "Go, " .. PetName(key) .. "!", 1, 0.85, 0.3, toastFont, { scale = 0.85 }) end end)
        Log(("%s %s in %s."):format(e.side == cur.mySide and "You" or (cur.oppName or "The computer"), e.forced and "send" or "swap", PetName(key)))
        if e.side ~= cur.mySide and not e.forced then Log((cur.oppName or "The computer") .. " swaps in " .. PetName(key) .. ".") end
        return 0.85
    elseif e.t == "die" then
        local s = F.sprites[sl]
        s.down, s.busy = true, true
        local dir = sl == 1 and 1 or -1
        Anim(0.7, function(k) SpriteRot(sl, dir * 1.4 * EaseOut(k)) PlaceSprite(sl, -dir * 20 * k, -s.size * 0.12 * k) s:SetAlpha(1 - 0.55 * k) end)
        F.sprites[sl]:SetDesaturated(true)
        for _, tex in ipairs({ F.on[sl], F.under[sl], F.over[sl] }) do tex:Hide() tex.kind = nil end
        Banner("K.O.!", 1, 0.25, 0.2, bigFont, 1.1)
        Shake(12, 0.5) ScreenFlash(1, 1, 1, 0.5, 0.35)
        Snd("ko")
        Log(Who(e.side) .. " is defeated.")
        return 1.2
    elseif e.t == "over" then
        local w = e.winner
        Log(w == 0 and "It's a draw!" or (Who(w) .. " wins" .. (e.timeout and " on health left!" or "!")))
        if e.timeout then Banner("TIME!", 1, 0.85, 0.3, bigFont, 1.1) end
        cur.st.over = true
        C_Timer.After(e.timeout and 1.3 or 0.5, function() if cur and cur.st.over and not cur.result then cur.result = true ShowResult(w) end end)
        return 0.5
    end
    return 0
end

local function Play(events)
    cur.playing = true
    Refresh()
    local i = 0
    local token = {}
    cur.playToken = token
    local function Step()
        if not cur or cur.playToken ~= token then return end
        i = i + 1
        local e = events[i]
        if not e then
            cur.playing, cur.act = false, nil
            Refresh() SyncAuras()
            if not cur.st.over then ns.PetBattleTimer() end
            return
        end
        local ok, wait = pcall(Show, e, events[i + 1])
        if not ok then
            if ns.Debug then ns.Debug("pet battle: " .. tostring(wait)) end
            wait = 0.3
        end
        Refresh()
        local nxt = events[i + 1]
        if nxt and nxt.t == "use" and e.t ~= "round" then wait = (wait or 0) + 0.3 end   -- a beat between the two pets' turns
        C_Timer.After(wait or 0, Step)
    end
    Step()
end

local function TryResolve()
    local st = cur.st
    local p = cur.picks[st.round]
    if not p or p[1] == nil or p[2] == nil or cur.playing or cur.intro then return end
    cur.picks[st.round] = nil
    local ev = E.Resolve(st, p[1], p[2])
    Play(ev)
end

function ns.PetBattleTimer()
    if not cur or cur.st.over then return end
    local round = cur.st.round
    cur.timerRound = round
    C_Timer.After(TURN_TIME, function()
        if cur and cur.timerRound == round and cur.st.round == round and not cur.playing and not cur.st.over then
            local p = cur.picks[round]
            if not (p and p[cur.mySide] ~= nil) then Log("Time's up - you pass.") ns.PetBattlePick(0) end
        end
    end)
    if cur.mode == "pvp" then
        C_Timer.After(OPP_TIME, function()
            if cur and cur.st.round == round and not cur.st.over and not cur.playing then
                local p = cur.picks[round]
                if not (p and p[3 - cur.mySide] ~= nil) then
                    cur.st.over, cur.st.winner = true, cur.mySide
                    Log((cur.oppName or "They") .. " stopped answering - you win.")
                    cur.result = true
                    ShowResult(cur.mySide, "timeout")
                end
            end
        end)
    end
end

-- idx: 0 pass, 1-3 ability, 4-6 swap to team slot 1-3
function ns.PetBattlePick(idx)
    if not cur or cur.st.over or cur.playing or cur.intro then return end
    local st = cur.st
    local repl = 0
    local pet = st.pets[cur.mySide]
    if st.needSwap[cur.mySide] then
        if not cur.repl then return end             -- pick who comes in first
        repl, pet = cur.repl, st.teams[cur.mySide][cur.repl]
        if idx >= 4 then return end
    end
    if idx >= 1 and idx <= 3 and not E.Usable(st, cur.mySide, idx, pet) then return end
    if idx >= 4 and not E.CanSwap(st, cur.mySide, idx - 3) then return end
    local r = st.round
    cur.picks[r] = cur.picks[r] or {}
    if cur.picks[r][cur.mySide] ~= nil then return end
    idx = repl * 10 + idx
    cur.repl = nil
    cur.picks[r][cur.mySide] = idx
    Snd("select")
    if cur.mode == "pvp" then
        Send(("BP|%s|%d|%d"):format(cur.id, r, idx), "WHISPER", cur.oppSender)
    else
        cur.picks[r][3 - cur.mySide] = E.AIPick(st, 3 - cur.mySide, cur.ai)
    end
    Refresh()
    TryResolve()
end

function ns.PetBattleSwap(slot)
    if not cur or cur.st.over or cur.playing or cur.intro then return end
    local st = cur.st
    if st.needSwap[cur.mySide] then
        local p = st.teams[cur.mySide][slot]
        if p and p.alive and slot ~= st.active[cur.mySide] then cur.repl = slot Snd("select") Refresh() end
        return
    end
    if E.CanSwap(st, cur.mySide, slot) then ns.PetBattlePick(3 + slot) end
end

-- the opening: both pets slide in, VS, FIGHT!
local function Intro()
    cur.intro = true
    F.result:Hide()
    for slot = 1, 2 do
        local s = F.sprites[slot]
        local from = slot == 1 and -260 or 260
        s.busy = true
        Anim(0.7, function(k) PlaceSprite(slot, from * (1 - EaseOut(k)), 0) FrameWalk(slot, math.floor(k * 14)) end,
            function() FrameWalk(slot, nil) PlaceSprite(slot, 0, 0) s.busy = nil end, 0.1)
    end
    Snd("start")
    local h = GetText(bigFont)
    h.fs:SetText("VS") h.fs:SetTextColor(1, 0.85, 0.25)
    Anim(1.1, function(k)
        local s = k < 0.2 and (3 - 2 * EaseOut(k / 0.2)) or 1
        h:SetScale(s) h:ClearAllPoints() h:SetPoint("CENTER", F.stage, "CENTER", 0, 10 / s)
        h:SetAlpha(k < 0.8 and 1 or (1 - k) * 5)
    end, function() FreeText(h) end, 0.55)
    C_Timer.After(0.6, function() if cur then Shake(8, 0.35) Snd("vs") end end)
    C_Timer.After(1.75, function()
        if not cur then return end
        Banner("FIGHT!", 1, 0.35, 0.2, bigFont, 0.9)
        cur.intro = nil
        Refresh()
        ns.PetBattleTimer()
        TryResolve()
    end)
end

-- on holidays every battle but the bosses' moves to the holiday arena. Looks only: who defends stays the same.
local HM = "Interface\\AddOns\\UglyPets_Pack\\media\\"
local HOLIDAY_ARENA = {
    xmas    = { "The Winter Village", HM .. "arena_holiday_xmas" },
    nye     = { "The Midnight Party", HM .. "arena_holiday_newyear" },
    newyear = { "The Midnight Party", HM .. "arena_holiday_newyear" },
    vday    = { "The Rose Garden", HM .. "arena_holiday_vday" },
    easter  = { "The Egg Meadow", HM .. "arena_holiday_easter" },
    patrick = { "The Rainbow's End", HM .. "arena_holiday_patrick" },
    fools   = { "The Topsy-Turvy Circus", HM .. "arena_holiday_fools" },
    may     = { "The Maypole Green", HM .. "arena_holiday_may" },
    july    = { "The Firework Pier", HM .. "arena_holiday_july" },
    pirate  = { "The Plundered Deck", HM .. "arena_holiday_pirate" },
    halloween = { "The Haunted Patch", HM .. "arena_holiday_halloween" },
    turkey  = { "The Harvest Feast", HM .. "arena_holiday_turkey" },
}

local function Start(mode, keyA, keyB, seed, mySide, opp, boss)
    Build()
    local st = E.New(keyA, keyB, seed)
    if not st then ns.P("That pet can't battle.") return end
    StopAnims()
    cur = { mode = mode, st = st, mySide = mySide, picks = {}, ai = E.NewRng(seed + 99), lines = {}, hpShow = {}, stats = { {}, {} },
            keyA = keyA, keyB = keyB, boss = boss }
    if opp then cur.id, cur.oppSender, cur.oppName = opp.id, opp.sender, opp.name end
    for side = 1, 2 do cur.hpShow[side] = st.pets[side].hp end
    local party = ns.HolidayKey and not st.arena.boss and HOLIDAY_ARENA[ns.HolidayKey("pets") or ""]
    F.arena:SetTexture(party and party[2] or st.arena.arenaTex)
    F.arena:SetTexCoord(0, 1, 0, 1)
    local mineDefends = st.defender == mySide
    F.title:SetText(party and party[1] or st.arena.arena)
    F.sub:SetText(("%s - %s"):format(party and "Holiday arena" or (PetName(st.pets[st.arenaSide].key) .. "'s arena"),
        mineDefends and "you defend and go second" or ((cur.oppName or "the computer") .. " defends and goes second")))
    for side = 1, 2 do
        local slot = ScreenSlot(side)
        SetSprite(slot, st.pets[side].key)
        F.sprites[slot]:SetDesaturated(false)
        F.sprites[slot].ghost = nil
        for _, tex in ipairs({ F.on[slot], F.under[slot], F.over[slot] }) do tex:Hide() tex.kind = nil end
        F.bars[slot]:Set(st.pets[side].hp, st.pets[side].maxhp, true)
        F.bars[slot].auras:SetText("")
    end
    for i = 1, 3 do F.log[i]:SetText("") end
    Log(("%s vs %s!"):format(Who(mySide), Who(3 - mySide)))
    F:Show() F:Raise()
    Refresh()
    Intro()
end

function ns.PetBattleClose()
    if cur and not cur.st.over and cur.mode == "pvp" then StaticPopup_Show("UGLYPETS_FORFEIT") return end
    cur = nil
    if F then F:Hide() end
end

-- practice against a random computer team (foe = nil) or a boss (foe = boss key)
function ns.PetBattleStartPractice(foe)
    if cur and not cur.st.over and cur.mode == "pvp" then ns.P("Finish your battle first.") return end
    local team = MyTeam()
    local enemy
    if foe and B.PETS[foe] and B.PETS[foe].boss then enemy = { foe }
    else
        foe = nil
        local keys = {}
        for k, d in pairs(B.PETS) do if not d.boss and (not ns.PETS_BY_KEY or ns.PETS_BY_KEY[k]) then keys[#keys + 1] = k end end
        table.sort(keys)
        enemy = {}
        while #enemy < math.min(3, #keys) do
            local k = table.remove(keys, Rand(#keys))
            enemy[#enemy + 1] = k
        end
    end
    if ns.PetTeamPickerHide then ns.PetTeamPickerHide() end
    Start("practice", team, enemy, Rand(2147483000), 1, nil, foe)
end
function ns.PetBattlePractice()   -- the Practice button / slash command: pick your team and opponent first
    if ns.PetTeamPicker then ns.PetTeamPicker() else ns.PetBattleStartPractice() end
end

function ns.PetBattleAgain()
    if not cur then return end
    if cur.mode == "practice" then ns.PetBattleStartPractice(cur.boss)
    elseif cur.oppName then
        local who = cur.oppName
        ns.PetBattleChallenge(cur.oppSender or who)
        if F then F.result:Hide() end
    end
end

---------------------------------------------------------------------------
-- team picker: choose up to 3 pets (first = lead), then battle a random computer team or a boss
---------------------------------------------------------------------------
local TP
local function TeamPets()
    local list = {}
    for k, d in pairs(B.PETS) do if not d.boss and (not ns.PETS_BY_KEY or ns.PETS_BY_KEY[k]) then list[#list + 1] = k end end
    table.sort(list, function(a, b) return PetName(a) < PetName(b) end)
    return list
end
local BOSSES = { "milktea", "mechauggo", "kinggloop" }
local BOSS_TIER = { milktea = "|cff66ff66easy|r", mechauggo = "|cffffd100medium|r", kinggloop = "|cffff5555hard|r" }
local function SetPic(tex, key, col)
    local art = PetArt(key)
    if not art then tex:SetTexture(nil) return end
    tex:SetTexture(art.idle)
    col = col or 8
    tex:SetTexCoord(col / ANG + 10 / 2048, (col + 1) / ANG - 10 / 2048, 6 / 128, 1 - 2 / 128)
end
local function TPRefresh()
    if not TP then return end
    local team = MyTeam()
    local inTeam = {}
    for i, k in ipairs(team) do inTeam[k] = i end
    for i = 1, 3 do
        local slot, k = TP.slots[i], team[i]
        if k then SetPic(slot.pic, k) slot.name:SetText(PetName(k)) slot.fam:SetText(Fam(B.PETS[k].fam)) slot.pic:Show()
        else slot.pic:Hide() slot.name:SetText("|cff777777empty|r") slot.fam:SetText("") end
        slot.key = k
    end
    for _, c in ipairs(TP.cards) do
        local n = inTeam[c.key]
        c.badge:SetText(n and n or "")
        if c.SetBackdropBorderColor then
            if n then c:SetBackdropBorderColor(1, 0.85, 0.2, 1) else c:SetBackdropBorderColor(0.25, 0.25, 0.3, 1) end
        end
    end
    local o = Opt()
    for _, b in ipairs(TP.bosses) do
        local w = type(o.bossWins) == "table" and o.bossWins[b.key] or 0
        local l = type(o.bossLosses) == "table" and o.bossLosses[b.key] or 0
        b.rec:SetText(("%s  %d - %d"):format(BOSS_TIER[b.key], w, l))
    end
    TP.random:SetEnabled(#team > 0)
end
local function TPToggle(key)
    local team = MyTeam()
    local o = Opt()
    local cur = E.Team(o.team or "")
    if #cur == 0 then cur = team end
    for i, k in ipairs(cur) do
        if k == key then table.remove(cur, i) o.team = table.concat(cur, ",") TPRefresh() Snd("select") return end
    end
    if #cur >= 3 then table.remove(cur, 3) end
    cur[#cur + 1] = key
    o.team = table.concat(cur, ",")
    Snd("select")
    TPRefresh()
end
local function BuildPicker()
    if TP then return end
    TP = CreateFrame("Frame", "UglyPetTeamPicker", UIParent, "BackdropTemplate")
    TP:SetSize(640, 520)
    TP:SetPoint("CENTER", 0, 40)
    TP:SetFrameStrata("DIALOG") TP:SetToplevel(true)
    TP:SetMovable(true) TP:EnableMouse(true) TP:RegisterForDrag("LeftButton")
    TP:SetScript("OnDragStart", TP.StartMoving) TP:SetScript("OnDragStop", TP.StopMovingOrSizing)
    TP:SetClampedToScreen(true)
    if TP.SetBackdrop then
        TP:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        TP:SetBackdropColor(0.05, 0.05, 0.08, 1) TP:SetBackdropBorderColor(0.55, 0.9, 0.4, 1)
    end
    tinsert(UISpecialFrames, "UglyPetTeamPicker")
    local close = CreateFrame("Button", nil, TP, "UIPanelCloseButton") close:SetPoint("TOPRIGHT", 2, 2)
    TP.logo = TP:CreateTexture(nil, "ARTWORK") TP.logo:SetTexture(MEDIA .. "logo") TP.logo:SetSize(150, 75) TP.logo:SetPoint("TOPLEFT", 10, -4)
    local title = TP:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") title:SetPoint("TOPLEFT", 172, -14) title:SetText("Your battle team")
    local note = TP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    note:SetWidth(440) note:SetJustifyH("LEFT")
    note:SetText("Pick up to 3 pets - the first one leads. Your team is used for practice, bosses and challenges from other players.")
    TP.slots = {}
    for i = 1, 3 do
        local f = CreateFrame("Button", nil, TP, "BackdropTemplate")
        f:SetSize(130, 64)
        f:SetPoint("TOPLEFT", 172 + (i - 1) * 140, -58)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
            f:SetBackdropColor(0.1, 0.1, 0.13, 1) f:SetBackdropBorderColor(0.55, 0.9, 0.4, i == 1 and 1 or 0.4)
        end
        f.pic = f:CreateTexture(nil, "ARTWORK") f.pic:SetSize(56, 56) f.pic:SetPoint("LEFT", 4, 0)
        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal") f.name:SetPoint("TOPLEFT", 62, -12) f.name:SetPoint("RIGHT", -4, 0) f.name:SetJustifyH("LEFT")
        f.fam = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") f.fam:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
        f.tag = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") f.tag:SetPoint("TOPRIGHT", -4, -3) f.tag:SetText(i == 1 and "lead" or i)
        f:SetScript("OnClick", function(self) if self.key then TPToggle(self.key) end end)
        TP.slots[i] = f
    end
    TP.cards = {}
    local list = TeamPets()
    local cols, cw, ch = 5, 120, 64
    for i, k in ipairs(list) do
        local c = CreateFrame("Button", nil, TP, "BackdropTemplate")
        c:SetSize(cw - 6, ch - 6)
        c:SetPoint("TOPLEFT", 20 + ((i - 1) % cols) * cw, -136 - math.floor((i - 1) / cols) * ch)
        if c.SetBackdrop then
            c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
            c:SetBackdropColor(0.1, 0.1, 0.13, 1)
        end
        c.pic = c:CreateTexture(nil, "ARTWORK") c.pic:SetSize(50, 50) c.pic:SetPoint("LEFT", 3, 0) SetPic(c.pic, k)
        c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") c.name:SetPoint("TOPLEFT", 54, -10) c.name:SetPoint("RIGHT", -2, 0)
        c.name:SetJustifyH("LEFT") c.name:SetText(PetName(k))
        c.fam = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") c.fam:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3) c.fam:SetText(Fam(B.PETS[k].fam))
        c.badge = c:CreateFontString(nil, "OVERLAY", "UglyPetsToastFont") c.badge:SetPoint("TOPRIGHT", -4, -2) c.badge:SetTextColor(1, 0.85, 0.2)
        c.hl = c:CreateTexture(nil, "HIGHLIGHT") c.hl:SetAllPoints() c.hl:SetColorTexture(1, 1, 1, 0.07)
        c.key = k
        c:SetScript("OnClick", function(self) TPToggle(self.key) end)
        c:SetScript("OnEnter", function(self)
            local d = B.PETS[self.key]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(PetName(self.key), 1, 1, 1)
            GameTooltip:AddLine(Fam(d.fam) .. ("   %d health, %d power, %d speed"):format(d.hp, d.power, d.speed))
            for _, ab in ipairs(d.abilities) do GameTooltip:AddLine(ab.name .. " |cff999999(" .. ab.type .. ")|r: " .. ab.desc, 0.85, 0.85, 0.85, true) end
            GameTooltip:AddLine(B.PASSIVE[d.fam], 0.6, 0.8, 1, true)
            local s, w = E.Matchup(d.fam)
            GameTooltip:AddLine(("Its family's attacks: strong vs %s, weak vs %s"):format(Fam(s), Fam(w)), 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        TP.cards[#TP.cards + 1] = c
    end
    local rows = math.ceil(#list / cols)
    local y = -136 - rows * ch - 8
    local h = TP:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") h:SetPoint("TOPLEFT", 20, y) h:SetText("Practice")
    TP.random = CreateFrame("Button", nil, TP, "UIPanelButtonTemplate")
    TP.random:SetSize(170, 26) TP.random:SetPoint("TOPLEFT", 20, y - 24) TP.random:SetText("Random computer team")
    TP.random:SetScript("OnClick", function() ns.PetBattleStartPractice() end)
    local hb = TP:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") hb:SetPoint("TOPLEFT", 214, y) hb:SetText("Bosses")
    TP.bosses = {}
    for i, k in ipairs(BOSSES) do
        local b = CreateFrame("Button", nil, TP, "BackdropTemplate")
        b:SetSize(128, 64)
        b:SetPoint("TOPLEFT", 214 + (i - 1) * 136, y - 22)
        if b.SetBackdrop then
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
            b:SetBackdropColor(0.14, 0.06, 0.06, 1) b:SetBackdropBorderColor(0.8, 0.25, 0.2, 1)
        end
        b.pic = b:CreateTexture(nil, "ARTWORK") b.pic:SetSize(56, 56) b.pic:SetPoint("LEFT", 3, 0) SetPic(b.pic, k)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal") b.name:SetPoint("TOPLEFT", 60, -12) b.name:SetPoint("RIGHT", -2, 0)
        b.name:SetJustifyH("LEFT") b.name:SetText(PetName(k))
        b.rec = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") b.rec:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT") b.hl:SetAllPoints() b.hl:SetColorTexture(1, 1, 1, 0.07)
        b.key = k
        b:SetScript("OnClick", function(self) ns.PetBattleStartPractice(self.key) end)
        b:SetScript("OnEnter", function(self)
            local d = B.PETS[self.key]
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(PetName(self.key) .. "  |cffff5555BOSS|r", 1, 1, 1)
            GameTooltip:AddLine(Fam(d.fam) .. ("   %d health"):format(d.hp))
            for _, ab in ipairs(d.abilities) do GameTooltip:AddLine(ab.name .. ": " .. ab.desc, 0.85, 0.85, 0.85, true) end
            GameTooltip:AddLine("Fights alone against your whole team.", 1, 0.7, 0.6, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        TP.bosses[i] = b
    end
    TP:SetHeight(-y + 22 + 64 + 18)
    TP:Hide()
end
function ns.PetTeamPicker()
    BuildPicker()
    if TP:IsShown() then TP:Hide() return end
    TPRefresh()
    TP:Show() TP:Raise()
end
function ns.PetTeamPickerHide() if TP then TP:Hide() end end

-- /upets team, /upets boss <name>
do
    local base = SlashCmdList.UGLYUIPETS
    if base then
        SlashCmdList.UGLYUIPETS = function(msg)
            local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
            cmd = (cmd or ""):lower()
            if cmd == "team" then
                if rest ~= "" then
                    local t = {}
                    for w in rest:gmatch("%S+") do
                        local def = ns.PetsFind and ns.PetsFind(w)
                        if def and B.PETS[def.key] and not B.PETS[def.key].boss then t[#t + 1] = def.key end
                    end
                    if #t > 0 then Opt().team = table.concat(E.Team(t), ",") ns.P("Battle team: " .. TeamNames(MyTeam())) TPRefresh() return end
                end
                ns.PetTeamPicker() return
            elseif cmd == "boss" then
                local q = rest:lower():gsub("[%s%-]", "")
                for _, k in ipairs(BOSSES) do
                    if q ~= "" and (k:find(q, 1, true) or PetName(k):lower():gsub("[%s%-]", ""):find(q, 1, true)) then ns.PetBattleStartPractice(k) return end
                end
                ns.PetTeamPicker() return
            end
            return base(msg)
        end
    end
end

-- keep pets breathing and auras following them
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function() if F and F:IsShown() and cur then Breathe() AuraTick() end end)

---------------------------------------------------------------------------
-- challenges
---------------------------------------------------------------------------
local function NewId() return tostring(Rand(899999) + 100000) end
-- a team from the wire: real pets only, no bosses
local function WireTeam(csv)
    local t = E.Team(csv or "")
    for _, k in ipairs(t) do if B.PETS[k].boss then return {} end end
    return t
end

function ns.PetBattleChallenge(name)
    if cur and not cur.st.over then ns.P("You're already in a pet battle.") return end
    local full = (name and name ~= "") and name or (UnitExists("target") and UnitIsPlayer("target") and GetUnitName("target", true))
    if issecretvalue and full and issecretvalue(full) then full = nil end
    if not full then ns.P("Target a player who runs UglyUI, or /upets battle <name>.") return end
    local who = Ambiguate and Ambiguate(full, "none") or full
    local u = ns.PetsUsers and ns.PetsUsers[who]
    if not u then
        Send("HI|1|" .. MyPet() .. "|w|1", "WHISPER", full)
        ns.P(who .. " hasn't said hi yet (they need UglyUI). Asked them - try again in a few seconds.")
        return
    end
    if not u.pack then ns.P(who .. " needs the Ugly Pets Pack to battle.") return end
    pending = { id = NewId(), nonce = Rand(2000000000), sender = u.sender, name = who, t = GetTime(), team = MyTeam() }
    Send(("BC|%s|%s|%d"):format(pending.id, table.concat(pending.team, ","), pending.nonce), "WHISPER", u.sender)
    ns.P(("Challenged %s to a pet battle with your team (%s)..."):format(who, TeamNames(pending.team)))
    local id = pending.id
    C_Timer.After(40, function()
        if pending and pending.id == id then ns.P(who .. " didn't answer your pet battle.") pending = nil end
    end)
end

StaticPopupDialogs["UGLYPETS_CHALLENGE"] = {
    text = "%s",
    button1 = "Battle!", button2 = "No thanks",
    timeout = 35, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    OnAccept = function()
        local c = incoming
        incoming = nil
        if not c then return end
        local nonce = Rand(2000000000)
        local mine = MyTeam()
        Send(("BA|%s|%s|%d"):format(c.id, table.concat(mine, ","), nonce), "WHISPER", c.sender)
        Start("pvp", c.team, mine, E.Seed(c.nonce, nonce), 2, { id = c.id, sender = c.sender, name = c.name })
    end,
    OnCancel = function(_, _, reason)
        local c = incoming
        incoming = nil
        if c then Send(("BD|%s|%s"):format(c.id, reason == "timeout" and "timeout" or "no"), "WHISPER", c.sender) end
    end,
}
StaticPopupDialogs["UGLYPETS_FORFEIT"] = {
    text = "Forfeit this pet battle?",
    button1 = "Forfeit", button2 = "Keep fighting",
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    OnAccept = function()
        if not cur then return end
        if cur.mode == "pvp" and not cur.st.over then
            Send("BF|" .. cur.id, "WHISPER", cur.oppSender)
            cur.st.over, cur.st.winner = true, 3 - cur.mySide
            cur.playToken, cur.playing, cur.result = nil, false, true
            Log("You forfeit.")
            ShowResult(3 - cur.mySide, "forfeit-me")
            return
        end
        cur = nil
        if F then F:Hide() end
    end,
}

local REASONS = { no = "said no", busy = "is busy", timeout = "didn't answer", nopack = "needs the Ugly Pets Pack", pet = "needs to update the Ugly Pets Pack (1.2 has team battles)" }
function ns.PetsBattleMsg(cmd, f, sender, who)
    local id = f[2]
    if cmd == "BC" then
        if (cur and not cur.st.over) or incoming or pending or (InCombatLockdown and InCombatLockdown()) then
            Send("BD|" .. (id or "") .. "|busy", "WHISPER", sender) return
        end
        local team, nonce = WireTeam(f[3]), tonumber(f[4])
        if #team == 0 or not nonce then Send("BD|" .. (id or "") .. "|pet", "WHISPER", sender) return end
        incoming = { id = id, team = team, nonce = nonce, sender = sender, name = who }
        StaticPopup_Show("UGLYPETS_CHALLENGE", ("%s challenges you to a pet battle!\n\nTheir team: %s\nYour team: %s"):format(who, TeamNames(team), TeamNames(MyTeam())))
    elseif cmd == "BA" then
        if not (pending and pending.id == id) then return end
        local team, nonce = WireTeam(f[3]), tonumber(f[4])
        local p = pending
        pending = nil
        if #team == 0 or not nonce then return end
        Start("pvp", p.team or MyTeam(), team, E.Seed(p.nonce, nonce), 1, { id = id, sender = sender, name = who })
    elseif cmd == "BD" then
        if pending and pending.id == id then
            ns.P(("%s %s."):format(who, REASONS[f[3]] or "said no"))
            pending = nil
        end
    elseif cmd == "BP" then
        if not (cur and cur.mode == "pvp" and cur.id == id) then return end
        local r, idx = tonumber(f[3]), tonumber(f[4])
        if not (r and idx) then return end
        local opp = 3 - cur.mySide
        cur.picks[r] = cur.picks[r] or {}
        if cur.picks[r][opp] == nil then cur.picks[r][opp] = idx end
        if r == cur.st.round then Refresh() TryResolve() end
    elseif cmd == "BF" then
        if cur and cur.id == id and not cur.st.over then
            cur.st.over, cur.st.winner = true, cur.mySide
            cur.playToken, cur.playing, cur.result = nil, false, true
            Log(who .. " forfeits.")
            ShowResult(cur.mySide, "forfeit-them")
        end
    end
end

-- a round's picks can arrive before we finished playing the last round
C_Timer.NewTicker(1, function() if cur and not cur.playing and not cur.st.over then TryResolve() end end)

---------------------------------------------------------------------------
-- right-click a player: "Challenge to pet battle"
---------------------------------------------------------------------------
local MENUS = { "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_FRIEND",
                "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_CHAT_ROSTER", "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",
                "MENU_UNIT_GUILD", "MENU_UNIT_GUILDS_GUILD" }
local function MenuWho(ctx)
    ctx = ctx or {}
    local name, realm = ctx.name, ctx.server
    local unit = ctx.unit
    if unit and UnitExists(unit) then
        if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") or not UnitIsFriend("player", unit) then return end
        name, realm = UnitName(unit)
    end
    if issecretvalue and (issecretvalue(name) or issecretvalue(realm)) then return end
    if not name or name == UnitName("player") then return end
    return (realm and realm ~= "") and (name .. "-" .. realm) or name, name
end
if Menu and Menu.ModifyMenu then
    for _, tag in ipairs(MENUS) do
        pcall(Menu.ModifyMenu, tag, function(owner, root, ctx)
            local full, short = MenuWho(ctx)
            if not full then return end
            local u = ns.PetsUsers and ns.PetsUsers[Ambiguate and Ambiguate(full, "none") or short]
            root:CreateDivider()
            local label = (u and u.pack) and "|cff8cff6bChallenge to pet battle|r" or "|cff8cff6bChallenge to pet battle|r |cff888888(needs UglyUI + pack)|r"
            root:CreateButton(label, function() ns.PetBattleChallenge(full) end)
        end)
    end
end
