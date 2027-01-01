-- UglyUI - Ugly Services: what players offer each other. Crafters, enchanters, healers and tanks for a dungeon, portals,
-- lockpicking, buffs... Everyone's offers in one searchable list; click Ask and they get a message.
-- Offers are picked from a list or are real items and enchants (shift-click one in), each with a price. No free text goes
-- over the network. "Post in Trade" puts the same offers in chat for people without UglyUI. /uservices

local ns = UglyUI
if not (ns and ns.Net and ns.BoardAdd) then return end
local Net, UI = ns.Net, ns.BoardUI
local KIND = "service"
local ICON = "Interface\\Icons\\Trade_LeatherWorking"
local MAX = 8
local M = { key = "services", defaults = { enabled = true } }
ns.RegisterModule(M)
local function S() return ns.Sub("services") end
local _, CLASS = UnitClass("player")
local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- code = { name, icon, what it means, classes (nil = anyone), level, words to find it by }
local I = "Interface\\Icons\\"
local LIST = {
    { "heal", "Healing", "Spell_Holy_FlashHeal", "Heals your dungeon or group quest", { PRIEST = 1, PALADIN = 1, DRUID = 1, SHAMAN = 1 }, 10, "healer heals dungeon" },
    { "tank", "Tanking", "Ability_Warrior_DefensiveStance", "Tanks your dungeon or group quest", { WARRIOR = 1, PALADIN = 1, DRUID = 1, SHAMAN = 1, WARLOCK = 1 }, 10, "tank dungeon" },
    { "dps", "Damage dealer", "Ability_DualWield", "Joins your dungeon or group quest as damage", nil, 10, "dps damage dungeon" },
    { "run", "Dungeon runs", "INV_Misc_Key_14", "Takes lower level players through a dungeon", nil, 30, "boost carry run dungeon" },
    { "elite", "Help with elite quests", "Ability_Hunter_MarkedForDeath", "Helps you kill that one quest boss", nil, 20, "quest elite help" },
    { "wwalk", "Water Walking", "Spell_Frost_WindWalkOn", "Walk on water for 10 minutes", { SHAMAN = 1 }, 28, "water walking buff" },
    { "wbreath", "Water Breathing", "Spell_Shadow_DemonBreath", "Breathe underwater for 10 minutes", { SHAMAN = 1, WARLOCK = 1 }, 16, "water breathing unending breath buff" },
    { "totems", "Totem support", "Spell_Nature_Windfury", "Totems for your group: Windfury, Strength of Earth, Grace of Air...", { SHAMAN = 1 }, 30, "windfury totems buff melee" },
    { "rez", "Resurrection", "Spell_Holy_Resurrection", "Comes to you and brings you back to life", { PRIEST = 1, PALADIN = 1, SHAMAN = 1 }, 12, "rez res resurrect" },
    { "fort", "Fortitude and Spirit", "Spell_Holy_WordFortitude", "Stamina and spirit buffs", { PRIEST = 1 }, 12, "stamina buff" },
    { "bless", "Blessings", "Spell_Holy_FistOfJustice", "Might, Wisdom, Kings...", { PALADIN = 1 }, 10, "buff kings might wisdom" },
    { "mark", "Mark and Thorns", "Spell_Nature_Regeneration", "Mark of the Wild and Thorns", { DRUID = 1 }, 10, "motw buff" },
    { "int", "Arcane Intellect", "Spell_Holy_MagicalSentry", "Intellect buff", { MAGE = 1 }, 10, "buff" },
    { "portal", "Portals", "Spell_Arcane_PortalIronForge", "Opens a portal to a capital city", { MAGE = 1 }, 40, "portal teleport city travel" },
    { "lock", "Lockpicking", "Spell_Nature_MoonKey", "Opens your locked boxes", { ROGUE = 1 }, 16, "lockbox pick open" },
    { "stone", "Healthstones and Soulstones", "INV_Stone_04", "Stones for your group", { WARLOCK = 1 }, 18, "stones" },
    { "p164", "Blacksmithing", "Trade_BlackSmithing", "Takes blacksmithing orders", nil, 5, "crafter smith weapons mail plate" },
    { "p165", "Leatherworking", "Trade_LeatherWorking", "Armor kits, leather and mail gear", nil, 5, "crafter armor kit leather mail" },
    { "p171", "Alchemy", "Trade_Alchemy", "Potions, elixirs, transmutes", nil, 5, "crafter potion elixir transmute" },
    { "p197", "Tailoring", "Trade_Tailoring", "Bags and cloth gear", nil, 5, "crafter bags cloth" },
    { "p202", "Engineering", "Trade_Engineering", "Gadgets, scopes, ammo", nil, 5, "crafter scope ammo bombs" },
    { "p333", "Enchanting", "Trade_Engraving", "Enchants your gear", nil, 5, "crafter enchant" },
    { "p755", "Jewelcrafting", "INV_Misc_Gem_01", "Rings, necklaces, gems", nil, 5, "crafter gems rings" },
}
local BY = {}
for i, d in ipairs(LIST) do BY[d[1]] = d d.i = i end

