# Changelog

All releases so far are betas for WoW Forever, published on CurseForge.

## 1.5.15-beta (unreleased)
- **Up to 3 pets follow you.** /ugly > Pets > Followers (1-3) or `/upets follow 3`: your pet walks on one side, the next on the other side and the third behind you. Pets 2 and 3 come from your Ugly Pets Pack battle team.
- The Pets page's practice button is now **Battle team & practice**: pick your team of 3 and fight a computer team or a boss (needs Ugly Pets Pack 1.2).

## 1.5.14-beta (2026-12-15)
- **One look for the pets.** Uggo (and the pack pets) now only come in the WoW-style 3D look; the classic cartoon sheets and the Look option on /ugly > Pets are gone. That keeps UglyUI and the Ugly Pets Pack smaller.

## 1.5.13-beta (2026-12-15)
- **Important or skippable quests.** A quest's details in the quest log now say **important** or **skippable**. Important means a dungeon or raid quest, an attunement or key quest, a class quest, the Cozy Sleeping Bag chain, or any quest that leads to one of those (earlier steps, breadcrumbs and prerequisites). Everything else is skippable and shows up in the Skip list. Hover the tag to see what the quest leads to. The list ships with UglyUI (built from the WoW Forever dungeon and raid quest lists, attunement guides and quest chains), so it works with no other addon and covers Forever's new dungeons and raids; a quest database addon, when you have one, adds anything newer. Class, attunement and sleeping bag quests are never suggested for skipping.
- **Uggo learned a lot:** the quests for every dungeon (old and new), how to get every attunement and key (Onyxia, Molten Core, Blackwing Lair, Upper Blackrock Spire, Naxxramas, Scholomance, Shadowforge, Crescent, Scepter of Celebras and more), the new raid quests, the Cozy Sleeping Bag steps, and which quests you can skip.

## 1.5.12-beta (2026-12-15)
- **Smaller download.** The nine extra pets moved into the new optional **Ugly Pets Pack** addon. UglyUI keeps Uggo (in both the WoW-style and classic looks), so the download is back to a few MB.
- **See other players' pets.** UglyUI players quietly say hi to each other (guild, group, or when you target someone) and their pet shows next to their friendly nameplate. `/upets who` lists them, `/upets others` turns the nameplate pets off.
- **Pet battles** come with the Ugly Pets Pack: right-click a player and pick *Challenge to pet battle*, use `/upets battle`, or practice against the computer (`/upets practice`, or the button on /ugly > Pets). The Pets page lists the UglyUI players you can battle, with a Battle button for each.

