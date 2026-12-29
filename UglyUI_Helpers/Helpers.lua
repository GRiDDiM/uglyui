-- UglyUI - Helpers: timers, trackers and reminders, set up per spec.
-- Every spec of your class has its own set (Settings > Helpers, one tab per spec), and the set for the
-- spec you're playing runs - picked from your talents, or chosen by hand. A General tab has the helpers
-- every character gets.
--
-- Per spec:
--   Buffs & procs    - your buffs and procs with stacks and time left (procs make a sound)
--   Combat HUD       - mana / rage / energy bar (+ combo points) and your next 4 casts, or key cooldowns
--   Target debuffs   - your debuffs and DoTs on your target with time left; missing ones dimmed in a fight
--   Ready alerts     - big icon when a "use it now" ability lights up (Overpower, Revenge, Execute, Riposte...)
--   Reminders        - SHIELD DOWN, NO SEAL, NO ASPECT, BATTLE SHOUT... for the buffs your spec keeps up
--   Totem timers     - (Shaman) your four totems with time left; right-click to dismiss
--   Weapon imbue     - (Shaman) imbue / (Rogue) poison timers; pulses when missing; click to reapply
--   Class kit        - (every other class) one clickable bar: stances & forms (Warrior, Druid), shout, aspect,
--                      pet & ammo (Hunter), armor / intellect / mana gem / conjured food & water (Mage), self buffs
--                      (Priest), armor / demon / shards / healthstone / soulstone (Warlock), seal / blessing / aura (Paladin)
-- General:
--   Interrupt alert  - INTERRUPT when your target is casting something you can interrupt and you're ready
--   Low health / low mana warnings, drink reminder
--   Racials & cooldowns - your racial abilities, on-use trinkets, healthstones and potions (click to use)
--   Out of combat    - repair warning, group missing your buff, reagents & ammo, pet check, food buff in dungeons

local ns = UglyUI
if not ns then return end
local db
local _, CLASS = UnitClass("player")
local _, RACE = UnitRace("player")
local Known = ns.Known
local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local IS_ROGUE = CLASS == "ROGUE"
local IS_SHAMAN = CLASS == "SHAMAN"

---------------------------------------------------------------------------
-- What each spec gets out of the box. Lists are comma separated so they can be edited in settings.
---------------------------------------------------------------------------
local CATALOG = {
    SHAMAN = {
        { "Enhancement", imbue = { "Windfury Weapon", "Flametongue Weapon" },
          auras = "Lightning Shield, Flurry, Unleashed Rage, Clearcasting, Shamanistic Rage, Maelstrom Weapon, Bloodlust, Heroism",
          hud = "Stormstrike, Earth Shock, Flame Shock, Frost Shock, Shamanistic Rage, Feral Spirit",
          debuffs = "Flame Shock, Stormstrike, Frost Shock", ready = "", remind = { shield = true, wolf = true } },
        { "Elemental", imbue = { "Flametongue Weapon", "Flametongue Weapon" },
          auras = "Lightning Shield, Water Shield, Clearcasting, Elemental Mastery, Nature's Swiftness, Elemental Devastation, Bloodlust, Heroism",
          hud = "Flame Shock, Earth Shock, Chain Lightning, Lava Burst, Elemental Mastery, Nature's Swiftness, Thunderstorm",
          debuffs = "Flame Shock", ready = "", remind = { shield = true, wolf = true } },
        { "Restoration", imbue = { "Earthliving Weapon", "Earthliving Weapon" },
          auras = "Water Shield, Lightning Shield, Nature's Swiftness, Tidal Waves, Tidal Force, Mana Tide, Bloodlust, Heroism",
          hud = "Nature's Swiftness, Mana Tide Totem, Riptide, Earth Shield, Chain Heal, Tidal Force",
          debuffs = "", ready = "", remind = { shield = true, wolf = true } },
    },
    ROGUE = {
        { "Combat", imbue = { "Instant Poison", "Deadly Poison" },
          auras = "Slice and Dice, Adrenaline Rush, Blade Flurry, Evasion, Sprint, Remorseless",
          hud = "Kick, Gouge, Kidney Shot, Blade Flurry, Adrenaline Rush, Evasion, Sprint, Vanish, Blind",
          debuffs = "Rupture, Expose Armor, Garrote, Deadly Poison, Crippling Poison", ready = "Riposte",
          remind = { snd = true } },
        { "Assassination", imbue = { "Instant Poison", "Deadly Poison" },
          auras = "Slice and Dice, Cold Blood, Remorseless, Evasion, Sprint",
          hud = "Kick, Cold Blood, Kidney Shot, Gouge, Evasion, Sprint, Vanish, Blind",
          debuffs = "Rupture, Garrote, Deadly Poison, Expose Armor, Crippling Poison", ready = "",
          remind = { snd = true } },
        { "Subtlety", imbue = { "Instant Poison", "Crippling Poison" },
          auras = "Slice and Dice, Stealth, Premeditation, Evasion, Sprint, Master of Subtlety",
          hud = "Kick, Premeditation, Preparation, Ghostly Strike, Kidney Shot, Gouge, Vanish, Evasion, Blind",
          debuffs = "Hemorrhage, Rupture, Garrote, Expose Armor", ready = "",
          remind = { snd = true } },
    },
    WARRIOR = {
        { "Arms", auras = "Battle Shout, Enrage, Flurry, Sweeping Strikes, Bloodrage, Recklessness, Death Wish",
          hud = "Mortal Strike, Overpower, Sweeping Strikes, Pummel, Intercept, Charge, Intimidating Shout",
          debuffs = "Rend, Mortal Strike, Hamstring, Sunder Armor, Thunder Clap, Demoralizing Shout, Deep Wounds",
          ready = "Overpower, Execute, Victory Rush", remind = { battleShout = true } },
        { "Fury", auras = "Battle Shout, Enrage, Flurry, Bloodrage, Death Wish, Recklessness",
          hud = "Bloodthirst, Whirlwind, Death Wish, Pummel, Intercept, Berserker Rage, Recklessness",
          debuffs = "Sunder Armor, Demoralizing Shout, Hamstring, Deep Wounds",
          ready = "Execute, Overpower, Victory Rush", remind = { battleShout = true } },
        { "Protection", auras = "Battle Shout, Shield Block, Last Stand, Shield Wall, Bloodrage, Enrage",
          hud = "Shield Slam, Revenge, Shield Block, Taunt, Shield Bash, Mocking Blow, Last Stand, Shield Wall, Challenging Shout",
          debuffs = "Sunder Armor, Demoralizing Shout, Thunder Clap, Rend",
          ready = "Revenge, Overpower, Execute", remind = { battleShout = true } },
    },
    HUNTER = {
        { "Beast Mastery", auras = "Aspect of the Hawk, Aspect of the Monkey, Aspect of the Cheetah, Quick Shots, Rapid Fire, Bestial Wrath, The Beast Within",
          hud = "Bestial Wrath, Intimidation, Rapid Fire, Multi-Shot, Arcane Shot, Concussive Shot, Feign Death, Freezing Trap",
          debuffs = "Hunter's Mark, Serpent Sting, Concussive Shot, Wing Clip", ready = "Mongoose Bite",
          remind = { aspect = true } },
        { "Marksmanship", auras = "Aspect of the Hawk, Trueshot Aura, Quick Shots, Rapid Fire, Aspect of the Cheetah",
          hud = "Aimed Shot, Multi-Shot, Arcane Shot, Rapid Fire, Scatter Shot, Concussive Shot, Feign Death, Freezing Trap",
          debuffs = "Hunter's Mark, Serpent Sting, Scorpid Sting, Viper Sting, Concussive Shot", ready = "Mongoose Bite",
          remind = { aspect = true, trueshot = true } },
        { "Survival", auras = "Aspect of the Hawk, Aspect of the Monkey, Quick Shots, Rapid Fire, Deterrence",
          hud = "Wyvern Sting, Counterattack, Deterrence, Multi-Shot, Arcane Shot, Rapid Fire, Feign Death, Freezing Trap",
          debuffs = "Hunter's Mark, Serpent Sting, Wing Clip, Wyvern Sting", ready = "Counterattack, Mongoose Bite",
          remind = { aspect = true } },
    },
    MAGE = {
        { "Arcane", auras = "Clearcasting, Presence of Mind, Arcane Power, Mana Shield, Evocation, Arcane Intellect",
          hud = "Counterspell, Arcane Power, Presence of Mind, Evocation, Blink, Frost Nova, Arcane Explosion",
          debuffs = "Polymorph, Slow", ready = "", remind = { intellect = true, armor = true } },
        { "Fire", auras = "Clearcasting, Combustion, Fire Ward, Mana Shield, Hot Streak",
          hud = "Counterspell, Fire Blast, Combustion, Blast Wave, Dragon's Breath, Blink, Frost Nova",
          debuffs = "Fire Vulnerability, Ignite, Living Bomb, Pyroblast, Polymorph", ready = "", remind = { intellect = true, armor = true } },
        { "Frost", auras = "Clearcasting, Ice Barrier, Icy Veins, Fingers of Frost, Brain Freeze, Frost Ward",
          hud = "Counterspell, Ice Barrier, Icy Veins, Cold Snap, Cone of Cold, Frost Nova, Blink, Ice Block, Summon Water Elemental",
          debuffs = "Winter's Chill, Frostbolt, Frost Nova, Polymorph", ready = "", remind = { intellect = true, armor = true } },
    },
    DRUID = {
        { "Balance", auras = "Clearcasting, Nature's Grace, Nature's Swiftness, Innervate, Barkskin, Moonkin Form",
          hud = "Faerie Fire, Moonfire, Insect Swarm, Starfall, Innervate, Nature's Swiftness, Barkskin, Hurricane",
          debuffs = "Moonfire, Insect Swarm, Faerie Fire, Entangling Roots", ready = "", remind = { motw = true, omen = true } },
        { "Feral", auras = "Clearcasting, Tiger's Fury, Frenzied Regeneration, Enrage, Dash, Savage Roar",
          hud = "Tiger's Fury, Faerie Fire (Feral), Bash, Feral Charge, Growl, Enrage, Frenzied Regeneration, Dash",
          debuffs = "Rake, Rip, Faerie Fire (Feral), Demoralizing Roar, Mangle (Cat), Mangle (Bear)", ready = "",
          remind = { motw = true, omen = true } },
        { "Restoration", auras = "Clearcasting, Nature's Swiftness, Innervate, Barkskin, Tree of Life",
          hud = "Swiftmend, Nature's Swiftness, Innervate, Tranquility, Barkskin, Rebirth",
          debuffs = "", ready = "", remind = { motw = true, omen = true } },
    },
    PRIEST = {
        { "Discipline", auras = "Inner Fire, Inner Focus, Power Infusion, Spirit Tap, Fade",
          hud = "Power Word: Shield, Inner Focus, Power Infusion, Pain Suppression, Penance, Psychic Scream, Fade, Desperate Prayer",
          debuffs = "Shadow Word: Pain", ready = "", remind = { innerFire = true, fort = true } },
        { "Holy", auras = "Inner Fire, Inner Focus, Spirit Tap, Surge of Light, Spirit of Redemption",
          hud = "Inner Focus, Holy Nova, Circle of Healing, Prayer of Mending, Guardian Spirit, Psychic Scream, Fade, Desperate Prayer",
          debuffs = "Shadow Word: Pain, Holy Fire", ready = "", remind = { innerFire = true, fort = true } },
        { "Shadow", auras = "Shadowform, Inner Fire, Spirit Tap, Vampiric Embrace, Shadow Weaving",
          hud = "Mind Blast, Shadow Word: Death, Silence, Psychic Scream, Dispersion, Fade, Vampiric Embrace",
          debuffs = "Shadow Word: Pain, Vampiric Touch, Vampiric Embrace, Devouring Plague, Mind Flay",
          ready = "", remind = { innerFire = true, fort = true, shadowform = true } },
    },
    WARLOCK = {
        { "Affliction", auras = "Demon Armor, Demon Skin, Fel Armor, Shadow Trance, Amplify Curse",
          hud = "Amplify Curse, Death Coil, Howl of Terror, Fear, Curse of Doom, Soulshatter",
          debuffs = "Corruption, Curse of Agony, Siphon Life, Unstable Affliction, Haunt, Curse of the Elements, Curse of Shadow, Fear",
          ready = "", remind = { demonArmor = true } },
        { "Demonology", auras = "Demon Armor, Demon Skin, Fel Armor, Soul Link, Metamorphosis, Shadow Trance",
          hud = "Death Coil, Howl of Terror, Fear, Fel Domination, Metamorphosis, Soulshatter",
          debuffs = "Corruption, Curse of Agony, Immolate, Curse of the Elements, Fear", ready = "", remind = { demonArmor = true } },
        { "Destruction", auras = "Demon Armor, Demon Skin, Fel Armor, Backlash, Shadow Trance",
          hud = "Conflagrate, Shadowburn, Chaos Bolt, Shadowfury, Death Coil, Howl of Terror, Soulshatter",
          debuffs = "Immolate, Corruption, Curse of the Elements, Curse of Recklessness, Fear", ready = "",
          remind = { demonArmor = true } },
    },
    PALADIN = {
        { "Holy", auras = "Divine Favor, Divine Illumination, Light's Grace, Divine Shield, Avenging Wrath",
          hud = "Holy Shock, Divine Favor, Lay on Hands, Divine Shield, Blessing of Protection, Hammer of Justice, Cleanse",
          debuffs = "Judgement of Light, Judgement of Wisdom, Hammer of Justice", ready = "",
          remind = { seal = false, blessing = true, aura = true } },
        { "Protection", auras = "Righteous Fury, Holy Shield, Divine Protection, Divine Shield, Redoubt",
          hud = "Holy Shield, Avenger's Shield, Consecration, Judgement, Hammer of Justice, Righteous Defense, Lay on Hands, Divine Shield",
          debuffs = "Judgement of the Crusader, Judgement of Wisdom, Judgement of Light, Hammer of Justice", ready = "Hammer of Wrath",
          remind = { seal = true, blessing = true, aura = true, rfury = true } },
        { "Retribution", auras = "Vengeance, Avenging Wrath, The Art of War, Divine Shield, Blessing of Freedom",
          hud = "Crusader Strike, Judgement, Divine Storm, Consecration, Exorcism, Hammer of Justice, Repentance, Avenging Wrath",
          debuffs = "Judgement of the Crusader, Judgement of Wisdom, Judgement of Light, Hammer of Justice", ready = "Hammer of Wrath, Exorcism",
          remind = { seal = true, blessing = true, aura = true } },
    },
}
local SPECS = {}
for _, d in ipairs(CATALOG[CLASS] or {}) do SPECS[#SPECS + 1] = d[1] end
if #SPECS == 0 then
    CATALOG[CLASS] = { { "General", auras = "", hud = "", debuffs = "", ready = "", remind = {} } }
    SPECS[1] = "General"
end
local SPEC_ALIAS = { ["Feral Combat"] = "Feral", ["Beastmastery"] = "Beast Mastery" }

-- Reminders: a big pulsing word when a buff you keep up is missing.
--   any  = buff names that count (* = anything, e.g. "Seal of *")
--   need = the spell you must know for it to apply (default: the first name)
--   when = "always" (not while dead, mounted or on a taxi), "combat", "target" (fighting something),
--          or "ooc" (out of combat, outdoors, not eating or drinking - like "always" but never in a fight)
local REMIND = {
    shield      = { label = "Lightning / Water Shield in fights", text = "SHIELD DOWN", any = { "Lightning Shield", "Water Shield", "Earth Shield" }, when = "target" },
    wolf        = { label = "Ghost Wolf out of combat", text = "NO WOLF FORM", any = { "Ghost Wolf" }, when = "ooc", form = true },
    snd         = { label = "Slice and Dice in fights", text = "SLICE AND DICE", any = { "Slice and Dice" }, when = "target" },
    battleShout = { label = "Battle Shout in fights", text = "BATTLE SHOUT", any = { "Battle Shout", "Commanding Shout" }, when = "combat" },
    aspect      = { label = "An aspect", text = "NO ASPECT", any = { "Aspect of *" }, need = "Aspect of the Monkey", when = "always" },
    trueshot    = { label = "Trueshot Aura", text = "TRUESHOT AURA", any = { "Trueshot Aura" }, when = "always" },
    intellect   = { label = "Arcane Intellect", text = "ARCANE INTELLECT", any = { "Arcane Intellect", "Arcane Brilliance" }, when = "always" },
    armor       = { label = "An armor spell", text = "NO ARMOR", any = { "Frost Armor", "Ice Armor", "Mage Armor", "Molten Armor" }, need = "Frost Armor", when = "always" },
    motw        = { label = "Mark of the Wild", text = "MARK OF THE WILD", any = { "Mark of the Wild", "Gift of the Wild" }, when = "always" },
    omen        = { label = "Omen of Clarity", text = "OMEN OF CLARITY", any = { "Omen of Clarity" }, when = "always" },
    innerFire   = { label = "Inner Fire", text = "INNER FIRE", any = { "Inner Fire" }, when = "always" },
    fort        = { label = "Power Word: Fortitude", text = "FORTITUDE", any = { "Power Word: Fortitude", "Prayer of Fortitude" }, when = "always" },
    shadowform  = { label = "Shadowform in fights", text = "SHADOWFORM", any = { "Shadowform" }, when = "combat" },
    demonArmor  = { label = "Demon Skin / Armor", text = "NO ARMOR", any = { "Demon Skin", "Demon Armor", "Fel Armor" }, need = "Demon Skin", when = "always" },
    seal        = { label = "A seal in fights", text = "NO SEAL", any = { "Seal of *" }, need = "Seal of Righteousness", when = "target" },
    blessing    = { label = "A blessing", text = "NO BLESSING", any = { "Blessing of *", "Greater Blessing of *" }, need = "Blessing of Might", when = "always" },
    aura        = { label = "A paladin aura", text = "NO AURA", any = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "* Resistance Aura", "Sanctity Aura", "Crusader Aura" }, need = "Devotion Aura", when = "always" },
    rfury       = { label = "Righteous Fury", text = "RIGHTEOUS FURY", any = { "Righteous Fury" }, when = "always" },
}
local CLASS_REMIND = {
    SHAMAN = { "shield", "wolf" }, ROGUE = { "snd" }, WARRIOR = { "battleShout" }, HUNTER = { "aspect", "trueshot" },
    MAGE = { "intellect", "armor" }, DRUID = { "motw", "omen" }, PRIEST = { "innerFire", "fort", "shadowform" },
    WARLOCK = { "demonArmor" }, PALADIN = { "seal", "blessing", "aura", "rfury" },
}

local RACIALS = {
    Human = { "Perception" }, Dwarf = { "Stoneform" }, NightElf = { "Shadowmeld" }, Gnome = { "Escape Artist" },
    Draenei = { "Gift of the Naaru" }, Orc = { "Blood Fury" }, Scourge = { "Will of the Forsaken", "Cannibalize" },
    Tauren = { "War Stomp" }, Troll = { "Berserking" }, BloodElf = { "Arcane Torrent" },
}
local INTERRUPTS = {
    SHAMAN = { "Wind Shear", "Earth Shock" }, ROGUE = { "Kick" }, WARRIOR = { "Pummel", "Shield Bash" },
    MAGE = { "Counterspell" }, PRIEST = { "Silence" }, DRUID = { "Bash", "Feral Charge" },
    PALADIN = { "Hammer of Justice" }, HUNTER = { "Silencing Shot", "Scatter Shot" },
}
local GROUP_BUFF = {
    MAGE = { "Arcane Intellect", "Arcane Brilliance" }, PRIEST = { "Power Word: Fortitude", "Prayer of Fortitude" },
    DRUID = { "Mark of the Wild", "Gift of the Wild" },
}
-- reagents: item name, warn at, spell you need for it to matter
local REAGENTS = {
    SHAMAN = { { "Ankh", 3, "Reincarnation" } }, ROGUE = { { "Flash Powder", 5, "Vanish" } },
    MAGE = { { "Arcane Powder", 10, "Arcane Brilliance" }, { "Rune of Teleportation", 2, "Teleport: Stormwind" },
             { "Rune of Teleportation", 2, "Teleport: Orgrimmar" } },
    PRIEST = { { "Sacred Candle", 5, "Prayer of Fortitude" } }, WARLOCK = { { "Soul Shard", 3, "Summon Voidwalker" } },
    PALADIN = { { "Symbol of Divinity", 2, "Divine Intervention" } }, DRUID = { { "Maple Seed", 2, "Rebirth" } },
}
local PET_SPELL = { HUNTER = "Call Pet", WARLOCK = "Summon Imp" }
local POTIONS = { "Healthstone", "Healing Potion", "Mana Potion" }

