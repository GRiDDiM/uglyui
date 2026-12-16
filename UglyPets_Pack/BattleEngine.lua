-- Ugly Pets Pack - pet battle rules. Pure Lua (no WoW API) so both players' clients run the exact same battle:
-- same seed + same picks = same result, so only the picks travel over the wire.
-- Side 1 is always the challenger, side 2 the one who accepted. The arena is picked at random from the two pets;
-- whoever's arena it is defends and acts second every round.
local ns = UglyUI
if not ns then return end
local B = ns.PET_BATTLE
local E = {}
ns.PetBattleEngine = E

-- Park-Miller RNG: exact in doubles, so every client rolls the same numbers
local function NewRng(seed)
    local s = math.floor(seed) % 2147483647
    if s <= 0 then s = s + 2147483646 end
    local r = {}
    function r.next() s = (s * 16807) % 2147483647 return s end
    function r.float() return r.next() / 2147483647 end
    function r.int(a, b) return a + (r.next() % (b - a + 1)) end
    return r
end
E.NewRng = NewRng

function E.Seed(nonceA, nonceB) return (math.floor(nonceA) * 7919 + math.floor(nonceB)) % 2147483646 + 1 end

local function NewPet(key)
    local d = B.PETS[key]
    if not d then return nil end
    return { key = key, d = d, fam = d.fam, maxhp = d.hp, hp = d.hp, power = d.power, speed = d.speed,
             cd = { 0, 0, 0 }, auras = {}, alive = true }
end

function E.New(keyA, keyB, seed)
    local a, b = NewPet(keyA), NewPet(keyB)
    if not (a and b) then return nil end
    local st = { pets = { a, b }, rng = NewRng(seed), round = 1, over = false }
    st.arenaSide = st.rng.int(1, 2)              -- whose pet's arena we fight in
    st.defender = st.arenaSide
    st.first = 3 - st.defender                   -- the visitor acts first
    st.arena = B.PETS[st.pets[st.arenaSide].key]
    return st
end

local function Aura(p, kind)
    for _, a in ipairs(p.auras) do if a.kind == kind and a.turns > 0 then return a end end