## 1.5.11-beta (2026-12-15)
- **New module: Ugly Pets.** A little companion walks after you, turns as it walks and fades out when you swim, go indoors or fight. Uggo is the default, with nine more to pick from: Baby Maxwell, Biscuit the corgi, Gizmo the tuxedo cat (new, takes Chonk's spot), Ember the baby dragon, Sprout, Waddles, Bones, Ribbit and Gloop. Every pet has new **WoW-style painted models**, and the **Look** button on /ugly > Pets (or `/upets style classic`) switches back to the original cartoon ones. Size, side, distance, fades and a random pet each login are on the same page; default size is 0.75. `/upets`, `/upets <name>`, `/upets list`. The old Uggo walking buddy moved here and `/uggo buddy` still works.
- **Uggo, reworked.** **What now?** now looks at where you are: a hand-in near you, the quest closest to done, the closest quest, or the best zone if nothing's here. Far-away turn-ins are bundled into one line saying where you hand them in, with your hearthstone. It also covers poisons and weapon imbues, talents, your trainer, repairs, new mail, items worth auctioning, rested XP and a full quest log, and clicking again shows the next three. New quests get a short explanation when you accept them. Old messages clear themselves once they stop being true. He greets you at login, and he's dragged by his face now (the quick buttons moved to the chat pane's Quick access tab).
- **Uggo combat calls** for Shaman and Rogue: in combat his bubble shows the next ability and why (interrupts, AoE when 3+ enemies are on you, shocks, Stormstrike, Slice and Dice, finishers at 5 combo points...), plus a missing shield or imbue. Turn off in /ugly > Uggo "Combat calls". Also fixed: the false "you're hurt" warning at high health.
- **Uggo Link** (optional, for tinkerers): Uggo can pass questions he can't answer to your own AI, a Discord bot or a chatroom through a companion addon you install yourself. UglyUI itself still never goes online, and without a companion nothing changes. `/uggo link`, setup prompts on /ugly > Uggo Link. Teach him your own answers with `/uggo teach question = answer`. He knows more answers out of the box too.
- **New module: Total Losers.** Right-click a player (or `/loser Name reason`) to mark them: they go on your ignore list, their chat is hidden, their invites, duels and trades are turned down, and they get a red tooltip line and a tag over their head. You get a heads-up when one is near you or in your group. Add notes later; `/loser list` shows everyone with a Forgive button. Everything stays on your PC, nothing is sent to anyone. Each part can be switched off on its page.
- **Layer indicator.** "Layer A" under the minimap shows which copy of the zone you're on (read from the creatures around you), with a chat line when it changes. `/ulayer`, settings on the new Layer page.
- **Skippable quests.** The Skip list now also suggests quests whose chain doesn't lead to a dungeon or an attunement (uses the quest database your quest helper installs, when you have one). Suggested quests get an orange "skip?" tag in the quest log, the quest details say "skippable" or "leads somewhere", and **Skip all** skips every suggestion. Dungeon zone headers are marked purple with a skull in the quest log and tracker. The Group quests and Skip list buttons moved to the map's top bar, and Advertise and Skip sit next to the Back button.
- **Quick access tab** in the chat pane: one click opens a grid of shortcuts (settings, gear check, talents, quest log, skip list, group radar, goals, bags, maps, damage meter, Uggo, macros, games and more).
- **Treasurer: Outliers.** A new button at the auction house finds items listed far under their usual price, with the profit if you buy and relist. The bag list has tabs (Gear, Cloth, Leather, Ore & Bars, Herbs, Cooking, Recipes, Consumables...), and all the buttons fit on one row.
- **Waypoint arrow:** lets go of a quest once you hand it in or drop it, and in cities points at the best zone's quests instead.
- **Bags:** the "safe to toss" coin also marks food, drink and bandages you've outgrown (by 10+ levels, worth 10 silver or less). It no longer sits on top of the gear upgrade arrows.

## 1.5.10-beta (2026-12-12)
- **Skip quests.** Pick a quest in the quest log and click **Skip**: it leaves your tracker, zone counts and the best-zone focus, and won't be auto-accepted again. A **Skip list** button at the bottom of your quests shows quests that look worth skipping (gray ones, and quests for dungeons you've outgrown - never class quests or the Onyxia attunement), what you've skipped, and can abandon every skipped quest at once (asks first). Toggle the suggestions in /ugly > Quest log.
- **Uggo knows dungeons and raids.** He tells you when a dungeon opens up at your level (WoW Forever levels) and how many of its quests you have, reminds you around level 50 that Onyxia's Lair is the only raid needing an attunement and where your faction's chain starts, mentions City of Dalaran's key, and points at the Skip list when your log fills with skippable quests. Ask him about attunements or skipping quests too.
- Uggo: the drag bar and quick buttons sit under him now, and his speech bubble grows upward when there's more to say.
- **Quieter quest callouts.** By default party chat only hears about finished objectives (`Gray Wolf slain: 8/8 (done)`) and quests ready to turn in, not every kill and item pickup. Turn kill counts and pickups back on in /ugly > Quest callouts.
- **Dungeon levels match WoW Forever.** The gear check, Ding! and readiness announcements used the old Classic levels (the Stockade said 22; Forever's is 24). Starting levels are updated for every dungeon, and UglyUI now also reads the levels straight from the game's group finder when it can, so future changes fix themselves. `/ucheck levels` lists them.
- **Advertise** button on a quest's details in the quest log (replaces the LFG / LFM pair): pick LFG, LFM healer, LFM tank, LFM dps or LFM anyone and it posts `LFG [quest]` or `LFM healer [quest]` in General (Trade in capitals). The Group quests panel's LFM and the tracker menu use the same picker.
- Group radar: a **Reply** button answers someone right in the channel they posted in (General /1, Trade, say or yell), with the quest link and your level and class. Your own LFG / LFM posts no longer show up in your radar.

## 1.5.9-beta (2026-12-12)
- New Fishing module: with a pole on, double right-click to cast, a louder splash (music and ambience go quiet), auto loot while fishing, a lure timer with one-click lure, and a catch log per zone that tells you when too many fish get away. /ufish, settings in /ugly > Fishing.
- Uggo has a one-row quick-access toolbar under his drag bar: settings, gear check, quest log, talents, group radar, damage meter, goals, what to press, games, bags, world map, crafting helper and macros (toggle in /ugly > Uggo).
- Mini-games: "Brag in guild" is now "Brag in say" - game scores stay out of guild chat.
- Uggo now sits right on top of your chat window (and follows it), has a drag bar on top, and `/uggo home` puts him back.
- Uggo knows the way: boats, zeppelins, the tram, how to reach most zones, and where every dungeon and raid entrance is (Alliance and Horde directions), including Forever's new routes: Stormwind Harbor, the Menethil-Southshore-Auberdine loop, the Tanaris-Riverglades ferry, skycutters and Hyjal.
- **New module: Uggo, your helper bot.** A little scrap-metal robot in a panel with a speech bubble, one short message at a time. Click him (or **What now?**) for the single most useful next step: hand in a finished quest, spend a talent point, sell junk when your bags are full, repair, visit your trainer, or the best zone for XP. Type a question in plain words ("how do I repair", "what are combo points") and he answers from a built-in list of WoW basics, rogue basics and every UglyUI feature, with a button when there's something to open. He gives one-line tips the first time you meet a vendor, mailbox, flight master, trainer, dungeon or die, nudges you when your bags are full or gear is breaking, and never talks in combat (except to help when you die). He works offline and says so when he doesn't know. Quiet / Normal / Chatty on the new Uggo page in `/ugly`; shrink him to a bouncing head; `/uggo` and `/uggo <question>`.
- **Welcome tour.** The first screen asks whether you're new to WoW. New players get a short explanation of what addons are, then a tour of UglyUI (bars, questing, getting stronger, gold / bags / crafting, staying alive and the rest). Experienced players get just the tour. Anyone can skip the tour and still do the setup, or skip straight to setup from the start.
- **Fill your bars.** A new step in the quick setup offers to put your spells on the bars you picked: the spells you know at your level, most useful first, on empty buttons only (nothing you already placed is moved). Shaman and Rogue get the rotation helper's order; every class gets its class spells before racials and the rest. Run it again after you learn new spells with **Fill my bars** on the General tab or `/ufill`.
- **Working features are on by default.** The look you pick in setup (Minimal / Balanced / Extravagant) now only decides the visual and sound extras: screen edge art, fanfare, XP bar, ticker, minimap style, unit frames, nameplates, combat text and the chat / friends themes. Everything that does a job, such as the gear check, Ding!, quests and the quest log, bags, Treasurer, talents, crafting, goals, buffs, damage meter, rotation helper and sidebars, is on whatever look you pick. Players whose setup left those off get them turned on once, with a chat line saying which (switch any off again in `/ugly` > Modules). Changing the look in settings later never turns off a working feature.

## 1.5.8-beta (2026-12-11)
- **Quest log zones.** Every zone header in the quest log shows how many quests you have there and how many are ready to turn in. The zone worth the most XP for you right now gets a gold bar and a star. It weighs each quest's XP, how close it is to done, finished quests waiting to be handed in, quest levels against yours, and whether you're already there. Dungeons, battlegrounds, class and profession headers are never picked, and it doesn't flip back and forth between two close zones. **Breadcrumb quests** (go talk to someone somewhere else) put a blue » on the zone they send you to, and "new" when you've never explored it. Hover a zone header for quest levels, XP left and breadcrumbs. The same marks show in the quest tracker and on continent maps. New **Quest log** page in `/ugly`.

- **Looking for group.** LFG and LFM buttons on a quest's details in the quest log (and in the tracker's right-click menu) post the clickable quest link in General, or Trade when you're in a capital city. LFM first lets you tick tank and heals and pick how many DPS, and remembers it. A **Group quests** button at the bottom of the quest log opens a panel with your group and dungeon quests and LFG / LFM for each (closed until you open it). The **group radar** (`/ugr`) watches General, Trade, LookingForGroup, say and yell for people grouping for your quests or dungeons (short names like BFD and SFK too) and lists them with Whisper and Invite buttons. Settings on the Quest log page.

- **Ding!** When you level up, guild chat (or your group) gets `[UglyUI] Ding! Level 22! GS 135, UglyScore 103. Ready for: ...; almost: ...`. Dungeons you've outleveled are left out. `/ucheck ding` shows a preview.

- **Announce your readiness.** In your own gear check, click a dungeon (or the new Announce button), pick any dungeon or raid, and post `[UglyUI] The Stockade (22-30): lvl 22 (in range), GS 135/130 ready, UglyScore 103 - READY` to party, raid, instance, guild or say. Ready / almost / not ready goes by your level and GS. Also `/ucheck party stockade` (or guild, say, raid). Settings on the Gear page.

- **Gold in your mail.** A bar over the mailbox shows all the gold waiting in your mail, how much came from auctions you sold, how much you've taken, and C.O.D. mail. It also says it in chat once, and a **Take all gold** button empties the gold out of every mail. Settings on the Treasurer page.

- **Keybind mode works on standard bars and sidebars.** Hover a button and press a key: it's saved as your normal WoW keybind (so it shows in the game's Key Bindings too). Right-click clears it.

