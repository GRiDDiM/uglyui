-- UglyUI - Ugly Pets: a little companion that tags along behind your character. Uggo is the default; pick any pet
-- in /ugly > Pets. Addons can't put real 3D things in the world, so a pet is a sprite drawn on the screen that pretends:
--   * it has its own spot in the world and walks after you (a couple of yards behind, off to one side)
--   * its spot is projected onto the screen from a guessed camera (zoom from the game, angle + height guessed)
--   * each pet's sprite sheet has 16 view angles x 8 walk frames (rendered from a 3D model), picked from
--     which way it walks compared to which way the camera looks
-- The camera's turn isn't readable by addons. We assume the camera sits behind you (it swings back when you
-- move or steer with the right mouse button), and follow left-mouse camera drags when the game reports mouse motion.
-- /upets                 show / hide your pet
-- /upets <name>          switch pets (/upets list shows them all)
-- /upets size 1.2        bigger or smaller
-- /upets side auto|left|right   auto (default) lets the pet pick the side that suits your turns and camera
-- /upets fade swim|indoors|combat|mobs   toggle each fade: fades out while you swim, inside buildings and in combat
--                        (back in a moment after the fight), and goes see-through over nameplated mobs
-- /upets pitch 20        camera tilt guess in degrees (raise it if the pet floats, lower it if it sinks)
-- /upets move 0 -20      nudge the pet on screen (x y)
-- /upets turn 1          left-drag camera turn speed guess (0 turns it off)
-- /upets debug           print what it sees once a second
-- /upets reset           back to the defaults
-- Other addons can add pets: put { key=, name=, desc=, walk=, idle=, height=, cellScale=, feet= } in the global
-- table UGLY_PETS_EXTRA (or call UglyUI.PetsRegister(def) once UglyUI_Pets is loaded). A pet can also carry
-- wow = { walk=, idle=, cellScale=, feet=, shadow=, stride= } - optional alternate sheets; used when present (older data). Sheets: 2048x1024 walk
-- (16 angles across, 8 frames down) and 2048x128 idle; column 0 = walking away, 4 = facing left, 8 = facing you.

local ns = UglyUI
if not ns then return end

local ANG, FR = 16, 8
local TAU = math.pi * 2

local DEFAULTS = { enabled = true, show = true, pet = "uggo", random = false, size = 0.75, followers = "1", side = "auto", pitch = 18, camHeight = 1.6,
                   x = 0, y = 0, turn = 1, back = 2.4, out = 1.3,
                   fadeSwim = true, fadeIndoors = true, fadeCombat = true, fadeMobs = true }
local FADE_OUT, FADE_IN = 4, 1.8   -- alpha per second: quick to duck out, gentle coming back
local COMBAT_LINGER = 1.5          -- seconds after a fight before the pet fades back in

