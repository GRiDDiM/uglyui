-- Ugly Pets Pack - the extra pets and the boss art (sheets in this addon's media folder). Uggo stays in UglyUI_Pets.
local ns = UglyUI
if not ns or not ns.PetsRegister then return end
local M = "Interface\\AddOns\\UglyPets_Pack\\media\\"
local PETS = {
    { key = "maxwell", name = "Baby Maxwell", walk = M .. "maxwell_wow_walk", idle = M .. "maxwell_wow_idle", height = 0.81, cellScale = 1.4704, feet = 0.1812, shadow = 0.435, stride = 0.27,
      aliases = { "baby", "max" }, desc = "A happy baby in his navy onesie, crawling after you. Sits down for a rest when you stop." },
    { key = "biscuit", name = "Biscuit", walk = M .. "biscuit_wow_walk", idle = M .. "biscuit_wow_idle", height = 0.85, cellScale = 1.7378, feet = 0.1844, shadow = 0.381, stride = 0.45,
      aliases = { "corgi", "dog", "puppy" }, desc = "A corgi puppy with big ears and a tiny stub tail that never stops wagging." },
    { key = "gizmo", name = "Gizmo", walk = M .. "gizmo_walk", idle = M .. "gizmo_idle", height = 0.9, cellScale = 1.3989, feet = 0.12, shadow = 0.5, stride = 0.54,
      aliases = { "cat", "kitty", "tuxedo", "chonk" }, desc = "A big grey-and-white tuxedo cat. Patrols behind you like he owns the place." },
    { key = "ember", name = "Ember", walk = M .. "ember_wow_walk", idle = M .. "ember_wow_idle", height = 1.0, cellScale = 1.762, feet = 0.1844, shadow = 0.37, stride = 0.59,
      aliases = { "dragon" }, desc = "A baby red dragon with little flappy wings." },
    { key = "sprout", name = "Sprout", walk = M .. "sprout_wow_walk", idle = M .. "sprout_wow_idle", height = 0.9, cellScale = 1.4093, feet = 0.1489, shadow = 0.638, stride = 0.61,
      aliases = { "mushroom", "shroom" }, desc = "A walking mushroom with a spotty red cap and rosy cheeks." },
    { key = "waddles", name = "Waddles", walk = M .. "waddles_wow_walk", idle = M .. "waddles_wow_idle", height = 0.9, cellScale = 1.3025, feet = 0.1309, shadow = 0.644, stride = 0.23,
      aliases = { "penguin" }, desc = "A fluffy penguin chick. Waddles everywhere, flaps when excited." },
    { key = "bones", name = "Bones", walk = M .. "bones_wow_walk", idle = M .. "bones_wow_idle", height = 1.05, cellScale = 1.1944, feet = 0.1008, shadow = 0.334, stride = 0.65,
      aliases = { "skeleton", "skelly" }, desc = "A tiny friendly skeleton with glowing eyes and a big grin." },
    { key = "ribbit", name = "Ribbit", walk = M .. "ribbit_wow_walk", idle = M .. "ribbit_wow_idle", height = 0.7, cellScale = 2.0686, feet = 0.1609, shadow = 0.7, stride = 0.72,
      aliases = { "frog" }, desc = "A chubby frog that hops along after you." },
    { key = "gloop", name = "Gloop", walk = M .. "gloop_wow_walk", idle = M .. "gloop_wow_idle", height = 0.55, cellScale = 1.8855, feet = 0.1577, shadow = 0.7, stride = 0.38,
      aliases = { "slime", "blob" }, desc = "A bouncy green slime. Squish!" },
    { key = "pip", name = "Pip", walk = M .. "pip_wow_walk", idle = M .. "pip_wow_idle", height = 0.75, cellScale = 1.302, feet = 0.1324, shadow = 0.354, stride = 0.33,
      aliases = { "knight", "tiny knight" }, desc = "A tiny knight in shiny armor with a red plume. Very brave. Very small." },
    { key = "frosty", name = "Frosty", walk = M .. "frosty_wow_walk", idle = M .. "frosty_wow_idle", height = 1.0, cellScale = 1.573, feet = 0.1844, shadow = 0.396, stride = 0.56,
      aliases = { "frost", "whelp", "ice dragon" }, desc = "A frost whelp with icy crystal spikes and a chilly little breath." },
    { key = "hoot", name = "Hoot", walk = M .. "hoot_wow_walk", idle = M .. "hoot_wow_idle", height = 0.8, cellScale = 1.2696, feet = 0.1204, shadow = 0.571, stride = 0.19,
      aliases = { "owl" }, desc = "A round brown owl with big orange eyes. Mostly awake at night." },
    { key = "wraps", name = "Wraps", walk = M .. "wraps_wow_walk", idle = M .. "wraps_wow_idle", height = 0.95, cellScale = 1.3606, feet = 0.1482, shadow = 0.371, stride = 0.41,
      aliases = { "mummy" }, desc = "A little mummy with glowing green eyes and one bandage that won't stay tucked in." },
    { key = "nugget", name = "Nugget", walk = M .. "nugget_wow_walk", idle = M .. "nugget_wow_idle", height = 0.6, cellScale = 1.8116, feet = 0.1844, shadow = 0.682, stride = 0.67,
      aliases = { "hamster" }, desc = "A chubby hamster. His cheeks are always full of something." },
    { key = "glimmer", name = "Glimmer", walk = M .. "glimmer_wow_walk", idle = M .. "glimmer_wow_idle", height = 0.8, cellScale = 1.3049, feet = 0.1293, shadow = 0.309, stride = 0.22,
      aliases = { "fairy", "crystal fairy" }, desc = "A crystal fairy with sparkly wings who floats along beside you." },
    { key = "pebble", name = "Pebble", walk = M .. "pebble_wow_walk", idle = M .. "pebble_wow_idle", height = 1.15, cellScale = 1.4335, feet = 0.1612, shadow = 0.535, stride = 0.5,
      aliases = { "golem", "rock" }, desc = "A mossy rock golem with lava in his cracks. Gentle, mostly." },
    { key = "bandit", name = "Bandit", walk = M .. "bandit_wow_walk", idle = M .. "bandit_wow_idle", height = 0.85, cellScale = 2.4006, feet = 0.1844, shadow = 0.37, stride = 0.56,
      aliases = { "raccoon", "trash panda" }, desc = "A raccoon in a natural mask. Will check your bags for snacks." },
    { key = "inky", name = "Inky", walk = M .. "inky_wow_walk", idle = M .. "inky_wow_idle", height = 0.85, cellScale = 1.6865, feet = 0.1844, shadow = 0.7, stride = 0.44,
      aliases = { "octopus", "octo" }, desc = "A purple octopus who squishes along on eight wiggly arms." },
    { key = "tick", name = "Tick", walk = M .. "tick_wow_walk", idle = M .. "tick_wow_idle", height = 0.6, cellScale = 1.9251, feet = 0.1844, shadow = 0.693, stride = 0.27,
      aliases = { "beetle", "clockwork" }, desc = "A brass clockwork beetle. You can hear him ticking." },
}
for _, def in ipairs(PETS) do ns.PetsRegister(def) end
-- boss art (practice-only bosses: not followable pets, so they are not registered as pets)
ns.PET_BOSS_ART = {
    milktea = { key = "milktea", name = "Milktea", boss = true, walk = M .. "milktea_wow_walk", idle = M .. "milktea_wow_idle", height = 2.4, cellScale = 1.4913, feet = 0.1781 },
    mechauggo = { key = "mechauggo", name = "Mecha-Uggo", boss = true, walk = M .. "mechauggo_wow_walk", idle = M .. "mechauggo_wow_idle", height = 2.4, cellScale = 1.306, feet = 0.1328 },
    kinggloop = { key = "kinggloop", name = "King Gloop", boss = true, walk = M .. "kinggloop_wow_walk", idle = M .. "kinggloop_wow_idle", height = 2.0, cellScale = 1.6014, feet = 0.1481 },
}
ns.PETS_PACK = true