- **New module: Sidebars.** Up to three extra action bars that work with any bar layout (controller, mouse, touchpad or standard bars). Each one: how many buttons (1-12), vertical or horizontal, how many rows or columns, button size, spacing, shape, scale and fade, and drag it anywhere while your bars are unlocked. They use Blizzard's action bars 6, 7 and 8 (slots 145-180), so they never clash with UglyUI's other bars, and the keys you bind to those bars in the game's Key Bindings press them. All off until you turn one on: `/ugly` > Sidebars, or `/usb 1`, `/usb 2`, `/usb 3`. The new-player setup has a sidebar step too: none, one or two on the right, or one along the bottom.

- **New module: Games.** Little games for raid breaks, starring your own character: **Blackrock Lava Run** (jump lava pits, fire jets and falling rocks) and **Teldrassil Treetops** (hop the gaps between branches past thorns, wisps and owls). Grab copper, silver and gold coins, it speeds up the longer you last, keeps your best score per world, and has buttons to brag in party/raid or guild chat. It pauses the moment combat starts and never takes your keys in a fight. `/ugames`, or the Games page in `/ugly`.

- **New module: Rotation helper** (Shaman and Rogue so far). Looks at your spec, level, the spells you know and what your trainer has waiting, then shows what to press when leveling, in a group and against lots of enemies, best first: green = you have it, yellow = train it (with the price), grey = later level or talent. It shows how your rotation changes once you train what's available, and writes the macros for it (one button for your attacks, interrupts, buffs, totems...). Made macros keep themselves up to date when you learn spells, change spec or swap to/from a dagger. Show previews a macro right in the window (and what it becomes after training), and WoW's macro window opens alongside so you can drag them onto your bars. `/urot`, or the Rotation page in `/ugly`.

