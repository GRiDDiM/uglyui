-- UglyUI - What's New
-- After an update, shows the new version's notes once, laid over the main chat window instead of the
-- middle of the screen. "Don't show update notes again" turns it off; /ugly whatsnew opens it any time
-- (and is where you turn it back on).
--
-- Adding notes for a release: put a new entry at the TOP of NOTES whose version matches
-- "## Version:" in UglyUI.toc exactly. A version with no entry shows nothing.

local ADDON, ns = ...

local NOTES = {
    { version = "1.5.28-beta", lines = {
        "|cffffd200Comic book bubbles|r - what the announcer calls out also pops up in an action bubble next to you. Size and off switch are in the Sound & Voice settings.",
        "|cffffd200Group farm|r (|cffffd200/ugo party|r) - farm a spot with your party. Everyone with UglyUI gets the same spot and goal, and greens and better take turns.",
        "|cffffd200Bank run|r (|cffffd200/ugo bank|r) - one lap for your bank alt: mail, prices, auctions, vendor, and the gold back to your main. It can track a savings goal too.",
        "|cffffd200Cost to craft|r on item tooltips, and what you'd make auctioning it. Open each profession once, then press Craft mats on the Treasurer tab for fresh prices.",
        "|cffffd200Gold missions|r learn what you really make at a spot, know skinning camps for your level, and can skip profession spots.",
        "Hide the game's quest tracker for good on the Blizzard UI page. Its level-up messages no longer cover ours, and mount quests count as important.",
    } },
    { version = "1.5.27-beta", lines = {
        "|cffffd200Flight times|r - how long each flight takes, on the flight master's map, and a countdown while you fly. It learns from every flight you take.",
        "|cffffd200Super Cool|r (|cffffd200/cool|r) - a list of people worth remembering, with a note about why. Right-click a player to add them.",
        "|cffffd200Ugly Announcer Pack|r - a new separate addon with recorded arcade voices. New finishers too: KO!, FINISHED!, OVERKILL! and OBLITERATED!",
        "|cffffd200Auction prices|r on a lot more tooltips after a Vendor trash or Outliers scan, and a reason when there isn't one.",
        "|cffffd200Missions|r know the repair vendors in the new zones, and there's a round look in the Missions settings if you want it.",
        "Total Losers goes by full names now, and the quest chime under your mouse is off. Turn it back on in the Nameplates settings.",
    } },
    { version = "1.5.26-beta", lines = {
        "|cffffd200The Ugly Board|r (|cffffd200/uboard|r) - find other UglyUI players: Warlocks who summon (|cffffd200/usummon|r), Mages with food and water (|cffffd200/ueats|r), crafters and other services (|cffffd200/uservices|r), and pet battles.",
        "|cffffd200New places|r (|cffffd200/uplaces|r) - the zones and dungeons WoW Forever added. A card tells you when one fits your level and how to get there.",
        "|cffffd200Missions go by road|r - passes, boats and flights instead of straight through the mountains. With no mission on, pick one from the overlay. |cffffd200/ugo|r brings it back if you close it.",
        "|cffffd200Treasurer|r - right-click an item for auction, try, vendor or keep, and it remembers. The letters in your bags come off a day after a scan. Your picks, knives, hammers and fishing poles are never for sale.",
        "|cffffd200Saved things are back|r - gear sets, talent plans and high scores that started over when the game hid the realm name are moved to where they belong.",
        "The reagent bag counts now, the world map fits your screen, and the layer tag is gone.",
    } },
    { version = "1.5.25-beta", lines = {
        "|cffffd200Missions skip quests that are too low|r - 7 or more levels under you pays 60% of the XP or less. Click one in the tracker to do it anyway, or switch it off in the Missions settings.",
        "|cffffd200Better quest spots|r - when the game doesn't mark a quest, missions use what they know to point you to the right area, and take a much closer quest first.",
        "|cffffd200Gear scores|r count crit and hit rating properly now, so some items will score lower than before.",
        "Quest XP estimates match the game: full pay until you're 5 levels above a quest, then 20% less per level.",
        "The chat line about your |cffffd200layer|r changing is off now. You can turn it back on in the settings.",
    } },
    { version = "1.5.24-beta", lines = {
        "|cffffd200Fixed a flood of Lua errors|r from the pets, plus several smaller ones. UglyUI's own errors don't pop up anymore. To report one: |cffffd200/ugly log|r, Ctrl+C, then paste it on our Discord (|cffffd200/ugly discord|r).",
        "|cffffd200Flight points mission|r - collects the flight points you're missing by the quickest route. |cffffd200/umission|r",
        "|cffffd200Missions follow your quests|r - they stay in the zone where you have the most, hand in on the way, and let escorts finish. The arrow, tracker and Uggo point at the same quest.",
        "|cffffd200Totem timers|r are on the game's own totem bar now. Right-click a totem there to dismiss it.",
        "|cffffd200Talent suggestions|r for Shaman and Rogue fit WoW Forever's trees now, and Shamans get a nudge to Windfury Weapon from level 30.",
    } },
    { version = "1.5.23-beta", lines = {
        "|cffffd200Missions|r (|cffffd200/umission|r) - pick one goal: a level, gold, quests, materials, a dungeon or a town run. An overlay says where to go and what to do until you hit it, with a trail of dots on your maps.",
        "|cffffd200XP & focus|r (|cffffd200/uxp|r) - quests all over the place? |cffffd200/ufocus|r picks one zone and the tracker and arrow stick to it. Also grind spots, dungeon quest XP and XP an hour.",
        "|cffffd200Gold farming|r (|cffffd200/ugold|r) - where to farm at your level, which dungeons pay, and saving up for training and riding.",
        "Goals is now |cffffd200Attunements|r (|cffffd200/uattune|r). Its gold tab moved to Gold farming, and the bag upgrades tab is gone.",
        "|cffffd200Shorter settings menu|r - pages that belong together share one entry, with tabs across the top.",
    } },
    { version = "1.5.22-beta", lines = {
        "|cffffd200The Stockade|r is in the right spot on the Stormwind map now, so the dungeon swirl and the arrow take you to the door.",
    } },
    { version = "1.5.21-beta", lines = {
        "|cffffd200Your next 4 casts|r - the combat HUD icons now show what to press and what comes after it, for every class and spec. A number means wait that many seconds.",
        "|cffffd200Put this rotation on my bars|r - a new button in the rotation helper (|cffffd200/urot|r). It shows the plan first and has an Undo. There's also a switch for macros without Shift, Ctrl or Alt.",
        "The |cffffd200class bar|r (totems, stances, forms, seals) is bigger and sits just above the XP bar. The Racials & cooldowns row is off, since the PANIC bar does that job. Tick it back on under Helpers > General.",
        "|cffffd200City of Dalaran key|r on |cffffd200/uattune|r: where to start and what's next. Click the row to pin it.",
        "|cffffd200Nine more holidays|r, from Valentine's to Thanksgiving, with hats for every pet. Try |cffffd200/uholiday halloween|r, then |cffffd200/uholiday auto|r.",
    } },
    { version = "1.5.20-beta", lines = {
        "|cffffd200Happy holidays!|r Snow for Christmas, confetti and fireworks for New Year's. All of it is on the new |cffffd200Holidays|r tab in /ugly > Themes, or |cffffd200/uholiday|r.",
        "The |cffffd200Christmas theme|r goes on once. Change it and it stays changed, or |cffffd200/uholiday undo|r brings your old look back. Otherwise that happens by itself after New Year's.",
        "Keep |cffffd200one holiday up all year|r over any theme if you like: |cffffd200/uholiday halloween|r.",
        "|cffffd200Your pets wear hats|r. With Ugly Uggo AI 1.0.3 Uggo dresses up too, and Ugly Pets Pack 1.2.1 has holiday battle arenas.",
    } },
    { version = "1.5.19-beta", lines = {
        "|cffffd200UglyUI is on Discord|r - help, bug reports, ideas, pet battles and Uggo to talk to. |cffffd200/ugly discord|r shows the link and your /verify code.",
        "|cffffd200Spotlight is now Markers|r (|cffffd200/umark|r) - arrow, outline and spotlight on your own character each have their own switch, so you can mix them. The ring at your feet is gone.",
        "The |cffffd200outline|r traces your real body now. Shamans get the arrow in Ghost Wolf.",
        "|cffffd200Flight paths|r on the world map no longer show points you can't fly to as learned. Talk to a flight master once on each continent to fill in your list again.",
    } },
    { version = "1.5.18-beta", lines = {
        "|cffffd200Spotlight|r - a reticle over your target, an arrow when it's off screen, and a marker on your own character. |cffffd200/uspot|r",
        "|cffffd200Shopping list|r (|cffffd200/ushop|r) and |cffffd200recent buys|r at vendors and the auction house. Crafting's |cffffd200Level to|r says what to craft and buy to reach a skill.",
        "|cffffd200Bank window|r with tabs by item type, and a gold V on soulbound gear you should vendor.",
        "|cffffd200Graphics presets|r - Potato, Balanced, Superb or Auto, which holds your frame rate. |cffffd200/ugfx|r",
        "|cffffd200Flight paths|r on the world map, enemy cast bars, and elites and rares that stand out.",
        "The |cffffd200PANIC bar|r tops itself up and can call out fears and stuns in party chat. Zone names in the quest log show how hard their quests are.",
    } },
    { version = "1.5.17-beta", lines = {
        "|cffffd200Dungeon swirls on the world map|r - every dungeon and raid entrance (Forever's new ones too) with name and levels. Click one and the arrow takes you there. Uggo knows them all: ask \"where is Blackmaw Hold\".",
        "|cffffd200Treasurer writ scanner|r - pick the zones you turn writs in at, it prices every writ and its item, shows the Coin Pouch and |cff33ff33profit|r, sorts by profit and greys out writs you've already turned in.",
        "|cffffd200Drag Blizzard windows|r by their title bar - they stay where you put them.",
        "Shamans: the |cffffd200NO WOLF FORM|r reminder works indoors with a Ghost Wolf talent; |cffffd200/uwolf|r says why it is or isn't showing.",
        "Quest and gossip text is easier to read on UglyUI's dark windows. Uggo knows where every writ customer stands.",
    } },
    { version = "1.5.16-beta", lines = {
        "|cffffd200Right-click quests on the map|r - skip, |cffffd200mark as important|r, abandon, share or point the arrow. The tracker's menu has Skip and Mark as important too.",
        "|cffffd200Waypoint arrow|r follows the quest you click on the map and the map pin you click to focus.",
        "|cffffd200Treasurer|r - after a bag scan your items show a big |cff4dff59A|r (auction), |cffffd133V|r (vendor) or |cff59bfffT|r (try). At a vendor, a checklist of everything marked V with |cffffd200Sell all marked|r.",
        "|cffffd200Resize corners|r on UglyUI's panels and Blizzard's windows - drag to resize, right-click for normal. Toggle in /ugly > General.",
        "|cffffd200Uggo|r walks you through the hidden Cozy Sleeping Bag chain (pins every step), points at your map pin, and writes down what he can't answer - |cffffd200/uggo share|r to help train him.",
        "Shamans: |cffffd200NO WOLF FORM|r reminder out of combat. Pets follow more smoothly. Skip boxes on quest log zone headers.",
    } },
    { version = "1.5.15-beta", lines = {
        "|cffffd200Up to 3 pets follow you|r - /ugly > Pets > Followers, or |cffffd200/upets follow 3|r. Pets 2 and 3 are your battle team.",
        "|cffffd200Ugly Pets Pack 1.2|r - 3v3 team battles with swapping, 10 more pets (20 in all) and three bosses to beat in practice: Milktea, Mecha-Uggo and King Gloop.",
    } },
    { version = "1.5.14-beta", lines = {
        "|cffffd200One look for the pets|r - all pets use the WoW-style 3D models now; the classic cartoon look is gone, so downloads stay small.",
        "|cffffd200Ugly Pets Pack 1.1|r - pet battles now play out turn by turn with an animation, effect and sound for every ability, hit and crit toasts, and a victory screen with stats.",
    } },
    { version = "1.5.13-beta", lines = {
        "|cffffd200Important or skippable|r - every quest's details in the quest log now say |cffffd200important|r (a dungeon, raid, attunement, class or Cozy Sleeping Bag quest, or a step on the way to one) or |cffffd200skippable|r. Covers WoW Forever's new dungeons and raids, and works without any other addon.",
        "|cffffd200Uggo knows more|r - the quests for every dungeon, how to get each attunement and key, the new raid quests and the sleeping bag steps. Ask him!",
    } },
    { version = "1.5.12-beta", lines = {
        "|cffffd200Smaller download|r - the extra pets moved to the optional |cffffd200Ugly Pets Pack|r addon. Uggo stays.",
        "|cffffd200See other players' pets|r next to their nameplates when they run UglyUI too. |cffffd200/upets who|r lists them.",
        "|cffffd200Pet battles|r with the Ugly Pets Pack: right-click a player > Challenge to pet battle, or practice in |cffffd200/ugly|r > Pets.",
    } },
    { version = "1.5.11-beta", lines = {
        "|cffffd200New: Ugly Pets|r - a little buddy walks after you: Uggo, a baby, a corgi, Gizmo the tuxedo cat, a baby dragon and more, now with WoW-style models (the |cffffd200Look|r button switches back to the cartoon ones). |cffffd200/upets|r, or |cffffd200/ugly|r > Pets.",
        "|cffffd200Uggo, smarter|r - What now? picks what's near you and bundles far turn-ins, new quests get explained, and Shaman and Rogue get combat calls with the next ability to press.",
        "|cffffd200New: Total Losers|r - right-click a player to mark them: ignored, chat hidden, invites and duels turned down, and a heads-up when one is near. |cffffd200/loser list|r",
        "|cffffd200Layer indicator|r under the minimap, |cffffd200skippable quests|r by chain with a Skip all button, purple dungeon headers, and a |cffffd200Quick access|r tab in the chat pane.",
        "|cffffd200Treasurer Outliers|r finds underpriced auctions, the bag list has tabs, and the toss coin also marks outgrown food and bandages.",
    } },
    { version = "1.5.10-beta", lines = {
        "|cffffd200Skip quests|r - pick a quest in the quest log and click |cffffd200Skip|r: it leaves your tracker and counts and won't be auto-accepted again. The |cffffd200Skip list|r at the bottom of your quests suggests gray quests and ones for dungeons you've outgrown, and can abandon all skipped quests at once.",
        "|cffffd200Advertise|r - pick a quest, click Advertise, choose LFG or LFM healer / tank / dps. It posts in General (Trade in capitals) and confirms in your chat.",
        "|cffffd200Uggo knows dungeons|r - he tells you when a dungeon opens at your level, and about Onyxia's attunement around 50. His drag bar and quick buttons now sit under him.",
        "|cffffd200Group radar Reply|r - answer someone in the channel they posted in. Your own posts no longer show up.",
        "Dungeon levels now match WoW Forever (read from the group finder when possible, |cffffd200/ucheck levels|r). Quest callouts to party only say finished objectives and quests - no more kill spam.",
    } },
    { version = "1.5.9-beta", lines = {
        "|cffffd200Uggo, your helper bot|r - click him or |cffffd200What now?|r for the one thing to do next, or ask in plain words (\"how do I get to Booty Bay\"). He knows boats, zeppelins, zones and every dungeon entrance. Quick buttons along his top open your most-used windows. |cffffd200/uggo|r",
        "|cffffd200New: Fishing|r - with a pole on, double right-click to cast, a louder splash, a lure timer with one-click lure, and a catch log per zone. |cffffd200/ufish|r, settings in |cffffd200/ugly|r > Fishing.",
        "|cffffd200Welcome tour and Fill your bars|r - setup asks if you're new to WoW, gives a short tour, and can put your spells on your bars (|cffffd200/ufill|r any time).",
        "|cffffd200Working features are on by default|r - the look you pick (Minimal / Balanced / Extravagant) only changes visuals and sound now.",
        "Mini-game scores brag in |cffffd200say|r instead of guild chat.",
    } },
    { version = "1.5.8-beta", lines = {
        "|cffffd200Quest log zones|r - each zone in the quest log shows how many quests you have there and how many are ready to turn in. The best zone for XP right now gets a gold bar and a star. Blue \194\187 marks a zone a breadcrumb quest sends you to (|cff55ccffnew|r if you've never been). Settings: |cffffd200/ugly|r > Quest log.",
        "|cffffd200Looking for group|r - LFG / LFM buttons on quests post the quest link in General (Trade in capitals); LFM lets you pick tank, heals and DPS. The |cffffd200Group quests|r button on the quest log lists your group quests, and the |cffffd200group radar|r (|cffffd200/ugr|r) spots people in chat grouping for them, with Whisper and Invite buttons.",
        "|cffffd200Ding!|r - when you level up, guild chat gets your new level, GS, UglyScore and the dungeons you're ready for. |cffffd200Announce|r in your gear check posts your readiness for any dungeon to party, guild or say (|cffffd200/ucheck party stockade|r).",
        "|cffffd200Gold in your mail|r - a bar over the mailbox shows all the gold waiting (how much from auctions sold) with a Take all gold button.",
        "|cffffd200New modules|r: Sidebars (up to three extra action bars), Games (|cffffd200/ugames|r) and the Rotation helper for Shaman and Rogue (|cffffd200/urot|r). Keybind mode now binds standard bars and sidebars too.",
    } },
    { version = "1.5.7-beta", lines = {
        "|cffffd200Quest callouts|r - in a group, your quest item pickups, kill counts and finished quests go to party chat. Settings: |cffffd200/ugly|r > Quest callouts, or |cffffd200/uq party|r.",
        "|cffffd200Junk to toss|r - when your bags are nearly full, a copper coin marks grey junk worth almost nothing.",
        "|cffffd200Hazard alarms|r - poison and burning debuffs on you no longer yell GET OUT!. Fire on the ground still does.",
    } },
    { version = "1.5.6-beta", lines = {
        "|cffffd200Smaller download|r - same look, about 300 KB less.",
        "|cffffd200Fixed|r - the Treasurer's vendor-trash bargain search on the auction house no longer stops with an error.",
        "|cffffd200Smoother in groups and raids|r - health, buff and power checks now only watch you (and your target), not every party member and nameplate.",
    } },
    { version = "1.5.5-beta", lines = {
        "|cffffd200New: Goals|r (|cffffd200/ugoals|r) - attunements and class quests with where they start, gold for your next training and riding with ways to earn it, and bag upgrades (|cffffd200/ubagup|r).",
        "|cffffd200Bank helper|r - with the bank open, a bank icon marks things to put away, and |cffffd200Bank marked|r next to Sort moves them all. Choose what counts on the new Bank settings page.",
        "|cffffd200Crafting|r - pattern sources fixed and filled in for every profession, auction house prices for tradeable patterns, the learn-this-recipe tip now in the crafting window, and cost per point in |cffffd200Missing a little|r.",
        "|cffffd2001337 text|r (|cffffd200/leet|r) - turn text into h3ll0 or fancy letters for chat, with an optional auto mode. Settings on the Chat tab.",
        "Whisper windows: |cffffd200/w Name|r and |cffffd200/r|r now go to the right person. No more item numbers while items load.",
    } },
    { version = "1.5.4-beta", lines = {
        "|cffffd200What's New panel|r - this window. It pops up once after each update, right over your chat, and stays out of the middle of your screen.",
        "|cffffd200Class bars for every class|r - new class buttons in Helpers for all 9 classes. Pick what you want per spec on each spec tab (/ugly > Helpers):",
        "    Warrior: stances and shout.  Hunter: aspect, Trueshot, pet (call, revive, mend, happiness ring) and ammo.",
        "    Mage: armor, intellect, mana gem, conjured water and food (left-click to use, right-click to conjure).",
        "    Druid: forms, Mark, Thorns, Omen.  Priest: Inner Fire, Fortitude, Spirit, Shadow Protection, Fear Ward, Shadowform.",
        "    Warlock: armor, demon, shards, healthstone, soulstone.  Paladin: seal, blessing, aura, Righteous Fury.",
        "Tick |cffffd200Don't show update notes again|r below if you'd rather not see it. Open it any time with |cffffd200/ugly whatsnew|r or the |cffffd200What's new|r button on the About tab.",
    } },
    { version = "1.5.3-beta", lines = {
        "|cffffd200Update notices|r - a chat line and a note on the settings window when a newer UglyUI is out. |cffffd200/ugly version|r checks.",
        "The source code is on GitHub, linked on the About tab.",
    } },
}

