-- UglyUI - Ugly Eats: conjured water and food from Mages.
-- Order: every open Mage, what they make, the price a stack and how far they are. Pick stacks, click Order.
-- Take orders: your price a stack, deliver or let them come to you, the best rank each customer can use, an arrow to
-- them, and a button that puts their stacks in the trade window. You both still press Trade yourselves. /ueats

local ns = UglyUI
if not (ns and ns.Net and ns.BoardAdd) then return end
local Net, UI = ns.Net, ns.BoardUI
local KIND = "eats"
local ICON = "Interface\\Icons\\INV_Drink_18"
local STACK, WAIT, KEEP = 20, 120, 2400
-- { conjuring spell, item, level to use it }
local WATER = { { 5504, 5350, 1 }, { 5505, 2288, 5 }, { 5506, 2136, 15 }, { 6127, 3772, 25 }, { 10138, 8077, 35 }, { 10139, 8078, 45 }, { 10140, 8079, 55 } }
local FOOD = { { 587, 5349, 1 }, { 597, 1113, 5 }, { 990, 1114, 15 }, { 6129, 1487, 25 }, { 10144, 8075, 35 }, { 10145, 8076, 45 }, { 28612, 22895, 55 } }
local NAMES = { [5350] = "Conjured Water", [2288] = "Conjured Fresh Water", [2136] = "Conjured Purified Water", [3772] = "Conjured Spring Water",
    [8077] = "Conjured Mineral Water", [8078] = "Conjured Sparkling Water", [8079] = "Conjured Crystal Water", [5349] = "Conjured Muffin",
    [1113] = "Conjured Bread", [1114] = "Conjured Rye", [1487] = "Conjured Pumpernickel", [8075] = "Conjured Sourdough", [8076] = "Conjured Sweet Roll", [22895] = "Conjured Cinnamon Roll" }
local M = { key = "eats", defaults = { enabled = true, price = 1000, deliver = true, pin = true, water = 2, food = 0 } }
ns.RegisterModule(M)
local function S() return ns.Sub("eats") end
local _, CLASS = UnitClass("player")
local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function Item(id) return info(id) or NAMES[id] or "?" end
local function MinLevel(r) return tonumber((select(5, info(r[2])))) or r[3] end
local function Level() return tonumber(ns.Known(UnitLevel("player"))) or 1 end
local function Have(id) local f = (C_Item and C_Item.GetItemCount) or GetItemCount return f and tonumber(ns.Known(f(id))) or 0 end

-- the best rank you can conjure that someone of this level can use
local function Knows(id) local f, g = IsPlayerSpell, IsSpellKnown return (f and ns.Truthy(f(id))) or (g and ns.Truthy(g(id))) or false end
local function Best(list, level)
    for i = #list, 1, -1 do if Knows(list[i][1]) and (not level or MinLevel(list[i]) <= level) then return i end end
end
local function CanMake()
    if CLASS ~= "MAGE" then return false, "Only Mages can conjure water and food. The other tab finds you one." end
    if not (Best(WATER) or Best(FOOD)) then return false, "Learn Conjure Water or Conjure Food from your Mage trainer first." end
    return true