local function Char()
    UglyUICharDB = type(UglyUICharDB) == "table" and UglyUICharDB or {}
    if type(UglyUICharDB.services) ~= "table" then UglyUICharDB.services = {} end
    return UglyUICharDB.services   -- { { code, price }, ... }
end
local function Level() return tonumber(ns.Known(UnitLevel("player"))) or 1 end

-- name, icon, description of a code: a service, "i2304" an item, "e7418" an enchant or recipe spell
local function Look(code)
    local d = BY[code]
    if d then return d[2], I .. d[3], d[4], d[7] end
    local k, id = code:match("^([ie])(%d+)$")
    id = tonumber(id)
    if k == "i" then
        local name, _, _, _, _, _, _, _, _, icon = info(id)
        if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return name or "Loading...", icon or (GetItemIcon and GetItemIcon(id)) or I .. "INV_Misc_QuestionMark", "Makes this for you", "crafter"
    elseif k == "e" then
        local name, icon
        if C_Spell and C_Spell.GetSpellInfo then local ok, t = pcall(C_Spell.GetSpellInfo, id) if ok and t then name, icon = t.name, t.iconID end end
        if not name and GetSpellInfo then local _ name, _, icon = GetSpellInfo(id) end
        return name or "Enchant", icon or I .. "Trade_Engraving", "Does this enchant or recipe for you", "enchant crafter"
    end
end
local function ChatName(code)
    local id = code:match("^i(%d+)$")
    local link = id and select(2, info(tonumber(id)))
    if link then return link end
    local d = BY[code]
    return d and (code:sub(1, 1) == "p" and d[2] .. " orders" or d[2]) or (Look(code)) or "?"
end

-- your professions, by their skill number (works in every language)
local function Skills()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        for i = 1, 6 do
            local idx = select(i, GetProfessions())
            if idx then local ok, _, _, _, _, _, _, line = pcall(GetProfessionInfo, idx) if ok and line then out["p" .. line] = true end end
        end
    end
    return out