local MAX_ENTRIES = 3        -- most versions shown at once (when you skipped a few updates)
local MIN_W, MIN_H = 380, 200
local DELAY = 4              -- seconds after login before it shows

local M = { key = "whatsnew" }
ns.RegisterModule(M)

---------------------------------------------------------------------------
-- Saved state: account-wide, so it shows once per update, not once per character
---------------------------------------------------------------------------
local function Store()
    local g = ns.globalDB or (ns.GetDB and ns.GetDB())
    if not g then return {} end
    if type(g.whatsNew) ~= "table" then g.whatsNew = {} end
    return g.whatsNew
end

-- a full settings reset shouldn't bring old notes back
do
    local origReset = ns.ResetAll
    if origReset then
        function ns.ResetAll(...)
            local keep = ns.globalDB and ns.globalDB.whatsNew
            origReset(...)
            if keep and ns.globalDB then ns.globalDB.whatsNew = keep end
        end
    end
end

local function CurrentVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(get, ADDON, "Version")
    if ok and type(v) == "string" and v ~= "" then return v end
end

-- entries from the current version down, stopping at stopAt (the last version you saw)
local function Entries(stopAt, limit)
    local cur = CurrentVersion()
    local start
    for i, e in ipairs(NOTES) do
        if e.version == cur then start = i break end
    end
    if not start then return {} end
    local list = {}
    for i = start, #NOTES do
        local e = NOTES[i]
        if e.version == stopAt or #list >= limit then break end
        list[#list + 1] = e
    end
    return list
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "UglyUIWhatsNew", UIParent)
f:SetFrameStrata("DIALOG")
f:SetFrameLevel(40)
f:SetToplevel(true)
f:EnableMouse(true)
f:SetClampedToScreen(true)
f:Hide()
tinsert(UISpecialFrames, "UglyUIWhatsNew")   -- Esc closes it