end
-- what a Mage who can make up to rank n has for you
local function Usable(list, n, level)
    for i = math.min(#list, tonumber(n) or 0), 1, -1 do if MinLevel(list[i]) <= level then return list[i] end end
end

---------------------------------------------------------------------------
-- the Mage's side
---------------------------------------------------------------------------
local jobs = {}   -- { who, sender, water, food, wid, fid, price, st = "new" / "yes", t, e = where they are }
local function Job(who) for i, j in ipairs(jobs) do if Net.Same(j.who, who) then return j, i end end end
local function Drop(who) local _, i = Job(who) if i then table.remove(jobs, i) end Net.Changed(KIND) end
local function Total(o) return (o.water + o.food) * o.price end
local function What(o)
    local t = {}
    if o.water > 0 then t[#t + 1] = o.water .. " water" end
    if o.food > 0 then t[#t + 1] = o.food .. " food" end
    return table.concat(t, ", ")
end
local function Yes(j)
    if j.st ~= "new" then return end
    j.st = "yes"
    Net.Tell(j.sender, KIND, "Y", S().deliver ~= false and 1 or 0, Net.Spot())
    if S().deliver ~= false and S().pin ~= false and Net.Pin(j.e) then ns.P(("the arrow points to %s."):format(j.who)) end
end
local function No(j, why) Net.Tell(j.sender, KIND, "N", why or "no") Drop(j.who) end
local function Done(j) Net.Tell(j.sender, KIND, "D") Drop(j.who) end
local function Open(on)
    if not on then
        for i = #jobs, 1, -1 do if jobs[i].st == "new" then No(jobs[i], "closed") end end
        Net.Close(KIND)
        return
    end
    local ok, why = CanMake()
    if not ok then ns.P(why) return end
    Net.Open(KIND, { fields = function() return ("%d|%d|%d|%d"):format(S().price or 0, Best(WATER) or 0, Best(FOOD) or 0, S().deliver ~= false and 1 or 0) end })
    ns.P("you're open for food and water orders.")
end

-- the trade window: who it's with, and their stacks from your bags
local trading
local function Partner()
    local n = Net.UnitFull("NPC") or Net.UnitFull("npc")
    if not n and TradeFrameRecipientNameText and TradeFrameRecipientNameText.GetText then n = ns.Known(TradeFrameRecipientNameText:GetText()) end
    return n
end
local function Fill(j)
    if not trading then ns.P(("open a trade with %s first, then click this."):format(j.who)) return end
    if not Net.Same(trading, j.who) then ns.P(("this trade is with %s, not %s."):format(trading, j.who)) return end
    if InCombatLockdown() then ns.P("not in a fight.") return end
    local CT = C_Container
    if not (CT and CT.GetContainerItemInfo and CT.PickupContainerItem and ClickTradeButton) then ns.P("right-click the stacks in your bags to put them in the trade.") return end
    local want, slot, put = { [j.wid or 0] = j.water, [j.fid or 0] = j.food }, 1, 0
    if ClearCursor then ClearCursor() end
    for bag = 0, ns.LastBag() do
        for s = 1, tonumber(CT.GetContainerNumSlots(bag)) or 0 do
            local i = CT.GetContainerItemInfo(bag, s)
            if i and not i.isLocked and (want[i.itemID] or 0) > 0 and (i.stackCount or 0) >= STACK then
                while slot <= 6 and GetTradePlayerItemInfo and GetTradePlayerItemInfo(slot) do slot = slot + 1 end
                if slot > 6 then break end
                pcall(CT.PickupContainerItem, bag, s)
                pcall(ClickTradeButton, slot)
                if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
                want[i.itemID], slot, put = want[i.itemID] - 1, slot + 1, put + 1
            end
        end
    end
    local left = 0
    for id, n in pairs(want) do if id ~= 0 then left = left + n end end
    ns.P(put == 0 and "no full stacks of that in your bags. Conjure some first." or ("%d stack%s in the trade%s."):format(put, put == 1 and "" or "s", left > 0 and ", " .. left .. " still to conjure" or ""))
end

---------------------------------------------------------------------------
-- the customer's side
---------------------------------------------------------------------------
local order   -- { who, sender, water, food, price, wid, fid, st = "ask" / "yes", comes, t }
local function EndOrder() order = nil Net.Changed(KIND) end
local function Cancel() if order then Net.Tell(order.sender, KIND, "C") EndOrder() end end
local function Order(e)
    if order then ns.P(("you already ordered from %s. Cancel that first."):format(order.who)) return end
    local w, f = Usable(WATER, e.f[2], Level()), Usable(FOOD, e.f[3], Level())
    local o = { who = e.who, sender = e.sender, water = w and S().water or 0, food = f and S().food or 0, wid = w and w[2], fid = f and f[2], price = tonumber(e.f[1]) or 0, st = "ask", t = GetTime() }
    if o.water + o.food == 0 then ns.P("pick how many stacks of water or food first.") return end
    order = o
    Net.Tell(e.sender, KIND, "R", o.water, o.food, Level(), CLASS, Net.Spot())
    ns.P(("ordered %s from %s for %s."):format(What(o), o.who, Net.Money(Total(o))))
    Net.Changed(KIND)
end

local WHY = { no = "can't take your order right now", closed = "just closed up", full = "has a full list right now" }
Net.Register(KIND, {
    msg = function(cmd, f, sender, who)
        if cmd == "R" then
            if not Net.IsOpen(KIND) then Net.Tell(sender, KIND, "N", "closed") return end
            if Job(who) then return end
            if #jobs >= 12 then Net.Tell(sender, KIND, "N", "full") return end
            local w, fo = math.floor(tonumber(f[5]) or 0), math.floor(tonumber(f[6]) or 0)
            w, fo = math.max(0, math.min(6, w)), math.max(0, math.min(6, fo))
            local lvl = tonumber(f[7]) or 1
            local bw, bf = Best(WATER, lvl), Best(FOOD, lvl)
            local j = { who = who, sender = sender, level = lvl, class = f[8], water = bw and w or 0, food = bf and fo or 0, wid = bw and WATER[bw][2], fid = bf and FOOD[bf][2],
                        price = S().price or 0, st = "new", t = GetTime(), e = Net.ReadSpot(f, 9) }
            if j.water + j.food == 0 then Net.Tell(sender, KIND, "N", "no") return end
            jobs[#jobs + 1] = j
            Net.Changed(KIND)
            local far = Net.FarText(j.e)
            ns.BoardAsk(KIND, "offer", { text = ("%s wants %s (%s).\n\n%s%s"):format(who, What(j), Net.Money(Total(j)), Net.Place(j.e), far and ", " .. far or ""),
                yes = "Take it", no = "No", onYes = function() if Job(who) == j then Yes(j) end end, onNo = function() if Job(who) == j then No(j) end end })
        elseif cmd == "C" then if Job(who) then ns.P(who .. " canceled their order.") Drop(who) end
        elseif order and Net.Same(order.who, who) then
            if cmd == "Y" and order.st == "ask" then
                order.st, order.comes = "yes", f[5] == "1"
                local e = Net.ReadSpot(f, 6)
                if order.comes then ns.P(("%s took your order and is coming to you. Stay around here."):format(who))
                else
                    local pin = Net.Pin(e)
                    ns.P(("%s took your order. Pick it up at %s%s."):format(who, Net.Place(e), pin and " (the arrow points there)" or ""))
                end
                Net.Changed(KIND)
            elseif cmd == "N" then ns.P(("%s %s."):format(who, WHY[f[5]] or WHY.no)) EndOrder()
            elseif cmd == "D" then EndOrder() end
        end
    end,
    gone = function(name)
        if order and Net.Same(order.who, name) then ns.P(order.who .. " just logged off.") EndOrder() end
        local j = Job(name)
        if j then Drop(name) end
    end,
})

---------------------------------------------------------------------------
-- the board
---------------------------------------------------------------------------
local function Count(p, x, label, path)
    local t = UI.Text(p, x, -6, 60, "GameFontHighlight")
    local function Add(d) return function() S()[path] = math.max(0, math.min(6, (S()[path] or 0) + d)) ns.BoardRefresh() end end
    local a = UI.Btn(p, 22, 20, "-", Add(-1)) a:SetPoint("TOPLEFT", x + 62, -2)
    local b = UI.Btn(p, 22, 20, "+", Add(1)) b:SetPoint("LEFT", a, "RIGHT", 3, 0)
    return function() t:SetText(label .. ": " .. (S()[path] or 0)) end
end
ns.BoardAdd({
    key = KIND, module = "eats", name = "Eats", order = 3, icon = ICON,
    modes = { { "find", "Order" }, { "offer", "Take orders" } },
    can = { offer = CanMake },
    bell = { label = "Food and water", test = function() return function() return true end end },
    build = {
        find = function(p)
            p.w, p.f = Count(p, 2, "Water", "water"), Count(p, 126, "Food", "food")
            UI.Text(p, 250, -7, 250):SetText("|cff999999stacks of 20|r")
            p.st = UI.Text(p, 2, -30, 410)
            p.x = UI.Btn(p, 80, 20, "Cancel", function() if order and order.st == "yes" then EndOrder() else Cancel() end ns.BoardRefresh() end)
            p.x:SetPoint("TOPRIGHT", 0, -26)
            return 50
        end,
        offer = function(p)
            p.go = UI.Btn(p, 150, 24, "", function() Open(not Net.IsOpen(KIND)) ns.BoardRefresh() end,
                "While you're open, everyone with UglyUI can see where you are and your price, and order from you.")
            p.go:SetPoint("TOPLEFT", 0, -2)
            p.price = UI.Price(p, 166, -4, "Price a stack", "eats", "price", "What 20 waters or 20 food cost: 10s, 1g, or free.", KIND)
            p.way = UI.Btn(p, 150, 24, "", function() S().deliver = S().deliver == false Net.Dirty(KIND) ns.BoardRefresh() end,
                "I deliver: you go to them, and the arrow shows the way. They come to me: they get the arrow.")
            p.way:SetPoint("TOPRIGHT", 0, -2)
            p.st = UI.Text(p, 2, -32, 500)
            return 50
        end,
    },
    update = {
        find = function(p)
            p.w() p.f()
            local o = order
            p.st:SetText(not o and "|cff999999Pay when they hand it over: you put the gold in the trade.|r"
                or o.st == "ask" and ("Asked |cffffd200%s|r for %s. Waiting for an answer..."):format(o.who, What(o))
                or ("|cff66ff66%s|r %s. %s for %s."):format(o.who, o.comes and "is on the way" or "is waiting for you", What(o), Net.Money(Total(o))))
            p.x:SetShown(o ~= nil)
            p.x.t:SetText(o and o.st == "yes" and "Done" or "Cancel")
        end,
        offer = function(p)
            local on = Net.IsOpen(KIND)
            p.go.t:SetText(on and "Close up" or "Open for orders")
            p.go:Lit(on)
            if not p.price:HasFocus() then p.price:SetText(Net.MoneyText(S().price or 0)) end
            p.way.t:SetText(S().deliver ~= false and "I deliver" or "They come to me")
            p.way:Lit(true)
            local w, f = Best(WATER), Best(FOOD)
            local t = {}
            for _, r in ipairs({ w and WATER[w] or false, f and FOOD[f] or false }) do
                if r then t[#t + 1] = ("%s: %d stacks ready"):format(Item(r[2]), math.floor(Have(r[2]) / STACK)) end
            end
            p.st:SetText((on and "|cff66ff66Open|r  -  " or "Closed  -  ") .. table.concat(t, "  -  "))
        end,
    },
    rows = {
        find = function()
            local out, list, lvl = {}, Net.List(KIND), Level()
            for _, e in ipairs(list) do e.d = Net.Yards(e) end
            table.sort(list, function(a, b)
                if a.state ~= b.state then return a.state > b.state end
                if (a.d or 1e9) ~= (b.d or 1e9) then return (a.d or 1e9) < (b.d or 1e9) end
                return a.who < b.who
            end)
            for _, e in ipairs(list) do
                local w, f = Usable(WATER, e.f[2], lvl), Usable(FOOD, e.f[3], lvl)
                local t = {}
                if w then t[#t + 1] = Item(w[2]) end
                if f then t[#t + 1] = Item(f[2]) end
                local price, n = tonumber(e.f[1]) or 0, (w and S().water or 0) + (f and S().food or 0)
                local mine = order and Net.Same(order.who, e.who)
                out[#out + 1] = { icon = w and "Interface\\Icons\\INV_Drink_18" or "Interface\\Icons\\INV_Misc_Food_73CinnamonRoll", name = #t > 0 and table.concat(t, " + ") or "Nothing you can use yet",
                    info = ("%s  -  %s  -  %s"):format(UI.Who(e), e.state == "b" and "busy right now" or Net.FarText(e) or Net.Place(e), e.f[4] == "1" and "comes to you" or "you pick it up"),
                    right = Net.Money(price) .. (price > 0 and "|cff999999 a stack|r" or ""), dim = e.state == "b",
                    tip = { e.who, Net.Place(e), n > 0 and "Your order: " .. Net.Money(price * n) or "Pick how many stacks at the top" },
                    b1 = mine and { "Ordered" } or e.state == "o" and #t > 0 and { "Order", function() Order(e) end } or nil,
                    b2 = { "Whisper", function() UI.Whisper(e.who) end } }
            end
            return out, "No Mages are open right now.\n\nClick \"Tell me when...\" and you'll hear about it as soon as one is."
        end,
        offer = function()
            local out = {}
            for _, j in ipairs(jobs) do
                local need = {}
                if j.water > 0 then need[#need + 1] = j.water .. "x " .. Item(j.wid) end
                if j.food > 0 then need[#need + 1] = j.food .. "x " .. Item(j.fid) end
                local at = trading and Net.Same(trading, j.who)
                out[#out + 1] = { icon = ICON, name = UI.Who(j) .. "  |cffffffff" .. table.concat(need, ", ") .. "|r", info = ("%s  -  %s"):format(Net.FarText(j.e) or Net.Place(j.e), UI.Ago(j.t)),
                    right = Net.Money(Total(j)), tip = { j.who .. ", level " .. j.level, table.concat(need, "\n"), Net.Place(j.e) },
                    b1 = j.st == "new" and { "Take it", function() Yes(j) end } or at and { "Fill trade", function() Fill(j) end } or { "Done", function() Done(j) end },
                    b2 = j.st == "new" and { "No", function() No(j) end } or { "Arrow", function() if not Net.Pin(j.e) then ns.P("can't tell where they are.") end end } }
            end
            return out, Net.IsOpen(KIND) and "No orders yet. You can close this window: you'll get a popup when one comes in."
                or "Set a price and open up. Busy quest hubs and dungeon doors have the thirstiest people."
        end,
    },
    foot = { find = "You're offered the best kind you can use at your level.", offer = "Open a trade with a customer and their row gets a Fill trade button. You both still press Trade." },
})

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SHOW", "TRADE_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
    trading = e == "TRADE_SHOW" and Partner() or nil
    if trading and Job(trading) and Job(trading).st == "yes" then ns.ShowBoard(KIND, "offer", true) end
    Net.Changed(KIND)
end)
C_Timer.NewTicker(5, function()
    local now = GetTime()
    if order and now - order.t > (order.st == "ask" and WAIT or KEEP) then
        if order.st == "ask" then ns.P(order.who .. " didn't answer your order.") end
        Cancel()
    end
    for i = #jobs, 1, -1 do
        if now - jobs[i].t > (jobs[i].st == "new" and WAIT + 10 or KEEP) then table.remove(jobs, i) Net.Changed(KIND) end
    end
end)
function M.apply() if S().enabled == false and Net.IsOpen(KIND) then Open(false) end end

SLASH_UGLYUIEATS1 = "/ueats"
SlashCmdList.UGLYUIEATS = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "open" then Open(true) elseif msg == "close" then Open(false) else ns.ShowBoard(KIND) end
end
