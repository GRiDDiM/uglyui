-- Ugly Announcer Pack: recorded arcade announcer lines for UglyUI. Three voices, each at three levels of worked up.
-- UglyUI decides when to speak, which voice and how wild (/ugly > Sound & Voice); this only knows the files:
-- voice\\<arena|monster|demon>\\<1-3>\\<line>.ogg
-- Voices made with ElevenLabs.

local ns = UglyUI
if not (ns and ns.AnnouncerPack) then
    print("|cff33ccffUgly Announcer Pack|r needs a newer UglyUI. Update it and the announcer comes alive.")
    return
end
local DIR = "Interface\\AddOns\\UglyAnnouncer_Pack\\voice\\%s\\%d\\%s.ogg"

local LINES = {}
for w in ("combo super_combo storm_combo ugly_combo unstoppable legendary critical shocking boom wallop ka_pow victory perfect "
    .. "level_up new_high_score game_over obliterated overkill ko finished continue"):gmatch("%S+") do LINES[w] = true end
-- warnings are short and the same at every level
local WARN = { get_out = true, heavy_damage = true, turn_back = true, air = true }
-- lines the demon doesn't have: the monster does them
local NODEMON = { game_over = true, perfect = true, obliterated = true, overkill = true, ko = true, finished = true, continue = true }

ns.AnnouncerPack(function(line, who, level)
    if not (LINES[line] or WARN[line]) then return nil end
    if who == "demon" and NODEMON[line] then who = "monster" end
    return DIR:format(who, WARN[line] and 2 or level, line)
end)

-- you installed the announcer, so you want to hear it: switched on once, after that it stays as you pick it
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    local db = ns.GetDB and ns.GetDB()
    local V = db and db.fun and db.fun.voice
    if V and not V.packOn then V.packOn, V.enabled = true, true end
end)