local glow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
glow:SetTexture(ns.SOFT)
glow:SetBlendMode("ADD")
glow:SetPoint("TOPLEFT", -40, 40)
glow:SetPoint("BOTTOMRIGHT", 40, -40)
glow:SetAlpha(0.3)
local edge = f:CreateTexture(nil, "BACKGROUND", nil, -6)
edge:SetAllPoints()
local body = f:CreateTexture(nil, "BACKGROUND", nil, -5)
body:SetPoint("TOPLEFT", 2, -2)
body:SetPoint("BOTTOMRIGHT", -2, 2)
body:SetColorTexture(0.025, 0.02, 0.045, 0.97)
local band = f:CreateTexture(nil, "BACKGROUND", nil, -4)
band:SetPoint("TOPLEFT", 2, -2)
band:SetPoint("TOPRIGHT", -2, -2)
band:SetHeight(28)

-- a few slow pulses of the glow so it catches your eye
local pulse = glow:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(0.15)
fade:SetToAlpha(0.6)
fade:SetDuration(0.8)
local pulses = 0
pulse:SetScript("OnLoop", function(self)
    pulses = pulses + 1
    if pulses >= 6 then self:Stop() glow:SetAlpha(0.3) end
end)

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 12, -9)
title:SetPoint("RIGHT", -40, 0)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local close = CreateFrame("Button", nil, f)
close:SetSize(22, 22)
close:SetPoint("TOPRIGHT", -5, -5)
close.bg = close:CreateTexture(nil, "BACKGROUND")
close.bg:SetAllPoints()
close.bg:SetColorTexture(0, 0, 0, 0.6)
close.hl = close:CreateTexture(nil, "HIGHLIGHT")
close.hl:SetAllPoints()
close.hl:SetColorTexture(1, 1, 1, 0.12)
close.t = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
close.t:SetPoint("CENTER")
close.t:SetText("X")
close:SetScript("OnClick", function() f:Hide() end)

