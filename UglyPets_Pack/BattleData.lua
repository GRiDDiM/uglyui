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
    sprout = { fam = "Magic", hp = 1900, power = 270, speed = 240, arena = "The Mushroom Grove",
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

    -- the second ten (one more per family)
    pip = { fam = "Humanoid", hp = 1900, power = 280, speed = 255, arena = "The Castle Courtyard",
        abilities = {
            { name = "Sword Swing", type = "Humanoid", base = 20, acc = 100, cd = 0, desc = "A brave little slash." },
            { name = "Heroic Charge", type = "Beast", base = 30, acc = 90, cd = 3, desc = "Charges in with his tiny lance." },
            { name = "Shield Wall", type = "Humanoid", cd = 4, self = true, effect = { kind = "shield", pct = 40, turns = 2 }, desc = "Hides behind his shield: 40% less damage for 2 rounds." },
        } },
    frosty = { fam = "Dragonkin", hp = 1850, power = 310, speed = 270, arena = "The Ice Cave",
        abilities = {
            { name = "Frost Claw", type = "Dragonkin", base = 20, acc = 100, cd = 0, desc = "Icy little claws." },
            { name = "Frost Breath", type = "Elemental", base = 18, acc = 95, cd = 3, effect = { kind = "dmgDown", pct = 25, turns = 2 }, desc = "A chilly blast: the foe deals 25% less damage for 2 rounds." },
            { name = "Ice Shell", type = "Aquatic", cd = 4, self = true, effect = { kind = "shield", pct = 50, turns = 2 }, desc = "Freezes a shell around himself: 50% less damage for 2 rounds." },
        } },
    hoot = { fam = "Flying", hp = 1700, power = 290, speed = 315, arena = "The Moonlit Forest",
        abilities = {
            { name = "Talon Swipe", type = "Flying", base = 20, acc = 100, cd = 0, desc = "Sharp little talons." },
            { name = "Night Swoop", type = "Flying", base = 30, acc = 90, cd = 3, desc = "Dives out of the dark." },
            { name = "Hypnotize", type = "Magic", base = 8, acc = 90, cd = 5, effect = { kind = "stun", turns = 1, sleep = true }, desc = "Big owl eyes: the foe falls asleep for a round." },
        } },
    wraps = { fam = "Undead", hp = 1800, power = 285, speed = 235, arena = "The Tomb",
        abilities = {
            { name = "Bandage Whip", type = "Undead", base = 20, acc = 100, cd = 0, desc = "Thwacks with a loose bandage." },
            { name = "Tomb Curse", type = "Magic", base = 6, acc = 100, cd = 4, effect = { kind = "dot", base = 9, turns = 4 }, desc = "An ancient curse that hurts for 4 rounds." },
            { name = "Rewrap", type = "Undead", cd = 4, self = true, effect = { kind = "heal", pct = 30 }, desc = "Wraps himself up fresh: heals 30% of his max health." },
        } },
    nugget = { fam = "Critter", hp = 1650, power = 285, speed = 320, arena = "The Hamster Cage",
        abilities = {
            { name = "Nibble", type = "Critter", base = 20, acc = 100, cd = 0, desc = "Tiny teeth, big attitude." },
            { name = "Hamster Wheel", type = "Critter", base = 9, acc = 85, cd = 3, hits = 3, desc = "Spins in at full speed: three hits that can each miss." },
            { name = "Stuff Cheeks", type = "Beast", cd = 4, self = true, effect = { kind = "hot", base = 18, turns = 3 }, desc = "Munches snacks from his cheeks: heals for 3 rounds." },
        } },
    glimmer = { fam = "Magic", hp = 1750, power = 305, speed = 290, arena = "The Crystal Grotto",
        abilities = {
            { name = "Sparkle Bolt", type = "Magic", base = 20, acc = 100, cd = 0, desc = "A zap of fairy light." },
            { name = "Crystal Shard", type = "Elemental", base = 30, acc = 90, cd = 3, desc = "Flings a sharp crystal." },
            { name = "Pixie Dust", type = "Magic", base = 6, acc = 100, cd = 4, effect = { kind = "accDown", pct = 40, turns = 2 }, desc = "Glittery dust in the eyes: the foe's accuracy drops 40% for 2 rounds." },
        } },
    pebble = { fam = "Elemental", hp = 2400, power = 285, speed = 210, arena = "The Quarry",
        abilities = {
            { name = "Rock Punch", type = "Elemental", base = 22, acc = 100, cd = 0, desc = "A heavy stone fist." },
            { name = "Boulder Toss", type = "Elemental", base = 34, acc = 80, cd = 3, desc = "Throws a boulder. Hard to aim." },
            { name = "Harden", type = "Elemental", cd = 4, self = true, effect = { kind = "shield", pct = 50, turns = 2 }, desc = "Turns to solid rock: 50% less damage for 2 rounds." },
        } },
    bandit = { fam = "Beast", hp = 1750, power = 285, speed = 300, arena = "The Back Alley",
        abilities = {
            { name = "Swipe", type = "Beast", base = 20, acc = 100, cd = 0, desc = "Quick little claws." },
            { name = "Pickpocket", type = "Humanoid", base = 18, acc = 100, cd = 3, effect = { kind = "lifesteal", pct = 50 }, desc = "Steals a snack mid-hit: heals for half the damage." },
            { name = "Trash Toss", type = "Critter", base = 14, acc = 95, cd = 4, effect = { kind = "vuln", pct = 25, turns = 2 }, desc = "A banana peel to the face: the foe takes 25% more damage for 2 rounds." },
        } },
    inky = { fam = "Aquatic", hp = 1950, power = 290, speed = 260, arena = "The Sunken Ship",
        abilities = {
            { name = "Tentacle Slap", type = "Aquatic", base = 20, acc = 100, cd = 0, desc = "Wet and slappy." },
            { name = "Eight Arm Flurry", type = "Aquatic", base = 7, acc = 85, cd = 3, hits = 4, desc = "Slaps with every arm: four hits that can each miss." },
            { name = "Ink Cloud", type = "Aquatic", base = 8, acc = 100, cd = 4, effect = { kind = "accDown", pct = 35, turns = 2 }, desc = "Squirts ink: the foe's accuracy drops 35% for 2 rounds." },
        } },
    tick = { fam = "Mechanical", hp = 1850, power = 280, speed = 270, arena = "The Clocktower",
        abilities = {
            { name = "Pinch", type = "Mechanical", base = 20, acc = 100, cd = 0, desc = "Brass pincers, very rude." },
            { name = "Wind Up", type = "Mechanical", cd = 4, self = true, effect = { kind = "dmgUp", pct = 50, turns = 2 }, desc = "Winds his key all the way: 50% more damage for 2 rounds." },
            { name = "Spark Shock", type = "Elemental", base = 14, acc = 90, cd = 5, effect = { kind = "stun", turns = 1 }, desc = "A crackle from his springs: stunned for a round." },
        } },
    -- bosses (practice only, fight alone against your team of 3)
    milktea = { name = "Milktea", fam = "Critter", boss = true, hp = 6600, power = 355, speed = 180, arena = "Milktea's Couch",
        abilities = {
            { name = "Paw Smack", type = "Critter", base = 22, acc = 100, cd = 0, desc = "A big lazy paw." },
            { name = "Belly Flop", type = "Beast", base = 40, acc = 85, cd = 4, effect = { kind = "stun", turns = 1 }, desc = "Flops his whole belly on you: huge damage and a stun." },
            { name = "Hairball", type = "Critter", base = 10, acc = 100, cd = 3, effect = { kind = "dot", base = 12, turns = 3 }, desc = "Hurk... hurk... HAIRBALL. Hurts for 3 rounds." },
            { name = "Nap Time", type = "Critter", cd = 5, self = true, effect = { kind = "heal", pct = 15 }, desc = "Curls up for a quick nap: heals 15% of his max health." },
        } },
    mechauggo = { name = "Mecha-Uggo", fam = "Mechanical", boss = true, hp = 8000, power = 388, speed = 200, arena = "The Assembly Line",
        abilities = {
            { name = "Laser Eye", type = "Elemental", base = 24, acc = 100, cd = 0, desc = "A beam from his giant eye." },
            { name = "Missile Barrage", type = "Mechanical", base = 9, acc = 85, cd = 3, hits = 4, desc = "Four little missiles. Each can miss." },
            { name = "Overdrive", type = "Mechanical", cd = 5, self = true, effect = { kind = "dmgUp", pct = 60, turns = 3 }, desc = "Redlines his engine: 60% more damage for 3 rounds." },
            { name = "Repair Protocol", type = "Mechanical", cd = 5, self = true, effect = { kind = "heal", pct = 15 }, desc = "Patches the dents: heals 15% of his max health." },
        } },
    kinggloop = { name = "King Gloop", fam = "Elemental", boss = true, hp = 9600, power = 360, speed = 170, arena = "The Slime Throne",
        abilities = {
            { name = "Royal Squish", type = "Elemental", base = 22, acc = 100, cd = 0, desc = "Squishes you, royally." },
            { name = "Acid Rain", type = "Elemental", base = 8, acc = 100, cd = 4, effect = { kind = "dot", base = 10, turns = 4 }, desc = "Slime rains down for 4 rounds." },
            { name = "Crown Slam", type = "Mechanical", base = 36, acc = 85, cd = 4, effect = { kind = "vuln", pct = 25, turns = 2 }, desc = "Slams his crown down: the foe takes 25% more damage for 2 rounds." },
            { name = "Royal Ooze", type = "Elemental", cd = 5, self = true, effect = { kind = "hot", base = 30, turns = 3 }, desc = "Oozes new slime: heals for 3 rounds." },
        } },
}
for key, p in pairs(B.PETS) do p.key = key; p.arenaTex = A .. "arena_" .. key end