end
local function AddAura(p, a)
    for i, x in ipairs(p.auras) do if x.kind == a.kind then p.auras[i] = a return end end
    p.auras[#p.auras + 1] = a
end
local function Pct(x) return math.floor(x + 0.5) end

function E.Usable(st, side, idx)
    local p = st.pets[side]
    local ab = p.d.abilities[idx]
    return ab and p.cd[idx] <= 0 and p.alive and not st.over
end

-- what a hit would do before rolls (also used by the AI and tooltips)
function E.Damage(att, tgt, base, typ, rngCrit)
    local d = base * (1 + att.power / 20)
    local mult = 1
    if B.STRONG[typ] == tgt.fam then mult = 1.5 elseif B.WEAK[typ] == tgt.fam then mult = 0.66 end
    d = d * mult
    local up = Aura(att, "dmgUp") if up then d = d * (1 + up.pct / 100) end
    local dn = Aura(att, "dmgDown") if dn then d = d * (1 - dn.pct / 100) end
    if att.fam == "Beast" and att.hp < att.maxhp / 2 then d = d * 1.25 end
    if att.dragonBonus then d = d * 1.5 end
    local vu = Aura(tgt, "vuln") if vu then d = d * (1 + vu.pct / 100) end
    local sh = Aura(tgt, "shield") if sh then d = d * (1 - sh.pct / 100) end
    if rngCrit then d = d * 1.5 end
    if tgt.fam == "Magic" then d = math.min(d, tgt.maxhp * 0.35) end
    return math.floor(d), mult
end

local function Heal(p, amt, ev, why)
    if not p.alive or p.undead then return end
    amt = math.floor(math.min(amt, p.maxhp - p.hp))
    if amt <= 0 then return end
    p.hp = p.hp + amt
    ev[#ev + 1] = { t = "heal", side = p.side, amt = amt, why = why, hp = p.hp }
end

local function Kill(st, p, ev)
    if p.hp > 0 or not p.alive or p.undead then return end
    if p.fam == "Mechanical" and not p.revived then
        p.revived = true
        p.hp = Pct(p.maxhp * 0.2)
        ev[#ev + 1] = { t = "revive", side = p.side, hp = p.hp }
        return
    end
    if p.fam == "Undead" and not p.undeadUsed then
        p.undeadUsed, p.undead = true, 2           -- this round and the next
        p.hp = 0
        ev[#ev + 1] = { t = "undead", side = p.side, hp = 0 }
        return
    end
    p.alive = false
    ev[#ev + 1] = { t = "die", side = p.side }
end

local function Hurt(st, att, tgt, amt, ev, typ, crit, mult, dot)
    if not tgt.alive then return 0 end
    if tgt.undead then
        ev[#ev + 1] = { t = "immune", side = tgt.side }
        return 0
    end
    local before = tgt.hp
    tgt.hp = math.max(0, tgt.hp - amt)
    ev[#ev + 1] = { t = dot and "dot" or "hit", side = tgt.side, amt = amt, crit = crit, mult = mult, typ = typ, hp = tgt.hp, aura = dot and dot ~= true and dot or nil }
    if att and not dot then
        if att.fam == "Humanoid" then Heal(att, att.maxhp * 0.04, ev, "passive") end
        if att.fam == "Dragonkin" and before >= tgt.maxhp / 2 and tgt.hp < tgt.maxhp / 2 and tgt.hp > 0 then
            att.dragonNext = true
        end
    end
    Kill(st, tgt, ev)
    return amt
end

local function DodgeChance(att, tgt)
    local c = 0
    if tgt.speed > att.speed then c = math.min(0.06, (tgt.speed - att.speed) / att.speed * 0.25) end
    if tgt.fam == "Flying" and tgt.hp > tgt.maxhp / 2 then c = c + 0.10 end
    local dg = Aura(tgt, "dodge")
    if dg then c = c + dg.pct / 100 end
    return c, dg
end

local function Act(st, side, idx, ev)
    local me, foe = st.pets[side], st.pets[3 - side]
    if not me.alive or st.over then return end
    local stun = Aura(me, "stun")
    if stun then                                     -- a stun costs the pet its next action, then it's gone
        stun.turns = 0
        ev[#ev + 1] = { t = "stunned", side = side, sleep = stun.sleep }
        return
    end
    local ab = idx and me.d.abilities[idx]
    if not ab or me.cd[idx] > 0 then
        ev[#ev + 1] = { t = "pass", side = side }
        return
    end
    me.cd[idx] = (ab.cd or 0) + 1
    ev[#ev + 1] = { t = "use", side = side, idx = idx, name = ab.name, typ = ab.type }
    local eff = ab.effect
    if ab.self and eff then
        if eff.kind == "heal" then Heal(me, me.maxhp * eff.pct / 100, ev)
        else AddAura(me, { kind = eff.kind, pct = eff.pct, base = eff.base, turns = eff.turns, power = me.power, typ = ab.type, from = side, name = ab.name }) end
        ev[#ev + 1] = { t = "aura", side = side, kind = eff.kind, name = ab.name }
        return
    end
    local landed = false
    local total = 0
    for _ = 1, (ab.hits or 1) do
        if foe.alive then
            local acc = (ab.acc or 100) / 100
            local ad = Aura(me, "accDown")
            if ad and me.fam ~= "Elemental" then acc = acc * (1 - ad.pct / 100) end
            local roll = st.rng.float()
            if roll > acc then
                ev[#ev + 1] = { t = "miss", side = 3 - side }
            else
                local dc, dg = DodgeChance(me, foe)
                local droll = st.rng.float()
                if droll < dc then
                    ev[#ev + 1] = { t = "dodge", side = 3 - side }
                    if dg and dg.pct >= 100 then dg.turns = 0 end   -- Peekaboo is spent once it works
                else
                    local crit = st.rng.float() < 0.05
                    local base = ab.base or 0
                    if eff and eff.kind == "execute" and foe.hp < foe.maxhp / 2 then base = base * (1 + eff.pct / 100) end
                    local dmg, mult = E.Damage(me, foe, base, ab.type, crit)
                    total = total + Hurt(st, me, foe, dmg, ev, ab.type, crit, mult)
                    landed = true
                end
            end
        end
    end
    me.dragonBonus = nil
    if landed and eff then
        if eff.kind == "lifesteal" then Heal(me, total * eff.pct / 100, ev, "drain")
        elseif eff.onSelf then
            AddAura(me, { kind = eff.kind, pct = eff.pct, turns = eff.turns }) ev[#ev + 1] = { t = "aura", side = side, kind = eff.kind, name = ab.name }
        elseif eff.kind == "stun" then
            if foe.fam == "Critter" then ev[#ev + 1] = { t = "resist", side = 3 - side, why = "Critter" }
            elseif foe.alive then AddAura(foe, { kind = "stun", turns = 1, sleep = eff.sleep }) ev[#ev + 1] = { t = "aura", side = 3 - side, kind = "stun", name = ab.name } end
        elseif eff.kind == "dot" then
            if foe.fam == "Elemental" then ev[#ev + 1] = { t = "resist", side = 3 - side, why = "Elemental" }
            elseif foe.alive then AddAura(foe, { kind = "dot", base = eff.base, turns = eff.turns, power = me.power, typ = ab.type, from = side, name = ab.name }) ev[#ev + 1] = { t = "aura", side = 3 - side, kind = "dot", name = ab.name } end
        elseif eff.kind == "accDown" and foe.fam == "Elemental" then
            ev[#ev + 1] = { t = "resist", side = 3 - side, why = "Elemental" }
        elseif eff.kind ~= "execute" and foe.alive then
            AddAura(foe, { kind = eff.kind, pct = eff.pct, turns = eff.turns }) ev[#ev + 1] = { t = "aura", side = 3 - side, kind = eff.kind, name = ab.name }
        end
    end
end

local function CheckOver(st, ev)
    if st.over then return true end
    local a, b = st.pets[1].alive, st.pets[2].alive
    if a and b then return false end
    st.over = true
    st.winner = (a and 1) or (b and 2) or 0
    ev[#ev + 1] = { t = "over", winner = st.winner }
    return true
end

-- resolve one round; picks are ability indexes (1-3) or 0 / nil to pass. Returns the event list.
function E.Resolve(st, pickA, pickB)
    local ev = {}
    if st.over then return ev end
    local picks = { pickA, pickB }
    for s = 1, 2 do
        local p = st.pets[s]
        p.side = s
        if p.dragonNext then p.dragonBonus, p.dragonNext = true, nil end
    end
    ev[#ev + 1] = { t = "round", round = st.round }
    for _, s in ipairs({ st.first, 3 - st.first }) do
        Act(st, s, picks[s], ev)
        if CheckOver(st, ev) then return ev end
    end
    -- end of round: lingering effects tick, then everything counts down
    for _, s in ipairs({ st.first, 3 - st.first }) do
        local p = st.pets[s]
        for _, a in ipairs(p.auras) do
            if a.turns > 0 and p.alive then
                if a.kind == "dot" then
                    local att = st.pets[a.from]
                    local d = E.Damage({ power = a.power, fam = "", hp = 1, maxhp = 1, auras = {} }, p, a.base, a.typ)
                    if p.fam == "Aquatic" then d = math.floor(d / 2) end
                    Hurt(st, att, p, d, ev, a.typ, false, 1, a.name or true)
                elseif a.kind == "hot" then
                    Heal(p, a.base * (1 + a.power / 20), ev, a.name or "hot")
                end
            end
        end
        if CheckOver(st, ev) then return ev end
    end
    for s = 1, 2 do
        local p = st.pets[s]
        for i = 1, 3 do if p.cd[i] > 0 then p.cd[i] = p.cd[i] - 1 end end
        local keep = {}
        for _, a in ipairs(p.auras) do
            if a.kind ~= "stun" then a.turns = a.turns - 1 end   -- stuns last until they cost an action
            if a.turns > 0 then keep[#keep + 1] = a end
        end
        p.auras = keep
        if p.undead then
            p.undead = p.undead - 1
            if p.undead <= 0 then p.undead = nil p.alive = false ev[#ev + 1] = { t = "die", side = s } end
        end
    end
    CheckOver(st, ev)
    st.round = st.round + 1
    if st.round > 40 and not st.over then   -- sudden death: whoever has more health left wins
        st.over = true
        local a, b = st.pets[1].hp / st.pets[1].maxhp, st.pets[2].hp / st.pets[2].maxhp
        st.winner = a > b and 1 or b > a and 2 or 0
        ev[#ev + 1] = { t = "over", winner = st.winner, timeout = true }
    end
    return ev
end

-- computer opponent: heal when low, otherwise the best usable hit (with a little randomness from its own RNG)
function E.AIPick(st, side, rng)
    local me, foe = st.pets[side], st.pets[3 - side]
    local best, bestScore = 0, -1
    for i, ab in ipairs(me.d.abilities) do
        if E.Usable(st, side, i) then
            local score
            local eff = ab.effect
            if ab.self and eff then
                if eff.kind == "heal" or eff.kind == "hot" then score = (me.hp < me.maxhp * 0.45) and 900 or 10
                elseif eff.kind == "shield" or eff.kind == "dodge" then score = (me.hp < me.maxhp * 0.6) and 400 or 120
                else score = 260 end
            else
                local d = E.Damage(me, foe, (ab.base or 0) * (ab.hits or 1), ab.type) * (ab.acc or 100) / 100
                score = d + (eff and 60 or 0)
            end
            score = score * (0.85 + rng.float() * 0.3)
            if score > bestScore then best, bestScore = i, score end
        end
    end
    return best
end

-- tooltip helper: "Strong vs X, weak vs Y"
function E.Matchup(typ)
    return B.STRONG[typ], B.WEAK[typ]
end
