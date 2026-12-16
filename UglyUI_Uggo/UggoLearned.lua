-- UglyUI - Uggo's learned answers (generated from the Uggo dataset by uggokb.py; don't edit by hand).
-- Questions players asked Uggo that he couldn't answer, researched and checked. More answers live in the
-- optional UggoAI addon. Same format as UggoData.lua.
local ns = UglyUI
if not ns then return end
ns.UGGO_KB = ns.UGGO_KB or {}
ns.UGGO_SYNONYMS = ns.UGGO_SYNONYMS or {}
local LEARNED = {
    { k = "thanks thank thx ty cheers appreciate appreciated", a = "Beep! Anytime. Click What now? whenever you want the next step." },  -- e1
    { k = "cool nice awesome great neat sweet okay ok sure gotcha", a = "Beep boop! Glad that helps. Ask me anything else, or click What now? for your next step." },  -- e2
    { k = "read them messages message inbox open mail link", a = "Type /uggo link to read your messages. New ones arrive after your sync runs and you /reload." },  -- e3
    { k = "llm ai chatgpt robot bot real human are you what are you brain", a = "Beep! I'm Uggo, a scrap-metal helper bot. My answers are stored right inside UglyUI, no internet brain. If you set up Uggo Link, your own AI can answer what I can't." },  -- e4
    { k = "pet battle battles battling pets companion forever", a = "Usually not in WoW Forever. Companion pets are cosmetic collectibles there, with no built-in pet battle system like retail has. Hunters still tame and fight with combat pets." },  -- e5
    { k = "layer layers layering swap switch change hop shard copy", a = "Layers are copies of a busy zone, and you only see players on your own layer. You can't pick one from a menu: join a party with someone on the layer you want, then accept the world refresh prompt." },  -- e6
    { k = "weather rain snow fog sandstorm storm turn off disable effects", a = "Type /console weatherDensity 0 in chat to turn weather off. Use 1, 2 or 3 to bring it back, with 3 the heaviest." },  -- e7
    { k = "boat zeppelin wait how long schedule next arrive ship", a = "Boats and zeppelins run on a loop of a few minutes, usually about 3 to 5 minutes between trips, so the wait is short. The Booty Bay to Ratchet crossing itself takes about a minute." },  -- e8
    { k = "mount cost price gold riding level how much", a = "In WoW Forever you can ride at level 40: Apprentice Riding usually costs about 100 gold and comes with your first mount. Fast riding at level 60 is about 1000 gold, plus 200 for a swift mount." },  -- e9
    { k = "booty bay ratchet boat flight plan going take", a = "Beep! Good plan. The neutral boat leaves from the Booty Bay docks and drops you in Ratchet on the Barrens coast. Watch out for the other faction on PvP rules!" },  -- e10
    { k = "meme murloc movie titles joke funny trade", a = "Mrglglgl! Beep! My pick is Murlocs of the Caribbean. Uggo also likes The Fast and the Murlocs." },  -- e11
    { k = "difference differences retail classic forever versions compare", a = "WoW Forever is a permanent level 60 version built on original WoW, with its own story, new zones, quests and dungeons and the Skyborne race. Classic replays old WoW as it was, and retail is the modern game with expansions." },  -- e12
    { k = "best website site spec guide build talents look up", a = "Guide sites like Icy Veins, Wowhead and Warcraft Tavern have WoW Forever class guides with talent builds. Pick one and check it was updated for the current patch." },  -- e13
    { k = "addiction addicted help quit gaming too much playing", a = "Beep. Good on you for asking. Uggo is just a bot, but a doctor, counselor or someone you trust can really help. You don't have to sort it out alone." },  -- e14
    { k = "would rather ugly troll ogre one eyed look like", a = "Beep! Ugly troll, easy. I'm already made of scrap, so I'd fit right in." },  -- e15
    { k = "ratchet booty bay boat stormwind route take kalimdor travel", a = "From Stormwind, fly to Booty Bay and take the boat to Ratchet. Or fly to Menethil Harbor, take the boat to Theramore and head north along the coast to Ratchet." },  -- e17
    { k = "best class classes strongest pick choose forever", a = "Beep! The best class is the one you enjoy playing. Every class can level, run dungeons and raid in Forever, so pick the look and playstyle you like." },  -- e23
    { k = "raptor pet tame hunter", a = "Hunters can tame raptors in the Barrens, Wetlands, Dustwallow Marsh and Stranglethorn Vale. Pick one near your level." },  -- e27
    { k = "mouse action bars bar wheel scroll middle click mousewheel mmo mouse bar layers", a = "Beep! The UglyUI mouse bar puts spells on wheel up, middle click and wheel down, with Ctrl, Alt and Ctrl+Alt layers for extra slots. Set your action bars up in /ugly." },  -- e28
}
for _, e in ipairs(LEARNED) do table.insert(ns.UGGO_KB, e) end
local SYN = {
    ["k"] = "okay",
    ["kk"] = "okay",
    ["thx"] = "thanks",
    ["ty"] = "thanks",
}
for w, t in pairs(SYN) do if ns.UGGO_SYNONYMS[w] == nil then ns.UGGO_SYNONYMS[w] = t end end
-- for the credits on /ugly > Uggo and in the FAQ
ns.UGGO_LEARNED_INFO = { answers = 19, extended = 0, questions = 37, agents = 1, ideasFrom = 3, sources = 19, updated = "2026-12-15" }
