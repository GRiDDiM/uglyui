-- Ugly Pets Pack - pet battles: the battle panel, challenges between UglyUI players, and practice vs the computer.
-- Only the picks travel (hidden addon whispers, prefix "UglyPets"); both clients run BattleEngine.lua with the same seed.
--   BC|id|pet|nonce        challenge          BA|id|pet|nonce   accept (both nonces make the seed)
--   BD|id|reason           decline            BP|id|round|pick  a pick for that round (0 = pass)
--   BF|id                  forfeit
local ns = UglyUI
if not ns or not ns.PET_BATTLE or not ns.PetBattleEngine then return end
local B, E = ns.PET_BATTLE, ns.PetBattleEngine
local Send = ns.PetsSend or function() end
local ANG = 16
local TURN_TIME, OPP_TIME = 45, 120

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
    return B.PETS[k] and k or "uggo"
end
local function PetName(key) local d = ns.PETS_BY_KEY and ns.PETS_BY_KEY[key] return d and d.name or key end
local function Fam(fam) return ("|c%s%s|r"):format(B.COLORS[fam] or "ffffffff", fam) end
local function Rand(n) return math.random(1, n) end

---------------------------------------------------------------------------
-- panel
---------------------------------------------------------------------------
local function MakeBar(parent, right)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(200, 14)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.2, 0.85, 0.3)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints() bar.bg:SetColorTexture(0, 0, 0, 0.6)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER")
    bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.name:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", bar, right and "TOPRIGHT" or "TOPLEFT", 0, 3)
    bar.auras = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.auras:SetPoint(right and "TOPRIGHT" or "TOPLEFT", bar, right and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -3)
    return bar
end

local function Float(sprite, text, r, g, b)
    local fs = F:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("BOTTOM", sprite, "TOP", 0, -20)
    fs:SetText(text) fs:SetTextColor(r, g, b)
    local t = 0
    local h = CreateFrame("Frame", nil, F)
    h:SetScript("OnUpdate", function(self, el)
        t = t + el
        fs:SetPoint("BOTTOM", sprite, "TOP", 0, -20 + t * 40)
        fs:SetAlpha(math.max(0, 1 - t / 1.1))
        if t > 1.1 then fs:Hide() self:SetScript("OnUpdate", nil) end
    end)
end

local anims = {}
local function Tween(sprite, dx)
    local t = 0
    anims[sprite] = anims[sprite] or CreateFrame("Frame", nil, F)
    anims[sprite]:SetScript("OnUpdate", function(self, el)
        t = t + el
        local k = t < 0.15 and t / 0.15 or math.max(0, 1 - (t - 0.15) / 0.2)
        sprite:SetPoint("BOTTOM", F.arena, "BOTTOMLEFT", sprite.homeX + dx * k, sprite.homeY)
        if t > 0.35 then self:SetScript("OnUpdate", nil) end
    end)
end

local function Flash(sprite, r, g, b)
    sprite:SetVertexColor(r, g, b)
    C_Timer.After(0.22, function() sprite:SetVertexColor(1, 1, 1) end)
end

