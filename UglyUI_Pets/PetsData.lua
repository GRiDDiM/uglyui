-- UglyUI - Ugly Pets: the built-in pets (sprite sheets in media\, made by the UglyUI pet renderer).
-- More pets (and pet battles) come with the separate Ugly Pets Pack addon (UglyPets_Pack), which registers them.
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
}