ns.IMBUES = { "Flametongue Weapon", "Windfury Weapon", "Rockbiter Weapon", "Frostbrand Weapon", "Earthliving Weapon" }
ns.POISONS = { "Instant Poison", "Deadly Poison", "Wound Poison", "Crippling Poison", "Mind-numbing Poison" }
ns.HELPER_CLASS = CLASS
ns.HELPER_SPECS = SPECS

---------------------------------------------------------------------------
-- Class kit (every class that has no totems / imbues / poisons): one clickable bar with
-- what that class keeps up - stances & forms, self buffs, seal / blessing / aura, aspect,
-- pet, ammo, soul shards, healthstones, mana gems and conjured food & water.
--   buff  - time left on you (or ON); dim + pulse when missing; click casts your pick
--   forms - one button per stance / form; the one you're in is lit; click to switch
--   item  - count in your bags; left-click uses it (or makes one if you have none), right-click makes one
--   pet   - pet health (hunters: happiness ring); click calls / revives / heals / summons
--   ammo  - ammo left in your ammo slot
---------------------------------------------------------------------------
local KIT = {
    WARRIOR = {
        { kind = "forms" },
        { kind = "buff", key = "shout", label = "Shout", choices = { "Battle Shout", "Commanding Shout" }, warn = 20 },
    },
    HUNTER = {
        { kind = "buff", key = "aspect", label = "Aspect", any = { "Aspect of *" }, warn = 0,
          choices = { "Aspect of the Hawk", "Aspect of the Dragonhawk", "Aspect of the Monkey", "Aspect of the Viper",
                      "Aspect of the Cheetah", "Aspect of the Pack", "Aspect of the Wild" } },
        { kind = "buff", key = "trueshot", label = "Trueshot", choices = { "Trueshot Aura" }, warn = 0, specs = { Marksmanship = true } },
        { kind = "pet", key = "pet", label = "Pet" },
        { kind = "ammo", key = "ammo", label = "Ammo", low = 200 },
    },
    MAGE = {
        { kind = "buff", key = "armor", label = "Armor", choices = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" }, warn = 60 },
        { kind = "buff", key = "intellect", label = "Intellect", choices = { "Arcane Intellect", "Arcane Brilliance" }, warn = 60 },
        { kind = "item", key = "gem", label = "Mana gem", low = 1,
          items = { "Mana Sapphire", "Mana Emerald", "Mana Ruby", "Mana Citrine", "Mana Jade", "Mana Agate" },
          make = { "Conjure Mana Agate", "Conjure Mana Jade", "Conjure Mana Citrine", "Conjure Mana Ruby", "Conjure Mana Emerald", "Conjure Mana Sapphire" } },
        { kind = "item", key = "water", label = "Water", low = 5,
          match = function(n) return n:find("^Conjured") and (n:find("Water") or n:find("Biscuit") or n:find("Strudel")) end,
          make = { "Conjure Water" } },
        { kind = "item", key = "food", label = "Food", low = 5,
          match = function(n) return n:find("^Conjured") and not (n:find("Water") or n:find("Biscuit") or n:find("Strudel")) end,
          make = { "Conjure Food" } },
    },
    DRUID = {
        { kind = "forms" },
        { kind = "buff", key = "motw", label = "Mark", choices = { "Mark of the Wild", "Gift of the Wild" }, warn = 60 },
        { kind = "buff", key = "thorns", label = "Thorns", choices = { "Thorns" }, warn = 30 },
        { kind = "buff", key = "omen", label = "Omen", choices = { "Omen of Clarity" }, warn = 60 },
    },
    PRIEST = {
        { kind = "buff", key = "innerFire", label = "Inner Fire", choices = { "Inner Fire" }, warn = 30 },
        { kind = "buff", key = "fort", label = "Fortitude", choices = { "Power Word: Fortitude", "Prayer of Fortitude" }, warn = 60 },
        { kind = "buff", key = "spirit", label = "Spirit", choices = { "Divine Spirit", "Prayer of Spirit" }, warn = 60 },
        { kind = "buff", key = "shadowProt", label = "Shadow Prot", choices = { "Shadow Protection", "Prayer of Shadow Protection" }, warn = 60 },
        { kind = "buff", key = "fearWard", label = "Fear Ward", choices = { "Fear Ward" }, warn = 0 },
        { kind = "buff", key = "shadowform", label = "Shadowform", choices = { "Shadowform" }, warn = 0, specs = { Shadow = true } },
    },
    WARLOCK = {
        { kind = "buff", key = "armor", label = "Armor", choices = { "Fel Armor", "Demon Armor", "Demon Skin" }, warn = 60 },
        { kind = "pet", key = "pet", label = "Demon",
          choices = { "Summon Imp", "Summon Voidwalker", "Summon Succubus", "Summon Felhunter", "Summon Felguard" } },
        { kind = "item", key = "shards", label = "Shards", items = { "Soul Shard" }, low = 3 },
        { kind = "item", key = "healthstone", label = "Healthstone", low = 1, match = function(n) return n:find("Healthstone") end,
          make = { "Create Healthstone (Minor)", "Create Healthstone (Lesser)", "Create Healthstone",
                   "Create Healthstone (Greater)", "Create Healthstone (Major)", "Create Healthstone (Master)", "Create Healthstone (Fel)" } },
        { kind = "item", key = "soulstone", label = "Soulstone", low = 1, match = function(n) return n:find("Soulstone") end,
          make = { "Create Soulstone (Minor)", "Create Soulstone (Lesser)", "Create Soulstone",
                   "Create Soulstone (Greater)", "Create Soulstone (Major)", "Create Soulstone (Master)", "Create Soulstone (Fel)" } },
    },
    PALADIN = {
        { kind = "buff", key = "seal", label = "Seal", any = { "Seal of *" }, warn = 0, combatOnly = true,
          choices = { "Seal of Righteousness", "Seal of Command", "Seal of Vengeance", "Seal of Corruption", "Seal of Wisdom",
                      "Seal of Light", "Seal of Justice", "Seal of the Crusader" } },
        { kind = "buff", key = "blessing", label = "Blessing", any = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings",
              "Blessing of Sanctuary", "Blessing of Salvation", "Blessing of Light", "Greater Blessing of *" }, warn = 30,
          choices = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary", "Blessing of Salvation", "Blessing of Light" } },
        { kind = "buff", key = "aura", label = "Aura", warn = 0,
          choices = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Crusader Aura", "Sanctity Aura",
                      "Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura" } },
        { kind = "buff", key = "rfury", label = "Fury", choices = { "Righteous Fury" }, warn = 0, specs = { Protection = true } },
    },
}
-- what each spec picks out of the box (anything not listed: the first one you know)
local KIT_PICKS = {
    HUNTER  = { ["Beast Mastery"] = { aspect = "Aspect of the Hawk" }, Marksmanship = { aspect = "Aspect of the Hawk" },
                Survival = { aspect = "Aspect of the Hawk" } },
    MAGE    = { Arcane = { armor = "Mage Armor" }, Fire = { armor = "Molten Armor" }, Frost = { armor = "Ice Armor" } },
    WARLOCK = { Affliction = { pet = "Summon Felhunter" }, Demonology = { pet = "Summon Felguard" }, Destruction = { pet = "Summon Imp" } },
    PALADIN = { Holy = { seal = "Seal of Wisdom", blessing = "Blessing of Wisdom", aura = "Concentration Aura" },
                Protection = { seal = "Seal of Righteousness", blessing = "Blessing of Kings", aura = "Devotion Aura" },
                Retribution = { seal = "Seal of Command", blessing = "Blessing of Might", aura = "Retribution Aura" } },
    WARRIOR = { Arms = { shout = "Battle Shout" }, Fury = { shout = "Battle Shout" }, Protection = { shout = "Commanding Shout" } },
}
local KIT_LABEL = {
    WARRIOR = "Stances & shouts", HUNTER = "Aspect, pet & ammo", MAGE = "Armor, gems & conjures", DRUID = "Forms & buffs",
    PRIEST = "Self buffs", WARLOCK = "Armor, demon & stones", PALADIN = "Seal, blessing & aura",
}
local MY_KIT = KIT[CLASS]
local HAS_KIT = MY_KIT ~= nil


local function SpecDefaults(d)
    local remind = {}
    local picks = KIT_PICKS[CLASS] and KIT_PICKS[CLASS][d[1]] or {}
    for _, k in ipairs(CLASS_REMIND[CLASS] or {}) do remind[k] = d.remind and d.remind[k] and true or false end
    local t = {
        procs = true, auras = d.auras or "",
        hud = true, hudSpells = d.hud or "",
        debuffs = (d.debuffs or "") ~= "", debuffList = d.debuffs or "", debuffMissing = true,
        ready = (d.ready or "") ~= "", readyList = d.ready or "", readySound = true,
        remind = remind,
        totems = IS_SHAMAN, imbue = IS_SHAMAN or IS_ROGUE,
        imbueMH = d.imbue and d.imbue[1] or "", imbueOH = d.imbue and d.imbue[2] or "",
    }
    if HAS_KIT then
        t.kit = true
        for _, slot in ipairs(MY_KIT) do
            if slot.choices and #slot.choices > 1 then t["kit_" .. slot.key] = picks[slot.key] or slot.choices[1] end
        end
    end
    return t
end
local specDefaults = {}
for _, d in ipairs(CATALOG[CLASS]) do specDefaults[d[1]] = SpecDefaults(d) end

local M = {
    key = "helpers",
    defaults = {
        spec    = "Auto",   -- or one of your specs
        scale   = 1,        -- size of every helper
        totems  = { onBar = true, scale = 1, elementColors = true, showEmpty = false, point = { "BOTTOM", "BOTTOM", -250, 130 } },
        imbue   = { scale = 1, warnSecs = 60, sound = false, point = { "BOTTOM", "BOTTOM", 250, 130 } },
        kit     = { scale = 1.5, point = { "BOTTOM", "BOTTOM", 0, 84 } },   -- see PlaceKit
        totemScale = 1.5,
        totemSpot = true,   -- Blizzard's totem bar above the XP bar (unless you moved it in Edit Mode)
        procs   = { scale = 1, warnPoint = { "CENTER", "CENTER", 0, -150 },   -- the helper alerts (SHIELD DOWN...)
                    point = { "BOTTOM", "BOTTOM", 0, 500 } },
        hud     = { scale = 1, showMana = true, showCombo = true, icons = "Next casts", width = 220, point = { "BOTTOM", "BOTTOM", 0, 425 } },
        debuffs = { scale = 1, point = { "BOTTOM", "BOTTOM", 0, 560 } },
        ready   = { scale = 1, point = { "CENTER", "CENTER", 0, -95 } },
        cds     = { scale = 1, point = { "BOTTOM", "BOTTOM", 0, 84 } },   -- see PlaceCds
        general = {
            interrupt = true, alertSound = true,
            lowHealth = true, lowHealthAt = 30,
            lowMana = true, lowManaAt = 15, drink = true, drinkAt = 40,
            racial = false, trinkets = false, potions = false,   -- off: the PANIC bar has these
            durability = true, durabilityAt = 20,
            groupBuff = true, reagents = true, reagentList = "", pet = true, food = false,
            wolfIndoors = false,   -- Ghost Wolf reminder indoors too (on its own when you have a Ghost Wolf talent)
        },
        specs = specDefaults,
    },
}
ns.RegisterModule(M)

---------------------------------------------------------------------------
-- Small tools
---------------------------------------------------------------------------
local ELEMENT_COLORS = { { 1, 0.35, 0.1 }, { 0.65, 0.45, 0.2 }, { 0.2, 0.55, 1 }, { 0.85, 0.9, 1 } } -- fire, earth, water, air