---------------------------------------------------------------------------
-- the pets
---------------------------------------------------------------------------
local LIST, BY_KEY = {}, {}
ns.PETS_LIST, ns.PETS_BY_KEY = LIST, BY_KEY
function ns.PetsRegister(def)
    if type(def) ~= "table" or type(def.key) ~= "string" or not def.walk or not def.idle then return false end
    def.key = def.key:lower()
    def.name = def.name or def.key
    def.height = tonumber(def.height) or 1
    def.cellScale = tonumber(def.cellScale) or 1.13
    def.feet = tonumber(def.feet) or (8 / 128)
    def.stride = tonumber(def.stride) or (0.68 * def.height)   -- yards per walk cycle
    def.shadow = tonumber(def.shadow) or 0.42
    if not BY_KEY[def.key] then LIST[#LIST + 1] = def end
    BY_KEY[def.key] = def
    if ns.RefreshConfig then ns.RefreshConfig() end
    return true
end
for _, def in ipairs(ns.UGLY_PETS_BUILTIN or {}) do ns.PetsRegister(def) end
local function AddExtras()
    if type(UGLY_PETS_EXTRA) == "table" then
        for _, def in pairs(UGLY_PETS_EXTRA) do if type(def) == "table" and not BY_KEY[(def.key or ""):lower()] then ns.PetsRegister(def) end end
    end
end
AddExtras()

local function N(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if canaccessvalue and not canaccessvalue(v) then return nil end
    return v
end
local function Opt()
    local db = ns.GetDB and ns.GetDB()
    if not db then return nil end
    if type(db.pets) ~= "table" then db.pets = {} end
    local o = db.pets
    -- once: carry over the old Uggo Buddy settings (UglyUI_Uggo had the pet before Ugly Pets)
    if not o.migrated then
        local b = type(db.uggo) == "table" and type(db.uggo.buddy) == "table" and db.uggo.buddy
        if b then
            for _, k in ipairs({ "size", "pitch", "x", "y", "turn", "back", "out", "fadeSwim", "fadeIndoors", "fadeCombat", "fadeMobs" }) do
                if b[k] ~= nil then o[k] = b[k] end
            end
            if b.height ~= nil then o.camHeight = b.height end
            if b.side == "right" or b.side == "auto" then o.side = b.side end
            if b.on == false then o.show = false end
        end
        o.migrated = true
    end
    for k, v in pairs(DEFAULTS) do if o[k] == nil then o[k] = v end end
    o.diag = nil   -- the Dec 16 camera test recording
    return o
end
-- a pet from what someone typed: its key, its name ("baby maxwell"), a nickname ("corgi") or the start of one
local function Squash(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
local function Find(text)
    local q = Squash(text)
    if q == "" then return nil end
    for _, p in ipairs(LIST) do
        if p.key == q or Squash(p.name) == q then return p end
        for _, a in ipairs(p.aliases or {}) do if Squash(a) == q then return p end end
    end
    local hit
    for _, p in ipairs(LIST) do
        if p.key:sub(1, #q) == q or Squash(p.name):sub(1, #q) == q then
            if hit and hit ~= p then return nil end
            hit = p
        end
    end
    return hit
end
ns.PetsFind = Find
-- the pet as drawn: its wow sheets (and their metrics) when the data has them, otherwise its own
local function Look(pet, o)
    o = o or Opt()
    if pet and type(pet.wow) == "table" and pet.wow.walk and pet.wow.idle then
        if not pet._look then pet._look = setmetatable(pet.wow, { __index = pet }) end
        return pet._look
    end
    return pet
end
ns.PetsLook = Look
local function Pet(o)
    return Look(BY_KEY[o and o.pet or "uggo"] or BY_KEY.uggo or LIST[1], o)
end
local function Wrap(a) a = a % TAU if a < 0 then a = a + TAU end return a end
local function Diff(a, b) local d = (a - b) % TAU if d > math.pi then d = d - TAU end return d end

---------------------------------------------------------------------------
-- the sprite
---------------------------------------------------------------------------
-- up to 3 followers, each with its own frame, picture and shadow (FL[1] is your main pet)
local MAX_FOLLOW = 3
local F = CreateFrame("Frame", "UglyUIPet", UIParent)   -- also runs the update for all of them
local FL = {}
for i = 1, MAX_FOLLOW do
    local fr = i == 1 and F or CreateFrame("Frame", "UglyUIPet" .. i, UIParent)
    fr:SetFrameStrata("BACKGROUND")
    fr:SetFrameLevel(4 - i)
    fr:SetSize(64, 64)
    fr:EnableMouse(false)
    fr:Hide()
    local tex = fr:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    local sh = fr:CreateTexture(nil, "BACKGROUND")
    sh:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    sh:SetVertexColor(0, 0, 0, 0.35)
    -- the pictures glide across the screen: don't let the game snap them to whole pixels (that's a 1px judder)
    for _, t in ipairs({ tex, sh }) do
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    FL[i] = { F = fr, T = tex, shadow = sh,
              hat = fr:CreateTexture(nil, "ARTWORK", nil, 2), extra = fr:CreateTexture(nil, "ARTWORK", nil, 1),
              S = { fx = {}, fy = {}, fs = {}, n = nil, w = nil, vn = 0, vw = 0, walking = false, k = nil, h = 0, phase = 0, idle = 0, fade = 0, side = 1, sideHold = 0, wander = 30 + i * 7, why = "" } }
end

---------------------------------------------------------------------------
-- holiday hats (UglyUI/Holiday.lua says which day it is, PetHats.lua where each pet's head is)
---------------------------------------------------------------------------
local PM = "Interface\\AddOns\\UglyUI_Pets\\media\\"
local HATS = {   -- extra = Uggo only: sheet, how far below the crown and how big (shares of his cell)
    xmas    = { hat = PM .. "hat_santa", extra = { PM .. "uggo_beard", -0.2547, 0.714 } },
    nye     = { hat = PM .. "hat_top", extra = { PM .. "uggo_bowtie", -0.3023, 0.714 } },
    newyear = { hat = PM .. "hat_party" },
    vday    = { hat = PM .. "hat_hearts", extra = { PM .. "uggo_bowtie", -0.3023, 0.714 } },
    easter  = { hat = PM .. "hat_bunny", extra = { PM .. "uggo_bowtie2", -0.3023, 0.714 } },
    patrick = { hat = PM .. "hat_clover", extra = { PM .. "uggo_bowtie3", -0.3023, 0.714 } },
    fools   = { hat = PM .. "hat_jester" },
    may     = { hat = PM .. "hat_flowers" },
    july    = { hat = PM .. "hat_july", extra = { PM .. "uggo_bowtie", -0.3023, 0.714 } },
    pirate  = { hat = PM .. "hat_pirate" },
    halloween = { hat = PM .. "hat_witch" },
    turkey  = { hat = PM .. "hat_pilgrim" },
}
local crowns = {}
local function Crown(key, k, frame)   -- frame 0 = standing, 1-8 = walk frames
    local h = ns.PET_HATS and ns.PET_HATS[key]
    if not h then return nil end
    local c = crowns[key]
    if not c then
        c = {}
        for x, y in h.at:gmatch("(%x%x)(%x%x)") do c[#c + 1] = tonumber(x, 16) / 160 c[#c + 1] = tonumber(y, 16) / 160 end
        crowns[key] = c
    end
    local i = (k * 9 + frame) * 2
    return c[i + 1], c[i + 2], h.size
end
-- put the hat on a pet drawn in 'region' (size = its cell on screen). False when there's nothing to wear.
function ns.PetsDress(hat, extra, pet, k, frame, region, size)
    local key = ns.HolidayKey and ns.HolidayKey("pets")
    local w = key and HATS[key]
    -- (packs older than 1.2.1 have Baby Maxwell standing up; his hat is measured for the crawling one)
    if not w or (pet.key == "maxwell" and pet.height > 0.9) then hat:Hide() extra:Hide() return false end
    local cx, cy, hs = Crown(pet.key, k, frame)
    if not cx then hat:Hide() extra:Hide() return false end
    local l, r = k / ANG + 0.5 / 1024, (k + 1) / ANG - 0.5 / 1024
    hat:SetTexture(w.hat)
    hat:SetTexCoord(l, r, 0.5 / 64, 1 - 0.5 / 64)
    hat:SetSize(hs * size, hs * size)
    hat:ClearAllPoints()
    hat:SetPoint("CENTER", region, "BOTTOMLEFT", cx * size, (cy + hs * 0.3) * size)
    hat:Show()
    local e = pet.key == "uggo" and w.extra
    if e and extra then
        extra:SetTexture(e[1])
        extra:SetTexCoord(l, r, 0.5 / 64, 1 - 0.5 / 64)
        extra:SetSize(e[3] * size, e[3] * size)
        extra:ClearAllPoints()
        extra:SetPoint("CENTER", region, "BOTTOMLEFT", cx * size, (cy + e[2]) * size)
        extra:Show()
    else extra:Hide() end
    return true
end
for _, fl in ipairs(FL) do
    for _, t in ipairs({ fl.hat, fl.extra }) do
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        t:Hide()
    end
end

local function SetCell(fl, pet, walking, k, frame)
    local T = fl.T
    local hx, hy = 0.5 / 2048, 0.5 / (walking and 1024 or 128)
    local l, r = k / ANG + hx, (k + 1) / ANG - hx
    if walking then
        T:SetTexture(pet.walk)
        T:SetTexCoord(l, r, frame / FR + hy, (frame + 1) / FR - hy)
    else
        T:SetTexture(pet.idle)
        T:SetTexCoord(l, r, hy, 1 - hy)
    end
end
-- the settings page shows each pet's front (idle, facing you)
function ns.PetsPortrait(tex, key)
    local pet = Look(BY_KEY[key])
    if not (tex and pet) then return end
    tex:SetTexture(pet.idle)
    local hy = 0.5 / 128
    tex:SetTexCoord(8 / ANG + 0.5 / 2048, 9 / ANG - 0.5 / 2048, hy, 1 - hy)
end

---------------------------------------------------------------------------
-- state: its spot in the world (north, west in yards), where it faces, and the guessed camera
---------------------------------------------------------------------------
local S = { camOff = 0, pn = 0, pw = 0, dead = false, dbg = 0, fightOver = nil }   -- you and the camera (shared)

local function PlayerSpot(dt, face, speed)
    local y, x = UnitPosition("player")
    y, x = N(y), N(x)
    if y and x then
        S.dead = false
        -- The game doesn't always give a new position every frame: it can sit still for a few frames, then jump.
        -- Read raw, the pet's spot (worked out from yours) froze and then lurched, which looked like sliding.
        -- So keep a smooth guess: the last real position plus how fast you were really going since then.
        local now = GetTime()
        if not S.rN or (S.rN - y) ^ 2 + (S.rW - x) ^ 2 > 400 then   -- first read, or a teleport / zone change
            S.rN, S.rW, S.rT, S.vN, S.vW, S.gN, S.gW = y, x, now, 0, 0, 0, 0
            return y, x
        end
        local function Guess()
            local age = math.min(now - S.rT, 0.6)
            return S.rN + S.vN * age, S.rW + S.vW * age
        end
        if y ~= S.rN or x ~= S.rW then
            local on, ow = Guess()   -- where we thought you were, just before this reading
            local gap = now - S.rT
            if gap > 0.005 and gap < 0.6 then
                local vn, vw = (y - S.rN) / gap, (x - S.rW) / gap
                S.vN, S.vW = S.vN + (vn - S.vN) * 0.5, S.vW + (vw - S.vW) * 0.5   -- a little smoothing of the speed
            else S.vN, S.vW = 0, 0 end
            S.rN, S.rW, S.rT = y, x, now
            -- the reading landed a bit off the guess: don't snap, carry the difference and shrink it away
            local nn, nw = Guess()
            S.gN, S.gW = S.gN + on - nn, S.gW + ow - nw
        elseif speed <= 0.05 or now - S.rT > 0.6 then
            S.vN, S.vW = 0, 0   -- you stopped (or the game stopped telling us): don't keep guessing ahead
        end
        local keep = math.max(0, 1 - (dt or 0) * 12)
        S.gN, S.gW = S.gN * keep, S.gW * keep
        local off = math.sqrt(S.gN * S.gN + S.gW * S.gW)
        if off > 1.5 then S.gN, S.gW = S.gN / off * 1.5, S.gW / off * 1.5 end
        local gn, gw = Guess()
        return gn + S.gN, gw + S.gW
    end
    -- no position from the game (instances, or a hidden value): walk an imaginary spot along with you
    S.dead = true
    if face and speed and speed > 0 then
        S.pn = S.pn + math.cos(face) * speed * dt
        S.pw = S.pw + math.sin(face) * speed * dt
    end
    return S.pn, S.pw
end

-- know for sure when you're dragging the camera: hook the game's own mouse actions (left button in the world =
-- CameraOrSelectOrMove, right button = TurnOrAction). Left-drag spins only the camera, so it isn't "mouselook".
S.hooked = false
if hooksecurefunc then
    local function H(fn, f) if _G[fn] then hooksecurefunc(fn, f) S.hooked = true end end
    H("CameraOrSelectOrMoveStart", function() S.camDrag = true end)
    H("CameraOrSelectOrMoveStop", function() S.camDrag = false end)
    H("TurnOrActionStart", function() S.turnDrag = true end)
    H("TurnOrActionStop", function() S.turnDrag = false end)
end

local function OverWorld()
    local foci = GetMouseFoci and GetMouseFoci()
    local f = foci and foci[1] or (GetMouseFocus and GetMouseFocus())
    return f == nil or f == WorldFrame
end

-- WoW Forever doesn't tell addons where the camera points while you left-drag it (tested Dec 16 2026: no mouse
-- delta, nameplate positions and the minimap compass are hidden too). So when you swing the camera off your back the
-- pets run off and fade out, and come running back once the camera is surely behind you again: you right-click to
-- steer (your character turns to face the camera), or you walk a bit with a camera style that swings back behind you.
local function CameraYaw(o, dt, face, moving)
    local right = IsMouseButtonDown and IsMouseButtonDown("RightButton")
    local left = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    local looking = IsMouselooking and IsMouselooking()
    if not left then S.camDrag = false end      -- in case a Stop was missed
    if not right then S.turnDrag = false end
    local steer = right and (S.turnDrag or looking)
    local held = left and not steer and (S.camDrag or looking or (not S.hooked and OverWorld()))
    S.leftT = held and (S.leftT or 0) + dt or 0
    local spin = held and S.leftT > 0.2              -- a quick click to target something doesn't move the camera
    if steer then
        S.camOff, S.camAway = 0, false                -- steering: the camera is right behind you
    elseif spin then
        S.camAway, S.awayWalk = true, 0               -- camera swung off your back: where to, we can't know
    elseif moving then
        if S.camAway then
            local style = GetCVar and GetCVar("cameraSmoothStyle")
            if style ~= "0" then                      -- this camera swings back behind you as you walk
                S.awayWalk = (S.awayWalk or 0) + dt
                if S.awayWalk > 1.6 then S.camAway, S.camOff = false, 0 end
            end
        else
            -- walking: the camera swings back behind you
            local d = Diff(0, S.camOff)
            S.camOff = Wrap(S.camOff + d * math.min(1, dt * 2.2))
        end
    end
    return Wrap(face + S.camOff)
end

local function Project(o, dn, dw, cam)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local fn, fw = math.cos(cam), math.sin(cam)       -- camera forward
    local rn, rw = fw, -fn                            -- camera right
    local fwd = dn * fn + dw * fw
    local right = dn * rn + dw * rw
    local zoom = N(GetCameraZoom and GetCameraZoom()) or 12
    local p = math.rad(o.pitch)
    local depth = fwd * math.cos(p) + o.camHeight * math.sin(p) + zoom
    local up = fwd * math.sin(p) - o.camHeight * math.cos(p)
    local fov = math.rad(tonumber(GetCVar and GetCVar("cameraFov")) or 90)
    local f = (W / 2) / math.tan(fov / 2)
    return W / 2 + f * right / depth + o.x, H / 2 + f * up / depth + o.y, depth, f, fwd
end

local function Hidden(o)
    if not (o and o.enabled and o.show) then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    if UnitInVehicle and UnitInVehicle("player") then return true end
    if UnitHasVehicleUI and UnitHasVehicleUI("player") then return true end
    if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then return true end
    return false
end

-- how visible it wants to be right now (1 = fully, 0 = faded out) and why
local function FadeWant(o)
    if o.fadeCombat and UnitAffectingCombat and N(UnitAffectingCombat("player")) then
        S.fightOver = GetTime() + COMBAT_LINGER
        return 0, "combat"
    end
    if S.fightOver and GetTime() < S.fightOver then return 0, "after combat" end
    S.fightOver = nil
    if o.fadeSwim and IsSwimming and N(IsSwimming()) then return 0, "swimming" end
    if o.fadeIndoors and IsIndoors and N(IsIndoors()) then return 0, "indoors" end
    return 1, ""
end

-- its spot behind you: sign 1 = your left, -1 = your right (smaller pets stay a little closer)
local function SpotFor(o, pet, pn, pw, f, sign, idx)
    local k = math.max(0.6, math.min(1.2, pet.height * o.size / 1.1))
    local back, out = o.back * k, o.out * k
    if idx == 2 then back = back * 1.15 elseif idx == 3 then back, out = o.back * 1.9, 0 end
    return pn - math.cos(f) * back + math.cos(f + math.pi / 2) * out * sign,
           pw - math.sin(f) * back + math.sin(f + math.pi / 2) * out * sign
end

local function SpriteSize(o, pet, focal, depth) return focal * pet.height * o.size * pet.cellScale / depth end

-- would a spot (relative to you) be hidden behind your character on screen?
local function CoveredByYou(o, pet, dn, dw, cam)
    local sx, sy, depth, focal, fwd = Project(o, dn, dw, cam)
    if depth < 1.2 then return true end
    local size = SpriteSize(o, pet, focal, depth)
    local px, py, pdepth = Project(o, 0, 0, cam)
    local pSize = focal * 2 / pdepth
    return fwd > 0.3 and math.abs(sx - px) < pSize * 0.35 + size * 0.3 and sy < py + pSize and sy + size > py
end

-- is it standing over a mob on screen? Mobs aren't readable as 3D shapes, but their nameplates are on screen,
-- and the mob's body is roughly under its plate. Only works for mobs that show a nameplate.
local platesLocked   -- this client won't let addons measure nameplates (raised an error hundreds of times a minute)
local function PlateBox(plate) return plate:GetWidth(), plate:GetEffectiveScale(), plate:GetCenter() end
local function OverMob(sx, sy, size)
    if platesLocked or not (C_NamePlate and C_NamePlate.GetNamePlates) then return false end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return false end
    local us = UIParent:GetEffectiveScale()
    for _, plate in ipairs(plates) do
        if plate.IsVisible and plate:IsVisible() then
            local okBox, w, sc, cx, cy = pcall(PlateBox, plate)
            if not okBox then platesLocked = true return false end
            cx, cy, w, sc = N(cx), N(cy), N(w), N(sc)
            if cx and cy and w and sc then
                local k = sc / us
                cx, cy, w = cx * k, cy * k, w * k
                local bodyTop, bodyBottom = cy, cy - w * 1.1
                if math.abs(sx - cx) < w * 0.35 + size * 0.25 and sy < bodyTop and sy + size * 0.9 > bodyBottom then
                    return true
                end
            end
        end
    end
    return false
end

-- screen smoothing ("one euro" filter): kills the tiny frame-to-frame shake from your position and the camera
-- guess, but follows big real moves (you turning the camera, the pet walking) with almost no lag
local function Smooth(st, x, dt, minCut, beta, maxLag)
    if not st.x or dt <= 0 then st.x, st.dx = x, 0 return x end
    local function A(cut) local tau = 1 / (6.2832 * cut) return 1 / (1 + tau / dt) end
    local dx = (x - st.x) / dt
    st.dx = st.dx + (dx - st.dx) * A(1)
    local cut = minCut + beta * math.abs(st.dx)
    st.x = st.x + (x - st.x) * A(cut)
    -- never trail the real spot by more than a hair: smoothing only eats the tiny shake, so the picture can't
    -- keep gliding after the legs stop (that read as ice skating)
    if maxLag then
        if st.x < x - maxLag then st.x = x - maxLag elseif st.x > x + maxLag then st.x = x + maxLag end
    end
    return st.x
end
local function Off(fl) fl.T:SetAlpha(0) fl.shadow:SetAlpha(0) fl.hat:Hide() fl.extra:Hide() fl.S.fx, fl.S.fy, fl.S.fs = {}, {}, {} end

local function Step(fl, idx, o, pet, dt, face, speed, pn, pw, cam, f, want, why)
    local P = fl.S
    local T, shadow, F = fl.T, fl.shadow, fl.F
    P.why = why
    local away = S.camAway
    if away then want, why, P.why = 0, "camera moved", "camera moved" end
    if away and P.n and not P.awayN then
        -- scamper off: straight away from you (from behind you if it's right on top of you)
        local an, aw = P.n - pn, P.w - pw
        local d = math.sqrt(an * an + aw * aw)
        if d < 0.3 then an, aw, d = -math.cos(f), -math.sin(f), 1 end
        P.awayN, P.awayW = P.n + an / d * 9, P.w + aw / d * 9
    end
    if not away then P.awayN, P.awayW = nil, nil end
    if away then
        P.wasAway, P.returning = true, false
    elseif P.wasAway then
        P.wasAway, P.returning, P.returnPlace = false, true, true   -- camera's back: run back in
    end
    local outRate = away and 1.5 or FADE_OUT          -- slower when running off, so you see it go
    local inRate = P.returning and 5 or FADE_IN       -- coming back: solid almost at once, so you see the run in
    if P.fade < want then P.fade = math.min(want, P.fade + dt * inRate)
    elseif P.fade > want then P.fade = math.max(want, P.fade - dt * outRate) end

    -- which side: fixed, or picked on the fly (the 2nd pet takes the other side, the 3rd walks behind)
    if idx > 1 then P.side = idx == 2 and -FL[1].S.side or 1
    elseif o.side == "left" then P.side = 1
    elseif o.side == "right" then P.side = -1
    elseif P.n then
        P.sideHold = P.sideHold - dt
        -- which side of you it's on right now (+ = your left): after you turn or strafe it keeps that side
        local lat = (P.n - pn) * math.cos(f + math.pi / 2) + (P.w - pw) * math.sin(f + math.pi / 2)
        local function Cost(sign)
            local tn, tw = SpotFor(o, pet, pn, pw, f, sign, idx)
            local c = -sign * lat
            if CoveredByYou(o, pet, tn - pn, tw - pw, cam) then c = c + 4 end  -- prefer the side the camera can see
            return c
        end
        if P.sideHold <= 0 then
            if Cost(-P.side) + 1.2 < Cost(P.side) then P.side, P.sideHold = -P.side, 2 end
        end
        -- hanging around a while: now and then stroll over to the other side, unless the camera can't see it
        if P.idle > P.wander then
            P.wander = 25 + math.random() * 30
            local tn, tw = SpotFor(o, pet, pn, pw, f, -P.side, idx)
            if not CoveredByYou(o, pet, tn - pn, tw - pw, cam) then P.side, P.sideHold = -P.side, 6 end
        end
    end

    -- where it wants to be: behind you and a little to the side (or off and away while the camera is moved)
    local tn, tw = SpotFor(o, pet, pn, pw, f, P.side, idx)
    if away and P.awayN then tn, tw = P.awayN, P.awayW end
    if P.returnPlace then
        -- start a few yards straight out from its spot, so there's a clear run back in
        P.returnPlace = false
        local an, aw = tn - pn, tw - pw
        local d = math.sqrt(an * an + aw * aw)
        if d < 0.3 then an, aw, d = -math.cos(f), -math.sin(f), 1 end
        P.n, P.w, P.vn, P.vw = tn + an / d * 6, tw + aw / d * 6, 0, 0
        P.fx, P.fy, P.fs = {}, {}, {}
    end
    if not P.n or (P.fade <= 0.01 and not P.returning) or (P.n - tn) ^ 2 + (P.w - tw) ^ 2 > 45 * 45 then
        -- first time, faded out, or you zoomed off: it simply pops into place
        P.n, P.w, P.vn, P.vw, P.walking = tn, tw, 0, 0, false
        P.fx, P.fy, P.fs = {}, {}, {}
        if P.fade <= 0.01 then P.h, P.idle = f, 0 Off(fl) return end
    end
    local dn, dw = tn - P.n, tw - P.w
    local dist = math.sqrt(dn * dn + dw * dw)
    if P.returning then
        P.retT = (P.retT or 0) + dt
        if dist < 0.6 or P.retT > 2.5 then P.returning, P.retT = false, 0 end
    end
    local mySpeed = 0
    local startAt = P.walking and 0.15 or 0.35   -- a little give, so it doesn't flick between walking and standing
    if dist > startAt then
        mySpeed = math.min(dist * 4, math.max(speed * 1.3, 8))
        if dist > 12 then mySpeed = math.max(mySpeed, speed * 1.6, 14) end   -- falling behind: hurry
        local step = math.min(dist, mySpeed * dt)
        P.n, P.w = P.n + dn / dist * step, P.w + dw / dist * step
        P.moved = step
        P.walking, P.walkHold = true, 0.25
        local wantH = Wrap(math.atan2(dw, dn))
        P.h = Wrap(P.h + Diff(wantH, P.h) * math.min(1, dt * 10))
        P.idle = 0
    else
        P.moved = 0
        P.walkHold = (P.walkHold or 0) - dt
        if P.walkHold <= 0 then P.walking = false end
        P.idle = P.idle + dt
        if P.idle > 1.2 then
            -- standing around: look at you for a bit, then turn to face the camera (angled your way)
            local toYou = Wrap(math.atan2(pw - P.w, pn - P.n))
            local wantH = toYou
            if P.idle > 4 then
                local toCam = Wrap(cam + math.pi)
                wantH = Wrap(toCam + Diff(toYou, toCam) * 0.35)
            end
            P.h = Wrap(P.h + Diff(wantH, P.h) * math.min(1, dt * 3))
        end
    end

    -- onto the screen
    local sx, sy, depth, focal = Project(o, P.n - pn, P.w - pw, cam)
    if depth < 1.2 then Off(fl) return end   -- first person, or it's behind the camera
    local size = SpriteSize(o, pet, focal, depth)
    if size > 600 or size < 6 then Off(fl) return end
    if o.smooth ~= false then
        sx = Smooth(P.fx, sx, dt, 1.2, 0.012, 2)
        sy = Smooth(P.fy, sy, dt, 1.2, 0.012, 2)
        size = Smooth(P.fs, size, dt, 0.8, 0.02, 1)
    end
    F:ClearAllPoints()
    F:SetSize(size, size)
    F:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", sx, sy - size * pet.feet)
    shadow:ClearAllPoints()
    shadow:SetSize(size * pet.shadow, size * pet.shadow * 0.29)
    shadow:SetPoint("CENTER", F, "BOTTOM", 0, size * pet.feet)

    -- see-through when it would cover your character (it's farther away) or stands over a mob
    local alpha = 1
    if CoveredByYou(o, pet, P.n - pn, P.w - pw, cam) then alpha = 0.45
    elseif o.fadeMobs and OverMob(sx, sy, size) then alpha = 0.35 end
    alpha = alpha * P.fade
    T:SetAlpha(alpha)
    shadow:SetAlpha(alpha)
    fl.hat:SetAlpha(alpha)
    fl.extra:SetAlpha(alpha)

    -- which picture: view angle from its heading vs the camera, walk frame from distance covered
    local rel = Wrap(P.h - cam)
    local cell = TAU / ANG
    local k = math.floor(rel / cell + 0.5) % ANG
    if P.k and k ~= P.k and math.abs(Diff(rel, P.k * cell)) < cell * 0.62 then k = P.k end   -- stick near the edge
    P.k = k
    if mySpeed > 0 or P.walking then
        -- legs from the ground really covered this frame (not the speed it aimed for); a pause shorter than a
        -- quarter second keeps the walk pose instead of snapping to standing and back
        local cyc = (P.moved or 0) / math.max(0.05, pet.stride * o.size)
        P.phase = (P.phase + math.min(cyc, dt * 5)) % 1   -- 5 steps/s max: faster reads as shaking
        local frame = math.floor(P.phase * FR) % FR
        if ns.HolidayJokes and ns.HolidayJokes("pets") then k = (k + ANG / 2) % ANG end   -- April Fools: they moonwalk
        SetCell(fl, pet, true, k, frame)
        ns.PetsDress(fl.hat, fl.extra, pet, k, frame + 1, F, size)
    else
        P.phase = 0
        SetCell(fl, pet, false, k, 0)
        ns.PetsDress(fl.hat, fl.extra, pet, k, 0, F, size)
    end

    if S.debug and idx == 1 then
        S.dbg = S.dbg + dt
        if S.dbg > 1 then
            S.dbg = 0
            ns.P(("pet %s: face %s cam %.0f° (off %.0f° away %s hooks %s) pos %s dist %.1f view %d zoom %.1f side %s fade %.2f %s"):format(pet.key,
                face and ("%.0f°"):format(math.deg(face)) or "?", math.deg(cam), math.deg(S.camOff),
                tostring(S.camAway), tostring(S.hooked), S.dead and "guessed" or "game", dist, k,
                N(GetCameraZoom and GetCameraZoom()) or -1, P.side == 1 and "left" or "right", P.fade, P.why))
        end
    end
end

-- the pets that follow you: your pet, then (with Followers set to 2 or 3) the extra pets you picked in
-- /ugly > Pets, then your battle team from the Ugly Pets Pack, then any other pet to fill the slots
local function Followers(o)
    local list = { Pet(o) }
    local want = math.max(1, math.min(MAX_FOLLOW, tonumber(o.followers) or 1))
    if want > 1 then
        for _, k in ipairs(type(o.extra) == "table" and o.extra or {}) do
            if #list >= want then break end
            local p, dup = BY_KEY[k], false
            for _, q in ipairs(list) do if p and q.key == p.key then dup = true end end
            if p and not dup then list[#list + 1] = Look(p, o) end
        end
        local team = ns.PetBattleTeam and ns.PetBattleTeam() or {}
        for _, k in ipairs(team) do
            if #list >= want then break end
            local p, dup = BY_KEY[k], false
            for _, q in ipairs(list) do if p and q.key == p.key then dup = true end end
            if p and not dup then list[#list + 1] = Look(p, o) end
        end
        if #list < want then   -- no team yet: fill with other pets you have
            for _, p in ipairs(LIST) do
                if #list >= want then break end
                local dup = false
                for _, q in ipairs(list) do if q.key == p.key then dup = true end end
                if not dup then list[#list + 1] = Look(p, o) end
            end
        end
    end
    return list
end

local function Tick(_, dt)
    local o = Opt()
    if Hidden(o) then for _, fl in ipairs(FL) do fl.S.fade = 0 Off(fl) end return end
    S.followT = (S.followT or 0) - (dt or 0)
    if not S.follow or S.followT <= 0 or S.follow[1] ~= Pet(o) then S.follow, S.followT = Followers(o), 1 end
    local pets = S.follow
    if not pets[1] then for _, fl in ipairs(FL) do Off(fl) end return end
    dt = math.min(dt or 0, 0.1)
    local face = N(GetPlayerFacing and GetPlayerFacing())
    local speed = N(GetUnitSpeed and GetUnitSpeed("player")) or 0
    local moving = speed > 0.05
    local pn, pw = PlayerSpot(dt, face, speed)
    local cam = CameraYaw(o, dt, face or 0, moving)
    local f = face or cam
    -- fade toward what the moment wants (swimming, indoors, combat)
    local want, why = FadeWant(o)
    for i, fl in ipairs(FL) do
        local pet = pets[i]
        if pet then
            if fl.key ~= pet.key then fl.key = pet.key fl.S.n = nil fl.S.fade = 0 end
            if i > 1 then fl.F:Show() end
            Step(fl, i, o, pet, dt, face, speed, pn, pw, cam, f, want, why)
        else
            fl.key = nil
            Off(fl)
            if i > 1 then fl.F:Hide() end
        end
    end
end
F:SetScript("OnUpdate", Tick)

local function Refresh()
    local o = Opt()
    if o and o.enabled and o.show then F:Show() else F:Hide() for i = 2, MAX_FOLLOW do FL[i].F:Hide() end end
    for _, fl in ipairs(FL) do fl.S.n = nil end
end
ns.PetsRefresh = Refresh

-- switch pets; returns the pet or nil
function ns.PetsSet(key)
    local o = Opt()
    local pet = o and (BY_KEY[(key or ""):lower()] or Find(key))
    if not pet then return nil end
    o.pet = pet.key
    o.show = true
    FL[1].S.fade = 0
    S.follow = nil
    Refresh()
    if ns.RefreshConfig then ns.RefreshConfig() end
    return pet
end

-- the keys of the pets following you right now, in order (1 = your main pet)
function ns.PetsActive()
    local o = Opt()
    if not o then return {} end
    local keys = {}
    for i, p in ipairs(Followers(o)) do keys[i] = p.key end
    return keys
end

-- a click on a pet tile in /ugly > Pets. With 1 follower it becomes your pet. With 2 or 3:
-- a pet that isn't following joins (taking the slot of the extra you picked longest ago),
-- an extra that is following becomes your main pet (they swap), and your main pet stays put.
function ns.PetsPick(key)
    local o = Opt()
    local pet = o and BY_KEY[(key or ""):lower()]
    if not pet then return nil end
    local want = math.max(1, math.min(MAX_FOLLOW, tonumber(o.followers) or 1))
    if want == 1 then return ns.PetsSet(pet.key) end
    local active = ns.PetsActive()
    local extra = {}
    for i = 2, #active do extra[#extra + 1] = active[i] end
    if pet.key == active[1] then
        return pet
    end
    local slot
    for i, k in ipairs(extra) do if k == pet.key then slot = i end end
    if slot then
        extra[slot] = active[1]   -- swap: the old main pet keeps following as an extra
        o.pet = pet.key
    else
        table.insert(extra, 1, pet.key)
        while #extra > want - 1 do table.remove(extra) end
    end
    o.extra = extra
    o.show = true
    S.follow = nil
    Refresh()
    if ns.RefreshConfig then ns.RefreshConfig() end
    return pet
end

local function RandomPet(o)
    if #LIST < 2 then return end
    local pick
    repeat pick = LIST[math.random(#LIST)] until pick.key ~= o.pet
    o.pet = pick.key
end

ns.RegisterModule({
    key = "pets",
    defaults = DEFAULTS,
    init = function()
        AddExtras()
        local o = Opt()
        if o and o.random then RandomPet(o) end
        C_Timer.After(1, Refresh)
    end,
    apply = Refresh,
})

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() for _, fl in ipairs(FL) do fl.S.n = nil fl.S.fade = 0 end S.pn, S.pw = 0, 0 C_Timer.After(0.5, Refresh) end)

---------------------------------------------------------------------------
-- /upets ...
---------------------------------------------------------------------------
local function Names()
    local t = {}
    for _, p in ipairs(LIST) do t[#t + 1] = p.name end
    return table.concat(t, ", ")
end
local function Cmd(rest)
    local o = Opt()
    if not o then return end
    local cmd, a, b = (rest or ""):lower():match("^(%S*)%s*(%S*)%s*(%S*)")
    if cmd == "" then
        o.show = not o.show
        ns.P(o.show and (Pet(o).name .. " is following you.") or (Pet(o).name .. " is resting. |cffffd200/upets|r brings it back."))
    elseif cmd == "on" or cmd == "off" then
        o.show = cmd == "on"
    elseif cmd == "list" then
        ns.P("Pets: " .. Names() .. ". |cffffd200/upets <name>|r to switch, or pick one in /ugly > Pets.")
        return
    elseif cmd == "random" then
        RandomPet(o)
        o.show = true
        ns.P(Pet(o).name .. " is your pet now.")
    elseif cmd == "follow" and tonumber(a) then
        o.followers = tostring(math.max(1, math.min(MAX_FOLLOW, math.floor(tonumber(a)))))
        S.follow = nil
        ns.P(o.followers == "1" and "Just your pet follows you." or ("%s pets follow you (your pet + your battle team)."):format(o.followers))
        if ns.RefreshConfig then ns.RefreshConfig() end
    elseif cmd == "size" and tonumber(a) then
        o.size = math.max(0.3, math.min(3, tonumber(a)))
    elseif cmd == "side" and (a == "auto" or a == "left" or a == "right") then
        o.side = a
        ns.P(a == "auto" and "Your pet picks its own side now." or ("Your pet sticks to your " .. a .. "."))
    elseif cmd == "fade" then
        local keys = { swim = "fadeSwim", swimming = "fadeSwim", indoors = "fadeIndoors", inside = "fadeIndoors",
                       combat = "fadeCombat", mobs = "fadeMobs", mob = "fadeMobs" }
        local key = keys[a]
        if key then
            if b == "on" then o[key] = true elseif b == "off" then o[key] = false else o[key] = not o[key] end
        end
        local function W(v) return v and "on" or "off" end
        ns.P(("Pet fades: swim %s, indoors %s, combat %s, see-through over mobs %s  (/upets fade swim|indoors|combat|mobs)")
            :format(W(o.fadeSwim), W(o.fadeIndoors), W(o.fadeCombat), W(o.fadeMobs)))
    elseif cmd == "pitch" and tonumber(a) then
        o.pitch = math.max(-30, math.min(80, tonumber(a)))
    elseif cmd == "height" and tonumber(a) then
        o.camHeight = math.max(0, math.min(5, tonumber(a)))
    elseif cmd == "move" and tonumber(a) then
        o.x, o.y = tonumber(a), tonumber(b) or o.y
    elseif cmd == "turn" and tonumber(a) then
        o.turn = math.max(0, math.min(5, tonumber(a)))
    elseif cmd == "back" and tonumber(a) then
        o.back = math.max(0.5, math.min(8, tonumber(a)))
    elseif cmd == "debug" then
        S.debug = not S.debug
        ns.P("Pet debug " .. (S.debug and "on" or "off"))
    elseif cmd == "reset" then
        local keep = o.pet
        local db = ns.GetDB()
        db.pets = { migrated = true, pet = keep }
        Opt()
        ns.P("Your pet is back to the default settings.")
    elseif Find(rest) then
        local pet = ns.PetsSet(Find(rest).key)
        ns.P(pet.name .. " is following you now.")
    else
        ns.P("/upets [on|off] | <pet name> | list | random | size 0.75 | follow 1-3 | side auto|left|right | fade swim|indoors|combat|mobs | pitch 18 | height 1.6 | move x y | back 2.4 | turn 1 | debug | reset")
        return
    end
    Refresh()
    if ns.RefreshConfig then ns.RefreshConfig() end
end
ns.PetsCommand = Cmd
SLASH_UGLYUIPETS1, SLASH_UGLYUIPETS2 = "/upets", "/uglypets"
SlashCmdList.UGLYUIPETS = Cmd