- **Settings: every feature's page is always listed.** A feature whose module isn't running shows why on its page (switched off, with a Turn it on button, or new and waiting for a full WoW restart) instead of being missing from the list.
- **Rotation helper knows spells by Forever's names** (e.g. Fire Nova), and double-checks with the game when a spell isn't found in your spellbook list.
- **More settings buttons** for things that only had slash commands: My debuffs on enemies (Nameplates page), Replay last level-up (Fanfare), Recent whispers (Chat), and Ugly gear sets (Gear page, opens your character sheet on them).
- **Spec detection works with WoW Forever's talents.** The Helpers and Rotation modules now read your spec from the newer talent system (it said 'no talent points yet' before).

## 1.5.7-beta (2026-12-10)
- **Quest callouts in party chat.** While you're grouped, your quest progress goes to party chat: every quest item you pick up ("[Wolves of the Woods]: Wolf Pelt: 3/8"), kill counts ("Gray Wolf slain: 3/8"), finished objectives and quests ready to turn in. You can also turn on picked-up and turned-in quests. Nothing is sent when you're solo, raids are off unless you turn them on (then it's your raid group only), and dungeon finder groups get it in instance chat. At most one line every second or so. New **Quest callouts** page in `/ugly`; `/uq party` turns it on or off.

- **Hazard alarms: no more GET OUT! for poisons and burns.** Damage-over-time debuffs on you (poison, burning, curses) no longer count as standing in something, since you can't walk out of them. Standing in fire while poisoned still sets it off. Option on the Hazards page.

- **Bags: junk you can toss.** When your bags are down to 2 free slots, grey junk worth 1 silver or less gets a copper coin, so you know what to throw away when there's no time for a vendor. If nothing is that cheap, your cheapest grey item gets the coin. Hover it to see what it's worth. Settings on the Bags page.

## 1.5.6-beta (2026-12-10)
- **Smaller download** (about 300 KB less): the logo art no longer carries an unused transparency layer, and duplicate copies of identical border and arrow images were dropped. Nothing looks different.
- **Fixed: Treasurer bargain search error.** Starting the vendor-trash bargain search on the auction house could stop with a Lua error, and the Favor crates tip never showed.
- **Less work in groups and raids.** The PANIC bar, hazard alarms, buffs, fanfare and action bars now only listen for health, aura and power changes on you (and your target where needed), instead of every party member and nameplate.
- **XP bar:** with animation turned off, it no longer redraws every frame when nothing has changed.

## 1.5.5-beta (2026-12-10)
- **Bags: bank badges.** While your bank is open, a bank icon marks things you could put away - hover for why - and a **Bank marked** button next to Sort moves them all into the bank. Settings on the new **Bank** page: recipes you can't use yet, recipes for other professions, gear for later, trade goods you don't use, soulbound gear that isn't an upgrade.
- **New module: Goals** (`/ugoals`, or the Goals page in `/ugly`). **Attunements:** Blackrock Depths, Scholomance, Dire Maul, Upper Blackrock Spire, Molten Core, Onyxia, Blackwing Lair and Naxxramas, plus your class's important quests (shaman totems and The Tempest's Weapons, warlock pets, druid forms, warrior stances...) and class mounts (Felsteed, Dreadsteed, Warhorse, Charger). Each shows done / in progress / where it starts, with the quest giver for your race. **Gold:** your next class training and its cost (read from your trainer), riding at 40 and 60, a savings bar, and ways to make gold for your class, professions and level, with AH prices from the Treasurer. **Bags:** your bags and sizes, and what to get next - bigger bags you can buy, make or find (vendor for your faction, patterns, AH price), profession bags for what you gather, and a reagent bag if you craft (`/ubagup`).
- **Crafting: correct pattern sources.** Forever's six leather set lines (Brawler's, Defender's, Stormrider's, Totemic, Trapper's, Wisdom's) now have a checked list of where each pattern comes from. Only Belt, Gloves, Boots, Hood, Tunic and Kilt/Leggings/Legguards are sold by Daniel Stitchsong / Pawani; the Armor, Pants and Helm patterns are dungeon drops (e.g. Defender's Leather Armor: Deadmines, Wailing Caverns, Shadowfang Keep, Ragefire Chasm). Fixed two wrong drop notes, and no more "(likely)" guesses.
- **Crafting: where every recipe comes from.** A new list built from Forever's own data covers every profession's recipe items (vendor and zone for your faction, drop zones, world drops, quest rewards, containers). Recipes with no recipe item say which trainer teaches them.
- **Crafting: tips in the window, not chat.** The "learn this recipe" tip now sits in the crafting window with a "Get it:" line saying where to find it, instead of a chat message.
- **Crafting: "Missing a little" shows cost per point**, green when it beats your current pick, and hovering shows what the missing part is worth.
- **Crafting: vendors you visit count.** Opening a vendor records which recipes it really sells, and that beats the built-in list.
- **Crafting: auction house.** Pattern suggestions show the last auction house price the Treasurer saw, or "check the auction house" when the pattern can be traded. The Treasurer's bargain scan now notes recipe prices.
- **No more item numbers.** Items the game hasn't loaded yet show "loading..." and fill in by themselves, instead of showing an item ID. Cast sequences keep item steps that are still loading, and PANIC bar fill waits a second for them so nothing goes on twice.
- **Whisper windows: slash commands.** Typing `/w Someone Else hi` or `/r hi` in a whisper window now whispers the right person (names with spaces work) instead of sending the text to the window's person. Other commands go to your main chat box. `/uw` works with full names.
- **New: 1337 text** (`/leet` or `/1337`). Turn text into 1337 (h3ll0), fancy letters (Hëllø) or a mix, then copy it or drop it in chat. Optional auto mode translates everything you send. Only uses letters WoW's chat font can show; links, raid marks and smileys are left alone. `/leet copy` (or **Copy my last message** on the Chat tab) puts your last sent message in the box, selected for Ctrl+C. Settings on the Chat tab in `/ugly`, with a type-and-translate box right there.

- **Settings fixes.** Fixed buttons and labels overlapping on the Quests, Crafting, Damage Meter and Combat Text pages. Bank and Goals settings have their own pages, and the 1337 window opens above your chat instead of over the settings window.

## 1.5.4-beta (2026-11-29)
- **What's New panel.** After each update, UglyUI shows that version's notes once, laid right over your chat window instead of the middle of the screen. It waits until you're out of combat and after the first-time setup. Tick **Don't show update notes again** to turn it off. Open it any time with `/ugly whatsnew` or the new **What's new** button on the About tab.
- The class bars for every class from 1.5.3-beta are in the update notes, so players who already updated see them too.

## 1.5.3-beta (2026-11-29)
- **Class bars for every class.** Shaman (totems & imbues) and Rogue (poisons) already had one; now the other seven classes get a clickable bar in Class Helpers that shows what they keep up and casts or uses it in one click. Each button shows time left or a count, and dims and pulses when the thing is missing.
  - Warrior: stances, Battle / Commanding Shout
  - Hunter: aspect, Trueshot Aura (Marksmanship), pet (call / revive / mend, happiness-colored ring), ammo count
  - Mage: armor, Arcane Intellect, mana gem, conjured water and food (left-click use, right-click conjure)
  - Druid: forms, Mark of the Wild, Thorns, Omen of Clarity
  - Priest: Inner Fire (with charges), Fortitude, Divine Spirit, Shadow Protection, Fear Ward, Shadowform (Shadow)
  - Warlock: armor, demon (summon / Health Funnel), soul shards, healthstone, soulstone
  - Paladin: seal, blessing, aura, Righteous Fury (Protection)
  - Pick the seal, blessing, aura, aspect, armor, demon or shout per spec on each spec's Helpers tab.
- **Update notices.** UglyUI now swaps versions with other UglyUI players in your guild and group. When a newer version is out you get one line in chat and a notice on the settings window. `/ugly version` shows what you have and what's out.
- The source is now on GitHub (link on the About tab).

## 1.5.2-beta (2026-11-26)
- New Damage Meter module: DPS, damage, HPS, healing, damage taken, interrupts and dispels; current, overall and past fights; mini meters under unit and party frames; `/umeter`.
- Class Helpers rebuilt per spec: a settings tab per spec plus General; buffs & procs, combat HUD, target debuffs, ready alerts, reminders, totems, imbues and poisons; interrupt, low health, low mana and drink alerts; racials and trinkets; out-of-combat checks; presets for all 9 classes.
- GS and UglyScore on player tooltips and a gear check next to the inspect window; `/ucheck`.
- Map overlay: the minimap blown up see-through over the screen (`/umap`), with rotate, auto in dungeons, fade in fights.
- Your debuffs on enemies above nameplates and under the target frame.
- Quests: auto accept / turn in (Shift to skip), quest areas in level colors; fixes for black quest names and the Quests settings overlap.
- Treasurer: Favor crates finder.
- Ugly gear sets ask before equipping non-soulbound items and include the profession bag; click-casting "Tgt" column; settings sliders.

## 1.5.1-beta (2026-11-20)
- New Talents module; 7 new themes; Ugly gear sets and a themed character sheet; Treasurer auction house tab, vendor bargains, bank-alt mailing and auto repair; Game Over and level-up windows; bag sorting and quest marks; rebuilt Buffs; zone level colors on maps; Ugly crafting tab and pattern sources; settings search and per-character settings; and many smaller fixes.

## 1.5.0-beta (2026-11-19)
- First CurseForge release.
