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
-- /upets style wow|classic   WoW-style painted models (default) or the original cartoon ones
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
-- wow = { walk=, idle=, cellScale=, feet=, shadow=, stride= } - its WoW-style sheets, used unless the style is "classic". Sheets: 2048x1024 walk
-- (16 angles across, 8 frames down) and 2048x128 idle; column 0 = walking away, 4 = facing left, 8 = facing you.

local ns = UglyUI
if not ns then return end

local ANG, FR = 16, 8
local TAU = math.pi * 2

local DEFAULTS = { enabled = true, show = true, pet = "uggo", random = false, size = 0.75, style = "WoW", side = "auto", pitch = 18, camHeight = 1.6,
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
-- the pet as drawn in the chosen style: its wow sheets (and their metrics) unless the style is "classic"
local function Look(pet, o)
    o = o or Opt()
    if pet and type(pet.wow) == "table" and pet.wow.walk and pet.wow.idle and not (o and o.style == "classic") then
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
local F = CreateFrame("Frame", "UglyUIPet", UIParent)
F:SetFrameStrata("BACKGROUND")
F:SetFrameLevel(1)
F:SetSize(64, 64)
F:EnableMouse(false)
F:Hide()
local T = F:CreateTexture(nil, "ARTWORK")
T:SetAllPoints()
local shadow = F:CreateTexture(nil, "BACKGROUND")
shadow:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
shadow:SetVertexColor(0, 0, 0, 0.35)

local function SetCell(pet, walking, k, frame)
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
local S = { n = nil, w = nil, h = 0, phase = 0, idle = 0, camOff = 0,
            pn = 0, pw = 0, dead = false, dbg = 0,
            fade = 0, side = 1, sideHold = 0, fightOver = nil, wander = 30, why = "" }

local function PlayerSpot(dt, face, speed)
    local y, x = UnitPosition("player")
    y, x = N(y), N(x)
    if y and x then S.dead = false return y, x end
    -- no position from the game (instances, or a hidden value): walk an imaginary spot along with you
    S.dead = true
    if face and speed and speed > 0 then
        S.pn = S.pn + math.cos(face) * speed * dt
        S.pw = S.pw + math.sin(face) * speed * dt
    end
    return S.pn, S.pw
end

local function CameraYaw(o, dt, face, moving)
    local right = IsMouseButtonDown and IsMouseButtonDown("RightButton")
    local left = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    local looking = IsMouselooking and IsMouselooking()
    if right and looking then
        S.camOff = 0                                  -- steering: the camera is right behind you
    elseif left and looking then
        if GetCursorDelta and o.turn > 0 then         -- spinning the camera around you
            local dx = N(GetCursorDelta())
            if dx then
                local speed = tonumber(GetCVar and GetCVar("cameraYawMoveSpeed")) or 180
                S.camOff = Wrap(S.camOff - math.rad(dx * speed / 300) * o.turn)
            end
        end
    elseif moving then
        -- walking: the camera swings back behind you
        local d = Diff(0, S.camOff)
        S.camOff = Wrap(S.camOff + d * math.min(1, dt * 2.2))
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
local function SpotFor(o, pet, pn, pw, f, sign)
    local k = math.max(0.6, math.min(1.2, pet.height * o.size / 1.1))
    local back, out = o.back * k, o.out * k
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
local function OverMob(sx, sy, size)
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return false end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return false end
    local us = UIParent:GetEffectiveScale()
    for _, plate in ipairs(plates) do
        if plate.IsVisible and plate:IsVisible() then
            local cx, cy = plate:GetCenter()
            local w = plate:GetWidth()
            cx, cy, w = N(cx), N(cy), N(w)
            if cx and cy and w then
                local k = plate:GetEffectiveScale() / us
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

local function Off() T:SetAlpha(0) shadow:SetAlpha(0) end

local function Tick(_, dt)
    local o = Opt()
    if Hidden(o) then S.fade = 0 Off() return end
    local pet = Pet(o)
    if not pet then Off() return end
    dt = math.min(dt or 0, 0.1)
    local face = N(GetPlayerFacing and GetPlayerFacing())
    local speed = N(GetUnitSpeed and GetUnitSpeed("player")) or 0
    local moving = speed > 0.05
    local pn, pw = PlayerSpot(dt, face, speed)
    local cam = CameraYaw(o, dt, face or 0, moving)
    local f = face or cam

    -- fade toward what the moment wants (swimming, indoors, combat)
    local want, why = FadeWant(o)
    S.why = why
    if S.fade < want then S.fade = math.min(want, S.fade + dt * FADE_IN)
    elseif S.fade > want then S.fade = math.max(want, S.fade - dt * FADE_OUT) end

    -- which side: fixed, or picked on the fly
    if o.side == "left" then S.side = 1
    elseif o.side == "right" then S.side = -1
    elseif S.n then
        S.sideHold = S.sideHold - dt
        -- which side of you it's on right now (+ = your left): after you turn or strafe it keeps that side
        local lat = (S.n - pn) * math.cos(f + math.pi / 2) + (S.w - pw) * math.sin(f + math.pi / 2)
        local function Cost(sign)
            local tn, tw = SpotFor(o, pet, pn, pw, f, sign)
            local c = -sign * lat
            if CoveredByYou(o, pet, tn - pn, tw - pw, cam) then c = c + 4 end  -- prefer the side the camera can see
            return c
        end
        if S.sideHold <= 0 then
            if Cost(-S.side) + 1.2 < Cost(S.side) then S.side, S.sideHold = -S.side, 2 end
        end
        -- hanging around a while: now and then stroll over to the other side, unless the camera can't see it
        if S.idle > S.wander then
            S.wander = 25 + math.random() * 30
            local tn, tw = SpotFor(o, pet, pn, pw, f, -S.side)
            if not CoveredByYou(o, pet, tn - pn, tw - pw, cam) then S.side, S.sideHold = -S.side, 6 end
        end
    end

    -- where it wants to be: behind you and a little to the side
    local tn, tw = SpotFor(o, pet, pn, pw, f, S.side)
    if not S.n or S.fade <= 0.01 or (S.n - tn) ^ 2 + (S.w - tw) ^ 2 > 45 * 45 then
        -- first time, faded out, or you zoomed off: it simply pops into place
        S.n, S.w = tn, tw
        if S.fade <= 0.01 then S.h, S.idle = f, 0 Off() return end
    end
    local dn, dw = tn - S.n, tw - S.w
    local dist = math.sqrt(dn * dn + dw * dw)
    local mySpeed = 0
    if dist > 0.35 then
        mySpeed = math.min(dist * 4, math.max(speed * 1.3, 8))
        if dist > 12 then mySpeed = math.max(mySpeed, speed * 1.6, 14) end   -- falling behind: hurry
        local step = math.min(dist, mySpeed * dt)
        S.n, S.w = S.n + dn / dist * step, S.w + dw / dist * step
        local wantH = Wrap(math.atan2(dw, dn))
        S.h = Wrap(S.h + Diff(wantH, S.h) * math.min(1, dt * 10))
        S.idle = 0
    else
        S.idle = S.idle + dt
        if S.idle > 1.2 then
            -- standing around: look at you for a bit, then turn to face the camera (angled your way)
            local toYou = Wrap(math.atan2(pw - S.w, pn - S.n))
            local wantH = toYou
            if S.idle > 4 then
                local toCam = Wrap(cam + math.pi)
                wantH = Wrap(toCam + Diff(toYou, toCam) * 0.35)
            end
            S.h = Wrap(S.h + Diff(wantH, S.h) * math.min(1, dt * 3))
        end
    end

    -- onto the screen
    local sx, sy, depth, focal = Project(o, S.n - pn, S.w - pw, cam)
    if depth < 1.2 then Off() return end   -- first person, or it's behind the camera
    local size = SpriteSize(o, pet, focal, depth)
    if size > 600 or size < 6 then Off() return end
    F:ClearAllPoints()
    F:SetSize(size, size)
    F:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", sx, sy - size * pet.feet)
    shadow:ClearAllPoints()
    shadow:SetSize(size * pet.shadow, size * pet.shadow * 0.29)
    shadow:SetPoint("CENTER", F, "BOTTOM", 0, size * pet.feet)

    -- see-through when it would cover your character (it's farther away) or stands over a mob
    local alpha = 1
    if CoveredByYou(o, pet, S.n - pn, S.w - pw, cam) then alpha = 0.45
    elseif o.fadeMobs and OverMob(sx, sy, size) then alpha = 0.35 end
    alpha = alpha * S.fade
    T:SetAlpha(alpha)
    shadow:SetAlpha(alpha)

    -- which picture: view angle from its heading vs the camera, walk frame from distance covered
    local rel = Wrap(S.h - cam)
    local k = math.floor(rel / (TAU / ANG) + 0.5) % ANG
    if mySpeed > 0 then
        S.phase = (S.phase + dt * math.min(mySpeed / (pet.stride * o.size), 3.6)) % 1
        SetCell(pet, true, k, math.floor(S.phase * FR) % FR)
    else
        S.phase = 0
        SetCell(pet, false, k, 0)
    end

    if S.debug then
        S.dbg = S.dbg + dt
        if S.dbg > 1 then
            S.dbg = 0
            ns.P(("pet %s: face %s cam %.0f° pos %s dist %.1f view %d zoom %.1f side %s fade %.2f %s"):format(pet.key,
                face and ("%.0f°"):format(math.deg(face)) or "?", math.deg(cam), S.dead and "guessed" or "game", dist, k,
                N(GetCameraZoom and GetCameraZoom()) or -1, S.side == 1 and "left" or "right", S.fade, S.why))
        end
    end
end
F:SetScript("OnUpdate", Tick)

local function Refresh()
    local o = Opt()
    if o and o.enabled and o.show then F:Show() else F:Hide() end
    S.n = nil
end
ns.PetsRefresh = Refresh

-- switch pets; returns the pet or nil
function ns.PetsSet(key)
    local o = Opt()
    local pet = o and (BY_KEY[(key or ""):lower()] or Find(key))
    if not pet then return nil end
    o.pet = pet.key
    o.show = true
    S.fade = 0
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
ev:SetScript("OnEvent", function() S.n = nil S.fade = 0 S.pn, S.pw = 0, 0 C_Timer.After(0.5, Refresh) end)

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
    elseif cmd == "size" and tonumber(a) then
        o.size = math.max(0.3, math.min(3, tonumber(a)))
    elseif cmd == "style" and (a == "wow" or a == "classic") then
        o.style = (a == "wow") and "WoW" or "classic"
        ns.P(a == "wow" and "Pets use the WoW-style models." or "Pets use the classic cartoon models.")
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
        local keep, style = o.pet, o.style
        local db = ns.GetDB()
        db.pets = { migrated = true, pet = keep, style = style }
        Opt()
        ns.P("Your pet is back to the default settings.")
    elseif Find(rest) then
        local pet = ns.PetsSet(Find(rest).key)
        ns.P(pet.name .. " is following you now.")
    else
        ns.P("/upets [on|off] | <pet name> | list | random | size 0.75 | style wow|classic | side auto|left|right | fade swim|indoors|combat|mobs | pitch 18 | height 1.6 | move x y | back 2.4 | turn 1 | debug | reset")
        return
    end
    Refresh()
    if ns.RefreshConfig then ns.RefreshConfig() end
end
ns.PetsCommand = Cmd
SLASH_UGLYUIPETS1, SLASH_UGLYUIPETS2 = "/upets", "/uglypets"
SlashCmdList.UGLYUIPETS = Cmd