local function Build()
    if F then return end
    F = CreateFrame("Frame", "UglyPetBattleFrame", UIParent, "BackdropTemplate")
    F:SetSize(520, 400)
    F:SetPoint("CENTER", 0, 60)
    F:SetFrameStrata("DIALOG") F:SetToplevel(true)
    F:SetMovable(true) F:EnableMouse(true) F:RegisterForDrag("LeftButton")
    F:SetScript("OnDragStart", F.StartMoving) F:SetScript("OnDragStop", F.StopMovingOrSizing)
    F:SetClampedToScreen(true)
    if F.SetBackdrop then
        F:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        F:SetBackdropColor(0.05, 0.05, 0.08, 0.97) F:SetBackdropBorderColor(0.55, 0.9, 0.4, 1)
    end
    F.arena = F:CreateTexture(nil, "BACKGROUND", nil, 1)
    F.arena:SetSize(512, 256) F.arena:SetPoint("TOP", 0, -4)
    F.title = F:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    F.title:SetPoint("TOP", F.arena, "TOP", 0, -6)
    F.sub = F:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    F.sub:SetPoint("TOP", F.title, "BOTTOM", 0, -2)
    F.bars = { MakeBar(F, false), MakeBar(F, true) }
    F.bars[1]:SetPoint("TOPLEFT", F.arena, "TOPLEFT", 12, -58)
    F.bars[2]:SetPoint("TOPRIGHT", F.arena, "TOPRIGHT", -12, -58)
    F.sprites = {}
    for i, x in ipairs({ 130, 382 }) do
        local s = F:CreateTexture(nil, "ARTWORK")
        s:SetSize(150, 150)
        s.homeX, s.homeY = x, 0
        F.sprites[i] = s
    end
    F.close = CreateFrame("Button", nil, F, "UIPanelCloseButton")
    F.close:SetPoint("TOPRIGHT", 2, 2)
    F.close:SetScript("OnClick", function()
        if cur and not cur.st.over and cur.mode == "pvp" then StaticPopup_Show("UGLYPETS_FORFEIT") return end
        cur = nil F:Hide()
    end)
    F.abil = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
        b:SetSize(162, 34)
        b:SetPoint("TOPLEFT", F.arena, "BOTTOMLEFT", 4 + (i - 1) * 170, -8)
        b:SetScript("OnClick", function() ns.PetBattlePick(i) end)
        b:SetScript("OnEnter", function(self) ns.PetBattleTip(self, i) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        F.abil[i] = b
    end
    F.pass = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
    F.pass:SetSize(80, 22) F.pass:SetPoint("TOPLEFT", F.abil[1], "BOTTOMLEFT", 0, -6)
    F.pass:SetText("Pass") F.pass:SetScript("OnClick", function() ns.PetBattlePick(0) end)
    F.forfeit = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
    F.forfeit:SetSize(80, 22) F.forfeit:SetPoint("LEFT", F.pass, "RIGHT", 6, 0)
    F.forfeit:SetText("Forfeit")
    F.forfeit:SetScript("OnClick", function()
        if not cur then return end
        if cur.st.over then
            if cur.mode == "practice" then ns.PetBattlePractice() end   -- "Again"
            return
        end
        StaticPopup_Show("UGLYPETS_FORFEIT")
    end)
    F.status = F:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    F.status:SetPoint("LEFT", F.forfeit, "RIGHT", 12, 0)
    F.status:SetPoint("RIGHT", F, "RIGHT", -10, 0) F.status:SetJustifyH("LEFT")
    F.log = {}
    for i = 1, 3 do
        local fs = F:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", F.pass, "BOTTOMLEFT", 2, -6 - (i - 1) * 14)
        fs:SetPoint("RIGHT", F, "RIGHT", -10, 0) fs:SetJustifyH("LEFT")
        F.log[i] = fs
    end
    F:Hide()
end

local function Log(text)
    if not F then return end
    cur.lines = cur.lines or {}
    table.insert(cur.lines, 1, text)
    for i = 1, 3 do F.log[i]:SetText(cur.lines[i] or "") F.log[i]:SetAlpha(i == 1 and 1 or 0.65) end
end

-- my pet on the left facing right, theirs on the right facing left
local function ScreenSlot(side) return side == cur.mySide and 1 or 2 end

local function SetSprite(slot, key)
    local s = F.sprites[slot]
    local def = ns.PETS_BY_KEY and ns.PETS_BY_KEY[key]
    if ns.PetsLook and def then def = ns.PetsLook(def) end
    if not def then s:Hide() return end
    s:SetTexture(def.idle)
    local col = slot == 1 and 12 or 4
    local hy = 0.5 / 128
    s:SetTexCoord(col / ANG + 0.5 / 2048, (col + 1) / ANG - 0.5 / 2048, hy, 1 - hy)
    local size = math.min(170, 120 * (def.height or 1) * (def.cellScale or 1.2))
    s:SetSize(size, size)
    s.homeY = 41 - size * (def.feet or 0.1)
    s:ClearAllPoints()
    s:SetPoint("BOTTOM", F.arena, "BOTTOMLEFT", s.homeX, s.homeY)
    s:SetVertexColor(1, 1, 1) s:SetAlpha(1) s:Show()
end

local AURA_NAMES = { dot = "burning", hot = "healing", stun = "stunned", dodge = "dodgy", dmgUp = "fired up", dmgDown = "weakened",
                     accDown = "blinded", vuln = "exposed", shield = "shielded" }
local function Refresh()
    if not (F and cur) then return end
    local st = cur.st
    for side = 1, 2 do
        local p = st.pets[side]
        local bar = F.bars[ScreenSlot(side)]
        bar:SetMinMaxValues(0, p.maxhp) bar:SetValue(p.hp)
        local frac = p.hp / p.maxhp
        bar:SetStatusBarColor(frac > 0.5 and 0.2 or 0.9, frac > 0.25 and 0.8 or 0.2, 0.2)
        bar.text:SetText(("%d / %d"):format(p.hp, p.maxhp))
        local owner = side == cur.mySide and "You" or (cur.oppName or "Computer")
        bar.name:SetText(("%s's %s  %s"):format(owner, PetName(p.key), Fam(p.fam)))
        local a = {}
        for _, x in ipairs(p.auras) do if x.turns > 0 then a[#a + 1] = AURA_NAMES[x.kind] or x.kind end end
        if p.undead then a[#a + 1] = "won't stay down" end
        bar.auras:SetText(table.concat(a, ", "))
        if not p.alive then F.sprites[ScreenSlot(side)]:SetAlpha(0.35) end
    end
    local me = st.pets[cur.mySide]
    local busy = cur.playing or st.over or cur.picks[st.round] and cur.picks[st.round][cur.mySide] ~= nil
    for i = 1, 3 do
        local ab = me.d.abilities[i]
        local b = F.abil[i]
        b:SetText(me.cd[i] > 0 and ("%s (%d)"):format(ab.name, me.cd[i]) or ab.name)
        b:SetEnabled(not busy and E.Usable(st, cur.mySide, i))
    end
    F.pass:SetEnabled(not busy)
    F.forfeit:SetText(st.over and (cur.mode == "practice" and "Again" or "Done") or "Forfeit")
    F.forfeit:SetEnabled(not (st.over and cur.mode ~= "practice"))
    if st.over then
        local w = st.winner
        F.status:SetText(w == cur.mySide and "|cff66ff66You win!|r" or w == 0 and "Draw!" or "|cffff5555You lose.|r")
    elseif cur.playing then F.status:SetText("")
    elseif busy then F.status:SetText("Waiting for " .. (cur.oppName or "the computer") .. "...")
    else F.status:SetText(("Round %d - pick a move"):format(st.round)) end
end

function ns.PetBattleTip(btn, i)
    if not cur then return end
    local st = cur.st
    local me, foe = st.pets[cur.mySide], st.pets[3 - cur.mySide]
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
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- playing a round's events
---------------------------------------------------------------------------
local function Who(side)
    local owner = side == cur.mySide and "Your" or ((cur.oppName or "Computer") .. "'s")
    return owner .. " " .. PetName(cur.st.pets[side].key)
end
local function Show(e)
    local sl = e.side and ScreenSlot(e.side)
    local spr = sl and F.sprites[sl]
    if e.t == "use" then
        Log(("%s uses %s."):format(Who(e.side), e.name))
        Tween(spr, sl == 1 and 40 or -40)
    elseif e.t == "hit" or e.t == "dot" then
        local tag = (e.crit and " Critical!" or "") .. ((e.mult or 1) > 1 and " Strong!" or (e.mult or 1) < 1 and " Weak..." or "")
        Float(spr, "-" .. e.amt, 1, (e.mult or 1) > 1 and 0.4 or 0.9, 0.3)
        Flash(spr, 1, 0.3, 0.3)
        if e.t == "dot" then Log(("%s takes %d lingering damage."):format(Who(e.side), e.amt))
        elseif tag ~= "" then Log(("%d damage.%s"):format(e.amt, tag)) end
    elseif e.t == "heal" then Float(spr, "+" .. e.amt, 0.3, 1, 0.4) Flash(spr, 0.5, 1, 0.5)
    elseif e.t == "miss" then Float(spr, "Miss", 0.8, 0.8, 0.8) Log("It missed!")
    elseif e.t == "dodge" then Float(spr, "Dodge", 0.6, 0.9, 1) Log(Who(e.side) .. " dodged!")
    elseif e.t == "stunned" then Log(Who(e.side) .. (e.sleep and " is fast asleep." or " is stunned and can't move."))
    elseif e.t == "pass" then Log(Who(e.side) .. " waits.")
    elseif e.t == "resist" then Float(spr, "Immune", 0.8, 0.8, 1) Log(Who(e.side) .. " shrugs it off (" .. e.why .. ").")
    elseif e.t == "immune" then Float(spr, "Immune", 0.8, 0.8, 1)
    elseif e.t == "revive" then Flash(spr, 0.4, 0.8, 1) Log(Who(e.side) .. " reboots with 20% health! (Mechanical)")
    elseif e.t == "undead" then Log(Who(e.side) .. " refuses to stay down for one more round! (Undead)")
    elseif e.t == "die" then spr:SetAlpha(0.35) Log(Who(e.side) .. " is defeated.")
    elseif e.t == "over" then
        local w = e.winner
        Log(w == 0 and "It's a draw!" or (Who(w) .. " wins" .. (e.timeout and " on health left!" or "!")))
        if cur.mode == "pvp" then
            local rec = Opt()
            rec.battleWins = (rec.battleWins or 0) + (w == cur.mySide and 1 or 0)
            rec.battleLosses = (rec.battleLosses or 0) + ((w ~= cur.mySide and w ~= 0) and 1 or 0)
            ns.P(("Pet battle vs %s: %s (record %d-%d)"):format(cur.oppName or "?", w == cur.mySide and "you won" or w == 0 and "draw" or "you lost",
                rec.battleWins, rec.battleLosses))
        end
    end
end
local SKIP = { round = true, aura = true }
local function Play(events)
    cur.playing = true
    Refresh()
    local i = 0
    local function Step()
        if not cur then return end
        i = i + 1
        local e = events[i]
        if not e then cur.playing = false Refresh() ns.PetBattleTimer() return end
        Show(e)
        Refresh()
        if cur and cur.playing then C_Timer.After(SKIP[e.t] and 0 or 0.55, Step) end
    end
    Step()
end

local function TryResolve()
    local st = cur.st
    local p = cur.picks[st.round]
    if not p or p[1] == nil or p[2] == nil or cur.playing then return end
    cur.picks[st.round] = nil
    local ev = E.Resolve(st, p[1], p[2])
    Play(ev)
end

function ns.PetBattleTimer()
    if not cur or cur.st.over then return end
    local round = cur.st.round
    cur.timerRound = round
    C_Timer.After(TURN_TIME, function()
        if cur and cur.timerRound == round and cur.st.round == round and not cur.playing then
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
                    Refresh()
                end
            end
        end)
    end
end

function ns.PetBattlePick(idx)
    if not cur or cur.st.over or cur.playing then return end
    local st = cur.st
    if idx > 0 and not E.Usable(st, cur.mySide, idx) then return end
    local r = st.round
    cur.picks[r] = cur.picks[r] or {}
    if cur.picks[r][cur.mySide] ~= nil then return end
    cur.picks[r][cur.mySide] = idx
    if cur.mode == "pvp" then
        Send(("BP|%s|%d|%d"):format(cur.id, r, idx), "WHISPER", cur.oppSender)
    else
        cur.picks[r][3 - cur.mySide] = E.AIPick(st, 3 - cur.mySide, cur.ai)
    end
    Refresh()
    TryResolve()
end

local function Start(mode, keyA, keyB, seed, mySide, opp)
    Build()
    local st = E.New(keyA, keyB, seed)
    if not st then ns.P("That pet can't battle.") return end
    cur = { mode = mode, st = st, mySide = mySide, picks = {}, ai = E.NewRng(seed + 99), lines = {} }
    if opp then cur.id, cur.oppSender, cur.oppName = opp.id, opp.sender, opp.name end
    F.arena:SetTexture(st.arena.arenaTex)
    F.arena:SetTexCoord(0, 1, 0, 1)
    local defOwner = st.defender == mySide and "you" or (cur.oppName or "the computer")
    F.title:SetText(st.arena.arena)
    F.sub:SetText(("%s's arena - %s %s second"):format(PetName(st.pets[st.arenaSide].key), defOwner == "you" and "you" or defOwner,
        defOwner == "you" and "defend and go" or "defends and goes"))
    for side = 1, 2 do SetSprite(ScreenSlot(side), st.pets[side].key) end
    for i = 1, 3 do F.log[i]:SetText("") end
    Log(("%s vs %s!"):format(Who(mySide), Who(3 - mySide)))
    F:Show() F:Raise()
    Refresh()
    ns.PetBattleTimer()
end

function ns.PetBattlePractice()
    if cur and not cur.st.over and cur.mode == "pvp" then ns.P("Finish your battle first.") return end
    local mine = MyPet()
    local keys = {}
    for k in pairs(B.PETS) do if k ~= mine then keys[#keys + 1] = k end end
    table.sort(keys)
    local foe = keys[Rand(#keys)]
    Start("practice", mine, foe, Rand(2147483000), 1, nil)
end

---------------------------------------------------------------------------
-- challenges
---------------------------------------------------------------------------
local function NewId() return tostring(Rand(899999) + 100000) end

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
    pending = { id = NewId(), nonce = Rand(2000000000), sender = u.sender, name = who, t = GetTime() }
    Send(("BC|%s|%s|%d"):format(pending.id, MyPet(), pending.nonce), "WHISPER", u.sender)
    ns.P(("Challenged %s to a pet battle with your %s..."):format(who, PetName(MyPet())))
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
        Send(("BA|%s|%s|%d"):format(c.id, MyPet(), nonce), "WHISPER", c.sender)
        Start("pvp", c.pet, MyPet(), E.Seed(c.nonce, nonce), 2, { id = c.id, sender = c.sender, name = c.name })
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
            Show({ t = "over", winner = 3 - cur.mySide })
        end
        cur = nil
        if F then F:Hide() end
    end,
}

local REASONS = { no = "said no", busy = "is busy", timeout = "didn't answer", nopack = "needs the Ugly Pets Pack", pet = "has a pet that can't battle" }
function ns.PetsBattleMsg(cmd, f, sender, who)
    local id = f[2]
    if cmd == "BC" then
        if (cur and not cur.st.over) or incoming or pending or (InCombatLockdown and InCombatLockdown()) then
            Send("BD|" .. (id or "") .. "|busy", "WHISPER", sender) return
        end
        local pet, nonce = f[3], tonumber(f[4])
        if not (pet and B.PETS[pet] and nonce) then Send("BD|" .. (id or "") .. "|pet", "WHISPER", sender) return end
        incoming = { id = id, pet = pet, nonce = nonce, sender = sender, name = who }
        StaticPopup_Show("UGLYPETS_CHALLENGE", ("%s challenges you to a pet battle!\n\nTheir %s vs your %s."):format(who, PetName(pet), PetName(MyPet())))
    elseif cmd == "BA" then
        if not (pending and pending.id == id) then return end
        local pet, nonce = f[3], tonumber(f[4])
        local p = pending
        pending = nil
        if not (pet and B.PETS[pet] and nonce) then return end
        Start("pvp", MyPet(), pet, E.Seed(p.nonce, nonce), 1, { id = id, sender = sender, name = who })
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
            Show({ t = "over", winner = cur.mySide })
            Log(who .. " forfeits.")
            Refresh()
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
