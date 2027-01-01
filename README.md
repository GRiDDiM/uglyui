# UglyUI

**Awesome UI, ugly name.** An all-in-one World of Warcraft UI addon for **WoW Forever**, made by Ugly Shammy (an Enhancement Shaman who wanted bars that fit the way he actually plays: mouse wheel, controller, touchscreen, or plain keyboard).

- **Download:** [CurseForge](https://www.curseforge.com/wow/addons/uglyui) (or the CurseForge app)
- **Game version:** WoW Forever (interface 16001)
- **Status:** beta

## What it does

The core addon (`UglyUI`) gives you controller-style, mouse-wheel, touchpad and standard action bars with themes, holiday art and profiles. Everything else is an optional module you can switch on or off in **/ugly > Modules**, so you only load what you use.

| Module folder | What it is |
|---|---|
| `UglyUI_Bags` | **Bags** — All your bags in one window with bag slots, search, sort and gold on every character. |
| `UglyUI_Buffs` | **Buffs** — Bigger, easier to read buff and debuff icons. |
| `UglyUI_Chat` | **Whisper Windows** — Each whisper conversation in its own chat window. |
| `UglyUI_ChatPane` | **Chat Pane** — Themed main chat windows with short channel names and a copy button. |
| `UglyUI_CombatText` | **Combat Text** — Floating combat text with Minimal, Basic and Extravagant presets. |
| `UglyUI_Crafting` | **Crafting Helper** — Ugly crafting: the cheapest skill-up you can craft from your bags, and where to find unlearned patterns. |
| `UglyUI_Fanfare` | **Fanfare** — Victory screens, level-up toasts, crit banners, combos and high scores. |
| `UglyUI_Friends` | **Friends List** — The friends window restyled in your theme with class colors. |
| `UglyUI_Gear` | **Gear & Upgrades** — Upgrade arrows, tooltip scores, quest reward picks, Ugly gear sets, GS and UglyScore gear checks, and a themed character sheet. |
| `UglyUI_Hazards` | **Hazard Alarms** — Loud warnings when you stand in bad stuff or take a big hit. |
| `UglyUI_Helpers` | **Class Helpers** — Timers, trackers and reminders set up per spec - procs, target debuffs, ready alerts, cooldown HUD, totems, imbues, poisons, and a clickable class bar for every other class (stances, forms, seals, aspects, pets, stones, conjures) - plus racials, interrupt and low health alerts. |
| `UglyUI_Macros` | **Macro Sequences** — Drag-and-drop macro sequence builder. |
| `UglyUI_Meter` | **Damage Meter** — Damage, DPS, healing, HPS, damage taken, interrupts and dispels for you and your group, in a small themed window. |
| `UglyUI_Minimap` | **Minimap Style** — Themed minimap shape, border, glow and wheel zoom. |
| `UglyUI_MinimapDrawer` | **Minimap Button Drawer** — Tucks the other minimap buttons into one drawer on the UglyUI button. |
| `UglyUI_Nameplates` | **Nameplates** — Themed nameplates, quest mob icons and quest sparkles. |
| `UglyUI_Panic` | **PANIC Bar** — A PANIC button that pops out a bar of emergency items and spells. |
| `UglyUI_Quests` | **Quest Tracker** — Themed quest tracker linked to the waypoint arrow, with quest areas on the world map. |
| `UglyUI_Talents` | **Talents** — Themed talent trees with a planner and a suggested next point. |
| `UglyUI_Ticker` | **Combat Ticker** — Scrolling strip of what you cast and which button fired it. |
| `UglyUI_Treasurer` | **Treasurer** — Auction prices for your bags, auction-or-vendor calls, one-click posting, junk selling. |
| `UglyUI_UnitFrames` | **Unit Frames** — Player, target, target-of-target and party frames in your UglyUI theme. |
| `UglyUI_Viewport` | **Screen Edge Art** — Glow, neon lines and theme art around the screen edges. |
| `UglyUI_Waypoint` | **Waypoint Arrow** — Floating arrow to your map pin or nearest quest. |
| `UglyUI_WorldMap` | **World Map** — World map size, moving, fading, coordinates and map pins. |
| `UglyUI_XPBar` | **Energy XP Bar** — Animated energy-tube XP and reputation bar. |
| `UglyUI_Pets` | **Ugly Pets** — Uggo walks behind you (WoW-style 3D model), and you see other UglyUI players' pets beside their nameplates. |
| `UglyUI_Cool` | **Super Cool** — Remember players who helped you out: a note, a tag and a heads-up when you meet them again. |
| `UglyUI_Losers` | **Total Losers** — Mark players you never want to deal with again: ignored, chat hidden, invites and duels turned down. |

## Optional: Ugly Pets Pack

**Ugly Pets Pack** (`UglyPets_Pack`) is a separate, optional download that needs UglyUI. It adds 19 more pets (Baby Maxwell, Biscuit, Gizmo, Ember, Sprout, Waddles, Bones, Ribbit, Gloop, Pip, Frosty, Hoot, Wraps, Nugget, Glimmer, Pebble, Bandit, Inky and Tick), **3v3 team pet battles** against other UglyUI players, and three practice **bosses** (Milktea, Mecha-Uggo, King Gloop): each pet has its own family, stats and three abilities, every pet has its own 3D arena, battles play out turn by turn with an animation, effect and sound for every ability, and you can practice against the computer. Right-click a player and pick *Challenge to pet battle*, or use `/upets battle`. It lives in this repo too and is released as its own CurseForge project; UglyUI works the same without it.

## Optional: Ugly Announcer Pack

**Ugly Announcer Pack** (`UglyAnnouncer_Pack`) is a separate, optional download that needs UglyUI. It gives the announcer real recorded arcade voices: combos, crits, finishers, victories, level-ups and GAME OVER. A stadium announcer talks outdoors, a monster in dungeons and a demon in raids, and they get wilder the longer you play. Without it, your computer's text-to-speech does the talking. It lives in this repo too and is released as its own CurseForge project.

## Install

**CurseForge app:** search for UglyUI and install it. UglyUI is in beta, so turn on **Beta** files for it in the app; then the app shows an Update button when a new version is out.

**By hand:** download the zip from CurseForge (or a GitHub release) and put every `UglyUI` and `UglyUI_*` folder into
`World of Warcraft\_forever_\Interface\AddOns\`. Then type `/ugly` in game.

## Staying up to date

The CurseForge app updates UglyUI for you (with Beta files turned on). In game, UglyUI also compares versions with other UglyUI players in your guild and group, and tells you in chat (and on the settings window) when a newer one is out. `/ugly version` shows what you have.

## Slash commands

`/ugly` settings · `/ugly setup` first-time setup · `/ugly modules` · `/ugly status` · `/ugly version` · `/ugly help` · `/ugly fanfare` · `/uw name` · `/uway x y` · `/umeter` · `/umap` · `/ucheck`

## Repo layout

Each top-level folder is one addon folder exactly as it goes in `Interface\AddOns`. Release zips are just those folders zipped at the top level. See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## Feedback

Found a bug or have an idea? Open an issue here, or send it to Ugly Shammy in game.

## License

MIT. See [LICENSE](LICENSE).