local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
sf:SetPoint("TOPLEFT", 12, -36)
sf:SetPoint("BOTTOMRIGHT", -30, 42)
local child = CreateFrame("Frame", nil, sf)
child:SetSize(1, 1)
sf:SetScrollChild(child)
local text = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOPLEFT", 0, 0)
text:SetJustifyH("LEFT")
text:SetJustifyV("TOP")
text:SetSpacing(3)

local function FitText()
    local w = sf:GetWidth()
    if not w or w <= 0 then return end
    child:SetWidth(w)
    text:SetWidth(w)
    child:SetHeight(text:GetStringHeight() + 6)
end
sf:SetScript("OnSizeChanged", FitText)

-- footer: checkbox + Got it
local cb = CreateFrame("CheckButton", nil, f)
cb:SetSize(16, 16)
cb:SetPoint("BOTTOMLEFT", 12, 14)
cb.edge = cb:CreateTexture(nil, "BACKGROUND", nil, -2)
cb.edge:SetAllPoints()
cb.bg = cb:CreateTexture(nil, "BACKGROUND", nil, -1)
cb.bg:SetPoint("TOPLEFT", 1, -1)
cb.bg:SetPoint("BOTTOMRIGHT", -1, 1)
cb.bg:SetColorTexture(0.06, 0.05, 0.1, 1)
local chk = cb:CreateTexture(nil, "ARTWORK")
chk:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
chk:SetPoint("TOPLEFT", -4, 4)
chk:SetPoint("BOTTOMRIGHT", 4, -4)
cb:SetCheckedTexture(chk)
cb.t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
cb.t:SetPoint("LEFT", cb, "RIGHT", 6, 0)
cb.t:SetText("Don't show update notes again")
cb:SetHitRectInsets(0, -(cb.t:GetStringWidth() + 8), -3, -3)
cb:SetScript("OnClick", function(self) Store().off = self:GetChecked() and true or false end)

