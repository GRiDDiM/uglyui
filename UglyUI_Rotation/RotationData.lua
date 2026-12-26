-- UglyUI - Rotation data: what to press, per class, spec and situation, and the macros that go with it.
-- Steps list spells in order of priority. A step can offer alternatives { "Best", "Next best", ... }:
-- the best one you know is used now, and the best one you could train is shown under "after training".
-- Macro lines use {Spell} or {Best|Fallback}; a line whose spell you don't have is left out, and in a
-- /castsequence the unknown spells are just skipped.
-- buff = true: something you just keep on (Lightning Shield, armor, blessings...). It's listed apart from the
-- rotation and never goes on the bars or the next-casts icons.   bar = false: listed, but not put on your bars.
-- Macros: only = "mods" / "plain" shows a macro only with / without Shift-Ctrl-Alt versions.
-- Follows the WoW Forever leveling guides (Dec 2026); the HUD's next-casts icons (UglyUI_Helpers) use the same order.

local ns = UglyUI
if not ns then return end

ns.ROTATIONS = {
    SHAMAN = {
        default = "Enhancement",
        specs = {
            Enhancement = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Lightning Shield", "Keep it up - refresh it between pulls.", buff = true },
                    { { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue on your weapon at all times.", buff = true },
                    { "Lightning Bolt", "Pull with it from range, then let them come to you." },
                    { "Stormstrike", "On cooldown - your hardest hit.", talent = true },
                    { "Flame Shock", "Keep it ticking on anything that lives a while." },
                    { "Earth Shock", "Whenever shocks are ready and Flame Shock is on. Also your interrupt - rank 1 is a cheap one." },
                    { "Lightning Bolt", "Again when Maelstrom Weapon reaches 5 stacks: it's instant.", again = true },
                    { "Searing Totem", "Free damage while you swing." },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue at all times.", buff = true },
                    { { "Strength of Earth Totem" }, "Earth totem for your melee.", bar = false },
                    { { "Windfury Totem", "Grace of Air Totem" }, "Air totem for your melee.", bar = false },
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem - your healer will thank you.", bar = false },
                    { "Stormstrike", "On cooldown.", talent = true },
                    { "Earth Shock", "Save your mana for interrupts - the tank holds threat, you keep casters quiet." },
                } },
                { key = "aoe", name = "Lots of enemies", steps = {
                    { { "Magma Totem", "Fire Nova Totem" }, "Fire totem in the middle of the pack." },
                    { "Fire Nova Totem", "Another burst when it's off cooldown." },
                    { "Chain Lightning", "Hits several at once." },
                    { "Stormstrike", "Keep it rolling on your main target.", talent = true },
                } },
            },
            Elemental = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Lightning Shield", "Keep it up for when they reach you.", buff = true },
                    { "Flame Shock", "Open with it so the burn ticks while you cast." },
                    { "Lightning Bolt", "Your main nuke - cast it until the target drops." },
                    { "Earth Shock", "Finish it off when it reaches you, or interrupt a caster." },
                    { "Searing Totem", "Extra damage on tougher fights." },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { "Elemental Mastery", "Use it right before a Chain Lightning for a free, guaranteed crit.", talent = true },
                    { "Chain Lightning", "On cooldown." },
                    { "Lightning Bolt", "Filler between Chain Lightnings." },
                    { "Earth Shock", "Interrupts." },
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem for the long fights.", bar = false },
                } },
                { key = "aoe", name = "Lots of enemies", steps = {
                    { "Chain Lightning", "On cooldown." },
                    { { "Magma Totem", "Fire Nova Totem" }, "Fire totem in the middle of the pack." },
                    { "Fire Nova Totem", "Another burst when it's off cooldown." },
                } },
            },
            Restoration = {
                { key = "group", name = "Healing a dungeon", steps = {
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem down before the pull.", bar = false },
                    { "Lesser Healing Wave", "Quick heal when someone's dropping fast." },
                    { "Healing Wave", "Bigger, slower heal - a lower rank saves mana when nobody's in danger." },
                    { "Chain Heal", "When three or more people are hurt." },
                    { { "Cure Poison", "Cure Disease" }, "Clear poisons and diseases from the group." },
                    { "Earth Shock", "Interrupt a dangerous cast if you have the mana to spare." },
                } },
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Lightning Shield", "Keep it up.", buff = true },
                    { { "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue - you'll still be hitting things.", buff = true },
                    { "Lightning Bolt", "Pull with it." },
                    { "Flame Shock", "Burn on targets that live a while." },
                    { "Earth Shock", "Finish targets off." },
                    { { "Lesser Healing Wave", "Healing Wave" }, "Top yourself up after (or during) a fight." },
                } },
            },
        },
        macros = {
            Enhancement = {
                { name = "Enh Attack", desc = "Your main button. Shift = Flame Shock.",
                  body = "#showtooltip\n/startattack\n/cast [mod:shift] {Flame Shock}; {Stormstrike|Earth Shock|Lightning Bolt}" },
                { name = "Enh Shock", desc = "Interrupt with cheap rank 1 Earth Shock. Shift = Frost Shock to slow.",
                  body = "#showtooltip\n/cast [mod:shift] {Frost Shock}; {Earth Shock(Rank 1)}" },
                { name = "Enh Single", only = "plain", desc = "One button: Flame Shock, Stormstrike, Earth Shock, Stormstrike, over and over. Starts again on a new target.",
                  body = "#showtooltip\n/startattack\n/castsequence reset=target/combat/12 {Flame Shock}, {Stormstrike}, {Earth Shock}, {Stormstrike}" },
                { name = "Enh Buffs", only = "mods", desc = "Weapon imbue. Shift = Lightning Shield.",
                  body = "#showtooltip\n/cast [mod:shift] {Lightning Shield}; {Windfury Weapon|Flametongue Weapon|Rockbiter Weapon}" },
                { name = "Enh Totems", desc = "Press it a few times: drops your totems one after another.",
                  body = "#showtooltip\n/castsequence reset=combat/90 {Strength of Earth Totem}, {Windfury Totem|Grace of Air Totem}, {Searing Totem}, {Mana Spring Totem|Healing Stream Totem}" },
            },
            Elemental = {
                { name = "Ele Nuke", desc = "Lightning Bolt. Shift = Chain Lightning.",
                  body = "#showtooltip\n/cast [mod:shift] {Chain Lightning}; {Lightning Bolt}" },
                { name = "Ele Shock", desc = "Earth Shock. Shift = Flame Shock.",
                  body = "#showtooltip\n/cast [mod:shift] {Flame Shock}; {Earth Shock}" },
                { name = "Ele Burst", desc = "Elemental Mastery and a guaranteed Chain Lightning crit in one press.",
                  body = "#showtooltip {Chain Lightning|Lightning Bolt}\n/cast {Elemental Mastery}\n/cast {Chain Lightning|Lightning Bolt}" },
                { name = "Ele Totems", desc = "Press it a few times: drops your totems one after another.",
                  body = "#showtooltip\n/castsequence reset=combat/90 {Searing Totem}, {Mana Spring Totem|Healing Stream Totem}, {Strength of Earth Totem}" },
            },
            Restoration = {
                { name = "Resto Heal", desc = "Quick heal on your mouseover, your target, or yourself.",
                  body = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Lesser Healing Wave|Healing Wave}" },
                { name = "Resto Big", desc = "Big heal on your mouseover, your target, or yourself.",
                  body = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Healing Wave}" },
                { name = "Resto Chain", desc = "Chain Heal on your mouseover, your target, or yourself.",
                  body = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Chain Heal}" },
                { name = "Resto Totems", desc = "Press it a few times: drops your totems one after another.",
                  body = "#showtooltip\n/castsequence reset=combat/90 {Mana Spring Totem|Healing Stream Totem}, {Strength of Earth Totem|Stoneskin Totem}, {Windfury Totem|Grace of Air Totem}" },
            },
        },
    },

    ROGUE = {
        default = "Combat",
        specs = {
            Combat = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { { "Cheap Shot", "Garrote" }, "Open from Stealth if you like - or just walk in and hit." },
                    { "Sinister Strike", "Builds combo points." },
                    { "Shank", "On cooldown - it gives energy back." },
                    { "Slice and Dice", "At 1-2 combo points - attack speed for the whole fight." },
                    { "Eviscerate", "At 5 combo points (or to finish a low target)." },
                    { "Riposte", "Use it when it lights up after you parry.", talent = true },
                    { "Kick", "Interrupt every caster." },
                    { "Evasion", "When two or more are hitting you." },
                    { { "Adrenaline Rush", "Blade Flurry" }, "Save for tough fights and extra adds.", talent = true },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { "Slice and Dice", "Keep it up the whole fight." },
                    { "Sinister Strike", "Builds combo points." },
                    { "Eviscerate", "At 5 combo points." },
                    { "Kick", "Interrupt casters - it's your job." },
                    { "Feint", "If you pull threat off the tank." },
                    { "Blade Flurry", "When two enemies are next to each other.", talent = true },
                    { "Adrenaline Rush", "On bosses.", talent = true },
                } },
                { key = "aoe", name = "Lots of enemies", steps = {
                    { "Blade Flurry", "Your best tool for packs.", talent = true },
                    { "Adrenaline Rush", "Stack it with Blade Flurry.", talent = true },
                    { "Evasion", "If they're all on you." },
                    { "Sinister Strike", "Keep hitting your main target." },
                } },
            },
            Assassination = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { { "Ambush", "Cheap Shot", "Garrote" }, "Open from Stealth. Ambush needs a dagger and to be behind." },
                    { { "Mutilate", "Sinister Strike" }, "Builds combo points." },
                    { "Shank", "On cooldown - it gives energy back." },
                    { "Slice and Dice", "At 1-2 combo points." },
                    { "Cold Blood", "Right before an Eviscerate for a big crit.", talent = true },
                    { "Eviscerate", "At 5 combo points." },
                    { "Kick", "Interrupt casters." },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { "Backstab", "Your builder from behind the target (needs a dagger)." },
                    { "Slice and Dice", "Keep it up." },
                    { "Rupture", "On bosses and other long fights." },
                    { "Cold Blood", "Before an Eviscerate.", talent = true },
                    { "Eviscerate", "At 5 combo points." },
                    { "Kick", "Interrupt casters." },
                } },
            },
            Subtlety = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Premeditation", "Free combo points before your opener.", talent = true },
                    { { "Ambush", "Cheap Shot", "Garrote" }, "Open from Stealth." },
                    { { "Hemorrhage", "Sinister Strike" }, "Builds combo points.", talent = true },
                    { "Slice and Dice", "At 1-2 combo points." },
                    { "Eviscerate", "At 5 combo points." },
                    { "Preparation", "Resets Vanish and Evasion when things go wrong.", talent = true },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { { "Hemorrhage", "Backstab", "Sinister Strike" }, "Builds combo points." },
                    { "Slice and Dice", "Keep it up." },
                    { "Eviscerate", "At 5 combo points." },
                    { "Ghostly Strike", "Extra dodge if something turns on you.", talent = true },
                    { "Kick", "Interrupt casters." },
                } },
            },
        },
        macros = {
            Combat = {
                { name = "Rog Build", desc = "Opener from Stealth, Sinister Strike otherwise.",
                  body = "#showtooltip\n/startattack\n/cast [stealth] {Cheap Shot|Garrote}; {Sinister Strike}" },
                { name = "Rog Finish", desc = "Eviscerate. Shift = Slice and Dice.",
                  body = "#showtooltip\n/startattack\n/cast [mod:shift] {Slice and Dice}; {Eviscerate}" },
                { name = "Rog Kick", desc = "Kick. Shift = Gouge.",
                  body = "#showtooltip\n/cast [mod:shift] {Gouge}; {Kick}" },
                { name = "Rog Burst", desc = "Blade Flurry. Shift = Adrenaline Rush.",
                  body = "#showtooltip\n/cast [mod:shift] {Adrenaline Rush}; {Blade Flurry}" },
            },
            Assassination = {
                { name = "Rog Build", desc = "Opener from Stealth, Backstab (Shift = Sinister Strike when in front).",
                  body = "#showtooltip\n/startattack\n/cast [stealth] {Ambush|Cheap Shot|Garrote}; [mod:shift] {Sinister Strike}; {Backstab|Sinister Strike}" },
                { name = "Rog Finish", desc = "Eviscerate. Shift = Rupture (or Slice and Dice).",
                  body = "#showtooltip\n/startattack\n/cast [mod:shift] {Rupture|Slice and Dice}; {Eviscerate}" },
                { name = "Rog Cold", desc = "Cold Blood and Eviscerate in one press.",
                  body = "#showtooltip {Eviscerate}\n/cast {Cold Blood}\n/cast {Eviscerate}" },
                { name = "Rog Kick", desc = "Kick. Shift = Gouge.",
                  body = "#showtooltip\n/cast [mod:shift] {Gouge}; {Kick}" },
            },
            Subtlety = {
                { name = "Rog Build", desc = "Opener from Stealth, Hemorrhage otherwise.",
                  body = "#showtooltip\n/startattack\n/cast [stealth] {Ambush|Cheap Shot|Garrote}; {Hemorrhage|Backstab|Sinister Strike}" },
                { name = "Rog Open", desc = "Premeditation and your opener in one press.",
                  body = "#showtooltip {Ambush|Cheap Shot}\n/cast {Premeditation}\n/cast {Ambush|Cheap Shot}" },
                { name = "Rog Finish", desc = "Eviscerate. Shift = Slice and Dice.",
                  body = "#showtooltip\n/startattack\n/cast [mod:shift] {Slice and Dice}; {Eviscerate}" },
                { name = "Rog Kick", desc = "Kick. Shift = Gouge.",
                  body = "#showtooltip\n/cast [mod:shift] {Gouge}; {Kick}" },
            },
        },
    },
}

