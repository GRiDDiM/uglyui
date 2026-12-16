-- Ugly Pets Pack - pet battle data: families, passives, stats, abilities and arenas.
-- Loosely modeled on retail pet battles: ten families, each strong against one and weak against another,
-- damage = base * (1 + power / 20), strong hits x1.5, weak hits x0.66.
local ns = UglyUI
if not ns then return end
local A = "Interface\\AddOns\\UglyPets_Pack\\media\\"

local B = {}
ns.PET_BATTLE = B

-- attack type -> family it's strong against / weak against
B.STRONG = { Humanoid = "Dragonkin", Dragonkin = "Magic", Flying = "Aquatic", Undead = "Humanoid", Critter = "Undead",
             Magic = "Flying", Elemental = "Mechanical", Beast = "Critter", Aquatic = "Elemental", Mechanical = "Beast" }
B.WEAK   = { Humanoid = "Beast", Dragonkin = "Undead", Flying = "Dragonkin", Undead = "Aquatic", Critter = "Humanoid",
             Magic = "Mechanical", Elemental = "Critter", Beast = "Flying", Aquatic = "Magic", Mechanical = "Elemental" }
B.COLORS = { Humanoid = "ffd8b050", Dragonkin = "ffe0562e", Flying = "fff0e070", Undead = "ffa58ad0", Critter = "ffc89a6a",
             Magic = "ffc070ff", Elemental = "ffff9030", Beast = "ffd07040", Aquatic = "ff50b8ff", Mechanical = "ffa8b0b8" }
B.PASSIVE = {
    Humanoid   = "Heals 4% of its max health after it deals damage.",
    Dragonkin  = "After it drops a foe below half health, it hits 50% harder next round.",
    Flying     = "10% more likely to dodge while above half health.",
    Undead     = "When killed, it keeps fighting for one more round and can't be hurt.",
    Critter    = "Can't be stunned or put to sleep.",
    Magic      = "No single hit can take more than 35% of its max health.",
    Elemental  = "Ignores lingering damage and accuracy debuffs.",
    Beast      = "Hits 25% harder below half health.",
    Aquatic    = "Lingering damage on it is halved.",
    Mechanical = "Comes back once with 20% health when defeated.",
}

