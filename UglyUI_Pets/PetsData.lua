-- UglyUI - Ugly Pets: the built-in pets (sprite sheets in media\, made by the UglyUI pet renderer).
-- wow = the WoW-style sheets (uglyui-src/tools/petforge.py, Blender), used unless /upets style classic.
-- height = how tall it stands in yards, cellScale = sprite cell height / pet height, feet = where its feet sit
-- in the cell (from the bottom), shadow = shadow width as a share of the cell.
local ns = UglyUI
if not ns then return end
local M = "Interface\\AddOns\\UglyUI_Pets\\media\\"
ns.UGLY_PETS_BUILTIN = {
    { key = "uggo", name = "Uggo", walk = M .. "uggo_walk", idle = M .. "uggo_idle", height = 1.1, cellScale = 1.1316, feet = 0.0625, shadow = 0.42, stride = 0.75,
      wow = { walk = M .. "uggo_wow_walk", idle = M .. "uggo_wow_idle", cellScale = 1.2015, feet = 0.1028, shadow = 0.393, stride = 0.44 },
      aliases = { "robot", "bot" }, desc = "Beep! Your scrap-metal helper bot, on little legs." },
    { key = "maxwell", name = "Baby Maxwell", walk = M .. "maxwell_walk", idle = M .. "maxwell_idle", height = 1.0, cellScale = 1.2557, feet = 0.0977, shadow = 0.4, stride = 0.68,
      wow = { walk = M .. "maxwell_wow_walk", idle = M .. "maxwell_wow_idle", cellScale = 1.2142, feet = 0.1053, shadow = 0.363, stride = 0.41 },
      aliases = { "baby", "max" }, desc = "A happy baby in his navy onesie, toddling after you." },
    { key = "biscuit", name = "Biscuit", walk = M .. "biscuit_walk", idle = M .. "biscuit_idle", height = 0.85, cellScale = 1.3622, feet = 0.1216, shadow = 0.55, stride = 0.58,
      wow = { walk = M .. "biscuit_wow_walk", idle = M .. "biscuit_wow_idle", cellScale = 1.7378, feet = 0.1844, shadow = 0.381, stride = 0.45 },
      aliases = { "corgi", "dog", "puppy" }, desc = "A corgi puppy with big ears and a tiny stub tail that never stops wagging." },
    { key = "gizmo", name = "Gizmo", walk = M .. "gizmo_walk", idle = M .. "gizmo_idle", height = 0.9, cellScale = 1.3989, feet = 0.12, shadow = 0.5, stride = 0.54,
      aliases = { "cat", "kitty", "tuxedo", "chonk" }, desc = "A big grey-and-white tuxedo cat. Patrols behind you like he owns the place." },
    { key = "ember", name = "Ember", walk = M .. "ember_walk", idle = M .. "ember_idle", height = 1.0, cellScale = 1.2427, feet = 0.0938, shadow = 0.45, stride = 0.68,
      wow = { walk = M .. "ember_wow_walk", idle = M .. "ember_wow_idle", cellScale = 1.762, feet = 0.1844, shadow = 0.37, stride = 0.59 },
      aliases = { "dragon" }, desc = "A baby red dragon with little flappy wings." },
    { key = "sprout", name = "Sprout", walk = M .. "sprout_walk", idle = M .. "sprout_idle", height = 0.9, cellScale = 1.2653, feet = 0.0836, shadow = 0.42, stride = 0.61,
      wow = { walk = M .. "sprout_wow_walk", idle = M .. "sprout_wow_idle", cellScale = 1.4093, feet = 0.1489, shadow = 0.638, stride = 0.61 },
      aliases = { "mushroom", "shroom" }, desc = "A walking mushroom with a spotty red cap and rosy cheeks." },
    { key = "waddles", name = "Waddles", walk = M .. "waddles_walk", idle = M .. "waddles_idle", height = 0.9, cellScale = 1.2219, feet = 0.1158, shadow = 0.45, stride = 0.61,
      wow = { walk = M .. "waddles_wow_walk", idle = M .. "waddles_wow_idle", cellScale = 1.3025, feet = 0.1309, shadow = 0.644, stride = 0.23 },
      aliases = { "penguin" }, desc = "A fluffy penguin chick. Waddles everywhere, flaps when excited." },
    { key = "bones", name = "Bones", walk = M .. "bones_walk", idle = M .. "bones_idle", height = 1.05, cellScale = 1.1768, feet = 0.0836, shadow = 0.35, stride = 0.71,
      wow = { walk = M .. "bones_wow_walk", idle = M .. "bones_wow_idle", cellScale = 1.1944, feet = 0.1008, shadow = 0.334, stride = 0.65 },
      aliases = { "skeleton", "skelly" }, desc = "A tiny friendly skeleton with glowing eyes and a big grin." },
    { key = "ribbit", name = "Ribbit", walk = M .. "ribbit_walk", idle = M .. "ribbit_idle", height = 0.7, cellScale = 1.3957, feet = 0.1569, shadow = 0.5, stride = 0.48,
      wow = { walk = M .. "ribbit_wow_walk", idle = M .. "ribbit_wow_idle", cellScale = 2.0686, feet = 0.1609, shadow = 0.7, stride = 0.72 },
      aliases = { "frog" }, desc = "A chubby frog that hops along after you." },
    { key = "gloop", name = "Gloop", walk = M .. "gloop_walk", idle = M .. "gloop_idle", height = 0.55, cellScale = 1.6675, feet = 0.1771, shadow = 0.62, stride = 0.37,
      wow = { walk = M .. "gloop_wow_walk", idle = M .. "gloop_wow_idle", cellScale = 1.8855, feet = 0.1577, shadow = 0.7, stride = 0.38 },
      aliases = { "slime", "blob" }, desc = "A bouncy green slime. Squish!" },
}