local splitCache = {}
local function Split(s)
    s = s or ""
    local t = splitCache[s]
    if t then return t end
    t = {}
    for n in s:gmatch("[^,]+") do
        n = n:match("^%s*(.-)%s*$")
        if n ~= "" then t[#t + 1] = n end
    end
    splitCache[s] = t
    return t
end

local function SpellInfo(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, i = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(i) == "table" then return i.name, i.iconID, i.spellID end
        return
    end
    if GetSpellInfo then
        local n, _, icon, _, _, _, id = GetSpellInfo(name)
        return n, icon, id
    end
end

local knownCache = {}
local function Knows(name)
    if not name then return false end
    if name == "Ghost Wolf" and IsPlayerSpell and IsPlayerSpell(2645) then return true end
    local k = knownCache[name]
    if k ~= nil then return k end
    local _, _, id = SpellInfo(name)
    k = false
    if id then
        if IsPlayerSpell and IsPlayerSpell(id) then k = true
        elseif IsSpellKnown and IsSpellKnown(id) then k = true end
    end
    knownCache[name] = k
    return k
end

local function SpellCD(name)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, c = pcall(C_Spell.GetSpellCooldown, name)
        if ok and c then return c.startTime, c.duration end
    elseif GetSpellCooldown then
        return GetSpellCooldown(name)
    end
end

local function Usable(name)
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u = pcall(C_Spell.IsSpellUsable, name)
        return ok and ns.Truthy(u)
    end
    if IsUsableSpell then return ns.Truthy(IsUsableSpell(name)) end
    return true
end

-- off cooldown (the global cooldown doesn't count); unreadable counts as ready
local function Ready(name)
    local s, d = SpellCD(name)
    if ns.IsSecret(s) or ns.IsSecret(d) then return true end
    return not (s and d and d > 1.6 and s > 0)
end

local function InRange(name)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, v = pcall(C_Spell.IsSpellInRange, name, "target")
        r = ok and v
    elseif IsSpellInRange then
        r = IsSpellInRange(name, "target")
    end
    if ns.IsSecret(r) or r == nil then return true end
    return r == true or r == 1
end

local function Remaining(sec)
    if sec >= 60 then return ("%dm"):format(math.ceil(sec / 60)) end
    return ("%d"):format(math.ceil(sec))
end

local patCache = {}
local function Matches(pattern, name)
    if not pattern:find("*", 1, true) then return pattern == name end
    local p = patCache[pattern]
    if not p then
        p = "^" .. (pattern:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*")) .. "$"
        patCache[pattern] = p
    end
    return name:match(p) ~= nil
end

local function HasAny(auras, any)
    for _, a in ipairs(any) do
        if a:find("*", 1, true) then
            for n in pairs(auras) do if Matches(a, n) then return true end end
        elseif auras[a] then
            return true
        end
    end
    return false
end

-- auras on a unit: { [name] = { icon, count, dur, exp } }
local function Scan(unit, filter)
    local found = {}
    pcall(function()
        for i = 1, 40 do
            local name, icon, count, dur, exp
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local d = C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
                if not d then break end
                name, icon, count, dur, exp = d.name, d.icon, d.applications, d.duration, d.expirationTime
            else
                local n, ic, c, _, du, ex = UnitAura(unit, i, filter)
                if not n then break end
                name, icon, count, dur, exp = n, ic, c, du, ex
            end
            if name and not ns.IsSecret(name) then
                found[name] = { icon = icon, count = Known(count), dur = Known(dur), exp = Known(exp) }
            end
        end
    end)
    return found
end

local function Attackable()
    return ns.Truthy(UnitExists("target")) and ns.Truthy(UnitCanAttack("player", "target"))
        and not ns.Truthy(UnitIsDeadOrGhost("target"))
end
local function Busy() return UnitIsDeadOrGhost("player") or (IsMounted and IsMounted()) or (UnitOnTaxi and UnitOnTaxi("player")) end

---------------------------------------------------------------------------
-- Which spec is running
---------------------------------------------------------------------------
local active = SPECS[1]
local function IsSpec(n) for _, s in ipairs(SPECS) do if s == n then return true end end end

local function TalentSpec()
    local best, most = nil, 0
    -- the Talents module reads WoW Forever's newer talent system (the old per-tree count is always 0 there)
    if ns.TalentTreesSpent then
        for _, tr in ipairs(ns.TalentTreesSpent()) do
            local name = SPEC_ALIAS[tr.name] or tr.name
            if IsSpec(name) and tr.spent > most then best, most = name, tr.spent end
        end
        if best then return best end
    end
    if not (GetNumTalentTabs and GetTalentTabInfo) then return end
    for tab = 1, GetNumTalentTabs() or 0 do
        local r = { pcall(GetTalentTabInfo, tab) }
        local name, spent
        if r[1] then
            if type(r[2]) == "number" and type(r[3]) == "string" then name, spent = r[3], r[6]   -- id, name, desc, icon, spent
            else name, spent = r[2], r[4] end                                                    -- name, icon, spent
        end
        name = SPEC_ALIAS[name] or name
        if type(spent) == "number" and spent > most and IsSpec(name) then best, most = name, spent end
    end
    return best
end

local how = "first"
local function PickSpec()
    local want = db.helpers.spec
    if want and want ~= "Auto" and IsSpec(want) then active, how = want, "chosen" return end
    -- wearing a gear set named after a spec (needs the Gear module)
    local presets = {}
    for _, s in ipairs(SPECS) do presets[#presets + 1] = { s } end
    local worn = ns.WornSpecSet and ns.WornSpecSet(presets)
    if worn and IsSpec(worn) then active, how = worn, "set" return end
    local t = TalentSpec()
    if t then active, how = t, "talents" return end
    local g = ns.GearSpec and ns.GearSpec()
    if g and IsSpec(g) then active, how = g, "gear" return end
    active, how = (IS_SHAMAN and IsSpec("Enhancement")) and "Enhancement" or SPECS[1], "first"
end
function ns.HelperActiveSpec() return active, how end

local function Spec() return db.helpers.specs[active] or specDefaults[active] or {} end
local function G() return db.helpers.general end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local root = CreateFrame("Frame", "UglyUIHelpers", UIParent)
root:SetAllPoints()
root.loadedAt = GetTime()

-- a themed icon: ring + dark inner + icon + cooldown swipe + text
local function Icon(parent, size, secure, name)
    local f = CreateFrame("Button", name, parent, secure and "SecureActionButtonTemplate" or nil)
    f:SetSize(size, size)
    f.ring = ns.MaskedTex(f, "BACKGROUND", "circle")
    f.inner = ns.MaskedTex(f, "BORDER", "circle")
    f.icon = ns.MaskedTex(f, "ARTWORK", "circle")
    f.glow = ns.MaskedTex(f, "OVERLAY", "circle")
    f.glow:SetBlendMode("ADD")
    f.glow:SetAlpha(0)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetDrawEdge(false)
    if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(true) end
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(f.cd:GetFrameLevel() + 2)
    f.text = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.text:SetPoint("TOP", f, "BOTTOM", 0, -1)
    f.count = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", -2, 2)
    return f
end

local function StyleIcon(f, size, r, g, b)
    local shape = db.padShape or "circle"
    for _, t in ipairs({ f.ring, f.inner, f.icon, f.glow }) do ns.SetMaskShape(t, shape) end
    if f.cd.SetSwipeTexture then f.cd:SetSwipeTexture(ns.SHAPES[shape] or ns.SHAPES.circle) end
    f:SetSize(size, size)
    local bs = math.max(1, db.borderSize)
    ns.Inset(f.ring, f, 0)
    ns.Inset(f.inner, f, bs)
    ns.Inset(f.icon, f, bs + 1)
    ns.Inset(f.glow, f, 0)
    f.cd:ClearAllPoints()
    f.cd:SetPoint("TOPLEFT", bs + 1, -(bs + 1))
    f.cd:SetPoint("BOTTOMRIGHT", -(bs + 1), bs + 1)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if not r then r, g, b = ns.BorderRGB() end
    f.ring:SetColorTexture(r, g, b, db.borderAlpha)
    f.inner:SetColorTexture(0.04, 0.04, 0.05, 0.9)
    f.glow:SetColorTexture(r, g, b, 1)
end

local function Holder(name, label, key)
    local f = CreateFrame("Frame", name, root)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    ns.CreateMover(f, label, function(p) db.helpers[key].point = p end)
    return f
end

-- a row of plain (non-clickable) icons, centered on its holder
local function ShowIcons(bar, pool, entries, size, gap)
    gap = gap or 6
    local now = GetTime()
    for i, e in ipairs(entries) do
        local f = pool[i]
        if not f then
            f = Icon(bar, size)
            f:EnableMouse(false)
            StyleIcon(f, size)
            pool[i] = f
        end
        f:Show()
        f.icon:SetTexture(e.icon)
        f.icon:SetDesaturated(e.dim and true or false)
        f:SetAlpha(e.dim and 0.45 or 1)
        f.count:SetText((e.count and e.count > 1) and e.count or "")
        if e.dur and e.dur > 0 and e.exp then
            f.text:SetText(Remaining(math.max(0, e.exp - now)))
            if f.exp ~= e.exp then f.cd:SetCooldown(e.exp - e.dur, e.dur) f.exp = e.exp end
        else
            f.text:SetText(e.label or "")
            f.cd:Clear()
            f.exp = nil
        end
        f.glow:SetAlpha(e.glow and (0.3 + 0.3 * math.sin(now * 6)) or 0)
        f:ClearAllPoints()
        f:SetPoint("CENTER", bar, "CENTER", (i - (#entries + 1) / 2) * (size + gap), 0)
    end
    for i = #entries + 1, #pool do pool[i]:Hide() end
end

---------------------------------------------------------------------------
-- Totem timers (Shaman)
---------------------------------------------------------------------------
local totemBar = Holder("UglyUITotems", "Totem timers", "totems")
local totems = {}
if IS_SHAMAN then
    for slot = 1, 4 do
        local b = Icon(totemBar, 36, true, "UglyUITotem" .. slot)
        b:RegisterForClicks("RightButtonUp", "RightButtonDown")   -- which one counts depends on the "cast on key down" setting
        b:SetAttribute("type2", "destroytotem")
        b:SetAttribute("totem-slot", slot)
        b.slot = slot
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if GetTotemInfo then
                local have, name = GetTotemInfo(self.slot)
                GameTooltip:AddLine(Known(have) and Known(name) or "No totem", 1, 0.82, 0)
            end
            GameTooltip:AddLine("Right-click to dismiss", 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        totems[slot] = b
    end
end

-- the timers on the game's own totem bar: one see-through layer per button, clicks go through to the button
local barTimers, onTotemBar = nil, false
local TOTEM_ORDER = { 2, 1, 3, 4 }   -- the bar goes earth, fire, water, air
local function BarTimer(i)
    barTimers = barTimers or {}
    local t, host = barTimers[i], _G["MultiCastSlotButton" .. i]
    if t or not host or InCombatLockdown() then return t end
    t = CreateFrame("Frame", nil, _G.UglyUITotemBar or host)
    t:SetAllPoints(host)
    t:SetFrameLevel(host:GetFrameLevel() + 20)
    t:EnableMouse(false)
    t.cd = CreateFrame("Cooldown", nil, t, "CooldownFrameTemplate")
    t.cd:SetAllPoints()
    t.cd:SetDrawEdge(false)
    if t.cd.SetHideCountdownNumbers then t.cd:SetHideCountdownNumbers(true) end
    local over = CreateFrame("Frame", nil, t)
    over:SetAllPoints()
    over:SetFrameLevel(t.cd:GetFrameLevel() + 2)
    t.text = over:CreateFontString(nil, "OVERLAY")
    t.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "THICKOUTLINE")
    t.text:SetPoint("BOTTOM", t, "BOTTOM", 0, 1)
    -- a different totem down than the one on the button: show which, in the corner
    t.other = over:CreateTexture(nil, "OVERLAY")
    t.other:SetSize(13, 13)
    t.other:SetPoint("TOPRIGHT", 2, 2)
    t.other:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.slot = (type(SHAMAN_TOTEM_PRIORITIES) == "table" and SHAMAN_TOTEM_PRIORITIES[i]) or TOTEM_ORDER[i]
    barTimers[i] = t
    return t
end
local function ButtonIcon(i)   -- the picture on the bar right now (it has three pages of four)
    for page = 0, 2 do
        local b = _G["MultiCastActionButton" .. (page * 4 + i)]
        if b and b:IsVisible() then
            local ic = b.icon or _G["MultiCastActionButton" .. (page * 4 + i) .. "Icon"]
            return ic and Known(ic:GetTexture())
        end
    end
end
local function UpdateBarTimers(now)
    for i = 1, 4 do
        local t = barTimers and barTimers[i] or onTotemBar and BarTimer(i) or nil
        if t then
            local have, _, start, dur, icon = GetTotemInfo(t.slot)
            have, start, dur, icon = Known(have), Known(start), Known(dur), Known(icon)
            if onTotemBar and have and type(dur) == "number" and dur > 0 and type(start) == "number" then
                local left = start + dur - now
                t.text:SetText(Remaining(math.max(0, left)))
                if left < 10 then t.text:SetTextColor(1, 0.3, 0.25) else t.text:SetTextColor(1, 1, 1) end
                if t.started ~= start then t.cd:SetCooldown(start, dur) t.started = start end
                local mine = ButtonIcon(i)
                local other = icon and mine and icon ~= mine
                if other then t.other:SetTexture(icon) end
                t.other:SetShown(other and true or false)
                t:Show()
            else
                t.started = nil
                t:Hide()
            end
        end
    end
end
-- right-click a totem on the bar to dismiss it (outside combat, once)
local dismissReady
local function BarDismiss()
    if dismissReady or InCombatLockdown() then return end
    dismissReady = true
    for n = 1, 12 do
        local b = _G["MultiCastActionButton" .. n]
        if b and b.SetAttribute then
            local i = (n - 1) % 4 + 1
            pcall(b.SetAttribute, b, "type2", "destroytotem")
            pcall(b.SetAttribute, b, "totem-slot", (type(SHAMAN_TOTEM_PRIORITIES) == "table" and SHAMAN_TOTEM_PRIORITIES[i]) or TOTEM_ORDER[i])
        end
    end
end

local function UpdateTotems()
    if not GetTotemInfo then return end
    UpdateBarTimers(GetTime())
    if onTotemBar then return end
    local T = db.helpers.totems
    local now = GetTime()
    for slot, b in ipairs(totems) do
        local have, _, start, dur, icon = GetTotemInfo(slot)
        have, start, dur = Known(have), Known(start), Known(dur)
        if have and type(dur) == "number" and dur > 0 and type(start) == "number" then
            b.icon:SetTexture(icon)
            b.icon:SetDesaturated(false)
            b:SetAlpha(1)
            b.text:SetText(Remaining(start + dur - now))
            if b.started ~= start then b.cd:SetCooldown(start, dur) b.started = start end
        else
            b.icon:SetTexture(nil)
            b.cd:Clear()
            b.started = nil
            b.text:SetText("")
            b:SetAlpha(T.showEmpty and 0.35 or 0)
        end
    end
end

---------------------------------------------------------------------------
-- Weapon imbue (Shaman) / poisons (Rogue)
---------------------------------------------------------------------------
local imbueBar = Holder("UglyUIImbue", IS_ROGUE and "Poisons" or "Weapon imbue", "imbue")
local imbues = {}
if IS_SHAMAN or IS_ROGUE then
    for i, hand in ipairs({ "main", "off" }) do
        local b = Icon(imbueBar, 40, true, "UglyUIImbue" .. hand)
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("type", IS_ROGUE and "item" or "spell")
        if IS_ROGUE then b:SetAttribute("target-slot", i == 1 and 16 or 17) end
        b.hand = hand
        b.label = imbueBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine((self.hand == "main" and "Main hand" or "Off hand") .. (IS_ROGUE and " poison" or " imbue"), 1, 0.82, 0)
            if IS_ROGUE then
                local item = self:GetAttribute("item")
                GameTooltip:AddLine(item and ("Click to apply " .. item) or "No matching poison in your bags", 1, 1, 1)
            else
                GameTooltip:AddLine("Click to cast " .. (self:GetAttribute("spell") or "?"), 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        imbues[i] = b
    end
end

local function BagScan(fn)
    local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if not (numSlots and itemLink) then return end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (numSlots(bag) or 0) do
            local link = itemLink(bag, slot)
            if link then fn(link) end
        end
    end
end

-- The best item in your bags whose name starts with `base` ("Instant Poison" finds
-- "Instant Poison VI" over "Instant Poison II"). Returns the full item name, or nil.
function ns.FindPoison(base)
    if not base or base == "" then return nil end
    local best, bestLevel
    BagScan(function(link)
        local name, _, _, ilvl, minLevel = GII(link)
        if name and name:sub(1, #base) == base then
            local lvl = (minLevel or 0) * 1000 + (ilvl or 0)
            if not bestLevel or lvl > bestLevel then best, bestLevel = name, lvl end
        end
    end)
    return best
end

local warned = {}
local function UpdateImbue()
    local I = db.helpers.imbue
    local hasMH, mhExp, mhCharges, _, hasOH, ohExp, ohCharges = GetWeaponEnchantInfo()
    hasMH, mhExp, mhCharges = Known(hasMH), Known(mhExp), Known(mhCharges)
    hasOH, ohExp, ohCharges = Known(hasOH), Known(ohExp), Known(ohCharges)
    local data = { { hasMH, mhExp, mhCharges, 16 }, { hasOH, ohExp, ohCharges, 17 } }
    local t = GetTime()
    for i, b in ipairs(imbues) do
        local has, exp, charges, invSlot = unpack(data[i])
        local weaponTex = GetInventoryItemTexture("player", invSlot)
        local ohLink = GetInventoryItemLink("player", 17)
        local isWeapon = weaponTex and (invSlot == 16 or (ohLink and (select(9, GII(ohLink)) or ""):find("WEAPON")))
        local want = (i == 1) and Spec().imbueMH or Spec().imbueOH
        if not isWeapon or not want or want == "" then
            b:SetAlpha(0)
            b.label:SetText("")
        else
            b:SetAlpha(1)
            b.icon:SetTexture(weaponTex)
            local secs = has and exp and exp / 1000 or 0
            local low = (not has) or secs < I.warnSecs
            b.icon:SetDesaturated(not has)
            b.text:SetText(has and Remaining(secs) or "|cffff5555NONE|r")
            b.count:SetText((charges and charges > 0) and charges or "")
            b.glow:SetAlpha(low and (0.25 + 0.25 * math.sin(t * 6)) or 0)
            b.label:SetText(i == 1 and "MH" or "OH")
            if low and not warned[i] then
                warned[i] = true
                if I.sound and ns.SfxEnabled and ns.SfxEnabled("warnings") then ns.Sfx("warn", "warnings") end
                if I.sound then
                    ns.P((i == 1 and "main hand" or "off hand") .. (IS_ROGUE and " poison " or " imbue ")
                        .. (has and "running low" or "missing") .. "!")
                end
            elseif not low then
                warned[i] = nil
            end
        end
    end
end

-- a pick you haven't learned yet: the best one you do know
local function ImbueSpell(want)
    if not IS_SHAMAN or not want or want == "" or Knows(want) then return want end
    for _, n in ipairs({ "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }) do if Knows(n) then return n end end
    return want
end
-- point the click-to-apply buttons at this spec's choices (out of combat only)
local function ImbueTargets()
    if InCombatLockdown() then return false end
    for i, b in ipairs(imbues) do
        local want = (i == 1) and Spec().imbueMH or Spec().imbueOH
        if IS_ROGUE then b:SetAttribute("item", ns.FindPoison(want)) else b:SetAttribute("spell", ImbueSpell(want)) end
    end
    return true
end

---------------------------------------------------------------------------
-- Class kit bar (see KIT near the top)
---------------------------------------------------------------------------
local kitBar = Holder("UglyUIClassKit", KIT_LABEL[CLASS] or "Class kit", "kit")
local kitButtons, kitEntries = {}, {}
local needKit = false
local KIT_SIZE, KIT_GAP = 36, 8
local ItemCDKit = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
local HAPPY_COLORS = { { 1, 0.25, 0.2 }, { 1, 0.85, 0.2 }, { 0.3, 1, 0.35 } }   -- unhappy, content, happy

-- the spell a slot casts: this spec's pick if you know it, else the first one you know
local function KitSpell(slot)
    local pick = Spec()["kit_" .. slot.key]
    if pick and pick ~= "" and Knows(pick) then return pick end
    for _, c in ipairs(slot.choices or {}) do if Knows(c) then return c end end
end
local function BestMake(slot)
    local best
    for _, s in ipairs(slot.make or {}) do if Knows(s) then best = s end end
    return best
end
-- best matching item in your bags: id, name, icon, count
local function KitItem(slot)
    local best, bestLvl, bestName, bestIcon
    BagScan(function(link)
        local name, _, _, ilvl, minLevel, _, _, _, _, icon = GII(link)
        if not name then return end
        local hit = false
        if slot.match then hit = slot.match(name) and true or false
        else for _, n in ipairs(slot.items or {}) do if name == n then hit = true break end end end
        if hit then
            local id = tonumber(link:match("item:(%d+)"))
            local lvl = (minLevel or 0) * 1000 + (ilvl or 0)
            if id and (not bestLvl or lvl > bestLvl) then best, bestLvl, bestName, bestIcon = id, lvl, name, icon end
        end
    end)
    local n = 0
    if best then
        local f = (C_Item and C_Item.GetItemCount) or GetItemCount
        local ok, c = pcall(f, best)
        n = ok and tonumber(c) or 0
    end
    return best, bestName, bestIcon, n
end

local function FormInfo(i)
    local r = { pcall(GetShapeshiftFormInfo, i) }
    if not r[1] then return end
    local icon, a, b, c, d = r[2], r[3], r[4], r[5], r[6]
    local name, active, id
    if type(a) == "string" then name, active = a, b                 -- icon, name, active, castable
    else active, id = a, c end                                      -- icon, active, castable, spellID
    if id and not name then name = SpellInfo(id) end
    return icon, name, Known(active) and true or false, id
end

local function KitTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(e.title or "", 1, 0.82, 0)
    for _, l in ipairs(e.tips or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function KitButton(i)
    local b = kitButtons[i]
    if b then return b end
    b = Icon(kitBar, KIT_SIZE, true, "UglyUIKit" .. i)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnEnter", KitTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    kitButtons[i] = b
    return b
end

local function SetClick(b, left, right)
    for _, k in ipairs({ "type", "type1", "type2", "spell", "macrotext", "macrotext1", "macrotext2" }) do b:SetAttribute(k, nil) end
    if left then b:SetAttribute("type1", "macro") b:SetAttribute("macrotext1", left) end
    if right then b:SetAttribute("type2", "macro") b:SetAttribute("macrotext2", right) end
end

local function PetMacro(slot)
    local parts = {}
    if CLASS == "HUNTER" then
        if Knows("Revive Pet") then parts[#parts + 1] = "[@pet,dead] Revive Pet" end
        if Knows("Call Pet") then parts[#parts + 1] = "[nopet] Call Pet" end
        if Knows("Mend Pet") then parts[#parts + 1] = "Mend Pet" end
    else
        local s = KitSpell(slot)
        if s then parts[#parts + 1] = "[nopet] " .. s end
        if Knows("Health Funnel") then parts[#parts + 1] = "Health Funnel" end
    end
    if #parts == 0 then return end
    return "/cast " .. table.concat(parts, "; ")
end

local function BuildKit()
    if not HAS_KIT then return end
    if InCombatLockdown() then needKit = true return end
    needKit = false
    wipe(kitEntries)
    for _, slot in ipairs(MY_KIT) do
        if not slot.specs or slot.specs[active] then
            if slot.kind == "forms" then
                for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
                    local icon, name = FormInfo(i)
                    if name then
                        kitEntries[#kitEntries + 1] = { slot = slot, form = i, icon = icon, title = name,
                            left = "/cast " .. name, tips = { "Click to switch" } }
                    end
                end
            elseif slot.kind == "buff" then
                local spell = KitSpell(slot)
                if spell then
                    local _, icon = SpellInfo(spell)
                    kitEntries[#kitEntries + 1] = { slot = slot, spell = spell, icon = icon, title = slot.label .. ": " .. spell,
                        any = slot.any or slot.choices, left = "/cast [@player] " .. spell,
                        tips = { "Click to cast " .. spell, #(slot.choices or {}) > 1 and "Pick which one per spec in Settings > Helpers" or nil } }
                end
            elseif slot.kind == "pet" then
                local m = PetMacro(slot)
                local s = (CLASS == "HUNTER") and "Call Pet" or KitSpell(slot)
                if s and Knows(s) then
                    local _, icon = SpellInfo(s)
                    kitEntries[#kitEntries + 1] = { slot = slot, pet = true, icon = icon, spellIcon = icon, title = slot.label, left = m,
                        tips = CLASS == "HUNTER" and { "Click: call, revive or mend your pet" }
                            or { "Click: summon " .. (s:gsub("^Summon ", "")) .. " or heal your demon" } }
                end
            elseif slot.kind == "ammo" then
                if GetInventoryItemLink("player", 0) then
                    kitEntries[#kitEntries + 1] = { slot = slot, ammo = true, icon = GetInventoryItemTexture("player", 0),
                        title = "Ammo", tips = { "Warns when you have fewer than " .. slot.low } }
                end
            elseif slot.kind == "item" then
                local make = BestMake(slot)
                local id, name, icon, n = KitItem(slot)
                if id or make then
                    if not icon and make then icon = select(2, SpellInfo(make)) end
                    local use = id and ("/use item:" .. id) or nil
                    local mk = make and ("/cast " .. make) or nil
                    local tips = {}
                    if id then tips[#tips + 1] = "Left-click to use " .. name end
                    if make then tips[#tips + 1] = (id and "Right-click" or "Click") .. " to make more (" .. make .. ")" end
                    kitEntries[#kitEntries + 1] = { slot = slot, item = id, count = n, icon = icon, title = name or slot.label,
                        left = use or mk, right = mk, tips = tips }
                end
            end
        end
    end
    for i, e in ipairs(kitEntries) do
        local b = KitButton(i)
        StyleIcon(b, KIT_SIZE)
        b.entry = e
        b.icon:SetTexture(e.icon)
        SetClick(b, e.left, e.right)
        b:ClearAllPoints()
        b:SetPoint("CENTER", kitBar, "CENTER", (i - (#kitEntries + 1) / 2) * (KIT_SIZE + KIT_GAP), 4)
        b:Show()
    end
    for i = #kitEntries + 1, #kitButtons do kitButtons[i]:Hide() end
    kitBar:SetSize(math.max(1, #kitEntries) * (KIT_SIZE + KIT_GAP), 56)
end

local function PetHealth()
    local ok, pct = pcall(function()
        local cur, max = UnitHealth("pet"), UnitHealthMax("pet")
        if ns.IsSecret(cur) or ns.IsSecret(max) or not max or max <= 0 then return nil end
        return cur / max * 100
    end)
    return ok and pct or nil
end

local function UpdateKit(buffs)
    if needKit and not InCombatLockdown() then BuildKit() end
    local now = GetTime()
    local pulse = 0.25 + 0.25 * math.sin(now * 6)
    local fighting = UnitAffectingCombat("player")
    local idle = Busy()
    for i, e in ipairs(kitEntries) do
        local b = kitButtons[i]
        local glow, dim, text, count = false, false, "", ""
        if e.form then
            local icon, _, on = FormInfo(e.form)
            if icon then b.icon:SetTexture(icon) end
            dim = not on
            text = on and "|cff66ff66ON|r" or ""
        elseif e.spell then
            local found
            for _, a in ipairs(e.any) do
                if a:find("*", 1, true) then
                    for n, x in pairs(buffs) do if Matches(a, n) then found = x break end end
                elseif buffs[a] then found = buffs[a] end
                if found then break end
            end
            if found then
                b.icon:SetTexture(found.icon)
                local left = (found.dur and found.dur > 0 and found.exp) and math.max(0, found.exp - now) or nil
                text = left and Remaining(left) or "|cff66ff66ON|r"
                count = (found.count and found.count > 1) and found.count or ""
                glow = left and e.slot.warn > 0 and left < e.slot.warn and not idle
            else
                b.icon:SetTexture(e.icon)
                dim = true
                text = "|cffff5555NONE|r"
                glow = not idle and (not e.slot.combatOnly or fighting)
            end
        elseif e.pet then
            local exists = ns.Truthy(UnitExists("pet"))
            if exists and not UnitIsDead("pet") then
                SetPortraitTexture(b.icon, "pet")
                local hp = PetHealth()
                text = hp and ("%d%%"):format(hp) or ""
                glow = hp and hp < 35
                if CLASS == "HUNTER" and GetPetHappiness then
                    local h = GetPetHappiness()
                    local c = h and HAPPY_COLORS[h]
                    if c then b.ring:SetColorTexture(c[1], c[2], c[3], db.borderAlpha) end
                    if h == 1 then glow = true end
                end
            else
                b.icon:SetTexture(e.spellIcon)
                dim = true
                text = exists and "|cffff5555DEAD|r" or "|cffff5555NONE|r"
                glow = not idle
                local r, g, bl = ns.BorderRGB()
                b.ring:SetColorTexture(r, g, bl, db.borderAlpha)
            end
        elseif e.ammo then
            local n = GetInventoryItemCount("player", 0) or 0
            text = tostring(n)
            glow = n < e.slot.low
            dim = n == 0
        elseif e.slot.kind == "item" then
            local n = 0
            if e.item then
                local f = (C_Item and C_Item.GetItemCount) or GetItemCount
                local ok, c = pcall(f, e.item)
                n = ok and tonumber(c) or 0
            end
            text = tostring(n)
            dim = n == 0
            glow = n < (e.slot.low or 1) and not fighting and not idle
            if e.item and n > 0 and ItemCDKit then
                local s, d = ItemCDKit(e.item)
                if s and d and d > 1.6 and s > 0 and not ns.IsSecret(s) then
                    text = Remaining(s + d - now)
                    if b.cdStart ~= s then b.cd:SetCooldown(s, d) b.cdStart = s end
                end
            end
        end
        b.icon:SetDesaturated(dim)
        b:SetAlpha(dim and 0.6 or 1)
        b.text:SetText(text)
        b.count:SetText(count)
        b.glow:SetAlpha(glow and pulse or (e.form and not dim and 0.35 or 0))
    end
end

---------------------------------------------------------------------------
-- Buffs & procs
---------------------------------------------------------------------------
local procBar = Holder("UglyUIProcs", "Buffs & procs", "procs")
local procIcons = {}
local hadProc = {}
local function UpdateProcs(buffs)
    local entries = {}
    for _, name in ipairs(Split(Spec().auras)) do
        local a = buffs[name]
        if a then
            -- a short buff that just appeared is a proc: make a sound
            if not hadProc[name] and a.dur and a.dur > 0 and a.dur <= 30 and GetTime() - root.loadedAt > 5 and ns.Sfx then ns.Sfx("proc", "procs") end
            entries[#entries + 1] = { icon = a.icon, count = a.count, dur = a.dur, exp = a.exp }
        end
        hadProc[name] = a and true or nil
    end
    ShowIcons(procBar, procIcons, entries, 34)
end

---------------------------------------------------------------------------
-- Target debuffs: yours on your target, missing ones dimmed while you fight it
---------------------------------------------------------------------------
local debuffBar = Holder("UglyUITargetDebuffs", "Target debuffs", "debuffs")
local debuffIcons = {}

-- Debuffs on a mob can come back hidden ("secret") during combat, so the aura scan can miss them.
-- Backup: remember your own successful casts on this target and count them as up for their usual length.
local DOT_SECS = {
    ["Flame Shock"] = 12, ["Frost Shock"] = 8, ["Stormstrike"] = 12, ["Earth Shock"] = 2,
    ["Rupture"] = 16, ["Garrote"] = 18, ["Expose Armor"] = 30, ["Hemorrhage"] = 15,
    ["Rend"] = 21, ["Sunder Armor"] = 30, ["Demoralizing Shout"] = 30, ["Thunder Clap"] = 30, ["Hamstring"] = 15,
    ["Hunter's Mark"] = 120, ["Serpent Sting"] = 15, ["Scorpid Sting"] = 20, ["Viper Sting"] = 8, ["Concussive Shot"] = 4,
    ["Wing Clip"] = 10, ["Moonfire"] = 12, ["Insect Swarm"] = 12, ["Faerie Fire"] = 40, ["Faerie Fire (Feral)"] = 40,
    ["Rake"] = 9, ["Rip"] = 12, ["Demoralizing Roar"] = 30, ["Shadow Word: Pain"] = 18, ["Holy Fire"] = 10,
    ["Vampiric Touch"] = 15, ["Devouring Plague"] = 24, ["Corruption"] = 18, ["Curse of Agony"] = 24,
    ["Immolate"] = 15, ["Siphon Life"] = 30, ["Curse of the Elements"] = 300, ["Curse of Recklessness"] = 120,
}
local castOn = {}      -- [debuff name] = { t = cast time, dur = seconds }
local castTarget       -- the target those casts landed on (its GUID when readable)
local function TargetKey()
    local g = UnitGUID and UnitGUID("target")
    if g and not ns.IsSecret(g) then return g end
    return "target"
end
-- the target frame's debuff row uses this when the game hides the auras
function ns.HelperCastDebuffs() return castOn end
local castWatch = CreateFrame("Frame")
pcall(castWatch.RegisterUnitEvent, castWatch, "UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(castWatch.RegisterEvent, castWatch, "PLAYER_TARGET_CHANGED")
castWatch:SetScript("OnEvent", function(_, event, _, _, spellID)
    if not db then return end
    if event == "PLAYER_TARGET_CHANGED" then
        if TargetKey() ~= castTarget then wipe(castOn) castTarget = nil end
        return
    end
    if ns.IsSecret(spellID) or not spellID then return end
    -- in combat these can come back hidden (nil): only skip when the game clearly says no
    if ns.Truthy(UnitExists("target")) == false or ns.Truthy(UnitCanAttack("player", "target")) == false then return end
    local ok, name = pcall(SpellInfo, spellID)
    if not ok or not name or ns.IsSecret(name) then return end
    local S = Spec()
    for _, want in ipairs(Split(S.debuffList)) do
        if want == name then
            local key = TargetKey()
            if key ~= castTarget then wipe(castOn) castTarget = key end
            castOn[name] = { t = GetTime(), dur = DOT_SECS[name] or 12 }
            if ns.PlateDebuffCast then ns.PlateDebuffCast(name, DOT_SECS[name] or 12) end
            return
        end
    end
end)

local function UpdateDebuffs()
    local S = Spec()
    local entries = {}
    -- debuffs are shown on each mob's nameplate instead: keep the floating bar empty
    if ns.PlateDebuffsOn and ns.PlateDebuffsOn() then
        ShowIcons(debuffBar, debuffIcons, entries, 30, 5)
        return
    end
    if Attackable() then
        local mine = Scan("target", "HARMFUL|PLAYER")
        local fighting = UnitAffectingCombat("player")
        local now = GetTime()
        for _, name in ipairs(Split(S.debuffList)) do
            local a = mine[name]
            local c = castOn[name]
            if c and now - c.t > c.dur then castOn[name] = nil c = nil end
            if a then
                entries[#entries + 1] = { icon = a.icon, count = a.count, dur = a.dur, exp = a.exp }
            elseif c then
                local _, icon = SpellInfo(name)
                entries[#entries + 1] = { icon = icon, dur = c.dur, exp = c.t + c.dur }
            elseif S.debuffMissing and fighting and Knows(name) then
                local _, icon = SpellInfo(name)
                entries[#entries + 1] = { icon = icon, dim = true }
            end
        end
    else
        wipe(castOn) castTarget = nil
    end
    ShowIcons(debuffBar, debuffIcons, entries, 30, 5)
end

---------------------------------------------------------------------------
-- Ready alerts: abilities that only light up sometimes
---------------------------------------------------------------------------
local readyBar = Holder("UglyUIReady", "Ready alerts", "ready")
local readyIcons = {}
local wasReady = {}
local function UpdateReady()
    local S = Spec()
    local entries = {}
    local target = Attackable()
    for _, name in ipairs(Split(S.readyList)) do
        local on = target and Knows(name) and Usable(name) and Ready(name)
        if on then
            local _, icon = SpellInfo(name)
            entries[#entries + 1] = { icon = icon, glow = true, label = name:upper():sub(1, 12) }
            if not wasReady[name] and S.readySound and GetTime() - root.loadedAt > 5 and ns.Sfx then ns.Sfx("proc", "procs") end
        end
        wasReady[name] = on or nil
    end
    ShowIcons(readyBar, readyIcons, entries, 46, 10)
end

---------------------------------------------------------------------------
-- Next casts: works out your next 4 casts from what's on cooldown, what's ticking on the target, combo
-- points, health and how many are on you. It plays your priority list forward in time, so icon 2 is what
-- comes after icon 1. The game hides cooldowns and enemy debuffs from addons in fights, so your own casts
-- are remembered too; the game's answer is used whenever it can be read.
---------------------------------------------------------------------------
local Q = { cast = {}, len = {}, dotTill = {}, stack = {}, till = {}, cp = 0, sndTill = 0 }
do
    local SHOCK = { ["Earth Shock"] = true, ["Flame Shock"] = true, ["Frost Shock"] = true }
    local GUESS = { ["Earth Shock"] = 6, ["Flame Shock"] = 6, ["Frost Shock"] = 6, ["Stormstrike"] = 8, ["Chain Lightning"] = 6,
        ["Fire Nova Totem"] = 15, ["Fire Nova"] = 15, ["Elemental Mastery"] = 180, ["Lava Burst"] = 8, ["Kick"] = 10,
        ["Lightning Mastery"] = 180, ["Evasion"] = 300, ["Blade Flurry"] = 120, ["Riposte"] = 6, ["Cold Blood"] = 180,
        ["Shank"] = 10, ["Ghostly Strike"] = 20,
        ["Charge"] = 15, ["Overpower"] = 5, ["Mortal Strike"] = 6, ["Bloodthirst"] = 6, ["Whirlwind"] = 8, ["Slam"] = 15,
        ["Sweeping Strikes"] = 30, ["Shield Slam"] = 6, ["Revenge"] = 5, ["Thunder Clap"] = 6,
        ["Arcane Shot"] = 6, ["Summon Hawk"] = 6, ["Aimed Shot"] = 6, ["Multi-Shot"] = 10, ["Sniper Shot"] = 15, ["Bestial Wrath"] = 120,
        ["Rapid Fire"] = 300, ["Raptor Strike"] = 6, ["Mongoose Bite"] = 5, ["Strider Kick"] = 8,
        ["Fire Blast"] = 8, ["Ice Lance"] = 8, ["Arcane Wrath"] = 8, ["Frost Nova"] = 25, ["Cone of Cold"] = 10, ["Blast Wave"] = 45,
        ["Mind Blast"] = 8, ["Devouring Plague"] = 30, ["Shadow Word: Death"] = 12, ["Penance"] = 10, ["Holy Fire"] = 10,
        ["Conflagrate"] = 10, ["Shadowburn"] = 15, ["Chaos Bolt"] = 12,
        ["Judgement"] = 10, ["Holy Strike"] = 6, ["Crusader Strike"] = 6, ["Consecration"] = 8, ["Holy Shock"] = 15,
        ["Holy Shield"] = 10, ["Avenger's Shield"] = 30, ["Hammer of Wrath"] = 6, ["Exorcism"] = 15,
        ["Shifting Power"] = 10, ["Primal Bite"] = 6, ["Mangle (Bear)"] = 6 }
    -- spells that share a cooldown with another one
    local SHARE = { ["Arcane Shot"] = "Summon Hawk", ["Summon Hawk"] = "Arcane Shot", ["Fire Blast"] = "Ice Lance", ["Ice Lance"] = "Fire Blast" }
    -- how long your debuffs stay on a target (the game's own answer is used when it can be read)
    local DOTS = { ["Rend"] = 15, ["Serpent Sting"] = 15, ["Corruption"] = 18, ["Bane of Agony"] = 24, ["Curse of Agony"] = 24,
        ["Immolate"] = 15, ["Siphon Life"] = 30, ["Shadow Word: Pain"] = 18, ["Vampiric Touch"] = 15, ["Holy Fire"] = 10,
        ["Moonfire"] = 12, ["Insect Swarm"] = 12, ["Rake"] = 9, ["Rip"] = 12, ["Lacerate"] = 15, ["Scorch"] = 30,
        ["Faerie Fire"] = 40, ["Faerie Fire (Feral)"] = 40, ["Demoralizing Roar"] = 30 }
    -- spells that build up: name = { most stacks, seconds they last }
    local STACKS = { ["Arcane Blast"] = { 4, 18 }, ["Lacerate"] = { 5, 15 }, ["Scorch"] = { 5, 30 } }
    local SOON = 0.3
    local FS, MAGMA = 12, 20    -- how long Flame Shock and Magma Totem last

    local function Num(v) v = Known(v) return type(v) == "number" and v or nil end
    local function Pct(unit)
        local c, m = Num(UnitHealth(unit)), Num(UnitHealthMax(unit))
        return c and m and m > 0 and c / m or nil
    end
    -- seconds until a spell's own cooldown is over (0 = ready)
    local function CDLeft(name)
        local now = GetTime()
        local st, d = SpellCD(name)
        if not ns.IsSecret(st) and not ns.IsSecret(d) and type(st) == "number" and type(d) == "number" then
            if d <= 1.6 or st <= 0 then return 0 end
            Q.len[name] = d
            return math.max(0, st + d - now)
        end
        local len = Q.len[name] or GUESS[name]
        local last = Q.cast[name]
        local twin = SHARE[name] and Q.cast[SHARE[name]]
        if twin and (not last or twin > last) then last = twin end
        if SHOCK[name] then
            for sh in pairs(SHOCK) do if Q.cast[sh] and (not last or Q.cast[sh] > last) then last = Q.cast[sh] end end
        end
        return (last and len) and math.max(0, last + len - now) or 0
    end
    local function AuraLeft(unit, name, filter)
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return 0 end
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, filter)
        if not ok or ns.IsSecret(a) or type(a) ~= "table" then return 0 end
        local e = Num(a.expirationTime)
        return e and e > 0 and math.max(0, e - GetTime()) or 0
    end
    local function Casting()    -- the target is casting something you can interrupt
        if not Attackable() then return false end
        local ok, name, _, _, _, _, _, _, locked = pcall(UnitCastingInfo, "target")
        if not ok then return false end
        if not ns.IsSecret(name) and name == nil then
            ok, name, _, _, _, _, _, locked = pcall(UnitChannelInfo, "target")
            if not ok then return false end
        end
        if ns.IsSecret(name) or ns.IsSecret(locked) then return false end
        return name ~= nil and not locked
    end
    -- in reach of your melee attacks (false when the game won't say)
    function Q.Near()
        local v
        if C_Spell and C_Spell.IsSpellInRange then
            local ok, x = pcall(C_Spell.IsSpellInRange, "Raptor Strike", "target")
            v = ok and x
        elseif IsSpellInRange then v = IsSpellInRange("Raptor Strike", "target") end
        return not ns.IsSecret(v) and (v == true or v == 1)
    end
    local function Enemies()
        if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
        local n = 0
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if u and ns.Truthy(UnitCanAttack("player", u)) and not ns.Truthy(UnitIsDeadOrGhost(u)) and ns.Truthy(UnitAffectingCombat(u)) then
                local threat = UnitThreatSituation and UnitThreatSituation("player", u)
                if (not ns.IsSecret(threat) and threat ~= nil) or ns.Truthy(UnitIsUnit(u .. "target", "player")) then n = n + 1 end
            end
        end
        return n
    end
    local function MagmaLeft()
        local tracked = Q.cast["Magma Totem"] and math.max(0, Q.cast["Magma Totem"] + MAGMA - GetTime()) or 0
        if not GetTotemInfo then return tracked end
        local ok, have, name, st, d = pcall(GetTotemInfo, 1)
        if not ok or ns.IsSecret(have) or ns.IsSecret(name) or not Num(st) or not Num(d) then return tracked end
        if not have or type(name) ~= "string" or not name:find("Magma", 1, true) then return 0 end
        return math.max(0, st + d - GetTime())
    end
    local function FireLeft()       -- any other fire totem
        local tracked = Q.cast["Searing Totem"] and math.max(0, Q.cast["Searing Totem"] + 30 - GetTime()) or 0
        if not GetTotemInfo then return tracked end
        local ok, have, _, st, d = pcall(GetTotemInfo, 1)
        if not ok or ns.IsSecret(have) or not Num(st) or not Num(d) then return tracked end
        return have and math.max(0, st + d - GetTime()) or 0
    end
    local function First(...)
        for i = 1, select("#", ...) do local n = select(i, ...) if Knows(n) then return n end end
    end

    -- s = the fight as we imagine it at s.t seconds from now
    local function Rdy(s, name)
        if not name or not Knows(name) then return false end
        if not s.cd[name] then s.cd[name] = CDLeft(name) end
        return s.cd[name] <= s.t + SOON
    end
    local function Up(s, dot) return (s.dot[dot] or 0) > s.t + (dot == "fs" and 1 or SOON) end   -- (Flame Shock's last second is close enough)

    local function Shaman(s, i)
        local ele = active == "Elemental"
        if i == 1 and s.hp and s.hp < 0.35 then
            local heal = First("Lesser Healing Wave", "Healing Wave")
            if heal then return heal, "you're low - heal up" end
        end
        if i == 1 and s.casting and Rdy(s, "Earth Shock") then return "Earth Shock", "interrupt the cast" end
        if not s.combat and not s.pulled then
            if Knows("Lightning Bolt") then return "Lightning Bolt", "pull with it" end
        end
        if (s.maelstrom or 0) >= 5 and Knows("Lightning Bolt") then return "Lightning Bolt", "5 Maelstrom stacks - it's instant" end
        if s.n >= 3 then
            if Knows("Magma Totem") and not Up(s, "magma") then return "Magma Totem", s.n .. " enemies on you - drop it in the middle" end
            local nova = First("Fire Nova Totem", "Fire Nova")
            if Rdy(s, nova) and (nova == "Fire Nova Totem" or Up(s, "fire") or Up(s, "magma")) then return nova, s.n .. " enemies - burst them" end
            if Rdy(s, "Chain Lightning") then return "Chain Lightning", s.n .. " enemies" end
        end
        if not ele and Rdy(s, "Stormstrike") then return "Stormstrike", "off cooldown - your big hit" end
        if Knows("Flame Shock") and not Up(s, "fs") and (not s.thp or s.thp > 0.4) then
            if Rdy(s, "Flame Shock") then return "Flame Shock", "not on your target yet" end
        elseif not ele or (s.thp and s.thp < 0.25) then
            if Rdy(s, "Earth Shock") then
                return "Earth Shock", (s.thp and s.thp < 0.25) and "finish it off" or "shock on cooldown"
            end
        end
        if ele then
            if Up(s, "fs") and Rdy(s, "Lava Burst") then return "Lava Burst", "Flame Shock is ticking" end
            if (s.n >= 2 or s.group or s.em) and Rdy(s, "Chain Lightning") then
                local em = First("Lightning Mastery", "Elemental Mastery")
                if not s.em and s.group and Rdy(s, em) then return em, "start your burst" end
                return "Chain Lightning", s.n >= 2 and ("hits " .. s.n) or "off cooldown"
            end
            if Knows("Lightning Bolt") then return "Lightning Bolt", "filler" end
        elseif Knows("Searing Totem") and not Up(s, "fire") and not Up(s, "magma") and (not s.thp or s.thp > 0.5) then
            return "Searing Totem", "free damage while you swing"
        end
    end

    local function Rogue(s, i)
        if i == 1 and s.hp and s.hp < 0.35 and Rdy(s, "Evasion") then return "Evasion", "you're getting hit hard" end
        if i == 1 and s.casting and Rdy(s, "Kick") then return "Kick", "interrupt the cast" end
        if s.stealth then
            local open = (s.dagger and First("Ambush")) or First("Cheap Shot", "Garrote")
            if open then return open, "open from Stealth" end
        end
        if i == 1 and s.riposte and Rdy(s, "Riposte") then return "Riposte", "you parried - free hit" end
        if Rdy(s, "Shank") and s.cp < 5 then return "Shank", "gives energy back" end
        if s.n >= 2 and Rdy(s, "Blade Flurry") then return "Blade Flurry", s.n .. " enemies" end
        if s.cp >= 3 and s.thp and s.thp < 0.2 and Knows("Eviscerate") then return "Eviscerate", "finish it" end
        if s.cp >= 2 and Knows("Slice and Dice") and not Up(s, "snd") then return "Slice and Dice", "keep it up" end
        if s.cp >= 5 and Knows("Eviscerate") then
            if active == "Assassination" and not s.cb and Rdy(s, "Cold Blood") then return "Cold Blood", "makes the finisher crit" end
            return "Eviscerate", "5 combo points - spend them"
        end
        if active == "Subtlety" and Rdy(s, "Ghostly Strike") then return "Ghostly Strike", "off cooldown" end
        local build = First("Hemorrhage", "Mutilate") or (active == "Assassination" and s.dagger and First("Backstab"))
            or First("Sinister Strike", "Backstab")
        if build then return build, "build combo points" end
    end

    -- The other classes: priority lists, top line first. Fields:
    --   [1] spell, or a list (the first one you know)      why = the short reason Uggo gives
    --   pre = only before the fight       buff = keep it on you (true = its own name, or a list of buffs that count)
    --   dot = keep it on the target       react = only when it lights up     proc / procs = a buff (and stacks) it waits for
    --   lo / hi = target health below / above       n / one = at least n enemies / fewer than n
    --   cp = combo points at least        stacks = until it's stacked this high    after = only while this debuff ticks
    --   melee / far = in or out of melee range      power = your energy or rage below this      group = only in a group
    local FROSTARMOR = { "Ice Armor", "Frost Armor", "Mage Armor", "Molten Armor" }
    local SEALS = { "Seal of *" }
    local MAGE_PRE = {
        { { "Ice Armor", "Frost Armor" }, buff = FROSTARMOR, pre = true, why = "put your armor up" },
        { "Arcane Intellect", buff = { "Arcane Intellect", "Arcane Brilliance" }, pre = true, why = "buff up first" },
    }
    local LOCK_PRE = { { { "Fel Armor", "Demon Armor", "Demon Skin" }, buff = { "Fel Armor", "Demon Armor", "Demon Skin" }, pre = true, why = "put your armor up" } }
    local BALANCE = {
        { { "Moonkin Form" }, buff = true, pre = true, why = "shift before the pull" },
        { "Thorns", buff = true, pre = true, why = "keep it up" },
        { "Wrath", pre = true, why = "pull with it" },
        { "Hurricane", n = 4, why = "lots of enemies" },
        { "Insect Swarm", dot = true, hi = 0.3, why = "keep it ticking" },
        { "Moonfire", dot = true, hi = 0.2, why = "keep it ticking" },
        { "Starfire", proc = { "Eclipse", "Eclipse (Lunar)" }, why = "Eclipse is up" },
        { { "Wrath", "Starfire" }, why = "filler" },
    }
    local HOLYPRIEST = {
        { "Inner Fire", buff = true, pre = true, why = "keep it up" },
        { "Smite", pre = true, why = "pull with it" },
        { "Shadow Word: Pain", dot = true, hi = 0.4, why = "keep it ticking" },
        { "Penance", why = "off cooldown" },
        { "Holy Fire", why = "off cooldown" },
        { "Mind Blast", why = "off cooldown" },
        { "Smite", why = "filler" },
    }
    local LISTS = {
        WARRIOR = {
            Arms = {
                { "Battle Shout", buff = { "Battle Shout", "Commanding Shout" }, why = "keep it up" },
                { "Charge", pre = true, why = "charge in" },
                { "Victory Rush", react = true, why = "free hit after a kill" },
                { "Execute", lo = 0.2, react = true, why = "finish it off" },
                { "Overpower", react = true, why = "it dodged - free hit" },
                { "Sweeping Strikes", n = 2, why = "hits a second enemy" },
                { "Mortal Strike", why = "off cooldown - your big hit" },
                { "Thunder Clap", n = 3, why = "several enemies" },
                { "Rend", dot = true, hi = 0.4, why = "let it bleed" },
                { "Slam", why = "off cooldown" },
                { "Cleave", n = 2, spare = true, why = "spare rage" },
                { "Heroic Strike", spare = true, why = "spare rage" },
            },
            Fury = {
                { "Battle Shout", buff = { "Battle Shout", "Commanding Shout" }, why = "keep it up" },
                { "Charge", pre = true, why = "charge in" },
                { "Victory Rush", react = true, why = "free hit after a kill" },
                { "Execute", lo = 0.2, react = true, why = "finish it off" },
                { "Whirlwind", n = 2, why = "hits them all" },
                { "Bloodthirst", why = "off cooldown - your big hit" },
                { "Whirlwind", why = "off cooldown" },
                { "Overpower", react = true, why = "it dodged - free hit" },
                { "Rend", dot = true, hi = 0.5, unless = "Bloodthirst", why = "let it bleed" },
                { "Cleave", n = 2, spare = true, why = "spare rage" },
                { "Heroic Strike", spare = true, why = "spare rage" },
            },
            Protection = {
                { "Battle Shout", buff = { "Battle Shout", "Commanding Shout" }, why = "keep it up" },
                { "Charge", pre = true, why = "charge in" },
                { "Victory Rush", react = true, why = "free hit after a kill" },
                { "Thunder Clap", n = 2, why = "grabs them all" },
                { "Shield Slam", why = "off cooldown" },
                { "Revenge", react = true, why = "you blocked - free hit" },
                { "Rend", dot = true, hi = 0.4, why = "let it bleed" },
                { "Thunder Clap", why = "off cooldown" },
                { "Cleave", n = 2, spare = true, why = "spare rage" },
                { "Heroic Strike", spare = true, why = "spare rage" },
            },
        },
        HUNTER = {
            ["Beast Mastery"] = {
                { "Aspect of the Hawk", buff = { "Aspect of *" }, pre = true, why = "put an aspect up" },
                { "Serpent Sting", dot = true, hi = 0.3, why = "keep it ticking" },
                { "Bestial Wrath", hi = 0.4, why = "let the pet loose" },
                { "Rapid Fire", hi = 0.6, group = true, why = "faster shots" },
                { "Mongoose Bite", react = true, melee = true, why = "you dodged - free hit" },
                { "Raptor Strike", melee = true, why = "it's on top of you" },
                { "Multi-Shot", n = 2, why = "hits several" },
                { { "Summon Hawk", "Arcane Shot" }, why = "off cooldown" },
                { "Aimed Shot", why = "off cooldown" },
                { "Multi-Shot", why = "off cooldown" },
                { "Steady Shot", why = "filler" },
            },
            Marksmanship = {
                { "Aspect of the Hawk", buff = { "Aspect of *" }, pre = true, why = "put an aspect up" },
                { "Trueshot Aura", buff = true, pre = true, why = "put it up" },
                { "Serpent Sting", dot = true, hi = 0.3, why = "keep it ticking" },
                { "Rapid Fire", hi = 0.6, group = true, why = "faster shots" },
                { "Mongoose Bite", react = true, melee = true, why = "you dodged - free hit" },
                { "Raptor Strike", melee = true, why = "it's on top of you" },
                { "Multi-Shot", n = 2, why = "hits several" },
                { "Sniper Shot", why = "off cooldown - your big hit" },
                { "Arcane Shot", why = "off cooldown" },
                { "Aimed Shot", why = "off cooldown" },
                { "Multi-Shot", why = "off cooldown" },
                { "Steady Shot", why = "filler" },
            },
            Survival = {
                { { "Aspect of the Beast", "Aspect of the Hawk" }, buff = { "Aspect of *" }, pre = true, why = "put an aspect up" },
                { "Serpent Sting", dot = true, hi = 0.3, why = "keep it ticking" },
                { "Mongoose Bite", react = true, melee = true, why = "you dodged - free hit" },
                { "Raptor Strike", melee = true, why = "off cooldown" },
                { "Strider Kick", melee = true, why = "off cooldown" },
                { "Multi-Shot", n = 2, far = true, why = "hits several" },
                { "Arcane Shot", far = true, why = "off cooldown" },
                { "Aimed Shot", far = true, why = "off cooldown" },
            },
        },
        MAGE = {
            Arcane = {
                MAGE_PRE[1], MAGE_PRE[2],
                { "Arcane Explosion", n = 4, why = "lots of enemies" },
                { "Arcane Missiles", proc = { "Missile Barrage" }, why = "Missile Barrage - it's free" },
                { "Arcane Wrath", full = "Arcane Blast", why = "you're at full stacks" },
                { "Fire Blast", full = "Arcane Blast", why = "while the stacks run out" },
                { "Frostbolt", full = "Arcane Blast", why = "while the stacks run out" },
                { "Arcane Blast", stacks = 4, why = "build it up" },
                { { "Frostbolt", "Fireball" }, why = "filler" },
            },
            Fire = {
                MAGE_PRE[1], MAGE_PRE[2],
                { "Pyroblast", pre = true, why = "open with it" },
                { "Pyroblast", proc = { "Heating Up", "Hot Streak" }, procs = 3, why = "Heating Up is stacked" },
                { "Arcane Missiles", proc = { "Missile Barrage" }, why = "Missile Barrage - it's free" },
                { "Blast Wave", n = 3, why = "several enemies" },
                { "Flamestrike", n = 4, why = "lots of enemies" },
                { "Scorch", stacks = 5, talent = "Improved Scorch", group = true, why = "stack the fire debuff" },
                { "Fire Blast", why = "off cooldown" },
                { "Fireball", why = "filler" },
            },
            Frost = {
                MAGE_PRE[1], MAGE_PRE[2],
                { "Ice Lance", proc = { "Fingers of Frost" }, why = "it counts as frozen" },
                { "Arcane Missiles", proc = { "Missile Barrage" }, why = "Missile Barrage - it's free" },
                { "Frost Nova", n = 3, why = "freeze them" },
                { "Cone of Cold", n = 3, why = "several enemies" },
                { "Arcane Explosion", n = 4, why = "lots of enemies" },
                { "Fire Blast", lo = 0.2, why = "finish it off" },
                { { "Frostbolt", "Fireball" }, why = "filler" },
            },
        },
        DRUID = {
            cat = {
                { "Faerie Fire (Feral)", dot = true, hi = 0.5, why = "less armor on them" },
                { "Rip", dot = true, cp = 4, hi = 0.4, why = "let it bleed" },
                { "Ferocious Bite", cp = 4, why = "spend your combo points" },
                { "Shifting Power", power = 50, why = "you're low on energy" },
                { "Rake", dot = true, hi = 0.3, why = "let it bleed" },
                { { "Mangle (Cat)", "Claw" }, why = "build combo points" },
            },
            bear = {
                { "Faerie Fire (Feral)", dot = true, hi = 0.5, why = "less armor on them" },
                { "Demoralizing Roar", dot = true, n = 2, why = "they hit softer" },
                { "Swipe", n = 3, why = "hits them all" },
                { { "Primal Bite", "Mangle (Bear)" }, why = "off cooldown" },
                { "Lacerate", stacks = 5, hi = 0.3, why = "stack the bleed" },
                { "Swipe", n = 2, why = "hits them all" },
                { "Maul", spare = true, why = "spare rage" },
            },
            Balance = BALANCE, Restoration = BALANCE,
            Feral = { { "Thorns", buff = true, pre = true, why = "keep it up" }, { { "Cat Form", "Bear Form", "Dire Bear Form" }, why = "shift to fight" }, unpack(BALANCE, 3) },
        },
        PRIEST = {
            Shadow = {
                { "Inner Fire", buff = true, pre = true, why = "keep it up" },
                { "Shadowform", buff = true, pre = true, why = "shift before the pull" },
                { "Shadow Word: Death", lo = 0.1, why = "finish it off" },
                { "Vampiric Touch", dot = true, hi = 0.4, why = "keep it ticking" },
                { "Shadow Word: Pain", dot = true, hi = 0.3, why = "keep it ticking" },
                { "Mind Blast", why = "off cooldown" },
                { "Devouring Plague", hi = 0.4, why = "off cooldown" },
                { { "Mind Flay", "Smite" }, why = "filler" },
            },
            Discipline = HOLYPRIEST, Holy = HOLYPRIEST,
        },
        WARLOCK = {
            Affliction = {
                LOCK_PRE[1],
                { "Rain of Fire", n = 4, why = "lots of enemies" },
                { { "Bane of Agony", "Curse of Agony" }, dot = true, hi = 0.4, why = "keep it ticking" },
                { "Corruption", dot = true, hi = 0.3, why = "keep it ticking" },
                { "Siphon Life", dot = true, hi = 0.6, why = "keep it ticking" },
                { "Immolate", dot = true, hi = 0.6, why = "keep it burning" },
                { "Drain Life", hurt = 0.6, why = "heals you too" },
                { { "Wrack", "Drain Life", "Shadow Bolt" }, why = "filler" },
            },
            Demonology = {
                LOCK_PRE[1],
                { "Rain of Fire", n = 4, why = "lots of enemies" },
                { "Corruption", dot = true, hi = 0.4, why = "keep it ticking" },
                { { "Bane of Agony", "Curse of Agony" }, dot = true, hi = 0.5, why = "keep it ticking" },
                { "Immolate", dot = true, hi = 0.5, why = "keep it burning" },
                { "Drain Life", hurt = 0.7, why = "heals you too" },
                { { "Shadow Bolt", "Drain Life" }, why = "filler" },
            },
            Destruction = {
                LOCK_PRE[1],
                { "Rain of Fire", n = 4, why = "lots of enemies" },
                { "Shadowburn", lo = 0.15, why = "finish it off" },
                { "Conflagrate", after = "Immolate", eats = true, why = "Immolate is on - set it off" },
                { "Immolate", dot = true, hi = 0.2, why = "keep it burning" },
                { "Chaos Bolt", why = "off cooldown" },
                { { "Bane of Agony", "Curse of Agony" }, dot = true, hi = 0.7, why = "keep it ticking" },
                { { "Incinerate", "Shadow Bolt" }, why = "filler" },
            },
        },
        PALADIN = {
            Retribution = {
                { { "Seal of Command", "Seal of Righteousness" }, buff = SEALS, why = "you need a seal" },
                { "Hammer of Wrath", lo = 0.2, react = true, why = "finish it off" },
                { "Judgement", why = "off cooldown" },
                { "Crusader Strike", why = "off cooldown" },
                { "Holy Strike", why = "off cooldown" },
                { "Divine Storm", why = "off cooldown" },
                { "Consecration", n = 2, why = "several enemies" },
                { "Exorcism", react = true, why = "works on this one" },
            },
            Protection = {
                { { "Seal of Fury", "Seal of Righteousness" }, buff = SEALS, why = "you need a seal" },
                { "Avenger's Shield", pre = true, why = "pull with it" },
                { "Judgement", why = "off cooldown" },
                { "Consecration", why = "holds them on you" },
                { "Holy Shield", why = "off cooldown" },
                { "Holy Strike", why = "off cooldown" },
                { "Hammer of Wrath", lo = 0.2, react = true, why = "finish it off" },
            },
            Holy = {
                { "Seal of Righteousness", buff = SEALS, why = "you need a seal" },
                { "Holy Shock", why = "off cooldown" },
                { "Judgement", why = "off cooldown" },
                { "Holy Strike", why = "off cooldown" },
                { "Consecration", n = 2, why = "several enemies" },
                { "Exorcism", react = true, why = "works on this one" },
            },
        },
    }

    -- is one of these buffs on you? In a fight the game may hide them: then what was seen or cast before counts,
    -- and when there's nothing to go on it says yes, so it never nags about a buff you do have.
    local BUFFSECS = { ["Battle Shout"] = 120, ["Commanding Shout"] = 120 }
    local function Has(s, names)
        if s.got[names[1]] then return true end
        if HasAny(Q.buffs or {}, names) then
            for _, n in ipairs(names) do
                local b = Q.buffs[n]
                if b then Q.till[names[1]] = (Num(b.exp) or 0) > 0 and b.exp or GetTime() + 1800 end
            end
            return true
        end
        if not InCombatLockdown() then Q.till[names[1]] = nil return false end
        if names == SEALS and Knows("Judgement") and C_Spell and C_Spell.IsSpellUsable then
            local ok, can, poor = pcall(C_Spell.IsSpellUsable, "Judgement")     -- (it needs a seal)
            if ok and not ns.IsSecret(can) and not ns.IsSecret(poor) then return (can or poor) and true or false end
        end
        for _, n in ipairs(names) do
            local at = Q.cast[n]
            if at and at + (BUFFSECS[n] or 1800) > GetTime() then return true end
        end
        local till = Q.till[names[1]]
        return not till or till > GetTime()
    end
    local function Proc(names, need)
        for _, n in ipairs(names) do
            local b = Q.buffs and Q.buffs[n]
            if b and (Num(b.count) or 1) >= (need or 1) then return n end
        end
    end
    local function Stacked(s, name)
        local st = s.stack[name]
        if not st then
            local t = Q.stack[name]
            st = { n = t and t.till > GetTime() and t.n or 0, till = t and t.till - GetTime() or 0 }
            s.stack[name] = st
        end
        return st.till > s.t and st.n or 0
    end
    local function DotLeft(s, name)
        if not s.dot[name] then
            local t = Q.dotTill[name]
            s.dot[name] = math.max(t and t - GetTime() or 0, AuraLeft("target", name, "HARMFUL|PLAYER"))
        end
        return s.dot[name] - s.t
    end
    local OWNBUFF = {}
    local function ByList(s, i)
        local lists = LISTS[CLASS]
        local list = lists[active]
        if CLASS == "DRUID" and s.power == 3 then list = lists.cat elseif CLASS == "DRUID" and s.power == 1 then list = lists.bear end
        for _, e in ipairs(list or {}) do
            local spell = e[1]
            if type(spell) == "table" then spell = First(unpack(spell)) end
            local ok = spell and Knows(spell)
                and not (e.pre and (s.combat or s.pulled))
                and not (e.n and s.n < e.n)
                and not (e.lo and (s.thp or 1) > e.lo and not (e.react and not s.thp))   -- (health hidden: "castable" tells)
                and not (e.hi and s.thp and s.thp < e.hi)
                and not (e.cp and s.cp < e.cp)
                and not (e.group and not s.group)
                and not (e.melee and not s.melee) and not (e.far and s.melee)
                and not (e.hurt and (not s.hp or s.hp > e.hurt))
                and not (e.power and (i > 1 or not s.energy or s.energy >= e.power))
                and not (e.unless and Knows(e.unless))
                and not (e.talent and not (ns.TalentRank and (ns.TalentRank(e.talent) or 0) > 0))
                and not (e.react and (i > 1 or s.reacted or not Usable(spell)))
                and not (e.spare and (s.spared or (i == 1 and not Usable(spell))))
                and not (e.full and Stacked(s, e.full) < STACKS[e.full][1])
                and not (e.stacks and Stacked(s, spell) >= e.stacks and (not DOTS[spell] or DotLeft(s, spell) > 3))
                and not (e.after and DotLeft(s, e.after) <= SOON)
            if ok and e.eats and not (ns.TalentRank and (ns.TalentRank("Shadow and Flame") or 0) >= 5) then ok = DotLeft(s, e.after) < 4 end
            if ok and e.proc then ok = not s.procUsed and Proc(e.proc, e.procs) ~= nil end
            -- buffs you just keep on aren't part of the queue (see Q.Missing) - except seals, your Judgement needs one
            if e.buff and e.buff ~= SEALS then ok = false end
            if ok and e.buff then
                local names = e.buff
                if names == true then OWNBUFF[spell] = OWNBUFF[spell] or { spell } names = OWNBUFF[spell] end
                ok = not Has(s, names)
                if ok and Rdy(s, spell) then s.pick = names return spell, e.why end
            elseif ok and not (e.dot and DotLeft(s, spell) > 1) and Rdy(s, spell) then
                s.pick = e
                return spell, e.why
            end
        end
    end
    local function ApplyList(s, name, start)
        local e = s.pick
        s.pick = nil
        if type(e) == "table" and type(e[1]) == "string" and e.why == nil then s.got[e[1]] = true return end   -- a buff
        if SHARE[name] then s.cd[SHARE[name]] = s.cd[name] end
        if DOTS[name] then s.dot[name] = start + DOTS[name] end
        if STACKS[name] then
            local have = Stacked(s, name)
            s.stack[name] = { n = math.min(STACKS[name][1], have + 1), till = start + STACKS[name][2] }
        end
        if e and e.proc then s.procUsed = true end
        if e and e.eats then s.dot[e.after] = 0 end
        if e and e.react then s.reacted = true end
        if e and e.spare then s.spared = true end
        if name == "Cat Form" then s.power = 3 elseif name:find("Bear Form") then s.power = 1 end
        if name == "Rip" or name == "Ferocious Bite" then s.cp = 0
        elseif name == "Claw" or name == "Shred" or name == "Rake" or name == "Mangle (Cat)" then s.cp = math.min(5, s.cp + 1) end
    end

    local RULES = { SHAMAN = Shaman, ROGUE = Rogue }
    for class in pairs(LISTS) do RULES[class] = ByList end
    -- healers pick their own heals: they get the queue while they're on their own, the cooldowns in a group
    local HEALS = { Restoration = true, Holy = true, Discipline = true }
    function Q.Has() return RULES[CLASS] ~= nil end
    -- nothing on the list fits (low level, or all of it is far off): the plain attack at the bottom of the list
    function Q.Filler()
        if IS_SHAMAN then return First("Lightning Bolt") end
        local list = LISTS[CLASS] and LISTS[CLASS][active]
        for k = #(list or {}), 1, -1 do
            local e = list[k]
            if not (e.pre or e.buff or e.dot or e.react or e.proc or e.lo or e.n or e.full or e.after) then
                local n = type(e[1]) == "table" and First(unpack(e[1])) or First(e[1])
                if n and not GUESS[n] then return n end
            end
        end
    end
    function Q.On()
        return db.helpers.hud.icons ~= "Cooldowns" and Q.Has() and not (HEALS[active] and IsInGroup and IsInGroup()) or false
    end

    local OFFGCD = { ["Judgement"] = true, ["Bestial Wrath"] = true, ["Rapid Fire"] = true, ["Sweeping Strikes"] = true }
    local function CastSecs(name)
        local gcd = IS_ROGUE and 1 or 1.5
        if C_Spell and C_Spell.GetSpellInfo then
            local ok, i = pcall(C_Spell.GetSpellInfo, name)
            local ms = ok and type(i) == "table" and Num(i.castTime)
            if ms then return math.max(gcd, ms / 1000) end
        end
        return gcd
    end
    -- play a cast forward
    local function Apply(s, name)
        local start = s.t
        s.t = s.t + ((name == "Elemental Mastery" or name == "Lightning Mastery" or name == "Cold Blood" or OFFGCD[name]) and 0.1 or CastSecs(name))
        s.pulled = s.pulled or name ~= "Lightning Shield"
        if name == "Lightning Shield" then s.shield = true end
        local len = Q.len[name] or GUESS[name]
        if SHOCK[name] then
            for sh in pairs(SHOCK) do s.cd[sh] = start + (len or 6) end
        elseif len then s.cd[name] = start + len end
        if name == "Flame Shock" then s.dot.fs = start + FS end
        if name == "Magma Totem" then s.dot.magma = start + MAGMA s.dot.fire = nil end
        if name == "Searing Totem" then s.dot.fire = start + 30 end
        if name == "Lightning Bolt" then s.maelstrom = 0 end
        if name == "Elemental Mastery" or name == "Lightning Mastery" then s.em = true elseif name == "Chain Lightning" then s.em = nil end
        if LISTS[CLASS] then
            ApplyList(s, name, start)
        elseif IS_ROGUE then
            if name == "Slice and Dice" then s.dot.snd = start + 6 + 3 * s.cp s.cp = 0
            elseif name == "Eviscerate" then s.cp, s.cb = 0, nil
            elseif name == "Cold Blood" then s.cb = true
            elseif name == "Cheap Shot" then s.cp, s.stealth = math.min(5, s.cp + 2), nil
            elseif name == "Mutilate" then s.cp = math.min(5, s.cp + 2)
            elseif name == "Sinister Strike" or name == "Hemorrhage" or name == "Backstab" or name == "Riposte"
                or name == "Ambush" or name == "Garrote" or name == "Ghostly Strike" then
                if name ~= "Riposte" then s.cp = math.min(5, s.cp + 1) end
                s.stealth = nil
            end
        end
    end

    -- { { spell, why, at = seconds from now, held = true when you have to wait for it } ... }
    function Q.Next(count)
        local rule = RULES[CLASS]
        local now = GetTime()
        local s = { t = 0, cd = {}, dot = {}, n = Enemies(), hp = Pct("player"), casting = Casting(),
                    combat = ns.Truthy(UnitAffectingCombat("player")), group = IsInGroup and IsInGroup() }
        if Attackable() then s.thp = Pct("target") end
        if IS_SHAMAN then
            s.dot.fs = math.max(Q.fsAt and Q.fsAt + FS - now or 0, AuraLeft("target", "Flame Shock", "HARMFUL|PLAYER"))
            s.dot.magma = MagmaLeft()
            s.dot.fire = FireLeft()
            local mw = Q.buffs and Q.buffs["Maelstrom Weapon"]
            s.maelstrom = mw and Num(mw.count) or 0
            s.shield = HasAny(Q.buffs or {}, { "Lightning Shield", "Water Shield", "Earth Shield" })
                or (Q.cast["Lightning Shield"] and now - Q.cast["Lightning Shield"] < 5) or false
        else
            s.got, s.stack = {}, {}
            s.power = Num(UnitPowerType("player")) or 0
            s.energy = Num(UnitPower("player", s.power))
            s.melee = CLASS == "HUNTER" and Attackable() and Knows("Raptor Strike") and Q.Near()
            local cp = Num(UnitPower("player", (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4)) or Num(GetComboPoints and GetComboPoints("player", "target"))
            if cp then Q.cp = cp if cp > 0 then Q.lastCP = cp end end
            s.cp = Q.cp
            s.dot.snd = math.max(Q.sndTill - now, AuraLeft("player", "Slice and Dice", "HELPFUL"))
            s.stealth = IsStealthed and ns.Truthy(IsStealthed())
            s.riposte = Knows("Riposte") and Usable("Riposte")
            s.dagger = Q.dagger
        end
        local out = {}
        for i = 1, count do
            local spell, why, held
            for _ = 1, 12 do
                spell, why = rule(s, i)
                if spell then break end
                -- nothing to press yet: jump to the next thing that comes off cooldown or runs out
                local at
                for _, list in ipairs({ s.cd, s.dot }) do
                    for k, v in pairs(list) do
                        if k == "fs" then v = v - 0.7 end
                        if v > s.t + SOON and (not at or v < at) then at = v end
                    end
                end
                if not at or at - s.t > 30 then break end
                s.t, held = at, true
            end
            if not spell then
                spell, why, held = Q.Filler(), "filler", nil
                if not spell then break end
            end
            out[i] = { spell = spell, why = why, at = s.t, held = held }
            Apply(s, spell)
        end
        return out
    end
    -- buffs you keep on that aren't on you right now (out of combat; Uggo reminds you): list of spell names
    local IMBUES = { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }
    function Q.Missing()
        local out = {}
        if InCombatLockdown() or not db then return out end
        local on = Scan("player", "HELPFUL")
        if IS_SHAMAN then
            if Knows("Lightning Shield") and not HasAny(on, { "Lightning Shield", "Water Shield", "Earth Shield" }) then out[1] = "Lightning Shield" end
            if GetWeaponEnchantInfo and GetInventoryItemLink("player", 16) then
                local mh = GetWeaponEnchantInfo()
                local mine = Spec().imbueMH
                local imbue = (mine and mine ~= "" and Knows(mine) and mine) or First(unpack(IMBUES))
                if imbue and not ns.IsSecret(mh) and not mh then out[#out + 1] = imbue end
            end
            return out
        end
        for _, e in ipairs(LISTS[CLASS] and LISTS[CLASS][active] or {}) do
            -- (Battle Shout only lasts two minutes and costs rage: not worth a reminder between fights)
            if e.buff and e.buff ~= SEALS and e.pre then
                local spell = type(e[1]) == "table" and First(unpack(e[1])) or First(e[1])
                if spell and not HasAny(on, e.buff == true and { spell } or e.buff) then out[#out + 1] = spell end
            end
        end
        return out
    end
    function ns.HelperMissingBuffs()
        local ok, list = pcall(Q.Missing)
        return ok and list or {}
    end

    -- Uggo's combat calls use the same answer, so the two never disagree
    function ns.HelperQueue() return db and Q.On() and Spec().hud and true or false end
    function ns.HelperNext()
        if not (db and Q.On() and Spec().hud and Attackable()) then return end
        local ok, list = pcall(Q.Next, 1)
        return ok and list[1] or nil
    end

    local function NameOf(id)
        id = Num(id)
        if not id then return end
        local ok, n
        if C_Spell and C_Spell.GetSpellName then ok, n = pcall(C_Spell.GetSpellName, id)
        elseif GetSpellInfo then ok, n = pcall(GetSpellInfo, id) end
        if ok and not ns.IsSecret(n) and type(n) == "string" then return n end
    end
    local ear = CreateFrame("Frame")
    if RULES[CLASS] then
        pcall(ear.RegisterUnitEvent, ear, "UNIT_SPELLCAST_SENT", "player")
        pcall(ear.RegisterUnitEvent, ear, "UNIT_SPELLCAST_SUCCEEDED", "player")
        pcall(ear.RegisterEvent, ear, "PLAYER_TARGET_CHANGED")
        pcall(ear.RegisterEvent, ear, "PLAYER_REGEN_ENABLED")
    end
    ear:SetScript("OnEvent", function(_, e, unit, a, b, c)
        if e == "PLAYER_TARGET_CHANGED" then
            Q.fsAt, Q.cp = nil, 0
            wipe(Q.dotTill)
            Q.stack["Lacerate"], Q.stack["Scorch"] = nil, nil
            Q.dirty = true
            return
        end
        if e == "PLAYER_REGEN_ENABLED" then Q.dirty = true return end
        if unit ~= "player" then return end
        if e == "UNIT_SPELLCAST_SENT" then      -- unit, target, castGUID, spellID
            Q.sent, Q.sentAt = NameOf(c), GetTime()
            return
        end
        local now = GetTime()                   -- unit, castGUID, spellID
        local name = NameOf(b) or (Q.sent and now - (Q.sentAt or 0) < 5 and Q.sent)
        if not name then return end
        Q.cast[name] = now
        if DOTS[name] then Q.dotTill[name] = now + DOTS[name] end
        if name == "Conflagrate" and not (ns.TalentRank and (ns.TalentRank("Shadow and Flame") or 0) >= 5) then Q.dotTill["Immolate"] = nil end
        if STACKS[name] then
            local t = Q.stack[name]
            Q.stack[name] = { n = math.min(STACKS[name][1], (t and t.till > now and t.n or 0) + 1), till = now + STACKS[name][2] }
        end
        if name == "Flame Shock" then Q.fsAt = now
        elseif name == "Slice and Dice" then Q.sndTill = now + 6 + 3 * math.max(1, Q.lastCP or 1) Q.cp = 0
        elseif name == "Eviscerate" then Q.cp = 0
        elseif name == "Cheap Shot" then Q.cp = math.min(5, Q.cp + 2)
        elseif name == "Mutilate" then Q.cp = math.min(5, Q.cp + 2)
        elseif name == "Ferocious Bite" or name == "Rip" then Q.cp = 0
        elseif name == "Sinister Strike" or name == "Hemorrhage" or name == "Backstab" or name == "Ambush" or name == "Garrote"
            or name == "Ghostly Strike" or name == "Claw" or name == "Shred" or name == "Rake" or name == "Mangle (Cat)" then
            Q.cp = math.min(5, Q.cp + 1)
        end
        if Q.cp > 0 then Q.lastCP = Q.cp end
        Q.dirty = true
    end)
end

---------------------------------------------------------------------------
-- Combat HUD: mana / rage / energy + combo points + key cooldowns
---------------------------------------------------------------------------
local hud = Holder("UglyUIHUD", "Combat HUD", "hud")
hud.mana = CreateFrame("StatusBar", nil, hud)
hud.mana:SetStatusBarTexture(ns.MEDIA .. "EnergyFill.tga")
hud.mana.bg = hud.mana:CreateTexture(nil, "BACKGROUND")
hud.mana.bg:SetAllPoints()
hud.mana.edge = hud.mana:CreateTexture(nil, "BACKGROUND", nil, -1)
hud.mana.text = hud.mana:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hud.mana.text:SetPoint("CENTER")
local hudIcons = {}
hud.combo = CreateFrame("Frame", nil, hud)
hud.combo:SetHeight(6)
hud.combo.pips = {}
for i = 1, 7 do
    local pip = CreateFrame("StatusBar", nil, hud.combo)
    pip:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    pip:SetStatusBarColor(1, 0.82, 0.15)
    pip.bg = pip:CreateTexture(nil, "BACKGROUND")
    pip.bg:SetAllPoints()
    pip.bg:SetColorTexture(0.16, 0.16, 0.18, 0.95)
    pip:SetHeight(6)
    hud.combo.pips[i] = pip
end
local COMBO = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local HAS_COMBO = IS_ROGUE or CLASS == "DRUID"
local POWER_COLORS = { [0] = { 0.3, 0.6, 1 }, [1] = { 1, 0.3, 0.25 }, [2] = { 1, 0.6, 0.2 }, [3] = { 1, 0.9, 0.3 } }

local hudList = {}
local function LayoutHud()
    local H = db.helpers.hud
    hudList = {}
    for _, n in ipairs(Split(Spec().hudSpells)) do
        local name, icon, id = SpellInfo(n)
        if id and Knows(n) then hudList[#hudList + 1] = { name, icon, id } end
    end
    local size = 32
    local queue = Q.On()
    Q.laidOut = queue
    if queue then
        local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local id = GetInventoryItemID and GetInventoryItemID("player", 16)
        local ok, _, _, _, _, _, class, sub = pcall(inst or error, id)
        Q.dagger = id and ok and class == 2 and sub == 15 or false
        hudList = {}
        for i = 1, 4 do hudList[i] = { false } end
    end
    local w = math.max(H.width, #hudList * (size + 6))
    local comboOn = HAS_COMBO and H.showCombo
    local iconTop = comboOn and -26 or -16
    hud:SetSize(w, comboOn and 70 or 60)
    hud.mana:ClearAllPoints()
    hud.mana:SetPoint("TOP", hud, "TOP", 0, 0)
    hud.mana:SetSize(w, 10)
    hud.mana:SetShown(H.showMana)
    hud.combo:SetShown(comboOn and true or false)
    hud.combo:ClearAllPoints()
    hud.combo:SetPoint("TOP", hud, "TOP", 0, -13)
    hud.combo:SetSize(w, 6)
    local maxCP = Known(UnitPowerMax("player", COMBO))
    maxCP = (type(maxCP) == "number" and maxCP >= 5 and maxCP <= 7) and maxCP or 5
    local pw = (w - (maxCP - 1) * 3) / maxCP
    for i, pip in ipairs(hud.combo.pips) do
        pip:SetShown(i <= maxCP)
        pip:SetWidth(pw)
        pip:ClearAllPoints()
        pip:SetPoint("LEFT", hud.combo, "LEFT", (i - 1) * (pw + 3), 0)
        pip:SetMinMaxValues(i - 1, i)
    end
    local r, g, b = ns.BorderRGB()
    hud.mana.bg:SetColorTexture(0.03, 0.03, 0.05, 0.9)
    hud.mana.edge:SetPoint("TOPLEFT", -1, 1)
    hud.mana.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    hud.mana.edge:SetColorTexture(r, g, b, db.borderAlpha)
    for i, info in ipairs(hudList) do
        local f = hudIcons[i]
        if not f then
            f = Icon(hud, size)
            f:EnableMouse(false)
            hudIcons[i] = f
        end
        StyleIcon(f, (queue and i == 1) and 42 or size)
        f.spell = info[1] or nil
        f:ClearAllPoints()
        f.cd:Clear()
        f.cdStart = nil
        f.text:SetText("")
        if queue then
            -- the big one on the left is next, then what follows it
            f.icon:SetTexture(nil)
            f:SetPoint("LEFT", hud, "TOP", i == 1 and -78 or (-78 + 50 + (i - 2) * (size + 6)), iconTop - 21)
            f:Hide()
        else
            f.icon:SetTexture(info[2])
            f.icon:SetDesaturated(false)
            f:SetAlpha(1)
            f:SetPoint("TOP", hud, "TOP", (i - (#hudList + 1) / 2) * (size + 6), iconTop)
            f:Show()
        end
    end
    for i = #hudList + 1, #hudIcons do hudIcons[i]:Hide() end
end

local function UpdateHud()
    local H = db.helpers.hud
    if H.showMana then
        local pt = Known(UnitPowerType("player")) or 0
        local cur, max = UnitPower("player", pt), UnitPowerMax("player", pt)
        local c = POWER_COLORS[pt] or POWER_COLORS[0]
        hud.mana:SetStatusBarColor(c[1], c[2], c[3])
        ns.SetBar(hud.mana, cur, max)
        if pt == 0 then
            ns.UnitBarText(hud.mana.text, "player", "power", "percent", cur, max, pt)
        else
            pcall(function() hud.mana.text:SetText(cur) end)
        end
    end
    if HAS_COMBO and H.showCombo then
        local cp = UnitPower("player", COMBO)
        for _, pip in ipairs(hud.combo.pips) do pcall(pip.SetValue, pip, cp or 0) end
    end
    local now = GetTime()
    local target = Attackable()
    if Q.On() ~= Q.laidOut then LayoutHud() end
    if Q.On() then
        local list = Q.Next(4)
        local live = target or ns.Truthy(UnitAffectingCombat("player"))
        for i = 1, 4 do
            local f, e = hudIcons[i], list[i]
            if f then
                f:SetShown(e ~= nil)
                if e then
                    if f.spell ~= e.spell then
                        f.spell = e.spell
                        f.icon:SetTexture((select(2, SpellInfo(e.spell))))
                    end
                    local wait = e.held and e.at > 0.3
                    f.icon:SetDesaturated(i == 1 and wait and true or false)
                    f.text:SetText(wait and live and Remaining(e.at) or "")
                    f:SetAlpha(live and (i == 1 and 1 or 0.85) or 0.4)
                    f.glow:SetAlpha((i == 1 and live and not wait) and (0.2 + 0.15 * math.sin(now * 5)) or 0)
                end
            end
        end
        return
    end
    for i = 1, #hudList do
        local f = hudIcons[i]
        local s, d = SpellCD(f.spell)
        if ns.IsSecret(s) or ns.IsSecret(d) then
            f.text:SetText("")
            if pcall(f.cd.SetCooldown, f.cd, s, d) then f.cdStart = nil end
        elseif s and d and d > 1.6 then
            f.icon:SetDesaturated(true)
            f.text:SetText(Remaining(s + d - now))
            if f.cdStart ~= s then f.cd:SetCooldown(s, d) f.cdStart = s end
            f.glow:SetAlpha(0)
        else
            f.icon:SetDesaturated(false)
            f.text:SetText("")
            f.cd:Clear()
            f.cdStart = nil
            f.glow:SetAlpha((target and Usable(f.spell)) and 0.18 or 0)
        end
    end
end

---------------------------------------------------------------------------
-- Racials, on-use trinkets, healthstones & potions (click to use)
---------------------------------------------------------------------------
local cdBar = Holder("UglyUICooldowns", "Racials & cooldowns", "cds")
local cdButtons, cdEntries = {}, {}
local needCds = false
local ItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local ItemCD = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown

local function BestInBags(word)
    local best, bestLvl, bestIcon
    BagScan(function(link)
        local name, _, _, ilvl, minLevel, _, _, _, _, icon = GII(link)
        if name and name:find(word, 1, true) then
            local id = tonumber(link:match("item:(%d+)"))
            local lvl = (minLevel or 0) * 1000 + (ilvl or 0)
            if id and (not bestLvl or lvl > bestLvl) then best, bestLvl, bestIcon = id, lvl, icon end
        end
    end)
    return best, bestIcon
end

local function BuildCds()
    if InCombatLockdown() then needCds = true return end
    needCds = false
    local Gn = G()
    wipe(cdEntries)
    if Gn.racial then
        for _, n in ipairs(RACIALS[RACE] or {}) do
            if Knows(n) then
                local _, icon, id = SpellInfo(n)
                cdEntries[#cdEntries + 1] = { kind = "spell", name = n, id = id, icon = icon }
            end
        end
    end
    if Gn.trinkets then
        for _, slot in ipairs({ 13, 14 }) do
            local link = GetInventoryItemLink("player", slot)
            if link and ItemSpell and ItemSpell(link) then
                cdEntries[#cdEntries + 1] = { kind = "slot", slot = slot, icon = GetInventoryItemTexture("player", slot) }
            end
        end
    end
    if Gn.potions then
        for _, word in ipairs(POTIONS) do
            if word ~= "Mana Potion" or (Known(UnitPowerType("player")) == 0) then
                local id, icon = BestInBags(word)
                if id then cdEntries[#cdEntries + 1] = { kind = "item", id = id, icon = icon } end
            end
        end
    end
    local size, gap = 34, 6
    for i, e in ipairs(cdEntries) do
        local b = cdButtons[i]
        if not b then
            b = Icon(cdBar, size, true, "UglyUICooldown" .. i)
            b:RegisterForClicks("AnyUp")
            b.text:ClearAllPoints()
            b.text:SetPoint("CENTER", b, "CENTER", 0, 0)   -- on the icon: there's no room under it
            b:SetScript("OnEnter", function(self)
                local x = self.entry
                if not x then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                if x.kind == "spell" and x.id then GameTooltip:SetSpellByID(x.id)
                elseif x.kind == "slot" then GameTooltip:SetInventoryItem("player", x.slot)
                elseif x.kind == "item" then GameTooltip:SetItemByID(x.id) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            cdButtons[i] = b
        end
        StyleIcon(b, size)
        b.entry = e
        b.icon:SetTexture(e.icon)
        if e.kind == "spell" then
            b:SetAttribute("type", "spell") b:SetAttribute("spell", e.name)
        else
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", e.kind == "slot" and ("/use " .. e.slot) or ("/use item:" .. e.id))
        end
        b:ClearAllPoints()
        b:SetPoint("CENTER", cdBar, "CENTER", (i - (#cdEntries + 1) / 2) * (size + gap), 0)
        b:Show()
    end
    for i = #cdEntries + 1, #cdButtons do cdButtons[i]:Hide() end
    cdBar:SetSize(math.max(1, #cdEntries) * (size + gap), size)
end

local function UpdateCds()
    local now = GetTime()
    for i, e in ipairs(cdEntries) do
        local b = cdButtons[i]
        local s, d
        if e.kind == "spell" then s, d = SpellCD(e.name)
        elseif e.kind == "slot" then s, d = GetInventoryItemCooldown("player", e.slot)
        elseif ItemCD then s, d = ItemCD(e.id) end
        if ns.IsSecret(s) or ns.IsSecret(d) then
            b.text:SetText("")
            pcall(b.cd.SetCooldown, b.cd, s, d)
        elseif s and d and d > 1.6 and s > 0 then
            b.icon:SetDesaturated(true)
            b.text:SetText(Remaining(s + d - now))
            if b.cdStart ~= s then b.cd:SetCooldown(s, d) b.cdStart = s end
        else
            b.icon:SetDesaturated(false)
            b.text:SetText("")
            b.cd:Clear()
            b.cdStart = nil
        end
        if e.kind == "item" then
            local n = GetItemCount and GetItemCount(e.id) or 0
            b.count:SetText((n and n > 1) and n or "")
        end
    end
end

---------------------------------------------------------------------------
-- Helper alerts: one big pulsing line (interrupt, low health, reminders...) and a few small ones
-- (out-of-combat checks). Has its own spot so it never sits on top of other icons.
---------------------------------------------------------------------------
local warnFrame = CreateFrame("Frame", "UglyUIHelperWarn", root)
warnFrame:SetSize(300, 70)
warnFrame:SetMovable(true)
warnFrame:SetClampedToScreen(true)
warnFrame:SetFrameStrata("MEDIUM")
ns.CreateMover(warnFrame, "Helper alerts", function(p) db.helpers.procs.warnPoint = p end)
warnFrame.big = warnFrame:CreateFontString(nil, "OVERLAY")
warnFrame.big:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 20, "OUTLINE")
warnFrame.big:SetPoint("TOP", 0, -4)
warnFrame.small = warnFrame:CreateFontString(nil, "OVERLAY")
warnFrame.small:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
warnFrame.small:SetPoint("TOP", warnFrame.big, "BOTTOM", 0, -4)
warnFrame.small:SetSpacing(2)

local lastBig, castSeen
local function PowerPct(pt)
    local ok, pct = pcall(function()
        local cur, max = UnitPower("player", pt), UnitPowerMax("player", pt)
        if ns.IsSecret(cur) or ns.IsSecret(max) or not max or max <= 0 then return nil end
        return cur / max * 100
    end)
    return ok and pct or nil
end
local function HealthPct()
    local ok, pct = pcall(function()
        local cur, max = UnitHealth("player"), UnitHealthMax("player")
        if ns.IsSecret(cur) or ns.IsSecret(max) or not max or max <= 0 then return nil end
        return cur / max * 100
    end)
    return ok and pct or nil
end

-- the interrupt you'd use right now, if your target is casting something you can stop
local function InterruptNow()
    if not Attackable() then castSeen = nil return end
    local name, _, _, startMS, _, _, _, notInt = UnitCastingInfo("target")
    if not name then
        local n2, _, _, s2, _, _, ni2 = UnitChannelInfo("target")
        name, startMS, notInt = n2, s2, ni2
    end
    if not name or ns.IsSecret(name) then castSeen = nil return end
    if notInt == true then return end
    for _, spell in ipairs(INTERRUPTS[CLASS] or {}) do
        if Knows(spell) and Usable(spell) and Ready(spell) and InRange(spell) then
            return spell, name, Known(startMS)
        end
    end
end

-- a talent that lets you use Ghost Wolf indoors: any Ghost Wolf talent with points in it counts
-- (cached; cleared with the known-spells cache when spells or talents change)
local wolfTalent
local function WolfTalent()
    if wolfTalent ~= nil then return wolfTalent or nil end
    wolfTalent = false
    if GetNumTalentTabs and GetTalentInfo then
        for tab = 1, GetNumTalentTabs() or 0 do
            for i = 1, (GetNumTalents and GetNumTalents(tab)) or 0 do
                local ok, n, _, _, _, rank = pcall(GetTalentInfo, tab, i)
                if ok and type(n) == "string" and n:find("Ghost Wolf", 1, true) and (tonumber(rank) or 0) > 0 then wolfTalent = n end
            end
        end
    end
    return wolfTalent or nil
end
local function WolfIndoorsOK() return G().wolfIndoors or WolfTalent() ~= nil end

local function Reminders(buffs)
    local S = Spec()
    local fighting = UnitAffectingCombat("player")
    for _, key in ipairs(CLASS_REMIND[CLASS] or {}) do
        local r = REMIND[key]
        if r and S.remind and S.remind[key] and Knows(r.need or r.any[1]) then
            local now = (r.when == "always" and not Busy())
                or (r.when == "combat" and fighting and not UnitIsDeadOrGhost("player"))
                or (r.when == "target" and fighting and Attackable())
                or (r.when == "ooc" and not fighting and not Busy()
                    and (not ns.Truthy(IsIndoors and IsIndoors()) or (key == "wolf" and WolfIndoorsOK()))
                    and not (UnitInVehicle and ns.Truthy(UnitInVehicle("player")))
                    and not HasAny(buffs, { "Drink", "Food", "Refreshment" }))
            -- a form counts even if the game doesn't list it as a buff
            local inForm = r.form and GetShapeshiftForm and (tonumber(GetShapeshiftForm()) or 0) > 0
            if now and not inForm and not HasAny(buffs, r.any) then return r.text end
        end
    end
end

-- /uwolf: why the NO WOLF FORM reminder is (or isn't) showing right now
SLASH_UGLYUIWOLF1 = "/uwolf"
SlashCmdList.UGLYUIWOLF = function()
    if not IS_SHAMAN then ns.P("the Ghost Wolf reminder is for Shamans.") return end
    if not db then ns.P("Helpers haven't loaded yet.") return end
    local S, r = Spec(), REMIND.wolf
    local buffs = Scan("player", "HELPFUL")
    local function yn(v) return v and "|cff55ff55yes|r" or "|cffff5555no|r" end
    local form = GetShapeshiftForm and (tonumber(GetShapeshiftForm()) or 0) or 0
    ns.P(("Ghost Wolf reminder - spec: %s, turned on for it: %s, you know Ghost Wolf: %s"):format(
        tostring(active), yn(S.remind and S.remind.wolf), yn(Knows("Ghost Wolf"))))
    local wt = WolfTalent()
    ns.P(("Ghost Wolf talent: %s, remind indoors: %s%s"):format(wt and ("|cff55ff55" .. wt .. "|r") or "|cffff5555none found|r",
        yn(WolfIndoorsOK()), G().wolfIndoors and " (turned on in settings)" or ""))
    ns.P(("in combat: %s, dead/mounted/taxi: %s, indoors: %s, eating/drinking: %s, in wolf form now: %s"):format(
        yn(UnitAffectingCombat("player")), yn(Busy()), yn(ns.Truthy(IsIndoors and IsIndoors())),
        yn(HasAny(buffs, { "Drink", "Food", "Refreshment" })), yn(form > 0 or HasAny(buffs, r.any))))
    local x, y = warnFrame:GetCenter()
    ns.P(("alert line: shown %s, text now \"%s\", at %s, %s (unlock the bars to move it)"):format(
        yn(warnFrame:IsVisible()), warnFrame.big:GetText() or "", x and math.floor(x) or "?", y and math.floor(y) or "?"))
end

-- out-of-combat checks, worked out every couple of seconds
local infoLines, infoAt = {}, 0
local function GroupUnits()
    local out = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do out[#out + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        out[1] = "player"
        for i = 1, 4 do out[#out + 1] = "party" .. i end
    end
    return out
end

local function Count(name)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, name)
    return ok and tonumber(n) or 0
end

local function Infos(buffs)
    local Gn = G()
    local out = {}
    if UnitIsDeadOrGhost("player") then return out end
    -- drink
    if Gn.drink and Known(UnitPowerType("player")) == 0 and not buffs["Drink"] then
        local pct = PowerPct(0)
        if pct and pct < (Gn.drinkAt or 40) then out[#out + 1] = ("Mana %d%% - drink up"):format(pct) end
    end
    -- repair
    if Gn.durability then
        local low
        for slot = 1, 18 do
            local cur, max = GetInventoryItemDurability(slot)
            if cur and max and max > 0 then
                local p = cur / max * 100
                if not low or p < low then low = p end
            end
        end
        if low and low < (Gn.durabilityAt or 20) then out[#out + 1] = ("Gear at %d%% - repair soon"):format(low) end
    end
    -- your group buff
    local gb = GROUP_BUFF[CLASS]
    if Gn.groupBuff and gb and Knows(gb[1]) then
        local missing = 0
        for _, u in ipairs(GroupUnits()) do
            local ok, need = pcall(function()
                if not (UnitExists(u) and UnitIsConnected(u)) or UnitIsDeadOrGhost(u) then return false end
                local inR = UnitInRange and UnitInRange(u)
                if u ~= "player" and ns.IsSecret(inR) then return false end
                if u ~= "player" and inR == false then return false end
                return not HasAny(Scan(u, "HELPFUL"), gb)
            end)
            if ok and need then missing = missing + 1 end
        end
        if missing > 0 then out[#out + 1] = ("%d in your group need %s"):format(missing, gb[1]) end
    end
    -- reagents & ammo
    if Gn.reagents then
        local seen = {}
        for _, r in ipairs(REAGENTS[CLASS] or {}) do
            if not seen[r[1]] and Knows(r[3]) then
                seen[r[1]] = true
                local n = Count(r[1])
                if n < r[2] then out[#out + 1] = ("%s: %d left"):format(r[1], n) end
            end
        end
        for entry in (Gn.reagentList or ""):gmatch("[^,]+") do
            local name, amt = entry:match("^%s*(.-)%s*:%s*(%d+)%s*$")
            if not name then name, amt = entry:match("^%s*(.-)%s*$"), "5" end
            if name and name ~= "" and not seen[name] then
                seen[name] = true
                local n = Count(name)
                if n < tonumber(amt) then out[#out + 1] = ("%s: %d left"):format(name, n) end
            end
        end
        if CLASS == "HUNTER" and GetInventoryItemLink("player", 0) then
            local n = GetInventoryItemCount("player", 0) or 0
            if n < 200 then out[#out + 1] = ("Ammo: %d left"):format(n) end
        end
    end
    -- pet
    local petSpell = PET_SPELL[CLASS]
    if Gn.pet and petSpell and Knows(petSpell) and not Busy() then
        if not UnitExists("pet") then
            out[#out + 1] = CLASS == "HUNTER" and "No pet out" or "No demon out"
        elseif UnitIsDead("pet") then
            out[#out + 1] = "Your pet is dead"
        elseif CLASS == "HUNTER" and GetPetHappiness and GetPetHappiness() == 1 then
            out[#out + 1] = "Your pet is unhappy - feed it"
        end
    end
    -- food buff in dungeons and raids
    if Gn.food then
        local inInst, kind = IsInInstance()
        if inInst and (kind == "party" or kind == "raid") and not buffs["Well Fed"] then
            out[#out + 1] = "No food buff"
        end
    end
    return out
end

local function UpdateAlerts(buffs)
    local Gn = G()
    local big
    local fighting = UnitAffectingCombat("player")
    if Gn.interrupt then
        local spell, cast, start = InterruptNow()
        if spell then
            big = "INTERRUPT - " .. spell:upper()
            if castSeen ~= (cast .. tostring(start)) then
                castSeen = cast .. tostring(start)
                if Gn.alertSound and ns.Sfx then ns.Sfx("warn", "warnings") end
            end
        end
    end
    if not big and Gn.lowHealth and not UnitIsDeadOrGhost("player") then
        local hp = HealthPct()
        if hp and hp < (Gn.lowHealthAt or 30) then big = "LOW HEALTH" end
    end
    local loud = big ~= nil   -- interrupt / low health can make a sound; reminders and low mana stay quiet
    if not big then big = Reminders(buffs) end
    if not big and Gn.lowMana and fighting and Known(UnitPowerType("player")) == 0 then
        local mp = PowerPct(0)
        if mp and mp < (Gn.lowManaAt or 15) then big = "LOW MANA" end
    end
    -- low health sound only in a fight, and never in the first seconds after logging in / reloading
    if loud and big ~= lastBig and Gn.alertSound and not big:find("^INTERRUPT") and fighting
        and GetTime() - (root.loadedAt or 0) > 5 and ns.Sfx then
        ns.Sfx("warn", "warnings")
    end
    lastBig = big
    local r, g, b = ns.BorderRGB()
    if big then
        warnFrame.big:SetText(big)
        warnFrame.big:SetTextColor(r, g, b, 0.6 + 0.4 * math.abs(math.sin(GetTime() * 3)))
    else
        warnFrame.big:SetText("")
    end
    if not fighting and GetTime() - infoAt > 2 then
        infoAt = GetTime()
        infoLines = Infos(buffs)
    elseif fighting then
        infoLines = {}
    end
    warnFrame.small:SetText(table.concat(infoLines, "\n"))
    warnFrame.small:SetTextColor(1, 0.82, 0.3)
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local acc = 0
root:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    acc = acc + dt
    if acc < 0.1 and not Q.dirty then return end   -- (a cast updates it right away)
    acc = 0
    Q.dirty = nil
    local S = Spec()
    local buffs = Scan("player", "HELPFUL")
    if IS_SHAMAN and S.totems then ns.Guard("Totem timers", UpdateTotems) end
    if (IS_SHAMAN or IS_ROGUE) and S.imbue then ns.Guard(IS_ROGUE and "Poison tracker" or "Imbue tracker", UpdateImbue) end
    if HAS_KIT and S.kit then ns.Guard("Class kit", UpdateKit, buffs) end
    if S.procs then ns.Guard("Buffs & procs", UpdateProcs, buffs) end
    if S.debuffs then ns.Guard("Target debuffs", UpdateDebuffs) end
    if S.ready then ns.Guard("Ready alerts", UpdateReady) end
    Q.buffs = buffs
    if S.hud then ns.Guard("Combat HUD", UpdateHud) end
    if #cdEntries > 0 then ns.Guard("Racials & cooldowns", UpdateCds) end
    ns.Guard("Helper alerts", UpdateAlerts, buffs)
end)

local function Place(f, cfg)
    f:SetScale((cfg.scale or 1) * (db.helpers.scale or 1))
    f:ClearAllPoints()
    local p = cfg.point
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

-- The spot centered just above the XP bar: your class bar (stances, forms, seals... or Blizzard's totem bar)
-- lives there until you drag it somewhere. If action bars are in the way it squeezes in under them, goes on
-- top of them, or slides left beside them. The racials & cooldowns row, when it's on, goes next to it.
local CDS_OLD, KIT_OLD = { "BOTTOM", "BOTTOM", -250, 185 }, { "BOTTOM", "BOTTOM", 250, 130 }   -- defaults before 1.5.21
local AVOID = { "UglyUIXPBar", "UglyUIHeader", "UglyUIMouseBar", "UglyUISidebar1", "UglyUISidebar2", "UglyUISidebar3",
    "UglyUIStdMain", "UglyUIStdbottomLeft", "UglyUIStdbottomRight", "UglyUITotems", "UglyUIImbue",
    "UglyUIClassKit", "UglyUITotemBar", "UglyUICooldowns",
    "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "StanceBar", "PetActionBar",
    "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local function SamePoint(a, b)
    return type(a) == "table" and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end
-- a visible frame's edges in UIParent's units (nil when hidden or not laid out yet)
local function Edges(name)
    local f = _G[name]
    if not (f and f.IsVisible and f:IsVisible() and f.GetRect) then return end
    local ok, l, b, w, h = pcall(f.GetRect, f)
    if not ok or type(l) ~= "number" or type(h) ~= "number" or ns.IsSecret(l) or ns.IsSecret(h) then return end
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return l * s, b * s, (l + w) * s, (b + h) * s
end
-- where a row of this size fits: x (from the middle of the screen), y (from the bottom). skip = frames to ignore
local function Spot(width, height, gap, skip)
    local mid, half = UIParent:GetWidth() / 2, width / 2
    local y = 76 + gap
    local xl, _, xr, xt = Edges("UglyUIXPBar")
    if xl and xl < mid and xr > mid and xt < 200 then y = xt + gap end
    -- the top and left edge of whatever is in the way at that height (bars have a few empty pixels around them)
    local function Blocked(at)
        local top, left
        for _, name in ipairs(AVOID) do
            local l, b, r, t
            if not skip[name] then l, b, r, t = Edges(name) end
            if l and l < mid + half and r > mid - half and b + 6 < at + height and t > at then
                top, left = math.max(top or 0, t), math.min(left or l, l)
            end
        end
        return top, left
    end
    local top, left = Blocked(y)
    if not top then return 0, y end
    if gap >= 6 and not Blocked(y - 6) then return 0, y - 6 end
    if not xl and not Blocked(56) then return 0, 56 end     -- no XP bar: there's room lower down
    local at, up = top + 8, nil
    for _ = 1, 10 do
        up = Blocked(at)
        if not up then break end
        at = up + 8
    end
    if not up and at <= 200 then return 0, at end
    local x = left - 8 - half - mid
    if mid + x - half < 0 then x = 0 end
    return x, y
end
local function PlaceSpot(f, cfg, def, gap, skip)
    Place(f, cfg)
    if not SamePoint(cfg.point, def) then return end   -- you moved it
    local scale = (cfg.scale or 1) * (db.helpers.scale or 1)
    local x, y = Spot(f:GetWidth() * scale, f:GetHeight() * scale, gap, skip)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", x / scale, y / scale)
end
local function PlaceKit()
    local cfg, def = db.helpers.kit, M.defaults.kit.point
    if SamePoint(cfg.point, KIT_OLD) then
        cfg.point = CopyTable(def)
        if cfg.scale == 1 then cfg.scale = M.defaults.kit.scale end
    end
    PlaceSpot(kitBar, cfg, def, 2, { UglyUIClassKit = true, UglyUICooldowns = true })
end
-- Blizzard's own totem bar (Call of the Elements, your four totems, Totemic Recall). The game re-stacks its bars
-- all the time, also in fights when addons can't move anything, so its frame isn't moved at all: the buttons go
-- into a holder of ours. The holder is a child of the game's bar (shows and hides with it) but has its own spot.
-- If you moved the bar yourself in Edit Mode, the holder simply sits on it.
local PlaceBarsSoon
local totemHold
-- timers: on the totem bar when it's there, otherwise the separate row (a low-level Shaman has no totem bar yet)
local function PlaceTotemTimers()
    if not IS_SHAMAN or InCombatLockdown() then return end
    local f = _G.MultiCastActionBarFrame
    local want = Spec().totems and true or false
    onTotemBar = want and db.helpers.totems.onBar ~= false and f and f:IsShown() and _G.MultiCastSlotButton1 and true or false
    if onTotemBar then BarDismiss() end
    totemBar:SetShown(want and not onTotemBar)
end
-- the game hangs the recall button on the last totem, a few pixels too low: line it up with the others
local function AlignRecall()
    local r = _G.MultiCastRecallSpellButton
    if not (totemHold and r) or InCombatLockdown() then return end
    local f = _G.MultiCastActionBarFrame
    local last = _G["MultiCastSlotButton" .. math.max(1, math.min(4, Known(f.numActiveSlots) or 4))]
    if not last then return end
    r:ClearAllPoints()
    r:SetPoint("LEFT", last, "RIGHT", 8, 0)
end
local function PlaceTotemBar()
    local f = _G.MultiCastActionBarFrame
    if not (IS_SHAMAN and f and f.IsInDefaultPosition) or InCombatLockdown() then return end
    if not totemHold then
        totemHold = CreateFrame("Frame", "UglyUITotemBar", f)
        totemHold:SetSize(230, 38)
        totemHold:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        for _, n in ipairs({ "MultiCastSummonSpellButton", "MultiCastSlotButton1", "MultiCastSlotButton2", "MultiCastSlotButton3",
            "MultiCastSlotButton4", "MultiCastActionPage1", "MultiCastActionPage2", "MultiCastActionPage3",
            "MultiCastRecallSpellButton", "MultiCastFlyoutFrame" }) do
            local c = _G[n]
            if c then
                -- what hung on the game's bar hangs on ours, the rest hangs on each other
                local pt, rel, rp, x, y = c:GetPoint(1)
                local lvl = c:GetFrameLevel()
                c:SetParent(totemHold)
                c:SetFrameLevel(lvl)
                if pt and (rel == f or rel == nil) then
                    c:ClearAllPoints()
                    c:SetPoint(pt, totemHold, rp, x, y)
                end
            end
        end
        f:EnableMouse(false)     -- (the empty frame it leaves behind shouldn't catch clicks)
        f:HookScript("OnShow", function() PlaceBarsSoon() end)
        f:HookScript("OnHide", function() PlaceBarsSoon() end)
        if type(_G.MultiCastRecallSpellButton_Update) == "function" then
            hooksecurefunc("MultiCastRecallSpellButton_Update", function() ns.Guard("Totem bar", AlignRecall) end)
        end
    end
    AlignRecall()
    local em = _G.EditModeManagerFrame
    totemHold:ClearAllPoints()
    if db.helpers.totemSpot == false or (em and (em.editModeActive or em:IsShown())) or not f:IsInDefaultPosition() then
        totemHold:SetScale(1)
        totemHold:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        return
    end
    local n = Known(f.numActiveSlots) or 4
    for _, b in ipairs({ "MultiCastSummonSpellButton", "MultiCastRecallSpellButton" }) do
        if _G[b] and _G[b]:IsShown() then n = n + 1 end
    end
    totemHold:SetWidth(math.max(1, n) * 38 - 2)
    -- your size, whatever the game's own scale for its bar is
    local want = db.helpers.totemScale or 1.5
    totemHold:SetScale(want / (f:GetEffectiveScale() / UIParent:GetEffectiveScale()))
    local x, y = Spot(totemHold:GetWidth() * want, 38 * want, 8, { UglyUITotemBar = true, UglyUICooldowns = true, UglyUITotems = true })
    totemHold:SetPoint("BOTTOM", UIParent, "BOTTOM", x / want, y / want)
end
local function PlaceCds()
    local cfg, def = db.helpers.cds, M.defaults.cds.point
    if SamePoint(cfg.point, CDS_OLD) then cfg.point = CopyTable(def) end
    PlaceSpot(cdBar, cfg, def, 8, { UglyUICooldowns = true })
end
local function PlaceBars()
    if HAS_KIT then PlaceKit() end
    PlaceTotemBar()
    PlaceTotemTimers()
    PlaceCds()
end
local barsSoon
function PlaceBarsSoon()   -- again once every other bar has been laid out
    if barsSoon then return end
    barsSoon = true
    C_Timer.After(0.1, function()
        barsSoon = false
        if db and not InCombatLockdown() then ns.Guard("Class bar", PlaceBars) end
    end)
end

-- older settings (one set for the whole class) carry over into every spec once
local function Migrate()
    local H = db.helpers
    if H.perSpec then return end
    H.perSpec = true
    for _, s in ipairs(SPECS) do
        local S = H.specs[s]
        if S then
            if H.totems.enabled == false then S.totems = false end
            if H.imbue.enabled == false then S.imbue = false end
            if H.procs.enabled == false then S.procs = false end
            if H.hud.enabled == false then S.hud = false end
            if IS_SHAMAN and type(H.imbue.spell) == "string" then S.imbueMH, S.imbueOH = H.imbue.spell, H.imbue.offSpell or S.imbueOH end
            if IS_ROGUE and type(H.imbue.poison) == "string" then S.imbueMH, S.imbueOH = H.imbue.poison, H.imbue.offPoison or S.imbueOH end
            if H.procs.shieldWarn == false and S.remind then S.remind.shield = false end
            if H.procs.sndWarn == false and S.remind then S.remind.snd = false end
            if type(H.procs.custom) == "string" and H.procs.custom:match("%S") then
                S.auras = (S.auras ~= "" and (S.auras .. ", ") or "") .. H.procs.custom
            end
        end
    end
end

local applied = false
function M.apply()
    db = ns.GetDB()
    if not applied then applied = true Migrate() end
    if not db.helpers.cdsRetired then
        -- 1.5.21: the racials / trinkets / potions row is off unless you turn it back on - the PANIC bar does that job
        db.helpers.cdsRetired = true
        if not (type(db.panic) == "table" and db.panic.enabled == false) then
            local g = db.helpers.general
            g.racial, g.trinkets, g.potions = false, false, false
        end
    end
    PickSpec()
    wipe(knownCache)
    local H = db.helpers
    -- Windfury Weapon (level 30) beats what you leveled with on your main hand. Switched once, when you know it; after that your pick stays
    if IS_SHAMAN and not H.wfPick and Knows("Windfury Weapon") then
        H.wfPick = true
        local E = H.specs.Enhancement
        if E and (E.imbueMH == "Flametongue Weapon" or E.imbueMH == "Rockbiter Weapon") then
            local old = E.imbueMH
            E.imbueMH = "Windfury Weapon"
            if active == "Enhancement" then
                ns.P(("you know |cffffd200Windfury Weapon|r, so it's your main hand imbue now instead of %s. Change it in |cffffd200/ugly|r > Helpers."):format(old))
            end
        end
    end
    local S = Spec()
    local wp = H.procs.warnPoint or M.defaults.procs.warnPoint
    warnFrame:SetScale(H.scale or 1)
    warnFrame:ClearAllPoints()
    warnFrame:SetPoint(wp[1], UIParent, wp[2], wp[3], wp[4])

    totemBar:SetShown(IS_SHAMAN and S.totems and not onTotemBar and true or false)
    totemBar:SetSize(4 * 42, 50)
    Place(totemBar, H.totems)
    for slot, b in ipairs(totems) do
        local c = H.totems.elementColors and ELEMENT_COLORS[slot] or nil
        StyleIcon(b, 36, c and c[1], c and c[2], c and c[3])
        b:ClearAllPoints()
        b:SetPoint("LEFT", totemBar, "LEFT", 3 + (slot - 1) * 42, 4)
    end

    imbueBar:SetShown((IS_SHAMAN or IS_ROGUE) and S.imbue and true or false)
    imbueBar:SetSize(2 * 48, 60)
    Place(imbueBar, H.imbue)
    for i, b in ipairs(imbues) do
        StyleIcon(b, 40)
        b:ClearAllPoints()
        b:SetPoint("LEFT", imbueBar, "LEFT", 4 + (i - 1) * 48, 4)
        b.label:ClearAllPoints()
        b.label:SetPoint("BOTTOM", b, "TOP", 0, 2)
    end
    ImbueTargets()

    kitBar:SetShown(HAS_KIT and S.kit and true or false)
    BuildKit()

    procBar:SetShown(S.procs and true or false)
    procBar:SetSize(200, 40)
    Place(procBar, H.procs)
    debuffBar:SetShown(S.debuffs and true or false)
    debuffBar:SetSize(200, 36)
    Place(debuffBar, H.debuffs)
    readyBar:SetShown(S.ready and true or false)
    readyBar:SetSize(160, 60)
    Place(readyBar, H.ready)
    for _, pool in ipairs({ procIcons, debuffIcons, readyIcons }) do
        for _, f in ipairs(pool) do StyleIcon(f, f:GetWidth()) end
    end

    hud:SetShown(S.hud and true or false)
    Place(hud, H.hud)
    LayoutHud()

    BuildCds()
    cdBar:SetShown(#cdEntries > 0)
    PlaceBars()
    PlaceBarsSoon()
end

function M.resetPositions()
    db = ns.GetDB()
    for _, k in ipairs({ "totems", "imbue", "kit", "procs", "hud", "debuffs", "ready", "cds" }) do
        db.helpers[k].point = CopyTable(M.defaults[k].point)
        db.helpers[k].scale = M.defaults[k].scale
    end
    db.helpers.procs.warnPoint = CopyTable(M.defaults.procs.warnPoint)
end

---------------------------------------------------------------------------
-- What goes on each Helpers settings tab (the settings window lays it out)
---------------------------------------------------------------------------
function ns.HelperTabs()
    local t = { "General" }
    for _, s in ipairs(SPECS) do t[#t + 1] = s end
    return t
end

local HOW_TEXT = { chosen = "picked by you", set = "the gear set you have on", talents = "from your talents",
                   gear = "your Gear tab spec", first = "no talents yet" }

function ns.HelperPage(tab)
    local it = {}
    local function add(col, ...) it[#it + 1] = { col = col, ... } end
    if tab == "General" then
        local choices = { "Auto" }
        for _, s in ipairs(SPECS) do choices[#choices + 1] = s end
        add("L", "head", "Which spec")
        add("L", "choice", "Helpers follow", "helpers.spec", choices,
            "Auto: the spec of the gear set you have on (a set named after a spec, like 'Restoration'), else the talent "
            .. "tree with the most points (your Gear tab spec before you have talents). Or pick one.")
        add("L", "dyn", function()
            local s, h = ns.HelperActiveSpec()
            return ("Running now: |cffffffff%s|r |cff888888(%s)|r"):format(s or "?", HOW_TEXT[h] or "")
        end)
        add("L", "head", "Alerts")
        if INTERRUPTS[CLASS] then
            add("L", "check", "Interrupt alert", "helpers.general.interrupt",
                "Big 'INTERRUPT' when your target is casting something you can interrupt and your interrupt is ready and in range.")
        end
        add("L", "check", "Low health warning", "helpers.general.lowHealth", "Big 'LOW HEALTH' when you drop below the line below.")
        add("L", "step", "Low health at %", "helpers.general.lowHealthAt", 5, 10, 60, nil, "Health percent for the low health warning.")
        if Known(UnitPowerType("player")) == 0 or CLASS == "DRUID" then
            add("L", "check", "Low mana warning (in fights)", "helpers.general.lowMana", "Big 'LOW MANA' in a fight when you drop below the line below.")
            add("L", "step", "Low mana at %", "helpers.general.lowManaAt", 5, 5, 50, nil, "Mana percent for the low mana warning.")
        end
        add("L", "check", "Sound with big alerts", "helpers.general.alertSound",
            "A warning sound for INTERRUPT and for LOW HEALTH in a fight. Reminders like SHIELD DOWN stay quiet. Also needs 'Warnings' ticked on the Sound & Voice tab.")
        add("L", "head", "Racials & cooldowns (off: the PANIC bar has these)")
        add("L", "check", "Racial abilities", "helpers.general.racial", "Your race's abilities with their cooldowns. Click one to use it.")
        add("L", "check", "On-use trinkets", "helpers.general.trinkets", "Trinkets you can click, with their cooldowns.")
        add("L", "check", "Healthstones & potions", "helpers.general.potions", "Your best healthstone and potions in your bags, with cooldowns and counts.")
        add("L", "note", "Unlock the bars (General settings tab) to drag each helper where you want it.", 30)

        add("R", "head", "Out-of-combat checks")
        if Known(UnitPowerType("player")) == 0 or CLASS == "DRUID" then
            add("R", "check", "Drink reminder", "helpers.general.drink", "A line under the alerts when your mana is low out of a fight.")
            add("R", "step", "Drink below %", "helpers.general.drinkAt", 5, 10, 90, nil, "Mana percent for the drink reminder.")
        end
        add("R", "check", "Repair warning", "helpers.general.durability", "A line when your most worn piece of gear gets low.")
        add("R", "step", "Repair below %", "helpers.general.durabilityAt", 5, 5, 60, nil, "Durability percent for the repair warning.")
        if GROUP_BUFF[CLASS] then
            add("R", "check", "Group missing " .. GROUP_BUFF[CLASS][1], "helpers.general.groupBuff",
                "How many people near you in your group don't have it.")
        end
        add("R", "check", "Reagents" .. (CLASS == "HUNTER" and " & ammo" or ""), "helpers.general.reagents",
            "A line when you're running low on what your spells use" .. (CLASS == "HUNTER" and " or on ammo." or "."))
        add("R", "text", "More to count (Name:amount, ...)", "helpers.general.reagentList",
            "Items to keep stocked, e.g. 'Heavy Linen Bandage:10, Refreshing Spring Water:20'. Press Enter to apply.")
        if PET_SPELL[CLASS] then
            add("R", "check", "Pet check", "helpers.general.pet", "A line when your pet is missing, dead" .. (CLASS == "HUNTER" and " or unhappy." or "."))
        end
        add("R", "check", "Food buff in dungeons", "helpers.general.food", "A line in dungeons and raids when you're not Well Fed.")
        add("R", "head", "Sizes")
        add("R", "step", "All helpers", "helpers.scale", 0.05, 0.5, 2.5, "%.2f", "Size of every helper.")
        add("R", "step", "HUD width", "helpers.hud.width", 10, 120, 500, nil, "Width of the combat HUD.")
        if IS_SHAMAN or IS_ROGUE then
            add("R", "step", "Warn at (sec)", "helpers.imbue.warnSecs", 15, 0, 600, nil,
                "Start pulsing the " .. (IS_ROGUE and "poison" or "imbue") .. " tracker when this many seconds are left.")
        end
        if IS_SHAMAN then
            add("R", "check", "Totem element colors", "helpers.totems.elementColors", "Fire / earth / water / air colored rings.")
            add("R", "check", "Show empty totem slots", "helpers.totems.showEmpty", "Dim placeholders for elements with no totem down.")
        end
        return it
    end

    local base = "helpers.specs." .. tab .. "."
    add("L", "head", "Buffs & procs")
    add("L", "check", "Show buffs & procs", base .. "procs", "Icons for these buffs while they're on you, with stacks and time left. Procs make a sound.")
    add("L", "text", "Buffs to show (comma separated)", base .. "auras", "Buff names, separated by commas. Press Enter to apply.")
    add("L", "head", "Combat HUD")
    add("L", "check", "Show combat HUD", base .. "hud", Q.Has(tab)
        and "Mana / rage / energy bar and your next 4 casts: the big icon on the left is what to press now, then what comes after it. Updates with every cast."
        or "Mana / rage / energy bar and cooldowns for the abilities below. Ones you haven't learned are skipped.")
    if Q.Has(tab) then
        add("L", "choice", "Icons", "helpers.hud.icons", { "Next casts", "Cooldowns" },
            "Next casts: what to press now and the 3 casts after it. A number means wait that many seconds. Healing specs get this while solo and the cooldowns in a group. "
            .. "Cooldowns: a fixed row with the abilities below.")
    end
    add("L", "check", "Power bar", "helpers.hud.showMana", "The mana / rage / energy bar on the HUD (all specs).")
    if HAS_COMBO then add("L", "check", "Combo points", "helpers.hud.showCombo", "Combo point pips under the power bar (all specs).") end
    add("L", "text", Q.Has(tab) and "Cooldowns to show (Icons: Cooldowns)" or "Cooldowns to show", base .. "hudSpells", "Ability names, separated by commas. Press Enter to apply.")
    add("L", "head", "Ready alerts")
    add("L", "check", "Show ready alerts", base .. "ready", "A big glowing icon when one of these can be used on your target right now.")
    add("L", "check", "Sound when one lights up", base .. "readySound", "Plays the proc sound.")
    add("L", "text", "Abilities to watch", base .. "readyList", "Ability names, separated by commas - e.g. Overpower, Revenge, Execute. Press Enter to apply.")

    add("R", "head", "Target debuffs")
    add("R", "check", "Show target debuffs", base .. "debuffs", "Your debuffs on your target with time left.")
    add("R", "check", "Show missing ones dimmed", base .. "debuffMissing", "While you fight, debuffs you know but haven't put up show dimmed.")
    add("R", "text", "Debuffs to show", base .. "debuffList", "Debuff names, separated by commas. Press Enter to apply.")
    local keys = CLASS_REMIND[CLASS] or {}
    if #keys > 0 then
        add("R", "head", "Reminders")
        for _, k in ipairs(keys) do
            local r = REMIND[k]
            add("R", "check", r.label, base .. "remind." .. k, ("Big pulsing '%s' when it's missing%s."):format(r.text,
                r.when == "target" and " in a fight" or (r.when == "combat" and " in combat"
                or (r.when == "ooc" and " out of combat (not indoors, mounted, eating or drinking)" or ""))))
        end
        if IS_SHAMAN then
            add("R", "check", "Wolf reminder indoors too", "helpers.general.wolfIndoors",
                "Also remind you indoors. Turns itself on when you have a Ghost Wolf talent with points in it. |cffffd200/uwolf|r says why the reminder is or isn't showing.")
        end
    end
    if IS_SHAMAN then
        add("R", "head", "Totems & imbues")
        add("R", "check", "Totem bar above the XP bar", "helpers.totemSpot", "Puts the game's totem bar centered just above the XP bar. "
            .. "If you move it yourself in Edit Mode it stays where you put it.")
        add("R", "step", "Totem bar size", "helpers.totemScale", 0.1, 0.5, 3, "%.1f", "How big the game's totem bar is while it sits above the XP bar.")
        add("R", "check", "Totem timers", base .. "totems", "Time left on each totem. Right-click one to dismiss it.")
        add("R", "check", "Timers on the totem bar", "helpers.totems.onBar", "Shows the time left right on the game's totem bar. Off = a separate row of totem icons you can move around.")
        add("R", "check", "Weapon imbue tracker", base .. "imbue", "Imbue time left; pulses when missing or low. Click it to cast your imbue.")
        add("R", "choice", "Main hand", base .. "imbueMH", ns.IMBUES, "Imbue cast when you click the main-hand icon.")
        add("R", "choice", "Off hand", base .. "imbueOH", ns.IMBUES, "Imbue cast when you click the off-hand icon (dual wield).")
    elseif IS_ROGUE then
        add("R", "head", "Poisons")
        add("R", "check", "Poison tracker", base .. "imbue", "Poison time left and charges; pulses when missing or low. Click to apply from your bags.")
        add("R", "choice", "Main hand", base .. "imbueMH", ns.POISONS, "Poison applied when you click the main-hand icon. Highest rank in your bags.")
        add("R", "choice", "Off hand", base .. "imbueOH", ns.POISONS, "Poison applied when you click the off-hand icon.")
    elseif HAS_KIT then
        add("R", "head", KIT_LABEL[CLASS] or "Class kit")
        add("R", "check", "Show " .. (KIT_LABEL[CLASS] or "class kit"):lower() .. " bar", base .. "kit",
            "One clickable bar with what your class keeps up: time left, dim and pulsing when missing. Click a button to cast or use it.")
        add("R", "step", "Bar size", "helpers.kit.scale", 0.1, 0.5, 3, "%.1f", "How big its buttons are.")
        for _, slot in ipairs(MY_KIT) do
            if slot.choices and #slot.choices > 1 and (not slot.specs or slot.specs[tab]) then
                add("R", "choice", slot.label, base .. "kit_" .. slot.key, slot.choices,
                    "What the " .. slot.label:lower() .. " button casts. If you haven't learned it yet, the first one you know is used.")
            end
        end
    end
    return it
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
                     "PLAYER_EQUIPMENT_CHANGED", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
                     "ACTIVE_TALENT_GROUP_CHANGED", "UNIT_PET", "EQUIPMENT_SWAP_FINISHED", "UPDATE_SHAPESHIFT_FORMS" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local soon
ev:SetScript("OnEvent", function(_, event, arg1)
    if not db then return end
    if event == "UNIT_PET" and arg1 ~= "player" then return end
    if InCombatLockdown() and event ~= "PLAYER_REGEN_ENABLED" then
        if event ~= "BAG_UPDATE_DELAYED" then wipe(knownCache) wolfTalent = nil end
        needCds = true
        needKit = true
        return
    end
    if soon then return end
    soon = true
    C_Timer.After(0.3, function()
        soon = false
        if InCombatLockdown() then needCds = true needKit = true return end
        ns.Guard("Helpers", M.apply)
        if ns.RefreshConfig then pcall(ns.RefreshConfig) end
    end)
end)
