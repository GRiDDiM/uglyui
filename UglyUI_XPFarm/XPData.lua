-- UglyUI - XP data: grinding camps, the zone with the most mobs at each level, and what each dungeon's quests pay.
-- Collected from WoW Forever leveling guides and mob databases in late December 2026.

local ns = UglyUI
if not ns then return end

-- { lowest, highest mob level, zone, camp, what's there, how many, side ("A" / "H" / nil = both), pulls well in groups, XP an hour someone timed }
ns.XP_CAMPS = {
    { 5,7,"Elwynn Forest","Fargodeep Mine","Kobolds",23,"A",true }, { 6,7,"Elwynn Forest","Crystal Lake","Murlocs",22,"A",true },
    { 6,9,"Elwynn Forest","Jasperlode Mine","Kobolds, spiders",14,"A",true }, { 5,9,"Elwynn Forest","Mirror Lake Orchard","Defias, wolves",13,"A",true },
    { 7,10,"Teldrassil","Ban'ethil Hollow","Gnarlpine furbolgs",21,"A" }, { 5,8,"Teldrassil","near Fel Rock","Sprites, grells",17,"A" },
    { 8,10,"Dun Morogh","near Ironband's Compound","Rockjaw troggs",18,"A",true },
    { 8,10,"Mulgore","near the Venture Co. Mine","Venture Co. workers",22,"H" }, { 7,9,"Mulgore","Bael'dun Digsite","Bael'dun dwarves",22,"H" },
    { 5,7,"Mulgore","Winterhoof Water Well","Venture Co. laborers",12,"H",true },
    { 8,12,"Tirisfal Glades","Venomweb Vale","Scarlets, darkhounds",16,"H" }, { 7,9,"Tirisfal Glades","Agamand Mills","Skeletons",14,"H" },
    { 6,9,"Tirisfal Glades","north of Night Web's Hollow","Murlocs, Scarlets",14,"H" }, { 8,10,"Tirisfal Glades","The North Coast","Murlocs",12,"H",true,23700 },
    { 10,11,"Durotar","Thunder Ridge","Beasts",0,"H",false,18000 },
    { 13,15,"Westfall","Longshore","Murlocs",28,"A" }, { 11,13,"Westfall","Jangolode Mine","Defias, kobolds",17,"A" },
    { 13,15,"Westfall","Alexston Farmstead","Riverpaw gnolls",15,"A",true }, { 13,16,"Westfall","Demont's Place","Riverpaw gnolls",14,"A",true },
    { 9,11,"Westfall","The Jansen Stead","Harvest golems, Defias",13,"A",true }, { 9,10,"Elwynn Forest","Stone Cairn Lake","Murlocs",20,"A",true },
    { 10,14,"Loch Modan","Silver Stream Mine","Tunnel Rat kobolds",19,"A" }, { 11,12,"Loch Modan","Stonesplinter Valley","Troggs",17,"A" },
    { 10,12,"Loch Modan","south of Algaz Station","Tunnel Rat kobolds",14,"A",true },
    { 9,13,"Tirisfal Glades","Agamand Mills","Undead ancestors",17,"H",true }, { 9,10,"Mulgore","Red Rocks","Bristlebacks",16,"H",true },
    { 11,13,"Silverpine Forest","Olsen's Farthing","Ravenclaw undead",15,"H",true }, { 11,14,"Silverpine Forest","The Shining Strand","Murlocs, worgs",13,"H" },
    { 12,14,"Silverpine Forest","Deep Elem Mine","Moonrage worgen",12,"H",true }, { 10,12,"The Barrens","Thorn Hill","Razormane quilboars",14,"H" },
    { 14,15,"Westfall","Moonbrook","Defias Pillagers (casters)",21,"A" }, { 17,20,"Westfall","The Dust Plains","Riverpaw gnolls",18,"A" },
    { 15,17,"Westfall","Longshore, south","Murlocs",16,"A" }, { 15,18,"Darkshore","near Cliffspring Falls","Naga, cultists",19,"A" },
    { 16,17,"Darkshore","Tower of Althalaxx","Dark Strand cultists",12,"A",true }, { 14,16,"Redridge Mountains","Three Corners","Redridge gnolls",15,"A",true },
    { 14,18,"The Barrens","The Sludge Fen","Venture Co. workers",23,"H" }, { 16,19,"The Barrens","Boulder Lode Mine","Venture Co. enforcers",20,"H",true },
    { 15,17,"The Barrens","Northwatch Hold","Theramore marines",15,"H",true }, { 16,22,"Silverpine Forest","Ambermill","Dalaran mages",19,"H" },
    { 16,18,"Silverpine Forest","The Dawning Isles","Murlocs",16,"H" }, { 14,16,"Stonetalon Mountains","Greatwood Vale","Grimtotem tauren",19 },
    { 20,22,"Stonetalon Mountains","Windshear Crag","Windshear kobolds",33,nil,true }, { 20,22,"Hillsbrad Foothills","Durnholde Keep","Syndicate",20 },
    { 23,26,"Wetlands","Ironbeard's Tomb","Oozes",19,nil,true }, { 19,21,"Wetlands","Dun Algaz","Dragonmaw orcs",17 },
    { 20,23,"Wetlands","Mosshide Fen","Mosshide gnolls",15,nil,true }, { 20,23,"Wetlands","west of Grim Batol","Mosshide gnolls",12,nil,true },
    { 23,26,"Redridge Mountains","Galardell Valley","Shadowhide gnolls",15,nil,true },
    { 21,24,"The Barrens","Bael Modan","Bael'dun dwarves",18,"H" }, { 22,25,"Hillsbrad Foothills","Hillsbrad Fields","Farmers",16,"H",true,17300 },
    { 24,29,"Duskwood","Raven Hill Cemetery","Undead",22,nil,true }, { 27,29,"Duskwood","The Rotting Orchard","Nightbane worgen",17 },
    { 26,30,"Wetlands","The Lost Fleet","Cursed sailors",21,nil,true }, { 26,28,"Wetlands","Angerfang Encampment","Dragonmaw orcs",20,nil,true },
    { 26,30,"Hillsbrad Foothills","Azurelode Mine","Hillsbrad miners",17,"H",true }, { 26,28,"Ashenvale","Satyrnaar","Satyrs",15,nil,true },
    { 25,28,"Thousand Needles","Darkcloud Pinnacle","Grimtotem tauren",16,nil,false,21000 }, { 27,30,"Thousand Needles","Splithoof Crag","Galak centaurs",13,nil,true,19800 },
    { 29,30,"Ashenvale","Demon Fall Ridge","Demons",17,nil,true },
    { 33,36,"Arathi Highlands","Witherbark Village","Trolls (half are casters)",20 }, { 33,35,"Arathi Highlands","Go'Shek Farm","Hammerfall orcs",19,"A",true },
    { 30,33,"Arathi Highlands","Dabyrie's Farmstead","Farmers, militia",14,"H",true }, { 33,34,"Arathi Highlands","Boulder'gor","Boulderfist ogres",13,nil,true },
    { 30,33,"Desolace","Thunder Axe Fortress","Burning Blade orcs",17 }, { 32,33,"Stranglethorn Vale","Kurzen's Compound","Kurzen's men",17 },
    { 30,32,"Alterac Mountains","The Headland","Yetis",14,nil,true }, { 32,35,"Alterac Mountains","Sofera's Naze","Syndicate",13,"A",true },
    { 32,35,"Dustwallow Marsh","Sentry Point","Theramore guards",13,"H",true },
    { 34,37,"Stranglethorn Vale","Ruins of Zul'Kunda","Bloodscalp trolls",24 }, { 34,38,"Stranglethorn Vale","Kurzen's Compound, inside","Kurzen's elite guard",19 },
    { 31,38,"Stranglethorn Vale","Venture Co. Operations Center","Venture Co.",17 }, { 35,37,"Dustwallow Marsh","Dreadmurk Shore","Murlocs",21,nil,true },
    { 35,36,"Dustwallow Marsh","all over the marsh","Bloodfen Raptors",69,nil,false,23000 },
    { 35,39,"Dustwallow Marsh","near Darkmist Cavern","Spiders",13,nil,true }, { 37,39,"Dustwallow Marsh","Lost Point","Deserters, spiders",25,"H",true },
    { 35,37,"Badlands","Hammertoe's Digsite","Shadowforge dwarves",16 }, { 38,41,"Alterac Mountains","Dandred's Fold","Syndicate",16,nil,true },
    { 40,42,"Stranglethorn Vale","near Spirit Den","Venture Co.",15 }, { 39,42,"Stranglethorn Vale","Ruins of Zul'Mamwe","Skullsplitter trolls",13,nil,true },
    { 43,46,"Stranglethorn Vale","Wild Shore","Bloodsail pirates",17 }, { 43,44,"Stranglethorn Vale","Ruins of Jubuwal","Zanzil's crew",12,nil,true },
    { 40,42,"Feralas","Woodpaw Hills","Woodpaw gnolls",14 }, { 42,44,"Feralas","north of Woodpaw Den","Grimtotem tauren",12,nil,true },
    { 43,45,"Feralas","Isle of Dread","Hatecrest naga",16 }, { 42,43,"The Hinterlands","Hiri'watha","Witherbark trolls",13,nil,true },
    { 44,45,"Tanaris","Lost Rigger Cove","Southsea pirates",28,nil,true }, { 45,46,"Tanaris","all over the desert","Glasshide Gazers",125,nil,false,25700 },
    { 47,50,"Tanaris","The Gaping Chasm","Hazzali silithids",10 }, { 44,47,"The Hinterlands","Quel'Danil Lodge","Highvale elves",14,"H" },
    { 46,48,"The Hinterlands","Agol'watha","Oozes",9 }, { 47,48,"Swamp of Sorrows","near Stagalbog Cave","Nethergarde miners",13,"H",true },
    { 45,48,"Searing Gorge","the Dark Iron camps","Dark Iron dwarves",10 }, { 48,50,"Felwood","Deadwood Village","Deadwood furbolgs",12 },
    { 50,52,"Felwood","Jaedenar","Shadow Council",19 }, { 52,55,"Western Plaguelands","Dalson's Tears","Undead",37,nil,true },
    { 50,54,"Western Plaguelands","Felstone Field","Undead",29 }, { 50,52,"Western Plaguelands","Sorrow Hill, east","Undead",26 },
    { 50,52,"Western Plaguelands","Sorrow Hill, west","Undead",16,nil,true }, { 51,55,"Blasted Lands","Serpent's Coil","Shadowsworn cultists",14 },
    { 53,55,"Eastern Plaguelands","The Undercroft","Mossflayer undead",14,nil,true }, { 54,55,"Winterspring","the Highborne ruins","Suffering Highborne",42,nil,false,37100 },
    { 56,58,"Western Plaguelands","Gahrron's Withering","Ghosts",26 }, { 53,57,"Eastern Plaguelands","Corin's Crossing","Scourge",25 },
    { 58,60,"Silithus","Twilight Base Camp","Twilight cultists",21 }, { 55,58,"Burning Steppes","Blackrock Stronghold","Blackrock orcs",18,nil,true },
    { 54,56,"Western Plaguelands","The Writhing Haunt","Ghouls",13,nil,true }, { 54,56,"Western Plaguelands","Northridge Lumber Camp","Scarlets",12,nil,true },
    { 54,57,"Western Plaguelands","near The Weeping Cave","Slimes",12,nil,true }, { 57,60,"Eastern Plaguelands","The Fungal Vale","Cultists, Scourge",12,nil,true },
}

-- the zone with the most mobs at your level: { up to level, Alliance, Horde }
ns.XP_ZONES = {
    { 5,"Teldrassil","Tirisfal Glades" }, { 6,"Elwynn Forest","Tirisfal Glades" }, { 9,"Elwynn Forest","Mulgore" }, { 10,"Darkshore","Silverpine Forest" },
    { 12,"Darkshore","The Barrens" }, { 13,"Westfall","The Barrens" }, { 14,"Darkshore","The Barrens" }, { 15,"Westfall","The Barrens" }, { 16,"Darkshore","The Barrens" },
    { 17,"Stonetalon Mountains","The Barrens" }, { 18,"Ashenvale","The Barrens" }, { 21,"Ashenvale","Ashenvale" }, { 22,"Wetlands","Wetlands" }, { 23,"Wetlands","Ashenvale" },
    { 24,"Ashenvale","Ashenvale" }, { 25,"Wetlands","Wetlands" }, { 26,"Ashenvale","Thousand Needles" }, { 27,"Ashenvale","Wetlands" }, { 28,"Ashenvale","Thousand Needles" },
    { 34,"Desolace","Desolace" }, { 38,"Dustwallow Marsh","Dustwallow Marsh" }, { 42,"Feralas","Feralas" }, { 47,"Tanaris","Tanaris" }, { 52,"Azshara","Azshara" },
    { 53,"Western Plaguelands","Western Plaguelands" }, { 54,"Winterspring","Winterspring" }, { 59,"Silithus","Silithus" },
}

-- quest zones by level: { up to level, Alliance, Horde }
ns.XP_QUEST_ZONES = {
    { 11,"your starting zone, or Zephras Isle","your starting zone, or Zephras Isle" }, { 14,"Loch Modan, Westfall","Silverpine Forest, The Barrens" },
    { 19,"Darkshore, Redridge Mountains","The Barrens" }, { 23,"Ashenvale, Stonetalon Mountains, Wetlands","Stonetalon Mountains, Hillsbrad Foothills" },
    { 26,"Duskwood, Redridge Mountains","Ashenvale, southern Barrens" }, { 29,"Wetlands, Ashenvale","Thousand Needles" },
    { 34,"Duskwood, northern Stranglethorn Vale, Alterac Mountains, Thousand Needles","Hillsbrad Foothills, Arathi Highlands, Thousand Needles, Desolace" },
    { 39,"Desolace, Stranglethorn Vale, Riverglades","Stranglethorn Vale, Dustwallow Marsh, Riverglades" },
    { 44,"Riverglades, Shen'dralas, Badlands, Dustwallow Marsh, Tanaris","Riverglades, Shen'dralas, Tanaris, Feralas" },
    { 49,"Feralas, The Hinterlands, Tanaris","Tanaris, The Hinterlands, Feralas" }, { 54,"Searing Gorge, Azshara, Un'Goro Crater, Felwood","Searing Gorge, Azshara, Un'Goro Crater, Felwood" },
    { 59,"Winterspring, the Plaguelands, Mount Hyjal, Silithus, Burning Steppes","Winterspring, the Plaguelands, Mount Hyjal, Silithus" },
}

-- what a dungeon's quests pay the first time: A / H = { best level from, to, quests, their XP, optional }
-- at = the entrance's name on UglyUI's map list
ns.XP_DUNGEONS = {
    { at="Ragefire Chasm", H={15,16,5,12750} }, { at="Hall of Thanes", A={14,16,5,13300} },
    { at="Ruins of Lordaeron", A={17,19,4,22500,true}, H={16,18,6,28150} }, { at="The Deadmines", A={18,21,5,17600} },
    { at="Wailing Caverns", A={20,22,5,17550,true}, H={19,22,7,25150} }, { at="Shadowfang Keep", H={23,25,3,19800,true} },
    { at="The Stockade", A={24,26,6,30450} }, { at="Blackfathom Deeps", A={24,27,4,22850,true}, H={25,27,5,23750,true} },
    { at="Excavation Site", A={27,29,7,27000}, H={28,30,4,15850} }, { at="Gnomeregan", A={30,33,11,55250}, H={32,34,5,29250,true} },
    { at="City of Dalaran", A={30,33,4,37600}, H={30,33,4,37600}, tip="Needs the Dalaran Sewer Key: see /uattune." },
    { at="Razorfen Kraul", A={31,33,3,19500,true}, H={29,31,4,27700,true} }, { at="Scarlet Monastery", A={34,40,3,30950,true}, H={34,40,5,36850} },
    { at="The Drowned City", A={38,40,5,48250}, H={38,40,5,47650} }, { at="Razorfen Downs", A={38,41,4,37100}, H={38,41,6,49200} },
    { at="Krol'dok Stronghold", A={41,44,9,61500}, H={41,44,5,37350} }, { at="Uldaman", A={43,46,12,64750}, H={43,45,9,48200} },
    { at="Zul'Farrak", A={46,48,8,79000}, H={46,48,8,79000} }, { at="Maraudon", A={48,50,9,90550}, H={48,50,10,102450} },
    { at="Alcaz Prison", A={50,53,5,46900}, H={50,53,5,36200} }, { at="Sunken Temple", A={51,53,4,49600}, H={51,53,5,60200}, tip="Start the quest chains that lead here early." },
    { at="Blackrock Mountain", name="Blackrock Depths", A={53,56,15,172350}, H={53,56,17,187650} },
    { at="Blackmaw Hold", A={55,58,8,86060}, H={55,58,8,89360} }, { at="Blackrock Mountain", name="Lower Blackrock Spire", A={57,60,16,173450}, H={57,60,14,171300}, tip="Hand everything in before you hit 60." },
}