end
local function CanOffer()   -- what fits you, best first
    local out, skills = {}, Skills()
    for _, d in ipairs(LIST) do
        local ok
        if d[1]:match("^p%d") then ok = skills[d[1]] else ok = (not d[5] or d[5][CLASS]) and Level() >= d[6] end
        if ok then out[#out + 1] = d[1] end
    end
    return out
end

---------------------------------------------------------------------------
-- yours
---------------------------------------------------------------------------
local price = -1   -- what's in the price box
local function Has(code) for i, o in ipairs(Char()) do if o[1] == code then return i, o end end end
local function Fields()
    local t = {}
    for i, o in ipairs(Char()) do if i <= MAX then t[#t + 1] = o[1] .. ":" .. (o[2] or -1) end end
    return table.concat(t, ";")
end
local function Open(on)
    if not on then Net.Close(KIND) return end
    if #Char() == 0 then ns.P("add something you offer first.") return end
    Net.Open(KIND, { fields = Fields })
    ns.P("your services are on the board. People can ask you about them wherever you are.")
end
local function Add(code)
    local i, o = Has(code)
    if o then o[2] = price
    else
        if #Char() >= MAX then ns.P(("%d offers at most. Take one off first."):format(MAX)) return end
        table.insert(Char(), { code, price })
    end
    Net.Dirty(KIND)
    ns.BoardRefresh(KIND)
end
local function Remove(code)
    local i = Has(code)
    if i then table.remove(Char(), i) end
    if #Char() == 0 then Net.Close(KIND) else Net.Dirty(KIND) end
end
local function FromLink(text)
    local id = text and text:match("|?Hitem:(%d+)")
    if id then return "i" .. id end
    id = text and (text:match("|?Henchant:(%d+)") or text:match("|?Hspell:(%d+)") or text:match("|?Htrade:[^:]*:(%d+)"))
    if id then return "e" .. id end
    if text and text:match("^%s*%d+%s*$") then return "i" .. text:match("%d+") end
end

local postAt = -99
local function PostChat()
    if #Char() == 0 then ns.P("add something you offer first.") return end
    if not ns.ChatAdvert then ns.P("posting needs the Quest tracker module: switch it on in /ugly > Modules.") return end
    local wait = 120 - (GetTime() - postAt)
    if wait > 0 then ns.P(("wait %d more seconds before posting again, so nobody gets annoyed."):format(math.ceil(wait))) return end
    local text = "Offering: "
    for i, o in ipairs(Char()) do
        local one = ChatName(o[1]) .. ((o[2] or -1) >= 0 and " " .. Net.MoneyText(o[2]) or "")
        if #text + #one > 225 then break end
        text = text .. (i > 1 and ", " or "") .. one
    end
    postAt = GetTime()
    ns.ChatAdvert(text .. " - /w me")
end

---------------------------------------------------------------------------
-- asking
---------------------------------------------------------------------------
local askedFor, inbox = {}, {}   -- [who .. code] = when; { who, sender, code, t }
local function Ask(e, code)
    askedFor[e.who .. code] = GetTime()
    Net.Tell(e.sender, KIND, "W", code, Level(), CLASS, Net.Spot())
    ns.P(("told %s you'd like |cffffd200%s|r. They'll whisper or invite you."):format(e.who, (Look(code))))
end
Net.Register(KIND, {
    msg = function(cmd, f, sender, who)
        if cmd == "W" then
            local code = f[5] or ""
            if not (Net.IsOpen(KIND) and Has(code)) then return end
            for _, w in ipairs(inbox) do if w.who == who and w.code == code then return end end
            if #inbox >= 20 then table.remove(inbox, 1) end
            local w = { who = who, sender = sender, code = code, level = tonumber(f[6]) or 0, class = f[7], e = Net.ReadSpot(f, 8), t = GetTime() }
            inbox[#inbox + 1] = w
            Net.Changed(KIND)
            local _, o = Has(code)
            ns.BoardAsk(KIND, "offer", { text = ("%s (level %d) would like: %s%s\n\n%s"):format(who, w.level, (Look(code)), o[2] >= 0 and " (" .. Net.Money(o[2]) .. ")" or "", Net.Place(w.e)),
                yes = "Whisper", no = "No thanks", onYes = function() UI.Whisper(who) end, onNo = function() Net.Tell(sender, KIND, "N", code) for i, x in ipairs(inbox) do if x == w then table.remove(inbox, i) break end end end })
        elseif cmd == "N" and askedFor[who .. (f[5] or "")] then
            askedFor[who .. f[5]] = nil
            ns.P(("%s can't do it right now."):format(who))
        end
    end,
})

---------------------------------------------------------------------------
-- the board
---------------------------------------------------------------------------
local find = ""
local function Match(name, words, who, desc)
    local hay = (name .. " " .. (words or "") .. " " .. who .. " " .. (desc or "")):lower()
    for w in find:lower():gmatch("%S+") do if not hay:find(w, 1, true) then return false end end
    return true
end
local function Offers(e)
    local out = {}
    for one in (e.f[1] or ""):gmatch("[^;]+") do
        local code, p = one:match("^(%w+):(%-?%d+)$")
        if code and #out < MAX and (BY[code] or code:match("^[ie]%d%d?%d?%d?%d?%d?$")) then out[#out + 1] = { code, math.max(-1, math.min(9999999, tonumber(p) or -1)) } end
    end
    return out
end
ns.BoardAdd({
    key = KIND, module = "services", name = "Services", order = 4, icon = ICON,
    modes = { { "find", "Find someone" }, { "offer", "Offer yours" } },
    bell = { label = "Service", test = function()
        local want = find
        return function(e)
            local keep, hit = find, false
            find = want
            for _, o in ipairs(Offers(e)) do local n, _, d, w = Look(o[1]) if n and Match(n, w, e.who, d) then hit = true end end
            find = keep
            return hit
        end
    end },
    build = {
        find = function(p)
            p.box = UI.Edit(p, 2, -2, 200, "Looking for", nil, "Healer, portal, armor kit, enchant... \"Tell me when...\" uses the same words.")
            p.box:SetScript("OnTextChanged", function(self, user) if user then find = self:GetText() or "" ns.BoardRefresh(KIND) end end)
            return 28
        end,
        offer = function(p)
            p.go = UI.Btn(p, 150, 24, "", function() Open(not Net.IsOpen(KIND)) ns.BoardRefresh() end, "Everyone with UglyUI sees your offers and where you are while this is on.")
            p.go:SetPoint("TOPLEFT", 0, -2)
            p.post = UI.Btn(p, 170, 24, "", function() PostChat() end, "One chat line with your offers, for people without UglyUI. At most every two minutes.")
            p.post:SetPoint("LEFT", p.go, "RIGHT", 6, 0)
            p.price = UI.Edit(p, 2, -32, 70, "Price", function(text, self)
                local c = Net.ParseMoney(text)
                if c then price = c else ns.P("prices look like |cffffd2002g 50s|r, |cffffd20050s|r or |cffffd200free|r. Empty means they ask.") end
                self:SetText(Net.MoneyText(price))
            end, "The price for what you add next. Leave it empty for \"ask me\".")
            p.item = UI.Edit(p, 140, -32, 170, "Item or enchant", nil, "Something you make? Click here, then shift-click it in your bags or profession window. Dropping an item on it works too.")
            local function Take(self)
                local code = FromLink(self:GetText())
                if code then Add(code) self:SetText("") self:ClearFocus() elseif (self:GetText() or "") ~= "" then ns.P("shift-click an item or a recipe to put it in that box.") end
            end
            p.item:SetScript("OnEnterPressed", Take)
            local function Drop(self)
                local kind, id = GetCursorInfo()
                if kind == "item" and id then ClearCursor() Add("i" .. id) end
            end
            p.item:SetScript("OnReceiveDrag", Drop)
            p.item:SetScript("OnMouseDown", Drop)
            local b = UI.Btn(p, 60, 20, "Add", function() if p.price:HasFocus() then p.price:ClearFocus() end Take(p.item) end)
            b:SetPoint("LEFT", p.item, "RIGHT", 6, 0)
            if ChatEdit_InsertLink then
                hooksecurefunc("ChatEdit_InsertLink", function(link)
                    if p.item:IsVisible() and p.item:HasFocus() and type(link) == "string" and FromLink(link) then p.item:SetText(link) Take(p.item) end
                end)
            end
            return 56
        end,
    },
    update = { offer = function(p)
        local on = Net.IsOpen(KIND)
        p.go.t:SetText(on and "Take my offers down" or "Put my offers up")
        p.go:Lit(on)
        p.post.t:SetText("Post in " .. (ns.ChatAdvertLabel and ns.ChatAdvertLabel() or "chat"))
    end },
    rows = {
        find = function()
            local out = {}
            for _, e in ipairs(Net.List(KIND)) do
                for _, o in ipairs(Offers(e)) do
                    local name, icon, desc, words = Look(o[1])
                    if name and Match(name, words, e.who, desc) then
                        local code, mine = o[1], askedFor[e.who .. o[1]]
                        out[#out + 1] = { sort = (BY[code] and BY[code].i or 99), name = name, icon = icon, price = o[2], who = e.who, right = Net.Money(o[2]), dim = e.state == "b",
                            info = ("%s, level %d  -  %s"):format(UI.Who(e), e.level, e.state == "b" and "busy right now" or Net.FarText(e) or Net.Place(e)),
                            tip = { name, desc, e.who .. ", " .. Net.Place(e) },
                            b1 = mine and GetTime() - mine < 300 and { "Asked" } or { "Ask", function() Ask(e, code) end }, b2 = { "Whisper", function() UI.Whisper(e.who) end } }
                    end
                end
            end
            table.sort(out, function(a, b)
                if a.dim ~= b.dim then return not a.dim end
                if a.sort ~= b.sort then return a.sort < b.sort end
                if a.name ~= b.name then return a.name < b.name end
                if a.price ~= b.price then return a.price < b.price end
                return a.who < b.who
            end)
            return out, find ~= "" and "Nobody offers that right now.\n\nClick \"Tell me when...\" and you'll hear about it as soon as someone does."
                or "Nobody has anything up right now.\n\nGot something to offer? The other tab lists what fits your class and professions."
        end,
        offer = function()
            local out = {}
            for i = #inbox, 1, -1 do
                local w = inbox[i]
                if GetTime() - w.t > 1800 then table.remove(inbox, i)
                else
                    out[#out + 1] = { icon = "Interface\\Icons\\INV_Letter_15", name = UI.Who(w) .. " wants " .. (Look(w.code) or "?"), info = ("level %d  -  %s  -  %s"):format(w.level, Net.Place(w.e), UI.Ago(w.t)),
                        b1 = { "Invite", function() UI.Invite(w.sender) end }, b2 = { "Whisper", function() UI.Whisper(w.who) end } }
                end
            end
            for _, o in ipairs(Char()) do
                local name, icon, desc = Look(o[1])
                out[#out + 1] = { icon = icon, name = "|cff66ff66" .. (name or "?") .. "|r", info = desc, right = Net.Money(o[2]), b1 = { "Remove", function() Remove(o[1]) end },
                    b2 = o[2] ~= price and { "Set price", function() Add(o[1]) end } or nil }
            end
            for _, code in ipairs(CanOffer()) do
                if not Has(code) then
                    local name, icon, desc = Look(code)
                    out[#out + 1] = { icon = icon, name = name, info = desc, b1 = { "Add", function() Add(code) end }, dim = true }
                end
            end
            return out, "Nothing fits yet. Learn a profession, or come back at level 10."
        end,
    },
    foot = { find = "They agree on the details with you by whisper. Pay in the trade window.",
             offer = "Green is what you offer. Set a price first, then click Add. Empty means they ask you." },
})

function M.apply() if S().enabled == false and Net.IsOpen(KIND) then Net.Close(KIND) end end

SLASH_UGLYUISERVICES1, SLASH_UGLYUISERVICES2 = "/uservices", "/uservice"
SlashCmdList.UGLYUISERVICES = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "post" then PostChat() elseif msg == "offer" then ns.ShowBoard(KIND, "offer") else ns.ShowBoard(KIND) end
end