local ok = CreateFrame("Button", nil, f)
ok:SetSize(90, 22)
ok:SetPoint("BOTTOMRIGHT", -12, 11)
ok.edge = ok:CreateTexture(nil, "BACKGROUND", nil, -2)
ok.edge:SetAllPoints()
ok.bg = ok:CreateTexture(nil, "BACKGROUND", nil, -1)
ok.bg:SetPoint("TOPLEFT", 1, -1)
ok.bg:SetPoint("BOTTOMRIGHT", -1, 1)
ok.bg:SetColorTexture(0.06, 0.05, 0.1, 0.95)
ok.hl = ok:CreateTexture(nil, "HIGHLIGHT")
ok.hl:SetAllPoints()
ok.hl:SetColorTexture(1, 1, 1, 0.08)
ok.t = ok:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
ok.t:SetPoint("CENTER")
ok.t:SetText("Got it")
ok:SetScript("OnClick", function() f:Hide() end)

local function Repaint()
    local r, g, b = 0.55, 0.58, 0.66
    if ns.BorderRGB and ns.GetDB and ns.GetDB() then r, g, b = ns.BorderRGB() end
    edge:SetColorTexture(r, g, b, 0.9)
    band:SetColorTexture(r, g, b, 0.22)
    glow:SetVertexColor(r, g, b, 1)
    cb.edge:SetColorTexture(r, g, b, 0.9)
    ok.edge:SetColorTexture(r, g, b, 0.9)
    title:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4))
