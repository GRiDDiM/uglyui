-- UglyUI - Rotation data: what to press, per class, spec and situation, and the macros that go with it.
-- Steps list spells in order of priority. A step can offer alternatives { "Best", "Next best", ... }:
-- the best one you know is used now, and the best one you could train is shown under "after training".
-- Macro lines use {Spell} or {Best|Fallback}; a line whose spell you don't have is left out, and in a
-- /castsequence the unknown spells are just skipped.
-- Based on the classic versions of these classes - WoW Forever may have tweaked some abilities.

local ns = UglyUI
if not ns then return end

ns.ROTATIONS = {
    SHAMAN = {
        default = "Enhancement",
        specs = {
            Enhancement = {
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Lightning Shield", "Keep it up - refresh it between pulls." },
                    { { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue on your weapon at all times." },
                    { "Lightning Bolt", "Pull with it from range, then let them come to you." },
                    { "Stormstrike", "On cooldown - your hardest hit, and it makes your next nature spell hit harder.", talent = true },
                    { "Flame Shock", "On targets that live long enough for the burn to tick out." },
                    { "Earth Shock", "Finish targets off and interrupt casters. Rank 1 is a cheap interrupt." },
                    { "Searing Totem", "Drop it on tougher fights for extra damage." },
                } },
                { key = "group", name = "Dungeon / group", steps = {
                    { { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue at all times." },
                    { { "Strength of Earth Totem" }, "Earth totem for your melee." },
                    { { "Windfury Totem", "Grace of Air Totem" }, "Air totem for your melee." },
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem - your healer will thank you." },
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
                    { "Lightning Shield", "Keep it up for when they reach you." },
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
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem for the long fights." },
                } },
                { key = "aoe", name = "Lots of enemies", steps = {
                    { "Chain Lightning", "On cooldown." },
                    { { "Magma Totem", "Fire Nova Totem" }, "Fire totem in the middle of the pack." },
                    { "Fire Nova Totem", "Another burst when it's off cooldown." },
                } },
            },
            Restoration = {
                { key = "group", name = "Healing a dungeon", steps = {
                    { { "Mana Spring Totem", "Healing Stream Totem" }, "Water totem down before the pull." },
                    { "Lesser Healing Wave", "Quick heal when someone's dropping fast." },
                    { "Healing Wave", "Bigger, slower heal - a lower rank saves mana when nobody's in danger." },
                    { "Chain Heal", "When three or more people are hurt." },
                    { { "Cure Poison", "Cure Disease" }, "Clear poisons and diseases from the group." },
                    { "Earth Shock", "Interrupt a dangerous cast if you have the mana to spare." },
                } },
                { key = "solo", name = "Leveling / solo", steps = {
                    { "Lightning Shield", "Keep it up." },
                    { { "Flametongue Weapon", "Rockbiter Weapon" }, "Weapon imbue - you'll still be hitting things." },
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
                { name = "Enh Buffs", desc = "Weapon imbue. Shift = Lightning Shield.",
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
                    { "Sinister Strike", "Builder when you're in front of the target." },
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

-- spells that need a dagger in your main hand
ns.ROTATION_DAGGER = { ["Backstab"] = true, ["Ambush"] = true }
