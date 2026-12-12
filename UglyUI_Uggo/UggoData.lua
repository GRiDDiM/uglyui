-- UglyUI - Uggo's answers
-- Each entry: k = words people use when asking, a = Uggo's answer (short!), act = an optional button.
-- Facts follow classic WoW; WoW Forever may have tweaked a few, so the answers say "usually" where it matters.
-- Keep answers to two or three short sentences - one idea at a time.

local ns = UglyUI
if not ns then return end

ns.UGGO_KB = {
    -- getting around ----------------------------------------------------------
    { k = "move walk run strafe wasd steer turn camera mouse", a = "W A S D to walk, Space to jump. Hold the right mouse button and move the mouse to turn and steer - that's how most players move." },
    { k = "target select enemy tab click who", a = "Left-click someone to target them, or press Tab to jump to the nearest enemy. Their name shows at the top of your screen." },
    { k = "attack fight kill hit auto combat start", a = "Target an enemy and right-click it to start auto-attacking, then press your ability buttons. Watch your health bar - back off and eat if it gets low." },
    { k = "loot pick up items corpse drop sparkle", a = "Right-click a dead enemy that's sparkling to loot it. Shift + right-click loots everything at once." },
    { k = "map where am i zone coordinates", a = "Press M for the world map. Blue areas are where your quests are, gold ones are where you hand them in.", act = "map" },
    { k = "bags inventory full space items", a = "Press B to open your bags. When they're full, sell gray junk to any vendor - UglyUI sells it for you automatically.", act = "bags" },
    { k = "spellbook spells abilities skills list", a = "Press P to open your spellbook. Drag a spell onto a button to use it, or let me put them on your bars.", act = "fill" },
    { k = "character gear equipment stats sheet", a = "Press C for your character sheet. Green arrows on items in your bags mean they're upgrades for you." },
    { k = "eat drink food water health mana regen low heal myself", a = "After a fight, sit and eat food to refill health (drinks refill mana). Buy them from an innkeeper or a food vendor in any town." },
    { k = "rest rested xp inn logout sleep zzz", a = "Log out in an inn or a city and you build rested XP - double XP from kills until it runs out. Your XP bar shows it." },
    { k = "hearthstone hearth home teleport inn bind", a = "Your Hearthstone (in your bags) takes you back to the inn you made your home. Talk to an innkeeper and choose \"Make this inn your home\" to set it. It has a long cooldown." },
    { k = "flight path fly taxi bird gryphon wyvern travel fast", a = "Talk to the flight master in each town you reach to learn that flight point. Then you can fly between any points you know for a little gold." },
    { k = "repair broken durability red armor gear damaged", a = "Talk to a vendor with an anvil icon and click Repair All. Gear wears down when you fight and a lot when you die." },
    { k = "trainer train new spells learn rank level skills", a = "Visit your class trainer in a big town to learn new spells and ranks - new ones usually unlock every two levels. Trainers cost a little gold." },
    { k = "talent talents points tree build spec", a = "From level 10 you get a talent point every level. Press N or open talents - UglyUI glows the suggested next point for you.", act = "talents" },
    { k = "quest quests yellow exclamation mark question how to get", a = "A yellow ! above someone means they have a quest. A yellow ? means you can hand one in. A gray ? means it isn't finished yet." },
    { k = "quest log journal list l", a = "Press L for your quest log. Each zone shows how many quests you have there, and a gold star marks the best zone for XP right now.", act = "questlog" },
    { k = "quest too hard red orange color level difficulty", a = "Quest and enemy colors show difficulty: red is way too hard, orange is hard, yellow is right for you, green is easy, gray gives almost no XP." },
    { k = "abandon quest drop delete cancel quest", a = "Open the quest log (L), pick the quest and click Abandon. You can pick it up again from the same person later." },
    { k = "where turn in hand in finished complete done quest", a = "Finished quests turn gold on the map. Click the quest in the tracker and the arrow points you straight there.", act = "turnin" },
    { k = "die died dead death ghost corpse spirit release", a = "Click Release Spirit, then run your ghost back to your body (the arrow on the minimap) and click Resurrect. The Spirit Healer revives you on the spot, but costs extra gear damage and a weakness debuff." },
    { k = "stuck can't move trapped help ticket", a = "Try your Hearthstone first. If you're really stuck, open the game menu (Esc), Support, and look for the stuck character option." },
    { k = "group party invite join play together friend", a = "Type /invite and a name to invite someone, or right-click their portrait. A party holds up to 5 players." },
    { k = "dungeon instance group content elite dragon", a = "Dungeons are harder areas built for a group of 5. Enemies with a gold dragon border are elite - much tougher, bring friends. Your gear check shows which dungeons you're ready for.", act = "gearcheck" },
    { k = "tank healer dps role roles aggro threat", a = "Tanks keep enemies hitting them, healers keep everyone alive, DPS kill things. As a DPS, let the tank grab the enemy first so it doesn't chase you." },
    { k = "chat talk say party guild whisper channel general trade", a = "/s says out loud nearby, /p talks to your party, /g to your guild, /w name whispers someone. /1 is General chat and /2 is Trade in cities." },
    { k = "profession professions craft gather mining herb skinning job", a = "You can learn two main professions from trainers in towns. Gathering ones (mining, herbs, skinning) earn gold early. Cooking, fishing and first aid don't count toward the two." },
    { k = "auction house ah sell buy market", a = "The auction house is in the big cities. UglyUI's Treasurer shows what your items are worth there and posts them in one click." },
    { k = "mail mailbox letter gold mail", a = "Mailboxes are in every town. When something sells on the auction house, the gold arrives there - UglyUI adds up what's waiting." },
    { k = "bank storage store items", a = "Banks are in the big cities. Talk to a banker to store items you don't need in your bags." },
    { k = "mount riding horse faster speed", a = "Riding usually unlocks around level 40 and costs a good chunk of gold. The Goals module tracks how much you need." },
    { k = "gold money make rich earn", a = "Early gold: do quests, sell gray junk, and pick a gathering profession to sell materials on the auction house. Goals shows ideas for your level." },
    { k = "level up xp experience fast leveling grind", a = "Quests give the most XP. Do the ones in the gold-star zone in your quest log, and use rested XP when you have it." },
    { k = "reload ui broken frame bug error weird", a = "Type /reload to reload your screen - it fixes most odd-looking stuff without logging out." },
    { k = "keybind keybinds bind keys hotkey button key", a = "In /ugly, General tab, click Keybind mode, then hover any button and press the key you want for it.", act = "config" },
    { k = "macro macros sequence", a = "Macros are buttons that run commands. UglyUI's macro editor builds them by drag and drop, and the rotation helper writes some for you." },
    { k = "duel pvp player versus fight player", a = "Right-click a player's portrait and choose Duel to challenge them. Being flagged for PvP means players of the other faction can attack you." },

    -- rogue ------------------------------------------------------------------
    { k = "stealth sneak hide invisible rogue", a = "Stealth hides you from most enemies, but you move slower. Sneak up and open with a big attack from stealth - most rogue fights start this way." },
    { k = "combo points combo point builder finisher circles", a = "Builders like Sinister Strike put combo points on your target (up to 5). Finishers like Eviscerate spend them - more points, bigger hit." },
    { k = "energy yellow bar rogue resource", a = "Rogues use energy instead of mana. It refills fast on its own, so keep pressing abilities - don't let it sit full." },
    { k = "eviscerate finisher damage", a = "Eviscerate is your damage finisher - use it at 4-5 combo points, or sooner to finish off a dying enemy." },
    { k = "slice and dice snd attack speed", a = "Slice and Dice is a finisher that makes you attack faster for a while. Keep it up on tougher fights; even 1-2 points is worth it." },
    { k = "poison poisons weapon coat rogue 20", a = "Rogues learn poisons around level 20 (usually through a class quest). Put them on your weapons from your bags - UglyUI's poison tracker warns when one runs out." },
    { k = "lockpick lockpicking lockbox chest open lock", a = "Rogues learn Lockpicking in their teens (usually around 16) and can open locked boxes and chests. Practice on lockboxes to raise the skill." },
    { k = "pick pocket pickpocket steal", a = "In stealth, use Pick Pocket on humanoid enemies to steal coins and items before you fight them. Free gold!" },
    { k = "sap incapacitate cc crowd control", a = "Sap knocks out a humanoid for a while - only from stealth, before it's in combat. Great for skipping a fight or taking one enemy at a time." },
    { k = "vanish escape run away get away", a = "Vanish drops you back into stealth mid-fight so enemies lose you. Your get-out-of-trouble button - remember it." },
    { k = "sprint run fast speed rogue", a = "Sprint makes you run much faster for a few seconds. Use it to escape or to get somewhere quick." },
    { k = "evasion dodge tank hits", a = "Evasion makes you dodge most melee attacks for a short time. Pop it when you're taking a beating." },
    { k = "kick interrupt caster cast stop", a = "Kick interrupts a spell being cast and stops that school of magic for a few seconds. Save it for healers and big spells." },
    { k = "backstab ambush dagger behind", a = "Backstab and Ambush need a dagger and you behind your target. With a sword or mace, use Sinister Strike instead." },
    { k = "gouge stun cheap shot kidney", a = "Gouge and Cheap Shot stop an enemy for a moment - Cheap Shot from stealth. Use them to get a breather or get behind a target." },
    { k = "rotation what to press order buttons spec", a = "The rotation helper shows what to press, in order, for your spec right now - and writes macros for it.", act = "rotation" },

    -- UglyUI ------------------------------------------------------------------
    { k = "uglyui addon what is this what are addons", a = "UglyUI is an addon - an add-on to the game that changes your screen and buttons. It's made of modules, and each one does one job." },
    { k = "module modules turn off on which should confused too many", a = "Leave them on - every module does its own little job and stays out of the way. Turning one off just hides that feature. If things got messy, the Modules tab has them all.", act = "config" },
    { k = "settings options config menu ugly", a = "Type /ugly (or click the minimap button) for UglyUI's settings. There's a search box at the top.", act = "config" },
    { k = "setup redo start over again wizard", a = "Type /ugly setup to run the quick setup again - you can change your bar layout, theme and more." },
    { k = "arrow waypoint point direction pointer", a = "The floating arrow points at the quest you clicked in the tracker, or a map pin. Click a quest to point it there." },
    { k = "gear check gearscore uglyscore gs score ready", a = "The gear check shows your GearScore, UglyScore and which dungeons you're ready for. Type /ucheck.", act = "gearcheck" },
    { k = "ding level up announce guild", a = "When you level up, UglyUI's Ding! tells your guild your new level, scores and the dungeons you're ready for." },
    { k = "treasurer sell vendor junk price worth", a = "Treasurer shows what your items are worth, what to auction and what to vendor, and sells gray junk at vendors automatically." },
    { k = "crafting helper skill up profession level", a = "The crafting helper picks the cheapest skill-up you can make from your bags. Open your profession and click Craft." },
    { k = "goals attunement class quest mount gold goal", a = "Goals lists your class quests, attunements and mounts, and how much gold you need for training and riding.", act = "goals" },
    { k = "panic button emergency red corner", a = "The red PANIC button in the corner pops out your emergency stuff: hearthstone, healthstone, potions." },
    { k = "hazard get out alarm warning standing", a = "Hazard alarms shout GET OUT when you're standing in something that hurts. Move!" },
    { k = "damage meter dps numbers", a = "The damage meter shows damage, healing and more for you and your group. Type /umeter." },
    { k = "games minigame bored lava treetops", a = "Bored on a long flight? Type /ugames for little games starring your character.", act = "games" },
    { k = "whisper window private message", a = "Whispers open in their own little chat window, so private conversations don't get lost." },
    { k = "fill bars put spells empty buttons auto", a = "I can put the spells you know on your empty buttons, most useful first.", act = "fill" },
    { k = "sidebar sidebars extra bar more buttons room", a = "Sidebars are extra action bars. Turn one on in /ugly > Sidebars.", act = "config" },
    { k = "lfg lfm group radar find group need group", a = "Open a quest in the quest log and click LFG or LFM to post it in chat. The group radar (/ugr) spots people grouping for your quests." },
    { k = "uggo who are you robot helper bot", a = "I'm Uggo! A scrap-metal helper bot. Click What now? whenever you're not sure what to do, or ask me anything." },
}

-- extra words that mean the same thing, so more questions find an answer
ns.UGGO_SYNONYMS = {
    hp = "health", mana = "mana", ress = "resurrect", rez = "resurrect", res = "resurrect", inv = "invite",
    sell = "vendor", buy = "vendor", lvl = "level", lvling = "leveling", xp = "experience", exp = "experience",
    toon = "character", char = "character", spec = "talents", skill = "spells", skills = "spells",
    dmg = "damage", cd = "cooldown", ah = "auction", pots = "potion", potions = "potion",
}