end

-- same spot and size as the main chat window (tabs included), never smaller than MIN_W x MIN_H
local function Place()
    f:ClearAllPoints()
    local cf = ChatFrame1 or DEFAULT_CHAT_FRAME
    local w, h = 0, 0
    if cf and cf:IsVisible() and cf:GetLeft() then
        local k = cf:GetEffectiveScale() / f:GetEffectiveScale()
        w, h = cf:GetWidth() * k, cf:GetHeight() * k
    end
    if w > 0 and h > 0 then
        f:SetSize(math.max(MIN_W, w + 14), math.max(MIN_H, h + 38))   -- +38 covers the tabs above the chat
        f:SetPoint("BOTTOMLEFT", cf, "BOTTOMLEFT", -6, -8)
    else
        -- chat hidden or missing: bottom-left corner, where chat normally is
        f:SetSize(MIN_W + 40, MIN_H + 40)
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 140)
    end
end

local function Open(list)
    if not list or #list == 0 then return end
    local cur = CurrentVersion() or ""
    title:SetText(#list > 1 and "What's new in UglyUI" or ("What's new in UglyUI " .. list[1].version))
    local out = {}
    for i, e in ipairs(list) do
        if #list > 1 then
            if i > 1 then out[#out + 1] = " " end
            out[#out + 1] = "|cffffd200" .. e.version .. (e.version == cur and " (you have this)" or "") .. "|r"
        end
        for _, l in ipairs(e.lines) do out[#out + 1] = l:find("^%s") and l or ("- " .. l) end   -- indented lines are sub-points
    end
    out[#out + 1] = " "
    out[#out + 1] = "|cff888888Type /ugly whatsnew to see this again.|r"
    text:SetText(table.concat(out, "\n"))
    cb:SetChecked(Store().off and true or false)
    Repaint()
    Place()
    f:Show()
    FitText()
    sf:SetVerticalScroll(0)
    pulses = 0
    pulse:Play()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPEN) end
end

-- closing it any way (Got it, X, Esc) counts as seen
f:SetScript("OnHide", function()
    pulse:Stop()
    local cur = CurrentVersion()
    if cur then Store().seen = cur end
end)

function ns.ShowWhatsNew()
    local list = Entries(nil, MAX_ENTRIES)
    if #list == 0 and NOTES[1] then list = { NOTES[1] } end
    Open(list)
end

-- /ugly whatsnew (also /ugly new, /ugly changes)
do
    local orig = SlashCmdList and SlashCmdList.UGLYUI
    if orig then
        SlashCmdList.UGLYUI = function(msg)
            local c = ((msg or ""):match("^%s*(%S+)") or ""):lower()
            if c == "whatsnew" or c == "new" or c == "changes" then ns.ShowWhatsNew() return end
            return orig(msg)
        end
    end
end

---------------------------------------------------------------------------
-- Showing it after an update: once, out of combat, after the welcome screen is gone
---------------------------------------------------------------------------
local waiting

local function TryAuto()
    if not waiting then return end
    if InCombatLockdown() then return end              -- PLAYER_REGEN_ENABLED tries again
    local w = _G.UglyUIWelcome
    if w and w:IsShown() then return end              -- the welcome's OnHide tries again
    local list = waiting
    waiting = nil
    Open(list)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function() if waiting then C_Timer.After(1, TryAuto) end end)

local inited
function M.init()
    if inited then return end
    inited = true
    local S = Store()
    local cur = CurrentVersion()
    if not cur then return end
    local db = ns.GetDB and ns.GetDB()
    -- brand-new install: the welcome screen covers it, nothing to announce
    if S.seen == nil and db and not db.setupDone then S.seen = cur return end
    if S.off or S.seen == cur then S.seen = cur return end
    -- first time with this window (no record yet): only this version's notes
    local list = Entries(S.seen, S.seen and MAX_ENTRIES or 1)
    if #list == 0 then S.seen = cur return end
    waiting = list
    local w = _G.UglyUIWelcome
    if w and not w.uglyWhatsNewHook then
        w.uglyWhatsNewHook = true
        w:HookScript("OnHide", function() if waiting then C_Timer.After(1, TryAuto) end end)
    end
    C_Timer.After(DELAY, TryAuto)
end

-- follow theme changes while it's open
function M.apply()
    if f:IsShown() then Repaint() end
end