---------------------------------------------------------------------------
-- The other classes, in a short form: one line per step, best first.
--   "Spell / fallback | what to know"     + in front = a buff to keep on     * = a talent     - = not put on your bars
---------------------------------------------------------------------------
local function Steps(text)
    local out = {}
    for line in text:gmatch("[^\n]+") do
        local marks, names, note = line:match("^%s*([%+%*%-]*)%s*(.-)%s*|%s*(.-)%s*$")
        if names then
            local alts = {}
            for n in names:gmatch("[^/]+") do alts[#alts + 1] = strtrim(n) end
            local st = { #alts > 1 and alts or alts[1], note }
            if marks:find("+", 1, true) then st.buff = true end
            if marks:find("*", 1, true) then st.talent = true end
            if marks:find("-", 1, true) then st.bar = false end
            out[#out + 1] = st
        end
    end
    return out
end
local function Spec(single, aoe)
    return { { key = "solo", name = "One target", steps = Steps(single) }, { key = "aoe", name = "Lots of enemies", steps = Steps(aoe) } }
end
local function M(name, desc, body, only) return { name = name, desc = desc, body = body, only = only } end
local R = ns.ROTATIONS

R.WARRIOR = { default = "Arms",
    specs = {
        Arms = Spec([[
            + Battle Shout | Keep it up in fights.
            Charge | Start every fight with it.
            Overpower | When it lights up - the target dodged.
            * Mortal Strike | On cooldown - your big hit.
            Execute | Below 20% health.
            Rend | On anything that lives long enough to bleed.
            Slam | On cooldown, best with Improved Slam.
            Heroic Strike | Only with rage to spare.
            Victory Rush | Free hit right after a kill.]], [[
            * Sweeping Strikes | Your next hits land on a second enemy too.
            * Mortal Strike | Keep it rolling.
            Thunder Clap | Three or more: they hit slower.
            Whirlwind | Hits everything around you.
            Cleave | Spare rage goes here instead of Heroic Strike.]]),
        Fury = Spec([[
            + Battle Shout | Keep it up in fights.
            Charge | Start every fight with it.
            * Bloodthirst | On cooldown - your big hit.
            Whirlwind | On cooldown.
            Execute | Below 20% health.
            Overpower | When it lights up and you're in Battle Stance anyway.
            Heroic Strike | Only with rage to spare.
            Victory Rush | Free hit right after a kill.]], [[
            Whirlwind | First, whenever it's ready.
            * Bloodthirst | Between Whirlwinds.
            Cleave | Spare rage goes here.
            Thunder Clap | If they hurt too much.]]),
        Protection = Spec([[
            + Battle Shout | Keep it up in fights.
            Charge | Start every fight with it.
            * Shield Slam | On cooldown.
            Revenge | When it lights up - you blocked, dodged or parried.
            Rend | On anything that lives long enough to bleed.
            Thunder Clap | On cooldown.
            Sunder Armor | In groups: holds the target on you.
            Heroic Strike | Only with rage to spare.]], [[
            Thunder Clap | First: grabs them all.
            * Shield Slam | On whoever is loose.
            Revenge | When it lights up.
            Cleave | Spare rage goes here.
            Demoralizing Shout | They hit softer.]]),
    },
    macros = {
        Arms = { M("War Attack", "Your main button. Shift = Rend.", "#showtooltip\n/startattack\n/cast [mod:shift] {Rend}; {Mortal Strike|Slam|Heroic Strike}"),
                 M("War Charge", "Charge, or Overpower once you're fighting.", "#showtooltip\n/startattack\n/cast [combat] {Overpower|Heroic Strike}; {Charge}") },
        Fury = { M("War Attack", "Your main button. Shift = Whirlwind.", "#showtooltip\n/startattack\n/cast [mod:shift] {Whirlwind}; {Bloodthirst|Heroic Strike}"),
                 M("War Charge", "Charge, or Whirlwind once you're fighting.", "#showtooltip\n/startattack\n/cast [combat] {Whirlwind|Heroic Strike}; {Charge}") },
        Protection = { M("War Attack", "Your main button. Shift = Revenge.", "#showtooltip\n/startattack\n/cast [mod:shift] {Revenge}; {Shield Slam|Sunder Armor|Heroic Strike}"),
                 M("War Charge", "Charge, or Thunder Clap once you're fighting.", "#showtooltip\n/startattack\n/cast [combat] {Thunder Clap|Heroic Strike}; {Charge}") },
    } }

R.HUNTER = { default = "Beast Mastery",
    specs = {
        ["Beast Mastery"] = Spec([[
            + Aspect of the Hawk | Keep it up.
            Serpent Sting | Once per target.
            * Bestial Wrath | On cooldown, early in the fight.
            Summon Hawk / Arcane Shot | On cooldown.
            Aimed Shot | On cooldown.
            Multi-Shot | On cooldown if you have the mana.
            Raptor Strike | When it's on top of you.
            Mongoose Bite | When it lights up - you dodged.
            Rapid Fire | Tough fights.
            Concussive Shot | Slow it if your pet loses it.]], [[
            Multi-Shot | On cooldown.
            Serpent Sting | On the ones that live a while.
            Arcane Shot | On your pet's target.]]),
        Marksmanship = Spec([[
            + Aspect of the Hawk | Keep it up.
            +* Trueshot Aura | Keep it up.
            Serpent Sting | Once per target.
            * Sniper Shot | On cooldown - your big hit.
            Arcane Shot | On cooldown.
            Aimed Shot | On cooldown.
            Multi-Shot | On cooldown if you have the mana.
            Raptor Strike | When it's on top of you.
            Mongoose Bite | When it lights up - you dodged.
            Rapid Fire | Tough fights.
            Concussive Shot | Slow it if your pet loses it.]], [[
            Multi-Shot | On cooldown.
            Serpent Sting | On the ones that live a while.
            Arcane Shot | On your pet's target.]]),
        Survival = Spec([[
            + Aspect of the Beast / Aspect of the Hawk | Keep it up.
            Serpent Sting | Once per target.
            Raptor Strike | On cooldown in melee.
            Mongoose Bite | When it lights up - you dodged.
            * Strider Kick | On cooldown in melee.
            Arcane Shot | On cooldown at range.
            Aimed Shot | On cooldown at range.
            Immolation Trap | Before they reach you.
            Wing Clip | To get away.
            Rapid Fire | Tough fights.]], [[
            Multi-Shot | On cooldown at range.
            Explosive Trap / Immolation Trap | Where they'll stand.
            Raptor Strike | On cooldown in melee.]]),
    },
    macros = {
        ["Beast Mastery"] = { M("Hun Pull", "Sends your pet in and stings the target.", "#showtooltip\n/petattack\n/cast {Serpent Sting|Arcane Shot}"),
                 M("Hun Melee", "Raptor Strike. Shift = Wing Clip.", "#showtooltip\n/startattack\n/cast [mod:shift] {Wing Clip}; {Raptor Strike}") },
        Marksmanship = { M("Hun Pull", "Sends your pet in and stings the target.", "#showtooltip\n/petattack\n/cast {Serpent Sting|Arcane Shot}"),
                 M("Hun Melee", "Raptor Strike. Shift = Wing Clip.", "#showtooltip\n/startattack\n/cast [mod:shift] {Wing Clip}; {Raptor Strike}") },
        Survival = { M("Hun Pull", "Sends your pet in and stings the target.", "#showtooltip\n/petattack\n/cast {Serpent Sting|Arcane Shot}"),
                 M("Hun Melee", "Raptor Strike. Shift = Wing Clip.", "#showtooltip\n/startattack\n/cast [mod:shift] {Wing Clip}; {Raptor Strike}") },
    } }

R.MAGE = { default = "Frost",
    specs = {
        Arcane = Spec([[
            + Arcane Intellect | Keep it up.
            + Ice Armor / Frost Armor | Keep it up. Mage Armor for long boss fights.
            * Arcane Blast / Frostbolt / Fireball | Build it to 4 stacks.
            Arcane Missiles | When Missile Barrage lights up - it's free.
            * Arcane Wrath | At 4 stacks.
            Fire Blast | At 4 stacks while Arcane Wrath cools down.
            Frostbolt | While the stacks run out.
            Counterspell | Interrupt.]], [[
            Frost Nova | Freeze them in place.
            Arcane Explosion | Up close, over and over.
            Flamestrike | From range.
            Blizzard | In a group, from range.]]),
        Fire = Spec([[
            + Arcane Intellect | Keep it up.
            + Molten Armor / Ice Armor / Frost Armor | Keep it up.
            * Pyroblast | To open, and at 3 stacks of Heating Up.
            Fireball | Your main spell.
            Fire Blast | On cooldown.
            Scorch | In groups with Improved Scorch: stack it to 5.
            Arcane Missiles | When Missile Barrage lights up - it's free.
            Frost Nova | Then step back.
            Counterspell | Interrupt.]], [[
            * Blast Wave | On cooldown.
            Flamestrike | From range.
            Frost Nova | Freeze them in place.
            Arcane Explosion | Up close.]]),
        Frost = Spec([[
            + Arcane Intellect | Keep it up.
            + Ice Armor / Frost Armor | Keep it up.
            Frostbolt / Fireball | Your main spell.
            Ice Lance | On frozen targets, or when Fingers of Frost lights up.
            Arcane Missiles | When Missile Barrage lights up - it's free.
            Frost Nova | When they reach you, then step back.
            Cone of Cold | If Frost Nova isn't ready.
            Fire Blast | To finish it off.
            Counterspell | Interrupt.]], [[
            Frost Nova | Freeze them in place.
            Cone of Cold | On cooldown.
            Blizzard | From range.
            Arcane Explosion | Up close.
            Flamestrike | On frozen packs.]]),
    },
    macros = {
        Arcane = { M("Mag Nuke", "Your main spell. Shift = Fire Blast.", "#showtooltip\n/cast [mod:shift] {Fire Blast}; {Arcane Blast|Frostbolt|Fireball}"),
                   M("Mag Stop", "Stops your cast and Counterspells.", "#showtooltip {Counterspell}\n/stopcasting\n/cast {Counterspell}") },
        Fire = { M("Mag Nuke", "Your main spell. Shift = Fire Blast.", "#showtooltip\n/cast [mod:shift] {Fire Blast}; {Fireball}"),
                   M("Mag Stop", "Stops your cast and Counterspells.", "#showtooltip {Counterspell}\n/stopcasting\n/cast {Counterspell}") },
        Frost = { M("Mag Nuke", "Your main spell. Shift = Ice Lance or Fire Blast.", "#showtooltip\n/cast [mod:shift] {Ice Lance|Fire Blast}; {Frostbolt|Fireball}"),
                   M("Mag Stop", "Stops your cast and Counterspells.", "#showtooltip {Counterspell}\n/stopcasting\n/cast {Counterspell}") },
    } }

local BALANCE = Spec([[
            + Mark of the Wild | Keep it up.
            + Thorns | Keep it up.
            Wrath | Pull with it, and between everything else.
            * Insect Swarm | Keep it ticking.
            Moonfire | Keep it ticking.
            Starfire | When Eclipse lights up.
            Faerie Fire | Tough targets.
            Entangling Roots | Holds a second enemy.
            Rejuvenation | Top yourself up.]], [[
            Hurricane | Four or more.
            Moonfire | On each one that lives a while.
            * Insect Swarm | Same.
            Entangling Roots | Holds one out of the fight.]])
R.DRUID = { default = "Feral",
    specs = {
        Feral = Spec([[
            + Mark of the Wild | Keep it up.
            + Thorns | Keep it up.
            Cat Form / Bear Form | Shift to fight.
            Faerie Fire (Feral) | Open with it.
            Rake | Keep it bleeding.
            Mangle (Cat) / Claw | Builds combo points. Shred when you're behind it.
            Rip | At 4-5 combo points, on things that live a while.
            Ferocious Bite | At 4-5 combo points otherwise.
            Shifting Power | Below 50 energy.
            Shred | From behind.]], [[
            Bear Form / Dire Bear Form | Packs hurt: tank them in bear.
            Swipe | Hits several.
            Demoralizing Roar | They hit softer.
            Primal Bite / Mangle (Bear) | On cooldown.
            Lacerate | Stack it to 5 on the big one.
            Maul | Spare rage.]]),
        Balance = BALANCE, Restoration = BALANCE,
    },
    macros = {
        Feral = { M("Dru Attack", "Claw, or Maul in bear.", "#showtooltip\n/startattack\n/cast [form:1] {Maul}; {Mangle (Cat)|Claw}"),
                  M("Dru Finish", "Ferocious Bite. Shift = Rip.", "#showtooltip\n/cast [mod:shift] {Rip}; {Ferocious Bite|Rip}") },
        Balance = { M("Dru Nuke", "Wrath. Shift = Moonfire.", "#showtooltip\n/cast [mod:shift] {Moonfire}; {Wrath}") },
        Restoration = { M("Dru Heal", "Heals your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Rejuvenation|Healing Touch}"),
                  M("Dru Nuke", "Wrath. Shift = Moonfire.", "#showtooltip\n/cast [mod:shift] {Moonfire}; {Wrath}") },
    } }

local HOLYPRIEST = Spec([[
            + Power Word: Fortitude | Keep it up.
            + Inner Fire | Keep it up.
            Power Word: Shield | Before the pull, so casts don't get pushed back.
            Smite | Pull with it, and between everything else.
            Shadow Word: Pain | Keep it ticking.
            * Penance | On cooldown - damage or a heal.
            Holy Fire | On cooldown.
            Mind Blast | On cooldown.
            - Shoot | Your wand saves mana at the end.
            Flash Heal / Lesser Heal | Top yourself up.]], [[
            Holy Nova | Up close.
            Shadow Word: Pain | On each one.
            Psychic Scream | If it gets out of hand.]])
R.PRIEST = { default = "Shadow",
    specs = {
        Shadow = Spec([[
            + Power Word: Fortitude | Keep it up.
            + Inner Fire | Keep it up.
            +* Shadowform | Stay in it.
            * Vampiric Touch | Keep it ticking.
            Shadow Word: Pain | Keep it ticking.
            Mind Blast | On cooldown.
            Devouring Plague | On cooldown.
            * Mind Flay / Smite | Between everything else.
            Shadow Word: Death | Only to finish it - it hurts you if it lives.
            Power Word: Shield | When you're getting hit.
            - Shoot | Your wand saves mana at the end.]], [[
            Shadow Word: Pain | On each one.
            * Vampiric Touch | On the ones that live a while.
            Psychic Scream | If it gets out of hand.
            Mind Blast | On your main target.]]),
        Discipline = HOLYPRIEST, Holy = HOLYPRIEST,
    },
    macros = {
        Shadow = { M("Pri Nuke", "Mind Blast. Shift = Shadow Word: Pain.", "#showtooltip\n/cast [mod:shift] {Shadow Word: Pain}; {Mind Blast|Smite}") },
        Discipline = { M("Pri Heal", "Heals your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Flash Heal|Lesser Heal}"),
                       M("Pri Shield", "Shields your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Power Word: Shield}") },
        Holy = { M("Pri Heal", "Heals your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Flash Heal|Lesser Heal}"),
                 M("Pri Shield", "Shields your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Power Word: Shield}") },
    } }

local LOCKPET = M("Loc Pull", "Sends your demon in and curses the target.", "#showtooltip\n/petattack\n/cast {Bane of Agony|Curse of Agony|Corruption|Shadow Bolt}")
R.WARLOCK = { default = "Affliction",
    specs = {
        Affliction = Spec([[
            + Fel Armor / Demon Armor / Demon Skin | Keep it up.
            Bane of Agony / Curse of Agony | Pull with it.
            Corruption | Keep it ticking.
            * Siphon Life | On things that live a while.
            Immolate | On things that live a while.
            * Wrack / Drain Life / Shadow Bolt | Between everything else.
            Drain Life | When you're hurt.
            Life Tap | Whenever your health is higher than your mana.
            Fear | Holds a second enemy.]], [[
            Rain of Fire | Four or more.
            Bane of Agony / Curse of Agony | On each one.
            Corruption | On each one.
            Fear | Keep one out of the fight.]]),
        Demonology = Spec([[
            + Fel Armor / Demon Armor / Demon Skin | Keep it up.
            Corruption | Keep it ticking.
            Bane of Agony / Curse of Agony | On things that live a while.
            Immolate | On things that live a while.
            Shadow Bolt | Between everything else.
            Drain Life | When you're hurt.
            Life Tap | Whenever your health is higher than your mana.
            Health Funnel | Keep your demon alive.]], [[
            Rain of Fire | Four or more.
            Corruption | On each one.
            Bane of Agony / Curse of Agony | On each one.]]),
        Destruction = Spec([[
            + Fel Armor / Demon Armor / Demon Skin | Keep it up.
            Immolate | Keep it burning.
            * Conflagrate | Right before Immolate runs out (any time with full Shadow and Flame).
            * Chaos Bolt | On cooldown.
            Bane of Agony / Curse of Agony | On things that live a while.
            Incinerate / Shadow Bolt | Between everything else.
            * Shadowburn | The killing blow.
            Life Tap | Between pulls.]], [[
            Rain of Fire | Four or more.
            Hellfire | Up close, if you can take it.
            * Shadowfury | Stuns them.
            Immolate | On the ones that live a while.]]),
    },
    macros = {
        Affliction = { LOCKPET, M("Loc Drain", "Drain Life. Shift = Life Tap.", "#showtooltip\n/cast [mod:shift] {Life Tap}; {Drain Life|Shadow Bolt}") },
        Demonology = { LOCKPET, M("Loc Nuke", "Shadow Bolt. Shift = Life Tap.", "#showtooltip\n/cast [mod:shift] {Life Tap}; {Shadow Bolt}") },
        Destruction = { LOCKPET, M("Loc Nuke", "Your main spell. Shift = Life Tap.", "#showtooltip\n/cast [mod:shift] {Life Tap}; {Incinerate|Shadow Bolt}") },
    } }

R.PALADIN = { default = "Retribution",
    specs = {
        Retribution = Spec([[
            + Blessing of Might | Keep it up.
            + Retribution Aura / Devotion Aura | Keep one up.
            Seal of Command / Seal of Righteousness | Always have a seal on: your Judgement needs it.
            Judgement | On cooldown.
            Crusader Strike / Holy Strike | On cooldown.
            Holy Strike | On cooldown.
            Hammer of Wrath | Below 20% health.
            Exorcism | On undead and demons.
            Consecration | With mana to spare.
            Hammer of Justice | Stun, or stop a cast.]], [[
            Consecration | Keep it under them.
            Judgement | On cooldown.
            Holy Strike | On cooldown.
            * Divine Storm | On cooldown.]]),
        Protection = Spec([[
            + Righteous Fury | On when you tank.
            + Blessing of Kings / Blessing of Might | Keep it up.
            + Retribution Aura / Devotion Aura | Keep one up.
            Seal of Fury / Seal of Righteousness | Always have a seal on: your Judgement needs it.
            * Avenger's Shield | Pull with it.
            Judgement | On cooldown.
            Consecration | On cooldown.
            * Holy Shield | On cooldown.
            Holy Strike | On cooldown.
            Hammer of Justice | Stun, or stop a cast.]], [[
            Consecration | On cooldown, in the middle of them.
            * Holy Shield | On cooldown.
            Judgement | On whoever is loose.
            Holy Strike | On cooldown.]]),
        Holy = Spec([[
            + Blessing of Wisdom / Blessing of Might | Keep it up.
            + Retribution Aura / Devotion Aura | Keep one up.
            Seal of Righteousness | Always have a seal on: your Judgement needs it.
            * Holy Shock | Pull with it, then on cooldown.
            Judgement | On cooldown.
            Holy Strike | On cooldown.
            Consecration | With mana to spare.
            Exorcism | On undead and demons.
            Flash of Light / Holy Light | Top yourself up.]], [[
            Consecration | Keep it under them.
            Judgement | On cooldown.
            Holy Strike | On cooldown.]]),
    },
    macros = {
        Retribution = { M("Pal Attack", "Holy Strike. Shift = Judgement.", "#showtooltip\n/startattack\n/cast [mod:shift] {Judgement}; {Crusader Strike|Holy Strike}"),
                        M("Pal Seal", "Your seal. Shift = your blessing.", "#showtooltip\n/cast [mod:shift] {Blessing of Might}; {Seal of Command|Seal of Righteousness}") },
        Protection = { M("Pal Attack", "Holy Strike. Shift = Judgement.", "#showtooltip\n/startattack\n/cast [mod:shift] {Judgement}; {Holy Strike}"),
                       M("Pal Seal", "Your seal. Shift = your blessing.", "#showtooltip\n/cast [mod:shift] {Blessing of Kings|Blessing of Might}; {Seal of Fury|Seal of Righteousness}") },
        Holy = { M("Pal Heal", "Heals your mouseover, your target, or yourself.", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {Flash of Light|Holy Light}") },
    } }

-- talent trees the game names differently
ns.ROTATION_SPECNAMES = { ["Feral Combat"] = "Feral", ["Beastmastery"] = "Beast Mastery" }

-- spells that need a dagger in your main hand
ns.ROTATION_DAGGER = { ["Backstab"] = true, ["Ambush"] = true, ["Mutilate"] = true }