-- abilities: type, base damage, accuracy %, cooldown (rounds), hits; effect kinds:
--   dot / hot {base, turns}   heal {pct of max}   stun {turns}   dodge {pct, turns}   dmgUp / dmgDown / accDown / vuln / shield {pct, turns}
--   lifesteal {pct of damage dealt}   execute {pct bonus when the target is below half}
-- self = the effect lands on the user; otherwise on the target.
B.PETS = {
    uggo = { fam = "Mechanical", hp = 1800, power = 255, speed = 230, arena = "The Scrapyard",
        abilities = {
            { name = "Zap", type = "Mechanical", base = 20, acc = 100, cd = 0, desc = "A quick jolt from his antenna." },
            { name = "Overcharge Beam", type = "Elemental", base = 34, acc = 85, cd = 3, desc = "His big eye fires a crackling beam." },
            { name = "Repair Bot", type = "Mechanical", cd = 4, self = true, effect = { kind = "heal", pct = 30 }, desc = "Patches himself up for 30% of his max health." },
        } },
    maxwell = { fam = "Humanoid", hp = 1800, power = 270, speed = 265, arena = "The Nursery",
        abilities = {
            { name = "Tiny Fists", type = "Humanoid", base = 20, acc = 100, cd = 0, desc = "Flailing baby punches." },
            { name = "Tantrum", type = "Humanoid", base = 10, acc = 80, cd = 3, hits = 3, desc = "Three wild swings. Each one can miss." },
            { name = "Peekaboo", type = "Humanoid", cd = 4, self = true, effect = { kind = "dodge", pct = 100, turns = 2 }, desc = "Hides behind his hands and dodges the next attack (until the end of next round)." },
        } },
    biscuit = { fam = "Beast", hp = 1700, power = 280, speed = 290, arena = "The Backyard",
        abilities = {
            { name = "Bite", type = "Beast", base = 20, acc = 100, cd = 0, desc = "A nip from those little teeth." },
            { name = "Zoomies", type = "Beast", base = 26, acc = 95, cd = 3, effect = { kind = "dodge", pct = 35, turns = 2, onSelf = true }, desc = "Hits, then zooms around: 35% dodge for 2 rounds." },
            { name = "Puppy Eyes", type = "Critter", cd = 4, effect = { kind = "dmgDown", pct = 50, turns = 2 }, desc = "Nobody can stay mad: the foe deals 50% less damage for 2 rounds." },
        } },
    gizmo = { fam = "Critter", hp = 1750, power = 290, speed = 310, arena = "The Living Room",
        abilities = {
            { name = "Scratch", type = "Critter", base = 20, acc = 100, cd = 0, desc = "Claws out." },
            { name = "Pounce", type = "Beast", base = 30, acc = 90, cd = 3, effect = { kind = "execute", pct = 50 }, desc = "A big leap. 50% more damage if the foe is below half health." },
            { name = "Knock It Off The Table", type = "Critter", base = 14, acc = 90, cd = 5, effect = { kind = "stun", turns = 1 }, desc = "Swats the foe off its feet: stunned for a round." },
        } },
    ember = { fam = "Dragonkin", hp = 1850, power = 305, speed = 250, arena = "The Volcano",
        abilities = {
            { name = "Tail Swipe", type = "Dragonkin", base = 20, acc = 100, cd = 0, desc = "A swing of the spiky tail." },
            { name = "Little Flame", type = "Elemental", base = 16, acc = 95, cd = 3, effect = { kind = "dot", base = 7, turns = 3 }, desc = "A puff of fire that burns for 3 more rounds." },
            { name = "Roar", type = "Dragonkin", cd = 4, self = true, effect = { kind = "dmgUp", pct = 50, turns = 2 }, desc = "A tiny roar: 50% more damage for 2 rounds." },
        } },
    sprout = { fam = "Magic", hp = 2000, power = 285, speed = 240, arena = "The Mushroom Grove",
        abilities = {
            { name = "Spore Puff", type = "Magic", base = 20, acc = 100, cd = 0, desc = "A cloud of glittering spores." },
            { name = "Mushroom Ring", type = "Elemental", cd = 4, self = true, effect = { kind = "hot", base = 22, turns = 3 }, desc = "Grows a fairy ring that heals for 3 rounds." },
            { name = "Sleepy Spores", type = "Magic", base = 10, acc = 90, cd = 5, effect = { kind = "stun", turns = 1, sleep = true }, desc = "The foe dozes off for a round." },
        } },
    waddles = { fam = "Flying", hp = 1750, power = 285, speed = 300, arena = "The Frozen Shore",
        abilities = {
            { name = "Peck", type = "Flying", base = 20, acc = 100, cd = 0, desc = "Pointy beak, surprisingly rude." },
            { name = "Belly Slide", type = "Aquatic", base = 32, acc = 90, cd = 3, desc = "Toboggans straight into the foe." },
            { name = "Snowball", type = "Aquatic", base = 14, acc = 100, cd = 4, effect = { kind = "accDown", pct = 30, turns = 2 }, desc = "Snow in the eyes: the foe's accuracy drops 30% for 2 rounds." },
        } },
    bones = { fam = "Undead", hp = 1700, power = 275, speed = 255, arena = "The Graveyard",
        abilities = {
            { name = "Bone Bonk", type = "Undead", base = 20, acc = 100, cd = 0, desc = "Hits it with his own arm." },
            { name = "Rattle", type = "Undead", base = 24, acc = 95, cd = 3, effect = { kind = "lifesteal", pct = 50 }, desc = "A spooky rattle that heals him for half the damage." },
            { name = "Haunt", type = "Undead", base = 6, acc = 100, cd = 4, effect = { kind = "dot", base = 10, turns = 4 }, desc = "A ghostly chill for 4 rounds." },
        } },
    ribbit = { fam = "Aquatic", hp = 1950, power = 290, speed = 265, arena = "The Swamp",
        abilities = {
            { name = "Tongue Lash", type = "Aquatic", base = 20, acc = 100, cd = 0, desc = "Thwap!" },
            { name = "Bubble Burst", type = "Aquatic", base = 32, acc = 85, cd = 3, desc = "A big wet bubble pops in the foe's face." },
            { name = "Swamp Mud", type = "Aquatic", base = 8, acc = 100, cd = 4, effect = { kind = "dmgDown", pct = 25, turns = 3 }, desc = "Muddies the foe: 25% less damage for 3 rounds." },
        } },
    gloop = { fam = "Elemental", hp = 2300, power = 300, speed = 225, arena = "The Slime Cavern",
        abilities = {
            { name = "Squish", type = "Elemental", base = 22, acc = 100, cd = 0, desc = "Splat." },
            { name = "Acid Splash", type = "Elemental", base = 14, acc = 95, cd = 4, effect = { kind = "vuln", pct = 25, turns = 2 }, desc = "Melts the foe's guard: it takes 25% more damage for 2 rounds." },
            { name = "Jelly Shield", type = "Elemental", cd = 4, self = true, effect = { kind = "shield", pct = 50, turns = 2 }, desc = "Wobbly armor: takes 50% less damage for 2 rounds." },
        } },
}
for key, p in pairs(B.PETS) do p.key = key; p.arenaTex = A .. "arena_" .. key end
